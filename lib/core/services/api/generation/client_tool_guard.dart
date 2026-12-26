import 'dart:convert';

import 'package:collection/collection.dart';

import '../response_incomplete_exception.dart';
import '../stream/stream_chunk_emit.dart';

/// Only a complete object is executable. In particular a broken argument
/// string must not opt a tool into its defaults (e.g. list_dir's cwd).
Map<String, dynamic>? parseToolArguments(Object? raw) {
  if (raw is String) {
    try {
      raw = jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }
  return raw is Map<String, dynamic> ? raw : null;
}

Map<String, dynamic> requireToolArguments(Object? raw) =>
    parseToolArguments(raw) ?? (throw ToolCallInterruption.invalidArguments());

/// One detector per response. Provider IDs identify calls, not their intent.
/// Object key order is immaterial, but array order is part of the input.
final class ClientToolGuard {
  static const repeatLimit = 16;
  String? _name;
  Map<String, dynamic>? _arguments;
  int _count = 0;

  bool repeats(String name, Map<String, dynamic> arguments) {
    final same =
        name == _name &&
        const DeepCollectionEquality().equals(arguments, _arguments);
    _name = name;
    _arguments = arguments;
    _count = same ? _count + 1 : 1;
    return _count >= repeatLimit;
  }

  static void checkBatch(List<EmitToolCall> calls) {
    if (calls.length < repeatLimit) return;
    final guard = ClientToolGuard();
    for (final call in calls) {
      if (guard.repeats(call.name, call.arguments)) {
        throw ToolCallInterruption.repeated();
      }
    }
  }
}

/// Cut an OpenAI stream before receiving thousands of calls. Only count
/// contiguous, complete objects once. The ordered batch check still covers
/// interleaved deltas, missing indices and out-of-order completions.
final class StreamedToolGuard {
  var _guard = ClientToolGuard();
  int _last = -1;
  bool repeated = false;

  void observe(int index, String name, String raw) {
    if (repeated ||
        index <= _last ||
        name.isEmpty ||
        !raw.trimRight().endsWith('}')) {
      return;
    }
    final args = parseToolArguments(raw);
    if (args == null) return;
    if (index != _last + 1) _guard = ClientToolGuard();
    _last = index;
    repeated = _guard.repeats(name, args);
  }

  void check() {
    if (repeated) throw ToolCallInterruption.repeated();
  }
}
