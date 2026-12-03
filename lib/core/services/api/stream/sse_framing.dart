import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../logging/flutter_logger.dart';
import '../../network/inline_response.dart';
import 'sse_event.dart';

/// Parse a UTF-8 SSE byte stream into [SseEvent]s.
///
/// Handles `id:` / `event:` / `data:` (multiline joined with `\n`) / `retry:`,
/// CRLF, comments, and a final frame that lacks a trailing newline.
Stream<SseEvent> parseSseEvents(
  Stream<List<int>> bytes, {
  bool recoverAdjacentJsonDataRecords = false,
}) {
  return parseSseEventStrings(
    bytes.transform(utf8.decoder),
    recoverAdjacentJsonDataRecords: recoverAdjacentJsonDataRecords,
  );
}

/// Parse an already-decoded SSE text stream into [SseEvent]s.
Stream<SseEvent> parseSseEventStrings(
  Stream<String> chunks, {
  bool recoverAdjacentJsonDataRecords = false,
}) async* {
  final parser = SseEventParser(
    recoverAdjacentJsonDataRecords: recoverAdjacentJsonDataRecords,
  );
  try {
    await for (final chunk in chunks) {
      for (final event in parser.add(chunk)) {
        yield event;
      }
    }
  } catch (error, stackTrace) {
    if (error is InlineResponseTooLarge) rethrow;
    for (final event in parser._takeEventsBeforeError()) {
      yield event;
    }
    Error.throwWithStackTrace(error, stackTrace);
  }
  for (final event in parser.close()) {
    yield event;
  }
}

/// Incremental SSE framer. One instance per response stream.
class SseEventParser {
  SseEventParser({
    this.recoverAdjacentJsonDataRecords = false,
    this.maxEventChars = maxMediaResponseBytes,
  });
  final int maxEventChars;
  int _dataChars = 0;

  /// Compatibility mode for OpenAI-compatible proxies that omit the blank
  /// delimiter between adjacent, data-only JSON events.
  ///
  /// Enabling this assumes each standalone JSON `data:` line is a complete
  /// event and that `id` / `event` / `retry` fields do not accompany it.
  /// Keep it disabled for general SSE: multiple `data:` lines normally belong
  /// to one event and must be joined with a newline.
  final bool recoverAdjacentJsonDataRecords;

  final StringBuffer _carry = StringBuffer();
  String _linePrefix = '';
  final List<String> _dataLines = <String>[];
  String? _id;
  String? _event;
  int? _retryMillis;
  static final _newlines = RegExp(r'\r\n|[\r\n]');
  bool _pendingCarriageReturn = false;
  bool _started = false;
  bool _lastLineWasBlank = false;
  bool _reportedAdjacentJsonRecovery = false;

  List<SseEvent> add(String chunk) {
    if (chunk.isEmpty) return const <SseEvent>[];
    var text = chunk;
    if (!_started) {
      _started = true;
      if (text.startsWith('\uFEFF')) {
        text = text.substring(1);
      }
    }
    final events = <SseEvent>[];
    var start = 0;
    if (_pendingCarriageReturn) {
      _finishLine(events);
      _pendingCarriageReturn = false;
      if (text.startsWith('\n')) start = 1;
    }
    // Scan only newly arrived text. A single base64 line can span thousands
    // of network packets; materialize its accumulated prefix only once.
    for (final match in _newlines.allMatches(text, start)) {
      _appendLine(text, start, match.start, events);
      start = match.end;
      if (start == text.length &&
          text.codeUnitAt(match.start) == 13 &&
          match.end - match.start == 1) {
        _pendingCarriageReturn = true;
      } else {
        _finishLine(events);
      }
    }
    if (start < text.length) _appendLine(text, start, text.length, events);
    return events;
  }

  void _appendLine(String text, int start, int end, List<SseEvent> events) {
    final length = _carry.length + end - start;
    if (length > maxEventChars) {
      throw const InlineResponseTooLarge();
    }
    if (_linePrefix.length < 16) {
      _linePrefix += text.substring(
        start,
        (start + 16 - _linePrefix.length).clamp(start, end),
      );
    }
    if (_dataChars != 0 && _linePrefix.startsWith('data:')) {
      final fieldChars = _linePrefix.startsWith('data: ') ? 6 : 5;
      if (_dataChars + 1 + length - fieldChars > maxEventChars) {
        if (!_shouldReleasePendingJsonBefore(_linePrefix)) {
          throw const InlineResponseTooLarge();
        }
        _reportAdjacentJsonRecovery(1);
        events.addAll(_takeEvents());
      }
    }
    _carry.write(text.substring(start, end));
  }

  void _finishLine(List<SseEvent> events) {
    final line = _carry.toString();
    _carry.clear();
    _linePrefix = '';
    _processLine(line, events);
  }

  List<SseEvent> close() {
    final events = <SseEvent>[];
    if (_pendingCarriageReturn || _carry.isNotEmpty) _finishLine(events);
    _pendingCarriageReturn = false;
    events.addAll(_takeEvents());
    return events;
  }

  void _processLine(String line, List<SseEvent> events) {
    if (_shouldReleasePendingJsonBefore(line)) {
      _reportAdjacentJsonRecovery(1);
      events.addAll(_takeEvents());
    }
    _handleLine(line);
    if (_lastLineWasBlank || _shouldReleaseDoneNow()) {
      events.addAll(_takeEvents());
    }
  }

  /// In compatibility mode, one complete JSON record is held as one-line
  /// lookahead. The next non-empty `data:` line proves that appending more
  /// payload would no longer be one JSON object, so release the pending record
  /// before buffering the new line.
  bool _shouldReleasePendingJsonBefore(String line) {
    if (!recoverAdjacentJsonDataRecords ||
        _id != null ||
        _event != null ||
        _retryMillis != null ||
        _dataLines.isEmpty) {
      return false;
    }
    if (!_nonEmptyData.hasMatch(line)) return false;
    return _isStandaloneJsonObjectOrDone(_dataLines.join('\n'));
  }

  bool _shouldReleaseDoneNow() =>
      recoverAdjacentJsonDataRecords &&
      _id == null &&
      _event == null &&
      _retryMillis == null &&
      _dataLines.length == 1 &&
      _dataLines.single == '[DONE]';

  List<SseEvent> _takeEventsBeforeError() {
    final recovered = <SseEvent>[];
    if (_pendingCarriageReturn) {
      _pendingCarriageReturn = false;
      _finishLine(recovered);
    }

    if (!recoverAdjacentJsonDataRecords ||
        _id != null ||
        _event != null ||
        _retryMillis != null ||
        _dataLines.isEmpty ||
        !_isStandaloneJsonObject(_dataLines.join('\n'))) {
      return recovered;
    }
    _reportAdjacentJsonRecovery(1);
    recovered.addAll(_takeEvents());
    return recovered;
  }

  void _handleLine(String line) {
    _lastLineWasBlank = line.isEmpty;
    if (line.isEmpty) return;
    if (line.startsWith(':')) return;

    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    var start = colon < 0 ? line.length : colon + 1;
    if (start < line.length && line.codeUnitAt(start) == 32) start++;
    final value = line.substring(start);

    switch (field) {
      case 'id':
        if (!value.contains('\u0000')) _id = value;
      case 'event':
        _event = value;
      case 'data':
        _dataChars += value.length + (_dataLines.isEmpty ? 0 : 1);
        if (_dataChars > maxEventChars) throw const InlineResponseTooLarge();
        _dataLines.add(value);
      case 'retry':
        _retryMillis = int.tryParse(value);
    }
  }

  List<SseEvent> _takeEvents() {
    if (_id == null &&
        _event == null &&
        _retryMillis == null &&
        _dataLines.isEmpty) {
      return const <SseEvent>[];
    }
    final joinedData = _dataLines.join('\n');
    // A few OpenAI-compatible proxies occasionally omit the blank line
    // between adjacent `data:` records. In the opt-in compatibility mode,
    // recover data-only events when the combined payload is not one JSON
    // object but every physical data line is. This matches the tolerant line
    // parser used before the provider-independent streaming refactor while
    // preserving genuine multiline SSE by default.
    final splitJsonRecords =
        recoverAdjacentJsonDataRecords &&
        _id == null &&
        _event == null &&
        _retryMillis == null &&
        _dataLines.length > 1 &&
        !_isStandaloneJsonObjectOrDone(joinedData) &&
        _dataLines.every(_isStandaloneJsonObjectOrDone);
    final payloads = splitJsonRecords
        ? List<String>.of(_dataLines)
        : <String>[joinedData];
    if (splitJsonRecords) _reportAdjacentJsonRecovery(payloads.length);
    final events = <SseEvent>[
      for (final data in payloads)
        SseEvent(id: _id, event: _event, data: data, retryMillis: _retryMillis),
    ];
    _resetFields();
    return events;
  }

  void _resetFields() {
    _id = null;
    _event = null;
    _retryMillis = null;
    _dataLines.clear();
    _dataChars = 0;
    _lastLineWasBlank = false;
  }

  void _reportAdjacentJsonRecovery(int count) {
    if (_reportedAdjacentJsonRecovery) return;
    _reportedAdjacentJsonRecovery = true;
    final message = 'recoveredAdjacentJsonDataRecords count=$count';
    debugPrint('[SseFramingRecovery] $message');
    FlutterLogger.log(message, tag: 'SseFramingRecovery');
  }
}

// Check adjacent records without slicing a second copy of an image-sized line.
final _nonEmptyData = RegExp(r'^data:\s*\S');

bool _isStandaloneJsonObjectOrDone(String data) {
  if (data == '[DONE]') return true;
  return _isStandaloneJsonObject(data);
}

bool _isStandaloneJsonObject(String data) {
  try {
    final decoded = jsonDecode(data);
    return decoded is Map;
  } catch (_) {
    return false;
  }
}
