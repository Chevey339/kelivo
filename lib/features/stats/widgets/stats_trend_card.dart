import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../theme/app_font_weights.dart';
import '../models/stats_models.dart';
import '../utils/stats_format.dart';
import 'stats_cost_card.dart';
import 'stats_labels.dart';
import 'stats_section_card.dart';
import 'stats_segmented.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// Usage over the range, one stacked bar per day (or month).
class StatsTrendCard extends StatelessWidget {
  const StatsTrendCard({
    super.key,
    required this.breakdown,
    required this.colorSlots,
    required this.metric,
    required this.onMetricChanged,
    required this.dimension,
    required this.currency,
    required this.labels,
    required this.compact,
  });

  final StatsBreakdown breakdown;
  final Map<String, int> colorSlots;
  final StatsMetric metric;
  final ValueChanged<StatsMetric> onMetricChanged;
  final StatsDimension dimension;
  final String currency;
  final StatsLabels labels;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return StatsSectionCard(
      title: labels.l10n.statsPageTrendTitle,
      trailing: StatsSegmented<StatsMetric>(
        values: StatsMetric.values,
        selected: metric,
        labelOf: labels.metric,
        onChanged: onMetricChanged,
      ),
      child: SizedBox(
        height: compact ? 160 : 220,
        child: _TrendChart(
          breakdown: breakdown,
          colorSlots: colorSlots,
          metric: metric,
          dimension: dimension,
          currency: currency,
          labels: labels,
          compact: compact,
        ),
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({
    required this.breakdown,
    required this.colorSlots,
    required this.metric,
    required this.dimension,
    required this.currency,
    required this.labels,
    required this.compact,
  });

  final StatsBreakdown breakdown;
  final Map<String, int> colorSlots;
  final StatsMetric metric;
  final StatsDimension dimension;
  final String currency;
  final StatsLabels labels;
  final bool compact;

  /// The slices a bar's tooltip names before it sums up the rest.
  static const _tooltipRows = 8;

  Color _color(BuildContext context, StatsSeries series) =>
      statsSeriesColor(context, colorSlots[series.id]!);

  String _format(num value) => formatStatsMetric(value, metric, currency);

  /// The smallest round number at or above [value], for the axis top.
  static double _niceCeil(double value) {
    if (value <= 0) return 1;
    final magnitude = math.pow(10, (math.log(value) / math.ln10).floor());
    final scaled = value / magnitude;
    const steps = [1, 1.5, 2, 3, 4, 5, 8, 10];
    return steps.firstWhere((step) => scaled <= step) * magnitude.toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final buckets = breakdown.buckets;
    final locale = Localizations.localeOf(context).toLanguageTag();
    var peak = 0.0;
    for (var i = 0; i < buckets.length; i++) {
      peak = math.max(peak, breakdown.bucketTotal(i).toDouble());
    }
    final top = _niceCeil(peak);
    final axisStyle = statsSubStyle(context, size: 11);
    final labelFormat = buckets.isNotEmpty && buckets.first.monthly
        ? DateFormat.yM(locale)
        : DateFormat.Md(locale);
    // Leave room for about one label per 56 px.
    final labelEvery = math.max(
      1,
      (buckets.length / (compact ? 6 : 12)).ceil(),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final slot =
            (constraints.maxWidth - (compact ? 44 : 52)) /
            math.max(1, buckets.length);
        final barWidth = (slot * 0.5).clamp(3.0, compact ? 22.0 : 40.0);
        return BarChart(
          BarChartData(
            maxY: top,
            minY: 0,
            alignment: BarChartAlignment.spaceAround,
            barGroups: [
              for (var i = 0; i < buckets.length; i++)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: breakdown.bucketTotal(i).toDouble(),
                      width: barWidth,
                      color: Colors.transparent,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(math.min(4, barWidth / 2)),
                      ),
                      rodStackItems: _stack(context, i),
                    ),
                  ],
                ),
            ],
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: top / 2,
              getDrawingHorizontalLine: (_) =>
                  FlLine(color: colors.hairline, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: compact ? 44 : 52,
                  interval: top / 2,
                  getTitlesWidget: (value, meta) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      formatStatsAxis(value, _format),
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      style: axisStyle,
                    ),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 24,
                  getTitlesWidget: (value, meta) {
                    final index = value.toInt();
                    if (index < 0 ||
                        index >= buckets.length ||
                        (buckets.length - 1 - index) % labelEvery != 0) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        labelFormat.format(buckets[index].start),
                        maxLines: 1,
                        style: axisStyle,
                      ),
                    );
                  },
                ),
              ),
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => context.overlaySurface,
                tooltipBorder: BorderSide(color: colors.hairlineStrong),
                tooltipBorderRadius: BorderRadius.circular(10),
                tooltipPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                tooltipMargin: 6,
                maxContentWidth: compact ? 200 : 240,
                fitInsideHorizontally: true,
                fitInsideVertically: true,
                getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                    _tooltip(context, group.x, labelFormat),
              ),
            ),
          ),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      },
    );
  }

  List<BarChartRodStackItem> _stack(BuildContext context, int bucket) {
    final items = <BarChartRodStackItem>[];
    var from = 0.0;
    // Draw the largest slice at the bottom.
    for (var i = 0; i < breakdown.series.length; i++) {
      final value = breakdown.series[i].buckets[bucket].toDouble();
      if (value <= 0) continue;
      items.add(
        BarChartRodStackItem(
          from,
          from + value,
          _color(context, breakdown.series[i]),
        ),
      );
      from += value;
    }
    return items;
  }

  BarTooltipItem? _tooltip(BuildContext context, int bucket, DateFormat date) {
    final total = breakdown.bucketTotal(bucket);
    if (total <= 0) return null;
    final sub = statsSubStyle(context, size: 11).copyWith(height: 1.6);
    final present = [
      for (final series in breakdown.series)
        if (series.buckets[bucket] > 0) series,
    ];
    final named = present.length > _tooltipRows
        ? present.take(_tooltipRows - 1).toList()
        : present;
    return BarTooltipItem(
      '${date.format(breakdown.buckets[bucket].start)}   ${_format(total)}',
      statsNumberStyle(context, size: 12, weight: AppFontWeights.semibold),
      textAlign: TextAlign.left,
      children: [
        for (final series in named) ...[
          TextSpan(
            text: '\n● ',
            style: sub.copyWith(color: _color(context, series)),
          ),
          TextSpan(
            text:
                '${labels.series(dimension, series)}   '
                '${_format(series.buckets[bucket])}',
            style: sub,
          ),
        ],
        if (named.length < present.length)
          TextSpan(
            text:
                '\n${labels.l10n.statsPageOther}'
                ' (${present.length - named.length})   '
                '${_format(present.skip(named.length).fold<num>(0, (sum, series) => sum + series.buckets[bucket]))}',
            style: sub,
          ),
      ],
    );
  }
}
