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

class _AppControlStep extends StatefulWidget {
  const _AppControlStep({
    required this.part,
    required this.conversationId,
    this.first = true,
    this.last = true,
  });
  final ToolUIPart part;
  final String conversationId;
  final bool first, last;
  @override
  State<_AppControlStep> createState() => _AppControlStepState();
}

class _AppControlStepState extends State<_AppControlStep> {
  bool expanded = false, busy = false;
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
    final pending = context.select<ToolApprovalService, ToolApprovalRequest?>(
      (a) =>
          a.pendingFor(toolCallId: p.id, conversationId: widget.conversationId),
    );
    final data =
        pending?.arguments ?? (p.metadata?['appControl'] as Map?) ?? const {};
    final status = data['status'];
    final fg = chatSurfaceForegroundPalette(context),
        cs = Theme.of(context).colorScheme;
    final gone = status == 'undone',
        failed = status == 'error' || status == 'denied';
    final running = p.loading && pending == null;
    final color = failed
        ? cs.error
        : gone
        ? fg.muted
        : fg.strong;
    final facts = (data['facts'] as List? ?? [])
        .whereType<String>()
        .map((s) => _controlFact(l, s))
        .toList();
    final command =
        (pending?.arguments['command'] ?? p.arguments['command'] ?? '')
            .toString();
    final small = TextStyle(fontSize: 12, color: fg.body, height: 1.4);
    final object =
        data['object'] as String? ?? (command.split(' ').elementAtOrNull(1));
    final extra = pending != null
        ? Text(l.toolApprovalPending, style: small.copyWith(color: fg.accent))
        : data['undo'] is Map
        ? TextButton.icon(
            onPressed: busy ? null : () => undo(data['undo']),
            icon: const Icon(LucideIcons.undo2, size: 13),
            label: Text(l.toolPermissionUndo),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
          )
        : gone || failed
        ? Text(
            gone
                ? l.contextOperationUndone
                : status == 'denied'
                ? l.workspaceToolDenied
                : l.appControlFailed,
            style: small.copyWith(color: color),
          )
        : null;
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
          maxLines: 2,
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
      extra: extra,
      onTap: pending != null
          ? null
          : () => setState(() => expanded = !expanded),
      indicator: pending != null
          ? null
          : Icon(
              expanded ? Lucide.ChevronUp : Lucide.ChevronRight,
              size: 15,
              color: fg.muted,
            ),
      contentVisible: true,
      expectContent: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pending != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: fg.muted.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _controlTitle(l, {}, data, approval: true),
                    style: small.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    l.appControlImpact,
                    style: small.copyWith(color: fg.muted),
                  ),
                  for (final e
                      in (data['effects'] as List? ?? []).whereType<String>())
                    Text(_controlEffect(l, e), style: small),
                  if (data['executable'] != null)
                    SelectableText(
                      [
                        data['executable'],
                        ...?data['arguments'] as List?,
                      ].join(' '),
                      style: small.copyWith(fontFamily: 'monospace'),
                    ),
                  for (final k in ['detail', 'destination', 'schedule'])
                    if (data[k] != null) Text(data[k].toString(), style: small),
                ],
              ),
            ),
            SelectableText(
              command,
              style: small.copyWith(fontFamily: 'monospace'),
            ),
            ToolApprovalActions(
              request: pending,
              conversationId: widget.conversationId,
            ),
          ] else ...[
            if (facts.isNotEmpty)
              Text(
                (expanded ? facts : facts.take(3)).join('\n'),
                maxLines: expanded ? null : 3,
                overflow: expanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: small.copyWith(
                  decoration: gone ? TextDecoration.lineThrough : null,
                ),
              ),
            if (!expanded && facts.length > 3)
              Text(
                l.appControlMoreDetails(facts.length - 3),
                style: small.copyWith(color: fg.muted),
              ),
            if (data['fillKey'] case final String id when !gone)
              TextButton(
                onPressed: () => openAppControlPage(
                  context,
                  'providers',
                  providerId: id,
                  providerName: data['target'],
                ),
                child: Text(l.appControlFillKey),
              ),
            if (expanded ||
                failed ||
                p.inputStreaming && command.isNotEmpty) ...[
              if (command.isNotEmpty)
                SelectableText(
                  command,
                  style: small.copyWith(fontFamily: 'monospace'),
                ),
              if (p.content?.isNotEmpty == true)
                SelectableText(p.content!, style: small),
            ],
          ],
        ],
      ),
    );
  }
}
