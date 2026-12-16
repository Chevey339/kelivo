part of 'assistant_settings_edit_page.dart';

class _PromptTab extends StatefulWidget {
  _PromptTab({required this.assistantId}) : super(key: ValueKey(assistantId));
  final String assistantId;

  @override
  State<_PromptTab> createState() => _PromptTabState();
}

class _PromptTabState extends State<_PromptTab> {
  late final AssistantPromptEditSession _session;
  SystemPromptDraft get _prompt => _session.draft;
  late final AssistantProvider _assistants;
  bool _importing = false;
  late final TextEditingController _tmplCtrl;
  late final FocusNode _sysFocus;
  late final FocusNode _tmplFocus;
  late final TextEditingController _presetCtrl;
  bool _showPresetInput = false;
  String _presetRole = 'user';
  final GlobalKey _presetHeaderKey = GlobalKey(debugLabel: 'presetHeader');

  @override
  void initState() {
    super.initState();
    _assistants = context.read<AssistantProvider>();
    final a = _assistants.getById(widget.assistantId)!;
    _session = AssistantPromptEditSession.open(_assistants, a.id);
    _tmplCtrl = TextEditingController(text: a.messageTemplate);
    _sysFocus = FocusNode(debugLabel: 'systemPromptFocus');
    _tmplFocus = FocusNode(debugLabel: 'messageTemplateFocus');
    _presetCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _session.close();
    _tmplCtrl.dispose();
    _sysFocus.dispose();
    _tmplFocus.dispose();
    _presetCtrl.dispose();
    super.dispose();
  }

  void _insertAtCursor(TextEditingController controller, String toInsert) {
    final text = controller.text;
    final sel = controller.selection;
    final start = (sel.start >= 0 && sel.start <= text.length)
        ? sel.start
        : text.length;
    final end = (sel.end >= 0 && sel.end <= text.length && sel.end >= start)
        ? sel.end
        : start;
    final nextText = text.replaceRange(start, end, toInsert);
    controller.value = controller.value.copyWith(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + toInsert.length),
      composing: TextRange.empty,
    );
  }

  void _showSaveError() {
    if (mounted) {
      showAppSnackBar(
        context,
        message: AppLocalizations.of(
          context,
        )!.modelDetailSheetSaveFailedMessage,
        type: NotificationType.error,
      );
    }
  }

  void _onPromptEdited() => _session.edited(_showSaveError);

  Future<void> _importSystemPrompt() async {
    if (_importing) return;
    final l10n = AppLocalizations.of(context)!;
    final revision = _session.revision;
    setState(() => _importing = true);
    try {
      final res = await FilePicker.platform.pickFiles(
        withData: false,
        withReadStream: kIsWeb,
      );
      if (!mounted || res == null || res.files.isEmpty) return;
      final content = await readSystemPromptFile(res.files.single);
      if (!mounted || revision != _session.revision) return;
      if (content == null) {
        showAppSnackBar(
          context,
          message: l10n.assistantEditSystemPromptImportEmpty,
          type: NotificationType.error,
        );
        return;
      }
      final saving = _session.replace(content);
      final importedRevision = _session.revision;
      await saving;
      if (!mounted || _session.revision != importedRevision) return;
      showAppSnackBar(
        context,
        message: l10n.assistantEditSystemPromptImportSuccess,
        type: NotificationType.success,
      );
      _sysFocus.requestFocus();
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: e is AttachmentReadError
            ? (e.problem == AttachmentProblem.notText
                  ? l10n.attachmentNotText(e.name)
                  : l10n.attachmentEncodingUnrecognizedShort)
            : l10n.assistantEditSystemPromptImportFailed,
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _showSystemPromptMobileSheet(
    String initial,
    Future<void> Function(SystemPromptDraft) save,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: context.overlaySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _ExpandedSystemPromptEditor(
        initial: initial,
        save: save,
        desktop: false,
      ),
    );
  }

  Future<void> _showSystemPromptDesktopDialog(
    String initial,
    Future<void> Function(SystemPromptDraft) save,
  ) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'system-prompt-editor',
      barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.12),
      pageBuilder: (ctx, _, __) {
        return _ExpandedSystemPromptEditor(
          initial: initial,
          save: save,
          desktop: true,
        );
      },
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.98, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  Future<void> _openSystemPromptEditor() async {
    final platform = Theme.of(context).platform;
    final bool isDesktop =
        kIsWeb ||
        platform == TargetPlatform.macOS ||
        platform == TargetPlatform.linux ||
        platform == TargetPlatform.windows;
    final revision = _session.revision;
    final initial = await _prompt.snapshot();
    if (!mounted || revision != _session.revision) return;
    var expectedRevision = revision;
    Future<void> save(SystemPromptDraft working) async {
      if (!mounted || _session.revision != expectedRevision) {
        throw StateError(
          'The prompt changed while the expanded editor was open',
        );
      }
      final saving = _session.saveReplacement(working.snapshot());
      expectedRevision = _session.revision;
      await saving;
      if (_session.revision != expectedRevision) {
        throw StateError('The prompt changed before the save completed');
      }
    }

    if (isDesktop) {
      await _showSystemPromptDesktopDialog(initial, save);
    } else {
      await _showSystemPromptMobileSheet(initial, save);
    }
  }

  Future<void> _onAppendCurrentTimeChanged(bool enabled) async {
    if (enabled) {
      final hits = await AssistantPromptEditSession.detectTimeVariables(
        await _prompt.snapshot(),
      );
      if (!mounted) return;
      if (hits.isNotEmpty) {
        final keep = await _showTimeVarEnableDialog(context, hits);
        if (!mounted) return;
        if (keep != true) {
          if (keep == false) {
            Future.microtask(() => _sysFocus.requestFocus());
          }
          return;
        }
      }
    }
    final current = _assistants.getById(widget.assistantId);
    if (current != null) {
      await _assistants.updateAssistant(
        current.copyWith(appendCurrentTimeToUserMessage: enabled),
      );
    }
  }

  Future<bool?> _showTimeVarEnableDialog(
    BuildContext context,
    List<String> hits,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final variables = hits.join(', ');
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.assistantEditPromptTimeVarDialogTitle),
        content: Text(l10n.assistantEditPromptTimeVarDialogBody(variables)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.assistantEditPromptTimeVarDialogRemove),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              l10n.assistantEditPromptTimeVarDialogKeep,
              style: TextStyle(color: cs.primary),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAppendCurrentTimeInfoDialog(
    BuildContext context,
    Assistant assistant,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final example = MemoryPrompts.formatCurrentTimeTag(
      DateTime(2026, 8, 8, 14, 30, 5),
      useIso8601: assistant.useIso8601TimeFormat,
    );
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.assistantEditPromptAppendTimeInfoTitle),
        content: Text(l10n.assistantEditPromptAppendTimeInfoBody(example)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.assistantEditPromptAppendTimeInfoClose),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final ap = context.watch<AssistantProvider>();
    final a = ap.getById(widget.assistantId)!;

    // Sample preview for message template
    final now = DateTime.now();
    // final ts = zh
    //     ? DateFormat('yyyy年M月d日 a h:mm:ss', 'zh').format(now)
    //     : DateFormat('yyyy-MM-dd HH:mm:ss').format(now);
    final sampleMsg = l10n.assistantEditSampleMessage;
    final sampleReply = l10n.assistantEditSampleReply;

    String processed(String tpl) {
      final t = (tpl.trim().isEmpty ? '{{ message }}' : tpl);
      return PromptTransformer.applyMessageTemplate(
        t,
        role: 'user',
        message: sampleMsg,
        now: now,
      );
    }

    // System Prompt Card (no border, iOS style)
    final sysCard = Container(
      decoration: BoxDecoration(
        color: context.appColors.surfaceCard,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.assistantEditSystemPromptTitle,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: AppFontWeights.emphasis,
                    ),
                  ),
                ),
                IosIconButton(
                  icon: Lucide.Maximize2,
                  size: 20,
                  padding: const EdgeInsets.all(8),
                  minSize: 38,
                  color: cs.primary,
                  enabled: !_importing,
                  onTap: _openSystemPromptEditor,
                  semanticLabel: l10n.assistantEditSystemPromptTitle,
                ),
                const SizedBox(width: 4),
                if (_importing)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  _IosButton(
                    label: l10n.assistantEditSystemPromptImportButton,
                    icon: Lucide.FolderOpen,
                    dense: true,
                    neutral: false,
                    onTap: _importSystemPrompt,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SystemPromptEditor(
              draft: _prompt,
              focusNode: _sysFocus,
              onChanged: _onPromptEdited,
              decoration: InputDecoration(
                hintText: l10n.assistantEditSystemPromptHint,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: cs.primary.withValues(alpha: 0.5),
                  ),
                ),
                contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.assistantEditAvailableVariables,
              style: TextStyle(
                fontSize: 12,
                fontWeight: AppFontWeights.semibold,
              ),
            ),
            const SizedBox(height: 4),
            _VarExplainList(
              items: [
                (l10n.assistantEditVariableDate, '{cur_date}'),
                (l10n.assistantEditVariableTime, '{cur_time}'),
                (l10n.assistantEditVariableDatetime, '{cur_datetime}'),
                (l10n.assistantEditVariableModelId, '{model_id}'),
                (l10n.assistantEditVariableModelName, '{model_name}'),
                (l10n.assistantEditVariableLocale, '{locale}'),
                (l10n.assistantEditVariableTimezone, '{timezone}'),
                (l10n.assistantEditVariableSystemVersion, '{system_version}'),
                (l10n.assistantEditVariableDeviceInfo, '{device_info}'),
                (l10n.assistantEditVariableBatteryLevel, '{battery_level}'),
                (l10n.assistantEditVariableNickname, '{nickname}'),
                (l10n.assistantEditVariableAssistantName, '{assistant_name}'),
              ],
              cacheWarningVars: const {
                '{cur_date}',
                '{cur_time}',
                '{cur_datetime}',
              },
              cacheWarningTooltip: l10n.assistantEditPromptTimeVarWarning,
              onTapVar: (v) {
                _prompt.insert(v);
                _onPromptEdited();
                // Restore focus to the input to keep cursor active
                Future.microtask(() => _sysFocus.requestFocus());
              },
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: ValueListenableBuilder<Future<List<String>>>(
                valueListenable: _session.timeVariables,
                builder: (context, variables, _) => FutureBuilder<List<String>>(
                  future: variables,
                  builder: (context, snapshot) =>
                      (snapshot.data?.isEmpty ?? true)
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Material(
                            color: cs.errorContainer.withValues(alpha: 0.30),
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Lucide.TriangleAlert,
                                    size: 18,
                                    color: cs.error,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      l10n.assistantEditPromptTimeVarWarning,
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 1.35,
                                        color: cs.onSurface.withValues(
                                          alpha: 0.8,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final appendTimeCard = SectionCard(
      children: [
        _AppendCurrentTimeRow(
          value: a.appendCurrentTimeToUserMessage,
          onChanged: _onAppendCurrentTimeChanged,
          onInfoTap: () => _showAppendCurrentTimeInfoDialog(context, a),
        ),
        if (a.appendCurrentTimeToUserMessage) ...[
          _iosDivider(context),
          _iosSwitchRow(
            context,
            icon: Lucide.clock,
            label: l10n.assistantEditPromptIso8601Title,
            subtitle: l10n.assistantEditPromptIso8601Subtitle,
            value: a.useIso8601TimeFormat,
            onChanged: (value) => context
                .read<AssistantProvider>()
                .updateAssistant(a.copyWith(useIso8601TimeFormat: value)),
          ),
        ],
      ],
    );

    // Template Card with preview (no border, iOS style)
    final tmplCard = Container(
      decoration: BoxDecoration(
        color: context.appColors.surfaceCard,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.assistantEditMessageTemplateTitle,
              style: TextStyle(
                fontSize: 15,
                fontWeight: AppFontWeights.emphasis,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _tmplCtrl,
              textCapitalization: TextCapitalization.sentences,
              focusNode: _tmplFocus,
              maxLines: 4,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              enableInteractiveSelection: true,
              onChanged: (v) => context
                  .read<AssistantProvider>()
                  .updateAssistant(a.copyWith(messageTemplate: v)),
              decoration: InputDecoration(
                hintText: '{{ message }}',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: cs.primary.withValues(alpha: 0.5),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.assistantEditAvailableVariables,
              style: TextStyle(
                fontSize: 12,
                fontWeight: AppFontWeights.semibold,
              ),
            ),
            const SizedBox(height: 4),
            _VarExplainList(
              items: [
                (l10n.assistantEditVariableRole, '{{ role }}'),
                (l10n.assistantEditVariableMessage, '{{ message }}'),
                (l10n.assistantEditVariableTime, '{{ time }}'),
                (l10n.assistantEditVariableDate, '{{ date }}'),
              ],
              onTapVar: (v) {
                _insertAtCursor(_tmplCtrl, v);
                context.read<AssistantProvider>().updateAssistant(
                  a.copyWith(messageTemplate: _tmplCtrl.text),
                );
                // Restore focus to the input to keep cursor active
                Future.microtask(() => _tmplFocus.requestFocus());
              },
            ),

            const SizedBox(height: 12),
            Text(
              l10n.assistantEditPreviewTitle,
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 6),
            // Use real chat message widgets for preview (consistent styling)
            const SizedBox(height: 6),
            Builder(
              builder: (context) {
                final userMsg = ChatMessage(
                  role: 'user',
                  content: processed(_tmplCtrl.text),
                  conversationId: 'preview',
                );
                final botMsg = ChatMessage(
                  role: 'assistant',
                  content: sampleReply,
                  conversationId: 'preview',
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ChatMessageWidget(
                      message: userMsg,
                      showModelIcon: false,
                      showTokenStats: false,
                    ),
                    ChatMessageWidget(
                      message: botMsg,
                      showModelIcon: false,
                      showTokenStats: false,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );

    // Preset conversation card
    Widget presetCard() {
      final a = ap.getById(widget.assistantId)!;
      final items = a.presetMessages;
      final isDesktop =
          Theme.of(context).platform == TargetPlatform.macOS ||
          Theme.of(context).platform == TargetPlatform.linux ||
          Theme.of(context).platform == TargetPlatform.windows;

      Widget dragWrapper({required int index, required Widget child}) {
        return isDesktop
            ? ReorderableDragStartListener(index: index, child: child)
            : ReorderableDelayedDragStartListener(index: index, child: child);
      }

      Widget headerButtons() {
        Widget makeButtons() => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _HoverPillButton(
              icon: Lucide.User,
              color: cs.primary,
              label: l10n.assistantEditPresetAddUser,
              onTap: () {
                setState(() {
                  _presetRole = 'user';
                  _presetCtrl.text = '';
                  _showPresetInput = true;
                });
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  final ctx = _presetHeaderKey.currentContext;
                  if (ctx != null) {
                    Scrollable.ensureVisible(
                      ctx,
                      alignment: 0.0,
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                    );
                  }
                });
              },
            ),
            _HoverPillButton(
              icon: Lucide.Bot,
              color: cs.secondary,
              label: l10n.assistantEditPresetAddAssistant,
              onTap: () {
                setState(() {
                  _presetRole = 'assistant';
                  _presetCtrl.text = '';
                  _showPresetInput = true;
                });
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  final ctx = _presetHeaderKey.currentContext;
                  if (ctx != null) {
                    Scrollable.ensureVisible(
                      ctx,
                      alignment: 0.0,
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                    );
                  }
                });
              },
            ),
          ],
        );

        return Container(
          key: _presetHeaderKey,
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              final textScale = MediaQuery.textScalerOf(ctx).scale(1);
              final narrow = constraints.maxWidth < 420 || textScale > 1.15;
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.assistantEditPresetTitle,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: AppFontWeights.emphasis,
                      ),
                    ),
                    const SizedBox(height: 8),
                    makeButtons(),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.assistantEditPresetTitle,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: AppFontWeights.emphasis,
                      ),
                    ),
                  ),
                  makeButtons(),
                ],
              );
            },
          ),
        );
      }

      final baseBg = context.appColors.surfaceCard;

      return Container(
        decoration: BoxDecoration(
          color: baseBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              headerButtons(),
              const SizedBox(height: 10),

              if (items.isEmpty)
                Text(
                  l10n.assistantEditPresetEmpty,
                  style: TextStyle(
                    color: cs.onSurface.withValues(alpha: 0.6),
                    fontSize: 12,
                  ),
                ),

              if (items.isNotEmpty)
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  proxyDecorator: (child, index, anim) {
                    // No extra elevation/shadow while dragging; keep rounded clip only
                    return AnimatedBuilder(
                      animation: anim,
                      builder: (_, __) => ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: child,
                      ),
                    );
                  },
                  itemCount: items.length,
                  onReorderItem: (oldIndex, newIndex) async {
                    final list = List<PresetMessage>.of(a.presetMessages);
                    final item = list.removeAt(oldIndex);
                    list.insert(newIndex, item);
                    await context.read<AssistantProvider>().updateAssistant(
                      a.copyWith(presetMessages: list),
                    );
                  },
                  itemBuilder: (ctx, i) {
                    final m = items[i];
                    final card = _PresetMessageCard(
                      role: m.role,
                      content: m.content,
                      onEdit: () async => _showEditPresetDialog(context, a, m),
                      onDelete: () async {
                        final list = List<PresetMessage>.of(a.presetMessages);
                        list.removeWhere((e) => e.id == m.id);
                        await context.read<AssistantProvider>().updateAssistant(
                          a.copyWith(presetMessages: list),
                        );
                      },
                    );
                    return KeyedSubtree(
                      key: ValueKey(m.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: dragWrapper(index: i, child: card),
                      ),
                    );
                  },
                ),

              // Input area at the bottom
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: !_showPresetInput
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: _presetCtrl,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                minLines: 1,
                                maxLines: 6,
                                decoration: InputDecoration(
                                  hintText: _presetRole == 'assistant'
                                      ? l10n.assistantEditPresetInputHintAssistant
                                      : l10n.assistantEditPresetInputHintUser,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: cs.outlineVariant.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: cs.primary.withValues(alpha: 0.5),
                                    ),
                                  ),
                                  contentPadding: const EdgeInsets.fromLTRB(
                                    12,
                                    10,
                                    12,
                                    10,
                                  ),
                                ),
                                autofocus: false,
                                onSubmitted: (_) async {
                                  final text = _presetCtrl.text.trim();
                                  if (text.isEmpty) return;
                                  final list = List<PresetMessage>.of(
                                    a.presetMessages,
                                  );
                                  list.add(
                                    PresetMessage(
                                      role: _presetRole,
                                      content: text,
                                    ),
                                  );
                                  await context
                                      .read<AssistantProvider>()
                                      .updateAssistant(
                                        a.copyWith(presetMessages: list),
                                      );
                                  if (!mounted) return;
                                  setState(() {
                                    _showPresetInput = false;
                                    _presetCtrl.clear();
                                  });
                                },
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  _IosButton(
                                    label: l10n.assistantEditEmojiDialogCancel,
                                    onTap: () {
                                      setState(() {
                                        _showPresetInput = false;
                                        _presetCtrl.clear();
                                      });
                                    },
                                    filled: false,
                                    neutral: true,
                                    dense: true,
                                  ),
                                  const SizedBox(width: 8),
                                  _IosButton(
                                    label: l10n.assistantEditEmojiDialogSave,
                                    onTap: () async {
                                      final text = _presetCtrl.text.trim();
                                      if (text.isEmpty) return;
                                      final list = List<PresetMessage>.of(
                                        a.presetMessages,
                                      );
                                      list.add(
                                        PresetMessage(
                                          role: _presetRole,
                                          content: text,
                                        ),
                                      );
                                      await context
                                          .read<AssistantProvider>()
                                          .updateAssistant(
                                            a.copyWith(presetMessages: list),
                                          );
                                      if (!mounted) return;
                                      setState(() {
                                        _showPresetInput = false;
                                        _presetCtrl.clear();
                                      });
                                    },
                                    filled: true,
                                    neutral: false,
                                    dense: true,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      children: [
        sysCard,
        const SizedBox(height: 12),
        SectionCard(
          dividers: true,
          children: [
            _ConversationPromptOption(
              icon: Lucide.FileText,
              title: l10n.assistantConversationSystemPromptTitle,
              subtitle: l10n.assistantConversationSystemPromptHint,
              value: a.allowConversationSystemPrompt,
              onChanged: (value) => ap.updateAssistant(
                a.copyWith(allowConversationSystemPrompt: value),
              ),
            ),
            _ConversationPromptOption(
              icon: Lucide.Layers,
              title: l10n.assistantConversationInjectionTitle,
              subtitle: l10n.assistantConversationInjectionHint,
              value: a.allowConversationPromptInjection,
              onChanged: (value) => ap.updateAssistant(
                a.copyWith(allowConversationPromptInjection: value),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        appendTimeCard,
        const SizedBox(height: 12),
        tmplCard,
        const SizedBox(height: 12),
        presetCard(),
      ],
    );
  }
}

class _AppendCurrentTimeRow extends StatelessWidget {
  const _AppendCurrentTimeRow({
    required this.value,
    required this.onChanged,
    required this.onInfoTap,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final VoidCallback onInfoTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: _TactileRow(
              onTap: () => onChanged(!value),
              builder: (pressed) {
                final baseColor = cs.onSurface.withValues(alpha: 0.9);
                return _AnimatedPressColor(
                  pressed: pressed,
                  base: baseColor,
                  builder: (color) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 36,
                          child: Icon(
                            Lucide.clock,
                            size: 20,
                            color: value ? cs.primary : color,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.assistantEditPromptAppendTimeTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: color,
                                  fontWeight: AppFontWeights.semibold,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                l10n.assistantEditPromptAppendTimeSubtitle,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.25,
                                  color: cs.onSurface.withValues(alpha: 0.62),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          IosIconButton(
            icon: Lucide.BadgeInfo,
            size: 16,
            padding: const EdgeInsets.all(6),
            minSize: 32,
            color: cs.onSurface.withValues(alpha: 0.55),
            semanticLabel: l10n.assistantEditPromptAppendTimeInfoTitle,
            onTap: onInfoTap,
          ),
          const SizedBox(width: 4),
          IosSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _PresetMessageCard extends StatefulWidget {
  const _PresetMessageCard({
    required this.role,
    required this.content,
    required this.onEdit,
    required this.onDelete,
  });
  final String role; // 'user' | 'assistant'
  final String content;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  @override
  State<_PresetMessageCard> createState() => _PresetMessageCardState();
}

class _PresetMessageCardState extends State<_PresetMessageCard> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseBg = context.appColors.surfaceCard;
    final borderColor = _hover
        ? cs.primary.withValues(alpha: isDark ? 0.35 : 0.45)
        : cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.08);
    final icon = widget.role == 'assistant' ? Lucide.Bot : Lucide.User;
    final badgeColor = widget.role == 'assistant' ? cs.secondary : cs.primary;

    final card = Container(
      decoration: BoxDecoration(
        color: baseBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      padding: const EdgeInsets.all(14),
      constraints: const BoxConstraints(minHeight: 64),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: badgeColor),
          const SizedBox(width: 10),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.content,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  color: cs.onSurface.withValues(alpha: 0.9),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _HoverIconButton(icon: Lucide.Settings2, onTap: widget.onEdit),
          const SizedBox(width: 4),
          _HoverIconButton(icon: Lucide.Trash2, onTap: widget.onDelete),
        ],
      ),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: card,
    );
  }
}

class _HoverIconButton extends StatefulWidget {
  const _HoverIconButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  State<_HoverIconButton> createState() => _HoverIconButtonState();
}

class _HoverIconButtonState extends State<_HoverIconButton> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: _hover
                ? cs.primary.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            widget.icon,
            size: 16,
            color: _hover ? cs.primary : cs.onSurface.withValues(alpha: 0.9),
          ),
        ),
      ),
    );
  }
}

class _HoverTextButton extends StatefulWidget {
  const _HoverTextButton({
    required this.label,
    required this.onTap,
    this.color,
    this.dense = false,
    this.enableHover = true,
  });

  final String label;
  final VoidCallback onTap;
  final Color? color;
  final bool dense;
  final bool enableHover;

  @override
  State<_HoverTextButton> createState() => _HoverTextButtonState();
}

class _HoverTextButtonState extends State<_HoverTextButton> {
  bool _hover = false;
  bool _press = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color textColor = _press
        ? (widget.color ?? cs.primary).withValues(alpha: 0.8)
        : (widget.color ?? cs.primary);
    final EdgeInsets padding = widget.dense
        ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 12, vertical: 10);
    final Color bg = (_hover || _press)
        ? cs.onSurface.withValues(
            alpha: isDark ? (_press ? 0.12 : 0.08) : (_press ? 0.08 : 0.06),
          )
        : Colors.transparent;

    return MouseRegion(
      onEnter: widget.enableHover ? (_) => setState(() => _hover = true) : null,
      onExit: widget.enableHover ? (_) => setState(() => _hover = false) : null,
      cursor: widget.enableHover ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _press = true),
        onTapUp: (_) => setState(() => _press = false),
        onTapCancel: () => setState(() => _press = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          padding: padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: textColor,
              fontWeight: AppFontWeights.emphasis,
              fontSize: 13.5,
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpandedSystemPromptEditor extends StatefulWidget {
  const _ExpandedSystemPromptEditor({
    required this.initial,
    required this.save,
    required this.desktop,
  });
  final String initial;
  final Future<void> Function(SystemPromptDraft) save;
  final bool desktop;
  @override
  State<_ExpandedSystemPromptEditor> createState() =>
      _ExpandedSystemPromptEditorState();
}

class _ExpandedSystemPromptEditorState
    extends State<_ExpandedSystemPromptEditor> {
  late final _controller = SystemPromptDraft(widget.initial);
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await widget.save(_controller);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackBar(
        context,
        message: AppLocalizations.of(
          context,
        )!.modelDetailSheetSaveFailedMessage,
        type: NotificationType.error,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: GestureDetector(
      // The sheet's outer drag dismisses its route directly. Own the drag
      // only while saving, when back and the editor controls are also locked.
      onVerticalDragStart: _saving && !widget.desktop ? (_) {} : null,
      behavior: HitTestBehavior.opaque,
      child: AbsorbPointer(
        absorbing: _saving,
        child: widget.desktop ? _desktop(context) : _mobile(context),
      ),
    ),
  );

  Widget _saveButton(BuildContext context) {
    if (_saving) {
      return const Padding(
        padding: EdgeInsets.all(8),
        child: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return _HoverTextButton(
      label: AppLocalizations.of(context)!.assistantEditEmojiDialogSave,
      color: Theme.of(context).colorScheme.primary,
      onTap: _save,
      dense: true,
      enableHover: widget.desktop,
    );
  }

  Widget _mobile(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.96,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 10, 16, bottom + 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _HoverTextButton(
                  label: MaterialLocalizations.of(context).closeButtonLabel,
                  color: cs.onSurface,
                  onTap: () => Navigator.of(context).maybePop(),
                  dense: true,
                  enableHover: false,
                ),
                const Spacer(),
                _saveButton(context),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.appColors.surfaceFill,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.2),
                  ),
                ),
                child: SystemPromptEditor(
                  draft: _controller,
                  readOnly: _saving,
                  expanded: true,
                  decoration: InputDecoration(
                    hintText: l10n.assistantEditSystemPromptHint,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _desktop(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860, maxHeight: 660),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.overlaySurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: cs.outlineVariant.withValues(
                  alpha: isDark ? 0.22 : 0.18,
                ),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.assistantEditSystemPromptTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: AppFontWeights.emphasis,
                            ),
                          ),
                        ),
                        _HoverTextButton(
                          label: MaterialLocalizations.of(
                            context,
                          ).closeButtonLabel,
                          color: cs.onSurface,
                          onTap: () => Navigator.of(context).maybePop(),
                          dense: true,
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    thickness: 0.6,
                    color: cs.outlineVariant.withValues(alpha: 0.14),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.appColors.surfaceFill,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: cs.outlineVariant.withValues(alpha: 0.2),
                          ),
                        ),
                        child: SystemPromptEditor(
                          draft: _controller,
                          readOnly: _saving,
                          expanded: true,
                          decoration: InputDecoration(
                            hintText: l10n.assistantEditSystemPromptHint,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.fromLTRB(
                              14,
                              14,
                              14,
                              14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _saveButton(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HoverPillButton extends StatefulWidget {
  const _HoverPillButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  @override
  State<_HoverPillButton> createState() => _HoverPillButtonState();
}

class _HoverPillButtonState extends State<_HoverPillButton> {
  bool _hover = false;
  bool _press = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _press = true),
        onTapCancel: () => setState(() => _press = false),
        onTapUp: (_) => setState(() => _press = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: widget.color.withValues(
              alpha: _press
                  ? 0.18
                  : _hover
                  ? 0.14
                  : 0.10,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 14, color: widget.color),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  color: widget.color,
                  fontSize: 12,
                  fontWeight: AppFontWeights.emphasis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _showEditPresetDialog(
  BuildContext context,
  Assistant a,
  PresetMessage m,
) async {
  final l10n = AppLocalizations.of(context)!;
  final cs = Theme.of(context).colorScheme;
  final controller = TextEditingController(text: m.content);
  final platform = Theme.of(context).platform;
  final isDesktop =
      platform == TargetPlatform.macOS ||
      platform == TargetPlatform.linux ||
      platform == TargetPlatform.windows;
  Future<void> save() async {
    final text = controller.text.trim();
    if (text.isEmpty) return;
    final list = List<PresetMessage>.of(a.presetMessages);
    final idx = list.indexWhere((e) => e.id == m.id);
    if (idx != -1) {
      list[idx] = list[idx].copyWith(content: text);
    }
    await context.read<AssistantProvider>().updateAssistant(
      a.copyWith(presetMessages: list),
    );
  }

  if (isDesktop) {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        backgroundColor: context.overlaySurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.assistantEditPresetEditDialogTitle,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: AppFontWeights.emphasis,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: MaterialLocalizations.of(ctx).closeButtonTooltip,
                      icon: const Icon(Lucide.X, size: 18),
                      color: cs.onSurface,
                      onPressed: () => Navigator.of(ctx).maybePop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: controller,
                  minLines: 3,
                  maxLines: 8,
                  decoration: InputDecoration(
                    hintText: m.role == 'assistant'
                        ? l10n.assistantEditPresetInputHintAssistant
                        : l10n.assistantEditPresetInputHintUser,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: cs.primary.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _IosButton(
                      label: l10n.assistantEditEmojiDialogCancel,
                      onTap: () => Navigator.of(ctx).pop(),
                      filled: false,
                      neutral: true,
                      dense: true,
                    ),
                    const SizedBox(width: 8),
                    _IosButton(
                      label: l10n.assistantEditEmojiDialogSave,
                      onTap: () async {
                        await save();
                        if (context.mounted) Navigator.of(ctx).pop();
                      },
                      filled: true,
                      neutral: false,
                      dense: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.overlaySurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) {
      final bottom = MediaQuery.of(ctx).viewInsets.bottom;
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, bottom + 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Lucide.MessageSquare, size: 18, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.assistantEditPresetEditDialogTitle,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: AppFontWeights.emphasis,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                textCapitalization: TextCapitalization.sentences,
                minLines: 1,
                maxLines: 8,
                decoration: InputDecoration(
                  hintText: m.role == 'assistant'
                      ? l10n.assistantEditPresetInputHintAssistant
                      : l10n.assistantEditPresetInputHintUser,
                  filled: true,
                  fillColor: ctx.appColors.surfaceFill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: cs.outlineVariant.withValues(alpha: 0.2),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: cs.primary.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _IosButton(
                      label: l10n.assistantEditEmojiDialogCancel,
                      icon: Lucide.X,
                      onTap: () => Navigator.of(ctx).pop(),
                      filled: false,
                      neutral: true,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _IosButton(
                      label: l10n.assistantEditEmojiDialogSave,
                      icon: Lucide.Check,
                      onTap: () async {
                        await save();
                        if (context.mounted) Navigator.of(ctx).pop();
                      },
                      filled: true,
                      neutral: false,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _VarExplainList extends StatelessWidget {
  const _VarExplainList({
    required this.items,
    required this.onTapVar,
    this.cacheWarningVars = const <String>{},
    this.cacheWarningTooltip,
  });
  final List<(String, String)> items; // (label, var)
  final ValueChanged<String> onTapVar;
  final Set<String> cacheWarningVars;
  final String? cacheWarningTooltip;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        for (final it in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${it.$1}: ',
                style: TextStyle(
                  fontSize: 12,
                  color: cs.onSurface.withValues(alpha: 0.75),
                ),
              ),
              InkWell(
                onTap: () => onTapVar(it.$2),
                child: Text(
                  it.$2,
                  style: TextStyle(
                    color: cs.primary,
                    decoration: TextDecoration.underline,
                    fontSize: 12,
                    fontWeight: AppFontWeights.semibold,
                  ),
                ),
              ),
              if (cacheWarningVars.contains(it.$2)) ...[
                const SizedBox(width: 4),
                Tooltip(
                  message: cacheWarningTooltip ?? '',
                  child: Icon(Lucide.TriangleAlert, size: 14, color: cs.error),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

class _ConversationPromptOption extends StatelessWidget {
  const _ConversationPromptOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => IosCardPress(
    baseColor: Colors.transparent,
    borderRadius: BorderRadius.zero,
    pressedScale: 1,
    haptics: false,
    onTap: () => onChanged(!value),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: Row(
      children: [
        SizedBox(
          width: 36,
          child: Icon(
            icon,
            size: 20,
            color: value
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: AppFontWeights.semibold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.3,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        IosSwitch(value: value, onChanged: onChanged, semanticLabel: title),
      ],
    ),
  );
}
