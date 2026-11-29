import 'package:flutter/material.dart';

import '../models/stats_models.dart';
import '../utils/stats_format.dart';
import 'stats_labels.dart';
import 'stats_section_card.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// Where the tokens went: fresh input, cache reads and writes, output.
class StatsCompositionCard extends StatelessWidget {
  const StatsCompositionCard({
    super.key,
    required this.totals,
    required this.labels,
  });

  final StatsTotals totals;
  final StatsLabels labels;

  @override
  Widget build(BuildContext context) {
    final l10n = labels.l10n;
    final series = context.appColors.chartSeries;
    final parts = [
      (l10n.statsPageUncachedInput, totals.uncachedInputTokens, series[0]),
      (l10n.statsPageCacheRead, totals.cacheReadTokens, series[1]),
      (l10n.statsPageCacheWrite, totals.cacheWriteTokens, series[3]),
      (l10n.statsPageOutput, totals.outputTokens, series[2]),
    ];
    final all = totals.tokens;
    return StatsSectionCard(
      title: l10n.statsPageCompositionTitle,
      trailing: totals.cacheHitRate == null
          ? null
          : Text(
              l10n.statsPageCacheHit(formatStatsPercent(totals.cacheHitRate!)),
              textAlign: TextAlign.right,
              style: statsSubStyle(context),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  for (final part in parts)
                    if (part.$2 > 0)
                      Flexible(
                        flex: part.$2,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: ColoredBox(
                            color: part.$3,
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final part in parts)
            _CompositionRow(
              label: part.$1,
              tokens: part.$2,
              share: all > 0 ? part.$2 / all : 0,
              color: part.$3,
            ),
          if (totals.reasoningTokens > 0)
            _CompositionRow(
              label: l10n.statsPageReasoning,
              tokens: totals.reasoningTokens,
              share: all > 0 ? totals.reasoningTokens / all : 0,
              secondary: true,
            ),
          const SizedBox(height: 8),
          Text(l10n.statsPageCacheHint, style: statsSubStyle(context)),
        ],
      ),
    );
  }
}

class _CompositionRow extends StatelessWidget {
  const _CompositionRow({
    required this.label,
    required this.tokens,
    required this.share,
    this.color,
    this.secondary = false,
  });

  final String label;
  final int tokens;
  final double share;
  final Color? color;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final style = secondary
        ? statsSubStyle(context, size: 13)
        : statsNumberStyle(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.appColors.hairline)),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          Text(formatStatsTokens(tokens), style: style),
          SizedBox(
            width: 52,
            child: Text(
              formatStatsPercent(share),
              textAlign: TextAlign.right,
              style: statsSubStyle(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// What the requests were for. Shows the spend that never became a message.
class StatsPurposeCard extends StatelessWidget {
  const StatsPurposeCard({
    super.key,
    required this.purposes,
    required this.currency,
    required this.labels,
    required this.compact,
  });

  final List<StatsPurposeRow> purposes;
  final String currency;
  final StatsLabels labels;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = labels.l10n;
    final byCost = purposes.any((row) => row.costMicros > 0);
    final peak = purposes.fold<int>(0, (max, row) {
      final value = byCost ? row.costMicros : row.tokens;
      return value > max ? value : max;
    });
    return StatsSectionCard(
      title: l10n.statsPagePurposeTitle,
      trailing: compact
          ? null
          : Text(
              l10n.statsPagePurposeHint,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: statsSubStyle(context),
            ),
      child: Column(
        children: [
          for (var i = 0; i < purposes.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                border: i == purposes.length - 1
                    ? null
                    : Border(
                        bottom: BorderSide(color: context.appColors.hairline),
                      ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: compact ? 72 : 88,
                    child: Text(
                      labels.purpose(purposes[i].purpose),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: statsNumberStyle(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Meter(
                      value: peak == 0
                          ? 0
                          : (byCost
                                    ? purposes[i].costMicros
                                    : purposes[i].tokens) /
                                peak,
                    ),
                  ),
                  if (!compact) ...[
                    SizedBox(
                      width: 72,
                      child: Text(
                        l10n.statsPageRequestTimes(
                          formatStatsCount(purposes[i].requests),
                        ),
                        textAlign: TextAlign.right,
                        style: statsSubStyle(context),
                      ),
                    ),
                    // Without a cost the last column already shows tokens.
                    if (byCost)
                      SizedBox(
                        width: 60,
                        child: Text(
                          formatStatsTokens(purposes[i].tokens),
                          textAlign: TextAlign.right,
                          style: statsSubStyle(context),
                        ),
                      ),
                  ],
                  SizedBox(
                    width: 72,
                    child: Text(
                      byCost
                          ? formatStatsCost(purposes[i].costMicros, currency)
                          : formatStatsTokens(purposes[i].tokens),
                      textAlign: TextAlign.right,
                      style: statsNumberStyle(context),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Meter extends StatelessWidget {
  const _Meter({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        height: 4,
        child: Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(color: context.appColors.surfaceCardFill),
            ),
            FractionallySizedBox(
              widthFactor: value.clamp(0.015, 1.0),
              child: ColoredBox(
                color: Theme.of(context).colorScheme.primary,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
