import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../desktop/model_spec_edit_dialog.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/responsive/screen_type_helper.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/section_card.dart';
import '../../chat/widgets/reasoning_level_sheet.dart' show reasoningLevelLabel;
import '../../model/pages/model_spec_edit_page.dart';
import '../utils/llamacpp_error.dart';
import 'oauth_model_switch.dart';

class LlamaCppModels extends StatelessWidget {
  const LlamaCppModels({super.key, required this.config});
  final ProviderConfig config;

  @override
  Widget build(BuildContext context) {
    final catalog = config.llamaCatalog!;
    final l = AppLocalizations.of(context)!;
    final models = config.models;
    final action = catalog.busy ? l.oauthSyncing : l.contextUsageRefresh;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'llama.cpp · ${l.providerDetailPageModelsTitle} (${models.length})',
              ),
            ),
            IosIconButton(
              key: const ValueKey('llamacpp-refresh'),
              icon: catalog.busy ? LucideIcons.loader : LucideIcons.refreshCw,
              tooltip: action,
              semanticLabel: action,
              size: 20,
              minSize: 44,
              enabled: !catalog.busy,
              onTap: () => catalog.refresh(config),
            ),
          ],
        ),
        if (catalog.failure case final failure?) ...[
          Text(
            llamaCppError(l, failure),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          if (catalog.entries.isNotEmpty)
            Text(l.contextUsageStateFailedWithPrevious),
        ] else if (catalog.busy)
          Text(l.oauthSyncing)
        else if (catalog.entries.isEmpty)
          Text(l.providerDetailPageNoModelsTitle)
        else if (catalog.partial)
          Text(l.llamaCppPartial),
        if (catalog.entries.isNotEmpty)
          SectionCard(
            children: [
              for (final key in models) _model(context, key, l),
              for (final entry in catalog.entries.values)
                if (!entry.available)
                  IosNavRow(
                    label: entry.id,
                    subtitle: l.asrServicesUnavailableLabel,
                  ),
            ],
          ),
      ],
    );
  }

  Widget _model(BuildContext context, String key, AppLocalizations l) {
    final spec = ModelSpecResolver.instance.spec(config, key);
    final info = config.llamaCatalog!.entries[spec.upstreamId]!;
    String flag(bool? value) => switch (value) {
      true => '✓',
      false => '×',
      null => '?',
    };
    final details = [
      if (spec.displayName != info.id) info.id,
      '${l.llamaCppRuntimeContext} · ${info.runtime ?? l.contextUsageUnknownTokens}',
      if (info.training != null)
        '${l.llamaCppTrainingContext} · ${info.training}',
      [
        '${l.modelDetailSheetImageMode} ${flag(info.vision)}',
        '${l.modelSpecFormVideoMode} ${flag(info.video)}',
        '${l.modelDetailSheetToolsAbility} ${flag(info.supportsTools)}',
        '${l.llamaCppReasoningEffort} ${info.efforts.isEmpty ? flag(info.reasoningEffort) : info.efforts.map((level) => reasoningLevelLabel(l, level)).join(', ')}',
      ].join(' · '),
      if (info.defaults.isNotEmpty)
        '${l.llamaCppServerDefaults} · ${info.defaults.entries.map((e) => "${e.key} ${num.parse(e.value.toStringAsPrecision(5))}").join(' · ')}',
    ];
    return IosNavRow(
      label: spec.displayName,
      subtitle: details.join('\n'),
      subtitleMaxLines: null,
      trailing: OAuthModelSwitch(providerId: config.id, modelId: key),
      onTap: () => ResponsiveHelper.isDesktop(context)
          ? showDesktopModelSpecEditDialog(
              context,
              providerKey: config.id,
              modelKey: key,
            )
          : showModelSpecEditPage(
              context,
              providerKey: config.id,
              modelKey: key,
            ),
    );
  }
}
