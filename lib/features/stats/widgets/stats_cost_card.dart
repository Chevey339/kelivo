import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../theme/app_font_weights.dart';
import '../models/stats_models.dart';
import '../utils/stats_format.dart';
import 'stats_labels.dart';
import 'stats_model_card.dart';
import 'stats_section_card.dart';
import 'stats_segmented.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// The colour of the slice in [slot]. Slots past the theme's palette step
/// around the hue wheel by the golden angle, so neighbours stay apart.
Color statsSeriesColor(BuildContext context, int slot) {
  final colors = context.appColors.chartSeries;
  if (slot < colors.length) return colors[slot];
  final extra = slot - colors.length;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return HSLColor.fromAHSL(
    1,
    (extra * 137.508 + 20) % 360,
    extra.isEven ? 0.68 : 0.5,
    (dark ? 0.68 : 0.46) + (extra % 3 - 1) * 0.07,
  ).toColor();
}

/// The headline: what the range cost, and who it went to.
class StatsCostCard extends StatelessWidget {
  const StatsCostCard({
    super.key,
    required this.snapshot,
    required this.share,
    required this.colorSlots,
    required this.shareMetric,
    required this.dimension,
    required this.onDimensionChanged,
    required this.labels,
    required this.compact,
  });

  final StatsSnapshot snapshot;

  /// The range split by [dimension], measured in [shareMetric].
  final StatsBreakdown share;

  /// The colour slot of each series id, see [statsSeriesColor].
  final Map<String, int> colorSlots;
  final StatsMetric shareMetric;
  final StatsDimension dimension;
  final ValueChanged<StatsDimension> onDimensionChanged;
  final StatsLabels labels;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = labels.l10n;
    final cs = Theme.of(context).colorScheme;
    final totals = snapshot.totals;
    final change = totals.costChange;
    final rangeText = _rangeText(context);
    final dimensions = StatsSegmented<StatsDimension>(
      values: StatsDimension.values,
      selected: dimension,
      labelOf: compact ? _shortDimension : labels.dimension,
      onChanged: onDimensionChanged,
      expand: compact,
    );
    final headline = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          rangeText == null
              ? l10n.statsPageCostTitle
              : '${l10n.statsPageCostTitle} · $rangeText',
          style: statsSubStyle(context, size: compact ? 11 : 12),
        ),
        const SizedBox(height: 4),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(
              formatStatsCost(totals.costMicros, snapshot.currency),
              key: const ValueKey('stats-cost-total'),
              style: statsNumberStyle(
                context,
                size: compact ? 30 : 36,
                weight: AppFontWeights.emphasis,
              ).copyWith(height: 1.2, letterSpacing: -0.5),
            ),
            if (change != null)
              _Pill(
                text: l10n.statsPageCostChange(
                  '${change >= 0 ? '+' : '−'}'
                  '${(change.abs() * 100).toStringAsFixed(1)}%',
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: compact ? 12 : 20,
          runSpacing: 4,
          children: [
            Text(
              l10n.statsPageRequestCount(formatStatsCount(totals.requests)),
              style: statsSubStyle(context),
            ),
            Text(
              l10n.statsPageTokenCount(formatStatsTokens(totals.tokens)),
              style: statsSubStyle(context),
            ),
            if (totals.imageCount > 0)
              Text(
                l10n.creationImagesCount(totals.imageCount),
                style: statsSubStyle(context),
              ),
            if (totals.videoCount > 0)
              Text(
                l10n.statsMediaVideoCount(totals.videoCount),
                style: statsSubStyle(context),
              ),
            if (totals.videoSeconds > 0)
              Text(
                l10n.statsMediaSeconds(formatMediaSeconds(totals.videoSeconds)),
                style: statsSubStyle(context),
              ),
            if (totals.cacheHitRate case final rate?)
              Text(
                l10n.statsPageCacheHit(formatStatsPercent(rate)),
                style: statsSubStyle(context),
              ),
          ],
        ),
      ],
    );

    return StatsSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact) ...[
            headline,
            const SizedBox(height: 12),
            dimensions,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: headline),
                const SizedBox(width: 16),
                dimensions,
              ],
            ),
          if (share.series.isNotEmpty) ...[
            SizedBox(height: compact ? 12 : 16),
            _ShareStrip(share: share, colorSlots: colorSlots),
            const SizedBox(height: 12),
            _Legend(
              share: share,
              colorSlots: colorSlots,
              metric: shareMetric,
              currency: snapshot.currency,
              dimension: dimension,
              labels: labels,
              compact: compact,
            ),
          ],
          if (totals.unpricedModels > 0) ...[
            const SizedBox(height: 12),
            _Notice(
              text: totals.unpricedTokens == 0
                  ? l10n.statsMediaUnpriced(totals.unpricedModels)
                  : l10n.statsPageUnpricedNotice(
                      totals.unpricedModels,
                      formatStatsTokens(totals.unpricedTokens),
                    ),
              color: context.appColors.warning,
            ),
          ],
          if (totals.otherCurrencyRequests > 0) ...[
            const SizedBox(height: 12),
            _Notice(
              text: l10n.statsPageOtherCurrencyNotice(
                totals.otherCurrencyRequests,
              ),
              color: cs.onSurface.withValues(alpha: 0.62),
            ),
          ],
        ],
      ),
    );
  }

  String _shortDimension(StatsDimension dimension) => switch (dimension) {
    StatsDimension.provider => labels.l10n.statsPageDimensionProvider,
    StatsDimension.model => labels.l10n.statsPageModelColumn,
    StatsDimension.purpose => labels.l10n.statsPagePurposeTitle,
    StatsDimension.assistant => labels.l10n.statsPageAssistantColumn,
  };

  String? _rangeText(BuildContext context) {
    final start = snapshot.range.start;
    final end = snapshot.range.end;
    if (start == null || end == null) return null;
    final format = DateFormat.MMMd(
      Localizations.localeOf(context).toLanguageTag(),
    );
    return start == end
        ? format.format(start)
        : '${format.format(start)} – ${format.format(end)}';
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: context.appColors.surfaceCardFill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: statsSubStyle(context)),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Lucide.TriangleAlert, size: 16, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: statsNumberStyle(context))),
        ],
      ),
    );
  }
}

class _ShareStrip extends StatelessWidget {
  const _ShareStrip({required this.share, required this.colorSlots});

  final StatsBreakdown share;
  final Map<String, int> colorSlots;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: SizedBox(
        height: 10,
        child: Row(
          children: [
            for (var i = 0; i < share.series.length; i++) ...[
              if (i > 0) SizedBox(width: share.series.length > 16 ? 1 : 2),
              Flexible(
                // A sliver stays visible however small its share.
                flex: (share.series[i].total / share.total * 1000)
                    .round()
                    .clamp(share.series.length > 16 ? 2 : 4, 1000),
                child: ColoredBox(
                  color: statsSeriesColor(
                    context,
                    colorSlots[share.series[i].id]!,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatefulWidget {
  const _Legend({
    required this.share,
    required this.colorSlots,
    required this.metric,
    required this.currency,
    required this.dimension,
    required this.labels,
    required this.compact,
  });

  final StatsBreakdown share;
  final Map<String, int> colorSlots;
  final StatsMetric metric;
  final String currency;
  final StatsDimension dimension;
  final StatsLabels labels;
  final bool compact;

  @override
  State<_Legend> createState() => _LegendState();
}

class _LegendState extends State<_Legend> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final share = widget.share;
    final metric = widget.metric;
    final currency = widget.currency;
    final dimension = widget.dimension;
    final labels = widget.labels;
    final compact = widget.compact;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = compact
            ? 2
            : (constraints.maxWidth / 184).floor().clamp(2, 6);
        const gap = 16.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        final collapsed = columns * (compact ? 3 : 2);
        final shown = _expanded || share.series.length <= collapsed
            ? share.series.length
            : collapsed;
        final legend = Wrap(
          spacing: gap,
          runSpacing: compact ? 10 : 12,
          children: [
            for (var i = 0; i < shown; i++)
              SizedBox(
                width: width,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: compact ? 8 : 10,
                      height: compact ? 8 : 10,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: statsSeriesColor(
                          context,
                          widget.colorSlots[share.series[i].id]!,
                        ),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            labels.series(dimension, share.series[i]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: statsNumberStyle(context),
                          ),
                          Text(
                            '${formatStatsMetric(share.series[i].total, metric, currency)}'
                            ' · ${formatStatsPercent(share.series[i].total / share.total)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: statsSubStyle(
                              context,
                              size: compact ? 11 : 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
        if (share.series.length <= collapsed) return legend;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            legend,
            const SizedBox(height: 8),
            Center(
              child: StatsLink(
                key: const ValueKey('stats-legend-toggle'),
                label: _expanded
                    ? labels.l10n.statsPageShowLess
                    : '${labels.l10n.statsPageShowMore}'
                          ' (${share.series.length - collapsed})',
                onTap: () => setState(() => _expanded = !_expanded),
              ),
            ),
          ],
        );
      },
    );
  }
}
