import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/models/time_pricing.dart';
import '../../../../icons/lucide_adapter.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/responsive/screen_type_helper.dart';
import '../../../../shared/widgets/form_sheet.dart';
import '../../../../shared/widgets/ios_date_picker.dart';
import '../../../../shared/widgets/ios_form_text_field.dart';
import '../../../../shared/widgets/ios_settings_rows.dart';
import '../../../../shared/widgets/ios_tactile.dart';
import '../../../../shared/widgets/ios_time_picker.dart';
import '../../../../shared/widgets/section_card.dart';
import '../../../../theme/app_semantic_colors.dart';
import '../../../../utils/platform_utils.dart';
import '../../../media/widgets/creation_controls.dart';
import '../../../scheduled_tasks/widgets/scheduled_weekday_selector.dart';
import '../../../settings/widgets/custom_theme_widgets.dart';

bool _useDialog(BuildContext context) =>
    PlatformUtils.isDesktopTarget || ResponsiveHelper.isDesktop(context);

Future<T?> showPricingForm<T>(BuildContext context, Widget form) =>
    _useDialog(context)
    ? showAppDialog<T>(context, child: form)
    : showFormSheet<T>(context, builder: (_) => form);

class PricingForm extends StatelessWidget {
  const PricingForm({
    super.key,
    required this.title,
    required this.children,
    this.onDone,
    this.error,
  });
  final String title;
  final List<Widget> children;
  final VoidCallback? onDone;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final actions = onDone == null
        ? null
        : FormSheetActions(
            cancelLabel: l.modelDetailSheetCancelButton,
            confirmLabel: l.homePageDone,
            onCancel: () => Navigator.pop(context),
            onConfirm: error == null ? onDone : null,
          );
    final fields = [
      ...children,
      if (error != null)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            error!,
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ),
    ];
    if (!_useDialog(context)) {
      return FormSheet(title: title, actions: actions, children: fields);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppDialogHeader(title: title),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(children: fields),
          ),
        ),
        if (actions != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: actions,
          ),
      ],
    );
  }
}

const _weekdays = {1, 2, 3, 4, 5};
const _weekend = {6, 7};
const _daily = {..._weekdays, ..._weekend};

String periodDays(AppLocalizations l, Set<int> days) {
  if (setEquals(days, _daily)) return l.scheduledTasksEveryDay;
  if (setEquals(days, _weekdays)) return l.timePricingWeekdays;
  if (setEquals(days, _weekend)) return l.timePricingWeekend;
  final format = DateFormat.E(l.localeName);
  return (days.toList()..sort())
      .map((d) => format.format(DateTime(2024, 1, d)))
      .join(' · ');
}

String periodTime(AppLocalizations l, PricePeriod period) =>
    '${PricePeriod.formatTime(period.start)} – ${period.overnight ? '${l.timePricingNextDay} ' : ''}${PricePeriod.formatTime(period.end)}';

class PricePeriodForm extends StatefulWidget {
  const PricePeriodForm({
    super.key,
    required this.schedule,
    required this.original,
  });
  final TimePricing schedule;
  final PricePeriod? original;
  @override
  State<PricePeriodForm> createState() => _PricePeriodFormState();
}

class _PricePeriodFormState extends State<PricePeriodForm> {
  late final previous = widget.schedule.periods.lastOrNull;
  late int start = widget.original?.start ?? previous?.end ?? 540;
  late int end = widget.original?.end ?? (start + 180) % 1440;
  late Set<int> days =
      widget.original?.weekdays ?? previous?.weekdays ?? _weekdays;
  late final factor = TextEditingController(
    text: (widget.original ?? previous)?.factorText ?? '2',
  );

  @override
  void dispose() {
    factor.dispose();
    super.dispose();
  }

  String? _error(AppLocalizations l, PricePeriod draft) {
    if (days.isEmpty) return l.timePricingSelectDay;
    if (start == end) return l.timePricingEqualTimes;
    if (!draft.factor.isFinite || draft.factor < 0) {
      return l.timePricingInvalidFactor;
    }
    for (final p in widget.schedule.periods) {
      if (p != widget.original && draft.overlaps(p)) {
        return l.timePricingOverlap(
          '${periodDays(l, p.weekdays)} ${periodTime(l, p)}',
        );
      }
    }
    return null;
  }

  void _save(PricePeriod? draft) {
    final periods = [...widget.schedule.periods]..remove(widget.original);
    if (draft != null) periods.add(draft);
    periods.sort((a, b) => a.start.compareTo(b.start));
    Navigator.pop(
      context,
      periods.isEmpty
          ? TimePricing()
          : widget.schedule.copyWith(periods: periods, enabled: true),
    );
  }

  Widget _clock(String label, int value, ValueChanged<int> update) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          IosCardPress(
            focusable: true,
            baseColor: context.appColors.surfaceCardFill,
            borderRadius: BorderRadius.circular(10),
            onTap: () async {
              final minute = await showIosTimePicker(
                context,
                initialMinutes: value,
                title: label,
              );
              if (mounted && minute != null) setState(() => update(minute));
            },
            child: Container(
              alignment: Alignment.center,
              constraints: const BoxConstraints(minHeight: 46),
              child: Text(
                PricePeriod.formatTime(value),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final draft = PricePeriod(
      start: start,
      end: end,
      weekdays: days,
      factor:
          double.tryParse(factor.text.trim().replaceAll(',', '.')) ??
          double.nan,
    );
    return PricingForm(
      title: widget.original == null ? l.timePricingAdd : l.timePricingEdit,
      onDone: () => _save(draft),
      error: _error(l, draft),
      children: [
        SectionCard(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _clock(l.timePricingStart, start, (v) => start = v),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                child: Text('–'),
              ),
              _clock(
                draft.overnight
                    ? '${l.timePricingEnd} · ${l.timePricingNextDay}'
                    : l.timePricingEnd,
                end,
                (v) => end = v,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IosRowLabelAndDetail(
          label: Text(
            l.scheduledTasksRepeat,
            style: const TextStyle(fontSize: 13),
          ),
          detail: Wrap(
            children: [
              for (final group in [_daily, _weekdays, _weekend])
                CreationAction(
                  small: true,
                  foreground: Theme.of(context).colorScheme.primary,
                  onPressed: () => setState(() => days = group),
                  child: Text(
                    periodDays(l, group),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        ScheduledWeekdaySelector(
          days: days,
          onChanged: (value) => setState(() => days = value),
        ),
        if (draft.overnight) IosSectionFooter(text: l.timePricingNightHint),
        const SizedBox(height: 16),
        SectionCard(
          child: IosFormTextField(
            key: const ValueKey('period-factor'),
            label: l.timePricingFactor,
            controller: factor,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            fieldWidth: 110,
            prefix: const IosFormAffix('×'),
            selectAllOnFocus: true,
            onChanged: (_) => setState(() {}),
          ),
        ),
        IosSectionFooter(text: l.timePricingFactorHint),
        if (widget.original != null) ...[
          const SizedBox(height: 12),
          IosNavRow(
            label: l.timePricingRemove,
            icon: Lucide.Trash2,
            destructive: true,
            focusable: true,
            trailing: const SizedBox.shrink(),
            onTap: () => _save(null),
          ),
        ],
      ],
    );
  }
}

String zoneLabel(AppLocalizations l, String zone) {
  if (zone.isEmpty) return l.timePricingLocal;
  if (zone == 'Etc/UTC') return 'UTC';
  final offset = TimePricing.locations[zone]!.currentTimeZone.offset.inMinutes;
  final min = offset.abs() % 60;
  final suffix = min == 0 ? '' : ':${min.toString().padLeft(2, '0')}';
  final name = zone == 'Asia/Shanghai'
      ? l.timePricingBeijing
      : zone.split('/').last.replaceAll('_', ' ');
  return '$name · UTC${offset < 0 ? '-' : '+'}${offset.abs() ~/ 60}$suffix';
}

class PriceZoneForm extends StatefulWidget {
  const PriceZoneForm({super.key, required this.selected});
  final String selected;
  @override
  State<PriceZoneForm> createState() => _PriceZoneFormState();
}

class _PriceZoneFormState extends State<PriceZoneForm> {
  final search = TextEditingController();
  late final zones = {
    '',
    widget.selected,
    'Asia/Shanghai',
    'Etc/UTC',
    ...(TimePricing.locations.keys.toList()..sort()),
  };
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final query = search.text.trim().toLowerCase().replaceAll(' ', '_');
    final found = zones
        .where(
          (zone) =>
              query.isEmpty ||
              zone.toLowerCase().contains(query) ||
              (zone == 'Asia/Shanghai' &&
                  l.timePricingBeijing.toLowerCase().contains(query)),
        )
        .toList();
    return PricingForm(
      title: l.timePricingZone,
      children: [
        IosFormTextField(
          label: l.chatHistoryPageSearchTooltip,
          hintText: l.timePricingSearch,
          controller: search,
          inlineLabel: false,
          onChanged: (_) => setState(() {}),
        ),
        if (found.isEmpty)
          IosSectionFooter(text: l.timePricingNoZones)
        else
          SizedBox(
            height: MediaQuery.sizeOf(context).height * .45,
            child: ListView.builder(
              key: ValueKey(query),
              itemCount: found.length,
              itemBuilder: (context, i) {
                final zone = found[i];
                return IosNavRow(
                  label: zoneLabel(l, zone),
                  subtitle: zone.isEmpty ? null : zone,
                  labelMaxLines: null,
                  focusable: true,
                  trailing: zone == widget.selected
                      ? Icon(
                          Lucide.Check,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : const SizedBox.shrink(),
                  onTap: () => Navigator.pop(context, zone),
                );
              },
            ),
          ),
      ],
    );
  }
}

class ExcludedDatesForm extends StatefulWidget {
  const ExcludedDatesForm({super.key, required this.schedule});
  final TimePricing schedule;
  @override
  State<ExcludedDatesForm> createState() => _ExcludedDatesFormState();
}

class _ExcludedDatesFormState extends State<ExcludedDatesForm> {
  late final dates = {...widget.schedule.excluded};
  late final today = widget.schedule.localTime(DateTime.now());
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return PricingForm(
      title: l.timePricingExcluded,
      onDone: () => Navigator.pop(context, dates),
      children: [
        IosSectionFooter(text: l.timePricingExcludeHint),
        IosDateCalendar(
          firstDate: DateTime(1970),
          lastDate: DateTime(2100, 12, 31),
          initialDate: today,
          isSelected: (date) => dates.contains(TimePricing.dateKey(date)),
          onToggle: (date) => setState(() {
            final key = TimePricing.dateKey(date);
            if (!dates.remove(key)) dates.add(key);
          }),
        ),
        if (dates.isNotEmpty) ...[
          Row(
            children: [
              Expanded(child: Text(l.timePricingDates(dates.length))),
              CreationAction(
                small: true,
                onPressed: () => setState(dates.clear),
                child: Text(l.modelSelectSheetClearSelection),
              ),
            ],
          ),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final d in dates.toList()..sort())
                CreationAction(
                  icon: const Icon(Lucide.X, size: 14),
                  tone: CreationActionTone.tonal,
                  small: true,
                  onPressed: () => setState(() => dates.remove(d)),
                  child: Text(
                    DateFormat.yMd(
                      l.localeName,
                    ).format(DateTime(d ~/ 10000, d ~/ 100 % 100, d % 100)),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
