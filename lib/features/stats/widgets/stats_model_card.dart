import 'package:flutter/material.dart';

import '../../../shared/widgets/ios_tactile.dart';
import '../../../theme/app_font_weights.dart';
import '../../home/widgets/model_icon.dart';
import '../models/stats_models.dart';
import '../utils/stats_format.dart';
import 'stats_labels.dart';
import 'stats_section_card.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// Per-model usage. A wide card is a table; a narrow one is a list.
class StatsModelCard extends StatefulWidget {
  const StatsModelCard({
    super.key,
    required this.models,
    required this.currency,
    required this.labels,
    required this.compact,
    required this.onSetPrice,
  });

  final List<StatsModelRow> models;
  final String currency;
  final StatsLabels labels;
  final bool compact;
  final void Function(StatsModelRow model) onSetPrice;

  @override
  State<StatsModelCard> createState() => _StatsModelCardState();
}

class _StatsModelCardState extends State<StatsModelCard> {
  static const _collapsed = 6;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final l10n = widget.labels.l10n;
    final models = _expanded
        ? widget.models
        : widget.models.take(_collapsed).toList();
    final anyEstimated = widget.models.any((model) => model.estimated);
    return StatsSectionCard(
      title: l10n.statsPageModelTitle,
      trailing: widget.models.length > _collapsed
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
          if (!widget.compact) _header(context),
          for (var i = 0; i < models.length; i++)
            Container(
              padding: EdgeInsets.symmetric(vertical: widget.compact ? 8 : 10),
              decoration: BoxDecoration(
                border: Border(
                  top: widget.compact && i == 0
                      ? BorderSide.none
                      : BorderSide(color: context.appColors.hairline),
                ),
              ),
              child: widget.compact
                  ? _compactRow(context, models[i])
                  : _wideRow(context, models[i]),
            ),
          if (anyEstimated) ...[
            const SizedBox(height: 8),
            Text(l10n.statsPageEstimatedHint, style: statsSubStyle(context)),
          ],
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final l10n = widget.labels.l10n;
    final style = statsSubStyle(context);
    Widget cell(String text, double width) => SizedBox(
      width: width,
      child: Text(text, textAlign: TextAlign.right, style: style),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(l10n.statsPageModelColumn, style: style)),
          cell(l10n.statsPageRequestsColumn, 72),
          cell(l10n.statsPageInputColumn, 84),
          cell(l10n.statsPageOutputColumn, 84),
          cell(l10n.statsPageCacheHitColumn, 84),
          cell(l10n.statsPageSpeedColumn, 104),
          cell(l10n.statsPageCostColumn, 148),
        ],
      ),
    );
  }

  Widget _identity(BuildContext context, StatsModelRow model, {Widget? sub}) {
    final labels = widget.labels;
    return Row(
      children: [
        CurrentModelIcon(
          key: ValueKey(
            'stats-model-icon-${model.providerId}-${model.modelId}',
          ),
          providerKey: model.providerId,
          modelId: model.modelId,
          size: 28,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                labels.model(model.providerId, model.modelId),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: statsNumberStyle(context, weight: AppFontWeights.medium),
              ),
              sub ??
                  Text(
                    labels.provider(model.providerId),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: statsSubStyle(context),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  /// A deleted provider has no model settings left to hold a price.
  bool _canSetPrice(StatsModelRow model) =>
      model.modelId.isNotEmpty &&
      widget.labels.providerNames.containsKey(model.providerId);

  Widget _cost(BuildContext context, StatsModelRow model) {
    final l10n = widget.labels.l10n;
    final cost = Text(
      formatStatsCost(model.costMicros, widget.currency),
      textAlign: TextAlign.right,
      style: statsNumberStyle(context),
    );
    if (!model.unpriced) return cost;
    final warning = context.appColors.warning;
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        // Priced partway through: the requests since then do have a cost.
        if (model.costMicros > 0) cost,
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: warning.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            l10n.statsPageUnpriced,
            style: TextStyle(fontSize: 12, color: warning),
          ),
        ),
        if (!widget.compact && _canSetPrice(model))
          StatsLink(
            label: l10n.statsPageSetPrice,
            onTap: () => widget.onSetPrice(model),
          ),
      ],
    );
  }

  Widget _wideRow(BuildContext context, StatsModelRow model) {
    final l10n = widget.labels.l10n;
    final approx = model.estimated ? '≈ ' : '';
    final number = statsNumberStyle(context);
    Widget cell(String text, double width, {TextStyle? style}) => SizedBox(
      width: width,
      child: Text(text, textAlign: TextAlign.right, style: style ?? number),
    );
    return Row(
      children: [
        Expanded(child: _identity(context, model)),
        cell(formatStatsCount(model.requests), 72),
        cell('$approx${formatStatsTokens(model.inputTokens)}', 84),
        cell('$approx${formatStatsTokens(model.outputTokens)}', 84),
        cell(
          model.cacheHitRate == null
              ? '—'
              : formatStatsPercent(model.cacheHitRate!),
          84,
          style: model.cacheHitRate == null ? statsSubStyle(context) : null,
        ),
        cell(
          model.tokensPerSecond == null
              ? '—'
              : l10n.statsPageSpeedValue(
                  model.tokensPerSecond!.toStringAsFixed(0),
                ),
          104,
          style: model.tokensPerSecond == null ? statsSubStyle(context) : null,
        ),
        SizedBox(width: 148, child: _cost(context, model)),
      ],
    );
  }

  Widget _compactRow(BuildContext context, StatsModelRow model) {
    final labels = widget.labels;
    final approx = model.estimated ? '≈ ' : '';
    return Row(
      children: [
        Expanded(
          child: _identity(
            context,
            model,
            sub: Text(
              '${labels.provider(model.providerId)} · '
              '${labels.l10n.statsPageRequestTimes(formatStatsCount(model.requests))} · '
              '$approx${formatStatsTokens(model.inputTokens + model.outputTokens)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: statsSubStyle(context, size: 11),
            ),
          ),
        ),
        const SizedBox(width: 12),
        if (model.unpriced && _canSetPrice(model))
          IosCardPress(
            baseColor: Colors.transparent,
            onTap: () => widget.onSetPrice(model),
            child: _cost(context, model),
          )
        else
          _cost(context, model),
      ],
    );
  }
}

/// An inline text action inside a statistics card.
class StatsLink extends StatelessWidget {
  const StatsLink({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IosCardPress(
      focusable: true,
      baseColor: Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      onTap: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: AppFontWeights.medium,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
