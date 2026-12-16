part of 'assistant_settings_edit_page.dart';

class _DelegationTab extends StatefulWidget {
  const _DelegationTab({required this.assistantId});
  final String assistantId;
  @override
  State<_DelegationTab> createState() => _DelegationTabState();
}

class _DelegationTabState extends State<_DelegationTab> {
  final _description = TextEditingController();
  String? _owner;
  bool _generating = false;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _generate(Assistant a, SubagentDescriptionModel model) async {
    setState(() => _generating = true);
    final settings = context.read<SettingsProvider>();
    final locale = Localizations.localeOf(context).toLanguageTag();
    final before = _description.text;
    try {
      final result = await ChatApiService.generateText(
        config: settings.getProviderConfig(model.provider),
        modelId: model.id,
        attribution: UsageAttribution(UsagePurpose.subagent, assistantId: a.id),
        prompt:
            'In $locale, write one short sentence naming the tasks this assistant is best for. Keep it concise enough for a picker subtitle. '
            'Use at most 300 characters. Output only the description.\n\n${a.systemPrompt}',
        skipImageParsing: true,
      );
      if (!mounted ||
          widget.assistantId != a.id ||
          _description.text != before) {
        return;
      }
      final provider = context.read<AssistantProvider>();
      final current = provider.getById(a.id);
      if (current == null || current.systemPrompt != a.systemPrompt) return;
      final text = result.trim().characters.take(300).toString();
      _description.text = text;
      await provider.updateAssistant(
        current.copyWith(subagentDescription: text),
      );
    } catch (e) {
      if (mounted) {
        showAppSnackBar(
          context,
          message: e.toString(),
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AssistantProvider>();
    final a = provider.getById(widget.assistantId);
    if (a == null) return const SizedBox.shrink();
    if (_owner != a.id) {
      _owner = a.id;
      _description.text = a.subagentDescription;
    }
    final settings = context.watch<SettingsProvider>();
    final l = AppLocalizations.of(context)!;
    final model = resolveChatModel(settings, assistant: a);
    final choices = a.delegationEnabled
        ? Delegation.modelChoices(settings).values
        : const <SubagentModel>[];
    final assistants = provider.assistants;
    final eligible = Delegation.eligibleAssistants(a, assistants);
    final cs = Theme.of(context).colorScheme;
    final side = PlatformUtils.isDesktopTarget ? 20.0 : 16.0;
    const inset = EdgeInsets.symmetric(horizontal: 16, vertical: 8);
    const divider = IosRowDivider(indent: 16);
    return ListView(
      padding: EdgeInsets.fromLTRB(side, 14, side, 20),
      children: [
        SectionCard(
          padding: EdgeInsets.zero,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IosSwitchRow(
              icon: LucideIcons.gitBranch,
              label: l.subagentEnable,
              subtitle: l.subagentEnableHelp,
              value: a.delegationEnabled,
              focusable: true,
              padding: inset,
              onChanged: (v) =>
                  provider.updateAssistant(a.copyWith(delegationEnabled: v)),
            ),
          ],
        ),
        if (a.delegationEnabled) ...[
          IosSectionHeader(text: l.subagentRoster),
          SectionCard(
            padding: EdgeInsets.zero,
            children: [
              _rosterRow(
                leading: const GeneralSubagentAvatar(),
                label: l.subagentGeneral,
                subtitle: l.subagentGeneralHelp,
                selected: a.generalSubagentEnabled,
                onTap: () => _toggle(a, null, provider),
              ),
              for (final target in eligible) ...[
                const IosRowDivider(indent: 60),
                _rosterRow(
                  leading: AssistantAvatar(assistant: target),
                  label: target.name,
                  subtitle: target.subagentDescription,
                  selected: a.delegateAssistantIds.contains(target.id),
                  onTap: () => _toggle(a, target.id, provider),
                ),
              ],
            ],
          ),
          if (Delegation.roster(a, assistants).isEmpty)
            IosSectionFooter(text: l.subagentRosterEmpty),
          IosSectionHeader(text: l.subagentRunSettings),
          SectionCard(
            padding: EdgeInsets.zero,
            children: [
              IosNavRow(
                label: l.subagentConcurrency,
                padding: inset,
                trailing: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.appColors.surfaceCardFill,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: context.appColors.hairline,
                      width: .6,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IosIconButton(
                        icon: LucideIcons.minus,
                        size: 14,
                        minSize: PlatformUtils.isMobileTarget ? 40 : 30,
                        enabled: settings.subagentConcurrency > 1,
                        onTap: () => settings.setSubagentConcurrency(
                          settings.subagentConcurrency - 1,
                        ),
                        tooltip: l.genuiDecrease(l.subagentConcurrency),
                      ),
                      SizedBox(
                        width: 22,
                        child: Text(
                          '${settings.subagentConcurrency}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: AppFontWeights.medium,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      IosIconButton(
                        icon: LucideIcons.plus,
                        size: 14,
                        minSize: PlatformUtils.isMobileTarget ? 40 : 30,
                        enabled: settings.subagentConcurrency < 8,
                        onTap: () => settings.setSubagentConcurrency(
                          settings.subagentConcurrency + 1,
                        ),
                        tooltip: l.genuiIncrease(l.subagentConcurrency),
                      ),
                    ],
                  ),
                ),
              ),
              divider,
              ContextNumberSetting(
                label: l.subagentRounds,
                value: settings.subagentMaxRequests,
                min: 1,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                onChanged: (v) => settings.setSubagentMaxRequests(v!.toInt()),
              ),
              divider,
              IosNavRow(
                label: l.subagentModelChoices,
                labelMaxLines: null,
                detailText: l.subagentModelChoicesCount(choices.length),
                focusable: true,
                onTap: () async {
                  final models = await showChatModelMultiSelector(
                    context,
                    title: l.subagentModelChoices,
                    help: l.subagentModelChoicesHelp,
                    initial: choices,
                    limit: SettingsProvider.maxSubagentModels,
                  );
                  if (models != null && context.mounted) {
                    await settings.setSubagentModels(models);
                  }
                },
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              if (PlatformUtils.isDesktopTarget) ...[
                divider,
                IosSwitchRow(
                  label: l.backgroundNotifications,
                  subtitle: l.subagentNotificationHelp,
                  padding: inset,
                  focusable: true,
                  value: settings.mobileBackground.notificationsEnabled,
                  onChanged: (enabled) async {
                    if (enabled &&
                        !await NotificationService.requestDesktopCompletionPermission()) {
                      if (context.mounted) {
                        showAppSnackBar(
                          context,
                          message: l.backgroundPermissionDenied,
                          type: NotificationType.warning,
                        );
                      }
                      return;
                    }
                    await settings.setMobileBackground(
                      settings.mobileBackground.copyWith(
                        notificationsEnabled: enabled,
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
          IosSectionFooter(text: l.subagentRoundsHelp),
        ],
        IosSectionHeader(text: l.subagentRole),
        SectionCard(
          padding: EdgeInsets.zero,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IosSwitchRow(
              icon: LucideIcons.userRoundCheck,
              label: l.subagentEligible,
              subtitle: l.subagentEligibleHelp,
              value: a.availableAsSubagent,
              padding: inset,
              focusable: true,
              onChanged: (v) =>
                  provider.updateAssistant(a.copyWith(availableAsSubagent: v)),
            ),
          ],
        ),
        if (a.availableAsSubagent) ...[
          IosSectionHeader(text: l.subagentDescription),
          SectionCard(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                label: l.subagentDescription,
                child: PlainTextInput(
                  controller: _description,
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 2,
                  maxLines: 4,
                  placeholder: l.subagentDescriptionHint,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: cs.onSurface,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  inputFormatters: [LengthLimitingTextInputFormatter(300)],
                  onChanged: (v) => provider.updateAssistant(
                    (provider.getById(a.id) ?? a).copyWith(
                      subagentDescription: v,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: CreationAction(
                        small: true,
                        tone: CreationActionTone.tonal,
                        horizontalPadding: 9,
                        minHeight: 32,
                        icon: _generating
                            ? const CreationSpinner(radius: 6)
                            : const Icon(LucideIcons.penLine, size: 13),
                        onPressed:
                            _generating ||
                                a.systemPrompt.trim().isEmpty ||
                                model.providerKey == null ||
                                model.modelId == null
                            ? null
                            : () => _generate(a, (
                                provider: model.providerKey!,
                                id: model.modelId!,
                              )),
                        child: Text(
                          l.subagentGenerate,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _description,
                    builder: (_, value, _) => Text(
                      '${value.text.characters.length} / 300',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          IosSectionFooter(text: l.subagentDescriptionHelp),
        ],
      ],
    );
  }

  Widget _rosterRow({
    required Widget leading,
    required String label,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) => IosNavRow(
    leading: leading,
    label: label,
    subtitleMaxLines: 2,
    subtitle: subtitle.isEmpty ? null : subtitle,
    labelWeight: AppFontWeights.medium,
    focusable: true,
    padding: const EdgeInsets.fromLTRB(12, 6, 16, 6),
    onTap: onTap,
    trailing: IosCheckbox(
      value: selected,
      size: 19,
      hitTestSize: 28,
      semanticLabel: label,
      onChanged: (_) => onTap(),
    ),
  );

  void _toggle(Assistant a, String? id, AssistantProvider provider) {
    final current = provider.getById(a.id);
    if (current == null) return;
    if (id == null) {
      provider.updateAssistant(
        current.copyWith(
          generalSubagentEnabled: !current.generalSubagentEnabled,
        ),
      );
      return;
    }
    final ids = current.delegateAssistantIds.toSet();
    if (!ids.remove(id)) ids.add(id);
    provider.updateAssistant(
      current.copyWith(delegateAssistantIds: ids.toList()),
    );
  }
}

typedef SubagentDescriptionModel = ({String provider, String id});
