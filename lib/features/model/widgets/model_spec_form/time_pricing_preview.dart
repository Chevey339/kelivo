import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/models/time_pricing.dart';
import '../../../../core/models/token_usage.dart';
import '../../../../core/utils/model_cost.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/ios_date_picker.dart';
import '../../../../shared/widgets/ios_form_text_field.dart';
import '../../../../shared/widgets/ios_settings_rows.dart';
import '../../../../shared/widgets/ios_tactile.dart';
import '../../../../shared/widgets/ios_time_picker.dart';
import '../../../../shared/widgets/section_card.dart';
import '../../../../theme/app_semantic_colors.dart';
import '../../../media/widgets/creation_controls.dart';
import 'time_pricing_forms.dart';

String _cost(UsagePrice price, double micros) => formatModelCost(
  ModelCost(amount: micros.round() / 1e6, currency: price.currency),
);

/// Trial times and counters live only here. Scrubbing never updates the model.
class TimePricingPreview extends StatefulWidget {
  const TimePricingPreview({
    super.key,
    required this.schedule,
    required this.price,
    required this.desktop,
  });
  final TimePricing schedule;
  final UsagePrice? price;
  final bool desktop;
  @override
  State<TimePricingPreview> createState() => _TimePricingPreviewState();
}

class _TimePricingPreviewState extends State<TimePricingPreview> {
  DateTime instant = DateTime.now();
  TokenUsage usage = const TokenUsage(
    promptTokens: 10000,
    completionTokens: 1000,
  );
  DateTime get local => widget.schedule.localTime(instant);

  void _set(DateTime day, int minute) {
    final next = widget.schedule.at(day, minute);
    if (next.year < 1970 ||
        next.year > 2100 ||
        instant.isAtSameMomentAs(next)) {
      return;
    }
    setState(() => instant = next);
  }

  Future<void> _edit(UsagePrice price) async {
    final next = await showPricingForm<TokenUsage>(
      context,
      _TrialForm(price: price, instant: instant, initial: usage),
    );
    if (mounted && next != null) setState(() => usage = next);
  }

  Widget _dateRow(AppLocalizations l, DateTime date, int minute) {
    Widget shift(int delta) {
      final day = DateTime(date.year, date.month, date.day + delta);
      return IosIconButton(
        icon: delta < 0 ? LucideIcons.chevronLeft : LucideIcons.chevronRight,
        size: 16,
        minSize: 36,
        semanticLabel: MaterialLocalizations.of(context).formatShortDate(day),
        onTap: () => _set(day, minute),
      );
    }

    return Row(
      children: [
        Expanded(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              shift(-1),
              Flexible(
                child: CreationAction(
                  small: true,
                  tone: CreationActionTone.tonal,
                  onPressed: () async {
                    final day = await showIosDatePicker(
                      context,
                      firstDate: DateTime(1970),
                      lastDate: DateTime(2100, 12, 31),
                      initialDate: date,
                      title: l.timePricingTime,
                    );
                    if (mounted && day != null) _set(day, minute);
                  },
                  child: Text(
                    DateFormat.MMMEd(l.localeName).format(date),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
              shift(1),
            ],
          ),
        ),
        const SizedBox(width: 4),
        CreationAction(
          key: const ValueKey('time-pricing-clock'),
          small: true,
          tone: CreationActionTone.tonal,
          icon: const Icon(LucideIcons.clock3, size: 14),
          onPressed: () async {
            final selected = await showIosTimePicker(
              context,
              initialMinutes: minute,
              title: l.timePricingTime,
            );
            if (mounted && selected != null) _set(date, selected);
          },
          child: Text(
            PricePeriod.formatTime(minute),
            style: const TextStyle(
              fontSize: 14,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _summary(AppLocalizations l, PricePeriod? period) {
    final price = widget.price;
    if (price == null) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: Text(l.timePricingMissing),
      );
    }
    final number = NumberFormat.decimalPattern(l.localeName);
    final amount = _cost(price, price.micros(usage, at: instant));
    return IosNavRow(
      key: const ValueKey('time-pricing-cost'),
      focusable: true,
      padding: EdgeInsets.symmetric(
        horizontal: 4,
        vertical: widget.desktop ? 6 : 10,
      ),
      label:
          '${_cost(price, price.baseMicros(usage))} ${period?.multiplier ?? '×1'}',
      labelMaxLines: null,
      subtitleMaxLines: null,
      subtitle: price.perRequestMicros != null
          ? l.mediaPricingRequest
          : l.timePricingSample(
              number.format(usage.promptTokens),
              number.format(usage.completionTokens),
            ),
      labelTrailing: Expanded(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 8, end: 6),
          child: Text(
            amount,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 21,
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      onTap: () => _edit(price),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final date = local;
    final minute = date.hour * 60 + date.minute;
    final period = widget.schedule.match(instant);
    final excluded =
        widget.schedule.active &&
        widget.schedule.excluded.contains(TimePricing.dateKey(date));
    final display =
        period?.label ??
        (excluded ? l.timePricingExcluded : l.timePricingRegular);
    return Padding(
      padding: EdgeInsets.only(top: widget.desktop ? 10 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: IosRowLabelAndDetail(
              label: Text(
                l.timePricingPreview,
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
              detail: Text(
                display,
                style: TextStyle(fontSize: 12, color: cs.primary),
              ),
            ),
          ),
          SectionCard(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: Column(
              children: [
                _dateRow(l, date, minute),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Column(
                    children: [
                      Semantics(
                        label: l.timePricingTime,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackShape: _PeriodTrack(
                              date.weekday,
                              widget.schedule.active && !excluded
                                  ? widget.schedule.periods
                                  : const [],
                            ),
                            trackHeight: 10,
                            inactiveTrackColor: context.appColors.surfaceFill,
                            activeTrackColor: cs.primary,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 9,
                              elevation: 3,
                            ),
                            thumbColor: cs.surface,
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 16,
                            ),
                          ),
                          child: Slider(
                            key: const ValueKey('time-pricing-slider'),
                            value: minute.toDouble(),
                            max: 1439,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            semanticFormatterCallback: (v) =>
                                PricePeriod.formatTime(v.round()),
                            onChanged: (v) => _set(date, v.round()),
                          ),
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final label in ['00', '06', '12', '18', '24'])
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                const IosRowDivider(indent: 0),
                _summary(l, period),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Paint on the slider's own track so pointer, keyboard and semantics
/// all use Flutter's standard slider geometry.
class _PeriodTrack extends RectangularSliderTrackShape {
  const _PeriodTrack(this.day, this.periods);
  final int day;
  final List<PricePeriod> periods;
  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
    );
    final brush = Paint()..color = sliderTheme.inactiveTrackColor!;
    final canvas = context.canvas;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(5)),
      brush,
    );
    brush.color = sliderTheme.activeTrackColor!;
    void span(int a, int b) {
      final segment = Rect.fromLTRB(
        rect.left + rect.width * a / 1440,
        rect.top,
        rect.left + rect.width * b / 1440,
        rect.bottom,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(segment, const Radius.circular(4)),
        brush,
      );
    }

    for (final p in periods) {
      if (p.weekdays.contains(day)) span(p.start, p.overnight ? 1440 : p.end);
      if (p.overnight && p.contains(day, 0)) span(0, p.end);
    }
  }
}

class _TrialForm extends StatefulWidget {
  const _TrialForm({
    required this.price,
    required this.instant,
    required this.initial,
  });
  final UsagePrice price;
  final DateTime instant;
  final TokenUsage initial;
  @override
  State<_TrialForm> createState() => _TrialFormState();
}

class _TrialFormState extends State<_TrialForm> {
  late final input = TextEditingController(
    text: widget.initial.promptTokens.toString(),
  );
  late final cached = TextEditingController(
    text: widget.initial.cachedTokens.toString(),
  );
  late final output = TextEditingController(
    text: widget.initial.completionTokens.toString(),
  );

  @override
  void dispose() {
    input.dispose();
    cached.dispose();
    output.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final price = widget.price;
    final data = TokenUsage(
      promptTokens: int.tryParse(input.text) ?? -1,
      cachedTokens: int.tryParse(cached.text) ?? -1,
      completionTokens: int.tryParse(output.text) ?? -1,
    );
    final valid =
        data.promptTokens >= data.cachedTokens &&
        data.cachedTokens >= 0 &&
        data.completionTokens >= 0;
    final quote = price.quote(data, at: widget.instant);
    final rates = price.ratesFor(data.promptTokens);
    final fixed = price.perRequestMicros;
    Widget entry(String title, TextEditingController field) => IosFormTextField(
      label: title,
      controller: field,
      fieldWidth: 116,
      keyboardType: TextInputType.number,
      selectAllOnFocus: true,
      onChanged: (_) => setState(() {}),
    );
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
      child: IosRowLabelAndDetail(
        label: Text(label, style: const TextStyle(fontSize: 13)),
        detail: Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
    );
    return PricingForm(
      title: l.timePricingPreview,
      error: valid ? null : l.timePricingInvalidTokens,
      onDone: () => Navigator.pop(context, data),
      children: [
        if (fixed == null)
          SectionCard(
            children: [
              entry(l.statsPageInputColumn, input),
              entry(l.statsPageCacheHitColumn, cached),
              entry(l.statsPageOutputColumn, output),
            ],
          ),
        if (valid) ...[
          IosSectionHeader(text: l.storageSpaceBreakdownTitle),
          SectionCard(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (fixed == null) ...[
                line(
                  l.statsPageInputColumn,
                  _cost(
                    price,
                    (data.promptTokens - data.cachedTokens) * rates.input,
                  ),
                ),
                if (data.cachedTokens > 0)
                  line(
                    l.modelSpecFormPricingCacheRead,
                    _cost(price, data.cachedTokens * rates.cacheRead),
                  ),
                line(
                  l.statsPageOutputColumn,
                  _cost(price, data.completionTokens * rates.output),
                ),
                if (rates.threshold > 0)
                  line(
                    l.tokenUsagePriceTier,
                    '> ${NumberFormat.decimalPattern(l.localeName).format(rates.threshold)}',
                  ),
              ] else
                line(l.mediaPricingRequest, _cost(price, fixed.toDouble())),
              line(
                l.timePricingPeriods,
                quote.period?.label ?? l.timePricingRegular,
              ),
              const IosRowDivider(indent: 12),
              line(l.statsPageCostColumn, _cost(price, quote.micros)),
            ],
          ),
        ],
        IosSectionFooter(text: l.timePricingSampleHint),
      ],
    );
  }
}
