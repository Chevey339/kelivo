part of 'chat_message_widget.dart';

String _subagentSubtitle(
  AppLocalizations l, {
  required String? agent,
  String? name,
  Object? selectedModel,
  Object? activity,
}) {
  final general = agent == Delegation.general;
  final model = selectedModel is String && selectedModel.isNotEmpty
      ? selectedModel
      : null;
  return [
    if (general && model == null) l.subagentGeneral,
    if (!general && agent != null) name ?? agent,
    ?model,
    if (activity is String && activity.isNotEmpty) activity,
  ].join(' · ');
}

class _SubagentStep extends StatefulWidget {
  const _SubagentStep({
    required this.part,
    required this.parentId,
    required this.messageId,
    required this.first,
    required this.last,
  });
  final ToolUIPart part;
  final String parentId, messageId;
  final bool first, last;
  @override
  State<_SubagentStep> createState() => _SubagentStepState();
}

class _SubagentStepState extends State<_SubagentStep> {
  bool? _expanded;
  (bool, int)? _lastOutcome;
  @override
  Widget build(BuildContext context) {
    final children = context.select<ChatService?, List<Conversation>>(
      (chat) =>
          (chat?.subtasksFor(
                  widget.parentId,
                  messageId: widget.messageId,
                  callId: widget.part.id,
                ) ??
                <Conversation>[])
            ..sort(
              (a, b) => (a.subagent!['order'] as int? ?? 0).compareTo(
                b.subagent!['order'] as int? ?? 0,
              ),
            ),
    );
    final runtime = ChatActions.current?.subagents;
    if (runtime == null || children.isEmpty) {
      return _group(context, children, runtime);
    }
    bool active() => children.any(
      (c) => c.subagent?['previousRun'] != true && runtime.job(c.id) != null,
    );
    return ListenableBuilder(
      listenable: runtime,
      // Reuse the completed group's tree on unrelated tool events. A manual
      // continuation can become queued before it writes anything to storage.
      child: active() ? null : _group(context, children, runtime),
      builder: (context, idle) =>
          idle != null && !active() ? idle : _group(context, children, runtime),
    );
  }

  Widget _group(
    BuildContext context,
    List<Conversation> children,
    SubagentRuntime? runtime,
  ) {
    final l = AppLocalizations.of(context)!;
    final fg = chatSurfaceForegroundPalette(context);
    final part = widget.part;
    final tasks = part.arguments['tasks'];
    final previews = tasks is List
        ? tasks.whereType<Map>().take(8).toList()
        : [
            for (var i = 0; i < 8; i++)
              if (part.arguments.containsKey('agent$i') ||
                  part.arguments.containsKey('title$i') ||
                  part.arguments.containsKey('model$i'))
                {
                  'agent': part.arguments['agent$i'],
                  'title': part.arguments['title$i'],
                  'model': part.arguments['model$i'],
                },
          ];
    final stored = part.metadata?['subagents'];
    final manifest = children.isEmpty && stored is List
        ? stored.whereType<Map>().toList()
        : const <Map>[];
    final count = children.isEmpty
        ? (manifest.isEmpty ? previews.length : manifest.length)
        : children.length;
    final states = children.isEmpty
        ? [
            for (final row in manifest)
              SubagentStatus.values.asNameMap()[row['status']] ??
                  SubagentStatus.interrupted,
          ]
        : [
            for (final c in children)
              subagentStatus(
                c,
                c.subagent?['previousRun'] == true ? null : runtime,
              ),
          ];
    final done = states.where((s) => !s.active).length;
    final failures = states.where((s) => s == SubagentStatus.failed).length;
    final problems = states
        .where((s) => !s.active && s != SubagentStatus.completed)
        .length;
    final success = count > 0 && done == count && problems == 0;
    final outcome = (success, problems);
    if (outcome != _lastOutcome) {
      _lastOutcome = outcome;
      _expanded = null;
    }
    final approvals = context
        .select<ToolApprovalService, List<ToolApprovalRequest>>(
          (a) => a.pendingRequests
              .where(
                (r) => children.any(
                  (c) =>
                      c.id == r.conversationId &&
                      c.subagent?['previousRun'] != true,
                ),
              )
              .toList(),
        );
    final expanded = approvals.isNotEmpty || (_expanded ?? !success);
    final planning = part.inputStreaming && children.isEmpty;
    final title = planning || count == 0 && part.loading
        ? l.subagentPlanning
        : done < count
        ? l.subagentGroupWorking(count)
        : l.subagentGroup(count);
    final rows = children.isEmpty
        ? manifest
        : [for (final c in children) c.subagent!];
    var duration = 0, tokens = 0;
    for (final row in rows) {
      duration = math.max(
        duration,
        (row['assignmentMs'] ?? row['durationMs']) as int? ?? 0,
      );
      tokens += row['tokens'] as int? ?? 0;
    }
    return _TimelineStepShell(
      isFirst: widget.first,
      isLast: widget.last,
      icon: Icon(LucideIcons.gitBranch, size: 15, color: fg.strong),
      label: ThinkingSheen(
        enabled: planning,
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            height: 1.35,
            color: fg.strong,
            fontWeight: AppFontWeights.semibold,
          ),
        ),
      ),
      extra: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!expanded && children.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: SubagentAvatarStack(children: children, size: 17),
            ),
          if (count > 0 && !planning)
            Text(
              failures > 0
                  ? l.subagentFailedCount(failures)
                  : expanded && done == count && tokens > 0
                  ? l.tokenDetailTotalTokens(formatTokenCount(tokens))
                  : done == count && duration > 0
                  ? subagentElapsed(duration)
                  : '$done/$count',
              style: TextStyle(
                color: failures > 0
                    ? Theme.of(context).colorScheme.error
                    : fg.muted,
                fontSize: 12,
              ),
            ),
        ],
      ),
      indicator: Icon(
        expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
        size: 15,
        color: fg.muted,
      ),
      onTap: () => setState(() => _expanded = !expanded),
      expectContent: true,
      contentVisible: expanded,
      contentHasOwnRail: count > 0,
      contentBottomPadding: count > 0 ? 0 : 8,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (children.isEmpty) ...[
            for (final (i, task)
                in (manifest.isEmpty ? previews : manifest).indexed)
              _SubagentTimelineRow(
                isLast: widget.last && i == count - 1,
                avatar: subagentPreviewAvatar(
                  context,
                  task['agent'] as String?,
                ),
                title: task['title']?.toString() ?? '',
                subtitle: _subagentSubtitle(
                  l,
                  agent: task['agent'] as String?,
                  selectedModel: manifest.isEmpty
                      ? task['model']
                      : task['selectedModel'],
                  activity: task['gist'],
                ),
              ),
            if (manifest.isEmpty && !part.loading && part.content != null)
              Text(part.content!, style: TextStyle(color: fg.body)),
          ],
          for (final (i, c) in children.indexed)
            _SubagentRow(
              isLast: widget.last && i == children.length - 1,
              key: ValueKey(c.id),
              child: c,
              runtime: c.subagent?['previousRun'] == true ? null : runtime,
              approvals: approvals
                  .where((r) => r.conversationId == c.id)
                  .toList(),
            ),
        ],
      ),
    );
  }
}

class _SubagentRow extends StatefulWidget {
  const _SubagentRow({
    super.key,
    required this.child,
    required this.runtime,
    required this.approvals,
    required this.isLast,
  });
  final bool isLast;
  final Conversation child;
  final SubagentRuntime? runtime;
  final List<ToolApprovalRequest> approvals;
  @override
  State<_SubagentRow> createState() => _SubagentRowState();
}

class _SubagentRowState extends State<_SubagentRow> {
  Timer? _clock;
  final _elapsedSeconds = ValueNotifier<int>(0);
  void _updateTime() {
    final started = widget.runtime?.job(widget.child.id)?.started;
    if (started != null) {
      _elapsedSeconds.value = DateTime.now().difference(started).inSeconds;
    }
  }

  void _syncClock() {
    final running =
        widget.approvals.isEmpty &&
        widget.runtime?.job(widget.child.id)?.started != null &&
        TickerMode.valuesOf(context).enabled;
    if (running) {
      _updateTime();
      _clock ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => _updateTime(),
      );
    } else {
      _clock?.cancel();
      _clock = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncClock();
  }

  @override
  void didUpdateWidget(covariant _SubagentRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncClock();
  }

  @override
  void dispose() {
    _clock?.cancel();
    _elapsedSeconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.runtime?.job(widget.child.id);
    return job == null
        ? _row(context, null)
        : ListenableBuilder(
            listenable: job,
            builder: (context, _) => _row(context, job),
          );
  }

  Widget _row(BuildContext context, SubagentJob? job) {
    final c = widget.child;
    final status = subagentStatus(c, widget.runtime);
    final l = AppLocalizations.of(context)!;
    final fg = chatSurfaceForegroundPalette(context);
    final data = c.subagent!;
    final color = status == SubagentStatus.failed
        ? Theme.of(context).colorScheme.error
        : status == SubagentStatus.interrupted ||
              status == SubagentStatus.limited
        ? context.appColors.warning
        : fg.body;
    final tool = job?.displayedTool;
    final preview = job?.replyPreview ?? '';
    final ahead = status == SubagentStatus.queued
        ? widget.runtime?.queuedAhead(c.id) ?? 0
        : 0;
    final approval = widget.approvals.firstOrNull;
    final activity = ahead > 0
        ? l.subagentQueueAhead(ahead)
        : approval != null
        ? _toolTitleFor(
            context,
            approval.toolName,
            approval.arguments,
            isResult: false,
          )
        : status == SubagentStatus.running && tool != null
        ? _toolTitleFor(context, tool.name, tool.arguments, isResult: false)
        : status == SubagentStatus.running && preview.isNotEmpty
        ? preview
        : status == SubagentStatus.running && job?.thinking == true
        ? l.chatMessageWidgetDeepThinking
        : status.active || (data['gist'] ?? '') == ''
        ? subagentStatusText(l, status)
        : data['gist'] as String;
    final cs = Theme.of(context).colorScheme;
    final meta = TextStyle(
      fontSize: 11.5,
      height: 1.3,
      color: fg.body,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget stop() => IosIconButton(
      icon: LucideIcons.square,
      size: 12,
      minSize: 32,
      visualSize: 25,
      padding: EdgeInsets.zero,
      tooltip: l.subagentStop,
      color: fg.medium,
      onTap: () => widget.runtime?.stop(c.id),
    );
    final row = _SubagentTimelineRow(
      isLast: widget.isLast,
      avatar: subagentAvatar(context, c, 22),
      title: c.title,
      subtitle: _subagentSubtitle(
        l,
        agent: data['agent'] as String?,
        name: data['name'] as String?,
        selectedModel: data['selectedModel'],
        activity: activity,
      ),
      sheen: status == SubagentStatus.running && approval == null,
      trailing: [
        if (approval != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 108),
            child: Text(
              l.subagentApproval,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: meta.copyWith(
                color: cs.primary,
                fontWeight: AppFontWeights.medium,
              ),
            ),
          )
        else if (status == SubagentStatus.running)
          ValueListenableBuilder<int>(
            valueListenable: _elapsedSeconds,
            builder: (_, seconds, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 36,
                  child: Text(
                    seconds < 2 ? '' : subagentElapsed(seconds * 1000),
                    textAlign: TextAlign.end,
                    style: meta,
                  ),
                ),
                SizedBox(width: 32, child: seconds < 2 ? null : stop()),
              ],
            ),
          )
        else if (status == SubagentStatus.completed)
          Text(subagentElapsed(data['durationMs'] as int? ?? 0), style: meta)
        else if (status == SubagentStatus.queued)
          stop()
        else ...[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 108),
            child: Text(
              subagentStatusText(l, status),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: meta.copyWith(color: color),
            ),
          ),
          if (status.canContinue && widget.runtime != null)
            IosIconButton(
              icon: LucideIcons.play,
              size: 14,
              minSize: 32,
              tooltip: l.subagentContinue,
              onTap: () => widget.runtime!.followUp(
                c,
                ChatInputData(text: l.subagentContinuePrompt),
                reportBack: true,
              ),
            ),
        ],
        const SizedBox(width: 6),
        Icon(LucideIcons.chevronRight, size: 13, color: fg.muted),
      ],
    );
    Widget pressable(Widget child, bool selected) => IosCardPress(
      focusable: true,
      onTap: () => openSubagent(context, c),
      pressedScale: 1,
      borderRadius: BorderRadius.circular(8),
      baseColor: selected
          ? fg.accent.withValues(alpha: .07)
          : Colors.transparent,
      child: child,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (PlatformUtils.isDesktopTarget)
          ListenableBuilder(
            listenable: DesktopSidePanelController.instance,
            child: row,
            builder: (_, child) {
              final panel = DesktopSidePanelController.instance;
              final selected =
                  panel.isOpen &&
                  panel.conversationId == data['parent'] &&
                  panel.activeTab.id == 'subagent:${c.id}';
              return pressable(child!, selected);
            },
          )
        else
          pressable(row, false),
        for (final request in widget.approvals)
          _TimelineStepBody(
            isLast: widget.isLast,
            animate: false,
            bottomPadding: 8,
            content: isWorkspaceToolName(request.toolName)
                ? WorkspaceStepBody(
                    view: WorkspaceStepView(
                      part: WorkspaceToolPart(
                        id: request.toolCallId,
                        toolName: request.toolName,
                        arguments: request.arguments,
                        loading: true,
                      ),
                      conversationId: c.id,
                      pending: request,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (CalendarEventChange.handles(request.toolName))
                        _calendarApproval(context, request, showAction: true)
                      else if (request.toolName == AppControlService.toolName)
                        _controlApprovalFacts(
                          context,
                          request.arguments,
                          compact: true,
                        )
                      else
                        SelectionArea(
                          child: WorkspaceCommandBox(
                            text: subagentApprovalText(request),
                            shell: false,
                          ),
                        ),
                      const SizedBox(height: 8),
                      ToolApprovalActions(
                        request: request,
                        conversationId: c.id,
                      ),
                    ],
                  ),
          ),
      ],
    );
  }
}

class _SubagentTimelineRow extends StatelessWidget {
  const _SubagentTimelineRow({
    required this.isLast,
    required this.avatar,
    required this.title,
    required this.subtitle,
    this.sheen = false,
    this.trailing = const [],
  });
  final bool isLast, sheen;
  final Widget avatar;
  final String title, subtitle;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final fg = chatSurfaceForegroundPalette(context);
    return Stack(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              const SizedBox(width: timelineStepContentInset),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ThinkingSheen(
                        enabled: sheen,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.35,
                            color: fg.strong,
                            fontWeight: AppFontWeights.semibold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: fg.body,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (trailing.isNotEmpty) const SizedBox(width: 8),
              ...trailing,
            ],
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: _timelineIconColumnWidth,
          child: _TimelineIconColumn(
            icon: avatar,
            iconExtent: 22,
            isFirst: false,
            isLast: isLast,
            lineColor: fg.divider,
          ),
        ),
      ],
    );
  }
}

/// A delivered background report belongs to the conversation, alongside the
/// normal assistant reply. Defer reading its conclusions until opened.
class _SubagentReportMessage extends StatefulWidget {
  const _SubagentReportMessage({super.key, required this.content});
  final String content;
  @override
  State<_SubagentReportMessage> createState() => _SubagentReportMessageState();
}

class _SubagentReportMessageState extends State<_SubagentReportMessage> {
  bool _open = false;
  List<Map<String, dynamic>>? _items;
  List<Map<String, dynamic>> _readItems() {
    try {
      final result = jsonDecode(widget.content);
      if (result is List) {
        return result.whereType<Map<String, dynamic>>().toList();
      }
    } on FormatException {
      // Plain-text imported reports are still readable.
    }
    return const [];
  }

  @override
  void didUpdateWidget(covariant _SubagentReportMessage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.content != widget.content) _items = null;
  }

  @override
  Widget build(BuildContext context) {
    final wallpaper = chatWallpaperCardColors(context);
    late final plain = chatSurfaceForegroundPalette(context);
    final l = AppLocalizations.of(context)!;
    final items = _open
        ? (_items ??= _readItems())
        : const <Map<String, dynamic>>[];
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          expanded: _open,
          button: true,
          child: IosCardPress(
            baseColor: Colors.transparent,
            pressedScale: 1,
            focusable: true,
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _open = !_open),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.listChecks,
                  size: 16,
                  color: wallpaper?.accent ?? plain.accent,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    l.subagentReport,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: AppFontWeights.semibold,
                      color: wallpaper?.foreground ?? plain.strong,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  _open ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  size: 13,
                  color: wallpaper?.foreground ?? plain.muted,
                ),
              ],
            ),
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 24, bottom: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (items.isEmpty)
                  SelectableText(
                    widget.content,
                    style: wallpaper == null
                        ? null
                        : TextStyle(color: wallpaper.foreground),
                  ),
                for (final (i, row) in items.indexed) ...[
                  if (i > 0) const SizedBox(height: 12),
                  if (row['title'] case final String title)
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: AppFontWeights.semibold,
                        color: wallpaper?.foreground ?? plain.strong,
                      ),
                    ),
                  if (row['model'] case final String model
                      when model.isNotEmpty)
                    Text(
                      _subagentSubtitle(
                        l,
                        agent: row['agent']?.toString(),
                        selectedModel: model,
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: wallpaper?.foreground ?? plain.body,
                      ),
                    ),
                  if (SubagentStatus.values.asNameMap()[row['status']]
                      case final status?
                      when status != SubagentStatus.completed)
                    Text(
                      subagentStatusText(l, status),
                      style: TextStyle(
                        fontSize: 12,
                        color: wallpaper?.foreground ?? plain.body,
                      ),
                    ),
                  if (row['conclusion'] case final String text
                      when text.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: SelectableText(
                        text,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: wallpaper?.foreground ?? plain.strong,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
      ],
    );
    // Keep SelectableText and its focus node mounted across wallpaper changes.
    return Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: Container(
        margin: const EdgeInsets.symmetric(
          horizontal: assistantMessageHorizontalPadding,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: wallpaper?.fill,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
        ),
        padding: wallpaper == null
            ? EdgeInsets.zero
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: content,
      ),
    );
  }
}
