import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../core/models/chat_message.dart';
import '../../core/models/message_part.dart';
import '../../core/models/conversation.dart';
import '../../core/services/chat/chat_service.dart';
import '../../core/services/subagent/delegation.dart';
import '../../core/services/subagent/subagent_runtime.dart';
import '../../l10n/app_localizations.dart';
import '../../core/models/chat_input_data.dart';
import '../../core/providers/asr_provider.dart';
import '../../desktop/desktop_settings_navigation_bus.dart';
import '../settings/pages/tts_services_page.dart';
import '../../utils/platform_utils.dart';
import '../home/widgets/chat_input_bar.dart';
import '../chat/widgets/frosted/chat_frosted_backdrop.dart';
import '../chat/widgets/chat_assistant_background.dart';
import '../home/widgets/chat_input_overlay_layout.dart';
import '../../core/providers/assistant_provider.dart';
import '../../desktop/widgets/desktop_pane_surface.dart';
import '../../shared/widgets/scroll_layout_anchor.dart';
import '../../shared/widgets/app_selection_area.dart';
import '../../core/providers/settings_provider.dart';
import '../../utils/utf16_safe_cut.dart';
import '../../theme/app_font_weights.dart';
import '../../theme/app_semantic_colors.dart';
import '../../shared/widgets/snackbar.dart';
import '../../shared/widgets/ios_tactile.dart';
import '../chat/models/message_token_usage.dart';
import '../chat/widgets/chat_message_widget.dart';
import '../chat/widgets/chat_surface.dart';
import '../chat/widgets/message_token_footer.dart';
import '../chat/widgets/token_display_widget.dart';
import '../intelligent_ui/host/ui_copy_actions.dart';
import '../home/controllers/chat_actions.dart';
import '../home/controllers/scroll_controller.dart';
import '../home/controllers/streaming_content_notifier.dart';
import '../home/services/tool_approval_service.dart';
import 'subagent_avatar.dart';
import '../side_panel/desktop_side_panel_controller.dart';

part 'subagent_detail_controls.dart';
part 'subagent_transcript.dart';

SubagentStatus subagentStatus(Conversation c, SubagentRuntime? runtime) {
  if (runtime != null) return runtime.status(c);
  final status = SubagentStatus.values.asNameMap()[c.subagent?['status']];
  return status == null || status.active ? SubagentStatus.interrupted : status;
}

String subagentStatusText(AppLocalizations l, SubagentStatus status) =>
    switch (status) {
      SubagentStatus.queued => l.subagentQueued,
      SubagentStatus.running => l.subagentRunning,
      SubagentStatus.completed => l.subagentCompleted,
      SubagentStatus.failed => l.subagentFailed,
      SubagentStatus.stopped => l.subagentStopped,
      SubagentStatus.interrupted => l.subagentInterrupted,
      SubagentStatus.limited => l.subagentLimit,
    };
String subagentElapsed(int ms) =>
    '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}';
String subagentApprovalText(ToolApprovalRequest request) =>
    '${request.toolName}\n${request.arguments['command'] ?? const JsonEncoder.withIndent('  ').convert(request.arguments)}';
void openSubagent(BuildContext context, Conversation child) {
  final panel = DesktopSidePanelController.instance;
  if (panel.isAvailable && panel.conversationId == child.subagent?['parent']) {
    panel.openSubagent(
      child.id,
      child.title,
      temporary: context.read<ChatService>().isTemporaryConversation(child.id),
    );
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => SubagentDetail(childId: child.id)),
  );
}

class SubagentDetail extends StatefulWidget {
  const SubagentDetail({super.key, required this.childId, this.panel = false});
  final String childId;
  final bool panel;
  @override
  State<SubagentDetail> createState() => _SubagentDetailState();
}

class _SubagentDetailState extends State<SubagentDetail>
    with WidgetsBindingObserver {
  final _scroll = ChatAutoFollowScrollController();
  final _composerFocus = FocusNode();
  final _composerKey = GlobalKey();
  double? _composerHeight;
  bool _measureScheduled = false;
  void _measureComposer() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final box = _composerKey.currentContext?.findRenderObject();
      if (box is RenderBox &&
          box.hasSize &&
          _composerHeight != box.size.height) {
        setState(() => _composerHeight = box.size.height);
      }
    });
  }

  bool _followTail = false;
  bool _userScrolling = false;

  bool _trackScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if ((n is ScrollStartNotification && n.dragDetails != null) ||
        (n is UserScrollNotification && n.direction != ScrollDirection.idle)) {
      _userScrolling = true;
      _followTail = false;
    } else if (n is ScrollEndNotification && _userScrolling) {
      _userScrolling = false;
      _followTail = n.metrics.extentAfter <= 1;
    }
    return false;
  }

  ChatActions? _actions;
  bool _viewVisible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.shouldAutoFollow = () => _followTail && !_userScrolling;
    _followTail = ChatActions.current?.subagents.job(widget.childId) != null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _viewVisible =
        TickerMode.valuesOf(context).enabled && Visibility.of(context);
    final actions = ChatActions.current;
    if (!identical(actions, _actions)) {
      _actions?.streamController.setSubtaskView(this, null);
      _actions = actions;
    }
    _updatePresentation(WidgetsBinding.instance.lifecycleState);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _updatePresentation(state);

  void _updatePresentation(AppLifecycleState? state) {
    final visible =
        _viewVisible &&
        state != AppLifecycleState.hidden &&
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.detached;
    _actions?.streamController.setSubtaskView(
      this,
      visible ? widget.childId : null,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _actions?.streamController.setSubtaskView(this, null);
    _composerFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool _copying = false;
  Future<void> _promote(Conversation child) async {
    if (_copying) return;
    _copying = true;
    final chat = context.read<ChatService>();
    final l = AppLocalizations.of(context)!;
    final actions = ChatActions.current;
    void open(String id) {
      if (!mounted) return;
      if (!widget.panel) Navigator.of(context).pop();
      actions?.viewModel.switchConversation(id);
    }

    try {
      if (chat.isTemporaryConversation(child.id)) {
        final copy = await chat.forkConversationFromMessages(
          title: child.title,
          assistantId: child.assistantId,
          sourceMessages: await chat.loadMessages(child.id),
          activate: false,
        );
        if (child.chatModelProvider != null && child.chatModelId != null) {
          await chat.setConversationModel(
            copy.id,
            providerKey: child.chatModelProvider,
            modelId: child.chatModelId,
          );
        }
        if (mounted) {
          showAppSnackBar(
            context,
            message: l.creationOptionSaved,
            actionLabel: l.workspacePreviewOpen,
            onAction: () => open(copy.id),
          );
        }
      } else {
        final copy = await chat.duplicateConversation(child.id);
        if (copy != null) open(copy.id);
      }
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          message: error.toString(),
          type: NotificationType.error,
        );
      }
    } finally {
      _copying = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.childId;
    final child = context.select<ChatService, Conversation?>(
      (s) => s.getConversation(id),
    );
    final l = AppLocalizations.of(context)!;
    if (child?.subagent == null) {
      return Material(child: Center(child: Text(l.subagentGone)));
    }
    final c = child!;
    final actions = ChatActions.current;
    final runtime = actions?.subagents;
    final cs = Theme.of(context).colorScheme;
    final pendingApproval = context.select<ToolApprovalService?, bool>(
      (a) =>
          a?.hasPending == true &&
          a!.pendingRequests.any((r) => r.conversationId == id),
    );
    final safeTop = widget.panel ? 0.0 : MediaQuery.paddingOf(context).top;
    final safeBottom = widget.panel
        ? 0.0
        : MediaQuery.paddingOf(context).bottom;
    final scaler = MediaQuery.textScalerOf(context);
    final model = c.subagent?['selectedModel'] ?? c.chatModelId;
    final identityLines = model is String && model.isNotEmpty ? 2 : 1;
    final headerHeight =
        math.max(
          40.0,
          scaler.scale(15) * 1.35 + scaler.scale(12) * 1.35 * identityLines + 2,
        ) +
        12;
    final topInset = safeTop + headerHeight;
    final bottomInset = runtime == null
        ? safeBottom
        : _composerHeight ?? (safeBottom + 54);
    final transcript = _SubagentTranscript(
      key: ValueKey(id),
      child: c,
      scroll: _scroll,
      padding: EdgeInsets.only(top: topInset + 8, bottom: bottomInset + 14),
      onScroll: _trackScroll,
      onReadBrief: () => _followTail = false,
    );
    Widget body(BuildContext context, Widget? history) {
      final status = subagentStatus(c, runtime);
      final statusText = pendingApproval
          ? l.subagentApproval
          : subagentStatusText(l, status);
      final statusColor = pendingApproval
          ? cs.primary
          : switch (status) {
              SubagentStatus.failed => cs.error,
              SubagentStatus.interrupted ||
              SubagentStatus.limited => context.appColors.warning,
              _ => cs.onSurfaceVariant,
            };
      final identity = [
        subagentName(context, c),
        if (model is String && model.isNotEmpty) model,
      ].join(' · ');
      final header = Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.only(top: safeTop),
          child: SizedBox(
            height: headerHeight,
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: widget.panel ? 16 : 6,
                end: 12,
              ),
              child: Row(
                children: [
                  if (!widget.panel)
                    IosIconButton(
                      icon: LucideIcons.chevronLeft,
                      size: 21,
                      minSize: 40,
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).backButtonTooltip,
                      onTap: () => Navigator.pop(context),
                    ),
                  subagentAvatar(context, c, 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 15,
                            height: 1.35,
                            fontWeight: AppFontWeights.semibold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Tooltip(
                          message: '$identity · $statusText',
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: statusText,
                                  style: TextStyle(
                                    color: statusColor,
                                    fontWeight: AppFontWeights.medium,
                                  ),
                                ),
                                TextSpan(text: ' · $identity'),
                              ],
                            ),
                            maxLines: identityLines,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (runtime != null && status.canContinue)
                    IosIconButton(
                      icon: LucideIcons.play,
                      minSize: 36,
                      size: 16,
                      tooltip: l.subagentContinue,
                      onTap: () => runtime.followUp(
                        c,
                        ChatInputData(text: l.subagentContinuePrompt),
                        reportBack: true,
                      ),
                    ),
                  if (status.active && runtime != null)
                    IosIconButton(
                      icon: LucideIcons.square,
                      size: 15,
                      minSize: 36,
                      visualSize: 28,
                      color: cs.onSurfaceVariant,
                      tooltip: l.subagentStop,
                      onTap: () => runtime.stop(id),
                    )
                  else if (!status.active)
                    IosIconButton(
                      icon: LucideIcons.messagesSquare,
                      minSize: 36,
                      size: 17,
                      color: cs.onSurfaceVariant,
                      tooltip: l.subagentPromote,
                      onTap: () => _promote(c),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      final wallpaper =
          ChatFrostedBackdropScope.maybeOf(context)?.backgroundActive ?? false;
      if (runtime != null && _composerHeight == null) _measureComposer();
      return ChatInputOverlayLayout(
        topInset: topInset,
        bottomFadeHeight: bottomInset + 28,
        content: history!,
        foreground: header,
        backgroundImageActive: wallpaper,
        topBackground: !wallpaper
            ? null
            : widget.panel
            ? const DesktopPaneSurface(child: SizedBox.expand())
            : const ChatAssistantBackground(
                expand: false,
                pinnedToBackdrop: true,
              ),
        bottomOverlay: runtime == null
            ? const SizedBox.shrink()
            : NotificationListener<SizeChangedLayoutNotification>(
                onNotification: (_) {
                  _measureComposer();
                  return false;
                },
                child: SizeChangedLayoutNotifier(
                  key: _composerKey,
                  child: SubagentReplyComposer(
                    child: c,
                    focusNode: _composerFocus,
                    withBackdrop: wallpaper,
                    hint: status.active ? l.subagentSteer : l.subagentFollowUp,
                    onSend: (input) async {
                      if (!runtime.followUp(c, input)) {
                        return ChatInputSubmissionResult.rejected;
                      }
                      _followTail = true;
                      return ChatInputSubmissionResult.sent;
                    },
                  ),
                ),
              ),
      );
    }

    final content = runtime == null
        ? Builder(builder: (context) => body(context, transcript))
        : ListenableBuilder(
            listenable: runtime,
            builder: body,
            child: transcript,
          );
    if (widget.panel) {
      return Material(type: MaterialType.transparency, child: content);
    }
    final wallpaper = context.select<AssistantProvider?, bool>((p) {
      final a = p?.currentAssistant;
      return a?.useGradientBackground == true ||
          (a?.background?.trim().isNotEmpty ?? false);
    });
    return wallpaper
        ? ChatFrostedBackdrop(
            backdrop: const ChatAssistantBackground(),
            child: Scaffold(backgroundColor: Colors.transparent, body: content),
          )
        : Scaffold(body: content);
  }
}
