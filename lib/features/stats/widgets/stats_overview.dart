import 'package:flutter/material.dart';

import '../../../core/models/assistant.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../home/widgets/assistant_avatar.dart';
import '../../home/widgets/model_icon.dart';
import '../models/stats_models.dart';
import '../services/stats_aggregation_service.dart';
import '../utils/stats_format.dart';
import 'stats_breakdown_cards.dart';
import 'stats_conversation_card.dart';
import 'stats_cost_card.dart';
import 'stats_heatmap.dart';
import 'stats_labels.dart';
import 'stats_model_card.dart';
import 'stats_quota_card.dart';
import 'stats_rank_card.dart';
import 'stats_section_card.dart';
import 'stats_segmented.dart';
import 'stats_trend_card.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// The statistics overview. One column on a phone, paired cards when wide.
class StatsOverview extends StatelessWidget {
  const StatsOverview({
    super.key,
    required this.snapshot,
    required this.now,
    required this.labels,
    required this.compact,
    required this.header,
    required this.dimension,
    required this.onDimensionChanged,
    required this.metric,
    required this.onMetricChanged,
    required this.heatMetric,
    required this.onHeatMetricChanged,
    required this.selectedDay,
    required this.onDaySelected,
    required this.showQuota,
    required this.assistants,
    required this.onSetPrice,
    required this.onReprice,
    required this.onCurrency,
  });

  final StatsSnapshot snapshot;
  final DateTime now;
  final StatsLabels labels;
  final bool compact;
  final Widget header;
  final StatsDimension dimension;
  final ValueChanged<StatsDimension> onDimensionChanged;
  final StatsMetric metric;
  final ValueChanged<StatsMetric> onMetricChanged;
  final StatsHeatMetric heatMetric;
  final ValueChanged<StatsHeatMetric> onHeatMetricChanged;
  final DateTime? selectedDay;
  final ValueChanged<DateTime> onDaySelected;
  final bool showQuota;

  /// By id, for the avatars of the assistant ranking.
  final Map<String, Assistant> assistants;
  final void Function(StatsModelRow model) onSetPrice;
  final VoidCallback? onReprice;
  final VoidCallback? onCurrency;

  @override
  Widget build(BuildContext context) {
    final l10n = labels.l10n;
    const gap = SizedBox(height: 12, width: 12);
    final shareMetric = snapshot.totals.defaultMetric;
    final heat = StatsAggregationService.heatmap(snapshot, heatMetric, now);
    final share = StatsAggregationService.breakdown(
      snapshot,
      dimension,
      shareMetric,
    );
    final trend = StatsAggregationService.breakdown(
      snapshot,
      dimension,
      metric,
    );
    // A slice keeps one colour in both cards, whichever metric orders them.
    final colorSlots = <String, int>{};
    for (final series in [...share.series, ...trend.series]) {
      colorSlots.putIfAbsent(series.id, () => colorSlots.length);
    }

    Widget pair(Widget left, Widget? right) {
      if (right == null) return left;
      if (compact) return Column(children: [left, gap, right]);
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left),
            gap,
            Expanded(child: right),
          ],
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        compact ? 16 : 24,
        12,
        compact ? 16 : 24,
        24,
      ),
      children: [
        header,
        StatsSectionCard(
          title: l10n.statsPageHeatmapTitle,
          trailing: StatsSegmented<StatsHeatMetric>(
            values: StatsHeatMetric.values,
            selected: heatMetric,
            labelOf: (value) => switch (value) {
              StatsHeatMetric.messages => l10n.statsPageHeatMessages,
              StatsHeatMetric.tokens => l10n.statsPageMetricTokens,
              StatsHeatMetric.cost => l10n.statsPageMetricCost,
            },
            onChanged: onHeatMetricChanged,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StatsHeatmap(
                days: heat.days,
                currency: snapshot.currency,
                selectedDay: selectedDay,
                onDaySelected: onDaySelected,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.statsPageHeatmapSummary(
                  heat.activeDays,
                  heat.longestStreak,
                ),
                style: statsSubStyle(context),
              ),
            ],
          ),
        ),
        gap,
        if (snapshot.isEmpty)
          _EmptyCard(labels: labels)
        else ...[
          StatsCostCard(
            snapshot: snapshot,
            share: share,
            colorSlots: colorSlots,
            shareMetric: shareMetric,
            dimension: dimension,
            onDimensionChanged: onDimensionChanged,
            labels: labels,
            compact: compact,
          ),
          gap,
          StatsTrendCard(
            breakdown: trend,
            colorSlots: colorSlots,
            metric: metric,
            onMetricChanged: onMetricChanged,
            dimension: dimension,
            currency: snapshot.currency,
            labels: labels,
            compact: compact,
          ),
          gap,
          pair(
            StatsPurposeCard(
              purposes: snapshot.purposes,
              currency: snapshot.currency,
              labels: labels,
              compact: compact,
            ),
            StatsCompositionCard(totals: snapshot.totals, labels: labels),
          ),
          gap,
          StatsModelCard(
            models: snapshot.models,
            currency: snapshot.currency,
            labels: labels,
            compact: compact,
            onSetPrice: onSetPrice,
          ),
          if (snapshot.conversations.isNotEmpty) ...[
            gap,
            StatsConversationCard(
              conversations: snapshot.conversations,
              totals: snapshot.totals,
              currency: snapshot.currency,
              labels: labels,
              compact: compact,
            ),
          ],
        ],
        if (showQuota) ...[gap, const StatsQuotaCard()],
        if (snapshot.modelActivity.isNotEmpty ||
            snapshot.assistantActivity.isNotEmpty ||
            snapshot.topicActivity.isNotEmpty) ...[
          gap,
          _ranks(context),
        ],
        gap,
        _Footer(
          labels: labels,
          currency: snapshot.currency,
          compact: compact,
          onReprice: snapshot.isEmpty ? null : onReprice,
          onCurrency: onCurrency,
        ),
      ],
    );
  }
}

extension on StatsOverview {
  /// What the chat history holds, the way the page ranked it before the
  /// ledger: by messages and conversations rather than requests.
  Widget _ranks(BuildContext context) {
    final l10n = labels.l10n;
    final muted = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.62);
    final cards = [
      StatsRankCard(
        title: l10n.statsPageModelUsageTitle,
        leftHeader: l10n.statsPageModelColumn,
        rightHeader: l10n.statsPageMessagesColumn,
        entries: [
          for (final row in snapshot.modelActivity)
            StatsRankEntry(
              label: labels.model(row.providerId, row.id),
              count: row.count,
              leading: CurrentModelIcon(
                key: ValueKey('stats-rank-model-${row.providerId}-${row.id}'),
                providerKey: row.providerId,
                modelId: row.id,
                size: 20,
                withBackground: false,
                iconScale: .8,
              ),
            ),
        ],
      ),
      StatsRankCard(
        title: l10n.statsPageAssistantUsageTitle,
        leftHeader: l10n.statsPageAssistantColumn,
        rightHeader: l10n.statsPageTopicsColumn,
        entries: [
          for (final row in snapshot.assistantActivity)
            StatsRankEntry(
              label: labels.assistant(row.id),
              count: row.count,
              leading: AssistantAvatar(
                key: ValueKey('stats-rank-assistant-${row.id}'),
                assistant: assistants[row.id],
                fallbackName: labels.assistant(row.id),
                size: 20,
              ),
            ),
        ],
      ),
      StatsRankCard(
        title: l10n.statsPageTopicVolumeTitle,
        leftHeader: l10n.statsPageTopicColumn,
        rightHeader: l10n.statsPageMessagesColumn,
        entries: [
          for (final row in snapshot.topicActivity)
            StatsRankEntry(
              label: (row.title ?? '').trim().isEmpty
                  ? l10n.statsPageUnknownTopic
                  : row.title!.trim(),
              count: row.count,
              leading: Icon(Lucide.MessageSquare, size: 15, color: muted),
            ),
        ],
      ),
    ];
    if (compact) {
      return Column(
        children: [
          for (final (index, card) in cards.indexed) ...[
            if (index > 0) const SizedBox(height: 12),
            card,
          ],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, card) in cards.indexed) ...[
            if (index > 0) const SizedBox(width: 12),
            Expanded(child: card),
          ],
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.labels});

  final StatsLabels labels;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return StatsSectionCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: context.appColors.surfaceCardFill,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Lucide.Coins,
                size: 20,
                color: cs.onSurface.withValues(alpha: 0.62),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              labels.l10n.statsPageEmptyTitle,
              style: statsNumberStyle(context, size: 15),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                labels.l10n.statsPageEmptyBody,
                textAlign: TextAlign.center,
                style: statsSubStyle(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.labels,
    required this.currency,
    required this.compact,
    required this.onReprice,
    required this.onCurrency,
  });

  final StatsLabels labels;
  final String currency;
  final bool compact;
  final VoidCallback? onReprice;
  final VoidCallback? onCurrency;

  @override
  Widget build(BuildContext context) {
    final l10n = labels.l10n;
    final note = Text(l10n.statsPageFootnote, style: statsSubStyle(context));
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (onCurrency != null)
          _GhostButton(
            icon: Lucide.Coins,
            label:
                '${l10n.statsPageCurrencyTitle} · '
                '${statsCurrencySymbol(currency).trim()} $currency',
            onTap: onCurrency!,
          ),
        if (onReprice != null)
          _GhostButton(
            icon: Lucide.RefreshCw,
            label: l10n.statsPageReprice,
            onTap: onReprice!,
          ),
      ],
    );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [note, const SizedBox(height: 12), actions],
      );
    }
    return Row(
      children: [
        Expanded(child: note),
        const SizedBox(width: 16),
        actions,
      ],
    );
  }
}

class _GhostButton extends StatelessWidget {
  const _GhostButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IosCardPress(
      focusable: true,
      onTap: onTap,
      baseColor: context.appColors.surfaceCardFill,
      borderRadius: BorderRadius.circular(10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: cs.onSurface.withValues(alpha: 0.82)),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: statsNumberStyle(context))),
        ],
      ),
    );
  }
}
