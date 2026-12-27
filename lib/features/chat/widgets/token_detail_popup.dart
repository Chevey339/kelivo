import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/database/usage_ledger_repository.dart';
import '../../../core/models/token_usage.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/subagent/delegation.dart';
import '../../../core/services/usage/usage_recorder.dart';
import '../../../core/utils/model_cost.dart';
import '../../../core/utils/token_format.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart';
import '../../../theme/app_semantic_colors.dart';
import '../models/message_token_usage.dart';

class TokenDetailPopup extends StatefulWidget {
  const TokenDetailPopup({
    super.key,
    required this.data,
    this.history = const [],
  });

  final MessageTokenUsage data;
  final List<TokenUsage> history;

  @override
  State<TokenDetailPopup> createState() => _TokenDetailPopupState();
}

class _TokenDetailPopupState extends State<TokenDetailPopup> {
  bool? _selectedScope;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final data = widget.data;
    final model = context.select<SettingsProvider, TokenUsageModel>(
      data.resolveModel,
    );
    final defaultScope = context.select<SettingsProvider, bool>(
      (s) => s.showTotalTokens,
    );
    final conversationId = data.conversationId;
    final (showTokens, currency) = context
        .select<SettingsProvider, (bool, UsageCurrency?)>(
          (s) => (
            s.showConversationTokens,
            s.showConversationCost ? s.usageCurrency : null,
          ),
        );
    final wholeTurn = _selectedScope ?? defaultScope;
    final u = data.forScope(wholeTurn);
    final number = NumberFormat.decimalPattern(l.localeName);
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = cs.onSurface.withValues(alpha: dark ? .58 : .64);
    final secondary = cs.onSurface.withValues(alpha: .76);
    final hairline = cs.outlineVariant.withValues(alpha: dark ? .12 : .08);
    final plain = cs.onSurface.withValues(alpha: dark ? .26 : .20);
    final small = TextStyle(fontSize: 11, height: 16 / 11, color: muted);
    final input = [
      (
        label: l.statsPageCacheHitColumn,
        count: u.cachedTokens,
        color: cs.primary,
        percent: u.promptTokens > 0
            ? formatCacheHitRate(u.cachedTokens / u.promptTokens)
            : null,
      ),
      (
        label: l.statsPageCacheWrite,
        count: u.cacheWriteTokens,
        color: cs.primary.withValues(alpha: .42),
        percent: null,
      ),
      (
        label: l.tokenUsageUncached,
        count: u.promptTokens - u.cachedTokens - u.cacheWriteTokens,
        color: plain,
        percent: null,
      ),
    ];
    final output = [
      (
        label: l.tokenUsageThinking,
        count: u.reasoningTokens,
        color: cs.tertiary,
        percent: null,
      ),
      (
        label: l.tokenUsageAnswer,
        count: u.completionTokens - u.reasoningTokens,
        color: plain,
        percent: null,
      ),
    ];
    final timing = [
      if ((data.requests ?? 0) > 1)
        (l.tokenUsageRequests, number.format(data.requests)),
      if (data.firstResponseMs case final ms? when ms >= 0)
        (
          l.tokenUsageFirstResponse,
          l.tokenDetailDuration((ms / 1000).toStringAsFixed(2)),
        ),
      if (data.firstTokenMs case final ms? when ms >= 0)
        (
          l.tokenUsageFirstOutput,
          l.tokenDetailDuration((ms / 1000).toStringAsFixed(2)),
        ),
      if (data.durationMs case final ms? when ms > 0)
        (
          l.statsPageDurationColumn,
          l.tokenDetailDuration((ms / 1000).toStringAsFixed(1)),
        ),
      if (data.speed case final speed?)
        (l.tokenUsageSpeed, l.tokenDetailSpeed(speed.toStringAsFixed(1))),
    ];
    final last = data.last ?? (data.requests == 1 ? data.turn : null);
    final contextTokens = last?.totalTokens ?? 0;
    final cost = data.costForScope(
      wholeTurn,
      model.price,
      history: widget.history,
    );
    final total = number.format(
      u.totalTokens + (wholeTurn ? data.subtaskTokens : 0),
    );
    final totalLabel = l.tokenDetailTotalTokens(total);
    final unit = totalLabel.split(total);
    final divider = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Divider(height: 1, thickness: 1, color: hairline),
    );

    return Semantics(
      container: true,
      label: l.tokenUsageDetails,
      child: Container(
        width: 264,
        decoration: BoxDecoration(
          color: dark && !context.appColors.layered
              ? cs.surfaceContainer
              : context.overlaySurface,
          border: Border.all(color: hairline),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: cs.shadow.withValues(alpha: dark ? .40 : .12),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: cs.shadow.withValues(alpha: dark ? .30 : .06),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.all(12),
          child: DefaultTextStyle(
            style: DefaultTextStyle.of(context).style.copyWith(
              fontSize: 12,
              height: 20 / 12,
              fontWeight: FontWeight.w400,
              letterSpacing: 0,
              color: secondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (data.canSwitchScope) ...[
                  SlidingSegmentedTabs(
                    tabs: [
                      SegmentedTab(label: l.tokenUsageLastRequest),
                      SegmentedTab(label: l.tokenUsageWholeTurn),
                    ],
                    index: wholeTurn ? 1 : 0,
                    onChanged: (index) =>
                        setState(() => _selectedScope = index == 1),
                    compact: true,
                    fitLabels: true,
                    height: 26,
                    borderRadius: 8,
                    labelStyle: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w400,
                    ),
                    foregroundColor: secondary,
                    backgroundColor: cs.onSurface.withValues(
                      alpha: dark ? .10 : .05,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                DefaultTextStyle.merge(
                  style: TextStyle(
                    fontSize: 13,
                    height: 20 / 13,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: Text(l.tokenUsageTotal)),
                      Flexible(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              if (unit.first.isNotEmpty)
                                TextSpan(
                                  text: unit.first,
                                  style: small.copyWith(
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                              TextSpan(text: total),
                              if (unit.length > 1)
                                TextSpan(
                                  text: unit.last,
                                  style: small.copyWith(
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                            ],
                          ),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ),
                if (model.window case final window?
                    when window > 0 && contextTokens > 0)
                  Text(
                    l.tokenUsageContext(
                      tokenPercent(contextTokens, window),
                      formatTokenCount(window, round: true),
                    ),
                    textAlign: TextAlign.end,
                    style: small,
                  ),
                if (u.promptTokens > 0 ||
                    u.cachedTokens > 0 ||
                    u.cacheWriteTokens > 0)
                  _Breakdown(
                    label: l.statsPageInputColumn,
                    count: u.promptTokens,
                    format: number,
                    parts: u.cachedTokens > 0 || u.cacheWriteTokens > 0
                        ? input
                        : const [],
                  ),
                if (u.completionTokens > 0 || u.reasoningTokens > 0)
                  _Breakdown(
                    label: l.statsPageOutputColumn,
                    count: u.completionTokens,
                    format: number,
                    parts: u.reasoningTokens > 0 ? output : const [],
                  ),
                if (timing.isNotEmpty) divider,
                for (final (label, value) in timing)
                  _UsageRow(label: label, value: value),
                if (cost != null) ...[
                  divider,
                  _UsageRow(
                    label: l.statsPageCostColumn,
                    value: cost.amount,
                    heading: true,
                  ),
                  if (cost.thresholds.isNotEmpty)
                    _UsageRow(
                      label: l.tokenUsagePriceTier,
                      value: [
                        for (final threshold
                            in cost.thresholds.toList()..sort())
                          threshold == 0
                              ? l.tokenUsageBaseTier
                              : '> ${number.format(threshold)}',
                      ].join(' · '),
                    ),
                  if (cost.periods.isNotEmpty)
                    _UsageRow(
                      label: l.timePricingTitle,
                      value: cost.periods
                          .map((p) => p?.label ?? l.timePricingRegular)
                          .join(' · '),
                    ),
                  if (cost.savings case final savings?)
                    Text(
                      l.tokenUsageCacheSavings(savings),
                      textAlign: TextAlign.end,
                      style: small,
                    ),
                ],
                if (conversationId != null &&
                    (showTokens || currency != null) &&
                    !context.read<ChatService>().isTemporaryConversation(
                      conversationId,
                    )) ...[
                  if (showTokens || cost == null) divider,
                  _ConversationTotals(
                    key: ValueKey((conversationId, showTokens, currency)),
                    conversationId: conversationId,
                    showTokens: showTokens,
                    currency: currency,
                    number: number,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConversationTotals extends StatefulWidget {
  const _ConversationTotals({
    required super.key,
    required this.conversationId,
    required this.showTokens,
    required this.currency,
    required this.number,
  });

  final String conversationId;
  final bool showTokens;
  final UsageCurrency? currency;
  final NumberFormat number;

  @override
  State<_ConversationTotals> createState() => _ConversationTotalsState();
}

class _ConversationTotalsState extends State<_ConversationTotals> {
  late final _usage = _loadUsage();

  Future<ConversationUsage> _loadUsage() async {
    final chat = context.read<ChatService>();
    final settings = context.read<SettingsProvider>();
    final id = widget.conversationId;
    // Live and imported subagent requests both count toward the parent topic.
    final parent = chat.getConversation(id)?.subagent?['parent'];
    final showTokens = widget.showTokens;
    final currency = widget.currency;
    // A reply can finish just before its batch is written to the ledger.
    final recorder = UsageRecorder.instance;
    if (recorder.isAttached) await recorder.flush();
    final ledger = await chat.usageLedger();
    if (currency != null) {
      await ledger.priceBackfillOnce(settings.usagePriceFor);
    }
    return ledger.conversationUsage(
      parent is String ? parent : id,
      includeTokens: showTokens,
      currency: currency,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    String count(int? value) =>
        value == null ? '—' : widget.number.format(value);
    Widget detail(String label, String value) => Padding(
      padding: const EdgeInsetsDirectional.only(start: 12),
      child: _UsageRow(label: label, value: value),
    );
    return FutureBuilder<ConversationUsage>(
      future: _usage,
      builder: (context, snapshot) {
        final tokens = snapshot.data?.tokens;
        final cost = snapshot.data?.cost;
        final micros = cost?.micros;
        final partial = micros != null && cost!.partial;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showTokens) ...[
              Text(
                l.tokenUsageConversationTotals,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              _UsageRow(
                label: l.statsPageMetricTokens,
                value: count(tokens?.totalTokens),
                heading: true,
              ),
              detail(l.statsPageInputColumn, count(tokens?.promptTokens)),
              detail(l.statsPageOutputColumn, count(tokens?.completionTokens)),
              detail(
                l.tokenUsageCacheRate,
                tokens == null || tokens.promptTokens == 0
                    ? '—'
                    : formatCacheHitRate(
                        tokens.cachedTokens / tokens.promptTokens,
                      ),
              ),
            ],
            if (widget.currency case final currency?)
              _UsageRow(
                label: switch ((widget.showTokens, partial)) {
                  (true, true) => l.tokenUsagePricedCost,
                  (true, false) => l.statsPageCostColumn,
                  (false, true) => l.tokenUsagePricedConversationCost,
                  (false, false) => l.tokenUsageConversationCost,
                },
                value: micros == null
                    ? '—'
                    : formatModelCost(
                        ModelCost(
                          amount: micros / 1000000,
                          currency: currency.display,
                        ),
                      ),
              ),
          ],
        );
      },
    );
  }
}

typedef _Part = ({String label, int count, Color color, String? percent});

class _Breakdown extends StatelessWidget {
  const _Breakdown({
    required this.label,
    required this.count,
    required this.parts,
    required this.format,
  });
  final String label;
  final int count;
  final List<_Part> parts;
  final NumberFormat format;

  @override
  Widget build(BuildContext context) {
    final visible = parts.where((p) => p.count > 0).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _UsageRow(label: label, value: format.format(count), heading: true),
          if (visible.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final total = visible.fold(0, (sum, p) => sum + p.count);
                  final available = math.max(
                    0.0,
                    constraints.maxWidth - 2 * (visible.length - 1),
                  );
                  // Reserve a visible sliver for tiny nonzero segments, as in the design.
                  final minimum = math.min(3.0, available / visible.length);
                  final lengths = [
                    for (final p in visible) available * p.count / total,
                  ];
                  final extra = lengths.fold(
                    0.0,
                    (sum, w) => sum + math.max(0.0, w - minimum),
                  );
                  final room = available - minimum * visible.length;
                  return Row(
                    children: [
                      for (final (i, p) in visible.indexed) ...[
                        if (i > 0) const SizedBox(width: 2),
                        Container(
                          width:
                              minimum +
                              (extra > 0
                                  ? math.max(0.0, lengths[i] - minimum) *
                                        room /
                                        extra
                                  : 0),
                          height: 6,
                          decoration: BoxDecoration(
                            color: p.color,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
            for (final p in visible)
              _UsageRow(
                label: p.label,
                value: format.format(p.count),
                color: p.color,
                percent: p.percent,
              ),
          ],
        ],
      ),
    );
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({
    required this.label,
    required this.value,
    this.heading = false,
    this.color,
    this.percent,
  });
  final String label, value;
  final Color? color;
  final String? percent;
  final bool heading;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final weight = heading ? FontWeight.w500 : FontWeight.w400;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (color != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: label),
                      if (percent != null)
                        TextSpan(
                          text: '  $percent',
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurface.withValues(alpha: .62),
                          ),
                        ),
                    ],
                  ),
                  style: TextStyle(
                    color: heading ? cs.onSurface : null,
                    fontWeight: weight,
                  ),
                ),
              ),
            ],
          ),
        ),
        Flexible(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 8),
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(color: cs.onSurface, fontWeight: weight),
            ),
          ),
        ),
      ],
    );
  }
}
