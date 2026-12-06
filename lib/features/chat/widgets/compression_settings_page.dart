import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/carried_original.dart';
import '../../../core/models/compression_config.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_form_text_field.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/section_card.dart';
import 'compression_template_library.dart';
import 'compression_controls.dart';
import 'context_dialog.dart';

/// Blank input clears optional values. A cancelled dialog never changes a preference.
class CompressionNumberSetting extends StatelessWidget {
  const CompressionNumberSetting({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    this.max,
    this.allowEmpty = false,
    this.decimal = false,
    this.hint,
    required this.onChanged,
  });
  final String label;
  final num? value, max;
  final num min;
  final bool allowEmpty, decimal;
  final String? hint;
  final Future<void> Function(num?) onChanged;
  @override
  Widget build(BuildContext context) => IosNavRow(
    label: label,
    labelMaxLines: 2,
    detailText: value?.toString(),
    subtitle: value == null ? hint : null,
    onTap: () async {
      final result = await showDialog<({num? value})>(
        context: context,
        builder: (_) => _NumberEditor(setting: this),
      );
      if (result != null) await onChanged(result.value);
    },
  );
}

class _NumberEditor extends StatefulWidget {
  const _NumberEditor({required this.setting});
  final CompressionNumberSetting setting;
  @override
  State<_NumberEditor> createState() => _NumberEditorState();
}

class _NumberEditorState extends State<_NumberEditor> {
  late final controller = TextEditingController(
    text: widget.setting.value?.toString() ?? '',
  );
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.setting;
    final raw = controller.text.trim();
    final n = s.decimal ? num.tryParse(raw) : int.tryParse(raw);
    final valid =
        raw.isEmpty && s.allowEmpty ||
        n != null && n.isFinite && n >= s.min && (s.max == null || n <= s.max!);
    final l = AppLocalizations.of(context)!;
    return ContextDialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IosFormTextField(
            label: s.label,
            controller: controller,
            hintText: s.hint,
            keyboardType: TextInputType.numberWithOptions(decimal: s.decimal),
            onChanged: (_) => setState(() {}),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IosTextButton(
                label: l.homePageCancel,
                onPressed: () => Navigator.pop(context),
              ),
              IosTextButton(
                label: l.multiKeyPageSave,
                onPressed: !valid
                    ? null
                    : () => Navigator.pop(context, (value: n)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ProviderCompressionWindowRow extends StatelessWidget {
  const ProviderCompressionWindowRow({super.key, required this.providerId});
  final String providerId;
  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final l = AppLocalizations.of(context)!;
    return CompressionNumberSetting(
      label: l.compressionProviderWindow,
      hint: l.compressionProviderWindowHint,
      value: settings.getProviderConfig(providerId).defaultContextWindow,
      min: 1,
      allowEmpty: true,
      onChanged: (n) => settings.setProviderConfig(
        providerId,
        settings
            .getProviderConfig(providerId)
            .copyWith(defaultContextWindow: n?.toInt()),
      ),
    );
  }
}

class CompressionSettingsPage extends StatefulWidget {
  const CompressionSettingsPage({super.key, this.desktop = false});
  final bool desktop;
  @override
  State<CompressionSettingsPage> createState() =>
      _CompressionSettingsPageState();
}

class _CompressionSettingsPageState extends State<CompressionSettingsPage> {
  bool _rulesOpen = false;
  bool _contentOpen = false;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final settings = context.watch<SettingsProvider>();
    final config = settings.compressionDefaults;
    Future<void> save(Map<String, dynamic> changes) =>
        settings.setCompressionDefaults(
          settings.compressionDefaults.withOverrides(changes),
        );
    Widget toggle(String label, String key, bool value) => IosSwitchRow(
      label: label,
      value: value,
      onChanged: (v) => save({key: v}),
    );
    final carry = config.nativeEnabled
        ? config.nativeCarryOriginals
        : config.carryOriginals;
    final carryKey = config.nativeEnabled
        ? 'nativeCarryOriginals'
        : 'carryOriginals';
    final content = ListView(
      padding: EdgeInsets.symmetric(
        horizontal: widget.desktop ? 24 : 16,
        vertical: 16,
      ),
      children: [
        if (widget.desktop)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              l.compressionSettingsTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        SectionCard(
          children: [
            IosSwitchRow(
              label: l.compressionAutoTitle,
              value: config.mode == AutoCompressionMode.auto,
              onChanged: (enabled) => save({
                'mode': enabled
                    ? AutoCompressionMode.auto.name
                    : AutoCompressionMode.notify.name,
              }),
            ),
            CompressionSettingRow(
              label: l.compressContextModelLabel,
              value: config.nativeEnabled
                  ? l.compressionViaServer
                  : config.modelId ?? l.compressionFollowChat,
              onTap: () async {
                final choice = await pickCompressionModel(
                  context,
                  provider: config.providerId ?? settings.currentModelProvider,
                  model: config.modelId ?? settings.currentModelId,
                  native: config.nativeEnabled,
                );
                if (choice != null) {
                  await save({
                    'nativeEnabled': choice.native,
                    if (!choice.native) 'providerId': choice.provider,
                    if (!choice.native) 'modelId': choice.model,
                  });
                }
              },
            ),
            IosNavRow(
              label: l.compressionManageTemplates,
              onTap: () => showCompressionTemplateLibrary(context),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SectionCard(
          child: CompressionDisclosure(
            title: l.compressionAutoRules,
            description: null,
            expanded: _rulesOpen,
            onToggle: () => setState(() => _rulesOpen = !_rulesOpen),
            child: Column(
              children: [
                CompressionNumberSetting(
                  label: l.compressionTrigger,
                  value: (config.triggerInputRatio * 100).round(),
                  min: 1,
                  max: 99,
                  onChanged: (v) => save({'triggerInputRatio': v! / 100}),
                ),
                CompressionNumberSetting(
                  label: l.compressionKeepTurns,
                  value: config.keepRecentUserTurns,
                  min: 0,
                  max: 10000,
                  onChanged: (v) => save({'keepRecentUserTurns': v!.toInt()}),
                ),
                toggle(
                  l.compressionConfirmMultiple,
                  'confirmMultipleRequests',
                  config.confirmMultipleRequests,
                ),
                CompressionNumberSetting(
                  label: l.compressionRequestTimeout,
                  value: config.requestTimeoutMinutes,
                  min: .000001,
                  decimal: true,
                  allowEmpty: true,
                  hint: l.compressionRequestTimeoutDefault,
                  onChanged: (v) => save({'requestTimeoutMinutes': v}),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          child: CompressionDisclosure(
            title: l.compressionSummaryContent,
            description: null,
            expanded: _contentOpen,
            onToggle: () => setState(() => _contentOpen = !_contentOpen),
            child: Column(
              children: [
                toggle(
                  l.compressionReference,
                  'includeReference',
                  config.includeReference,
                ),
                if (config.includeReference)
                  toggle(
                    l.compressionInstructionInjections,
                    'includeInstructionInjections',
                    config.includeInstructionInjections,
                  ),
                toggle(
                  l.compressionToolReferences,
                  'replaceConsumedTools',
                  config.replaceConsumedTools,
                ),
                toggle(
                  l.compressionSummaryScan,
                  'summaryInWorldBookScan',
                  config.summaryInWorldBookScan,
                ),
                IosSwitchRow(
                  label: l.compressionCarryTitle,
                  value:
                      carry.mode == CarryMode.count ||
                      carry.mode == CarryMode.all,
                  onChanged: (v) => save({
                    carryKey: CarrySetting(
                      mode: v ? CarryMode.count : CarryMode.off,
                      count: carry.count,
                    ).toJson(),
                  }),
                ),
                if (carry.mode == CarryMode.count ||
                    carry.mode == CarryMode.all)
                  CompressionNumberSetting(
                    label: l.compressionCarryModeCount,
                    value: carry.count,
                    min: 1,
                    max: 10000,
                    onChanged: (v) => save({
                      carryKey: CarrySetting(
                        mode: CarryMode.count,
                        count: v!.toInt(),
                      ).toJson(),
                    }),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
    if (widget.desktop) {
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: content,
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l.compressionSettingsTitle)),
      body: SafeArea(child: content),
    );
  }
}
