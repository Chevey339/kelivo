import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:re_editor/re_editor.dart' show CodeEditorTapRegion;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import '../../theme/app_font_weights.dart';
import '../../theme/app_semantic_colors.dart';
import '../../utils/platform_utils.dart';

import '../../core/models/assistant.dart';
import '../../core/providers/assistant_provider.dart';
import '../../core/services/chat/chat_service.dart';
import '../../core/services/subagent/delegation.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/ios_tactile.dart';
import '../../shared/widgets/section_card.dart';
import '../chat/widgets/chat_surface.dart';
import '../home/controllers/chat_actions.dart';
import '../home/widgets/assistant_avatar.dart';
import 'subagent_avatar.dart';
import 'subagent_detail.dart';

typedef SubagentMention = ({
  String key,
  String name,
  String detail,
  Assistant? assistant,
});
final _mentionPattern = RegExp(r'(?:^|[\s，。！？：、\u3400-\u9fff])@([^\s@]*)$');

({int start, int end, String query})? subagentMentionQuery(
  TextEditingValue value,
) {
  final end = value.selection.extentOffset;
  if (!value.selection.isCollapsed || end < 1 || end > value.text.length) {
    return null;
  }
  // Only the token under the caret can be a mention. Keep typing in pasted
  // documents independent of the size of the text before it.
  final from = end > 320 ? end - 320 : 0;
  final match = _mentionPattern.firstMatch(value.text.substring(from, end));
  if (from > 0 && match?.start == 0 && value.text.codeUnitAt(from) == 64) {
    return null;
  }
  if (match == null) return null;
  final q = match[1]!;
  return (start: end - q.length - 1, end: end, query: q.toLowerCase());
}

List<SubagentMention> subagentMentions(
  BuildContext context,
  String? parentId,
  String query,
) {
  final provider = context.read<AssistantProvider?>();
  final chat = context.read<ChatService?>();
  final owner = parentId == null ? null : chat?.getConversation(parentId);
  final parent = provider?.resolveConversationAssistant(owner?.assistantId);
  if (provider == null ||
      parent == null ||
      !parent.delegationEnabled ||
      owner?.subagent != null) {
    return [];
  }
  final l = AppLocalizations.of(context)!;
  final roster = Delegation.roster(parent, provider.assistants);
  return [
        for (final e in roster.entries)
          if (e.key != Delegation.general)
            (
              key: e.key,
              name: e.value.name,
              detail: e.value.subagentDescription,
              assistant: e.value,
            ),
        if (roster.containsKey(Delegation.general))
          (
            key: Delegation.general,
            name: l.subagentGeneral,
            detail: l.subagentGeneralHelp,
            assistant: null,
          ),
      ]
      .where(
        (e) =>
            e.key.toLowerCase().contains(query) ||
            e.name.toLowerCase().contains(query),
      )
      .toList();
}

class SubagentMentionPicker extends StatefulWidget {
  const SubagentMentionPicker({
    super.key,
    required this.choices,
    required this.selected,
    required this.onPick,
    required this.onHighlight,
    required this.onDismiss,
  });
  final List<SubagentMention> choices;
  final int selected;
  final ValueChanged<SubagentMention> onPick;
  final ValueChanged<int> onHighlight;
  final VoidCallback onDismiss;
  @override
  State<SubagentMentionPicker> createState() => _SubagentMentionPickerState();
}

class _SubagentMentionPickerState extends State<SubagentMentionPicker> {
  final _scroll = ScrollController();
  final _overlay = OverlayPortalController()..show();
  double _rowHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return (scaler.scale(14) * 1.35 + scaler.scale(12) * 1.35 + 12).clamp(
      48.0,
      double.infinity,
    );
  }

  @override
  void didUpdateWidget(covariant SubagentMentionPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected == widget.selected &&
        oldWidget.choices.length == widget.choices.length) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final height = _rowHeight(context);
      final top = widget.selected * height;
      final position = _scroll.position;
      if (!position.hasContentDimensions ||
          position.isScrollingNotifier.value) {
        return;
      }
      final next = top < position.pixels
          ? top
          : top + height > position.pixels + position.viewportDimension
          ? top + height - position.viewportDimension
          : position.pixels;
      if (next != position.pixels) {
        _scroll.jumpTo(next.clamp(0.0, position.maxScrollExtent));
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _overlay,
      overlayChildBuilder: _menu,
      child: const SizedBox(width: double.infinity, height: 0),
    );
  }

  Widget _menu(BuildContext context, OverlayChildLayoutInfo layout) {
    final cs = Theme.of(context).colorScheme;
    final media = MediaQuery.of(Overlay.of(context).context);
    final anchor = MatrixUtils.transformRect(
      layout.childPaintTransform,
      Offset.zero & layout.childSize,
    );
    final above = anchor.top - media.padding.top - 6;
    final below =
        layout.overlaySize.height - media.viewInsets.bottom - anchor.bottom - 6;
    final openAbove = above >= _rowHeight(context) + 40 || above >= below;
    final height = math.min(240.0, openAbove ? above : below);
    if (height < _rowHeight(context)) return const SizedBox.shrink();
    final width = math.min(
      anchor.width,
      PlatformUtils.isDesktopTarget ? 360.0 : layout.overlaySize.width,
    );
    final left = Directionality.of(context) == TextDirection.ltr
        ? anchor.left
        : anchor.right - width;
    final wallpaper = chatWallpaperCardColors(context, floating: true);
    final secondary = wallpaper?.foreground ?? cs.onSurfaceVariant;
    return Positioned(
      left: left,
      width: width,
      bottom: openAbove ? layout.overlaySize.height - anchor.top + 5 : null,
      top: openAbove ? null : anchor.bottom + 5,
      child: Material(
        type: MaterialType.transparency,
        child: CodeEditorTapRegion(
          child: TextFieldTapRegion(
            onTapOutside: (_) => widget.onDismiss(),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: height),
              child: SectionCard(
                backgroundColor: wallpaper?.fill,
                radius: 14,
                padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (height >= _rowHeight(context) + 40)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 5),
                        child: Text(
                          AppLocalizations.of(context)!.subagentMention,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: AppFontWeights.medium,
                            color: secondary,
                          ),
                        ),
                      ),
                    Flexible(
                      child: ListView.builder(
                        controller: _scroll,
                        primary: false,
                        itemExtent: _rowHeight(context),
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: widget.choices.length,
                        itemBuilder: (context, i) {
                          final choice = widget.choices[i];
                          final selected = widget.selected == i;
                          return MouseRegion(
                            onHover: selected
                                ? null
                                : (_) => widget.onHighlight(i),
                            child: Semantics(
                              selected: selected,
                              button: true,
                              child: IosCardPress(
                                focusable: true,
                                onTap: () => widget.onPick(choice),
                                pressedScale: 1,
                                duration: Duration.zero,
                                pressedBlendStrength:
                                    PlatformUtils.isDesktopTarget ? 0 : null,
                                borderRadius: BorderRadius.circular(9),
                                baseColor: selected
                                    ? cs.primary.withValues(alpha: .10)
                                    : Colors.transparent,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Row(
                                  children: [
                                    if (choice.assistant == null)
                                      const GeneralSubagentAvatar()
                                    else
                                      AssistantAvatar(
                                        assistant: choice.assistant,
                                      ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            choice.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 14,
                                              height: 1.35,
                                              fontWeight:
                                                  AppFontWeights.semibold,
                                              color: cs.onSurface,
                                            ),
                                          ),
                                          if (choice.detail.isNotEmpty)
                                            Text(
                                              choice.detail,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                height: 1.35,
                                                color: secondary,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (selected &&
                                        PlatformUtils.isDesktopTarget) ...[
                                      const SizedBox(width: 8),
                                      Icon(
                                        LucideIcons.cornerDownLeft,
                                        size: 13,
                                        color: secondary,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SubagentBackgroundBar extends StatefulWidget {
  const SubagentBackgroundBar({super.key, required this.parentId});
  final String parentId;
  @override
  State<SubagentBackgroundBar> createState() => _SubagentBackgroundBarState();
}

class _SubagentBackgroundBarState extends State<SubagentBackgroundBar> {
  bool _open = false;
  @override
  Widget build(BuildContext context) {
    final runtime = ChatActions.current?.subagents;
    if (runtime == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: runtime,
      builder: (context, _) {
        final jobs = runtime.backgroundJobs(widget.parentId).toList();
        if (jobs.isEmpty) return const SizedBox.shrink();
        final cs = Theme.of(context).colorScheme;
        final wallpaper = chatWallpaperCardColors(context, floating: true);
        final secondary = wallpaper?.foreground ?? cs.onSurfaceVariant;
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: SectionCard(
            backgroundColor: wallpaper?.fill,
            radius: 16,
            padding: EdgeInsets.zero,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      expanded: _open,
                      button: true,
                      child: IosCardPress(
                        focusable: true,
                        baseColor: Colors.transparent,
                        pressedScale: 1,
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          12,
                          6,
                          6,
                          6,
                        ),
                        onTap: () => setState(() => _open = !_open),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 30),
                          child: Row(
                            children: [
                              SubagentAvatarStack(
                                children: jobs.map((j) => j.child),
                                size: 22,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: l.subagentBackground(jobs.length),
                                        style: TextStyle(
                                          fontWeight: AppFontWeights.semibold,
                                        ),
                                      ),
                                      if (!_open && jobs.length == 1)
                                        TextSpan(
                                          text: ' · ${jobs.first.child.title}',
                                          style: TextStyle(color: secondary),
                                        ),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                _open
                                    ? LucideIcons.chevronUp
                                    : LucideIcons.chevronDown,
                                size: 14,
                                color: secondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 1,
                    height: 16,
                    child: ColoredBox(color: context.appColors.hairlineStrong),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: IosIconButton(
                      icon: LucideIcons.square,
                      size: 13,
                      minSize: PlatformUtils.isMobileTarget ? 40 : 32,
                      visualSize: 26,
                      color: secondary,
                      tooltip: l.subagentStop,
                      onTap: () => runtime.stopParent(
                        widget.parentId,
                        backgroundOnly: true,
                      ),
                    ),
                  ),
                ],
              ),
              if (_open) ...[
                Divider(height: 1, color: context.appColors.hairline),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 168),
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 4,
                    ),
                    itemCount: jobs.length,
                    itemBuilder: (context, i) {
                      final job = jobs[i];
                      return IosCardPress(
                        focusable: true,
                        baseColor: Colors.transparent,
                        pressedScale: 1,
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => openSubagent(context, job.child),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            subagentAvatar(context, job.child, 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                job.child.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: cs.onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              job.waitingApprovals > 0
                                  ? l.subagentApproval
                                  : subagentStatusText(l, job.status),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: job.waitingApprovals > 0
                                    ? (wallpaper?.accent ?? cs.primary)
                                    : secondary,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Icon(
                              LucideIcons.chevronRight,
                              size: 13,
                              color: secondary,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
