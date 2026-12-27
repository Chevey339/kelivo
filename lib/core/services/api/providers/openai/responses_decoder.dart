import 'dart:convert';

import 'package:collection/collection.dart';

import '../../../../models/token_usage.dart';
import '../../../../utils/token_estimator.dart';
import '../../request_tool_declarations.dart';
import '../../generation/client_tool_guard.dart';
import '../../response_incomplete_exception.dart';
import '../../stream/sse_event.dart';
import '../../stream/stream_chunk.dart';
import '../../stream/stream_chunk_decoder.dart';
import '../../stream/stream_chunk_ids.dart';
import 'openai_request_shaping.dart';

import 'responses_image_payload.dart';
export 'responses_image_payload.dart'
    show
        responsesImageFields,
        isResponsesImageGenerationType,
        responsesImageMime;

/// An incomplete item is not executable even if its partial input happens
/// to parse. Some compatible providers send a JSON object directly.
String responsesToolArguments(Map item) {
  if (item['status'] != null && item['status'] != 'completed') return '';
  final raw = item['arguments'];
  return raw is Map ? jsonEncode(raw) : (raw ?? '').toString();
}

class ResponsesFunctionCall {
  ResponsesFunctionCall({
    required this.index,
    required this.callId,
    required this.name,
    this.args = '',
    this.seriesId = '',
  });

  final int index;
  String callId;
  String name;
  String args;

  /// First-seen stream id used by UI chunks, handler, and approval.
  ///
  /// OpenAI may emit an item id (for example `fc_1`) before `call_id`.
  /// [seriesId] stays on that first-seen id; [callId] may later become the
  /// vendor `call_id` for the API transcript.
  String seriesId;

  Map<String, dynamic> get decodedArguments => requireToolArguments(args);

  Map<String, String> toIndexFields() => <String, String>{
    'call_id': callId,
    'name': name,
    'args': args,
    'series_id': seriesId,
  };
}

/// Stateful OpenAI Responses SSE decoder. One instance per HTTP response.
class ResponsesStreamDecoder implements StreamChunkDecoder {
  ResponsesStreamDecoder({
    this.initialUsage,
    this.grokTools,
    String sourceId = 'stream',
  }) : _ids = StreamChunkIds(sourceId);

  final TokenUsage? initialUsage;
  final RequestToolDeclarations? grokTools;
  final StreamChunkIds _ids;
  TokenUsage? _round;

  TokenUsage? get usage => _round?.asSnapshot() ?? initialUsage;

  String? finishReason;
  bool completed = false;
  final completionSize = TokenTextSize();

  final _outputItems = <int, Map<String, dynamic>>{};
  final _pendingOutput = <int>{};
  final _guard = StreamedToolGuard();
  final _toolIndices = <String, int>{};
  bool _invalidToolArguments = false;

  void _rememberOutput(int index, Map item) {
    // Server video reads cannot hand off to a client tool. Drop sampled
    // frame and PCM data as it arrives instead of retaining every segment.
    if (item['execution'] == 'server' &&
        item['type'] == 'video_read_call_output') {
      return;
    }
    _outputItems[index] = item.cast<String, dynamic>();
    _pendingOutput.add(index);
  }

  /// Compact only items delivered by this event, before reading the next one.
  Future<DecodeResult> acceptForReplay(SseEvent event) async {
    final decoded = accept(event);
    _guard.check();
    for (final index in _pendingOutput) {
      _outputItems[index] = await storeResponsesImageFields(
        _outputItems[index]!,
      );
    }
    _pendingOutput.clear();
    return decoded;
  }

  List<Map<String, dynamic>> get outputItems => [
    for (final index in _outputItems.keys.toList()..sort())
      _outputItems[index]!,
  ];
  final List<Map<String, dynamic>> citations = <Map<String, dynamic>>[];
  final Map<int, ResponsesFunctionCall> toolCallsByIndex =
      <int, ResponsesFunctionCall>{};
  final Map<String, ResponsesFunctionCall> toolCallsByKey =
      <String, ResponsesFunctionCall>{};

  final Map<int, String> _toolEventIdsByIndex = <int, String>{};
  final Map<String, String> _toolEventIdsByKey = <String, String>{};
  final Set<String> _openToolIds = <String>{};
  final Set<String> _endedToolIds = <String>{};
  final Map<int, String> _imageIdsByIndex = <int, String>{};
  final Set<String> _openImageIds = <String>{};
  final _imageMimes = <String, String>{};
  final Set<String> _endedImageIds = <String>{};
  final Set<String> _openServerToolIds = <String>{};
  final Set<String> _endedServerToolIds = <String>{};
  final Set<String> _seenCitationUrls = <String>{};
  final Set<String> _openReasoningIds = <String>{};
  final Set<String> _endedReasoningIds = <String>{};
  bool _emittedCitationEvents = false;
  bool _closed = false;

  bool get emittedImageEvents =>
      _openImageIds.isNotEmpty || _endedImageIds.isNotEmpty;
  bool get emittedCitationEvents => _emittedCitationEvents;

  /// Reuses the native search parser for a complete JSON response.
  List<StreamChunk> decodeSearchResults(Map response) {
    final output = response['output'];
    if (output is! List) return const [];
    final chunks = <StreamChunk>[];
    for (final item in output.whereType<Map>()) {
      if (item['type'] == 'web_search_call') {
        chunks.addAll(
          _endServerTool(
            item.cast<String, dynamic>(),
            fallbackStatus: ServerToolStatus.completed,
          ),
        );
      }
    }
    _collectCitations(output);
    _emitCollectedCitations(chunks);
    return chunks;
  }

  bool get hasFunctionCalls =>
      toolCallsByIndex.isNotEmpty || toolCallsByKey.isNotEmpty;

  List<ResponsesFunctionCall> takeFunctionCalls() {
    if (_invalidToolArguments) throw ToolCallInterruption.invalidArguments();
    if (toolCallsByIndex.isNotEmpty) {
      final sorted = toolCallsByIndex.keys.toList()..sort();
      return [
        for (final index in sorted)
          _withSeriesId(toolCallsByIndex[index]!, _toolEventIdsByIndex[index]),
      ];
    }
    var index = 0;
    return [
      for (final entry in toolCallsByKey.entries)
        _withSeriesId(
          ResponsesFunctionCall(
            index: index++,
            callId: entry.key,
            name: entry.value.name,
            args: entry.value.args,
            seriesId: entry.value.seriesId,
          ),
          _toolEventIdsByKey[entry.key],
        ),
    ];
  }

  @override
  DecodeResult accept(SseEvent event) {
    if (_closed || completed) {
      return const DecodeResult(completed: true);
    }
    final data = event.data;
    if (data.isEmpty) return const DecodeResult();
    if (data == '[DONE]') {
      completed = true;
      return DecodeResult(chunks: _closeOpenSeries(), completed: true);
    }

    late final Map<String, dynamic> obj;
    try {
      final decoded = jsonDecode(data);
      if (decoded is! Map) return const DecodeResult();
      obj = decoded.cast<String, dynamic>();
    } catch (error) {
      logDecoderParseError(
        provider: 'responses',
        eventType: event.event ?? 'json',
        error: error,
      );
      return const DecodeResult();
    }

    final chunks = <StreamChunk>[];
    try {
      _parseEvent(obj, chunks);
    } catch (error) {
      logDecoderParseError(
        provider: 'responses',
        eventType: (obj['type'] ?? event.event ?? 'response').toString(),
        error: error,
      );
    }
    return DecodeResult(chunks: chunks, completed: completed);
  }

  @override
  List<StreamChunk> onClosed() {
    if (_closed) return const <StreamChunk>[];
    _closed = true;
    if (completed) return const <StreamChunk>[];
    return _closeOpenSeries();
  }

  /// Text series id for one `message` output item.
  ///
  /// A hosted tool (built-in search) can split one response into several
  /// `message` items. A sticky id merges them all into the first [TextPart],
  /// so the tool card lands after the whole answer instead of between the two
  /// halves it actually interrupted. Keying on `output_index` keeps each item
  /// its own part, and the parts stay in arrival order.
  String _textSeriesId(Map<String, dynamic> obj) =>
      _ids.indexed('text', _readInt(obj['output_index']));

  /// Reasoning series id for one `reasoning` output item. See [_textSeriesId].
  String _reasoningSeriesId(Map<String, dynamic> obj) =>
      _ids.indexed('reasoning', _readInt(obj['output_index']));

  void _parseEvent(Map<String, dynamic> obj, List<StreamChunk> chunks) {
    final type = obj['type'];
    if (type == 'response.output_text.delta') {
      final delta = obj['delta'];
      if (delta is String && delta.isNotEmpty) {
        completionSize.add(delta);
        chunks.add(TextDelta(id: _textSeriesId(obj), text: delta));
      }
      return;
    }
    if (type == 'response.reasoning_summary_text.delta' ||
        type == 'response.reasoning_text.delta') {
      final delta = obj['delta'];
      if (delta is String && delta.isNotEmpty) {
        final id = _reasoningSeriesId(obj);
        chunks.addAll(_startReasoning(id));
        chunks.add(ReasoningDelta(id: id, text: delta));
      }
      return;
    }
    if (type == 'response.output_item.added') {
      final item = obj['item'];
      final idx = (obj['output_index'] ?? 0) as int;
      if (item is Map && item['type'] == 'reasoning') {
        chunks.addAll(_startReasoning(_reasoningSeriesId(obj)));
      } else if (item is Map && (item['type'] ?? '') == 'function_call') {
        final callId = (item['call_id'] ?? '').toString();
        final name = (item['name'] ?? '').toString();
        final raw = item['arguments'];
        final args = raw is Map ? jsonEncode(raw) : (raw ?? '').toString();
        _indexTool(idx, item);
        toolCallsByIndex[idx] = ResponsesFunctionCall(
          index: idx,
          callId: callId,
          name: name,
          args: args,
        );
        final eventId = _toolSeriesId(
          idx,
          vendorId: callId.isNotEmpty ? callId : (item['id'] ?? '').toString(),
        );
        _assignSeriesId(toolCallsByIndex[idx]!, eventId);
        chunks.addAll(_startTool(eventId, name: name, args: args));
      } else if (item is Map && isResponsesImageGenerationType(item['type'])) {
        chunks.addAll(
          _startImage(
            idx,
            itemId: (item['id'] ?? '').toString(),
            format: item['output_format'],
          ),
        );
      } else if (item is Map && _isResponsesServerTool(item['type'])) {
        chunks.addAll(_startServerTool(item.cast<String, dynamic>()));
      }
      return;
    }
    if (type == 'response.image_generation_call.partial_image') {
      final b64 = (obj['partial_image_b64'] ?? '').toString();
      if (b64.isNotEmpty) {
        final idx = (obj['output_index'] ?? 0) as int;
        final imageId = _imageSeriesId(
          idx,
          itemId: (obj['item_id'] ?? '').toString(),
        );
        chunks.addAll(
          _startImage(
            idx,
            itemId: imageId,
            format: obj['output_format'],
            source: b64,
          ),
        );
        chunks.add(ImageSnapshot(id: imageId, data: _rawImageBase64(b64)));
      }
      return;
    }
    if (type == 'response.function_call_arguments.delta' ||
        type == 'response.function_call_arguments.done') {
      final index = obj['output_index'];
      final known = _toolIndices[obj['item_id']];
      final idx = index == null ? known : index as int;
      if (idx == null || (known != null && known != idx)) {
        _invalidToolArguments = true;
        return;
      }
      if (type == 'response.function_call_arguments.done') {
        final entry = toolCallsByIndex[idx];
        if (entry != null) {
          _completeToolArguments(entry, obj, chunks);
          _guard.observe(idx, entry.name, entry.args);
        }
        return;
      }
      final delta = (obj['delta'] ?? '').toString();
      final entry = toolCallsByIndex.putIfAbsent(
        idx,
        () => ResponsesFunctionCall(index: idx, callId: '', name: ''),
      );
      if (delta.isNotEmpty) entry.args += delta;
      final eventId = _toolSeriesId(idx, vendorId: entry.callId);
      _assignSeriesId(entry, eventId);
      if (_openToolIds.add(eventId) && !_endedToolIds.contains(eventId)) {
        chunks.add(ToolCallStart(id: eventId, toolName: entry.name));
      }
      if (delta.isNotEmpty) {
        chunks.add(ToolCallDelta(id: eventId, inputDelta: delta));
      }
      return;
    }
    if (type == 'response.output_item.done') {
      final item = obj['item'];
      final idx =
          (obj['output_index'] ??
                  (item is Map ? _knownToolIndex(item) : null) ??
                  0)
              as int;
      if (item is Map) _rememberOutput(idx, item);
      if (item is Map && item['type'] == 'reasoning') {
        chunks.addAll(_endReasoning(_reasoningSeriesId(obj)));
      } else if (item is Map && (item['type'] ?? '') == 'function_call') {
        _indexTool(idx, item);
        final entry = toolCallsByIndex.putIfAbsent(
          idx,
          () => ResponsesFunctionCall(
            index: idx,
            callId: (item['call_id'] ?? '').toString(),
            name: (item['name'] ?? '').toString(),
          ),
        );
        if (entry.callId.isEmpty) {
          entry.callId = (item['call_id'] ?? '').toString();
        }
        if (entry.name.isEmpty) {
          entry.name = (item['name'] ?? '').toString();
        }
        final eventId = _toolSeriesId(
          idx,
          vendorId: entry.callId.isNotEmpty
              ? entry.callId
              : (item['id'] ?? '').toString(),
        );
        _assignSeriesId(entry, eventId);
        chunks.addAll(_startTool(eventId, name: entry.name));
        _completeToolArguments(entry, item, chunks);
        _guard.observe(idx, entry.name, entry.args);
        chunks.addAll(_endTool(eventId));
      } else if (item is Map && isResponsesImageGenerationType(item['type'])) {
        final source = responsesImageGenerationSource(item);
        final imageId = _imageSeriesId(
          idx,
          itemId: (item['id'] ?? '').toString(),
        );
        chunks.addAll(
          _startImage(
            idx,
            itemId: imageId,
            format: item['output_format'] ?? item['outputFormat'],
            source: source,
          ),
        );
        if (source.isNotEmpty) {
          chunks.add(ImageSnapshot(id: imageId, data: _rawImageBase64(source)));
          chunks.addAll(_endImage(imageId));
        }
      } else if (item is Map && _isResponsesServerTool(item['type'])) {
        chunks.addAll(
          _endServerTool(
            item.cast<String, dynamic>(),
            fallbackStatus: ServerToolStatus.completed,
          ),
        );
      }
      return;
    }
    if (type == 'response.output_text.annotation.added') {
      _emitCitationAnnotation(obj['annotation'], chunks);
      return;
    }
    if (type == 'response.incomplete' || type == 'response.failed') {
      _onTerminal(obj, chunks, failed: true);
      return;
    }
    if (type is String &&
        type.contains('function_call') &&
        type != 'response.function_call_arguments.done') {
      final id = (obj['id'] ?? obj['call_id'] ?? '').toString();
      final name = (obj['name'] ?? obj['function']?['name'] ?? '').toString();
      final argsDelta =
          (obj['arguments'] ?? obj['arguments_delta'] ?? obj['delta'] ?? '')
              .toString();
      if (id.isNotEmpty || name.isNotEmpty) {
        final key = id.isNotEmpty ? id : name;
        final entry = toolCallsByKey.putIfAbsent(
          key,
          () => ResponsesFunctionCall(index: 0, callId: key, name: name),
        );
        if (name.isNotEmpty) entry.name = name;
        if (argsDelta.isNotEmpty) entry.args += argsDelta;
        final eventId = _toolEventIdsByKey.putIfAbsent(
          key,
          () => id.isNotEmpty ? id : _ids.next('tool'),
        );
        _assignSeriesId(entry, eventId);
        chunks.addAll(_startTool(eventId, name: entry.name, args: argsDelta));
      }
      return;
    }
    if (type == 'response.completed') {
      _onTerminal(obj, chunks, failed: false);
      return;
    }

    final output = obj['output'];
    if (output is Map) {
      final content = (output['content'] ?? '').toString();
      if (content.isNotEmpty) {
        completionSize.add(content);
        chunks.add(TextDelta(id: _ids.text(), text: content));
      }
      if (obj['usage'] != null) {
        _round = _mergeUsage(_round, obj['usage']);
        if (usage != null) chunks.add(Usage(usage!));
      }
    }
  }

  // Relays can shorten or reorder the terminal output array. Match its
  // function calls to the stream by provider IDs before using positions.
  int? _knownToolIndex(Map item) =>
      _toolIndices[item['call_id']] ?? _toolIndices[item['id']];

  void _indexTool(int index, Map item) {
    for (final id in [item['id'], item['call_id']]) {
      if (id is String &&
          id.isNotEmpty &&
          (_toolIndices[id] ??= index) != index) {
        _invalidToolArguments = true;
      }
    }
  }

  // A final snapshot may supply an unsent suffix. The card, history and
  // execution must agree. Never overwrite a conflicting streamed argument.
  void _completeToolArguments(
    ResponsesFunctionCall entry,
    Map item,
    List<StreamChunk> chunks,
  ) {
    final id = item['call_id'];
    if ((item['status'] != null && item['status'] != 'completed') ||
        (id is String &&
            id.isNotEmpty &&
            entry.callId.isNotEmpty &&
            id != entry.callId)) {
      _invalidToolArguments = true;
      return;
    }
    if (!item.containsKey('arguments')) return;
    final raw = responsesToolArguments(item);
    if (raw == entry.args) return;
    if (raw.startsWith(entry.args) && !_endedToolIds.contains(entry.seriesId)) {
      chunks.add(
        ToolCallDelta(
          id: entry.seriesId,
          inputDelta: raw.substring(entry.args.length),
        ),
      );
      entry.args = raw;
      return;
    }
    final previous = parseToolArguments(entry.args);
    if (previous == null ||
        !const DeepCollectionEquality().equals(
          previous,
          parseToolArguments(raw),
        )) {
      _invalidToolArguments = true;
    }
  }

  void _onTerminal(
    Map<String, dynamic> obj,
    List<StreamChunk> chunks, {
    required bool failed,
  }) {
    final response = obj['response'];
    finishReason =
        responsesFinishReason(obj) ?? (failed ? 'incomplete' : 'completed');
    if (response is Map) {
      final u = response['usage'];
      if (u != null) {
        _round = _mergeUsage(_round, u);
        if (usage != null) chunks.add(Usage(usage!));
      }
      final output = response['output'];
      if (output is List) {
        final grok = grokTools;
        Set<String>? seen;
        for (var index = 0; index < output.length; index++) {
          final item = output[index];
          if (item is Map) {
            final isCall = item['type'] == 'function_call';
            final slot = isCall ? _knownToolIndex(item) ?? index : index;
            if (grok != null && isCall && !toolCallsByIndex.containsKey(slot)) {
              if (!failed &&
                  (response['status'] == null ||
                      response['status'] == 'completed') &&
                  !_outputItems.containsKey(index) &&
                  toolCallsByKey.isEmpty) {
                // Match the normalized IDs used by the approval and tool
                // handlers, including an earlier streamed item's series ID.
                seen ??= {
                  for (final call in toolCallsByIndex.values) ...[
                    call.callId.trim(),
                    call.seriesId.trim(),
                  ],
                };
                _recoverGrokCall(index, item, grok, seen, chunks);
              }
              continue;
            }
            // Some relays omit output_item.done. A terminal rejection or
            // truncated snapshot must not authorize earlier placeholder args.
            if (!failed && isCall) {
              final entry = toolCallsByIndex[slot];
              if (entry != null) {
                _indexTool(slot, item);
                _completeToolArguments(entry, item, chunks);
              }
            }
            // output_item.done owns the completed reasoning state. Some
            // terminal envelopes omit it or contain only a reduced snapshot.
            if (!_outputItems.containsKey(slot)) _rememberOutput(slot, item);
          }
        }
        try {
          _collectCitations(output);
          _emitCompletedImages(output, chunks);
        } catch (_) {}
        for (final item in outputItems) {
          if (_isResponsesServerTool(item['type']) &&
              !_endedServerToolIds.contains((item['id'] ?? '').toString())) {
            chunks.addAll(
              _endServerTool(
                item,
                fallbackStatus: failed
                    ? ServerToolStatus.failed
                    : ServerToolStatus.completed,
              ),
            );
          }
        }
        _emitCollectedCitations(chunks);
      }
    }
    final status = failed
        ? ServerToolStatus.failed
        : ServerToolStatus.completed;
    chunks.addAll(_closeOpenSeries(serverStatus: status));
    completed = true;
  }

  void _recoverGrokCall(
    int index,
    Map item,
    RequestToolDeclarations tools,
    Set<String> seen,
    List<StreamChunk> chunks,
  ) {
    final id = item['call_id'];
    final name = item['name'];
    final args = item['arguments'];
    if (id is! String ||
        id.isEmpty ||
        id.trim() != id ||
        seen.contains(id) ||
        name is! String ||
        tools.advertisedName(name) == null ||
        args is! String ||
        item['status'] != null && item['status'] != 'completed') {
      return;
    }
    // A truncated argument string must never become an empty-argument call.
    try {
      if (jsonDecode(args) is! Map) return;
    } on FormatException {
      return;
    }
    seen.add(id);
    _rememberOutput(index, item);
    toolCallsByIndex[index] = ResponsesFunctionCall(
      index: index,
      callId: id,
      name: name,
      args: args,
    );
    chunks.addAll(_startTool(id, name: name, args: args));
    chunks.addAll(_endTool(id));
  }

  void _collectCitations(List<dynamic> output) {
    citations.clear();
    var idx = 1;
    final seen = <String>{};
    for (final it in output) {
      if (it is! Map || it['type'] != 'message') continue;
      final content = it['content'];
      if (content is! List) continue;
      for (final block in content) {
        if (block is! Map) continue;
        final anns = block['annotations'];
        if (anns is! List) continue;
        for (final an in anns) {
          if (an is! Map) continue;
          if ((an['type'] ?? '') != 'url_citation') continue;
          final url = (an['url'] ?? '').toString();
          if (url.isEmpty || seen.contains(url)) continue;
          final title = (an['title'] ?? '').toString();
          citations.add(<String, dynamic>{
            'index': idx,
            'url': url,
            if (title.isNotEmpty) 'title': title,
          });
          seen.add(url);
          idx += 1;
        }
      }
    }
  }

  void _emitCompletedImages(List<dynamic> output, List<StreamChunk> chunks) {
    for (var index = 0; index < output.length; index++) {
      final item = output[index];
      if (item is! Map || !isResponsesImageGenerationType(item['type'])) {
        continue;
      }
      final source = responsesImageGenerationSource(item);
      if (source.isEmpty) continue;
      final id = _imageSeriesId(index, itemId: (item['id'] ?? '').toString());
      if (_endedImageIds.contains(id)) continue;
      chunks.addAll(
        _startImage(
          index,
          itemId: id,
          format: item['output_format'] ?? item['outputFormat'],
          source: source,
        ),
      );
      chunks.add(ImageSnapshot(id: id, data: _rawImageBase64(source)));
      chunks.addAll(_endImage(id));
    }
  }

  void _emitCitationAnnotation(dynamic annotation, List<StreamChunk> chunks) {
    if (annotation is! Map) return;
    if ((annotation['type'] ?? '') != 'url_citation') return;
    final url = (annotation['url'] ?? '').toString();
    if (url.isEmpty || _seenCitationUrls.contains(url)) return;
    final title = (annotation['title'] ?? '').toString();
    citations.add(<String, dynamic>{
      'index': citations.length + 1,
      'url': url,
      if (title.isNotEmpty) 'title': title,
    });
    _seenCitationUrls.add(url);
    _emittedCitationEvents = true;
    chunks.add(
      Annotations(<StreamAnnotation>[
        UrlCitationAnnotation(url: url, title: title),
      ], id: _ids.searchSticky()),
    );
  }

  void _emitCollectedCitations(List<StreamChunk> chunks) {
    if (citations.isEmpty || _emittedCitationEvents) return;
    _emittedCitationEvents = true;
    chunks.add(
      Annotations([
        for (final item in citations)
          UrlCitationAnnotation(
            url: (item['url'] ?? '').toString(),
            title: (item['title'] ?? '').toString(),
          ),
      ], id: _ids.searchSticky()),
    );
  }

  String _toolSeriesId(int index, {String vendorId = ''}) {
    final existing = _toolEventIdsByIndex[index];
    if (existing != null) return existing;
    final id = vendorId.isNotEmpty ? vendorId : _ids.next('tool');
    _toolEventIdsByIndex[index] = id;
    return id;
  }

  /// Persist the first-seen stream id. Late vendor `call_id` stays on [callId].
  void _assignSeriesId(ResponsesFunctionCall entry, String eventId) {
    if (entry.seriesId.isEmpty) {
      entry.seriesId = eventId;
    }
  }

  ResponsesFunctionCall _withSeriesId(
    ResponsesFunctionCall call,
    String? eventId,
  ) {
    final fallback = eventId != null && eventId.isNotEmpty
        ? eventId
        : call.callId;
    _assignSeriesId(call, fallback);
    return call;
  }

  List<StreamChunk> _startTool(
    String id, {
    required String name,
    String args = '',
  }) {
    if (_endedToolIds.contains(id)) return const <StreamChunk>[];
    final chunks = <StreamChunk>[];
    if (_openToolIds.add(id)) {
      chunks.add(ToolCallStart(id: id, toolName: name));
    }
    if (args.isNotEmpty) {
      chunks.add(ToolCallDelta(id: id, inputDelta: args));
    }
    return chunks;
  }

  List<StreamChunk> _endTool(String id) {
    _openToolIds.remove(id);
    if (!_endedToolIds.add(id)) return const <StreamChunk>[];
    return <StreamChunk>[ToolCallEnd(id)];
  }

  String _imageSeriesId(int index, {String itemId = ''}) {
    final existing = _imageIdsByIndex[index];
    if (existing != null) return existing;
    final id = itemId.isNotEmpty ? itemId : _ids.next('image');
    _imageIdsByIndex[index] = id;
    return id;
  }

  List<StreamChunk> _startImage(
    int index, {
    String itemId = '',
    dynamic format,
    String? source,
  }) {
    final id = _imageSeriesId(index, itemId: itemId);
    if (_endedImageIds.contains(id)) return const [];
    final declaredMime = source != null && source.startsWith('data:')
        ? mimeTypeFromImageUri(source)
        : null;
    final mime =
        declaredMime ??
        (format is String && format.isNotEmpty
            ? responsesImageMime(format)
            : _imageMimes[id] ?? 'image/png');
    if (!_openImageIds.add(id) && _imageMimes[id] == mime) return const [];
    _imageMimes[id] = mime;
    return [ImageStart(id: id, mimeType: mime)];
  }

  List<StreamChunk> _endImage(String id) {
    _openImageIds.remove(id);
    if (!_endedImageIds.add(id)) return const <StreamChunk>[];
    return <StreamChunk>[ImageEnd(id)];
  }

  List<StreamChunk> _startServerTool(Map<String, dynamic> item) {
    final id = (item['id'] ?? '').toString();
    if (id.isEmpty) return const <StreamChunk>[];
    if (_endedServerToolIds.contains(id) || !_openServerToolIds.add(id)) {
      return const <StreamChunk>[];
    }
    return <StreamChunk>[
      ServerToolStart(
        id: id,
        toolName: _serverToolName((item['type'] ?? '').toString()),
        input: item['action'],
      ),
    ];
  }

  List<StreamChunk> _endServerTool(
    Map<String, dynamic> item, {
    required ServerToolStatus fallbackStatus,
  }) {
    final id = (item['id'] ?? '').toString();
    if (id.isEmpty) return const <StreamChunk>[];
    if (!_openServerToolIds.contains(id) && !_endedServerToolIds.contains(id)) {
      return <StreamChunk>[
        ..._startServerTool(item),
        ..._finishServerTool(id, item, fallbackStatus),
      ];
    }
    return _finishServerTool(id, item, fallbackStatus);
  }

  List<StreamChunk> _finishServerTool(
    String id,
    Map<String, dynamic> item,
    ServerToolStatus fallbackStatus,
  ) {
    _openServerToolIds.remove(id);
    if (!_endedServerToolIds.add(id)) return const <StreamChunk>[];
    return <StreamChunk>[
      ServerToolEnd(
        id: id,
        input: item['action'],
        output: item['output'] ?? item['result'] ?? item['action'],
        status: _serverToolStatus(
          (item['status'] ?? '').toString(),
          fallback: fallbackStatus,
        ),
      ),
    ];
  }

  List<StreamChunk> _startReasoning(String id) {
    if (_endedReasoningIds.contains(id) || !_openReasoningIds.add(id)) {
      return const [];
    }
    return [ReasoningStart(id: id)];
  }

  List<StreamChunk> _endReasoning(String id) {
    if (!_openReasoningIds.remove(id)) return const [];
    _endedReasoningIds.add(id);
    return [ReasoningEnd(id: id)];
  }

  List<StreamChunk> _closeOpenSeries({
    ServerToolStatus serverStatus = ServerToolStatus.completed,
  }) {
    final chunks = <StreamChunk>[];
    for (final id in _openReasoningIds.toList()) {
      chunks.addAll(_endReasoning(id));
    }
    for (final id in _openToolIds.toList()) {
      chunks.addAll(_endTool(id));
    }
    for (final id in _openImageIds.toList()) {
      chunks.addAll(_endImage(id));
    }
    for (final id in _openServerToolIds.toList()) {
      chunks.addAll(
        _finishServerTool(id, <String, dynamic>{'id': id}, serverStatus),
      );
    }
    return chunks;
  }
}

bool _isResponsesServerTool(dynamic type) {
  final value = (type ?? '').toString();
  if (value.isEmpty ||
      value == 'function_call' ||
      value == 'message' ||
      value == 'reasoning' ||
      isResponsesImageGenerationType(value)) {
    return false;
  }
  if (value.contains('search')) return true;
  const excluded = <String>{
    'custom_tool_call',
    'computer_call',
    'local_shell_call',
    'shell_call',
  };
  return value.endsWith('_call') && !excluded.contains(value);
}

String _serverToolName(String type) {
  final local = type.contains(':') ? type.split(':').last : type;
  if (local.contains('web_search') || local == 'search') return 'search_web';
  return local.replaceAll(RegExp(r'_call$'), '');
}

ServerToolStatus _serverToolStatus(
  String raw, {
  required ServerToolStatus fallback,
}) {
  return switch (raw) {
    'failed' || 'incomplete' || 'cancelled' => ServerToolStatus.failed,
    'completed' => ServerToolStatus.completed,
    'in_progress' => ServerToolStatus.inProgress,
    _ => fallback,
  };
}

String _rawImageBase64(String raw) {
  final marker = ';base64,';
  final index = raw.indexOf(marker);
  if (raw.startsWith('data:') && index >= 0) {
    return raw.substring(index + marker.length);
  }
  return raw;
}

/// Image payload of a Responses `image_generation` output item.
///
/// OpenRouter returns `imageUrl` / `imageB64` (bare or wrapped in `{url: ...}`);
/// OpenAI returns base64 in `result`.
String responsesImageGenerationSource(Map<dynamic, dynamic> item) {
  for (final key in responsesImageFields) {
    final raw = item[key];
    final value = raw is Map ? raw['url'] : raw;
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return '';
}

TokenUsage? _mergeUsage(TokenUsage? current, dynamic rawUsage) {
  return mergeOpenAICompatibleUsage(current, rawUsage);
}

int _readInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

/// Preserve terminal status even when a Responses payload contains partial text.
String? responsesFinishReason(Map response) {
  final value = response['response'] is Map
      ? response['response'] as Map
      : response;
  final status = value['status']?.toString();
  if (status == 'incomplete') {
    final details = value['incomplete_details'];
    final reason = details is Map ? details['reason']?.toString() : null;
    return reason == 'max_output_tokens' || reason == 'content_filter'
        ? reason
        : 'incomplete';
  }
  if (status == 'completed' &&
      value['output'] is List &&
      (value['output'] as List).whereType<Map>().any(
        (item) => item['type'] == 'function_call',
      )) {
    return 'tool_calls';
  }
  return status;
}
