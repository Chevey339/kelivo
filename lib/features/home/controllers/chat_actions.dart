import 'package:dio/dio.dart' show CancelToken;
import 'package:uuid/uuid.dart';
import '../../../core/services/subagent/subagent_runtime.dart';
import '../../../core/services/subagent/delegation.dart';
import '../../../core/services/api/request_tool_declarations.dart';
import '../../../core/services/app_control/app_control_service.dart';
import '../../../core/services/app_control/command.dart';
import '../../../utils/mcp_structured_image.dart' show ClientToolResult;
import 'dart:convert';
import 'package:flutter/foundation.dart' show TargetPlatform, listEquals;
import '../../../core/services/chat/context_compression_service.dart';
import '../../../core/models/usage_event.dart';
import '../services/composer_document_route.dart';
import '../../../core/services/chat/document_text_extractor.dart';
import '../../../core/models/carried_original.dart';
import '../../../core/services/tools/view_image_tool.dart';
import '../../../core/models/image_context.dart';
import '../../chat/utils/image_context_budget_error.dart';
import '../../chat/utils/image_generation_error.dart';
import 'dart:math' as math;
import '../../../core/models/native_compaction.dart';
import '../../../core/services/api/native_compaction_context.dart';
import '../../../core/services/chat/chat_context_reader.dart';
import '../../../core/models/model_spec.dart';
import '../../../core/models/compression_config.dart';
import '../../../core/services/api/request_history_context.dart';
import '../../../core/services/api/request_image_context.dart';
import '../../../core/services/api/response_incomplete_exception.dart';
import '../../../core/services/api/request_token_estimate.dart';
import '../../../core/services/api/chat_api_helpers.dart' show customBody;
import '../../../core/services/quota/exhaustion.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../core/models/context_operation.dart';
import '../../../core/services/auth/provider_oauth_service.dart';
import 'dart:async';
import 'dart:collection';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import '../../../core/database/generation_run.dart';
import '../../../core/models/assistant.dart';
import '../../../core/models/chat_input_data.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/message_part.dart';
import '../../../utils/app_directories.dart';
import '../../../utils/utf16_safe_cut.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../../core/models/conversation.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/models/reasoning_request.dart';
import '../../../core/services/api/chat_api_service.dart';
import '../../../core/services/api_key_manager.dart';
import '../../../core/services/network/provider_http_exception.dart';
import '../../../core/services/api/providers/openai/responses_history.dart';
import '../../../core/services/api/providers/claude/claude_history.dart';
import '../../../core/services/api/reasoning/reasoning_selection.dart';
import '../../../core/services/api/retry_policy.dart';
import '../../../core/services/api/stream/stream_image_files.dart';
import '../../../core/services/api/stream/stream_chunk.dart';
import '../../../core/services/api/stream/stream_chunk_handler.dart';
import '../../../core/services/api/tool_call_cancellation.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/app_exit_flush.dart';
import '../../../core/services/mobile_background.dart';
import '../../../core/services/workspace/tool_run_registry.dart';
import '../../../core/services/logging/flutter_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../../../utils/assistant_regex.dart';
import '../../../core/models/assistant_regex.dart';
import '../services/ask_user_interaction_service.dart';
import '../../chat/utils/thinking_tag_parser.dart';
import '../services/context_usage_service.dart';
import '../services/context_assembly.dart';
import '../services/message_generation_service.dart';
import '../services/tool_approval_service.dart';
import '../services/tool_handler_service.dart';
import 'active_streaming_message_store.dart';
import 'chat_controller.dart';
import 'generation_controller.dart';
import 'home_view_model.dart';
import 'latest_wins_checkpoint_writer.dart';
import 'streaming_tool_events.dart';
import 'stream_controller.dart' as stream_ctrl;

part 'chat_actions_subagents.dart';

final class _BarrierStreamSubscription<T> implements StreamSubscription<T> {
  _BarrierStreamSubscription(this._delegate, this._cancelWithBarrier);

  final StreamSubscription<T> _delegate;
  final Future<void> Function() _cancelWithBarrier;

  @override
  Future<void> cancel() => _cancelWithBarrier();

  @override
  void onData(void Function(T data)? handleData) =>
      _delegate.onData(handleData);

  @override
  void onError(Function? handleError) => _delegate.onError(handleError);

  @override
  void onDone(void Function()? handleDone) => _delegate.onDone(handleDone);

  @override
  void pause([Future<void>? resumeSignal]) => _delegate.pause(resumeSignal);

  @override
  void resume() => _delegate.resume();

  @override
  bool get isPaused => _delegate.isPaused;

  @override
  Future<E> asFuture<E>([E? futureValue]) => _delegate.asFuture(futureValue);
}

class _StreamingCheckpoint {
  const _StreamingCheckpoint({
    required this.message,
    required this.toolEvents,
    this.generationRunId,
    this.checkpointSeq,
  });

  final ChatMessage message;
  final List<Map<String, dynamic>> toolEvents;
  final String? generationRunId;
  final int? checkpointSeq;
}

class _GenerationCheckpointCursor {
  _GenerationCheckpointCursor({
    required this.runId,
    required this.state,
    required this.stateRevision,
    required this.nextSeq,
  });

  final String runId;
  GenerationRunState state;
  int stateRevision;
  int nextSeq;
  Future<void>? pendingTransition;

  Future<void> advance(ChatService service, GenerationRunState next) async {
    final settled = Completer<void>();
    pendingTransition = settled.future;
    try {
      final run = await service.transitionGenerationRun(
        id: runId,
        expectedState: state,
        expectedStateRevision: stateRevision,
        nextState: next,
      );
      state = run.state;
      stateRevision = run.stateRevision;
      if (next == GenerationRunState.requesting) {
        nextSeq = run.checkpointSeq + 1;
      }
    } finally {
      pendingTransition = null;
      settled.complete();
    }
  }
}

/// Result of a send/regenerate action.
class ChatActionResult {
  final bool success;
  final String? errorMessage;
  final ChatMessage? assistantMessage;
  final String? generationRunId;

  ChatActionResult({
    required this.success,
    this.errorMessage,
    this.assistantMessage,
    this.generationRunId,
  });

  factory ChatActionResult.success(
    ChatMessage assistantMessage, {
    String? generationRunId,
  }) => ChatActionResult(
    success: true,
    assistantMessage: assistantMessage,
    generationRunId: generationRunId,
  );

  factory ChatActionResult.error(String message) =>
      ChatActionResult(success: false, errorMessage: message);

  factory ChatActionResult.noModel() =>
      ChatActionResult(success: false, errorMessage: 'no_model');

  factory ChatActionResult.inFlight() =>
      ChatActionResult(success: false, errorMessage: 'in_flight');
}

/// The user's answers to the restored approvals of one interrupted reply.
typedef ToolApprovalAnswers = List<(ToolApprovalRequest, ToolApprovalResult)>;

/// Actions class for chat operations (send, regenerate, cancel, streaming).
///
/// This class contains ONLY business logic, NO UI operations.
/// It operates on messages, calls services/streams, and returns results.
/// UI layer is responsible for handling snackbars, scrolling, animations, etc.
///
/// Key responsibilities:
/// - Send new messages
/// - Regenerate existing messages
/// - Cancel streaming
/// - Handle stream chunks (reasoning, tools, content)
/// - Manage streaming state
class ChatActions {
  static bool shouldPhysicallyRemoveRegenerationTail({
    required bool deleteTrailingEnabled,
    required bool isTemporaryConversation,
  }) => deleteTrailingEnabled && isTemporaryConversation;

  /// Whether regenerate should append a new assistant reply instead of adding
  /// a version to an existing reply group.
  ///
  /// [targetGroupId] is null when the assistant is treated as a new reply, or
  /// when the anchor is a user message with no following assistant group
  /// (e.g. every generated version was deleted).
  @visibleForTesting
  static bool shouldBeginNewAssistantReply({
    required String role,
    required String? targetGroupId,
    required bool assistantAsNewReply,
  }) {
    if (assistantAsNewReply && role == 'assistant') return true;
    return targetGroupId == null && role == 'user';
  }

  ChatActions({
    required this.chatService,
    required this.chatController,
    required this.streamController,
    required this.generationController,
    required this.messageGenerationService,
    required this.contextProvider,
    required this.viewModel,
    this.contextUsage,
    MobileBackgroundCoordinator? backgroundCoordinator,
  }) : _background =
           backgroundCoordinator ?? MobileBackgroundCoordinator.instance,
       _approvals = contextProvider.read<ToolApprovalService?>(),
       _questions = contextProvider.read<AskUserInteractionService?>() {
    _current = this;
    _approvals?.addListener(_syncPendingApprovals);
    chatService.beforeRemovingSubtask = (id, {messages, group}) => id == null
        ? _stopGenerations()
        : subagents.removing(id, messages: messages, group: group);
  }

  static ChatActions? get current => _current;
  bool _detached = false;
  final ToolApprovalService? _approvals;
  final AskUserInteractionService? _questions;
  final _restoredApprovals = <String>{};
  final _interruptedCallTokens = <String, CancelToken>{};
  final _subtaskWaiters = <String, Completer<void>>{};
  late final SubagentRuntime subagents = SubagentRuntime(
    chat: chatService,
    capacityChanges: () => contextProvider.read<SettingsProvider?>(),
    concurrency: () =>
        contextProvider.read<SettingsProvider>().subagentConcurrency,
    maxRequests: () =>
        contextProvider.read<SettingsProvider>().subagentMaxRequests,
    assistants: () => contextProvider.read<AssistantProvider>().assistants,
    modelChoices: () =>
        Delegation.modelChoices(contextProvider.read<SettingsProvider>()),
    modelFor: (a) {
      final route = messageGenerationService.getModelConfig(
        contextProvider.read<SettingsProvider>(),
        a,
      );
      return route.providerKey == null || route.modelId == null
          ? null
          : (providerKey: route.providerKey!, modelId: route.modelId!);
    },
    cancel: (id) => cancelStreamingById(id),
    send: _sendSubtask,
    canReportBack: _canResumeAndReport,
    deliver: _deliverSubagentReport,
    onBackgroundStarted: (message, batch, cancel) => _background.continueBatch(
      _generationCheckpointCursors[message]?.runId ?? message,
      batch,
      cancel,
    ),
    onBackgroundCompleted: (parent) async {
      if (!contextProvider.mounted) return;
      final settings = contextProvider
          .read<SettingsProvider>()
          .mobileBackground;
      if (!settings.notificationsEnabled) return;
      await _background.notifyDesktopSubagentReport(
        conversationId: parent.id,
        title: parent.title,
        settings: settings,
        l10n: AppLocalizations.of(contextProvider)!,
      );
    },
  );

  final MobileBackgroundCoordinator _background;

  /// Latest live instance. Deletion entry points that sit outside the home
  /// controller graph (e.g. the drawer's conversation delete) reach the
  /// active generation state through it to uphold the "deleting implies
  /// stopping generation" invariant.
  static ChatActions? _current;

  /// Flush the latest in-memory generation snapshot before the app exits.
  static Future<void> flushActiveGenerationProgress() async {
    final actions = _current;
    if (actions == null) return;
    await actions.flushConversationProgress(
      actions.chatController.currentConversation,
    );
  }

  /// Stop every conversation, including background generations and sends that
  /// are still preparing. Cancellation persists their final checkpoints.
  static Future<void> prepareForExit() async => _current?._stopGenerations();

  /// Disconnect the UI immediately. Its generation controllers stay alive
  /// until their final checkpoints and any subtask waiters have settled.
  Future<void>? detach() {
    _detached = true;
    _approvals?.removeListener(_syncPendingApprovals);
    if (identical(_current, this)) {
      _current = null;
      chatService.beforeRemovingSubtask = null;
    }
    onMessagesChanged = null;
    onSendPairAppended = null;
    onLoadingChanged = null;
    onContentUpdated = null;
    onStreamError = null;
    onContextOverflow = null;
    onMaybeGenerateTitle = null;
    onMaybeGenerateSummary = null;
    onMaybeGenerateSuggestions = null;
    onScheduleImageSanitize = null;
    onStreamFinished = null;
    onAssistantMessageFinished = null;
    onFileProcessingStarted = null;
    onFileProcessingFinished = null;
    if (subagents.hasWork ||
        _generationPreparations.isNotEmpty ||
        _activeAssistantMessages.isNotEmpty ||
        _conversationStreams.isNotEmpty ||
        _cancelStreamingFutures.isNotEmpty ||
        _terminalOperations.isNotEmpty) {
      return _stopGenerations();
    }
    return _stoppingAll;
  }

  Future<void>? _stoppingAll;
  bool get _generationBlocked =>
      _detached ||
      AppExitFlush.isExiting ||
      _stoppingAll != null ||
      chatService.isReplacingData;

  Future<void> _stopGenerations() => _stoppingAll ??= _stopOwnedGenerations()
      .whenComplete(() => _stoppingAll = null);

  Future<void> _stopOwnedGenerations() async {
    Future<void> cancelActive() async {
      await Future.wait<void>([
        for (final id in {
          ..._conversationStreams.keys,
          ..._activeAssistantMessages.conversationIds,
          ..._cancelStreamingFutures.keys,
        })
          cancelStreamingById(id),
      ]);
    }

    try {
      await Future.wait([subagents.shutdown(), cancelActive()]);
    } finally {
      while (_generationPreparations.isNotEmpty) {
        await Future.wait([
          for (final preparation in _generationPreparations) preparation.future,
        ]);
      }
      // A preparation may have created its assistant message while cancellation
      // was running. No new preparations are admitted once shutdown starts.
      try {
        await cancelActive();
      } finally {
        await Future.wait(_terminalOperations.values.toList());
      }
    }
  }

  /// Whether any conversation is generating right now.
  ///
  /// Read by background maintenance that would rather wait than compete with
  /// a reply for disk and CPU.
  static bool get hasAnyActiveGeneration {
    final actions = _current;
    if (actions == null) return false;
    return actions._conversationStreams.isNotEmpty ||
        actions._activeAssistantMessages.isNotEmpty;
  }

  /// Stop any in-flight generation for [conversationId] before its rows are
  /// deleted, so streaming checkpoints cannot write to removed messages.
  static Future<void> cancelActiveGenerationFor(
    String conversationId, {
    String? expectedMessageId,
  }) async {
    final actions = _current;
    final children = actions?.subagents.stopParent(
      conversationId,
      messages: expectedMessageId == null ? null : {expectedMessageId},
    );
    if (actions == null || !actions._hasActiveGeneration(conversationId)) {
      await children;
      return;
    }
    if (expectedMessageId != null &&
        actions.activeStreamingMessageId(conversationId) != expectedMessageId) {
      await children;
      return;
    }
    await Future.wait([
      actions.cancelStreamingById(conversationId),
      if (children != null) children,
    ]);
  }

  /// Publish a user undo through the same checkpoint owner as the tool call.
  /// Editing only the database while a reply streams would lose the edit at
  /// the next checkpoint.
  static Future<void> recordAppControlUndo(
    ChatService chat,
    String messageId,
    ToolCallResult updated,
  ) async {
    final actions = _current;
    final state = actions?._streamingStates[messageId];
    if (actions != null &&
        identical(actions.chatService, chat) &&
        state != null &&
        !state.stopRequested &&
        !state.terminalPersisted &&
        !actions._terminalOperations.containsKey(messageId)) {
      state.appControlDeclarations?.amendToolResult(
        updated.id,
        updated.output.toString(),
      );
      await actions._handleStreamChunk(updated, state);
      return;
    }
    if (actions?._terminalOperations[messageId] case final terminal?) {
      await terminal;
    }
    if (actions != null && identical(actions.chatService, chat)) {
      actions.streamController.clearMessageState(messageId);
    }
    final saved = await chat.updateFinishedMessageParts(messageId, (parts) {
      final next = List<MessagePart>.of(parts);
      for (var i = 0; i < next.length; i++) {
        final part = next[i];
        if (part is! ToolCallPart) continue;
        final changed = _withAppControlUndo(part, updated);
        if (!identical(changed, part)) {
          next[i] = changed;
          return next;
        }
      }
      throw StateError('undo_step_missing');
    });
    if (!saved) throw StateError('undo_history_changed');
  }

  static ToolCallPart _withAppControlUndo(
    ToolCallPart part,
    ToolCallResult updated,
  ) {
    if (!part.payloadJson.contains('kelivo')) return part;
    final value = jsonDecode(part.payloadJson);
    if (value is! Map ||
        value['id'] != updated.id ||
        value['name'] != 'kelivo') {
      return part;
    }
    return ToolCallPart(
      jsonEncode({
        ...value,
        'content': updated.output,
        'metadata': updated.metadata,
      }),
    );
  }

  /// A mutation can commit while its stream is paused, or after Stop has
  /// started saving its final snapshot. Keep the receipt with the owning
  /// message in either case. The tool never waits on its own cancellation.
  void _retainAppControlWrite(
    stream_ctrl.StreamingState state,
    String id,
    Map<String, dynamic> args,
    ClientToolResult result,
  ) {
    final event = {
      'id': id,
      'name': AppControlService.toolName,
      'arguments': AppCommand.publicArguments(args),
      'content': result.content,
      'metadata': result.metadata,
      'server': false,
    };
    final terminal =
        _cancelStreamingFutures[state.conversationId] ??
        _terminalOperations[state.messageId];
    if (identical(_streamingStates[state.messageId], state) &&
        !state.terminalPersisted) {
      if (state.appControlDeclarations?.amendedToolResults.containsKey(id) ==
          true) {
        return;
      }
      state.handleChunk(
        ToolCallResult(
          id: id,
          output: result.content,
          metadata: result.metadata,
        ),
      );
      _eventsFor(state.messageId).complete(event);
      if (terminal == null && !state.finishHandled && !state.stopRequested) {
        return;
      }
    }
    // Snapshot assembly may already have captured the old parts. Apply the
    // receipt once its writer finishes, independently of every other chat.
    unawaited(
      _saveLateAppControlWrite(chatService, state.messageId, event, terminal),
    );
  }

  static Future<void> _saveLateAppControlWrite(
    ChatService chat,
    String messageId,
    Map<String, dynamic> event,
    Future<void>? terminal,
  ) async {
    try {
      await terminal;
    } catch (_) {
      /* A previous checkpoint may still exist. */
    }
    try {
      await chat.updateFinishedMessageParts(messageId, (parts) {
        final next = List<MessagePart>.of(parts);
        for (var i = 0; i < next.length; i++) {
          final part = next[i];
          if (part is! ToolCallPart) continue;
          final old = jsonDecode(part.payloadJson);
          if (old is! Map ||
              old['name'] != AppControlService.toolName ||
              old['id'] != event['id']) {
            continue;
          }
          if (old['metadata']?['appControl']?['status'] == 'undone' ||
              old['content'] == event['content'] &&
                  old['metadata']?['appControl']?['status'] == 'done') {
            return parts;
          }
          next[i] = ToolCallPart(
            jsonEncode({
              ...old,
              ...event,
              'metadata': {
                ...?old['metadata'] as Map?,
                ...?event['metadata'] as Map?,
              },
            }),
          );
          return next;
        }
        return [...parts, ToolCallPart(jsonEncode(event))];
      });
    } catch (error) {
      debugPrint(
        'Unable to persist a completed app control step: ${error.runtimeType}',
      );
    }
  }

  /// Stop in-flight generations for every conversation owned by
  /// [assistantId]. Used by assistant deletion, which batch-deletes the
  /// assistant's conversations and must uphold the "deleting implies
  /// stopping generation" invariant for each of them.
  static Future<void> cancelActiveGenerationsForAssistant(
    String assistantId,
  ) async {
    final actions = _current;
    if (actions == null) return;
    final conversationIds = actions.chatService
        .getAllCompleteConversations()
        .where((c) => c.assistantId == assistantId)
        .map((c) => c.id)
        .toList();
    for (final id in conversationIds) {
      if (actions._hasActiveGeneration(id)) {
        await actions.cancelStreamingById(id);
      }
    }
  }

  final HomeViewModel viewModel;
  final ChatService chatService;
  final ChatController chatController;
  final stream_ctrl.StreamController streamController;
  final GenerationController generationController;
  final MessageGenerationService messageGenerationService;
  final BuildContext contextProvider;
  final ContextUsageService? contextUsage;
  final _historyContexts = <String, RequestHistoryContext>{};
  final _nativeUsage = <String, NativeCompactionUsage>{};
  final _contextReaders = <String, ChatContextReader>{};

  // ============================================================================
  // Callbacks for UI updates (set by HomeViewModel)
  // ============================================================================

  /// Called when messages list is updated.
  VoidCallback? onMessagesChanged;

  /// Called once after a successful send pair is visible in the tail window.
  VoidCallback? onSendPairAppended;

  /// Called when conversation loading state changes.
  void Function(String conversationId, bool loading)? onLoadingChanged;

  /// Called when stream content is updated (for throttled updates).
  void Function(String messageId, String content, int totalTokens)?
  onContentUpdated;

  /// Called when an error occurs during streaming.
  void Function(String error)? onStreamError;
  void Function(
    ChatMessage message,
    String error,
    List<MessagePart> originalParts,
  )?
  onContextOverflow;

  /// Called on the first send or on reply completion, according to title timing.
  void Function(String conversationId, {String? firstUserText})?
  onMaybeGenerateTitle;

  /// Called when summary may need to be generated (every N messages).
  void Function(String conversationId)? onMaybeGenerateSummary;

  /// Called when chat suggestions may need to be generated.
  void Function(String conversationId)? onMaybeGenerateSuggestions;

  /// Called to schedule inline image sanitization.
  void Function(String messageId, String content, {bool immediate})?
  onScheduleImageSanitize;

  /// Called when streaming finishes for [conversationId].
  void Function(String conversationId)? onStreamFinished;

  /// Called after persistence. Await downstream work's background handoff,
  /// not its full duration, before releasing this generation's resources.
  FutureOr<void> Function(ChatMessage message)? onAssistantMessageFinished;

  /// Called when file processing starts for the assistant message [messageId].
  void Function(String messageId)? onFileProcessingStarted;

  /// Called when file processing finishes. A null [messageId] clears whichever
  /// message currently owns the indicator (error/cancel cleanup paths).
  void Function(String? messageId)? onFileProcessingFinished;

  // ============================================================================
  // Private Helpers
  // ============================================================================

  String _backgroundTaskId(stream_ctrl.GenerationContext ctx) =>
      ctx.generationRunId ?? ctx.assistantMessage.id;

  // Submit while the user is still in the app. Waiting for history reads,
  // file processing or prompt assembly can miss the foreground-only window.
  void _continueDuringPreparation(
    ChatMessage message,
    String? runId,
    SettingsProvider settings, {
    bool scheduled = false,
    String? reportBatch,
  }) {
    if (_background.platform != TargetPlatform.iOS ||
        !settings.mobileBackground.continuedProcessingEnabled ||
        scheduled ||
        !_activeAssistantMessages.isActive(message)) {
      return;
    }
    unawaited(
      _background.configure(
        settings.mobileBackground,
        AppLocalizations.of(contextProvider)!,
      ),
    );
    unawaited(
      _registerBackgroundGeneration(message, runId, reportBatch: reportBatch),
    );
  }

  Future<void> _startBackgroundGeneration(
    stream_ctrl.GenerationContext ctx,
  ) async {
    if (!_background.supported ||
        _background.isActive(_backgroundTaskId(ctx))) {
      return;
    }
    await _background.configureFromSettings(
      ctx.settings,
      AppLocalizations.of(contextProvider)!,
    );
    return _registerBackgroundGeneration(
      ctx.assistantMessage,
      ctx.generationRunId,
      scheduled: ctx.scheduled,
      scheduledNotify: ctx.scheduledNotify,
      scheduledPreview: ctx.scheduledPreview,
    );
  }

  Future<void> _registerBackgroundGeneration(
    ChatMessage message,
    String? runId, {
    String? reportBatch,
    bool scheduled = false,
    bool scheduledNotify = true,
    bool scheduledPreview = true,
  }) {
    final conversationId = message.conversationId;
    final conversation = chatService.getConversation(conversationId);
    final parentId = conversation?.subagent?['parent'] as String?;
    var continuedFrom = reportBatch;
    if (parentId != null && _background.continuedProcessingEnabled) {
      final job = subagents.job(conversationId);
      if (job != null) {
        final source = job.assignment['message'] as String?;
        continuedFrom =
            job.backgroundBatchId ??
            _generationCheckpointCursors[source]?.runId ??
            source;
      }
    }
    return _background.start(
      id: runId ?? message.id,
      scheduled: scheduled,
      keepAliveOnly: parentId != null,
      continuedFrom: continuedFrom,
      scheduledNotify: scheduledNotify,
      scheduledPreview: scheduledPreview,
      conversationId: parentId ?? conversationId,
      title: conversation?.title ?? 'Kelivo',
      cancel: () async {
        if (!_activeAssistantMessages.isActive(message)) return;
        if (runId != null &&
            _generationCheckpointCursors[message.id]?.runId != runId) {
          return;
        }
        await cancelStreamingById(conversationId);
      },
    );
  }

  void _scheduleBackgroundGenerationUpdate(stream_ctrl.StreamingState state) {
    if (!_background.supported) return;
    final activeTool = streamController.lastLoadingTool(state.messageId);
    _background.update(
      _backgroundTaskId(state.ctx),
      phase: state.retryStatus != null
          ? BackgroundTaskPhase.retrying
          : activeTool != null
          ? BackgroundTaskPhase.tool
          : !state.hasContent && state.reasoningStartAt != null
          ? BackgroundTaskPhase.thinking
          : BackgroundTaskPhase.generating,
      tokens: state.totalTokens,
      toolName: activeTool?.toolName ?? '',
    );
  }

  final Map<String, Future<void>> _terminalOperations = {};
  final Map<String, LatestWinsCheckpointWriter<_StreamingCheckpoint>>
  _checkpointWriters =
      <String, LatestWinsCheckpointWriter<_StreamingCheckpoint>>{};
  final _streamingToolEvents = <String, StreamingToolEvents>{};
  final Map<String, _GenerationCheckpointCursor> _generationCheckpointCursors =
      <String, _GenerationCheckpointCursor>{};
  final ActiveStreamingMessageStore _activeAssistantMessages =
      ActiveStreamingMessageStore();
  final Map<String, stream_ctrl.StreamingState> _streamingStates =
      <String, stream_ctrl.StreamingState>{};
  final Map<String, Future<void>> _cancelStreamingFutures =
      <String, Future<void>>{};

  /// Per-conversation send/regenerate claim, taken synchronously before the
  /// first await so a re-entrant call loses before persisting anything. The
  /// claim is handed off to the loading guard once loading is set; the token
  /// prevents a stale finally from clearing a newer claim.
  final Map<String, int> _sendInFlightClaims = <String, int>{};
  var _sendInFlightClaimSerial = 0;
  final _generationPreparations = <Completer<void>>{};

  Future<T> _trackGenerationPreparation<T>(
    Future<T> Function() operation,
  ) async {
    final preparation = Completer<void>();
    _generationPreparations.add(preparation);
    try {
      return await operation();
    } finally {
      _generationPreparations.remove(preparation);
      preparation.complete();
    }
  }

  /// Whether send/regenerate or cancellation teardown owns [conversationId].
  bool isSendInFlight(String conversationId) =>
      _generationBlocked ||
      _sendInFlightClaims.containsKey(conversationId) ||
      isStopping(conversationId);

  bool isStopping(String conversationId) =>
      _cancelStreamingFutures.containsKey(conversationId);

  List<ChatMessage> get _messages => chatController.messages;
  Map<String, int> get _versionSelections => chatController.versionSelections;
  Set<String> get _loadingConversationIds =>
      chatController.loadingConversationIds;
  Map<String, StreamSubscription<dynamic>> get _conversationStreams =>
      chatController.conversationStreams;

  bool _hasActiveGeneration(String conversationId) =>
      _conversationStreams.containsKey(conversationId) ||
      _activeAssistantMessages[conversationId] != null ||
      isStopping(conversationId);

  /// Id of the assistant message an in-flight generation checkpoints into,
  /// or null when [conversationId] has no active generation.
  String? activeStreamingMessageId(String conversationId) =>
      _activeAssistantMessages[conversationId]?.id;

  /// Includes preparing, finishing and cancelling runs until their final
  /// checkpoint is handled, even after the streaming UI has stopped.
  Set<String> get activeStreamingMessageIds =>
      _activeAssistantMessages.messageIds;

  @visibleForTesting
  void debugTrackActiveMessage(
    ChatMessage message, {
    stream_ctrl.StreamingState? state,
  }) {
    _activeAssistantMessages.put(message);
    if (state != null) _streamingStates[message.id] = state;
  }

  /// Rebuild retry countdown UI from surviving [StreamingState] after the
  /// streaming notifier was explicitly cleared.
  void restoreRetryUi(String conversationId) {
    for (final state in _streamingStates.values) {
      if (state.conversationId != conversationId) continue;
      streamController.restoreRetryStatus(state.messageId, state.retryStatus);
    }
  }

  void _setRetryStatus(
    stream_ctrl.StreamingState state,
    RetryPending? pending,
  ) {
    if (pending == null) {
      state.retryStatus = null;
      streamController.streamingContentNotifier.updateRetryStatus(
        state.messageId,
        null,
      );
      _scheduleBackgroundGenerationUpdate(state);
      return;
    }
    final status = stream_ctrl.RetryStatus(
      attempt: pending.attempt,
      maxRetries: pending.maxRetries,
      retryAt: pending.deadlineAt(),
    );
    state.retryStatus = status;
    _scheduleBackgroundGenerationUpdate(state);
    streamController.streamingContentNotifier.updateRetryStatus(
      state.messageId,
      status,
    );
  }

  static const Duration _streamCancelTimeout = Duration(seconds: 3);

  /// A barrier cancel only completes once the generator leaves its current
  /// suspension point, which a dead connection can stall indefinitely even
  /// after `cancelRequest`; bound the wait and continue local cleanup.
  Future<void> _cancelSubscriptionWithTimeout(
    StreamSubscription<dynamic> subscription,
  ) async {
    try {
      await subscription.cancel().timeout(_streamCancelTimeout);
    } on TimeoutException {
      // Cancellation keeps running in the background.
    } catch (_) {
      // The HTTP request is already aborted; local terminal cleanup must still run.
    }
  }

  void _setConversationLoading(String conversationId, bool loading) {
    if (!loading &&
        !isStopping(conversationId) &&
        activeStreamingMessageId(conversationId) == null) {
      _subtaskWaiters.remove(conversationId)?.complete();
    }
    chatController.setConversationLoading(conversationId, loading);
    onLoadingChanged?.call(conversationId, loading);
  }

  List<Map<String, dynamic>> _copyToolEvents(String messageId) =>
      _streamingToolEvents[messageId]?.snapshot ?? const [];

  StreamingToolEvents _eventsFor(String messageId) =>
      _streamingToolEvents.putIfAbsent(messageId, StreamingToolEvents.new);

  /// Checkpoints which calls wait for the user, in case the app is killed.
  void _syncPendingApprovals() {
    for (final state in _streamingStates.values) {
      final changed = _streamingToolEvents[state.messageId]
          ?.syncPendingApprovals(
            (id, name) => _approvals?.pendingForRunningCall(
              toolCallId: id,
              toolName: name,
              conversationId: state.conversationId,
              loading: true,
              messageStreaming: true,
            ),
          );
      if (changed == true) _scheduleStreamingCheckpoint(state);
    }
  }

  ChatMessage _messageWithCurrentReasoning(ChatMessage message) {
    final messageId = message.id;
    final reasoning = streamController.reasoning[messageId];
    final reasoningSegmentsJson =
        streamController.reasoningSegmentsForCheckpoint(messageId) ??
        message.reasoningSegmentsJson;
    return message.copyWith(
      reasoningText: reasoning?.text,
      reasoningStartAt: reasoning?.startAt,
      reasoningFinishedAt: reasoning?.finishedAt,
      reasoningSegmentsJson: reasoningSegmentsJson,
    );
  }

  ChatMessage _streamingMessageSnapshot(stream_ctrl.StreamingState state) {
    final messageId = state.messageId;
    final index = chatController.currentConversation?.id == state.conversationId
        ? _messages.indexWhere((message) => message.id == messageId)
        : -1;
    final base = _messageWithCurrentReasoning(
      index < 0 ? state.ctx.assistantMessage : _messages[index],
    );
    final totalUsage = state.totalUsage;
    final finishUsage = state.usage;
    return base.copyWith(
      parts: _assistantPartsForState(state),
      totalTokens: state.totalTokens,
      promptTokens: totalUsage?.promptTokens,
      completionTokens: totalUsage?.completionTokens,
      cachedTokens: totalUsage?.cachedTokens,
      reasoningTokens: totalUsage?.reasoningTokens,
      cacheWriteTokens: totalUsage?.cacheWriteTokens,
      finishUsage: finishUsage,
      requestUsages: state.requestUsages,
      clearFinishUsage: state.requestDispatched && finishUsage == null,
      requestCount: state.requestCount,
      durationMs: state.durationMs,
      firstResponseMs: state.firstResponseMs,
      firstTokenMs: state.firstTokenMs,
    );
  }

  void _scheduleStreamingCheckpoint(stream_ctrl.StreamingState state) {
    final writer = _checkpointWriters[state.messageId];
    if (writer == null || state.finishHandled || state.stopRequested) return;
    writer.add(() {
      final message = _streamingMessageSnapshot(state);
      _activeAssistantMessages.put(message);
      return _createStreamingCheckpoint(message);
    });
  }

  _StreamingCheckpoint _createStreamingCheckpoint(ChatMessage message) {
    final cursor = _generationCheckpointCursors[message.id];
    // While the run is still `preparing` the checkpoint CAS (which only
    // matches requesting/streaming/waiting_tool) would raise a conflict and,
    // through the writer, kill the just-started generation. Persist a plain
    // message snapshot without a run id/seq until the run reaches
    // `requesting`, mirroring _finalizeStreamingCheckpoint's preparing case.
    if (cursor == null || cursor.state == GenerationRunState.preparing) {
      return _StreamingCheckpoint(
        message: message,
        toolEvents: _copyToolEvents(message.id),
        generationRunId: null,
        checkpointSeq: null,
      );
    }
    final checkpointSeq = cursor.nextSeq;
    cursor.nextSeq += 1;
    return _StreamingCheckpoint(
      message: message,
      toolEvents: _copyToolEvents(message.id),
      generationRunId: cursor.runId,
      checkpointSeq: checkpointSeq,
    );
  }

  void _registerGenerationRun(String messageId, String? runId) {
    if (runId == null) return;
    _generationCheckpointCursors[messageId] = _GenerationCheckpointCursor(
      runId: runId,
      state: GenerationRunState.preparing,
      stateRevision: 0,
      nextSeq: 1,
    );
  }

  // Finish, stream close, failure and stop can arrive for the same message.
  // The first terminal handler owns persistence and publication together.
  Future<void> _runTerminalOperation(
    String messageId,
    Future<void> Function() run,
  ) {
    final existing = _terminalOperations[messageId];
    if (existing != null) return existing;
    final operation = Future<void>.microtask(run).whenComplete(() {
      _terminalOperations.remove(messageId);
    });
    _terminalOperations[messageId] = operation;
    return operation;
  }

  Future<void> _finalizeStreamingCheckpoint(
    ChatMessage message, {
    required GenerationRunState terminalState,
    String? errorCode,
  }) async {
    final writer = _checkpointWriters.remove(message.id);
    final cursor = _generationCheckpointCursors[message.id];
    final toolEvents = _copyToolEvents(message.id);
    Future<void> writeFinal() async {
      // A transition can be committed before its revision reaches this isolate.
      if (cursor?.pendingTransition case final transition?) await transition;
      final checkpointSeq =
          cursor == null || cursor.state == GenerationRunState.preparing
          ? null
          : cursor.nextSeq++;
      await chatService.finalizeGenerationRunSilent(
        message: message,
        toolEvents: toolEvents,
        generationRunId: cursor?.runId,
        expectedState: cursor?.state,
        expectedStateRevision: cursor?.stateRevision,
        terminalState: terminalState,
        checkpointSeq: checkpointSeq,
        errorCode: errorCode,
      );
    }

    if (writer == null) {
      await writeFinal();
    } else {
      await writer.finalize(writeFinal);
    }
  }

  void _clearGenerationRuntimeState(ChatMessage message) {
    _historyContexts.remove(message.id)?.dispose();
    _contextReaders.remove(message.id);
    _generationCheckpointCursors.remove(message.id);
    _streamingToolEvents.remove(message.id);
    _streamingStates.remove(message.id)?.stopWatchingProfileAccess?.call();
    _activeAssistantMessages.removeIfMatches(message);
    if (!_messages.any((item) => item.id == message.id)) {
      // Switching away keeps a running turn alive. Once its terminal write is
      // durable, its decoded tool results and reasoning can be restored on demand.
      streamController.pruneOffWindowState({
        ...activeStreamingMessageIds,
        for (final item in _messages) item.id,
      });
    }
  }

  Future<PrepareErrorAction> _finishPrepareError(
    String conversationId,
    ChatMessage fallback,
    PrepareErrorAction action,
    Object cause,
  ) async {
    try {
      switch (action) {
        case PrepareErrorAction.skip:
          return action;
        case PrepareErrorAction.cancelled:
          await _finishPreparingMessage(
            conversationId,
            fallback,
            terminalState: GenerationRunState.cancelled,
            errorCode: null,
          );
        case PrepareErrorAction.failed:
          await _finishPreparingMessage(
            conversationId,
            fallback,
            // generation_runs.error_code is limited to 128 characters. Keep the
            // full filename on the live error channel, and both ends in history.
            errorCode: cause is AttachmentReadError
                ? truncateHeadTailUtf16Safe(cause.toString(), 128, marker: '…')
                : 'preparation_failed',
          );
      }
    } catch (_) {
      // The failed write left the run active. The pending Stop will persist it.
      if (isStopping(conversationId)) return PrepareErrorAction.skip;
      rethrow;
    }
    return action;
  }

  Future<void> _finishPreparingMessage(
    String conversationId,
    ChatMessage fallback, {
    GenerationRunState terminalState = GenerationRunState.failed,
    String? errorCode = 'preparation_failed',
  }) => _runTerminalOperation(fallback.id, () async {
    final active = _activeAssistantMessages[conversationId];
    final message = _messageWithCurrentReasoning(
      active?.id == fallback.id ? active! : fallback,
    ).copyWith(isStreaming: false);
    streamController.markStreamingEnded(message.id);
    streamController.cleanupTimers(message.id);
    streamController.removeStreamingNotifier(message.id);
    var persisted = false;
    try {
      await _finalizeStreamingCheckpoint(
        message,
        terminalState: terminalState,
        errorCode: errorCode,
      );
      persisted = true;
    } finally {
      if (persisted || !isStopping(conversationId)) {
        final id =
            _generationCheckpointCursors[message.id]?.runId ?? message.id;
        if (_background.isActive(id)) {
          await _background.finish(
            id,
            terminalState == GenerationRunState.cancelled
                ? BackgroundTaskOutcome.cancelled
                : BackgroundTaskOutcome.failed,
            resultPersisted: persisted,
          );
        }
        _clearGenerationRuntimeState(message);
        if (chatController.publishTerminalMessage(message)) {
          onMessagesChanged?.call();
        }
        _setConversationLoading(conversationId, false);
      }
    }
  });

  bool _isReasoningModel(String providerKey, String modelId) {
    return generationController.isReasoningModel(providerKey, modelId);
  }

  bool _isReasoningEnabled(ReasoningRequest request) {
    return messageGenerationService.isReasoningEnabled(request);
  }

  ReasoningRequest _selectedReasoning({
    required SettingsProvider settings,
    required String providerKey,
    required String modelId,
    Assistant? assistant,
  }) {
    return selectReasoningRequest(
      settings: settings,
      config: settings.getProviderConfig(providerKey),
      modelId: modelId,
      assistant: assistant,
    );
  }

  @visibleForTesting
  static String resolveStreamErrorContent({
    required String partialContent,
    required String errorText,
  }) => partialContent.isEmpty ? errorText : partialContent;

  /// Assemble the assistant part list after a stream error.
  ///
  /// When no visible text arrived, the error string is written through
  /// [ChatMessage.partsWithReplacedText] so reasoning / tool / image parts
  /// already accumulated stay in place.
  /// Truncate [parts] so joined [TextPart]s match the typewriter slice.
  ///
  /// Non-text cards stay in place. Text after the visible prefix is omitted
  /// so the consumer can keep using `content: parts == null ? display : null`.
  @visibleForTesting
  static List<MessagePart> assistantPartsForVisibleText({
    required List<MessagePart> parts,
    required String visibleText,
  }) {
    if (parts.isEmpty) return <MessagePart>[TextPart(visibleText)];
    var remaining = visibleText.length;
    final out = <MessagePart>[];
    for (final part in parts) {
      if (part is! TextPart) {
        out.add(part);
        continue;
      }
      if (remaining <= 0) continue;
      if (part.text.length <= remaining) {
        out.add(part);
        remaining -= part.text.length;
      } else {
        out.add(TextPart(part.text.substring(0, remaining)));
        remaining = 0;
      }
    }
    return out;
  }

  @visibleForTesting
  static List<MessagePart> assistantPartsForStreamError({
    required List<MessagePart> parts,
    required String partialContent,
    required String errorText,
    bool discardPendingTools = false,
  }) {
    // A guard can interrupt a mixed batch after some calls already ran.
    // An unanswered card would make the whole batch ineligible for replay.
    if (discardPendingTools) {
      parts = parts.where((part) {
        if (part is! ToolCallPart) return true;
        try {
          final tool = jsonDecode(part.payloadJson);
          return tool is! Map ||
              tool['server'] == true ||
              tool['content'] != null;
        } on FormatException {
          return true;
        }
      }).toList();
    }
    final displayContent = resolveStreamErrorContent(
      partialContent: partialContent,
      errorText: errorText,
    );
    if (partialContent.isEmpty) {
      if (parts.any((part) => part is TextPart)) {
        return ChatMessage.partsWithReplacedText(parts, displayContent);
      }
      return [...parts, TextPart(displayContent)];
    }
    return List<MessagePart>.of(parts);
  }

  @visibleForTesting
  Future<void> debugFinishStreaming(stream_ctrl.StreamingState state) {
    return _finishStreaming(state);
  }

  @visibleForTesting
  Future<void> debugHandleStreamError(
    Object error,
    stream_ctrl.StreamingState state,
  ) {
    return _handleStreamError(error, state);
  }

  @visibleForTesting
  Future<void> debugHandleStreamChunk(
    StreamChunk chunk,
    stream_ctrl.StreamingState state,
  ) {
    state.recordStreamArrival(chunk);
    return _handleStreamChunk(chunk, state);
  }

  @visibleForTesting
  static StreamSubscription<T> listenSequentiallyToStream<T>({
    required Stream<T> stream,
    void Function(T chunk)? onReceived,
    required Future<void> Function(T chunk) onData,
    required Future<void> Function(Object error, StackTrace stackTrace) onError,
    required Future<void> Function() onDone,
  }) {
    final events =
        Queue<({T? data, Object? error, StackTrace? stackTrace, bool done})>();
    late final StreamSubscription<T> sourceSubscription;
    Future<void>? drainFuture;
    var terminalQueued = false;
    var pausedForBacklog = false;
    // Leave room for a short burst, but stop reading when a slow handler falls
    // behind. Resume below the low-water mark to avoid pause/resume per delta.
    const highWaterMark = 128;
    const lowWaterMark = 64;
    const processingBudget = Duration(milliseconds: 4);

    Future<void> reportError(Object error, StackTrace stackTrace) async {
      try {
        await onError(error, stackTrace);
      } catch (secondaryError, secondaryStackTrace) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: secondaryError,
            stack: secondaryStackTrace,
            context: ErrorDescription(
              'while handling a sequential stream terminal error',
            ),
          ),
        );
      }
    }

    Future<void> drain() async {
      final budget = Stopwatch()..start();
      try {
        while (events.isNotEmpty) {
          final event = events.removeFirst();
          final error = event.error;
          if (error != null) {
            await reportError(error, event.stackTrace ?? StackTrace.current);
            await sourceSubscription.cancel();
            events.clear();
            return;
          }
          if (event.done) {
            await onDone();
            return;
          }
          await onData(event.data as T);
          if (pausedForBacklog && events.length <= lowWaterMark) {
            pausedForBacklog = false;
            sourceSubscription.resume();
          }
          if (events.isNotEmpty && budget.elapsed >= processingBudget) {
            // Awaiting an already-completed handler only yields to microtasks.
            // Give input, vsync and the other conversations an event-loop turn.
            await Future<void>.delayed(Duration.zero);
            budget.reset();
          }
        }
      } catch (error, stackTrace) {
        terminalQueued = true;
        events.clear();
        await reportError(error, stackTrace);
        await sourceSubscription.cancel();
      }
    }

    late final void Function() scheduleDrain;
    scheduleDrain = () {
      drainFuture ??= drain().whenComplete(() {
        drainFuture = null;
        if (events.isNotEmpty) scheduleDrain();
      });
    };

    void enqueue(
      ({T? data, Object? error, StackTrace? stackTrace, bool done}) event,
    ) {
      events.add(event);
      if (!pausedForBacklog && events.length >= highWaterMark) {
        pausedForBacklog = true;
        sourceSubscription.pause();
      }
      scheduleDrain();
    }

    sourceSubscription = stream.listen(
      (chunk) {
        if (terminalQueued) return;
        // Synchronous arrival observers must run before any queued async work.
        onReceived?.call(chunk);
        enqueue((data: chunk, error: null, stackTrace: null, done: false));
      },
      onError: (Object error, StackTrace stackTrace) {
        if (terminalQueued) return;
        terminalQueued = true;
        enqueue((
          data: null,
          error: error,
          stackTrace: stackTrace,
          done: false,
        ));
      },
      onDone: () {
        if (terminalQueued) return;
        terminalQueued = true;
        enqueue((data: null, error: null, stackTrace: null, done: true));
      },
      cancelOnError: true,
    );
    return _BarrierStreamSubscription<T>(sourceSubscription, () async {
      terminalQueued = true;
      events.clear();
      try {
        await sourceSubscription.cancel();
      } finally {
        await drainFuture;
      }
    });
  }

  @visibleForTesting
  static List<ChatMessage> projectMessagesForRegenerationContext({
    required List<ChatMessage> messages,
    required int lastKeep,
    required String? targetGroupId,
  }) {
    if (lastKeep >= messages.length - 1) {
      return List<ChatMessage>.of(messages);
    }

    final keepGroups = <String>{};
    for (int i = 0; i <= lastKeep && i < messages.length; i++) {
      keepGroups.add(messages[i].groupId ?? messages[i].id);
    }
    if (targetGroupId != null) keepGroups.add(targetGroupId);

    final projected = <ChatMessage>[];
    for (int i = 0; i < messages.length; i++) {
      if (i <= lastKeep) {
        projected.add(messages[i]);
        continue;
      }
      final gid = messages[i].groupId ?? messages[i].id;
      if (keepGroups.contains(gid)) {
        projected.add(messages[i]);
      }
    }
    return projected;
  }

  @visibleForTesting
  static List<ChatMessage> buildRegenerationMessages({
    required List<ChatMessage> messages,
    required int lastKeep,
    required String? targetGroupId,
    required ChatMessage assistantPlaceholder,
  }) {
    return <ChatMessage>[
      ...projectMessagesForRegenerationContext(
        messages: messages,
        lastKeep: lastKeep,
        targetGroupId: targetGroupId,
      ),
      assistantPlaceholder,
    ];
  }

  /// Transform raw content using assistant regexes.
  String _transformAssistantContent(
    stream_ctrl.StreamingState state, [
    String? raw,
  ]) {
    return applyAssistantRegexes(
      raw ?? state.fullContentRaw,
      assistant: state.ctx.assistant,
      scope: AssistantRegexScope.assistant,
      target: AssistantRegexTransformTarget.persist,
    );
  }

  List<MessagePart> _assistantPartsForState(
    stream_ctrl.StreamingState state, {
    String? visibleText,
  }) {
    final parts = state.partsHandler.parts;
    if (parts.isEmpty) {
      return <MessagePart>[
        TextPart(visibleText ?? _transformAssistantContent(state)),
      ];
    }
    return state.partSnapshots.update(
      parts,
      transform: (text) => _transformAssistantContent(state, text),
      visibleText: visibleText,
    );
  }

  Future<List<MessagePart>> _sanitizeAssistantImageParts(
    List<MessagePart> parts,
  ) async {
    final out = <MessagePart>[];
    for (final part in parts) {
      if (part is! ImagePart || !part.uri.startsWith('data:')) {
        out.add(part);
        continue;
      }
      final comma = part.uri.indexOf(',');
      if (comma < 0) {
        out.add(part);
        continue;
      }
      final header = part.uri.substring(5, comma);
      final semi = header.indexOf(';');
      final mime = semi < 0 ? header : header.substring(0, semi);
      final saved = await AppDirectories.saveBase64Image(
        mime.isEmpty ? 'image/png' : mime,
        part.uri,
        start: comma + 1,
      );
      if (saved == null || saved.isEmpty) {
        out.add(part);
        continue;
      }
      out.add(
        ImagePart(
          uri: SandboxPathResolver.canonicalize(saved),
          mime: part.mime ?? (mime.isEmpty ? 'image/png' : mime),
          assetId: part.assetId,
          generationItemId: part.generationItemId,
          unavailable: part.unavailable,
        ),
      );
    }
    return out;
  }

  // ============================================================================
  // Send Message
  // ============================================================================

  /// Send a new message and start generating assistant response.
  ///
  /// Returns [ChatActionResult] with success status and the assistant message.
  /// UI is responsible for:
  /// - Adding messages to the list (user + assistant)
  /// - Showing snackbars on errors
  /// - Scrolling once to the newly appended tail
  /// - Haptic feedback
  Future<ChatActionResult> sendMessage({
    required ChatInputData input,
    required Conversation conversation,
    Assistant? assistantOverride,
    ({String providerKey, String modelId})? modelOverride,
    ValueChanged<String>? onGenerationStarted,
    bool scheduled = false,
    bool scheduledNotify = true,
    bool scheduledPreview = true,
  }) async {
    final claimToken = ++_sendInFlightClaimSerial;
    if (isSendInFlight(conversation.id) ||
        chatService.contextCompression.blocksSending(conversation.id)) {
      return ChatActionResult.inFlight();
    }
    _sendInFlightClaims[conversation.id] = claimToken;
    final preparation = Completer<void>();
    _generationPreparations.add(preparation);
    try {
      return await _sendMessageClaimed(
        input: input,
        conversation: conversation,
        assistantOverride: assistantOverride,
        modelOverride: modelOverride,
        onGenerationStarted: onGenerationStarted,
        scheduled: scheduled,
        scheduledNotify: scheduledNotify,
        scheduledPreview: scheduledPreview,
      );
    } finally {
      _generationPreparations.remove(preparation);
      preparation.complete();
      if (_sendInFlightClaims[conversation.id] == claimToken) {
        _sendInFlightClaims.remove(conversation.id);
        chatService.contextCompression.resumeIfReady(conversation.id);
        onLoadingChanged?.call(
          conversation.id,
          chatController.isConversationLoading(conversation.id),
        );
      }
    }
  }

  Future<ChatActionResult> _sendMessageClaimed({
    required ChatInputData input,
    required Conversation conversation,
    Assistant? assistantOverride,
    ({String providerKey, String modelId})? modelOverride,
    ValueChanged<String>? onGenerationStarted,
    bool scheduled = false,
    bool scheduledNotify = true,
    bool scheduledPreview = true,
  }) async {
    if (input.isEmpty) {
      return ChatActionResult.error('empty_input');
    }

    final settings = contextProvider.read<SettingsProvider>();
    final assistantProvider = contextProvider.read<AssistantProvider>();
    // Capture approval service reference before async gap
    final approvalService = _approvals;
    final askUserService = _questions;
    try {
      await assistantProvider.loaded;
    } catch (e) {
      return ChatActionResult.error(e.toString());
    }
    final assistant =
        assistantOverride ??
        assistantProvider.resolveConversationAssistant(
          conversation.assistantId,
        );
    final assistantId = assistant?.id;
    final modelConfig =
        modelOverride ??
        messageGenerationService.getModelConfig(
          settings,
          assistant,
          conversation: conversation,
        );

    if (modelConfig.providerKey == null || modelConfig.modelId == null) {
      return ChatActionResult.noModel();
    }
    final providerKey = modelConfig.providerKey!;
    final modelId = modelConfig.modelId!;

    if (chatController.currentConversation?.id == conversation.id &&
        chatController.hasMoreAfter) {
      final loaded = await chatController.loadEndWindow();
      if (loaded) {
        viewModel.restoreMessageUiState();
      }
    }

    final wasNewEntry =
        chatService.composerDrafts?.isNewEntry(conversation.id) ?? false;
    late final ChatMessage userMessage;
    late final ChatMessage assistantMessage;
    String? generationRunId;
    try {
      // A queued turn can start under a different model/workspace from the
      // one on its composer card. Validate the route this generation captured
      // before inserting either message. Cached local texts need only a stat.
      if (input.documents.isNotEmpty) {
        ComposerDocumentRoute routeNow() => resolveComposerDocumentRoute(
          contextProvider,
          conversation:
              chatService.getConversation(conversation.id) ?? conversation,
          assistant: assistant,
          settings: settings,
          model: (providerKey: providerKey, modelId: modelId),
        );
        var route = routeNow();
        while (true) {
          AttachmentReadError? failure;
          try {
            await route.validate(
              input.documents,
              messageGenerationService.messageBuilderService.documentCache,
            );
          } on AttachmentReadError catch (e) {
            failure = e;
          }
          if (!contextProvider.mounted) {
            return ChatActionResult.error('context_changed');
          }
          final current = routeNow();
          if (current == route) {
            if (failure != null) throw failure;
            break;
          }
          route = current;
        }
      }
      if (_generationBlocked) return ChatActionResult.inFlight();
      final report = input.subagentReport;
      if (report != null &&
          !subagents.hasPendingReport(conversation.id, report)) {
        return ChatActionResult.error('subagent_report_cancelled');
      }
      final begin = await messageGenerationService.beginSendGeneration(
        conversationId: conversation.id,
        input: input,
        assistant: assistant,
        modelId: modelId,
        providerKey: providerKey,
      );
      userMessage = begin.userMessage;
      assistantMessage = begin.assistantMessage;
      generationRunId = begin.runId;
      _registerGenerationRun(assistantMessage.id, generationRunId);
    } catch (e) {
      return ChatActionResult.error(e.toString());
    }
    _activeAssistantMessages.put(assistantMessage);
    _setConversationLoading(conversation.id, true);
    // The loading guard now owns re-entry exclusion for this conversation.
    _sendInFlightClaims.remove(conversation.id);

    // Presets can precede the first submitted message in a new chat.
    final generateTitleNow =
        conversation.subagent == null &&
        settings.isTitleGenerationEnabled &&
        settings.titleOnFirstMessage &&
        (wasNewEntry || chatService.getMessageCount(conversation.id) == 2) &&
        input.text.trim().isNotEmpty &&
        userMessage.content.trim().isNotEmpty;
    if (generateTitleNow) {
      onMaybeGenerateTitle?.call(
        conversation.id,
        firstUserText: userMessage.quotedContent((n) => '[$n]'),
      );
    }

    // Pre-create streaming notifier BEFORE adding message to list
    // so that MessageListView can detect it's streaming on first render
    streamController.markStreamingStarted(assistantMessage.id);
    onGenerationStarted?.call(assistantMessage.id);

    if (await chatController.appendPersistedTailMessages([
      userMessage,
      assistantMessage,
    ])) {
      viewModel.restoreMessageUiState();
    }
    onMessagesChanged?.call();
    if (chatController.currentConversation?.id == conversation.id) {
      onSendPairAppended?.call();
    }

    // The send pair is visible and owned by the loading guard from here on, so
    // the caller is released now: the composer must not keep its attachments
    // (or the keyboard) around for the whole generation. Failures past this
    // point surface through onStreamError and the message itself.
    unawaited(
      _trackGenerationPreparation(
        () => _runSendGeneration(
          generateTitleOnFinish:
              conversation.subagent == null && !generateTitleNow,
          input: input,
          conversation: conversation,
          settings: settings,
          scheduled: scheduled,
          scheduledNotify: scheduledNotify,
          scheduledPreview: scheduledPreview,
          assistant: assistant,
          assistantId: assistantId,
          providerKey: providerKey,
          modelId: modelId,
          userMessage: userMessage,
          assistantMessage: assistantMessage,
          generationRunId: generationRunId,
          approvalService: approvalService,
          askUserService: askUserService,
        ),
      ),
    );
    return ChatActionResult.success(
      assistantMessage,
      generationRunId: generationRunId,
    );
  }

  Future<void> _runSendGeneration({
    required bool generateTitleOnFinish,
    required ChatInputData input,
    required Conversation conversation,
    required SettingsProvider settings,
    required bool scheduled,
    required bool scheduledNotify,
    required bool scheduledPreview,
    required Assistant? assistant,
    required String? assistantId,
    required String providerKey,
    required String modelId,
    required ChatMessage userMessage,
    required ChatMessage assistantMessage,
    required String? generationRunId,
    required ToolApprovalService? approvalService,
    required AskUserInteractionService? askUserService,
  }) async {
    // Nothing awaits this future, so every failure has to be caught here.
    try {
      // Stop may have withdrawn the report while its persisted pair was
      // being appended to the timeline, before the new run was registered.
      final report = input.subagentReport;
      if (report != null &&
          !subagents.hasPendingReport(conversation.id, report)) {
        if (_activeAssistantMessages.isActive(assistantMessage)) {
          await cancelStreamingById(conversation.id);
        }
        return;
      }
      _continueDuringPreparation(
        assistantMessage,
        generationRunId,
        settings,
        scheduled: scheduled,
        reportBatch: input.subagentReport,
      );
      // The context query is the slowest step of a send and nothing on screen
      // depends on it, so it runs after the pair is already visible. The pair
      // itself is persisted by now and comes back in this read — drop it here
      // and let the caller re-append it in generation order.
      final contextLimit = await _contextReadLimit(assistant, conversation);
      final persistedContext = await chatController
          .messagesForGenerationContext(
            conversation,
            maxMessages: contextLimit + 2,
          );
      final existingContextMessages = <ChatMessage>[
        for (final message in persistedContext)
          if (message.id != userMessage.id && message.id != assistantMessage.id)
            message,
      ];

      // Reset tool parts and initialize reasoning
      streamController.toolParts.remove(assistantMessage.id);
      final supportsReasoning = _isReasoningModel(providerKey, modelId);
      final enableReasoning =
          supportsReasoning &&
          _isReasoningEnabled(
            _selectedReasoning(
              settings: settings,
              providerKey: providerKey,
              modelId: modelId,
              assistant: assistant,
            ),
          );
      // Prepare API messages
      _bindFileProcessingCallbacks();
      await messageGenerationService.initializeReasoningState(
        messageId: assistantMessage.id,
        enableReasoning: enableReasoning,
      );
      final apiContextMessages = <ChatMessage>[
        ...existingContextMessages,
        userMessage,
        assistantMessage,
      ];
      final prepared = await messageGenerationService
          .prepareApiMessagesWithInjections(
            unattended: scheduled,
            messages: apiContextMessages,
            versionSelections:
                chatController.currentConversation?.id == conversation.id
                ? _versionSelections
                : (chatService.getConversation(conversation.id) ?? conversation)
                      .versionSelections,
            currentConversation: conversation.copyWith(truncateIndex: -1),
            settings: settings,
            assistant: assistant,
            assistantId: assistantId,
            providerKey: providerKey,
            modelId: modelId,
            approvalService: approvalService,
            askUserService: askUserService,
            processingMessageId: assistantMessage.id,
            requiredAttachmentMessageId: userMessage.id,
          );

      // Build user image paths
      final userImagePaths = messageGenerationService.buildUserImagePaths(
        input: input,
        lastUserImagePaths: prepared.lastUserImagePaths,
        settings: settings,
        providerKey: providerKey,
        modelId: modelId,
      );

      // Execute generation
      final ctx = messageGenerationService.buildGenerationContext(
        assistantMessage: assistantMessage,
        prepared: prepared,
        userImagePaths: userImagePaths,
        providerKey: providerKey,
        modelId: modelId,
        assistant: assistant,
        settings: settings,
        supportsReasoning: supportsReasoning,
        enableReasoning: enableReasoning,
        scheduled: scheduled,
        scheduledNotify: scheduledNotify,
        scheduledPreview: scheduledPreview,
        generateTitleOnFinish: generateTitleOnFinish,
        generationRunId: generationRunId,
      );

      if (!_activeAssistantMessages.isActive(assistantMessage)) {
        return;
      }
      await _executeGeneration(ctx);
    } catch (e) {
      if (!_activeAssistantMessages.isActive(assistantMessage)) return;
      await handleSendGenerationFailure(
        error: e,
        conversationId: conversation.id,
        assistantMessage: assistantMessage,
      );
    }
  }

  /// Terminal handling for a send whose generation future nobody awaits.
  ///
  /// The caller already has its success result, so this is the only place the
  /// failure can reach the UI. The cleanup write is caught separately: if it
  /// throws too, the original error must still surface instead of becoming an
  /// unhandled async error behind a silent empty assistant message.
  @visibleForTesting
  Future<void> handleSendGenerationFailure({
    required Object error,
    required String conversationId,
    required ChatMessage assistantMessage,
  }) async {
    subagents.job(conversationId)?.preparationError = error.toString();
    // Ensure file processing indicator is cleared on error
    onFileProcessingFinished?.call(assistantMessage.id);
    var action = prepareErrorAction(
      error,
      requestCancelled: isStopping(conversationId),
    );
    try {
      action = await _finishPrepareError(
        conversationId,
        assistantMessage,
        action,
        error,
      );
    } catch (cleanupError, stackTrace) {
      FlutterLogger.log(
        '[ChatActions] finishPreparingMessage failed after send error: '
        '$cleanupError\n$stackTrace',
        tag: 'ChatActions',
      );
    }
    if (action != PrepareErrorAction.failed) return;
    if (chatService.getConversation(conversationId)?.subagent == null) {
      onStreamError?.call(error.toString());
    }
  }

  void _bindFileProcessingCallbacks() {
    messageGenerationService.onFileProcessingStarted = onFileProcessingStarted;
    messageGenerationService.onFileProcessingFinished =
        onFileProcessingFinished;
  }

  Future<int> _contextReadLimit(
    Assistant? assistant,
    Conversation conversation,
  ) {
    return resolveContextReadLimit(
      assistant: assistant,
      resolvePersistedCount: () =>
          chatService.resolveMessageCount(conversation.id),
    );
  }

  /// Resolves the generation context window size.
  ///
  /// When the assistant limits context, [resolvePersistedCount] is not called.
  /// Otherwise the real persisted count is awaited so unknown (-1) never
  /// silently clamps to [Assistant.maxContextMessageSize].
  @visibleForTesting
  static Future<int> resolveContextReadLimit({
    required Assistant? assistant,
    required Future<int> Function() resolvePersistedCount,
  }) async {
    if ((assistant?.limitContextMessages ?? false) &&
        (assistant?.contextMessageSize ?? 0) > 0) {
      return contextReadLimit(assistant: assistant, persistedMessageCount: 0);
    }
    final count = await resolvePersistedCount();
    return contextReadLimit(assistant: assistant, persistedMessageCount: count);
  }

  @visibleForTesting
  static int contextReadLimit({
    required Assistant? assistant,
    required int persistedMessageCount,
  }) {
    assert(
      persistedMessageCount >= 0,
      'contextReadLimit requires a known message count; got '
      '$persistedMessageCount',
    );
    if ((assistant?.limitContextMessages ?? false) &&
        (assistant?.contextMessageSize ?? 0) > 0) {
      return assistant!.contextMessageSize.clamp(
        Assistant.minContextMessageSize,
        Assistant.maxContextMessageSize,
      );
    }
    return persistedMessageCount > 0
        ? persistedMessageCount
        : Assistant.maxContextMessageSize;
  }

  // ============================================================================
  // Regenerate Message
  // ============================================================================

  /// Regenerate response at a specific message.
  ///
  /// Returns [ChatActionResult] with success status and the new assistant message.
  /// UI is responsible for:
  /// - Adding new assistant placeholder
  /// - Showing snackbars on errors
  /// - Haptic feedback
  Future<ChatActionResult> regenerateAtMessage({
    required ChatMessage message,
    required Conversation conversation,
    bool assistantAsNewReply = false,
    bool omitImages = false,
    Assistant? assistantOverride,
    ({String providerKey, String modelId})? modelOverride,
    bool preserveFollowingMessages = false,
    ValueChanged<String>? onGenerationStarted,
    bool scheduled = false,
    bool scheduledNotify = true,
    bool scheduledPreview = true,
    String? expectedContextState,
  }) async {
    final claimToken = ++_sendInFlightClaimSerial;
    if (isSendInFlight(conversation.id) ||
        chatService.contextCompression.blocksSending(conversation.id)) {
      return ChatActionResult.inFlight();
    }
    _sendInFlightClaims[conversation.id] = claimToken;
    final preparation = Completer<void>();
    _generationPreparations.add(preparation);
    try {
      return await _regenerateAtMessageClaimed(
        omitImages: omitImages,
        expectedContextState: expectedContextState,
        message: message,
        conversation: conversation,
        assistantAsNewReply: assistantAsNewReply,
        assistantOverride: assistantOverride,
        modelOverride: modelOverride,
        preserveFollowingMessages: preserveFollowingMessages,
        onGenerationStarted: onGenerationStarted,
        scheduled: scheduled,
        scheduledNotify: scheduledNotify,
        scheduledPreview: scheduledPreview,
      );
    } finally {
      _generationPreparations.remove(preparation);
      preparation.complete();
      if (_sendInFlightClaims[conversation.id] == claimToken) {
        _sendInFlightClaims.remove(conversation.id);
        chatService.contextCompression.resumeIfReady(conversation.id);
        onLoadingChanged?.call(
          conversation.id,
          chatController.isConversationLoading(conversation.id),
        );
      }
    }
  }

  Future<ChatActionResult> _regenerateAtMessageClaimed({
    required ChatMessage message,
    required Conversation conversation,
    bool assistantAsNewReply = false,
    bool omitImages = false,
    Assistant? assistantOverride,
    ({String providerKey, String modelId})? modelOverride,
    bool preserveFollowingMessages = false,
    ValueChanged<String>? onGenerationStarted,
    bool scheduled = false,
    bool scheduledNotify = true,
    bool scheduledPreview = true,
    String? expectedContextState,
  }) async {
    // Avoid using BuildContext across async gaps (this class holds a BuildContext).
    final settings = contextProvider.read<SettingsProvider>();
    final beforeFixedStartMessage = AppLocalizations.of(
      contextProvider,
    )!.contextBeforeFixedStart;
    final atFixedStartMessage = AppLocalizations.of(
      contextProvider,
    )!.contextRegenerateFixedStart;
    final truncateFuture =
        !preserveFollowingMessages && settings.regenerateDeleteTrailingMessages;
    final assistantProvider = contextProvider.read<AssistantProvider>();
    // Capture approval service reference before async gap
    final regenApprovalService = _approvals;
    final regenAskUserService = _questions;
    try {
      await assistantProvider.loaded;
    } catch (e) {
      return ChatActionResult.error(e.toString());
    }
    final assistant =
        assistantOverride ??
        assistantProvider.resolveConversationAssistant(
          conversation.assistantId,
        );

    await cancelStreaming(conversation);

    final isTemporaryConversation = chatService.isTemporaryConversation(
      conversation.id,
    );
    final contextLimit = await _contextReadLimit(assistant, conversation);
    final completeMessages = isTemporaryConversation
        ? await chatController.messagesForCompleteHistoryContext(conversation)
        : await chatController.messagesForGenerationContext(
            conversation,
            // Match the send path's lookback before the final API trim. The
            // target reply occupies a slot but is replaced by an empty draft.
            maxMessages: contextLimit + 2,
            throughRevisionId: message.id,
            includeFollowingAssistant: true,
          );
    final idx = completeMessages.indexWhere((m) => m.id == message.id);
    final fixedStart = ContextHistory.fixedStart(
      await chatService.loadContextOperations(conversation.id),
    );
    if (fixedStart != null &&
        (idx < 0 ||
            (isTemporaryConversation &&
                completeMessages.indexWhere(
                      (m) =>
                          ContextHistory.group(m) ==
                          ContextHistory.group(message),
                    ) <
                    completeMessages.indexWhere(
                      (m) =>
                          ContextHistory.group(m) == fixedStart.anchorGroupId,
                    )))) {
      return ChatActionResult.error(beforeFixedStartMessage);
    }
    if (!assistantAsNewReply &&
        message.role == 'assistant' &&
        fixedStart?.anchorGroupId == ContextHistory.group(message)) {
      return ChatActionResult.error(atFixedStartMessage);
    }
    if (idx < 0) {
      return ChatActionResult.error('message_not_found');
    }

    // Calculate versioning using service
    final versioning = messageGenerationService.calculateRegenerationVersioning(
      message: message,
      messages: completeMessages,
      assistantAsNewReply: assistantAsNewReply,
    );
    if (versioning.lastKeep < 0) {
      return ChatActionResult.error('invalid_versioning');
    }

    // Get model config
    final assistantId = assistant?.id;
    final modelConfig =
        modelOverride ??
        messageGenerationService.getModelConfig(
          settings,
          assistant,
          conversation: conversation,
        );

    if (modelConfig.providerKey == null || modelConfig.modelId == null) {
      return ChatActionResult.noModel();
    }
    final providerKey = modelConfig.providerKey!;
    final modelId = modelConfig.modelId!;

    if (shouldPhysicallyRemoveRegenerationTail(
      deleteTrailingEnabled: truncateFuture,
      isTemporaryConversation: isTemporaryConversation,
    )) {
      final removeIds = await messageGenerationService.removeTrailingMessages(
        messages: completeMessages,
        lastKeep: versioning.lastKeep,
        targetGroupId: versioning.targetGroupId,
      );
      if (removeIds.isNotEmpty) {
        await chatController.refreshTimelineAfterMutation(
          removedRevisionIds: removeIds.toSet(),
        );
        viewModel.restoreMessageUiState();
        onMessagesChanged?.call();
      }
    }

    late final ({ChatMessage assistantMessage, String? runId}) begin;
    final targetGroupId = versioning.targetGroupId;
    if (shouldBeginNewAssistantReply(
      role: message.role,
      targetGroupId: targetGroupId,
      assistantAsNewReply: assistantAsNewReply,
    )) {
      begin = await messageGenerationService.beginAssistantGeneration(
        expectedContextState: expectedContextState,
        conversationId: conversation.id,
        modelId: modelId,
        providerKey: providerKey,
        anchorGroupId: message.groupId ?? message.id,
        truncateFuture: truncateFuture,
      );
    } else {
      if (targetGroupId == null) {
        return ChatActionResult.error('invalid_versioning');
      }
      final nextVersion = isTemporaryConversation
          ? versioning.nextVersion
          : await chatService.getMaxMessageVersionForGroup(
                  conversation.id,
                  targetGroupId,
                ) +
                1;
      begin = await messageGenerationService.beginRegeneration(
        expectedContextState: expectedContextState,
        conversationId: conversation.id,
        modelId: modelId,
        providerKey: providerKey,
        groupId: targetGroupId,
        version: nextVersion,
        truncateFuture: truncateFuture,
      );
    }
    final assistantMessage = begin.assistantMessage;
    _registerGenerationRun(assistantMessage.id, begin.runId);
    _activeAssistantMessages.put(assistantMessage);

    // Pre-create streaming notifier BEFORE adding message to list
    // so that MessageListView can detect it's streaming on first render
    streamController.markStreamingStarted(assistantMessage.id);

    final regenerationVersionSelections =
        chatController.currentConversation?.id == conversation.id
        ? _versionSelections
        : Map<String, int>.of(conversation.versionSelections);
    if (assistantMessage.groupId case final groupId?) {
      regenerationVersionSelections[groupId] = assistantMessage.version;
    }

    final regenerationMessages = isTemporaryConversation
        ? await chatController.messagesForGenerationContext(
            conversation,
            // Use the same pre-trim history window as a normal send.
            maxMessages: contextLimit + 2,
            throughRevisionId: assistantMessage.id,
          )
        : ChatActions.buildRegenerationMessages(
            messages: completeMessages,
            lastKeep: versioning.lastKeep,
            targetGroupId: versioning.targetGroupId,
            assistantPlaceholder: assistantMessage,
          );

    // Keep the loaded window around the persisted generation message instead
    // of replacing a distant reading position with the conversation tail
    // (which can exclude this streaming revision in a long conversation).
    if (chatController.currentConversation?.id == conversation.id &&
        await chatController.openAroundPersistedMessage(
          assistantMessage,
          truncateFollowingSlots: !isTemporaryConversation && truncateFuture,
        )) {
      viewModel.restoreMessageUiState();
    }
    onMessagesChanged?.call();

    _setConversationLoading(conversation.id, true);
    onGenerationStarted?.call(assistantMessage.id);
    // The loading guard now owns re-entry exclusion for this conversation.
    _sendInFlightClaims.remove(conversation.id);

    Future<ChatActionResult> generate() async {
      // Initialize reasoning
      final supportsReasoning = _isReasoningModel(providerKey, modelId);
      final enableReasoning =
          supportsReasoning &&
          _isReasoningEnabled(
            _selectedReasoning(
              settings: settings,
              providerKey: providerKey,
              modelId: modelId,
              assistant: assistant,
            ),
          );
      _bindFileProcessingCallbacks();
      try {
        _continueDuringPreparation(
          assistantMessage,
          begin.runId,
          settings,
          scheduled: scheduled,
        );
        await messageGenerationService.initializeReasoningState(
          messageId: assistantMessage.id,
          enableReasoning: enableReasoning,
        );

        // Prepare API messages
        final prepared = await messageGenerationService
            .prepareApiMessagesWithInjections(
              unattended: scheduled,
              messages: regenerationMessages,
              omitImages: omitImages,
              versionSelections: regenerationVersionSelections,
              currentConversation: conversation.copyWith(truncateIndex: -1),
              settings: settings,
              assistant: assistant,
              assistantId: assistantId,
              providerKey: providerKey,
              modelId: modelId,
              approvalService: regenApprovalService,
              askUserService: regenAskUserService,
              processingMessageId: assistantMessage.id,
            );

        // Build user image paths
        final userImagePaths = messageGenerationService.buildUserImagePaths(
          input: null,
          lastUserImagePaths: prepared.lastUserImagePaths,
          settings: settings,
          providerKey: providerKey,
          modelId: modelId,
        );

        // Execute generation
        final ctx = messageGenerationService.buildGenerationContext(
          assistantMessage: assistantMessage,
          prepared: prepared,
          userImagePaths: userImagePaths,
          providerKey: providerKey,
          modelId: modelId,
          assistant: assistant,
          settings: settings,
          supportsReasoning: supportsReasoning,
          enableReasoning: enableReasoning,
          scheduled: scheduled,
          scheduledNotify: scheduledNotify,
          scheduledPreview: scheduledPreview,
          generateTitleOnFinish: false,
          generationRunId: begin.runId,
        );

        if (!_activeAssistantMessages.isActive(assistantMessage)) {
          return ChatActionResult.success(
            assistantMessage,
            generationRunId: begin.runId,
          );
        }
        await _executeGeneration(ctx);
        return ChatActionResult.success(
          assistantMessage,
          generationRunId: begin.runId,
        );
      } catch (e) {
        final action = await _finishPrepareError(
          conversation.id,
          assistantMessage,
          prepareErrorAction(
            e,
            requestCancelled:
                isStopping(conversation.id) ||
                !_activeAssistantMessages.isActive(assistantMessage),
          ),
          e,
        );
        if (action != PrepareErrorAction.failed) {
          return ChatActionResult.success(
            assistantMessage,
            generationRunId: begin.runId,
          );
        }
        return ChatActionResult.error(e.toString());
      }
    }

    if (scheduled) {
      // The runner must be able to monitor approvals and cancellation while
      // preparation or a non-streaming tool round is still awaiting input.
      unawaited(_trackGenerationPreparation(generate));
      return ChatActionResult.success(
        assistantMessage,
        generationRunId: begin.runId,
      );
    }
    return generate();
  }

  /// Asks again for the approvals that [message] still waited for when the app
  /// closed. Returns null when there is nothing to ask, otherwise completes
  /// with the answers once the user has decided on every call.
  Future<ToolApprovalAnswers?>? restorePendingApprovals(ChatMessage message) {
    final approvals = _approvals;
    if (approvals == null ||
        _activeAssistantMessages.isActive(message) ||
        _restoredApprovals.contains(message.id) ||
        chatService.getConversation(message.conversationId)?.subagent != null) {
      return null;
    }
    final requests = <ToolApprovalRequest>[];
    for (final event in chatService.getToolEventsForMessage(message)) {
      final id = event['id']?.toString() ?? '';
      final saved =
          (event['metadata'] as Map?)?[ToolApprovalRequest.metadataKey];
      if (saved is! Map || id.isEmpty || _hasToolResult(event)) continue;
      final request = approvals.restore(
        saved.cast<String, dynamic>(),
        toolCallId: id,
        toolName: event['name'].toString(),
        conversationId: message.conversationId,
      );
      if (request != null) requests.add(request);
    }
    if (requests.isEmpty) return null;
    _restoredApprovals.add(message.id);
    return Future.wait([
      for (final request in requests)
        request.future.then((result) => (request, result)),
    ]).then((answers) {
      _restoredApprovals.remove(message.id);
      final withdrawn = answers.any((a) => a.$2.denyReason == 'cancelled');
      return withdrawn ? null : answers;
    });
  }

  static bool _hasToolResult(Map<String, dynamic> event) =>
      event['content']?.toString().isNotEmpty == true;

  /// Runs the calls the user has just decided on, as the interrupted reply
  /// would have, and stores their results on [message]. Returns false if the
  /// reply was stopped meanwhile.
  Future<bool> _finishInterruptedCalls({
    required ChatMessage message,
    required Conversation conversation,
    required Assistant? assistant,
    required SettingsProvider settings,
    required String providerKey,
    required String modelId,
    required ToolApprovalAnswers answers,
  }) async {
    final cid = conversation.id;
    final running = message.copyWith(isStreaming: true);
    final token = _interruptedCallTokens[cid] = CancelToken();
    bool stopped() =>
        token.isCancelled || !_activeAssistantMessages.isActive(running);
    // Settled: neither Stop nor a restart may offer a started call again.
    final events = [
      for (final event in chatService.getToolEventsForMessage(message))
        StreamingToolEvents.withoutPendingApproval(event),
    ];
    Future<void> save() async {
      _streamingToolEvents[message.id] = StreamingToolEvents(events);
      await chatService.setToolEvents(message.id, events);
      if (stopped()) return;
      streamController.restoreToolParts(message.id, (_) => events);
      streamController.streamingContentNotifier.notifyToolHeightChanged(
        message.id,
      );
      onMessagesChanged?.call();
    }

    var started = false;
    _activeAssistantMessages.put(running);
    _streamingToolEvents[message.id] = StreamingToolEvents(events);
    try {
      await chatService.updateMessage(message.id, isStreaming: true);
      if (stopped()) return false;
      chatController.publishGenerationStarted(running);
      _setConversationLoading(cid, true);
      final handler = await messageGenerationService
          .buildInterruptedToolHandler(
            conversation: conversation,
            settings: settings,
            assistant: assistant,
            providerKey: providerKey,
            modelId: modelId,
            approvalService: _approvals!,
          );
      if (stopped()) return false;
      await save();
      started = true;
      final cancellation = ToolCallCancellation(
        isCancelled: stopped,
        cancelled: token.whenCancel,
      );
      for (var i = 0; i < events.length; i++) {
        final event = events[i];
        if (_hasToolResult(event) || event['server'] == true) continue;
        final id = event['id']?.toString() ?? '';
        final name = event['name'].toString();
        final answer = answers.where((a) => a.$1.toolCallId == id).firstOrNull;
        if (stopped()) return false;
        final result = switch (answer) {
          // Never started, or cut off half way. Either way it must not rerun.
          null => const ClientToolResult(
            'No result: the app was closed before this call finished.',
          ),
          (
            final request,
            ToolApprovalResult(approved: false, :final denyReason),
          ) =>
            ToolHandlerService.deniedResult(request, denyReason),
          (final request, final result) => ClientToolResult.fromHandler(
            await _approvals.withAnswer(
              request,
              result,
              () => cancellation.run(
                () => handler!(
                  name,
                  (event['arguments'] as Map).cast<String, dynamic>(),
                  toolCallId: id,
                ),
              ),
            ),
          ),
        };
        if (stopped()) return false;
        events[i] = {
          ...event,
          'content': result.content,
          if (result.metadata case final metadata?)
            'metadata': {...?event['metadata'] as Map?, ...metadata},
        };
        await save();
      }
      if (stopped()) return false;
      await _finishPreparingMessage(
        cid,
        running,
        terminalState: GenerationRunState.completed,
        errorCode: null,
      );
      return true;
    } catch (_) {
      if (stopped()) return false;
      // Nothing ran, so the user can still be asked again.
      if (!started) _streamingToolEvents.remove(message.id);
      await _finishPreparingMessage(cid, running);
      rethrow;
    } finally {
      if (identical(_interruptedCallTokens[cid], token)) {
        _interruptedCallTokens.remove(cid);
      }
    }
  }

  Future<ChatActionResult> continueAssistantMessageAfterToolAnswer({
    required ChatMessage message,
    required Conversation conversation,
    List<MessagePart>? overflowParts,
    ToolApprovalAnswers? approvals,
  }) async {
    if (_generationBlocked) return ChatActionResult.inFlight();
    final preparation = Completer<void>();
    _generationPreparations.add(preparation);
    try {
      return await _continueAssistantMessageAfterToolAnswer(
        message: message,
        conversation: conversation,
        overflowParts: overflowParts,
        approvals: approvals,
      );
    } finally {
      _generationPreparations.remove(preparation);
      preparation.complete();
    }
  }

  Future<ChatActionResult> _continueAssistantMessageAfterToolAnswer({
    required ChatMessage message,
    required Conversation conversation,
    List<MessagePart>? overflowParts,
    ToolApprovalAnswers? approvals,
  }) async {
    // A continuation reuses the revision ID, including for preparation
    // failures. Wait for the previous owner before it can share that ID.
    if (_terminalOperations[message.id] case final previous?) await previous;
    if (!contextProvider.mounted) {
      return ChatActionResult.error('context_changed');
    }
    final compression = chatService.contextCompression.taskFor(conversation.id);
    if (isSendInFlight(conversation.id) ||
        (compression != null &&
            compression.active &&
            compression.phase != CompressionPhase.waiting)) {
      return ChatActionResult.inFlight();
    }

    final settings = contextProvider.read<SettingsProvider>();
    final assistantProvider = contextProvider.read<AssistantProvider>();
    final approvalService = _approvals;
    final askUserService = _questions;
    try {
      await assistantProvider.loaded;
    } catch (e) {
      return ChatActionResult.error(e.toString());
    }
    final assistant = assistantProvider.resolveConversationAssistant(
      conversation.assistantId,
    );

    final visibleIndex = _messages.indexWhere(
      (candidate) => candidate.id == message.id,
    );
    if ((visibleIndex < 0 && overflowParts == null) ||
        message.role != 'assistant') {
      return ChatActionResult.error('message_not_found');
    }
    final modelConfig = messageGenerationService.getModelConfig(
      settings,
      assistant,
      conversation: conversation,
    );
    if (modelConfig.providerKey == null || modelConfig.modelId == null) {
      return ChatActionResult.noModel();
    }
    final providerKey = modelConfig.providerKey!;
    final modelId = modelConfig.modelId!;
    if (approvals != null) {
      // Another reply may have started while the assistants were loading.
      if (_hasActiveGeneration(conversation.id)) {
        return ChatActionResult.inFlight();
      }
      try {
        final finished = await _finishInterruptedCalls(
          message: _messages[visibleIndex],
          conversation: conversation,
          assistant: assistant,
          settings: settings,
          providerKey: providerKey,
          modelId: modelId,
          answers: approvals,
        );
        if (!finished) return ChatActionResult.success(message);
      } catch (error) {
        return ChatActionResult.error(error.toString());
      }
    }
    final completeMessages = await chatController.messagesForGenerationContext(
      conversation,
      maxMessages: await _contextReadLimit(assistant, conversation),
      throughRevisionId: message.id,
    );
    final contextIndex = completeMessages.indexWhere(
      (candidate) => candidate.id == message.id,
    );
    if (contextIndex < 0) {
      return ChatActionResult.error('message_not_found');
    }

    if (overflowParts != null &&
        !listEquals(completeMessages[contextIndex].parts, message.parts)) {
      return ChatActionResult.error('context_changed');
    }

    // The visible bubble predates the recovered answer. Use the refreshed
    // context and merge cached results too (temporary chats have no DB rows).
    final resumedParts = StreamChunkHandler(
      seed: overflowParts ?? completeMessages[contextIndex].parts,
    );
    for (final event in chatService.getToolEventsForMessage(message)) {
      final id = (event['id'] ?? '').toString();
      if (id.isEmpty || event['content'] == null) continue;
      resumedParts.handle(
        ToolCallResult(
          id: id,
          output: event['content'],
          metadata: (event['metadata'] as Map?)?.cast<String, dynamic>(),
        ),
      );
    }
    final answeredMessage = completeMessages[contextIndex].copyWith(
      parts: resumedParts.parts,
    );
    if (answeredMessage.providerId != providerKey ||
        answeredMessage.modelId != modelId) {
      // Native signatures belong to the source of each reply. Keep the answered
      // tool round on its original message and give the new source its own reply.
      // Persist cached answers too, since temporary chats keep them separately.
      await chatService.updateMessage(
        answeredMessage.id,
        parts: answeredMessage.parts,
      );
      return regenerateAtMessage(
        message: answeredMessage,
        conversation: conversation,
        assistantAsNewReply: true,
        preserveFollowingMessages: true,
        assistantOverride: assistant,
        modelOverride: (providerKey: providerKey, modelId: modelId),
      );
    }
    final streamingMessage = answeredMessage.copyWith(isStreaming: true);
    _activeAssistantMessages.put(streamingMessage);
    try {
      await chatService.updateMessage(
        streamingMessage.id,
        isStreaming: true,
        parts: overflowParts == null ? null : answeredMessage.parts,
      );
      if (isStopping(conversation.id) ||
          !_activeAssistantMessages.isActive(streamingMessage)) {
        return ChatActionResult.success(streamingMessage);
      }
      // A window opened during the write may still show the completed snapshot.
      chatController.publishGenerationStarted(streamingMessage);
      onMessagesChanged?.call();
      _setConversationLoading(conversation.id, true);
      _continueDuringPreparation(streamingMessage, null, settings);

      final supportsReasoning = _isReasoningModel(providerKey, modelId);
      final enableReasoning =
          supportsReasoning &&
          _isReasoningEnabled(
            _selectedReasoning(
              settings: settings,
              providerKey: providerKey,
              modelId: modelId,
              assistant: assistant,
            ),
          );

      _bindFileProcessingCallbacks();
      final apiContextMessages = List<ChatMessage>.of(completeMessages);
      apiContextMessages[contextIndex] = streamingMessage;
      final prepared = await messageGenerationService
          .prepareApiMessagesWithInjections(
            messages: apiContextMessages,
            versionSelections:
                chatController.currentConversation?.id == conversation.id
                ? _versionSelections
                : (chatService.getConversation(conversation.id) ?? conversation)
                      .versionSelections,
            currentConversation: conversation.copyWith(truncateIndex: -1),
            settings: settings,
            assistant: assistant,
            assistantId: assistant?.id,
            providerKey: providerKey,
            modelId: modelId,
            approvalService: approvalService,
            askUserService: askUserService,
            processingMessageId: streamingMessage.id,
          );

      final userImagePaths = messageGenerationService.buildUserImagePaths(
        input: null,
        lastUserImagePaths: prepared.lastUserImagePaths,
        settings: settings,
        providerKey: providerKey,
        modelId: modelId,
      );

      final ctx = messageGenerationService.buildGenerationContext(
        assistantMessage: streamingMessage,
        prepared: prepared,
        userImagePaths: userImagePaths,
        providerKey: providerKey,
        modelId: modelId,
        assistant: assistant,
        settings: settings,
        supportsReasoning: supportsReasoning,
        enableReasoning: enableReasoning,
        generateTitleOnFinish: false,
        isContinuation: true,
      );

      if (!_activeAssistantMessages.isActive(streamingMessage)) {
        return ChatActionResult.success(streamingMessage);
      }
      await _executeGeneration(ctx);
      return ChatActionResult.success(streamingMessage);
    } catch (e) {
      final action = await _finishPrepareError(
        conversation.id,
        streamingMessage,
        prepareErrorAction(
          e,
          requestCancelled:
              isStopping(conversation.id) ||
              !_activeAssistantMessages.isActive(streamingMessage),
        ),
        e,
      );
      if (action != PrepareErrorAction.failed) {
        return ChatActionResult.success(streamingMessage);
      }
      return ChatActionResult.error(e.toString());
    }
  }

  // ============================================================================
  // Cancel Streaming
  // ============================================================================

  /// Cancel the active streaming for the current conversation.
  Future<void> cancelStreaming(
    Conversation? conversation, {
    bool userRequested = false,
  }) async {
    final cid = conversation?.id;
    if (cid == null) return;
    await cancelStreamingById(cid, userRequested: userRequested);
  }

  /// Cancel the active streaming for the conversation with id [cid].
  Future<void> cancelStreamingById(String cid, {bool userRequested = false}) {
    // Retrying a reply cancels only that generation's children. An explicit
    // Stop also withdraws older background assignments and pending reports.
    final messageId = activeStreamingMessageId(cid);
    final children = userRequested || messageId != null
        ? subagents.stopParent(
            cid,
            messages: userRequested ? null : {messageId!},
          )
        : null;
    final existing = _cancelStreamingFutures[cid];
    if (existing != null) {
      return children == null ? existing : Future.wait([existing, children]);
    }

    late final Future<void> operation;
    operation =
        Future<void>.microtask(
          () => _cancelStreamingByIdOnce(cid, userRequested: userRequested),
        ).whenComplete(() {
          if (identical(_cancelStreamingFutures[cid], operation)) {
            _cancelStreamingFutures.remove(cid);
            _setConversationLoading(cid, false);
          }
        });
    _cancelStreamingFutures[cid] = operation;
    return children == null ? operation : Future.wait([operation, children]);
  }

  /// Withdraws what a reply that has ended early was still asking the user:
  /// tool approvals and questions. Nothing would carry the tool's result
  /// back, so an approval granted afterwards must not let it run.
  ///
  /// Scoped by conversation id: the static deletion entry points
  /// (cancelActiveGenerationFor / cancelActiveGenerationsForAssistant) may
  /// cancel a background conversation while another one is streaming, and a
  /// global cancelAll would deny that other conversation's pending approvals.
  void _withdrawPendingInteractions(String cid) {
    _approvals?.cancelForConversation(cid);
    _questions?.cancelForConversation(cid);
    _syncPendingApprovals();
  }

  Future<void> _cancelStreamingByIdOnce(
    String cid, {
    required bool userRequested,
  }) async {
    // Also prevents a deadlock: a tool handler blocked on an approval would
    // never return.
    _withdrawPendingInteractions(cid);

    // Reset file processing state on cancel, for this conversation's message
    // only: a global reset would hide a bar another conversation still owns.
    final visibleStreaming = _activeAssistantMessages.cancellationTarget(
      cid,
      _messages,
    );
    final terminal = _terminalOperations[visibleStreaming?.id];
    if (visibleStreaming != null) {
      _streamingStates[visibleStreaming.id]?.stopRequested = true;
      onFileProcessingFinished?.call(visibleStreaming.id);
    }

    // Abort the HTTP request before waiting on the subscription: the barrier
    // cancel only completes once the generator leaves its network await,
    // which a stalled connection would otherwise block indefinitely.
    ChatApiService.cancelRequest(cid);
    _interruptedCallTokens[cid]?.cancel();

    // Cancel active stream for current conversation only
    final sub = _conversationStreams.remove(cid);

    // End the visible streaming state immediately. The conversation remains
    // internally busy through [_cancelStreamingFutures] until teardown ends.
    if (visibleStreaming != null) {
      streamController.markStreamingEnded(visibleStreaming.id);
      streamController.cleanupTimers(visibleStreaming.id);
      final cancelState = _streamingStates[visibleStreaming.id];
      if (cancelState != null) {
        cancelState.finishRequestTiming();
        _setRetryStatus(cancelState, null);
      }
      final index = _messages.indexWhere((m) => m.id == visibleStreaming.id);
      final visibleMessage = index == -1 ? visibleStreaming : _messages[index];
      if (chatController.publishTerminalMessage(visibleMessage)) {
        onMessagesChanged?.call();
      }
      streamController.removeStreamingNotifier(visibleStreaming.id);
    } else {
      chatController.publishGenerationState(cid, isGenerating: false);
    }
    onLoadingChanged?.call(cid, false);

    if (sub != null) {
      await _cancelSubscriptionWithTimeout(sub);
    }
    if (terminal != null) {
      try {
        await terminal;
      } catch (_) {
        // If the terminal write failed, stop can still persist the active run.
      }
    }

    // The active identity is independent from the currently loaded window.
    final streaming = _activeAssistantMessages.cancellationTarget(
      cid,
      _messages,
    );
    if (streaming != null) {
      // Mark streaming as ended to allow UI rebuilds again
      streamController.markStreamingEnded(streaming.id);
      streamController.cleanupTimers(streaming.id);

      final idx = _messages.indexWhere((m) => m.id == streaming.id);
      var latestStreaming = idx == -1 ? streaming : _messages[idx];
      if (idx == -1) {
        final writer = _checkpointWriters[streaming.id];
        if (writer != null) {
          await writer.barrier();
          latestStreaming = _activeAssistantMessages[cid] ?? latestStreaming;
        }
      }

      streamController.finishReasoningIfNeeded(streaming.id);
      final state = _streamingStates[streaming.id];
      final backgroundTaskId = state == null
          ? (_generationCheckpointCursors[streaming.id]?.runId ?? streaming.id)
          : _backgroundTaskId(state.ctx);
      final assistantParts = await _sanitizeAssistantImageParts(
        state == null ? latestStreaming.parts : _assistantPartsForState(state),
      );
      final finalizedMessage =
          (state == null
                  ? _messageWithCurrentReasoning(latestStreaming)
                  : _streamingMessageSnapshot(state))
              .copyWith(parts: assistantParts, isStreaming: false);
      var cancellationPersisted = false;
      try {
        final interrupted = _background.wasInterrupted(backgroundTaskId);
        await _finalizeStreamingCheckpoint(
          finalizedMessage,
          terminalState: interrupted
              ? GenerationRunState.interrupted
              : GenerationRunState.cancelled,
          errorCode: interrupted ? 'background_interrupted' : null,
        );
        cancellationPersisted = true;
        if (userRequested && !interrupted && state?.requestDispatched == true) {
          state!.ctx.settings.refreshBalanceAfterReply(state.ctx.providerKey);
        }
      } finally {
        _clearGenerationRuntimeState(finalizedMessage);
        if (chatController.publishTerminalMessage(finalizedMessage)) {
          onMessagesChanged?.call();
        }
        streamController.removeStreamingNotifier(streaming.id);
        await _background.finish(
          backgroundTaskId,
          BackgroundTaskOutcome.cancelled,
          resultPersisted: cancellationPersisted,
        );
      }

      // If streaming output included inline base64 images, sanitize them even on manual cancel
      onScheduleImageSanitize?.call(
        streaming.id,
        latestStreaming.content,
        immediate: true,
      );
    } else {
      chatController.publishGenerationState(cid, isGenerating: false);
    }
  }

  // ============================================================================
  // Stream Execution
  // ============================================================================

  Future<RequestHistoryContext?> _historyContext(
    stream_ctrl.GenerationContext ctx,
    stream_ctrl.StreamingState state,
  ) async {
    final id = state.conversationId;
    final String? assistantId = ctx.assistant?.id;
    final liveSettings = contextProvider.read<SettingsProvider>();
    final revision = chatService.compressionSettingsRevision;
    var loadedRevision = revision.value;
    var loadedDefaults = liveSettings.compressionDefaults;
    final supportsNative = inheritsNativeCompression(
      ctx.config.forModelProtocol(ctx.modelId),
    );
    Future<CompressionConfig> loadConfig() => chatService.compressionConfig(
      id,
      loadedDefaults,
      allowInheritedNative: supportsNative,
    );
    var configFuture = loadConfig();
    Future<CompressionConfig> currentConfig() {
      if (loadedRevision != revision.value ||
          !identical(loadedDefaults, liveSettings.compressionDefaults)) {
        loadedRevision = revision.value;
        loadedDefaults = liveSettings.compressionDefaults;
        configFuture = loadConfig();
      }
      return configFuture;
    }

    final preferences = await currentConfig();
    if (isStopping(id) ||
        !identical(_streamingStates[state.messageId], state) ||
        !_activeAssistantMessages.isActive(ctx.assistantMessage)) {
      return null;
    }
    final skipAutomatic = chatService.contextCompression.consumeAutomaticSkip(
      id,
    );
    if ((skipAutomatic || preferences.mode == AutoCompressionMode.off) &&
        !preferences.replaceConsumedTools) {
      return null;
    }
    final user = ctx.apiMessages
        .where(
          (m) =>
              m['role'] == 'user' &&
              m[imageContextOwnerKey] is String &&
              !isCarriedMessageId(m[imageContextOwnerKey] as String) &&
              !(m[imageContextOwnerKey] as String).startsWith(
                ContextOperation.summaryPrefix,
              ),
        )
        .lastOrNull;
    if (user == null) return null;
    final userId = user[imageContextOwnerKey] as String;
    final allowedMessageIds = ctx.apiMessages
        .map((message) => message[imageContextOwnerKey])
        .whereType<String>()
        .toSet();
    final spec = ModelSpecResolver.instance.spec(ctx.config, ctx.modelId);
    final kind = ProviderConfig.classify(
      ctx.providerKey,
      explicitType: ctx.config.providerType,
    );
    var disposed = false;
    var allowed =
        !skipAutomatic && preferences.mode == AutoCompressionMode.auto;
    final useNative = preferences.nativeEnabled && allowed;
    final nativeScope =
        '${nativeCompactionScope(ctx.config)}:${spec.apiModelId ?? ctx.modelId}';
    var nativeAttempted = false;
    var notified = false;
    final attempted = <(String, bool)>{};
    ContextCompressionTask? automaticReview;
    bool cancelled() =>
        disposed ||
        isStopping(id) ||
        !identical(_streamingStates[state.messageId], state) ||
        !_activeAssistantMessages.isActive(ctx.assistantMessage);
    late RequestHistoryContext history;
    Future<int?> estimate(
      Map<String, dynamic> body, {
      Set<String> excluded = const {},
    }) async {
      try {
        final projected =
            await ctx.imageContext?.project(body, excludedOwners: excluded) ??
            body;
        final tokens = await estimateRequestInputAsync(projected, kind);
        return (tokens * history.calibration).ceil();
      } catch (_) {
        return null;
      }
    }

    Future<void> checkMode() async {
      final current = await currentConfig();
      if (cancelled()) return;
      allowed =
          !skipAutomatic &&
          current.mode == AutoCompressionMode.auto &&
          current.nativeEnabled == preferences.nativeEnabled;
      if (!allowed &&
          chatService.contextCompression.taskFor(id)?.automatic == true) {
        await chatService.contextCompression.cancel(id);
      }
    }

    void settingsChanged() {
      unawaited(checkMode());
    }

    history = RequestHistoryContext(
      currentUserId: userId,
      targetMessageId: state.messageId,
      isCancelled: cancelled,
      nativeCompression: useNative,
      onWindowReported: (limit, body) async {
        final tokens = await estimate(body);
        if (tokens != null &&
            plausibleReportedWindow(
              limit,
              tokens + normalizedRequestOutputReserve(body, spec.maxOutput),
            )) {
          await liveSettings.rememberContextWindow(
            ctx.providerKey,
            ctx.config,
            ctx.modelId,
            limit,
          );
        }
      },
      onUsage: (body, usage) {
        final anchor = NativeCompactionUsage.record(body, nativeScope, usage);
        if (anchor != null) _nativeUsage[id] = anchor;
      },
      beforeRequest: (body, project, overflow) async {
        if (skipAutomatic || cancelled()) return null;
        // A custom Responses input replaces the transcript. It has no message
        // ownership to compact or safely project back into this request.
        final input = body['input'];
        if (input != null && input is! List) return null;
        final initial = await currentConfig();
        if (cancelled() ||
            nativeAttempted ||
            initial.mode == AutoCompressionMode.off) {
          return null;
        }
        final output = normalizedRequestOutputReserve(body, spec.maxOutput);
        final updatedSpec = ModelSpecResolver.instance.spec(
          liveSettings.getProviderConfig(ctx.providerKey),
          ctx.modelId,
        );
        final window =
            updatedSpec.contextWindow ??
            CompressContextOptions.defaultContextWindowTokens;
        final budget = CompressionInputBudget(window: window, output: output);
        if (!overflow &&
            (ctx.imageContext?.images.isEmpty ?? true) &&
            plainRequestBelowThreshold(
              body,
              budget.input * initial.triggerInputRatio / history.calibration,
            )) {
          history.lastEstimatedTokens = 0;
          if (chatService.contextCompression.noticeFor(id)?.kind ==
              CompressionNoticeKind.nearLimit) {
            chatService.contextCompression.clearNotice(id);
          }
          return null;
        }
        var before = await estimate(body);
        if (cancelled()) return null;
        final opaque = (input as List? ?? const []).whereType<Map>().any(
          (item) => item[nativeCompactionWireKey] == true,
        );
        final nativeEstimate = opaque
            ? await _nativeUsage[id]?.estimate(body, nativeScope)
            : null;
        // Policy can change while a long transcript is being counted.
        final current = await currentConfig();
        allowed =
            current.mode == AutoCompressionMode.auto &&
            current.nativeEnabled == preferences.nativeEnabled;
        if (cancelled() ||
            current.mode == AutoCompressionMode.off ||
            current.nativeEnabled != preferences.nativeEnabled ||
            (current.nativeEnabled &&
                current.mode == AutoCompressionMode.auto &&
                !useNative) ||
            nativeAttempted) {
          return null;
        }
        history.lastEstimatedTokens = ((before ?? 0) / history.calibration)
            .ceil();
        if (opaque) {
          final measured = contextUsage?.snapshot(id);
          // A pre-compaction/stale estimate must not immediately trigger text
          // compression and replace the native result the user just created.
          if (!overflow &&
              nativeEstimate == null &&
              (measured?.state != ContextUsageState.exact ||
                  measured?.revision != chatService.contextRevision(id))) {
            return null;
          }
          before = overflow
              ? math.max(before ?? 0, budget.input)
              : nativeEstimate ?? measured!.usedTokens;
        }
        if (!overflow &&
            (before == null || !budget.shouldTrigger(before, current))) {
          if (chatService.contextCompression.noticeFor(id)?.kind ==
              CompressionNoticeKind.nearLimit) {
            chatService.contextCompression.clearNotice(id);
          }
          return null;
        }
        if (current.mode == AutoCompressionMode.notify) {
          if (!notified) {
            notified = true;
            chatService.contextCompression.showNotice(
              id,
              CompressionNotice(
                CompressionNoticeKind.nearLimit,
                used: before ?? budget.input,
                window: budget.input,
              ),
            );
          }
          return null;
        }
        final compression = chatService.contextCompression;
        final previousTask = compression.taskFor(id);
        final retryReview =
            overflow &&
            previousTask?.phase == CompressionPhase.review &&
            identical(previousTask, automaticReview);
        if (previousTask?.active == true && !retryReview) {
          return null;
        }
        await _checkpointWriters[state.messageId]?.barrier();
        if (cancelled() || !allowed) return null;
        final snapshot = await chatService.loadContextSnapshot(id);
        final source = ContextHistory.throughMessage(snapshot.messages, userId);
        CompressContextOptions optionsFor(int keep) => CompressContextOptions(
          mode: CompressContextLimitMode.keepRecent,
          native: useNative,
          carry: useNative
              ? preferences.nativeCarryOriginals
              : preferences.carryOriginals,
          keepUserMessages: keep,
          regenerateExisting: overflow && !useNative,
        );
        CompressionSelection select(CompressContextOptions options) =>
            selectCompressionHistory(
              source,
              snapshot.operations,
              options,
              protectedMessageId: userId,
              effectiveMessageIds: allowedMessageIds,
            );

        final metadata = ContextHistory.project(
          source.map(ContextMessageMetadata.fromMessage).toList(),
          snapshot.operations,
        ).where((m) => allowedMessageIds.contains(m.id)).toList();
        var options = optionsFor(
          overflow && !useNative
              ? 1
              : quickCompressionKeep(metadata, preferences.keepRecentUserTurns),
        );
        var selection = select(options);
        if (selection.missingOriginals) {
          if (!notified) {
            notified = true;
            viewModel.onError?.call('native_compaction_originals_unavailable');
          }
          return null;
        }
        if (selection.covered.isEmpty || selection.needsRegeneration) {
          return null;
        }
        final fingerprint = ContextHistory.fingerprint(
          source,
          snapshot.operations,
        );
        if (!attempted.add((fingerprint, overflow))) return null;
        nativeAttempted = useNative;
        var excluded = selection.covered.map((m) => m.id).toSet();
        List<ChatMessage> candidateHistory(ContextOperation candidate) =>
            ContextHistory.resolve(source, [...snapshot.operations, candidate])
                .where(
                  (message) =>
                      allowedMessageIds.contains(message.id) ||
                      message.id == candidate.summaryMessageId ||
                      message.id.startsWith('$carriedPrefix${candidate.id}:') ||
                      message.id.startsWith(
                        '$carriedReplyPrefix${candidate.id}:',
                      ),
                )
                .toList();
        Future<List<Map<String, dynamic>>> rebuild(
          ContextOperation candidate,
        ) async {
          final messages = candidateHistory(candidate);
          final preview = await messageGenerationService.previewContextAssembly(
            conversationId: id,
            providerKey: ctx.providerKey,
            modelId: ctx.modelId,
            assistantId: assistantId,
            messagesOverride: messages,
          );
          return preview.apiMessages;
        }

        Future<int?> estimateFixed() async {
          final empty = ContextOperation(
            id: 'planning',
            kind: ContextOperationKind.compress,
            anchorGroupId: ContextHistory.group(selection.covered.last),
            appliedAfterGroupId: ContextHistory.group(source.last),
            sourceGroups: selection.covered.map(ContextHistory.group).toList(),
            dependencies: selection.dependencies,
            createdAt: DateTime.now(),
            compressionDetails: const {'envelope': 'history-v1'},
          );
          try {
            return await estimate(
              project(await rebuild(empty)),
              excluded: excluded,
            );
          } catch (_) {
            return null;
          }
        }

        List<Map<String, dynamic>>? replacement;
        try {
          int? summaryTokens;
          int? carryBudgetTokens;
          {
            var fixed = await estimateFixed();
            if (!useNative &&
                options.keepUserMessages! > 1 &&
                fixed != null &&
                fixed > budget.target(preferences)) {
              final retainedChars = selection.retained.fold<int>(
                0,
                (n, m) => n + m.content.length,
              );
              final shorter = optionsFor(
                quickCompressionKeep(
                  metadata,
                  options.keepUserMessages!,
                  characterBudget: math.max(
                    0,
                    retainedChars - (fixed - budget.target(preferences)) * 4,
                  ),
                ),
              );
              final expanded = select(shorter);
              if (expanded.covered.isNotEmpty &&
                  !expanded.missingOriginals &&
                  !expanded.needsRegeneration) {
                options = shorter;
                selection = expanded;
                excluded = selection.covered.map((m) => m.id).toSet();
                fixed = await estimateFixed();
              }
            }
            if (fixed != null) {
              final goal = budget.target(preferences) - fixed;
              final space = useNative || goal >= 128
                  ? goal
                  : budget.input - fixed;
              carryBudgetTokens = useNative
                  ? space.clamp(0, 64000)
                  : math.max(0, space - 128);
              if (!useNative && space > 0) {
                summaryTokens = math.max(128, space);
              }
            }
          }
          if (cancelled() || !allowed) return null;
          final request = await viewModel.buildCompressionRequest(
            id,
            options: options,
            automatic: true,
            beforeMessageId: userId,
            effectiveMessageIds: Set.unmodifiable(allowedMessageIds),
            // Reference choices apply at the start of each text compression.
            configOverride: useNative
                ? preferences
                : preferences.withOverrides({
                    'includeReference': current.includeReference,
                    'includeInstructionInjections':
                        current.includeInstructionInjections,
                    'summaryInWorldBookScan': current.summaryInWorldBookScan,
                  }),
            carryBudgetTokens: carryBudgetTokens,
            summaryTokenBudget: summaryTokens,
            activeGeneration: ctx,
            isCancelled: () => cancelled() || !allowed,
            acceptCandidate: (candidate) async {
              final next = await rebuild(candidate);
              if (useNative) {
                // Validate the wire projection before committing the operation.
                // Only the provider can measure the resulting opaque window.
                validateNativeCompactionScope(next, ctx.config);
                project(next);
                replacement = next;
                return true;
              }
              final prior = before;
              final after = await estimate(project(next), excluded: excluded);
              final accepted = prior == null || after == null || after < prior;
              if (accepted) replacement = next;
              return accepted;
            },
          );
          if (retryReview) {
            if (!identical(compression.taskFor(id), previousTask) ||
                previousTask?.phase != CompressionPhase.review) {
              return null;
            }
            await compression.cancel(id);
          }
          if (cancelled() || !allowed) return null;
          final task = await compression.runAtSafePoint(id, request);
          automaticReview = task.phase == CompressionPhase.review ? task : null;
          if (cancelled() ||
              !allowed ||
              task.phase != CompressionPhase.completed) {
            return null;
          }
          ctx.imageContext?.compressedOwners.addAll(excluded);
          allowedMessageIds.add(task.candidate!.summaryMessageId);
          for (final item
              in task.candidate!.carried?.items ?? <CarriedOriginal>[]) {
            allowedMessageIds.add(
              '$carriedPrefix${task.id}:${item.sourceMessageId}',
            );
          }
          // Publish activation for the accepted projection at the real request
          // boundary. Candidate/reference previews above remain read-only.
          try {
            await messageGenerationService.prepareCompressedContext(
              conversationId: id,
              providerKey: ctx.providerKey,
              modelId: ctx.modelId,
              assistantId: assistantId,
              messagesOverride: candidateHistory(task.candidate!),
            );
          } catch (error) {
            debugPrint('[Compression activation] $error');
          }
          return replacement;
        } catch (error) {
          // Estimated capacity is not a server rejection. A failed optional
          // compaction never blocks the original normal request.
          debugPrint('[AutomaticCompression] $error');
          return null;
        }
      },
    );
    final canRead =
        preferences.replaceConsumedTools &&
        ctx.onToolCall != null &&
        spec.abilities.contains(ModelAbility.tool) &&
        ctx.toolDefs.any(
          (tool) =>
              (tool['function'] as Map?)?['name'] != 'view_image' ||
              ViewImageTool.supportsFiles(tool),
        );
    if (canRead) {
      final reader = ChatContextReader(() async {
        if (cancelled() ||
            !(await chatService.compressionConfig(
              id,
              liveSettings.compressionDefaults,
            )).replaceConsumedTools) {
          return [];
        }
        await _checkpointWriters[state.messageId]?.barrier();
        final snapshot = await chatService.loadContextSnapshot(id);
        final allowed = ContextHistory.throughMessage(
          snapshot.messages,
          state.messageId,
        ).map((m) => m.id).toSet();
        return ContextHistory.resolve(
          snapshot.messages,
          snapshot.operations.where((op) => !op.isCompression).toList(),
        ).where((m) => allowed.contains(m.id)).toList();
      });
      _contextReaders[state.messageId] = reader;
      history.referenceResults = reader.replacements;
    }
    liveSettings.addListener(settingsChanged);
    revision.addListener(settingsChanged);
    history.onDispose = () {
      if (disposed) return;
      disposed = true;
      liveSettings.removeListener(settingsChanged);
      revision.removeListener(settingsChanged);
      if (chatService.contextCompression.taskFor(id)?.automatic == true) {
        unawaited(chatService.contextCompression.cancel(id));
      }
    };
    _historyContexts[state.messageId] = history;
    return history;
  }

  /// Execute generation with the given context.
  Future<void> _executeGeneration(stream_ctrl.GenerationContext ctx) async {
    if (_generationBlocked || isStopping(ctx.assistantMessage.conversationId)) {
      return;
    }
    final profileOwner = ctx.assistant;
    final profileAssistants =
        profileOwner?.canUseUserProfile == true &&
            !ctx.settings.legacyMemoryMode
        ? contextProvider.read<AssistantProvider>()
        : null;
    final toolEvents = chatService.getToolEventsForMessage(
      ctx.assistantMessage,
    );
    // Background sends may never have rendered their placeholder. Restore the
    // seed before ingesting events so a later first UI restore cannot replace
    // live reasoning segments still owned by this generation's id map.
    streamController.restoreMessageUiState(
      ctx.assistantMessage,
      getToolEventsFromDb: (_) => toolEvents,
    );
    final state = stream_ctrl.StreamingState(
      ctx,
      responsesTurnPrefix: chatService.getProviderArtifactForMessage(
        ctx.assistantMessage,
        responsesTurnArtifactKind,
      ),
      claudeTurnPrefix:
          ctx.providerKey == ctx.assistantMessage.providerId &&
              ctx.modelId == ctx.assistantMessage.modelId
          ? chatService.getProviderArtifactForMessage(
              ctx.assistantMessage,
              claudeTurnArtifactKind,
            )
          : null,
    );
    _streamingStates[state.messageId] = state;
    final assistant = ctx.assistant;
    final conversationId = state.conversationId;
    final existingSplit = streamController.getContentSplitData(state.messageId);
    if (existingSplit != null) {
      state.contentSplitOffsets = List<int>.of(existingSplit.offsets);
      state.reasoningCountAtSplit = List<int>.of(existingSplit.reasoningCounts);
      state.toolCountAtSplit = List<int>.of(existingSplit.toolCounts);
    }
    // Mark this message as actively streaming to suppress UI rebuilds
    streamController.markStreamingStarted(state.messageId);
    _activeAssistantMessages.put(state.ctx.assistantMessage);
    _streamingToolEvents[state.messageId] = StreamingToolEvents(toolEvents);
    _checkpointWriters[state.messageId] =
        LatestWinsCheckpointWriter<_StreamingCheckpoint>(
          write: (checkpoint) => chatService.updateStreamingCheckpointSilent(
            checkpoint.message,
            checkpoint.toolEvents,
            generationRunId: checkpoint.generationRunId,
            checkpointSeq: checkpoint.checkpointSeq,
          ),
          onError: (error, stackTrace) {
            debugPrint('[StreamingCheckpoint] write failed: $error');
            debugPrint('$stackTrace');
          },
        );

    final subtask = subagents.job(conversationId);
    final control =
        assistant?.localToolIds.contains(AppControlService.toolName) == true
        ? AppControlService(
            read: contextProvider.read,
            assistantId: assistant!.id,
            conversationId: conversationId,
          )
        : null;
    if (control != null || subtask != null) {
      state.appControlDeclarations = RequestToolDeclarations(
        appControlTargets: control?.schedulingNames,
        prepareRound: subtask == null
            ? null
            : (body) => subtask.budget.prepare(body, ctx.config),
      );
    }
    final toolHandler = ctx.onToolCall;
    final onToolCall = toolHandler == null
        ? null
        : (String name, Map<String, dynamic> args, {String? toolCallId}) async {
            // Also gate execution if a provider ignores the missing tools.
            if (subtask?.limited == true) {
              return 'Not run: the subtask request limit was reached.';
            }
            // Provider tool execution can run ahead of the UI chunk drain.
            subtask?.budget.hasToolActivity = true;
            _background.update(
              _backgroundTaskId(ctx),
              phase: BackgroundTaskPhase.tool,
              tokens: state.totalTokens,
              toolName: name,
            );
            VoidCallback? stopWatching;
            if (name == 'shell' &&
                toolCallId != null &&
                _background.continuedProcessingEnabled &&
                contextProvider.mounted) {
              final registry = contextProvider.read<ToolRunRegistry?>();
              if (registry != null) {
                stopWatching = _background.watchShell(
                  registry,
                  conversationId,
                  toolCallId,
                  _backgroundTaskId(ctx),
                );
              }
            }
            try {
              if (!ctx.streamOutput) {
                await _checkpointWriters[state.messageId]?.barrier();
                ToolCallCancellation.current?.throwIfCancelled();
              }
              final owner = chatService.getConversation(conversationId);
              if (name == Delegation.name) {
                ToolCallCancellation.current?.throwIfCancelled();
                if (!contextProvider.mounted) {
                  throw StateError('context_changed');
                }
                final target = assistant == null
                    ? null
                    : contextProvider.read<AssistantProvider>().getById(
                        assistant.id,
                      );
                final declarations = RequestToolDeclarations.current;
                if (owner == null ||
                    owner.subagent != null ||
                    target?.delegationEnabled != true ||
                    (declarations != null &&
                        declarations.advertisedName(name) == null) ||
                    !ctx.toolDefs.any(
                      (t) => t['function']['name'] == Delegation.name,
                    )) {
                  return 'Delegation is disabled for this conversation.';
                }
                try {
                  return await subagents.delegate(
                    parent: owner,
                    message: state.messageId,
                    parentGroup: ctx.assistantMessage.groupId,
                    unattended: ctx.scheduled,
                    call: toolCallId ?? const Uuid().v4(),
                    assistant: target!,
                    model: (providerKey: ctx.providerKey, modelId: ctx.modelId),
                    offeredModels: ctx.delegationModels,
                    arguments: args,
                  );
                } on FormatException catch (e) {
                  return jsonEncode({
                    'error': 'invalid_arguments',
                    'message': e.message,
                  });
                } on StateError catch (e) {
                  return jsonEncode({
                    'error': 'delegation_unavailable',
                    'message': e.message,
                  });
                }
              }

              if (name == 'read_chat_context') {
                final reader = _contextReaders[state.messageId];
                return reader == null
                    ? 'Context recall is unavailable.'
                    : await reader.read(
                        (args['source_id'] ?? '').toString(),
                        args['offset'] is int ? args['offset'] as int : 0,
                      );
              }
              Future<Object?> executeTool() async =>
                  toolHandler(name, args, toolCallId: toolCallId);
              final raw = subtask == null
                  ? await executeTool()
                  : await subagents.runTool(
                      subtask,
                      name,
                      executeTool,
                      arguments: args,
                      callId: toolCallId,
                    );
              if (name == AppControlService.toolName &&
                  toolCallId != null &&
                  raw is ClientToolResult &&
                  raw.metadata?['appControl']?['status'] == 'done' &&
                  raw.metadata?['appControl']?['read'] == false) {
                _retainAppControlWrite(state, toolCallId, args, raw);
              }
              return raw;
            } finally {
              stopWatching?.call();
              _scheduleBackgroundGenerationUpdate(state);
            }
          };
    try {
      await _startBackgroundGeneration(ctx);
      if (!_activeAssistantMessages.isActive(ctx.assistantMessage)) {
        await _background.finish(
          _backgroundTaskId(ctx),
          BackgroundTaskOutcome.cancelled,
        );
        return;
      }
      if (state.stopRequested || isStopping(conversationId)) return;
      final runId = ctx.generationRunId;
      if (runId != null) {
        final cursor = _generationCheckpointCursors[state.messageId];
        if (cursor == null) {
          throw StateError('generation_run_cursor_missing');
        }
        await cursor.advance(chatService, GenerationRunState.requesting);
        if (state.stopRequested || isStopping(conversationId)) return;
      }
      final previousSub = _conversationStreams.remove(conversationId);
      if (previousSub != null) {
        ChatApiService.cancelRequest(conversationId);
        await _cancelSubscriptionWithTimeout(previousSub);
      }

      state.requestStartedAt = DateTime.now();
      final historyContext = await _historyContext(ctx, state);
      if (isStopping(conversationId) ||
          !identical(_streamingStates[state.messageId], state) ||
          !_activeAssistantMessages.isActive(ctx.assistantMessage)) {
        if (identical(_historyContexts[state.messageId], historyContext)) {
          _historyContexts.remove(state.messageId);
        }
        historyContext?.dispose();
        return;
      }
      // Tool continuations and retries reuse the original request. Stop this
      // generation if its assistant loses access to the profile it could send.
      if (profileAssistants != null && profileOwner != null) {
        bool accessRevoked() =>
            profileAssistants.getById(profileOwner.id)?.canUseUserProfile !=
            true;
        if (accessRevoked()) {
          await cancelStreamingById(conversationId);
          return;
        }
        void onAssistantChanged() {
          if (accessRevoked()) unawaited(cancelStreamingById(conversationId));
        }

        profileAssistants.addListener(onAssistantChanged);
        state.stopWatchingProfileAccess = () =>
            profileAssistants.removeListener(onAssistantChanged);
      }
      final providerStream = ChatApiService.sendMessageStream(
        toolDeclarations: state.appControlDeclarations,
        historyContext: historyContext,
        attribution: UsageAttribution(
          subtask != null
              ? UsagePurpose.subagent
              : ctx.scheduled
              ? UsagePurpose.scheduled
              : UsagePurpose.chat,
          conversationId:
              subtask?.child.subagent?['parent'] as String? ?? conversationId,
          assistantId: assistant?.id,
          messageId: state.messageId,
        ),
        imageContext: ctx.imageContext,
        config: ctx.config,
        modelId: ctx.modelId,
        messages: ctx.apiMessages,
        userImagePaths: ctx.userImagePaths,
        reasoning: selectReasoningRequest(
          settings: ctx.settings,
          config: ctx.config,
          modelId: ctx.modelId,
          assistant: assistant,
        ),
        temperature: assistant?.temperature,
        topP: assistant?.topP,
        maxTokens: assistant?.maxTokens,
        tools: _contextReaders.containsKey(state.messageId)
            ? [...ctx.toolDefs, readChatContextDefinition]
            : ctx.toolDefs.isEmpty
            ? null
            : ctx.toolDefs,
        onToolCall: onToolCall,
        extraHeaders: ctx.extraHeaders,
        extraBody: ctx.extraBody,
        serviceTier: ctx.serviceTier,
        stream: ctx.streamOutput,
        requestId: conversationId,
        conversationId: conversationId,
        ocrActive: ctx.ocrActive,
        parseMarkdownImageLinks: ctx.settings.sendMarkdownImageLinksAsImages,
        onRequestDispatched: () {
          subtask?.beforeRequest();
          state.recordRequestDispatch();
          _scheduleStreamingCheckpoint(state);
        },
      );

      final stream = materializeChatImages(
        providerStream,
        onStored: (image, uri) async {
          // Progress frames can be replaced before the next checkpoint. Let the
          // existing attachment GC reclaim only frames no conversation retains.
          try {
            await chatService.chatRepositoryOrNull?.registerAsset(
              id: 'asset_${image.hash}',
              contentHash: image.hash,
              path: uri,
              byteSize: image.size,
            );
          } catch (error) {
            // The published image is usable. Its normal message attachment
            // synchronization can retry registration after the checkpoint.
            debugPrint('Could not register streamed image: $error');
          }
        },
      );

      if (!ctx.streamOutput) {
        // HTTP JSON responses still emit tool rounds. Consume them as they
        // arrive so a paused tool has a durable transcript before it resumes.
        await for (final chunk in stream) {
          state.recordStreamArrival(chunk);
          await _handleStreamChunk(chunk, state);
          if (state.stopRequested) return;
        }
        await _handleStreamDone(state);
        return;
      }

      final sub = listenSequentiallyToStream<StreamChunk>(
        stream: stream,
        onReceived: state.recordStreamArrival,
        onData: (chunk) => _handleStreamChunk(chunk, state),
        onError: (error, stackTrace) => _handleStreamError(error, state),
        onDone: () => _handleStreamDone(state),
      );
      _conversationStreams[conversationId] = sub;
    } catch (e) {
      await _handleStreamError(e, state);
    }
  }

  // ============================================================================
  // Stream Chunk Handlers
  // ============================================================================

  /// Dispatch stream chunk to appropriate handler.
  Future<void> _handleStreamChunk(
    StreamChunk chunk,
    stream_ctrl.StreamingState state,
  ) async {
    if (state.stopRequested ||
        state.terminalPersisted ||
        isStopping(state.conversationId)) {
      return;
    }
    if (chunk is RetryPending) {
      _setRetryStatus(state, chunk);
    } else {
      _setRetryStatus(state, null);
    }
    if (chunk is! RetryPending && chunk is! RetryAttemptStart) {
      final cursor = _generationCheckpointCursors[state.messageId];
      if (cursor != null && cursor.state == GenerationRunState.requesting) {
        await cursor.advance(chatService, GenerationRunState.streaming);
        if (state.stopRequested || isStopping(state.conversationId)) return;
      }
    }
    if (chunk is Usage) {
      _historyContexts[state.messageId]?.recordUsage(chunk.usage);
    }
    if (chunk is ToolCallResult &&
        chunk.metadata?['appControl']?['status'] == 'done' &&
        state.appControlDeclarations?.amendedToolResults.containsKey(
              chunk.id,
            ) ==
            true) {
      return;
    }
    if (chunk is! Usage) state.handleChunk(chunk);
    switch (chunk) {
      case RetryPending() || RetryAttemptStart():
        break;
      case TextDelta(:final text):
        subagents.job(state.conversationId)?.noteReply(text);
        _handleContentChunk(state, text);
        _scheduleStreamingCheckpoint(state);
      case ReasoningStart(:final id):
        subagents.job(state.conversationId)?.noteThinking();
        streamController.handleReasoningStart(id, state);
        _publishAssistantParts(state);
        _scheduleStreamingCheckpoint(state);
      case ReasoningEnd(:final id):
        streamController.handleReasoningEnd(id, state);
        _publishAssistantParts(state);
        _scheduleStreamingCheckpoint(state);
      case ReasoningDelta(:final id, :final text, :final details):
        if (details != null) {
          streamController.setReasoningDetails(state.messageId, details);
        }
        if (text.isNotEmpty && state.ctx.supportsReasoning) {
          subagents.job(state.conversationId)?.noteThinking();
          await _handleReasoningChunk(id, text, state);
        }
        _scheduleStreamingCheckpoint(state);
      case ToolCallStart(:final id, :final toolName):
        if (toolName.isNotEmpty) state.pendingToolNames[id] = toolName;
        _handleToolCallsChunk(chunk, state);
        _scheduleStreamingCheckpoint(state);
      case ToolCallDelta(:final id, :final toolNameDelta):
        if (toolNameDelta.isNotEmpty) {
          state.pendingToolNames[id] =
              '${state.pendingToolNames[id] ?? ''}$toolNameDelta';
        }
        streamController.handleToolCallDelta(id, state);
      case ToolCallEnd():
        _handleToolCallsChunk(chunk, state);
        _scheduleStreamingCheckpoint(state);
      case AssistantRoundEnd():
        streamController.finishReasoningIfNeeded(state.messageId);
        state.reasoningById.clear();
        streamController.reasoningDetails.remove(state.messageId);
        _publishAssistantParts(state);
        _scheduleStreamingCheckpoint(state);
      case ServerToolStart(:final id, :final toolName):
        if (toolName.isNotEmpty) state.pendingToolNames[id] = toolName;
        _handleToolCallsChunk(chunk, state);
        _scheduleStreamingCheckpoint(state);
      case ServerToolEnd() || ToolCallResult() || Annotations():
        await _handleToolResultsChunk(chunk, state);
        _scheduleStreamingCheckpoint(state);
      case Usage():
        _scheduleStreamingCheckpoint(state);
      case ProviderArtifact():
        await _persistProviderArtifact(state, chunk);
      case Finish():
        await _handleStreamFinish(state);
      case ImageStart() ||
          ImageDelta() ||
          ImageSnapshot() ||
          ImageEnd() ||
          GeneratedFile():
        _publishAssistantParts(state);
        _scheduleStreamingCheckpoint(state);
      case TextStart() ||
          TextEnd() ||
          ServerToolInputDelta() ||
          ServerToolInputEnd():
        break;
    }
  }

  Future<void> _persistProviderArtifact(
    stream_ctrl.StreamingState state,
    ProviderArtifact artifact,
  ) => chatService.setProviderArtifact(
    state.messageId,
    artifact.kind,
    switch (artifact.kind) {
      responsesTurnArtifactKind => appendResponsesTurn(
        state.responsesTurnPrefix,
        artifact.payload,
      ),
      claudeTurnArtifactKind => appendClaudeTurn(
        state.claudeTurnPrefix,
        artifact.payload,
      ),
      _ => artifact.payload,
    },
  );

  /// Handle reasoning chunk from stream.
  Future<void> _handleReasoningChunk(
    String id,
    String reasoning,
    stream_ctrl.StreamingState state,
  ) async {
    await streamController.handleReasoningChunk(reasoning, state, id: id);
    _publishAssistantParts(state);
  }

  /// Handle tool calls chunk from stream.
  void _handleToolCallsChunk(
    StreamChunk chunk,
    stream_ctrl.StreamingState state,
  ) {
    streamController.handleToolCallsChunk(
      chunk,
      state,
      recordCall: (event) {
        _eventsFor(state.messageId).start(event);
        final name = event['name'] as String;
        if (name.isNotEmpty) {
          subagents
              .job(state.conversationId)
              ?.noteTool(
                name,
                event['arguments'] as Map<String, dynamic>,
                id: event['id'] as String,
              );
        }
      },
    );
    // A tool can ask before its call reaches the event overlay.
    _syncPendingApprovals();
    _publishAssistantParts(state);
  }

  /// Handle tool results chunk from stream.
  Future<void> _handleToolResultsChunk(
    StreamChunk chunk,
    stream_ctrl.StreamingState state,
  ) async {
    await streamController.handleToolResultsChunk(
      chunk,
      state,
      upsertToolEventInDb:
          (
            String messageId, {
            required String id,
            required String name,
            required Map<String, dynamic> arguments,
            String? content,
            Map<String, dynamic>? metadata,
          }) async {
            _eventsFor(messageId).complete({
              'id': id,
              'name': name,
              'arguments': arguments,
              'content': content,
              if (metadata != null && metadata.isNotEmpty) 'metadata': metadata,
            });
            final job = subagents.job(state.conversationId);
            if (job != null && name.isNotEmpty && chunk is! Annotations) {
              job.budget.recordResult(name, arguments, metadata: metadata);
              if (chunk is ServerToolEnd) job.noteTool(name, arguments, id: id);
            }
          },
    );
    _publishAssistantParts(state);
  }

  void _publishAssistantParts(stream_ctrl.StreamingState state) {
    if (!state.ctx.streamOutput || state.finishHandled) return;
    streamController.streamingContentNotifier.getNotifier(state.messageId);
    streamController.schedulePartsUpdate(
      state.messageId,
      state.conversationId,
      contentBuilder: () => _transformAssistantContent(state),
      partsBuilder: (visibleText) =>
          _assistantPartsForState(state, visibleText: visibleText),
      totalTokens: state.totalTokens,
    );
  }

  /// Handle content chunk from stream (non-done).
  void _handleContentChunk(
    stream_ctrl.StreamingState state,
    String chunkContent,
  ) {
    // Fast bail-out: if _finishStreaming already ran, don't touch state at all.
    if (state.finishHandled) return;

    final messageId = state.messageId;
    final conversationId = state.conversationId;

    // End reasoning when content starts
    if (state.ctx.streamOutput && chunkContent.isNotEmpty) {
      streamController.finishReasoningIfNeeded(messageId);
    }

    _scheduleBackgroundGenerationUpdate(state);

    // Re-check before scheduling timer — timer creation after _finishStreaming
    // would create a new timer that periodically overwrites _messages[index]
    // with stale partial content.
    if (state.finishHandled) return;

    // Schedule throttled UI update via StreamController
    if (state.ctx.streamOutput) {
      streamController.scheduleThrottledUpdate(
        messageId,
        conversationId,
        () => _transformAssistantContent(state),
        partsBuilder: (visibleText) =>
            _assistantPartsForState(state, visibleText: visibleText),
        totalTokens: state.totalTokens,
        promptTokens: state.totalUsage?.promptTokens,
        completionTokens: state.totalUsage?.completionTokens,
        cachedTokens: state.totalUsage?.cachedTokens,
        durationMs: state.durationMs,
        updateMessageInList: (id, content, tokens) {
          if (chatController.currentConversation?.id == conversationId) {
            onContentUpdated?.call(id, content, tokens);
          }
        },
      );
    }
  }

  /// Handle stream finish (isDone == true).
  Future<void> _handleStreamFinish(stream_ctrl.StreamingState state) async {
    final messageId = state.messageId;
    final conversationId = state.conversationId;
    final subscription = _conversationStreams[conversationId];
    if (!state.ctx.streamOutput) {
      // A resumed reply also owns the reasoning from its earlier rounds.
      state.bufferedReasoning = state.partsHandler.parts
          .whereType<ReasoningPart>()
          .map((part) => part.text)
          .join();
    }
    final autoCollapseThinking =
        (!state.ctx.streamOutput && state.bufferedReasoning.isNotEmpty)
        ? contextProvider.read<SettingsProvider>().autoCollapseThinking
        : null;

    // Don't finish if tools are still loading
    final hasLoadingTool =
        (streamController.toolParts[messageId]?.any((p) => p.loading) ?? false);
    if (hasLoadingTool) {
      return;
    }
    onFileProcessingFinished?.call(messageId);

    // Materialize buffered reasoning before the final checkpoint.
    if (!state.ctx.streamOutput && state.bufferedReasoning.isNotEmpty) {
      final now = DateTime.now();
      final startAt = state.reasoningStartAt ?? now;
      streamController.reasoning[messageId] = stream_ctrl.ReasoningData()
        ..text = state.bufferedReasoning
        ..startAt = startAt
        ..finishedAt = now
        ..expanded = !(autoCollapseThinking ?? false);
    }

    await _finishStreaming(state);

    // Notify for background notification if needed
    if (!state.finishHandled) {
      onStreamFinished?.call(conversationId);
    }

    // This finish handler runs inside the sequential drain, so awaiting the
    // barrier cancel here would wait on this very drain and never complete.
    // The source stream is finishing on its own. A newer request may already
    // have installed its own subscription while this finish was awaiting.
    if (identical(_conversationStreams[conversationId], subscription)) {
      _conversationStreams.remove(conversationId);
    }
  }

  /// Finish streaming and persist final state.
  Future<void> _finishStreaming(
    stream_ctrl.StreamingState state, {
    bool generateTitle = true,
  }) => _runTerminalOperation(state.messageId, () async {
    state.finishRequestTiming();
    final messageId = state.messageId;
    final conversationId = state.conversationId;

    // Mark streaming as ended to allow UI rebuilds again
    streamController.markStreamingEnded(messageId);

    // Let the smoothing buffer catch up first: cleanupTimers publishes the
    // whole remaining backlog at once, which a bottom-pinned timeline shows as
    // a single large jump just before the reply ends.
    await streamController.drainSmoothStream(messageId);

    // Clean up stream throttle timer and flush final content
    streamController.cleanupTimers(messageId);

    final shouldGenerateTitle =
        generateTitle && state.ctx.generateTitleOnFinish && !state.titleQueued;
    if (state.finishHandled) {
      if (shouldGenerateTitle) {
        state.titleQueued = true;
        onMaybeGenerateTitle?.call(conversationId);
      }
      return;
    }
    state.finishHandled = true;
    if (shouldGenerateTitle) {
      state.titleQueued = true;
    }
    streamController.finishReasoningIfNeeded(messageId);

    // Replace extremely long inline base64 images with local files to avoid jank
    final processedContent = _transformAssistantContent(state);

    // Compute final duration
    final finalDurationMs = state.durationMs;
    final finalPromptTokens = state.totalUsage?.promptTokens;
    final finalCompletionTokens = state.totalUsage?.completionTokens;
    final finalCachedTokens = state.totalUsage?.cachedTokens;
    final finalReasoningTokens = state.totalUsage?.reasoningTokens;
    final finalCacheWriteTokens = state.totalUsage?.cacheWriteTokens;

    // Flush final content to the streaming notifier before async operations.
    // This ensures any intermediate rebuild (e.g., from isProcessingFiles change
    // or onDone firing concurrently) still shows the correct content via the
    // notifier-based streaming path.
    final assistantParts = await _sanitizeAssistantImageParts(
      _assistantPartsForState(state),
    );
    streamController.streamingContentNotifier.updateContent(
      messageId,
      processedContent,
      state.totalTokens,
      parts: assistantParts,
      promptTokens: finalPromptTokens,
      completionTokens: finalCompletionTokens,
      cachedTokens: finalCachedTokens,
      durationMs: finalDurationMs,
    );

    final finalizedMessage = _streamingMessageSnapshot(state).copyWith(
      parts: assistantParts,
      totalTokens: state.totalTokens,
      isStreaming: false,
      promptTokens: finalPromptTokens,
      completionTokens: finalCompletionTokens,
      cachedTokens: finalCachedTokens,
      reasoningTokens: finalReasoningTokens,
      cacheWriteTokens: finalCacheWriteTokens,
      durationMs: finalDurationMs,
    );
    try {
      await _finalizeStreamingCheckpoint(
        finalizedMessage,
        terminalState: GenerationRunState.completed,
      );
      state.terminalPersisted = true;
      final usage = state.usage;
      final usageService = contextUsage;
      if (usage != null && usageService != null) {
        final assistant = state.ctx.assistant;
        final overrides = customBody(
          state.ctx.config,
          state.ctx.modelId,
          assistantBody: state.ctx.extraBody,
        );
        // A caller-supplied transcript or server-side continuation can cover a
        // different window from the locally assembled conversation.
        final replacesHistory = const {
          'messages',
          'input',
          'contents',
          'previous_response_id',
          'conversation',
          'cachedContent',
        }.any(overrides.containsKey);
        // The context preview must see the complete persisted reply before it
        // can mark the end of the history covered by this usage.
        unawaited(
          usageService.recordUsage(
            conversationId: conversationId,
            providerKey: state.ctx.providerKey,
            modelId: state.ctx.modelId,
            assistantId: assistant is Assistant ? assistant.id : null,
            usage: usage,
            assistantMessage: finalizedMessage,
            requestConfiguration:
                replacesHistory ||
                    (_historyContexts[messageId]?.changedHistory ?? false) ||
                    finalizedMessage.content != state.fullContentRaw
                ? null
                : state.ctx.contextUsageConfiguration,
            requestRevision: state.ctx.contextUsageRevision,
            sentInput: ContextSentInput.fromRequest(
              messages: state.ctx.apiMessages,
              tools: state.ctx.toolDefs,
              imageContext: state.ctx.imageContext,
            ),
          ),
        );
      }

      state.ctx.settings.refreshBalanceAfterReply(state.ctx.providerKey);

      if (chatService.getConversation(conversationId)?.subagent == null) {
        await onAssistantMessageFinished?.call(finalizedMessage);

        if (shouldGenerateTitle) {
          onMaybeGenerateTitle?.call(conversationId);
        }

        // Trigger summary generation check (actual logic in HomeViewModel)
        onMaybeGenerateSummary?.call(conversationId);

        // Trigger follow-up suggestions after the final assistant reply is stored.
        onMaybeGenerateSuggestions?.call(conversationId);
      }
    } finally {
      // A failed completion write goes through _handleStreamError next. Keep
      // its resources until that failure result has also been persisted.
      if (state.terminalPersisted) {
        try {
          await _background.finish(
            _backgroundTaskId(state.ctx),
            BackgroundTaskOutcome.completed,
            replyPreview: ThinkingTagParser.parseWithRanges(
              finalizedMessage.content,
            ).visibleContent,
          );
        } finally {
          _clearGenerationRuntimeState(finalizedMessage);
        }
      }
      // UI lifecycle cleanup is independent from terminal persistence success.
      if (chatController.publishTerminalMessage(finalizedMessage)) {
        onMessagesChanged?.call();
      }
      streamController.removeStreamingNotifier(messageId);
      _setConversationLoading(conversationId, false);
      // Terminal widgets are usually taller than the streaming ones; pin
      // once more after isGenerating becomes false so layout-phase follow
      // does not miss that height change.
      onStreamFinished?.call(conversationId);
    }
  });

  /// Handle stream error.
  Future<void> _handleStreamError(
    dynamic e,
    stream_ctrl.StreamingState state,
  ) async {
    if (state.stopRequested || state.terminalPersisted) return;
    _setRetryStatus(state, null);
    final messageId = state.messageId;
    final conversationId = state.conversationId;
    if (subagents.job(conversationId)?.limited == true &&
        !state.finishHandled) {
      // The error path closes the source without invoking onDone. Never
      // detach a newer generation if a follow-up started during persistence.
      final subscription = _conversationStreams[conversationId];
      try {
        await _finishStreaming(state, generateTitle: false);
        return;
      } catch (failure) {
        // As with a normal finish, a rejected terminal write must still
        // settle the run and release the parent's waiter via the error path.
        if (state.terminalPersisted) rethrow;
        e = failure;
      } finally {
        if (identical(_conversationStreams[conversationId], subscription)) {
          _conversationStreams.remove(conversationId);
        }
      }
    }
    if (isCancelledGenerationError(
      e,
      requestCancelled: isStopping(conversationId),
    )) {
      return;
    }
    await _runTerminalOperation(messageId, () => _persistStreamError(e, state));
  }

  Future<void> _persistStreamError(
    dynamic e,
    stream_ctrl.StreamingState state,
  ) async {
    final messageId = state.messageId;
    final conversationId = state.conversationId;
    unawaited(subagents.stopParent(conversationId, messages: {messageId}));
    final subscription = _conversationStreams[conversationId];
    state.finishRequestTiming();
    state.finishHandled = true;
    _withdrawPendingInteractions(conversationId);
    final oauthFailure =
        e is ProviderOAuthException &&
        e.kind == ProviderOAuthFailure.loginRequired;
    final truncation =
        e is ResponseIncompleteException && e.reason == 'max_output_tokens'
        ? ResponseTruncationPart(
            inputTokens: e.inputTokens,
            contextWindow: ModelSpecResolver.instance
                .spec(state.ctx.config, state.ctx.modelId)
                .contextWindow,
            hadImages: (state.ctx.imageContext?.lastRequestImageCount ?? 0) > 0,
          )
        : null;
    final quotaFailure = quotaFailurePart(
      e,
      state.ctx.config,
      state.ctx.settings.balanceRefresh.cachedForRequest(
        state.ctx.providerKey,
        state.ctx.config,
      ),
      modelId: state.ctx.modelId,
      assistantHeaders: state.ctx.extraHeaders,
    );
    var errorText = oauthFailure ? '' : e.toString();
    if (e is KeyGroupUnavailable && contextProvider.mounted) {
      final l = AppLocalizations.of(contextProvider)!;
      errorText = l.keyGroupUnavailable(
        e.group.isEmpty ? l.keyGroupDefault : e.group,
      );
    } else if (e is ImageContextBudgetException && contextProvider.mounted) {
      errorText = formatImageContextBudgetError(
        e,
        AppLocalizations.of(contextProvider)!,
      );
    } else if (!oauthFailure && contextProvider.mounted) {
      if (AppLocalizations.of(contextProvider) case final l10n?) {
        errorText = formatImageGenerationError(
          e,
          config: state.ctx.config,
          l10n: l10n,
        );
      }
    }
    final tier = state.ctx.serviceTier;
    final speedL10n = tier != null && contextProvider.mounted
        ? AppLocalizations.of(contextProvider)
        : null;
    if (!oauthFailure &&
        tier != null &&
        tier != 'default' &&
        speedL10n != null) {
      final mode = tier == 'ultrafast' ? 'UltraFast' : 'Fast';
      errorText = '${speedL10n.responseSpeedRequestFailed(mode)}\n\n$errorText';
    }

    // Reset file processing state on error, scoped to this message so a
    // background conversation's indicator survives.
    onFileProcessingFinished?.call(messageId);

    // Mark streaming as ended to allow UI rebuilds again
    streamController.markStreamingEnded(messageId);

    streamController.cleanupTimers(messageId);
    streamController.finishReasoningIfNeeded(messageId);
    final partialContent = state.fullContentRaw.isEmpty
        ? ''
        : _transformAssistantContent(state, state.fullContentRaw);
    subagents.job(conversationId)?.failedWithoutText = partialContent
        .trim()
        .isEmpty;
    final errorParts = await _sanitizeAssistantImageParts(
      quotaFailure != null
          ? [..._assistantPartsForState(state), quotaFailure]
          : truncation != null
          ? [..._assistantPartsForState(state), truncation]
          : assistantPartsForStreamError(
              parts: _assistantPartsForState(state),
              partialContent: partialContent,
              errorText: errorText,
              discardPendingTools: e is ToolCallInterruption,
            ),
    );
    if (oauthFailure) {
      final providerId =
          e.providerId ?? _streamingMessageSnapshot(state).providerId;
      if (providerId != null) {
        errorParts.add(ProviderAuthErrorPart(providerId: providerId));
      }
    }
    final errorMessage = _streamingMessageSnapshot(state).copyWith(
      parts: errorParts,
      totalTokens: state.totalTokens,
      isStreaming: false,
    );
    if (truncation != null && state.usage != null) {
      unawaited(
        contextUsage?.recordUsage(
          conversationId: conversationId,
          providerKey: state.ctx.providerKey,
          modelId: state.ctx.modelId,
          assistantId: state.ctx.assistant?.id,
          usage: state.usage!,
          assistantMessage: errorMessage,
          // Keep the measurement, but a failed or image-free request cannot
          // calibrate the next full-context request.
          requestConfiguration: null,
          requestRevision: state.ctx.contextUsageRevision,
        ),
      );
    }
    try {
      await _finalizeStreamingCheckpoint(
        errorMessage,
        terminalState: GenerationRunState.failed,
        errorCode: oauthFailure
            ? 'oauth_login_required'
            : quotaFailure != null
            ? 'provider_quota_exhausted'
            : truncation != null
            ? 'response_output_limit'
            : 'generation_failed',
      );
      state.terminalPersisted = true;
    } catch (_) {
      if (isStopping(conversationId)) return;
      rethrow;
    } finally {
      if (state.terminalPersisted || !isStopping(conversationId)) {
        await _background.finish(
          _backgroundTaskId(state.ctx),
          BackgroundTaskOutcome.failed,
          resultPersisted: state.terminalPersisted,
        );
        // Stop may have taken ownership of a rolled-back write during native
        // cleanup. Keep its cursor until cancellation commits.
        if (state.terminalPersisted || !isStopping(conversationId)) {
          final hadHistoryContext = _historyContexts.containsKey(messageId);
          _clearGenerationRuntimeState(errorMessage);
          if (chatController.publishTerminalMessage(errorMessage)) {
            onMessagesChanged?.call();
          }
          streamController.removeStreamingNotifier(messageId);
          _setConversationLoading(conversationId, false);
          // The sequential stream drain owns source cancellation after this error
          // handler returns. Re-entering its barrier cancel here would wait on this
          // handler itself and prevent the UI error callback below from firing.
          if (identical(_conversationStreams[conversationId], subscription)) {
            _conversationStreams.remove(conversationId);
          }
          if (quotaFailure != null) {
            state.ctx.settings.refreshBalanceAfterReply(state.ctx.providerKey);
          } else if (!oauthFailure && truncation == null) {
            final limit = reportedContextLimit(errorText);
            if (limit != null && !hadHistoryContext) {
              final ctx = state.ctx;
              final spec = ModelSpecResolver.instance.spec(
                ctx.config,
                ctx.modelId,
              );
              final body = <String, dynamic>{
                'messages': ctx.apiMessages,
                'tools': ctx.toolDefs,
                ...?ctx.extraBody,
              };
              final kind = ProviderConfig.classify(
                ctx.providerKey,
                explicitType: ctx.config.providerType,
              );
              final tokens = await estimateRequestInputAsync(body, kind);
              final output =
                  (ctx.assistant?.maxTokens as int?) ??
                  normalizedRequestOutputReserve(body, spec.maxOutput);
              if (plausibleReportedWindow(limit, tokens + output)) {
                await ctx.settings.rememberContextWindow(
                  ctx.providerKey,
                  ctx.config,
                  ctx.modelId,
                  limit,
                );
              }
            }
            if (isCompressionCapacityError(errorText) &&
                onContextOverflow != null) {
              onContextOverflow!(
                errorMessage,
                errorText,
                _assistantPartsForState(state),
              );
            } else {
              if (chatService.getConversation(conversationId)?.subagent ==
                  null) {
                final ctx = state.ctx;
                final protocol = ctx.config.modelProtocol(ctx.modelId);
                if (e is ProviderHttpException &&
                    ctx.config.supportsChatProtocols &&
                    protocol != null &&
                    viewModel.onProtocolError != null) {
                  viewModel.onProtocolError!(
                    ctx.providerKey,
                    ctx.modelId,
                    protocol,
                    errorText,
                  );
                } else {
                  onStreamError?.call(errorText);
                }
              }
            }
          }
          onStreamFinished?.call(conversationId);
        }
      }
    }
  }

  /// Handle stream done callback.
  Future<void> _handleStreamDone(stream_ctrl.StreamingState state) async {
    if (state.stopRequested || state.terminalPersisted) return;
    state.finishRequestTiming();
    final conversationId = state.conversationId;
    final messageId = state.messageId;
    final subscription = _conversationStreams[conversationId];

    // Reset file processing state on done (just in case), scoped to this
    // message so a background conversation's indicator survives.
    onFileProcessingFinished?.call(messageId);

    // Ensure streaming is marked as ended
    streamController.markStreamingEnded(messageId);

    // Same reason as in _finishStreaming: drain the smoothing buffer through
    // its own tick instead of dumping it into one frame.
    await streamController.drainSmoothStream(messageId);
    if (state.stopRequested || state.terminalPersisted) return;

    streamController.cleanupTimers(messageId);

    // If _finishStreaming is already in-flight (started by _handleStreamFinish),
    // wait for it to complete before removing notifiers or triggering rebuild.
    // This prevents a race where the notifier is removed and a rebuild is
    // triggered while _finishStreaming hasn't yet updated _messages[index].
    final inFlight = _terminalOperations[messageId];
    if (inFlight != null) {
      await inFlight;
    } else if (_loadingConversationIds.contains(conversationId)) {
      await _finishStreaming(
        state,
        generateTitle: state.ctx.generateTitleOnFinish,
      );
    }
    // Idempotent: ensure notifier is removed even if _finishStreaming was skipped
    streamController.removeStreamingNotifier(messageId);
    onStreamFinished?.call(conversationId);
    // The source stream is already done and this handler runs inside the
    // sequential drain; awaiting the barrier cancel here would wait on this
    // very drain and never complete, so only drop the map entry.
    if (identical(_conversationStreams[conversationId], subscription)) {
      _conversationStreams.remove(conversationId);
    }
  }

  // ============================================================================
  // Flush Progress (for switching conversations)
  // ============================================================================

  void saveProgressOnNavigation(Conversation? conversation) {
    if (conversation == null) return;
    final active = _activeAssistantMessages[conversation.id];
    // The live writer checkpoints every delta and survives navigation.
    // An extra write here could hold up reads for the user's next switch.
    if (active != null && _checkpointWriters.containsKey(active.id)) return;
    flushConversationProgress(conversation).ignore();
  }

  /// Persist latest in-flight assistant message content and reasoning.
  Future<void> flushConversationProgress(Conversation? conversation) async {
    final cid = conversation?.id;
    final window = _messages;
    if (cid == null || isStopping(cid) || window.isEmpty) return;

    // Find the latest streaming assistant message in the current conversation
    ChatMessage? streaming;
    for (var i = window.length - 1; i >= 0; i--) {
      final m = window[i];
      if (m.role == 'assistant' && m.isStreaming && m.conversationId == cid) {
        streaming = m;
        break;
      }
    }
    if (streaming == null || _terminalOperations.containsKey(streaming.id)) {
      return;
    }

    // Prefer the full accumulated stream text over the typewriter prefix that
    // may still be sitting on the in-memory message widget.
    final latestContent =
        streamController.getPendingStreamContent(streaming.id) ??
        streaming.content;
    // Also capture reasoning progress if tracked in-memory
    final r = streamController.reasoning[streaming.id];
    final segs = streamController.reasoningSegments[streaming.id];

    final details = streamController.reasoningDetails[streaming.id];
    final reasoningSegmentsJson = segs != null || details != null
        ? streamController.serializeReasoningSegmentsWithSplits(
            segs ?? const [],
            reasoningDetails: details,
          )
        : streaming.reasoningSegmentsJson;
    final snapshot = streaming.copyWith(
      content: latestContent,
      reasoningText: r?.text,
      reasoningStartAt: r?.startAt,
      reasoningFinishedAt: r?.finishedAt,
      reasoningSegmentsJson: reasoningSegmentsJson,
    );
    final writer = _checkpointWriters[streaming.id];
    if (writer == null) {
      await chatService.updateStreamingCheckpointSilent(
        snapshot,
        _copyToolEvents(streaming.id),
      );
    } else {
      writer.add(() => _createStreamingCheckpoint(snapshot));
      await writer.barrier();
    }
    // A background navigation save can finish after this window is gone.
    // Restoring the window and finalizing the reply both sanitize inline images.
    if (contextProvider.mounted && identical(_messages, window)) {
      onScheduleImageSanitize?.call(
        streaming.id,
        latestContent,
        immediate: true,
      );
    }
  }
}
