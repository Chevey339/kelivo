import '../../../core/services/subagent/delegation.dart';
import '../../../core/models/carried_original.dart';
import '../../../core/models/native_compaction.dart';
import '../../../core/services/api/request_image_context.dart';
import '../../../l10n/app_localizations.dart';
import '../../intelligent_ui/host/ui_user_context_parts.dart';
import '../../intelligent_ui/models/ui_context_attachment.dart';
import '../../../utils/utf16_safe_cut.dart';
import '../../chat/utils/thinking_tag_parser.dart';
import 'package:Kelivo/core/providers/external_mounts_provider.dart';
import 'dart:convert';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import '../../../core/database/chat_database_repository.dart';
import '../../../core/models/todo_list.dart';
import '../../../core/services/todo/todo_prompts.dart';
import '../../../core/models/assistant.dart';
import '../../../core/models/chat_input_data.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/context_operation.dart';
import '../../../core/models/message_part.dart';
import '../../../core/models/conversation.dart';
import '../../../core/models/world_book.dart';
import '../../../core/models/conversation_prompt_settings.dart';
import '../../../core/services/world_book_activation.dart';
import '../../../core/providers/memory_provider.dart';
import '../../../core/providers/environment_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/providers/user_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/chat/document_text_extractor.dart';
import '../../../utils/mcp_structured_image.dart';
import '../../../core/services/chat/prompt_transformer.dart';
import '../../../core/services/logging/context_log_models.dart';
import '../../../core/services/memory/memory_block_builder.dart';
import '../../../core/services/memory/memory_profile_history.dart';
import '../../../core/services/memory/memory_prompts.dart';
import '../../../core/services/memory/memory_snapshot.dart';
import '../../../core/models/skills_binding.dart';
import '../../../core/providers/workspace_provider.dart';
import '../../../core/services/search/search_tool_service.dart';
import '../../../core/services/skills/skills_service.dart';
import '../../../core/services/workspace/workspace_runtime.dart';
import '../../../core/services/workspace/workspace_tools_service.dart';
import '../../../core/providers/instruction_injection_provider.dart';
import '../../../core/providers/world_book_provider.dart';
import '../../../core/services/api/builtin_tools.dart';
import '../../../core/services/api/providers/claude/claude_container.dart';
import '../../../core/services/api/providers/claude/claude_history.dart';
import '../../../core/services/api/providers/claude/claude_thinking_recovery.dart';
import '../../../core/services/api/providers/google_gemini.dart';
import '../../../core/models/assistant_regex.dart';
import '../../../core/utils/multimodal_input_utils.dart';
import '../../../utils/assistant_regex.dart';
import '../../../utils/markdown_media_sanitizer.dart';
import 'ocr_service.dart';
import 'assistant_tool_history.dart';
import '../../../core/services/api/providers/openai/responses_history.dart';

void _removeGoogleToolSignatures(Map<String, dynamic> message) {
  void removeFromMetadata(Map<String, dynamic> target) {
    final metadata = target['metadata'];
    if (metadata is! Map) return;
    final google = metadata['google'];
    if (google is! Map) return;
    final part = google['part'];
    if (part is! Map) return;
    // Copy only the changed maps so replay never alters persisted tool data.
    target['metadata'] = {
      ...metadata,
      'google': {
        ...google,
        'part': Map<String, dynamic>.from(part)
          ..remove('thoughtSignature')
          ..remove('thought_signature'),
      },
    };
  }

  removeFromMetadata(message);
  final calls = message['tool_calls'];
  if (calls is List) {
    for (final call in calls.cast<Map<String, dynamic>>()) {
      removeFromMetadata(call);
    }
  }
}

/// Result of §7.6 memory-prefix resolution.
///
/// [persistHash] separates "leave the stored hash alone" from "store [hash]".
/// Clearing needs that distinction: when the last visible memory disappears the
/// turn injects nothing yet must still record that the context now carries no
/// snapshot, which is a null [hash] rather than an absent write.
typedef MemoryPrefixResolution = ({
  String prefix,
  String? hash,
  bool persistHash,
  String? snapshotKind,
});

const MemoryPrefixResolution _noMemoryPrefix = (
  prefix: '',
  hash: null,
  persistHash: false,
  snapshotKind: null,
);

/// Memory injection state shared by the messages assembled in one request.
///
/// Persisted conversations could read all of this back from the database, but
/// temporary ones are never written there, so without a pass-scoped record each
/// message would look like the first and re-inject the same snapshot.
class MemoryInjectionPass {
  MemoryInjectionPass({this.retainedSnapshotCarriers});

  /// Frozen snapshot carriers actually retained in this request. A null value
  /// lets standalone prompt resolution consult the stored history instead.
  final Set<String>? retainedSnapshotCarriers;

  /// Revision ids that received a memory block during this request.
  final Set<String> snapshotCarriers = <String>{};

  /// The most recent hash injected during this request, if any.
  String? get injectedHash => _injectedHash;
  String? _injectedHash;

  /// Whether [injectedHash] has been set, distinguishing "none yet" from a
  /// legitimately null hash.
  bool get hasInjectedHash => _hasInjectedHash;
  bool _hasInjectedHash = false;

  void recordInjectedHash(String? hash) {
    _injectedHash = hash;
    _hasInjectedHash = true;
  }

  /// What injection would emit right now, once it has been computed. Reused so
  /// a request that resolves the state and then decides not to inject does not
  /// read it a second time on the way out.
  MemorySnapshotState? get currentSnapshot => _currentSnapshot;
  MemorySnapshotState? _currentSnapshot;

  void recordCurrentSnapshot(MemorySnapshotState snapshot) {
    _currentSnapshot = snapshot;
  }
}

/// Service for building API messages from conversation state.
///
/// This service handles:
/// - Building API messages list from chat history
/// - Processing user messages (documents, OCR, templates)
/// - Injecting system prompts
/// - Injecting memory and recent chats context
/// - Injecting search prompts
/// - Injecting instruction prompts
/// - Applying context limits
/// - Inlining local images for model context
class MessageBuilderService {
  static const String internalMediaPathsKey = multimodalInternalMediaPathsKey;
  static const String internalRevisionIdKey = multimodalInternalRevisionIdKey;

  MessageBuilderService({
    required this.chatService,
    required this.contextProvider,
    this.chatRepository,
    this.ocrHandler,
    this.ocrPrefetch,
    this.providerArtifactLookup,
    DocumentExtractionCache? documentCache,
  }) : documentCache = documentCache ?? DocumentExtractionCache();

  final ChatService chatService;
  bool Function(String parent, String messageId, String callId)?
  isDelegationActive;

  /// Optional override for `promptContent` freeze and §7.6 injection.
  /// When null, falls back to [ChatService.chatRepositoryOrNull].
  final ChatDatabaseRepository? chatRepository;

  ChatDatabaseRepository? get _repo =>
      chatRepository ?? chatService.chatRepositoryOrNull;

  /// Build context (used for accessing providers via context.read)
  final BuildContext contextProvider;

  String _quotedContent(ChatMessage message) => message.quotes.isEmpty
      ? message.content
      : message.quotedContent(
          AppLocalizations.of(contextProvider)!.selectionQuoteMarker,
        );

  /// OCR handler for processing images (optional, injected from home_page)
  final Future<String?> Function(
    List<String> imagePaths, {
    String? revisionId,
    OcrPrepareSession? session,
    String? requestId,
  })?
  ocrHandler;

  /// Optional batch prefetch of persisted OCR before per-message processing.
  final Future<OcrPrepareSession> Function({
    required List<String> revisionIds,
    required List<String> imagePaths,
  })?
  ocrPrefetch;

  /// OCR text wrapper function
  String Function(String ocrText)? ocrTextWrapper;

  /// Provider state stored against an assistant message (a container id, a
  /// Gemini thought signature), by kind. It rides along under an internal key
  /// the provider strips.
  final String? Function(ChatMessage message, String kind)?
  providerArtifactLookup;

  String? _providerArtifact(ChatMessage message, String kind) {
    // Native replay data follows the frozen message, including an explicitly
    // empty snapshot. A later LRU eviction or stream update must not change it.
    if (message.hasProviderArtifactSnapshot) {
      return message.providerArtifactSnapshot[kind];
    }
    return providerArtifactLookup?.call(message, kind);
  }

  final DocumentExtractionCache documentCache;

  /// Read-only, bounded context for a result that will be published later.
  /// In particular, World Book timers and prompt/memory receipts are not written.
  Future<List<Map<String, dynamic>>> buildDetachedTextContext({
    required Assistant assistant,
    required Conversation? conversation,
    required String modelId,
    required SettingsProvider settings,
  }) async {
    final limit = assistant.limitContextMessages
        ? assistant.contextMessageSize.clamp(1, 64)
        : 64;
    final history = conversation == null
        ? <ChatMessage>[]
        : await profileAwareHistory(
            await chatService.loadSelectedContextMessages(
              conversation.id,
              limit: limit,
            ),
            includeUserProfile: assistant.canUseUserProfile,
            repository: _repo,
          );
    if (history.any((m) => m.isStreaming)) throw StateError('in_flight');
    final messages = <Map<String, dynamic>>[];
    final summaries = history.where(ContextOperation.isSummary).toList();
    var remaining =
        (32000 - summaries.fold<int>(0, (sum, m) => sum + m.content.length))
            .clamp(0, 32000);
    for (final message in history.reversed.where(
      (m) => !ContextOperation.isSummary(m),
    )) {
      if (message.role != 'user' && message.role != 'assistant') continue;
      if (remaining <= 0) break;
      final raw = message.role == 'assistant'
          ? ThinkingTagParser.parseWithRanges(message.content).visibleContent
          : _quotedContent(message);
      if (raw.trim().isEmpty) continue;
      final text = truncateHeadTailUtf16Safe(
        raw,
        remaining,
        marker: '\n[…truncated…]\n',
      );
      remaining -= text.length;
      messages.insert(0, {'role': message.role, 'content': text});
    }
    messages.insertAll(0, [
      for (final summary in summaries)
        {'role': 'user', 'content': summary.content, '_contextSummary': true},
    ]);
    if (conversation == null) {
      for (final message in assistant.presetMessages) {
        messages.add({'role': message.role, 'content': message.content});
      }
    }
    final promptConversation =
        conversation ??
        Conversation(
          title: '',
          assistantId: assistant.id,
          extras:
              chatService.newConversationExtras?.call(assistant.id) ?? const {},
        );
    injectSystemPrompt(
      messages,
      assistant,
      modelId,
      conversation: promptConversation,
    );
    if (conversation?.summary?.trim().isNotEmpty == true &&
        conversation!.truncateIndex < 0 &&
        chatService
            .contextOperationsFor(conversation.id)
            .every((op) => op.revoked) &&
        conversation.lastSummarizedMessageCount ==
            await chatService.resolveMessageCount(conversation.id)) {
      appendToSystemMessage(
        messages,
        'Conversation summary:\n${conversation.summary}',
        source: ContextSource.systemPrompt,
      );
    }
    final memory = await detachedMemoryPrefix(
      assistant: assistant,
      settings: settings,
    );
    if (memory.isNotEmpty) {
      appendToSystemMessage(
        messages,
        memory,
        source: ContextSource.memoryRules,
      );
    }
    await injectInstructionPrompts(
      messages,
      assistant.id,
      conversation: promptConversation,
      conversationScoped: assistant.allowConversationPromptInjection,
    );
    await injectWorldBookPrompts(
      messages,
      assistant.id,
      conversation: promptConversation,
      conversationScoped: assistant.allowConversationPromptInjection,
      sourceMessages: history,
      persistActivation: false,
    );
    stripInternalRevisionIds(messages);
    return messages;
  }

  /// Collapse message versions to show only selected version per group.
  List<ChatMessage> collapseVersions(
    List<ChatMessage> items,
    Map<String, int> versionSelections,
  ) {
    final Map<String, List<ChatMessage>> byGroup =
        <String, List<ChatMessage>>{};
    final List<String> order = <String>[];

    for (final m in items) {
      final gid = (m.groupId ?? m.id);
      final list = byGroup.putIfAbsent(gid, () {
        order.add(gid);
        return <ChatMessage>[];
      });
      list.add(m);
    }

    // Sort each group by version
    for (final e in byGroup.entries) {
      e.value.sort((a, b) => a.version.compareTo(b.version));
    }

    // Select the appropriate version from each group
    final out = <ChatMessage>[];
    for (final gid in order) {
      final vers = byGroup[gid]!;
      final sel = versionSelections[gid];
      ChatMessage? selected;
      if (sel != null) {
        for (final candidate in vers) {
          if (candidate.version == sel) {
            selected = candidate;
            break;
          }
        }
      }
      out.add(selected ?? vers.last);
    }

    return out;
  }

  /// Build API messages list from current conversation state.
  ///
  /// Receives projected history and collapses versions. Attachments come from parts.
  /// [preserveToolTurns] replays each persisted tool round as its own turn.
  /// [responsesScope] selects native Responses replay for matching artifacts.
  /// [claudeSource] keeps ordinary Claude blocks on their original model.
  /// [googleProviderId] limits Gemini signatures to their original provider.
  List<Map<String, dynamic>> buildApiMessages({
    required List<ChatMessage> messages,
    required Map<String, int> versionSelections,
    required Conversation? currentConversation,
    Set<String> imageFilteredRevisions = const {},
    bool includeToolMessages = false,
    bool preserveToolTurns = false,
    ResponsesReplayScope? responsesScope,
    ({String providerId, String modelId})? claudeSource,
    String? googleProviderId,
  }) {
    final source = collapseVersions(messages, versionSelections);

    final out = <Map<String, dynamic>>[];

    void identify(Map<String, dynamic> message, String id) {
      message[imageContextOwnerKey] = id;
      if (message['role'] == 'tool') {
        final metadata = <String, dynamic>{
          ...?(message['metadata'] as Map?)?.cast<String, dynamic>(),
          imageContextOwnerKey: id,
        };
        metadata.putIfAbsent(
          imageContextCallKey,
          () => message['tool_call_id'],
        );
        message['metadata'] = metadata;
      }
    }

    late final deliveredReports = <String>{
      for (final m in source)
        if (m.subagentReportBatch case final batch?) batch,
    };
    bool alreadyDelivered(Object? batch) => deliveredReports.contains(batch);
    final thinkingRecovery = ClaudeThinkingRecovery();
    for (final m in source) {
      if (isCarriedMessageId(m.id)) {
        final media = mediaRefsFromParts(m);
        final message = <String, dynamic>{
          'role': m.role,
          'content': m.content,
          '_contextSummary': true,
          imageContextOwnerKey: m.id,
          if (m.providerArtifactSnapshot[carriedArtifactKind]
              case final frozen?)
            carriedWireKey: jsonDecode(frozen),
          if (media.isNotEmpty) internalMediaPathsKey: media,
          if (m.providerArtifactSnapshot[carriedImageHandlesKey]
              case final handles?)
            carriedImageHandlesKey: jsonDecode(handles),
          if (m.providerArtifactSnapshot.containsKey(
            carriedTextOnlyArtifactKind,
          )) ...{
            carriedTextOnlyKey: true,
            multimodalInternalLiteralTextKey: m.content,
          },
        };
        ContextSegmentTags.replaceWithSingle(
          message,
          source: ContextSource.chatHistory,
          length: m.content.length,
        );
        out.add(message);
        continue;
      }
      final native = NativeCompactionPayload.forMessage(m);
      if (native != null) {
        out.add({
          'role': 'user',
          'content': '',
          '_contextSummary': true,
          imageContextOwnerKey: m.id,
          nativeCompactionMessageKey: native.toJson(),
          if (m.providerArtifactSnapshot[nativeUserSourcesKey]
              case final sources?)
            nativeUserSourcesKey: jsonDecode(sources),
        });
        continue;
      }
      final messageStart = out.length;
      final matchesClaudeSource =
          claudeSource != null &&
          m.providerId == claudeSource.providerId &&
          m.modelId == claudeSource.modelId;
      final omitClaudeSignatures = claudeSource != null && !matchesClaudeSource;
      final omitGoogleSignatures =
          m.role == 'assistant' &&
          googleProviderId != null &&
          m.providerId != googleProviderId;
      if (includeToolMessages &&
          !preserveToolTurns &&
          m.role == 'assistant' &&
          !omitClaudeSignatures) {
        thinkingRecovery.readArtifact(
          _providerArtifact(m, claudeThinkingRecoveryArtifactKind),
        );
      }
      if (m.role == 'assistant' &&
          includeToolMessages &&
          responsesScope != null) {
        final history = buildResponsesHistory(
          payload: _providerArtifact(m, responsesTurnArtifactKind),
          scope: responsesScope,
          toolEvents: chatService.getToolEventsForMessage(m),
          content: m.content,
        );
        if (history != null) {
          _restoreDelegateReports(m, history, alreadyDelivered);
          for (final message in history) {
            identify(message, m.id);
            ContextSegmentTags.replaceWithSingle(
              message,
              source: message['role'] == 'tool'
                  ? ContextSource.toolResult
                  : message['tool_calls'] is List
                  ? ContextSource.toolCall
                  : ContextSource.chatHistory,
              length: (message['content'] ?? '').toString().length,
            );
          }
          out.addAll(history);
          continue;
        }
      }
      var content = _quotedContent(m);
      if (m.subagentReportBatch != null) {
        content = Delegation.backgroundReportPrompt(m.content);
      }
      var hasClaudeToolTurn = false;
      // Signed native blocks belong to the provider/model that produced them.
      // Tool turns carry their artifact on the tool-call message below.
      final plainClaudeTurn =
          includeToolMessages &&
              !preserveToolTurns &&
              m.role == 'assistant' &&
              matchesClaudeSource &&
              chatService.getToolEventsForMessage(m).isEmpty
          ? _providerArtifact(m, claudeTurnArtifactKind)
          : null;
      String? assistantReasoningContent;
      dynamic reasoningDetails;
      if (m.role == 'assistant') {
        assistantReasoningContent = _reasoningContentForToolContinuation(m);
        reasoningDetails = _reasoningDetailsForApi(m);
      }
      if (includeToolMessages && m.role == 'assistant' && preserveToolTurns) {
        final history = buildAssistantToolHistory(m.parts);
        _restoreDelegateReports(m, history.messages, alreadyDelivered);
        for (final message in history.messages) {
          identify(message, m.id);
          ContextSegmentTags.replaceWithSingle(
            message,
            source: message['role'] == 'tool'
                ? ContextSource.toolResult
                : ContextSource.toolCall,
            length: (message['content'] ?? '').toString().length,
          );
        }
        out.addAll(history.messages);
        content = history.content;
        // Persisted parts own the position and exact bytes of each thinking
        // block. The scalar spans all rounds and must not be repeated here.
        if (m.parts.any(
          (part) => part is ReasoningPart || part is ToolCallPart,
        )) {
          assistantReasoningContent = history.reasoning;
        }
        if (content.isEmpty && history.reasoning == null) {
          reasoningDetails = null;
        }
      } else if (includeToolMessages && m.role == 'assistant') {
        final events = chatService.getToolEventsForMessage(m);
        if (events.isNotEmpty) {
          // Tool-call history is only valid once every call has a result.
          final hasPendingToolEvent = events.any((e) => e['content'] == null);
          if (!hasPendingToolEvent) {
            final calls = <Map<String, dynamic>>[];
            final toolMessages = <Map<String, dynamic>>[];

            for (int i = 0; i < events.length; i++) {
              final e = events[i];
              final metadata = e['metadata'] is Map
                  ? Map<String, dynamic>.from(e['metadata'] as Map)
                  : null;
              if (omitClaudeSignatures) metadata?.remove('anthropic');
              final name = (e['name'] ?? '').toString().trim();
              if (name.isEmpty) continue;
              final rawId = (e['id'] ?? '').toString().trim();
              final id = rawId.isNotEmpty
                  ? rawId
                  : 'call_${m.id.substring(0, m.id.length < 8 ? m.id.length : 8)}_$i';

              Map<String, dynamic> args = const <String, dynamic>{};
              final a = e['arguments'];
              if (a is Map) {
                args = a.map((k, v) => MapEntry(k.toString(), v));
              }
              String argumentsJson = '{}';
              try {
                argumentsJson = jsonEncode(args);
              } catch (_) {}

              calls.add({
                'id': id,
                'type': 'function',
                'function': {'name': name, 'arguments': argumentsJson},
                if (metadata != null || e['server'] == true)
                  'metadata': {
                    ...?metadata,
                    if (e['server'] == true) 'server': true,
                  },
              });

              final c = e['content'];
              toolMessages.add({
                'role': 'tool',
                'name': name,
                'tool_call_id': id,
                'content': toolResultContentForModel(c?.toString()),
                if (metadata != null) 'metadata': metadata,
              });
            }

            _restoreDelegateReports(m, toolMessages, alreadyDelivered);
            if (calls.isNotEmpty) {
              final assistantToolMessage = <String, dynamic>{
                'role': 'assistant',
                'content': '\n\n',
                'tool_calls': calls,
              };
              final turn = omitClaudeSignatures
                  ? null
                  : _providerArtifact(m, claudeTurnArtifactKind);
              if (turn != null && turn.isNotEmpty) {
                assistantToolMessage[multimodalInternalClaudeTurnKey] = turn;
                hasClaudeToolTurn = claudeSource != null;
              }
              // Also here: a turn that ran code and then said nothing has no
              // final message below to carry the container.
              final container = omitClaudeSignatures
                  ? null
                  : _providerArtifact(m, claudeContainerArtifactKind);
              if (container != null && container.isNotEmpty) {
                assistantToolMessage[multimodalInternalClaudeContainerKey] =
                    container;
              }
              if (assistantReasoningContent?.isNotEmpty == true) {
                assistantToolMessage['reasoning_content'] =
                    assistantReasoningContent;
              }
              // The persisted reasoning_details belong to the final round of
              // this message; attaching them to this synthetic pre-tool
              // assistant message as well would replay the same reasoning
              // twice, which OpenRouter/Anthropic reject. Only the final
              // assistant message below carries them.
              ContextSegmentTags.replaceWithSingle(
                assistantToolMessage,
                source: ContextSource.toolCall,
                length: (assistantToolMessage['content'] ?? '')
                    .toString()
                    .length,
              );
              for (final toolMessage in toolMessages) {
                ContextSegmentTags.replaceWithSingle(
                  toolMessage,
                  source: ContextSource.toolResult,
                  length: (toolMessage['content'] ?? '').toString().length,
                );
              }
              identify(assistantToolMessage, m.id);
              out.add(assistantToolMessage);
              for (final toolMessage in toolMessages) {
                identify(toolMessage, m.id);
              }
              out.addAll(toolMessages);
            }
          }
        }
      }

      if (omitGoogleSignatures) {
        content = extractGeminiThoughtMeta(content).cleanedText;
        for (final message in out.skip(messageStart)) {
          _removeGoogleToolSignatures(message);
        }
      }

      final mediaRefs = mediaRefsFromParts(m);
      // Pure-attachment turns have empty text content but still must be sent.
      // Document FileParts are omitted from mediaRefs (they travel via
      // document extraction), so also keep messages that still have a usable
      // ImagePart/FilePart for processUserMessagesForApi to inject text.
      if (content.isEmpty &&
          (assistantReasoningContent?.isEmpty ?? true) &&
          reasoningDetails == null &&
          (plainClaudeTurn?.isEmpty ?? true) &&
          !hasClaudeToolTurn &&
          mediaRefs.isEmpty &&
          !imageFilteredRevisions.contains(m.id) &&
          !_hasUsableAttachmentPart(m)) {
        continue;
      }
      final role = m.role == 'assistant' ? 'assistant' : 'user';
      final message = <String, dynamic>{'role': role, 'content': content};
      if (role == 'user') {
        if (ContextOperation.isSummary(m)) {
          message['_contextSummary'] = true;
        } else {
          message[internalRevisionIdKey] = m.id;
        }
        final frozenUi = UiUserContextParts.read(m.parts).context;
        if (frozenUi != null) {
          message[multimodalInternalLiteralTextKey] = frozenUi.exactText;
        }
      } else {
        if (plainClaudeTurn?.isNotEmpty == true) {
          message[multimodalInternalClaudeTurnKey] = plainClaudeTurn;
        }
        final container = omitClaudeSignatures
            ? null
            : _providerArtifact(m, claudeContainerArtifactKind);
        if (container != null && container.isNotEmpty) {
          message[multimodalInternalClaudeContainerKey] = container;
        }
        final signature = _providerArtifact(
          m,
          geminiThoughtSignatureArtifactKind,
        );
        if (!omitGoogleSignatures &&
            signature != null &&
            signature.isNotEmpty) {
          message[multimodalInternalGeminiThoughtSignatureKey] = signature;
        }
      }
      if (mediaRefs.isNotEmpty) {
        message[internalMediaPathsKey] = mediaRefs;
      }
      if (role == 'user') {
        final documentRefs = documentRefsFromParts(m);
        if (documentRefs.isNotEmpty) {
          message[multimodalInternalDocumentPathsKey] = documentRefs;
        }
      }
      if (assistantReasoningContent?.isNotEmpty == true) {
        message['reasoning_content'] = assistantReasoningContent;
      }
      if (reasoningDetails != null) {
        message['reasoning_details'] = reasoningDetails;
      }
      ContextSegmentTags.replaceWithSingle(
        message,
        source: ContextSource.chatHistory,
        length: content.length,
      );
      identify(message, m.id);
      out.add(message);
    }

    // Carry the cumulative state on the last message so subsequent context
    // trimming and textless assistant replies cannot lose the recovery.
    final recoveryArtifact = thinkingRecovery.artifact;
    if (out.isNotEmpty && recoveryArtifact != null) {
      out.last[multimodalInternalClaudeThinkingRecoveryKey] = recoveryArtifact;
    }
    return out;
  }

  /// Collect structured `_kelivo_media_paths` entries from image/file parts.
  ///
  /// Skips unavailable parts. Document (non-media) FileParts are omitted — they
  /// travel through document extraction, or as [documentRefsFromParts] for a
  /// provider that takes the file itself.
  static List<Map<String, dynamic>> mediaRefsFromParts(ChatMessage message) {
    final refs = <Map<String, dynamic>>[];
    for (final part in message.parts) {
      if (part is ImagePart) {
        if (part.unavailable ||
            (part.generationItemId != null && message.role != 'user')) {
          continue;
        }
        final uri = part.uri.trim();
        if (uri.isEmpty) continue;
        refs.add(encodeInternalMediaRef(uri: uri, mime: part.mime));
      } else if (part is FilePart) {
        if (part.unavailable) continue;
        final uri = part.uri.trim();
        if (uri.isEmpty) continue;
        final effectiveMime = resolveMediaAttachmentMime(
          explicitMime: part.mime ?? '',
          fileName: part.name,
          path: uri,
        );
        if (!(isImageMime(effectiveMime) ||
            isAudioMime(effectiveMime) ||
            isVideoMime(effectiveMime))) {
          continue;
        }
        // Prefer resolved media mime over stale generics like
        // application/octet-stream stored on the part.
        refs.add(
          encodeInternalMediaRef(
            uri: uri,
            mime: effectiveMime.isEmpty ? null : effectiveMime,
          ),
        );
      }
    }
    return refs;
  }

  /// Collect `_kelivo_document_paths` entries: the FileParts that
  /// [mediaRefsFromParts] leaves out.
  static List<Map<String, dynamic>> documentRefsFromParts(ChatMessage message) {
    final refs = <Map<String, dynamic>>[];
    for (final part in message.parts) {
      if (part is! FilePart || part.unavailable) continue;
      final uri = part.uri.trim();
      if (uri.isEmpty) continue;
      final mime = resolveMediaAttachmentMime(
        explicitMime: part.mime ?? '',
        fileName: part.name,
        path: uri,
      );
      if (isImageMime(mime) || isAudioMime(mime) || isVideoMime(mime)) {
        continue;
      }
      refs.add(
        encodeInternalDocumentRef((uri: uri, name: part.name, mime: mime)),
      );
    }
    return refs;
  }

  /// True when the message still has a non-unavailable image/file attachment
  /// that should survive into API preparation even without media refs.
  static bool _hasUsableAttachmentPart(ChatMessage message) {
    for (final part in message.parts) {
      if (part is ImagePart && !part.unavailable) {
        if (part.uri.trim().isNotEmpty) return true;
      } else if (part is FilePart && !part.unavailable) {
        if (part.uri.trim().isNotEmpty) return true;
      }
    }
    return false;
  }

  /// Remove internal keys before provider requests.
  void stripInternalRevisionIds(List<Map<String, dynamic>> apiMessages) {
    for (final message in apiMessages) {
      stripInternalRevisionTags(message);
    }
  }

  static void stripInternalRevisionTags(Map<String, dynamic> message) {
    message.remove(internalRevisionIdKey);
    message.remove('_contextSummary');
    message.remove(kelivoContextSegmentsKey);
  }

  void _tagFrozenUserPrompt(
    Map<String, dynamic> message, {
    required String payload,
    required bool carriesMemorySnapshot,
  }) {
    if (!carriesMemorySnapshot) {
      ContextSegmentTags.replaceWithSingle(
        message,
        source: ContextSource.chatHistory,
        length: payload.length,
      );
      return;
    }
    final split = MemoryBlockBuilder.splitInjectedPrefix(payload);
    if (split != null && split.rest.isNotEmpty) {
      ContextSegmentTags.write(message, [
        ContextSegmentTags.item(
          source: ContextSource.memorySnapshot,
          length: split.prefix.length,
          meta: {'kind': split.kind},
        ),
        ContextSegmentTags.item(
          source: ContextSource.chatHistory,
          length: split.rest.length,
        ),
      ]);
      return;
    }
    ContextSegmentTags.replaceWithSingle(
      message,
      source: ContextSource.memorySnapshot,
      length: payload.length,
    );
  }

  ChatMessage? _latestPersistedMessage(ChatMessage message) {
    final persisted = chatService.getMessages(message.conversationId);
    for (final candidate in persisted) {
      if (candidate.id == message.id) return candidate;
    }
    return null;
  }

  String _reasoningContentForToolContinuation(ChatMessage message) {
    String pick(ChatMessage candidate) {
      final direct = candidate.reasoningText ?? '';
      if (direct.isNotEmpty) return direct;

      final raw = (candidate.reasoningSegmentsJson ?? '').trim();
      if (raw.isEmpty) return '';
      try {
        final decoded = jsonDecode(raw);
        final segmentsRaw = switch (decoded) {
          Map<String, dynamic> map => map['segments'],
          List<dynamic> list => list,
          _ => null,
        };
        if (segmentsRaw is! List) return '';
        final parts = <String>[];
        for (final item in segmentsRaw) {
          if (item is! Map) continue;
          final text = (item['text'] ?? '').toString();
          if (text.isNotEmpty) parts.add(text);
        }
        return parts.join();
      } catch (_) {
        return '';
      }
    }

    final fromMessage = pick(message);
    if (fromMessage.isNotEmpty) return fromMessage;

    final persisted = _latestPersistedMessage(message);
    if (persisted == null) return '';
    return pick(persisted);
  }

  /// Extract persisted vendor reasoning details (OpenRouter-style
  /// `reasoning_details`, may carry thinking signatures) so they can be
  /// echoed back to the provider on later turns.
  dynamic _reasoningDetailsForApi(ChatMessage message) {
    dynamic pick(ChatMessage candidate) {
      final raw = (candidate.reasoningSegmentsJson ?? '').trim();
      if (raw.isEmpty) return null;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) return null;
        final details = decoded['reasoningDetails'];
        if (details is List && details.isNotEmpty) return details;
      } catch (_) {}
      return null;
    }

    final fromMessage = pick(message);
    if (fromMessage != null) return fromMessage;

    final persisted = _latestPersistedMessage(message);
    if (persisted == null) return null;
    return pick(persisted);
  }

  /// Parse attachments from structured [ChatMessage.parts].
  ///
  /// Parts-only contract for API request building. Content-marker decode is
  /// not performed here — migration owns that via the legacy decoder.
  ChatInputData parseInputFromMessage(
    ChatMessage message, {
    bool includeMediaFilePathsAsImages = true,
  }) {
    final contextParts = message.role == 'user'
        ? UiUserContextParts.read(message.parts)
        : null;
    final images = <String>[];
    final docs = <DocumentAttachment>[];
    final textParts = <String>[];
    for (final part in contextParts?.body ?? message.parts) {
      if (part is TextPart) {
        textParts.add(part.text);
      } else if (part is ImagePart) {
        // Unavailable parts stay in persisted history for UI placeholders but
        // must not enter API media paths.
        if (part.unavailable) continue;
        final uri = part.uri.trim();
        if (uri.isNotEmpty) images.add(uri);
      } else if (part is FilePart) {
        if (part.unavailable) continue;
        final doc = DocumentAttachment(
          path: part.uri,
          fileName: part.name,
          mime: part.mime ?? '',
        );
        docs.add(doc);
        final effectiveMime = _effectiveAttachmentMime(doc);
        if (includeMediaFilePathsAsImages &&
            (isImageMime(effectiveMime) ||
                isVideoMime(effectiveMime) ||
                isAudioMime(effectiveMime)) &&
            part.uri.trim().isNotEmpty) {
          images.add(part.uri.trim());
        }
      }
    }
    return ChatInputData(
      text: textParts.join().trim(),
      quotes: message.quotes,
      imagePaths: images,
      documents: docs,
      uiContext: contextParts?.context == null
          ? null
          : UiContextAttachment.history(contextParts!.context!),
    );
  }

  /// Build [ChatInputData] from an API map when no [ChatMessage] is available.
  ///
  /// Uses content text plus [internalMediaPathsKey] only — no marker decode.
  ChatInputData parseInputFromApiMap(
    Map<String, dynamic> message, {
    bool includeMediaFilePathsAsImages = true,
  }) {
    final text = (message['content'] ?? '').toString();
    final mediaRefs = parseInternalMediaRefs(message[internalMediaPathsKey]);
    final mediaPaths = [for (final ref in mediaRefs) ref.uri];
    if (!includeMediaFilePathsAsImages) {
      return ChatInputData(text: text.trim(), imagePaths: mediaPaths);
    }
    final images = <String>[];
    final docs = [
      for (final ref in parseInternalDocumentRefs(
        message[multimodalInternalDocumentPathsKey],
      ))
        DocumentAttachment(path: ref.uri, fileName: ref.name, mime: ref.mime),
    ];
    for (final ref in mediaRefs) {
      final path = ref.uri;
      final mime = (ref.mime != null && ref.mime!.trim().isNotEmpty)
          ? ref.mime!.trim()
          : inferMediaMimeFromSource(path);
      if (isAudioMime(mime) || isVideoMime(mime)) {
        final name = path.split(RegExp(r'[\\/]')).last;
        docs.add(
          DocumentAttachment(
            path: path,
            fileName: name.isEmpty ? 'file' : name,
            mime: mime,
          ),
        );
        images.add(path);
      } else {
        images.add(path);
      }
    }
    return ChatInputData(
      text: text.trim(),
      imagePaths: images,
      documents: docs,
    );
  }

  String _effectiveAttachmentMime(DocumentAttachment attachment) {
    return resolveDocumentAttachmentMime(attachment);
  }

  /// True when [apiMessages] still carries attachments that
  /// [processUserMessagesForApi] may have to extract or OCR.
  ///
  /// Deliberately a superset: a frozen prompt can still turn the work into a
  /// no-op. A false result, however, guarantees there is no file work at all —
  /// the remaining cost (frozen prompt reads, memory injection, templating) is
  /// not file parsing and must never raise the parsing indicator.
  bool hasPendingAttachmentWork(
    List<Map<String, dynamic>> apiMessages,
    SettingsProvider settings, {
    Conversation? conversation,
    List<ChatMessage>? sourceMessages,
    bool sandboxDataFiles = false,
    bool nativePdfInput = false,
    Map<String, AttachmentInfo> workspaceAttachments = const {},
    bool useWorkspaceForDocuments = true,
  }) {
    final bool ocrActive =
        settings.ocrEnabled &&
        settings.ocrModelProvider != null &&
        settings.ocrModelId != null &&
        ocrHandler != null;

    for (final message in apiMessages) {
      if (message['role'] != 'user') continue;
      // WorldBook lore also uses role=user; only persisted input carries a
      // revision id and can hold attachments.
      final revisionId = (message[internalRevisionIdKey] ?? '')
          .toString()
          .trim();
      if (revisionId.isEmpty) continue;
      final chatMessage = _resolveChatMessage(
        revisionId: revisionId,
        conversation: conversation,
        sourceMessages: sourceMessages,
      );
      final parsed = chatMessage != null
          ? parseInputFromMessage(chatMessage)
          : parseInputFromApiMap(message);

      final mediaPaths = <String>{};
      for (final document in parsed.documents) {
        final mime = _effectiveAttachmentMime(document);
        if (isImageMime(mime) || (nativePdfInput && isPdfMime(mime))) continue;
        if (isVideoMime(mime) || isAudioMime(mime)) {
          final path = document.path.trim();
          if (path.isNotEmpty) mediaPaths.add(path);
          continue;
        }
        if (useWorkspaceForDocuments &&
            workspaceAttachments.containsKey(document.path)) {
          continue;
        }
        if (sandboxDataFiles &&
            isSandboxDataFile(fileName: document.fileName, mime: mime)) {
          continue;
        }
        // A document that still needs text extraction.
        return true;
      }
      if (!ocrActive) continue;
      for (final rawPath in parsed.imagePaths) {
        final path = rawPath.trim();
        if (path.isEmpty || mediaPaths.contains(path)) continue;
        // An image OCR still has to read.
        return true;
      }
    }
    return false;
  }

  // Carried copies bypass ordinary prompts. Add only the time, after any
  // profile filtering, and keep the separate Responses input in sync.
  void _appendCarriedTime(
    Map<String, dynamic> message,
    DateTime timestamp,
    Assistant assistant,
  ) {
    final text = message['content'] as String;
    if (MemoryPrompts.hasTimeTag(text)) return;
    final tag = MemoryPrompts.formatCurrentTimeTag(
      timestamp,
      useIso8601: assistant.useIso8601TimeFormat,
    );
    final suffix = '\n\n$tag';
    final content = '$text$suffix';
    message['content'] = content;
    message[multimodalInternalLiteralTextKey] = content;
    ContextSegmentTags.append(
      message,
      source: ContextSource.chatHistory,
      length: suffix.length,
    );
    if (message[carriedWireKey] case final Map<String, dynamic> wire) {
      message[carriedWireKey] = appendCarriedWireSuffix(wire, suffix);
    }
  }

  /// Process user messages in apiMessages: prefer frozen `promptContent`, else
  /// assemble (docs/OCR → memory prefix → template → time) and freeze (§8).
  ///
  /// With [sandboxDataFiles], data files (see [isSandboxDataFile]) are left
  /// out of the prompt for the provider to hand to its sandbox, and a message
  /// carrying one is not frozen: the frozen prompt is provider-neutral, and a
  /// later regeneration on a provider without a sandbox needs the text back.
  ///
  /// Workspace attachment paths are added to their owning messages after
  /// prompt freezing and memory refresh, using the current workspace mapping.
  /// [useWorkspaceForDocuments] requires read_file or shell; paths remain
  /// visible even when the available tools cannot read document contents.
  ///
  /// Returns the image paths from the last user message (for API call).
  /// [previewOnly] reads frozen prompts and resolves memory without writing
  /// prompts or triggering document extraction / OCR for unfrozen attachments.
  Future<List<String>> processUserMessagesForApi(
    List<Map<String, dynamic>> apiMessages,
    SettingsProvider settings,
    Assistant? assistant, {
    Conversation? conversation,
    List<ChatMessage>? sourceMessages,
    Set<String> imageFilteredRevisions = const {},
    bool sandboxDataFiles = false,
    bool nativePdfInput = false,
    bool previewOnly = false,
    Map<String, AttachmentInfo> workspaceAttachments = const {},
    bool useWorkspaceForDocuments = true,
  }) async {
    late final l10n = lookupAppLocalizations(
      basicLocaleListResolution(
        settings.isFollowingSystemLocale
            ? WidgetsBinding.instance.platformDispatcher.locales
            : [settings.appLocale],
        AppLocalizations.supportedLocales,
      ),
    );
    final textLimitBytes = settings.textAttachmentLimitBytes;
    final bool ocrActive =
        settings.ocrEnabled &&
        settings.ocrModelProvider != null &&
        settings.ocrModelId != null;

    List<String>? lastUserImagePaths;

    // Only real persisted user messages carry an internal revision ID.
    // WorldBook lore may also use role=user and must not be treated as chat input.
    bool isPersistedUserMessage(Map<String, dynamic> message) {
      if (message['role'] != 'user') return false;
      return (message[internalRevisionIdKey] ?? '')
          .toString()
          .trim()
          .isNotEmpty;
    }

    // Find last real user message index (skip injected lore).
    int lastUserIdx = -1;
    for (int i = apiMessages.length - 1; i >= 0; i--) {
      if (isPersistedUserMessage(apiMessages[i])) {
        lastUserIdx = i;
        break;
      }
    }

    final persistedRevisionIds = <String>[
      for (final message in apiMessages)
        if (isPersistedUserMessage(message))
          (message[internalRevisionIdKey] ?? '').toString().trim(),
    ];
    final storedPrompts = _repo == null
        ? null
        : await _repo!.getMessagePrompts(persistedRevisionIds);

    // Decide which frozen prompts survive before any memory injection. A PDF
    // sent natively drops its extracted text and the snapshot frozen with it;
    // that database row must no longer count as memory in this request.
    final nativePdfRevisionIds = <String>{};
    if (nativePdfInput) {
      for (final message in apiMessages) {
        if (!isPersistedUserMessage(message)) continue;
        final revisionId = message[internalRevisionIdKey].toString().trim();
        final chatMessage = _resolveChatMessage(
          revisionId: revisionId,
          conversation: conversation,
          sourceMessages: sourceMessages,
        );
        final input = chatMessage != null
            ? parseInputFromMessage(chatMessage)
            : parseInputFromApiMap(message);
        if (input.documents.any(
          (d) => isPdfMime(_effectiveAttachmentMime(d)),
        )) {
          nativePdfRevisionIds.add(revisionId);
        }
      }
    }
    final frozenPrompts = {
      if (storedPrompts != null)
        for (final entry in storedPrompts.entries)
          if (!nativePdfRevisionIds.contains(entry.key)) entry.key: entry.value,
    };

    // Filtered frozen prompts may reuse per-image OCR even in a preview.
    OcrPrepareSession? ocrSession;
    if (ocrPrefetch != null &&
        ((!previewOnly && ocrActive) || imageFilteredRevisions.isNotEmpty)) {
      final revisionIds = <String>[];
      final allImagePaths = <String>{};
      for (final message in apiMessages) {
        if (!isPersistedUserMessage(message)) continue;
        final revisionId = (message[internalRevisionIdKey] ?? '')
            .toString()
            .trim();
        final frozen = frozenPrompts[revisionId];
        if (frozen != null) {
          if (!imageFilteredRevisions.contains(revisionId) ||
              !OcrService.hasOcrBlock(frozen.payload)) {
            continue;
          }
        } else if (previewOnly || !ocrActive) {
          continue;
        }
        final revisionForParse = revisionId;
        final chatForParse = _resolveChatMessage(
          revisionId: revisionForParse,
          conversation: conversation,
          sourceMessages: sourceMessages,
        );
        final parsedUser = chatForParse != null
            ? parseInputFromMessage(chatForParse)
            : parseInputFromApiMap(message);
        final videoPaths = <String>{
          for (final d in parsedUser.documents)
            if (isVideoMime(_effectiveAttachmentMime(d))) d.path.trim(),
        }..removeWhere((p) => p.isEmpty);
        final audioPaths = <String>{
          for (final d in parsedUser.documents)
            if (isAudioMime(_effectiveAttachmentMime(d))) d.path.trim(),
        }..removeWhere((p) => p.isEmpty);
        final ocrTargets = parsedUser.imagePaths
            .map((p) => p.trim())
            .where(
              (p) =>
                  p.isNotEmpty &&
                  !videoPaths.contains(p) &&
                  !audioPaths.contains(p),
            )
            .toSet();
        if (ocrTargets.isEmpty) continue;
        if (revisionId.isNotEmpty) revisionIds.add(revisionId);
        allImagePaths.addAll(ocrTargets);
      }
      if (allImagePaths.isNotEmpty) {
        try {
          ocrSession = await ocrPrefetch!(
            revisionIds: revisionIds,
            imagePaths: allImagePaths.toList(growable: false),
          );
        } catch (_) {
          ocrSession = null;
        }
      }
    }

    final injectionPass = MemoryInjectionPass(
      retainedSnapshotCarriers: {
        for (final entry in frozenPrompts.entries)
          if (entry.value.carriesMemorySnapshot) entry.key,
      },
    );

    // Revision ids whose payload really came from memory injection. Format
    // alone must never decide this: a user who pastes a snapshot copied out of
    // the context log would otherwise have that text treated as an internal
    // block and stripped off their message.
    final snapshotRevisionIds = <String>{};
    final workspaceAttachmentPrompts = <int, String>{};
    late final carriedTimes = {
      for (final m in sourceMessages ?? const <ChatMessage>[])
        if (m.id.startsWith(carriedPrefix) &&
            m.timestamp != unknownCarriedTimestamp &&
            !m.providerArtifactSnapshot.containsKey(carriedFrozenInputKey))
          m.id: m.timestamp,
    };

    for (int i = 0; i < apiMessages.length; i++) {
      if (!isPersistedUserMessage(apiMessages[i])) {
        final message = apiMessages[i];
        if (assistant?.appendCurrentTimeToUserMessage == true &&
            message['role'] == 'user' &&
            message[carriedTextOnlyKey] == true) {
          final time = carriedTimes[message[imageContextOwnerKey]];
          if (time != null) _appendCarriedTime(message, time, assistant!);
        }
        continue;
      }
      final revisionId = (apiMessages[i][internalRevisionIdKey] ?? '')
          .toString()
          .trim();
      final chatMessageForParts = _resolveChatMessage(
        revisionId: revisionId,
        conversation: conversation,
        sourceMessages: sourceMessages,
      );
      // Generated reports already carry their origin and structured result.
      // Keep ordinary message templates, regexes and frozen prompts off them.
      if (chatMessageForParts?.subagentReportBatch != null) continue;
      final parsedUser = chatMessageForParts != null
          ? parseInputFromMessage(chatMessageForParts)
          : parseInputFromApiMap(apiMessages[i]);
      final hasNativePdf = nativePdfRevisionIds.contains(revisionId);
      final workspaceFiles = StringBuffer();
      final attachmentPaths = <String>{
        for (final document in parsedUser.documents) document.path,
        ...parsedUser.imagePaths,
      };
      for (final path in attachmentPaths) {
        final local = workspaceAttachments[path];
        if (local == null) continue;
        workspaceFiles
          ..writeln('Attached file: ${local.name}')
          ..writeln('Path: ${local.modelPath} (${local.size} bytes)');
        if (useWorkspaceForDocuments) {
          workspaceFiles.writeln(
            'Use workspace file tools to inspect it as needed.',
          );
        }
      }
      if (workspaceFiles.isNotEmpty) {
        workspaceAttachmentPrompts[i] = workspaceFiles.toString().trimRight();
      }
      final hasWorkspaceDocuments =
          useWorkspaceForDocuments &&
          parsedUser.documents.any(
            (d) =>
                workspaceAttachments.containsKey(d.path) &&
                !(nativePdfInput && isPdfMime(_effectiveAttachmentMime(d))),
          );
      // A local workspace already owns these documents. Do not additionally
      // upload them to a provider's code-execution sandbox.
      if (hasWorkspaceDocuments) {
        final remaining =
            parseInternalDocumentRefs(
                  apiMessages[i][multimodalInternalDocumentPathsKey],
                )
                .where(
                  (ref) =>
                      !workspaceAttachments.containsKey(ref.uri) ||
                      (nativePdfInput &&
                          isPdfMime(
                            resolveMediaAttachmentMime(
                              explicitMime: ref.mime,
                              fileName: ref.name,
                              path: ref.uri,
                            ),
                          )),
                )
                .toList();
        if (remaining.isEmpty) {
          apiMessages[i].remove(multimodalInternalDocumentPathsKey);
        } else {
          apiMessages[i][multimodalInternalDocumentPathsKey] = remaining
              .map(encodeInternalDocumentRef)
              .toList();
        }
      }
      final videoPaths = <String>{
        for (final d in parsedUser.documents)
          if (isVideoMime(_effectiveAttachmentMime(d))) d.path.trim(),
      }..removeWhere((p) => p.isEmpty);
      final audioPaths = <String>{
        for (final d in parsedUser.documents)
          if (isAudioMime(_effectiveAttachmentMime(d))) d.path.trim(),
      }..removeWhere((p) => p.isEmpty);

      final mimeByPath = <String, String>{};
      if (chatMessageForParts != null) {
        for (final part in chatMessageForParts.parts) {
          if (part is ImagePart) {
            if (part.unavailable) continue;
            final uri = part.uri.trim();
            if (uri.isEmpty) continue;
            // Prefer resolved media mime over stale generics like
            // application/octet-stream stored on the part.
            final fileName = uri.split(RegExp(r'[\\/]')).last;
            final effectiveMime = resolveMediaAttachmentMime(
              explicitMime: part.mime ?? '',
              fileName: fileName.isEmpty ? uri : fileName,
              path: uri,
            );
            if (effectiveMime.isNotEmpty) mimeByPath[uri] = effectiveMime;
          } else if (part is FilePart) {
            if (part.unavailable) continue;
            final uri = part.uri.trim();
            if (uri.isEmpty) continue;
            final effectiveMime = _effectiveAttachmentMime(
              DocumentAttachment(
                path: uri,
                fileName: part.name,
                mime: part.mime ?? '',
              ),
            );
            if (effectiveMime.isNotEmpty) mimeByPath[uri] = effectiveMime;
          }
        }
      } else {
        for (final ref in parseInternalMediaRefs(
          apiMessages[i][internalMediaPathsKey],
        )) {
          final uri = ref.uri.trim();
          if (uri.isEmpty) continue;
          final fileName = uri.split(RegExp(r'[\\/]')).last;
          final effectiveMime = resolveMediaAttachmentMime(
            explicitMime: ref.mime ?? '',
            fileName: fileName.isEmpty ? uri : fileName,
            path: uri,
          );
          if (effectiveMime.isNotEmpty) mimeByPath[uri] = effectiveMime;
        }
        for (final d in parsedUser.documents) {
          final path = d.path.trim();
          final mime = _effectiveAttachmentMime(d);
          if (path.isNotEmpty && mime.isNotEmpty) {
            mimeByPath.putIfAbsent(path, () => mime);
          }
        }
      }

      final messageMediaPaths = <Map<String, dynamic>>[];
      final seenPaths = <String>{};
      for (final rawPath in parsedUser.imagePaths) {
        final path = rawPath.trim();
        if (path.isEmpty || !seenPaths.add(path)) continue;
        if (ocrActive &&
            !videoPaths.contains(path) &&
            !audioPaths.contains(path)) {
          continue;
        }
        final mime = mimeByPath[path];
        messageMediaPaths.add(encodeInternalMediaRef(uri: path, mime: mime));
      }
      if (messageMediaPaths.isEmpty) {
        apiMessages[i].remove(internalMediaPathsKey);
      } else {
        apiMessages[i][internalMediaPathsKey] = messageMediaPaths;
      }

      // Capture image paths from last user message (from parts).
      if (i == lastUserIdx &&
          lastUserImagePaths == null &&
          parsedUser.imagePaths.isNotEmpty) {
        lastUserImagePaths = List<String>.of(parsedUser.imagePaths);
      }

      final canRunOcr = !previewOnly && ocrActive && ocrHandler != null;
      Future<String?> describeImages({bool cacheOnly = false}) async {
        final targets = {
          for (final path in parsedUser.imagePaths.map((p) => p.trim()))
            if (path.isNotEmpty &&
                !videoPaths.contains(path) &&
                !audioPaths.contains(path))
              path,
        };
        if (targets.isEmpty) return '';
        if (cacheOnly) {
          return ocrSession?.cachedTextForPaths(targets, revisionId);
        }
        return ocrHandler!(
          targets.toList(),
          revisionId: revisionId.isEmpty ? null : revisionId,
          session: ocrSession,
          requestId: conversation?.id,
        );
      }

      String wrapOcr(String text) =>
          (ocrTextWrapper ?? OcrService.formatOcrBlock)(text);

      // Reuse the frozen text and replace only its OCR for filtered requests.
      final existing = frozenPrompts[revisionId];
      if (existing != null) {
        var sendPayload = _legacyAwareFrozenPayload(
          payload: existing.payload,
          carriesMemorySnapshot: existing.carriesMemorySnapshot,
          settings: settings,
        );
        final carriesSnapshot =
            existing.carriesMemorySnapshot && sendPayload == existing.payload;
        if (imageFilteredRevisions.contains(revisionId) &&
            OcrService.hasOcrBlock(sendPayload)) {
          final text = await describeImages(cacheOnly: !canRunOcr);
          sendPayload = OcrService.replaceOcrBlocks(
            sendPayload,
            text == null || text.trim().isEmpty
                ? ''
                : wrapOcr(text).trimRight(),
          );
        }
        apiMessages[i]['content'] = sendPayload;
        if (carriesSnapshot) snapshotRevisionIds.add(revisionId);
        _tagFrozenUserPrompt(
          apiMessages[i],
          payload: sendPayload,
          carriesMemorySnapshot: carriesSnapshot,
        );
        continue;
      }

      // Apply replace-only regexes at send-time on user text.
      final replacedUserText = applyAssistantRegexes(
        parsedUser.quotes.isEmpty
            ? parsedUser.text
            : parsedUser.quotedText(l10n.selectionQuoteMarker),
        assistant: assistant,
        scope: AssistantRegexScope.user,
        target: AssistantRegexTransformTarget.send,
      );

      // Attachments travel via internalMediaPathsKey / lastUserImagePaths —
      // never re-embed legacy attachment markers into content.
      final ordinaryUser = replacedUserText.trim();
      final frozenUi = parsedUser.uiContext?.text.exactText;
      final cleanedUser = frozenUi == null
          ? ordinaryUser
          : '$frozenUi\n\n$ordinaryUser';

      final filePrompts = StringBuffer();
      var canFreezeDocuments = true;
      for (final d in parsedUser.documents) {
        final effectiveMime = _effectiveAttachmentMime(d);
        if (nativePdfInput && isPdfMime(effectiveMime)) continue;
        if (useWorkspaceForDocuments &&
            workspaceAttachments.containsKey(d.path)) {
          canFreezeDocuments = false;
          continue;
        }
        if (isImageMime(effectiveMime) ||
            isVideoMime(effectiveMime) ||
            isAudioMime(effectiveMime)) {
          continue;
        }
        if (sandboxDataFiles &&
            isSandboxDataFile(fileName: d.fileName, mime: effectiveMime)) {
          canFreezeDocuments = false;
          continue;
        }
        if (previewOnly) continue;
        final DocumentText result;
        try {
          result = await documentCache.read(d, textLimitBytes: textLimitBytes);
        } on AttachmentReadError catch (error) {
          if (error.problem != AttachmentProblem.missing || i == lastUserIdx) {
            rethrow;
          }
          // An expired historical source cannot block new messages. Leave the
          // prompt unfrozen so restoring the file can restore its contents.
          canFreezeDocuments = false;
          continue;
        }
        final hasText = result.text.trim().isNotEmpty;
        if (!hasText && !result.truncated) continue;
        filePrompts.writeln('## user sent a file: ${d.fileName}');
        if (hasText) {
          filePrompts.writeln('<content>');
          filePrompts.writeln('```');
          filePrompts.writeln(result.text);
          filePrompts.writeln('```');
          filePrompts.writeln('</content>');
        }
        if (result.truncated) {
          filePrompts.writeln(l10n.attachmentTruncatedNotice(result.count));
        }
        filePrompts.writeln();
      }

      String merged = (filePrompts.toString() + cleanedUser).trim();
      // Image exclusions are reversible. A prompt built from only some of a
      // revision's images must never replace its original text or OCR.
      var canFreezePrompt =
          !previewOnly &&
          canFreezeDocuments &&
          !hasNativePdf &&
          !imageFilteredRevisions.contains(revisionId);

      if (canRunOcr) {
        final ocrText = await describeImages();
        if (ocrText == null) {
          canFreezePrompt = false;
        } else if (ocrText.trim().isNotEmpty) {
          merged = (wrapOcr(ocrText) + merged).trim();
        }
      }

      final processedBody = merged.isEmpty ? cleanedUser : merged;
      final chatMessage = _resolveChatMessage(
        revisionId: revisionId,
        conversation: conversation,
        sourceMessages: sourceMessages,
      );

      if (conversation != null && chatMessage != null) {
        apiMessages[i]['content'] = await resolvePromptContent(
          message: chatMessage,
          processedUserBody: processedBody,
          assistant: assistant,
          conversation: conversation,
          settings: settings,
          apiMessages: apiMessages,
          pass: injectionPass,
          readFrozenPrompt: false,
          freezePrompt: canFreezePrompt,
        );
      } else {
        // No conversation or no matching stored message: nothing to freeze
        // against, so render the template without a memory prefix.
        final templ =
            (assistant?.messageTemplate ?? '{{ message }}').trim().isEmpty
            ? '{{ message }}'
            : (assistant?.messageTemplate ?? '{{ message }}');
        final now = chatMessage?.timestamp ?? DateTime.now();
        var content = PromptTransformer.applyMessageTemplate(
          templ,
          role: 'user',
          message: processedBody,
          now: now,
        );
        if (assistant?.appendCurrentTimeToUserMessage == true) {
          final timeTag = MemoryPrompts.formatCurrentTimeTag(
            now,
            useIso8601: assistant!.useIso8601TimeFormat,
          );
          content = '$content\n\n$timeTag';
        }
        apiMessages[i]['content'] = content;
      }
    }

    await refreshMemorySnapshots(
      apiMessages,
      assistant: assistant,
      conversation: conversation,
      settings: settings,
      pass: injectionPass,
      snapshotRevisionIds: snapshotRevisionIds
        ..addAll(injectionPass.snapshotCarriers),
    );

    // Keep execution paths out of frozen prompts so rebinding a workspace can
    // resolve them again. Only the owning message receives each descriptor;
    // later uploads do not change the system prompt or earlier message text.
    for (final entry in workspaceAttachmentPrompts.entries) {
      final message = apiMessages[entry.key];
      final body = message['content'] as String;
      message['content'] = body.isEmpty
          ? entry.value
          : '$body\n\n${entry.value}';
    }

    for (final message in apiMessages) {
      if (imageFilteredRevisions.contains(message[imageContextOwnerKey]) &&
          message['content'] == '' &&
          message[internalMediaPathsKey] == null &&
          message[multimodalInternalDocumentPathsKey] == null) {
        message['content'] = excludedImageContextText;
        ContextSegmentTags.replaceWithSingle(
          message,
          source: ContextSource.chatHistory,
          length: excludedImageContextText.length,
        );
      }
    }

    return lastUserImagePaths ?? <String>[];
  }

  /// Leave exactly the live memory snapshot in the request (§7.6).
  ///
  /// A snapshot is frozen into the user message it was injected on and would
  /// otherwise be replayed for the life of the conversation. Every other one is
  /// stale the moment memory changes, and a scope switch makes the staleness
  /// user-visible: entries moved from global to one assistant keep showing up
  /// in another assistant's older conversations, because that conversation's
  /// history still carries the snapshot taken while they were global.
  ///
  /// The freeze rows are left untouched — they record what was actually sent,
  /// and a turn that changes nothing must keep hitting the prompt cache — so
  /// the correction happens on the way out instead: superseded prefixes are
  /// dropped, and when nothing in this request injected a fresh snapshot the
  /// surviving one is brought up to date in place.
  ///
  /// [snapshotRevisionIds] names the messages whose payload really came from
  /// injection. Only those are candidates; text that merely looks like a
  /// snapshot is the user's own and stays untouched.
  Future<void> refreshMemorySnapshots(
    List<Map<String, dynamic>> apiMessages, {
    required Assistant? assistant,
    required Conversation? conversation,
    required SettingsProvider settings,
    required Set<String> snapshotRevisionIds,
    MemoryInjectionPass? pass,
  }) async {
    if (snapshotRevisionIds.isEmpty) return;

    final carriers = <int>[];
    int? injectedThisRequest;
    for (int i = 0; i < apiMessages.length; i++) {
      final message = apiMessages[i];
      if ((message['role'] ?? '').toString() != 'user') continue;
      final revisionId = (message[internalRevisionIdKey] ?? '')
          .toString()
          .trim();
      if (!snapshotRevisionIds.contains(revisionId)) continue;
      final content = message['content'];
      if (content is! String || content.isEmpty) continue;
      if (MemoryBlockBuilder.endOfInjectedPrefix(content) == null) continue;
      carriers.add(i);
      if (pass?.snapshotCarriers.contains(revisionId) ?? false) {
        injectedThisRequest = i;
      }
    }
    if (carriers.isEmpty) return;

    // A snapshot injected during this request is the live one wherever it sits.
    // Position alone would get this wrong: a history message that could not be
    // frozen (a failed OCR, a sandbox data file) is reassembled mid-request and
    // can take the fresh snapshot while an older frozen one follows it.
    int? live = injectedThisRequest;
    String? wanted;
    if (live == null) {
      // Nothing injected — either the state is unchanged, or no new user
      // message forced a decision at all, which is what regenerating an old
      // reply does. The surviving carrier has to prove it is current by holding
      // exactly the snapshot the state produces right now; anything else is
      // rewritten in place, and an empty state rewrites it away.
      //
      // Its own prefix is the only reliable evidence. The conversation's stored
      // hash names whichever snapshot was injected last, which need not be the
      // one that survives here: regenerating an earlier reply cuts the later
      // messages — and the newer snapshot with them — out of the request.
      //
      // The rewrite is deliberately never persisted: the stored hash must keep
      // describing the freeze rows, or the next turn would believe the stale
      // prefix is current and send it untouched.
      if (assistant == null || _repo == null) return;
      final current = assistant.enableMemory && !_legacyMemoryMode(settings)
          ? pass?.currentSnapshot ??
                await currentMemorySnapshot(
                  assistant: assistant,
                  lang: settings.resolvedMemoryPromptLang,
                  settings: settings,
                )
          : null;
      wanted = current == null || current.isEmpty ? '' : current.prefix;
      live = carriers.last;
    }

    for (final i in carriers) {
      final message = apiMessages[i];
      final split = MemoryBlockBuilder.splitInjectedPrefix(
        message['content'] as String,
      );
      if (split == null) continue;
      if (i == live) {
        if (wanted == null || wanted == split.prefix) continue;
        final refreshed = '$wanted${split.rest}';
        message['content'] = refreshed;
        _tagFrozenUserPrompt(
          message,
          payload: refreshed,
          carriesMemorySnapshot: wanted.isNotEmpty,
        );
        continue;
      }
      message['content'] = split.rest;
      ContextSegmentTags.replaceWithSingle(
        message,
        source: ContextSource.chatHistory,
        length: split.rest.length,
      );
    }
  }

  /// The stored message behind an api payload, or null when it cannot be
  /// found.
  ///
  /// [sourceMessages] is the list this request's api payloads were built from
  /// and is checked first. `ChatService.getMessages` only serves conversations
  /// already in its cache, so on a freshly created conversation it returns
  /// nothing and the new message would silently skip memory injection and
  /// freezing — then pick both up a turn later, rewriting history and losing
  /// the prompt cache.
  ///
  /// A synthesized stand-in would have to invent a timestamp, and freezing that
  /// would bake the wrong `{{ time }}` into the prompt forever, so a genuine
  /// miss returns null and stays on the unfrozen render path.
  ChatMessage? _resolveChatMessage({
    required String revisionId,
    required Conversation? conversation,
    required List<ChatMessage>? sourceMessages,
  }) {
    if (revisionId.isEmpty) return null;
    // Prefer the request's source messages even when Conversation is absent —
    // otherwise structured ImagePart/FilePart attachments are dropped and the
    // caller silently falls back to content-only parsing.
    if (sourceMessages != null) {
      for (final candidate in sourceMessages) {
        if (candidate.id == revisionId) return candidate;
      }
    }
    if (conversation == null) return null;
    for (final candidate in chatService.getMessages(conversation.id)) {
      if (candidate.id == revisionId) return candidate;
    }
    return null;
  }

  /// §8.3 immutability contract: return frozen payload or assemble + freeze.
  Future<String> resolvePromptContent({
    required ChatMessage message,
    required String processedUserBody,
    required Assistant? assistant,
    required Conversation conversation,
    required SettingsProvider settings,
    required List<Map<String, dynamic>> apiMessages,
    MemoryInjectionPass? pass,
    bool readFrozenPrompt = true,
    bool freezePrompt = true,
  }) async {
    final repo = _repo;
    final persist =
        repo != null &&
        !chatService.isTemporaryConversation(message.conversationId);
    if (persist && readFrozenPrompt) {
      final existing = await repo.getMessagePrompt(message.id);
      if (existing != null) {
        return _legacyAwareFrozenPayload(
          payload: existing.payload,
          carriesMemorySnapshot: existing.carriesMemorySnapshot,
          settings: settings,
        );
      }
    }

    final memory = assistant == null
        ? _noMemoryPrefix
        : await resolveMemoryPrefix(
            conversation: conversation,
            assistant: assistant,
            apiMessages: apiMessages,
            currentMessageId: message.id,
            lang: settings.resolvedMemoryPromptLang,
            pass: pass,
            settings: settings,
          );
    if (memory.prefix.isNotEmpty) {
      pass?.snapshotCarriers.add(message.id);
    }

    final template = assistant?.messageTemplate ?? '';
    final templ = template.trim().isEmpty ? '{{ message }}' : template;
    final templated = PromptTransformer.applyMessageTemplate(
      templ,
      role: 'user',
      message: processedUserBody,
      now: message.timestamp,
    );
    var timeSuffix = '';
    if (assistant?.appendCurrentTimeToUserMessage == true) {
      final timeTag = MemoryPrompts.formatCurrentTimeTag(
        message.timestamp,
        useIso8601: assistant!.useIso8601TimeFormat,
      );
      timeSuffix = '\n\n$timeTag';
    }
    final finalContent = '${memory.prefix}$templated$timeSuffix';

    for (final apiMessage in apiMessages) {
      if ((apiMessage[internalRevisionIdKey] ?? '').toString() != message.id) {
        continue;
      }
      if (memory.prefix.isNotEmpty) {
        final kind = memory.snapshotKind;
        ContextSegmentTags.write(apiMessage, [
          ContextSegmentTags.item(
            source: ContextSource.memorySnapshot,
            length: memory.prefix.length,
            meta: kind == null ? null : {'kind': kind},
          ),
          ContextSegmentTags.item(
            source: ContextSource.chatHistory,
            length: finalContent.length - memory.prefix.length,
          ),
        ]);
      } else {
        ContextSegmentTags.replaceWithSingle(
          apiMessage,
          source: ContextSource.chatHistory,
          length: finalContent.length,
        );
      }
      break;
    }
    // Temporary drafts never land in message_rows; freezing would violate the
    // message_prompt_rows FK. Assemble in-memory only for those.
    if (persist && freezePrompt) {
      await repo.freezeMessagePrompt(
        revisionId: message.id,
        conversationId: message.conversationId,
        payload: finalContent,
        carriesMemorySnapshot: memory.prefix.isNotEmpty,
        injectedMemoryHash: memory.persistHash
            ? Value(memory.hash)
            : const Value.absent(),
      );
    }

    return finalContent;
  }

  bool _legacyMemoryMode(SettingsProvider? settings) {
    try {
      final resolved = settings ?? contextProvider.read<SettingsProvider>();
      return resolved.legacyMemoryMode;
    } catch (_) {
      return false;
    }
  }

  /// Exact, read-only memory input for preparation and its revision check.
  /// Tool instructions and time-dependent templates are omitted because
  /// detached preparation cannot use memory-management tools.
  Future<String> detachedMemoryPrefix({
    required Assistant assistant,
    required SettingsProvider settings,
  }) async {
    if (!assistant.enableMemory) return '';
    if (settings.legacyMemoryMode) return _legacyMemoryBlock(assistant.id);
    final snapshot = await currentMemorySnapshot(
      assistant: assistant,
      lang: settings.resolvedMemoryPromptLang,
      settings: settings,
    );
    return snapshot != null && !snapshot.isEmpty ? snapshot.prefix : '';
  }

  Future<String> _legacyMemoryBlock(String assistantId) async {
    final memories = contextProvider.read<MemoryProvider>();
    await memories.initialize();
    final buf = StringBuffer();
    buf.writeln('## Memories');
    buf.writeln(
      'These are memories that you can reference in the future conversations.',
    );
    buf.writeln('<memories>');
    for (final memory in memories.getForAssistant(assistantId)) {
      buf.writeln('<record>');
      buf.writeln('<id>${memory.id}</id>');
      buf.writeln('<content>${memory.content}</content>');
      buf.writeln('</record>');
    }
    buf.writeln('</memories>');
    return buf.toString();
  }

  /// Drop a v2 snapshot that was frozen into history while the new memory
  /// system was on. The stored freeze row is left intact so switching back
  /// still hits prompt cache / hash gating.
  String _legacyAwareFrozenPayload({
    required String payload,
    required bool carriesMemorySnapshot,
    required SettingsProvider settings,
  }) {
    if (!settings.legacyMemoryMode || !carriesMemorySnapshot) return payload;
    return MemoryBlockBuilder.splitInjectedPrefix(payload)?.rest ?? payload;
  }

  /// The blocks memory injection would emit right now for [assistant], plus
  /// their hash. Pure state: it decides nothing about whether to inject.
  ///
  /// [isEmpty] means neither a profile field nor a visible memory exists —
  /// distinct from the hash, which is a perfectly good hash of two empty
  /// blocks. Always a full snapshot: a superseded one is stripped from history
  /// rather than left in place for an update block to correct.
  Future<MemorySnapshotState?> currentMemorySnapshot({
    required Assistant assistant,
    required MemoryPromptLang lang,
    SettingsProvider? settings,
  }) async {
    final repo = _repo;
    if (repo == null) return null;

    SettingsProvider? resolvedSettings = settings;
    if (resolvedSettings == null) {
      try {
        resolvedSettings = contextProvider.read<SettingsProvider>();
      } catch (_) {}
    }
    final maxItems =
        resolvedSettings?.memoryInjectionMaxItems ??
        SettingsProvider.defaultMemoryInjectionMaxItems;

    return readMemorySnapshot(
      repository: repo,
      assistant: assistant,
      lang: lang,
      maxItems: maxItems,
    );
  }

  /// §7.6 hash gating + self-healing. Compare hash **before** writing it.
  Future<MemoryPrefixResolution> resolveMemoryPrefix({
    required Conversation conversation,
    required Assistant assistant,
    required List<Map<String, dynamic>> apiMessages,
    required String currentMessageId,
    required MemoryPromptLang lang,
    MemoryInjectionPass? pass,
    SettingsProvider? settings,
  }) async {
    if (_legacyMemoryMode(settings) || !assistant.enableMemory) {
      return _noMemoryPrefix;
    }

    final repo = _repo;
    if (repo == null) {
      return _noMemoryPrefix;
    }

    final current = await currentMemorySnapshot(
      assistant: assistant,
      lang: lang,
      settings: settings,
    );
    if (current == null) return _noMemoryPrefix;
    pass?.recordCurrentSnapshot(current);
    final currentHash = current.hash;

    // Self-healing: any history user message in *this* request carrying a
    // snapshot? Read revision ids before stripInternalRevisionIds; exclude
    // the message being assembled now.
    final historyUserIds = <String>[];
    for (final message in apiMessages) {
      if ((message['role'] ?? '').toString() != 'user') continue;
      final revisionId = (message[internalRevisionIdKey] ?? '')
          .toString()
          .trim();
      if (revisionId.isEmpty || revisionId == currentMessageId) continue;
      historyUserIds.add(revisionId);
    }
    final retainedCarriers = pass?.retainedSnapshotCarriers;
    final hasSnapshot =
        historyUserIds.any(
          (id) => pass?.snapshotCarriers.contains(id) ?? false,
        ) ||
        (retainedCarriers != null
            ? historyUserIds.any(retainedCarriers.contains)
            : await repo.anyPromptCarriesMemorySnapshot(historyUserIds));

    // CRITICAL: compare against the prior hash BEFORE any write (appendix §6).
    // Writing first makes currentHash == injectedMemoryHash and no change is
    // ever detected again.
    //
    // Read from the database, not from [conversation]: callers hand us
    // `conversation.copyWith(...)` and nothing ever loads this column back into
    // the model, so the cached value is stale forever and every turn would look
    // like a change.
    //
    // A hash already injected earlier in this same request wins, because
    // temporary conversations are never persisted and would otherwise read
    // null for every message and repeat an identical snapshot on each one.
    final previousHash = pass != null && pass.hasInjectedHash
        ? pass.injectedHash
        : await repo.getConversationInjectedMemoryHash(conversation.id);

    // Nothing visible left. The snapshots already frozen into history are
    // dropped on the way out by [refreshMemorySnapshots], so no update
    // block has to announce the emptiness — but the conversation must record
    // that its context now carries no snapshot at all. Skipping that write
    // would leave the hash of the vanished snapshot behind, and re-adding the
    // same content later would hash equal to it and never be injected again.
    if (current.isEmpty) {
      if (!hasSnapshot && previousHash == null) return _noMemoryPrefix;
      pass?.recordInjectedHash(null);
      return (
        prefix: '',
        hash: null,
        // Already cleared on an earlier turn: recording it again would rewrite
        // the same null every turn the memory stays empty.
        persistHash: previousHash != null,
        snapshotKind: null,
      );
    }

    // Already the snapshot in context, and a message still carries it.
    if (hasSnapshot && currentHash == previousHash) return _noMemoryPrefix;

    // The hash lands in the database through freezeMessagePrompt, in the same
    // transaction as the prompt row.
    pass?.recordInjectedHash(currentHash);
    return (
      prefix: current.prefix,
      hash: currentHash,
      persistHash: true,
      snapshotKind: 'full',
    );
  }

  /// Inject system prompt into apiMessages.
  void injectSystemPrompt(
    List<Map<String, dynamic>> apiMessages,
    Assistant? assistant,
    String modelId, {
    Conversation? conversation,
    DateTime? promptTime,
  }) {
    final prompt = ConversationPromptSettings.fromExtras(
      conversation?.extras ?? const {},
    ).effectiveSystemPrompt(assistant);
    if (assistant != null && prompt.trim().isNotEmpty) {
      final vars = PromptTransformer.buildPlaceholders(
        context: contextProvider,
        assistant: assistant,
        modelId: modelId,
        modelName: modelId,
        userNickname: contextProvider.read<UserProvider>().name,
        now: promptTime,
      );
      final sys = PromptTransformer.replacePlaceholders(prompt, vars);
      final sysMessage = <String, dynamic>{'role': 'system', 'content': sys};
      ContextSegmentTags.replaceWithSingle(
        sysMessage,
        source: ContextSource.systemPrompt,
        length: sys.length,
      );
      apiMessages.insert(0, sysMessage);
    }
  }

  /// Inject §11 memory rules into the system message.
  ///
  /// Pure function of `(enableMemory, allowPastConversationRecall, lang,
  /// user template)` — must not vary with memory content or the clock (§11.1).
  /// Generation assembles persona, memory, search, instructions, workspace and
  /// skills in that order. World Book scans just after instructions, prepends
  /// before-persona entries, and appends after-persona entries after skills.
  /// Memory snapshots and optional timestamps remain on user messages.
  Future<void> injectMemoryAndRecentChats(
    List<Map<String, dynamic>> apiMessages,
    Assistant? assistant, {
    SettingsProvider? settings,
    String? currentConversationId,
  }) async {
    try {
      if (assistant == null) return;
      if (_legacyMemoryMode(settings)) {
        await _injectLegacyMemoryAndRecentChats(
          apiMessages,
          assistant,
          settings: settings,
          currentConversationId: currentConversationId,
        );
        return;
      }
      // The two gates are independent: chat_search is registered on
      // allowPastConversationRecall alone, so its rules cannot ride along with
      // the long-term memory rules or the tool ships without instructions.
      final wantsMemoryRules = assistant.enableMemory;
      final wantsRecallRules = assistant.allowPastConversationRecall;
      if (!wantsMemoryRules && !wantsRecallRules) return;

      final resolved = settings ?? contextProvider.read<SettingsProvider>();
      final lang = resolved.resolvedMemoryPromptLang;
      final buf = StringBuffer();
      if (wantsMemoryRules) {
        final rules = lang == MemoryPromptLang.zh
            ? resolved.memoryRulesPromptZh
            : resolved.memoryRulesPromptEn;
        buf.write(rules.trim());
      }
      if (wantsRecallRules) {
        if (buf.isNotEmpty) buf.write('\n\n');
        buf.write(MemoryPrompts.rulesPastConversationRecallFor(lang));
      }
      appendToSystemMessage(
        apiMessages,
        buf.toString(),
        source: ContextSource.memoryRules,
      );
    } catch (_) {}
  }

  Future<void> _injectLegacyMemoryAndRecentChats(
    List<Map<String, dynamic>> apiMessages,
    Assistant assistant, {
    SettingsProvider? settings,
    String? currentConversationId,
  }) async {
    if (assistant.enableMemory) {
      final resolved = settings ?? contextProvider.read<SettingsProvider>();
      final memory = await _legacyMemoryBlock(assistant.id);
      final buf = StringBuffer(memory);
      final template = resolved.resolvedMemoryPromptLang == MemoryPromptLang.zh
          ? resolved.legacyMemoryPromptZh
          : resolved.legacyMemoryPromptEn;
      buf.writeln(
        template.replaceAll(MemoryPrompts.legacyCurrentTimePlaceholder, ''),
      );
      appendToSystemMessage(
        apiMessages,
        buf.toString(),
        source: ContextSource.memoryRules,
      );
    }
    if (assistant.allowPastConversationRecall) {
      final chats = chatService.getAllConversations();
      final excludeId =
          currentConversationId ?? chatService.currentConversationId;
      final parentId = excludeId == null
          ? null
          : chatService.getConversation(excludeId)?.subagent?['parent'];
      final relevantChats = chats
          .where(
            (c) =>
                c.assistantId == assistant.id &&
                c.id != excludeId &&
                c.id != parentId,
          )
          .where((c) => c.title.trim().isNotEmpty)
          .take(10)
          .toList();
      if (relevantChats.isNotEmpty) {
        final sb = StringBuffer();
        sb.writeln('<recent_chats>');
        sb.writeln('这是用户最近的一些对话标题和摘要，你可以参考这些内容了解用户偏好和关注点');
        for (final c in relevantChats) {
          sb.writeln('<conversation>');
          // Format: timestamp: title || summary
          final timestamp = c.updatedAt.toIso8601String().substring(0, 10);
          final title = c.title.trim();
          final summary = (c.summary ?? '').trim();
          if (summary.isNotEmpty) {
            sb.writeln('  $timestamp: $title || $summary');
          } else {
            sb.writeln('  $timestamp: $title');
          }
          sb.writeln('</conversation>');
        }
        sb.writeln('</recent_chats>');
        appendToSystemMessage(
          apiMessages,
          sb.toString(),
          source: ContextSource.memoryRules,
        );
      }
    }
  }

  /// Inject search tool usage prompt into apiMessages.
  void injectSearchPrompt(
    List<Map<String, dynamic>> apiMessages,
    SettingsProvider settings,
    Assistant? assistant,
    bool hasBuiltInSearch,
  ) {
    if (assistant?.searchEnabled == true && !hasBuiltInSearch) {
      final prompt = SearchToolService.getSystemPrompt();
      appendToSystemMessage(
        apiMessages,
        prompt,
        source: ContextSource.searchPrompt,
      );
    }
  }

  /// Inject the task-list (todo_write) prompt and the current active list.
  void injectTodoPrompt(
    List<Map<String, dynamic>> apiMessages, {
    required Assistant? assistant,
    required Conversation? conversation,
    required bool zh,
  }) {
    if (assistant == null || !assistant.todoEnabled) return;
    if (conversation == null) return;
    if (conversation.extras['subagent'] != null) return;
    final custom = assistant.todoPrompt.trim();
    final prompt = custom.isNotEmpty
        ? custom
        : TodoPrompts.defaultPrompt(zh: zh);
    if (prompt.isEmpty) return;
    final reminder = todoReminderText(
      TodoState.fromExtras(conversation.extras),
    );
    final cancelNote = (conversation.extras[todoCancelNoteExtraKey] ?? '')
        .toString()
        .trim();
    final parts = <String>[
      prompt,
      if (reminder.isNotEmpty) reminder,
      if (cancelNote.isNotEmpty) cancelNote,
    ];
    appendToSystemMessage(
      apiMessages,
      parts.join('\n\n'),
      source: ContextSource.systemPrompt,
    );
  }

  /// Inject instruction injection prompts into apiMessages.
  Future<void> injectInstructionPrompts(
    List<Map<String, dynamic>> apiMessages,
    String? assistantId, {
    Conversation? conversation,
    bool conversationScoped = false,
  }) async {
    try {
      final ip = contextProvider.read<InstructionInjectionProvider>();
      await ip.initialize();
      final prompt = ip.promptFor(
        assistantId,
        instructionIds: conversationScoped
            ? ConversationPromptSettings.fromExtras(
                conversation?.extras ?? const {},
              ).instructionIds
            : null,
      );
      if (prompt.isNotEmpty) {
        appendToSystemMessage(
          apiMessages,
          prompt,
          source: ContextSource.instructionInjection,
        );
      }
    } catch (_) {}
  }

  /// Append workspace facts and report whether they added a system section.
  Future<bool> injectWorkspacePrompt(
    List<Map<String, dynamic>> apiMessages,
    Assistant? assistant, {
    String? conversationId,
    WorkspaceToolContext? workspaceContext,
  }) async {
    try {
      final environmentProvider = contextProvider.read<EnvironmentProvider?>();
      final ctx =
          workspaceContext ??
          await WorkspaceToolsService.resolve(
            externalMounts: contextProvider.read<ExternalMountsProvider?>(),
            conversationId: conversationId,
            workspaceProvider: contextProvider.read<WorkspaceProvider>(),
            runtimeProvider: contextProvider.read<WorkspaceRuntimeProvider>(),
            chatService: chatService,
          );
      if (ctx == null) return false;
      final environment = await environmentProvider?.loadExecutionConfig();
      final fragment = WorkspaceToolsService.buildPromptFragment(
        ctx,
        environmentVariableNames: environment?.variables.keys ?? const [],
      );
      if (fragment.trim().isEmpty) return false;
      appendToSystemMessage(
        apiMessages,
        fragment,
        source: ContextSource.workspace,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Inject the `<available_skills>` list after the workspace prompt.
  Future<bool> injectSkillsPrompt(
    List<Map<String, dynamic>> apiMessages,
    Assistant? assistant, {
    String? conversationId,
    WorkspaceToolContext? workspaceContext,
  }) async {
    try {
      final skillsService = contextProvider.read<SkillsService>();
      await skillsService.loaded;
      List<String>? override;
      if (conversationId != null && conversationId.isNotEmpty) {
        final conversation = chatService.getConversation(conversationId);
        if (conversation != null) {
          override = SkillsBinding.fromExtras(conversation.extras).skillIds;
        }
      }
      final skills = skillsService.resolveForAssistant(
        assistant,
        conversationOverride: override,
      );
      if (skills.isEmpty) return false;
      final skillsModelRoot =
          workspaceContext?.paths.modelSkillsDir ?? '/skills';
      final fragment = buildAvailableSkillsFragment(
        skills,
        skillsModelRoot: skillsModelRoot,
        selectedSkillIds: override ?? assistant?.skillIds ?? const [],
      );
      if (fragment.trim().isEmpty) return false;
      appendToSystemMessage(
        apiMessages,
        fragment,
        source: ContextSource.skills,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Scan once and inject the activated entries at their chosen positions.
  /// Generation defers only the after-persona text until workspace and skills
  /// are present. Detached and compression requests can place it immediately.
  Future<void> injectWorldBookPrompts(
    List<Map<String, dynamic>> apiMessages,
    String? assistantId, {
    Conversation? conversation,
    bool conversationScoped = false,
    List<ChatMessage>? sourceMessages,
    // Historical summaries evaluate only their supplied range, without live
    // activation timers or an expansion back into the current conversation.
    bool restrictToSourceMessages = false,
    bool? scanSummaries,
    bool persistActivation = true,
    void Function(String content)? deferAfterSystemPrompt,
    void Function(int before, int after)? onActivationPersisted,
  }) async {
    final compressionDefaults = contextProvider
        .read<SettingsProvider>()
        .compressionDefaults;
    try {
      List<WorldBook> books = const <WorldBook>[];
      try {
        final wb = contextProvider.read<WorldBookProvider>();
        await wb.initialize();
        books = wb.activeBooksFor(
          assistantId,
          bookIds: conversationScoped
              ? ConversationPromptSettings.fromExtras(
                  conversation?.extras ?? const {},
                ).worldBookIds
              : null,
        );
      } catch (_) {}
      final latest = conversation == null
          ? null
          : chatService.getConversation(conversation.id) ?? conversation;
      final rawState = latest?.extras[WorldBookActivation.extrasKey];
      final previous = !restrictToSourceMessages && rawState is Map
          ? Map<String, dynamic>.from(rawState)
          : <String, dynamic>{};
      // With no active books there is only work if prior activation needs clearing.
      if (books.isEmpty && (!persistActivation || previous.isEmpty)) return;
      bool isChatMessage(ChatMessage message) =>
          (message.role == 'user' || message.role == 'assistant') &&
          (!message.isStreaming ||
              message.content.trim().isNotEmpty ||
              message.parts.any((part) => part is! TextPart));
      var historyMessages = sourceMessages?.where(isChatMessage).toList();
      final usesTiming = books.any(
        (book) => book.entries.any(
          (entry) =>
              entry.enabled &&
              (entry.sticky > 0 || entry.cooldown > 0 || entry.delay > 0),
        ),
      );
      // Generation can hand us a bounded context window. Timers count the whole
      // selected conversation through this request's last message, including on
      // regeneration; future messages and the empty reply placeholder do not count.
      if (usesTiming &&
          !restrictToSourceMessages &&
          conversation != null &&
          historyMessages != null &&
          chatService.initialized) {
        // Context summaries replace request content, not the real-message clock.
        // Locate the last persisted source group so regeneration cannot count
        // future turns. An unsubmitted input in a usage preview follows that
        // prefix; a summary-only preview still represents the current history.
        final requestHistory = historyMessages
            .where((message) => !ContextOperation.isSummary(message))
            .toList();
        final selected = await chatService.loadSelectedMessageProjections(
          conversation.id,
        );
        final selectedByGroup = {
          for (final message in selected)
            ContextHistory.group(message): message,
        };
        final lastRecorded = requestHistory.lastIndexWhere(
          (message) =>
              selectedByGroup.containsKey(ContextHistory.group(message)),
        );
        final cutoff = lastRecorded < 0
            ? null
            : selectedByGroup[ContextHistory.group(
                requestHistory[lastRecorded],
              )];
        final fullHistory = await chatService.loadRawSelectedContextMessages(
          conversation.id,
          limit: await chatService.resolveMessageCount(conversation.id),
          throughRevisionId: cutoff?.id,
        );
        historyMessages = [
          ...fullHistory.where(isChatMessage),
          ...requestHistory.skip(lastRecorded + 1),
        ];
      }
      bool isSummary(Map<String, dynamic> message) {
        final owner = message[imageContextOwnerKey];
        // Carried originals have their own owner and remain eligible to match.
        return owner is String
            ? owner.startsWith(ContextOperation.summaryPrefix)
            : message['_contextSummary'] == true;
      }

      var scanMessages = apiMessages;
      if (apiMessages.any(isSummary)) {
        final include =
            scanSummaries ??
            (conversation == null
                ? compressionDefaults.summaryInWorldBookScan
                : (await chatService.compressionConfig(
                    conversation.id,
                    compressionDefaults,
                  )).summaryInWorldBookScan);
        if (!include) {
          scanMessages = apiMessages
              .where((message) => !isSummary(message))
              .toList();
        }
      }
      final result = WorldBookActivation.evaluate(
        books: books,
        scanMessages: scanMessages,
        history: historyMessages == null
            ? [
                for (final message in apiMessages)
                  if ((message['role'] == 'user' ||
                          message['role'] == 'assistant') &&
                      message['tool_calls'] == null &&
                      (message['content'] ?? '').toString().trim().isNotEmpty)
                    {'role': message['role'], 'content': message['content']},
              ]
            : [
                for (final message in historyMessages)
                  {
                    'role': message.role,
                    'content': message.content,
                    'quotes': [
                      for (final quote in message.quotes) quote.toJson(),
                    ],
                    'attachments': [
                      for (final part in message.parts)
                        if (part is ImagePart || part is FilePart)
                          part.encodePayload(),
                    ],
                  },
              ],
        previous: previous,
      );
      if (persistActivation &&
          conversation != null &&
          ((result.state['effects'] as Map).isNotEmpty ||
              previous.isNotEmpty)) {
        final before = chatService.contextRevision(conversation.id);
        await chatService.updateConversationExtras(conversation.id, (extras) {
          final next = Map<String, dynamic>.from(extras);
          if ((result.state['effects'] as Map).isEmpty) {
            next.remove(WorldBookActivation.extrasKey);
          } else {
            next[WorldBookActivation.extrasKey] = result.state;
          }
          return next;
        });
        onActivationPersisted?.call(
          before,
          chatService.contextRevision(conversation.id),
        );
      }
      final triggered = result.entries;
      if (triggered.isEmpty) return;

      String wrapSystemTag(String content) => '<system>\n$content\n</system>';

      String joinContents(Iterable<WorldBookEntry> items) {
        return items
            .map((e) => e.content.trim())
            .where((c) => c.isNotEmpty)
            .join('\n');
      }

      List<Map<String, dynamic>> createMergedInjectionMessages(
        List<WorldBookEntry> injections, {
        required WorldBookInjectionPosition position,
      }) {
        final byRole = <WorldBookInjectionRole, List<WorldBookEntry>>{};
        for (final e in injections) {
          if (e.content.trim().isEmpty) continue;
          byRole.putIfAbsent(e.role, () => <WorldBookEntry>[]).add(e);
        }

        final result = <Map<String, dynamic>>[];
        for (final role in byRole.keys) {
          final group = byRole[role]!;
          final merged = joinContents(group);
          if (merged.isEmpty) continue;
          final message = role == WorldBookInjectionRole.assistant
              ? <String, dynamic>{'role': 'assistant', 'content': merged}
              : <String, dynamic>{
                  'role': 'user',
                  'content': wrapSystemTag(merged),
                };
          ContextSegmentTags.replaceWithSingle(
            message,
            source: ContextSource.worldBook,
            length: (message['content'] ?? '').toString().length,
            meta: {'position': position.toJson()},
          );
          result.add(message);
        }
        return result;
      }

      int findSafeInsertIndex(List<Map<String, dynamic>> messages, int target) {
        var index = target.clamp(0, messages.length);
        while (index > 0 && index < messages.length) {
          final role = (messages[index]['role'] ?? '').toString();
          if (role != 'tool') break;
          index--;
        }
        return index;
      }

      final byPosition = <WorldBookInjectionPosition, List<WorldBookEntry>>{};
      for (final t in triggered) {
        byPosition.putIfAbsent(t.position, () => <WorldBookEntry>[]).add(t);
      }

      _mergeWorldBookSystemPrompt(
        apiMessages,
        joinContents(
          byPosition[WorldBookInjectionPosition.beforeSystemPrompt] ?? const [],
        ),
        position: WorldBookInjectionPosition.beforeSystemPrompt,
      );
      final afterContent = joinContents(
        byPosition[WorldBookInjectionPosition.afterSystemPrompt] ?? const [],
      );
      if (afterContent.isNotEmpty) {
        if (deferAfterSystemPrompt != null) {
          deferAfterSystemPrompt(afterContent);
        } else {
          appendWorldBookAfterPrompt(apiMessages, afterContent);
        }
      }

      // TOP_OF_CHAT: insert before first user message.
      final topInjections = byPosition[WorldBookInjectionPosition.topOfChat];
      if (topInjections != null && topInjections.isNotEmpty) {
        var insertIndex = apiMessages.indexWhere(
          (m) => (m['role'] ?? '').toString() == 'user',
        );
        if (insertIndex < 0) insertIndex = apiMessages.length;
        insertIndex = findSafeInsertIndex(apiMessages, insertIndex);
        apiMessages.insertAll(
          insertIndex,
          createMergedInjectionMessages(
            topInjections,
            position: WorldBookInjectionPosition.topOfChat,
          ),
        );
      }

      // World Book chat entries stay behind leading system messages, even in
      // an empty conversation preview where there is no real last turn yet.
      final historyStart = apiMessages
          .takeWhile((message) => message['role'] == 'system')
          .length;
      // BOTTOM_OF_CHAT: insert before the last chat message.
      final bottomInjections =
          byPosition[WorldBookInjectionPosition.bottomOfChat];
      if (bottomInjections != null && bottomInjections.isNotEmpty) {
        var insertIndex = (apiMessages.length - 1).clamp(
          historyStart,
          apiMessages.length,
        );
        insertIndex = findSafeInsertIndex(apiMessages, insertIndex);
        apiMessages.insertAll(
          insertIndex,
          createMergedInjectionMessages(
            bottomInjections,
            position: WorldBookInjectionPosition.bottomOfChat,
          ),
        );
      }

      // AT_DEPTH: depth=0 appends; depth=1 inserts before the last message.
      final atDepthInjections = byPosition[WorldBookInjectionPosition.atDepth];
      if (atDepthInjections != null && atDepthInjections.isNotEmpty) {
        final byDepth = <int, List<WorldBookEntry>>{};
        for (final e in atDepthInjections) {
          final depth = e.injectDepth.clamp(0, 200);
          byDepth.putIfAbsent(depth, () => <WorldBookEntry>[]).add(e);
        }

        final depths = byDepth.keys.toList(growable: false)
          ..sort((a, b) => b.compareTo(a));
        final originalLength = apiMessages.length;
        var insertedCount = 0;

        for (final depth in depths) {
          final injections = byDepth[depth] ?? const <WorldBookEntry>[];
          // Anchor to the original history so multiple oversized depths keep
          // their order after clamping to the start of the chat.
          var insertIndex =
              (originalLength - depth).clamp(historyStart, originalLength) +
              insertedCount;
          insertIndex = findSafeInsertIndex(apiMessages, insertIndex);
          final messages = createMergedInjectionMessages(
            injections,
            position: WorldBookInjectionPosition.atDepth,
          );
          apiMessages.insertAll(insertIndex, messages);
          insertedCount += messages.length;
        }
      }
    } catch (_) {}
  }

  /// Keep the original single newline beside the persona when there is no
  /// intervening workspace or skills section. New sections use a blank line.
  void appendWorldBookAfterPrompt(
    List<Map<String, dynamic>> apiMessages,
    String content, {
    bool afterNewSection = false,
  }) {
    _mergeWorldBookSystemPrompt(
      apiMessages,
      content,
      position: WorldBookInjectionPosition.afterSystemPrompt,
      separator: afterNewSection ? '\n\n' : '\n',
    );
  }

  void _mergeWorldBookSystemPrompt(
    List<Map<String, dynamic>> apiMessages,
    String content, {
    required WorldBookInjectionPosition position,
    String separator = '\n',
  }) {
    if (content.isEmpty) return;
    final meta = {'position': position.toJson()};
    final index = apiMessages.indexWhere(
      (message) => message['role'] == 'system',
    );
    if (index < 0) {
      final message = <String, dynamic>{'role': 'system', 'content': content};
      ContextSegmentTags.replaceWithSingle(
        message,
        source: ContextSource.worldBook,
        length: content.length,
        meta: meta,
      );
      apiMessages.insert(0, message);
      return;
    }
    final message = apiMessages[index];
    final original = message['content'] ?? '';
    final length = content.length + separator.length;
    if (position == WorldBookInjectionPosition.beforeSystemPrompt) {
      message['content'] = '$content$separator$original';
      ContextSegmentTags.prepend(
        message,
        source: ContextSource.worldBook,
        length: length,
        meta: meta,
      );
    } else {
      message['content'] = '$original$separator$content';
      ContextSegmentTags.append(
        message,
        source: ContextSource.worldBook,
        length: length,
        meta: meta,
      );
    }
  }

  void _restoreDelegateReports(
    ChatMessage origin,
    Iterable<Map<String, dynamic>> history,
    bool Function(Object?) alreadyDelivered,
  ) {
    for (final block in history) {
      if (block['role'] != 'tool' || block['name'] != Delegation.name) continue;
      final callId = block['tool_call_id'];
      if (callId is! String ||
          isDelegationActive?.call(origin.conversationId, origin.id, callId) ==
              true) {
        continue;
      }
      final children = chatService.subtasksFor(
        origin.conversationId,
        messageId: origin.id,
        callId: callId,
      );
      if (children.isEmpty ||
          children.first.subagent?['background'] != true ||
          alreadyDelivered(children.first.subagent?['batch'])) {
        continue;
      }
      final reports = <Map<String, dynamic>>[];
      for (final c in children) {
        final data = c.delegationReport;
        reports.add(
          Delegation.result(c.title, {
            ...data,
            // A saved nonterminal child with no live batch was interrupted.
            if (data['conclusion'] == null)
              'status': SubagentStatus.interrupted.name,
          }),
        );
      }
      if (reports.isNotEmpty) block['content'] = jsonEncode(reports);
    }
  }

  /// Helper to append content to the system message (or create one if missing).
  void appendToSystemMessage(
    List<Map<String, dynamic>> apiMessages,
    String content, {
    ContextSource? source,
  }) {
    if (apiMessages.isNotEmpty && apiMessages.first['role'] == 'system') {
      apiMessages[0]['content'] =
          '${(apiMessages[0]['content'] ?? '') as String}\n\n$content';
      if (source != null) {
        ContextSegmentTags.append(
          apiMessages[0],
          source: source,
          length: 2 + content.length,
        );
      }
    } else {
      final message = <String, dynamic>{'role': 'system', 'content': content};
      if (source != null) {
        ContextSegmentTags.append(
          message,
          source: source,
          length: content.length,
        );
      }
      apiMessages.insert(0, message);
    }
  }

  /// Apply context message limit based on assistant settings.
  void applyContextLimit(
    List<Map<String, dynamic>> apiMessages,
    Assistant? assistant,
  ) {
    if ((assistant?.limitContextMessages ?? false) &&
        (assistant?.contextMessageSize ?? 0) > 0) {
      final keep = assistant!.contextMessageSize.clamp(
        Assistant.minContextMessageSize,
        Assistant.maxContextMessageSize,
      );
      final counted = apiMessages
          .where((message) => message['_contextSummary'] != true)
          .toList();
      final start = counted.isNotEmpty && counted.first['role'] == 'system'
          ? 1
          : 0;
      var cut = counted.length - keep;
      if (cut <= start) return;
      while (cut > start && counted[cut]['role'] != 'user') {
        cut--;
      }
      final removed = counted.sublist(start, cut).toSet();
      apiMessages.removeWhere(removed.contains);
    }
  }

  /// Convert local Markdown image links to inline base64 for model context.
  Future<void> inlineLocalImages(List<Map<String, dynamic>> apiMessages) async {
    for (int i = 0; i < apiMessages.length; i++) {
      // Typed tool images are resolved from result metadata at the provider
      // boundary. Keep their Markdown intact; tool text never authorizes reads.
      if (apiMessages[i]['role'] == 'tool') {
        continue;
      }
      final s = (apiMessages[i]['content'] ?? '').toString();
      if (s.isNotEmpty) {
        apiMessages[i]['content'] =
            await MarkdownMediaSanitizer.inlineLocalImagesToBase64(
              s,
              literalText: internalLiteralText(apiMessages[i]),
            );
      }
    }
  }

  /// Check if built-in search is enabled for the given provider/model.
  bool hasBuiltInSearch(
    SettingsProvider settings,
    String providerKey,
    String modelId,
  ) {
    try {
      final cfg = settings.getProviderConfig(providerKey);
      return BuiltInToolsHelper.isBuiltInSearchEnabled(
        cfg: cfg,
        modelId: modelId,
      );
    } catch (_) {
      return false;
    }
  }
}
