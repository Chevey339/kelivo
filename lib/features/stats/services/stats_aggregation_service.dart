import '../../../core/database/usage_ledger_repository.dart';
import '../../../core/models/usage_event.dart';
import '../../../core/utils/model_cost.dart';
import '../models/stats_models.dart';

/// Shapes the ledger's day totals into what the statistics page draws.
/// Everything here is pure and cheap: the day table is already small.
class StatsAggregationService {
  /// Past this many days the trend draws months instead of days.
  static const maxDailyBuckets = 62;

  static StatsSnapshot buildSnapshot({
    required DateTime now,
    required StatsDateRange range,
    required UsageCurrency currency,
    required UsageStats stats,
  }) {
    // A cost charged in another currency joins the rest once a rate is known.
    final display = currency.display;
    final days = [
      for (final day in stats.days)
        if (day.currency.isNotEmpty &&
            day.currency != display &&
            currency.rate(day.currency) != null)
          day.withCost(
            (day.costMicros * currency.rate(day.currency)!).round(),
            display,
          )
        else
          day,
    ];
    var cost = 0;
    var requests = 0;
    var input = 0;
    var output = 0;
    var cacheRead = 0;
    var cacheWrite = 0;
    var reasoning = 0;
    var unpricedTokens = 0;
    var otherCurrency = 0;
    final models = <(String, String), _ModelSum>{};
    final purposes = <UsagePurpose, _PurposeSum>{};
    for (final day in days) {
      final priced = day.currency == display;
      requests += day.requests;
      input += day.inputTokens;
      output += day.outputTokens;
      cacheRead += day.cacheReadTokens;
      cacheWrite += day.cacheWriteTokens;
      reasoning += day.reasoningTokens;
      if (priced) {
        cost += day.costMicros;
      } else if (day.currency.isEmpty) {
        unpricedTokens += day.inputTokens + day.outputTokens;
      } else {
        otherCurrency += day.requests;
      }
      (models[(day.providerId, day.modelId)] ??= _ModelSum()).add(day, priced);
      (purposes[day.purpose] ??= _PurposeSum()).add(day, priced);
    }

    final modelRows = [
      for (final entry in models.entries)
        StatsModelRow(
          providerId: entry.key.$1,
          modelId: entry.key.$2,
          requests: entry.value.requests,
          estimated: entry.value.estimated > 0,
          inputTokens: entry.value.input,
          outputTokens: entry.value.output,
          cacheReadTokens: entry.value.cacheRead,
          costMicros: entry.value.cost,
          unpricedRequests: entry.value.unpriced,
          tokensPerSecond: entry.value.speedMs > 0
              ? entry.value.speedTokens * 1000 / entry.value.speedMs
              : null,
        ),
    ]..sort(_byCostThenTokens);

    final conversations = <String, List<UsageConversationTotal>>{};
    for (final row in stats.conversations) {
      (conversations[row.conversationId] ??= []).add(row);
    }

    return StatsSnapshot(
      range: range,
      currency: display,
      totals: StatsTotals(
        costMicros: cost,
        previousCostMicros: stats.previousCostMicros,
        requests: requests,
        inputTokens: input,
        outputTokens: output,
        cacheReadTokens: cacheRead,
        cacheWriteTokens: cacheWrite,
        reasoningTokens: reasoning,
        unpricedModels: modelRows.where((row) => row.unpriced).length,
        unpricedTokens: unpricedTokens,
        otherCurrencyRequests: otherCurrency,
      ),
      days: days,
      buckets: _buckets(now, range, days),
      models: modelRows,
      purposes: [
        for (final entry in purposes.entries)
          StatsPurposeRow(
            purpose: entry.key,
            requests: entry.value.requests,
            tokens: entry.value.tokens,
            costMicros: entry.value.cost,
          ),
      ]..sort(_purposeOrder),
      conversations:
          [
            for (final entry in conversations.entries)
              StatsConversationRow(
                id: entry.key,
                title: entry.value.first.title,
                requests: entry.value.fold(0, (sum, row) => sum + row.requests),
                tokens: entry.value.fold(0, (sum, row) => sum + row.tokens),
                costMicros: entry.value.fold(
                  0,
                  (sum, row) => sum + row.costMicros,
                ),
                purposes: [
                  for (final row in entry.value)
                    StatsPurposeRow(
                      purpose: row.purpose,
                      requests: row.requests,
                      tokens: row.tokens,
                      costMicros: row.costMicros,
                    ),
                ]..sort(_purposeOrder),
              ),
          ]..sort((a, b) {
            final byCost = b.costMicros.compareTo(a.costMicros);
            return byCost != 0 ? byCost : b.tokens.compareTo(a.tokens);
          }),
      heat: stats.heatmap,
      modelActivity: stats.modelActivity,
      assistantActivity: stats.assistantActivity,
      topicActivity: stats.topicActivity,
    );
  }

  static int _byCostThenTokens(StatsModelRow a, StatsModelRow b) {
    final byCost = b.costMicros.compareTo(a.costMicros);
    if (byCost != 0) return byCost;
    return (b.inputTokens + b.outputTokens).compareTo(
      a.inputTokens + a.outputTokens,
    );
  }

  static int _purposeOrder(StatsPurposeRow a, StatsPurposeRow b) {
    final byCost = b.costMicros.compareTo(a.costMicros);
    return byCost != 0 ? byCost : b.tokens.compareTo(a.tokens);
  }

  static List<StatsBucket> _buckets(
    DateTime now,
    StatsDateRange range,
    List<UsageDayTotal> days,
  ) {
    final today = StatsDateRange.normalizeDate(now);
    final end = range.end ?? today;
    final start =
        range.start ?? (days.isEmpty ? end : usageDayDate(days.first.localDay));
    if (StatsDateRange.dayCount(start, end) <= maxDailyBuckets) {
      return [
        for (
          var day = start;
          !day.isAfter(end);
          day = StatsDateRange.addCalendarDays(day, 1)
        )
          StatsBucket(start: day, monthly: false),
      ];
    }
    return [
      for (
        var month = DateTime(start.year, start.month);
        !month.isAfter(end);
        month = DateTime(month.year, month.month + 1)
      )
        StatsBucket(start: month, monthly: true),
    ];
  }

  static String _key(UsageDayTotal day, StatsDimension dimension) =>
      switch (dimension) {
        StatsDimension.provider => day.providerId,
        // The same model id under two providers is two models.
        StatsDimension.model => '${day.providerId}\u0000${day.modelId}',
        StatsDimension.purpose => day.purpose.name,
        StatsDimension.assistant => day.assistantId,
      };

  static (String providerId, String modelId) splitModelKey(String key) {
    final cut = key.indexOf('\u0000');
    return (key.substring(0, cut), key.substring(cut + 1));
  }

  static num _value(UsageDayTotal day, StatsMetric metric, String currency) =>
      switch (metric) {
        StatsMetric.cost => day.currency == currency ? day.costMicros : 0,
        StatsMetric.tokens => day.inputTokens + day.outputTokens,
        StatsMetric.requests => day.requests,
      };

  /// Splits the range by [dimension], measured in [metric], keeping the
  /// [limit] largest slices apart.
  static StatsBreakdown breakdown(
    StatsSnapshot snapshot,
    StatsDimension dimension,
    StatsMetric metric, {
    int limit = 5,
  }) {
    final buckets = snapshot.buckets;
    final monthly = buckets.isNotEmpty && buckets.first.monthly;
    final index = <int, int>{
      for (var i = 0; i < buckets.length; i++)
        (monthly
                ? buckets[i].start.year * 100 + buckets[i].start.month
                : usageLocalDay(buckets[i].start)):
            i,
    };
    final sums = <String, List<num>>{};
    for (final day in snapshot.days) {
      final value = _value(day, metric, snapshot.currency);
      if (value == 0) continue;
      final bucket = index[monthly ? day.localDay ~/ 100 : day.localDay];
      if (bucket == null) continue;
      final values = sums[_key(day, dimension)] ??= List<num>.filled(
        buckets.length,
        0,
      );
      values[bucket] += value;
    }
    final series = [
      for (final entry in sums.entries)
        StatsSeries(
          id: entry.key,
          total: entry.value.fold<num>(0, (sum, value) => sum + value),
          buckets: entry.value,
        ),
    ]..sort((a, b) => b.total.compareTo(a.total));
    if (series.length > limit) {
      final rest = List<num>.filled(buckets.length, 0);
      for (final item in series.skip(limit - 1)) {
        for (var i = 0; i < rest.length; i++) {
          rest[i] += item.buckets[i];
        }
      }
      series
        ..removeRange(limit - 1, series.length)
        ..add(
          StatsSeries(
            id: StatsSeries.restId,
            total: rest.fold<num>(0, (sum, value) => sum + value),
            buckets: rest,
          ),
        );
    }
    return StatsBreakdown(
      buckets: buckets,
      series: series,
      total: series.fold<num>(0, (sum, item) => sum + item.total),
    );
  }

  /// The last year of activity, one entry per day, measured in [metric].
  static StatsHeatSeries heatmap(
    StatsSnapshot snapshot,
    StatsHeatMetric metric,
    DateTime now,
  ) {
    final byDay = {for (final day in snapshot.heat) day.localDay: day};
    final today = StatsDateRange.normalizeDate(now);
    final days = <StatsHeatmapDay>[];
    var active = 0;
    var streak = 0;
    var longest = 0;
    for (
      var date = StatsDateRange.addCalendarDays(today, -364);
      !date.isAfter(today);
      date = StatsDateRange.addCalendarDays(date, 1)
    ) {
      final day = byDay[usageLocalDay(date)];
      final count = day == null
          ? 0
          : switch (metric) {
              StatsHeatMetric.messages => day.messages,
              StatsHeatMetric.tokens => day.tokens,
              StatsHeatMetric.cost => day.costMicros,
            };
      days.add(StatsHeatmapDay(date: date, count: count));
      if (count > 0) {
        active++;
        streak++;
        if (streak > longest) longest = streak;
      } else {
        streak = 0;
      }
    }
    return StatsHeatSeries(
      days: days,
      activeDays: active,
      longestStreak: longest,
    );
  }
}

class _ModelSum {
  int requests = 0;
  int estimated = 0;
  int input = 0;
  int output = 0;
  int cacheRead = 0;
  int cost = 0;
  int unpriced = 0;
  int speedTokens = 0;
  int speedMs = 0;

  void add(UsageDayTotal day, bool priced) {
    requests += day.requests;
    estimated += day.estimatedRequests;
    input += day.inputTokens;
    output += day.outputTokens;
    cacheRead += day.cacheReadTokens;
    speedTokens += day.speedTokens;
    speedMs += day.speedMs;
    if (priced) cost += day.costMicros;
    if (day.currency.isEmpty) unpriced += day.requests;
  }
}

class _PurposeSum {
  int requests = 0;
  int tokens = 0;
  int cost = 0;

  void add(UsageDayTotal day, bool priced) {
    requests += day.requests;
    tokens += day.inputTokens + day.outputTokens;
    if (priced) cost += day.costMicros;
  }
}
