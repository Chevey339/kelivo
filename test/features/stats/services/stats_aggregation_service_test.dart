import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/database/usage_ledger_repository.dart';
import 'package:Kelivo/core/models/usage_event.dart';
import 'package:Kelivo/core/utils/model_cost.dart';
import 'package:Kelivo/features/stats/models/stats_models.dart';
import 'package:Kelivo/features/stats/services/stats_aggregation_service.dart';

UsageDayTotal day(
  int localDay, {
  String provider = 'p1',
  String model = 'm1',
  UsagePurpose purpose = UsagePurpose.chat,
  String currency = 'USD',
  int requests = 1,
  int input = 1000,
  int output = 100,
  int cacheRead = 0,
  int cost = 100,
}) => UsageDayTotal(
  localDay: localDay,
  providerId: provider,
  modelId: model,
  purpose: purpose,
  assistantId: '',
  currency: currency,
  requests: requests,
  estimatedRequests: 0,
  inputTokens: input,
  outputTokens: output,
  cacheReadTokens: cacheRead,
  cacheWriteTokens: 0,
  reasoningTokens: 0,
  costMicros: currency.isEmpty ? 0 : cost,
  speedTokens: output,
  speedMs: 2000,
);

void main() {
  final now = DateTime(2026, 7, 14, 9);

  StatsSnapshot snapshot(
    List<UsageDayTotal> days, {
    StatsDateRangePreset preset = StatsDateRangePreset.last7Days,
    UsageCurrency currency = const UsageCurrency(),
  }) => StatsAggregationService.buildSnapshot(
    now: now,
    range: StatsDateRange.of(preset, now),
    currency: currency,
    stats: UsageStats(
      days: days,
      previousCostMicros: 200,
      heatmap: const [
        UsageHeatDay(localDay: 20260713, messages: 3, tokens: 10),
        UsageHeatDay(localDay: 20260714, messages: 1, tokens: 20),
      ],
      conversations: const [],
    ),
  );

  test('only display-currency costs enter the total', () {
    final result = snapshot([
      day(20260713, cacheRead: 400),
      day(20260714, model: 'm2', currency: ''),
      day(20260714, model: 'm3', currency: 'CNY', cost: 900),
      day(20260714, purpose: UsagePurpose.title, input: 10, output: 1, cost: 1),
    ]);

    expect(result.totals.costMicros, 101);
    expect(result.totals.requests, 4);
    expect(result.totals.unpricedModels, 1);
    expect(result.totals.unpricedTokens, 1100);
    expect(result.totals.otherCurrencyRequests, 1);
    expect(result.totals.cacheHitRate, closeTo(400 / 3010, 1e-9));
    expect(result.totals.costChange, closeTo(-0.495, 1e-9));
    expect(result.models.first.modelId, 'm1');
    expect(result.models.first.tokensPerSecond, closeTo(25.25, 0.01));
    expect(result.purposes.map((row) => row.purpose), [
      UsagePurpose.chat,
      UsagePurpose.title,
    ]);
    expect(result.buckets, hasLength(7));
  });

  test('a cost in another currency joins the total once a rate is set', () {
    final result = snapshot([
      day(20260713),
      day(20260714, model: 'm3', currency: 'CNY', cost: 900),
    ], currency: const UsageCurrency(cnyPerUsd: 9));

    expect(result.currency, 'USD');
    expect(result.totals.costMicros, 200);
    expect(result.totals.otherCurrencyRequests, 0);
    expect(result.models.map((row) => row.costMicros), [100, 100]);
    final split = StatsAggregationService.breakdown(
      result,
      StatsDimension.model,
      StatsMetric.cost,
    );
    expect(split.total, 200);
  });

  test('a model priced partway through still counts as unpriced', () {
    final result = snapshot([day(20260713), day(20260714, currency: '')]);

    expect(result.totals.costMicros, 100);
    expect(result.totals.unpricedModels, 1);
    expect(result.totals.unpricedTokens, 1100);
    expect(result.models.single.unpriced, isTrue);
  });

  test('breakdown folds small slices and fills every bucket', () {
    final result = snapshot([
      for (var i = 0; i < 7; i++) day(20260714, model: 'm$i', cost: 100 - i),
      day(20260710, model: 'm0', cost: 5),
    ]);

    final split = StatsAggregationService.breakdown(
      result,
      StatsDimension.model,
      StatsMetric.cost,
    );
    expect(split.series, hasLength(5));
    expect(split.series.last.isRest, isTrue);
    expect(split.series.last.total, 96 + 95 + 94);
    expect(split.total, result.totals.costMicros);
    expect(split.bucketTotal(6), result.totals.costMicros - 5);
    expect(split.bucketTotal(2), 5);
    expect(StatsAggregationService.splitModelKey(split.series.first.id), (
      'p1',
      'm0',
    ));
  });

  test('a long range is bucketed by month', () {
    final result = snapshot([
      day(20260105),
      day(20260714),
    ], preset: StatsDateRangePreset.allTime);
    expect(result.buckets, hasLength(7));
    expect(result.buckets.first.monthly, isTrue);
    final split = StatsAggregationService.breakdown(
      result,
      StatsDimension.provider,
      StatsMetric.requests,
    );
    expect(split.series.single.buckets, [1, 0, 0, 0, 0, 0, 1]);
  });

  test('the heatmap covers a year and counts streaks', () {
    final heat = StatsAggregationService.heatmap(
      snapshot(const []),
      StatsHeatMetric.messages,
      now,
    );
    expect(heat.days, hasLength(365));
    expect(heat.days.last.count, 1);
    expect(heat.activeDays, 2);
    expect(heat.longestStreak, 2);
  });
}
