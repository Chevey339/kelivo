import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/database/usage_ledger_repository.dart';
import '../../../core/models/usage_event.dart';
import '../../../core/models/media_creation.dart';
import '../../../theme/app_font_weights.dart';
import '../models/stats_models.dart';
import '../utils/stats_format.dart';
import 'stats_labels.dart';
import 'stats_section_card.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

typedef StatsRequestLoader =
    Future<List<UsageRequestRow>> Function(UsageRequestRow? after, int limit);

/// Every request in the range, newest first, loaded a page at a time as the
/// list is scrolled. This is what a provider's bill is checked against.
class StatsRequestsView extends StatefulWidget {
  const StatsRequestsView({
    super.key,
    required this.range,
    required this.revision,
    required this.load,
    required this.priceOf,
    required this.labels,
    required this.compact,
    this.header,
  });

  final StatsDateRange range;

  /// Changes whenever the ledger was written; the list starts over.
  final int revision;
  final StatsRequestLoader load;
  final UsagePriceLookup priceOf;
  final StatsLabels labels;
  final bool compact;
  final Widget? header;

  @override
  State<StatsRequestsView> createState() => _StatsRequestsViewState();
}

class _StatsRequestsViewState extends State<StatsRequestsView> {
  static const _pageSize = 50;
  final List<UsageRequestRow> _rows = [];
  bool _loading = false;
  bool _done = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _loadMore();
  }

  @override
  void didUpdateWidget(covariant StatsRequestsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.range != widget.range ||
        oldWidget.revision != widget.revision) {
      _generation++;
      _rows.clear();
      _done = false;
      _loading = false;
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    _loading = true;
    final generation = _generation;
    try {
      final page = await widget.load(
        _rows.isEmpty ? null : _rows.last,
        _pageSize,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _rows.addAll(page);
        _done = page.length < _pageSize;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _done = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.labels.l10n;
    final header = widget.header;
    final lead = (header == null ? 0 : 1) + (widget.compact ? 0 : 1);
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        widget.compact ? 16 : 24,
        12,
        widget.compact ? 16 : 24,
        24,
      ),
      itemCount: lead + _rows.length + 1,
      itemBuilder: (context, index) {
        if (header != null && index == 0) return header;
        if (!widget.compact && index == lead - 1) return _columns(context);
        final row = index - lead;
        if (row == _rows.length) {
          if (!_done) {
            // Reaching the end asks for the next page.
            WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          return _rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      l10n.statsPageEmptyTitle,
                      style: statsSubStyle(context, size: 13),
                    ),
                  ),
                )
              : const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: SectionCard(
            padding: EdgeInsets.symmetric(
              horizontal: 16,
              vertical: widget.compact ? 10 : 8,
            ),
            child: widget.compact
                ? _compactRow(context, _rows[row])
                : _wideRow(context, _rows[row]),
          ),
        );
      },
    );
  }

  static const _widths = [124.0, 132.0, 76.0, 76.0, 76.0, 72.0, 92.0, 92.0];

  Widget _columns(BuildContext context) {
    final l10n = widget.labels.l10n;
    final style = statsSubStyle(context);
    Widget cell(String text, double width, {bool left = false}) => SizedBox(
      width: width,
      child: Text(
        text,
        textAlign: left ? TextAlign.left : TextAlign.right,
        style: style,
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          cell(l10n.statsPageTimeColumn, _widths[0], left: true),
          cell(l10n.statsPagePurposeTitle, _widths[1], left: true),
          Expanded(child: Text(l10n.statsPageModelColumn, style: style)),
          cell(l10n.statsPageInputColumn, _widths[2]),
          cell(l10n.statsPageCacheRead, _widths[3]),
          cell(l10n.statsPageOutputColumn, _widths[4]),
          cell(l10n.statsPageDurationColumn, _widths[5]),
          cell(l10n.statsPageSpeedColumn, _widths[6]),
          cell(l10n.statsPageCostColumn, _widths[7]),
        ],
      ),
    );
  }

  String _time(BuildContext context, DateTime time) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    return '${DateFormat.Md(locale).format(time)} '
        '${DateFormat.Hms(locale).format(time)}';
  }

  String? _status(UsageRequestRow row) => switch (row.status) {
    UsageStatus.cancelled => widget.labels.l10n.statsPageRequestStopped,
    UsageStatus.error => widget.labels.l10n.statsPageRequestFailed,
    UsageStatus.ok =>
      row.backfilled ? widget.labels.l10n.statsPageRequestBackfilled : null,
  };

  String? _speed(UsageRequestRow row) {
    final generationMs = (row.durationMs ?? 0) - (row.ttftMs ?? 0);
    if (row.media != null ||
        row.backfilled ||
        row.status != UsageStatus.ok ||
        generationMs <= 0 ||
        row.outputTokens <= 0) {
      return null;
    }
    return widget.labels.l10n.statsPageSpeedValue(
      (row.outputTokens * 1000 / generationMs).toStringAsFixed(0),
    );
  }

  String? _mediaOutput(UsageRequestRow row) {
    final media = row.media;
    if (media == null) return null;
    final l10n = widget.labels.l10n;
    if (media.mode == MediaMode.image) {
      return l10n.creationImagesCount(media.count);
    }
    return [
      l10n.statsMediaVideoCount(media.count),
      if (media.seconds case final seconds?)
        l10n.statsMediaSeconds(formatMediaSeconds(seconds)),
    ].join(' · ');
  }

  String _cost(UsageRequestRow row) {
    final micros = row.costMicros;
    if (micros == null) return widget.labels.l10n.statsPageUnpriced;
    return '${row.estimated || row.media != null && row.media!.reportedUsd == null ? '≈ ' : ''}'
        '${formatStatsCost(micros, row.currency ?? '')}';
  }

  String? _tier(UsageRequestRow row) {
    if (row.media != null || row.costMicros == null) return null;
    final details = row.priceDetails(
      widget.priceOf(row.providerId, row.modelId),
    );
    if (details == null) return null;
    final l = widget.labels.l10n;
    final labels = [
      if (details.threshold case final threshold?)
        threshold == 0
            ? l.tokenUsageBaseTier
            : '> ${NumberFormat.decimalPattern(l.localeName).format(threshold)}',
      if (details.period case final period?) period.label,
    ];
    return labels.isEmpty ? null : labels.join(' · ');
  }

  Widget _pill(BuildContext context, String text, {bool warn = false}) {
    final color = warn
        ? context.appColors.warning
        : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: warn
            ? color.withValues(alpha: 0.14)
            : context.appColors.surfaceCardFill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(fontSize: 11, color: color),
      ),
    );
  }

  Widget _wideRow(BuildContext context, UsageRequestRow row) {
    final labels = widget.labels;
    final approx = row.estimated ? '≈ ' : '';
    final number = statsNumberStyle(context);
    final sub = statsSubStyle(context);
    final status = _status(row);
    final speed = _speed(row);
    Widget cell(String? text, double width) => SizedBox(
      width: width,
      child: Text(
        text ?? '—',
        textAlign: TextAlign.right,
        style: text == null ? sub : number,
      ),
    );
    return Row(
      children: [
        SizedBox(
          width: _widths[0],
          child: Text(_time(context, row.timestamp), style: sub),
        ),
        SizedBox(
          width: _widths[1],
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _pill(context, labels.purpose(row.purpose)),
              if (status != null)
                _pill(context, status, warn: row.status != UsageStatus.ok),
            ],
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                labels.model(row.providerId, row.modelId),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: number.copyWith(fontWeight: AppFontWeights.medium),
              ),
              Text(
                [
                  labels.provider(row.providerId),
                  ?row.conversationTitle,
                  ?_mediaOutput(row),
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: sub,
              ),
            ],
          ),
        ),
        cell(
          row.media != null && row.inputTokens == 0
              ? null
              : '$approx${formatStatsTokens(row.inputTokens)}',
          _widths[2],
        ),
        cell(
          row.cacheReadTokens > 0
              ? formatStatsTokens(row.cacheReadTokens)
              : null,
          _widths[3],
        ),
        cell(
          row.media != null && row.outputTokens == 0
              ? null
              : '$approx${formatStatsTokens(row.outputTokens)}',
          _widths[4],
        ),
        cell(
          row.durationMs == null || row.backfilled
              ? null
              : '${(row.durationMs! / 1000).toStringAsFixed(1)} s',
          _widths[5],
        ),
        cell(speed, _widths[6]),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            cell(
              row.media != null || row.costMicros != null ? _cost(row) : null,
              _widths[7],
            ),
            if (_tier(row) case final tier?)
              SizedBox(
                width: _widths[7],
                child: Text(tier, textAlign: TextAlign.end, style: sub),
              ),
          ],
        ),
      ],
    );
  }

  Widget _compactRow(BuildContext context, UsageRequestRow row) {
    final labels = widget.labels;
    final approx = row.estimated ? '≈ ' : '';
    final status = _status(row);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                labels.model(row.providerId, row.modelId),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: statsNumberStyle(context, weight: AppFontWeights.medium),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              _cost(row),
              style: row.costMicros == null
                  ? statsSubStyle(context)
                  : statsNumberStyle(context),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(
                [
                  _time(context, row.timestamp),
                  labels.purpose(row.purpose),
                  ?status,
                  ?_mediaOutput(row),
                  if (row.media == null ||
                      row.inputTokens + row.outputTokens > 0)
                    '$approx${formatStatsTokens(row.inputTokens)} → '
                        '$approx${formatStatsTokens(row.outputTokens)}',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: statsSubStyle(context, size: 11),
              ),
            ),
            if (_tier(row) case final tier?)
              Flexible(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: Text(
                    tier,
                    textAlign: TextAlign.end,
                    style: statsSubStyle(context, size: 11),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
