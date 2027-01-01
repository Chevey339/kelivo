import '../../../core/models/usage_event.dart';
import '../../../core/models/native_compaction.dart';
import '../../../core/models/provider_oauth.dart';
import '../../../core/models/carried_original.dart';
import '../../../core/services/api/native_compaction_context.dart';
import 'package:flutter/foundation.dart' show listEquals;
import '../../../core/models/message_part.dart';
import 'dart:isolate';
import '../../../core/services/chat/compression_planner.dart';
import '../../../core/models/compression_config.dart';
import '../../../core/models/auto_retry_options.dart';
import '../../../core/services/chat/compression_templates.dart';
import '../../../core/models/context_operation.dart';
import '../../../core/services/scheduled_tasks_service.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/models/chat_input_data.dart';
import '../../../core/models/assistant.dart';
import '../../../core/models/reasoning_request.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/compress_context_options.dart';
import '../../../core/models/conversation.dart';
import '../../../core/services/chat/context_compression_service.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/models/model_spec.dart' show ChatProtocol;
import '../../../core/services/api/chat_api_service.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/logging/flutter_logger.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../core/services/memory/memory_pipeline.dart';
import '../../../core/services/memory/memory_prompts.dart';
import '../../../core/services/memory/memory_trace.dart';
import '../../../core/utils/token_estimator.dart';
import '../../../l10n/app_localizations.dart';
import '../../chat/widgets/chat_message_widget.dart' show ToolUIPart;
import '../services/context_usage_service.dart';
import '../services/context_assembly.dart';
import '../services/message_builder_service.dart';
import '../services/message_generation_service.dart';
import '../services/chat_suggestion_service.dart';
import '../utils/model_display_helper.dart';
import 'chat_actions.dart';
import 'file_processing_indicator_controller.dart';
import 'chat_controller.dart';
import 'generation_controller.dart';
import 'stream_controller.dart' as stream_ctrl;

export '../../../core/models/compress_context_options.dart';

enum BackgroundTaskKind { ocr, title, summary, suggestions, memory }

class BatchDeleteGroupPlan {
  const BatchDeleteGroupPlan({
    required this.groupId,
    required this.versionsBefore,
    required this.deletedMessageIds,
  });

  final String groupId;
  final List<ChatMessage> versionsBefore;
  final Set<String> deletedMessageIds;
}

class BatchDeletePlan {
  const BatchDeletePlan({
    required this.groups,
    required this.clearedVersionSelectionGroupIds,
  });

  static const empty = BatchDeletePlan(
    groups: <String, BatchDeleteGroupPlan>{},
    clearedVersionSelectionGroupIds: <String>{},
  );

  final Map<String, BatchDeleteGroupPlan> groups;
  final Set<String> clearedVersionSelectionGroupIds;

  bool get isEmpty => groups.isEmpty;

  Set<String> get deletedMessageIds => {
    for (final group in groups.values) ...group.deletedMessageIds,
  };
}

/// Result of [HomeViewModel.prepareConversationSwitch]: everything needed to
/// commit a conversation switch atomically once the caller is ready.
class PreparedConversationSwitch {
  const PreparedConversationSwitch({
    required this.conversation,
    required this.window,
  });

  final Conversation conversation;
  final FetchedConversationWindow window;
}

/// ViewModel for the home page, combining actions + services.
///
/// This ViewModel:
/// - Holds all page state (conversation, messages, loading, etc.)
/// - Calls ChatActions for business operations
/// - Notifies UI of state changes via ChangeNotifier
/// - Handles conversation switching/creation
///
/// UI layer only needs to:
/// - Listen to this ViewModel
/// - Call simple methods like sendMessage(), regenerate(), etc.
/// - Handle UI-specific concerns (snackbars, scrolling, animations)
class HomeViewModel extends ChangeNotifier {
  HomeViewModel({
    required this._chatService,
    required this._messageBuilderService,
    required this._messageGenerationService,
    required this._generationController,
    required this._streamController,
    required this._chatController,
    required this._contextProvider,
    required this.getTitleForLocale,
    ContextUsageService? contextUsage,
  }) : _contextUsage = contextUsage {
    // Initialize ChatActions
    _chatActions = ChatActions(
      chatService: _chatService,
      chatController: _chatController,
      streamController: _streamController,
      generationController: _generationController,
      messageGenerationService: _messageGenerationService,
      contextProvider: _contextProvider,
      viewModel: this,
      contextUsage: contextUsage,
    );

    _messageBuilderService.isDelegationActive =
        _chatActions.subagents.isDelegationActive;
    // Wire up callbacks
    _chatActions.onMessagesChanged = _onMessagesChanged;
    _chatActions.onSendPairAppended = () => onScrollToBottom?.call();
    _chatActions.onLoadingChanged = _onLoadingChanged;
    _chatActions.onContentUpdated = _onContentUpdated;
    _chatActions.onStreamError = _onStreamError;
    _chatActions.onContextOverflow = (message, error, originalParts) {
      if (onContextOverflow != null) {
        onContextOverflow!(message, error, originalParts);
      } else {
        onError?.call(error);
      }
    };
    _chatActions.onMaybeGenerateTitle = _onMaybeGenerateTitle;
    _chatActions.onMaybeGenerateSummary = _onMaybeGenerateSummary;
    _chatActions.onMaybeGenerateSuggestions = _onMaybeGenerateSuggestions;
    _chatActions.onStreamFinished = _onStreamFinished;
    _chatActions.onAssistantMessageFinished = _onAssistantMessageFinished;
    _chatActions.onFileProcessingStarted = _onFileProcessingStarted;
    _chatActions.onFileProcessingFinished = _onFileProcessingFinished;
    _chatService.contextCompression.isConversationBusy = _isConversationBusy;
    _chatService.contextCompression.isInputPaused =
        _pausedQueuedInputs.contains;
    _chatService.contextCompression.estimateCandidate =
        _estimateCompressedContext;
    _chatService.contextCompression.addListener(_onCompressionChanged);
    _removedAttachmentSubscription = _chatService.removedAttachmentRevisions
        .listen(_refreshRemovedAttachments);
    _chatService.contextCompression.onContextChangeFinished = (id, applied) {
      if (!applied && _queuedInputs.containsKey(id)) {
        if (_pausedQueuedInputs.add(id)) {
          _chatService.contextCompression.refreshInputStatus();
        }
      }
      notifyListeners();
      if (applied || !_queuedInputs.containsKey(id)) {
        unawaited(_drainConversationWork(id));
      }
    };
    for (final task in _chatService.contextCompression.tasks.toList()) {
      _chatService.contextCompression.resumeIfReady(task.conversationId);
    }
  }

  // ============================================================================
  // Dependencies
  // ============================================================================

  final ChatService _chatService;
  // ignore: unused_field - Reserved for future use (direct message building)
  final MessageBuilderService _messageBuilderService;
  // ignore: unused_field - Reserved for future use (direct generation control)
  final MessageGenerationService _messageGenerationService;
  final GenerationController _generationController;
  final stream_ctrl.StreamController _streamController;
  final ChatController _chatController;
  final BuildContext _contextProvider;
  final ContextUsageService? _contextUsage;
  final ChatSuggestionService _suggestionService =
      const ChatSuggestionService();
  late final ChatActions _chatActions;

  @visibleForTesting
  ChatActions get debugChatActions => _chatActions;
  final Map<String, QueuedChatInput> _queuedInputs = {};
  final Set<String> _drainingQueuedInputs = {};
  final Set<String> _pausedQueuedInputs = {};
  final Map<String, String> _compressionStates = {};

  ContextCompressionTask? get currentCompressionTask =>
      currentConversation == null
      ? null
      : _chatService.contextCompression.taskFor(currentConversation!.id);

  bool get currentQueuedInputPaused =>
      _pausedQueuedInputs.contains(currentConversation?.id);

  bool _isConversationBusy(String id) =>
      _chatController.isConversationLoading(id) ||
      _chatActions.isSendInFlight(id) ||
      _chatActions.activeStreamingMessageId(id) != null;

  Future<CompressionBudget> _estimateCompressedContext(
    String id,
    List<ChatMessage> history, {
    bool? fixedContextStart,
  }) async {
    final settings = _contextProvider.read<SettingsProvider>();
    final conversation = _chatService.getConversation(id);
    if (conversation == null) throw StateError('conversation_not_found');
    final assistant = _contextProvider
        .read<AssistantProvider>()
        .resolveConversationAssistant(conversation.assistantId);
    final model = _messageGenerationService.getModelConfig(
      settings,
      assistant,
      conversation: conversation,
    );
    if (model.providerKey == null || model.modelId == null) {
      throw StateError('no_model');
    }
    final config = settings.getProviderConfig(model.providerKey!);
    final messages = List<ChatMessage>.of(history);
    final queued = _queuedInputs[id];
    if (queued != null) {
      messages.add(
        ChatMessage(
          role: 'user',
          conversationId: id,
          parts: await _messageGenerationService.buildUserMessagePreviewParts(
            queued.input,
            assistant: assistant,
          ),
        ),
      );
    }
    final preview = await _messageGenerationService.previewContextAssembly(
      conversationId: id,
      providerKey: model.providerKey!,
      modelId: model.modelId!,
      assistantId: conversation.assistantId,
      messagesOverride: messages,
      fixedContextStart: fixedContextStart,
    );
    final job = ContextEstimateJob(
      preview: preview,
      kind: ProviderConfig.classify(
        model.providerKey!,
        explicitType: config.forModelProtocol(model.modelId!).providerType,
      ),
    );
    final estimate = await Isolate.run(job.call);
    final window = ModelSpecResolver.instance
        .spec(config, model.modelId!)
        .contextWindow;
    final reserve =
        assistant?.maxTokens ??
        (window == null ? 0 : (window ~/ 10).clamp(1, 4096));
    return (usedTokens: estimate.total + reserve, contextWindow: window);
  }

  void _onCompressionChanged() {
    var queueChanged = false;
    for (final task in _chatService.contextCompression.tasks) {
      if (task.automatic || task.ownsContinuation) continue;
      final state = '${task.id}:${task.phase.name}';
      if (_compressionStates[task.conversationId] == state) continue;
      _compressionStates[task.conversationId] = state;
      if (task.phase == CompressionPhase.completed &&
          task.resultConversationId == null) {
        queueChanged =
            _pausedQueuedInputs.remove(task.conversationId) || queueChanged;
        unawaited(_drainConversationWork(task.conversationId));
      } else if ((task.phase == CompressionPhase.review || !task.active) &&
          _queuedInputs.containsKey(task.conversationId)) {
        queueChanged =
            _pausedQueuedInputs.add(task.conversationId) || queueChanged;
      } else if (!task.active &&
          !_queuedInputs.containsKey(task.conversationId)) {
        unawaited(_chatActions.subagents.drainReports(task.conversationId));
      }
    }
    if (queueChanged) _chatService.contextCompression.refreshInputStatus();
    notifyListeners();
  }

  late final StreamSubscription<Set<String>> _removedAttachmentSubscription;
  bool _disposed = false;
  Future<void>? _pendingGenerationShutdown;
  Future<void>? get pendingGenerationShutdown => _pendingGenerationShutdown;

  Future<void> _refreshRemovedAttachments(Set<String> changed) async {
    final visible = {
      for (final message in _chatController.messages)
        if (changed.contains(message.id)) message.id: message,
    };
    if (visible.isEmpty) return;
    try {
      final loaded = await _chatService.loadMessagesByIds(
        visible.keys.toList(),
      );
      if (_disposed) return;
      final updated = {for (final message in loaded) message.id: message};
      var replaced = false;
      for (final (index, old) in _chatController.messages.indexed) {
        final next = updated[old.id];
        if (next == null || !identical(visible[old.id], old)) continue;
        _chatController.messages[index] = next;
        if (next.role == 'assistant') {
          _streamController.restoreToolParts(
            next.id,
            (_) => _chatService.getToolEventsForMessage(next),
          );
        }
        replaced = true;
      }
      if (replaced) {
        _chatController.invalidateCache();
        notifyListeners();
      }
    } catch (error) {
      FlutterLogger.log(
        'Could not refresh deleted image: ${error.runtimeType}',
        tag: 'StorageAttachments',
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pendingGenerationShutdown = _chatActions.detach();
    _messageBuilderService.isDelegationActive = null;
    _removedAttachmentSubscription.cancel();
    final compression = _chatService.contextCompression;
    compression.removeListener(_onCompressionChanged);
    if (compression.isConversationBusy == _isConversationBusy) {
      compression.isConversationBusy = null;
      compression.isInputPaused = null;
      compression.estimateCandidate = null;
      compression.onContextChangeFinished = null;
    }
    super.dispose();
  }

  /// Function to get localized title
  final String Function(BuildContext context) getTitleForLocale;

  // ============================================================================
  // Callbacks for UI (set by HomePage)
  // ============================================================================

  /// Called when an error occurs (UI should show snackbar).
  void Function(String error)? onError;
  void Function(
    String providerId,
    String modelId,
    ChatProtocol protocol,
    String error,
  )?
  onProtocolError;
  void Function(
    ChatMessage message,
    String error,
    List<MessagePart> originalParts,
  )?
  onContextOverflow;

  /// Called when a non-blocking background model task fails.
  void Function(BackgroundTaskKind task, Object error)? onBackgroundTaskError;

  /// Called when a warning occurs (UI should show snackbar).
  void Function(String warning)? onWarning;

  /// Called when streaming finishes (UI may show notification).
  void Function(String conversationId)? onStreamFinished;
  VoidCallback? onConversationIdle;

  /// Completes once downstream work has taken over background execution.
  FutureOr<void> Function(ChatMessage message)? onAssistantMessageFinished;

  /// Called to schedule inline image sanitization.
  void Function(String messageId, String content, {bool immediate})?
  onScheduleImageSanitize;

  /// Called when scrolling to bottom is needed.
  VoidCallback? onScrollToBottom;

  /// Called for haptic feedback.
  VoidCallback? onHapticFeedback;

  /// Called when conversation is successfully switched (for animations).
  VoidCallback? onConversationSwitched;

  // ============================================================================
  // State Getters (delegate to ChatController)
  // ============================================================================

  Conversation? get currentConversation => _chatController.currentConversation;
  List<ChatMessage> get messages => _chatController.messages;
  Map<String, int> get versionSelections => _chatController.versionSelections;
  Set<String> get loadingConversationIds => <String>{
    for (final id in _chatController.loadingConversationIds)
      if (!_chatActions.isStopping(id)) id,
  };

  /// Whether send/regenerate or cancellation teardown owns [conversationId].
  bool isConversationSendInFlight(String conversationId) =>
      _chatActions.isSendInFlight(conversationId);
  Map<String, StreamSubscription<dynamic>> get conversationStreams =>
      _chatController.conversationStreams;

  /// StreamController state getters
  Map<String, stream_ctrl.ReasoningData> get reasoning =>
      _streamController.reasoning;
  Map<String, List<stream_ctrl.ReasoningSegmentData>> get reasoningSegments =>
      _streamController.reasoningSegments;
  Map<String, stream_ctrl.ContentSplitData> get contentSplits =>
      _streamController.contentSplits;
  Map<String, List<ToolUIPart>> get toolParts => _streamController.toolParts;

  /// Whether the current conversation should show the generating state.
  bool get isCurrentConversationLoading {
    final cid = currentConversation?.id;
    if (cid == null) return false;
    return _chatController.isConversationLoading(cid) &&
        !_chatActions.isStopping(cid);
  }

  QueuedChatInput? get currentQueuedInput =>
      _queuedInputs[currentConversation?.id];

  final FileProcessingIndicatorController _fileProcessingIndicator =
      FileProcessingIndicatorController();

  /// Id of the assistant message whose attachments are being parsed, or null.
  /// Scoped to a single message so the indicator never appears on every reply.
  ValueNotifier<String?> get processingFilesMessageId =>
      _fileProcessingIndicator.messageId;

  // ============================================================================
  // Internal Callbacks
  // ============================================================================

  void _onMessagesChanged() {
    _chatController.invalidateCache();
    notifyListeners();
  }

  void _onLoadingChanged(String conversationId, bool loading) {
    notifyListeners();
    if (!loading) {
      onConversationIdle?.call();
      _chatService.contextCompression.resumeIfReady(conversationId);
      unawaited(_drainConversationWork(conversationId));
    }
  }

  Future<void> _drainConversationWork(String id) async {
    await _drainQueuedInputIfReady(id);
    if (!_disposed && !_queuedInputs.containsKey(id)) {
      await _chatActions.subagents.drainReports(id);
    }
  }

  void _onContentUpdated(String messageId, String content, int totalTokens) {
    final index = messages.indexWhere((m) => m.id == messageId);
    if (index != -1) {
      final message = messages[index];
      final sameText =
          message.parts.whereType<TextPart>().singleOrNull?.text == content;
      if (sameText && message.totalTokens == totalTokens) return;
      _chatController.replaceMessageSnapshot(
        message.copyWith(
          content: sameText ? null : content,
          totalTokens: totalTokens,
        ),
      );
      // NOTE: Do NOT call notifyListeners() here!
      // Streaming content updates are now handled by StreamingContentNotifier
      // via ValueListenableBuilder, which only rebuilds the streaming message widget.
      // Calling notifyListeners() here would trigger a full page rebuild and cause lag.
    }
  }

  void _onStreamError(String error) {
    if (error.contains('native_compaction_input_overridden') &&
        _contextProvider.mounted) {
      onError?.call(
        AppLocalizations.of(_contextProvider)!.compressionNativeInputOverride,
      );
      return;
    }
    if (error.contains('native_compaction_scope_changed') &&
        _contextProvider.mounted) {
      onError?.call(
        AppLocalizations.of(_contextProvider)!.compressionNativeScopeChanged,
      );
      return;
    }
    onError?.call(error);
  }

  final _pendingAutoTitles = <String>{};

  void _onMaybeGenerateTitle(String conversationId, {String? firstUserText}) {
    if (!_pendingAutoTitles.add(conversationId)) return;
    _runBackgroundTask(
      BackgroundTaskKind.title,
      _maybeGenerateTitleFor(
        conversationId,
        firstUserText: firstUserText,
      ).whenComplete(() => _pendingAutoTitles.remove(conversationId)),
    );
  }

  void _onMaybeGenerateSummary(String conversationId) {
    _runBackgroundTask(
      BackgroundTaskKind.summary,
      _maybeGenerateSummaryFor(conversationId),
    );
  }

  void _onMaybeGenerateSuggestions(String conversationId) {
    _runBackgroundTask(
      BackgroundTaskKind.suggestions,
      _maybeGenerateSuggestionsFor(conversationId),
    );
  }

  void _runBackgroundTask(BackgroundTaskKind task, Future<void> future) {
    unawaited(
      future.onError((error, stackTrace) {
        final reportedError = error ?? 'unknown error';
        FlutterLogger.log(
          '[BackgroundTask:$task] failed: $reportedError\n$stackTrace',
          tag: 'HomeViewModel',
        );
        onBackgroundTaskError?.call(task, reportedError);
      }),
    );
  }

  void _onStreamFinished(String conversationId) {
    onStreamFinished?.call(conversationId);
  }

  Future<void> _onAssistantMessageFinished(ChatMessage message) async {
    await onAssistantMessageFinished?.call(message);
    _onMaybeOrganizeMemory(message.conversationId);
  }

  /// Schedule background memory organize after a successful finalize (§12.1).
  /// Never awaited; failures must not surface as chat errors.
  void _onMaybeOrganizeMemory(String conversationId) {
    try {
      final settings = _contextProvider.read<SettingsProvider>();
      if (settings.legacyMemoryMode) return;
      final convo = _chatService.getConversation(conversationId);
      if (convo == null) return;
      final assistantProvider = _contextProvider.read<AssistantProvider>();
      final assistant = assistantProvider.resolveConversationAssistant(
        convo.assistantId,
      );
      if (assistant == null || !assistant.enableMemory) return;
      if (!assistant.autoOrganizeMemory) return;
      final pipeline = _contextProvider.read<MemoryPipelineService>();
      pipeline.scheduleIfNeeded(
        conversationId: conversationId,
        assistantId: assistant.id,
        onError: (error) =>
            onBackgroundTaskError?.call(BackgroundTaskKind.memory, error),
      );
    } catch (e, st) {
      FlutterLogger.log(
        '[MemoryPipeline] schedule failed: $e\n$st',
        tag: 'HomeViewModel',
      );
    }
  }

  /// Drops the indicator immediately, ignoring the minimum-visible hold. Used
  /// when the conversation the indicator belonged to is no longer on screen.
  void resetFileProcessingIndicator() => _fileProcessingIndicator.reset();

  void _onFileProcessingStarted(String messageId) =>
      _fileProcessingIndicator.start(messageId);

  void _onFileProcessingFinished(String? messageId) =>
      _fileProcessingIndicator.finish(messageId);

  // ============================================================================
  // Public Methods - Message Actions
  // ============================================================================

  /// Send a new message or queue it if the current conversation is busy.
  Future<ChatActionResult> sendScheduledMessage({
    required ChatInputData input,
    required Conversation conversation,
    required Assistant assistant,
    ({String providerKey, String modelId})? modelOverride,
    ValueChanged<String>? onGenerationStarted,
    bool scheduledNotify = true,
    bool scheduledPreview = true,
  }) {
    if (_chatController.isConversationLoading(conversation.id) ||
        _chatActions.activeStreamingMessageId(conversation.id) != null) {
      return Future.value(ChatActionResult.inFlight());
    }
    return _chatActions.sendMessage(
      input: input,
      conversation: conversation,
      assistantOverride: assistant,
      scheduled: true,
      scheduledNotify: scheduledNotify,
      scheduledPreview: scheduledPreview,
      modelOverride: modelOverride,
      onGenerationStarted: onGenerationStarted,
    );
  }

  Future<ChatActionResult> regenerateScheduledMessage({
    required ChatMessage message,
    required Conversation conversation,
    required Assistant assistant,
    ({String providerKey, String modelId})? modelOverride,
    ValueChanged<String>? onGenerationStarted,
    bool scheduledNotify = true,
    bool scheduledPreview = true,
  }) {
    if (_chatController.isConversationLoading(conversation.id) ||
        _chatActions.activeStreamingMessageId(conversation.id) != null) {
      return Future.value(ChatActionResult.inFlight());
    }
    return _chatActions.regenerateAtMessage(
      message: message,
      conversation: conversation,
      assistantOverride: assistant,
      scheduled: true,
      scheduledNotify: scheduledNotify,
      scheduledPreview: scheduledPreview,
      modelOverride: modelOverride,
      preserveFollowingMessages: true,
      onGenerationStarted: onGenerationStarted,
    );
  }

  Future<ChatInputSubmissionResult> sendMessage(ChatInputData input) async {
    final sourceConversation = input.draftSubmission == null
        ? currentConversation
        : _chatService
              .getConversation(input.draftSubmission!.conversationId)
              ?.copyWith();
    if (input.draftSubmission != null && sourceConversation == null) {
      return ChatInputSubmissionResult.rejected;
    }
    await ScheduledTasksService.instance.reconcileBeforeSend();
    if (input.isEmpty) {
      return ChatInputSubmissionResult.rejected;
    }

    final conversation = currentConversation;
    if (conversation == null) {
      // Create new conversation first
      await createNewConversation();
    }

    if (currentConversation == null) {
      onError?.call('no_conversation');
      return ChatInputSubmissionResult.rejected;
    }

    final activeConversation = sourceConversation ?? currentConversation!;
    _queuedInputs.removeWhere(
      (id, _) => _chatService.getConversation(id) == null,
    );
    if (_queuedInputs.containsKey(activeConversation.id)) {
      return ChatInputSubmissionResult.rejected;
    }
    if (_isConversationBusy(activeConversation.id) ||
        _chatService.contextCompression.blocksSending(activeConversation.id)) {
      _queuedInputs[activeConversation.id] = QueuedChatInput(
        conversationId: activeConversation.id,
        input: _cloneInput(input),
      );
      notifyListeners();
      return ChatInputSubmissionResult.queued;
    }

    final success = await _sendMessageToConversation(input, activeConversation);
    return success
        ? ChatInputSubmissionResult.sent
        : ChatInputSubmissionResult.rejected;
  }

  ChatInputData? cancelCurrentQueuedInput() {
    final queued = currentQueuedInput;
    if (queued == null ||
        _drainingQueuedInputs.contains(queued.conversationId)) {
      return null;
    }
    _queuedInputs.remove(queued.conversationId);
    _pausedQueuedInputs.remove(queued.conversationId);
    _chatService.contextCompression.refreshInputStatus();
    notifyListeners();
    unawaited(_chatActions.subagents.drainReports(queued.conversationId));
    return _cloneInput(queued.input);
  }

  Future<bool> _sendMessageToConversation(
    ChatInputData input,
    Conversation conversation,
  ) async {
    if (input.isEmpty) {
      return false;
    }

    _chatActions.onScheduleImageSanitize = onScheduleImageSanitize;

    final sourceAssistant = _contextProvider
        .read<AssistantProvider>()
        .resolveConversationAssistant(conversation.assistantId);
    await _clearSuggestionsFor(conversation.id);

    onHapticFeedback?.call();

    // The indicator is raised by the generation itself, once the assistant
    // message it belongs to exists — nothing to raise or leak here.
    final result = await _chatActions.sendMessage(
      input: input,
      conversation: conversation,
      assistantOverride: sourceAssistant,
    );

    if (input.draftSubmission != null &&
        _chatService.composerDrafts != null &&
        await _chatService.composerDrafts!.wasSubmitted(
          input.draftSubmission!.id,
        )) {
      await _chatService.composerDrafts!.finishSubmission(
        input.draftSubmission!,
      );
      return true;
    }
    if (!result.success) {
      // A concurrent send already owns this conversation; it owns the UI
      // state too, so the loser exits silently.
      if (result.errorMessage == 'in_flight') return false;
      if (result.errorMessage == 'no_model') {
        onWarning?.call('no_model');
      } else if (result.errorMessage != 'empty_input') {
        onError?.call(result.errorMessage ?? 'unknown_error');
      }
      return false;
    }

    return true;
  }

  ChatInputData _cloneInput(ChatInputData input) {
    return ChatInputData(
      text: input.text,
      quotes: input.quotes,
      imagePaths: List<String>.of(input.imagePaths),
      documents: List<DocumentAttachment>.of(input.documents),
      uiContext: input.uiContext,
      draftSubmission: input.draftSubmission,
    );
  }

  Future<void> _drainQueuedInputIfReady(String conversationId) async {
    if (_drainingQueuedInputs.contains(conversationId) ||
        _pausedQueuedInputs.contains(conversationId) ||
        _chatService.contextCompression.blocksSending(conversationId)) {
      return;
    }
    final queued = _queuedInputs[conversationId];
    final conversation = _chatService.getConversation(conversationId);
    if (queued == null || conversation == null) return;
    if (_isConversationBusy(conversationId)) return;

    _drainingQueuedInputs.add(conversationId);
    _queuedInputs.remove(conversationId);
    notifyListeners();

    final input = queued.input;
    final drafts = _chatService.composerDrafts;
    drafts?.submitting.add(conversationId);
    try {
      final success = await _sendMessageToConversation(input, conversation);
      if (!success && _chatService.getConversation(conversationId) != null) {
        _queuedInputs[conversationId] = queued;
        _pausedQueuedInputs.add(conversationId);
      }
    } catch (_) {
      final submission = input.draftSubmission;
      if (drafts != null &&
          submission != null &&
          await drafts.wasSubmitted(submission.id)) {
        await drafts.finishSubmission(submission);
      } else if (_chatService.getConversation(conversationId) != null) {
        _queuedInputs[conversationId] = queued;
        _pausedQueuedInputs.add(conversationId);
      }
    } finally {
      drafts?.submissionIdle(conversationId);
      _drainingQueuedInputs.remove(conversationId);
      _chatService.contextCompression.refreshInputStatus();
      notifyListeners();
    }
  }

  /// Regenerate response at a specific message.
  Future<bool> regenerateAtMessage(
    ChatMessage message, {
    bool assistantAsNewReply = false,
    bool omitImages = false,
    String? expectedContextState,
  }) async {
    final conversation = _chatService
        .getConversation(message.conversationId)
        ?.copyWith();
    if (conversation == null) {
      return false;
    }

    // Set up image sanitization callback before regenerating
    _chatActions.onScheduleImageSanitize = onScheduleImageSanitize;

    onHapticFeedback?.call();
    final assistant = _contextProvider
        .read<AssistantProvider>()
        .resolveConversationAssistant(conversation.assistantId);
    await _clearSuggestionsFor(conversation.id);

    final result = await _chatActions.regenerateAtMessage(
      expectedContextState: expectedContextState,
      omitImages: omitImages,
      message: message,
      conversation: conversation,
      assistantOverride: assistant,
      assistantAsNewReply: assistantAsNewReply,
    );

    if (!result.success) {
      // A concurrent send/regenerate already owns this conversation.
      if (result.errorMessage == 'in_flight') return false;
      if (result.errorMessage == 'no_model') {
        onWarning?.call('no_model');
      } else {
        onError?.call(result.errorMessage ?? 'unknown_error');
      }
      return false;
    }

    return true;
  }

  /// Shows the approval buttons again for calls that were still waiting when
  /// the app closed, and continues the reply once the user has answered.
  void restorePendingApprovals(ChatMessage message) {
    _chatActions.restorePendingApprovals(message)?.then((answers) async {
      if (answers == null || !_contextProvider.mounted) return;
      final continued =
          currentConversation?.id == message.conversationId &&
          await continueAssistantMessageAfterToolAnswer(
            message,
            approvals: answers,
          );
      // Nothing ran if the conversation was busy, so the calls still wait.
      if (!continued) restorePendingApprovals(message);
    });
  }

  Future<bool> continueAssistantMessageAfterToolAnswer(
    ChatMessage message, {
    ToolApprovalAnswers? approvals,
  }) async {
    final conversation = currentConversation;
    if (conversation == null) {
      return false;
    }

    _chatActions.onScheduleImageSanitize = onScheduleImageSanitize;
    await _clearSuggestionsFor(conversation.id);

    final result = await _chatActions.continueAssistantMessageAfterToolAnswer(
      message: message,
      conversation: conversation,
      approvals: approvals,
    );

    if (!result.success) {
      if (result.errorMessage == 'in_flight') return false;
      if (result.errorMessage == 'no_model') {
        onWarning?.call('no_model');
      } else {
        onError?.call(result.errorMessage ?? 'unknown_error');
      }
      return false;
    }

    return true;
  }

  /// Cancel the active streaming.
  Future<void> cancelStreaming() async {
    final id = currentConversation?.id;
    await _chatActions.cancelStreaming(
      currentConversation,
      userRequested: true,
    );
    if (id != null) {
      _chatService.contextCompression.resumeIfReady(id);
      unawaited(_drainQueuedInputIfReady(id));
    }
  }

  @visibleForTesting
  static BatchDeletePlan buildBatchDeletePlan({
    required List<ChatMessage> messages,
    required Set<String> selectedMessageIds,
    bool deleteAllVersions = false,
  }) {
    if (selectedMessageIds.isEmpty || messages.isEmpty) {
      return BatchDeletePlan.empty;
    }

    final byGroup = <String, List<ChatMessage>>{};
    final deletedByGroup = <String, Set<String>>{};
    for (final message in messages) {
      final groupId = message.groupId ?? message.id;
      byGroup.putIfAbsent(groupId, () => <ChatMessage>[]).add(message);
      if (selectedMessageIds.contains(message.id)) {
        deletedByGroup.putIfAbsent(groupId, () => <String>{});
        if (!deleteAllVersions) {
          deletedByGroup[groupId]!.add(message.id);
        }
      }
    }

    if (deletedByGroup.isEmpty) return BatchDeletePlan.empty;

    final groups = <String, BatchDeleteGroupPlan>{};
    final clearedVersionSelectionGroupIds = <String>{};

    for (final entry in deletedByGroup.entries) {
      final groupId = entry.key;
      final versionsBefore = List<ChatMessage>.of(
        byGroup[groupId] ?? const <ChatMessage>[],
      )..sort((a, b) => a.version.compareTo(b.version));
      final deletedMessageIds = deleteAllVersions
          ? versionsBefore.map((message) => message.id).toSet()
          : Set<String>.of(entry.value);
      groups[groupId] = BatchDeleteGroupPlan(
        groupId: groupId,
        versionsBefore: versionsBefore,
        deletedMessageIds: deletedMessageIds,
      );

      if (deletedMessageIds.length == versionsBefore.length) {
        clearedVersionSelectionGroupIds.add(groupId);
      }
    }

    return BatchDeletePlan(
      groups: groups,
      clearedVersionSelectionGroupIds: clearedVersionSelectionGroupIds,
    );
  }

  Future<BatchDeletePlan> planMessageDeletion({
    required String conversationId,
    required Set<String> messageIds,
    required bool deleteAllVersions,
  }) async {
    final versions = await _chatService.loadVersionHeadersForRevisions(
      conversationId,
      messageIds,
    );
    return buildBatchDeletePlan(
      messages: versions,
      selectedMessageIds: messageIds,
      deleteAllVersions: deleteAllVersions,
    );
  }

  Future<Set<String>> deleteMessages({
    required String conversationId,
    required BatchDeletePlan plan,
    String? expectedContextState,
  }) async {
    if (plan.isEmpty) return const {};

    // Deleting the row an active generation checkpoints into would make the
    // next streaming write hit a foreign key on deleted messages; stop the
    // generation first.
    final streamingMessageId = _chatActions.activeStreamingMessageId(
      conversationId,
    );
    if (streamingMessageId != null &&
        plan.deletedMessageIds.contains(streamingMessageId)) {
      await _chatActions.cancelStreaming(
        _chatService.getConversation(conversationId),
      );
    }

    final deletedMessageIds = await _chatService.deleteMessages(
      expectedContextState: expectedContextState,
      conversationId: conversationId,
      messageIds: plan.deletedMessageIds,
      expectedGroupRevisionIds: {
        for (final group in plan.groups.values)
          for (final version in group.versionsBefore) version.id,
      },
      versionSelectionChanges: null,
    );
    if (deletedMessageIds.isEmpty) return deletedMessageIds;
    for (final id in deletedMessageIds) {
      _streamController.clearMessageState(id);
    }
    if (currentConversation?.id == conversationId) {
      _chatController.updateCurrentConversation(
        _chatService.getConversation(conversationId),
      );
      _chatController.loadVersionSelections();
      await _chatController.refreshTimelineAfterMutation(
        removedRevisionIds: deletedMessageIds,
        survivingVersionsByGroup: {
          for (final group in plan.groups.values)
            group.groupId: [
              for (final version in group.versionsBefore)
                if (!deletedMessageIds.contains(version.id)) version,
            ],
        },
      );
    }
    notifyListeners();
    return deletedMessageIds;
  }

  /// Applies the exact revisions confirmed for one message group.
  Future<Set<String>> deleteMessageVersions({
    required ChatMessage message,
    required List<ChatMessage> versionsBefore,
    required Set<String> deletedMessageIds,
    String? expectedContextState,
  }) async {
    final gid = message.groupId ?? message.id;
    final conversationId = message.conversationId;
    bool isCurrentConversation() => currentConversation?.id == conversationId;
    final keepingCurrent = !deletedMessageIds.contains(message.id);
    final streamingId = _chatActions.activeStreamingMessageId(conversationId);
    if (streamingId != null && deletedMessageIds.contains(streamingId)) {
      if (keepingCurrent &&
          !await _chatService.canDeleteOtherVersions(
            conversationId,
            message.id,
            deletedMessageIds,
          )) {
        return const {};
      }
      final active = _chatActions.activeStreamingMessageId(conversationId);
      if (active != null) {
        if (active != streamingId) return const {};
        await _chatActions.cancelStreamingById(conversationId);
      }
    }
    final removedIds = await _chatService.deleteMessages(
      conversationId: conversationId,
      messageIds: deletedMessageIds,
      versionSelectionChanges: keepingCurrent ? const {} : null,
      retainedMessageId: keepingCurrent ? message.id : null,
      expectedContextState: expectedContextState,
    );
    if (removedIds.isEmpty) return removedIds;
    for (final id in removedIds) {
      _streamController.clearMessageState(id);
    }
    if (isCurrentConversation()) {
      _chatController.updateCurrentConversation(
        _chatService.getConversation(conversationId),
      );
      _chatController.loadVersionSelections();
      await _chatController.refreshTimelineAfterMutation(
        removedRevisionIds: removedIds,
        survivingVersionsByGroup: {
          gid: [
            for (final candidate in versionsBefore)
              if (!removedIds.contains(candidate.id)) candidate,
          ],
        },
      );
    }
    notifyListeners();
    return removedIds;
  }

  // ============================================================================
  // Public Methods - Conversation Management
  // ============================================================================

  void _syncContextUsageConversation(String? conversationId) {
    _contextUsage?.setActiveConversation(conversationId);
  }

  /// Switch to an existing conversation.
  ///
  /// The caller flushes the current conversation's progress before invoking
  /// this; do not flush here again.
  Future<void> switchConversation(String id) async {
    final assistantProvider = _contextProvider.read<AssistantProvider>();

    // Reset processing state on switch
    resetFileProcessingIndicator();

    if (currentConversation?.id == id) return;

    final convo = _chatService.getCompleteConversation(id);
    if (convo != null) {
      _chatService.setCurrentConversation(id);
      _syncContextUsageConversation(id);
      // Assistant preference persistence runs concurrently with the window
      // load; setCurrentAssistant notifies before its disk write completes.
      final assistantSwitch = _assistantSwitchFor(
        assistantProvider,
        convo.assistantId,
      );
      await Future.wait([
        _chatController.setCurrentConversationAndLoad(convo),
        if (assistantSwitch != null) assistantSwitch,
      ]);
      // Arm the new list's initial position before listeners can paint it with
      // the previous conversation's scroll offset.
      onConversationSwitched?.call();
      restoreRetryUiFromStreamingState();
      notifyListeners();
      unawaited(_drainQueuedInputIfReady(id));
    }
  }

  /// Fetch phase of an animated conversation switch: loads the target
  /// conversation's initial window without committing any state, so the
  /// caller can keep the previous list covered until it is ready to commit
  /// via [commitConversationSwitch]. Returns null when the switch is a no-op
  /// or the conversation is gone.
  Future<PreparedConversationSwitch?> prepareConversationSwitch(
    String id,
  ) async {
    // Reset processing state on switch
    resetFileProcessingIndicator();

    if (currentConversation?.id == id) return null;

    final convo = _chatService.getCompleteConversation(id);
    if (convo == null) return null;

    // The assistant switch is deferred to commitConversationSwitch: it
    // notifies listeners and rewrites the global currentAssistantId, so
    // running it here would leak the side effect when this preparation is
    // superseded and discarded before commit.
    final window = await _chatController.fetchConversationWindow(convo);
    return PreparedConversationSwitch(conversation: convo, window: window);
  }

  /// Installs the prepared window while the switch still owns the UI.
  Future<bool> commitConversationSwitch(
    PreparedConversationSwitch? prepared, {
    required bool Function() isCurrent,
  }) async {
    while (prepared != null && isCurrent()) {
      final id = prepared.conversation.id;
      if (_chatService.getCompleteConversation(id) == null) return false;
      final page = prepared.window.page;
      if (page == null || _chatService.isTimelinePageCurrent(page)) {
        _commitConversationSwitch(prepared);
        return true;
      }

      // A background reply can finish after the window was read and before
      // this switch is ready to display it. Reload the complete reply.
      prepared = await prepareConversationSwitch(id);
    }
    return false;
  }

  void _commitConversationSwitch(PreparedConversationSwitch prepared) {
    final id = prepared.conversation.id;
    // Capture the outgoing reply while its window is still installed. The
    // target is ready to show even if the checkpoint writer is busy.
    _chatActions.saveProgressOnNavigation(currentConversation);
    _chatService.setCurrentConversation(id);
    _syncContextUsageConversation(id);
    _chatController.commitConversationWindow(
      prepared.window,
      onDeferredGroupDataLoaded: notifyListeners,
    );
    // Same concurrency as switchConversation: the assistant change notifies
    // before its disk write completes.
    final assistantProvider = _contextProvider.read<AssistantProvider>();
    final assistantSwitch = _assistantSwitchFor(
      assistantProvider,
      prepared.conversation.assistantId,
    );
    if (assistantSwitch != null) unawaited(assistantSwitch);
    // Arm the new list's initial position before listeners can paint it with
    // the previous conversation's scroll offset.
    onConversationSwitched?.call();
    restoreRetryUiFromStreamingState();
    notifyListeners();
    unawaited(_drainQueuedInputIfReady(id));
  }

  /// Starts persisting the assistant preference for a switch, or null when
  /// the assistant does not change.
  Future<void>? _assistantSwitchFor(
    AssistantProvider assistantProvider,
    String? convoAssistantId,
  ) {
    final assistant = assistantProvider.resolveConversationAssistant(
      convoAssistantId,
    );
    if (assistant == null ||
        assistantProvider.currentAssistantId == assistant.id) {
      return null;
    }
    return assistantProvider.setCurrentAssistant(assistant.id);
  }

  /// Returns this request's new or reused entry even if navigation changes
  /// while its preset messages are being persisted.
  Future<Conversation?> createNewConversation({
    String? assistantId,
    bool fresh = false,
  }) async {
    // Flush current conversation progress before creating new
    await _chatActions.flushConversationProgress(currentConversation);
    if (!_contextProvider.mounted) return null;

    // Reset processing state on create
    resetFileProcessingIndicator();

    final ap = _contextProvider.read<AssistantProvider>();
    try {
      await ap.loaded;
    } catch (e) {
      onError?.call(e.toString());
      return null;
    }
    if (!_contextProvider.mounted) return null;
    final targetAssistantId = assistantId ?? ap.currentAssistantId;
    final a = ap.getById(targetAssistantId ?? '');

    final existingEntryId = _chatService.composerDrafts
        ?.newEntry(targetAssistantId)
        ?.id;
    final title = getTitleForLocale(_contextProvider);
    // A safe launch owns a new history entry, so both its draft and the
    // assistant's previous unsent draft remain reachable.
    final conversation = fresh
        ? await _chatService.createConversation(
            title: title,
            assistantId: targetAssistantId,
          )
        : await _chatService.createDraftConversation(
            title: title,
            assistantId: targetAssistantId,
            reuseNewEntry: true,
          );

    final restoringEntry = existingEntryId == conversation.id;
    if (restoringEntry) {
      // Presets can already have persisted messages in an unsent new entry.
      await _chatController.setCurrentConversationAndLoad(conversation);
      if (currentConversation?.id != conversation.id) return conversation;
    } else {
      _chatController.setDraftConversation(conversation);
    }
    _syncContextUsageConversation(conversation.id);
    _streamController.clearAllState(
      keepMessageIds: _chatActions.activeStreamingMessageIds,
    );
    notifyListeners();

    if (restoringEntry || fresh) return conversation;

    // Inject assistant preset messages into new conversation (ordered)
    try {
      final presets = ap.getPresetMessagesForAssistant(a?.id);
      if (presets.isNotEmpty && currentConversation != null) {
        final injected = <ChatMessage>[];
        for (final pm in presets) {
          final role = (pm['role'] == 'assistant') ? 'assistant' : 'user';
          final content = (pm['content'] ?? '').trim();
          if (content.isEmpty) continue;
          injected.add(
            await _chatService.addMessage(
              conversationId: conversation.id,
              role: role,
              content: content,
            ),
          );
        }
        // One batch append publishes the whole preset block with a single
        // notify instead of one per message.
        if (injected.isNotEmpty && currentConversation?.id == conversation.id) {
          await _chatController.appendPersistedTailMessages(injected);
        }
      }
    } catch (_) {}

    if (currentConversation?.id == conversation.id) onScrollToBottom?.call();
    return conversation;
  }

  Future<void> toggleTemporaryConversation() async {
    final convo = currentConversation;
    if (convo == null || messages.isNotEmpty) return;

    await _chatActions.flushConversationProgress(currentConversation);
    if (!_contextProvider.mounted) return;

    resetFileProcessingIndicator();

    if (_chatService.isTemporaryConversation(convo.id)) {
      await createNewConversation();
      return;
    }

    final ap = _contextProvider.read<AssistantProvider>();
    try {
      await ap.loaded;
    } catch (e) {
      onError?.call(e.toString());
      return;
    }
    if (!_contextProvider.mounted) return;
    final conversation = await _chatService.createDraftConversation(
      title: AppLocalizations.of(_contextProvider)!.temporaryChatTitle,
      assistantId: ap.currentAssistantId,
      temporary: true,
    );

    _chatController.setDraftConversation(conversation);
    _syncContextUsageConversation(conversation.id);
    _streamController.clearAllState(
      keepMessageIds: _chatActions.activeStreamingMessageIds,
    );
    notifyListeners();
    onScrollToBottom?.call();
  }

  /// Fork conversation at a specific message.
  Future<void> forkConversation(ChatMessage message) async {
    final sourceConversation = currentConversation;
    if (sourceConversation == null) return;
    final newConvo = await _chatService.forkConversationAtRevision(
      sourceConversationId: sourceConversation.id,
      sourceRevisionId: message.id,
      preserveVersions: _contextProvider
          .read<SettingsProvider>()
          .forkKeepMessageVersions,
    );

    // Navigation during the copy owns the current page. The service activates
    // the fork only while its original owner is still current.
    if (_chatService.currentConversationId != newConvo.id) return;
    // Switch to the new conversation
    _chatService.setCurrentConversation(newConvo.id);
    _syncContextUsageConversation(newConvo.id);
    await _chatController.setCurrentConversationAndLoad(newConvo);
    _restoreMessageUiState();
    onConversationSwitched?.call();
    notifyListeners();
    onScrollToBottom?.call();
  }

  /// Clear context (toggle truncate at tail).
  /// Sets or clears the current conversation's model override.
  ///
  /// Passing null for both makes the conversation follow the assistant again.
  Future<void> setConversationModel({
    String? providerKey,
    String? modelId,
  }) async {
    final convo = currentConversation;
    if (convo == null) return;
    final updated = await _chatService.setConversationModel(
      convo.id,
      providerKey: providerKey,
      modelId: modelId,
    );
    if (updated != null && currentConversation?.id == convo.id) {
      _chatController.updateCurrentConversation(updated);
      notifyListeners();
    }
  }

  Future<void> clearContext() async {
    final convo = currentConversation;
    if (convo == null) return;
    await _chatService.contextCompression.cancel(
      convo.id,
      reason: 'context_cleared',
    );
    await _clearSuggestionsFor(convo.id);
    await _chatService.clearConversationContext(convo.id);
    notifyListeners();
  }

  /// Dispatches compression with captured configuration; user input remains
  /// in the existing queue and is released only after an in-place commit.
  Future<String?> compressContext({
    required CompressContextOptions options,
    String? targetConversationId,
    String? beforeMessageId,
    Set<String>? effectiveMessageIds,
  }) async {
    final convo = targetConversationId == null
        ? currentConversation
        : _chatService.getConversation(targetConversationId);
    if (convo == null) return 'no_conversation';
    final conversationId = convo.id;
    try {
      final request = await buildCompressionRequest(
        conversationId,
        options: options,
        beforeMessageId: beforeMessageId,
        effectiveMessageIds: effectiveMessageIds,
      );
      await _chatService.contextCompression.start(conversationId, request);
      return null;
    } catch (error) {
      return compressionErrorText(error);
    }
  }

  Future<CompressionRequest> buildCompressionRequest(
    String conversationId, {
    required CompressContextOptions options,
    bool automatic = false,
    bool ownsContinuation = false,
    String? beforeMessageId,
    Set<String>? effectiveMessageIds,
    bool Function()? isCancelled,
    Future<bool> Function(ContextOperation)? acceptCandidate,
    CompressionConfig? configOverride,
    int? carryBudgetTokens,
    int? summaryTokenBudget,
    stream_ctrl.GenerationContext? activeGeneration,
  }) async {
    final conversation = _chatService.getConversation(conversationId);
    if (conversation == null) throw StateError('conversation_not_found');
    final settings = _contextProvider.read<SettingsProvider>();
    final locale = Localizations.localeOf(_contextProvider).toLanguageTag();
    final quoteMarker = AppLocalizations.of(
      _contextProvider,
    )!.selectionQuoteMarker;
    // A running turn keeps its assistant and chat model across tool calls.
    final assistants = _contextProvider.read<AssistantProvider>();
    final Assistant? assistant = activeGeneration == null
        ? assistants.resolveConversationAssistant(conversation.assistantId)
        : activeGeneration.assistant;
    bool canUseUserProfile() =>
        assistant != null &&
        (assistants.getById(assistant.id)?.canUseUserProfile ?? false);
    final chatModel = activeGeneration == null
        ? _messageGenerationService.getModelConfig(
            settings,
            assistant,
            conversation: conversation,
          )
        : (
            providerKey: activeGeneration.providerKey,
            modelId: activeGeneration.modelId,
          );
    final preferences =
        configOverride ??
        (await _chatService.compressionConfig(
          conversationId,
          settings.compressionDefaults,
        )).withOverrides(
          CompressionConfig.conversationValues(options.settingsOverrides),
        );
    // The serialized time suffix has a fixed size for each format. Reserve
    // it once per eligible copy, including both JSON-escaped newlines.
    final referenceTime = DateTime.now();
    final timeTagTokens = assistant?.appendCurrentTimeToUserMessage == true
        ? estimateTokens(
            r'\n\n' +
                MemoryPrompts.formatCurrentTimeTag(
                  referenceTime,
                  useIso8601: assistant!.useIso8601TimeFormat,
                ),
          )
        : 0;
    if (options.native) {
      final provider = chatModel.providerKey;
      final model = chatModel.modelId;
      if (provider == null || model == null) throw StateError('no_model');
      final config =
          activeGeneration?.config ??
          settings.getProviderConfig(provider).forModelProtocol(model);
      Future<ContextAssemblyPreview> prepare(CompressionSelection selection) =>
          _messageGenerationService.previewContextAssembly(
            conversationId: conversationId,
            providerKey: provider,
            modelId: model,
            assistantId: assistant?.id,
            messagesOverride: selection.input,
            // Coverage is recorded from this selection, so never trim it again.
            applyMessageLimit: false,
            forceResponses: true,
            promptTime: referenceTime,
          );
      final scope = nativeCompactionScope(config);
      bool cancelled() =>
          (isCancelled?.call() ?? false) ||
          nativeCompactionScope(
                settings.getProviderConfig(provider).forModelProtocol(model),
              ) !=
              scope;
      return CompressionRequest(
        options: options,
        codex: config.oauthProvider == OAuthProvider.chatgpt,
        carryBudgetTokens: carryBudgetTokens,
        carryTimeTagTokens: timeTagTokens,
        prepareNative: (selection) async {
          final prepared = await prepare(selection);
          return ChatApiService.prepareNativeCompactionBody(
            config: config,
            modelId: model,
            messages: prepared.apiMessages,
            tools: [...prepared.tools, ...prepared.mcpTools],
            imageContext: prepared.imageContext,
          );
        },
        canUseUserProfile: canUseUserProfile,
        automatic: automatic,
        ownsContinuation: ownsContinuation,
        acceptCandidate: acceptCandidate,
        config: preferences,
        model: '$provider / $model',
        quoteMarker: quoteMarker,
        beforeMessageId: beforeMessageId,
        effectiveMessageIds: effectiveMessageIds,
        locale: locale,
        isCancelled: cancelled,
        loadReference: (selection) async =>
            (await prepare(selection)).referenceText,
        compactNative: (selection, requestId) async {
          final prepared = await prepare(selection);
          return ChatApiService.compactHistory(
            config: config,
            modelId: model,
            messages: prepared.apiMessages,
            tools: [...prepared.tools, ...prepared.mcpTools],
            imageContext: prepared.imageContext,
            requestId: requestId,
            conversationId: conversationId,
            extraHeaders: _generationController.buildCustomHeaders(assistant),
            isCancelled: cancelled,
            requestTimeout: preferences.requestTimeout,
            retention:
                (options.carry ?? preferences.nativeCarryOriginals).mode ==
                    CarryMode.unset
                ? NativeUserRetention.auto
                : NativeUserRetention.none,
          );
        },
      );
    }
    final model = resolveCompressContextModel(
      compressProvider: preferences.providerId,
      compressModelId: preferences.modelId,
      currentProvider: chatModel.providerKey,
      currentModelId: chatModel.modelId,
    );
    final provider = model.providerKey;
    final modelId = model.modelId;
    if (provider == null || modelId == null) throw StateError('no_model');
    final config = settings
        .getProviderConfig(provider)
        .forModelProtocol(modelId);
    if (!config.enabled ||
        config.disabledModels.contains(modelId) ||
        !config.isModelGroupEnabled(modelId)) {
      throw StateError('no_model');
    }
    if (preferences.providerId != null &&
        !settings.providerConfigs.containsKey(provider)) {
      throw StateError('no_model');
    }
    final library = _chatService.chatRepositoryOrNull?.compression;
    if (preferences.templateId == 'original' && library != null) {
      await library.importOriginalPrompt(settings.compressPrompt);
    }
    final template = library == null
        ? builtInCompressionTemplatesForLocale(
            locale,
          ).firstWhere((t) => t.id == preferences.templateId)
        : await library.template(preferences.templateId, locale: locale);
    final reasoning = settings.compressGenerationReasoningFor(assistant);

    final spec = ModelSpecResolver.instance.spec(config, modelId);
    CompressionGenerate generate(ReasoningRequest choice) =>
        (prompt, requestId, maxTokens, onUsage) =>
            ChatApiService.generateMessage(
              attribution: UsageAttribution(
                UsagePurpose.compression,
                conversationId: conversationId,
                assistantId: assistant?.id,
              ),
              conversationId: conversationId,
              requestId: requestId,
              config: config,
              modelId: modelId,
              reasoning: choice,
              textOnly: true,
              maxTokens: maxTokens,
              retryOverride: const AutoRetryOptions.defaults(),
              requestTimeout: preferences.requestTimeout,
              onUsage: (update) => onUsage(update.usage),
              messages: [
                {'role': 'user', 'content': prompt},
              ],
            );
    return CompressionRequest(
      options: options,
      carryBudgetTokens: carryBudgetTokens,
      carryTimeTagTokens: timeTagTokens,
      canUseUserProfile: canUseUserProfile,
      carryProviderKind: chatModel.providerKey == null
          ? ProviderKind.openai
          : ProviderConfig.classify(
              chatModel.providerKey!,
              explicitType:
                  (activeGeneration?.config ??
                          settings
                              .getProviderConfig(chatModel.providerKey!)
                              .forModelProtocol(chatModel.modelId!))
                      .providerType,
            ),
      model: '$provider / $modelId',
      quoteMarker: quoteMarker,
      config: preferences,
      template: template,
      contextWindowTokens: spec.contextWindow,
      maxOutputTokens: spec.maxOutput,
      locale: locale,
      automatic: automatic,
      beforeMessageId: beforeMessageId,
      effectiveMessageIds: effectiveMessageIds,
      ownsContinuation: ownsContinuation,
      isCancelled: isCancelled,
      acceptCandidate: acceptCandidate,
      loadReference:
          !preferences.includeReference ||
              chatModel.providerKey == null ||
              chatModel.modelId == null
          ? null
          : (selection) async =>
                _messageGenerationService.compressionReferenceText(
                  promptTime: referenceTime,
                  conversationId: conversationId,
                  modelId: chatModel.modelId!,
                  assistantId: assistant?.id,
                  messages: selection.input,
                  includeInstructionInjections:
                      preferences.includeInstructionInjections,
                  summaryInWorldBookScan: preferences.summaryInWorldBookScan,
                ),
      generate: generate(reasoning),
      generateWithoutThinking:
          reasoning == ReasoningRequest.off || !spec.reasoning.canDisable
          ? null
          : generate(ReasoningRequest.off),
      onWindowReported: (value) =>
          settings.rememberContextWindow(provider, config, modelId, value),
      modelRoute: config.contextWindowRoute(modelId),
      summaryTokenBudget: summaryTokenBudget,
      confirmMultipleRequests: automatic && preferences.confirmMultipleRequests,
    );
  }

  Future<bool> compressAndRetryContext(
    ChatMessage failed, {
    required List<MessagePart> originalParts,
  }) async {
    final id = failed.conversationId;
    final service = _chatService.contextCompression;
    final notice = service.noticeFor(id);
    void clearOriginalNotice() {
      if (notice?.failedMessage?.id == failed.id &&
          identical(service.noticeFor(id), notice)) {
        service.clearNotice(id);
      }
    }

    try {
      if (_isConversationBusy(id) || currentConversation?.id != id) {
        throw StateError('context_changed');
      }
      final snapshot = await _chatService.loadContextSnapshot(id);
      if (!_contextProvider.mounted) return false;
      if (snapshot.messages.lastOrNull?.id != failed.id ||
          !listEquals(snapshot.messages.last.parts, failed.parts)) {
        clearOriginalNotice();
        throw StateError('context_changed');
      }
      final user = snapshot.messages.where(isCompressionUserMessage).lastOrNull;
      if (user == null) throw StateError('no_messages');
      final request = await buildCompressionRequest(
        id,
        options: const CompressContextOptions(
          mode: CompressContextLimitMode.keepRecent,
          keepUserMessages: 1,
          regenerateExisting: true,
        ),
        beforeMessageId: user.id,
        ownsContinuation: true,
      );
      final task = await _chatService.contextCompression.runAtSafePoint(
        id,
        request,
      );
      if (task.phase != CompressionPhase.completed) {
        if (_queuedInputs.containsKey(id) && _pausedQueuedInputs.add(id)) {
          _chatService.contextCompression.refreshInputStatus();
        }
        onError?.call(task.error ?? 'compression_incomplete');
        return false;
      }
      final current = await _chatService.loadContextSnapshot(id);
      if (current.messages.lastOrNull?.id != failed.id ||
          !listEquals(current.messages.last.parts, failed.parts) ||
          currentConversation?.id != id) {
        throw StateError('context_changed');
      }
      // Keep the rejected message retryable until its continuation owns the write.
      final result = await _chatActions.continueAssistantMessageAfterToolAnswer(
        message: current.messages.last,
        conversation: _chatService.getConversation(id)!,
        overflowParts: originalParts,
      );
      if (!result.success) {
        onError?.call(result.errorMessage ?? 'context_changed');
      } else {
        clearOriginalNotice();
      }
      return result.success;
    } catch (error) {
      onError?.call(error.toString());
      return false;
    }
  }

  Future<CompressionRequestPreview> previewCompressionRequest(
    String conversationId,
    CompressContextOptions options,
    CompressionConfig config, {
    required Future<ConversationContextHistory> history,
  }) async {
    final snapshot = await history;
    final request = await buildCompressionRequest(
      conversationId,
      options: options,
      configOverride: config,
    );
    final selection = await _selectPreviewHistory(snapshot, options);
    if (selection.missingOriginals) {
      throw StateError('native_compaction_originals_unavailable');
    }
    final messages = await _chatService.messagesForCompression(
      selection.input,
      includeAttachmentsAndTools: options.includeAttachmentsAndTools,
      includeUserProfile: request.canUseUserProfile?.call() ?? true,
      quoteMarker: request.quoteMarker,
    );
    final background = await request.loadReference?.call(selection) ?? '';
    final planner = CompressionPlanner(
      request: request,
      materials: [],
      background: background,
    );
    return _previewCompressionMaterials(
      planner,
      messages,
      options,
      request.quoteMarker,
    );
  }

  /// Update current conversation reference.
  void updateCurrentConversation(Conversation? conversation) {
    _chatController.updateCurrentConversation(conversation);
    notifyListeners();
  }

  Future<bool> loadMoreBefore() async {
    final loaded = await _chatController.loadMoreBefore();
    if (!loaded) return false;
    _restoreMessageUiState();
    notifyListeners();
    return true;
  }

  Future<bool> loadMoreAfter() async {
    final loaded = await _chatController.loadMoreAfter();
    if (!loaded) return false;
    _restoreMessageUiState();
    notifyListeners();
    return true;
  }

  Future<bool> loadUntilMessageVisible(String messageId) async {
    final loaded = await _chatController.loadUntilMessageVisible(messageId);
    if (!loaded) return false;
    _restoreMessageUiState();
    notifyListeners();
    return true;
  }

  /// Set selected version for a message group.
  Future<void> setSelectedVersion(String groupId, int version) async {
    final cid = currentConversation?.id;
    if (cid != null) {
      await _clearSuggestionsFor(cid);
    }
    await _chatController.setSelectedVersion(groupId, version);
    notifyListeners();
  }

  // ============================================================================
  // Public Methods - UI State
  // ============================================================================

  /// Restore per-message UI states after switching conversations.
  void restoreMessageUiState() {
    _restoreMessageUiState();
    notifyListeners();
  }

  /// Re-apply auto-retry countdown from still-running background streams.
  void restoreRetryUiFromStreamingState() {
    final cid = currentConversation?.id;
    if (cid != null) _chatActions.restoreRetryUi(cid);
  }

  void _restoreMessageUiState() {
    _streamController.pruneOffWindowState({
      ..._chatActions.activeStreamingMessageIds,
      for (final message in messages) message.id,
    });
    for (int i = 0; i < messages.length; i++) {
      final m = messages[i];
      if (m.role == 'assistant') {
        _streamController.restoreMessageUiState(
          m,
          getToolEventsFromDb: (id) => _chatService.getToolEventsForMessage(m),
        );
        restorePendingApprovals(m);

        final cleanedContent = _chatService.migrateLegacyGeminiThoughtSignature(
          m.content,
          m.id,
        );
        if (cleanedContent != m.content) {
          final updated = m.copyWith(content: cleanedContent);
          _chatController.replaceMessageSnapshot(updated);
          unawaited(_chatService.updateMessage(m.id, content: cleanedContent));
        }

        // Clean up any inline base64 images persisted from earlier runs
        onScheduleImageSanitize?.call(
          m.id,
          messages[i].content,
          immediate: true,
        );
      }
    }
    restoreRetryUiFromStreamingState();
  }

  /// Serialize reasoning segments to JSON string.
  String serializeReasoningSegments(
    List<stream_ctrl.ReasoningSegmentData> segments,
  ) {
    return _streamController.serializeReasoningSegments(segments);
  }

  /// Collapse message versions to show only selected version per group.
  List<ChatMessage> collapseVersions(List<ChatMessage> items) {
    return _chatController.collapseVersions(items);
  }

  /// Group messages by their groupId.
  Map<String, List<ChatMessage>> groupMessagesByGroup() {
    return _chatController.groupMessagesByGroup();
  }

  /// Test entry for [_maybeGenerateSummaryFor].
  @visibleForTesting
  Future<void> debugMaybeGenerateSummaryFor(String conversationId) =>
      _maybeGenerateSummaryFor(conversationId);

  /// Test entry for [_maybeGenerateTitleFor].
  @visibleForTesting
  Future<void> debugMaybeGenerateTitleFor(
    String conversationId, {
    bool force = false,
  }) => _maybeGenerateTitleFor(conversationId, force: force);

  // ============================================================================
  // Title Generation
  // ============================================================================

  /// Generate title for a conversation if needed.
  Future<void> _maybeGenerateTitleFor(
    String conversationId, {
    bool force = false,
    String? firstUserText,
  }) async {
    final convo = _chatService.getConversation(conversationId);
    if (convo == null) return;
    final originalTitle = convo.title;
    if (!force &&
        originalTitle.isNotEmpty &&
        originalTitle != getTitleForLocale(_contextProvider)) {
      return;
    }

    final settings = _contextProvider.read<SettingsProvider>();
    if (!settings.isTitleGenerationEnabled) return;

    final assistantProvider = _contextProvider.read<AssistantProvider>();

    // Get assistant for this conversation
    final assistant = assistantProvider.resolveConversationAssistant(
      convo.assistantId,
    );
    final chatModel = resolveChatModel(
      settings,
      conversation: convo,
      assistant: assistant,
    );
    final provKey = settings.titleModelProvider ?? chatModel.providerKey;
    final mdlId = settings.titleModelId ?? chatModel.modelId;
    if (provKey == null || mdlId == null) return;
    final cfg = settings.getProviderConfig(provKey);
    final reasoning = settings.titleGenerationReasoningFor(assistant);
    final locale = Localizations.localeOf(_contextProvider).toLanguageTag();

    final content = await _chatService.generateTitleSource(
      convo.id,
      firstUserText: firstUserText,
    );

    String prompt = settings.titlePrompt
        .replaceAll('{locale}', locale)
        .replaceAll('{content}', content);

    try {
      final title = (await ChatApiService.generateText(
        attribution: UsageAttribution(
          UsagePurpose.title,
          conversationId: convo.id,
          assistantId: convo.assistantId,
        ),
        conversationId: convo.id,
        config: cfg,
        modelId: mdlId,
        prompt: prompt,
        reasoning: reasoning,
        skipImageParsing: true,
      )).trim();
      if (title.isNotEmpty) {
        await _chatService.renameConversation(
          convo.id,
          title,
          expectedTitle: force ? null : originalTitle,
        );
        if (!_disposed && currentConversation?.id == convo.id) {
          _chatController.updateCurrentConversation(
            _chatService.getConversation(convo.id),
          );
          notifyListeners();
        }
      } else {
        onBackgroundTaskError?.call(BackgroundTaskKind.title, 'empty_response');
      }
    } catch (e) {
      FlutterLogger.log(
        '[TitleGen] Generation failed: $e',
        tag: 'HomeViewModel',
      );
      onBackgroundTaskError?.call(BackgroundTaskKind.title, e);
    }
  }

  /// Force generate title for the current conversation.
  Future<void> generateTitle({bool force = false}) async {
    final cid = currentConversation?.id;
    if (cid != null) {
      await _maybeGenerateTitleFor(cid, force: force);
    }
  }

  // ============================================================================
  // Summary Generation
  // ============================================================================

  /// Generate summary for a conversation if conditions are met.
  /// Triggers after the configured number of new messages since last summary.
  Future<void> _maybeGenerateSummaryFor(String conversationId) async {
    final convo = _chatService.getConversation(conversationId);
    if (convo == null) return;
    // Summaries only feed past-conversation search; temporary chats are never searchable.
    if (_chatService.isTemporaryConversation(convo.id)) return;

    final settings = _contextProvider.read<SettingsProvider>();
    if (!_chatService.isMessageCountKnown(conversationId)) return;
    final msgCount = _chatService.getMessageCount(conversationId);
    final assistantProvider = _contextProvider.read<AssistantProvider>();

    // Get assistant for this conversation
    final assistant = assistantProvider.resolveConversationAssistant(
      convo.assistantId,
    );

    final reasoning = settings.summaryGenerationReasoningFor(assistant);

    final legacy = settings.legacyMemoryMode;
    if (legacy) {
      if (assistant?.allowPastConversationRecall != true) return;
    } else if (!MemoryPipelineService.shouldGenerateConversationSummary(
      allowPastConversationRecall:
          assistant?.allowPastConversationRecall == true,
      generateConversationSummary:
          assistant?.generateConversationSummary == true,
    )) {
      return;
    }

    final triggerMessageCount =
        assistant?.recentChatsSummaryMessageCount ??
        Assistant.defaultRecentChatsSummaryMessageCount;
    if (msgCount == 0 ||
        msgCount - convo.lastSummarizedMessageCount < triggerMessageCount) {
      return;
    }

    // Use summary model if configured, else fall back to title model, then current model
    final provKey =
        settings.summaryModelProvider ??
        settings.titleModelProvider ??
        assistant?.chatModelProvider ??
        settings.currentModelProvider;
    final mdlId =
        settings.summaryModelId ??
        settings.titleModelId ??
        assistant?.chatModelId ??
        settings.currentModelId;
    if (provKey == null || mdlId == null) return;

    final cfg = settings.getProviderConfig(provKey);

    final previousSummary = (convo.summary ?? '').trim();
    final content = await _chatService.generateSummarySource(
      convo.id,
      start: convo.lastSummarizedMessageCount.clamp(0, msgCount),
      end: msgCount,
    );
    if (content.isEmpty) return;

    final prompt = settings.summaryPrompt
        .replaceAll('{previous_summary}', previousSummary)
        .replaceAll('{user_messages}', content);

    final traceHandle = legacy ? null : _beginSummaryTrace(convo, assistant);
    final traceStep = traceHandle?.beginStep(
      MemoryTraceStepKind.conversationSummary,
    );
    traceStep?.appendPrompt(prompt);

    try {
      final summary = (await ChatApiService.generateText(
        attribution: UsageAttribution(
          UsagePurpose.summary,
          conversationId: convo.id,
          assistantId: convo.assistantId,
        ),
        conversationId: convo.id,
        config: cfg,
        modelId: mdlId,
        prompt: prompt,
        reasoning: reasoning,
        skipImageParsing: true,
      )).trim();
      traceStep?.appendResponse(summary);

      if (summary.isNotEmpty) {
        await _chatService.updateConversationSummary(
          convo.id,
          summary,
          msgCount,
        );
        traceStep?.addMutation(
          MemoryTraceMutation(
            kind: MemoryTraceMutationKind.conversationSummaryWritten,
            targetId: convo.id,
            before: previousSummary.isEmpty ? null : previousSummary,
            after: summary,
          ),
        );
      }
      traceStep?.finish(MemoryTraceStepStatus.success);
      traceHandle?.commit(advanced: summary.isNotEmpty);
      if (summary.isNotEmpty) {
        if (currentConversation?.id == convo.id) {
          _chatController.updateCurrentConversation(
            _chatService.getConversation(convo.id),
          );
          notifyListeners();
        }
      } else {
        onBackgroundTaskError?.call(
          BackgroundTaskKind.summary,
          'empty_response',
        );
      }
    } catch (e) {
      // Keep the old summary when background generation fails.
      traceStep?.finish(MemoryTraceStepStatus.failed, error: e.toString());
      traceHandle?.commit(error: e.toString());
      onBackgroundTaskError?.call(BackgroundTaskKind.summary, e);
    }
  }

  /// Open a trace for background summary generation (feeds past-conversation
  /// recall). Never throws.
  MemoryTraceHandle? _beginSummaryTrace(
    Conversation convo,
    Assistant? assistant,
  ) {
    // Temporary chats are discarded on exit; keep their traces out of the UI.
    if (_chatService.isTemporaryConversation(convo.id)) {
      return null;
    }
    try {
      return MemoryTraceRecorder.instance.begin(
        trigger: MemoryTraceTrigger.conversationSummary,
        scope: assistant == null
            ? MemoryTraceScope.global
            : memoryTraceScopeOf(assistant.memoryWriteScope),
        conversationId: convo.id,
        conversationTitle: convo.title,
        assistantId: assistant?.id,
        assistantName: assistant?.name,
      );
    } catch (_) {
      return null;
    }
  }

  // ============================================================================
  // Chat Suggestions
  // ============================================================================

  final Map<String, Object> _suggestionRequests = {};

  Future<void> _clearSuggestionsFor(String conversationId) async {
    // A completed request may already have queued its write behind a send.
    final pending = _suggestionRequests.remove(conversationId) != null;
    final convo = _chatService.getConversation(conversationId);
    if (convo == null || (!pending && convo.chatSuggestions.isEmpty)) return;
    await _chatService.clearConversationSuggestions(conversationId);
    if (currentConversation?.id == conversationId) {
      _chatController.updateCurrentConversation(
        _chatService.getConversation(conversationId),
      );
      notifyListeners();
    }
  }

  Future<void> _maybeGenerateSuggestionsFor(String conversationId) async {
    final convo = _chatService.getConversation(conversationId);
    if (convo == null) return;

    final settings = _contextProvider.read<SettingsProvider>();
    if (!settings.isSuggestionGenerationEnabled) return;

    // Read context-dependent inputs before the async gap below.
    final assistantProvider = _contextProvider.read<AssistantProvider>();
    final assistant = assistantProvider.resolveConversationAssistant(
      convo.assistantId,
    );
    final chatModel = resolveChatModel(
      settings,
      conversation: convo,
      assistant: assistant,
    );
    final provKey = settings.suggestionModelProvider ?? chatModel.providerKey;
    final mdlId = settings.suggestionModelId ?? chatModel.modelId;
    if (provKey == null || mdlId == null) return;
    final locale = Localizations.localeOf(_contextProvider).toLanguageTag();
    final reasoning = settings.suggestionGenerationReasoningFor(assistant);

    final request = Object();
    _suggestionRequests[conversationId] = request;
    final truncateIndex = _chatService.getContextStartIndex(conversationId);
    final prompt = settings.suggestionPrompt;
    bool isCurrent() =>
        identical(_suggestionRequests[conversationId], request) &&
        settings.isSuggestionGenerationEnabled &&
        settings.suggestionPrompt == prompt &&
        _chatService.getConversation(conversationId) != null &&
        _chatService.getContextStartIndex(conversationId) == truncateIndex;

    Future<({String messageId, String content})?> loadSource() =>
        ChatSuggestionService.loadSource(
          _chatService,
          conversationId,
          truncateIndex: truncateIndex,
        );

    try {
      final source = await loadSource();
      if (!isCurrent() || source == null) return;
      await _chatService.clearConversationSuggestions(conversationId);
      if (!isCurrent()) return;
      final suggestions = await _suggestionService.generate(
        conversationId: conversationId,
        settings: settings,
        providerKey: provKey,
        modelId: mdlId,
        content: source.content,
        locale: locale,
        reasoning: reasoning,
      );
      // An empty array is a valid decision to offer no suggestions.
      if (suggestions.isEmpty || !isCurrent()) return;

      final latest = await loadSource();
      if (!isCurrent() || latest != source) return;

      await _chatService.updateConversationSuggestions(
        conversationId,
        suggestions,
      );
      if (currentConversation?.id == conversationId) {
        _chatController.updateCurrentConversation(
          _chatService.getConversation(conversationId),
        );
        notifyListeners();
      }
    } catch (e) {
      if (!isCurrent()) return;
      FlutterLogger.log(
        '[SuggestionGen] Generation failed: $e',
        tag: 'HomeViewModel',
      );
      onBackgroundTaskError?.call(BackgroundTaskKind.suggestions, e);
    } finally {
      if (identical(_suggestionRequests[conversationId], request)) {
        _suggestionRequests.remove(conversationId);
      }
    }
  }

  // ============================================================================
  // Model Capability Checks
  // ============================================================================

  bool isReasoningModel(String providerKey, String modelId) {
    return _generationController.isReasoningModel(providerKey, modelId);
  }

  bool isToolModel(String providerKey, String modelId) {
    return _generationController.isToolModel(providerKey, modelId);
  }

  bool isReasoningEnabled(ReasoningRequest r) {
    return _generationController.isReasoningEnabled(r);
  }

  // ============================================================================
  // Cleanup
  // ============================================================================

  /// Flush current conversation progress (for switching/creating).
  Future<void> flushCurrentConversationProgress() async {
    await _chatActions.flushConversationProgress(currentConversation);
  }

  /// Clean up message state (reasoning, tools, etc.) for removed messages.
  void cleanupMessageState(List<String> messageIds) {
    for (final id in messageIds) {
      _streamController.clearMessageState(id);
    }
  }
}

Future<CompressionSelection> _selectPreviewHistory(
  ConversationContextHistory history,
  CompressContextOptions options,
) => Isolate.run(
  () => selectCompressionHistory(history.messages, history.operations, options),
);

Future<CompressionRequestPreview> _previewCompressionMaterials(
  CompressionPlanner planner,
  List<ChatMessage> messages,
  CompressContextOptions options,
  String Function(int) quoteMarker,
) => Isolate.run(() {
  planner.materials.addAll(
    buildCompressRequestContents(messages, options, quoteMarker: quoteMarker),
  );
  return planner.preview();
});
