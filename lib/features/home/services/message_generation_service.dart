import '../../../core/services/subagent/delegation.dart';
import '../../../core/services/tools/view_image_tool.dart';
import '../../../core/services/tools/generate_image_tool.dart';
import '../../../core/models/native_compaction.dart';
import '../../../core/models/compression_config.dart';
import '../../../core/models/carried_original.dart';
import '../../../core/services/api/native_compaction_context.dart';
import '../../../core/services/api/providers/zhipu_layout_parsing.dart';
import '../../../core/models/context_operation.dart';
import '../../../core/models/image_context.dart';
import '../../../core/services/api/request_image_context.dart';
import '../../intelligent_ui/host/ui_context_submission.dart';
import 'package:Kelivo/core/providers/external_mounts_provider.dart';
import 'dart:async';
import '../../../core/models/quote_ref.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import '../../../core/models/assistant.dart';
import '../../../core/models/chat_input_data.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/message_part.dart';
import '../../../core/models/conversation.dart';
import '../../../core/models/model_spec.dart';
import '../../../core/models/reasoning_request.dart';
import '../../../core/models/skills_binding.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/instruction_injection_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/providers/world_book_provider.dart';
import '../../../core/services/api/builtin_tools.dart';
import '../../../core/services/api/chat_api_service.dart';
import '../../../core/services/api/response_speed.dart';
import '../../../core/services/api/providers/openai/responses_history.dart';
import '../../../core/services/api/reasoning/reasoning_dialects.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../core/providers/workspace_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/chat/document_text_extractor.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/services/logging/context_logger.dart';
import '../../../core/services/logging/context_log_models.dart';
import '../../../core/services/memory/memory_block_builder.dart';
import '../../../core/services/memory/memory_profile_history.dart';
import '../../../core/services/skills/skills_service.dart';
import '../../../core/services/workspace/workspace_runtime.dart';
import '../../../core/services/mcp/mcp_tool_service.dart';
import '../../../core/services/workspace/workspace_tools_service.dart';
import '../../../core/utils/multimodal_input_utils.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../../utils/kelivo_file_uri.dart';
import '../../../utils/assistant_regex.dart';
import '../../../core/models/assistant_regex.dart';
import '../controllers/stream_controller.dart' as stream_ctrl;
import '../controllers/generation_controller.dart';
import 'ask_user_interaction_service.dart';
import 'context_assembly.dart';
import 'context_usage_service.dart';
import 'message_builder_service.dart';
import 'tool_approval_service.dart';
import '../utils/model_display_helper.dart';

/// Callback types for UI updates from MessageGenerationService
typedef OnMessagesChanged = void Function();
typedef OnConversationLoadingChanged =
    void Function(String conversationId, bool loading);
typedef OnScrollToBottom = void Function();
typedef OnShowError = void Function(String message);
typedef OnShowWarning = void Function(String message);

const String conversationIdHeaderName = 'X-Conversation-Id';
const String _conversationIdHeaderNameLower = 'x-conversation-id';

Map<String, String>? buildConversationRequestHeaders({
  required String conversationId,
  Map<String, String>? customHeaders,
}) {
  final headers = <String, String>{
    if (customHeaders != null)
      for (final entry in customHeaders.entries)
        if (entry.key.toLowerCase() != _conversationIdHeaderNameLower)
          entry.key: entry.value,
  };
  final normalizedConversationId = conversationId.trim();
  if (normalizedConversationId.isNotEmpty) {
    headers[conversationIdHeaderName] = normalizedConversationId;
  }
  return headers.isEmpty ? null : headers;
}

/// Result of preparing a message generation
class UnprocessedRequestContext {
  UnprocessedRequestContext({
    required this.selectedMessages,
    required this.apiMessages,
    required this.toolDefs,
    this.delegationModels = const {},
    required this.hasBuiltInSearch,
    required this.workspaceContext,
    required this.mcpRouteSnapshot,
    required this.workspaceAttachments,
    required this.cfg,
  });

  final List<ChatMessage> selectedMessages;
  final List<Map<String, dynamic>> apiMessages;
  final List<Map<String, dynamic>> toolDefs;
  final Map<String, SubagentModel> delegationModels;
  final bool hasBuiltInSearch;
  final WorkspaceToolContext? workspaceContext;
  final McpToolRouteSnapshot? mcpRouteSnapshot;
  final List<AttachmentInfo> workspaceAttachments;
  final ProviderConfig cfg;
}

class PreparedGeneration {
  final List<Map<String, dynamic>> apiMessages;
  final List<Map<String, dynamic>> toolDefs;
  final Map<String, SubagentModel> delegationModels;
  final ToolCallHandler? onToolCall;
  final bool hasBuiltInSearch;
  final List<String> lastUserImagePaths;
  final Object? contextUsageConfiguration;
  final int? contextUsageRevision;
  final RequestImageContext? imageContext;

  PreparedGeneration({
    required this.apiMessages,
    required this.toolDefs,
    this.delegationModels = const {},
    this.onToolCall,
    required this.hasBuiltInSearch,
    required this.lastUserImagePaths,
    this.contextUsageConfiguration,
    this.contextUsageRevision,
    this.imageContext,
  });
}

/// Service for handling message generation orchestration.
///
/// This service coordinates:
/// - Message creation (user + assistant placeholder)
/// - API message preparation with all injections
/// - Stream execution and management
/// - Reasoning state initialization
///
/// UI updates are communicated through callbacks to maintain separation.
class MessageGenerationService {
  MessageGenerationService({
    required this.chatService,
    required this.messageBuilderService,
    required this.generationController,
    required this.streamController,
    required this.contextProvider,
  });

  final ChatService chatService;
  final MessageBuilderService messageBuilderService;
  final GenerationController generationController;
  final stream_ctrl.StreamController streamController;
  final BuildContext contextProvider;

  // Callbacks for UI updates (set by home_page)
  OnMessagesChanged? onMessagesChanged;
  OnConversationLoadingChanged? onConversationLoadingChanged;
  OnScrollToBottom? onScrollToBottom;
  OnShowError? onShowError;
  OnShowWarning? onShowWarning;

  /// Called when file processing starts for the assistant message [messageId].
  void Function(String messageId)? onFileProcessingStarted;

  /// Called when file processing finishes. A null [messageId] clears whichever
  /// message currently owns the indicator (error/cancel cleanup paths).
  void Function(String? messageId)? onFileProcessingFinished;

  /// Check if reasoning is enabled for given budget
  bool isReasoningEnabled(ReasoningRequest r) {
    return r.level != ReasoningLevel.off;
  }

  /// Packs system prompt, injections, history, and tool definitions without
  /// OCR, document extraction, or inline-image encoding.
  /// Disable [applyMessageLimit] when compression already selected its range.
  Future<UnprocessedRequestContext> assembleUnprocessedRequestContext({
    bool? fixedContextStart,
    DateTime? promptTime,
    bool forceResponses = false,
    bool applyMessageLimit = true,
    required List<ChatMessage> messages,
    required Map<String, int> versionSelections,
    required Conversation? currentConversation,
    required SettingsProvider settings,
    required Assistant? assistant,
    required String? assistantId,
    required String providerKey,
    required String modelId,
    Set<String> imageFilteredRevisions = const {},
    String? requiredAttachmentMessageId,
    bool syncWorkspaceAttachments = true,
    bool discoverWorkspaceTools = false,
    bool persistWorldBookActivation = true,
    void Function(int before, int after)? onWorldBookActivationPersisted,
  }) async {
    messages = await profileAwareHistory(
      messages,
      includeUserProfile: assistant?.canUseUserProfile ?? false,
      repository: chatService.chatRepositoryOrNull,
    );

    var cfg = settings.getProviderConfig(providerKey).forModelProtocol(modelId);
    final compression = currentConversation == null
        ? settings.compressionDefaults.forConversation(
            const {},
            allowInheritedNative: inheritsNativeCompression(cfg),
          )
        : await chatService.compressionConfig(
            currentConversation.id,
            settings.compressionDefaults,
            allowInheritedNative: inheritsNativeCompression(cfg),
          );
    if (forceResponses ||
        (compression.nativeEnabled &&
            compression.mode == AutoCompressionMode.auto) ||
        messages.any((m) => NativeCompactionPayload.forMessage(m) != null)) {
      cfg = nativeResponsesConfig(cfg);
    }
    final kind = ProviderConfig.classify(
      providerKey,
      explicitType: cfg.providerType,
    );
    final includeToolMessages = switch (kind) {
      ProviderKind.openai || ProviderKind.claude || ProviderKind.google => true,
    };
    final (:usesClaudeHistory, :builtInToolsOnly) = contextToolPolicy(
      kind,
      cfg,
      modelId,
      assistant,
    );

    final apiMessages = messageBuilderService.buildApiMessages(
      messages: messages,
      imageFilteredRevisions: imageFilteredRevisions,
      versionSelections: versionSelections,
      currentConversation: currentConversation,
      includeToolMessages: includeToolMessages,
      // Claude replays its rounds from the native turn artifact instead.
      preserveToolTurns: !usesClaudeHistory,
      googleProviderId: kind == ProviderKind.google ? providerKey : null,
      claudeSource: usesClaudeHistory
          ? (providerId: providerKey, modelId: modelId)
          : null,
      responsesScope: kind == ProviderKind.openai && cfg.useResponseApi == true
          ? responsesReplayScope(cfg, modelId)
          : null,
    );

    if (assistant != null && assistant.regexRules.isNotEmpty) {
      for (int i = 0; i < apiMessages.length; i++) {
        final role = (apiMessages[i]['role'] ?? '').toString();
        if (role != 'assistant' ||
            isCarriedMessageId(
              apiMessages[i][imageContextOwnerKey]?.toString() ?? '',
            )) {
          continue;
        }
        final raw = (apiMessages[i]['content'] ?? '').toString();
        if (raw.isEmpty) continue;
        apiMessages[i]['content'] = applyAssistantRegexes(
          raw,
          assistant: assistant,
          scope: AssistantRegexScope.assistant,
          target: AssistantRegexTransformTarget.send,
        );
      }
    }

    final promptConversation = currentConversation == null
        ? null
        : chatService.getConversation(currentConversation.id) ??
              currentConversation;

    // Select real history before prompt injections can add synthetic user
    // turns. World-book scanning and placement then see the selected context.
    final hasFixedStart =
        fixedContextStart ??
        (currentConversation != null &&
            ContextHistory.fixedStart(
                  chatService.contextOperationsFor(currentConversation.id),
                ) !=
                null);
    if (applyMessageLimit && !hasFixedStart) {
      messageBuilderService.applyContextLimit(apiMessages, assistant);
    }

    messageBuilderService.injectSystemPrompt(
      apiMessages,
      assistant,
      modelId,
      conversation: promptConversation,
      promptTime: promptTime,
    );
    await messageBuilderService.injectMemoryAndRecentChats(
      apiMessages,
      assistant,
      settings: settings,
      currentConversationId: currentConversation?.id,
    );

    final hasBuiltInSearch = messageBuilderService.hasBuiltInSearch(
      settings,
      providerKey,
      modelId,
    );
    messageBuilderService.injectSearchPrompt(
      apiMessages,
      settings,
      assistant,
      hasBuiltInSearch,
    );
    await messageBuilderService.injectInstructionPrompts(
      apiMessages,
      assistantId,
      conversation: promptConversation,
      conversationScoped: assistant?.allowConversationPromptInjection ?? false,
    );
    var afterWorldBook = '';
    final selectedMessages = messageBuilderService.collapseVersions(
      messages,
      versionSelections,
    );
    await messageBuilderService.injectWorldBookPrompts(
      apiMessages,
      assistantId,
      conversation: promptConversation,
      conversationScoped: assistant?.allowConversationPromptInjection ?? false,
      persistActivation: persistWorldBookActivation,
      deferAfterSystemPrompt: (content) => afterWorldBook = content,
      onActivationPersisted: onWorldBookActivationPersisted,
      sourceMessages: selectedMessages,
    );

    WorkspaceToolContext? workspaceContext;
    var addedWorkspace = false;
    var workspaceAttachments = const <AttachmentInfo>[];
    try {
      workspaceContext = await _workspaceContext(
        assistant: assistant,
        conversation: currentConversation,
      );
      if (syncWorkspaceAttachments &&
          workspaceContext != null &&
          !workspaceContext.skillsOnly) {
        workspaceAttachments = await syncAttachments(
          workspaceContext,
          messages,
          requiredMessageId: requiredAttachmentMessageId,
        );
      }
      if (workspaceContext != null) {
        addedWorkspace = await messageBuilderService.injectWorkspacePrompt(
          apiMessages,
          assistant,
          conversationId: currentConversation?.id,
          workspaceContext: workspaceContext,
        );
      }
    } catch (e) {
      if (workspaceContext != null && !workspaceContext.skillsOnly) {
        rethrow;
      }
      debugPrint('Workspace prompt/attachments failed: $e');
    }
    final addedSkills = await messageBuilderService.injectSkillsPrompt(
      apiMessages,
      assistant,
      conversationId: currentConversation?.id,
      workspaceContext: workspaceContext,
    );

    messageBuilderService.appendWorldBookAfterPrompt(
      apiMessages,
      afterWorldBook,
      afterNewSection: addedWorkspace || addedSkills,
    );

    final mcpRouteSnapshot = await generationController.captureMcpToolRoutes(
      assistant,
      conversationId: currentConversation?.id,
      discoverWorkspaceTools:
          discoverWorkspaceTools &&
          ModelSpecResolver.instance.spec(cfg, modelId).supportsTool,
    );
    final delegationModels =
        !builtInToolsOnly &&
            Delegation.canDelegate(assistant, currentConversation) &&
            ModelSpecResolver.instance.spec(cfg, modelId).supportsTool
        ? Delegation.modelChoices(settings)
        : const <String, SubagentModel>{};
    final toolDefs = builtInToolsOnly
        ? <Map<String, dynamic>>[]
        : generationController.buildToolDefinitions(
            settings,
            assistant,
            providerKey,
            modelId,
            hasBuiltInSearch,
            delegationModels: delegationModels.keys,
            mcpRouteSnapshot: mcpRouteSnapshot,
            workspaceContext: workspaceContext,
            conversationId: currentConversation?.id,
          );
    if (currentConversation?.subagent != null) {
      messageBuilderService.appendToSystemMessage(
        apiMessages,
        Delegation.childInstruction,
      );
    } else if (assistant != null &&
        toolDefs.any((t) => t['function']['name'] == Delegation.name)) {
      if (!contextProvider.mounted) throw StateError('context_changed');
      final roster = Delegation.roster(
        assistant,
        contextProvider.read<AssistantProvider>().assistants,
      );
      messageBuilderService.appendToSystemMessage(
        apiMessages,
        [
          'Available subagents for delegate (respect an explicit @mention in the user request):',
          if (roster.containsKey(Delegation.general))
            delegationModels.isEmpty
                ? 'general: inherits your current model and tools.'
                : 'general: inherits your tools and defaults to your current model.',
          if (delegationModels.isNotEmpty)
            'Set a task model only for a named model or a requested model comparison.',
          for (final e in roster.entries)
            if (e.key != Delegation.general)
              '${e.key}: ${e.value.subagentDescription}',
        ].join('\n'),
      );
    }
    return UnprocessedRequestContext(
      selectedMessages: selectedMessages,
      apiMessages: apiMessages,
      toolDefs: toolDefs,
      delegationModels: delegationModels,
      hasBuiltInSearch: hasBuiltInSearch,
      workspaceContext: workspaceContext,
      mcpRouteSnapshot: mcpRouteSnapshot,
      workspaceAttachments: workspaceAttachments,
      cfg: cfg,
    );
  }

  /// References for a historical summary must not assemble a new chat request:
  /// that would refresh memory and world-book state from beyond its range.
  Future<String> compressionReferenceText({
    required String conversationId,
    required String modelId,
    required String? assistantId,
    required List<ChatMessage> messages,
    required DateTime promptTime,
    required bool includeInstructionInjections,
    required bool summaryInWorldBookScan,
  }) async {
    final assistant = assistantId == null
        ? null
        : contextProvider.read<AssistantProvider>().getById(assistantId);
    messages = await profileAwareHistory(
      messages,
      includeUserProfile: assistant?.canUseUserProfile ?? false,
      repository: chatService.chatRepositoryOrNull,
    );
    final conversation = chatService.getConversation(conversationId);
    final apiMessages = messageBuilderService.buildApiMessages(
      messages: messages,
      versionSelections: chatService.getVersionSelections(conversationId),
      currentConversation: conversation?.copyWith(truncateIndex: -1),
      includeToolMessages: false,
    );
    messageBuilderService.injectSystemPrompt(
      apiMessages,
      assistant,
      modelId,
      conversation: conversation,
      promptTime: promptTime,
    );
    if (includeInstructionInjections) {
      await messageBuilderService.injectInstructionPrompts(
        apiMessages,
        assistantId,
        conversation: conversation,
        conversationScoped:
            assistant?.allowConversationPromptInjection ?? false,
      );
    }
    await messageBuilderService.injectWorldBookPrompts(
      apiMessages,
      assistantId,
      conversation: conversation,
      conversationScoped: assistant?.allowConversationPromptInjection ?? false,
      sourceMessages: messages,
      restrictToSourceMessages: true,
      scanSummaries: summaryInWorldBookScan,
      persistActivation: false,
    );
    // Use the last frozen snapshot in this range, without refreshing it from
    // live memory or repeating superseded snapshots in a long conversation.
    final prompts = await chatService.chatRepositoryOrNull?.getMessagePrompts(
      messages.where((m) => m.role == 'user').map((m) => m.id),
    );
    for (final message in messages.reversed) {
      final frozen = prompts?[message.id];
      if (frozen == null || !frozen.carriesMemorySnapshot) continue;
      final split = MemoryBlockBuilder.splitInjectedPrefix(
        frozen.payload,
        includeUserProfile: assistant?.canUseUserProfile ?? false,
      );
      if (split == null) continue;
      final reference = <String, dynamic>{
        'role': 'system',
        'content': split.prefix,
      };
      ContextSegmentTags.replaceWithSingle(
        reference,
        source: ContextSource.memorySnapshot,
        length: split.prefix.length,
        meta: {'messageId': message.id},
      );
      apiMessages.add(reference);
      break;
    }
    return ContextAssemblyPreview.fromApiMessages(
      apiMessages: apiMessages,
      tools: const [],
      mcpToolNames: const {},
      images: const [],
    ).referenceText;
  }

  Future<ContextAssemblyPreview> previewContextAssembly({
    bool? fixedContextStart,
    DateTime? promptTime,
    bool forceResponses = false,
    bool applyMessageLimit = true,
    required String conversationId,
    required String providerKey,
    required String modelId,
    required String? assistantId,
    List<ChatMessage>? messagesOverride,
  }) => _contextAssembly(
    fixedContextStart: fixedContextStart,
    promptTime: promptTime,
    forceResponses: forceResponses,
    applyMessageLimit: applyMessageLimit,
    conversationId: conversationId,
    providerKey: providerKey,
    modelId: modelId,
    assistantId: assistantId,
    messagesOverride: messagesOverride,
    persistWorldBookActivation: false,
  );

  Future<ContextAssemblyPreview> prepareCompressedContext({
    bool? fixedContextStart,
    required String conversationId,
    required String providerKey,
    required String modelId,
    required String? assistantId,
    List<ChatMessage>? messagesOverride,
  }) => _contextAssembly(
    fixedContextStart: fixedContextStart,
    conversationId: conversationId,
    providerKey: providerKey,
    modelId: modelId,
    assistantId: assistantId,
    messagesOverride: messagesOverride,
    persistWorldBookActivation: true,
  );

  Future<ContextAssemblyPreview> _contextAssembly({
    bool? fixedContextStart,
    DateTime? promptTime,
    bool forceResponses = false,
    bool applyMessageLimit = true,
    required String conversationId,
    required String providerKey,
    required String modelId,
    required String? assistantId,
    List<ChatMessage>? messagesOverride,
    required bool persistWorldBookActivation,
  }) async {
    final settings = contextProvider.read<SettingsProvider>();
    Assistant? assistant;
    try {
      final assistants = contextProvider.read<AssistantProvider>();
      assistant = assistantId == null ? null : assistants.getById(assistantId);
    } catch (_) {}
    final conversation = chatService.getConversation(conversationId);
    final messages =
        messagesOverride ??
        await chatService.loadSelectedContextMessages(
          conversationId,
          limit: applyMessageLimit && assistant?.limitContextMessages == true
              ? assistant!.contextMessageSize
              : 0x7fffffff,
        );
    final imageSettings = await chatService.imageContextSettings(
      conversationId,
    );
    final excludedAttachments = RequestImageContext.withoutExcludedAttachments(
      messages,
      imageSettings.excluded,
    );
    final requestMessages = excludedAttachments.messages;
    final packed = await assembleUnprocessedRequestContext(
      fixedContextStart: fixedContextStart,
      promptTime: promptTime,
      forceResponses: forceResponses,
      applyMessageLimit: applyMessageLimit,
      messages: requestMessages,
      imageFilteredRevisions: excludedAttachments.affectedRevisions,
      versionSelections: chatService.getVersionSelections(conversationId),
      currentConversation: conversation?.copyWith(truncateIndex: -1),
      settings: settings,
      assistant: assistant,
      assistantId: assistantId,
      providerKey: providerKey,
      modelId: modelId,
      syncWorkspaceAttachments: false,
      persistWorldBookActivation: persistWorldBookActivation,
    );
    // Reuse the send path to include the live memory snapshot and frozen user
    // prompts. Previewing must never freeze a draft, run OCR, or write extras.
    await messageBuilderService.processUserMessagesForApi(
      packed.apiMessages,
      settings,
      assistant,
      conversation: conversation,
      sourceMessages: requestMessages,
      imageFilteredRevisions: excludedAttachments.affectedRevisions,
      previewOnly: true,
      nativePdfInput: ModelSpecResolver.instance
          .spec(packed.cfg, modelId)
          .supportsPdfInput,
    );
    await RequestImageContext.omitExcludedMarkdownImages(
      packed.apiMessages,
      messages,
      imageSettings.excluded,
    );
    final imageContext = shouldUseZhipuLayoutParsing(packed.cfg, modelId)
        ? null
        : await _imageContext(
            conversationId,
            messages,
            packed,
            settings,
            modelId,
            imageSettings: imageSettings,
            includeFullHistory: true,
          );
    if (imageContext != null) {
      await imageContext.prepareMessages(
        packed.apiMessages,
        const [],
        parseMarkdownImages: settings.sendMarkdownImageLinksAsImages,
        allowRemoteImages: imageContext.allowsRemoteUserImages,
        includeGeneratedReferences: packed.toolDefs.any(
          GenerateImageTool.acceptsReferences,
        ),
      );
    }
    final imagePreview = await imageContext?.preview();
    return ContextAssemblyPreview.fromApiMessages(
      imageContext: imageContext,
      apiMessages: packed.apiMessages,
      mcpToolNames: {
        for (final tool in packed.toolDefs)
          if (tool['function'] case {'name': final String name})
            if (packed.mcpRouteSnapshot?.containsExposedName(name) ?? false)
              name,
      },
      tools: RequestImageContext.toolsForRequest(
        packed.toolDefs,
        imageContext: imageContext,
      ),
      images: imagePreview == null
          ? imageRefsFromApiMessages(
              packed.apiMessages,
              sourceMessages: requestMessages,
            )
          : [
              for (final image in imagePreview)
                if (image.included)
                  ContextImageRef(
                    ownerId: image.image.identity.messageId,
                    key: image.image.exclusionKey,
                    sourceKey:
                        image.image.materializationKey ?? image.image.key,
                    fileVersion: imageContext?.localImageVersion(image.image),
                  ),
            ],
    );
  }

  Future<RequestImageContext> _imageContext(
    String conversationId,
    List<ChatMessage> messages,
    UnprocessedRequestContext packed,
    SettingsProvider settings,
    String modelId, {
    required ImageContextSettings imageSettings,
    bool includeFullHistory = false,
    bool omitImages = false,
  }) async {
    final cfg = packed.cfg;
    final kind = ProviderConfig.classify(
      cfg.id,
      explicitType: cfg.providerType,
    );
    // Ordinary sends already have the selected revisions in memory. The image
    // panel, history policies and compressed turns also need the original branch.
    final needsOriginals =
        includeFullHistory ||
        imageSettings.automatic ||
        imageSettings.allowRecall ||
        imageSettings.excluded.isNotEmpty ||
        packed.selectedMessages.any(
          (m) => ContextOperation.isSummary(m) || isCarriedMessageId(m.id),
        );
    var history = needsOriginals ? messages : packed.selectedMessages;
    if (needsOriginals &&
        (chatService.chatRepositoryOrNull != null ||
            chatService.isTemporaryConversation(conversationId))) {
      history = await chatService.imageContextHistory(
        conversationId,
        throughMessageId: history
            .where(
              (m) =>
                  !ContextOperation.isSummary(m) && !isCarriedMessageId(m.id),
            )
            .lastOrNull
            ?.id,
      );
    }
    final spec = ModelSpecResolver.instance.spec(cfg, modelId);
    final remoteImages =
        (kind == ProviderKind.openai && spec.remoteImageUrls) ||
        (kind == ProviderKind.google && cfg.isVertexClaude(modelId));
    return RequestImageContext(
      settings: imageSettings,
      ownsCreationImage: (uri) async =>
          await chatService.chatRepositoryOrNull?.mediaRepository.ownsImage(
            uri,
          ) ==
          true,
      images: await RequestImageContext.collectHistory(
        history,
        parseMarkdownImages: settings.sendMarkdownImageLinksAsImages,
        allowRemoteImages: remoteImages,
        excluded: imageSettings.excluded,
      ),
      userTurns: RequestImageContext.userTurnsFor(history),
      inlineRemoteUsers: kind == ProviderKind.google,
      allowsRemoteUserImages: remoteImages,
      omitUserImages: settings.ocrActive,
      omitImages: omitImages,
      latestUserId: history
          .where((m) => m.role == 'user' && !ContextOperation.isSummary(m))
          .lastOrNull
          ?.id,
      budget: cfg.requestBudgetForModel(modelId),
      canImageInput: spec.supportsImageInput,
      canRecall: packed.toolDefs.any(ViewImageTool.supportsHistory),
      canGenerateImages: packed.toolDefs.any(
        (tool) => (tool['function'] as Map?)?['name'] == GenerateImageTool.name,
      ),
      viewImageUris: packed.toolDefs.any(ViewImageTool.supportsFiles)
          ? {for (final file in packed.workspaceAttachments) file.sourceUri}
          : {},
    );
  }

  /// Prepare API messages with all injections applied.
  /// [requiredAttachmentMessageId] identifies a new submission; retries and
  /// historical context can legitimately reference attachments since removed.
  Future<PreparedGeneration> prepareApiMessagesWithInjections({
    required List<ChatMessage> messages,
    required Map<String, int> versionSelections,
    required Conversation? currentConversation,
    required SettingsProvider settings,
    required Assistant? assistant,
    required String? assistantId,
    required String providerKey,
    required String modelId,
    bool omitImages = false,
    bool unattended = false,
    ToolApprovalService? approvalService,
    AskUserInteractionService? askUserService,
    String? processingMessageId,
    String? requiredAttachmentMessageId,
  }) async {
    var requestRevision = currentConversation == null
        ? null
        : chatService.contextRevision(currentConversation.id);
    final assistants = contextProvider.read<AssistantProvider?>();
    final instructions = contextProvider.read<InstructionInjectionProvider?>();
    final worldBooks = contextProvider.read<WorldBookProvider?>();
    await instructions?.initialize();
    await worldBooks?.initialize();
    final configuration = contextUsageConfiguration(
      settings: settings,
      config: settings.getProviderConfig(providerKey),
      providerKey: providerKey,
      modelId: modelId,
      assistant: assistant,
      assistants: assistants,
      assistantId: assistantId,
      instructions: instructions,
      worldBooks: worldBooks,
      conversation: currentConversation == null
          ? null
          : chatService.getConversation(currentConversation.id) ??
                currentConversation,
    );
    final requestConfiguration = (
      settings: configuration.settings,
      memorySnapshotHash: await readContextMemorySnapshotHash(
        repository: chatService.chatRepositoryOrNull,
        settings: settings,
        assistant: assistant,
      ),
    );
    final imageSettings = currentConversation == null
        ? const ImageContextSettings()
        : await chatService.imageContextSettings(currentConversation.id);
    final excludedAttachments = RequestImageContext.withoutExcludedAttachments(
      messages,
      imageSettings.excluded,
    );
    final requestMessages = excludedAttachments.messages;
    final packed = await assembleUnprocessedRequestContext(
      messages: requestMessages,
      discoverWorkspaceTools: true,
      imageFilteredRevisions: excludedAttachments.affectedRevisions,
      versionSelections: versionSelections,
      currentConversation: currentConversation,
      settings: settings,
      assistant: assistant,
      assistantId: assistantId,
      providerKey: providerKey,
      modelId: modelId,
      requiredAttachmentMessageId: requiredAttachmentMessageId,
      onWorldBookActivationPersisted: (before, after) {
        // Accept only this preparation's own write. A history edit before or
        // during persistence invalidates provenance and must not be rebased.
        requestRevision = requestRevision == before && after == before + 1
            ? after
            : null;
      },
    );
    final cfg = packed.cfg;
    final apiMessages = packed.apiMessages;
    final toolDefs = packed.toolDefs;
    final hasBuiltInSearch = packed.hasBuiltInSearch;
    final workspaceContext = packed.workspaceContext;
    final mcpRouteSnapshot = packed.mcpRouteSnapshot;
    final workspaceAttachments = packed.workspaceAttachments;
    final nativePdfInput = ModelSpecResolver.instance
        .spec(cfg, modelId)
        .supportsPdfInput;
    final sandboxDataFiles = BuiltInToolsHelper.sendsDataFilesToSandbox(
      cfg: cfg,
      modelId: modelId,
      clientTools: toolDefs,
    );
    final resolvedWorkspace = workspaceContext;
    final hasWorkspaceFileTools =
        resolvedWorkspace != null &&
        !resolvedWorkspace.skillsOnly &&
        toolDefs.any((tool) {
          final name = (tool['function'] as Map?)?['name'];
          return (name == 'read_file' || name == 'shell') &&
              resolvedWorkspace.workspace.isToolEnabled(name as String);
        });
    final localAttachments = <String, AttachmentInfo>{
      for (final file in workspaceAttachments) file.sourceUri: file,
    };
    final indicatorMessageId =
        processingMessageId != null &&
            messageBuilderService.hasPendingAttachmentWork(
              apiMessages,
              settings,
              conversation: currentConversation,
              sourceMessages: requestMessages,
              sandboxDataFiles: sandboxDataFiles,
              nativePdfInput: nativePdfInput,
              workspaceAttachments: localAttachments,
              useWorkspaceForDocuments: hasWorkspaceFileTools,
            )
        ? processingMessageId
        : null;
    List<String> lastUserImagePaths;
    if (indicatorMessageId != null) {
      onFileProcessingStarted?.call(indicatorMessageId);
    }
    try {
      lastUserImagePaths = await messageBuilderService
          .processUserMessagesForApi(
            apiMessages,
            settings,
            assistant,
            conversation: currentConversation,
            sourceMessages: requestMessages,
            imageFilteredRevisions: excludedAttachments.affectedRevisions,
            sandboxDataFiles: sandboxDataFiles,
            nativePdfInput: nativePdfInput,
            workspaceAttachments: localAttachments,
            useWorkspaceForDocuments: hasWorkspaceFileTools,
          );
    } on AttachmentReadError catch (e) {
      if (resolvedWorkspace != null &&
          !resolvedWorkspace.skillsOnly &&
          !hasWorkspaceFileTools &&
          e.problem != AttachmentProblem.missing) {
        throw AttachmentReadError(AttachmentProblem.workspace, e.name);
      }
      rethrow;
    } finally {
      if (indicatorMessageId != null) {
        onFileProcessingFinished?.call(indicatorMessageId);
      }
    }

    await RequestImageContext.omitExcludedMarkdownImages(
      apiMessages,
      messages,
      imageSettings.excluded,
    );
    RequestImageContext? imageContext;
    if (currentConversation != null &&
        (omitImages || !shouldUseZhipuLayoutParsing(cfg, modelId))) {
      imageContext = await _imageContext(
        currentConversation.id,
        messages,
        packed,
        settings,
        modelId,
        imageSettings: imageSettings,
        omitImages: omitImages,
      );
      lastUserImagePaths = await imageContext.prepareMessages(
        apiMessages,
        lastUserImagePaths,
        parseMarkdownImages: settings.sendMarkdownImageLinksAsImages,
        allowRemoteImages: imageContext.allowsRemoteUserImages,
        includeGeneratedReferences: packed.toolDefs.any(
          GenerateImageTool.acceptsReferences,
        ),
      );
    } else {
      await messageBuilderService.inlineLocalImages(apiMessages);
    }

    if (ContextLogger.enabled) {
      final providerName = cfg.name.trim();
      ContextLogger.logPrepared(
        apiMessages: apiMessages,
        conversationId: currentConversation?.id ?? '',
        assistantName: assistant?.name ?? '',
        provider: providerName.isNotEmpty ? providerName : providerKey,
        model: modelId,
      );
    }
    messageBuilderService.stripInternalRevisionIds(apiMessages);

    final onToolCall = toolDefs.isNotEmpty
        ? generationController.buildToolCallHandler(
            settings,
            assistant,
            requestProvider: providerKey,
            requestModel: modelId,
            unattended: unattended,
            approvalService: approvalService,
            askUserService: askUserService,
            conversationId: currentConversation?.id,
            mcpRouteSnapshot: mcpRouteSnapshot,
            workspaceContext: workspaceContext,
          )
        : null;

    return PreparedGeneration(
      apiMessages: apiMessages,
      toolDefs: toolDefs,
      delegationModels: packed.delegationModels,
      onToolCall: onToolCall,
      hasBuiltInSearch: hasBuiltInSearch,
      lastUserImagePaths: lastUserImagePaths,
      contextUsageConfiguration: omitImages ? null : requestConfiguration,
      contextUsageRevision: requestRevision,
      imageContext: imageContext,
    );
  }

  UiContextSubmission? _uiContext(ChatInputData input) {
    final attachment = input.uiContext;
    return attachment == null
        ? null
        : UiContextSubmission(
            attachment,
            omittedText: AppLocalizations.of(contextProvider)!.genuiChipOmitted,
          );
  }

  /// Estimate the same frozen payload that sending would persist. The final
  /// write still revalidates its source atomically; previews never save a draft
  /// or substitute newer values from an interactive surface.
  Future<List<MessagePart>> buildUserMessagePreviewParts(
    ChatInputData input, {
    required Assistant? assistant,
  }) async {
    final quoteMarker = input.quotes.isEmpty
        ? null
        : AppLocalizations.of(contextProvider)!.selectionQuoteMarker;
    final uiContext = _uiContext(input);
    final body = await buildPersistedUserMessageParts(
      input,
      assistant: assistant,
    );
    if (input.quotes.isNotEmpty && body.first is TextPart) {
      body[0] = TextPart(
        formatQuotedMessage(
          (body.first as TextPart).text,
          input.quotes,
          quoteMarker: quoteMarker!,
        ),
      );
    }
    if (uiContext == null) return body;
    final source = uiContext.attachment.source;
    final current =
        source != null && await chatService.isUiContextCurrent(source);
    return uiContext.resolve(body, sourceIsCurrent: current);
  }

  /// Create user message from input data.
  Future<ChatMessage> createUserMessage({
    required String conversationId,
    required ChatInputData input,
    required Assistant? assistant,
  }) async {
    final uiContext = _uiContext(input);
    final parts = await MessageGenerationService.buildPersistedUserMessageParts(
      input,
      assistant: assistant,
    );
    return chatService.addMessage(
      conversationId: conversationId,
      role: 'user',
      parts: parts,
      quotes: input.quotes,
      uiContext: uiContext,
    );
  }

  Future<
    ({ChatMessage userMessage, ChatMessage assistantMessage, String? runId})
  >
  beginSendGeneration({
    required String conversationId,
    required ChatInputData input,
    required Assistant? assistant,
    required String modelId,
    required String providerKey,
  }) async {
    final uiContext = _uiContext(input);
    final userParts = await buildPersistedUserMessageParts(
      input,
      assistant: assistant,
    );
    if (chatService.isTemporaryConversation(conversationId)) {
      final userMessage = await chatService.addMessage(
        conversationId: conversationId,
        role: 'user',
        parts: userParts,
        quotes: input.quotes,
        uiContext: uiContext,
      );
      final assistantMessage = await createAssistantPlaceholder(
        conversationId: conversationId,
        modelId: modelId,
        providerKey: providerKey,
      );
      return (
        userMessage: userMessage,
        assistantMessage: assistantMessage,
        runId: null,
      );
    }
    final result = await chatService.beginSendGeneration(
      conversationId: conversationId,
      userParts: userParts,
      quotes: input.quotes,
      modelId: modelId,
      providerId: providerKey,
      draftSubmission: input.draftSubmission,
      uiContext: uiContext,
    );
    return (
      userMessage: result.userMessage!,
      assistantMessage: result.assistantMessage,
      runId: result.run.id,
    );
  }

  Future<({ChatMessage assistantMessage, String? runId})> beginRegeneration({
    required String conversationId,
    required String modelId,
    required String providerKey,
    required String groupId,
    required int version,
    required bool truncateFuture,
    String? expectedContextState,
  }) async {
    if (chatService.isTemporaryConversation(conversationId)) {
      await chatService.beforeRemovingSubtask?.call(
        conversationId,
        group: groupId,
      );
      await Future.wait([
        for (final child in chatService.subtasksFor(conversationId))
          if (child.subagent!['group'] == groupId)
            chatService.deleteConversation(child.id),
      ]);
      final assistantMessage = await createAssistantPlaceholder(
        conversationId: conversationId,
        modelId: modelId,
        providerKey: providerKey,
        groupId: groupId,
        version: version,
      );
      return (assistantMessage: assistantMessage, runId: null);
    }
    final result = await chatService.beginRegeneration(
      expectedContextState: expectedContextState,
      conversationId: conversationId,
      modelId: modelId,
      providerId: providerKey,
      groupId: groupId,
      version: version,
      truncateFuture: truncateFuture,
    );
    return (assistantMessage: result.assistantMessage, runId: result.run.id);
  }

  Future<({ChatMessage assistantMessage, String? runId})>
  beginAssistantGeneration({
    required String conversationId,
    required String modelId,
    required String providerKey,
    required String anchorGroupId,
    required bool truncateFuture,
    String? expectedContextState,
  }) async {
    if (chatService.isTemporaryConversation(conversationId)) {
      final assistantMessage = await createAssistantPlaceholder(
        conversationId: conversationId,
        modelId: modelId,
        providerKey: providerKey,
        temporaryAfterGroupId: anchorGroupId,
      );
      return (assistantMessage: assistantMessage, runId: null);
    }
    final result = await chatService.beginAssistantGeneration(
      expectedContextState: expectedContextState,
      conversationId: conversationId,
      modelId: modelId,
      providerId: providerKey,
      anchorGroupId: anchorGroupId,
      truncateFuture: truncateFuture,
    );
    return (assistantMessage: result.assistantMessage, runId: result.run.id);
  }

  /// Build structured parts for a persisted user message.
  ///
  /// Text is always present (possibly empty). Attachments follow in the
  /// user's selection order. No legacy attachment markers are produced.
  static Future<List<MessagePart>> buildPersistedUserMessageParts(
    ChatInputData input, {
    required Assistant? assistant,
  }) async {
    if (input.subagentReport case final batch?) {
      return [
        TextPart(input.text),
        UnknownPart(rawKind: Delegation.reportKind, payload: batch),
      ];
    }
    String transform(String text) => applyAssistantRegexes(
      text,
      assistant: assistant,
      scope: AssistantRegexScope.user,
      target: AssistantRegexTransformTarget.persist,
    );
    final processedUserText = input.quotes.isEmpty
        ? transform(input.text.trim())
        : input.text
              .trim()
              .split(quotePlaceholder)
              .map(transform)
              .join(quotePlaceholder);

    final parts = <MessagePart>[TextPart(processedUserText)];
    for (final path in input.imagePaths) {
      final uri = SandboxPathResolver.canonicalize(path);
      parts.add(
        ImagePart(
          uri: uri,
          generationItemId: KelivoFileUri.generationImageItemId(uri),
          mime: await inferAttachmentMime(uri: path),
        ),
      );
    }
    for (final document in input.documents) {
      parts.add(
        FilePart(
          uri: SandboxPathResolver.canonicalize(document.path),
          name: document.fileName,
          mime: await inferAttachmentMime(
            uri: document.path,
            explicitMime: document.mime,
            fileName: document.fileName,
          ),
        ),
      );
    }
    return parts;
  }

  /// Derived text body for callers that still need a plain string.
  static Future<String> buildPersistedUserMessageContent(
    ChatInputData input, {
    required Assistant? assistant,
  }) async {
    final parts = await buildPersistedUserMessageParts(
      input,
      assistant: assistant,
    );
    return parts.whereType<TextPart>().map((part) => part.text).join();
  }

  /// Create assistant message placeholder.
  Future<ChatMessage> createAssistantPlaceholder({
    required String conversationId,
    required String modelId,
    required String providerKey,
    String? groupId,
    int version = 0,
    String? temporaryAfterGroupId,
  }) async {
    return chatService.addMessage(
      conversationId: conversationId,
      role: 'assistant',
      content: '',
      modelId: modelId,
      providerId: providerKey,
      isStreaming: true,
      groupId: groupId,
      version: version,
      selectVersion: groupId != null,
      temporaryAfterGroupId: temporaryAfterGroupId,
    );
  }

  /// Initialize reasoning state for a message if reasoning is enabled.
  Future<void> initializeReasoningState({
    required String messageId,
    required bool enableReasoning,
  }) async {
    if (enableReasoning) {
      final rd = stream_ctrl.ReasoningData();
      streamController.reasoning[messageId] = rd;
      await chatService.updateMessage(
        messageId,
        reasoningStartAt: DateTime.now(),
      );
    }
  }

  /// Build GenerationContext for streaming.
  stream_ctrl.GenerationContext buildGenerationContext({
    required ChatMessage assistantMessage,
    required PreparedGeneration prepared,
    required List<String> userImagePaths,
    required String providerKey,
    required String modelId,
    required Assistant? assistant,
    required SettingsProvider settings,
    required bool supportsReasoning,
    required bool enableReasoning,
    required bool generateTitleOnFinish,
    String? generationRunId,
    bool isContinuation = false,
    bool scheduled = false,
    bool scheduledNotify = true,
    bool scheduledPreview = true,
  }) {
    final bool ocrActive = settings.ocrActive;
    final config = settings
        .getProviderConfig(providerKey)
        .forModelProtocol(modelId);

    return stream_ctrl.GenerationContext(
      assistantMessage: assistantMessage,
      imageContext: prepared.imageContext
        ?..targetMessageId = assistantMessage.id,
      apiMessages: prepared.apiMessages,
      contextUsageConfiguration: prepared.contextUsageConfiguration,
      contextUsageRevision: prepared.contextUsageRevision,
      userImagePaths:
          prepared.imageContext?.preparePaths(
            userImagePaths,
            allowRemoteImages: prepared.imageContext!.allowsRemoteUserImages,
          ) ??
          userImagePaths,
      providerKey: providerKey,
      modelId: modelId,
      assistant: assistant,
      settings: settings,
      config: config,
      toolDefs: prepared.toolDefs,
      delegationModels: prepared.delegationModels,
      onToolCall: prepared.onToolCall,
      extraHeaders: buildConversationRequestHeaders(
        conversationId: assistantMessage.conversationId,
        customHeaders: generationController.buildCustomHeaders(assistant),
      ),
      extraBody: generationController.buildCustomBody(assistant),
      serviceTier: ConversationResponseSpeed.requestTier(
        chatService.getConversation(assistantMessage.conversationId),
        config,
        modelId,
      ),
      supportsReasoning: supportsReasoning,
      enableReasoning: enableReasoning,
      streamOutput: assistant?.streamOutput ?? true,
      ocrActive: ocrActive,
      generateTitleOnFinish: generateTitleOnFinish,
      generationRunId: generationRunId,
      isContinuation: isContinuation,
      scheduled: scheduled,
      scheduledNotify: scheduledNotify,
      scheduledPreview: scheduledPreview,
    );
  }

  /// Get the model this conversation sends with: the conversation's own
  /// override, else the assistant's model, else the global default.
  ({String? providerKey, String? modelId}) getModelConfig(
    SettingsProvider settings,
    Assistant? assistant, {
    Conversation? conversation,
  }) => resolveChatModel(
    settings,
    conversation: conversation,
    assistant: assistant,
  );

  /// Calculate version info for regeneration.
  ({String? targetGroupId, int nextVersion, int lastKeep})
  calculateRegenerationVersioning({
    required ChatMessage message,
    required List<ChatMessage> messages,
    required bool assistantAsNewReply,
  }) {
    final idx = messages.indexWhere((m) => m.id == message.id);
    if (idx < 0) {
      return (targetGroupId: null, nextVersion: 0, lastKeep: -1);
    }

    String? targetGroupId;
    int nextVersion = 0;
    int lastKeep;

    if (message.role == 'assistant') {
      lastKeep = idx;
      if (assistantAsNewReply) {
        targetGroupId = null;
        nextVersion = 0;
      } else {
        targetGroupId = message.groupId ?? message.id;
        int maxVer = -1;
        for (final m in messages) {
          final gid = (m.groupId ?? m.id);
          if (gid == targetGroupId) {
            if (m.version > maxVer) maxVer = m.version;
          }
        }
        nextVersion = maxVer + 1;
      }
    } else {
      // User message
      final userGroupId = message.groupId ?? message.id;
      int userFirst = -1;
      for (int i = 0; i < messages.length; i++) {
        final gid0 = (messages[i].groupId ?? messages[i].id);
        if (gid0 == userGroupId) {
          userFirst = i;
          break;
        }
      }
      if (userFirst < 0) userFirst = idx;

      int aid = -1;
      for (int i = userFirst + 1; i < messages.length; i++) {
        final candidateGroupId = messages[i].groupId ?? messages[i].id;
        if (candidateGroupId == userGroupId) continue;
        if (messages[i].role == 'assistant') {
          aid = i;
        }
        break;
      }

      if (aid >= 0) {
        lastKeep = aid;
        targetGroupId = messages[aid].groupId ?? messages[aid].id;
        int maxVer = -1;
        for (final m in messages) {
          final gid = (m.groupId ?? m.id);
          if (gid == targetGroupId) {
            if (m.version > maxVer) maxVer = m.version;
          }
        }
        nextVersion = maxVer + 1;
      } else {
        lastKeep = userFirst;
        targetGroupId = null;
        nextVersion = 0;
      }
    }

    return (
      targetGroupId: targetGroupId,
      nextVersion: nextVersion,
      lastKeep: lastKeep,
    );
  }

  /// Remove trailing messages after regeneration cut point.
  @visibleForTesting
  static List<String> collectTrailingMessageIdsForRemoval({
    required List<ChatMessage> messages,
    required int lastKeep,
    required String? targetGroupId,
  }) {
    if (lastKeep >= messages.length - 1) {
      return const [];
    }

    final keepGroups = <String>{};
    for (int i = 0; i <= lastKeep && i < messages.length; i++) {
      keepGroups.add(messages[i].groupId ?? messages[i].id);
    }
    if (targetGroupId != null) keepGroups.add(targetGroupId);

    final removeIds = <String>[];
    for (final message in messages.sublist(lastKeep + 1)) {
      final groupId = message.groupId ?? message.id;
      if (!keepGroups.contains(groupId)) {
        removeIds.add(message.id);
      }
    }
    return removeIds;
  }

  /// Remove trailing messages after regeneration cut point.
  Future<List<String>> removeTrailingMessages({
    required List<ChatMessage> messages,
    required int lastKeep,
    required String? targetGroupId,
  }) async {
    final removeIds = collectTrailingMessageIdsForRemoval(
      messages: messages,
      lastKeep: lastKeep,
      targetGroupId: targetGroupId,
    );

    var deletedIds = removeIds;
    if (removeIds.isNotEmpty && messages.isNotEmpty) {
      final removeIdSet = removeIds.toSet();
      final conversationId = messages.first.conversationId;
      final selectionChanges = <String, int?>{};
      for (final message in messages) {
        if (removeIdSet.contains(message.id)) {
          selectionChanges[message.groupId ?? message.id] = null;
        }
      }
      deletedIds = (await chatService.deleteMessages(
        conversationId: conversationId,
        messageIds: removeIdSet,
        versionSelectionChanges: selectionChanges,
      )).toList(growable: false);
    }
    for (final id in deletedIds) {
      streamController.reasoning.remove(id);
      streamController.toolParts.remove(id);
      streamController.reasoningSegments.remove(id);
    }

    return deletedIds;
  }

  String _effectiveAttachmentMime(DocumentAttachment attachment) {
    return resolveDocumentAttachmentMime(attachment);
  }

  /// Image / audio / video the [spec] can read. Documents are never included.
  @visibleForTesting
  static List<String> filterMediaPathsForProvider(
    List<String> paths, {
    required ModelSpec spec,
  }) {
    return [
      for (final path in paths)
        if (_specAcceptsGatedMediaPath(path, spec)) path,
    ];
  }

  static bool _specAcceptsGatedMediaPath(String path, ModelSpec spec) {
    final mime = inferMediaMimeFromSource(path, fallbackMime: 'image/png');
    if (isAudioMime(mime)) return spec.supportsAudioInput;
    if (isVideoMime(mime)) return spec.supportsVideoInput;
    if (isImageMime(mime)) return spec.supportsImageInput;
    return false;
  }

  /// Build user image paths considering OCR mode.
  List<String> buildUserImagePaths({
    required ChatInputData? input,
    required List<String> lastUserImagePaths,
    required SettingsProvider settings,
    required String providerKey,
    required String modelId,
  }) {
    final bool ocrActive = settings.ocrActive;
    final spec = ModelSpecResolver.instance.spec(
      settings.getProviderConfig(providerKey),
      modelId,
    );

    if (input != null) {
      final currentMediaPaths = <String>[];
      for (final d in input.documents) {
        final effectiveMime = _effectiveAttachmentMime(d);
        if (isVideoMime(effectiveMime) || isAudioMime(effectiveMime)) {
          currentMediaPaths.add(d.path);
        }
      }
      return filterMediaPathsForProvider(<String>[
        if (!ocrActive) ...input.imagePaths,
        ...currentMediaPaths,
      ], spec: spec);
    }

    return filterMediaPathsForProvider(
      lastUserImagePaths
          .where((path) {
            if (!ocrActive) return true;
            return !isImageMime(
              inferMediaMimeFromSource(path, fallbackMime: 'image/png'),
            );
          })
          .toList(growable: false),
      spec: spec,
    );
  }

  /// The tool handler of a reply that was interrupted while a call waited for
  /// approval, without preparing a new request.
  Future<ToolCallHandler?> buildInterruptedToolHandler({
    required Conversation conversation,
    required SettingsProvider settings,
    required Assistant? assistant,
    required String providerKey,
    required String modelId,
    required ToolApprovalService approvalService,
  }) async {
    final workspaceContext = await _workspaceContext(
      assistant: assistant,
      conversation: conversation,
    );
    final mcpRouteSnapshot = await generationController.captureMcpToolRoutes(
      assistant,
      conversationId: conversation.id,
      discoverWorkspaceTools: true,
    );
    return generationController.buildToolCallHandler(
      settings,
      assistant,
      requestProvider: providerKey,
      requestModel: modelId,
      approvalService: approvalService,
      conversationId: conversation.id,
      mcpRouteSnapshot: mcpRouteSnapshot,
      workspaceContext: workspaceContext,
    );
  }

  Future<WorkspaceToolContext?> _workspaceContext({
    required Assistant? assistant,
    required Conversation? conversation,
  }) async {
    WorkspaceProvider? workspaceProvider;
    WorkspaceRuntimeProvider? runtimeProvider;
    ExternalMountsProvider? externalMounts;
    try {
      workspaceProvider = contextProvider.read<WorkspaceProvider>();
      runtimeProvider = contextProvider.read<WorkspaceRuntimeProvider>();
      externalMounts = contextProvider.read<ExternalMountsProvider?>();
    } catch (_) {}
    final resolved = workspaceProvider == null || runtimeProvider == null
        ? null
        : await WorkspaceToolsService.resolve(
            externalMounts: externalMounts,
            conversationId: conversation?.id,
            workspaceProvider: workspaceProvider,
            runtimeProvider: runtimeProvider,
            chatService: chatService,
          );
    return resolved ??
        await _skillsOnlyContext(
          assistant: assistant,
          conversation: conversation,
        );
  }

  Future<WorkspaceToolContext?> _skillsOnlyContext({
    required Assistant? assistant,
    required Conversation? conversation,
  }) async {
    try {
      final skillsService = contextProvider.read<SkillsService>();
      await skillsService.loaded;
      final override = conversation == null
          ? null
          : SkillsBinding.fromExtras(conversation.extras).skillIds;
      final skills = skillsService.resolveForAssistant(
        assistant,
        conversationOverride: override,
      );
      if (skills.isEmpty) return null;
      return WorkspaceToolContext.skillsOnly(
        skillsHostDir: skillsService.skillsDirectory.path,
        conversationId: conversation?.id,
        assistantId: conversation?.assistantId,
      );
    } catch (_) {
      return null;
    }
  }
}
