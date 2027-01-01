import 'package:flutter/material.dart';

import '../../../../core/models/time_pricing.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/utils/model_cost.dart';
import '../../../../icons/lucide_adapter.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/ios_settings_rows.dart';
import '../../../../shared/widgets/ios_tactile.dart';
import '../../../../shared/widgets/section_card.dart';
import '../../../../shared/widgets/snackbar.dart';
import '../../../media/widgets/creation_controls.dart';
import 'model_spec_form_controller.dart';
import 'time_pricing_forms.dart';
import 'time_pricing_preview.dart';

Future<void> showTimePricingPage(
  BuildContext context,
  ModelSpecFormController controller,
) async {
  final initial = controller.schedule ?? TimePricing();
  var schedule = initial;
  final result = await Navigator.of(context).push<TimePricing>(
    MaterialPageRoute(
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final l = AppLocalizations.of(context)!;
          return Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        IosIconButton(
                          icon: Lucide.ArrowLeft,
                          size: 22,
                          minSize: 44,
                          semanticLabel: l.settingsPageBackButton,
                          onTap: () => Navigator.pop(context),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l.timePricingTitle,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                controller.spec.id,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        CreationAction(
                          key: const ValueKey('time-pricing-done'),
                          foreground: Theme.of(context).colorScheme.primary,
                          onPressed:
                              schedule.enabled && schedule.periods.isEmpty
                              ? null
                              : () => Navigator.pop(context, schedule),
                          child: Text(l.homePageDone),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                      children: [
                        _ScheduleFields(
                          controller: controller,
                          schedule: schedule,
                          onChanged: (value) =>
                              setState(() => schedule = value),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
  if (context.mounted && result != null && result != initial) {
    controller.setSchedule(result);
  }
}

class DesktopTimePricingEditor extends StatelessWidget {
  const DesktopTimePricingEditor({
    super.key,
    required this.controller,
    required this.onBack,
  });
  final ModelSpecFormController controller;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Flexible(
              child: CreationAction(
                icon: const Icon(Lucide.ChevronLeft, size: 16),
                small: true,
                foreground: Theme.of(context).colorScheme.primary,
                onPressed: onBack,
                child: Text(l.modelSpecFormLimitsPricingSection),
              ),
            ),
            Flexible(
              child: Text(
                l.timePricingTitle,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _ScheduleFields(
          controller: controller,
          schedule: controller.schedule ?? TimePricing(),
          onChanged: controller.setSchedule,
          desktop: true,
        ),
      ],
    );
  }
}

class _ScheduleFields extends StatelessWidget {
  const _ScheduleFields({
    required this.controller,
    required this.schedule,
    required this.onChanged,
    this.desktop = false,
  });
  final ModelSpecFormController controller;
  final TimePricing schedule;
  final ValueChanged<TimePricing> onChanged;
  final bool desktop;

  Future<void> _edit(BuildContext context, [PricePeriod? previous]) async {
    final l = AppLocalizations.of(context)!;
    final updated = await showPricingForm<TimePricing>(
      context,
      PricePeriodForm(schedule: schedule, original: previous),
    );
    if (!context.mounted || updated == null) return;
    onChanged(updated);
    if (updated.periods.length < schedule.periods.length) {
      showAppSnackBar(
        context,
        message: l.timePricingRemoved,
        actionLabel: l.mcpPageUndo,
        onAction: () {
          if (!context.mounted) return;
          if (context.widget case _ScheduleFields current
              when current.schedule == updated) {
            current.onChanged(schedule);
          }
        },
      );
    }
  }

  Future<void> _zone(BuildContext context) async {
    final zone = await showPricingForm<String>(
      context,
      PriceZoneForm(selected: schedule.zone),
    );
    if (context.mounted && zone != null) {
      onChanged(schedule.copyWith(zone: zone));
    }
  }

  Future<void> _exclude(BuildContext context) async {
    final dates = await showPricingForm<Set<int>>(
      context,
      ExcludedDatesForm(schedule: schedule),
    );
    if (context.mounted && dates != null) {
      onChanged(schedule.copyWith(excluded: dates));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final color = Theme.of(context).colorScheme.primary;
    final padding = EdgeInsets.symmetric(
      horizontal: 12,
      vertical: desktop ? 7 : 11,
    );
    final add = IosNavRow(
      key: const ValueKey('time-pricing-add'),
      label: l.timePricingAdd,
      labelMaxLines: null,
      padding: padding,
      focusable: true,
      trailing: Icon(Lucide.Plus, size: 18, color: color),
      onTap: () => _edit(context),
    );
    final exclude = IosNavRow(
      key: const ValueKey('time-pricing-exclude'),
      label: l.timePricingExcluded,
      labelMaxLines: null,
      focusable: true,
      detailText: schedule.excluded.isEmpty
          ? l.userProfileEmptyValue
          : l.timePricingDates(schedule.excluded.length),
      padding: padding,
      onTap: () => _exclude(context),
    );
    final pricing = controller.spec.pricing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          children: [
            IosSwitchRow(
              key: const ValueKey('time-pricing-switch'),
              label: l.timePricingEnabled,
              focusable: true,
              value: schedule.enabled,
              onChanged: (enabled) =>
                  onChanged(schedule.copyWith(enabled: enabled)),
            ),
            if (schedule.enabled) ...[
              const IosRowDivider(indent: 12),
              IosNavRow(
                key: const ValueKey('time-pricing-zone'),
                label: l.timePricingZone,
                labelMaxLines: null,
                focusable: true,
                padding: padding,
                detailText: zoneLabel(l, schedule.zone),
                onTap: () => _zone(context),
              ),
            ],
          ],
        ),
        if (schedule.enabled) ...[
          IosSectionHeader(text: l.timePricingPeriods),
          SectionCard(
            children: [
              for (final (i, period) in schedule.periods.indexed) ...[
                IosNavRow(
                  key: ValueKey('time-pricing-period-$i'),
                  label: periodTime(l, period),
                  labelWeight: FontWeight.w600,
                  labelMaxLines: null,
                  subtitle: periodDays(l, period.weekdays),
                  subtitleMaxLines: null,
                  padding: padding,
                  focusable: true,
                  labelTrailing: Text(
                    period.multiplier,
                    style: TextStyle(fontWeight: FontWeight.w600, color: color),
                  ),
                  onTap: () => _edit(context, period),
                ),
                const IosRowDivider(indent: 12),
              ],
              if (desktop)
                LayoutBuilder(
                  builder: (context, box) =>
                      box.maxWidth >= 460 &&
                          MediaQuery.textScalerOf(context).scale(15) <= 16
                      ? Row(
                          children: [
                            Expanded(child: add),
                            Expanded(child: exclude),
                          ],
                        )
                      : Column(children: [add, exclude]),
                )
              else ...[
                add,
                const IosRowDivider(indent: 12),
                exclude,
              ],
            ],
          ),
        ],
        IosSectionFooter(
          text: !schedule.enabled
              ? l.timePricingInactive
              : schedule.periods.isEmpty
              ? l.timePricingEmpty
              : l.timePricingHint,
        ),
        TimePricingPreview(
          key: const ValueKey('time-pricing-preview'),
          schedule: schedule,
          price:
              pricing == null ||
                  (controller.pricePerRequest && pricing.perRequest == null)
              ? null
              : resolveUsagePrice(
                  pricing.copyWith(schedule: schedule),
                  claude: controller.config.kind == ProviderKind.claude,
                ),
          desktop: desktop,
        ),
      ],
    );
  }
}
