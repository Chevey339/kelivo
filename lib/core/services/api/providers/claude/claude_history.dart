import '../../../../providers/settings_provider.dart';
import '../../../../utils/provider_url.dart' show googleRequestModelId;
import '../../../chat/text_file_decoder.dart';
import '../../../app_control/transcript.dart';
import '../../request_history_context.dart';
import '../../request_image_context.dart';
import 'dart:convert';

import '../../../../models/model_spec.dart';
import '../../../../utils/multimodal_input_utils.dart';
import '../../../../../utils/sandbox_path_resolver.dart';
import '../../../../../utils/utf16_safe_cut.dart';
import '../../chat_api_helpers.dart';
import '../../native_input_attachments.dart';
import '../../tool_result_content.dart';
import 'claude_container.dart';
import 'kimi_search.dart';

/// Provider artifact kind under which a Claude turn's responses are stored
/// against the assistant message that made them: every response the API
/// produced for the turn, in order, as block lists. A turn that hands off
/// between a hosted and a client tool, or resumes after `pause_turn`, spans
/// several responses, and the protocol replays each as its own assistant
/// message with the client results between them — so the boundary is
/// recorded here rather than inferred from the blocks later.
///
/// Written after every response, so a turn cut short still replays up to the
/// last response that completed. It travels into the next request under
/// [multimodalInternalClaudeTurnKey], on the assistant message that holds the
/// turn's tool calls, or on the ordinary assistant message without tools.
const String claudeTurnArtifactKind = 'claude_turn';

String encodeClaudeTurn(List<List<Map<String, dynamic>>> responses) =>
    jsonEncode([
      for (final response in responses)
        response.map(AppControlTranscript.block).toList(),
    ]);

/// Append this request's cumulative responses to the message's pre-request
/// snapshot. Repeated artifact writes must not append to the previous upsert.
String appendClaudeTurn(String? prefix, String current) {
  if (prefix == null) return current;
  final previous = decodeClaudeTurn(prefix);
  final next = decodeClaudeTurn(current);
  if (previous == null || next == null) return current;
  return encodeClaudeTurn([...previous, ...next]);
}

List<List<Map<String, dynamic>>>? decodeClaudeTurn(Object? payload) {
  if (payload is! String || payload.isEmpty) return null;
  try {
    return _responsesOf(jsonDecode(payload));
  } catch (_) {
    return null;
  }
}

/// A body edit retains native tool boundaries and opaque thinking. Redistribute
/// text over its existing slots, as ChatMessage does for rendered parts. Later
/// thinking whose prefix changed is handled by the normal signature recovery.
String? editClaudeTurnText(
  String payload,
  String content, {
  required String originalContent,
}) {
  final responses = decodeClaudeTurn(payload);
  if (responses == null) return null;
  final recordedText = joinedTextOfBlocks(responses.expand((blocks) => blocks));
  if (originalContent.startsWith(recordedText) &&
      originalContent.length > recordedText.length) {
    // Cancellation can leave a later response's visible text outside the
    // artifact. Give that tail its own slot after the recorded tool results,
    // rather than moving it into the last completed response during editing.
    responses.add([
      {'type': 'text', 'text': originalContent.substring(recordedText.length)},
    ]);
  }
  final textBlocks = responses
      .expand((blocks) => blocks)
      .where((block) => block['type'] == 'text')
      .toList();
  final texts = redistributeTextUtf16Safe(content, [
    for (final block in textBlocks) (block['text'] ?? '').toString().length,
  ]);
  for (var i = 0; i < textBlocks.length; i++) {
    final block = textBlocks[i];
    final oldText = (block['text'] ?? '').toString();
    final text = texts[i];
    if (text != oldText) {
      block['text'] = text;
      // Citation offsets refer to the original text.
      block.remove('citations');
    }
  }
  // Empty slots still locate text relative to tools on the next edit. Keep
  // them in the stored artifact; sanitize removes them from API requests.
  if (textBlocks.isEmpty && content.isNotEmpty) {
    responses.add([
      {'type': 'text', 'text': content},
    ]);
  }
  return encodeClaudeTurn(responses);
}

/// Block lists read off persisted JSON, empty ones dropped.
List<List<Map<String, dynamic>>>? _responsesOf(Object? raw) {
  if (raw is! List) return null;
  final read = [
    for (final blocks in raw)
      if (blocks is List)
        [
          for (final block in blocks.whereType<Map>())
            block.cast<String, dynamic>(),
        ],
  ]..removeWhere((blocks) => blocks.isEmpty);
  return read.isEmpty ? null : read;
}

/// Anthropic rejects an empty text block, and dropping `content` altogether
/// leaves the tool call unanswered, which reads to the model as a malformed
/// turn. A tool that produced nothing gets an explicit placeholder instead.
String claudeToolResultContent(String result) =>
    result.trim().isEmpty ? '(no output)' : result;

String joinedTextOfBlocks(Iterable<Map> blocks) => blocks
    .where((block) => block['type'] == 'text')
    .map((block) => (block['text'] ?? '').toString())
    .join();

Set<String> toolUseIdsInBlocks(
  Iterable<Map> blocks, {
  bool clientOnly = false,
}) {
  return {
    for (final block in blocks)
      if (block['type'] == 'tool_use' ||
          (!clientOnly && block['type'] == 'server_tool_use'))
        if ((block['id'] ?? '').toString() case final id when id.isNotEmpty) id,
  };
}

Set<String> toolResultIdsInBlocks(Iterable<Map> blocks) {
  return {
    for (final block in blocks)
      if ((block['type'] ?? '').toString().endsWith('_tool_result'))
        if ((block['tool_use_id'] ?? '').toString() case final id
            when id.isNotEmpty)
          id,
  };
}

/// Turns the app's message history into the Anthropic `messages` array.
///
/// A tool turn is persisted as one assistant message holding the cards, the
/// `tool` message of each card, and the text of the whole turn as a plain
/// assistant message after them. Replayed, it becomes the responses the API
/// produced — see [claudeTurnArtifactKind] — each its own assistant message
/// behind the client results it waited for, with the turn's text folded into
/// them rather than sent again.
class ClaudeHistory {
  ClaudeHistory({
    this.kimiCode = false,
    required this.replayServerToolBlocks,
    required this.skipRedactedThinkingBlocks,
    required this.requiresThinkingSignature,
    required this.reasoningReplay,
    required this.nativeInputs,
    this.skipImageParsing = false,
    this.canImageInput = true,
    this.userImagePaths,
    this.downloadRemoteImage,
  });

  /// Only Anthropic runs a server tool or decrypts what one returned, so
  /// everywhere else its blocks are dropped and the call replays as the
  /// synthesised client pair, exactly as it did before these tools existed.
  final bool replayServerToolBlocks;
  final bool kimiCode;
  final bool skipRedactedThinkingBlocks;
  final bool requiresThinkingSignature;
  final ReasoningReplayPolicy reasoningReplay;
  final bool skipImageParsing;
  final bool canImageInput;
  final NativeInputAttachments nativeInputs;
  final List<String>? userImagePaths;

  /// Vertex requires base64 images, including authenticated Google media.
  /// Other Messages endpoints retain remote references as text.
  final Future<String> Function(String url)? downloadRemoteImage;

  /// The container the conversation's last code execution ran in, stored
  /// against that assistant message. The latest one wins. Set by [build].
  ClaudeContainerRef? storedContainer;

  /// The data files the user attached, in conversation order — what a fresh
  /// container needs; [unseenDataFiles] are those attached after the message
  /// that recorded [storedContainer] — what that container still lacks, all
  /// of them when there is none. A deleted reply, a send that failed before
  /// its request, a turn with the tool off: each leaves files between the
  /// container and the last message, so "the last message's" is the wrong
  /// rule. [turnDataFiles] names the last message's, the ones this turn is
  /// about. Only a user's own attachments count; what the model produced
  /// lives on its messages and is the container's to keep or lose. Set by
  /// [build].
  final dataFiles = <InternalDocumentRef>[];
  final unseenDataFiles = <InternalDocumentRef>[];
  final turnDataFiles = <InternalDocumentRef>[];

  /// The blocks of one response as this endpoint may be sent them. Current
  /// tool continuations keep thinking; the replay setting filters history.
  List<Map<String, dynamic>> sanitize(
    Iterable<Map> blocks, {
    bool replayThinking = true,
  }) {
    return [
      for (final block in blocks)
        if (_keepBlock(block, replayThinking))
          block.map((key, value) => MapEntry(key.toString(), value)),
    ];
  }

  bool _keepBlock(Map block, bool replayThinking) {
    final type = (block['type'] ?? '').toString();
    switch (type) {
      case 'text':
        return block['text'] != '';
      case 'thinking':
        // A truncated block can reach storage before its signature arrives.
        final signature = block['signature'];
        return replayThinking &&
            (!requiresThinkingSignature ||
                signature is String && signature.trim().isNotEmpty);
      case 'redacted_thinking':
        return replayThinking && !skipRedactedThinkingBlocks;
      default:
        return replayServerToolBlocks ||
            (type != 'server_tool_use' && !type.endsWith('_tool_result'));
    }
  }

  /// [messages] with the system prompt already taken out.
  Future<List<Map<String, dynamic>>> build(
    List<Map<String, dynamic>> messages,
  ) async {
    final out = <Map<String, dynamic>>[];
    final pendingResults = <Map<String, dynamic>>[];
    final replayedClientCalls = <String>{};
    // The API refuses `image` blocks in an assistant turn, yet a chart the
    // model drew is what the user's next question is about. Such images wait
    // here and open the following user message, so the model still sees them.
    final carriedImages = <Map<String, dynamic>>[];
    _ReplayedTurn? turn;
    final turnSources = Expando<String>();
    final resultSources = <String, String>{};
    final lastUserIndex = lastUserInputIndex(messages);
    final hasOwners = messages.any((m) => m.containsKey(imageContextOwnerKey));

    /// A result is sent only once the call it answers has been: the API
    /// rejects one pointing at a `tool_use` that is not in the history.
    void flushResults({Set<String>? only}) {
      final taken = <Map<String, dynamic>>[];
      pendingResults.removeWhere((result) {
        final id = (result['tool_use_id'] ?? '').toString();
        if (only != null && !only.contains(id)) return false;
        if (replayedClientCalls.contains(id)) taken.add(result);
        return true;
      });
      if (taken.isNotEmpty) {
        out.add({
          'role': 'user',
          'content': taken,
          if (resultSources[taken.first['tool_use_id']]
              case final String source)
            historySourceKey: source,
        });
      }
    }

    /// Emits the next response of [turn], behind the client results of the
    /// one before it. Without any in between the two are one assistant turn.
    void emitResponse(_ReplayedTurn turn) {
      final blocks = turn.responses[turn.emitted];
      if (turn.emitted > 0) {
        flushResults(
          only: toolUseIdsInBlocks(
            turn.responses[turn.emitted - 1],
            clientOnly: true,
          ),
        );
      }
      final last = turn.messages.lastOrNull;
      if (last != null && identical(out.last, last)) {
        (last['content'] as List).addAll(blocks);
      } else {
        final message = <String, dynamic>{
          'role': 'assistant',
          'content': blocks,
          if (turnSources[turn] case final String source)
            historySourceKey: source,
        };
        out.add(message);
        turn.messages.add(message);
      }
      replayedClientCalls.addAll(toolUseIdsInBlocks(blocks, clientOnly: true));
      turn.emitted++;
    }

    /// The persisted assistant message after a replayed turn aggregates the
    /// text of every response of it, which the replayed blocks already carry.
    /// Only what they stop short of — a snapshot cut mid-stream, or a last
    /// response that had no card to record it — is still to be sent. An edit
    /// replaces the recorded text in its first slot, like the message editor,
    /// while leaving tool calls and their results in their original positions.
    void foldTurnText(_ReplayedTurn turn, Map<String, dynamic> m) {
      final said = turn.text;
      final text = (m['content'] ?? '').toString();
      if (said.isNotEmpty && !text.startsWith(said)) {
        var replaced = false;
        for (final message in turn.messages) {
          final blocks = <Map<String, dynamic>>[];
          for (final block
              in (message['content'] as List).cast<Map<String, dynamic>>()) {
            if (block['type'] != 'text') {
              blocks.add(block);
            } else if (!replaced) {
              if (text.isNotEmpty) blocks.add({'type': 'text', 'text': text});
              replaced = true;
            }
          }
          message['content'] = blocks;
          if (blocks.isEmpty) out.remove(message);
        }
        return;
      }
      final rest = said.isEmpty ? text : text.substring(said.length);
      // Nothing left to say. The results may now sit next to the user message
      // after them, which the API combines into the one turn they already were.
      if (rest.isEmpty) return;
      final last = turn.messages.lastOrNull;
      if (pendingResults.isEmpty && last != null && identical(out.last, last)) {
        (last['content'] as List).add({'type': 'text', 'text': rest});
      } else {
        flushResults();
        out.add({
          'role': 'assistant',
          'content': rest,
          if (m[historySourceKey] != null)
            historySourceKey: m[historySourceKey],
        });
      }
    }

    for (var i = 0; i < messages.length; i++) {
      var m = messages[i];
      final role = (m['role'] ?? 'user').toString();
      if (role == 'assistant') {
        final ref = ClaudeContainerRef.decode(
          m[multimodalInternalClaudeContainerKey],
        );
        if (ref != null) {
          storedContainer = ref;
          unseenDataFiles.clear();
        }
      }
      if (role == 'user') {
        final files = parseInternalDocumentRefs(
          m[multimodalInternalDocumentPathsKey],
        ).where((doc) => isSandboxDataFile(fileName: doc.name, mime: doc.mime));
        dataFiles.addAll(files);
        unseenDataFiles.addAll(files);
        if (i == lastUserIndex) turnDataFiles.addAll(files);
      }
      if (role == 'tool') {
        final id = (m['tool_call_id'] ?? '').toString();
        if (m[historySourceKey] case final String source) {
          resultSources[id] = source;
        }
        // A server tool replayed as its own blocks already carries its result.
        if (id.isNotEmpty && !(turn?.serverToolIds.contains(id) ?? false)) {
          pendingResults.add({
            'type': 'tool_result',
            'tool_use_id': id,
            'content': (await ToolResultContent.read(
              (m['name'] ?? '').toString(),
              (m['content'] ?? '').toString(),
              metadata: (m['metadata'] as Map?)?.cast<String, dynamic>(),
              toolCallId: m['tool_call_id']?.toString(),
              canImageInput: canImageInput,
            )).claudeContent,
          });
        }
        continue;
      }

      if (role == 'assistant' && m['tool_calls'] is! List && _hasMedia(m)) {
        final split = await _splitParts(m, includeUserPaths: false);
        carriedImages.addAll(split.images);
        // What is left of the message once its images have moved on.
        m = {
          ...m,
          'content': split.text.map((block) => block['text']).join('\n'),
        };
      }

      if (turn != null) {
        while (turn.emitted < turn.responses.length) {
          emitResponse(turn);
        }
        // With its images carried forward, an assistant message is plain text.
        if (role == 'assistant' && m['tool_calls'] is! List) {
          foldTurnText(turn, m);
          turn = null;
          continue;
        }
        turn = null;
      }
      flushResults();

      if (role == 'assistant' && m['tool_calls'] is List) {
        final toolCalls = m['tool_calls'] as List;
        turn = _readTurn(m, toolCalls);
        if (turn != null) {
          if (m[historySourceKey] case final String source) {
            turnSources[turn] = source;
          }
          if (turn.responses.isNotEmpty) emitResponse(turn);
        } else {
          // Nothing recorded of the turn: rebuild it from the calls.
          final blocks = <Map<String, dynamic>>[];
          final text = (m['content'] ?? '').toString();
          if (text.trim().isNotEmpty && text.trim() != '\n\n') {
            blocks.add({'type': 'text', 'text': text});
          }
          for (final tc in toolCalls.whereType<Map>()) {
            final block = _toolUseBlockFromToolCall(tc);
            if (block != null) blocks.add(block);
          }
          if (blocks.isNotEmpty) {
            out.add({
              'role': 'assistant',
              'content': blocks,
              if (m[historySourceKey] != null)
                historySourceKey: m[historySourceKey],
            });
            replayedClientCalls.addAll(toolUseIdsInBlocks(blocks));
          }
        }
        continue;
      }

      if (role == 'assistant') {
        final plainTurn = _readTurn(m, const []);
        if (plainTurn != null) {
          if (m[historySourceKey] case final String source) {
            turnSources[plainTurn] = source;
          }
          while (plainTurn.emitted < plainTurn.responses.length) {
            emitResponse(plainTurn);
          }
          foldTurnText(plainTurn, m);
          continue;
        }
      }

      final plainMessage = await _plainMessage(
        m,
        role,
        isLast: i == lastUserIndex,
        carriedImages: isUserInputMessage(m, hasOwners: hasOwners)
            ? carriedImages
            : <Map<String, dynamic>>[],
      );
      RequestHistoryContext.mark(m, [plainMessage]);
      out.add(plainMessage);
    }

    if (turn != null && turn.emitted < turn.responses.length) {
      // History cut off at a client result: the responses still to come would
      // prefill the answer, so they go, and with them the hosted calls whose
      // results were only in them — replayed open, the API rejects those.
      final lostResults = toolResultIdsInBlocks(
        turn.responses.skip(turn.emitted).expand((blocks) => blocks),
      );
      for (final message in turn.messages) {
        final blocks = message['content'] as List;
        blocks.removeWhere(
          (block) =>
              block['type'] == 'server_tool_use' &&
              lostResults.contains((block['id'] ?? '').toString()),
        );
        if (blocks.isEmpty) out.remove(message);
      }
    }
    flushResults();
    return out;
  }

  /// The turn a persisted assistant message records: the stored turn artifact, or
  /// for a message written before there was one, the fullest of its cards —
  /// each held the responses up to the one that last wrote it, so the last
  /// one written holds them all. Null when nothing recorded any.
  _ReplayedTurn? _readTurn(Map<String, dynamic> m, List toolCalls) {
    var recorded = decodeClaudeTurn(m[multimodalInternalClaudeTurnKey]);
    if (recorded == null) {
      for (final tc in toolCalls.whereType<Map>()) {
        final responses = _recordedResponses(tc);
        if (responses != null && responses.length > (recorded?.length ?? 0)) {
          recorded = responses;
        }
      }
    }
    if (recorded == null) return null;

    final recordedBlocks = recorded.expand((blocks) => blocks);
    final recordedText = joinedTextOfBlocks(recordedBlocks);
    if (m['tool_calls'] is! List &&
        (toolUseIdsInBlocks(recordedBlocks, clientOnly: true).isNotEmpty ||
            !(m['content'] ?? '').toString().startsWith(recordedText))) {
      // An ordinary message cannot answer a recorded client tool call. An
      // edited reply also owns its text, rather than reviving the old response.
      return null;
    }
    final replayThinking = switch (reasoningReplay) {
      ReasoningReplayPolicy.all => true,
      ReasoningReplayPolicy.toolTurns =>
        toolCalls.isNotEmpty || toolUseIdsInBlocks(recordedBlocks).isNotEmpty,
      ReasoningReplayPolicy.none => false,
    };

    final cards = <String, Map>{
      for (final tc in toolCalls.whereType<Map>())
        if ((tc['id'] ?? '').toString() case final id when id.isNotEmpty)
          id: tc,
    };
    final resolved = toolResultIdsInBlocks(recorded.expand((blocks) => blocks));
    final declared = <String>{};
    final skipped = kimiCode ? <String>{} : const <String>{};
    final responses = <List<Map<String, dynamic>>>[];
    for (final raw in recorded) {
      // Keep recordedText intact for foldTurnText so the original message
      // cannot append the removed preamble again.
      if (kimiCode) cleanKimiSearchHistory(raw, cards, skipped);
      // A `server_tool_use` whose result never arrived — the stream stopped
      // between the two — would replay as a call with no output.
      final blocks = sanitize(raw, replayThinking: replayThinking)
        ..removeWhere(
          (block) =>
              block['type'] == 'server_tool_use' &&
              !resolved.contains((block['id'] ?? '').toString()),
        );
      // A hosted call this endpoint drops the block of replays as the client
      // pair instead, as every call did before these tools existed.
      final kept = toolUseIdsInBlocks(blocks);
      for (final id in toolUseIdsInBlocks(raw)) {
        declared.add(id);
        if (replayServerToolBlocks || kept.contains(id)) continue;
        final block = _toolUseBlockFromToolCall(cards[id]);
        if (block != null) blocks.add(block);
      }
      responses.add(blocks);
    }
    // A call the recording stopped short of — the turn was cut in the response
    // that made it — comes after everything that was recorded.
    for (final entry in cards.entries) {
      if (declared.contains(entry.key)) continue;
      final block = _toolUseBlockFromToolCall(entry.value, recordedTurn: true);
      if (block != null) responses.last.add(block);
    }
    // A turn left with nothing to send still owns its `tool` messages.
    responses.removeWhere((blocks) => blocks.isEmpty);
    return _ReplayedTurn(
      responses: responses,
      text: recordedText,
      serverToolIds: replayServerToolBlocks
          ? {
              for (final block in recorded.expand((blocks) => blocks))
                if (block['type'] == 'server_tool_use')
                  (block['id'] ?? '').toString(),
            }
          : skipped,
    );
  }

  /// The responses a card written by an earlier version of the app recorded
  /// in its metadata: the turn's responses up to its own under `responses`,
  /// or before that its one response as `assistant_blocks`.
  static List<List<Map<String, dynamic>>>? _recordedResponses(Map tc) {
    final meta = tc['metadata'];
    if (meta is! Map) return null;
    final anthropic = meta['anthropic'];
    if (anthropic is! Map) return null;
    return _responsesOf(
      anthropic['responses'] ?? [anthropic['assistant_blocks']],
    );
  }

  static final _toolUseIdPattern = RegExp(r'^[a-zA-Z0-9_-]+$');

  Map<String, dynamic>? _toolUseBlockFromToolCall(
    Map? tc, {
    bool recordedTurn = false,
  }) {
    if (tc == null) return null;
    final id = (tc['id'] ?? '').toString();
    final fn = tc['function'];
    // Display-only ids (including citation cards in already stored messages)
    // cannot declare an Anthropic tool call. Its unmatched result is dropped.
    if (!_toolUseIdPattern.hasMatch(id) || fn is! Map) return null;
    // A native recording owns server calls; its extra cards are only display.
    // Without a recording, valid cards may come from a different provider and
    // still carry useful tool history when the user switches to Claude.
    final metadata = tc['metadata'];
    if (replayServerToolBlocks &&
        recordedTurn &&
        metadata is Map &&
        metadata['server'] == true) {
      return null;
    }
    Map<String, dynamic> input = const <String, dynamic>{};
    try {
      input = (jsonDecode((fn['arguments'] ?? '{}').toString()) as Map)
          .cast<String, dynamic>();
    } catch (_) {}
    return {
      'type': 'tool_use',
      'id': id,
      'name': (fn['name'] ?? '').toString(),
      'input': input,
    };
  }

  /// Semantic media detection only - custom attachment markers are not
  /// recognized. Attachments arrive via structured media-path keys /
  /// userImagePaths, plus Markdown ![](...).
  bool _hasMedia(Map<String, dynamic> m) =>
      shouldParseMarkdownImages(
        (m['content'] ?? '').toString(),
        skipImageParsing: skipImageParsing,
      ) ||
      parseInternalMediaRefs(m[multimodalInternalMediaPathsKey]).isNotEmpty;

  Future<Map<String, dynamic>> _plainMessage(
    Map<String, dynamic> m,
    String role, {
    required bool isLast,
    required List<Map<String, dynamic>> carriedImages,
  }) async {
    final raw = (m['content'] ?? '').toString();
    final hasAttachedImages =
        isLast && role == 'user' && (userImagePaths?.isNotEmpty == true);
    final nativeParts = await nativeInputs.build(
      m,
      userPaths: isLast ? userImagePaths : null,
    );
    if (role != 'user' ||
        !(_hasMedia(m) ||
            hasAttachedImages ||
            carriedImages.isNotEmpty ||
            nativeParts.isNotEmpty)) {
      return {'role': role, 'content': raw};
    }

    final split = await _splitParts(m, includeUserPaths: hasAttachedImages);
    final parts = <Map<String, dynamic>>[
      if (carriedImages.isNotEmpty) ...[
        // Without the label the model takes its own chart for an upload.
        {'type': 'text', 'text': 'Images from your previous reply:'},
        ...carriedImages,
      ],
      ...split.text,
      ...split.images,
      ...nativeParts,
    ];
    carriedImages.clear();
    return {'role': role, 'content': parts.isEmpty ? raw : parts};
  }

  /// Splits a message into the text and image blocks Claude accepts: Markdown
  /// images and internal media refs become image blocks, remote URLs and
  /// unsupported media stay as text.
  Future<({List<Map<String, dynamic>> text, List<Map<String, dynamic>> images})>
  _splitParts(Map<String, dynamic> m, {required bool includeUserPaths}) async {
    final raw = (m['content'] ?? '').toString();
    final text = <Map<String, dynamic>>[];
    final images = <Map<String, dynamic>>[];
    final seenSources = <String>{};
    String normalizeSrc(String src) => SandboxPathResolver.dedupeKey(src);

    Future<void> addClaudeImage(String source, {String? explicitMime}) async {
      final normalized = normalizeSrc(source);
      if (!seenSources.add(normalized)) return;
      final remote =
          source.startsWith('http://') || source.startsWith('https://');
      final inline = source.startsWith('data:');
      var mime = normalizeClaudeImageMime(
        explicitMime?.trim().isNotEmpty == true
            ? explicitMime!
            : inline
            ? mimeFromDataUrl(source)
            : mimeFromPath(source),
      );
      if (isImageMime(mime)) {
        if (!remote && !inline) {
          mime = preferImageSignature(mime, await sniffMimeFromFile(source));
        } else if (RequestImageContext.current case final context?
            when inline) {
          mime = await context.localReferenceMime(source, mime) ?? mime;
        }
      }
      if (!isClaudeSupportedImageMime(mime)) {
        if (remote) text.add({'type': 'text', 'text': source});
        return;
      }
      if (remote) {
        final download = downloadRemoteImage;
        if (download == null) {
          text.add({'type': 'text', 'text': source});
          return;
        }
        try {
          images.add({
            'type': 'image',
            'source': {
              'type': 'base64',
              'media_type': mime,
              'data': await download(source),
            },
          });
        } catch (_) {
          text.add({
            'type': 'text',
            'text': '(image failed to download) $source',
          });
        }
        return;
      }
      if (inline) {
        final idx = source.indexOf('base64,');
        if (idx > 0) {
          images.add({
            'type': 'image',
            'source': {
              'type': 'base64',
              'media_type': mime,
              'data': source.substring(idx + 7),
            },
          });
        }
        return;
      }
      final b64 = await tryEncodeBase64File(source, withPrefix: false);
      if (b64 == null) return;
      images.add({
        'type': 'image',
        'source': {'type': 'base64', 'media_type': mime, 'data': b64},
      });
    }

    final parsed = await parseTextAndImages(
      raw,
      literalText: internalLiteralText(m),
      imageReferences: internalImageReferences(m),
      allowRemoteImages: true,
      allowLocalImages: true,
      keepRemoteMarkdownText: true,
      skipImageParsing: skipImageParsing,
    );
    if (parsed.text.isNotEmpty) {
      text.add({'type': 'text', 'text': parsed.text});
    }
    for (final ref in parsed.images) {
      if (ref.kind == 'data' || ref.kind == 'path' || ref.kind == 'url') {
        await addClaudeImage(ref.src);
      }
    }
    final supplementalRefs = supplementalMediaRefs(
      internalRaw: m[multimodalInternalMediaPathsKey],
      userPaths: userImagePaths,
      includeUserPaths: includeUserPaths,
    );
    for (final mediaRef in supplementalRefs) {
      await addClaudeImage(
        mediaRef.uri,
        explicitMime: mimeForInternalMediaRef(mediaRef),
      );
    }
    return (text: text, images: images);
  }
}

bool usesClaudeMessages(ProviderConfig config, String modelId) =>
    config.kind == ProviderKind.claude ||
    (config.kind == ProviderKind.google &&
        config.vertexAI == true &&
        googleRequestModelId(
          config,
          apiModelId(config, modelId),
        ).toLowerCase().startsWith('claude-'));

/// Check only the current attachments. History can contain originals sent
/// through a different protocol and must remain replayable.
Future<void> validateClaudeImages(
  Iterable<String> paths, {
  RequestImageContext? context,
}) async {
  if (context?.omitImages == true) return;
  for (final path in paths) {
    final mime =
        context != null && RequestImageContext.referenceHandle(path) != null
        ? await context.localReferenceMime(path, mimeFromDataUrl(path))
        : await inferAttachmentMime(uri: path);
    if (isHeifFamilyMime(mime)) {
      throw const AttachmentReadError(AttachmentProblem.claudeHeif, '');
    }
  }
}

bool isClaudeSupportedImageMime(String mime) {
  switch (normalizeClaudeImageMime(mime)) {
    case 'image/jpeg':
    case 'image/png':
    case 'image/gif':
    case 'image/webp':
      return true;
    default:
      return false;
  }
}

/// A persisted turn being replayed: its responses in the order the API
/// produced them, sanitised for this endpoint, and how far the replay got.
class _ReplayedTurn {
  _ReplayedTurn({
    required this.responses,
    required this.text,
    required this.serverToolIds,
  });

  final List<List<Map<String, dynamic>>> responses;

  /// The text of the whole turn, every response joined — what the persisted
  /// assistant message after it aggregates.
  final String text;

  /// Server tools replayed as their own blocks; the synthesised `tool` message
  /// for one of these would be an orphan `tool_result`.
  final Set<String> serverToolIds;

  int emitted = 0;
  final List<Map<String, dynamic>> messages = [];
}
