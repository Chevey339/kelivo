part of 'subagent_detail.dart';

class _TaskBrief extends StatelessWidget {
  const _TaskBrief({
    required this.text,
    required this.expanded,
    required this.onToggle,
  });
  final VoidCallback onToggle;
  final bool expanded;
  final String text;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final wallpaper = chatWallpaperCardColors(context);
    final headingColor = wallpaper?.foreground ?? cs.onSurfaceVariant;
    final l = AppLocalizations.of(context)!;
    final style = Theme.of(context).textTheme.bodyMedium!.copyWith(
      color: cs.onSurface,
      fontSize: 13.5,
      height: 1.5,
      letterSpacing: 0,
    );
    return Padding(
      padding: _transcriptPadding.copyWith(top: 4, bottom: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: wallpaper?.fill ?? context.appColors.surfaceFill,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: LayoutBuilder(
            builder: (context, bounds) {
              // Long briefs always have a disclosure; avoid shaping an entire long
              // instruction just to decide whether its three-line preview fits.
              const previewLimit = 512;
              final long = text.length > previewLimit;
              var overflows = long;
              if (!overflows) {
                final preview = TextPainter(
                  text: TextSpan(text: text, style: style),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 3,
                  ellipsis: '…',
                )..layout(maxWidth: bounds.maxWidth);
                overflows = preview.didExceedMaxLines;
                preview.dispose();
              }
              final heading = Row(
                children: [
                  Icon(
                    LucideIcons.clipboardList,
                    size: 14,
                    color: headingColor,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l.subagentBrief,
                      style: TextStyle(
                        color: headingColor,
                        fontSize: 12,
                        height: 1.4,
                        fontWeight: AppFontWeights.semibold,
                      ),
                    ),
                  ),
                  if (overflows)
                    Icon(
                      expanded
                          ? LucideIcons.chevronUp
                          : LucideIcons.chevronDown,
                      size: 14,
                      color: headingColor,
                    ),
                ],
              );
              final summary = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  heading,
                  const SizedBox(height: 5),
                  Text(
                    long
                        ? '${truncateHeadUtf16Safe(text, previewLimit)}…'
                        : text,
                    style: style,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              );
              if (overflows && !expanded) {
                return Semantics(
                  expanded: false,
                  button: true,
                  child: IosCardPress(
                    baseColor: Colors.transparent,
                    focusable: true,
                    pressedScale: 1,
                    onTap: onToggle,
                    child: summary,
                  ),
                );
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (overflows)
                    Semantics(
                      expanded: true,
                      button: true,
                      child: IosCardPress(
                        baseColor: Colors.transparent,
                        focusable: true,
                        pressedScale: 1,
                        onTap: onToggle,
                        child: heading,
                      ),
                    )
                  else
                    heading,
                  const SizedBox(height: 5),
                  AppSelectionArea(child: Text(text, style: style)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class SubagentReplyComposer extends StatelessWidget {
  const SubagentReplyComposer({
    super.key,
    required this.child,
    required this.hint,
    required this.onSend,
    this.controller,
    this.focusNode,
    this.withBackdrop = false,
  });

  final Conversation child;
  final String hint;
  final Future<ChatInputSubmissionResult> Function(ChatInputData) onSend;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool withBackdrop;

  @override
  Widget build(BuildContext context) {
    final asr = context
        .select<AsrProvider?, (AsrProvider?, bool)>(
          (a) => (a, a?.isActive ?? false),
        )
        .$1;
    final settings = context.watch<SettingsProvider>();
    return ChatInputBar(
      key: ValueKey(child.id),
      subagentReply: true,
      conversationId: child.id,
      chatModelProviderKey: child.chatModelProvider,
      chatModelId: child.chatModelId,
      controller: controller,
      focusNode: focusNode,
      hintText: hint,
      sendButtonTooltip: AppLocalizations.of(context)!.subagentSend,
      asrProvider: asr,
      onConfigureVoice: asr == null
          ? null
          : () {
              if (PlatformUtils.isDesktopTarget) {
                DesktopSettingsNavigationBus.instance.openVoice();
              } else {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TtsServicesPage(),
                  ),
                );
              }
            },
      onSend: onSend,
      backgroundImageActive: withBackdrop,
      inputBackgroundOpacityLight: settings.chatInputBackgroundOpacityLight,
      inputBackgroundOpacityDark: settings.chatInputBackgroundOpacityDark,
    );
  }
}

class _TranscriptMessageFooter extends StatelessWidget {
  const _TranscriptMessageFooter({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final user = message.role == 'user';
    final hasUsage = message.role == 'assistant' && message.totalTokens != null;
    final (showTime, showCopy, placement) = context
        .select<SettingsProvider, (bool, bool, TokenFooterPlacement?)>(
          (s) => (
            user ? s.showUserTimestamp : s.showModelTimestamp,
            !user || s.showUserMessageActions,
            hasUsage && s.showTokenStats ? s.tokenFooterPlacement : null,
          ),
        );
    if (!showTime && !showCopy) return const SizedBox.shrink();

    final local = MaterialLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final when = message.timestamp.toLocal();
    final time = showTime
        ? local.formatTimeOfDay(
            TimeOfDay.fromDateTime(when),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          )
        : null;
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: user ? MainAxisAlignment.end : MainAxisAlignment.start,
      spacing: 4,
      children: [
        if (time != null)
          Flexible(
            child: Tooltip(
              message: '${local.formatFullDate(when)} $time',
              child: Text(
                time,
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontSize: 11.5,
                  height: 1.4,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        if (showCopy)
          IosIconButton(
            icon: LucideIcons.copy,
            size: 14,
            minSize: 30,
            visualSize: 25,
            color: cs.onSurfaceVariant,
            tooltip: local.copyButtonLabel,
            onTap: () => copyUiMessage(context, message),
          ),
      ],
    );
    if (placement == null) {
      return Padding(
        padding: _transcriptPadding.copyWith(bottom: 6),
        child: actions,
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: MessageTokenFooter(
        horizontalInset: _transcriptPadding.left,
        placement: placement,
        actions: actions,
        usage: TokenDisplayWidget(data: MessageTokenUsage.fromMessage(message)),
      ),
    );
  }
}
