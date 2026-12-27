import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart';

import '../../../core/services/api/request_image_context.dart';
import '../../../core/services/api/providers/google_gemini.dart'
    show extractGeminiThoughtMeta, extractYouTubeUrls;
import '../../../core/services/api/chat_api_helpers.dart'
    show apiModelId, builtInTools, customBody, mimeForInternalMediaRef;
import '../../../core/services/api/gemini_tool_config.dart';
import '../../../core/models/assistant.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/message_part.dart';
import '../../../core/models/native_compaction.dart';
import '../../../core/models/model_spec.dart';
import '../../../core/models/token_usage.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/logging/context_log_models.dart';
import '../../../core/utils/multimodal_input_utils.dart';
import '../../../core/utils/token_estimator.dart';
import 'message_builder_service.dart';
import 'assistant_tool_history.dart';

/// The request and its token estimate must agree on which tools are sent.
({bool usesClaudeHistory, bool builtInToolsOnly}) contextToolPolicy(
  ProviderKind kind,
  ProviderConfig config,
  String modelId,
  Assistant? assistant,
) {
  final usesClaudeHistory =
      kind == ProviderKind.claude ||
      (kind == ProviderKind.google &&
          config.vertexAI == true &&
          modelId.toLowerCase().startsWith('claude-'));
  final builtInToolsOnly =
      kind == ProviderKind.google &&
      !usesClaudeHistory &&
      !allowsGeminiFunctionDeclarations(
        builtInTools(config, modelId),
        allowCoexistence: supportsMixedBuiltInAndFunctionTools(
          apiModelId(config, modelId),
        ),
      ) &&
      !(assistant?.customBody.any((row) => row['key']?.trim() == 'tools') ??
          false) &&
      !customBody(config, modelId).containsKey('tools');
  return (
    usesClaudeHistory: usesClaudeHistory,
    builtInToolsOnly: builtInToolsOnly,
  );
}

class ContextImageRef {
  const ContextImageRef({
    this.width,
    this.height,
    this.ownerId,
    this.key,
    this.fileVersion,
    this.sourceKey,
  });

  final int? width;
  final int? height;
  final String? ownerId;
  final String? key;
  final String? fileVersion;
  final String? sourceKey;
}

class ContextAssemblyPreview {
  const ContextAssemblyPreview({
    required this.systemText,
    required this.injectionsText,
    required this.historyText,
    required this.tools,
    required this.images,
    this.memoryText = '',
    this.worldBookText = '',
    this.skillsText = '',
    this.workspaceText = '',
    this.searchText = '',
    this.referenceText = '',
    this.apiMessages = const [],
    this.mcpTools = const [],
    this.requestTools,
    this.imageContext,
    this.youtubeEnabled = false,
  });

  final RequestImageContext? imageContext;
  final bool youtubeEnabled;
  final String systemText;
  final String injectionsText;
  final String historyText;
  final List<Map<String, dynamic>> tools;
  final List<ContextImageRef> images;
  final String memoryText;
  final String worldBookText;
  final String skillsText;
  final String workspaceText;
  final String searchText;
  final String referenceText;
  final List<Map<String, dynamic>> apiMessages;
  final List<Map<String, dynamic>> mcpTools;
  final List<Map<String, dynamic>>? requestTools;

  Iterable<String> get newestAssistantIds sync* {
    String? previous;
    for (final message in apiMessages.reversed) {
      if (message case {
        'role': 'assistant',
        imageContextOwnerKey: final String id,
      } when id != previous) {
        previous = id;
        yield id;
      }
    }
  }

  /// Attribute the assembled, trimmed payload by origin, not by message role.
  /// World books can occupy any role; memory snapshots live in user messages.
  /// [tools] are the declarations selected for this request.
  factory ContextAssemblyPreview.fromApiMessages({
    required List<Map<String, dynamic>> apiMessages,
    required List<Map<String, dynamic>> tools,
    required Set<String> mcpToolNames,
    required List<ContextImageRef> images,
    RequestImageContext? imageContext,
    bool youtubeEnabled = false,
  }) {
    final text = <ContextSource, StringBuffer>{};
    final references = <String>{};
    final nativeImages = <ContextImageRef>[];
    for (final message in apiMessages) {
      if (message[nativeCompactionMessageKey] case final Map native) {
        // The returned window also contains retained readable items. Observe
        // those without normalizing the canonical payload or counting cipher
        // text, provider IDs, and the compaction pass's usage as input tokens.
        for (final item
            in (native['output'] as List? ?? const []).whereType<Map>()) {
          final type = item['type'];
          dynamic content;
          if (type == 'message' || (type == null && item['role'] != null)) {
            content = item['content'];
          } else if (type == 'function_call_output') {
            content = item['output'];
          } else if (type == 'function_call') {
            content = jsonEncode({
              'name': item['name'],
              'arguments': item['arguments'],
            });
          } else {
            continue;
          }
          text
              .putIfAbsent(ContextSource.chatHistory, StringBuffer.new)
              .write(extractApiMessageText(content));
          if (content is List) {
            for (final part in content.whereType<Map>()) {
              if (part['type'] == 'input_image') {
                nativeImages.add(const ContextImageRef());
              }
            }
          }
        }
        continue;
      }
      for (final segment in segmentsFromTaggedMessage(
        imageContext?.previewMessage(message) ?? message,
        estimateTokenCounts: false,
        elideDataUris: false,
      )) {
        text.putIfAbsent(segment.source, StringBuffer.new).write(segment.text);
        if (const {
              ContextSource.systemPrompt,
              ContextSource.instructionInjection,
              ContextSource.memorySnapshot,
              ContextSource.worldBook,
            }.contains(segment.source) &&
            segment.text.trim().isNotEmpty) {
          references.add(
            '[reference ${segment.source.name}; ${jsonEncode(segment.meta ?? const {})}]\n${segment.text}',
          );
        }
      }
      final reasoning = message['reasoning_content'];
      if (reasoning is String) {
        text
            .putIfAbsent(ContextSource.chatHistory, StringBuffer.new)
            .write(reasoning);
      }
    }
    String content(List<ContextSource> sources) =>
        sources.map((source) => text[source]?.toString() ?? '').join();
    bool isMcp(Map<String, dynamic> tool) =>
        mcpToolNames.contains((tool['function'] as Map?)?['name']);
    return ContextAssemblyPreview(
      youtubeEnabled: youtubeEnabled,
      apiMessages: apiMessages,
      referenceText: references.join('\n\n'),
      systemText: content([ContextSource.systemPrompt]),
      injectionsText: content([ContextSource.instructionInjection]),
      historyText: content([
        ContextSource.chatHistory,
        ContextSource.toolCall,
        ContextSource.toolResult,
      ]),
      memoryText: content([
        ContextSource.memoryRules,
        ContextSource.memorySnapshot,
      ]),
      worldBookText: content([ContextSource.worldBook]),
      skillsText: content([ContextSource.skills]),
      workspaceText: content([ContextSource.workspace]),
      searchText: content([ContextSource.searchPrompt]),
      tools: tools.where((tool) => !isMcp(tool)).toList(),
      mcpTools: tools.where(isMcp).toList(),
      requestTools: tools,
      images: [...images, ...nativeImages],
      imageContext: imageContext,
    );
  }
}

typedef ContextAssemblyPreviewFn =
    Future<ContextAssemblyPreview> Function({
      required String conversationId,
      required String providerKey,
      required String modelId,
      required String? assistantId,
    });

/// Only this small receipt survives a refresh. The digest covers the ordered
/// messages, tool declarations and images included through the measured reply.
typedef ContextEstimateBoundary = ({int length, String digest});

class ContextSentInput {
  const ContextSentInput({
    required this.messages,
    required this.tools,
    required this.imageCount,
    this.localImageVersions = const {},
    this.includedImageSources,
  });

  factory ContextSentInput.fromRequest({
    required List<Map<String, dynamic>> messages,
    required List<Map<String, dynamic>> tools,
    required RequestImageContext? imageContext,
  }) => ContextSentInput(
    messages: [for (final m in messages) imageContext?.previewMessage(m) ?? m],
    tools: RequestImageContext.toolsForRequest(
      tools,
      imageContext: imageContext,
    ),
    imageCount: imageContext?.lastRequestImageCount,
    includedImageSources: imageContext?.lastIncludedImageSources,
    localImageVersions: imageContext?.localImageVersions ?? const {},
  );

  final List<Map<String, dynamic>> messages;
  final List<Map<String, dynamic>> tools;
  final int? imageCount;
  final Map<String, String> localImageVersions;
  final Set<String>? includedImageSources;
}

typedef ContextEstimateMeasurement = ({
  ContextEstimateResult counts,
  ContextEstimateBoundary? boundary,
  ContextEstimateResult? measuredPrefix,
});

// Gemini attaches distinct YouTube links from the last real user input only.
int _youtubeCount(List<Map<String, dynamic>> messages) {
  final index = lastUserInputIndex(messages);
  if (index < 0) return 0;
  final text = messages[index]['content'];
  if (text is! String) return 0;
  return extractYouTubeUrls(extractGeminiThoughtMeta(text).cleanedText).length;
}

class ContextEstimateJob {
  ContextEstimateJob({
    required ContextAssemblyPreview preview,
    required this.kind,
    this.supportsVideoInput = true,
    this.measuredReply,
    this.previousBoundary,
    this.sentInput,
  }) : systemText = preview.systemText,
       injectionsText = preview.injectionsText,
       historyText = preview.historyText,
       tools = preview.tools,
       images = preview.images,
       // Videos travel as media refs, outside the image planner. Count them
       // separately so they never invalidate a matching image receipt.
       _youtubeEnabled =
           preview.youtubeEnabled &&
           supportsVideoInput &&
           kind == ProviderKind.google,
       videoCount = !supportsVideoInput
           ? 0
           : preview.apiMessages.fold<int>(
               preview.youtubeEnabled && kind == ProviderKind.google
                   ? _youtubeCount(preview.apiMessages)
                   : 0,
               (total, message) =>
                   total +
                   parseInternalMediaRefs(
                         message[MessageBuilderService.internalMediaPathsKey],
                       )
                       .where(
                         (ref) => isVideoMime(mimeForInternalMediaRef(ref)),
                       )
                       .length,
             ),
       memoryText = preview.memoryText,
       worldBookText = preview.worldBookText,
       skillsText = preview.skillsText,
       workspaceText = preview.workspaceText,
       searchText = preview.searchText,
       mcpTools = preview.mcpTools,
       _requestTools =
           preview.requestTools ?? [...preview.tools, ...preview.mcpTools],
       _messages = measuredReply == null && previousBoundary == null
           ? const []
           : [
               for (final message in preview.apiMessages)
                 preview.imageContext?.previewMessage(message) ?? message,
             ];

  // Keep only counting data. The preview's imageContext owns Future caches
  // that cannot be sent to an isolate, even after those Futures complete.
  final String systemText;
  final String injectionsText;
  final String historyText;
  final List<Map<String, dynamic>> tools;
  final List<ContextImageRef> images;
  final String memoryText;
  final String worldBookText;
  final String skillsText;
  final String workspaceText;
  final String searchText;
  final List<Map<String, dynamic>> mcpTools;
  final ProviderKind kind;
  final bool supportsVideoInput;
  final bool _youtubeEnabled;
  final int videoCount;
  final ({String id, String text})? measuredReply;
  final ContextEstimateBoundary? previousBoundary;
  final ContextSentInput? sentInput;
  final List<Map<String, dynamic>> _requestTools;
  final List<Map<String, dynamic>> _messages;

  // A method tear-off captures only this job, not the refresh method's scope.
  ContextEstimateResult call() => estimateContextBuckets(this);

  ContextEstimateMeasurement measure() {
    final previous = previousBoundary;
    final length = previous?.length ?? _sentPrefixLength();
    if (length > 0 && length <= _messages.length) {
      final prefix = _messages.sublist(0, length);
      final tail = _messages.sublist(length);
      // A newer user input removes the earlier turn's YouTube parts.
      if (_youtubeEnabled &&
          lastUserInputIndex(_messages) >= length &&
          _youtubeCount(prefix) > 0) {
        return (counts: call(), boundary: null, measuredPrefix: null);
      }
      final tailOwners = {for (final m in tail) m[imageContextOwnerKey]}
        ..remove(null);
      final retainedImages = [
        for (final image in images)
          if (!tailOwners.contains(image.ownerId)) image,
      ];
      // Extra parts of the measured reply cannot be treated as a new turn.
      if (!prefix.any((m) => tailOwners.contains(m[imageContextOwnerKey])) &&
          (previous != null || _matchesSentImages(retainedImages))) {
        final digest = _digest(prefix, retainedImages);
        if (digest != null && (previous == null || previous.digest == digest)) {
          return (
            boundary: (length: length, digest: digest),
            measuredPrefix: previous != null
                ? null
                : tail.isEmpty
                ? call()
                : _countMessages(prefix, retainedImages, includeTools: true),
            counts: _countMessages(tail, [
              for (final image in images)
                if (tailOwners.contains(image.ownerId)) image,
            ]),
          );
        }
      }
    }
    return (counts: call(), boundary: null, measuredPrefix: null);
  }

  bool _matchesSentImages(List<ContextImageRef> images) {
    final sent = sentInput!;
    if (sent.imageCount != null && sent.imageCount != images.length) {
      return false;
    }
    if (images.isEmpty) return sent.includedImageSources?.isEmpty ?? true;
    final sources = sent.includedImageSources;
    return sources != null &&
        images.every(
          (image) =>
              image.sourceKey != null &&
              image.fileVersion == sent.localImageVersions[image.key],
        ) &&
        const SetEquality<String>().equals(sources, {
          for (final image in images) image.sourceKey!,
        });
  }

  ContextEstimateResult _countMessages(
    List<Map<String, dynamic>> messages,
    List<ContextImageRef> refs, {
    bool includeTools = false,
  }) {
    final preview = ContextAssemblyPreview.fromApiMessages(
      apiMessages: messages,
      youtubeEnabled: _youtubeEnabled,
      tools: includeTools ? _requestTools : const [],
      mcpToolNames: {
        if (includeTools)
          for (final tool in mcpTools)
            if (tool['function'] case {'name': final String name}) name,
      },
      images: refs,
    );
    return ContextEstimateJob(
      preview: preview,
      kind: kind,
      supportsVideoInput: supportsVideoInput,
    ).call();
  }

  // A queued send can already follow the reply when the first preview runs.
  // Verify the actual sent prefix and replayed reply before trusting its usage.
  int _sentPrefixLength() {
    final sent = sentInput;
    final reply = measuredReply;
    const deep = DeepCollectionEquality();
    if (sent == null ||
        reply == null ||
        sent.messages.length >= _messages.length ||
        !deep.equals(sent.tools, _requestTools)) {
      return 0;
    }
    for (var i = 0; i < sent.messages.length; i++) {
      final projected = Map.of(_messages[i]);
      MessageBuilderService.stripInternalRevisionTags(projected);
      if (!deep.equals(projected, sent.messages[i])) return 0;
    }
    var end = sent.messages.length;
    var offset = 0;
    var sawAssistant = false;
    while (end < _messages.length &&
        _messages[end][imageContextOwnerKey] == reply.id) {
      final m = _messages[end++];
      if (m['role'] != 'assistant') continue;
      sawAssistant = true;
      final text = extractApiMessageText(m['content']);
      // Claude and Gemini drop blank text blocks on tool-call messages.
      if (kind != ProviderKind.openai &&
          m['tool_calls'] is List &&
          text.trim().isEmpty) {
        continue;
      }
      if (!reply.text.startsWith(text, offset)) return 0;
      offset += text.length;
    }
    return sawAssistant && offset == reply.text.length ? end : 0;
  }

  String? _digest(
    List<Map<String, dynamic>> messages,
    List<ContextImageRef> refs,
  ) {
    // Stream JSON straight into SHA-256 on the counting isolate. In
    // particular, don't retain or allocate another serialized long transcript.
    late Digest digest;
    final sink = sha256.startChunkedConversion(
      ChunkedConversionSink<Digest>.withCallback(
        (values) => digest = values.single,
      ),
    );
    try {
      JsonUtf8Encoder().startChunkedConversion(sink)
        ..add([
          messages,
          _requestTools,
          [for (final tool in mcpTools) (tool['function'] as Map?)?['name']],
          [
            for (final image in refs)
              [
                image.ownerId,
                image.key,
                image.fileVersion,
                image.sourceKey,
                image.width,
                image.height,
              ],
          ],
        ])
        ..close();
      return digest.toString();
    } on JsonUnsupportedObjectError {
      return null;
    }
  }
}

class ContextEstimateResult {
  const ContextEstimateResult({
    required this.system,
    required this.injections,
    required this.history,
    required this.tools,
    required this.attachments,
    required this.memory,
    required this.worldBook,
    required this.skills,
    required this.workspace,
    required this.search,
    required this.mcpTools,
  });

  final int system;
  final int injections;
  final int history;
  final int tools;
  final int attachments;
  final int memory;
  final int worldBook;
  final int skills;
  final int workspace;
  final int search;
  final int mcpTools;
  int get total =>
      system +
      injections +
      history +
      tools +
      attachments +
      memory +
      worldBook +
      skills +
      workspace +
      search +
      mcpTools;
}

ContextEstimateResult estimateContextBuckets(ContextEstimateJob job) {
  var attachments = job.videoCount * estimateImageTokens(job.kind);
  for (final image in job.images) {
    attachments += estimateImageTokens(
      job.kind,
      width: image.width,
      height: image.height,
    );
  }
  return ContextEstimateResult(
    system: estimateTokens(job.systemText),
    injections: estimateTokens(job.injectionsText),
    history: estimateTokens(job.historyText),
    tools: estimateToolsTokens(job.tools),
    memory: estimateTokens(job.memoryText),
    worldBook: estimateTokens(job.worldBookText),
    skills: estimateTokens(job.skillsText),
    workspace: estimateTokens(job.workspaceText),
    search: estimateTokens(job.searchText),
    mcpTools: estimateToolsTokens(job.mcpTools),
    attachments: attachments,
  );
}

List<ContextImageRef> imageRefsFromApiMessages(
  List<Map<String, dynamic>> apiMessages, {
  List<ChatMessage> sourceMessages = const [],
}) {
  final images = <ContextImageRef>[];
  for (final message in apiMessages) {
    for (final ref in parseInternalMediaRefs(
      message[MessageBuilderService.internalMediaPathsKey],
    )) {
      if (isVideoMime(mimeForInternalMediaRef(ref))) continue;
      images.add(
        ContextImageRef(
          ownerId: message[imageContextOwnerKey] as String?,
          key: ref.uri,
        ),
      );
    }
  }
  if (images.isNotEmpty) return images;
  for (final message in sourceMessages) {
    for (final part in message.parts) {
      if (part is ImagePart &&
          !part.unavailable &&
          part.uri.trim().isNotEmpty) {
        images.add(ContextImageRef(ownerId: message.id, key: part.uri));
      }
    }
  }
  return images;
}

bool assistantTurnHadTools({
  required ChatMessage assistantMessage,
  List<Map<String, dynamic>> toolEvents = const [],
}) {
  return assistantMessage.parts.any((part) => part is ToolCallPart) ||
      toolEvents.isNotEmpty;
}

/// Whether the next request will send this turn's reasoning back.
bool replaysAssistantReasoning({
  required ReasoningReplayPolicy replay,
  required ChatMessage assistantMessage,
  List<Map<String, dynamic>> toolEvents = const [],
}) {
  return replay == ReasoningReplayPolicy.all ||
      (replay == ReasoningReplayPolicy.toolTurns &&
          assistantTurnHadTools(
            assistantMessage: assistantMessage,
            toolEvents: toolEvents,
          ));
}

/// Visible assistant text plus reasoning only when it will be replayed.
/// Tool payloads are never counted: they already sit in [TokenUsage.promptTokens].
int estimateFinalAssistantTokens({
  required ChatMessage assistantMessage,
  required ReasoningReplayPolicy replay,
  List<Map<String, dynamic>> toolEvents = const [],
}) {
  final tail = assistantMessage.parts.any((part) => part is ToolCallPart)
      ? buildAssistantToolHistory(assistantMessage.parts)
      : null;
  final tokens = estimateTokens(tail?.content ?? assistantMessage.content);
  if (!replaysAssistantReasoning(
    replay: replay,
    assistantMessage: assistantMessage,
    toolEvents: toolEvents,
  )) {
    return tokens;
  }
  final reasoning = tail != null && tail.messages.isNotEmpty
      ? tail.reasoning
      : assistantMessage.reasoningText ?? tail?.reasoning;
  return tokens + estimateTokens(reasoning?.trim() ?? '');
}

/// Context size after a completed turn: last-request prompt + final completion,
/// minus reasoning that will not be replayed. When the API omits completion
/// tokens, fall back to [estimateFinalAssistantTokens].
int contextTokensAfterTurn({
  required TokenUsage usage,
  required ChatMessage assistantMessage,
  required ReasoningReplayPolicy replay,
  List<Map<String, dynamic>> toolEvents = const [],
}) {
  if (usage.completionTokens > 0) {
    var used = usage.promptTokens + usage.completionTokens;
    if (!replaysAssistantReasoning(
          replay: replay,
          assistantMessage: assistantMessage,
          toolEvents: toolEvents,
        ) &&
        usage.reasoningTokens > 0) {
      used -= usage.reasoningTokens;
    }
    return used < 0 ? 0 : used;
  }
  return usage.promptTokens +
      estimateFinalAssistantTokens(
        assistantMessage: assistantMessage,
        replay: replay,
        toolEvents: toolEvents,
      );
}
