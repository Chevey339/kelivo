import 'dart:io';
import 'dart:math';
import '../../../../../utils/inline_image_file.dart';
import 'dart:convert';

import '../../../../models/token_usage.dart';
import '../../../../utils/token_estimator.dart';
import '../../generation/client_tool_guard.dart';
import '../../stream/sse_event.dart';
import '../../stream/stream_chunk.dart';
import '../../stream/stream_chunk_decoder.dart';
import '../../stream/stream_chunk_ids.dart';
import 'openai_request_shaping.dart';
import 'reasoning_details_replay.dart';

/// Stateful OpenAI Chat Completions SSE decoder. One instance per HTTP response.
class ChatCompletionsStreamDecoder implements StreamChunkDecoder {
  ChatCompletionsStreamDecoder({
    this.wantsImageOutput = false,
    this.needsReasoningEcho = false,
    this.retainAssistantContent = true,
    this.allowReasoningSnapshots = true,
    this.initialUsage,
    String sourceId = 'stream',
  }) : _ids = StreamChunkIds(sourceId);

  final bool wantsImageOutput;
  final bool needsReasoningEcho;
  final bool retainAssistantContent;
  final bool allowReasoningSnapshots;
  final TokenUsage? initialUsage;
  final StreamChunkIds _ids;

  TokenUsage? _round;

  TokenUsage? get usage => _round?.asSnapshot() ?? initialUsage;

  String? finishReason;
  final completionSize = TokenTextSize();
  final _reasoningEcho = StringBuffer();
  String get reasoningEcho => _reasoningEcho.toString();
  final _assistantContent = StringBuffer();
  final _guard = StreamedToolGuard();
  String get assistantContent => _assistantContent.toString();

  /// The wire needs the unmodified assistant text only if tools actually ran.
  /// Spill large turns while streaming so Markdown images cannot accumulate
  /// here a second time behind the chat's file-backed preview.
  Stream<StreamChunk> captureToolReplay(Stream<StreamChunk> chunks) async* {
    final small = StringBuffer();
    Directory? dir;
    File? file;
    IOSink? writer;
    StringConversionSink? encoder;
    try {
      await for (final chunk in chunks) {
        if (chunk case TextDelta(:final text)) {
          if (encoder == null &&
              small.length + text.length <= inlineImageBlockSize) {
            small.write(text);
          } else {
            if (encoder == null) {
              dir = await Directory.systemTemp.createTemp(
                'kelivo-tool-replay-',
              );
              file = File.fromUri(dir.uri.resolve('text'));
              writer = file.openWrite();
              encoder = utf8.encoder.startChunkedConversion(writer);
              encoder.add(small.toString());
              small.clear();
            }
            for (final block in inlineImageBlocks(text)) {
              encoder.add(block);
              await writer!.flush();
            }
          }
        }
        if (chunk is ToolCallStart || chunk is ToolCallDelta) _guard.check();
        yield chunk;
      }
      _guard.check();
      if (toolCalls.isNotEmpty) {
        if (file == null) {
          _assistantContent.write(small.toString());
        } else {
          encoder!.close();
          encoder = null;
          await writer!.done;
          _assistantContent.write(
            await file.openRead().transform(utf8.decoder).join(),
          );
        }
      }
    } finally {
      try {
        encoder?.close();
        await writer?.done;
      } finally {
        await dir?.delete(recursive: true);
      }
    }
  }

  final Map<int, Map<String, dynamic>> toolCalls =
      <int, Map<String, dynamic>>{};

  final List<dynamic> _details = <dynamic>[];
  List<Map<String, dynamic>>? _reasoningBlocks;
  final Map<String, Map<String, dynamic>> _citationItems = {};
  final Map<int, String> _toolIdsByIndex = <int, String>{};
  // Vendor id that opened each slot, and the slot a wire index currently maps to.
  final Map<int, String> _vendorIdBySlot = <int, String>{};
  final Map<int, int> _slotByWireIndex = <int, int>{};
  final Set<String> _openToolIds = <String>{};
  final Set<String> _endedToolIds = <String>{};
  bool _snapshotMode = false;
  bool _closed = false;
  bool _completed = false;

  // Keep raw deltas for snapshot detection, but expose complete blocks for
  // persistence and tool continuation. Normalization copies the input maps.
  List<Map<String, dynamic>>? get reasoningDetails =>
      _reasoningBlocks ??= mergeReasoningDetails(_details);

  @override
  DecodeResult accept(SseEvent event) {
    if (_closed || _completed) {
      return const DecodeResult(completed: true);
    }
    final data = event.data;
    if (data.isEmpty) return const DecodeResult();
    if (data == '[DONE]') {
      _completed = true;
      return DecodeResult(chunks: _endOpenTools(), completed: true);
    }

    late final Map<String, dynamic> obj;
    try {
      final decoded = jsonDecode(data);
      if (decoded is! Map) return const DecodeResult();
      obj = decoded.cast<String, dynamic>();
    } catch (error) {
      logDecoderParseError(
        provider: 'chat_completions',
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
        provider: 'chat_completions',
        eventType: event.event ?? 'chat.completion.chunk',
        error: error,
      );
    }
    return DecodeResult(chunks: chunks, completed: _completed);
  }

  @override
  List<StreamChunk> onClosed() {
    if (_closed) return const <StreamChunk>[];
    _closed = true;
    if (_completed) return const <StreamChunk>[];
    return _endOpenTools();
  }

  void _parseEvent(Map<String, dynamic> obj, List<StreamChunk> chunks) {
    final toolChunks = <StreamChunk>[];
    var content = '';
    String? reasoning;
    final pendingImages = <dynamic>[];
    final choices = obj['choices'];
    if (choices is List && choices.isNotEmpty) {
      final c0 = choices[0];
      if (c0 is Map) {
        final fr = c0['finish_reason'];
        finishReason = fr is String ? fr : null;
        final message = c0['message'];
        final delta = c0['delta'];
        if (delta is Map) {
          final deltaContent = _extractDeltaText(delta);
          if (deltaContent.isNotEmpty) {
            content += deltaContent;
            completionSize.add(deltaContent);
          }
          final rc = delta['reasoning_content'] ?? delta['reasoning'];
          if (rc is String && rc.isNotEmpty) {
            reasoning = rc;
            if (needsReasoningEcho) _reasoningEcho.write(rc);
          }
          final rdDelta = delta['reasoning_details'];
          if (rdDelta is List && rdDelta.isNotEmpty) {
            _addReasoningDetails(rdDelta);
          }
          if (wantsImageOutput) {
            pendingImages.addAll(_imageItems(delta));
          }
          _accumulateToolCalls(delta['tool_calls'], toolChunks);
        }
        if (message is Map) {
          final rdMsg = message['reasoning_details'];
          if (rdMsg is List && rdMsg.isNotEmpty) {
            _addReasoningDetails(rdMsg);
          }
          final rcMsg = message['reasoning_content'] ?? message['reasoning'];
          if (rcMsg is String && rcMsg.isNotEmpty) {
            if (needsReasoningEcho) _reasoningEcho.write(rcMsg);
            reasoning ??= rcMsg;
          }
          if (message['content'] != null) {
            final messageContent = _messageText(message['content']);
            if (messageContent.isNotEmpty) {
              content += messageContent;
              completionSize.add(messageContent);
            }
            if (wantsImageOutput && message['content'] is List) {
              pendingImages.addAll([
                for (final it in message['content'] as List)
                  if (it is Map &&
                      (it['type'] == 'image_url' || it['type'] == 'image'))
                    it,
              ]);
            }
          }
          if (delta is! Map || delta['tool_calls'] == null) {
            _ingestCompleteToolCalls(message['tool_calls'], toolChunks);
          }
        }
      }
    }

    final rootToolCalls = obj['tool_calls'];
    if (rootToolCalls is List) {
      for (final t in rootToolCalls) {
        if (t is! Map) continue;
        final id = (t['id'] ?? '').toString();
        final type = (t['type'] ?? 'function').toString();
        if (type != 'function') continue;
        final func = t['function'];
        if (func is! Map) continue;
        final name = (func['name'] ?? '').toString();
        final argsStr = func['arguments'] is Map
            ? jsonEncode(func['arguments'])
            : (func['arguments'] ?? '').toString();
        if (name.isEmpty) continue;
        final idx = toolCalls.length;
        final eventId = _toolSeriesId(idx, vendorId: id);
        final extraContent = _extraContentOf(t);
        final entry = toolCalls.putIfAbsent(
          idx,
          () => <String, dynamic>{'id': '', 'name': '', 'args': ''},
        );
        _assignToolIds(entry, eventId: eventId, vendorId: id);
        entry['name'] = name;
        entry['args'] = argsStr;
        _guard.observe(idx, name, argsStr);
        if (extraContent != null) {
          entry['extra_content'] = extraContent;
        }
        toolChunks.addAll(
          _emitCompleteToolCall(
            eventId,
            name: name,
            args: argsStr,
            metadata: _metadataForExtraContent(extraContent),
          ),
        );
        if (_guard.repeated) break;
      }
      if (rootToolCalls.isNotEmpty) {
        finishReason = 'tool_calls';
      }
    }

    if (obj.containsKey('usage')) {
      _round = _mergeUsage(_round, obj['usage']);
    }

    chunks.addAll(decodeCitations(obj));

    if (reasoning != null && reasoning.isNotEmpty) {
      chunks.add(ReasoningDelta(id: _ids.reasoning(), text: reasoning));
    }
    if (content.isNotEmpty) {
      if (retainAssistantContent) _assistantContent.write(content);
      chunks.add(TextDelta(id: _ids.text(), text: content));
    }
    if (pendingImages.isNotEmpty) {
      chunks.addAll(_emitImages(pendingImages));
    }
    // A complete-message SSE event may carry thinking, text and calls together.
    // Preserve the same order as separate deltas when persisting its parts.
    chunks.addAll(toolChunks);
    if (finishReason == 'tool_calls') {
      chunks.addAll(_endOpenTools());
    }
  }

  /// Source annotations are also returned by non-streaming completions.
  List<StreamChunk> decodeCitations(Map<String, dynamic> obj) {
    final raw = <dynamic>[
      if (obj['citations'] is List) ...obj['citations'] as List,
    ];
    final choices = obj['choices'];
    if (choices is List && choices.isNotEmpty && choices.first is Map) {
      final choice = choices.first as Map;
      for (final message in [choice['message'], choice['delta']]) {
        if (message is Map && message['annotations'] is List) {
          raw.addAll(
            (message['annotations'] as List).where((annotation) {
              return annotation is Map && annotation['type'] == 'url_citation';
            }),
          );
        }
      }
    }
    var changed = false;
    for (final citation in raw) {
      final details = citation is Map
          ? (citation['url_citation'] is Map
                ? citation['url_citation'] as Map
                : citation)
          : null;
      final url = (details?['url'] ?? (citation is String ? citation : ''))
          .toString();
      if (url.isEmpty) continue;
      final previous = _citationItems[url];
      final rawTitle = (details?['title'] ?? '').toString();
      final title = rawTitle.isEmpty
          ? (previous?['title'] ?? url).toString()
          : rawTitle;
      if (previous != null && previous['title'] == title) continue;
      _citationItems[url] = {
        'index': previous?['index'] ?? _citationItems.length + 1,
        'url': url,
        'title': title,
      };
      changed = true;
    }
    if (!changed) return const [];
    final id = _ids.searchSticky();
    return [
      ServerToolStart(id: id, toolName: 'search_web'),
      ServerToolEnd(id: id, output: {'items': _citationItems.values.toList()}),
    ];
  }

  /// Some compatible streams (Gemini) send every parallel call with the same
  /// index (or none) and a distinct id. A new id on an occupied slot starts a
  /// new call; id-less fragments keep following the latest slot of that index.
  int _slotForWireIndex(int wireIdx, String vendorId) {
    var slot = _slotByWireIndex[wireIdx] ?? wireIdx;
    final opened = _vendorIdBySlot[slot];
    if (vendorId.isNotEmpty) {
      if (opened != null && opened != vendorId) {
        slot =
            toolCalls.keys.followedBy(_vendorIdBySlot.keys).fold<int>(0, max) +
            1;
      }
      _vendorIdBySlot[slot] = vendorId;
    }
    _slotByWireIndex[wireIdx] = slot;
    return slot;
  }

  void _accumulateToolCalls(dynamic raw, List<StreamChunk> chunks) {
    if (raw is! List) return;
    for (final t in raw) {
      if (t is! Map) continue;
      final wireIdx = _resolveToolCallIndex(t, fallback: 0);
      if (wireIdx == null) continue;
      final rawVendorId = t['id'];
      final vendorId = rawVendorId is String ? rawVendorId.trim() : '';
      final idx = _slotForWireIndex(wireIdx, vendorId);
      final func = t['function'];
      final rawName = func is Map ? func['name'] : null;
      final name = rawName is String ? rawName : null;
      final rawArgs = func is Map ? func['arguments'] : null;
      final argsDelta = rawArgs is Map
          ? jsonEncode(rawArgs)
          : rawArgs is String
          ? rawArgs
          : null;
      final extraContent = _extraContentOf(t);
      if (vendorId.isEmpty &&
          (name == null || name.isEmpty) &&
          (argsDelta == null || argsDelta.isEmpty) &&
          extraContent == null) {
        continue;
      }
      final firstSeen = !toolCalls.containsKey(idx);
      final entry = toolCalls.putIfAbsent(
        idx,
        () => <String, dynamic>{'id': '', 'name': '', 'args': ''},
      );
      final eventId = _toolSeriesId(idx, vendorId: vendorId);
      _assignToolIds(entry, eventId: eventId, vendorId: vendorId);
      final hadName = (entry['name'] ?? '').toString().isNotEmpty;
      if (name != null && name.isNotEmpty) entry['name'] = name;
      if (argsDelta != null && argsDelta.isNotEmpty) {
        entry['args'] = '${entry['args'] ?? ''}$argsDelta';
      }
      _guard.observe(idx, entry['name'] as String, entry['args'] as String);
      final firstExtra = extraContent != null && entry['extra_content'] == null;
      if (firstExtra) {
        entry['extra_content'] = extraContent;
      }
      final metadata = firstExtra
          ? _metadataForExtraContent(extraContent)
          : null;
      if (_openToolIds.add(eventId) && !_endedToolIds.contains(eventId)) {
        chunks.add(
          ToolCallStart(
            id: eventId,
            toolName: (entry['name'] ?? name ?? '').toString(),
            metadata: metadata,
          ),
        );
      } else if (!firstSeen && !hadName && name != null && name.isNotEmpty) {
        chunks.add(
          ToolCallDelta(id: eventId, toolNameDelta: name, metadata: metadata),
        );
      } else if (metadata != null) {
        chunks.add(ToolCallDelta(id: eventId, metadata: metadata));
      }
      if (argsDelta != null && argsDelta.isNotEmpty) {
        chunks.add(ToolCallDelta(id: eventId, inputDelta: argsDelta));
      }
      if (_guard.repeated) return;
    }
  }

  void _ingestCompleteToolCalls(dynamic raw, List<StreamChunk> chunks) {
    if (raw is! List) return;
    final reservedExplicitIndexes = <int>{};
    for (final item in raw) {
      if (item is! Map || !item.containsKey('index') || item['index'] == null) {
        continue;
      }
      final index = _resolveToolCallIndex(item, fallback: 0);
      if (index != null) reservedExplicitIndexes.add(index);
    }
    for (final t in raw) {
      if (t is! Map) continue;
      var fallbackIndex = toolCalls.length;
      while (toolCalls.containsKey(fallbackIndex) ||
          reservedExplicitIndexes.contains(fallbackIndex)) {
        fallbackIndex++;
      }
      final idx = _resolveToolCallIndex(t, fallback: fallbackIndex);
      if (idx == null) continue;
      final id = (t['id'] ?? '').toString();
      final func = t['function'];
      if (func is! Map) continue;
      final name = (func['name'] ?? '').toString();
      final argsStr = func['arguments'] is Map
          ? jsonEncode(func['arguments'])
          : (func['arguments'] ?? '').toString();
      if (name.isEmpty) continue;
      final eventId = _toolSeriesId(idx, vendorId: id);
      final extraContent = _extraContentOf(t);
      final entry = toolCalls.putIfAbsent(
        idx,
        () => <String, dynamic>{'id': '', 'name': '', 'args': ''},
      );
      _assignToolIds(entry, eventId: eventId, vendorId: id);
      entry['name'] = name;
      entry['args'] = argsStr;
      _guard.observe(idx, name, argsStr);
      if (extraContent != null) {
        entry['extra_content'] = extraContent;
      }
      chunks.addAll(
        _emitCompleteToolCall(
          eventId,
          name: name,
          args: argsStr,
          metadata: _metadataForExtraContent(extraContent),
        ),
      );
      if (_guard.repeated) break;
    }
    if (raw.isNotEmpty) {
      finishReason ??= 'tool_calls';
    }
  }

  String _toolSeriesId(int index, {String vendorId = ''}) {
    final existing = _toolIdsByIndex[index];
    if (existing != null) return existing;
    final id = vendorId.isNotEmpty ? vendorId : _ids.next('tool');
    _toolIdsByIndex[index] = id;
    return id;
  }

  /// Persist the first-seen stream id as [series_id] and the vendor id as [id].
  ///
  /// OpenAI-compatible streams may emit a tool fragment before the vendor
  /// `call_*` id arrives. UI chunks already use the first-seen series id; the
  /// handler must use that same id so approval matching cannot desync. The
  /// vendor id is still stored for the API transcript.
  void _assignToolIds(
    Map<String, dynamic> entry, {
    required String eventId,
    required String vendorId,
  }) {
    if ((entry['series_id'] ?? '').toString().isEmpty) {
      entry['series_id'] = eventId;
    }
    if (vendorId.isNotEmpty) {
      entry['id'] = vendorId;
    } else if ((entry['id'] ?? '').toString().isEmpty) {
      entry['id'] = eventId;
    }
  }

  List<StreamChunk> _emitCompleteToolCall(
    String id, {
    required String name,
    required String args,
    Map<String, dynamic>? metadata,
  }) {
    if (_endedToolIds.contains(id)) return const <StreamChunk>[];
    final chunks = <StreamChunk>[];
    if (_openToolIds.add(id)) {
      chunks.add(ToolCallStart(id: id, toolName: name, metadata: metadata));
    } else if (metadata != null && metadata.isNotEmpty) {
      chunks.add(ToolCallDelta(id: id, metadata: metadata));
    }
    if (args.isNotEmpty) {
      chunks.add(ToolCallDelta(id: id, inputDelta: args));
    }
    chunks.addAll(_endTool(id));
    return chunks;
  }

  List<StreamChunk> _endTool(String id) {
    _openToolIds.remove(id);
    if (!_endedToolIds.add(id)) return const <StreamChunk>[];
    return <StreamChunk>[ToolCallEnd(id)];
  }

  List<StreamChunk> _emitImages(List<dynamic> imageItems) {
    final chunks = <StreamChunk>[];
    for (final it in imageItems) {
      if (it is! Map) continue;
      final iu = it['image_url'];
      String? url;
      if (iu is String) {
        url = iu;
      } else if (iu is Map) {
        final u2 = iu['url'];
        if (u2 is String) url = u2;
      }
      if (url == null || url.isEmpty) continue;
      final mime = mimeTypeFromImageUri(url) ?? 'image/png';
      final uri = completeRenderableImageUri(url, mimeType: mime);
      final id = _ids.next('image');
      chunks.add(ImageStart(id: id, mimeType: mime));
      chunks.add(ImageSnapshot(id: id, data: uri));
      chunks.add(ImageEnd(id));
    }
    return chunks;
  }

  List<StreamChunk> _endOpenTools() {
    if (_openToolIds.isEmpty) return const <StreamChunk>[];
    final chunks = <StreamChunk>[];
    for (final id in _openToolIds.toList()) {
      chunks.addAll(_endTool(id));
    }
    return chunks;
  }

  void _addReasoningDetails(List<dynamic> incoming) {
    if (incoming.isEmpty) return;
    _reasoningBlocks = null;
    if (_details.isEmpty) {
      _details.addAll(incoming);
      return;
    }
    final prefixMatches =
        allowReasoningSnapshots && _hasCurrentAsPrefix(incoming);
    if (prefixMatches && incoming.length > _details.length) {
      _snapshotMode = true;
      _details
        ..clear()
        ..addAll(incoming);
      return;
    }
    if (_snapshotMode && prefixMatches) return;
    _details.addAll(incoming);
  }

  bool _hasCurrentAsPrefix(List<dynamic> incoming) {
    if (incoming.length < _details.length) return false;
    for (var i = 0; i < _details.length; i++) {
      if (jsonEncode(_details[i]) != jsonEncode(incoming[i])) return false;
    }
    return true;
  }
}

String _extractDeltaText(Map? delta) {
  if (delta == null) return '';
  final deltaType = (delta['type'] ?? '').toString();
  if (deltaType == 'response.audio.delta') return '';
  final content = delta['content'];
  if (content is String) return content;
  if (content is List) {
    final buffer = StringBuffer();
    for (final item in content) {
      if (item is! Map) continue;
      final text = (item['text'] ?? item['delta'] ?? '').toString();
      final type = (item['type'] ?? '').toString();
      if (text.isEmpty) continue;
      if (type.isEmpty || type == 'text') buffer.write(text);
    }
    return buffer.toString();
  }
  return '';
}

String _messageText(dynamic mc) {
  if (mc is String) return mc;
  if (mc is List) {
    final sb = StringBuffer();
    for (final it in mc) {
      if (it is! Map) continue;
      final rawText = it['text'];
      final t = rawText is String ? rawText : '';
      if (t.isNotEmpty && (it['type'] == null || it['type'] == 'text')) {
        sb.write(t);
      }
    }
    return sb.toString();
  }
  return (mc ?? '').toString();
}

int? _resolveToolCallIndex(Map toolCall, {required int fallback}) {
  final value = toolCall['index'];
  if (!toolCall.containsKey('index') || value == null) return fallback;

  int? parsed;
  if (value is int) {
    parsed = value;
  } else if (value is num &&
      value.isFinite &&
      value == value.truncateToDouble()) {
    parsed = value.toInt();
  } else if (value is String) {
    parsed = int.tryParse(value);
  }
  return parsed != null && parsed >= 0 ? parsed : null;
}

List<dynamic> _imageItems(Map delta) {
  final imageItems = <dynamic>[];
  final imgs = delta['images'];
  if (imgs is List) imageItems.addAll(imgs);
  final dc = delta['content'];
  if (dc is List) {
    for (final it in dc) {
      if (it is Map && (it['type'] == 'image_url' || it['type'] == 'image')) {
        imageItems.add(it);
      }
    }
  }
  final singleImage = delta['image_url'];
  if (singleImage is Map || singleImage is String) {
    imageItems.add(<String, dynamic>{
      'type': 'image_url',
      'image_url': singleImage,
    });
  }
  return imageItems;
}

TokenUsage? _mergeUsage(TokenUsage? current, dynamic rawUsage) {
  return mergeOpenAICompatibleUsage(current, rawUsage);
}

Map<String, dynamic>? _extraContentOf(Map toolCall) {
  final extra = toolCall['extra_content'];
  if (extra is! Map || extra.isEmpty) return null;
  return extra.map((key, value) => MapEntry(key.toString(), value));
}

Map<String, dynamic>? _metadataForExtraContent(Map<String, dynamic>? extra) {
  if (extra == null) return null;
  return <String, dynamic>{
    'google': <String, dynamic>{'extra_content': extra},
  };
}
