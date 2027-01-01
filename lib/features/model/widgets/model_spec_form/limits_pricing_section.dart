import 'package:flutter/material.dart';

import '../../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../../icons/lucide_adapter.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/ios_settings_rows.dart';
import '../../../../shared/widgets/ios_tactile.dart';
import '../../../../shared/widgets/ios_form_text_field.dart';
import '../../../../shared/widgets/sliding_segmented_tabs.dart';
import 'model_spec_form_controller.dart';
import 'spec_field_header.dart';
import 'time_pricing_editor.dart';

const double kModelSpecValueFieldWidth = 120;

class LimitsPricingSection extends StatelessWidget {
  const LimitsPricingSection({
    super.key,
    required this.controller,
    this.onOpenSchedule,
  });

  final VoidCallback? onOpenSchedule;

  final ModelSpecFormController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l10n = AppLocalizations.of(context)!;
        final schedule = controller.schedule;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SpecFieldHeader(
              label: l10n.modelSpecFormLimitsSection,
              source: _limitsSource(),
              overridden:
                  controller.isOverridden(ModelSpecField.contextWindow) ||
                  controller.isOverridden(ModelSpecField.maxOutput),
              onReset: _resetLimits,
            ),
            IosFormTextField(
              key: const ValueKey('model-spec-context-window'),
              label: l10n.modelSpecFormContextWindow,
              controller: controller.contextWindowController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              fieldWidth: kModelSpecValueFieldWidth,
              onChanged: (raw) {
                final trimmed = raw.trim();
                if (trimmed.isEmpty) {
                  controller.setContextWindow(null);
                  return;
                }
                final value = int.tryParse(trimmed);
                if (value != null) controller.setContextWindow(value);
              },
            ),
            IosFormTextField(
              key: const ValueKey('model-spec-max-output'),
              label: l10n.modelSpecFormMaxOutput,
              controller: controller.maxOutputController,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.right,
              fieldWidth: kModelSpecValueFieldWidth,
              onChanged: (raw) {
                final trimmed = raw.trim();
                if (trimmed.isEmpty) {
                  controller.setMaxOutput(null);
                  return;
                }
                final value = int.tryParse(trimmed);
                if (value != null) controller.setMaxOutput(value);
              },
            ),
            const SizedBox(height: 8),
            SpecFieldHeader(
              label: l10n.modelSpecFormPricingSection,
              source: controller.sourceOf(ModelSpecField.pricing),
              overridden: controller.isOverridden(ModelSpecField.pricing),
              onReset: () => controller.reset(ModelSpecField.pricing),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: SlidingSegmentedTabs(
                fitLabels: true,
                tabs: [
                  SegmentedTab(label: l10n.mediaPricingTokens),
                  SegmentedTab(label: l10n.mediaPricingRequest),
                ],
                index: controller.pricePerRequest ? 1 : 0,
                onChanged: (index) => controller.setPricePerRequest(index == 1),
              ),
            ),
            if (controller.pricePerRequest)
              _priceField(
                'model-spec-pricing-request',
                l10n.mediaPricingRate,
                controller.perRequestController,
              )
            else
              ..._priceFields(l10n, controller.basePrice, 'model-spec-pricing'),
            IosFormTextField(
              key: const ValueKey('model-spec-currency'),
              label: l10n.modelSpecFormCurrency,
              controller: controller.currencyController,
              hintText: 'USD',
              textAlign: TextAlign.right,
              fieldWidth: kModelSpecValueFieldWidth,
              onChanged: (_) => controller.pricingChanged(),
            ),
            if (controller.pricePerRequest)
              IosSectionFooter(text: l10n.modelSpecFormPerRequestHint)
            else
              ..._tierFields(context, l10n),
            const IosRowDivider(indent: 12),
            IosNavRow(
              key: const ValueKey('model-spec-time-pricing'),
              label: l10n.timePricingTitle,
              labelMaxLines: null,
              focusable: true,
              detailText: schedule == null || schedule.periods.isEmpty
                  ? l10n.userProfileEmptyValue
                  : schedule.enabled
                  ? l10n.timePricingCount(schedule.periods.length)
                  : l10n.multiKeyPageStatusDisabled,
              onTap:
                  onOpenSchedule ??
                  () => showTimePricingPage(context, controller),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _tierFields(BuildContext context, AppLocalizations l10n) => [
    for (final (i, fields) in controller.priceTiers.indexed)
      Column(
        key: ObjectKey(fields),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const IosRowDivider(indent: 12),
          Row(
            children: [
              Expanded(
                child: IosSectionHeader(
                  text: l10n.tokenUsagePriceTier,
                  first: true,
                ),
              ),
              IosIconButton(
                key: ValueKey('model-spec-tier-$i-remove'),
                icon: Lucide.Trash2,
                size: 16,
                minSize: 40,
                color: Theme.of(context).colorScheme.error,
                tooltip: l10n.modelSpecFormRemovePriceTier,
                semanticLabel: l10n.modelSpecFormRemovePriceTier,
                onTap: () => controller.removePriceTier(fields),
              ),
            ],
          ),
          IosFormTextField(
            key: ValueKey('model-spec-tier-$i-threshold'),
            label: l10n.modelSpecFormTierThreshold,
            controller: fields.threshold,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.right,
            fieldWidth: kModelSpecValueFieldWidth,
            onChanged: (_) => controller.pricingChanged(),
          ),
          ..._priceFields(l10n, fields, 'model-spec-tier-$i'),
        ],
      ),
    if (controller.priceTiers.isNotEmpty)
      IosSectionFooter(text: l10n.modelSpecFormTierHint),
    IosNavRow(
      key: const ValueKey('model-spec-add-price-tier'),
      label: l10n.modelSpecFormAddPriceTier,
      labelMaxLines: null,
      trailing: Icon(
        Lucide.Plus,
        size: 18,
        color: Theme.of(context).colorScheme.primary,
      ),
      focusable: true,
      onTap: controller.addPriceTier,
    ),
  ];

  SpecSource _limitsSource() {
    if (controller.isOverridden(ModelSpecField.contextWindow) ||
        controller.isOverridden(ModelSpecField.maxOutput)) {
      return SpecSource.override;
    }
    final contextSource = controller.sourceOf(ModelSpecField.contextWindow);
    if (contextSource != SpecSource.fallback) return contextSource;
    return controller.sourceOf(ModelSpecField.maxOutput);
  }

  void _resetLimits() {
    controller.reset(ModelSpecField.contextWindow);
    controller.reset(ModelSpecField.maxOutput);
  }

  List<Widget> _priceFields(
    AppLocalizations l10n,
    TokenPriceFields fields,
    String prefix,
  ) => [
    for (final (name, label, field) in [
      ('input', l10n.modelSpecFormPricingInput, fields.input),
      ('output', l10n.modelSpecFormPricingOutput, fields.output),
      ('cache-read', l10n.modelSpecFormPricingCacheRead, fields.cacheRead),
      ('cache-write', l10n.modelSpecFormPricingCacheWrite, fields.cacheWrite),
    ])
      _priceField('$prefix-$name', label, field),
  ];

  Widget _priceField(String key, String label, TextEditingController field) =>
      IosFormTextField(
        key: ValueKey(key),
        label: label,
        controller: field,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlign: TextAlign.right,
        fieldWidth: kModelSpecValueFieldWidth,
        onChanged: (_) => controller.pricingChanged(),
      );
}
