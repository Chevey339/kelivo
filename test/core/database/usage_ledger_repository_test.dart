import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/database/usage_ledger_repository.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/chat/models/message_token_usage.dart';
import 'package:Kelivo/features/home/controllers/stream_controller.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import '../../support/business_test_harness.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/models/time_pricing.dart';
import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/models/media_pricing.dart';
import 'package:Kelivo/core/models/usage_event.dart';
import 'package:Kelivo/core/utils/model_cost.dart';

void main() {
  late Directory root;
  late File file;
  late ChatDatabaseRepository repository;
  late UsageLedgerRepository ledger;
  final day = DateTime(2026, 7, 12, 10);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('usage_ledger_');
    file = File('${root.path}/usage.sqlite');
    repository = ChatDatabaseRepository.open(file: file);
    ledger = repository.usageLedger;
  });
  tearDown(() async {
    await repository.close();
    await root.delete(recursive: true);
  });

  UsageEvent event({
    UsagePurpose purpose = UsagePurpose.chat,
    String model = 'm1',
    DateTime? at,
    int input = 1000,
    int output = 100,
    int cached = 0,
    int written = 0,
    int? cost = 500,
    String? conversationId = 'c1',
  }) => UsageEvent(
    timestamp: at ?? day,
    purpose: purpose,
    providerId: 'p1',
    modelId: model,
    usage: TokenUsage(
      promptTokens: input,
      completionTokens: output,
      cachedTokens: cached,
      cacheWriteTokens: written,
    ),
    conversationId: conversationId,
    durationMs: 3000,
    ttftMs: 1000,
    costMicros: cost,
    currency: cost == null ? null : 'USD',
  );

  Future<void> put(
    List<Conversation> conversations,
    List<ChatMessage> messages,
  ) => repository.putMigrationBatch(
    conversations: conversations,
    messages: [
      for (final (index, message) in messages.indexed)
        (message: message, messageOrder: index),
    ],
    toolEventsByMessageId: const {},
    geminiSignaturesByMessageId: const {},
  );

  Future<UsageStats> stats({
    int? start,
    int? end,
    int? previousStart,
    int? previousEnd,
    UsageCurrency currency = const UsageCurrency(),
  }) => ledger.queryStats(
    dayStart: start,
    dayEnd: end,
    previousDayStart: previousStart,
    previousDayEnd: previousEnd,
    heatmapStart: DateTime(2026),
    currency: currency,
  );

  Future<({int? micros, bool partial})> costOnly(
    String id,
    UsageCurrency currency,
  ) async => (await ledger.conversationUsage(
    id,
    includeTokens: false,
    currency: currency,
  )).cost;

  test(
    'day totals equal the requests, including ones without a chat',
    () async {
      await ledger.insertAll([
        event(),
        event(purpose: UsagePurpose.title, input: 50, output: 5, cost: 10),
        event(at: day.add(const Duration(days: 1)), cost: null),
      ]);

      final all = await stats();
      expect(all.days, hasLength(3));
      final chat = all.days.firstWhere(
        (row) => row.purpose == UsagePurpose.chat && row.currency == 'USD',
      );
      expect(chat.requests, 1);
      expect(chat.inputTokens, 1000);
      expect(chat.costMicros, 500);
      expect(chat.speedTokens, 100);
      expect(chat.speedMs, 2000);
      expect(all.days.where((row) => row.currency.isEmpty).single.requests, 1);

      final firstDay = await stats(start: 20260712, end: 20260712);
      expect(firstDay.days.map((row) => row.purpose).toSet(), {
        UsagePurpose.chat,
        UsagePurpose.title,
      });
    },
  );

  test('usage survives deleting its conversation', () async {
    await put(
      [Conversation(id: 'c1', title: 'Topic', createdAt: day, updatedAt: day)],
      [
        ChatMessage(
          id: 'm',
          role: 'assistant',
          content: 'hi',
          timestamp: day,
          conversationId: 'c1',
        ),
      ],
    );
    await ledger.insertAll([event()]);
    expect((await stats()).conversations.single.title, 'Topic');

    await repository.deleteConversation('c1');

    final after = await stats();
    expect(after.days.single.costMicros, 500);
    expect(after.conversations.single.title, isNull);
  });

  test('heatmap and period totals round each converted daily group', () async {
    await ledger.insertAll([
      for (final model in ['m1', 'm2'])
        UsageEvent(
          timestamp: day,
          purpose: UsagePurpose.chat,
          providerId: 'p1',
          modelId: model,
          usage: const TokenUsage(promptTokens: 1),
          costMicros: 3,
          currency: 'CNY',
        ),
    ]);
    final usd = await stats(
      previousStart: 20260712,
      previousEnd: 20260712,
      currency: const UsageCurrency(cnyPerUsd: 7),
    );
    expect(usd.heatmap.single.costMicros, 0);
    expect(usd.previousCostMicros, 0);
  });

  test(
    'conversation tokens cover all purposes and dates, independent of prices',
    () async {
      await ledger.insertAll([
        event(at: day.subtract(const Duration(days: 365)), cached: 400),
        event(
          purpose: UsagePurpose.toolRound,
          input: 100,
          output: 10,
          written: 30,
        ),
        event(input: 200, output: 20, cached: 100, cost: null),
        event(conversationId: 'other'),
        event(conversationId: null),
        event(conversationId: 'zero', input: 0, output: 0, cost: null),
      ]);
      final tokensOnly = await ledger.conversationUsage('c1');
      expect(tokensOnly.cost.micros, isNull);
      final both = await ledger.conversationUsage(
        'c1',
        currency: const UsageCurrency(),
      );
      expect(both.cost, (micros: 1000, partial: true));
      for (final usage in [tokensOnly, both]) {
        final tokens = usage.tokens!;
        expect(tokens.promptTokens, 1300);
        expect(tokens.completionTokens, 130);
        expect(tokens.totalTokens, 1430);
        expect(tokens.cachedTokens, 500);
      }
      expect((await ledger.conversationUsage('zero')).tokens!.totalTokens, 0);
      expect((await ledger.conversationUsage('empty')).tokens, isNull);
      expect(
        (await ledger.conversationUsage(
          'empty',
          currency: const UsageCurrency(),
        )).tokens,
        isNull,
      );
    },
  );

  test(
    'conversation cost uses all dates and purposes and distinguishes missing prices',
    () async {
      await ledger.insertAll([
        event(at: day.subtract(const Duration(days: 365))),
        event(purpose: UsagePurpose.toolRound, cost: 200),
        event(conversationId: 'other', cost: 300),
        event(conversationId: null, cost: 400),
        event(conversationId: 'free', cost: 0),
      ]);
      const usd = UsageCurrency();
      expect(await costOnly('c1', usd), (micros: 700, partial: false));
      expect(await costOnly('free', usd), (micros: 0, partial: false));
      expect((await costOnly('empty', usd)).micros, isNull);
      await ledger.insertAll([event(cost: null)]);
      expect(await costOnly('c1', usd), (micros: 700, partial: true));
      expect(
        (await costOnly('c1', const UsageCurrency(display: 'CNY'))).micros,
        isNull,
      );
    },
  );

  test('stored costs follow the display currency once a rate is set', () async {
    await ledger.insertAll([
      event(),
      UsageEvent(
        timestamp: day,
        purpose: UsagePurpose.chat,
        providerId: 'gone',
        modelId: 'm9',
        usage: const TokenUsage(promptTokens: 10, completionTokens: 1),
        conversationId: 'c1',
        costMicros: 700,
        currency: 'CNY',
      ),
    ]);

    final unconverted = await stats();
    expect(unconverted.conversations.single.costMicros, 500);
    expect(await costOnly('c1', const UsageCurrency()), (
      micros: 500,
      partial: true,
    ));

    final usd = await stats(
      start: 20260713,
      previousStart: 20260712,
      previousEnd: 20260712,
      currency: const UsageCurrency(cnyPerUsd: 7),
    );
    expect(usd.previousCostMicros, 600);
    expect(usd.heatmap.single.costMicros, 600);
    final cny = await stats(
      currency: const UsageCurrency(display: 'CNY', cnyPerUsd: 7),
    );
    expect(cny.conversations.single.costMicros, 4200);
    expect(
      await costOnly('c1', const UsageCurrency(display: 'CNY', cnyPerUsd: 7)),
      (micros: 4200, partial: false),
    );
    // Day rows stay as charged; the page converts them.
    expect(
      cny.days.map((row) => row.currency),
      unorderedEquals(['USD', 'CNY']),
    );
  });

  test(
    'a recovered generation is counted once and can be repriced without tokens',
    () async {
      final generated = UsageEvent(
        timestamp: day,
        purpose: UsagePurpose.media,
        providerId: 'p1',
        modelId: 'm1',
        usage: const TokenUsage(),
        mediaRequestId: 'receipt',
        media: const MediaUsage(mode: MediaMode.image, count: 4),
      );
      await ledger.insertAll([generated, generated, event()]);
      await ledger.insertAll([generated]);
      var days = (await stats()).days;
      expect(days.fold(0, (n, d) => n + d.requests), 2);
      expect(days.fold(0, (n, d) => n + d.imageCount), 4);
      await ledger.reprice(
        dayStart: null,
        dayEnd: null,
        priceOf: (_, _) => null,
        mediaCostOf: (_, _, media) =>
            ModelCost(amount: 0.2 * media.count, currency: 'CNY'),
      );
      days = (await stats()).days;
      expect(
        days.singleWhere((e) => e.purpose == UsagePurpose.media).costMicros,
        800000,
      );
      expect(days.fold(0, (n, d) => n + d.imageCount), 4);
      expect(days.fold(0, (n, d) => n + d.requests), 2);
    },
  );

  test(
    'a recovered fal download fills missing dimensions on the original day exactly once',
    () async {
      const original = MediaUsage(
        mode: MediaMode.image,
        count: 1,
        inputImages: 1,
        inputMegapixels: 4,
      );
      const recovered = MediaUsage(
        mode: MediaMode.image,
        count: 1,
        megapixels: 1,
      );
      const price = MediaPricing(
        MediaRate(MediaPriceUnit.megapixel, .06),
        additional: {'image.input': MediaRate(MediaPriceUnit.megapixel, .06)},
      );
      ModelCost priceOf(MediaUsage usage) =>
          ModelCost(amount: price.amount(usage)!, currency: 'USD');
      expect(
        await ledger.recoverMediaReceipt('fal-receipt', recovered, priceOf),
        isFalse,
      );
      await ledger.insertAll([
        UsageEvent(
          timestamp: day,
          purpose: UsagePurpose.media,
          providerId: 'p1',
          modelId: 'flux',
          usage: const TokenUsage(),
          mediaRequestId: 'fal-receipt',
          media: original,
        ),
      ]);
      expect(
        await ledger.recoverMediaReceipt('fal-receipt', recovered, priceOf),
        isTrue,
      );
      expect(
        await ledger.recoverMediaReceipt('fal-receipt', recovered, priceOf),
        isTrue,
      );
      final row = (await ledger.queryRequests(
        dayStart: null,
        dayEnd: null,
      )).single;
      expect(row.localDay, usageLocalDay(day));
      expect(row.media!.megapixels, 1);
      expect(row.costMicros, 300000);
      final total = (await stats()).days.single;
      expect(total.requests, 1);
      expect(total.imageCount, 1);
      expect(total.costMicros, 300000);
    },
  );

  test('flat repricing respects scope, media charges and day totals', () async {
    const price = UsagePrice.perRequest(micros: 500000, currency: 'CNY');
    await ledger.insertAll([
      event(input: 800000, cached: 500000),
      event(input: 0, output: 0, cost: null),
      event(model: 'm2', conversationId: 'other'),
      UsageEvent(
        timestamp: day,
        purpose: UsagePurpose.media,
        providerId: 'p1',
        modelId: 'm1',
        usage: const TokenUsage(),
        mediaRequestId: 'image',
        media: const MediaUsage(mode: MediaMode.image, count: 1),
        costMicros: 900000,
        currency: 'CNY',
      ),
    ]);
    Future<void> update(bool missing) => ledger.reprice(
      dayStart: usageLocalDay(day),
      dayEnd: usageLocalDay(day),
      onlyMissing: missing,
      model: ('p1', 'm1'),
      priceOf: (_, _) => price,
    );
    await update(true);
    expect(
      (await stats()).days.map((d) => d.costMicros),
      unorderedEquals([500, 500000, 500, 900000]),
    );
    await update(false);
    final days = (await stats()).days;
    expect(
      days.map((d) => d.costMicros),
      unorderedEquals([1000000, 500, 900000]),
    );
    expect(await costOnly('c1', const UsageCurrency(display: 'CNY')), (
      micros: 1000000,
      partial: false,
    ));
  });

  test(
    'SQL repricing selects tiers per request just like live pricing',
    () async {
      const price = UsagePrice(
        input: 1,
        output: 5,
        cacheRead: .1,
        cacheWrite: 1.25,
        currency: 'USD',
        tiers: [
          (
            threshold: 100000,
            input: 5,
            output: 25,
            cacheRead: .5,
            cacheWrite: 6.25,
          ),
          (
            threshold: 272000,
            input: 10,
            output: 40,
            cacheRead: 1,
            cacheWrite: 12.5,
          ),
        ],
      );
      final events = [
        for (final input in [60000, 70000, 100000, 100001, 272000, 272001])
          event(
            input: input,
            output: 200000,
            cached: 45000,
            written: 5000,
            cost: null,
          ),
      ];
      await ledger.insertAll(events);
      await ledger.reprice(
        dayStart: null,
        dayEnd: null,
        priceOf: (_, _) => price,
      );
      final rows = await ledger.queryRequests(dayStart: null, dayEnd: null);
      final costs = events.map((e) => price.micros(e.usage).round());
      expect(rows.reversed.map((r) => r.costMicros), costs);
      expect(rows.reversed.map((r) => r.priceDetails(price)?.threshold), [
        0,
        0,
        0,
        100000,
        100000,
        272000,
      ]);
      const differentPrice = UsagePrice(
        input: 2,
        output: 10,
        cacheRead: .2,
        cacheWrite: 2,
        currency: 'USD',
        tiers: [
          (
            threshold: 300000,
            input: 5,
            output: 10,
            cacheRead: .5,
            cacheWrite: 5,
          ),
        ],
      );
      expect(rows.first.priceDetails(differentPrice), isNull);
      expect(
        (await stats()).days.single.costMicros,
        costs.reduce((a, b) => a + b),
      );
    },
  );

  test('repricing rewrites costs and rebuilds the day totals', () async {
    await ledger.insertAll([
      event(cached: 400, cost: null),
      event(model: 'm2', cost: 7),
    ]);
    const price = UsagePrice(
      input: 2,
      output: 10,
      cacheRead: 0.2,
      cacheWrite: 2,
      currency: 'CNY',
    );

    await ledger.reprice(
      dayStart: null,
      dayEnd: null,
      priceOf: (provider, model) => model == 'm1' ? price : null,
    );

    final days = (await stats()).days;
    final repriced = days.firstWhere((row) => row.modelId == 'm1');
    expect(repriced.currency, 'CNY');
    expect(
      repriced.costMicros,
      price
          .micros(
            const TokenUsage(
              promptTokens: 1000,
              completionTokens: 100,
              cachedTokens: 400,
            ),
          )
          .round(),
    );
    // A model without a price keeps what it was charged.
    expect(days.firstWhere((row) => row.modelId == 'm2').costMicros, 7);
    final requests = await ledger.queryRequests(dayStart: null, dayEnd: null);
    expect(requests.map((row) => row.modelId), ['m2', 'm1']);
  });

  test(
    'looking up tool rounds ignores other purposes and other replies',
    () async {
      await ledger.insertAll([
        for (final (id, purpose, count) in [
          ('m', UsagePurpose.chat, 60000),
          ('other', UsagePurpose.chat, 99000),
          ('m', UsagePurpose.translate, 120000),
          ('m', UsagePurpose.toolRound, 70000),
        ])
          UsageEvent(
            timestamp: day,
            purpose: purpose,
            providerId: 'p',
            modelId: 'a',
            messageId: id,
            conversationId: 'c1',
            usage: TokenUsage(
              promptTokens: count,
              completionTokens: 500,
              cachedTokens: 40000,
              cacheWriteTokens: 50,
            ),
          ),
      ]);
      final (requests, other, duplicate) = await (
        ledger.messageRequests('m'),
        ledger.messageRequests('other'),
        ledger.messageRequests('m'),
      ).wait;
      expect(other.single.promptTokens, 99000);
      expect(duplicate, same(requests));
      expect(requests.map((u) => u.promptTokens), [60000, 70000]);
      expect(requests.last.cacheWriteTokens, 50);
    },
  );

  test(
    'zero-token imports require a completed usage record to count',
    () async {
      const zero = TokenUsage(promptTokens: 0, completionTokens: 0);
      await put(
        [Conversation(id: 'c1', title: 'Relay')],
        [
          for (final n in [0, 1, 2])
            ChatMessage(
              id: 'm$n',
              role: 'assistant',
              conversationId: 'c1',
              providerId: 'p1',
              modelId: 'm1',
              totalTokens: 0,
              requestCount: n == 0 ? 1 : n,
              finishUsage: n == 0 ? null : zero,
              requestUsages: n == 2 ? const [zero, zero] : const [],
            ),
        ],
      );
      await ledger.backfillFromMessages();
      await ledger.priceBackfillOnce(
        (_, _) => const UsagePrice.perRequest(micros: 500000, currency: 'CNY'),
      );
      final rows = await ledger.queryRequests(dayStart: null, dayEnd: null);
      expect(rows, hasLength(3));
      expect(rows.map((r) => r.costMicros), everyElement(500000));
      expect(
        rows.where((r) => r.purpose == UsagePurpose.toolRound),
        hasLength(1),
      );
    },
  );

  test(
    'timed repricing uses each live or imported request and rebuilds daily totals',
    () async {
      final peak = DateTime(2026, 12, 24, 11, 59);
      final low = DateTime(2026, 12, 24, 12);
      final schedule = TimePricing(
        enabled: true,
        periods: [
          PricePeriod(start: 540, end: 720, weekdays: {4}, factor: 2),
        ],
      );
      final price = UsagePrice(
        input: 1,
        output: 4,
        cacheRead: 0,
        cacheWrite: 0,
        currency: 'USD',
        schedule: schedule,
      );
      await ledger.insertAll([
        event(at: peak, cost: null),
        event(at: low, cost: 5),
      ]);
      final rounds = [
        for (final t in [peak, low])
          TokenUsage(
            promptTokens: 1000,
            completionTokens: 100,
            dispatchedAtMicros: t.microsecondsSinceEpoch,
          ),
      ];
      await put(
        [Conversation(id: 'c1', title: 'Test', createdAt: day, updatedAt: day)],
        [
          ChatMessage(
            id: 'm',
            role: 'assistant',
            conversationId: 'c1',
            providerId: 'p1',
            modelId: 'm1',
            promptTokens: 2000,
            completionTokens: 200,
            requestCount: 2,
            requestUsages: rounds,
          ),
          ChatMessage(
            id: 's',
            role: 'assistant',
            conversationId: 'c1',
            providerId: 'p1',
            modelId: 'm1',
            promptTokens: 1000,
            completionTokens: 100,
            requestCount: 1,
            finishUsage: rounds.first,
          ),
        ],
      );
      await ledger.backfillFromMessages();
      await ledger.reprice(
        dayStart: null,
        dayEnd: null,
        priceOf: (_, _) => price,
        onlyMissing: true,
      );
      final rows = await ledger.queryRequests(dayStart: null, dayEnd: null);
      expect(rows.reversed.map((r) => r.costMicros), [
        2800,
        5,
        2800,
        2800,
        1400,
      ]);
      expect(rows.last.priceDetails(price)?.period?.factor, 2);
      expect(
        (await stats()).days.fold<int>(0, (n, r) => n + r.costMicros),
        9805,
      );
      final fixed = UsagePrice.perRequest(
        micros: 10,
        currency: 'USD',
        schedule: schedule,
      );
      await ledger.reprice(
        dayStart: null,
        dayEnd: null,
        priceOf: (_, _) => fixed,
      );
      expect((await stats()).days.fold<int>(0, (n, r) => n + r.costMicros), 80);
    },
  );

  test(
    'retry counts are not charges and resuming preserves served zero-token rounds',
    () async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await settings.loaded;
      final peak = DateTime(2026, 12, 24, 11, 59);
      final low = DateTime(2026, 12, 24, 12);
      final price = UsagePrice.perRequest(
        micros: 10000,
        currency: 'CNY',
        schedule: TimePricing(
          enabled: true,
          periods: [
            PricePeriod(start: 540, end: 720, weekdays: {4}, factor: 2),
          ],
        ),
      );
      final messages = <ChatMessage>[];
      for (final resumed in [false, true]) {
        final before = ChatMessage(
          id: resumed ? 'resumed' : 'retried',
          conversationId: 'c1',
          role: 'assistant',
          providerId: 'p1',
          modelId: 'm1',
          timestamp: peak,
          requestCount: resumed ? 1 : 0,
          finishUsage: resumed
              ? TokenUsage(
                  promptTokens: 0,
                  completionTokens: 0,
                  dispatchedAtMicros: peak.microsecondsSinceEpoch,
                )
              : null,
        );
        final state = StreamingState(
          GenerationContext(
            assistantMessage: before,
            apiMessages: const [],
            userImagePaths: const [],
            providerKey: 'p1',
            modelId: 'm1',
            assistant: null,
            settings: settings,
            config: settings.getProviderConfig('p1'),
            toolDefs: const [],
            supportsReasoning: false,
            enableReasoning: false,
            streamOutput: true,
            isContinuation: resumed,
          ),
        );
        if (!resumed) state.recordRequestDispatch();
        state.recordRequestDispatch();
        state.recordStreamArrival(
          Usage(
            TokenUsage(
              promptTokens: 100,
              dispatchedAtMicros: low.microsecondsSinceEpoch,
            ),
            startsRequest: true,
          ),
        );
        final message = ChatMessage.fromJson(
          before
              .copyWith(
                promptTokens: 100,
                requestCount: state.requestCount,
                requestUsages: state.requestUsages,
                finishUsage: state.usage,
              )
              .toJson(),
        );
        expect(message.requestCount, 2);
        expect(message.requestUsages, hasLength(resumed ? 2 : 1));
        expect(
          MessageTokenUsage.fromMessage(
            message,
          ).costForScope(true, price)!.amount,
          resumed ? '¥0.03' : '¥0.01',
        );
        messages.add(message);
        // A further unserved dispatch clears the final usage marker, but
        // the previously billed requests must still survive an export.
        state.recordRequestDispatch();
        expect(state.usage, isNull);
        expect(
          state.requestUsages.map((r) => r.dispatchedAtMicros),
          message.requestUsages.map((r) => r.dispatchedAtMicros),
        );
      }
      await put([
        Conversation(id: 'c1', title: 'Test', createdAt: day, updatedAt: day),
      ], messages);
      await ledger.backfillFromMessages();
      await ledger.priceBackfillOnce((_, _) => price);
      final rows = await ledger.queryRequests(dayStart: null, dayEnd: null);
      expect(
        rows.map((r) => r.costMicros),
        unorderedEquals([10000, 20000, 10000]),
      );
    },
  );

  test('imported tool rounds retain per-request pricing and totals', () async {
    const price = UsagePrice(
      input: 1,
      output: 5,
      cacheRead: .1,
      cacheWrite: 1.25,
      currency: 'USD',
      tiers: [
        (
          threshold: 100000,
          input: 5,
          output: 25,
          cacheRead: .5,
          cacheWrite: 6.25,
        ),
      ],
    );
    const rounds = [
      TokenUsage(
        promptTokens: 60000,
        completionTokens: 100,
        cachedTokens: 40000,
      ),
      TokenUsage(
        promptTokens: 70000,
        completionTokens: 200,
        cacheWriteTokens: 5000,
      ),
      TokenUsage(
        promptTokens: 120000,
        completionTokens: 300,
        reasoningTokens: 80,
      ),
    ];
    await put(
      [Conversation(id: 'c1', title: 'Topic', createdAt: day, updatedAt: day)],
      [
        ChatMessage(
          id: 'm',
          role: 'assistant',
          conversationId: 'c1',
          providerId: 'p1',
          modelId: 'm1',
          promptTokens: 250000,
          completionTokens: 600,
          cachedTokens: 40000,
          cacheWriteTokens: 5000,
          reasoningTokens: 80,
          requestCount: 3,
          requestUsages: rounds,
        ),
      ],
    );
    await ledger.backfillFromMessages();
    await ledger.backfillFromMessages();
    await ledger.priceBackfillOnce((_, _) => price);
    final rows = await ledger.queryRequests(dayStart: null, dayEnd: null);
    expect(rows.reversed.map((r) => r.inputTokens), [60000, 70000, 120000]);
    expect(
      rows.reversed.map((r) => r.costMicros),
      rounds.map((u) => price.micros(u).round()),
    );
    expect(rows.reversed.map((r) => r.purpose), [
      UsagePurpose.chat,
      UsagePurpose.toolRound,
      UsagePurpose.toolRound,
    ]);
    expect(rows.every((row) => row.backfilled), isTrue);
    expect(await ledger.messageRequests('m'), isEmpty);
    final days = (await stats()).days;
    expect(days.fold<int>(0, (sum, row) => sum + row.cacheReadTokens), 40000);
    expect(days.fold<int>(0, (sum, row) => sum + row.cacheWriteTokens), 5000);
    const fixed = UsagePrice.perRequest(micros: 500000, currency: 'USD');
    await ledger.reprice(
      dayStart: null,
      dayEnd: null,
      priceOf: (_, _) => fixed,
    );
    expect(await costOnly('c1', const UsageCurrency()), (
      micros: 1500000,
      partial: false,
    ));
  });

  test(
    'imported subtask rounds count toward the parent conversation',
    () async {
      await put(
        [
          Conversation(id: 'root', title: 'Parent'),
          Conversation(
            id: 'child',
            title: 'Subtask',
            extras: const {
              'subagent': {'parent': 'root'},
            },
          ),
        ],
        [
          ChatMessage(
            id: 'reply',
            conversationId: 'child',
            role: 'assistant',
            promptTokens: 300,
            completionTokens: 30,
            requestUsages: const [
              TokenUsage(promptTokens: 100, completionTokens: 10),
              TokenUsage(promptTokens: 200, completionTokens: 20),
            ],
          ),
        ],
      );
      await ledger.backfillFromMessages(['child']);
      await ledger.backfillFromMessages(['child']);
      final rows = await ledger.queryRequests(dayStart: null, dayEnd: null);
      expect(rows, hasLength(2));
      expect(rows.map((r) => r.purpose), everyElement(UsagePurpose.subagent));
      expect(rows.map((r) => r.conversationTitle), everyElement('Parent'));
    },
  );

  test(
    'backfill estimates input for each total-only snapshot with explicit zeros',
    () async {
      await put(
        [
          Conversation(
            id: 'c1',
            title: 'Topic',
            createdAt: day,
            updatedAt: day,
          ),
        ],
        [
          ChatMessage(
            id: 'm',
            role: 'assistant',
            conversationId: 'c1',
            providerId: 'p1',
            modelId: 'm1',
            totalTokens: 130000,
            promptTokens: 0,
            completionTokens: 0,
            requestCount: 2,
            requestUsages: [
              const TokenUsage(totalTokens: 60000).asSnapshot(),
              const TokenUsage(totalTokens: 70000).asSnapshot(),
            ],
          ),
        ],
      );
      await ledger.backfillFromMessages();
      final rows = await ledger.queryRequests(dayStart: null, dayEnd: null);
      expect(rows.reversed.map((r) => r.inputTokens), [60000, 70000]);
      expect(rows.every((r) => r.estimated), isTrue);
    },
  );

  test(
    'older aggregate imports do not turn several short calls into a long prompt',
    () async {
      const price = UsagePrice(
        input: 1,
        output: 5,
        cacheRead: .1,
        cacheWrite: 1.25,
        currency: 'USD',
        tiers: [
          (
            threshold: 100000,
            input: 5,
            output: 25,
            cacheRead: .5,
            cacheWrite: 6.25,
          ),
        ],
      );
      await put(
        [
          Conversation(
            id: 'c1',
            title: 'Topic',
            createdAt: day,
            updatedAt: day,
          ),
        ],
        [
          for (final (n, tokens) in [(2, 130000), (2, 190000), (3, 240000)])
            ChatMessage(
              id: 'm$tokens',
              role: 'assistant',
              conversationId: 'c1',
              providerId: 'p1',
              modelId: 'm1',
              promptTokens: tokens,
              requestCount: n,
              finishUsage: const TokenUsage(promptTokens: 70000),
            ),
        ],
      );
      await ledger.backfillFromMessages();
      await ledger.priceBackfillOnce((_, _) => price);
      final rows = await ledger.queryRequests(dayStart: null, dayEnd: null);
      expect(
        {for (final row in rows) row.inputTokens: row.costMicros},
        {130000: 130000, 190000: 670000, 240000: null},
      );
      const fixed = UsagePrice.perRequest(micros: 500000, currency: 'USD');
      await ledger.reprice(
        dayStart: null,
        dayEnd: null,
        priceOf: (_, _) => fixed,
      );
      final flat = await ledger.queryRequests(dayStart: null, dayEnd: null);
      expect(
        {for (final row in flat) row.inputTokens: row.costMicros},
        {130000: 1000000, 190000: 1000000, 240000: null},
      );
      await repository.deleteConversation('c1');
      await ledger.reprice(
        dayStart: null,
        dayEnd: null,
        priceOf: (_, _) => price,
      );
      final orphaned = await ledger.queryRequests(dayStart: null, dayEnd: null);
      expect(
        orphaned.map((row) => row.costMicros),
        flat.map((row) => row.costMicros),
      );
    },
  );

  test('the upgrade backfill seeds the ledger from messages', () async {
    await put(
      [
        Conversation(
          id: 'c1',
          title: 'Topic',
          createdAt: day,
          updatedAt: day,
          assistantId: 'a1',
        ),
      ],
      [
        ChatMessage(
          id: 'u',
          role: 'user',
          content: 'q',
          timestamp: day,
          conversationId: 'c1',
        ),
        ChatMessage(
          id: 'a',
          role: 'assistant',
          content: 'a',
          timestamp: day,
          conversationId: 'c1',
          providerId: 'p1',
          modelId: 'm1',
          promptTokens: 300,
          completionTokens: 30,
          cachedTokens: 100,
          totalTokens: 330,
        ),
        ChatMessage(
          id: 'b',
          role: 'assistant',
          content: 'b',
          timestamp: day,
          conversationId: 'c1',
          providerId: 'p1',
          modelId: 'm1',
          totalTokens: 50,
        ),
        // The send path of an unreported request stored zeros beside a total.
        ChatMessage(
          id: 'c',
          role: 'assistant',
          content: 'c',
          timestamp: day,
          conversationId: 'c1',
          providerId: 'p1',
          modelId: 'm1',
          promptTokens: 0,
          completionTokens: 0,
          totalTokens: 110,
        ),
      ],
    );
    await repository.close();
    final raw = sqlite.sqlite3.open(file.path);
    raw.execute(AppDatabase.usageLedgerBackfillSql());
    raw.execute(AppDatabase.usageDayRebuildSql());
    raw.close();
    repository = ChatDatabaseRepository.open(file: file);
    ledger = repository.usageLedger;

    final requests = await ledger.queryRequests(dayStart: null, dayEnd: null);
    expect(requests, hasLength(3));
    expect(requests.every((row) => row.backfilled), isTrue);
    final split = requests.singleWhere((row) => !row.estimated);
    expect(split.inputTokens, 300);
    expect(split.outputTokens, 30);
    expect(split.cacheReadTokens, 100);
    expect(
      requests.where((row) => row.estimated).map((row) => row.inputTokens),
      unorderedEquals([50, 110]),
    );
    final days = (await stats()).days;
    expect(days.single.requests, 3);
    expect(days.single.assistantId, 'a1');
    expect(days.single.inputTokens, 460);

    var priced = 0;
    UsagePrice? priceOf(String provider, String model) {
      priced++;
      return const UsagePrice(
        input: 1,
        output: 1,
        cacheRead: 1,
        cacheWrite: 1,
        currency: 'USD',
      );
    }

    await ledger.priceBackfillOnce(priceOf);
    await ledger.priceBackfillOnce(priceOf);
    expect(priced, 1);
    expect((await stats()).days.single.costMicros, 490);
  });

  ChatMessage reply(String id, {String conversationId = 'c1'}) => ChatMessage(
    id: id,
    role: 'assistant',
    content: id,
    timestamp: day,
    conversationId: conversationId,
    providerId: 'p1',
    modelId: 'm1',
    promptTokens: 200,
    completionTokens: 20,
  );

  test('an import seeds only the messages the ledger has not seen', () async {
    await ledger.insertAll([
      UsageEvent(
        timestamp: day,
        purpose: UsagePurpose.chat,
        providerId: 'p1',
        modelId: 'm1',
        usage: const TokenUsage(promptTokens: 200, completionTokens: 20),
        conversationId: 'c1',
        messageId: 'a',
      ),
    ]);
    await put(
      [Conversation(id: 'c1', title: 'Topic', createdAt: day, updatedAt: day)],
      [reply('a'), reply('b')],
    );
    await repository.markMigrationComplete();
    await repository.markMigrationComplete();

    final requests = await ledger.queryRequests(dayStart: null, dayEnd: null);
    expect(requests.map((row) => row.backfilled), [true, false]);
    expect((await stats()).days.single.requests, 2);

    // Only the seeded request takes today's price.
    await ledger.priceBackfillOnce(
      (provider, model) => const UsagePrice(
        input: 1,
        output: 1,
        cacheRead: 1,
        cacheWrite: 1,
        currency: 'USD',
      ),
    );
    final priced = await ledger.queryRequests(dayStart: null, dayEnd: null);
    expect(priced.map((row) => row.costMicros), [220, null]);
  });

  test('merging a backup brings the usage of its conversations', () async {
    // A local copy of a reply made no request; the import must not add one.
    await put(
      [Conversation(id: 'c1', title: 'Copy', createdAt: day, updatedAt: day)],
      [reply('a')],
    );
    final sourceFile = File('${root.path}/source.sqlite');
    final source = ChatDatabaseRepository.open(file: sourceFile);
    await source.putMigrationBatch(
      conversations: [
        Conversation(
          id: 'c2',
          title: 'Other',
          createdAt: day,
          updatedAt: day,
          messageIds: const ['x'],
        ),
      ],
      messages: [(message: reply('x', conversationId: 'c2'), messageOrder: 0)],
      toolEventsByMessageId: const {},
      geminiSignaturesByMessageId: const {},
    );
    await source.close();

    final report = await repository.mergeBackupSnapshot(sourceFile);

    expect(report.importedConversations, 1);
    final days = (await stats()).days;
    expect(days.single.requests, 1);
    expect(days.single.inputTokens, 200);
    final request = (await ledger.queryRequests(
      dayStart: null,
      dayEnd: null,
    )).single;
    expect(request.conversationTitle, 'Other');
  });

  test('the history rankings count messages and conversations', () async {
    await put(
      [
        Conversation(
          id: 'c1',
          title: 'Busy',
          createdAt: day,
          updatedAt: day,
          assistantId: 'a1',
        ),
        Conversation(id: 'c2', title: 'Quiet', createdAt: day, updatedAt: day),
        Conversation(
          id: 'old',
          title: 'Old',
          createdAt: DateTime(2026, 7, 1),
          updatedAt: DateTime(2026, 7, 1),
          assistantId: 'a1',
        ),
      ],
      [reply('a'), reply('b'), reply('x', conversationId: 'c2')],
    );

    final all = await stats();
    expect(all.modelActivity.single.id, 'm1');
    expect(all.modelActivity.single.providerId, 'p1');
    expect(all.modelActivity.single.count, 3);
    expect(all.topicActivity.map((row) => (row.title, row.count)), [
      ('Busy', 2),
      ('Quiet', 1),
    ]);
    expect(all.assistantActivity.map((row) => (row.id, row.count)), [
      ('a1', 2),
      ('', 1),
    ]);

    final thatDay = await stats(start: 20260712, end: 20260712);
    expect(thatDay.modelActivity.single.count, 3);
    expect(thatDay.assistantActivity.map((row) => row.count), [1, 1]);
    final before = await stats(start: 20260701, end: 20260711);
    expect(before.modelActivity, isEmpty);
    expect(before.assistantActivity.single.id, 'a1');
  });

  test('requests page newest day first, even when seeded later', () async {
    final later = day.add(const Duration(days: 1));
    await ledger.insertAll([event(at: later), event(at: later, model: 'm2')]);
    await put(
      [Conversation(id: 'c1', title: 'Old', createdAt: day, updatedAt: day)],
      [reply('a')],
    );
    await ledger.backfillFromMessages(['c1']);

    final first = await ledger.queryRequests(
      dayStart: null,
      dayEnd: null,
      limit: 2,
    );
    expect(first.map((row) => row.modelId), ['m2', 'm1']);
    expect(first.every((row) => !row.backfilled), isTrue);
    final rest = await ledger.queryRequests(
      dayStart: null,
      dayEnd: null,
      after: first.last,
      limit: 2,
    );
    expect(rest.single.backfilled, isTrue);
  });

  test('setting one model\'s price leaves the others unpriced', () async {
    await ledger.insertAll([event(cost: null), event(model: 'm2', cost: null)]);

    await ledger.reprice(
      dayStart: null,
      dayEnd: null,
      onlyMissing: true,
      model: ('p1', 'm1'),
      priceOf: (provider, model) => const UsagePrice(
        input: 1,
        output: 1,
        cacheRead: 1,
        cacheWrite: 1,
        currency: 'USD',
      ),
    );

    final requests = await ledger.queryRequests(dayStart: null, dayEnd: null);
    expect(requests.map((row) => row.costMicros), [null, 1100]);
  });
}
