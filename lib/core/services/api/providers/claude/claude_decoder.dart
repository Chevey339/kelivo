import 'dart:convert';

import '../../../../../utils/utf16_safe_cut.dart';
import '../../../../../utils/mcp_structured_image.dart';

import '../../../../models/token_usage.dart';
import '../../generation/client_tool_guard.dart';
import '../../stream/sse_event.dart';
import '../../stream/stream_chunk.dart';
import '../../stream/stream_chunk_decoder.dart';
import '../../stream/stream_chunk_ids.dart';
import 'claude_container.dart';
import 'kimi_search.dart';

/// Stateful Claude Messages SSE decoder. One instance per HTTP response.
class ClaudeStreamDecoder implements StreamChunkDecoder {
  ClaudeStreamDecoder({
    this.kimiCode = false,
    this.skipRedactedThinkingBlocks = false,
    this.initialUsage,
    this.serverToolNames = const <String>{},
    this.decodeToolName,
    String sourceId = 'stream',
  }) : _ids = StreamChunkIds(sourceId);

  final bool skipRedactedThinkingBlocks;
  final bool kimiCode;
  final TokenUsage? initialUsage;

  /// Tool names this request declared as Anthropic-hosted server tools.
  final Set<String> serverToolNames;
  final String Function(String name)? decodeToolName;
  final StreamChunkIds _ids;

  final List<Map<String, dynamic>> assistantBlocks = <Map<String, dynamic>>[];
  final Map<String, ClaudeClientTool> clientTools =
      <String, ClaudeClientTool>{};
  final Map<String, ClientToolResult> toolResults = {};

  TokenUsage? _round;
  final Map<String, dynamic> _roundUsageFields = {};

  TokenUsage? get usage => _round?.asSnapshot() ?? initialUsage;

  String? lastStopReason;
  String? messageId;

  /// The container this response ran in, once the API names it.
  ///
  /// Files and REPL state live in the container, so a follow-up round that
  /// does not send this id back starts from an empty one.
  ClaudeContainerRef? container;
  bool messageStopped = false;

  final Map<int, String> _clientIndexToId = <int, String>{};
  final Map<int, String> _serverIndexToId = <int, String>{};
  final Map<String, StringBuffer> _serverArgs = <String, StringBuffer>{};

  /// Each `server_tool_use` block already appended to [assistantBlocks], so its
  /// streamed input can be filled in once the block closes.
  final Map<String, Map<String, dynamic>> _serverBlocks =
      <String, Map<String, dynamic>>{};
  final Map<String, String> _serverToolNames = <String, String>{};
  final Set<String> _serverToolStarted = <String>{};
  final Set<String> _serverToolEnded = <String>{};
  final Set<String> _clientToolEnded = <String>{};
  final Map<int, int> _thinkingBlockIndex = <int, int>{};
  final Map<int, StringBuffer> _thinkingText = <int, StringBuffer>{};
  final Map<int, StringBuffer> _thinkingSig = <int, StringBuffer>{};
  final Map<int, int> _redactedBlockIndex = <int, int>{};
  final Map<int, StringBuffer> _redactedData = <int, StringBuffer>{};
  final StringBuffer _textBuf = StringBuffer();
  String? _pendingKimiTextId;
  late final _kimiSearches = <String>{};
  final List<Map<String, dynamic>> _citationItems = <Map<String, dynamic>>[];
  bool _closed = false;

  bool isClientTool(String id) => clientTools.containsKey(id);

  void recordToolResult(String id, ClientToolResult result) {
    toolResults[id] = result;
  }

  /// Surfaces hosted calls from a complete non-streaming response.
  ///
  /// The request path already parsed [blocks] for continuation. Keeping the
  /// card mapping here makes streaming and non-streaming responses use the
  /// same display names, output clipping, and error handling.
  List<StreamChunk> decodeCompleteServerTools(
    List<Map<String, dynamic>> blocks,
  ) {
    assistantBlocks.addAll(blocks);
    final chunks = <StreamChunk>[];
    for (final block in blocks) {
      final type = (block['type'] ?? '').toString();
      if (type == 'server_tool_use') {
        final id = (block['id'] ?? '').toString();
        final name = (block['name'] ?? '').toString();
        final display = _serverToolDisplayName(name);
        if (id.isEmpty || display == null) continue;
        final args =
            (block['input'] as Map?)?.cast<String, dynamic>() ??
            const <String, dynamic>{};
        _serverArgs[id] = StringBuffer(jsonEncode(args));
        _serverToolNames[id] = display;
        if (kimiCode && name == 'web_search') {
          _kimiSearches.add(id);
          if (!hasKimiQuery(args)) continue;
        }
        if (_serverToolStarted.add(id)) {
          chunks.add(ServerToolStart(id: id, toolName: display, input: args));
        }
        continue;
      }
      if (!type.endsWith('_tool_result')) continue;
      final name = type.substring(0, type.length - '_tool_result'.length);
      if (name == 'web_search') {
        chunks.addAll(_webSearchResult(block));
      } else if (_serverToolDisplayName(name) != null) {
        chunks.addAll(_serverToolResult(block, name));
      }
    }
    return chunks;
  }

  @override
  DecodeResult accept(SseEvent event) {
    if (_closed || messageStopped) {
      return const DecodeResult(completed: true);
    }
    final data = event.data;
    if (data.isEmpty) return const DecodeResult();
    if (data == '[DONE]') {
      messageStopped = true;
      return DecodeResult(chunks: _finishKimiText(), completed: true);
    }

    late final Map<String, dynamic> obj;
    try {
      final decoded = jsonDecode(data);
      if (decoded is! Map) return const DecodeResult();
      obj = decoded.cast<String, dynamic>();
    } catch (error) {
      logDecoderParseError(
        provider: 'claude',
        eventType: event.event ?? 'json',
        error: error,
      );
      return const DecodeResult();
    }

    final type = (obj['type'] ?? event.event ?? '').toString();
    final chunks = <StreamChunk>[];

    try {
      switch (type) {
        case 'content_block_start':
          chunks.addAll(_onBlockStart(obj));
        case 'content_block_delta':
          chunks.addAll(_onBlockDelta(obj));
        case 'content_block_stop':
          chunks.addAll(_onBlockStop(obj));
        case 'message_start':
          if (obj['message'] case {'id': final String id}) messageId = id;
          chunks.addAll(_onMessageDelta(obj));
        case 'message_delta':
          chunks.addAll(_onMessageDelta(obj));
        case 'message_stop':
          chunks.addAll(_finishKimiText());
          _flushTextBlock();
          chunks.addAll(_flushCitations());
          messageStopped = true;
          return DecodeResult(chunks: chunks, completed: true);
      }
    } catch (error) {
      logDecoderParseError(provider: 'claude', eventType: type, error: error);
    }

    return DecodeResult(chunks: chunks, completed: messageStopped);
  }

  @override
  List<StreamChunk> onClosed() {
    if (_closed) return const <StreamChunk>[];
    _closed = true;
    final pending = _finishKimiText();
    _flushTextBlock();
    return <StreamChunk>[
      ...pending,
      ..._flushCitations(),
      ..._closeOpenClientTools(),
      ..._closeOpenServerTools(),
    ];
  }

  List<StreamChunk> _finishKimiText([Map? next]) {
    final id = _pendingKimiTextId;
    _pendingKimiTextId = null;
    if (id == null || _textBuf.isEmpty) return const [];
    final text = _textBuf.toString();
    if (takeKimiSearchStatus(text, next)) {
      _textBuf.clear();
      return const [];
    }
    return [TextDelta(id: id, text: text)];
  }

  List<StreamChunk> _onBlockStart(Map<String, dynamic> obj) {
    final cb = obj['content_block'];
    if (cb is! Map) return const <StreamChunk>[];
    final block = cb.cast<String, dynamic>();
    var kind = (block['type'] ?? '').toString();
    // Some Claude-compatible relays run a declared server tool upstream but
    // label its block `tool_use`. Executing that as a client tool answers with
    // an empty result, so keep it on the server-tool path.
    if (kind == 'tool_use' &&
        serverToolNames.contains((block['name'] ?? '').toString())) {
      kind = 'server_tool_use';
    }
    final idx = _parseIndex(obj['index']);
    final chunks = <StreamChunk>[];
    if (kimiCode) {
      chunks.addAll(_finishKimiText(block));
      _flushTextBlock();
    }

    if (kind == 'thinking') {
      _flushTextBlock();
      if (idx != null) {
        assistantBlocks.add({
          'type': 'thinking',
          'thinking': '',
          'signature': block['signature'] is String ? block['signature'] : '',
        });
        _thinkingBlockIndex[idx] = assistantBlocks.length - 1;
        _thinkingText[idx] = StringBuffer();
        _thinkingSig.remove(idx);
        chunks.add(ReasoningStart(id: _ids.indexed('thinking', idx)));
      }
    } else if (kind == 'redacted_thinking') {
      _flushTextBlock();
      if (!skipRedactedThinkingBlocks && idx != null) {
        assistantBlocks.add({'type': 'redacted_thinking', 'data': ''});
        _redactedBlockIndex[idx] = assistantBlocks.length - 1;
        _redactedData[idx] = StringBuffer();
        chunks.add(ReasoningStart(id: _ids.indexed('redacted', idx)));
      }
    } else if (kind == 'tool_use') {
      _flushTextBlock();
      final id = (block['id'] ?? '').toString();
      final rawName = (block['name'] ?? '').toString();
      final name = decodeToolName?.call(rawName) ?? rawName;
      if (id.isNotEmpty) {
        clientTools.putIfAbsent(
          id,
          () => ClaudeClientTool(
            id: id,
            name: name,
            initialInput: block['input'],
          ),
        );
        assistantBlocks.add({
          'type': 'tool_use',
          'id': id,
          'name': name,
          'input': <String, dynamic>{},
        });
        if (idx != null) _clientIndexToId[idx] = id;
        chunks.add(ToolCallStart(id: id, toolName: name));
      }
    } else if (kind == 'server_tool_use') {
      _flushTextBlock();
      final id = (block['id'] ?? '').toString();
      final name = (block['name'] ?? '').toString();
      if (id.isNotEmpty && idx != null) {
        _serverIndexToId[idx] = id;
        _serverArgs[id] = StringBuffer();
      }
      if (id.isNotEmpty) {
        // Server tools have to be replayed as the blocks the API sent, not as
        // client tool calls: results only decrypt when their original block
        // comes back intact, and an unrun one only runs if it comes back at
        // all. Whether they may be sent is the request side's call.
        final serverBlock = <String, dynamic>{
          'type': 'server_tool_use',
          'id': id,
          'name': name,
          'input': <String, dynamic>{},
          if (block['caller'] != null) 'caller': block['caller'],
        };
        assistantBlocks.add(serverBlock);
        _serverBlocks[id] = serverBlock;
      }
      final display = _serverToolDisplayName(name);
      if (id.isNotEmpty && display != null) {
        _serverToolNames[id] = display;
        if (kimiCode && name == 'web_search') {
          // Wait for a query or actual results before opening a search card.
          _kimiSearches.add(id);
          if (block['input'] is Map) {
            _serverBlocks[id]!['input'] = block['input'];
          }
          return chunks;
        }
        _serverToolStarted.add(id);
        chunks.add(ServerToolStart(id: id, toolName: display));
        chunks.add(ToolCallStart(id: id, toolName: display));
      }
    } else if (kind.endsWith('_tool_result')) {
      _flushTextBlock();
      assistantBlocks.add(Map<String, dynamic>.from(block));
      // Result blocks are named `<tool>_tool_result`, so the display-name
      // allowlist decides which ones we surface; web search keeps its own
      // citation-aware mapping.
      final name = kind.substring(0, kind.length - '_tool_result'.length);
      if (name == 'web_search') {
        chunks.addAll(_webSearchResult(block));
      } else if (_serverToolDisplayName(name) != null) {
        chunks.addAll(_serverToolResult(block, name));
      }
    } else if (kind == 'text') {
      if (idx != null) {
        final id = _ids.indexed('text', idx);
        chunks.add(TextStart(id));
        if (kimiCode) _pendingKimiTextId = id;
      }
    }
    return chunks;
  }

  List<StreamChunk> _onBlockDelta(Map<String, dynamic> obj) {
    final delta = obj['delta'];
    if (delta is! Map) return const <StreamChunk>[];
    final d = delta.cast<String, dynamic>();
    final kind = (d['type'] ?? '').toString();
    final idx = _parseIndex(obj['index']);
    final chunks = <StreamChunk>[];

    if (kind == 'text_delta') {
      final content = d['text'];
      if (content is String && content.isNotEmpty) {
        _textBuf.write(content);
        if (_pendingKimiTextId case final id?) {
          if (isKimiSearchStatusCandidate(_textBuf, content.length)) {
            return chunks;
          }
          _pendingKimiTextId = null;
          chunks.add(TextDelta(id: id, text: _textBuf.toString()));
          return chunks;
        }
        chunks.add(
          TextDelta(
            id: idx == null ? _ids.text() : _ids.indexed('text', idx),
            text: content,
          ),
        );
      }
    } else if (kind == 'thinking_delta') {
      final thinking = (d['thinking'] ?? d['text'] ?? '').toString();
      if (thinking.isNotEmpty) {
        chunks.add(
          ReasoningDelta(
            id: idx == null ? _ids.reasoning() : _ids.indexed('thinking', idx),
            text: thinking,
          ),
        );
        if (idx != null) _thinkingText[idx]?.write(thinking);
      }
    } else if (kind == 'signature_delta') {
      final sig = (d['signature'] ?? '').toString();
      if (idx != null && _thinkingBlockIndex.containsKey(idx)) {
        // The first native delta replaces the block-start fallback, including
        // an empty delta. Later fragments belong to that same signature.
        _thinkingSig.putIfAbsent(idx, StringBuffer.new).write(sig);
      }
    } else if (kind == 'redacted_thinking_delta') {
      final data = (d['data'] ?? '').toString();
      if (data.isNotEmpty && idx != null) _redactedData[idx]?.write(data);
    } else if (kind == 'citations_delta') {
      final citation = d['citation'];
      if (citation is Map) {
        final url = (citation['url'] ?? '').toString();
        if (url.isNotEmpty) {
          _citationItems.add(<String, dynamic>{
            'index': _citationItems.length + 1,
            'title': (citation['title'] ?? '').toString(),
            'url': url,
            if ((citation['cited_text'] ?? '').toString().isNotEmpty)
              'cited_text': citation['cited_text'].toString(),
          });
        }
      }
    } else if (kind == 'tool_use_delta' || kind == 'input_json_delta') {
      final part = (d['partial_json'] ?? d['input'] ?? d['text'] ?? '')
          .toString();
      if (part.isEmpty || idx == null) return chunks;
      final clientId = _clientIndexToId[idx];
      if (clientId != null) {
        clientTools
            .putIfAbsent(clientId, () => ClaudeClientTool(id: clientId))
            .input
            .write(part);
        chunks.add(ToolCallDelta(id: clientId, inputDelta: part));
      } else {
        final serverId = _serverIndexToId[idx];
        if (serverId != null) {
          // The buffer feeds the replayed block, so it fills either way. The
          // card chunks only go out for a tool that opened one: a nameless
          // card is worse than none.
          _serverArgs.putIfAbsent(serverId, StringBuffer.new).write(part);
          if (_serverToolStarted.contains(serverId)) {
            chunks.add(ToolCallDelta(id: serverId, inputDelta: part));
          }
        }
      }
    }
    return chunks;
  }

  List<StreamChunk> _onBlockStop(Map<String, dynamic> obj) {
    final idx = _parseIndex(obj['index']);
    final chunks = <StreamChunk>[];

    if (idx != null && _thinkingBlockIndex.containsKey(idx)) {
      final pos = _thinkingBlockIndex.remove(idx)!;
      assistantBlocks[pos] = {
        'type': 'thinking',
        'thinking': _thinkingText.remove(idx)?.toString() ?? '',
        'signature':
            _thinkingSig.remove(idx)?.toString() ??
            assistantBlocks[pos]['signature'],
      };
      chunks.add(ReasoningEnd(id: _ids.indexed('thinking', idx)));
    }
    if (idx != null && _redactedBlockIndex.containsKey(idx)) {
      final pos = _redactedBlockIndex.remove(idx)!;
      assistantBlocks[pos] = {
        'type': 'redacted_thinking',
        'data': _redactedData.remove(idx)?.toString() ?? '',
      };
      chunks.add(ReasoningEnd(id: _ids.indexed('redacted', idx)));
    }

    var id = (obj['content_block'] is Map)
        ? ((obj['content_block'] as Map)['id'] ?? obj['id'] ?? '').toString()
        : (obj['id'] ?? '').toString();
    if (id.isEmpty && idx != null) {
      id = _clientIndexToId[idx] ?? '';
    }

    if (id.isNotEmpty && clientTools.containsKey(id)) {
      final tool = clientTools[id]!;
      if (_clientToolEnded.add(id)) _finishClientTool(tool, chunks);
      return chunks;
    }

    if (idx != null && _serverIndexToId.containsKey(idx)) {
      final sid = _serverIndexToId[idx]!;
      final args = _serverArgsFor(sid);
      _serverBlocks[sid]?['input'] = args;
      if (kimiCode && _kimiSearches.contains(sid)) {
        if (hasKimiQuery(args) && _serverToolStarted.add(sid)) {
          chunks.add(
            ServerToolStart(id: sid, toolName: 'search_web', input: args),
          );
        }
        return chunks;
      }
      if (_serverToolStarted.contains(sid)) chunks.add(ToolCallEnd(sid));
    }
    return chunks;
  }

  List<StreamChunk> _onMessageDelta(Map<String, dynamic> obj) {
    final chunks = <StreamChunk>[];
    final rawUsage =
        obj['usage'] ??
        (obj['message'] is Map ? (obj['message'] as Map)['usage'] : null);
    if (rawUsage is Map) {
      _roundUsageFields.addAll(rawUsage.cast<String, dynamic>());
      final parsed = claudeUsageFromMap(_roundUsageFields);
      if (parsed.hasReportedTokens) {
        _round = parsed;
        chunks.add(Usage(usage!));
      }
    }
    try {
      final delta = obj['delta'];
      final reason = (delta is Map)
          ? (delta['stop_reason'] ?? delta['stopReason'])
          : null;
      if (reason is String && reason.isNotEmpty) {
        lastStopReason = reason;
      }
    } catch (_) {}
    // The message object opens the stream, so the container normally arrives
    // there; the delta is checked as well in case it is only settled at the
    // end.
    for (final holder in [obj['message'], obj['delta'], obj]) {
      final found = ClaudeContainerRef.fromResponse(
        holder is Map ? holder['container'] : null,
      );
      if (found != null) {
        container = found;
        break;
      }
    }
    return chunks;
  }

  /// Tool name shown in the UI, or null for a server tool we don't surface.
  static String? _serverToolDisplayName(String name) {
    switch (name) {
      case 'web_search':
        return 'search_web';
      case 'web_fetch':
      case 'code_execution':
      case 'bash_code_execution':
      case 'text_editor_code_execution':
        return name;
      default:
        return null;
    }
  }

  /// Fetched pages and container output can be megabytes; the card and the
  /// persisted message only need a readable excerpt.
  static const _serverToolOutputLimit = 4000;

  static Object? _clipServerToolValue(Object? value) {
    if (value is String) {
      if (value.length <= _serverToolOutputLimit) return value;
      return '${truncateHeadUtf16Safe(value, _serverToolOutputLimit)}…';
    }
    if (value is List) {
      return value.map(_clipServerToolValue).toList();
    }
    if (value is Map) {
      return <String, dynamic>{
        for (final entry in value.entries)
          entry.key.toString(): _clipServerToolValue(entry.value),
      };
    }
    return value;
  }

  /// [blockToolName] is the tool the result block itself names, which is the
  /// only name a turn that runs a server tool left over from an earlier one
  /// carries: the API sends the result without repeating the request block.
  List<StreamChunk> _serverToolResult(
    Map<String, dynamic> block,
    String blockToolName,
  ) {
    final toolUseId = (block['tool_use_id'] ?? '').toString();
    final id = toolUseId.isEmpty ? _ids.next('server_tool') : toolUseId;
    if (!_serverToolEnded.add(id)) return const <StreamChunk>[];
    final toolName =
        _serverToolNames[id] ??
        _serverToolDisplayName(blockToolName) ??
        'server_tool';
    final args = _serverArgsOrNull(id);
    final content = block['content'];
    // Anthropic reports a server tool failure as a `*_tool_result_error`
    // content block. Without a failed card a throttled turn renders nothing at
    // all, which reads like the tool had never been enabled.
    final errorCode =
        content is Map && (content['type'] ?? '').toString().endsWith('_error')
        ? (content['error_code'] ?? '').toString()
        : '';
    final clipped = _clipServerToolValue(content);
    return <StreamChunk>[
      if (_serverToolStarted.add(id))
        ServerToolStart(id: id, toolName: toolName, input: args),
      ServerToolEnd(
        id: id,
        input: args,
        output: errorCode.isNotEmpty
            ? <String, dynamic>{
                'items': const <Map<String, dynamic>>[],
                'error': errorCode,
              }
            : (clipped is Map<String, dynamic>
                  ? clipped
                  : <String, dynamic>{'content': clipped}),
        status: errorCode.isNotEmpty
            ? ServerToolStatus.failed
            : ServerToolStatus.completed,
      ),
    ];
  }

  List<StreamChunk> _webSearchResult(Map<String, dynamic> block) {
    var toolUseId = (block['tool_use_id'] ?? '').toString();
    if (kimiCode && !_serverToolNames.containsKey(toolUseId)) {
      // Kimi may use different ids for a hosted call and its result.
      toolUseId = _kimiSearches.singleOrNull ?? toolUseId;
    }
    final contentBlock = block['content'];
    final items = <Map<String, dynamic>>[];
    String? errorCode;
    if (contentBlock is List) {
      for (var i = 0; i < contentBlock.length; i++) {
        final it = contentBlock[i];
        if (it is Map && (it['type'] == 'web_search_result')) {
          items.add({
            'index': i + 1,
            'title': (it['title'] ?? '').toString(),
            'url': (it['url'] ?? '').toString(),
            if ((it['page_age'] ?? '').toString().isNotEmpty)
              'page_age': (it['page_age'] ?? '').toString(),
          });
        }
      }
    } else if (contentBlock is Map &&
        (contentBlock['type'] == 'web_search_tool_result_error')) {
      errorCode = (contentBlock['error_code'] ?? '').toString();
    }
    final args = _serverArgsOrNull(toolUseId);
    final id = toolUseId.isEmpty ? _ids.search() : toolUseId;
    _serverToolEnded.add(id);
    if (kimiCode) {
      _kimiSearches.remove(id);
      if (!hasKimiQuery(args) && items.isEmpty && errorCode == null) {
        return const [];
      }
    }
    return <StreamChunk>[
      if (_serverToolStarted.add(id))
        ServerToolStart(id: id, toolName: 'search_web', input: args),
      ServerToolEnd(
        id: id,
        input: args,
        output: <String, dynamic>{
          'items': items,
          if ((errorCode ?? '').isNotEmpty) 'error': errorCode,
        },
      ),
    ];
  }

  void _finishClientTool(
    ClaudeClientTool tool,
    List<StreamChunk> chunks, {
    bool closed = true,
  }) {
    // A start block's empty object is a placeholder until the provider
    // closes the call. A relay may use a tool_use stop in lieu of block stops.
    if (closed || lastStopReason == 'tool_use' || tool.input.isNotEmpty) {
      tool.decodedArguments = parseToolArguments(
        tool.input.isEmpty ? tool.initialInput : tool.input.toString(),
      );
    }
    final args = tool.decodedArguments;
    if (args != null) {
      _updateToolUseBlock(tool.id, tool.name, args);
      if (tool.input.isEmpty && args.isNotEmpty) {
        chunks.add(ToolCallDelta(id: tool.id, inputDelta: jsonEncode(args)));
      }
    }
    chunks.add(ToolCallEnd(tool.id));
  }

  List<StreamChunk> _closeOpenClientTools() {
    final chunks = <StreamChunk>[];
    for (final tool in clientTools.values) {
      if (!_clientToolEnded.add(tool.id)) continue;
      _finishClientTool(tool, chunks, closed: false);
    }
    return chunks;
  }

  List<StreamChunk> _closeOpenServerTools() {
    final chunks = <StreamChunk>[];
    for (final id in _serverToolStarted) {
      if (!_serverToolEnded.add(id)) continue;
      chunks.add(
        ServerToolEnd(
          id: id,
          input: _serverArgsFor(id),
          output: const <String, dynamic>{'items': <Map<String, dynamic>>[]},
          status: ServerToolStatus.failed,
        ),
      );
    }
    return chunks;
  }

  /// The streamed input of a call this response opened, or null when the call
  /// opened in an earlier response of the turn: that decoder held the input,
  /// and an empty map here would erase it from the card.
  Map<String, dynamic>? _serverArgsOrNull(String id) {
    final buffer = _serverArgs[id];
    final args = buffer == null ? null : decodeStreamedInput(buffer);
    if (kimiCode && _kimiSearches.contains(id) && !hasKimiQuery(args)) {
      final initial = _serverBlocks[id]?['input'];
      if (initial is Map && hasKimiQuery(initial)) {
        return initial.cast<String, dynamic>();
      }
    }
    return args;
  }

  Map<String, dynamic> _serverArgsFor(String id) =>
      _serverArgsOrNull(id) ?? const {};

  List<StreamChunk> _flushCitations() {
    if (_citationItems.isEmpty) return const <StreamChunk>[];
    final items = List<Map<String, dynamic>>.from(_citationItems);
    _citationItems.clear();
    String? id;
    for (final sid in _serverIndexToId.values) {
      if (!_serverToolEnded.contains(sid)) id = sid;
    }
    if (id == null) {
      if (_serverIndexToId.isNotEmpty || _serverToolEnded.isNotEmpty) {
        return const <StreamChunk>[];
      }
      id = _ids.search();
    }
    if (!_serverToolEnded.add(id)) {
      return const <StreamChunk>[];
    }
    final args = _serverArgsFor(id);
    return <StreamChunk>[
      if (_serverToolStarted.add(id))
        ServerToolStart(id: id, toolName: 'search_web', input: args),
      ServerToolEnd(
        id: id,
        input: args,
        output: <String, dynamic>{'items': items},
      ),
    ];
  }

  void _flushTextBlock() {
    final text = _textBuf.toString();
    if (text.isEmpty) return;
    assistantBlocks.add({'type': 'text', 'text': text});
    _textBuf.clear();
  }

  void _updateToolUseBlock(String id, String name, Map<String, dynamic> args) {
    for (var i = assistantBlocks.length - 1; i >= 0; i--) {
      final block = assistantBlocks[i];
      if (block['type'] == 'tool_use' &&
          (block['id']?.toString() ?? '') == id) {
        assistantBlocks[i] = {
          'type': 'tool_use',
          'id': id,
          'name': name,
          'input': args,
        };
        return;
      }
    }
  }

  int? _parseIndex(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    return int.tryParse(raw.toString());
  }
}

/// Best-effort display input for server tools, which never dispatch locally.
Map<String, dynamic> decodeStreamedInput(StringBuffer? buffer) {
  final raw = buffer?.toString() ?? '';
  if (raw.isEmpty) return const <String, dynamic>{};
  try {
    return (jsonDecode(raw) as Map).cast<String, dynamic>();
  } catch (_) {
    return const <String, dynamic>{};
  }
}

class ClaudeClientTool {
  ClaudeClientTool({required this.id, this.name = '', this.initialInput});

  final Object? initialInput;

  final String id;
  String name;
  final StringBuffer input = StringBuffer();

  Map<String, dynamic>? decodedArguments;
}

TokenUsage claudeUsageFromMap(Map<String, dynamic> usage) {
  final cacheRead = _readClaudeUsageInt(usage['cache_read_input_tokens']);
  final cacheWrite = _readClaudeUsageInt(usage['cache_creation_input_tokens']);
  final uncached = _readClaudeUsageInt(usage['input_tokens']);
  final inTok = uncached == null && cacheRead == null && cacheWrite == null
      ? null
      : (uncached ?? 0) + (cacheRead ?? 0) + (cacheWrite ?? 0);
  final outTok = _readClaudeUsageInt(usage['output_tokens']);
  return TokenUsage(
    promptTokens: inTok,
    completionTokens: outTok,
    cachedTokens: cacheRead,
    cacheWriteTokens: cacheWrite,
  );
}

int? _readClaudeUsageInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}
