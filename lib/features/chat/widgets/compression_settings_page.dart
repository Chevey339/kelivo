import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/carried_original.dart';
import '../../../core/models/compression_config.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../desktop/widgets/desktop_form_dialog.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/section_card.dart';
import 'compression_template_library.dart';
import 'compression_controls.dart';
import 'context_number_setting.dart';

class ProviderCompressionWindowRow extends StatelessWidget {
  const ProviderCompressionWindowRow({super.key, required this.providerId});
  final String providerId;
  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final l = AppLocalizations.of(context)!;
    return ContextNumberSetting(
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

Future<void> showDesktopCompressionSettings(BuildContext context) =>
    showDialog<void>(
      context: context,
      builder: (_) => const CompressionSettingsPage(desktop: true),
    );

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
    String modelLabel() {
      final providerId = config.providerId;
      final modelId = config.modelId;
      if (providerId == null || modelId == null) return l.compressionFollowChat;
      final provider = settings.getProviderConfig(providerId);
      return ModelSpecResolver.instance.spec(provider, modelId).displayName;
    }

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
            CompressionMethodRow(
              native: config.nativeEnabled,
              onChanged: (native) => save({'nativeEnabled': native}),
            ),
            if (!config.nativeEnabled)
              CompressionSettingRow(
                label: l.compressContextModelLabel,
                value: modelLabel(),
                onTap: () async {
                  final choice = await pickCompressionModel(
                    context,
                    provider:
                        config.providerId ?? settings.currentModelProvider,
                    model: config.modelId ?? settings.currentModelId,
                  );
                  if (choice != null) {
                    await save({
                      'providerId': choice.isInherit
                          ? null
                          : choice.providerKey,
                      'modelId': choice.isInherit ? null : choice.modelId,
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
                ContextNumberSetting(
                  label: l.compressionTrigger,
                  value: (config.triggerInputRatio * 100).round(),
                  min: 1,
                  max: 99,
                  onChanged: (v) => save({'triggerInputRatio': v! / 100}),
                ),
                ContextNumberSetting(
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
                ContextNumberSetting(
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
                CompressionReferenceSettings(
                  config: config,
                  native: config.nativeEnabled,
                  onChanged: save,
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
                  ContextNumberSetting(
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
      return DesktopFormDialog(
        child: Column(
          children: [
            DesktopFormDialogHeader(
              title: l.compressionSettingsTitle,
              closeTooltip: l.commonClose,
              onClose: () => Navigator.of(context).pop(),
            ),
            Expanded(child: content),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l.compressionSettingsTitle)),
      body: SafeArea(child: content),
    );
  }
}
