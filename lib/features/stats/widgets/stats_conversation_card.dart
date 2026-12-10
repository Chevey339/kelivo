import 'package:flutter/material.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../models/stats_models.dart';
import '../utils/stats_format.dart';
import 'stats_labels.dart';
import 'stats_model_card.dart';
import 'stats_section_card.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// The conversations that spent the most. A row opens to its purposes.
class StatsConversationCard extends StatefulWidget {
  const StatsConversationCard({
    super.key,
    required this.conversations,
    required this.totals,
    required this.currency,
    required this.labels,
    required this.compact,
  });

  final List<StatsConversationRow> conversations;
  final StatsTotals totals;
  final String currency;
  final StatsLabels labels;
  final bool compact;

  @override
  State<StatsConversationCard> createState() => _StatsConversationCardState();
}

class _StatsConversationCardState extends State<StatsConversationCard> {
  static const _collapsed = 5;
  bool _expanded = false;
  String? _open;

  @override
  Widget build(BuildContext context) {
    final l10n = widget.labels.l10n;
    final rows = _expanded
        ? widget.conversations
        : widget.conversations.take(_collapsed).toList();
    final byCost = widget.totals.costMicros > 0;
    return StatsSectionCard(
      title: l10n.statsPageConversationTitle,
      trailing: widget.conversations.length > _collapsed
          ? StatsLink(
              label: _expanded
                  ? l10n.statsPageShowLess
                  : l10n.statsPageShowMore,
              onTap: () => setState(() => _expanded = !_expanded),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++)
            Container(
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : Border(
                        top: BorderSide(color: context.appColors.hairline),
                      ),
              ),
              child: _row(context, rows[i], byCost),
            ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, StatsConversationRow row, bool byCost) {
    final l10n = widget.labels.l10n;
    final cs = Theme.of(context).colorScheme;
    final open = _open == row.id;
    final value = byCost ? row.costMicros : row.tokens;
    final whole = byCost ? widget.totals.costMicros : widget.totals.tokens;
    final title = row.title == null
        ? l10n.statsPageDeletedConversation
        : row.title!.trim().isEmpty
        ? l10n.statsPageUnknownTopic
        : row.title!.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IosCardPress(
          focusable: true,
          baseColor: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          padding: const EdgeInsets.symmetric(vertical: 8),
          onTap: () => setState(() => _open = open ? null : row.id),
          child: Row(
            children: [
              Icon(
                open ? Lucide.ChevronDown : Lucide.forwardChevron(context),
                size: 16,
                color: cs.onSurface.withValues(alpha: 0.62),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: statsNumberStyle(context),
                ),
              ),
              if (!widget.compact && whole > 0)
                SizedBox(
                  width: 52,
                  child: Text(
                    formatStatsPercent(value / whole),
                    textAlign: TextAlign.right,
                    style: statsSubStyle(context),
                  ),
                ),
              SizedBox(
                width: 76,
                child: Text(
                  byCost
                      ? formatStatsCost(row.costMicros, widget.currency)
                      : formatStatsTokens(row.tokens),
                  textAlign: TextAlign.right,
                  style: statsNumberStyle(context),
                ),
              ),
            ],
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 0, 10),
            child: _detail(context, row, byCost),
          ),
      ],
    );
  }

  Widget _detail(BuildContext context, StatsConversationRow row, bool byCost) {
    final labels = widget.labels;
    final colors = context.appColors.chartSeries;
    final parts = [
      for (final purpose in row.purposes)
        if ((byCost ? purpose.costMicros : purpose.tokens) > 0) purpose,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (parts.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: SizedBox(
              height: 4,
              child: Row(
                children: [
                  for (var i = 0; i < parts.length; i++)
                    Flexible(
                      flex: byCost ? parts[i].costMicros : parts[i].tokens,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 2),
                        child: ColoredBox(
                          color: colors[i % colors.length],
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            for (final purpose in parts)
              Text(
                '${labels.purpose(purpose.purpose)} '
                '${byCost ? formatStatsCost(purpose.costMicros, widget.currency) : formatStatsTokens(purpose.tokens)}',
                style: statsSubStyle(context),
              ),
            Text(
              labels.l10n.statsPageRequestCount(formatStatsCount(row.requests)),
              style: statsSubStyle(context),
            ),
          ],
        ),
      ],
    );
  }
}
