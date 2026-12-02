import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/models/media_creation.dart';
import '../../../../core/models/media_pricing.dart';
import '../../../../core/services/model_catalog/model_catalog_service.dart';
import '../../../../desktop/widgets/desktop_select_dropdown.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/action_sheet.dart';
import '../../../../shared/widgets/ios_form_text_field.dart';
import '../../../../shared/widgets/ios_settings_rows.dart';
import '../../../../utils/platform_utils.dart';
import '../../../media/widgets/creation_controls.dart';
import 'model_spec_form_controller.dart';

class MediaPricingSection extends StatelessWidget {
  const MediaPricingSection({super.key, required this.controller});
  final ModelSpecFormController controller;

  @override
  Widget build(BuildContext context) {
    final catalog = ModelCatalogService.instance;
    final l10n = AppLocalizations.of(context)!;
    final video = controller.mediaMode == MediaMode.video;
    String label(MediaPriceUnit? unit) => switch (unit) {
      null => l10n.mediaPricingCatalog,
      MediaPriceUnit.request => l10n.mediaPricingRequest,
      MediaPriceUnit.item =>
        video ? l10n.mediaPricingVideo : l10n.mediaPricingImage,
      MediaPriceUnit.second => l10n.mediaPricingSecond,
      MediaPriceUnit.megapixel => l10n.mediaPricingMegapixel,
      MediaPriceUnit.millionTokens => l10n.mediaPricingTokens,
    };
    final units = <MediaPriceUnit?>[
      null,
      ...MediaPriceUnit.values.where(
        (unit) => unit.supports(controller.mediaMode),
      ),
    ];
    return ListenableBuilder(
      listenable: Listenable.merge([controller, catalog]),
      builder: (context, _) {
        final unit = controller.mediaPriceUnit;
        final reference = controller.catalogMediaPrice;
        final desktop = PlatformUtils.isDesktopTarget;
        final referencePadding = desktop
            ? EdgeInsets.zero
            : const EdgeInsets.symmetric(horizontal: 12);
        String referenceLabel() {
          if (reference == null) return l10n.statsPageUnpriced;
          final amounts = [
            reference.output.price,
            for (final rule in reference.output.overrides)
              (rule['price'] as num).toDouble(),
          ]..sort();
          final range = amounts.first == amounts.last
              ? '${amounts.first}'
              : '${amounts.first}–${amounts.last}';
          return '${reference.currency} $range · ${label(reference.output.unit)}';
        }

        return Padding(
          padding: desktop
              ? const EdgeInsets.all(12)
              : const EdgeInsets.only(bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (desktop) ...[
                Text(
                  l10n.mediaPricingUnit,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                DesktopSelectDropdown<String>(
                  key: const ValueKey('media-pricing-unit'),
                  value: unit?.name ?? 'auto',
                  semanticLabel: l10n.mediaPricingUnit,
                  options: [
                    for (final option in units)
                      DesktopSelectOption(
                        value: option?.name ?? 'auto',
                        label: label(option),
                      ),
                  ],
                  onSelected: (value) => controller.selectMediaPriceUnit(
                    MediaPriceUnit.values.asNameMap()[value],
                  ),
                ),
              ] else
                Semantics(
                  key: const ValueKey('media-pricing-unit'),
                  button: true,
                  child: IosNavRow(
                    label: l10n.mediaPricingUnit,
                    labelTrailing: Expanded(
                      flex: 2,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: 8,
                          end: 6,
                        ),
                        child: Text(
                          label(unit),
                          textAlign: TextAlign.end,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                    ),
                    focusable: true,
                    onTap: () => showMobileActionSheet(
                      context,
                      title: l10n.mediaPricingUnit,
                      items: [
                        for (final option in units)
                          ActionSheetItem(
                            icon: LucideIcons.coins,
                            label: label(option),
                            checked: option == unit,
                            onTap: () =>
                                controller.selectMediaPriceUnit(option),
                          ),
                      ],
                    ),
                  ),
                ),
              if (unit != null) ...[
                if (unit == MediaPriceUnit.millionTokens)
                  IosFormTextField(
                    key: const ValueKey('media-pricing-input'),
                    label: l10n.modelSpecFormPricingInput,
                    controller: controller.mediaInputRateController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textAlign: TextAlign.right,
                    fieldWidth: 120,
                    onChanged: (_) => controller.mediaPriceChanged(),
                  ),
                IosFormTextField(
                  key: const ValueKey('media-pricing-rate'),
                  label: unit == MediaPriceUnit.millionTokens
                      ? l10n.modelSpecFormPricingOutput
                      : l10n.mediaPricingRate,
                  controller: controller.mediaRateController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textAlign: TextAlign.right,
                  fieldWidth: 120,
                  onChanged: (_) => controller.mediaPriceChanged(),
                ),
                IosFormTextField(
                  label: l10n.modelSpecFormCurrency,
                  controller: controller.mediaCurrencyController,
                  textAlign: TextAlign.right,
                  fieldWidth: 120,
                  onChanged: (_) => controller.mediaPriceChanged(),
                ),
              ],
              if (desktop)
                const SizedBox(height: 8)
              else
                const IosRowDivider(indent: 12),
              Padding(
                padding: referencePadding,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      unit == null
                          ? referenceLabel()
                          : '${l10n.mediaPricingCatalog} · ${referenceLabel()}',
                    ),
                    CreationAction(
                      small: true,
                      onPressed: catalog.refreshing
                          ? null
                          : () => catalog.refresh(force: true),
                      child: catalog.refreshing
                          ? const SizedBox.square(
                              dimension: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(l10n.mediaPricingRefresh),
                    ),
                  ],
                ),
              ),
              if (catalog.mediaPriceError case final error?)
                Padding(
                  padding: referencePadding,
                  child: Text(
                    l10n.modelCatalogRefreshFailed(error),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
