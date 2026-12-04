import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/app_font_weights.dart';
import '../models/stats_models.dart';
import '../utils/stats_format.dart';

const double _heatCellSize = 11;
const double _heatCellPadding = 1.5;
const double _heatCellPitch = _heatCellSize + _heatCellPadding * 2;
const double _heatWeekGap = 1;
const double _heatMonthLabelHeight = 12;
const double _heatMonthLabelGap = 4;
const double _heatWeekdayLabelWidth = 18;
const double _heatLegendMinWidth = 170;
const double _heatMaxScale = 1.4;

class StatsHeatmap extends StatelessWidget {
  const StatsHeatmap({
    super.key,
    required this.days,
    required this.currency,
    required this.selectedDay,
    required this.onDaySelected,
  });

  /// Consecutive calendar days, oldest first.
  final List<StatsHeatmapDay> days;
  final String currency;
  final DateTime? selectedDay;
  final ValueChanged<DateTime> onDaySelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final activeCounts =
        days.where((day) => day.count > 0).map((day) => day.count).toList()
          ..sort();
    final q1 = _quantile(activeCounts, 0.25);
    final q2 = _quantile(activeCounts, 0.50);
    final q3 = _quantile(activeCounts, 0.75);

    final weeks = days
        .splitBefore((day) => day.date.weekday == DateTime.sunday)
        .toList();
    final contentWidth = _heatmapContentWidth(weeks);
    final localeName = Localizations.localeOf(context).toLanguageTag();

    final grid = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < weeks.length; i++) ...[
              _MonthLabel(week: weeks[i], localeName: localeName),
              if (i < weeks.length - 1) const SizedBox(width: _heatWeekGap),
            ],
          ],
        ),
        const SizedBox(height: _heatMonthLabelGap),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < weeks.length; i++) ...[
              Column(
                children: [
                  if (i == 0)
                    SizedBox(
                      height: (days.first.date.weekday % 7) * _heatCellPitch,
                    ),
                  for (final day in weeks[i])
                    _HeatCellSlot(
                      day: day,
                      level: _level(day.count, q1: q1, q2: q2, q3: q3),
                      currency: currency,
                      selected: day.date == selectedDay,
                      onDaySelected: onDaySelected,
                    ),
                ],
              ),
              if (i < weeks.length - 1) const SizedBox(width: _heatWeekGap),
            ],
          ],
        ),
      ],
    );
    final naturalWidth = _heatWeekdayLabelWidth + contentWidth;

    return LayoutBuilder(
      builder: (context, constraints) {
        // A year that fits is enlarged to fill a wide card; one that does
        // not scrolls, starting at the latest week.
        final fits = contentWidth > 0 && constraints.maxWidth >= naturalWidth;
        final width = fits
            ? math.min(constraints.maxWidth, naturalWidth * _heatMaxScale)
            : constraints.maxWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: width,
              child: fits
                  ? FittedBox(
                      fit: BoxFit.fitWidth,
                      alignment: Alignment.topLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _WeekdayLabels(localeName: localeName),
                          SizedBox(width: contentWidth, child: grid),
                        ],
                      ),
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _WeekdayLabels(localeName: localeName),
                        Expanded(
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(context).copyWith(
                              dragDevices: {
                                PointerDeviceKind.touch,
                                PointerDeviceKind.mouse,
                                PointerDeviceKind.trackpad,
                                PointerDeviceKind.stylus,
                              },
                            ),
                            child: SingleChildScrollView(
                              key: const PageStorageKey('stats-heatmap-scroll'),
                              scrollDirection: Axis.horizontal,
                              reverse: true,
                              child: SizedBox(width: contentWidth, child: grid),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 10),
            // The legend ends where the grid does.
            SizedBox(
              width: math.max(width, _heatLegendMinWidth),
              child: Align(
                alignment: Alignment.centerRight,
                child: _HeatmapLegend(style: _legendStyle(context), l10n: l10n),
              ),
            ),
          ],
        );
      },
    );
  }

  TextStyle _legendStyle(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TextStyle(fontSize: 11, color: cs.onSurface.withValues(alpha: 0.56));
  }

  double _heatmapContentWidth(List<List<StatsHeatmapDay>> weeks) {
    if (weeks.isEmpty) return 0;
    return weeks.length * _heatCellPitch +
        math.max(0, weeks.length - 1) * _heatWeekGap;
  }

  int _quantile(List<int> sorted, double p) {
    if (sorted.isEmpty) return 1;
    final index = (sorted.length * p).floor().clamp(0, sorted.length - 1);
    return sorted[index];
  }

  int _level(int count, {required int q1, required int q2, required int q3}) {
    if (count <= 0) return 0;
    if (count <= q1) return 1;
    if (count <= q2) return 2;
    if (count <= q3) return 3;
    return 4;
  }
}

class _WeekdayLabels extends StatelessWidget {
  const _WeekdayLabels({required this.localeName});

  final String localeName;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontSize: 10,
      height: 1,
      fontWeight: AppFontWeights.semibold,
      color: cs.onSurface.withValues(alpha: 0.46),
    );
    return SizedBox(
      width: _heatWeekdayLabelWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: _heatMonthLabelHeight + _heatMonthLabelGap),
          for (final weekday in const [
            DateTime.sunday,
            DateTime.monday,
            DateTime.tuesday,
            DateTime.wednesday,
            DateTime.thursday,
            DateTime.friday,
            DateTime.saturday,
          ])
            SizedBox(
              height: _heatCellPitch,
              child: Align(
                alignment: Alignment.centerLeft,
                child:
                    weekday == DateTime.monday ||
                        weekday == DateTime.wednesday ||
                        weekday == DateTime.friday
                    ? Text(
                        DateFormat(
                          'EEEEE',
                          localeName,
                        ).format(DateTime(2024, 1, 7 + weekday)),
                        key: ValueKey('stats-heatmap-weekday-$weekday'),
                        maxLines: 1,
                        style: style,
                      )
                    : const SizedBox.shrink(),
              ),
            ),
        ],
      ),
    );
  }
}

class _MonthLabel extends StatelessWidget {
  const _MonthLabel({required this.week, required this.localeName});

  final List<StatsHeatmapDay> week;
  final String localeName;

  @override
  Widget build(BuildContext context) {
    StatsHeatmapDay? firstOfMonth;
    for (final day in week) {
      if (day.date.day == 1) {
        firstOfMonth = day;
        break;
      }
    }
    final cs = Theme.of(context).colorScheme;
    final textStyle = TextStyle(
      fontSize: 10,
      height: 1,
      fontWeight: AppFontWeights.semibold,
      color: cs.onSurface.withValues(alpha: 0.46),
    );
    return SizedBox(
      width: 14,
      height: 12,
      child: firstOfMonth == null
          ? const SizedBox.shrink()
          : OverflowBox(
              alignment: Alignment.centerLeft,
              minWidth: 0,
              maxWidth: 44,
              child: Text(
                DateFormat.MMM(localeName).format(firstOfMonth.date),
                key: ValueKey(
                  'stats-heatmap-month-${firstOfMonth.date.year}-${firstOfMonth.date.month}',
                ),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
                style: textStyle,
              ),
            ),
    );
  }
}

class _HeatCellSlot extends StatefulWidget {
  const _HeatCellSlot({
    required this.day,
    required this.level,
    required this.currency,
    required this.selected,
    required this.onDaySelected,
  });

  final StatsHeatmapDay day;
  final int level;
  final String currency;
  final bool selected;
  final ValueChanged<DateTime> onDaySelected;

  @override
  State<_HeatCellSlot> createState() => _HeatCellSlotState();
}

class _HeatCellSlotState extends State<_HeatCellSlot> {
  late final _tooltip = GlobalKey<TooltipState>();
  Timer? _dismissTimer;
  bool _inspecting = false;

  void _showDetails() {
    _dismissTimer?.cancel();
    setState(() => _inspecting = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tooltip.currentState?.ensureTooltipVisible();
    });
  }

  void _hideDetails() {
    _dismissTimer?.cancel();
    if (_inspecting) setState(() => _inspecting = false);
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    final day = widget.day;
    final usage = day.usage;
    final details = AppLocalizations.of(context)!.statsPageHeatmapDayDetails(
      material.formatFullDate(day.date),
      material.formatDecimal(usage.messages),
      material.formatDecimal(usage.tokens),
      formatStatsCost(usage.costMicros, widget.currency),
    );
    Widget cell = Padding(
      padding: const EdgeInsets.all(_heatCellPadding),
      child: _HeatCell(level: widget.level, selected: widget.selected),
    );
    // Tooltip listens to global pointer events. Mount it only for the day
    // being inspected, so moving the mouse doesn't notify a year of tooltips.
    if (_inspecting) {
      cell = Tooltip(
        key: _tooltip,
        message: details,
        excludeFromSemantics: true,
        triggerMode: TooltipTriggerMode.manual,
        preferBelow: false,
        verticalOffset: _heatCellPitch,
        child: cell,
      );
    }
    return Semantics(
      key: ValueKey(
        'stats-heatmap-day-${day.date.year}-${day.date.month}-${day.date.day}',
      ),
      button: true,
      selected: widget.selected,
      label: details,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _showDetails(),
        onExit: (_) => _hideDetails(),
        child: Listener(
          onPointerCancel: (_) => _hideDetails(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.onDaySelected(day.date),
            onLongPress: _showDetails,
            onLongPressEnd: (_) {
              _dismissTimer = Timer(
                const Duration(milliseconds: 1500),
                _hideDetails,
              );
            },
            child: cell,
          ),
        ),
      ),
    );
  }
}

class _HeatmapLegend extends StatelessWidget {
  const _HeatmapLegend({required this.style, required this.l10n})
    : super(key: const ValueKey('stats-heatmap-legend'));

  final TextStyle style;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.statsPageHeatmapLess, style: style),
        const SizedBox(width: 6),
        for (var level = 0; level <= 4; level++) ...[
          _HeatCell(level: level, size: 10),
          const SizedBox(width: 3),
        ],
        const SizedBox(width: 3),
        Text(l10n.statsPageHeatmapMore, style: style),
      ],
    );
  }
}

class _HeatCell extends StatelessWidget {
  const _HeatCell({
    required this.level,
    this.size = _heatCellSize,
    this.selected = false,
  });

  final int level;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final alpha = switch (level) {
      0 => 0.10,
      1 => 0.25,
      2 => 0.45,
      3 => 0.68,
      _ => 0.92,
    };
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = level == 0
        ? cs.onSurface.withValues(alpha: isDark ? 0.14 : 0.12)
        : cs.primary.withValues(alpha: alpha);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
        border: selected ? Border.all(color: cs.onSurface, width: 1.5) : null,
      ),
    );
  }
}
