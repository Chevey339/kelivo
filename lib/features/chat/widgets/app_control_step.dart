part of 'chat_message_widget.dart';

String _controlObject(AppLocalizations l, String? object) => switch (object) {
  'provider' || 'provider key' => l.settingsPageProviders,
  'provider models' => l.defaultModelPageTitle,
  'worldbook' ||
  'worldbook entry' ||
  'worldbook binding' => l.settingsPageWorldBook,
  'mcp' => l.settingsPageMcp,
  'assistant' => l.settingsPageAssistant,
  'assistant regex' => l.assistantEditPageRegexTab,
  'phrase' => l.settingsPageQuickPhrase,
  'injection' => l.settingsPageInstructionInjection,
  'tag' => l.assistantTagsManageTitle,
  'task' => l.scheduledTasksTitle,
  'skill' => l.settingsPageSkills,
  'search' => l.settingsPageSearch,
  'voice' => l.settingsPageTts,
  'voice input' => l.asrServicesSectionTitle,
  'message-style' => l.messageStyleSettingsPageTitle,
  'settings' || 'page' => l.settingsPageTitle,
  'log' => l.settingsPageLogs,
  'help' => l.appControlReadGroup,
  _ => l.appControlTitle,
};
IconData _controlIcon(String? object) => switch (object) {
  'provider' || 'provider models' || 'provider key' => LucideIcons.boxes,
  'worldbook' ||
  'worldbook entry' ||
  'worldbook binding' => LucideIcons.bookOpen,
  'mcp' => LucideIcons.terminal,
  'log' => LucideIcons.scrollText,
  'assistant' || 'assistant regex' => LucideIcons.bot,
  'help' => LucideIcons.bookOpenText,
  _ => LucideIcons.settings2,
};
String _controlTitle(
  AppLocalizations l,
  Map args,
  Map info, {
  bool approval = false,
}) {
  final description = args['description'];
  if (!approval && description is String && description.trim().isNotEmpty) {
    return description;
  }
  String? object = info['object'],
      action = info['action'],
      target = info['target'];
  if (object == null) {
    try {
      final c = AppCommand.parse(Map<String, dynamic>.from(args));
      object = c.spec.object;
      action = c.spec.action;
      target = c.target ?? c.helpPath ?? c.options['name'];
    } on ControlError {
      /* Still streaming. */
    }
  }
  return object == null
      ? l.appControlTitle
      : l
            .appControlAction(
              action == 'select' ? 'choose' : action ?? 'show',
              _controlObject(l, object),
              target ?? '',
            )
            .trim();
}

String _controlEffect(AppLocalizations l, String effect) {
  if (effect == 'subagentLimit') return l.appControlSubagentLimit;
  if (effect.startsWith('conversationOverrides:')) {
    final count = int.tryParse(
      effect.substring('conversationOverrides:'.length),
    );
    if (count != null) return l.appControlConversationReferences(count);
  }
  final slot = switch (effect) {
    'default' => l.defaultModelPageChatModelTitle,
    'translation' => l.defaultModelPageTranslateModelTitle,
    'ocr' => l.defaultModelPageOcrModelTitle,
    'title' => l.defaultModelPageTitleModelTitle,
    'summary' => l.defaultModelPageSummaryModelTitle,
    'suggestions' => l.defaultModelPageSuggestionModelTitle,
    'compression' => l.defaultModelPageCompressModelTitle,
    'memory' => l.settingsPageMemory,
    'subagentModels' => l.subagentDelegation,
    _ => null,
  };
  return slot == null
      ? l.appControlEffect(effect == 'local-command' ? 'localCommand' : effect)
      : l.appControlModelReference(slot);
}

String _controlFact(AppLocalizations l, String text) {
  final i = text.indexOf(': ');
  if (i < 0) return text;
  final key = text.substring(0, i), v = text.substring(i + 2);
  final label = switch (key) {
    'name' => l.providerDetailPageNameLabel,
    'concurrency' => l.subagentConcurrency,
    'max-requests' => l.subagentRounds,
    'priority' => l.worldBookEntryPriorityLabel,
    'apiKey' || 'api-key' => l.asrServicesApiKeyLabel,
    'keywords' => l.worldBookEntryKeywordsLabel,
    'scanDepth' => l.worldBookEntryScanDepthLabel,
    'constantActive' => l.worldBookEntryAlwaysOnLabel,
    'enabled' => l.worldBookEntryEnabledLabel,
    'content' => l.worldBookEntryContentLabel,
    'baseUrl' || 'base-url' => 'URL',
    'providerType' => 'API',
    _ => key,
  };
  final value = key == 'apiKey' || key == 'api-key'
      ? v.split(' → ').map(l.appControlKeyState).join(' → ')
      : v;
  return '$label  $value';
}

List<String> _controlApprovalLines(
  AppLocalizations l,
  Map data, {
  required bool compact,
}) {
  final effects = (data['effects'] as List? ?? const []).whereType<String>();
  final assistants = effects.where((effect) => effect.startsWith('assistant '));
  return [
    for (final effect in effects)
      if (!effect.startsWith('assistant ')) _controlEffect(l, effect),
    if (data['executable'] != null)
      [data['executable'], ...?data['arguments'] as List?].join(' '),
    for (final key in ['detail', 'destination', 'schedule'])
      if (data[key] != null)
        if (key == 'detail' && effects.contains('subagentLimit'))
          _controlFact(l, data[key].toString())
        else
          data[key].toString(),
    if (assistants.isNotEmpty) assistants.join(compact ? ' · ' : '\n'),
  ];
}

int? _controlReadCount(Map? data) => switch (data) {
  {'read': true, 'facts': [final String count]} => int.tryParse(count),
  _ => null,
};

bool _hasControlPreview(Map? data) {
  final facts = data?['facts'];
  return facts is List &&
      _controlReadCount(data) == null &&
      facts.whereType<String>().take(3).any((s) => s.isNotEmpty);
}

/// Used by the history list and by virtualized steps inside a long reply.
double estimateAppControlStepExtent(
  BuildContext context, {
  required Map? data,
  required ToolApprovalRequest? approval,
  required bool showSummary,
  required double bodyWidth,
  required double fontScale,
}) {
  final header = 16.0 + math.max(18.0, 19.0 * fontScale);
  if (approval == null) {
    return header +
        (showSummary && _hasControlPreview(data) ? 12 + 17 * fontScale : 0);
  }
  final l = AppLocalizations.of(context)!;
  final style = Theme.of(context).textTheme.bodySmall;
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    textScaler: TextScaler.linear(fontScale),
    maxLines: 2,
    ellipsis: '…',
  );
  try {
    // Body insets, the gap before the actions, and the approval button row.
    var height = header + 12 + 8 + math.max(34.0, 19 * fontScale);
    for (final text in [
      l.appControlImpact,
      ..._controlApprovalLines(l, approval.arguments, compact: true),
    ]) {
      painter.text = TextSpan(text: text, style: style);
      painter.layout(maxWidth: math.max(1.0, bodyWidth));
      height += painter.height;
    }
    return height;
  } finally {
    painter.dispose();
  }
}

Widget _controlApprovalFacts(
  BuildContext context,
  Map data, {
  required bool compact,
}) {
  final l = AppLocalizations.of(context)!;
  final style = Theme.of(context).textTheme.bodySmall?.copyWith(
    color: compact ? chatSurfaceForegroundPalette(context).body : null,
  );
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (!compact)
        Text(
          _controlTitle(l, const {}, data, approval: true),
          style: Theme.of(context).textTheme.titleSmall,
        ),
      Text(
        l.appControlImpact,
        style: style?.copyWith(fontWeight: AppFontWeights.semibold),
      ),
      for (final text in _controlApprovalLines(l, data, compact: compact))
        Text(
          text,
          style: style,
          maxLines: compact ? 2 : null,
          overflow: compact ? TextOverflow.ellipsis : null,
        ),
    ],
  );
}

Widget? _controlDetailHeader(
  BuildContext context,
  ToolUIPart part,
  ToolApprovalRequest? approval,
) {
  if (approval != null) {
    final approvals = context.read<ToolApprovalService>();
    return ListenableBuilder(
      listenable: approvals,
      child: _controlApprovalFacts(context, approval.arguments, compact: false),
      builder: (detailContext, facts) {
        final active = approvals.pendingFor(
          toolCallId: approval.toolCallId,
          conversationId: approval.conversationId,
        );
        if (identical(active, approval)) return facts!;
        final route = ModalRoute.of(detailContext);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (route != null && route.isActive) {
            route.navigator?.removeRoute(route);
          }
        });
        return const SizedBox.shrink();
      },
    );
  }
  final data = part.metadata?['appControl'];
  if (data is! Map || data['read'] == true) return null;
  final l = AppLocalizations.of(context)!;
  final facts = (data['facts'] as List? ?? const [])
      .whereType<String>()
      .map((s) => _controlFact(l, s))
      .toList();
  final undone = data['status'] == 'undone';
  final fillKey = undone ? null : data['fillKey'];
  if (facts.isEmpty && fillKey is! String) return null;
  final navigator = Navigator.of(context, rootNavigator: true);
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (facts.isNotEmpty)
        Text(
          facts.join('\n'),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            decoration: undone ? TextDecoration.lineThrough : null,
          ),
        ),
      if (fillKey is String)
        CreationAction(
          small: true,
          icon: const Icon(LucideIcons.keyRound),
          onPressed: () {
            if (!navigator.mounted) return;
            navigator.pop();
            openAppControlPage(
              navigator.context,
              'providers',
              providerId: fillKey,
              providerName: data['target'] as String?,
            );
          },
          child: Text(l.appControlFillKey),
        ),
    ],
  );
}

class _AppControlStep extends StatefulWidget {
  const _AppControlStep({
    required this.part,
    required this.conversationId,
    required this.messageStreaming,
    this.first = true,
    this.last = true,
  });
  final ToolUIPart part;
  final String conversationId;
  final bool first, last, messageStreaming;
  @override
  State<_AppControlStep> createState() => _AppControlStepState();
}

class _AppControlStepState extends State<_AppControlStep> {
  bool busy = false;
  ToolApprovalService? _approvals;
  ToolApprovalRequest? _pending;

  void _watchApproval() {
    final next = widget.part.loading
        ? context.read<ToolApprovalService>()
        : null;
    if (!identical(_approvals, next)) {
      _approvals?.removeListener(_approvalChanged);
      _approvals = next;
      next?.addListener(_approvalChanged);
    }
    _pending = _activeRequest();
  }

  ToolApprovalRequest? _activeRequest() => _approvals?.pendingForRunningCall(
    conversationId: widget.conversationId,
    toolCallId: widget.part.id,
    toolName: widget.part.toolName,
    loading: widget.part.loading,
    messageStreaming: widget.messageStreaming,
  );

  void _approvalChanged() {
    final pending = _activeRequest();
    if (identical(_pending, pending)) return;
    final frames = ViewportBlockList.layoutFramesForChildResize(context);
    preserveScrollLayoutAnchor(context, layoutFrames: frames);
    _TimelineAnimatedSize.snapAncestors(context, frames);
    setState(() => _pending = pending);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _watchApproval();
  }

  @override
  void didUpdateWidget(_AppControlStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    _watchApproval();
  }

  @override
  void dispose() {
    _approvals?.removeListener(_approvalChanged);
    super.dispose();
  }

  Future<void> undo(Map receipt) async {
    if (busy) return;
    final message = _ToolMessageScope.maybeOf(context)?.message;
    if (message == null) return;
    final chat = context.read<ChatService>();
    final l = AppLocalizations.of(context)!;
    final part = widget.part;
    final owner =
        chat.getConversation(widget.conversationId)?.assistantId ?? '';
    final service = AppControlService(
      read: context.read,
      assistantId: owner,
      conversationId: widget.conversationId,
    );
    setState(() => busy = true);
    var reverted = false;
    try {
      await service.undo(Map<String, dynamic>.from(receipt));
      reverted = true;
      final data =
          Map<String, dynamic>.from(part.metadata!['appControl'] as Map)
            ..remove('undo')
            ..['status'] = 'undone';
      final updated = ToolCallResult(
        id: part.id,
        output: '${part.content ?? ""}\nUndone by the user.',
        metadata: {...part.metadata!, 'appControl': data},
      );
      await ChatActions.recordAppControlUndo(chat, message.id, updated);
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          message: reverted
              ? l.appControlUndoHistoryFailed
              : e is ControlError && e.code == 'target_changed'
              ? l.appControlUndoChanged
              : l.appControlUndoUnavailable,
          type: NotificationType.warning,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!, p = widget.part;
    final pending = _pending;
    final data =
        pending?.arguments ?? (p.metadata?['appControl'] as Map?) ?? const {};
    final status = data['status'];
    final fg = chatSurfaceForegroundPalette(context),
        cs = Theme.of(context).colorScheme;
    final gone = status == 'undone',
        failed = status == 'error' || status == 'denied';
    final running = widget.messageStreaming && p.loading && pending == null;
    final color = failed
        ? cs.error
        : gone
        ? fg.muted
        : fg.strong;
    final command =
        (pending?.arguments['command'] ?? p.arguments['command'] ?? '')
            .toString();
    final small = TextStyle(fontSize: 12, color: fg.medium);
    final object =
        data['object'] as String? ?? command.split(' ').elementAtOrNull(1);
    final receipt = data['undo'];
    final fillKey = gone ? null : data['fillKey'];
    final facts = data['facts'];
    final count = _controlReadCount(data);
    final statusLabel = pending != null
        ? l.toolApprovalPending
        : gone
        ? l.contextOperationUndone
        : failed
        ? (status == 'denied' ? l.workspaceToolDenied : l.appControlFailed)
        : count?.toString();
    final hasAction = receipt is Map || fillKey is String;
    final summaries = context.select<SettingsProvider, bool>(
      (s) => s.showToolResultSummary,
    );
    final preview =
        summaries && pending == null && count == null && facts is List
        ? facts
              .whereType<String>()
              .take(3)
              .map((fact) => _controlFact(l, fact))
              .join(' · ')
        : '';
    final Widget? body;
    if (pending != null) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _controlApprovalFacts(context, pending.arguments, compact: true),
          const SizedBox(height: 8),
          ToolApprovalActions(
            request: pending,
            conversationId: widget.conversationId,
          ),
        ],
      );
    } else if (preview.isNotEmpty) {
      body = Text(
        preview,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: small.copyWith(
          color: fg.body,
          decoration: gone ? TextDecoration.lineThrough : null,
        ),
      );
    } else {
      body = null;
    }
    final canInspect =
        !widget.messageStreaming ||
        pending != null ||
        (!p.loading && !p.inputStreaming);
    return _TimelineStepShell(
      icon: Icon(
        failed ? LucideIcons.circleAlert : _controlIcon(object),
        size: 17,
        color: color,
      ),
      label: ThinkingSheen(
        enabled: running,
        child: Text(
          _controlTitle(l, p.arguments, data, approval: pending != null),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: AppFontWeights.semibold,
            color: color,
          ),
        ),
      ),
      isFirst: widget.first,
      isLast: widget.last,
      extra: statusLabel == null
          ? null
          : Text(
              statusLabel,
              style: small.copyWith(
                color: pending != null
                    ? fg.accent
                    : failed
                    ? cs.error
                    : fg.medium,
              ),
            ),
      trailingAction: !hasAction
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (fillKey is String)
                  IosIconButton(
                    icon: LucideIcons.keyRound,
                    size: 15,
                    minSize: 26,
                    padding: EdgeInsets.zero,
                    color: fg.strong,
                    tooltip: l.appControlFillKey,
                    semanticLabel: l.appControlFillKey,
                    onTap: () => openAppControlPage(
                      context,
                      'providers',
                      providerId: fillKey,
                      providerName: data['target'] as String?,
                    ),
                  ),
                if (fillKey is String && receipt is Map)
                  const SizedBox(width: 4),
                if (receipt is Map)
                  CreationAction(
                    small: true,
                    minHeight: 26,
                    horizontalPadding: 8,
                    foreground: fg.strong,
                    icon: const Icon(LucideIcons.undo2),
                    onPressed: busy ? null : () => undo(receipt),
                    child: Text(l.toolPermissionUndo),
                  ),
              ],
            ),
      indicator: canInspect
          ? Icon(Lucide.ChevronRight, size: 16, color: fg.muted)
          : null,
      onTap: canInspect
          ? () => _showToolDetail(context, p, approval: pending)
          : null,
      contentVisible: body != null,
      content: body,
    );
  }
}
