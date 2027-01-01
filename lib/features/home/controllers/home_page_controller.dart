import '../../../core/services/chat/context_compression_service.dart';
import '../../safe_launch/safe_launch.dart' show SafeChatStart;
import '../../../shared/utils/attachment_read_labels.dart';
import '../../chat/widgets/context_compression_status.dart';
import '../../../core/models/compression_config.dart';
import '../../chat/controllers/quote_editing_controller.dart';
import '../../side_panel/desktop_side_panel_controller.dart';
import 'package:Kelivo/features/intelligent_ui/host/ui_search_navigation.dart';
import '../../intelligent_ui/host/ui_copy_actions.dart';
import '../../intelligent_ui/host/ui_draft_staging.dart';
import '../../intelligent_ui/host/ui_draft_request.dart';
import '../../intelligent_ui/widgets/genui_draft_dialog.dart';
import '../../intelligent_ui/host/ui_context_submission.dart';
import 'package:Kelivo/shared/text_input/message_editing_controller.dart';
import '../../../core/database/composer_draft_store.dart';
import '../../../core/models/composer_draft.dart';
import '../../../core/services/app_exit_flush.dart';
import '../../scheduled_tasks/scheduled_task_preparation_binding.dart';
import '../../../core/services/scheduled_tasks_service.dart';
import '../../scheduled_tasks/scheduled_task_runner.dart';
import 'dart:async';
import '../../../desktop/chat_history_dialog.dart';
import 'package:flutter/foundation.dart' show listEquals, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/models/chat_input_data.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/message_part.dart';
import '../../../core/models/conversation.dart';
import '../../../core/models/reasoning_request.dart';
import '../../../core/models/workspace_binding.dart';
import '../../../core/providers/workspace_provider.dart';
import '../../../core/models/quick_phrase.dart';
import '../../../core/models/assistant_regex.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../provider/widgets/model_protocol.dart';
import '../../../core/providers/mcp_provider.dart';
import '../../../core/providers/tts_provider.dart';
import '../../../core/providers/quick_phrase_provider.dart';
import '../../../core/providers/instruction_injection_provider.dart';
import '../../../core/providers/memory_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/utils/scheduler_idle.dart';
import '../../../core/services/tts/tts_text_selection.dart';
import '../../../core/services/haptics.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/mobile_background.dart';
import '../../../core/services/screen_wakelock.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../utils/markdown_media_sanitizer.dart';
import '../../../utils/platform_utils.dart';
import '../../../utils/assistant_regex.dart';
import '../../chat/models/message_edit_result.dart';
import '../../chat/widgets/context_operation_actions.dart';
import '../../../core/models/context_operation.dart';
import '../../chat/widgets/chat_message_widget.dart' show ToolUIPart;
import '../../chat/widgets/message_edit_sheet.dart';
import '../../chat/widgets/message_more_sheet.dart';
import '../../../core/providers/message_favorites_provider.dart';
import '../../chat/widgets/message_export_sheet.dart';
import '../../../desktop/message_edit_dialog.dart';
import '../../../desktop/hotkeys/chat_action_bus.dart';
import '../../search/pages/conversation_search_page.dart';
import '../../../desktop/hotkeys/sidebar_tab_bus.dart';
import 'chat_controller.dart';
import 'stream_controller.dart' as stream_ctrl;
import 'generation_controller.dart';
import '../widgets/message_list_view.dart' show MessageListReadingPosition;
import 'scroll_controller.dart' as scroll_ctrl;
import 'home_view_model.dart';
import '../services/context_usage_service.dart';
import '../services/message_builder_service.dart';
import '../services/message_generation_service.dart';
import '../services/local_tools_service.dart';
import '../services/ask_user_interaction_service.dart';
import '../services/ocr_service.dart';
import '../services/translation_service.dart';
import '../services/file_upload_service.dart';
import '../services/composer_document_route.dart';
import '../../../core/services/chat/document_text_extractor.dart';
import '../utils/chat_layout_constants.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/share_destination_sheet.dart';
import '../../model/widgets/model_select_sheet.dart';

/// Translation data for UI state (expanded/collapsed).
class TranslationData {
  bool expanded = true; // default to expanded when translation is added
}

class UserMessageEditState {
  const UserMessageEditState({
    required this.messageId,
    required this.previewText,
  });

  final String messageId;
  final String previewText;
}

typedef RevealMessageMatch =
    Future<bool> Function(
      bool Function() isCurrent, {
      required bool waitForMount,
    });

/// Controller that manages all state and service wiring for HomePage.
///
/// This controller extracts the non-UI logic from _HomePageState to:
/// - Centralize state management
/// - Make the code more testable
/// - Allow reuse across different page layouts (mobile/tablet/desktop)
/// - Reduce the complexity of the State class
///
/// The HomePage widget now only manages:
/// - Lifecycle (initState, dispose)
/// - Layout selection (mobile vs tablet)
/// - Building the UI tree
class HomePageController extends ChangeNotifier {
  HomePageController({
    required BuildContext context,
    required TickerProvider vsync,
    required GlobalKey<ScaffoldState> scaffoldKey,
    required GlobalKey inputBarKey,
    required FocusNode inputFocus,
    required TextEditingController inputController,
    required ChatInputBarController mediaController,
    required ScrollController scrollController,
    ModalRoute<dynamic>? Function()? readHomeRoute,
    bool? isAndroidOverride,
  }) : this._(
         context,
         vsync,
         scaffoldKey,
         inputBarKey,
         inputFocus,
         inputController,
         mediaController,
         scrollController,
         readHomeRoute ?? () => ModalRoute.of(context),
         isAndroid: isAndroidOverride ?? PlatformUtils.isAndroid,
       );

  HomePageController._(
    this._context,
    this._vsync,
    this._scaffoldKey,
    this._inputBarKey,
    this._inputFocus,
    this._inputController,
    this._mediaController,
    this._scrollController,
    this._readHomeRoute, {
    required this._isAndroid,
  }) {
    _initialize();
  }

  // ============================================================================
  // Dependencies (injected)
  // ============================================================================

  final BuildContext _context;
  final ModalRoute<dynamic>? Function() _readHomeRoute;
  final TickerProvider _vsync;
  final GlobalKey<ScaffoldState> _scaffoldKey;
  final GlobalKey _inputBarKey;
  final FocusNode _inputFocus;
  final TextEditingController _inputController;
  final ChatInputBarController _mediaController;
  final bool _isAndroid;
  ScrollController _scrollController;

  // ============================================================================
  // Services & Controllers (created internally)
  // ============================================================================

  late ChatService _chatService;
  late ChatController _chatController;
  late stream_ctrl.StreamController _streamController;
  late GenerationController _generationController;
  late MessageBuilderService _messageBuilderService;
  late MessageGenerationService _messageGenerationService;
  late HomeViewModel _viewModel;
  late OcrService _ocrService;
  late TranslationService _translationService;
  late FileUploadService _fileUploadService;
  late scroll_ctrl.ChatScrollController _scrollCtrl;

  McpProvider? _mcpProvider;
  StreamSubscription<ChatAction>? _chatActionSub;
  StreamSubscription<String>? _notificationTapSub;

  // ============================================================================
  // Animation Controllers
  // ============================================================================

  late AnimationController _convoFadeController;
  late Animation<double> _convoFade;
  late AnimationController _messageJumpTransitionController;
  late Animation<double> _messageJumpOpacity;
  bool _chatControllerReady = false;

  /// Serial of the latest animated conversation transition; superseded
  /// transitions check it to discard their pre-commit work.
  int _switchSerial = 0;
  int _messageJumpSerial = 0;
  // A committed conversation switch resets scrolling, but still belongs to
  // the source link that initiated it. Only a new navigation supersedes it.
  int _sourceNavigationIntent = 0;
  bool _messageJumpInProgress = false;
  bool _findingMessage = false;
  final findViewportSnapshot = SnapshotController();

  // Startup warm-up (cache plan measure 14): after the initial restore
  // completes, an idle-time serial prefetch of the most recent conversations.
  // Any user operation bumps _warmupSerial, abandoning the remaining queue.
  static const int startupWarmupConversationCount = 4;
  int _warmupSerial = 0;
  bool _startupWarmupScheduled = false;
  bool _startupWarmupDeferred = false;

  @visibleForTesting
  int get debugWarmupSerial => _warmupSerial;

  @visibleForTesting
  void debugAbandonStartupWarmup() {
    _warmupSerial++;
  }

  @visibleForTesting
  HomeViewModel get debugViewModel => _viewModel;

  // ============================================================================
  // State Fields
  // ============================================================================

  // Translations UI state
  final Map<String, TranslationData> _translations =
      <String, TranslationData>{};

  /// Timeline slots currently playing their deletion animation. The slot's
  /// data is deleted only after the animation completes, so the widget can
  /// fade out and collapse while the surrounding messages splice together.
  final Set<String> _removingSlotIds = <String>{};

  // Note: GlobalKey-based message navigation was replaced by indexed scrolling.

  // Selection mode
  bool _selecting = false;
  final Set<String> _selectedItems = <String>{};

  /// Selectable projection ids from the last full-history selection load.
  /// Null until select-all / toggle-all / invert loads projections.
  Set<String>? _selectableProjectionIds;

  /// Bumped when selection starts, cancels, completes, or the conversation
  /// switches so in-flight select-all / toggle / invert results are ignored.
  int _selectionEpoch = 0;
  bool _openingSelectionExport = false;

  // App and route visibility determine whether a completion notification
  // would add value or merely duplicate content already on screen.
  bool _homeRouteVisible = true;
  bool _homePresentationVisible = true;
  bool _homeAppVisible = _isAppVisible(WidgetsBinding.instance.lifecycleState);

  static bool _isAppVisible(AppLifecycleState? state) =>
      state != AppLifecycleState.hidden &&
      state != AppLifecycleState.paused &&
      state != AppLifecycleState.detached;
  bool _chatInitialized = false;
  bool _openingNotificationConversation = false;
  String? _pendingNotificationConversationId;
  bool _safeLaunchMenuOpen = false;
  Future<Conversation?>? _startupNewEntry;
  Future<void>? _chatBindings;

  // Sidebar state (tablet/desktop)
  bool _tabletSidebarOpen = true;
  bool _compactDesktop = false;
  bool _compactSidebarOpen = false;
  double _embeddedSidebarWidth = 300;
  bool _desktopUiInited = false;

  // Drawer state
  double _lastDrawerValue = 0.0;

  /// Reveal a conversation opened from a notification or scheduled run history.
  VoidCallback? onRevealConversation;
  ValueChanged<String>? onFindTextChanged;
  ValueChanged<String>? onFindGenerationFinished;

  // Shared by search and artwork jumps so recycling a row cannot replay it.
  String? _spotlightMessageId;
  late final AnimationController _spotlightFade;

  // Input bar measurement
  double _inputBarHeight = 72;
  bool _inputBarExpanded = false;

  UserMessageEditState? _userMessageEditState;
  ComposerDraftStore? _composerDrafts;
  String? _composerOwner;
  int _composerSwitch = 0;
  bool _applyingComposer = false;
  bool _composerDisposed = false;
  Future<void>? _composerFinalSave;
  Future<void>? _composerBinding;
  String? _composerBindingTarget;

  void _attachComposerDrafts() {
    if (_composerDrafts != null) return;
    final drafts = _chatService.composerDrafts;
    if (drafts == null) return;
    _composerDrafts = drafts;
    _mediaController.draftStore = drafts;
    _mediaController.onDraftChanged = _saveComposerDraft;
    _mediaController.onRecoverDraft = () => unawaited(_restoreRecoveredDraft());
    _mediaController.onDiscardRecoveredDraft = () {
      if (_composerOwner != null) drafts.discardPending(_composerOwner!);
      notifyListeners();
    };
    _mediaController.onRetrySave = () {
      _composerBinding = null;
      if (_mediaController.restoringDraft) {
        unawaited(_activateComposerDraft().catchError((Object _) {}));
      } else {
        unawaited(drafts.flush().catchError((Object _) {}));
      }
    };
    _mediaController.onBeginSubmission = (input) {
      final owner = _composerOwner;
      if (owner == null || _chatService.isTemporaryConversation(owner)) {
        return Future.value(null);
      }
      return drafts.beginSubmission(owner, input).catchError((
        Object error,
      ) async {
        await _recoverComposerSubmission(owner);
        throw error;
      });
    };
    _inputController.addListener(_saveComposerDraft);
    drafts.addListener(_onComposerStatusChanged);
    AppExitFlush.register(drafts.flush);
  }

  int _lastExternalComposerRevision = 0;
  int _composerResetRevision = 0;
  void _onComposerStatusChanged() {
    final drafts = _composerDrafts;
    if (_composerDisposed) return;
    if (drafts != null && drafts.resetRevision != _composerResetRevision) {
      _composerResetRevision = drafts.resetRevision;
      final serial = ++_composerSwitch;
      // A deliberate store reset must not recreate the erased old draft while
      // retiring its input connection.
      _applyingComposer = true;
      final draining = _drainComposerInput();
      void reset() {
        if (_composerDisposed || serial != _composerSwitch) return;
        _composerOwner = null;
        _mediaController.draftOwnerId = null;
        _composerBinding = null;
        _userMessageEditState = null;
        _applyComposerValue(const ComposerDraftInput());
        _applyingComposer = false;
        unawaited(_activateComposerDraft().catchError((Object _) {}));
      }

      if (draining == null) {
        reset();
      } else {
        unawaited(draining.then((_) => reset()));
      }
    }
    if (!_composerDisposed &&
        drafts != null &&
        drafts.externalRevision != _lastExternalComposerRevision) {
      _lastExternalComposerRevision = drafts.externalRevision;
      if (!_applyingComposer &&
          drafts.externalOwner == _composerOwner &&
          _composerOwner != null &&
          drafts.peek(_composerOwner!) != null) {
        final next = drafts.peek(_composerOwner!)!.active;
        if (!next.sameValue(
          _mediaController.snapshotDraft(_inputController.text),
        )) {
          _applyComposerValue(next, resetHistory: false);
        }
      }
    }
    if (!_composerDisposed) notifyListeners();
  }

  Future<String?> _chooseDraftConflict() {
    final l10n = AppLocalizations.of(_context)!;
    return showDialog<String>(
      context: _context,
      builder: (context) => AlertDialog(
        title: Text(l10n.composerDraftConflictTitle),
        content: Text(l10n.composerDraftConflictBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.homePageCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'replace'),
            child: Text(l10n.composerDraftReplace),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'append'),
            child: Text(l10n.composerDraftAppend),
          ),
        ],
      ),
    );
  }

  Future<void> _restoreRecoveredDraft() async {
    final owner = _composerOwner;
    final drafts = _composerDrafts;
    if (owner == null || drafts == null || drafts.submitting.contains(owner)) {
      return;
    }
    final draining = _drainComposerInput();
    if (draining != null) await draining;
    if (_composerDisposed || _composerOwner != owner) return;
    _saveComposerDraft();
    final draft = drafts.peek(owner)!;
    final revision = draft.revision;
    final choice = draft.hasRecoveryConflict
        ? await _chooseDraftConflict()
        : 'restore';
    if (choice == null ||
        owner != _composerOwner ||
        draft.revision != revision) {
      return;
    }
    final incoming = draft.pending!;
    if (choice == 'append' &&
        ComposerDraftStore.hasUiContextConflict(
          draft.recoveryTarget,
          incoming,
        )) {
      if (!_context.mounted ||
          !await confirmGenUiReplacement(
            _context,
            current: draft.recoveryTarget.uiContext!,
            replacement: incoming.uiContext!,
          )) {
        return;
      }
      if (_composerDisposed ||
          owner != _composerOwner ||
          draft.revision != revision) {
        return;
      }
    }
    await _inputController.flushMessageInput();
    if (_composerDisposed || owner != _composerOwner) return;
    _saveComposerDraft();
    if (draft.revision != revision) return;
    drafts.restorePending(
      owner,
      append: choice == 'append',
      replace: choice == 'replace',
      selectedUiContext: choice == 'append' ? incoming.uiContext : null,
    );
    _applyComposerValue(draft.active);
    _userMessageEditState = draft.editMessageId == null
        ? null
        : UserMessageEditState(
            messageId: draft.editMessageId!,
            previewText: draft.active.text,
          );
    notifyListeners();
  }

  Future<void>? _drainComposerInput() {
    final input = _inputController;
    if (input is! MessageEditingController || !input.needsInputDrain) {
      return null;
    }
    _mediaController.finishInputSession();
    final retiring = input.retireInput();
    unawaited(
      retiring.then((_) {
        // Home retains this model after temporary barriers. A Save page instead
        // leaves it retired through its pop animation. Binding/overwrite locks
        // keep input paused until their new draft has been installed.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_composerDisposed &&
              !_applyingComposer &&
              !_mediaController.restoringDraft) {
            input.resumeInput();
          }
        });
      }),
    );
    return retiring;
  }

  Future<void> _flushComposerDraft() async {
    final serial = _composerSwitch;
    await _inputController.flushMessageInput();
    if (!_composerDisposed && serial == _composerSwitch) _saveComposerDraft();
    await _composerDrafts?.flush();
  }

  void _saveComposerDraft() {
    final owner = _composerOwner;
    if (_applyingComposer ||
        _composerDisposed ||
        owner == null ||
        _chatService.isTemporaryConversation(owner)) {
      return;
    }
    final controller = _inputController;
    var input = _mediaController.snapshotDraft(controller.text);
    if (controller is MessageEditingController &&
        controller.nativeInputEnabled) {
      // Native accepted work can still move the selection after the widget
      // unbinds. The stock backend retains its existing snapshot behavior.
      input = input.copyWith(
        selectionBase: controller.selection.baseOffset,
        selectionExtent: controller.selection.extentOffset,
      );
    }
    _composerDrafts?.setInput(owner, input);
  }

  Future<void> _activateComposerDraft() {
    _attachComposerDrafts();
    final drafts = _composerDrafts;
    final conversation = currentConversation;
    if (drafts == null || drafts.suspended || conversation == null) {
      return Future.value();
    }
    if (_composerOwner == conversation.id && !_mediaController.restoringDraft) {
      return Future.value();
    }
    if (_composerBindingTarget == conversation.id &&
        _mediaController.restoringDraft &&
        _composerBinding != null) {
      return _composerBinding!;
    }
    _composerBindingTarget = conversation.id;
    return _composerBinding = _bindComposerDraft(drafts, conversation);
  }

  Future<void> _bindComposerDraft(
    ComposerDraftStore drafts,
    Conversation conversation,
  ) async {
    final serial = ++_composerSwitch;
    final draining = _drainComposerInput();
    if (draining != null) await draining;
    if (_composerDisposed ||
        serial != _composerSwitch ||
        currentConversation?.id != conversation.id) {
      return;
    }
    _saveComposerDraft();
    unawaited(drafts.flush().catchError((Object _) {}));
    _applyingComposer = true;
    _mediaController.restoringDraft = true;
    _composerOwner = null;
    _mediaController.draftOwnerId = null;
    _mediaController.sharedDraftAction.value = null;
    _applyComposerValue(const ComposerDraftInput());
    try {
      final temporary = _chatService.isTemporaryConversation(conversation.id);
      final draft = temporary
          ? null
          : await drafts.load(
              conversation.id,
              assistantId: conversation.assistantId,
            );
      if (_composerDisposed ||
          serial != _composerSwitch ||
          currentConversation?.id != conversation.id) {
        return;
      }
      _inputFocus.unfocus();
      _composerOwner = conversation.id;
      _mediaController.draftOwnerId = conversation.id;
      _applyComposerValue(draft?.active ?? const ComposerDraftInput());
      _userMessageEditState = draft?.editMessageId == null
          ? null
          : UserMessageEditState(
              messageId: draft!.editMessageId!,
              previewText: draft.active.text,
            );
    } catch (error) {
      // Do not let an unreadable stored draft get overwritten by an empty editor.
      if (serial == _composerSwitch) {
        _mediaController.restoringDraft = true;
        rethrow;
      }
    } finally {
      if (serial == _composerSwitch && !_composerDisposed) {
        _applyingComposer = false;
        if (_composerOwner == conversation.id) {
          _mediaController.restoringDraft = false;
          _appendPendingBrowserTaskDraft(conversation.id);
        }
        notifyListeners();
      }
    }
  }

  void _applyComposerValue(
    ComposerDraftInput input, {
    bool resetHistory = true,
    DraftSubmission? completedEdit,
  }) {
    final wasApplying = _applyingComposer;
    _applyingComposer = true;
    try {
      _inputController.value = QuoteEditingValue(
        quotes: input.quotes,
        text: input.text,
        selection: TextSelection(
          baseOffset: input.selectionBase < 0
              ? input.text.length
              : input.selectionBase.clamp(0, input.text.length),
          extentOffset: input.selectionExtent < 0
              ? input.text.length
              : input.selectionExtent.clamp(0, input.text.length),
        ),
      );
      _mediaController.restoreDraft(
        input,
        resetHistory: resetHistory,
        completedEdit: completedEdit,
      );
      if (_inputController case final MessageEditingController document) {
        document.resumeInput();
      }
    } finally {
      _applyingComposer = wasApplying;
    }
  }

  Future<void> _recoverComposerSubmission(String owner) async {
    final drafts = _composerDrafts;
    if (drafts == null) return;
    final controller = _inputController;
    if (_composerOwner == owner &&
        controller is MessageEditingController &&
        controller.isDraining) {
      // Do not restore over a closing native model. Its final accepted edits
      // must reach the active draft before deciding whether recovery conflicts.
      await controller.flushInput();
    }
    // Teardown owns one last snapshot after the same input barrier. Recovering
    // first could consume pending text that that snapshot would overwrite.
    if (_composerFinalSave case final finalSave?) await finalSave;
    drafts.restorePending(owner);
    final draft = drafts.peek(owner);
    if (_composerOwner == owner && !_composerDisposed && draft != null) {
      if (!draft.active.sameValue(
        _mediaController.snapshotDraft(_inputController.text),
      )) {
        _applyComposerValue(draft.active);
      }
      _userMessageEditState = draft.editMessageId == null
          ? null
          : UserMessageEditState(
              messageId: draft.editMessageId!,
              previewText: draft.active.text,
            );
      notifyListeners();
    }
  }

  // Animation tuning
  static const Duration _postSwitchScrollDelay = Duration(milliseconds: 220);
  static const double _sidebarMinWidth = 200;
  static const double _sidebarMaxWidth = 360;

  // ============================================================================
  // Getters - State Access
  // ============================================================================

  GlobalKey<ScaffoldState> get scaffoldKey => _scaffoldKey;
  GlobalKey get inputBarKey => _inputBarKey;
  FocusNode get inputFocus => _inputFocus;
  TextEditingController get inputController => _inputController;
  ChatInputBarController get mediaController => _mediaController;
  ScrollController get scrollController => _scrollController;
  Animation<double> get convoFade => _convoFade;
  AnimationController get convoFadeController => _convoFadeController;
  Animation<double> get messageJumpOpacity => _messageJumpOpacity;

  Map<String, TranslationData> get translations => _translations;
  Set<String> get removingSlotIds => _removingSlotIds;
  ChatController get chatController => _chatController;
  bool get selecting => _selecting;
  Set<String> get selectedItems => _selectedItems;
  int get selectedCount => _selectedItems.length;
  bool get tabletSidebarOpen =>
      _compactDesktop ? _compactSidebarOpen : _tabletSidebarOpen;
  double get embeddedSidebarWidth => _embeddedSidebarWidth;
  double get inputBarHeight => _inputBarHeight;
  bool get desktopUiInited => _desktopUiInited;
  String? get spotlightMessageId => _spotlightMessageId;
  Animation<double> get spotlightOpacity => _spotlightFade.view;
  UserMessageEditState? get userMessageEditState => _userMessageEditState;
  bool get isUserMessageEditActive => _userMessageEditState != null;

  static double get sidebarMinWidth => _sidebarMinWidth;
  static double get sidebarMaxWidth => _sidebarMaxWidth;

  // Delegate to ChatController
  Conversation? get currentConversation => _chatController.currentConversation;
  List<ChatMessage> get messages => _chatController.messages;
  Map<String, int> get versionSelections => _chatController.versionSelections;
  Set<String> get loadingConversationIds => _viewModel.loadingConversationIds;
  Map<String, StreamSubscription<dynamic>> get conversationStreams =>
      _chatController.conversationStreams;

  /// True from app start until the initial conversation restore (or draft
  /// creation) finishes, so the empty state never flashes during startup.
  bool _startupConversationPending = true;

  /// Drives the message-list three-state placeholder: true only while the
  /// initial restore is pending or a cold window load is in flight. Fast-path
  /// cache hits resolve within one frame batch and never surface a skeleton.
  bool get isLoadingWindow =>
      _startupConversationPending || _chatController.isLoadingWindow;

  // Delegate to StreamController
  Map<String, stream_ctrl.ReasoningData> get reasoning =>
      _streamController.reasoning;
  Map<String, List<stream_ctrl.ReasoningSegmentData>> get reasoningSegments =>
      _streamController.reasoningSegments;
  Map<String, stream_ctrl.ContentSplitData> get contentSplits =>
      _streamController.contentSplits;
  Map<String, List<ToolUIPart>> get toolParts => _streamController.toolParts;

  /// Lightweight notifier for streaming content updates.
  /// Use this with ValueListenableBuilder in MessageListView to avoid full page rebuilds.
  stream_ctrl.StreamingContentNotifier get streamingContentNotifier =>
      _streamController.streamingContentNotifier;

  // Delegate to scroll controller
  scroll_ctrl.ChatScrollController get scrollCtrl => _scrollCtrl;

  bool get isDesktopPlatform => PlatformUtils.isDesktopTarget;

  bool get isCurrentConversationLoading =>
      _viewModel.isCurrentConversationLoading;

  QueuedChatInput? get currentQueuedInput => _viewModel.currentQueuedInput;
  bool get currentQueuedInputPaused => _viewModel.currentQueuedInputPaused;
  bool get isCurrentConversationCompressing =>
      _viewModel.currentCompressionTask?.active ?? false;

  ValueNotifier<String?> get processingFilesMessageId =>
      _viewModel.processingFilesMessageId;

  bool get isTemporaryConversation =>
      _chatService.isTemporaryConversation(currentConversation?.id);

  bool get canToggleTemporaryConversation =>
      currentConversation != null && messages.isEmpty;

  @override
  void notifyListeners() {
    if (_composerDisposed) return;
    if (_chatControllerReady) {
      _chatController.invalidateCache();
    }
    super.notifyListeners();
  }

  // ============================================================================
  // Initialization
  // ============================================================================

  void _initialize() {
    _initializeAnimations();
    _initializeControllers();
    _initializeScrollController();
    _initializeServices();
    _initializeViewModel();
    _wireViewModelCallbacks();
    _initializeProviders();
    _setupKeyboardListeners();
    _setupDesktopFeatures();
    _setupNotificationActions();
  }

  void _initializeAnimations() {
    _spotlightFade =
        AnimationController(
          vsync: _vsync,
          duration: const Duration(milliseconds: 1200),
        )..addStatusListener((status) {
          if (status == AnimationStatus.dismissed &&
              _spotlightMessageId != null) {
            _spotlightMessageId = null;
            notifyListeners();
          }
        });
    _convoFadeController = AnimationController(
      vsync: _vsync,
      duration: const Duration(milliseconds: 180),
    );
    _convoFade = CurvedAnimation(
      parent: _convoFadeController,
      curve: Curves.easeOutCubic,
    );
    _convoFadeController.value = 1.0;

    _messageJumpTransitionController = AnimationController(
      vsync: _vsync,
      duration: const Duration(milliseconds: 180),
    );
    final messageJumpCurve = CurvedAnimation(
      parent: _messageJumpTransitionController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _messageJumpOpacity = messageJumpCurve;
    _messageJumpTransitionController.value = 1.0;
  }

  void _initializeControllers() {
    _chatService = _context.read<ChatService>();
    _chatController = ChatController(chatService: _chatService);
    _chatControllerReady = true;
    final settings = _context.read<SettingsProvider>();
    _streamController = stream_ctrl.StreamController(
      onStateChanged: () => notifyListeners(),
      getSettingsProvider: () => settings,
      getCurrentConversationId: () => currentConversation?.id,
      onStreamTick: _handleStreamTick,
      onMessagePresented: (id) {
        if (!_composerDisposed) onFindTextChanged?.call(id);
      },
    );
  }

  /// Minimum gap between generation haptics. Stream ticks arrive every 50ms;
  /// pulsing on each one blurs into a continuous buzz.
  static const Duration _generateHapticInterval = Duration(milliseconds: 100);
  final Stopwatch _generateHapticClock = Stopwatch();

  void _handleStreamTick() {
    if (_composerDisposed) return;
    _scrollCtrl.autoScrollToBottomIfNeeded();
    if (!_context.read<SettingsProvider>().hapticsOnGenerate) return;
    if (_generateHapticClock.isRunning &&
        _generateHapticClock.elapsed < _generateHapticInterval) {
      return;
    }
    _generateHapticClock
      ..reset()
      ..start();
    Haptics.light();
  }

  void _initializeServices() {
    _ocrService = OcrService(
      resolveContentHashes: (paths) =>
          _chatService.resolveImageContentHashes(paths),
      loadArtifacts: (revisionIds) =>
          _chatService.getImageOcrArtifacts(revisionIds),
      persistArtifact: (revisionId, items) =>
          _chatService.upsertImageOcrArtifactItems(revisionId, items),
      onError: (error) =>
          _showBackgroundTaskFailure(BackgroundTaskKind.ocr, error),
    );
    _translationService = TranslationService(
      chatService: _chatService,
      getContext: () => _scaffoldKey.currentContext ?? _context,
    );
    _fileUploadService = FileUploadService(
      getContext: () => _context,
      mediaController: _mediaController,
      isImageCropperEnabled: () =>
          _context.read<SettingsProvider>().imageCropperEnabled,
      getImageCompressConfig: () =>
          _context.read<SettingsProvider>().resolveImageCompressConfig(),
      hasWorkspace: () => hasWorkspace,
    );
    _messageBuilderService = MessageBuilderService(
      documentCache: _mediaController.documentCache,
      chatService: _chatService,
      contextProvider: _context,
      ocrHandler: (imagePaths, {revisionId, session, requestId}) =>
          _ocrService.getOcrTextForImages(
            imagePaths,
            _context,
            revisionId: revisionId,
            session: session,
            requestId: requestId,
          ),
      ocrPrefetch: ({required revisionIds, required imagePaths}) =>
          _ocrService.prefetchPersistedOcr(
            revisionIds: revisionIds,
            imagePaths: imagePaths,
          ),
      providerArtifactLookup: (message, kind) =>
          _chatService.getProviderArtifactForMessage(message, kind),
    );
    _messageBuilderService.ocrTextWrapper = _ocrService.wrapOcrBlock;
    _generationController = GenerationController(
      chatService: _chatService,
      chatController: _chatController,
      streamController: _streamController,
      messageBuilderService: _messageBuilderService,
      contextProvider: _context,
      onStateChanged: () => notifyListeners(),
      getTitleForLocale: _titleForLocale,
    );
    _messageGenerationService = MessageGenerationService(
      chatService: _chatService,
      messageBuilderService: _messageBuilderService,
      generationController: _generationController,
      streamController: _streamController,
      contextProvider: _context,
    );
  }

  void _initializeViewModel() {
    ContextUsageService? contextUsage;
    try {
      contextUsage = _context.read<ContextUsageService>();
    } catch (_) {}
    contextUsage?.bindAssembler(
      _messageGenerationService.previewContextAssembly,
    );
    _viewModel = HomeViewModel(
      chatService: _chatService,
      messageBuilderService: _messageBuilderService,
      messageGenerationService: _messageGenerationService,
      generationController: _generationController,
      streamController: _streamController,
      chatController: _chatController,
      contextProvider: _context,
      getTitleForLocale: _titleForLocale,
      contextUsage: contextUsage,
    );
    _viewModel.onBackgroundTaskError = _showBackgroundTaskFailure;
    _viewModel.addListener(() {
      _streamController.refreshPresentation();
      unawaited(_activateComposerDraft().catchError((Object _) {}));
      notifyListeners();
    });
  }

  void _showBackgroundTaskFailure(BackgroundTaskKind task, Object error) {
    if (!_context.mounted) return;
    final l10n = AppLocalizations.of(_context)!;
    final taskName = switch (task) {
      BackgroundTaskKind.ocr => l10n.defaultModelPageOcrModelTitle,
      BackgroundTaskKind.title => l10n.defaultModelPageTitleModelTitle,
      BackgroundTaskKind.summary => l10n.defaultModelPageSummaryModelTitle,
      BackgroundTaskKind.suggestions =>
        l10n.defaultModelPageSuggestionModelTitle,
      BackgroundTaskKind.memory => l10n.memorySettingsPageTitle,
    };
    showAppSnackBar(
      _context,
      message: l10n.backgroundTaskFailed(taskName, error.toString()),
      type: NotificationType.error,
    );
  }

  void _wireViewModelCallbacks() {
    _viewModel.onContextOverflow = (message, error, originalParts) {
      _chatService.contextCompression.showNotice(
        message.conversationId,
        CompressionNotice(
          CompressionNoticeKind.overflow,
          failedMessage: message,
          originalParts: originalParts,
        ),
      );
    };
    _viewModel.onProtocolError = (providerId, modelId, protocol, error) {
      final l = AppLocalizations.of(_context)!;
      final settings = _context.read<SettingsProvider>();
      showAppSnackBar(
        _context,
        message: '${l.modelProtocolFailure(protocol.tag)}\n$error',
        type: NotificationType.error,
        actionLabel: l.modelProtocolReset,
        onAction: () =>
            resetModelProtocol(settings, providerId, modelId, protocol),
      );
    };
    _viewModel.onError = (error) {
      final l10n = AppLocalizations.of(_context)!;
      final taskError = _chatService.contextCompression
          .taskFor(currentConversation?.id ?? '')
          ?.error;
      final compressionFailure =
          error != 'compression_near_limit' &&
          (error == taskError ||
              error.contains('compression_') ||
              error.contains('native_compaction_'));
      showAppSnackBar(
        _context,
        message: error == 'compression_near_limit'
            ? l10n.compressionNearLimit
            : compressionFailure
            ? compressionErrorLabel(l10n, error)
            : _localizeGenerationError(l10n, error),
        type: error == 'compression_near_limit'
            ? NotificationType.info
            : NotificationType.error,
        actionLabel: compressionFailure
            ? l10n.ttsServicesDialogErrorTitle
            : null,
        onAction: compressionFailure
            ? () => showCompressionErrorDetails(_context, error)
            : null,
      );
    };
    _viewModel.onWarning = (warning) {
      final l10n = AppLocalizations.of(_context)!;
      if (warning == 'no_model') {
        showAppSnackBar(
          _context,
          message: l10n.homePagePleaseSelectModel,
          type: NotificationType.warning,
        );
      }
    };
    _viewModel.onScrollToBottom = () {
      _scrollCtrl.resetUserScrolling();
      _scrollCtrl.scrollToBottom(
        animate: !_chatController.isCurrentConversationLoading,
      );
    };
    _viewModel.onHapticFeedback = () {
      try {
        final settings = _context.read<SettingsProvider>();
        if (settings.hapticsOnGenerate) Haptics.light();
      } catch (_) {}
    };
    _viewModel.onScheduleImageSanitize =
        (messageId, content, {bool immediate = false}) {
          _scheduleInlineImageSanitize(
            messageId,
            latestContent: content,
            immediate: immediate,
          );
        };
    _viewModel.readingAnchorFor = (id) => _bookmarks[id]?.messageId;
    _viewModel.onConversationSwitched = () {
      // Committing the new window already invalidated its predecessor's read.
      _resetMessageJump();
      _restoreMessageUiState();
      if (_restoredTopic != currentConversation?.id) {
        _scrollCtrl.positionAtBottomOnOpen();
      }
    };
    _viewModel.onConversationIdle = () {
      if (!_homeAppVisible) _releaseInactiveMessageCaches();
    };
    _viewModel.onStreamFinished = (conversationId) {
      onFindGenerationFinished?.call(conversationId);
      // Trigger UI update when streaming finishes
      notifyListeners();
      if (currentConversation?.id == conversationId) {
        _scrollCtrl.stickToBottomAfterGeneration();
      }
    };
    _viewModel.onAssistantMessageFinished = _handleAssistantMessageFinished;
  }

  String _localizeGenerationError(AppLocalizations l10n, String error) {
    final attachment = AttachmentReadError.fromMessage(error);
    if (attachment != null) return attachment.message(l10n);
    if (error.contains('compression_') ||
        error.contains('native_compaction_')) {
      return compressionErrorLabel(l10n, error);
    }
    if (error.contains('context_changed')) return l10n.contextChanged;
    if (error.contains('context_budget_exceeded')) {
      return l10n.contextBudgetExceeded;
    }
    return '${l10n.generationInterrupted}: $error';
  }

  void _initializeScrollController() {
    _scrollCtrl = scroll_ctrl.ChatScrollController(
      scrollController: _scrollController,
      onStateChanged: () => notifyListeners(),
      getAutoScrollEnabled: () =>
          _context.read<SettingsProvider>().autoScrollEnabled,
      getTopRevealInset: () =>
          kToolbarHeight + MediaQuery.paddingOf(_context).top,
      isGenerating: () => _chatController.isCurrentConversationLoading,
    );
  }

  final _bookmarks = <String, MessageListReadingPosition>{};
  String? _restoredTopic;

  /// Give a newly opened conversation its own scroll state.
  void replaceScrollController(
    ScrollController controller, {
    String? previousId,
    MessageListReadingPosition? previousBookmark,
  }) {
    if (identical(_scrollController, controller)) return;
    if (previousId != null &&
        !_chatService.isTemporaryConversation(previousId)) {
      final saved =
          previousBookmark ??
          MessageListReadingPosition.capture(_scrollController);
      _bookmarks.remove(previousId);
      if (saved != null && !saved.atLatest) {
        _bookmarks[previousId] = saved;
        if (_bookmarks.length > 64) _bookmarks.remove(_bookmarks.keys.first);
      }
    }
    _scrollCtrl.dispose();
    _scrollController = controller;
    _initializeScrollController();
    final id = currentConversation?.id;
    final bookmark = _bookmarks.remove(id);
    _restoredTopic = null;
    if (bookmark != null && messages.any((m) => m.id == bookmark.messageId)) {
      _restoredTopic = id;
      unawaited(
        _scrollCtrl.resumeReadingPosition(
          initialPixels: bookmark.pixels,
          align: bookmark.align,
        ),
      );
    } else {
      _scrollCtrl.positionAtBottomOnOpen();
    }
  }

  void _initializeProviders() {
    try {
      final quickPhraseProvider = _context.read<QuickPhraseProvider>();
      Future.microtask(() async {
        try {
          await quickPhraseProvider.initialize();
        } catch (_) {}
      });
    } catch (_) {}
    try {
      final instructionProvider = _context.read<InstructionInjectionProvider>();
      Future.microtask(() async {
        try {
          await instructionProvider.initialize();
        } catch (_) {}
      });
    } catch (_) {}
    try {
      final memoryProvider = _context.read<MemoryProvider>();
      Future.microtask(() async {
        try {
          await memoryProvider.initialize();
        } catch (_) {}
      });
    } catch (_) {}
    try {
      _mcpProvider = _context.read<McpProvider>();
      _mcpProvider!.addListener(_onMcpChanged);
    } catch (_) {}
    try {
      unawaited(DeviceLocalTools.prefetchIosCapabilities());
    } catch (_) {}
  }

  void _setupKeyboardListeners() {}

  void _setupDesktopFeatures() {
    if (isDesktopPlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _inputFocus.requestFocus();
      });
    }
    _chatActionSub = ChatActionBus.instance.stream.listen((action) {
      final ctx = _context;
      if (!ctx.mounted) return;
      final settingsProvider = ctx.read<SettingsProvider>();
      switch (action) {
        case ChatAction.newTopic:
          unawaited(createNewConversationAnimated());
          break;
        case ChatAction.toggleLeftPanelTopics:
        case ChatAction.toggleLeftPanelAssistants:
          if (settingsProvider.desktopTopicPosition ==
                  DesktopTopicPosition.right &&
              action == ChatAction.toggleLeftPanelTopics) {
            DesktopSidePanelController.instance.open(
              kind: SidePanelTabKind.topics,
            );
            return;
          }
          final wantAssistants =
              (action == ChatAction.toggleLeftPanelAssistants);
          if (!tabletSidebarOpen) toggleTabletSidebar();
          if (wantAssistants) {
            DesktopSidebarTabBus.instance.switchToAssistants();
          } else {
            DesktopSidebarTabBus.instance.switchToTopics();
          }
          break;
        case ChatAction.focusInput:
          if (isDesktopPlatform) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _inputFocus.requestFocus();
            });
          }
          break;
        case ChatAction.openHistory:
          if (isDesktopPlatform && _readHomeRoute()?.isCurrent != false) {
            unawaited(_openDesktopHistory(ctx));
          }
          break;
        case ChatAction.switchModel:
          unawaited(showModelSelectSheet(ctx, controller: this));
          break;
        case ChatAction.openSearch:
          if (_readHomeRoute()?.isCurrent != false) unawaited(_openSearch());
          break;
      }
    });
  }

  Future<void> _openDesktopHistory(BuildContext context) async {
    final id = await showChatHistoryDesktopDialog(
      context,
      assistantId: context.read<AssistantProvider>().currentAssistantId,
    );
    if (context.mounted && id != null && id.isNotEmpty) {
      await switchConversationAnimated(id);
    }
  }

  void _setupNotificationActions() {
    if (!_isAndroid &&
        !const {
          TargetPlatform.iOS,
          TargetPlatform.macOS,
          TargetPlatform.windows,
          TargetPlatform.linux,
        }.contains(defaultTargetPlatform)) {
      return;
    }
    MobileBackgroundCoordinator.instance.visibleConversation =
        _visibleBackgroundConversation;
    _notificationTapSub = NotificationService.conversationTaps.listen(
      _handleNotificationConversationTap,
    );
    final pendingConversationId =
        NotificationService.takePendingConversationId();
    if (pendingConversationId != null) {
      _handleNotificationConversationTap(pendingConversationId);
    }
  }

  String? _visibleBackgroundConversation() =>
      _context.mounted &&
          _homeRouteVisible &&
          _homePresentationVisible &&
          !_safeLaunchMenuOpen
      ? currentConversation?.id
      : null;

  void _handleNotificationConversationTap(String conversationId) {
    if (_safeLaunchMenuOpen) return;
    _pendingNotificationConversationId = conversationId;
    if (_context.mounted) {
      final homeRoute = _readHomeRoute();
      if (homeRoute != null && !homeRoute.isCurrent) {
        Navigator.of(_context).popUntil(
          (route) =>
              route == homeRoute ||
              route.popDisposition == RoutePopDisposition.doNotPop,
        );
      }
    }
    unawaited(_openPendingNotificationConversation());
  }

  Future<void> _openPendingNotificationConversation() async {
    if (!_chatInitialized ||
        _safeLaunchMenuOpen ||
        !_homeRouteVisible ||
        _openingNotificationConversation) {
      return;
    }
    _openingNotificationConversation = true;
    try {
      while (_pendingNotificationConversationId != null &&
          !_safeLaunchMenuOpen &&
          _homeRouteVisible &&
          _context.mounted) {
        final conversationId = _pendingNotificationConversationId!;
        _pendingNotificationConversationId = null;
        if (_chatService.getConversation(conversationId) == null) {
          NotificationService.takePendingComposerText(conversationId);
          continue;
        }
        if (!_context.mounted || !_homeRouteVisible) {
          _pendingNotificationConversationId = conversationId;
          break;
        }
        onRevealConversation?.call();
        await switchConversationAnimated(conversationId);
        if (_safeLaunchMenuOpen || !_context.mounted) return;
        if (currentConversation?.id == conversationId) {
          final composerText = NotificationService.takePendingComposerText(
            conversationId,
          );
          if (composerText != null) {
            await appendBrowserTaskDraft(
              composerText,
              expectedConversationId: conversationId,
            );
          }
        }
        final messageId = NotificationService.takePendingMessageId(
          conversationId,
        );
        if (messageId != null) await scrollToMessageId(messageId);
      }
    } catch (error) {
      debugPrint('Failed to open chat completion notification: $error');
    } finally {
      _openingNotificationConversation = false;
      if (_pendingNotificationConversationId != null && _context.mounted) {
        unawaited(_openPendingNotificationConversation());
      }
    }
  }

  @visibleForTesting
  void debugSetChatInitialized() {
    _chatInitialized = true;
  }

  /// Appends a user-requested browser task to the existing composer. Temporary
  /// conversations remain in memory; the normal input listener persists others.
  /// This deliberately does not submit a message or alter assistant tools.
  Future<bool> appendBrowserTaskDraft(
    String text, {
    required String expectedConversationId,
  }) async {
    if (!_context.mounted ||
        _composerDisposed ||
        currentConversation?.id != expectedConversationId) {
      NotificationService.restorePendingComposerText(
        expectedConversationId,
        text,
      );
      return false;
    }
    try {
      await _activateComposerDraft();
    } catch (_) {
      NotificationService.restorePendingComposerText(
        expectedConversationId,
        text,
      );
      rethrow;
    }
    if (!_context.mounted ||
        _composerDisposed ||
        currentConversation?.id != expectedConversationId ||
        (_composerDrafts != null &&
            (_composerOwner != expectedConversationId ||
                _mediaController.draftOwnerId != expectedConversationId))) {
      NotificationService.restorePendingComposerText(
        expectedConversationId,
        text,
      );
      return false;
    }
    if (_userMessageEditState != null || _mediaController.restoringDraft) {
      showAppSnackBar(
        _context,
        message: AppLocalizations.of(_context)!.browserAskAiEditing,
        type: NotificationType.info,
      );
      return false;
    }
    _appendBrowserTaskText(text);
    return true;
  }

  Future<bool> prefillCreationImage(String path) async {
    final conversationId = currentConversation?.id;
    if (conversationId == null || !_context.mounted || _composerDisposed) {
      return false;
    }
    await _activateComposerDraft();
    if (!_context.mounted ||
        _composerDisposed ||
        currentConversation?.id != conversationId ||
        _mediaController.restoringDraft ||
        _userMessageEditState != null ||
        (_composerDrafts != null &&
            (_composerOwner != conversationId ||
                _mediaController.draftOwnerId != conversationId))) {
      return false;
    }
    _mediaController.capture().enqueueImages([
      path,
    ], _context.read<SettingsProvider>().resolveImageCompressConfig());
    _inputFocus.requestFocus();
    return true;
  }

  /// A delayed page task follows the restored editor, never the visible chat
  /// that happened to replace it while its draft was loading.
  void _appendPendingBrowserTaskDraft(String conversationId) {
    if (!_context.mounted ||
        _composerDisposed ||
        currentConversation?.id != conversationId ||
        _userMessageEditState != null ||
        _mediaController.restoringDraft ||
        (_composerDrafts != null &&
            (_composerOwner != conversationId ||
                _mediaController.draftOwnerId != conversationId))) {
      return;
    }
    final text = NotificationService.takePendingComposerText(conversationId);
    if (text != null) _appendBrowserTaskText(text);
  }

  void _appendBrowserTaskText(String text) {
    final previous = _inputController.text;
    final next = previous.isEmpty ? text : '$previous\n\n$text';
    _inputController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _inputFocus.requestFocus();
  }

  @visibleForTesting
  void debugHandleNotificationConversationTap(String conversationId) {
    _handleNotificationConversationTap(conversationId);
  }

  Future<void> _openSearch() async {
    final target = await showConversationSearch(_context);
    if (target == null || _composerDisposed) return;
    closeCompactSidebar();
    await openSearchResult(
      conversationId: target.conversationId,
      messageId: target.messageId ?? '',
      surfaceKey: target.surfaceKey,
    );
  }

  final uiSearchNavigation = UiSearchNavigation();

  Future<void> openSearchResult({
    required String conversationId,
    required String messageId,
    String? surfaceKey,
  }) async {
    if (await _switchForSourceJump(conversationId) && messageId.isNotEmpty) {
      await scrollToMessageId(
        messageId,
        surfaceKey: surfaceKey,
        spotlight: true,
      );
    }
  }

  Future<bool> _switchForSourceJump(String conversationId) async {
    final switching = switchConversationAnimated(conversationId);
    final intent = _sourceNavigationIntent;
    await switching;
    // The new conversation's indexed message list is attached on the next frame.
    await WidgetsBinding.instance.endOfFrame;
    return !_composerDisposed &&
        intent == _sourceNavigationIntent &&
        currentConversation?.id == conversationId;
  }

  Future<bool> openMessageSource({
    required String conversationId,
    required String messageId,
    required bool Function() stillCurrent,
    required bool selectVersion,
  }) async {
    if (!stillCurrent() ||
        !selectVersion &&
            (isTemporaryConversation ||
                _chatService.isTemporaryConversation(conversationId))) {
      return false;
    }
    _cancelMessageJump();
    final intent = _sourceNavigationIntent;
    // Storage already resolved the selected revision. Only artwork may need
    // the original group/version to reveal an inactive revision.
    final source = selectVersion
        ? (await _chatService.loadMessagesByIds([messageId])).firstOrNull
        : null;
    if (_composerDisposed ||
        intent != _sourceNavigationIntent ||
        !stillCurrent() ||
        selectVersion && source?.conversationId != conversationId) {
      return false;
    }
    if (!await _switchForSourceJump(conversationId) || !stillCurrent()) {
      return false;
    }
    return scrollToMessageId(
      messageId,
      stillCurrent: stillCurrent,
      spotlight: true,
      selectMissingRevision: source == null
          ? null
          : (current) async {
              final groupId = source.groupId ?? source.id;
              await setSelectedVersion(
                groupId,
                source.version,
                stillCurrent: current,
              );
              return versionSelections[groupId] == source.version;
            },
    );
  }

  void _showSpotlight(String messageId) {
    if (!_context.mounted ||
        MediaQuery.maybeDisableAnimationsOf(_context) == true) {
      return;
    }
    _spotlightMessageId = messageId;
    _spotlightFade.reverse(from: 1);
    notifyListeners();
  }

  void setSafeLaunchMenuOpen(bool open) {
    _safeLaunchMenuOpen = open;
    _streamController.setPresentationEnabled(
      _homePresentationVisible && _homeAppVisible && !open,
    );
    if (!open) return;
    _releaseInactiveMessageCaches();
    _discardPendingNavigationForSafeChat();
    _switchSerial++;
    _warmupSerial++;
    _startupWarmupDeferred = false;
    _cancelMessageJump();
    _chatController.cancelPendingWindowLoad();
  }

  void _discardPendingNavigationForSafeChat() {
    _pendingNotificationConversationId = null;
    ScheduledTasksService.instance.discardPendingNotificationNavigation();
  }

  Future<void> startSafeChat(String? assistantId) async {
    _discardPendingNavigationForSafeChat();
    final assistants = _context.read<AssistantProvider>();
    await Future.wait([assistants.loaded, _chatService.init()]);
    // A startup that is already committing a default draft owns that write.
    // A history window read or a failed draft restore does not gate a fresh chat.
    final pendingEntry = _startupNewEntry;
    if (pendingEntry != null) {
      try {
        await pendingEntry;
      } catch (_) {
        // The old draft stays on disk. The new conversation gets its own id.
      }
    }
    if (!_context.mounted) return;
    if (assistantId != null) await assistants.setCurrentAssistant(assistantId);
    if (!_context.mounted) return;
    await _flushComposerDraft();
    final conversation = await _createNewConversation(
      assistantId: assistants.currentAssistantId,
      fresh: true,
    );
    if (conversation == null) throw StateError('safe_launch_new_conversation');
    await _activateComposerDraft();
    _convoFadeController.value = 1;
    // The blank chat and its draft are usable now. A scheduled-task setup
    // failure must not turn a completed insertion into another retry/insert.
    _discardPendingNavigationForSafeChat();
    _chatInitialized = true;
    unawaited(
      _finishChatStartup().catchError((Object error) {
        debugPrint('Scheduled chat setup failed: $error');
      }),
    );
    if (_startupConversationPending && _context.mounted) {
      _startupConversationPending = false;
      notifyListeners();
    }
  }

  Future<void> initChat({SafeChatStart? safeStart}) async {
    final prefs = _context.read<SettingsProvider>();
    final assistantProvider = _context.read<AssistantProvider>();
    final initialSwitch = _switchSerial;
    try {
      if (safeStart != null) {
        _pendingNotificationConversationId = null;
        await startSafeChat(safeStart.assistantId);
        return;
      }
      await Future.wait([assistantProvider.loaded, _chatService.init()]);
      if (!_context.mounted) return;
      if (!_safeLaunchMenuOpen && initialSwitch == _switchSerial) {
        final recent = prefs.newChatOnLaunch
            ? null
            : _chatService.getAllConversations().firstOrNull;
        if (recent == null) {
          await (_startupNewEntry = _createNewConversation());
        } else {
          _chatService.setCurrentConversation(recent.id);
          final restoreAssistant = Future<void>(() async {
            if (_safeLaunchMenuOpen ||
                initialSwitch != _switchSerial ||
                !_context.mounted) {
              return;
            }
            final assistant = assistantProvider.resolveConversationAssistant(
              recent.assistantId,
            );
            if (assistant != null) {
              try {
                await assistantProvider.setCurrentAssistant(assistant.id);
              } catch (_) {}
            }
          });
          final loadWindow = _chatController.setCurrentConversationAndLoad(
            recent,
          );
          notifyListeners();
          await Future.wait([restoreAssistant, loadWindow]);
          if (!_context.mounted) return;
          if (!_safeLaunchMenuOpen && initialSwitch == _switchSerial) {
            _restoreMessageUiState();
            _scrollCtrl.positionAtBottomOnOpen();
            notifyListeners();
            _scheduleStartupWarmup();
          }
        }
      }
      if (!_safeLaunchMenuOpen) {
        await _activateComposerDraft();
        await _finishChatStartup();
      }
    } finally {
      _startupNewEntry = null;
      _startupConversationPending = false;
      if (safeStart != null) _pendingNotificationConversationId = null;
      if (_context.mounted) {
        notifyListeners();
        if (_chatInitialized) unawaited(_openPendingNotificationConversation());
      }
    }
  }

  Future<void> _finishChatStartup() =>
      _chatBindings ??= _attachChatBindings().then<void>(
        (_) {
          _chatInitialized = true;
        },
        onError: (Object error, StackTrace stack) {
          _chatBindings = null;
          _scheduledPreparation?.dispose();
          _scheduledPreparation = null;
          Error.throwWithStackTrace(error, stack);
        },
      );

  Future<void> _attachChatBindings() async {
    if (!_context.mounted) return;
    if (ScheduledTasksService.supported) {
      if (ScheduledTasksService.instance.isIOS) {
        final binding = _scheduledPreparation = ScheduledTaskPreparationBinding(
          ScheduledTasksService.instance,
        );
        await binding.attach(_context, _messageBuilderService, _chatController);
        if (_composerDisposed || !_context.mounted) return;
      }
      final executor = _scheduledExecutor =
          (task, cancellation, onConversation) => runScheduledTask(
            _context,
            _viewModel,
            task,
            cancellation,
            onConversation,
          );
      await ScheduledTasksService.instance.attach(executor);
    }
  }

  /// Queues an idle-time warm-up of the most recent conversations after the
  /// initial restore (cache plan measure 14). Runs once per launch.
  void _scheduleStartupWarmup() {
    if (_startupWarmupScheduled) return;
    _startupWarmupDeferred = !_homeAppVisible;
    if (_startupWarmupDeferred) return;
    _startupWarmupScheduled = true;
    final serial = _warmupSerial;
    final currentId = _chatService.currentConversationId;
    final ids = _chatService
        .getAllConversations()
        .take(startupWarmupConversationCount)
        .map((c) => c.id)
        .where(
          (id) => id != currentId && !_chatService.isTemporaryConversation(id),
        )
        .toList(growable: false);
    if (ids.isEmpty) return;
    final Future<void> task;
    try {
      task = waitForSchedulerIdle().then(
        (_) => warmUpRecentConversations(ids, serial),
      );
    } catch (_) {
      // No scheduler binding (bare unit tests): warm-up is optional.
      return;
    }
    unawaited(task.catchError((Object _) {}));
  }

  /// Cache-only warm-up: fills the service message cache (counted against the
  /// regular cache budget) and never notifies listeners. The remaining queue
  /// is abandoned once [serial] no longer matches the current warm-up serial,
  /// i.e. after any user operation.
  @visibleForTesting
  Future<void> warmUpRecentConversations(
    List<String> conversationIds,
    int serial,
  ) async {
    for (final id in conversationIds) {
      if (serial != _warmupSerial || !_context.mounted || !_homeAppVisible) {
        return;
      }
      // A streaming conversation owns the single connection queue.
      if (_chatController.loadingConversationIds.contains(id)) continue;
      try {
        await _chatService.loadTimelinePage(
          id,
          limit: ChatService.defaultTimelineInitialSlots,
        );
        if (!_homeAppVisible && _context.mounted) {
          _releaseInactiveMessageCaches();
        }
      } catch (_) {
        // Warm-up failures lose nothing user-visible.
      }
    }
  }

  void initDesktopUi() {
    if (PlatformUtils.isDesktopTarget && !_desktopUiInited) {
      _desktopUiInited = true;
      try {
        final sp = _context.read<SettingsProvider>();
        _embeddedSidebarWidth = sp.desktopSidebarWidth.clamp(
          _sidebarMinWidth,
          _sidebarMaxWidth,
        );
        _tabletSidebarOpen = sp.desktopSidebarOpen;
      } catch (_) {}
    }
  }

  // ============================================================================
  // Public Methods - Message Actions
  // ============================================================================

  bool get hasWorkspace {
    final provider = _context.read<WorkspaceProvider?>();
    final id = currentConversation?.id;
    return id != null &&
        provider != null &&
        WorkspaceBinding.extrasHaveWorkspace(
          _chatService.getConversation(id)?.extras,
          (id) => provider.byId(id) != null,
        );
  }

  Future<ChatInputSubmissionResult> sendMessage(ChatInputData input) async {
    final submission = input.draftSubmission;
    final drafts = _composerDrafts;
    if (submission == null || drafts == null) {
      return _sendComposerMessage(input);
    }
    try {
      final textLimitBytes = _context
          .read<SettingsProvider>()
          .textAttachmentLimitBytes;
      final prepared = await drafts.prepareSubmissionInput(
        input,
        onDocumentCopied: (doc, source, beforeCopy, destination) =>
            _mediaController.documentCache.reusePublishedCopy(
              doc,
              source,
              beforeCopy,
              destination,
              textLimitBytes: textLimitBytes,
            ),
      );
      final result = await _sendComposerMessage(prepared);
      if (result == ChatInputSubmissionResult.queued) return result;
      await _finishComposerSubmission(submission);
      if (await drafts.wasSubmitted(submission.id)) {
        return ChatInputSubmissionResult.sent;
      }
      await _recoverComposerSubmission(submission.conversationId);
      return result;
    } catch (error) {
      if (await drafts.wasSubmitted(submission.id)) {
        await _finishComposerSubmission(submission);
        return ChatInputSubmissionResult.sent;
      }
      await _recoverComposerSubmission(submission.conversationId);
      if (_context.mounted) {
        showAppSnackBar(
          _context,
          message:
              error is StateError &&
                  error.message == 'composer_attachment_missing'
              ? AppLocalizations.of(_context)!.composerDraftMissingFile
              : AppLocalizations.of(_context)!.composerDraftSaveFailed,
          type: NotificationType.error,
        );
      }
      return ChatInputSubmissionResult.rejected;
    } finally {
      drafts.submissionIdle(submission.conversationId);
    }
  }

  bool _canFinishSubmittedEdit(DraftSubmission submission) {
    final draft = _composerDrafts?.peek(submission.conversationId);
    return draft != null &&
        draft.submissionId == null &&
        draft.editMessageId == submission.editMessageId &&
        draft.edit?.isEmpty == true;
  }

  Future<void> _finishComposerSubmission(DraftSubmission submission) async {
    final drafts = _composerDrafts!;
    await drafts.finishSubmission(submission, preserveEdit: true);
    if (!_canFinishSubmittedEdit(submission)) return;
    if (!_composerDisposed &&
        _composerOwner == submission.conversationId &&
        _userMessageEditState?.messageId == submission.editMessageId) {
      _exitUserMessageEdit(clearDraft: false, completedEdit: submission);
    } else {
      drafts.endEdit(submission.conversationId);
    }
  }

  Future<ChatInputSubmissionResult> _sendComposerMessage(
    ChatInputData input,
  ) async {
    if (input.isEmpty) {
      return ChatInputSubmissionResult.rejected;
    }
    if (input.documents.isNotEmpty) {
      final owner =
          input.draftSubmission?.conversationId ?? currentConversation?.id;
      final submissionConversation = owner == null
          ? null
          : _chatService.getConversation(owner);
      final serial = _composerSwitch;
      final settings = _context.read<SettingsProvider>();
      final assistant = _context
          .read<AssistantProvider>()
          .resolveConversationAssistant(submissionConversation?.assistantId);
      final route = resolveComposerDocumentRoute(
        _context,
        conversation: submissionConversation,
        settings: settings,
        assistant: assistant,
        model: _messageGenerationService.getModelConfig(
          settings,
          assistant,
          conversation: submissionConversation,
        ),
      );
      bool stillVisible() =>
          serial == _composerSwitch &&
          submissionConversation?.id == currentConversation?.id;
      try {
        await route.validate(
          input.documents,
          _messageBuilderService.documentCache,
        );
      } on AttachmentReadError catch (error) {
        if (_context.mounted && stillVisible()) {
          showAppSnackBar(
            _context,
            message: error.message(AppLocalizations.of(_context)!),
            type: NotificationType.warning,
          );
        }
        return ChatInputSubmissionResult.rejected;
      }
      // A durable submission already owns its conversation and can finish
      // after the user navigates. A transient submission has no such target.
      if (!_context.mounted ||
          (input.draftSubmission == null && !stillVisible())) {
        return ChatInputSubmissionResult.rejected;
      }
    }
    _warmupSerial++;
    final editState = input.draftSubmission?.editMessageId != null
        ? UserMessageEditState(
            messageId: input.draftSubmission!.editMessageId!,
            previewText: input.text,
          )
        : input.draftSubmission == null
        ? _userMessageEditState
        : null;
    if (editState != null) {
      final newMsg = await _saveEditedUserMessageVersion(input, editState);
      if (newMsg == null) {
        if (_context.mounted) {
          showAppSnackBar(
            _context,
            message: AppLocalizations.of(_context)!.composerDraftMessageMissing,
            type: NotificationType.warning,
          );
        }
        return ChatInputSubmissionResult.rejected;
      }
      if (input.draftSubmission == null &&
          currentConversation?.id == newMsg.conversationId &&
          _userMessageEditState?.messageId == editState.messageId) {
        _exitUserMessageEdit(clearDraft: false);
      }
      await regenerateAtMessage(newMsg);
      return ChatInputSubmissionResult.sent;
    }
    if (currentConversation == null) {
      await _createNewConversation();
    }

    final result = await _viewModel.sendMessage(input);
    if (result != ChatInputSubmissionResult.rejected) {
      notifyListeners();
    }
    return result;
  }

  Future<void> sendSuggestion(String suggestion) async {
    final text = suggestion.trim();
    if (text.isEmpty) return;
    final settings = _context.read<SettingsProvider>();
    if (settings.insertSuggestionOnTapOnly) {
      _replaceInputWithSuggestion(text);
      return;
    }
    // A tap landing inside the pre-loading race window is a duplicate: the
    // first send has been claimed but has not set the loading guard yet.
    final conversationId = currentConversation?.id;
    if (conversationId != null &&
        _viewModel.isConversationSendInFlight(conversationId)) {
      return;
    }
    await sendMessage(ChatInputData(text: text));
  }

  void _replaceInputWithSuggestion(String text) {
    final draining = _drainComposerInput();
    if (draining != null) {
      final serial = _composerSwitch;
      unawaited(
        draining.then((_) {
          if (!_composerDisposed && serial == _composerSwitch) {
            _replaceInputWithSuggestion(text);
          }
        }),
      );
      return;
    }
    _inputController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
      composing: TextRange.empty,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_context.mounted) return;
      _inputFocus.requestFocus();
    });
    notifyListeners();
  }

  Future<void> toggleTemporaryConversation() async {
    await _viewModel.toggleTemporaryConversation();
  }

  Future<void> cancelQueuedMessage() async {
    final serial = _composerSwitch;
    final draining = _drainComposerInput();
    if (draining != null) await draining;
    if (_composerDisposed || serial != _composerSwitch) return;
    final queued = _viewModel.currentQueuedInput;
    if (queued == null) return;
    if (queued.input.draftSubmission != null && _composerDrafts != null) {
      if (_viewModel.cancelCurrentQueuedInput() == null) return;
      await _restoreRecoveredDraft();
      if (!_composerDisposed) notifyListeners();
      return;
    }
    final before = _mediaController.snapshotDraft(_inputController.text);
    final incoming = ComposerDraftInput.fromInput(queued.input);
    if (ComposerDraftStore.hasUiContextConflict(before, incoming)) {
      if (!_context.mounted ||
          !await confirmGenUiReplacement(
            _context,
            current: before.uiContext!,
            replacement: incoming.uiContext!,
          )) {
        return;
      }
    }
    final merged = ComposerDraftStore.merge(
      before,
      incoming,
      selectedUiContext: incoming.uiContext,
    );
    if (!before.isEmpty) {
      if (!_context.mounted || !await confirmGenUiMerge(_context, merged)) {
        return;
      }
    }
    await _inputController.flushMessageInput();
    if (_composerDisposed ||
        serial != _composerSwitch ||
        !identical(_viewModel.currentQueuedInput, queued) ||
        !before.sameValue(
          _mediaController.snapshotDraft(_inputController.text),
        ) ||
        !_inputController.value.composing.isCollapsed) {
      return;
    }
    if (_viewModel.cancelCurrentQueuedInput() == null) return;
    _applyComposerValue(merged);
    _saveComposerDraft();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_context.mounted) _inputFocus.requestFocus();
    });
    notifyListeners();
  }

  Future<void> regenerateAtMessage(
    ChatMessage message, {
    bool assistantAsNewReply = false,
    bool omitImages = false,
  }) async {
    if (currentConversation == null) return;
    final deletingTail = _context
        .read<SettingsProvider>()
        .regenerateDeleteTrailingMessages;
    final source = await _chatService.loadRegenerationSourceGroups(
      message.conversationId,
      message.id,
      assistantAsNewReply: assistantAsNewReply,
      deleteTrailingMessages: deletingTail,
    );
    if (!_context.mounted ||
        currentConversation?.id != message.conversationId) {
      return;
    }
    final affectedGroups = {
      if (source.targetGroupId != null) source.targetGroupId!,
      ...source.removedGroups,
    };
    final approved = await confirmContextSourceMutation(
      _context,
      chat: _chatService,
      conversationId: message.conversationId,
      groups: affectedGroups,
      removedGroups: source.removedGroups,
    );
    if (approved == null) return;
    _warmupSerial++;

    if (!_context.mounted) return;
    final settings = _context.read<SettingsProvider>();
    if (settings.regenerateDeleteTrailingMessages &&
        currentConversation?.id == message.conversationId) {
      final versioning = _messageGenerationService
          .calculateRegenerationVersioning(
            message: message,
            messages: messages,
            assistantAsNewReply: assistantAsNewReply,
          );
      if (versioning.lastKeep >= 0 &&
          versioning.lastKeep < messages.length - 1) {
        for (int i = versioning.lastKeep + 1; i < messages.length; i++) {
          _translations.remove(messages[i].id);
        }
      }
    }

    final success = await _viewModel.regenerateAtMessage(
      message,
      omitImages: omitImages,
      assistantAsNewReply: assistantAsNewReply,
      expectedContextState: approved,
    );
    if (success) {
      notifyListeners();
    }
  }

  Future<void> submitRecoveredAskUserAnswer(
    ChatMessage message,
    ToolUIPart part,
    AskUserResult result,
  ) async {
    final conversation = currentConversation;
    if (conversation == null ||
        _viewModel.isConversationSendInFlight(conversation.id) ||
        _chatService.contextCompression.blocksSending(conversation.id)) {
      return;
    }

    final content = result.toJsonString();
    await _chatService.upsertToolEvent(
      message.id,
      id: part.id,
      name: part.toolName,
      arguments: part.arguments,
      content: content,
    );

    final parts = List<ToolUIPart>.of(
      _streamController.getToolParts(message.id) ?? const <ToolUIPart>[],
    );
    final idx = parts.indexWhere(
      (candidate) =>
          candidate.id == part.id ||
          (candidate.id.isEmpty && candidate.toolName == part.toolName),
    );
    final answeredPart = ToolUIPart(
      id: part.id,
      toolName: part.toolName,
      arguments: part.arguments,
      content: content,
      metadata: part.metadata,
      loading: false,
    );
    if (idx >= 0) {
      parts[idx] = answeredPart;
    } else {
      parts.add(answeredPart);
    }
    _streamController.setToolParts(message.id, parts);
    streamingContentNotifier.notifyToolHeightChanged(message.id);
    notifyListeners();

    await _viewModel.continueAssistantMessageAfterToolAnswer(message);
  }

  Future<void> cancelStreaming() async {
    await _viewModel.cancelStreaming();
    notifyListeners();
  }

  // ============================================================================
  // Public Methods - Conversation Management
  // ============================================================================

  Future<void> switchConversationAnimated(String id) async {
    final serial = ++_switchSerial;
    _cancelMessageJump();
    _warmupSerial++;
    if (currentConversation?.id == id) {
      // Already on the target: the serial bump above cancels any in-flight
      // switch; reveal the current list again in case a fade-out is pending
      // or in flight. forward() is a no-op when the list is fully visible.
      if (!isDesktopPlatform) {
        unawaited(_forwardConvoFade());
      }
      _appendPendingBrowserTaskDraft(id);
      return;
    }
    _spotlightFade.reset();
    // Invalidate in-flight select-all / toggle / invert for the prior chat.
    _selectionEpoch++;
    if (_composerDrafts == null) _exitUserMessageEdit(clearDraft: true);

    if (!isDesktopPlatform) {
      // Load the target during the fade-out, then install it while hidden.
      final fadeFuture = _reverseConvoFade();
      try {
        final prepared = await _viewModel.prepareConversationSwitch(id);
        if (serial != _switchSerial) return;
        await fadeFuture;
        final committed = await _viewModel.commitConversationSwitch(
          prepared,
          isCurrent: () => serial == _switchSerial,
        );
        if (serial != _switchSerial) return;
        if (!committed) {
          // Target vanished; reveal the current list again.
          await _forwardConvoFade();
          return;
        }
      } catch (_) {
        if (serial == _switchSerial) await _forwardConvoFade();
        rethrow;
      }
      _clearSelectionState();
      notifyListeners();

      try {
        await WidgetsBinding.instance.endOfFrame;
        if (serial != _switchSerial || currentConversation?.id != id) return;
        // Resolve the real last item while the new conversation is still
        // transparent. Its first maxScrollExtent can contain lazy estimates.
        final activeScrollController = _scrollCtrl;
        if (_restoredTopic != id) {
          await activeScrollController.settleAtBottomBeforeReveal();
        }
        if (serial != _switchSerial ||
            currentConversation?.id != id ||
            !identical(_scrollCtrl, activeScrollController)) {
          return;
        }
        await _convoFadeController.forward().orCancel;
      } catch (_) {}
    } else {
      // Desktop uses the same prepare/commit atomicity as mobile, without
      // fade: current conversation/selection stay unchanged until commit.
      try {
        _convoFadeController.stop();
        _convoFadeController.value = 1.0;
      } catch (_) {}
      if (serial != _switchSerial) return;
      final prepared = await _viewModel.prepareConversationSwitch(id);
      final committed = await _viewModel.commitConversationSwitch(
        prepared,
        isCurrent: () => serial == _switchSerial,
      );
      if (!committed || serial != _switchSerial) return;
      _clearSelectionState();
      notifyListeners();
    }

    if (isDesktopPlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _inputFocus.requestFocus();
      });
    }
    if (_composerDrafts == null) _appendPendingBrowserTaskDraft(id);
  }

  Future<void> _reverseConvoFade() async {
    try {
      await _convoFadeController.reverse().orCancel;
    } catch (_) {}
  }

  Future<void> _forwardConvoFade() async {
    try {
      await _convoFadeController.forward().orCancel;
    } catch (_) {}
  }

  Future<Conversation?> createNewConversationAnimated({
    bool preserveDraft = false,
  }) async {
    // Cancel any in-flight conversation switch fetch.
    final serial = ++_switchSerial;
    _cancelMessageJump();
    final assistantId = _context.read<AssistantProvider>().currentAssistantId;
    _warmupSerial++;
    _selectionEpoch++;
    try {
      await _viewModel.flushCurrentConversationProgress();
    } catch (_) {}
    if (!_context.mounted || serial != _switchSerial) return null;
    if (_composerDrafts == null) {
      _exitUserMessageEdit(clearDraft: !preserveDraft);
    }
    if (!isDesktopPlatform) {
      try {
        await _convoFadeController.reverse().orCancel;
      } catch (_) {}
    }
    if (!_context.mounted || serial != _switchSerial) return null;
    final conversation = await _createNewConversation(
      preserveDraft: preserveDraft,
      assistantId: assistantId,
    );
    if (conversation == null ||
        !_context.mounted ||
        serial != _switchSerial ||
        currentConversation?.id != conversation.id) {
      return conversation;
    }
    if (!isDesktopPlatform) {
      try {
        await WidgetsBinding.instance.endOfFrame;
        if (serial != _switchSerial) return conversation;
        await _convoFadeController.forward().orCancel;
      } catch (_) {}
    }
    if (isDesktopPlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_context.mounted && serial == _switchSerial) {
          _inputFocus.requestFocus();
        }
      });
    }
    return conversation;
  }

  Future<Conversation?> _createNewConversation({
    bool preserveDraft = false,
    bool fresh = false,
    String? assistantId,
  }) async {
    if (_composerDrafts == null) {
      _exitUserMessageEdit(clearDraft: !preserveDraft);
    }
    _translations.clear();
    final previousId = currentConversation?.id;
    final conversation = await _viewModel.createNewConversation(
      assistantId: assistantId,
      fresh: fresh,
    );
    if (conversation == null || currentConversation?.id != conversation.id) {
      return conversation;
    }
    if (currentConversation?.id != null &&
        currentConversation!.id != previousId) {
      _clearSelectionState();
    }
    notifyListeners();
    _scrollToBottomSoon(animate: false);
    return conversation;
  }

  /// Clears selection chrome without notifying.
  ///
  /// Bumps the selection epoch so in-flight select-all / toggle / invert
  /// results cannot write into the next conversation.
  void _clearSelectionState() {
    _selectionEpoch++;
    _selecting = false;
    _selectedItems.clear();
    _selectableProjectionIds = null;
  }

  Future<void> clearContext() async {
    await _viewModel.clearContext();
    notifyListeners();
  }

  /// Sets or clears the current conversation's model override.
  ///
  /// Passing null for both makes the conversation follow the assistant again.
  Future<void> setConversationModel({
    String? providerKey,
    String? modelId,
  }) async {
    await _viewModel.setConversationModel(
      providerKey: providerKey,
      modelId: modelId,
    );
    notifyListeners();
  }

  Future<CarrySelection> previewCarriedMessages(
    String id,
    CompressContextOptions options,
    CompressionConfig config,
  ) async {
    final request = await _viewModel.buildCompressionRequest(
      id,
      options: options,
      configOverride: config,
    );
    return _chatService.contextCompression.previewCarried(id, request);
  }

  Future<CompressionRequestPreview> previewCompressionRequest(
    String id,
    CompressContextOptions options,
    CompressionConfig config, {
    required Future<ConversationContextHistory> history,
  }) => _viewModel.previewCompressionRequest(
    id,
    options,
    config,
    history: history,
  );

  Future<bool> retryCompressionOverflow(
    ChatMessage failed,
    List<MessagePart> originalParts,
  ) => _viewModel.compressAndRetryContext(failed, originalParts: originalParts);

  Future<String?> compressContext({
    required CompressContextOptions options,
    String? targetConversationId,
    String? beforeMessageId,
    Set<String>? effectiveMessageIds,
  }) => _viewModel.compressContext(
    options: options,
    targetConversationId: targetConversationId,
    beforeMessageId: beforeMessageId,
    effectiveMessageIds: effectiveMessageIds,
  );

  // ============================================================================
  // Public Methods - Message Operations
  // ============================================================================

  Future<void> deleteMessageVersions(
    ChatMessage message,
    MessageVersionDeleteScope scope,
  ) async {
    final gid = ContextHistory.group(message);
    final versions = await _chatService.loadMessageVersionHeaders(
      message.conversationId,
      {gid},
    );
    if (!_context.mounted ||
        currentConversation?.id != message.conversationId ||
        !versions.any((version) => version.id == message.id)) {
      return;
    }
    final deletedIds = switch (scope) {
      MessageVersionDeleteScope.current => {message.id},
      MessageVersionDeleteScope.others => {
        for (final version in versions)
          if (version.id != message.id) version.id,
      },
      MessageVersionDeleteScope.all =>
        versions.map((version) => version.id).toSet(),
    };
    if (deletedIds.isEmpty) return;
    final favorites = await _context
        .read<MessageFavoritesProvider?>()
        ?.countAmong(deletedIds);
    if (!_context.mounted ||
        currentConversation?.id != message.conversationId) {
      return;
    }
    final confirmed = await confirmMessageVersionDeletion(
      _context,
      scope,
      deletedIds.length,
      favorites: favorites ?? 0,
    );
    if (!confirmed || !_context.mounted) return;

    final removesGroup = deletedIds.length == versions.length;
    String? approved;
    if (scope != MessageVersionDeleteScope.others) {
      approved = await confirmContextSourceMutation(
        _context,
        deleting: true,
        chat: _chatService,
        conversationId: message.conversationId,
        groups: {gid},
        removedGroups: removesGroup ? {gid} : {},
      );
      if (approved == null) return;
    }
    final keepAtBottom = _scrollCtrl.isNearBottom();
    int? preserveRequest;
    if (removesGroup && _shouldAnimateSlotRemoval(message)) {
      preserveRequest = await _playSlotRemovalAnimation(
        gid,
        keepAtBottom: keepAtBottom,
      );
    }
    try {
      final removedIds = await _viewModel.deleteMessageVersions(
        message: message,
        versionsBefore: versions,
        deletedMessageIds: deletedIds,
        expectedContextState: approved,
      );
      if (scope == MessageVersionDeleteScope.others &&
          removedIds.isEmpty &&
          _context.mounted &&
          currentConversation?.id == message.conversationId) {
        showAppSnackBar(
          _context,
          message: AppLocalizations.of(_context)!.contextChanged,
          type: NotificationType.warning,
        );
      }
      for (final id in removedIds) {
        _translations.remove(id);
      }
    } finally {
      _settleAfterSlotRemoval(
        gid,
        conversationId: message.conversationId,
        keepAtBottom: keepAtBottom,
        preserveRequest: preserveRequest,
      );
    }
  }

  /// Clears the removal-animation state for [gid] and settles the scroll
  /// position.
  ///
  /// Runs from a `finally`: when the deletion itself fails the slot must not
  /// stay collapsed in [_removingSlotIds] and an armed distance-preserving
  /// request must still be released, otherwise the list keeps snapping back
  /// to the preserved offset. The scroll adjustments are skipped when the
  /// user switched away from [conversationId] mid-deletion — they would
  /// target the newly opened conversation's list instead.
  void _settleAfterSlotRemoval(
    String gid, {
    required String conversationId,
    required bool keepAtBottom,
    required int? preserveRequest,
  }) {
    _removingSlotIds.remove(gid);
    if (currentConversation?.id == conversationId) {
      if (keepAtBottom && preserveRequest == null) {
        _scrollCtrl.positionAtBottomOnNextLayout();
      }
      _finishPreserveDistanceAfterFrame(preserveRequest);
    }
    notifyListeners();
  }

  /// Whether removing [message]'s slot should play the fade-and-collapse
  /// animation.
  ///
  /// Skipped when the platform asks for reduced motion, and for slots taller
  /// than the viewport: collapsing a screen-filling message reads as violent
  /// scrolling rather than a splice, so such slots are removed instantly and
  /// the anchor restore keeps the surrounding content still.
  bool _shouldAnimateSlotRemoval(ChatMessage message) {
    if (_removalAnimationsDisabled) return false;
    final index = _chatController.indexOfCollapsedMessageId(message.id);
    if (index < 0) return false;
    final listController = _scrollCtrl.messageListController;
    if (!listController.isAttached ||
        index >= listController.numberOfItems ||
        !_scrollController.hasClients) {
      return false;
    }
    final extent = listController.extentForIndex(index).$1;
    return extent <= _scrollController.position.viewportDimension;
  }

  /// Flags [slotId] as animating out and waits for the animation to finish.
  ///
  /// When the timeline sits near its bottom, the collapse would otherwise
  /// drag the content away from the tail frame by frame, so the scroll
  /// position keeps its distance from the end for the whole animation; the
  /// returned request must be released with
  /// [_finishPreserveDistanceAfterFrame] once the deletion has been applied.
  Future<int?> _playSlotRemovalAnimation(
    String slotId, {
    required bool keepAtBottom,
  }) async {
    int? preserveRequest;
    final scrollController = _scrollController;
    if (keepAtBottom &&
        scrollController is scroll_ctrl.ChatAutoFollowScrollController) {
      preserveRequest = scrollController
          .requestPreserveDistanceFromEndDuringLayout();
    }
    _removingSlotIds.add(slotId);
    notifyListeners();
    // One extra frame of margin so the collapse has fully painted before the
    // slot's data is removed.
    await Future.delayed(
      ChatLayoutConstants.slotRemovalAnimationDuration +
          const Duration(milliseconds: 16),
    );
    return preserveRequest;
  }

  void _finishPreserveDistanceAfterFrame(int? request) {
    if (request == null) return;
    final scrollController = _scrollController;
    if (scrollController is! scroll_ctrl.ChatAutoFollowScrollController) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scrollController.finishPreserveDistanceFromEndDuringLayout(request);
    });
  }

  bool get _removalAnimationsDisabled {
    final context = _context;
    if (!context.mounted) return true;
    return MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  Future<void> deleteSelectedMessages({required bool deleteAllVersions}) async {
    final selectedMessageIds = Set<String>.of(_selectedItems);
    if (selectedMessageIds.isEmpty) return;

    final conversationId = currentConversation?.id;
    if (conversationId == null) return;
    // Retry a changed group with a fresh confirmation of its context impact.
    // The write transaction also checks membership while an edit's publication
    // to the service cache can still be in flight.
    for (var attempt = 0; attempt < 2; attempt++) {
      final plan = await _viewModel.planMessageDeletion(
        conversationId: conversationId,
        messageIds: selectedMessageIds,
        deleteAllVersions: deleteAllVersions,
      );
      if (!_context.mounted) return;
      final approved = await confirmContextSourceMutation(
        _context,
        deleting: true,
        chat: _chatService,
        conversationId: conversationId,
        removedGroups: plan.clearedVersionSelectionGroupIds,
        groups: plan.groups.keys.toSet(),
      );
      if (approved == null || !_context.mounted) return;
      final keepAtBottom = _scrollCtrl.isNearBottom();
      _selectionEpoch++;
      final removed = await _viewModel.deleteMessages(
        expectedContextState: approved,
        conversationId: conversationId,
        plan: plan,
      );
      if (removed.isEmpty && !plan.isEmpty) continue;
      for (final id in removed) {
        _translations.remove(id);
      }
      if (currentConversation?.id != conversationId) return;
      _selecting = false;
      _selectedItems.clear();
      _selectableProjectionIds = null;
      if (keepAtBottom) _scrollCtrl.positionAtBottomOnNextLayout();
      notifyListeners();
      return;
    }
    if (_context.mounted && currentConversation?.id == conversationId) {
      showAppSnackBar(
        _context,
        message: AppLocalizations.of(_context)!.contextChanged,
        type: NotificationType.warning,
      );
    }
  }

  Future<void> forkConversation(ChatMessage message) async {
    if (currentConversation == null) return;
    if (!isDesktopPlatform) {
      await _convoFadeController.reverse();
    }

    await _viewModel.forkConversation(message);
    notifyListeners();
    try {
      await WidgetsBinding.instance.endOfFrame;
    } catch (_) {}
    _scrollToBottom(animate: false);
    if (!isDesktopPlatform) {
      await _convoFadeController.forward();
    }
  }

  Future<void> editMessage(ChatMessage message) async {
    if (message.role == 'user') {
      await startUserMessageEdit(message);
      return;
    }

    final ctx = _context;
    if (!ctx.mounted) return;
    final keepThinkingAndToolCards = ctx
        .read<SettingsProvider>()
        .keepThinkingAndToolCardsWhenEditingAssistant;
    final isDesktop = isDesktopPlatform;
    final Future<MessageEditResult?> future = isDesktop
        ? showMessageEditDesktopDialog(ctx, message: message)
        : showMessageEditSheet(ctx, message: message);
    final MessageEditResult? result = await future;
    if (result == null) return;
    if (!_context.mounted) return;
    final approved = await confirmContextSourceMutation(
      _context,
      chat: _chatService,
      conversationId: message.conversationId,
      groups: {ContextHistory.group(message)},
    );
    if (approved == null) return;

    if (currentConversation != null) {
      await _chatService.clearConversationSuggestions(currentConversation!.id);
      _viewModel.updateCurrentConversation(
        _chatService.getConversation(currentConversation!.id),
      );
    }

    final newMsg = await _chatService.appendMessageVersion(
      expectedContextState: approved,
      messageId: message.id,
      content: result.content,
      parts: message.role == 'assistant' && !keepThinkingAndToolCards
          ? ChatMessage.partsWithoutThinkingAndToolCards(
              message.parts,
              result.content,
            )
          : null,
    );
    if (newMsg == null) return;

    if (await _chatController.openAroundPersistedMessage(newMsg)) {
      _viewModel.restoreMessageUiState();
    }
    final gid = (newMsg.groupId ?? newMsg.id);
    versionSelections[gid] = newMsg.version;
    notifyListeners();

    if (!result.shouldSend) return;
    if (message.role == 'assistant') {
      await regenerateAtMessage(newMsg, assistantAsNewReply: true);
    }
  }

  Future<void> startUserMessageEdit(ChatMessage message) async {
    final ctx = _context;
    if (!ctx.mounted || _mediaController.restoringDraft) return;
    if (message.role != 'user') {
      final l10n = AppLocalizations.of(ctx)!;
      showAppSnackBar(
        ctx,
        message: l10n.userMessageEditUnsupportedSnackbar,
        type: NotificationType.warning,
      );
      return;
    }

    final bindingSerial = _composerSwitch;
    await _inputController.flushMessageInput();
    if (!ctx.mounted || bindingSerial != _composerSwitch) return;
    final hasDraft =
        _inputController.text.trim().isNotEmpty ||
        _mediaController.hasDraftMedia ||
        _mediaController.hasUiContext;
    if (hasDraft &&
        (_composerDrafts == null ||
            isTemporaryConversation ||
            _userMessageEditState != null)) {
      final overwrite = await _confirmOverwriteInputDraft(ctx);
      if (overwrite != true) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!ctx.mounted) return;
    }

    if (currentConversation?.id != message.conversationId) return;
    _enterUserMessageEdit(message);
  }

  void cancelUserMessageEdit() {
    _exitUserMessageEdit(clearDraft: true);
  }

  void focusUserMessageEditInput() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_context.mounted) return;
      _inputFocus.requestFocus();
    });
  }

  Future<void> saveUserMessageEditOnly() async {
    final serial = _composerSwitch;
    final originalEdit = _userMessageEditState;
    await _inputController.flushMessageInput();
    if (_composerDisposed ||
        serial != _composerSwitch ||
        !identical(originalEdit, _userMessageEditState)) {
      return;
    }
    final editState = _userMessageEditState;
    if (editState == null ||
        _mediaController.restoringDraft ||
        _mediaController.hasUnreadyImages) {
      return;
    }
    var input = _mediaController.snapshotInput(_inputController.text);
    if (input.isEmpty) {
      return;
    }
    final owner = _composerOwner;
    final drafts = _composerDrafts;
    if (owner != null &&
        drafts != null &&
        !_chatService.isTemporaryConversation(owner)) {
      if (drafts.submitting.contains(owner)) return;
      final snapshot = _mediaController.snapshotDraft(_inputController.text);
      final bindingSerial = _composerSwitch;
      DraftSubmission? submission;
      _mediaController.restoringDraft = true;
      _applyingComposer = true;
      notifyListeners();
      try {
        submission = await drafts.beginSubmission(owner, snapshot);
        input = await drafts.prepareSubmissionInput(
          snapshot.toInput(submission: submission),
        );
        final newMessage = await _saveEditedUserMessageVersion(
          input,
          editState,
        );
        if (newMessage == null) {
          await _recoverComposerSubmission(owner);
          return;
        }
        await _finishComposerSubmission(submission);
      } catch (_) {
        if (submission != null && await drafts.wasSubmitted(submission.id)) {
          await _finishComposerSubmission(submission);
        } else {
          await _recoverComposerSubmission(owner);
        }
      } finally {
        drafts.submissionIdle(owner);
        if (!_composerDisposed &&
            _composerOwner == owner &&
            _composerSwitch == bindingSerial) {
          _applyingComposer = false;
          _mediaController.restoringDraft = false;
        }
        if (!_composerDisposed) notifyListeners();
      }
      return;
    }
    final newMsg = await _saveEditedUserMessageVersion(input, editState);
    if (newMsg == null) return;
    _exitUserMessageEdit(clearDraft: true);
  }

  void _enterUserMessageEdit(ChatMessage message) {
    final draining = _drainComposerInput();
    if (draining != null) {
      final serial = _composerSwitch;
      unawaited(
        draining.then((_) {
          if (!_composerDisposed &&
              serial == _composerSwitch &&
              currentConversation?.id == message.conversationId) {
            _enterUserMessageEdit(message);
          }
        }),
      );
      return;
    }
    final input = _messageBuilderService.parseInputFromMessage(
      message,
      includeMediaFilePathsAsImages: false,
    );
    final messageId = message.id;
    final owner = _composerOwner;
    if (owner != null && !_chatService.isTemporaryConversation(owner)) {
      _saveComposerDraft();
      _composerDrafts?.beginEdit(
        owner,
        message.id,
        ComposerDraftInput.fromInput(input),
      );
    }
    _applyComposerValue(ComposerDraftInput.fromInput(input));
    _userMessageEditState = UserMessageEditState(
      messageId: message.id,
      previewText: input.text.isNotEmpty ? input.text : message.content.trim(),
    );
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_context.mounted) return;
      if (_userMessageEditState?.messageId != messageId) return;
      _inputFocus.requestFocus();
    });
  }

  void _exitUserMessageEdit({
    required bool clearDraft,
    DraftSubmission? completedEdit,
  }) {
    if (_userMessageEditState == null) return;
    final draining = _drainComposerInput();
    if (draining != null) {
      final serial = _composerSwitch;
      final message = _userMessageEditState;
      unawaited(
        draining.then((_) {
          if (_composerDisposed ||
              serial != _composerSwitch ||
              !identical(message, _userMessageEditState)) {
            return;
          }
          // Native input accepted after sending may have filled the edit.
          if (completedEdit != null &&
              !_canFinishSubmittedEdit(completedEdit)) {
            return;
          }
          _exitUserMessageEdit(
            clearDraft: clearDraft,
            completedEdit: completedEdit,
          );
        }),
      );
      return;
    }
    _userMessageEditState = null;
    final owner = _composerOwner;
    if (_composerDrafts != null &&
        owner != null &&
        !_chatService.isTemporaryConversation(owner)) {
      _composerDrafts!.endEdit(owner);
      _applyComposerValue(
        _composerDrafts!.peek(owner)!.compose,
        completedEdit: completedEdit,
      );
      notifyListeners();
      return;
    }
    if (clearDraft) {
      _mediaController.clearDraft();
    }
    notifyListeners();
    if (PlatformUtils.isMobileTarget) {
      dismissKeyboard();
    }
  }

  Future<void> stageUiDraft(UiDraftRequest request) {
    final serial = _composerSwitch;
    final edit = _userMessageEditState;
    return stageUiComposerDraft(
      _context,
      request: request,
      target: _mediaController.capture(),
      isCurrent: () =>
          !_composerDisposed &&
          serial == _composerSwitch &&
          identical(edit, _userMessageEditState) &&
          currentQueuedInput == null &&
          currentConversation?.id == request.conversationId,
    );
  }

  Future<ChatMessage?> _saveEditedUserMessageVersion(
    ChatInputData input,
    UserMessageEditState editState,
  ) async {
    final conversation = input.draftSubmission == null
        ? currentConversation
        : _chatService.getConversation(input.draftSubmission!.conversationId);
    if (conversation == null) return null;
    final original = (await _chatService.loadMessagesByIds([
      editState.messageId,
    ])).firstOrNull;
    if (original == null) return null;
    if (!_context.mounted) return null;
    final approved = await confirmContextSourceMutation(
      _context,
      chat: _chatService,
      conversationId: conversation.id,
      groups: {ContextHistory.group(original)},
    );
    if (approved == null) return null;
    if (!_context.mounted) return null;
    final assistants = _context.read<AssistantProvider>();
    final assistant = assistants.resolveConversationAssistant(
      conversation.assistantId,
    );
    final omittedText = AppLocalizations.of(_context)!.genuiChipOmitted;
    final parts = await MessageGenerationService.buildPersistedUserMessageParts(
      input,
      assistant: assistant,
    );

    await _chatService.clearConversationSuggestions(conversation.id);
    if (currentConversation?.id == conversation.id) {
      _viewModel.updateCurrentConversation(
        _chatService.getConversation(conversation.id),
      );
    }

    final newMsg = await _chatService.appendMessageVersion(
      expectedContextState: approved,
      messageId: editState.messageId,
      parts: parts,
      quotes: input.quotes,
      draftSubmission: input.draftSubmission,
      uiContext: input.uiContext == null
          ? null
          : UiContextSubmission(input.uiContext!, omittedText: omittedText),
    );
    if (newMsg == null) return null;
    if (currentConversation?.id != conversation.id) return newMsg;

    if (await _chatController.openAroundPersistedMessage(newMsg)) {
      _viewModel.restoreMessageUiState();
    }
    final gid = newMsg.groupId ?? newMsg.id;
    versionSelections[gid] = newMsg.version;
    notifyListeners();
    return newMsg;
  }

  Future<bool?> _confirmOverwriteInputDraft(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.userMessageEditOverwriteTitle),
        content: Text(l10n.userMessageEditOverwriteContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.homePageCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.modelDetailSheetConfirmButton),
          ),
        ],
      ),
    );
  }

  Future<void> translateMessage(ChatMessage message) async {
    final ctx = _scaffoldKey.currentContext ?? _context;
    final l10n = AppLocalizations.of(ctx)!;

    final result = await _translationService.translateMessage(
      message: message,
      onTranslationStarted: () {
        final loadingMessage = message.copyWith(
          translation: l10n.homePageTranslating,
        );
        final index = messages.indexWhere((m) => m.id == message.id);
        if (index != -1) {
          messages[index] = loadingMessage;
        }
        // Messages are mutated externally; invalidate ChatController caches so
        // collapsed/grouped views reflect updates immediately.
        _chatController.invalidateCache();
        _translations[message.id] = TranslationData();
        onFindTextChanged?.call(message.id);
        notifyListeners();
      },
      onTranslationUpdate: (translation) {
        final updatingMessage = message.copyWith(translation: translation);
        final index = messages.indexWhere((m) => m.id == message.id);
        if (index != -1) {
          messages[index] = updatingMessage;
        }
        _chatController.invalidateCache();
        onFindTextChanged?.call(message.id);
        notifyListeners();
      },
      onTranslationCleared: () {
        final clearedMessage = message.copyWith(translation: '');
        final index = messages.indexWhere((m) => m.id == message.id);
        if (index != -1) {
          messages[index] = clearedMessage;
        }
        _chatController.invalidateCache();
        _translations.remove(message.id);
        onFindTextChanged?.call(message.id);
        notifyListeners();
      },
    );

    onFindGenerationFinished?.call(message.conversationId);
    if (result.isCancelled) return;
    if (!ctx.mounted) return;

    if (result.type == TranslationResultType.noModelConfigured) {
      showAppSnackBar(
        ctx,
        message: l10n.homePagePleaseSetupTranslateModel,
        type: NotificationType.warning,
      );
      return;
    }

    if (result.type == TranslationResultType.error) {
      showAppSnackBar(
        ctx,
        message: l10n.homePageTranslateFailed(result.errorMessage ?? ''),
        type: NotificationType.error,
      );
    }
  }

  Future<void> _handleAssistantMessageFinished(ChatMessage message) async {
    if (!_context.mounted || message.role != 'assistant') return;
    final settings = _context.read<SettingsProvider>();
    if (settings.ttsAutoPlayAssistantReplies) {
      await _speakAssistantMessage(message, autoPlay: true);
    }
  }

  @visibleForTesting
  Future<void> debugHandleAssistantMessageFinished(ChatMessage message) =>
      _handleAssistantMessageFinished(message);

  int _speechProjectionEpoch = 0;

  Future<void> speakMessage(ChatMessage message, {bool regenerate = false}) =>
      _speakAssistantMessage(message, autoPlay: false, regenerate: regenerate);

  Future<void> _speakAssistantMessage(
    ChatMessage message, {
    required bool autoPlay,
    bool regenerate = false,
  }) async {
    final epoch = ++_speechProjectionEpoch;
    final tts = _context.read<TtsProvider>();
    if (!autoPlay && !regenerate && tts.playbackState.isActive) {
      await tts.stop();
      return;
    }

    if (PlatformUtils.isDesktopTarget) {
      final sp = _context.read<SettingsProvider>();
      final hasNetworkTts = sp.selectedTtsService != null;
      if (!hasNetworkTts && !tts.isAvailable) {
        showAppSnackBar(
          _context,
          message: AppLocalizations.of(_context)!.desktopTtsPleaseAddProvider,
          type: NotificationType.warning,
        );
        return;
      }
    }

    final sp = _context.read<SettingsProvider>();
    final mode = sp.ttsTextSelectionMode;
    final projected = await readUiMessageText(_context, message);
    if (projected == null ||
        !_context.mounted ||
        _composerDisposed ||
        epoch != _speechProjectionEpoch) {
      return;
    }
    final text = projected.hasUi
        ? projected.speech(mode)
        : TtsTextSelection.stripMarkdown(
            TtsTextSelection.apply(message.content, mode: mode),
          );
    if (text.trim().isEmpty) {
      if (regenerate) {
        showAppSnackBar(
          _context,
          message: AppLocalizations.of(_context)!.ttsNoReadableText,
        );
      }
      return;
    }
    // Automatic narration acknowledges preparation, so ChatActions can release
    // generation resources while the independent speech session keeps running.
    await tts.speak(
      text,
      messageId: message.id,
      regenerate: regenerate,
      waitForCompletion: !autoPlay,
      plainText: true,
    );
  }

  void startMessageSelection({
    required int messageIndex,
    required List<ChatMessage> messageList,
  }) {
    dismissKeyboard();
    _selectionEpoch++;
    _selecting = true;
    _selectedItems.clear();
    _selectableProjectionIds = null;

    if (messageIndex < 0 || messageIndex >= messageList.length) {
      notifyListeners();
      return;
    }

    final anchor = messageList[messageIndex];
    const userRole = 'user';
    const assistantRole = 'assistant';

    int? findPrevRoleIndex(int start, String role) {
      for (int i = start; i >= 0; i--) {
        if (messageList[i].role == role) return i;
      }
      return null;
    }

    int? findNextRoleIndex(int start, String role) {
      for (int i = start; i < messageList.length; i++) {
        if (messageList[i].role == role) return i;
      }
      return null;
    }

    void addIfSelectable(int? index) {
      if (index == null) return;
      final m = messageList[index];
      if (m.role == userRole || m.role == assistantRole) {
        _selectedItems.add(m.id);
      }
    }

    if (anchor.role == assistantRole) {
      addIfSelectable(messageIndex);
      addIfSelectable(findPrevRoleIndex(messageIndex - 1, userRole));
    } else if (anchor.role == userRole) {
      addIfSelectable(messageIndex);
      addIfSelectable(findNextRoleIndex(messageIndex + 1, assistantRole));
    } else {
      addIfSelectable(findPrevRoleIndex(messageIndex, userRole));
      addIfSelectable(findNextRoleIndex(messageIndex, assistantRole));
    }

    if (_selectedItems.isEmpty &&
        (anchor.role == userRole || anchor.role == assistantRole)) {
      _selectedItems.add(anchor.id);
    }
    notifyListeners();
  }

  /// True when every known selectable projection id is selected.
  ///
  /// Uses the cache filled by async full-projection selection ops. Before that
  /// cache exists, falls back to the loaded window only.
  bool get allSelectableMessagesSelected {
    final cached = _selectableProjectionIds;
    if (cached != null) {
      return cached.isNotEmpty && cached.every(_selectedItems.contains);
    }
    final selectable = _chatController
        .allCollapsedMessagesForCurrentConversation()
        .where((m) => m.role == 'user' || m.role == 'assistant');
    return selectable.isNotEmpty &&
        selectable.every((m) => _selectedItems.contains(m.id));
  }

  /// True when a selected group may have multiple versions.
  ///
  /// Uses the loaded collapsed window + [ChatController.groupedMessages]
  /// (filled by visible-group preload). Never walks full conversation order /
  /// [getMessagesRange] just to render the delete action bar. When group
  /// preload is incomplete / unknown — including selected ids outside the
  /// loaded window — conservatively returns true so both delete options stay
  /// available; final delete still uses async DB paths.
  bool get selectedMessagesIncludeMultipleVersions {
    final conversation = currentConversation;
    if (conversation == null || _selectedItems.isEmpty) return false;
    final groupIds = _selectedSelectionGroupIds();
    if (groupIds.isEmpty) return false;

    final loaded = [
      for (final group in groupIds) ...?_chatController.groupedMessages[group],
    ];
    final counts = <String, int>{};
    for (final message in loaded) {
      final groupId = message.groupId ?? message.id;
      counts.update(groupId, (value) => value + 1, ifAbsent: () => 1);
    }

    for (final groupId in groupIds) {
      final known = counts[groupId] ?? 0;
      if (known > 1) return true;
      // Incomplete preload: do not treat unknown as single-version.
      if (known == 0) return true;
      for (final message in _chatController.collapsedMessages) {
        if ((message.groupId ?? message.id) != groupId) continue;
        if (message.version > 0 ||
            _chatController.versionSelections.containsKey(groupId)) {
          return true;
        }
      }
    }
    return false;
  }

  Set<String> _selectedSelectionGroupIds() {
    if (_selectedItems.isEmpty) return const <String>{};
    final windowMessages = _chatController
        .allCollapsedMessagesForCurrentConversation();
    final windowIds = {for (final message in windowMessages) message.id};
    // Out-of-window selections are unknown for versioning — surface a
    // synthetic group key so callers treat them as potentially multi-version.
    final groupIds = <String>{
      for (final message in windowMessages)
        if (_selectedItems.contains(message.id)) message.groupId ?? message.id,
    };
    for (final id in _selectedItems) {
      if (!windowIds.contains(id)) {
        groupIds.add(id);
      }
    }
    return groupIds;
  }

  void selectAll() {
    unawaited(_selectAllProjected());
  }

  Future<void> _selectAllProjected() async {
    final epoch = _selectionEpoch;
    final conversationId = currentConversation?.id;
    if (conversationId == null) return;
    final collapsed = await _chatController
        .loadAllCollapsedMessagesForCurrentConversation();
    if (!_selectionWriteStillValid(epoch, conversationId)) return;
    final selectable = <String>{};
    for (final m in collapsed) {
      if (m.role == 'user' || m.role == 'assistant') {
        selectable.add(m.id);
        _selectedItems.add(m.id);
      }
    }
    _selectableProjectionIds = selectable;
    notifyListeners();
  }

  void toggleSelectAll() {
    unawaited(_toggleSelectAllProjected());
  }

  Future<void> _toggleSelectAllProjected() async {
    final epoch = _selectionEpoch;
    final conversationId = currentConversation?.id;
    if (conversationId == null) return;
    final collapsed = await _chatController
        .loadAllCollapsedMessagesForCurrentConversation();
    if (!_selectionWriteStillValid(epoch, conversationId)) return;
    final selectable = collapsed
        .where((m) => m.role == 'user' || m.role == 'assistant')
        .toList();
    if (selectable.isEmpty) return;

    _selectableProjectionIds = {for (final m in selectable) m.id};
    final allSelected = selectable.every((m) => _selectedItems.contains(m.id));
    if (allSelected) {
      for (final m in selectable) {
        _selectedItems.remove(m.id);
      }
    } else {
      for (final m in selectable) {
        _selectedItems.add(m.id);
      }
    }
    notifyListeners();
  }

  void invertSelection() {
    unawaited(_invertProjectedSelection());
  }

  Future<void> _invertProjectedSelection() async {
    final epoch = _selectionEpoch;
    final conversationId = currentConversation?.id;
    if (conversationId == null) return;
    final collapsed = await _chatController
        .loadAllCollapsedMessagesForCurrentConversation();
    if (!_selectionWriteStillValid(epoch, conversationId)) return;
    final selectable = <String>{};
    for (final m in collapsed) {
      if (m.role != 'user' && m.role != 'assistant') continue;
      selectable.add(m.id);
      if (_selectedItems.contains(m.id)) {
        _selectedItems.remove(m.id);
      } else {
        _selectedItems.add(m.id);
      }
    }
    _selectableProjectionIds = selectable;
    notifyListeners();
  }

  bool _selectionWriteStillValid(int epoch, String conversationId) {
    return _selecting &&
        epoch == _selectionEpoch &&
        currentConversation?.id == conversationId;
  }

  Future<List<ChatMessage>> _selectedCollapsedMessages(
    Set<String> selectedIds,
  ) async {
    final convo = currentConversation;
    if (convo == null) return const <ChatMessage>[];
    final projections = await _chatController
        .loadAllCollapsedMessagesForCurrentConversation();
    final ids = [
      for (final message in projections)
        if (selectedIds.contains(message.id)) message.id,
    ];
    final storedMessages = await _chatService.loadMessagesByIds(ids);
    final storedById = {
      for (final message in storedMessages) message.id: message,
    };
    return [
      for (final id in ids)
        if (storedById[id] != null) storedById[id]!,
    ];
  }

  Future<void> exportSelectedMessages() async {
    final convo = currentConversation;
    if (convo == null || !_selecting || _openingSelectionExport) return;
    final context = _context;
    final epoch = _selectionEpoch;
    final selectedIds = Set<String>.of(_selectedItems);
    _openingSelectionExport = true;
    try {
      final selected = await _selectedCollapsedMessages(selectedIds);
      if (!context.mounted || !_selectionWriteStillValid(epoch, convo.id)) {
        return;
      }
      if (selected.isEmpty) {
        final l10n = AppLocalizations.of(context)!;
        showAppSnackBar(
          context,
          message: l10n.homePageSelectMessagesToShare,
          type: NotificationType.info,
        );
        return;
      }
      // Keep the selection while choosing a format, cancelling a picker, or
      // returning from an image preview so another action can use the same ids.
      await showChatExportSheet(
        context,
        conversation: convo,
        selectedMessages: selected,
      );
    } finally {
      _openingSelectionExport = false;
    }
  }

  void cancelSelection() {
    _selectionEpoch++;
    _selecting = false;
    _selectedItems.clear();
    _selectableProjectionIds = null;
    notifyListeners();
  }

  void toggleSelection(String messageId, bool selected) {
    if (selected) {
      _selectedItems.add(messageId);
    } else {
      _selectedItems.remove(messageId);
    }
    notifyListeners();
  }

  // ============================================================================
  // Public Methods - Version Management
  // ============================================================================

  Future<void> setSelectedVersion(
    String groupId,
    int version, {
    bool Function()? stillCurrent,
  }) async {
    final conversationId = currentConversation?.id;
    if (conversationId == null) return;
    if (!_context.mounted) return;
    final approved = await confirmContextSourceMutation(
      _context,
      chat: _chatService,
      conversationId: conversationId,
      groups: {groupId},
    );
    if (approved == null ||
        currentConversation?.id != conversationId ||
        stillCurrent?.call() == false) {
      return;
    }
    await _chatController.setSelectedVersion(
      groupId,
      version,
      expectedContextState: approved,
    );
    for (final message in _chatController.collapsedMessages) {
      if ((message.groupId ?? message.id) == groupId) {
        _restoreAssistantMessageUiState(message);
        break;
      }
    }
    notifyListeners();
  }

  List<ChatMessage> collapseVersions(List<ChatMessage> items) {
    return _chatController.collapseVersions(items);
  }

  Future<List<ChatMessage>> allMessagesForCurrentConversationContext() {
    return _chatController.allMessagesForCurrentConversationContext();
  }

  // ============================================================================
  // Public Methods - UI State
  // ============================================================================

  /// Read the same published snapshot as the streaming bubble, including
  /// reasoning steps and text split positions that may precede the DB checkpoint.
  ChatMessage conversationFindStreamSnapshot(ChatMessage message) {
    final id = message.id;
    final data = streamingContentNotifier.getNotifier(id).value;
    final splits = contentSplits[id];
    final segments = reasoningSegments[id];
    return message.copyWith(
      parts: data.parts,
      content: data.parts == null && data.content.isNotEmpty
          ? data.content
          : null,
      reasoningText: data.reasoningText,
      reasoningSegmentsJson:
          segments == null && data.contentSplitOffsets == null && splits == null
          ? null
          : _streamController.serializeReasoningSegmentsWithSplits(
              segments ?? [],
              contentSplitOffsets: data.contentSplitOffsets ?? splits?.offsets,
              reasoningCountAtSplit:
                  data.reasoningCountAtSplit ?? splits?.reasoningCounts,
              toolCountAtSplit: data.toolCountAtSplit ?? splits?.toolCounts,
            ),
    );
  }

  void ensureReasoningExpanded(String messageId) {
    if (reasoning[messageId]?.expanded == false) toggleReasoning(messageId);
  }

  void ensureReasoningSegmentExpanded(String messageId, int index) {
    final segments = reasoningSegments[messageId];
    if (segments != null &&
        index >= 0 &&
        index < segments.length &&
        !segments[index].expanded) {
      toggleReasoningSegment(messageId, index);
    }
  }

  void ensureTranslationExpanded(String messageId) {
    final state = _translations[messageId];
    if (state != null && !state.expanded) {
      state.expanded = true;
      notifyListeners();
    }
  }

  void toggleReasoning(String messageId) {
    final r = reasoning[messageId];
    if (r != null) {
      r.expanded = !r.expanded;
      // Check if reasoning is still loading (finishedAt == null means streaming)
      // This is O(1) - no list traversal needed
      final isStillStreaming = r.finishedAt == null && r.text.isNotEmpty;
      if (isStillStreaming && streamingContentNotifier.hasNotifier(messageId)) {
        // For actively streaming messages, use lightweight notifier update
        streamingContentNotifier.forceRebuild(messageId);
      } else {
        // For non-streaming messages, trigger full page rebuild
        notifyListeners();
      }
    }
  }

  void toggleTranslation(String messageId) {
    final t = _translations[messageId];
    if (t != null) {
      t.expanded = !t.expanded;
      notifyListeners();
    }
  }

  void toggleReasoningSegment(String messageId, int segmentIndex) {
    final segments = reasoningSegments[messageId];
    if (segments != null && segmentIndex < segments.length) {
      final seg = segments[segmentIndex];
      seg.expanded = !seg.expanded;
      // Check if this segment is still loading (finishedAt == null means streaming)
      // This is O(1) - no list traversal needed
      final isStillStreaming = seg.finishedAt == null && seg.text.isNotEmpty;
      if (isStillStreaming && streamingContentNotifier.hasNotifier(messageId)) {
        // For actively streaming messages, use lightweight notifier update
        streamingContentNotifier.forceRebuild(messageId);
      } else {
        // For non-streaming messages, trigger full page rebuild
        notifyListeners();
      }
    }
  }

  // ============================================================================
  // Public Methods - Sidebar Management
  // ============================================================================

  // Called by the page while building; changing width does not overwrite the
  // user's wide-window sidebar preference or notify during a build.
  void setCompactDesktopLayout(bool compact) {
    if (_compactDesktop == compact) return;
    _compactDesktop = compact;
    _compactSidebarOpen = false;
  }

  void closeCompactSidebar() {
    if (!_compactDesktop || !_compactSidebarOpen) return;
    _compactSidebarOpen = false;
    notifyListeners();
  }

  void toggleTabletSidebar() {
    if (_compactDesktop) {
      _compactSidebarOpen = !_compactSidebarOpen;
      notifyListeners();
      return;
    }
    dismissKeyboard();
    try {
      if (_context.read<SettingsProvider>().hapticsOnDrawer) {
        Haptics.drawerPulse();
      }
    } catch (_) {}
    _tabletSidebarOpen = !_tabletSidebarOpen;
    notifyListeners();
    try {
      _context.read<SettingsProvider>().setDesktopSidebarOpen(
        _tabletSidebarOpen,
      );
    } catch (_) {}
  }

  void updateSidebarWidth(double dx) {
    _embeddedSidebarWidth = (_embeddedSidebarWidth + dx).clamp(
      _sidebarMinWidth,
      _sidebarMaxWidth,
    );
    notifyListeners();
  }

  void saveSidebarWidth() {
    try {
      _context.read<SettingsProvider>().setDesktopSidebarWidth(
        _embeddedSidebarWidth,
      );
    } catch (_) {}
  }

  // ============================================================================
  // Public Methods - Drawer
  // ============================================================================

  void onDrawerValueChanged(double value) {
    if (_lastDrawerValue <= 0.01 && value > 0.01) {
      dismissKeyboard();
    }
    if (_lastDrawerValue < 0.95 && value >= 0.95) {
      try {
        if (_context.read<SettingsProvider>().hapticsOnDrawer) {
          Haptics.drawerPulse();
        }
      } catch (_) {}
    }
    if (_lastDrawerValue > 0.05 && value <= 0.05) {
      try {
        if (_context.read<SettingsProvider>().hapticsOnDrawer) {
          Haptics.drawerPulse();
        }
      } catch (_) {}
    }
    _lastDrawerValue = value;
  }

  // ============================================================================
  // Public Methods - Input
  // ============================================================================

  void dismissKeyboard() {
    _inputFocus.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      SystemChannels.textInput.invokeMethod('TextInput.hide');
    } catch (_) {}
  }

  /// While the composer fills the chat area its height says nothing about
  /// the space the message list must keep clear, so it is not measured.
  void setInputBarExpanded(bool expanded) {
    _inputBarExpanded = expanded;
  }

  void measureInputBar() {
    if (_inputBarExpanded) return;
    try {
      final ctx = _inputBarKey.currentContext;
      if (ctx == null) return;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null) return;
      final h = box.size.height;
      if ((_inputBarHeight - h).abs() > 1.0) {
        _inputBarHeight = h;
        notifyListeners();
      }
    } catch (_) {}
  }

  // ============================================================================
  // Public Methods - Quick Phrases
  // ============================================================================

  Future<void> handleQuickPhraseSelection(QuickPhrase? selected) async {
    if (selected == null) return;
    final text = _inputController.text;
    final selection = _inputController.selection;
    final start = (selection.start >= 0 && selection.start <= text.length)
        ? selection.start
        : text.length;
    final end =
        (selection.end >= 0 &&
            selection.end <= text.length &&
            selection.end >= start)
        ? selection.end
        : start;

    final newText = text.replaceRange(start, end, selected.content);
    _inputController.value = _inputController.value.copyWith(
      text: newText,
      selection: TextSelection.collapsed(
        offset: start + selected.content.length,
      ),
      composing: TextRange.empty,
    );
    notifyListeners();
  }

  // ============================================================================
  // Public Methods - File Upload
  // ============================================================================

  Future<void> onPickPhotos() => _fileUploadService.onPickPhotos();
  Future<void> onPickCamera() => _fileUploadService.onPickCamera(_context);
  Future<void> onPickFiles() => _fileUploadService.onPickFiles();

  Future<bool> confirmIncomingShare() async {
    await _inputController.flushMessageInput();
    if (!_context.mounted) return false;
    if (_inputController.text.isEmpty &&
        !_mediaController.hasDraftMedia &&
        !_mediaController.hasUiContext &&
        !_mediaController.hasUnreadyImages) {
      return true;
    }
    final l10n = AppLocalizations.of(_context)!;
    return await showDialog<bool>(
          context: _context,
          builder: (context) => AlertDialog(
            title: Text(l10n.incomingShareTitle),
            content: Text(l10n.incomingShareReplaceDraft),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l10n.homePageCancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l10n.modelDetailSheetConfirmButton),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<bool> openIncomingShareDraft(
    ChatInputData input, {
    Iterable<String> shareIds = const [],
    Conversation? destination,
  }) async {
    final drafts = _composerDrafts;
    if (drafts != null) {
      // Ordinary shares use the assistant's new entry. Recovery has already
      // created a separate conversation to avoid opening that earlier draft.
      final target =
          destination ??
          await createNewConversationAnimated(preserveDraft: true);
      if (!_context.mounted || target == null || drafts.suspended) {
        throw StateError('composer_not_ready');
      }
      final owner = target.id;
      final generation = drafts.epoch(owner);
      if (currentConversation?.id == owner) await _activateComposerDraft();
      final draft = await drafts.load(owner, assistantId: target.assistantId);
      if (!_context.mounted ||
          drafts.suspended ||
          !drafts.isCurrent(owner, generation)) {
        throw StateError('composer_share_changed');
      }
      final visible =
          _composerOwner == owner && currentConversation?.id == owner;
      if (visible) {
        if (_mediaController.restoringDraft) {
          throw StateError('composer_not_ready');
        }
        final draining = _drainComposerInput();
        if (draining != null) await draining;
        if (_composerDisposed ||
            _composerOwner != owner ||
            currentConversation?.id != owner) {
          throw StateError('composer_share_changed');
        }
        _saveComposerDraft();
      }
      // An empty target can accept the share in the background. A conflict
      // requires the target to remain visible; otherwise keep native delivery
      // pending instead of asking about, or overwriting, another conversation.
      final needsChoice = !draft.active.isEmpty;
      if (needsChoice && !visible) throw StateError('composer_share_changed');
      final revision = draft.revision;
      final choice = needsChoice ? await _chooseDraftConflict() : 'replace';
      if (choice == null) return false;
      if (drafts.suspended ||
          !drafts.isCurrent(owner, generation) ||
          draft.revision != revision ||
          (needsChoice &&
              (_composerOwner != owner || currentConversation?.id != owner))) {
        throw StateError('composer_share_changed');
      }
      final shared = ComposerDraftInput(
        text: input.text,
        selectionBase: input.text.length,
        selectionExtent: input.text.length,
        images: [
          for (final path in input.imagePaths)
            DraftImage(path: path, processing: true),
        ],
        documents: input.documents,
        uiContext: input.uiContext,
      );
      if (choice == 'append' &&
          ComposerDraftStore.hasUiContextConflict(draft.active, shared)) {
        if (!_context.mounted ||
            !await confirmGenUiReplacement(
              _context,
              current: draft.active.uiContext!,
              replacement: shared.uiContext!,
            )) {
          return false;
        }
        if (draft.revision != revision ||
            _composerOwner != owner ||
            !drafts.isCurrent(owner, generation)) {
          throw StateError('composer_share_changed');
        }
      }
      if (visible) {
        await _inputController.flushMessageInput();
        if (_composerDisposed ||
            _composerOwner != owner ||
            currentConversation?.id != owner) {
          throw StateError('composer_share_changed');
        }
        _saveComposerDraft();
      }
      if (drafts.suspended ||
          !drafts.isCurrent(owner, generation) ||
          draft.revision != revision) {
        throw StateError('composer_share_changed');
      }
      final value = choice == 'append'
          ? ComposerDraftStore.merge(
              draft.active,
              shared,
              selectedUiContext: shared.uiContext,
            )
          : shared;
      if (choice == 'replace') {
        drafts.invalidateInputOperations(
          owner,
          editMessageId: draft.editMessageId,
        );
      }
      final importGeneration = drafts.epoch(owner);
      final bindingSerial = _composerSwitch;
      if (visible) {
        _applyingComposer = true;
        _mediaController.restoringDraft = true;
        notifyListeners();
      }
      try {
        await drafts.acceptShare(owner, value, shareIds);
        if (drafts.suspended || !drafts.isCurrent(owner, importGeneration)) {
          throw StateError('composer_share_changed');
        }
      } finally {
        if (visible &&
            !_composerDisposed &&
            _composerOwner == owner &&
            _composerSwitch == bindingSerial) {
          _applyComposerValue(draft.active);
          _mediaController.restoringDraft = false;
          _applyingComposer = false;
        }
        if (!_composerDisposed) notifyListeners();
      }
      if (!_composerDisposed && _composerOwner == owner) {
        _mediaController.sharedDraftAction.value = () =>
            unawaited(moveSharedDraft());
      }
      return true;
    }
    final approvedText = _inputController.text;
    final approvedMedia = _mediaController.draftMediaIdentity;
    // Keep even an edited-message draft until the actual replacement below.
    // Conversation creation and both animations may yield while it is edited.
    final target =
        destination ?? await createNewConversationAnimated(preserveDraft: true);
    await WidgetsBinding.instance.endOfFrame;
    if (!_context.mounted ||
        !_mediaController.isAttached ||
        target == null ||
        currentConversation?.id != target.id) {
      throw StateError('The chat composer is not ready');
    }
    if ((approvedText != _inputController.text ||
            !listEquals(approvedMedia, _mediaController.draftMediaIdentity)) &&
        !await confirmIncomingShare()) {
      return false;
    }
    if (!_context.mounted ||
        !_mediaController.isAttached ||
        currentConversation?.id != target.id) {
      throw StateError('The chat composer is not ready');
    }
    // No more awaits between final confirmation and writing the new draft.
    _mediaController.clearDraft();
    _inputController.value = TextEditingValue(
      text: input.text,
      selection: TextSelection.collapsed(offset: input.text.length),
    );
    _mediaController.restoreDraft(
      ComposerDraftInput.fromInput(input).copyWith(images: const []),
    );
    _mediaController.enqueueImages(
      input.imagePaths,
      _context.read<SettingsProvider>().resolveImageCompressConfig(),
      deleteSourcesAfterProcessing: true,
    );
    _mediaController.sharedDraftAction.value = () =>
        unawaited(moveSharedDraft());
    _inputFocus.requestFocus();
    return true;
  }

  Future<bool> acceptIncomingShareDraft(
    ChatInputData input, {
    Iterable<String> shareIds = const [],
    Conversation? destination,
  }) async {
    if (_composerDrafts != null) {
      return openIncomingShareDraft(
        input,
        shareIds: shareIds,
        destination: destination,
      );
    }
    if (!_context.mounted || !await confirmIncomingShare()) return false;
    if (!_context.mounted) return false;
    return openIncomingShareDraft(input, destination: destination);
  }

  Future<void> moveSharedDraft() async {
    final sourceId = currentConversation?.id;
    final destination = await showShareDestinationSheet(
      _context,
      conversations: _context
          .read<ChatService>()
          .getAllConversations()
          .where((conversation) => conversation.id != sourceId)
          .toList(),
    );
    if (destination == null ||
        !_context.mounted ||
        currentConversation?.id != sourceId) {
      return;
    }
    if (_composerDrafts != null && sourceId != null) {
      final drafts = _composerDrafts!;
      try {
        final draining = _drainComposerInput();
        if (draining != null) await draining;
        if (_composerDisposed || currentConversation?.id != sourceId) return;
        _saveComposerDraft();
        var targetId = destination;
        if (targetId.isEmpty) {
          final created = await createNewConversationAnimated(
            preserveDraft: true,
          );
          if (created == null || currentConversation?.id != created.id) return;
          await _activateComposerDraft();
          if (_composerOwner != created.id) return;
          targetId = created.id;
        }
        if (targetId.isEmpty || targetId == sourceId) return;
        final visibleId = currentConversation?.id;
        final target = await drafts.load(
          targetId,
          assistantId: _chatService.getConversation(targetId)?.assistantId,
        );
        final source = await drafts.load(sourceId);
        final sourceRevision = source.revision;
        final revision = target.revision;
        final choice = target.active.isEmpty
            ? 'replace'
            : await _chooseDraftConflict();
        if (choice == null || currentConversation?.id != visibleId) return;
        if (target.revision != revision) {
          throw StateError('composer_transfer_changed');
        }
        final sourceContext = source.active.uiContext;
        if (choice == 'append' &&
            ComposerDraftStore.hasUiContextConflict(
              target.active,
              source.active,
            )) {
          if (!_context.mounted ||
              !await confirmGenUiReplacement(
                _context,
                current: target.active.uiContext!,
                replacement: sourceContext!,
              )) {
            return;
          }
        }
        if (source.revision != sourceRevision ||
            target.revision != revision ||
            currentConversation?.id != visibleId) {
          throw StateError('composer_transfer_changed');
        }
        final finalInput = _drainComposerInput();
        if (finalInput != null) await finalInput;
        if (_composerDisposed ||
            currentConversation?.id != visibleId ||
            target.revision != revision ||
            source.revision != sourceRevision) {
          throw StateError('composer_transfer_changed');
        }
        _saveComposerDraft();
        final bindingOwner = _composerOwner;
        final bindingSerial = _composerSwitch;
        _applyingComposer = true;
        _mediaController.restoringDraft = true;
        notifyListeners();
        try {
          await drafts.transfer(
            sourceId,
            targetId,
            append: choice == 'append',
            selectedUiContext: choice == 'append' ? sourceContext : null,
          );
        } finally {
          if (!_composerDisposed &&
              _composerOwner == bindingOwner &&
              _composerSwitch == bindingSerial) {
            // Imports can update the store while this composer is locked,
            // including when their arrival makes the move abort.
            final latest = drafts.peek(bindingOwner ?? '');
            if (latest != null) _applyComposerValue(latest.active);
            _applyingComposer = false;
            _mediaController.restoringDraft = false;
          }
          if (!_composerDisposed) notifyListeners();
        }
        if (_composerDisposed || _composerSwitch != bindingSerial) return;
        await switchConversationAnimated(targetId);
        await _activateComposerDraft();
      } catch (_) {
        if (_context.mounted) {
          showAppSnackBar(
            _context,
            message: AppLocalizations.of(_context)!.incomingShareMoveFailed,
            type: NotificationType.error,
          );
        }
      }
      return;
    }
    // Legacy controller-only test hosts do not attach a persistent store.
    try {
      if (destination.isEmpty) {
        await createNewConversationAnimated();
      } else {
        await switchConversationAnimated(destination);
      }
    } catch (_) {
      if (_context.mounted) {
        showAppSnackBar(
          _context,
          message: AppLocalizations.of(_context)!.incomingShareMoveFailed,
          type: NotificationType.error,
        );
      }
    }
    if (_context.mounted) _inputFocus.requestFocus();
  }

  Future<void> onFilesDroppedDesktop(List<XFile> files) =>
      _fileUploadService.onFilesDroppedDesktop(files);

  // ============================================================================
  // Public Methods - Scroll
  // ============================================================================

  void scrollToBottom({bool animate = true}) =>
      _scrollToBottom(animate: animate);
  void forceScrollToBottomSoon({bool animate = true}) =>
      _scrollCtrl.forceScrollToBottomSoon(
        animate: animate,
        postSwitchDelay: _postSwitchScrollDelay,
      );

  /// Keep the window stable while a source link or returning bookmark is
  /// aligning its row, even when that row is right at a pagination boundary.
  bool canPageOnScroll() {
    final scroll = _scrollController;
    return !_messageJumpInProgress &&
        !(scroll is scroll_ctrl.ChatAutoFollowScrollController &&
            scroll.isRestoringReadingPosition);
  }

  Future<bool> loadMoreBefore() {
    _warmupSerial++;
    return _viewModel.loadMoreBefore();
  }

  Future<bool> loadMoreAfter() {
    _warmupSerial++;
    return _viewModel.loadMoreAfter();
  }

  List<ChatMessage> allCollapsedMessagesForCurrentConversation() =>
      _chatController.allCollapsedMessagesForCurrentConversation();

  Future<List<ChatMessage>> loadAllCollapsedMessagesForCurrentConversation() =>
      _chatController.loadAllCollapsedMessagesForCurrentConversation();

  void _cancelMessageJump() {
    _sourceNavigationIntent++;
    if (_messageJumpInProgress) _chatController.cancelPendingWindowLoad();
    _resetMessageJump();
  }

  void cancelFindJump() {
    if (!_findingMessage) return;
    uiSearchNavigation.clear();
    _cancelMessageJump();
  }

  int _beginMessageJump({bool finding = false}) {
    _sourceNavigationIntent++;
    if (_messageJumpInProgress) _chatController.cancelPendingWindowLoad();
    _findingMessage = finding;
    if (!finding) findViewportSnapshot.allowSnapshotting = false;
    _messageJumpInProgress = true;
    return ++_messageJumpSerial;
  }

  void _resetMessageJump() {
    _messageJumpSerial++;
    _messageJumpInProgress = false;
    _findingMessage = false;
    findViewportSnapshot.allowSnapshotting = false;
    // This opacity wraps every conversation. An old page read must not keep
    // a newly selected conversation invisible until that read completes.
    _messageJumpTransitionController.value = 1.0;
  }

  bool _ownsMessageJump(int serial) =>
      !_composerDisposed && serial == _messageJumpSerial;

  bool _isMessageJumpCurrent(int serial, String? conversationId) =>
      _ownsMessageJump(serial) && currentConversation?.id == conversationId;

  // Jumps use the collapsed index and bounded window reads, without relying
  // on a cached full message-order skeleton.
  Future<bool> scrollToMessageId(
    String targetId, {
    bool spotlight = false,
    bool useRikkaTransition = false,
    String? surfaceKey,
    bool Function()? stillCurrent,
    Future<bool> Function(bool Function() current)? selectMissingRevision,
    VoidCallback? beforeScroll,
    RevealMessageMatch? revealMatch,
  }) async {
    _warmupSerial++;
    uiSearchNavigation.clear();
    final serial = _beginMessageJump(finding: revealMatch != null);
    final conversationId = currentConversation?.id;

    bool current() =>
        _isMessageJumpCurrent(serial, conversationId) &&
        (stillCurrent?.call() ?? true);
    try {
      if (useRikkaTransition) {
        await _messageJumpTransitionController.reverse().orCancel;
      } else {
        _messageJumpTransitionController.value = 1.0;
      }
      if (!current()) return false;
      final needsWindow =
          _chatController.indexOfCollapsedMessageId(targetId) < 0;
      if (revealMatch != null) {
        _scrollCtrl.beginSourceNavigation();
        if (!needsWindow) {
          beforeScroll?.call();
          if (await revealMatch(current, waitForMount: false) || !current()) {
            return current();
          }
        }
        // Mounting a distant message can take several layouts. Keep displaying
        // the previous viewport until the glyph (or fallback row) is in place.
        findViewportSnapshot.allowSnapshotting = true;
        await WidgetsBinding.instance.endOfFrame;
        if (!current()) return false;
      }
      if (needsWindow) {
        if (!await _viewModel.loadUntilMessageVisible(targetId)) {
          if (!current() || selectMissingRevision == null) return false;
          final selected = await selectMissingRevision(current);
          if (!selected || !current()) return false;
          if (!await _viewModel.loadUntilMessageVisible(targetId)) return false;
        }
        if (!current()) return false;
        try {
          await WidgetsBinding.instance.endOfFrame;
        } catch (_) {}
      }
      if (!current()) return false;
      final index = _chatController.indexOfCollapsedMessageId(targetId);
      if (index < 0) return false;
      if (beforeScroll != null && (needsWindow || revealMatch == null)) {
        beforeScroll();
        await WidgetsBinding.instance.endOfFrame;
        if (!current()) return false;
      }
      final reached = await _scrollCtrl.scrollToMessageId(
        targetId: targetId,
        targetIndex: index,
        isCurrent: current,
      );
      if (!current()) return false;
      if (revealMatch != null) {
        return await revealMatch(current, waitForMount: true) && current();
      }
      if (!reached) return false;
      if (surfaceKey != null && conversationId != null) {
        uiSearchNavigation.reveal(conversationId, targetId, surfaceKey);
      }
      if (spotlight) _showSpotlight(targetId);
      return true;
    } on TickerCanceled {
      // A newer navigation owns the animation and its visibility.
      return false;
    } finally {
      if (useRikkaTransition && _ownsMessageJump(serial)) {
        try {
          await _messageJumpTransitionController.forward().orCancel;
        } on TickerCanceled {
          // Superseded while revealing the list.
        }
      }
      if (_ownsMessageJump(serial)) {
        _messageJumpInProgress = false;
        _findingMessage = false;
        findViewportSnapshot.allowSnapshotting = false;
      }
    }
  }

  Future<void> jumpToPreviousQuestion() =>
      _jumpToAdjacentMessage(previous: true);

  void scrollToSourceRect(Rect rect) =>
      _scrollCtrl.scrollToSourceRect(rect, bottomInset: inputBarHeight);

  Future<void> jumpToNextQuestion() => _jumpToAdjacentMessage(previous: false);

  Future<void> _jumpToAdjacentMessage({required bool previous}) async {
    final moved = await (previous
        ? _scrollCtrl.jumpToPreviousQuestion(
            messages: _chatController.collapsedMessages,
            indexOfId: (id) => _chatController.indexOfCollapsedMessageId(id),
          )
        : _scrollCtrl.jumpToNextQuestion(
            messages: _chatController.collapsedMessages,
            indexOfId: (id) => _chatController.indexOfCollapsedMessageId(id),
          ));
    if (!moved) {
      await _jumpToAdjacentMessageOutsideWindow(previous: previous);
    }
  }

  Future<void> _jumpToAdjacentMessageOutsideWindow({
    required bool previous,
  }) async {
    final window = _chatController.collapsedMessages;
    if (window.isEmpty) return;
    final boundaryId = previous ? window.first.id : window.last.id;
    final loaded = previous ? await loadMoreBefore() : await loadMoreAfter();
    if (!loaded) {
      if (previous) {
        await scrollToTop();
      } else {
        await forceScrollToBottom();
      }
      return;
    }
    try {
      await WidgetsBinding.instance.endOfFrame;
    } catch (_) {}
    final updatedWindow = _chatController.collapsedMessages;
    final boundary = updatedWindow.indexWhere(
      (message) => message.id == boundaryId,
    );
    if (boundary < 0) return;
    final step = previous ? -1 : 1;
    final target = boundary + step;
    if (target >= 0 && target < updatedWindow.length) {
      await (previous
          ? _scrollCtrl.jumpToPreviousQuestion(
              messages: updatedWindow,
              indexOfId: (id) => _chatController.indexOfCollapsedMessageId(id),
            )
          : _scrollCtrl.jumpToNextQuestion(
              messages: updatedWindow,
              indexOfId: (id) => _chatController.indexOfCollapsedMessageId(id),
            ));
      return;
    }
    if (previous) {
      await scrollToTop();
    } else {
      await forceScrollToBottom();
    }
  }

  Future<void> scrollToTop({bool animate = true}) async {
    if (_chatController.hasMoreBefore) {
      final loaded = await _chatController.loadStartWindow();
      if (loaded) {
        _viewModel.restoreMessageUiState();
      }
    }
    _scrollCtrl.scrollToTop(animate: animate);
  }

  Future<void> forceScrollToBottom({bool animate = true}) async {
    final serial = _beginMessageJump();
    final conversationId = currentConversation?.id;
    final useJumpTransition = animate && _chatController.hasMoreAfter;

    try {
      if (useJumpTransition) {
        await _messageJumpTransitionController.reverse().orCancel;
      } else {
        _messageJumpTransitionController.value = 1.0;
      }
      if (!_isMessageJumpCurrent(serial, conversationId)) return;
      if (_chatController.hasMoreAfter) {
        final loaded = await _chatController.loadEndWindow();
        if (!_isMessageJumpCurrent(serial, conversationId)) return;
        if (loaded) {
          _viewModel.restoreMessageUiState();
        }
      }
      if (useJumpTransition) {
        try {
          await WidgetsBinding.instance.endOfFrame;
        } catch (_) {}
        if (!_isMessageJumpCurrent(serial, conversationId)) return;
        await _scrollCtrl.settleAtBottomBeforeReveal();
      } else {
        _scrollCtrl.forceScrollToBottom(animate: animate);
      }
    } on TickerCanceled {
      // A newer navigation owns the animation and its visibility.
    } finally {
      if (useJumpTransition && _ownsMessageJump(serial)) {
        try {
          await _messageJumpTransitionController.forward().orCancel;
        } on TickerCanceled {
          // Superseded while revealing the list.
        }
      }
      if (serial == _messageJumpSerial) _messageJumpInProgress = false;
    }
  }

  // ============================================================================
  // Public Methods - Model Checks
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
  // Public Methods - Helpers
  // ============================================================================

  String? currentStreamingMessageId() {
    for (int i = messages.length - 1; i >= 0; i--) {
      final m = messages[i];
      if (m.role == 'assistant' && m.isStreaming) return m.id;
    }
    return null;
  }

  bool shouldPinStreamingIndicator(String? messageId) {
    if (messageId == null) return false;
    if (_scrollCtrl.isUserScrolling) return false;
    if (!_scrollCtrl.hasEnoughContentToScroll(56.0)) return false;
    if (!_scrollCtrl.isNearBottom(48)) return false;
    return true;
  }

  /// Transform raw content using assistant regexes.
  String transformAssistantContent(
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

  // ============================================================================
  // Lifecycle Management
  // ============================================================================

  void onAppLifecycleStateChanged(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(
        _flushComposerDraft().catchError((Object error, StackTrace stack) {
          FlutterError.reportError(
            FlutterErrorDetails(exception: error, stack: stack),
          );
        }),
      );
    }
    final wasVisible = _homeAppVisible;
    _homeAppVisible = _isAppVisible(state);
    if (wasVisible && !_homeAppVisible) {
      _warmupSerial++;
      _releaseInactiveMessageCaches();
    }
    _streamController.setPresentationEnabled(
      _homePresentationVisible && _homeAppVisible && !_safeLaunchMenuOpen,
    );
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.paused) {
      unawaited(
        ScheduledTasksService.instance.lifecycle(
          state == AppLifecycleState.resumed,
        ),
      );
    }
    if (state == AppLifecycleState.resumed) {
      if (_startupWarmupDeferred) _scheduleStartupWarmup();
      ScreenWakelock.reassert();
    }
  }

  void onDidPopNext() {
    _homeRouteVisible = true;
    unawaited(_openPendingNotificationConversation());
    if (isDesktopPlatform) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _inputFocus.requestFocus();
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => dismissKeyboard());
    }
  }

  void _releaseInactiveMessageCaches() {
    _chatService.releaseInactiveMessageCaches({
      ?currentConversation?.id,
      ...loadingConversationIds,
    });
  }

  void onDidPushNext() {
    _homeRouteVisible = false;
    dismissKeyboard();
  }

  void onHomeVisibilityChanged(bool visible) {
    _homePresentationVisible = visible;
    _streamController.setPresentationEnabled(
      visible && _homeAppVisible && !_safeLaunchMenuOpen,
    );
  }

  // ============================================================================
  // Private Methods
  // ============================================================================

  String _titleForLocale(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return l10n.titleForLocale;
  }

  void _scrollToBottom({bool animate = true}) =>
      _scrollCtrl.scrollToBottom(animate: animate);
  void _scrollToBottomSoon({bool animate = true}) =>
      _scrollCtrl.scrollToBottomSoon(animate: animate);

  // _getViewportBounds removed: the indexed list exposes its visible range.

  void _restoreMessageUiState() {
    for (int i = 0; i < messages.length; i++) {
      final m = messages[i];
      if (m.role == 'assistant') {
        _restoreAssistantMessageUiState(m);

        final cleanedParts = ChatMessage.partsWithRewrittenText(
          m.parts,
          (text) =>
              _chatService.migrateLegacyGeminiThoughtSignature(text, m.id),
        );
        if (!identical(cleanedParts, m.parts)) {
          final updated = m.copyWith(parts: cleanedParts);
          messages[i] = updated;
          unawaited(_chatService.updateMessage(m.id, parts: cleanedParts));
        }

        _scheduleInlineImageSanitize(
          m.id,
          latestContent: messages[i].content,
          immediate: true,
        );
      }

      if (m.translation != null && m.translation!.isNotEmpty) {
        final td = TranslationData();
        td.expanded = false;
        _translations[m.id] = td;
      }
    }
    _viewModel.restoreRetryUiFromStreamingState();
  }

  void _restoreAssistantMessageUiState(ChatMessage message) {
    _streamController.restoreMessageUiState(
      message,
      getToolEventsFromDb: (id) =>
          _chatService.getToolEventsForMessage(message),
    );
  }

  void _scheduleInlineImageSanitize(
    String messageId, {
    String? latestContent,
    bool immediate = false,
  }) {
    final snapshot =
        latestContent ??
        (() {
          final idx = messages.indexWhere((m) => m.id == messageId);
          return idx == -1 ? '' : messages[idx].content;
        })();
    if (snapshot.isEmpty ||
        !snapshot.contains('data:image') ||
        !snapshot.contains('base64,')) {
      return;
    }

    _streamController.scheduleInlineImageSanitize(
      messageId,
      latestContent: snapshot,
      immediate: immediate,
      onSanitized: (id, _) async {
        final i = messages.indexWhere((m) => m.id == id);
        if (i == -1) return;
        final nextParts = <MessagePart>[];
        for (final part in messages[i].parts) {
          if (part is TextPart) {
            nextParts.add(
              TextPart(
                await MarkdownMediaSanitizer.replaceInlineBase64Images(
                  part.text,
                ),
              ),
            );
          } else {
            nextParts.add(part);
          }
        }
        await _chatService.updateMessage(id, parts: nextParts);
        messages[i] = messages[i].copyWith(parts: nextParts);
        notifyListeners();
      },
    );
  }

  Future<void> _onMcpChanged() async {
    // Kept for potential future use
  }

  // ============================================================================
  // Disposal
  // ============================================================================

  ScheduledTaskExecutor? _scheduledExecutor;
  ScheduledTaskPreparationBinding? _scheduledPreparation;

  @override
  void dispose() {
    _switchSerial++;
    uiSearchNavigation.dispose();
    final owner = _composerOwner;
    final drafts = _composerDrafts;
    final edit = owner == null ? null : drafts?.peek(owner)?.editMessageId;
    final epoch = owner == null
        ? null
        : drafts?.inputEpoch(owner, editMessageId: edit);
    final draining = _drainComposerInput();
    if (draining != null) {
      final finalSave = _composerFinalSave = draining.then((_) async {
        if (owner != null &&
            drafts != null &&
            epoch != null &&
            !_chatService.isTemporaryConversation(owner)) {
          final finalInput = _mediaController
              .snapshotDraft(_inputController.text)
              .copyWith(
                selectionBase: _inputController.selection.baseOffset,
                selectionExtent: _inputController.selection.extentOffset,
              );
          drafts.mutateCaptured(owner, epoch, edit, (_) => finalInput);
        }
        await drafts?.flush();
      });
      unawaited(
        finalSave.catchError((Object error, StackTrace stack) {
          FlutterError.reportError(
            FlutterErrorDetails(exception: error, stack: stack),
          );
        }),
      );
    } else {
      _saveComposerDraft();
    }
    _composerDisposed = true;
    _composerSwitch++;
    _inputController.removeListener(_saveComposerDraft);
    _composerDrafts?.removeListener(_onComposerStatusChanged);
    if (_composerDrafts != null) {
      AppExitFlush.unregister(_composerDrafts!.flush);
    }
    _mediaController.onDraftChanged = null;
    _mediaController.onBeginSubmission = null;
    unawaited(_composerDrafts?.flush().catchError((Object _) {}));
    _scheduledPreparation?.dispose();
    if (_scheduledExecutor case final executor?) {
      ScheduledTasksService.instance.detach(executor);
    }
    final background = MobileBackgroundCoordinator.instance;
    if (background.visibleConversation == _visibleBackgroundConversation) {
      background.visibleConversation = null;
    }
    _viewModel.resetFileProcessingIndicator();
    _viewModel.onBackgroundTaskError = null;
    _ocrService.onError = null;
    _spotlightFade.dispose();
    _convoFadeController.dispose();
    _messageJumpTransitionController.dispose();
    findViewportSnapshot.dispose();
    _mcpProvider?.removeListener(_onMcpChanged);
    _scrollCtrl.dispose();
    try {
      _chatActionSub?.cancel();
    } catch (_) {}
    try {
      _notificationTapSub?.cancel();
    } catch (_) {}
    _viewModel.dispose();
    void disposeGenerationControllers() {
      _chatController.dispose();
      _streamController.dispose();
    }

    final shutdown = _viewModel.pendingGenerationShutdown;
    if (shutdown == null) {
      disposeGenerationControllers();
    } else {
      unawaited(shutdown.whenComplete(disposeGenerationControllers));
    }
    super.dispose();
  }
}
