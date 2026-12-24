import 'dart:math';
import 'dart:convert';

import '../models/media_creation.dart';
import '../models/media_pricing.dart';

import 'package:drift/drift.dart';
import 'package:collection/collection.dart';

import '../models/usage_event.dart';
import '../models/token_usage.dart';
import '../models/time_pricing.dart';
import '../utils/model_cost.dart';
import 'app_database.dart';

/// One [UsageDayRows] row: a day's totals for one provider, model, purpose,
/// assistant and currency.
final class UsageDayTotal {
  const UsageDayTotal({
    required this.localDay,
    required this.providerId,
    required this.modelId,
    required this.purpose,
    required this.assistantId,
    required this.currency,
    required this.requests,
    required this.estimatedRequests,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheWriteTokens,
    required this.reasoningTokens,
    required this.costMicros,
    required this.speedTokens,
    required this.speedMs,
    this.imageCount = 0,
    this.videoCount = 0,
    this.videoSeconds = 0,
  });

  final int localDay;
  final String providerId;
  final String modelId;
  final UsagePurpose purpose;
  final String assistantId;

  /// Empty when the requests had no price.
  final String currency;
  final int requests;
  final int estimatedRequests;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheWriteTokens;
  final int reasoningTokens;
  final int costMicros;
  final int speedTokens;
  final int speedMs;
  final int imageCount, videoCount;
  final double videoSeconds;

  /// The same totals with the cost restated in another currency.
  UsageDayTotal withCost(int costMicros, String currency) => UsageDayTotal(
    localDay: localDay,
    providerId: providerId,
    modelId: modelId,
    purpose: purpose,
    assistantId: assistantId,
    currency: currency,
    requests: requests,
    estimatedRequests: estimatedRequests,
    inputTokens: inputTokens,
    outputTokens: outputTokens,
    cacheReadTokens: cacheReadTokens,
    cacheWriteTokens: cacheWriteTokens,
    reasoningTokens: reasoningTokens,
    costMicros: costMicros,
    speedTokens: speedTokens,
    speedMs: speedMs,
    imageCount: imageCount,
    videoCount: videoCount,
    videoSeconds: videoSeconds,
  );
}

/// A day of the activity heatmap.
final class UsageHeatDay {
  const UsageHeatDay({
    required this.localDay,
    this.messages = 0,
    this.tokens = 0,
    this.costMicros = 0,
  });

  final int localDay;
  final int messages;
  final int tokens;
  final int costMicros;
}

/// What one conversation spent on one purpose.
final class UsageConversationTotal {
  const UsageConversationTotal({
    required this.conversationId,
    required this.title,
    required this.purpose,
    required this.requests,
    required this.tokens,
    required this.costMicros,
  });

  final String conversationId;

  /// Null once the conversation has been deleted.
  final String? title;
  final UsagePurpose purpose;
  final int requests;
  final int tokens;
  final int costMicros;
}

/// One row of an activity ranking: a model or a conversation with its
/// messages, or an assistant with its conversations.
final class UsageActivityRank {
  const UsageActivityRank({
    required this.id,
    required this.count,
    this.providerId = '',
    this.title,
  });

  final String id;
  final int count;

  /// Set for a model.
  final String providerId;

  /// Set for a conversation.
  final String? title;
}

final class UsageRequestRow {
  const UsageRequestRow({
    required this.id,
    required this.localDay,
    required this.timestamp,
    required this.purpose,
    required this.providerId,
    required this.modelId,
    required this.conversationTitle,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheWriteTokens,
    required this.estimated,
    required this.status,
    required this.durationMs,
    required this.ttftMs,
    required this.costMicros,
    required this.currency,
    required this.backfilled,
    this.media,
  });

  final int id;
  final int localDay;
  final DateTime timestamp;
  final UsagePurpose purpose;
  final String providerId;
  final String modelId;
  final String? conversationTitle;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheWriteTokens;
  final bool estimated;
  final UsageStatus status;
  final int? durationMs;
  final int? ttftMs;
  final int? costMicros;
  final String? currency;
  final bool backfilled;
  final MediaUsage? media;

  /// Only annotate an event when the current schedule reproduces the
  /// recorded charge. Editing rates must not relabel a different price.
  ({int? threshold, PricePeriod? period})? priceDetails(UsagePrice? price) {
    if (price == null ||
        (price.tiers.isEmpty && price.schedule == null) ||
        costMicros == null ||
        currency != price.currency ||
        media != null) {
      return null;
    }
    final usage = TokenUsage(
      promptTokens: inputTokens,
      completionTokens: outputTokens,
      cachedTokens: cacheReadTokens,
      cacheWriteTokens: cacheWriteTokens,
    );
    final quote = price.quote(usage, at: timestamp);
    if (quote.micros.round() != costMicros) return null;
    return (
      threshold: price.tiers.isEmpty
          ? null
          : price.ratesFor(inputTokens).threshold,
      period: quote.period,
    );
  }
}

final class UsageStats {
  const UsageStats({
    required this.days,
    required this.previousCostMicros,
    required this.heatmap,
    required this.conversations,
    this.modelActivity = const [],
    this.assistantActivity = const [],
    this.topicActivity = const [],
  });

  /// Every day row inside the requested range, in the currency it was
  /// charged in.
  final List<UsageDayTotal> days;

  /// The display-currency cost of the range just before the requested one,
  /// or null when no comparison range was asked for.
  final int? previousCostMicros;
  final List<UsageHeatDay> heatmap;
  final List<UsageConversationTotal> conversations;

  /// Messages per model, conversations per assistant and messages per
  /// conversation in the range, busiest first. These count what is still in
  /// the chat history, not requests.
  final List<UsageActivityRank> modelActivity;
  final List<UsageActivityRank> assistantActivity;
  final List<UsageActivityRank> topicActivity;
}

typedef UsagePriceLookup =
    UsagePrice? Function(String providerId, String modelId);

typedef ConversationUsage = ({
  TokenUsage? tokens,
  ({int? micros, bool partial}) cost,
});

/// Reads and writes the usage ledger.
///
/// Requests are append-only. Every write keeps [UsageDayRows] equal to the
/// grouped requests, so readers never scan the ledger for totals.
class UsageLedgerRepository {
  UsageLedgerRepository(this._db);

  final AppDatabase _db;

  static const _insertEvent = '''
    INSERT INTO usage_event_rows (timestamp, local_day, purpose, provider_id,
      model_id, assistant_id, conversation_id, message_id, input_tokens,
      output_tokens, cache_read_tokens, cache_write_tokens, reasoning_tokens,
      estimated, status, duration_ms, ttft_ms, cost_micros, currency, media_request_id, media_usage_json)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(media_request_id) DO NOTHING;
  ''';

  // Runs immediately after _insertEvent on the same connection. Replaying a
  // recovered media receipt changes zero rows and must not increase the day.
  static const _addToDay = '''
    INSERT INTO usage_day_rows (local_day, provider_id, model_id, purpose,
      assistant_id, currency, requests, estimated_requests, input_tokens,
      output_tokens, cache_read_tokens, cache_write_tokens, reasoning_tokens,
      cost_micros, speed_tokens, speed_ms, image_count, video_count, video_seconds)
    SELECT ?, ?, ?, ?, ?, ?, 1, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?
    WHERE changes() > 0
    ON CONFLICT (local_day, provider_id, model_id, purpose, assistant_id,
      currency) DO UPDATE SET
      requests = requests + 1,
      estimated_requests = estimated_requests + excluded.estimated_requests,
      input_tokens = input_tokens + excluded.input_tokens,
      output_tokens = output_tokens + excluded.output_tokens,
      cache_read_tokens = cache_read_tokens + excluded.cache_read_tokens,
      cache_write_tokens = cache_write_tokens + excluded.cache_write_tokens,
      reasoning_tokens = reasoning_tokens + excluded.reasoning_tokens,
      cost_micros = cost_micros + excluded.cost_micros,
      speed_tokens = speed_tokens + excluded.speed_tokens,
      speed_ms = speed_ms + excluded.speed_ms,
      image_count = image_count + excluded.image_count,
      video_count = video_count + excluded.video_count,
      video_seconds = video_seconds + excluded.video_seconds;
  ''';

  /// Appends requests and their day totals in one transaction.
  Future<void> insertAll(List<UsageEvent> events) async {
    if (events.isEmpty) return;
    await _db.batch((batch) {
      for (final event in events) {
        final usage = event.usage;
        final day = event.localDay;
        final assistantId = event.assistantId?.trim() ?? '';
        final generationMs = (event.durationMs ?? 0) - (event.ttftMs ?? 0);
        final media = event.media;
        final speedKnown =
            media == null &&
            event.status == UsageStatus.ok &&
            usage.completionTokens > 0 &&
            generationMs > 0;
        batch.customStatement(_insertEvent, [
          event.timestamp.microsecondsSinceEpoch,
          day,
          event.purpose.name,
          event.providerId,
          event.modelId,
          assistantId,
          event.conversationId,
          event.messageId,
          usage.promptTokens,
          usage.completionTokens,
          usage.cachedTokens,
          usage.cacheWriteTokens,
          usage.reasoningTokens,
          event.estimated ? 1 : 0,
          event.status.name,
          event.durationMs,
          event.ttftMs,
          event.costMicros,
          event.costMicros == null ? null : event.currency,
          event.mediaRequestId,
          media == null ? null : jsonEncode(media.toJson()),
        ]);
        batch.customStatement(_addToDay, [
          day,
          event.providerId,
          event.modelId,
          event.purpose.name,
          assistantId,
          event.costMicros == null ? '' : event.currency ?? '',
          event.estimated ? 1 : 0,
          usage.promptTokens,
          usage.completionTokens,
          usage.cachedTokens,
          usage.cacheWriteTokens,
          usage.reasoningTokens,
          event.costMicros ?? 0,
          speedKnown ? usage.completionTokens : 0,
          speedKnown ? generationMs : 0,
          media?.mode == MediaMode.image ? media!.count : 0,
          media?.mode == MediaMode.video ? media!.count : 0,
          media?.seconds ?? 0.0,
        ]);
      }
    });
  }

  /// A downloaded receipt may reveal dimensions that were unavailable when
  /// the provider first returned its files. Keep the original request and day.
  Future<bool> recoverMediaReceipt(
    String id,
    MediaUsage recovered,
    ModelCost? Function(MediaUsage) priceOf,
  ) => _db.transaction(() async {
    final events = _db.usageEventRows;
    final row = await (_db.select(
      events,
    )..where((e) => e.mediaRequestId.equals(id))).getSingleOrNull();
    if (row == null) return false;
    final original = jsonDecode(row.mediaUsageJson!) as Map<String, dynamic>;
    final merged = {
      ...recovered.toJson(),
      ...original,
      if (recovered.attributes.isNotEmpty)
        'attributes': {
          ...recovered.attributes,
          ...?original['attributes'] as Map?,
        },
      if (recovered.tokens.isNotEmpty)
        'tokens': {...recovered.tokens, ...?original['tokens'] as Map?},
    };
    if (const DeepCollectionEquality().equals(merged, original)) return true;
    final media = MediaUsage.fromJson(merged);
    final cost = row.costMicros == null ? priceOf(media) : null;
    final usage = media.tokenUsage;
    await (_db.update(events)..where((e) => e.id.equals(row.id))).write(
      UsageEventRowsCompanion(
        mediaUsageJson: Value(jsonEncode(merged)),
        inputTokens: Value(usage.promptTokens),
        outputTokens: Value(usage.completionTokens),
        cacheReadTokens: Value(usage.cachedTokens),
        reasoningTokens: Value(usage.reasoningTokens),
        costMicros: cost == null
            ? const Value.absent()
            : Value((cost.amount * 1000000).round()),
        currency: cost == null ? const Value.absent() : Value(cost.currency),
      ),
    );
    await _db.customStatement(
      'DELETE FROM usage_day_rows WHERE local_day = ?',
      [row.localDay],
    );
    await _db.customStatement(
      AppDatabase.usageDayRebuildSql('WHERE local_day = ?'),
      [row.localDay],
    );
    return true;
  });

  static ({String where, List<Variable> variables}) _dayRange(
    int? dayStart,
    int? dayEnd, {
    String column = 'local_day',
  }) {
    final clauses = [
      if (dayStart != null) '$column >= ?',
      if (dayEnd != null) '$column <= ?',
    ];
    return (
      where: clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}',
      variables: [
        if (dayStart != null) Variable<int>(dayStart),
        if (dayEnd != null) Variable<int>(dayEnd),
      ],
    );
  }

  /// SQL for a row's cost in the display currency. A cost charged in a
  /// currency with no known rate is omitted from sums.
  static String _displayCost(UsageCurrency currency, [String table = '']) {
    final cases = [
      for (final code in UsageCurrency.supported)
        if (currency.rate(code) case final rate?)
          "WHEN '$code' THEN ${table}cost_micros * $rate",
    ];
    return cases.isEmpty
        ? 'NULL'
        : 'CASE ${table}currency ${cases.join(' ')} END';
  }

  /// All recorded requests for this conversation, including unpriced ones.
  /// Only cost needs the conversation ranking's rounding per purpose.
  Future<ConversationUsage> conversationUsage(
    String conversationId, {
    bool includeTokens = true,
    UsageCurrency? currency,
  }) async {
    assert(includeTokens || currency != null);
    const tokenSums = '''
      SUM(input_tokens) AS input_tokens,
      SUM(output_tokens) AS output_tokens,
      SUM(cache_read_tokens) AS cache_read_tokens
    ''';
    const source = 'FROM usage_event_rows WHERE conversation_id = ?';
    var sql = 'SELECT $tokenSums, NULL AS total, 0 AS missing $source';
    if (currency != null) {
      final cost = _displayCost(currency);
      final tokens = includeTokens ? '$tokenSums,' : '';
      sql =
          '''
        SELECT $tokens SUM(subtotal) AS total, SUM(missing) AS missing FROM (
          SELECT $tokens CAST(ROUND(SUM($cost)) AS INTEGER) AS subtotal,
            COUNT(*) - COUNT($cost) AS missing
          $source GROUP BY purpose
        )
      ''';
    }
    final row = await _db
        .customSelect(sql, variables: [Variable<String>(conversationId)])
        .getSingle();
    final input = includeTokens ? row.readNullable<int>('input_tokens') : null;
    return (
      tokens: input == null
          ? null
          : TokenUsage(
              promptTokens: input,
              completionTokens: row.read<int>('output_tokens'),
              cachedTokens: row.read<int>('cache_read_tokens'),
            ),
      cost: (
        micros: row.readNullable<int>('total'),
        partial: (row.readNullable<int>('missing') ?? 0) > 0,
      ),
    );
  }

  /// Loads what the statistics page shows for the days [dayStart]..[dayEnd]
  /// (yyyymmdd, inclusive; null is unbounded). Costs other than [UsageStats
  /// .days] are in the display currency of [currency].
  Future<UsageStats> queryStats({
    required int? dayStart,
    required int? dayEnd,
    required int? previousDayStart,
    required int? previousDayEnd,
    required DateTime heatmapStart,
    required UsageCurrency currency,
    int conversationLimit = 50,
    int activityLimit = 300,
  }) async {
    final range = _dayRange(dayStart, dayEnd);
    // The overview rounds each converted day row before adding its cost.
    final dayCost =
        'CAST(COALESCE(SUM(ROUND(${_displayCost(currency)})), 0) '
        'AS INTEGER)';
    final eventCost =
        'CAST(ROUND(COALESCE(SUM(${_displayCost(currency, 'e.')}), 0)) '
        'AS INTEGER)';
    final dayRows = await _db
        .customSelect(
          'SELECT * FROM usage_day_rows ${range.where} ORDER BY local_day;',
          variables: range.variables,
        )
        .get();

    int? previousCost;
    if (previousDayStart != null && previousDayEnd != null) {
      final row = await _db
          .customSelect(
            'SELECT $dayCost AS cost FROM usage_day_rows '
            'WHERE local_day >= ? AND local_day <= ?;',
            variables: [
              Variable<int>(previousDayStart),
              Variable<int>(previousDayEnd),
            ],
          )
          .getSingle();
      previousCost = row.read<int>('cost');
    }

    final heatStartDay = usageLocalDay(heatmapStart);
    final heatUsage = await _db
        .customSelect(
          '''
      SELECT local_day, SUM(input_tokens + output_tokens) AS tokens,
        $dayCost AS cost
      FROM usage_day_rows WHERE local_day >= ? GROUP BY local_day;
    ''',
          variables: [Variable<int>(heatStartDay)],
        )
        .get();
    // Reads only idx_messages_timestamp.
    final heatMessages = await _db
        .customSelect(
          '''
      SELECT CAST(strftime('%Y%m%d', timestamp / 1000000.0, 'unixepoch',
          'localtime') AS INTEGER) AS local_day, COUNT(*) AS messages
      FROM message_rows WHERE timestamp >= ? GROUP BY local_day;
    ''',
          variables: [Variable<int>(heatmapStart.microsecondsSinceEpoch)],
        )
        .get();
    final heat = <int, UsageHeatDay>{
      for (final row in heatUsage)
        row.read<int>('local_day'): UsageHeatDay(
          localDay: row.read<int>('local_day'),
          tokens: row.read<int>('tokens'),
          costMicros: row.read<int>('cost'),
        ),
    };
    for (final row in heatMessages) {
      final day = row.read<int>('local_day');
      final usage = heat[day];
      heat[day] = UsageHeatDay(
        localDay: day,
        messages: row.read<int>('messages'),
        tokens: usage?.tokens ?? 0,
        costMicros: usage?.costMicros ?? 0,
      );
    }

    final eventRange = _dayRange(dayStart, dayEnd, column: 'e.local_day');
    final conversationRows = await _db
        .customSelect(
          '''
      WITH ranked AS (
        SELECT e.conversation_id AS id, $eventCost AS cost,
          SUM(e.input_tokens + e.output_tokens) AS tokens
        FROM usage_event_rows e
        ${eventRange.where.isEmpty ? 'WHERE' : '${eventRange.where} AND'}
          e.conversation_id IS NOT NULL
        GROUP BY e.conversation_id
        ORDER BY cost DESC, tokens DESC LIMIT ?
      )
      SELECT e.conversation_id AS id, c.title AS title, e.purpose AS purpose,
        COUNT(*) AS requests,
        SUM(e.input_tokens + e.output_tokens) AS tokens, $eventCost AS cost
      FROM usage_event_rows e
      JOIN ranked r ON r.id = e.conversation_id
      LEFT JOIN conversation_rows c ON c.id = e.conversation_id
      ${eventRange.where}
      GROUP BY e.conversation_id, e.purpose;
    ''',
          variables: [
            ...eventRange.variables,
            Variable<int>(conversationLimit),
            ...eventRange.variables,
          ],
        )
        .get();

    final start = dayStart == null
        ? null
        : usageDayDate(dayStart).microsecondsSinceEpoch;
    final end = dayEnd == null
        ? null
        : usageDayDate(dayEnd + 1).microsecondsSinceEpoch;
    String between(String column) => [
      if (start != null) 'AND $column >= ?',
      if (end != null) 'AND $column < ?',
    ].join(' ');
    final bounds = [
      if (start != null) Variable<int>(start),
      if (end != null) Variable<int>(end),
    ];
    final modelRows = await _db
        .customSelect(
          '''
      SELECT m.model_id AS model, COALESCE(TRIM(m.provider_id), '') AS provider,
        COUNT(*) AS count
      FROM message_rows m
      WHERE NULLIF(TRIM(m.model_id), '') IS NOT NULL ${between('m.timestamp')}
      GROUP BY model, provider ORDER BY count DESC, model LIMIT ?;
    ''',
          variables: [...bounds, Variable<int>(activityLimit)],
        )
        .get();
    final assistantRows = await _db
        .customSelect(
          '''
      SELECT COALESCE(TRIM(assistant_id), '') AS assistant, COUNT(*) AS count
      FROM conversation_rows WHERE 1 = 1 ${between('created_at')}
      GROUP BY assistant ORDER BY count DESC, assistant LIMIT ?;
    ''',
          variables: [...bounds, Variable<int>(activityLimit)],
        )
        .get();
    final topicRows = await _db
        .customSelect(
          '''
      SELECT c.id AS id, c.title AS title, COUNT(*) AS count
      FROM message_rows m JOIN conversation_rows c ON c.id = m.conversation_id
      WHERE 1 = 1 ${between('m.timestamp')}
      GROUP BY c.id ORDER BY count DESC, c.id LIMIT ?;
    ''',
          variables: [...bounds, Variable<int>(activityLimit)],
        )
        .get();

    return UsageStats(
      modelActivity: [
        for (final row in modelRows)
          UsageActivityRank(
            id: row.read<String>('model'),
            providerId: row.read<String>('provider'),
            count: row.read<int>('count'),
          ),
      ],
      assistantActivity: [
        for (final row in assistantRows)
          UsageActivityRank(
            id: row.read<String>('assistant'),
            count: row.read<int>('count'),
          ),
      ],
      topicActivity: [
        for (final row in topicRows)
          UsageActivityRank(
            id: row.read<String>('id'),
            title: row.read<String>('title'),
            count: row.read<int>('count'),
          ),
      ],
      days: [for (final row in dayRows) _dayTotal(row)],
      previousCostMicros: previousCost,
      heatmap: heat.values.toList(growable: false),
      conversations: [
        for (final row in conversationRows)
          UsageConversationTotal(
            conversationId: row.read<String>('id'),
            title: row.readNullable<String>('title'),
            purpose: UsagePurpose.parse(row.read<String>('purpose')),
            requests: row.read<int>('requests'),
            tokens: row.read<int>('tokens'),
            costMicros: row.read<int>('cost'),
          ),
      ],
    );
  }

  static UsageDayTotal _dayTotal(QueryRow row) => UsageDayTotal(
    localDay: row.read<int>('local_day'),
    providerId: row.read<String>('provider_id'),
    modelId: row.read<String>('model_id'),
    purpose: UsagePurpose.parse(row.read<String>('purpose')),
    assistantId: row.read<String>('assistant_id'),
    currency: row.read<String>('currency'),
    requests: row.read<int>('requests'),
    estimatedRequests: row.read<int>('estimated_requests'),
    inputTokens: row.read<int>('input_tokens'),
    outputTokens: row.read<int>('output_tokens'),
    cacheReadTokens: row.read<int>('cache_read_tokens'),
    cacheWriteTokens: row.read<int>('cache_write_tokens'),
    reasoningTokens: row.read<int>('reasoning_tokens'),
    costMicros: row.read<int>('cost_micros'),
    speedTokens: row.read<int>('speed_tokens'),
    speedMs: row.read<int>('speed_ms'),
    imageCount: row.read<int>('image_count'),
    videoCount: row.read<int>('video_count'),
    videoSeconds: row.read<double>('video_seconds'),
  );

  // Coalesce footers built in the same frame. The ledger is indexed by day,
  // so looking up each visible reply separately would scan it once per reply.
  final _pendingMessages = <String>{};
  Future<Map<String, List<TokenUsage>>>? _pendingRequests;

  Future<List<TokenUsage>> messageRequests(String messageId) async {
    _pendingMessages.add(messageId);
    final batch = _pendingRequests ??= Future(_readMessageRequests);
    return (await batch)[messageId] ?? const [];
  }

  Future<Map<String, List<TokenUsage>>> _readMessageRequests() async {
    final ids = _pendingMessages.toList();
    _pendingMessages.clear();
    _pendingRequests = null;
    final rows = await _db
        .customSelect(
          '''
      SELECT message_id, timestamp, input_tokens, output_tokens, cache_read_tokens, cache_write_tokens
      FROM usage_event_rows
      WHERE message_id IN (${List.filled(ids.length, '?').join(',')})
        AND source = 'live' AND media_usage_json IS NULL
        AND purpose IN ('chat', 'toolRound', 'scheduled', 'subagent')
      ORDER BY id;
      ''',
          variables: [for (final id in ids) Variable<String>(id)],
        )
        .get();
    final grouped = <String, List<TokenUsage>>{};
    for (final row in rows) {
      (grouped[row.read<String>('message_id')] ??= []).add(_requestTokens(row));
    }
    return grouped;
  }

  static TokenUsage _requestTokens(QueryRow row) => TokenUsage(
    dispatchedAtMicros: row.read<int>('timestamp'),
    promptTokens: row.read<int>('input_tokens'),
    completionTokens: row.read<int>('output_tokens'),
    cachedTokens: row.read<int>('cache_read_tokens'),
    cacheWriteTokens: row.read<int>('cache_write_tokens'),
  );

  /// One page of requests, newest day first. Pass the last row as [after] to
  /// continue. Within a day they run in the order they were recorded, which
  /// the day index already keeps.
  Future<List<UsageRequestRow>> queryRequests({
    required int? dayStart,
    required int? dayEnd,
    UsagePurpose? purpose,
    UsageRequestRow? after,
    int limit = 50,
  }) async {
    final range = _dayRange(dayStart, dayEnd, column: 'e.local_day');
    final clauses = [
      if (range.where.isNotEmpty) range.where.substring('WHERE '.length),
      if (purpose != null) 'e.purpose = ?',
      if (after != null) '(e.local_day < ? OR (e.local_day = ? AND e.id < ?))',
    ];
    final rows = await _db
        .customSelect(
          '''
      SELECT e.*, c.title AS conversation_title
      FROM usage_event_rows e
      LEFT JOIN conversation_rows c ON c.id = e.conversation_id
      ${clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}'}
      ORDER BY e.local_day DESC, e.id DESC LIMIT ?;
    ''',
          variables: [
            ...range.variables,
            if (purpose != null) Variable<String>(purpose.name),
            if (after != null) ...[
              Variable<int>(after.localDay),
              Variable<int>(after.localDay),
              Variable<int>(after.id),
            ],
            Variable<int>(limit),
          ],
        )
        .get();
    return [
      for (final row in rows)
        UsageRequestRow(
          id: row.read<int>('id'),
          localDay: row.read<int>('local_day'),
          timestamp: DateTime.fromMicrosecondsSinceEpoch(
            row.read<int>('timestamp'),
          ),
          purpose: UsagePurpose.parse(row.read<String>('purpose')),
          providerId: row.read<String>('provider_id'),
          modelId: row.read<String>('model_id'),
          conversationTitle: row.readNullable<String>('conversation_title'),
          inputTokens: row.read<int>('input_tokens'),
          outputTokens: row.read<int>('output_tokens'),
          cacheReadTokens: row.read<int>('cache_read_tokens'),
          cacheWriteTokens: row.read<int>('cache_write_tokens'),
          estimated: row.read<bool>('estimated'),
          status:
              UsageStatus.values.asNameMap()[row.read<String>('status')] ??
              UsageStatus.ok,
          durationMs: row.readNullable<int>('duration_ms'),
          ttftMs: row.readNullable<int>('ttft_ms'),
          costMicros: row.readNullable<int>('cost_micros'),
          currency: row.readNullable<String>('currency'),
          backfilled: row.read<String>('source') == 'backfill',
          media: _readMedia(row),
        ),
    ];
  }

  static MediaUsage? _readMedia(QueryRow row) {
    final raw = row.readNullable<String>('media_usage_json');
    return raw == null ? null : MediaUsage.fromJson(jsonDecode(raw) as Map);
  }

  static const _backfillPricedKey = 'usage_backfill_priced_v1';

  /// Seeds the ledger from imported messages it has no request for: those
  /// of [conversationIds], or every message when the whole database was just
  /// imported. Anything narrower than the import would count local copies
  /// (a duplicated conversation) as new requests.
  Future<void> backfillFromMessages([Iterable<String>? conversationIds]) {
    final ids = conversationIds?.toList();
    if (ids != null && ids.isEmpty) return Future.value();
    return _db.transaction(() async {
      if (ids == null) {
        await _db.customStatement(AppDatabase.usageLedgerBackfillSql());
      } else {
        const chunk = 500;
        for (var i = 0; i < ids.length; i += chunk) {
          final part = ids.sublist(i, min(i + chunk, ids.length));
          await _db.customStatement(
            AppDatabase.usageLedgerBackfillSql(
              'AND m.conversation_id IN '
              "(${List.filled(part.length, '?').join(', ')})",
            ),
            part,
          );
        }
      }
      await _db.customStatement('DELETE FROM usage_day_rows;');
      await _db.customStatement(AppDatabase.usageDayRebuildSql());
      await _db.customStatement(
        'DELETE FROM chat_storage_meta_rows WHERE key = ?;',
        [_backfillPricedKey],
      );
    });
  }

  /// Prices the requests seeded from messages, once per backfill. The
  /// backfill runs in SQL and cannot resolve model prices itself. Requests
  /// recorded live keep the cost, or the lack of one, they finished with.
  Future<void> priceBackfillOnce(UsagePriceLookup priceOf) async {
    final done = await _db
        .customSelect(
          'SELECT 1 FROM chat_storage_meta_rows WHERE key = ?;',
          variables: [const Variable<String>(_backfillPricedKey)],
        )
        .getSingleOrNull();
    if (done != null) return;
    await _db.transaction(() async {
      await reprice(
        dayStart: null,
        dayEnd: null,
        priceOf: priceOf,
        onlyMissing: true,
        onlyBackfill: true,
      );
      await _db.customStatement(
        'INSERT OR IGNORE INTO chat_storage_meta_rows (key, value) '
        "VALUES (?, '1');",
        [_backfillPricedKey],
      );
    });
  }

  static const _aggregateReply = r'''
    COALESCE(json_extract(m.extras_json, '$."tokens.requests"'), 1) > 1
      AND json_type(m.extras_json, '$."tokens.byRequest"') IS NULL
  ''';

  /// An imported row can hold a whole reply from before per-request counts
  /// were saved. Recover its boundaries where possible. Leave an ambiguous
  /// aggregate alone since dispatch counts can include unsuccessful retries.
  Future<void> _repriceIndividually(
    UsagePrice price,
    String filter,
    List<Object> args,
  ) async {
    var after = 0;
    while (true) {
      final rows = await _db
          .customSelect(
            '''
        SELECT id, timestamp, input_tokens, output_tokens, cache_read_tokens, cache_write_tokens,
          CASE WHEN source = 'backfill' THEN (
            SELECT extras_json FROM message_rows m
            WHERE m.id = usage_event_rows.message_id
              AND $_aggregateReply
          ) END AS aggregate_extras
        FROM usage_event_rows
        WHERE $filter AND id > ?
          -- Deleting an imported message can erase the only evidence that
          -- its recorded total covered multiple requests. Keep its charge.
          AND (source != 'backfill' OR EXISTS (
            SELECT 1 FROM message_rows m WHERE m.id = usage_event_rows.message_id
              ${price.perRequestMicros == null || price.schedule != null ? '' : 'AND $_aggregateReply'}
          ))
        ORDER BY id LIMIT 256;
      ''',
            variables: [
              for (final arg in args) Variable(arg),
              Variable<int>(after),
            ],
          )
          .get();
      if (rows.isEmpty) return;
      await _db.batch((batch) {
        for (final row in rows) {
          after = row.read<int>('id');
          final usage = _requestTokens(row);
          final aggregate = row.readNullable<String>('aggregate_extras');
          int micros;
          if (aggregate == null ||
              (price.perRequestMicros == null && price.tiers.isEmpty)) {
            micros = price.micros(usage).round();
          } else {
            final extras = jsonDecode(aggregate) as Map;
            final last = extras['tokens.finish'];
            if (extras['tokens.requests'] != 2 ||
                last is! Map<String, dynamic>) {
              continue;
            }
            final pair = usage.splitPair(TokenUsage.fromJson(last));
            if (pair == null) continue;
            micros =
                price.micros(pair.first, at: usage.dispatchedAt).round() +
                price
                    .micros(
                      pair.last,
                      at: pair.last.dispatchedAt ?? usage.dispatchedAt,
                    )
                    .round();
          }
          batch.customStatement(
            'UPDATE usage_event_rows SET cost_micros = ?, currency = ? WHERE id = ?',
            [micros, price.currency, after],
          );
        }
      });
    }
  }

  /// Prices requests again with [priceOf] and rebuilds their day totals.
  ///
  /// With [onlyMissing], requests that already have a cost keep it. Otherwise
  /// every request whose model has a price today takes it; the rest keep the
  /// cost they had, so a deleted provider's history is not erased. [model]
  /// (provider id, model id) leaves every other model alone.
  Future<void> reprice({
    required int? dayStart,
    required int? dayEnd,
    required UsagePriceLookup priceOf,
    ModelCost? Function(String provider, String model, MediaUsage usage)?
    mediaCostOf,
    bool onlyMissing = false,
    bool onlyBackfill = false,
    (String, String)? model,
  }) async {
    final range = _dayRange(dayStart, dayEnd);
    final scope = [
      if (range.where.isNotEmpty) range.where.substring('WHERE '.length),
      if (onlyMissing) 'cost_micros IS NULL',
      if (onlyBackfill) "source = 'backfill'",
      if (model != null) 'provider_id = ? AND model_id = ?',
    ];
    final scopeValues = <Object>[
      for (final v in range.variables) v.value!,
      if (model != null) ...[model.$1, model.$2],
    ];
    final where = scope.isEmpty ? '' : 'WHERE ${scope.join(' AND ')}';
    final and = scope.isEmpty ? '' : 'AND ${scope.join(' AND ')}';
    await _db.transaction(() async {
      final models = await _db
          .customSelect(
            'SELECT DISTINCT provider_id, model_id FROM usage_event_rows '
            '$where;',
            variables: [for (final value in scopeValues) Variable(value)],
          )
          .get();
      for (final row in models) {
        final providerId = row.read<String>('provider_id');
        final modelId = row.read<String>('model_id');
        final price = priceOf(providerId, modelId);
        // A model without a price keeps whatever it was charged.
        if (price == null) continue;
        final threshold = price.tiers.firstOrNull?.threshold;
        final filter =
            'provider_id = ? AND model_id = ? AND media_usage_json IS NULL $and';
        final args = [providerId, modelId, ...scopeValues];
        if (price.schedule != null) {
          // Only scheduled models require per-row time zone conversion.
          await _repriceIndividually(price, filter, args);
          continue;
        }
        if (price.perRequestMicros case final fixed?) {
          // Live requests and already split imports are one charge per row.
          // Only older aggregate replies need the bounded recovery below.
          await _db.customStatement(
            '''
            UPDATE usage_event_rows SET cost_micros = ?, currency = ?
            WHERE $filter AND (source = 'live' OR EXISTS (
              SELECT 1 FROM message_rows m WHERE m.id = usage_event_rows.message_id
                AND NOT ($_aggregateReply)
            ));
            ''',
            [fixed, price.currency, ...args],
          );
          await _repriceIndividually(
            price,
            "$filter AND source = 'backfill'",
            args,
          );
          continue;
        }
        // The common flat/base price stays a single bulk update.
        await _db.customStatement(
          '''
          UPDATE usage_event_rows SET cost_micros = CAST(ROUND(
              MAX(input_tokens - cache_read_tokens - cache_write_tokens, 0) * ?
              + cache_read_tokens * ? + cache_write_tokens * ?
              + output_tokens * ?) AS INTEGER),
            currency = ?
          WHERE $filter ${threshold == null ? '' : 'AND input_tokens <= ?'};
        ''',
          [
            price.input,
            price.cacheRead,
            price.cacheWrite,
            price.output,
            price.currency,
            ...args,
            ?threshold,
          ],
        );
        if (threshold != null) {
          await _repriceIndividually(price, '$filter AND input_tokens > ?', [
            ...args,
            threshold,
          ]);
        }
      }
      if (mediaCostOf != null && !onlyBackfill) {
        var after = 0;
        while (true) {
          final page = await _db
              .customSelect(
                'SELECT id, provider_id, model_id, media_usage_json FROM usage_event_rows '
                'WHERE media_request_id IS NOT NULL AND id > ? $and ORDER BY id LIMIT 256',
                variables: [
                  Variable<int>(after),
                  for (final value in scopeValues) Variable(value),
                ],
              )
              .get();
          if (page.isEmpty) break;
          await _db.batch((batch) {
            for (final row in page) {
              after = row.read<int>('id');
              final cost = mediaCostOf(
                row.read<String>('provider_id'),
                row.read<String>('model_id'),
                _readMedia(row)!,
              );
              if (cost != null) {
                batch.customStatement(
                  'UPDATE usage_event_rows SET cost_micros = ?, currency = ? WHERE id = ?',
                  [(cost.amount * 1000000).round(), cost.currency, after],
                );
              }
            }
          });
        }
      }
      await _db.customStatement('DELETE FROM usage_day_rows ${range.where};', [
        for (final v in range.variables) v.value,
      ]);
      await _db.customStatement(AppDatabase.usageDayRebuildSql(range.where), [
        for (final v in range.variables) v.value,
      ]);
    });
  }
}
