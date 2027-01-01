import '../../../core/services/api/native_compaction_context.dart';
import '../../../core/services/chat/context_compression_service.dart';
import '../../../core/models/compression_config.dart';
import '../../../core/services/api/request_token_estimate.dart';
import '../services/context_usage_service.dart';
import '../../../core/database/business_preferences.dart';
import '../../../core/database/business_repository.dart';
import '../../../core/models/conversation.dart';
import '../../safe_launch/safe_launch.dart';
import '../../safe_launch/safe_launch_page.dart';
import '../../../core/providers/update_provider.dart';
import '../../media/pages/media_creation_page.dart';
import '../../media/providers/media_creation_controller.dart';
import '../services/composer_document_route.dart';
import '../../chat/controllers/conversation_find_controller.dart';
import '../../chat/models/conversation_find_candidate.dart';
import '../../chat/services/conversation_find_service.dart';
import '../../chat/services/conversation_find_worker.dart';
import '../../chat/widgets/conversation_find_bar.dart';
import '../../../shared/widgets/app_selection_area.dart';
import '../../../shared/widgets/source_rect_scroll.dart';
import '../../../shared/markdown/kelivo_markdown_extensions.dart';
import 'package:Kelivo/features/intelligent_ui/host/ui_search_navigation.dart';
import '../../intelligent_ui/host/ui_host_scope.dart';
import '../../chat/widgets/context_dialog.dart';
import '../../chat/widgets/image_context_panel.dart';
import '../../../core/models/context_operation.dart';
import '../services/tool_approval_service.dart';
import '../../chat/widgets/compress_context_options_dialog.dart';
import '../../chat/widgets/context_operation_actions.dart';
import '../../chat/widgets/context_compression_status.dart';
import '../../browser/browser_navigation.dart';
import 'package:Kelivo/shared/text_input/message_editing_controller.dart';
import '../../chat/controllers/quote_editing_controller.dart';
import '../../chat/widgets/quote_interaction_scope.dart';
import '../../../core/models/quote_ref.dart';
import '../../../core/services/chat/chat_service.dart';
import 'dart:async';
import '../../../desktop/hotkeys/chat_action_bus.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart'
    show kIsWeb, mapEquals, setEquals, ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show MissingPluginException, Clipboard, ClipboardData;
import '../../../shared/widgets/desktop_file_drop_target.dart';
import 'package:provider/provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart';
import '../../../shared/widgets/interactive_drawer.dart';
import '../../../shared/widgets/visible_route_theme.dart';
import '../../../shared/widgets/selection_back_scope.dart';
import '../../../shared/responsive/breakpoints.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../favorites/message_favorite_actions.dart';
import '../../../core/providers/message_favorites_provider.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/design_tokens.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../core/services/api/response_speed.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/quick_phrase_provider.dart';
import '../../../core/providers/instruction_injection_provider.dart';
import '../../../core/providers/world_book_provider.dart';
import '../../../core/models/quick_phrase.dart';
import '../../../core/models/chat_input_data.dart';
import '../../../core/models/compress_context_options.dart';
import '../../../core/services/android_process_text.dart';
import '../../../core/services/incoming_share_service.dart';
import '../../../utils/platform_utils.dart';
import '../../../desktop/search_provider_popover.dart';
import '../../../desktop/reasoning_level_popover.dart';
import '../../../desktop/context_usage_popover.dart';
import '../../../desktop/tools_popover.dart';
import '../../../desktop/workspace_dialog.dart';
import '../../../desktop/skills_popover.dart';
import '../../../desktop/mini_map_popover.dart';
import '../../../desktop/quick_phrase_popover.dart';
import '../../../desktop/instruction_injection_popover.dart';
import '../../../desktop/world_book_popover.dart';
import '../../../icons/lucide_adapter.dart';
import '../../chat/widgets/bottom_tools_sheet.dart';
import '../../chat/widgets/chat_tools_sheet.dart';
import '../../chat/utils/ensure_conversation.dart';
import '../../chat/widgets/context_management_sheet.dart';
import '../../chat/widgets/reasoning_level_sheet.dart';
import '../../search/widgets/search_settings_sheet.dart';
import '../../chat/widgets/frosted/chat_frosted_backdrop.dart';
import '../../chat/widgets/chat_assistant_background.dart';
import '../../model/widgets/model_select_sheet.dart';
import '../../mcp/pages/mcp_page.dart';
import '../../provider/pages/providers_page.dart';
import '../../quick_phrase/pages/quick_phrases_page.dart';
import '../../quick_phrase/widgets/quick_phrase_menu.dart';
import '../../workspace/widgets/skills/conversation_skills_sheet.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/mini_map_search.dart';
import '../widgets/mini_map_sheet.dart';
import '../widgets/instruction_injection_sheet.dart';
import '../widgets/world_book_sheet.dart';
import '../widgets/learning_prompt_sheet.dart';
import '../widgets/scroll_nav_buttons.dart';
import '../widgets/message_list_view.dart';
import '../widgets/chat_input_section.dart';
import '../widgets/conversation_system_prompt_button.dart';
import '../widgets/chat_input_overlay_layout.dart';
import '../widgets/chat_selection_app_bar.dart';
import '../widgets/chat_selection_action_bar.dart';
import '../widgets/user_message_edit_overlay.dart';
import '../utils/model_display_helper.dart';
import '../utils/chat_layout_constants.dart';
import '../controllers/home_page_controller.dart';
import '../controllers/scroll_controller.dart' as scroll_ctrl;
import 'home_mobile_layout.dart';
import 'home_desktop_layout.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

enum HomeSurface { chat, creation }

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.safeChat});
  final SafeChatStart? safeChat;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _TemporaryConversationEmptyState extends StatelessWidget {
  const _TemporaryConversationEmptyState({
    required this.topContentPadding,
    required this.bottomContentPadding,
    this.footer,
  });

  final double topContentPadding;
  final double bottomContentPadding;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          32,
          topContentPadding + 24,
          32,
          bottomContentPadding + 24,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Lucide.HatGlasses,
                size: 72,
                color: cs.onSurface.withValues(alpha: 0.42),
              ),
              const SizedBox(height: 18),
              Text(
                l10n.temporaryChatEmptyMessage,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: cs.onSurface.withValues(alpha: 0.68),
                  fontWeight: AppFontWeights.medium,
                ),
              ),
              if (footer != null) ...[
                const SizedBox(height: 16),
                SizedBox(height: 48, child: footer),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HomePageState extends State<HomePage>
    with TickerProviderStateMixin, RouteAware, WidgetsBindingObserver {
  // ============================================================================
  // UI Controllers (owned by State for lifecycle management)
  // ============================================================================

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  HomeSurface _surface = HomeSurface.chat;
  MessageListReadingPosition? _creationReadingPosition;
  StreamSubscription<ChatNavigationAction>? _navigationSub;
  OpenCreationArtwork? _artworkRequest;
  int _chatNavigationSerial = 0;
  final InteractiveDrawerController _drawerController =
      InteractiveDrawerController();
  final ValueNotifier<int> _assistantPickerCloseTick = ValueNotifier<int>(0);
  final FocusNode _inputFocus = FocusNode();
  final QuoteEditingController _inputController = QuoteEditingController();
  final ChatInputBarController _mediaController = ChatInputBarController();
  scroll_ctrl.ChatAutoFollowScrollController _scrollController =
      scroll_ctrl.ChatAutoFollowScrollController();
  String? _scrollConversationId;
  final GlobalKey _inputBarKey = GlobalKey();
  final GlobalKey _reasoningButtonKey = GlobalKey();
  final GlobalKey _selectionMiniMapKey = GlobalKey();
  final GlobalKey _selectionActionBarKey = GlobalKey();
  bool _scrollNavHovering = false;
  double _lastViewInsetBottom = 0;
  StreamSubscription<String>? _processTextSub;
  IncomingShareService? _incomingShares;
  // Only live Android sends have a target. Restored inbox items must never
  // attach to whichever editor happens to be focused after a restart.
  final _shareTargets = <String, ChatInputBarController>{};
  late Future<void> _chatReady;
  bool _readingIncomingShares = false;
  bool _readWholeShareInbox = false;
  final _recoveryShares = <({Conversation target, Set<String> ids})>[];
  int _shareRecoveryGeneration = 0;

  // ============================================================================
  // Page Controller (manages all business logic and state)
  // ============================================================================

  late HomePageController _controller;
  ModalRoute<dynamic>? _homeRoute;
  UpdateProvider? _updates;
  int _activeUpdateReplies() =>
      _controller.chatController.loadingConversationIds.length;
  late final QuoteInteractionController _quoteInteractions;
  bool _quoteSyncScheduled = false;
  (String?, int)? _quoteSourceVersion;
  int _quoteJumpSerial = 0;
  late final ConversationFindController _find;
  final _findField = TextEditingController();
  final _findFocus = FocusNode();
  final _chatFocus = FocusNode(debugLabel: 'Conversation');
  bool _returnToComposer = false;
  String? _findConversation;
  Map<String, int> _findVersions = const {};
  ValueListenable<int>? _findRevision;
  final _liveFindRows = <String, ConversationFindCandidate>{};
  final _findCache = ConversationFindCache();
  ConversationFindService? _findPresentation;

  ConversationFindService _findService() {
    final settings = context.read<SettingsProvider>();
    final id = _controller.currentConversation?.assistantId;
    return ConversationFindService(
      assistant: id == null
          ? null
          : context.read<AssistantProvider>().getById(id),
      userMarkdown: settings.enableUserMarkdown,
      assistantMarkdown: settings.enableAssistantMarkdown,
      splitAssistantParagraphs: settings.assistantBubbleSplitParagraphs,
      reasoningMarkdown: settings.enableReasoningMarkdown,
      parserOptions: markdownParserOptions(settings),
      translationPlaceholder: AppLocalizations.of(
        context,
      )!.chatMessageWidgetTranslating,
    );
  }

  ConversationFindCandidate _findSnapshot(ConversationFindCandidate row) {
    if (!row.streaming ||
        !_controller.streamingContentNotifier.hasNotifier(row.id)) {
      return row;
    }
    return ConversationFindCandidate(
      _controller.conversationFindStreamSnapshot(row.toMessage()),
      surfaces: row.surfaces,
    );
  }

  Future<Map<String, List<ConversationFindHit>>> _searchConversation(
    String query,
    FindOptions options,
    bool Function() current,
  ) async {
    final id = _controller.currentConversation?.id;
    if (id == null) return {};
    final service = _findPresentation = _findService();
    return service.search(
      context.read<ChatService>().conversationFindCandidates(
        id,
        isCurrent: current,
      ),
      query,
      options,
      cache: _findCache,
      isCurrent: current,
      liveCandidate: (row) {
        if (row.streaming) _liveFindRows[row.id] = row;
        return _findSnapshot(row);
      },
    );
  }

  void _onFindTextChanged(String id) {
    _find.streamChanged(id, () async {
      final stored = _liveFindRows[id];
      final message = _controller.messages.where((m) => m.id == id).firstOrNull;
      final row = message == null
          ? stored
          : ConversationFindCandidate(
              message,
              surfaces: stored?.surfaces ?? const {},
            );
      if (row == null) return const [];
      final result = await _findService().search(
        Stream.value([_findSnapshot(row)]),
        _find.query,
        _find.options,
      );
      return result[id] ?? const [];
    });
  }

  Future<void> _revealFind(
    ConversationFindHit hit,
    bool Function() valid,
  ) async {
    final id = _findConversation;
    bool current() =>
        mounted && valid() && _controller.currentConversation?.id == id;
    if (id == null || !current()) return;
    await _controller.scrollToMessageId(
      hit.messageId,
      stillCurrent: current,
      beforeScroll: () {
        if (hit.part == FindPart.translation) {
          _controller.ensureTranslationExpanded(hit.messageId);
        }
        if (hit.part == FindPart.reasoning) {
          _controller.ensureReasoningExpanded(hit.messageId);
          if (hit.segment case final index?) {
            _controller.ensureReasoningSegmentExpanded(hit.messageId, index);
          }
        }
      },
      revealMatch: (isCurrent, {required waitForMount}) {
        if (hit.surfaceKey case final key?) {
          return _controller.uiSearchNavigation.revealMatch(
            id,
            hit.messageId,
            key,
            isCurrent,
          );
        }
        return scrollToSourceGeometry(
          locate: () => _quoteInteractions.findRect(hit),
          scrollToRect: _controller.scrollToSourceRect,
          isCurrent: isCurrent,
          waitForMount: waitForMount,
        );
      },
    );
  }

  void _onFindChanged() {
    if ((_find.searching && !_find.hasPreview) || _find.activeHit == null) {
      _controller.cancelFindJump();
    }
  }

  void _onFindHistoryChanged() => _find.refresh();

  void _syncFindSession() {
    final id = _controller.currentConversation?.id;
    if (id != _findConversation) {
      _findRevision?.removeListener(_onFindHistoryChanged);
      _findRevision = null;
      _findConversation = id;
      _findPresentation = null;
      _findCache.clear();
      _findVersions = const {};
      _liveFindRows.clear();
      _find.setConversation(id);
      _findField.clear();
    } else if (_find.opened &&
        !mapEquals(_findVersions, _controller.versionSelections)) {
      _findVersions = Map.of(_controller.versionSelections);
      _find.refresh(preserve: false);
    }
  }

  void _openConversationFind() {
    if (!mounted) return;
    _syncFindSession();
    if (!_find.opened) {
      _returnToComposer =
          _inputFocus.hasFocus || _controller.userMessageEditState != null;
      final id = _findConversation;
      _findVersions = Map.of(_controller.versionSelections);
      if (id != null) {
        _findRevision =
            context.read<ChatService>().compressionHistoryRevisionListenable(id)
              ..addListener(_onFindHistoryChanged);
      }
    }
    final selected =
        _inputFocus.hasFocus &&
            _inputController.selection.isValid &&
            !_inputController.selection.isCollapsed
        ? _inputController.selection.textInside(_inputController.text)
        : AppSelectionArea.focusedSelection;
    final wasOpen = _find.opened;
    _find.open(selection: selected?.trim().isEmpty == true ? null : selected);
    if (!wasOpen && !PlatformUtils.isDesktop) setState(() {});
    _findField.value = TextEditingValue(
      text: _find.query,
      selection: TextSelection(baseOffset: 0, extentOffset: _find.query.length),
    );
    _findFocus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _find.opened) _findFocus.requestFocus();
    });
  }

  void _closeConversationFind() {
    _find.close();
    if (!PlatformUtils.isDesktop) setState(() {});
    _controller.uiSearchNavigation.clear();
    _findRevision?.removeListener(_onFindHistoryChanged);
    _findRevision = null;
    _liveFindRows.clear();
    if (_returnToComposer) {
      _inputFocus.requestFocus();
    } else {
      _chatFocus.requestFocus();
    }
  }

  Widget _chatFindShortcuts(Widget body) => ConversationFindShortcut(
    onOpen: _openConversationFind,
    child: Builder(
      builder: (focusContext) => Focus(
        focusNode: _chatFocus,
        // Capturing the covered chat's theme reattaches this focus node.
        autofocus: ModalRoute.isCurrentOf(focusContext) ?? true,
        skipTraversal: true,
        child: body,
      ),
    ),
  );

  PreferredSizeWidget _mobileFindHeader() => PreferredSize(
    preferredSize: const Size.fromHeight(kToolbarHeight),
    child: ConversationFindShortcut(
      onOpen: _openConversationFind,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: kToolbarHeight,
          child: _conversationFindBar(desktop: false),
        ),
      ),
    ),
  );

  ConversationFindBar _conversationFindBar({required bool desktop}) =>
      ConversationFindBar(
        find: _find,
        field: _findField,
        focusNode: _findFocus,
        compact: desktop,
        onClose: _closeConversationFind,
      );

  void _syncQuoteHighlights() {
    if (_quoteSyncScheduled) return;
    _quoteSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _quoteSyncScheduled = false;
      if (mounted) _quoteInteractions.setDraftQuotes(_inputController.quotes);
    });
  }

  Future<void> _insertSelectionQuote(QuoteRef quote) async {
    final conversationId = _controller.currentConversation?.id;
    await _inputController.retireMessageInput();
    if (!mounted) return;
    try {
      if (_controller.currentConversation?.id != conversationId) return;
      final result = _inputController.insertQuote(quote);
      final l10n = AppLocalizations.of(context)!;
      if (result == QuoteInsertion.duplicate ||
          result == QuoteInsertion.limit) {
        showAppSnackBar(
          context,
          message: result == QuoteInsertion.duplicate
              ? l10n.quoteDuplicate
              : l10n.quoteLimit,
        );
      }
    } finally {
      _inputController.resumeInput();
    }
    _inputFocus.requestFocus();
  }

  Future<bool> _jumpToQuote(QuoteRef quote) async {
    if (!quote.hasSourceRange) return false;
    final serial = ++_quoteJumpSerial;
    final previousConversation = _controller.currentConversation?.id;
    final source = (await context.read<ChatService>().loadMessagesByIds([
      quote.messageId,
    ])).firstOrNull;
    if (!mounted ||
        serial != _quoteJumpSerial ||
        _controller.currentConversation?.id != previousConversation) {
      return false;
    }
    final labels = AppLocalizations.of(context)!;
    if (source == null) {
      showAppSnackBar(context, message: labels.quoteSourceMissing);
      return false;
    }
    if (_controller.currentConversation?.id != source.conversationId) {
      await _controller.switchConversationAnimated(source.conversationId);
    }
    bool isCurrent() =>
        mounted &&
        serial == _quoteJumpSerial &&
        _controller.currentConversation?.id == source.conversationId;
    if (!isCurrent()) return false;
    await _controller.setSelectedVersion(
      source.groupId ?? source.id,
      source.version,
    );
    if (!isCurrent()) return false;
    await _controller.scrollToMessageId(source.id);
    if (!isCurrent()) return false;
    await _quoteInteractions.scrollToSource(
      quote,
      scrollToRect: _controller.scrollToSourceRect,
      isCurrent: isCurrent,
    );
    if (!mounted || !isCurrent()) return false;
    _quoteInteractions.reveal(quote);
    showAppSnackBar(context, message: labels.quoteLocated);
    return true;
  }

  // ============================================================================
  // Lifecycle
  // ============================================================================

  @override
  void initState() {
    super.initState();
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {}

    _controller = HomePageController(
      context: context,
      vsync: this,
      scaffoldKey: _scaffoldKey,
      inputBarKey: _inputBarKey,
      inputFocus: _inputFocus,
      inputController: _inputController,
      mediaController: _mediaController,
      scrollController: _scrollController,
      readHomeRoute: () => _homeRoute,
    );

    _updates = context.read<UpdateProvider?>();
    _updates?.activeReplyCount = _activeUpdateReplies;
    _find = ConversationFindController(
      search: _searchConversation,
      onReveal: _revealFind,
    )..addListener(_onFindChanged);
    _controller.onFindTextChanged = _onFindTextChanged;
    _controller.onFindGenerationFinished = (id) {
      if (id == _findConversation) {
        _liveFindRows.clear();
        _find.refresh();
      }
    };
    _quoteInteractions = QuoteInteractionController(
      onQuote: _insertSelectionQuote,
      onJump: _jumpToQuote,
      sourceExists: (id) => context.read<ChatService>().messageExists(id),
    );
    _inputController.addListener(_syncQuoteHighlights);
    _controller.onRevealConversation = () => _drawerController.jumpTo(0);
    _controller.addListener(_onControllerChanged);
    _drawerController.addListener(_onDrawerValueChanged);

    final initial = _chatReady = _controller.initChat(
      safeStart: widget.safeChat,
    );
    widget.safeChat?.trackInitialization(initial);
    if (PlatformUtils.isMobile) {
      SafeLaunchShortcut.listen(_requestSafeMenu);
      unawaited(
        initial.then<void>(
          (_) {
            if (mounted &&
                widget.safeChat != null &&
                !_safeMenuOpen &&
                identical(_chatReady, initial)) {
              return _finishAndroidSafeDraft(_controller.currentConversation);
            }
          },
          onError: (Object error, StackTrace stack) {
            if (!mounted || !identical(_chatReady, initial)) return;
            debugPrint('Chat startup failed: $error\n$stack');
            final failed = widget.safeChat;
            if (failed != null) _requestSafeMenu(failedStart: failed);
          },
        ),
      );
    }
    _navigationSub = ChatActionBus.instance.navigationStream.listen(
      _handleChatNavigation,
    );
    _initProcessText();
    _initIncomingShares();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _lastViewInsetBottom = View.of(context).viewInsets.bottom;
      }
      _controller.measureInputBar();
      if (!mounted) return;
      context.read<WorldBookProvider>().initialize();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Modal routes disable tickers only after an opaque route covers us.
    // Keep streaming visible behind translucent dialogs and bottom sheets.
    _controller.onHomeVisibilityChanged(TickerMode.valuesOf(context).enabled);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _controller.onAppLifecycleStateChanged(state);
    if (state == AppLifecycleState.resumed) _readIncomingShares();
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final nextInset = View.of(context).viewInsets.bottom;
    final keyboardOpening = nextInset > _lastViewInsetBottom + 0.5;
    _lastViewInsetBottom = nextInset;
    if (!keyboardOpening ||
        _surface != HomeSurface.chat ||
        !PlatformUtils.isMobileTarget) {
      return;
    }
    _controller.scrollCtrl.pinBottomDuringViewportResizeIfNeeded();
  }

  @override
  void didPushNext() {
    _controller.onDidPushNext();
  }

  @override
  void didPopNext() {
    _controller.onDidPopNext();
  }

  @override
  void dispose() {
    if (PlatformUtils.isMobile) SafeLaunchShortcut.listen(null);
    unawaited(_navigationSub?.cancel());
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    _processTextSub?.cancel();
    _incomingShares?.dispose();
    _findRevision?.removeListener(_onFindHistoryChanged);
    _controller.onFindTextChanged = null;
    _controller.onFindGenerationFinished = null;
    _find.dispose();
    _findFocus.dispose();
    _findField.dispose();
    _chatFocus.dispose();
    if (_updates?.activeReplyCount == _activeUpdateReplies) {
      _updates?.activeReplyCount = null;
    }
    _controller.removeListener(_onControllerChanged);
    _drawerController.removeListener(_onDrawerValueChanged);
    _controller.dispose();
    _inputController.removeListener(_syncQuoteHighlights);
    _quoteInteractions.dispose();
    _inputFocus.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    routeObserver.unsubscribe(this);
    super.dispose();
  }

  final Map<String, (String, CompressionPhase, String?)> _compressionNotices =
      {};

  void _observeCompression() {
    final chat = context.read<ChatService>();
    for (final task in chat.contextCompression.tasks.toList()) {
      final state = (task.id, task.phase, task.error);
      if (_compressionNotices[task.conversationId] == state) continue;
      _compressionNotices[task.conversationId] = state;
      final phase = task.phase;
      if (task.conversationId != _controller.currentConversation?.id ||
          (task.active && phase != CompressionPhase.review)) {
        continue;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            task.phase != phase ||
            chat.contextCompression.taskFor(task.conversationId)?.id !=
                task.id ||
            _controller.currentConversation?.id != task.conversationId) {
          return;
        }
        final l10n = AppLocalizations.of(context)!;
        void retry() => _retryCompressionTask(task);
        void options() => _showCompressContextOptions(
          targetConversationId: task.conversationId,
          initialOptions: task.options,
          initialError: task.error,
          reviewPending: false,
        );
        switch (phase) {
          case CompressionPhase.completed:
            final node = chat
                .contextOperationsFor(task.conversationId)
                .where((op) => op.id == task.id)
                .firstOrNull;
            showAppSnackBar(
              context,
              message: l10n.compressSuccessSnack(
                task.previousBudget == null
                    ? '—'
                    : contextTokenValue(task.previousBudget!.usedTokens),
                task.budget == null
                    ? '—'
                    : contextTokenValue(task.budget!.usedTokens),
              ),
              actionLabel: task.resultConversationId != null
                  ? l10n.contextOpenNewChat
                  : l10n.contextDetailTitle,
              onAction: () {
                if (task.resultConversationId != null) {
                  _controller.switchConversationAnimated(
                    task.resultConversationId!,
                  );
                } else if (node != null) {
                  showContextOperationDetails(
                    context,
                    chat: chat,
                    conversationId: task.conversationId,
                    operation: node,
                    onViewOriginal: _controller.scrollToMessageId,
                    onRecompress: options,
                  );
                }
              },
            );
          case CompressionPhase.cancelled:
            if (task.error != 'context_cleared') {
              showAppSnackBar(context, message: l10n.compressCancelledSnack);
            }
          case CompressionPhase.review:
            showAppSnackBar(
              context,
              message: task.error == null
                  ? l10n.compressionPreviewOnly
                  : compressionErrorLabel(l10n, task.error!),
              type: NotificationType.warning,
              actionLabel: l10n.contextViewGenerated,
              onAction: () => showCompressionReview(
                context,
                chat: chat,
                task: task,
                onRecompress: options,
              ),
            );
          case CompressionPhase.failed:
          case CompressionPhase.interrupted:
            final action = compressionRecoveryActions(
              l10n,
              error: task.error,
              native: task.options.native,
              onRetry: retry,
              onAdjust: options,
              resumable: task.checkpoint != null,
            ).first;
            showAppSnackBar(
              context,
              message: compressionFailureLabel(l10n, task),
              type: NotificationType.warning,
              actionLabel: action.label,
              onAction: action.onTap,
            );
          default:
            break;
        }
      });
    }
  }

  String _queuedPauseReason() {
    final l10n = AppLocalizations.of(context)!;
    final task = context.read<ChatService>().contextCompression.taskFor(
      _controller.currentConversation?.id ?? '',
    );
    if (task?.error == 'context_changed') {
      return l10n.compressStaleSnack;
    }
    if (task?.phase == CompressionPhase.review) {
      return compressionErrorLabel(l10n, task!.error ?? '');
    }
    if (task?.phase == CompressionPhase.failed ||
        task?.phase == CompressionPhase.interrupted) {
      return l10n.chatInputBarQueuedCompressionFailed;
    }
    if (task?.phase == CompressionPhase.cancelled) {
      return l10n.chatInputBarQueuedCompressionCancelled;
    }
    return l10n.chatInputBarQueuedPausedHold;
  }

  Future<void> _clearContextWithNotice() async {
    final id = _controller.currentConversation?.id;
    if (id == null) return;
    final task = context.read<ChatService>().contextCompression.taskFor(id);
    final discarded = task?.active ?? false;
    await _controller.clearContext();
    if (mounted && discarded) {
      final l10n = AppLocalizations.of(context)!;
      showAppSnackBar(
        context,
        message: l10n.compressDiscardedSnack,
        actionLabel: task!.summary.isEmpty ? null : l10n.compressCopyResult,
        onAction: task.summary.isEmpty
            ? null
            : () => Clipboard.setData(ClipboardData(text: task.summary)),
      );
    }
  }

  void _onControllerChanged() {
    _syncFindSession();
    _observeCompression();
    final conversationId = _controller.currentConversation?.id;
    final quoteVersion = (
      conversationId,
      conversationId == null
          ? 0
          : context.read<ChatService>().getMessageCount(conversationId),
    );
    if (quoteVersion != _quoteSourceVersion) {
      _quoteSourceVersion = quoteVersion;
      _quoteInteractions.refreshSources();
    }
    if (conversationId != null && conversationId != _scrollConversationId) {
      final previousId = _scrollConversationId;
      final previousBookmark = _creationReadingPosition;
      _creationReadingPosition = null;
      _scrollConversationId = conversationId;
      final previous = _scrollController;
      final replacement = scroll_ctrl.ChatAutoFollowScrollController();
      _scrollController = replacement;
      _controller.replaceScrollController(
        replacement,
        previousId: previousId,
        previousBookmark: previousBookmark,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    if (mounted) setState(() {});
  }

  void _onDrawerValueChanged() {
    _controller.onDrawerValueChanged(_drawerController.value);
    // Close assistant picker when drawer closes
    if (_drawerController.value < 0.95) {
      final sp = context.read<SettingsProvider>();
      if (!sp.keepAssistantListExpandedOnSidebarClose) {
        _assistantPickerCloseTick.value++;
      }
    }
  }

  void _initProcessText() {
    if (!PlatformUtils.isAndroid) return;
    AndroidProcessText.ensureInitialized();
    _processTextSub = AndroidProcessText.stream.listen(_handleProcessText);
    AndroidProcessText.getInitialText().then((text) {
      if (text != null &&
          mounted &&
          widget.safeChat == null &&
          !_safeMenuOpen) {
        _handleProcessText(text);
      }
    });
  }

  bool _safeMenuOpen = false;
  late bool _waitingForSafeDraft =
      PlatformUtils.isAndroid && widget.safeChat != null;
  // An explicit Android text selection made during recovery belongs to the new draft.
  StringBuffer? _recoveryProcessText;

  void _requestSafeMenu({SafeChatStart? failedStart}) {
    if (_safeMenuOpen || !mounted) return;
    _safeMenuOpen = true;
    _shareRecoveryGeneration++;
    _readWholeShareInbox = false;
    _recoveryShares.clear();
    _shareTargets.clear();
    _waitingForSafeDraft = PlatformUtils.isAndroid;
    _chatNavigationSerial++;
    _controller.setSafeLaunchMenuOpen(true);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      Conversation? fresh;
      try {
        await SafeLaunchHost.show(
          context,
          failedStart: failedStart,
          access: () async => SafeLaunchData(
            context.read<ChatService>(),
            context.read<BusinessRepository>(),
            context.read<BusinessPreferences>(),
          ),
          onStart: (id) async {
            await (_chatReady = _controller.startSafeChat(id));
            if (!mounted) return;
            fresh = _controller.currentConversation;
            _drawerController.jumpTo(0);
            _openChatSurface();
          },
        );
      } finally {
        if (mounted) {
          _safeMenuOpen = false;
          _controller.setSafeLaunchMenuOpen(false);
          await _finishAndroidSafeDraft(fresh);
        }
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _finishAndroidSafeDraft(Conversation? fresh) async {
    if (!PlatformUtils.isAndroid || fresh == null) return;
    final input = await SafeLaunchShortcut.takeAndroidDraftInput();
    if (!mounted) return;
    final selected = _recoveryProcessText ?? StringBuffer();
    selected.write(input.text);
    _recoveryProcessText = null;
    _waitingForSafeDraft = _safeMenuOpen;
    if (selected.isNotEmpty) _handleProcessText(selected.toString());
    if (input.shareIds.isNotEmpty) {
      _recoveryShares.add((target: fresh, ids: input.shareIds.toSet()));
    }
    if (_recoveryShares.isNotEmpty) {
      await _drainIncomingShares();
    }
  }

  // The drawer keeps its last value after a switch to the wide layout.
  bool get _chatDrawerClosed =>
      MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet ||
      _drawerController.isClosed;

  bool get _editingChat =>
      mounted &&
      !_safeMenuOpen &&
      !_waitingForSafeDraft &&
      _surface == HomeSurface.chat &&
      _homeRoute?.isCurrent == true &&
      _chatDrawerClosed &&
      _mediaController.draftOwnerId != null &&
      _mediaController.draftOwnerId == _controller.currentConversation?.id &&
      _mediaController.canInsertKeyboardImage;

  void _initIncomingShares() {
    if (!PlatformUtils.isMobile) return;
    _incomingShares = IncomingShareService()
      ..listen(
        onShareStarted: (id) {
          if (_editingChat) _shareTargets[id] = _mediaController.capture();
        },
        onShareAborted: _shareTargets.remove,
        onChanged: _readIncomingShares,
        onFailed: _showIncomingShareFailure,
      );
    _incomingShares!.progress.addListener(() {
      _mediaController.shareImport.value = _incomingShares!.progress.value;
    });
    _mediaController.cancelShareImport = () =>
        unawaited(_incomingShares!.cancelImport());
    if (widget.safeChat == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _readIncomingShares(),
      );
    }
  }

  void _showIncomingShareFailure() {
    if (!mounted) return;
    showAppSnackBar(
      context,
      message: AppLocalizations.of(context)!.incomingShareFailed,
      type: NotificationType.error,
    );
  }

  void _readIncomingShares() {
    if (_safeMenuOpen || _waitingForSafeDraft) return;
    _readWholeShareInbox = true;
    unawaited(_drainIncomingShares());
  }

  // One inbox read may also include older, unrelated deliveries. Keep those
  // in the inbox while we attach the focused draft's stickers.
  ChatInputBarController? _takeKeyboardTarget(List<IncomingShare> shares) {
    final editing = _editingChat;
    final images = <IncomingShare>[];
    ChatInputBarController? target;
    for (final share in shares) {
      final captured = _shareTargets.remove(share.id);
      if (editing &&
          share.keyboardImage &&
          captured?.canInsertKeyboardImage == true) {
        images.add(share);
        target = captured;
      }
    }
    if (target != null && images.length < shares.length) {
      shares
        ..clear()
        ..addAll(images);
      _readWholeShareInbox = true;
    }
    return target;
  }

  Future<void> _drainIncomingShares() async {
    final service = _incomingShares;
    if (service == null || !mounted || _safeMenuOpen || _waitingForSafeDraft) {
      return;
    }
    if (_readingIncomingShares) return;
    _readingIncomingShares = true;
    try {
      await _chatReady;
      if (!mounted || _safeMenuOpen) return;
      final drafts = context.read<ChatService>().composerDrafts;
      while (mounted &&
          !_safeMenuOpen &&
          !_waitingForSafeDraft &&
          (_readWholeShareInbox || _recoveryShares.isNotEmpty)) {
        final recovery = _recoveryShares.isEmpty
            ? null
            : _recoveryShares.removeAt(0);
        if (recovery == null) _readWholeShareInbox = false;
        final generation = _shareRecoveryGeneration;
        bool current() =>
            !_safeMenuOpen && generation == _shareRecoveryGeneration;
        final pendingShares = await service.pending(onlyIds: recovery?.ids);
        final shares = <IncomingShare>[];
        for (final share in pendingShares) {
          if (await drafts?.hasShareReceipt(share.id) == true) {
            _shareTargets.remove(share.id);
            await service.acknowledge([share]);
            await drafts?.acknowledgeShares([share.id]);
          } else {
            shares.add(share);
          }
        }
        if (!mounted || !current() || shares.isEmpty) continue;
        final keyboard = recovery == null && _shareTargets.isNotEmpty
            ? _takeKeyboardTarget(shares)
            : null;
        final hasContent = shares.any(
          (share) => share.text.trim().isNotEmpty || share.files.isNotEmpty,
        );
        if (hasContent) {
          if (recovery == null && keyboard == null) {
            final homeRoute = _homeRoute;
            Navigator.of(
              context,
            ).popUntil((route) => route == homeRoute || route.isFirst);
            _drawerController.close();
            await WidgetsBinding.instance.endOfFrame;
            if (!mounted || !current()) continue;
          }
          final ChatInputData input;
          try {
            input = await service.prepare(
              shares,
              uploadDirectory:
                  await (keyboard?.uploadDirectory() ??
                      drafts?.directoryFor('share-import')),
            );
          } on ShareImportCancelled {
            await service.acknowledge(shares);
            continue;
          }
          if (!mounted || !current()) {
            await service.discardPrepared(input);
            continue;
          }
          if (keyboard != null) {
            if (!_editingChat || !keyboard.canInsertKeyboardImage) {
              // The original files are still in the inbox. Retry through the
              // ordinary share flow instead of inserting into another chat.
              _readWholeShareInbox = true;
              await service.discardPrepared(input);
              continue;
            }
            await keyboard.insertKeyboardImages(
              input.imagePaths,
              shares.map((share) => share.id),
            );
          } else {
            var accepted = false;
            var completed = false;
            try {
              // Check the current draft at delivery time: preparing a large
              // attachment may take long enough for the user to keep typing.
              accepted = await _controller.acceptIncomingShareDraft(
                input,
                shareIds: shares.map((share) => share.id),
                destination: recovery?.target,
              );
              completed = true;
            } finally {
              // The durable store owns a separate copy; native delivery remains
              // unacknowledged if persistence failed.
              if ((completed && drafts != null) ||
                  (drafts == null && !accepted)) {
                await service.discardPrepared(input);
              }
            }
            // Recovery can dismiss the ordinary draft conflict dialog. Its
            // null result did not reject the share on behalf of the user.
            if (!accepted && (!mounted || !current())) continue;
          }
        }
        if (shares.any((share) => share.failedFiles > 0)) {
          _showIncomingShareFailure();
        }
        await service.acknowledge(shares);
        await drafts?.acknowledgeShares(shares.map((share) => share.id));
      }
    } on MissingPluginException {
      // The desktop/test host does not have a mobile incoming-share inbox.
    } catch (_) {
      _showIncomingShareFailure();
    } finally {
      _readingIncomingShares = false;
    }
  }

  void _handleProcessText(String text) {
    if (!mounted) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    if (_safeMenuOpen || _waitingForSafeDraft) {
      (_recoveryProcessText ??= StringBuffer()).write(trimmed);
      return;
    }
    final current = _inputController.text;
    final selection = _inputController.selection;
    final start = (selection.start >= 0 && selection.start <= current.length)
        ? selection.start
        : current.length;
    final end =
        (selection.end >= 0 &&
            selection.end <= current.length &&
            selection.end >= start)
        ? selection.end
        : start;
    final next = current.replaceRange(start, end, trimmed);
    _inputController.value = _inputController.value.copyWith(
      text: next,
      selection: TextSelection.collapsed(offset: start + trimmed.length),
      composing: TextRange.empty,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _safeMenuOpen) return;
      _controller.forceScrollToBottomSoon(animate: false);
      _inputFocus.requestFocus();
    });
  }

  // ============================================================================
  // Build Methods
  // ============================================================================

  @override
  Widget build(BuildContext context) {
    // Keep action callbacks on the page's live context. Dialogs must not
    // capture the deferred theme intended only for this page's contents.
    final page = SelectionBackScope(
      selecting: _controller.selecting,
      onCancel: () {
        if (_chatDrawerClosed) {
          _controller.cancelSelection();
        }
      },
      child: VisibleRouteTheme(
        child: UiActionsScope(
          onDraft: _controller.stageUiDraft,
          child: UiSearchNavigationScope(
            navigation: _controller.uiSearchNavigation,
            child: QuoteInteractionScope(
              controller: _quoteInteractions,
              child: _buildPage(context),
            ),
          ),
        ),
      ),
    );

    // A translucent route changes isCurrent even while the chat stays visible.
    // Observe it here so pushing a dialog doesn't rebuild the chat and sidebar.
    return Builder(
      builder: (routeContext) {
        final route = ModalRoute.of(routeContext);
        if (route != _homeRoute) {
          routeObserver.unsubscribe(this);
          _homeRoute = route;
          if (route != null) routeObserver.subscribe(this, route);
        }
        return page;
      },
    );
  }

  void _openCreation({bool closeDrawer = true}) {
    if (closeDrawer) unawaited(_drawerController.close());
    if (_surface == HomeSurface.creation) return;
    _creationReadingPosition = MessageListReadingPosition.capture(
      _scrollController,
    );
    FocusManager.instance.primaryFocus?.unfocus();
    _controller.cancelSelection();
    unawaited(context.read<SettingsProvider>().markMediaEntrySeen());
    setState(() => _surface = HomeSurface.creation);
  }

  void _openChatSurface({bool resumeReading = false}) {
    if (_surface == HomeSurface.chat) return;
    final bookmark = _creationReadingPosition;
    _creationReadingPosition = null;
    if (resumeReading && !_scrollController.hasClients) {
      unawaited(
        _controller.scrollCtrl.resumeReadingPosition(
          initialPixels: bookmark?.pixels,
          align: bookmark == null || bookmark.atLatest ? null : bookmark.align,
        ),
      );
    }
    setState(() {
      _surface = HomeSurface.chat;
      _artworkRequest = null;
    });
  }

  Future<void> _handleChatNavigation(ChatNavigationAction action) async {
    if (!mounted ||
        _safeMenuOpen ||
        _controller.isDesktopPlatform && _homeRoute?.isCurrent == false) {
      return;
    }
    final serial = ++_chatNavigationSerial;
    bool current() => mounted && serial == _chatNavigationSerial;
    if (action is OpenCreationArtwork) {
      if (_controller.isDesktopPlatform) return;
      _openCreation();
      setState(() => _artworkRequest = action);
      return;
    }
    if (!_controller.isDesktopPlatform) {
      final route = _homeRoute;
      if (route != null) {
        Navigator.of(
          context,
        ).popUntil((candidate) => identical(candidate, route));
      }
      unawaited(_drawerController.close());
      _openChatSurface(resumeReading: action is PrefillChatImage);
    }
    try {
      await _chatReady;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || serial != _chatNavigationSerial) return;
      switch (action) {
        case PrefillChatImage(:final path):
          if (await _controller.prefillCreationImage(path)) return;
        case OpenConversationMessage(
          :final conversationId,
          :final messageId,
          :final selectVersion,
        ):
          if (context.read<ChatService>().isArchived(conversationId)) {
            showAppSnackBar(
              context,
              message: AppLocalizations.of(context)!.chatArchiveOpenHint,
            );
            return;
          }
          if (await _controller.openMessageSource(
            selectVersion: selectVersion,
            conversationId: conversationId,
            messageId: messageId,
            stillCurrent: current,
          )) {
            return;
          }
        case OpenCreationArtwork():
          return;
      }
    } catch (_) {
      // The target conversation or image may have been removed during navigation.
    }
    if (mounted && current()) {
      showAppSnackBar(
        context,
        message: action is OpenConversationMessage && !action.selectVersion
            ? AppLocalizations.of(context)!.storageImageSourceNotFound
            : AppLocalizations.of(context)!.creationActionFailed,
      );
    }
  }

  Widget _buildPage(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final desktop = !kIsWeb && _controller.isDesktopPlatform;
    final cs = Theme.of(context).colorScheme;
    final settings = context.watch<SettingsProvider>();
    final assistant = context.watch<AssistantProvider>().currentAssistant;
    final previous = _findPresentation;
    if (_find.opened && previous != null) {
      final next = _findService();
      if (!previous.usesSamePresentation(next)) {
        _findPresentation = next;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _find.opened && identical(_findPresentation, next)) {
            _find.refresh();
          }
        });
      }
    }

    final modelInfo = getModelDisplayInfo(
      settings,
      conversation: _controller.currentConversation,
      assistant: assistant,
    );

    _controller.setCompactDesktopLayout(
      desktop && width < AppBreakpoints.tablet,
    );
    if (desktop ||
        _surface == HomeSurface.chat && width >= AppBreakpoints.tablet) {
      return _buildTabletLayout(
        context,
        providerName: modelInfo.providerName,
        modelDisplay: modelInfo.modelDisplay,
        cs: cs,
      );
    }

    return _buildMobileLayout(
      context,
      providerName: modelInfo.providerName,
      modelDisplay: modelInfo.modelDisplay,
      cs: cs,
    );
  }

  Widget _buildMobileLayout(
    BuildContext context, {
    required String? providerName,
    required String? modelDisplay,
    required ColorScheme cs,
  }) {
    final allSelected = _controller.allSelectableMessagesSelected;

    final creation = _surface == HomeSurface.creation;
    return PopScope(
      canPop: !creation,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && creation && _drawerController.isClosed) {
          _openChatSurface(resumeReading: true);
        }
      },
      child: HomeMobileScaffold(
        scaffoldKey: _scaffoldKey,
        creationSelected: creation,
        onOpenCreation: context.read<MediaCreationController?>() == null
            ? null
            : _openCreation,
        drawerController: _drawerController,
        assistantPickerCloseTick: _assistantPickerCloseTick,
        loadingConversationIds: _controller.loadingConversationIds,
        conversationId: _controller.currentConversation?.id,
        providerName: providerName,
        modelDisplay: modelDisplay,
        onToggleDrawer: () => _drawerController.toggle(),
        onDismissKeyboard: _controller.dismissKeyboard,
        onSelectConversation: (id) {
          _openChatSurface(
            resumeReading: id == _controller.currentConversation?.id,
          );
          _controller.switchConversationAnimated(id);
        },
        onNewConversation: () async {
          await _controller.createNewConversationAnimated();
        },
        onOpenMiniMap: _openMiniMap,
        onCreateNewConversation: () async {
          _openChatSurface();
          await _controller.createNewConversationAnimated();
          if (mounted) {
            _controller.forceScrollToBottomSoon(animate: false);
          }
        },
        onToggleTemporaryConversation: () async {
          await _controller.toggleTemporaryConversation();
          if (mounted) {
            _controller.forceScrollToBottomSoon(animate: false);
          }
        },
        canToggleTemporaryConversation:
            _controller.canToggleTemporaryConversation,
        temporaryConversationEnabled: _controller.isTemporaryConversation,
        onSelectModel: () =>
            showModelSelectSheet(context, controller: _controller),
        onOpenSearchResult: (convId, msgId, surfaceKey) async {
          _openChatSurface(
            resumeReading:
                msgId.isEmpty && convId == _controller.currentConversation?.id,
          );
          await _controller.openSearchResult(
            conversationId: convId,
            messageId: msgId,
            surfaceKey: surfaceKey,
          );
        },
        appBarOverride: _find.opened
            ? _mobileFindHeader()
            : _controller.selecting
            ? ChatSelectionAppBar(
                selectedCount: _controller.selectedCount,
                allSelected: allSelected,
                onClose: _controller.cancelSelection,
                onOpenMiniMap: () {
                  unawaited(_openSelectionMiniMap());
                },
                miniMapKey: _selectionMiniMapKey,
                onToggleSelectAll: _controller.toggleSelectAll,
                onInvertSelection: _controller.invertSelection,
              )
            : null,
        body: creation
            ? MediaCreationPage(
                onOpenDrawer: () => _drawerController.open(),
                artworkRequest: _artworkRequest,
                onArtworkOpened: () => setState(() => _artworkRequest = null),
              )
            : _chatFindShortcuts(
                _wrapWithDropTarget(_buildMobileBody(context, cs)),
              ),
      ),
    );
  }

  Widget _buildMobileBody(BuildContext context, ColorScheme cs) {
    final bottomContentPadding = _controller.inputBarHeight + 16;
    final topContentPadding = _chatTopOverlayInset(context) + 8;
    final backgroundImageActive = _assistantBackgroundActive(context);

    return ChatInputOverlayLayout(
      topInset: _chatTopOverlayInset(context),
      editingUserMessage: _controller.isUserMessageEditActive,
      // The full-window artwork already sits behind the Scaffold
      // (MobileBackgroundLayer); painting it again inside the body would only
      // duplicate it in a box that shrinks with the keyboard.
      topBackground: backgroundImageActive
          ? const ChatAssistantBackground(expand: false, pinnedToBackdrop: true)
          : null,
      backgroundImageActive: backgroundImageActive,
      content: Builder(
        builder: (context) {
          final content = KeyedSubtree(
            key: ValueKey<String>(
              _controller.currentConversation?.id ?? 'none',
            ),
            child: _buildMessageListView(
              context,
              topContentPadding: topContentPadding,
              bottomContentPadding: bottomContentPadding,
              dividerPadding: const EdgeInsets.symmetric(
                vertical: 10,
                horizontal: AppSpacing.md,
              ),
            ),
          );
          return FadeTransition(
            opacity: _controller.convoFade,
            child: _wrapMessageJumpTransition(content),
          );
        },
      ),
      bottomOverlay: _controller.selecting
          ? _buildSelectionActionBar(context)
          : NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (n) {
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _controller.measureInputBar(),
                );
                return false;
              },
              child: SizeChangedLayoutNotifier(
                child: Builder(
                  builder: (context) =>
                      _buildChatInputBar(context, isTablet: false),
                ),
              ),
            ),
      foreground: _buildForegroundOverlay(context),
    );
  }

  Widget _buildTabletLayout(
    BuildContext context, {
    required String? providerName,
    required String? modelDisplay,
    required ColorScheme cs,
  }) {
    _controller.initDesktopUi();

    final allSelected = _controller.allSelectableMessagesSelected;

    return HomeDesktopScaffold(
      scaffoldKey: _scaffoldKey,
      onOpenCreation:
          !_controller.isDesktopPlatform &&
              context.read<MediaCreationController?>() != null
          ? () => _openCreation(closeDrawer: false)
          : null,
      assistantPickerCloseTick: _assistantPickerCloseTick,
      loadingConversationIds: _controller.loadingConversationIds,
      conversationId: _controller.currentConversation?.id,
      providerName: providerName,
      modelDisplay: modelDisplay,
      modelProviderKey: _resolvedChatModel().providerKey,
      modelId: _resolvedChatModel().modelId,
      compact:
          _controller.isDesktopPlatform &&
          MediaQuery.sizeOf(context).width < AppBreakpoints.tablet,
      tabletSidebarOpen: _controller.tabletSidebarOpen,
      embeddedSidebarWidth: _controller.embeddedSidebarWidth,
      sidebarMinWidth: HomePageController.sidebarMinWidth,
      sidebarMaxWidth: HomePageController.sidebarMaxWidth,
      onToggleSidebar: _controller.toggleTabletSidebar,
      onSelectConversation: (id) {
        _controller.closeCompactSidebar();
        _controller.switchConversationAnimated(id);
      },
      onNewConversation: () async {
        _controller.closeCompactSidebar();
        await _controller.createNewConversationAnimated();
      },
      onCreateNewConversation: () async {
        await _controller.createNewConversationAnimated();
        if (mounted) _controller.forceScrollToBottomSoon(animate: false);
      },
      onToggleTemporaryConversation: () async {
        await _controller.toggleTemporaryConversation();
        if (mounted) _controller.forceScrollToBottomSoon(animate: false);
      },
      canToggleTemporaryConversation:
          _controller.canToggleTemporaryConversation,
      temporaryConversationEnabled: _controller.isTemporaryConversation,
      onOpenSearchResult: (convId, msgId, surfaceKey) {
        _controller.closeCompactSidebar();
        return _controller.openSearchResult(
          conversationId: convId,
          messageId: msgId,
          surfaceKey: surfaceKey,
        );
      },
      onSelectModel: () =>
          showModelSelectSheet(context, controller: _controller),
      onSidebarWidthChanged: _controller.updateSidebarWidth,
      onSidebarWidthChangeEnd: _controller.saveSidebarWidth,
      buildAssistantBackground: _buildAssistantBackground,
      appBarOverride: !PlatformUtils.isDesktop && _find.opened
          ? _mobileFindHeader()
          : _controller.selecting
          ? ChatSelectionAppBar(
              selectedCount: _controller.selectedCount,
              allSelected: allSelected,
              onClose: _controller.cancelSelection,
              onOpenMiniMap: () {
                unawaited(_openSelectionMiniMap());
              },
              miniMapKey: _selectionMiniMapKey,
              onToggleSelectAll: _controller.toggleSelectAll,
              onInvertSelection: _controller.invertSelection,
            )
          : null,
      body: _chatFindShortcuts(
        _wrapWithDropTarget(_buildTabletBody(context, cs)),
      ),
    );
  }

  Future<void> _openSelectionMiniMap() async {
    final collapsed = await _controller
        .loadAllCollapsedMessagesForCurrentConversation();
    if (!mounted) return;
    if (collapsed.isEmpty) return;

    if (PlatformUtils.isDesktop &&
        _selectionActionBarKey.currentContext != null) {
      await showDesktopMiniMapPopover(
        context,
        anchorKey: _selectionActionBarKey,
        messages: collapsed,
        selecting: true,
        selectedMessageIds: _controller.selectedItems,
        selectionListenable: _controller,
        onToggleSelection: (id) => _controller.toggleSelection(
          id,
          !_controller.selectedItems.contains(id),
        ),
      );
      return;
    }

    await showMiniMapSheet(
      context,
      collapsed,
      selecting: true,
      selectedMessageIds: _controller.selectedItems,
      selectionListenable: _controller,
      onToggleSelection: (id) => _controller.toggleSelection(
        id,
        !_controller.selectedItems.contains(id),
      ),
    );
  }

  Widget _buildSelectionActionBar(BuildContext context) {
    return ChatSelectionActionBar(
      key: _selectionActionBarKey,
      hasSelection: _controller.selectedCount > 0,
      hasMultiVersionSelection:
          _controller.selectedMessagesIncludeMultipleVersions,
      onShare: _controller.exportSelectedMessages,
      onDeleteCurrentVersions: () {
        unawaited(
          _handleDeleteSelectedMessages(context, deleteAllVersions: false),
        );
      },
      onDeleteAllVersions: () {
        unawaited(
          _handleDeleteSelectedMessages(context, deleteAllVersions: true),
        );
      },
    );
  }

  Widget _buildTabletBody(BuildContext context, ColorScheme cs) {
    final fullWidth =
        !kIsWeb &&
        _controller.isDesktopPlatform &&
        context.watch<SettingsProvider>().desktopFullWidthChat;
    final maxContentWidth = fullWidth
        ? double.infinity
        : ChatLayoutConstants.maxContentWidth;
    final bottomContentPadding = _controller.inputBarHeight + 16;
    final topContentPadding = _chatTopOverlayInset(context) + 8;
    final backgroundImageActive = _assistantBackgroundActive(context);

    return ChatInputOverlayLayout(
      topInset: _chatTopOverlayInset(context),
      editingUserMessage: _controller.isUserMessageEditActive,
      topBackground: backgroundImageActive
          ? const ChatAssistantBackground(
              desktop: true,
              includeSurfaceFill: true,
              pinnedToBackdrop: true,
            )
          : null,
      backgroundImageActive: backgroundImageActive,
      content: FadeTransition(
        opacity: _controller.convoFade,
        child: _wrapMessageJumpTransition(
          KeyedSubtree(
            key: ValueKey<String>(
              _controller.currentConversation?.id ?? 'none',
            ),
            child: _buildMessageListView(
              context,
              fullWidth: fullWidth,
              topContentPadding: topContentPadding,
              bottomContentPadding: bottomContentPadding,
              dividerPadding: const EdgeInsets.symmetric(
                vertical: 8,
                horizontal: 12,
              ),
            ),
          ),
        ),
      ),
      bottomOverlay: _controller.selecting
          ? ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: ChatLayoutConstants.maxContentWidth,
              ),
              child: _buildSelectionActionBar(context),
            )
          : NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (n) {
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _controller.measureInputBar(),
                );
                return false;
              },
              child: SizeChangedLayoutNotifier(
                child: Builder(
                  builder: (context) => ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxContentWidth),
                    child: _buildChatInputBar(context, isTablet: true),
                  ),
                ),
              ),
            ),
      foreground: _buildForegroundOverlay(context),
    );
  }

  // ============================================================================
  // UI Component Builders
  // ============================================================================

  Widget _buildAssistantBackground(BuildContext context) {
    return const ChatAssistantBackground(
      desktop: true,
      includeSurfaceFill: true,
    );
  }

  bool _assistantBackgroundActive(BuildContext context) {
    return ChatBackdropSpec.resolve(context).active;
  }

  double _chatTopOverlayInset(BuildContext context) {
    return kToolbarHeight + MediaQuery.paddingOf(context).top;
  }

  Widget _buildMessageListView(
    BuildContext context, {
    bool fullWidth = false,
    required double topContentPadding,
    required double bottomContentPadding,
    required EdgeInsetsGeometry dividerPadding,
  }) {
    final assistant = context.watch<AssistantProvider>().currentAssistant;
    final promptFooter =
        assistant?.allowConversationSystemPrompt == true &&
            !_controller.isCurrentConversationLoading &&
            !_controller.selecting
        ? ConversationSystemPromptButton(
            assistantId: assistant!.id,
            conversationId: _controller.currentConversation?.id,
            backgroundImageActive: _assistantBackgroundActive(context),
          )
        : null;
    final conversationId = _controller.currentConversation?.id;
    // Tasks mutate in place, so retain the fields that affect timeline layout
    // as values rather than selecting only the task's identity.
    final (compression, _, _, _) = context
        .select<
          ChatService,
          (ContextCompressionTask?, CompressionPhase?, String?, String?)
        >((chat) {
          final task = conversationId == null
              ? null
              : chat.contextCompression.taskFor(conversationId);
          return (task, task?.phase, task?.anchorGroupId, task?.error);
        });
    final contextOperations = context
        .select<ChatService, List<ContextOperation>>(
          (chat) => conversationId == null
              ? const []
              : chat.contextOperationsFor(conversationId),
        );
    final chat = context.read<ChatService>();
    final footer = promptFooter;
    if (_controller.isTemporaryConversation &&
        _controller.chatController.collapsedMessages.isEmpty) {
      return _TemporaryConversationEmptyState(
        topContentPadding: topContentPadding,
        bottomContentPadding: bottomContentPadding,
        footer: footer,
      );
    }

    final settings = context.watch<SettingsProvider>();
    final suggestionsEnabled = settings.isSuggestionGenerationEnabled;
    final suggestions = context.select<ChatService, List<String>>(
      (chat) => suggestionsEnabled && conversationId != null
          ? (chat.getConversation(conversationId)?.chatSuggestions ?? const [])
          : const [],
    );
    return MessageListView(
      contextTask: compression,
      contextTaskRevision: compression == null
          ? null
          : '${compression.id}:${compression.phase.name}:${compression.anchorGroupId}:${compression.error}',
      contextTaskWaitingForApproval:
          compression?.phase == CompressionPhase.waiting &&
          context.watch<ToolApprovalService>().pendingRequests.any(
            (request) => request.conversationId == conversationId,
          ),
      onOpenContextTask: (task, anchor) => showContextCompressionMenu(
        context,
        chat: chat,
        task: task,
        anchor: anchor,
        onRetry: () => _retryCompressionTask(task),
        onAdjust: () => _showCompressContextOptions(
          targetConversationId: task.conversationId,
          initialOptions: task.options,
          initialError: task.error,
          reviewPending: false,
        ),
      ),
      contextOperations: contextOperations,
      onOpenContextOperation: (operation) => showContextOperationDetails(
        context,
        chat: chat,
        conversationId: conversationId!,
        operation: operation,
        onViewOriginal: _controller.scrollToMessageId,
        onRecompress: () =>
            _showCompressContextOptions(targetConversationId: conversationId),
        onOpenConversation: _controller.switchConversationAnimated,
      ),
      onUndoContextOperation: (operation) =>
          changeContextOperationWithConfirmation(
            context,
            chat: chat,
            conversationId: conversationId!,
            operation: operation,
          ),
      footer: footer,
      processingFilesMessageId: _controller.processingFilesMessageId,
      scrollController: _scrollController,
      listController: _controller.scrollCtrl.messageListController,
      messages: _controller.chatController.collapsedMessages,
      renderModels: _controller.chatController.messageRenderModels,
      byGroup: _controller.chatController.groupedMessages,
      versionSelections: _controller.versionSelections,
      reasoning: _controller.reasoning,
      reasoningSegments: _controller.reasoningSegments,
      contentSplits: _controller.contentSplits,
      toolParts: _controller.toolParts,
      translations: _buildTranslationUiStates(),
      selecting: _controller.selecting,
      selectedItems: _controller.selectedItems,
      suggestions: suggestions,
      fullWidth: fullWidth,
      rightOverlayWidth:
          fullWidth &&
              settings.desktopMessageNavButtonsMode !=
                  DesktopMessageNavButtonsMode.never
          ? ScrollNavButtonsPanel.defaultOverlayWidth
          : 0,
      topContentPadding: topContentPadding,
      bottomContentPadding: bottomContentPadding,
      dividerPadding: dividerPadding,
      streamingContentNotifier: _controller.streamingContentNotifier,
      conversationFind: _find,
      spotlightMessageId: _controller.spotlightMessageId,
      spotlightOpacity: _controller.spotlightOpacity,
      removingSlotIds: _controller.removingSlotIds,
      hasMoreBefore: _controller.chatController.hasMoreBefore,
      isLoadingWindow: _controller.isLoadingWindow,
      canPageOnScroll: _controller.canPageOnScroll,
      onLoadMoreBefore: _controller.loadMoreBefore,
      hasMoreAfter: _controller.chatController.hasMoreAfter,
      onLoadMoreAfter: _controller.loadMoreAfter,
      onUserScrollIntent: () {
        _controller.cancelFindJump();
        _controller.scrollCtrl.handleUserScrollIntent();
      },
      chatFontScale: settings.chatFontScale,
      codeFontSize: settings.codeFontSize,
      collapseThinking: settings.autoCollapseThinking,
      collapseThinkingSteps: settings.collapseThinkingSteps,
      showThinkingCards: settings.showThinkingCards,
      showToolCards: settings.showToolCards,
      inlineChatImages: settings.inlineChatImages,
      showProducedFiles: settings.showProducedFiles,
      showToolResultSummary: settings.showToolResultSummary,
      hideToolResultImages: settings.hideToolResultImages,
      showBrowserPageCards: settings.showBrowserPageCards,
      collapsedCodeLines: settings.autoCollapseCodeBlock
          ? settings.autoCollapseCodeBlockLines
          : null,
      // Mirrors the wrap decision in the code block renderer.
      wrapCodeBlocks:
          Platform.isMacOS ||
          Platform.isWindows ||
          Platform.isLinux ||
          settings.mobileCodeBlockWrap,
      showModelIcon: settings.showModelIcon,
      showUserAvatar: settings.showUserAvatar,
      showTokenStats: settings.showTokenStats,
      tokenFooterSettings: settings.showTokenStats
          ? (
              placement: settings.tokenFooterPlacement,
              items: settings.tokenFooterItems,
              wholeTurn: settings.showTotalTokens,
              useEnglish: settings.useEnglishTokenFooter,
            )
          : null,
      assistant: assistant,
      onVersionChange: (groupId, version) async {
        await _controller.setSelectedVersion(groupId, version);
      },
      onRegenerateMessage: (message) =>
          _controller.regenerateAtMessage(message),
      onSwitchModelAndRetry: (message) async {
        if (_controller.isCurrentConversationLoading ||
            _controller.currentConversation?.id != message.conversationId) {
          return;
        }
        await showModelSelectSheet(
          context,
          controller: _controller,
          onSelected: () async {
            if (!_controller.isCurrentConversationLoading &&
                _controller.messages.any((m) => m.id == message.id)) {
              await _controller.regenerateAtMessage(message);
            }
          },
        );
      },
      onRetryWithoutImages: (message) =>
          _controller.regenerateAtMessage(message, omitImages: true),
      onSetContextStart: (message) async {
        try {
          await chat.setConversationContextStart(
            message.conversationId,
            message.id,
          );
        } catch (error) {
          if (!context.mounted) return;
          showAppSnackBar(
            context,
            message: error.toString(),
            type: NotificationType.error,
          );
        }
      },
      onResendMessage: (message) => _controller.regenerateAtMessage(message),
      onTranslateMessage: (message) => _controller.translateMessage(message),
      onEditMessage: (message) => _controller.editMessage(message),
      onDeleteMessage: _controller.deleteMessageVersions,
      onForkConversation: _controller.isTemporaryConversation
          ? null
          : (message) => _controller.forkConversation(message),
      // A temporary conversation is never stored, so nothing in it can be
      // returned to.
      onToggleFavorite: _controller.isTemporaryConversation
          ? null
          : (message) => toggleMessageFavorite(context, message.id),
      onSelectMessages: (index, messages) => _controller.startMessageSelection(
        messageIndex: index,
        messageList: messages,
      ),
      onSpeakMessage: _controller.speakMessage,
      onSuggestionTap: (suggestion) => _controller.sendSuggestion(suggestion),
      onRecoveredAskUserAnswer: (message, part, result) =>
          _controller.submitRecoveredAskUserAnswer(message, part, result),
      onToggleSelection: (messageId, selected) {
        _controller.toggleSelection(messageId, selected);
      },
      onToggleReasoning: (messageId) {
        _controller.toggleReasoning(messageId);
      },
      onToggleTranslation: (messageId) {
        _controller.toggleTranslation(messageId);
      },
      onToggleReasoningSegment: (messageId, segmentIndex) {
        _controller.toggleReasoningSegment(messageId, segmentIndex);
      },
    );
  }

  Widget _buildChatInputBar(BuildContext context, {required bool isTablet}) {
    final conversation = watchComposerConversation(
      context,
      _controller.currentConversation,
    );
    final settings = context.watch<SettingsProvider>();
    final assistants = context.watch<AssistantProvider>();
    // The toolbar edits the selected assistant's capabilities. During a switch
    // its model can differ briefly from the conversation that owns this draft.
    final chatModel = resolveChatModel(
      settings,
      conversation: conversation,
      assistant: assistants.currentAssistant,
    );
    final owner = assistants.resolveConversationAssistant(
      conversation?.assistantId,
    );
    return ChatInputSection(
      documentRoute: resolveComposerDocumentRoute(
        context,
        conversation: conversation,
        settings: settings,
        assistant: owner,
        model: resolveChatModel(
          settings,
          conversation: conversation,
          assistant: owner,
        ),
        listen: true,
      ),
      inputBarKey: _inputBarKey,
      chatModelProviderKey: chatModel.providerKey,
      chatModelId: chatModel.modelId,
      chatModelIsConversationOverride:
          settings.perChatModelEnabled &&
          conversation?.chatModelProvider != null &&
          conversation?.chatModelId != null,
      inputFocus: _inputFocus,
      inputController: _inputController,
      mediaController: _mediaController,
      isTablet: isTablet,
      isLoading: _controller.isCurrentConversationLoading,
      isToolModel: _controller.isToolModel,
      isReasoningModel: _controller.isReasoningModel,
      isReasoningEnabled: _controller.isReasoningEnabled,
      conversationId: _controller.currentConversation?.id,
      sendButtonTooltip: _controller.isUserMessageEditActive
          ? AppLocalizations.of(context)!.messageEditPageSaveAndSend
          : null,
      onMore: _toggleTools,
      onSelectModel: () =>
          showModelSelectSheet(context, controller: _controller),
      onLongPressSelectModel: () {
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const ProvidersPage()));
      },
      onOpenWorkspace: () {
        final a = context.read<AssistantProvider>().currentAssistant;
        if (PlatformUtils.isDesktop) {
          showDesktopWorkspaceDialog(
            context,
            conversationListenable: _controller,
            conversationId: () => _controller.currentConversation?.id,
            assistantId: a?.id,
          );
        } else {
          _toggleTools();
        }
      },
      onOpenSkills: () async {
        final assistant = context.read<AssistantProvider>().currentAssistant;
        final id = await ensureConversationId(
          context,
          conversationId: _controller.currentConversation?.id,
          assistantId: assistant?.id,
        );
        if (id == null || !context.mounted) return;
        if (_controller.isDesktopPlatform) {
          await showDesktopSkillsPopover(
            context,
            anchorKey: _inputBarKey,
            conversationId: id,
            assistant: assistant,
          );
        } else {
          _controller.dismissKeyboard();
          await showConversationSkillsSheet(
            context,
            conversationId: id,
            assistant: assistant,
          );
        }
      },
      onOpenTools: () {
        final a = context.read<AssistantProvider>().currentAssistant;
        if (a == null) return;
        if (PlatformUtils.isDesktop) {
          showDesktopToolsPopover(
            context,
            anchorKey: _inputBarKey,
            assistantId: a.id,
            conversationId: _controller.currentConversation?.id,
            supportsModelTools:
                chatModel.providerKey != null &&
                chatModel.modelId != null &&
                _controller.isToolModel(
                  chatModel.providerKey!,
                  chatModel.modelId!,
                ),
          );
        } else {
          _controller.dismissKeyboard();
          showChatToolsSheet(
            context,
            assistantId: a.id,
            conversationId: _controller.currentConversation?.id,
          );
        }
      },
      onLongPressTools: () {
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const McpPage()));
      },
      onOpenSearch: _openSearchSettings,
      reasoningButtonKey: _reasoningButtonKey,
      onConfigureReasoning: () async {
        await _openReasoningSettings();
      },
      onOpenContextUsage: () async {
        await _openContextUsagePopover();
      },
      onSend: (text) async {
        final result = await _controller.sendMessage(text);
        if (!mounted) return result;
        if (PlatformUtils.isMobile &&
            result == ChatInputSubmissionResult.sent) {
          _controller.dismissKeyboard();
        }
        return result;
      },
      onStop: _controller.cancelStreaming,
      hasQueuedInput: _controller.currentQueuedInput != null,
      queuedPreviewText: _controller.currentQueuedInput?.input.text,
      queuedStatusLabel: _controller.currentQueuedInputPaused
          ? AppLocalizations.of(context)!.chatInputBarQueuedPaused
          : null,
      queuedPaused: _controller.currentQueuedInputPaused,
      queuedSubtitle: _controller.currentQueuedInputPaused
          ? _queuedPauseReason()
          : _controller.isCurrentConversationCompressing
          ? AppLocalizations.of(context)!.chatInputBarQueuedAfterCompress
          : null,
      onCancelQueuedInput: _controller.cancelQueuedMessage,
      onExpandedChanged: _controller.setInputBarExpanded,
      onQuickPhrase: _showQuickPhraseMenu,
      onLongPressQuickPhrase: () {
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const QuickPhrasesPage()));
      },
      onToggleOcr: () async {
        final sp = context.read<SettingsProvider>();
        await sp.setOcrEnabled(!sp.ocrEnabled);
      },
      onOpenMiniMap: _openMiniMap,
      onPickCamera: _controller.onPickCamera,
      onPickPhotos: _controller.onPickPhotos,
      onUploadFiles: _controller.onPickFiles,
      onOpenBrowser: () => openBrowserPage(
        context,
        conversationId: _controller.currentConversation?.id,
        assistantId: context.read<AssistantProvider>().currentAssistantId,
      ),
      onToggleLearningMode: _openInstructionInjectionPopover,
      onOpenWorldBook: _openWorldBookPopover,
      onLongPressLearning: _showLearningPromptSheet,
      onClearContext: _clearContextWithNotice,
      onCompressContext: conversation == null
          ? null
          : () => _quickCompress(conversation.id),
      onCustomCompress: conversation == null
          ? null
          : () {
              if (_controller.currentConversation?.id == conversation.id) {
                _showCompressContextOptions(
                  targetConversationId: conversation.id,
                  reviewPending: false,
                );
              }
            },
      onQuickCompression: (id, notice) => _quickCompress(id, notice: notice),
      onContextOperations: _showContextOperations,
      backgroundImageActive: _assistantBackgroundActive(context),
    );
  }

  Widget _buildScrollButtons() {
    return Builder(
      builder: (context) {
        final settings = context.watch<SettingsProvider>();
        if (_controller.selecting) return const SizedBox.shrink();
        if (_controller.messages.isEmpty) {
          return const SizedBox.shrink();
        }
        var visible = _controller.scrollCtrl.showNavButtons;
        var hoverEnabled = false;
        if (_controller.isDesktopPlatform) {
          switch (settings.desktopMessageNavButtonsMode) {
            case DesktopMessageNavButtonsMode.always:
              visible = true;
              break;
            case DesktopMessageNavButtonsMode.scroll:
              visible = _controller.scrollCtrl.showNavButtons;
              break;
            case DesktopMessageNavButtonsMode.hover:
              visible = _scrollNavHovering;
              hoverEnabled = true;
              break;
            case DesktopMessageNavButtonsMode.scrollAndHover:
              visible =
                  _controller.scrollCtrl.showNavButtons || _scrollNavHovering;
              hoverEnabled = true;
              break;
            case DesktopMessageNavButtonsMode.never:
              return const SizedBox.shrink();
          }
        } else {
          switch (settings.mobileMessageNavButtonsMode) {
            case MobileMessageNavButtonsMode.always:
              visible = true;
              break;
            case MobileMessageNavButtonsMode.scroll:
              visible = _controller.scrollCtrl.showNavButtons;
              break;
            case MobileMessageNavButtonsMode.never:
              return const SizedBox.shrink();
          }
        }
        return ScrollNavButtonsPanel(
          visible: visible,
          hoverEnabled: hoverEnabled,
          onHoverChanged: hoverEnabled
              ? (hovering) {
                  if (_scrollNavHovering == hovering) return;
                  setState(() => _scrollNavHovering = hovering);
                }
              : null,
          bottomOffset: _controller.inputBarHeight + 12,
          onScrollToTop: () => _controller.scrollToTop(animate: false),
          onPreviousMessage: _controller.jumpToPreviousQuestion,
          onNextMessage: _controller.jumpToNextQuestion,
          onScrollToBottom: _controller.forceScrollToBottom,
        );
      },
    );
  }

  Widget _buildForegroundOverlay(BuildContext context) {
    final editState = _controller.userMessageEditState;
    return Stack(
      fit: StackFit.expand,
      children: [
        _buildScrollButtons(),
        ListenableBuilder(
          listenable: _find,
          builder: (_, _) => UserMessageEditOverlay(
            visible:
                editState != null && !_controller.selecting && !_find.opened,
            previewText: editState?.previewText ?? '',
            topInset: _chatTopOverlayInset(context),
            bottomInset: _controller.inputBarHeight,
            onCancel: _controller.cancelUserMessageEdit,
            onSaveOnly: () {
              unawaited(_controller.saveUserMessageEditOnly());
            },
            onPreviewTap: _controller.focusUserMessageEditInput,
          ),
        ),
        if (PlatformUtils.isDesktop)
          Positioned(
            top: _chatTopOverlayInset(context) + 4,
            left: 8,
            right: 8,
            child: ListenableBuilder(
              listenable: _find,
              child: _conversationFindBar(desktop: true),
              builder: (_, bar) => _find.opened
                  ? Align(
                      alignment: AlignmentDirectional.topEnd,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: bar,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
      ],
    );
  }

  Future<void> _openMiniMap() async {
    final conversation = _controller.currentConversation?.id;
    if (conversation == null) return;
    bool inConversation() =>
        mounted && _controller.currentConversation?.id == conversation;
    final collapsed = await _controller
        .loadAllCollapsedMessagesForCurrentConversation();
    if (!mounted || _controller.currentConversation?.id != conversation) return;
    void openFind() {
      if (inConversation()) _openConversationFind();
    }

    Stream<List<ConversationFindPreview>> search(
      String query,
      ConversationFindWorker worker,
    ) {
      bool current() => worker.isCurrent && inConversation();
      if (!current()) return const Stream.empty();
      final finder = _findService();
      return finder.searchPreviews(
        context.read<ChatService>().conversationFindCandidates(
          conversation,
          isCurrent: current,
          prefilter: finder.previewPrefilter(query),
          worker: worker,
        ),
        query,
        worker: worker,
        cache: _findCache,
        isCurrent: current,
        liveCandidate: _findSnapshot,
      );
    }

    MiniMapSelection? selected;
    if (PlatformUtils.isDesktop) {
      selected = await showDesktopMiniMapPopover(
        context,
        anchorKey: _inputBarKey,
        messages: collapsed,
        onOpenConversationFind: openFind,
        onSearch: search,
      );
    } else {
      selected = await showMiniMapSheet(
        context,
        collapsed,
        onOpenConversationFind: openFind,
        onSearch: search,
      );
    }
    if (!inConversation() || selected == null) return;
    if (selected.match case final match?) {
      _find.revealPreview(match);
    } else {
      await _controller.scrollToMessageId(
        selected.messageId,
        useRikkaTransition: true,
      );
    }
  }

  Widget _wrapMessageJumpTransition(Widget child) {
    return FadeTransition(
      opacity: _controller.messageJumpOpacity,
      child: SnapshotWidget(
        controller: _controller.findViewportSnapshot,
        mode: SnapshotMode.permissive,
        child: child,
      ),
    );
  }

  Widget _wrapWithDropTarget(Widget child) {
    if (!_controller.isDesktopPlatform) return child;
    return DesktopFileDropTarget(
      onFiles: _controller.onFilesDroppedDesktop,
      overlay: Container(
        color: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.12),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.surface.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.4),
                width: 2,
              ),
            ),
            child: Text(
              AppLocalizations.of(context)!.homePageDropToUpload,
              style: TextStyle(
                fontSize: 16,
                fontWeight: AppFontWeights.semibold,
              ),
            ),
          ),
        ),
      ),
      child: child,
    );
  }

  // ============================================================================
  // Action Handlers (UI-specific, not in controller)
  // ============================================================================

  /// The model this chat sends with: the conversation's own override first,
  /// then the assistant's model, then the global default.
  ({String? providerKey, String? modelId}) _resolvedChatModel() =>
      resolveChatModel(
        context.read<SettingsProvider>(),
        conversation: _controller.currentConversation,
        assistant: context.read<AssistantProvider>().currentAssistant,
      );

  void _openSearchSettings() {
    final model = _resolvedChatModel();
    if (PlatformUtils.isDesktop) {
      showDesktopSearchProviderPopover(
        context,
        anchorKey: _inputBarKey,
        chatModelProviderKey: model.providerKey,
        chatModelId: model.modelId,
      );
    } else {
      showSearchSettingsSheet(
        context,
        chatModelProviderKey: model.providerKey,
        chatModelId: model.modelId,
      );
    }
  }

  Future<void> _openContextUsagePopover() async {
    final conversationId = _controller.currentConversation?.id;
    if (conversationId == null || conversationId.isEmpty) return;
    final imageTarget = _mediaController.capture();
    await showContextUsagePopover(
      context,
      onAttachImage: (path) {
        if (imageTarget.isValid) imageTarget.addImages([path]);
      },
      anchorKey: _inputBarKey,
      conversationId: conversationId,
      draftText: formatQuotedMessage(
        _inputController.text,
        _inputController.quotes,
        quoteMarker: AppLocalizations.of(context)!.selectionQuoteMarker,
      ),
      onCompress: () async {
        await _quickCompress(conversationId);
      },
      onCustomize: () async {
        if (_controller.currentConversation?.id == conversationId) {
          await _showCompressContextOptions(
            targetConversationId: conversationId,
            reviewPending: false,
          );
        }
      },
      onOperations: () =>
          _showContextOperations(targetConversationId: conversationId),
    );
  }

  Future<void> _openReasoningSettings() async {
    final model = _resolvedChatModel();
    final providerKey = model.providerKey;
    final modelId = model.modelId;
    if (providerKey == null || modelId == null) return;
    final settings = context.read<SettingsProvider>();
    final config = settings.getProviderConfig(providerKey);
    if (!ModelSpecResolver.instance.spec(config, modelId).supportsReasoning &&
        ResponseSpeedCapabilities.resolve(config, modelId).tiers.isEmpty) {
      return;
    }
    final assistant = context.read<AssistantProvider>().currentAssistant;
    final conversationId = await ensureConversationId(
      context,
      conversationId: _controller.currentConversation?.id,
      assistantId: assistant?.id,
    );
    if (!mounted) return;
    if (PlatformUtils.isDesktop) {
      await showDesktopReasoningLevelPopover(
        context,
        anchorKey: _reasoningButtonKey,
        config: config,
        modelId: modelId,
        assistant: assistant,
        conversationId: conversationId,
      );
    } else {
      await showReasoningLevelSheet(
        context,
        config: config,
        modelId: modelId,
        assistant: assistant,
        conversationId: conversationId,
      );
    }
  }

  Future<void> _openInstructionInjectionPopover() async {
    final isDesktop = PlatformUtils.isDesktop;
    final assistantId = context.read<AssistantProvider>().currentAssistantId;
    final provider = context.read<InstructionInjectionProvider>();
    await provider.initialize();
    if (!mounted) return;
    final items = provider.items;
    if (items.isEmpty) return;

    final scoped =
        context
            .read<AssistantProvider>()
            .currentAssistant
            ?.allowConversationPromptInjection ??
        false;
    final scopeId = scoped
        ? await ensureConversationId(
            context,
            conversationId: _controller.currentConversation?.id,
            assistantId: assistantId,
          )
        : null;
    if (!mounted || (scoped && scopeId == null)) return;
    if (isDesktop) {
      await showDesktopInstructionInjectionPopover(
        context,
        anchorKey: _inputBarKey,
        items: items,
        assistantId: assistantId,
        conversationId: scopeId,
      );
    } else {
      await showInstructionInjectionSheet(
        context,
        assistantId: assistantId,
        conversationId: scopeId,
      );
    }
  }

  Future<void> _openWorldBookPopover() async {
    final isDesktop = PlatformUtils.isDesktop;
    final assistantId = context.read<AssistantProvider>().currentAssistantId;
    final provider = context.read<WorldBookProvider>();
    await provider.initialize();
    if (!mounted) return;
    final books = provider.books;
    if (books.isEmpty) return;

    final scoped =
        context
            .read<AssistantProvider>()
            .currentAssistant
            ?.allowConversationPromptInjection ??
        false;
    final scopeId = scoped
        ? await ensureConversationId(
            context,
            conversationId: _controller.currentConversation?.id,
            assistantId: assistantId,
          )
        : null;
    if (!mounted || (scoped && scopeId == null)) return;
    if (isDesktop) {
      await showDesktopWorldBookPopover(
        context,
        anchorKey: _inputBarKey,
        books: books,
        assistantId: assistantId,
        conversationId: scopeId,
      );
    } else {
      await showWorldBookSheet(
        context,
        assistantId: assistantId,
        conversationId: scopeId,
      );
    }
  }

  Future<void> _showLearningPromptSheet() async {
    await showLearningPromptSheet(context);
  }

  void _toggleTools() async {
    _controller.dismissKeyboard();
    final assistantId = context.read<AssistantProvider>().currentAssistantId;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.overlaySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            return SafeArea(
              top: false,
              child: BottomToolsSheet(
                onPhotos: () {
                  Navigator.of(ctx).maybePop();
                  _controller.onPickPhotos();
                },
                onCamera: () {
                  Navigator.of(ctx).maybePop();
                  _controller.onPickCamera();
                },
                onUpload: () {
                  Navigator.of(ctx).maybePop();
                  _controller.onPickFiles();
                },
                onClear: () async {
                  await Navigator.of(ctx).maybePop();
                  _showContextManagementSheet();
                },
                assistantId: assistantId,
                conversationId: _controller.currentConversation?.id,
                onClose: () => Navigator.of(ctx).maybePop(),
              ),
            );
          },
        );
      },
    );
  }

  void _showContextManagementSheet() async {
    final imageTarget = _mediaController.capture();
    final imageConversationId = _controller.currentConversation?.id;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.overlaySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: ContextManagementSheet(
            onOperations: imageConversationId == null
                ? null
                : () async {
                    await Navigator.of(ctx).maybePop();
                    if (mounted) {
                      await _showContextOperations(
                        targetConversationId: imageConversationId,
                      );
                    }
                  },
            onImages: imageConversationId == null
                ? null
                : () async {
                    await Navigator.of(ctx).maybePop();
                    if (!mounted) return;
                    await showImageContextPanel(
                      context,
                      imageConversationId,
                      onAttach: (path) {
                        if (imageTarget.isValid) imageTarget.addImages([path]);
                      },
                    );
                  },
            conversationId: imageConversationId,
            draftText: formatQuotedMessage(
              _inputController.text,
              _inputController.quotes,
              quoteMarker: AppLocalizations.of(context)!.selectionQuoteMarker,
            ),
            onCompress: imageConversationId == null
                ? null
                : () async {
                    await Navigator.of(ctx).maybePop();
                    if (mounted) await _quickCompress(imageConversationId);
                  },
            onCustomCompress: imageConversationId == null
                ? null
                : () async {
                    await Navigator.of(ctx).maybePop();
                    if (!mounted) return;
                    if (_controller.currentConversation?.id ==
                        imageConversationId) {
                      await _showCompressContextOptions(
                        targetConversationId: imageConversationId,
                        reviewPending: false,
                      );
                    }
                  },
            onClear: () async {
              Navigator.of(ctx).maybePop();
              await _clearContextWithNotice();
            },
          ),
        );
      },
    );
  }

  Future<void> _retryCompressionTask(ContextCompressionTask task) async {
    final notice = context.read<ChatService>().contextCompression.noticeFor(
      task.conversationId,
    );
    if (notice?.failedMessage case final failed?) {
      await _controller.retryCompressionOverflow(failed, notice!.originalParts);
      return;
    }
    await _controller.compressContext(
      options: task.options,
      targetConversationId: task.conversationId,
      beforeMessageId: task.protectedMessageId,
      effectiveMessageIds: task.effectiveMessageIds,
    );
  }

  Future<bool> _quickCompress(String? id, {CompressionNotice? notice}) async {
    if (id == null || _controller.currentConversation?.id != id) return false;
    final chat = context.read<ChatService>();
    if (notice?.failedMessage case final failed?) {
      return _controller.retryCompressionOverflow(
        failed,
        notice!.originalParts,
      );
    }
    final settings = context.read<SettingsProvider>();
    final model = _resolvedChatModel();
    final provider = model.providerKey == null || model.modelId == null
        ? null
        : settings
              .getProviderConfig(model.providerKey!)
              .forModelProtocol(model.modelId!);
    final config = await chat.compressionConfig(
      id,
      settings.compressionDefaults,
      allowInheritedNative:
          provider != null && inheritsNativeCompression(provider),
    );
    final history = await chat.loadCompressionHistory(id);
    if (!mounted || _controller.currentConversation?.id != id) return false;
    final metadata = ContextHistory.project(
      history.messages,
      history.operations,
    );
    final usage = context.read<ContextUsageService?>()?.snapshot(id);
    final assistant = context
        .read<AssistantProvider>()
        .resolveConversationAssistant(
          _controller.currentConversation?.assistantId,
        );
    final spec = provider == null
        ? null
        : ModelSpecResolver.instance.spec(provider, model.modelId!);
    final budget = CompressionInputBudget(
      window:
          spec?.contextWindow ??
          CompressContextOptions.defaultContextWindowTokens,
      output:
          assistant?.maxTokens ??
          normalizedRequestOutputReserve(const {}, spec?.maxOutput),
    );
    final totalChars = metadata.fold<int>(0, (sum, m) => sum + m.contentLength);
    final used = usage?.usedTokens ?? 0;
    final historyTokens = usage?.buckets.history ?? 0;
    final target = budget.target(config);
    final chars = historyTokens > 0 && used > target
        ? (totalChars * (target - (used - historyTokens)) / historyTokens)
              .floor()
              .clamp(0, totalChars)
        : target * 4;
    final keep = quickCompressionKeep(
      metadata,
      config.keepRecentUserTurns,
      characterBudget: chars,
    );
    final error = await _controller.compressContext(
      targetConversationId: id,
      options: CompressContextOptions(
        mode: CompressContextLimitMode.keepRecent,
        keepUserMessages: keep,
        native: config.nativeEnabled,
      ),
    );
    if (error == null &&
        identical(chat.contextCompression.noticeFor(id), notice)) {
      chat.contextCompression.clearNotice(id);
    }
    if (error != null && mounted) {
      showAppSnackBar(
        context,
        message: compressionErrorLabel(AppLocalizations.of(context)!, error),
        type: NotificationType.warning,
      );
    }
    return error == null;
  }

  Future<void> _showContextOperations({String? targetConversationId}) async {
    final id = targetConversationId ?? _controller.currentConversation?.id;
    if (id == null) return;
    final chat = context.read<ChatService>();
    final conversation = chat.getConversation(id);
    if (conversation == null) return;
    final assistant = context
        .read<AssistantProvider>()
        .resolveConversationAssistant(conversation.assistantId);
    await showContextOperations(
      context,
      chat: chat,
      conversationId: id,
      messageLimit: assistant?.limitContextMessages == true
          ? assistant!.contextMessageSize
          : 0x7fffffff,
      onOpenOperation: (operation) => showContextOperationDetails(
        context,
        chat: chat,
        conversationId: id,
        operation: operation,
        onViewOriginal: (messageId) async {
          if (_controller.currentConversation?.id == id) {
            await _controller.scrollToMessageId(messageId);
          }
        },
        onRecompress: () =>
            _showCompressContextOptions(targetConversationId: id),
        onOpenConversation: _controller.switchConversationAnimated,
      ),
      onRetry: _retryCompressionTask,
      onAdjust: (task) => _showCompressContextOptions(
        targetConversationId: id,
        initialOptions: task.options,
        initialError: task.error,
        reviewPending: false,
      ),
      onOpenConversation: _controller.switchConversationAnimated,
    );
  }

  Future<void> _showCompressContextOptions({
    String? targetConversationId,
    CompressContextOptions? initialOptions,
    String? initialError,
    bool reviewPending = true,
  }) async {
    final chat = context.read<ChatService>();
    final conversation = targetConversationId == null
        ? _controller.currentConversation
        : chat.getConversation(targetConversationId);
    if (conversation == null) return;
    final pending = chat.contextCompression.taskFor(conversation.id);
    if (reviewPending && pending?.phase == CompressionPhase.review) {
      await showCompressionReview(
        context,
        chat: chat,
        task: pending!,
        onRecompress: () => _showCompressContextOptions(
          targetConversationId: conversation.id,
          initialOptions: pending.options,
          initialError: pending.error,
          reviewPending: false,
        ),
      );
      return;
    }
    final assistant = context
        .read<AssistantProvider>()
        .resolveConversationAssistant(conversation.assistantId);
    final messageWindow = assistant?.limitContextMessages == true
        ? assistant!.contextMessageSize
        : null;
    Future<ConversationContextHistory>? previewHistory;
    var previewRevision = -1;
    final options = await showCompressContextOptions(
      context: context,
      builder: (sheet) => CompressContextOptionsDialog(
        sheet: sheet,
        conversationId: conversation.id,
        loadHistory: () => chat.loadCompressionHistory(conversation.id),
        historyRevision: chat.compressionHistoryRevisionListenable(
          conversation.id,
        ),
        previewCarried: (options, config) async {
          return _controller.previewCarriedMessages(
            conversation.id,
            options,
            config,
          );
        },
        previewRequest: (options, config) {
          final revision = chat.compressionHistoryRevision(conversation.id);
          if (previewHistory == null || previewRevision != revision) {
            previewRevision = revision;
            previewHistory = chat.loadContextHistory(conversation.id);
          }
          final history = previewHistory!;
          return _controller
              .previewCompressionRequest(
                conversation.id,
                options,
                config,
                history: history,
              )
              .catchError((Object error, StackTrace stack) {
                if (identical(previewHistory, history)) previewHistory = null;
                Error.throwWithStackTrace(error, stack);
              });
        },
        messageWindow: messageWindow,
        initialOptions: initialOptions,
        initialError: initialError,
      ),
    );
    if (options == null || !mounted) return;
    final error = await _controller.compressContext(
      options: options,
      targetConversationId: conversation.id,
    );
    if (error != null && mounted) {
      final l10n = AppLocalizations.of(context)!;
      final target = compressionRecoveryTarget(error, native: options.native);
      showAppSnackBar(
        context,
        message: compressionErrorLabel(l10n, error),
        type: NotificationType.warning,
        actionLabel: target?.label(l10n) ?? l10n.ttsServicesDialogErrorTitle,
        onAction: () => target == null
            ? showCompressionErrorDetails(context, error)
            : _showCompressContextOptions(
                targetConversationId: conversation.id,
                initialOptions: options,
                initialError: error,
                reviewPending: false,
              ),
      );
    }
  }

  Future<void> _showQuickPhraseMenu() async {
    final assistant = context.read<AssistantProvider>().currentAssistant;
    final quickPhraseProvider = context.read<QuickPhraseProvider>();
    final globalPhrases = quickPhraseProvider.globalPhrases;
    final assistantPhrases = assistant != null
        ? quickPhraseProvider.getForAssistant(assistant.id)
        : <QuickPhrase>[];

    final allAvailable = [...globalPhrases, ...assistantPhrases];
    if (allAvailable.isEmpty) return;

    final RenderBox? inputBox =
        _inputBarKey.currentContext?.findRenderObject() as RenderBox?;
    if (inputBox == null) return;

    final inputBarHeight = inputBox.size.height;
    final topLeft = inputBox.localToGlobal(Offset.zero);
    final position = Offset(topLeft.dx, inputBarHeight);

    _controller.dismissKeyboard();

    QuickPhrase? selected;
    if (PlatformUtils.isDesktop) {
      selected = await showDesktopQuickPhrasePopover(
        context,
        anchorKey: _inputBarKey,
        phrases: allAvailable,
      );
    } else {
      selected = await showQuickPhraseMenu(
        context: context,
        phrases: allAvailable,
        position: position,
      );
    }

    if (selected != null && mounted) {
      await _controller.handleQuickPhraseSelection(selected);
    }
  }

  Future<void> _handleDeleteSelectedMessages(
    BuildContext context, {
    required bool deleteAllVersions,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    if (_controller.selectedItems.isEmpty) {
      showAppSnackBar(
        context,
        message: l10n.chatSelectionSelectMessagesToDelete,
        type: NotificationType.info,
      );
      return;
    }

    final selection = Set.of(_controller.selectedItems);
    final favorites = await context
        .read<MessageFavoritesProvider?>()
        ?.countAmong(selection, allVersions: deleteAllVersions);
    if (!context.mounted || !setEquals(selection, _controller.selectedItems)) {
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          deleteAllVersions
              ? l10n.homePageDeleteAllVersions
              : l10n.chatSelectionDeleteSelected,
        ),
        content: Text(
          withFavoritesDeleteNotice(
            l10n,
            deleteAllVersions
                ? l10n.chatSelectionDeleteSelectedAllVersionsConfirm(
                    selection.length,
                  )
                : l10n.chatSelectionDeleteSelectedConfirm(selection.length),
            favorites ?? 0,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.homePageCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              l10n.homePageDelete,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (confirm != true ||
        !context.mounted ||
        !setEquals(selection, _controller.selectedItems)) {
      return;
    }

    await _controller.deleteSelectedMessages(
      deleteAllVersions: deleteAllVersions,
    );
  }

  Map<String, TranslationUiState> _buildTranslationUiStates() {
    final result = <String, TranslationUiState>{};
    for (final entry in _controller.translations.entries) {
      result[entry.key] = TranslationUiState(
        expanded: entry.value.expanded,
        onToggle: () {
          _controller.toggleTranslation(entry.key);
        },
      );
    }
    return result;
  }
}
