import '../../../core/database/usage_ledger_repository.dart';
import '../../../core/models/usage_event.dart';

enum StatsDateRangePreset {
  today,
  last7Days,
  last30Days,
  thisMonth,
  allTime,
  custom,
}

class StatsDateRange {
  const StatsDateRange._({
    required this.preset,
    required this.start,
    required this.end,
  });

  final StatsDateRangePreset preset;

  /// Calendar days, both inclusive. Null on both for all time.
  final DateTime? start;
  final DateTime? end;

  bool get isAllTime => preset == StatsDateRangePreset.allTime;

  factory StatsDateRange.of(StatsDateRangePreset preset, DateTime now) {
    final today = normalizeDate(now);
    return switch (preset) {
      StatsDateRangePreset.today => StatsDateRange._(
        preset: preset,
        start: today,
        end: today,
      ),
      StatsDateRangePreset.last7Days => StatsDateRange._(
        preset: preset,
        start: addCalendarDays(today, -6),
        end: today,
      ),
      StatsDateRangePreset.last30Days => StatsDateRange._(
        preset: preset,
        start: addCalendarDays(today, -29),
        end: today,
      ),
      StatsDateRangePreset.thisMonth => StatsDateRange._(
        preset: preset,
        start: DateTime(today.year, today.month),
        end: today,
      ),
      StatsDateRangePreset.allTime ||
      StatsDateRangePreset.custom => const StatsDateRange._(
        preset: StatsDateRangePreset.allTime,
        start: null,
        end: null,
      ),
    };
  }

  factory StatsDateRange.custom(DateTime start, DateTime end) {
    final normalizedStart = normalizeDate(start);
    final normalizedEnd = normalizeDate(end);
    if (normalizedEnd.isBefore(normalizedStart)) {
      throw ArgumentError.value(end, 'end', 'End date must not precede start');
    }
    return StatsDateRange._(
      preset: StatsDateRangePreset.custom,
      start: normalizedStart,
      end: normalizedEnd,
    );
  }

  /// The range of the same length that ends the day before this one starts.
  ({DateTime start, DateTime end})? get previous {
    final rangeStart = start;
    final rangeEnd = end;
    if (rangeStart == null || rangeEnd == null) return null;
    final days = dayCount(rangeStart, rangeEnd);
    return (
      start: addCalendarDays(rangeStart, -days),
      end: addCalendarDays(rangeStart, -1),
    );
  }

  static int dayCount(DateTime start, DateTime end) =>
      DateTime.utc(
        end.year,
        end.month,
        end.day,
      ).difference(DateTime.utc(start.year, start.month, start.day)).inDays +
      1;

  static DateTime normalizeDate(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static DateTime addCalendarDays(DateTime value, int days) =>
      DateTime(value.year, value.month, value.day + days);
}

/// What the cost, trend and share views are split by.
enum StatsDimension { provider, model, purpose, assistant }

enum StatsMetric { cost, tokens, requests }

enum StatsHeatMetric { messages, tokens, cost }

class StatsTotals {
  const StatsTotals({
    this.costMicros = 0,
    this.previousCostMicros,
    this.requests = 0,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.cacheReadTokens = 0,
    this.cacheWriteTokens = 0,
    this.reasoningTokens = 0,
    this.unpricedModels = 0,
    this.unpricedTokens = 0,
    this.otherCurrencyRequests = 0,
    this.imageCount = 0,
    this.videoCount = 0,
    this.videoSeconds = 0,
  });

  /// In the display currency. Requests without a price, or priced in another
  /// currency, are not part of it.
  final int costMicros;
  final int? previousCostMicros;
  final int requests;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheWriteTokens;
  final int reasoningTokens;
  final int unpricedModels;
  final int unpricedTokens;
  final int otherCurrencyRequests;
  final int imageCount, videoCount;
  final double videoSeconds;

  StatsMetric get defaultMetric {
    if (costMicros > 0) return StatsMetric.cost;
    if (tokens > 0 || requests == 0) return StatsMetric.tokens;
    return StatsMetric.requests;
  }

  int get tokens => inputTokens + outputTokens;
  int get uncachedInputTokens {
    final rest = inputTokens - cacheReadTokens - cacheWriteTokens;
    return rest > 0 ? rest : 0;
  }

  double? get cacheHitRate =>
      inputTokens > 0 ? cacheReadTokens / inputTokens : null;

  /// Change against the previous period, or null when it has nothing to
  /// compare with.
  double? get costChange {
    final previous = previousCostMicros;
    if (previous == null || previous <= 0) return null;
    return (costMicros - previous) / previous;
  }
}

/// One slice of a [StatsBreakdown]: a provider, model, purpose or assistant.
class StatsSeries {
  const StatsSeries({
    required this.id,
    required this.total,
    required this.buckets,
  });

  final String id;
  final num total;
  final List<num> buckets;
}

class StatsBreakdown {
  const StatsBreakdown({
    required this.buckets,
    required this.series,
    required this.total,
  });

  final List<StatsBucket> buckets;

  /// Largest first.
  final List<StatsSeries> series;
  final num total;

  num bucketTotal(int index) =>
      series.fold<num>(0, (sum, item) => sum + item.buckets[index]);
}

/// A bar of the trend: a day, or a month once the range is long.
class StatsBucket {
  const StatsBucket({required this.start, required this.monthly});

  final DateTime start;
  final bool monthly;
}

class StatsModelRow {
  const StatsModelRow({
    required this.providerId,
    required this.modelId,
    required this.requests,
    required this.estimated,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.costMicros,
    required this.unpricedRequests,
    required this.tokensPerSecond,
  });

  final String providerId;
  final String modelId;
  final int requests;

  /// Some of the counts were estimated locally.
  final bool estimated;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int costMicros;
  final int unpricedRequests;
  final double? tokensPerSecond;

  /// Some of its requests finished without a price and are not in the cost.
  bool get unpriced => unpricedRequests > 0;
  double? get cacheHitRate =>
      cacheReadTokens > 0 ? cacheReadTokens / inputTokens : null;
}

class StatsPurposeRow {
  const StatsPurposeRow({
    required this.purpose,
    required this.requests,
    required this.tokens,
    required this.costMicros,
  });

  final UsagePurpose purpose;
  final int requests;
  final int tokens;
  final int costMicros;
}

class StatsConversationRow {
  const StatsConversationRow({
    required this.id,
    required this.title,
    required this.requests,
    required this.tokens,
    required this.costMicros,
    required this.purposes,
  });

  final String id;

  /// Null once the conversation has been deleted.
  final String? title;
  final int requests;
  final int tokens;
  final int costMicros;
  final List<StatsPurposeRow> purposes;
}

class StatsHeatmapDay {
  const StatsHeatmapDay({
    required this.date,
    required this.usage,
    required this.count,
  });

  final DateTime date;
  final UsageHeatDay usage;

  /// The value of the metric used to color the cell.
  final int count;
}

class StatsHeatSeries {
  const StatsHeatSeries({
    required this.days,
    required this.activeDays,
    required this.longestStreak,
  });

  final List<StatsHeatmapDay> days;
  final int activeDays;
  final int longestStreak;
}

class StatsSnapshot {
  const StatsSnapshot({
    required this.range,
    required this.currency,
    required this.totals,
    required this.days,
    required this.buckets,
    required this.models,
    required this.purposes,
    required this.conversations,
    required this.heat,
    this.modelActivity = const [],
    this.assistantActivity = const [],
    this.topicActivity = const [],
  });

  final StatsDateRange range;
  final String currency;
  final StatsTotals totals;
  final List<UsageDayTotal> days;
  final List<StatsBucket> buckets;
  final List<StatsModelRow> models;
  final List<StatsPurposeRow> purposes;
  final List<StatsConversationRow> conversations;
  final List<UsageHeatDay> heat;

  /// What the chat history holds in the range: messages per model,
  /// conversations per assistant, messages per conversation.
  final List<UsageActivityRank> modelActivity;
  final List<UsageActivityRank> assistantActivity;
  final List<UsageActivityRank> topicActivity;

  bool get isEmpty => totals.requests == 0;
}
