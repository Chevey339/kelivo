import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/models/time_pricing.dart';
import 'package:Kelivo/core/models/usage_event.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import 'package:Kelivo/core/services/usage/usage_meter.dart';
import 'package:Kelivo/core/utils/model_cost.dart';

void main() {
  late List<UsageEvent> events;

  UsageMeter meter({
    UsagePurpose purpose = UsagePurpose.chat,
    UsagePrice? price,
    int input = 40,
    DateTime Function()? now,
  }) => UsageMeter(
    attribution: UsageAttribution(purpose, conversationId: 'c1'),
    providerId: 'p',
    modelId: 'm',
    price: () => price,
    estimateInput: () => input,
    emit: events.add,
    now: now,
  );

  setUp(() => events = []);

  test(
    'a continuation without tool calls is separate even before its first usage',
    () {
      final schedule = TimePricing(
        enabled: true,
        periods: [
          PricePeriod(start: 540, end: 720, weekdays: {4}, factor: 2),
        ],
      );
      var clock = DateTime(2026, 12, 24, 11, 59);
      final m = meter(
        now: () => clock,
        price: UsagePrice.perRequest(
          micros: 100,
          currency: 'USD',
          schedule: schedule,
        ),
      );
      m.dispatched();
      m.add(const Usage(TokenUsage(promptTokens: 42), startsRequest: true));
      clock = DateTime(2026, 12, 24, 12);
      m.dispatched();
      m.finish(UsageStatus.cancelled);
      expect(events.map((e) => e.costMicros), [200, 100]);
      expect(events.map((e) => e.status), [
        UsageStatus.ok,
        UsageStatus.cancelled,
      ]);
    },
  );

  test(
    'dispatch time survives retry, delayed usage, and a tool crossing noon',
    () {
      final schedule = TimePricing(
        enabled: true,
        periods: [
          PricePeriod(start: 540, end: 720, weekdays: {4}, factor: 2),
        ],
      );
      var clock = DateTime(2026, 12, 24, 8, 59);
      final m = meter(
        now: () => clock,
        price: UsagePrice.perRequest(
          micros: 100,
          currency: 'USD',
          schedule: schedule,
        ),
      );
      m.dispatched();
      m.add(const RetryAttemptStart());
      final sent = clock = DateTime(2026, 12, 24, 11, 59);
      m.dispatched();
      clock = DateTime(2026, 12, 24, 12);
      const chunk = Usage(TokenUsage(promptTokens: 20), startsRequest: true);
      final first = m.add(chunk) as Usage;
      expect(
        TokenUsage.fromJson(first.usage.toJson()).dispatchedAtMicros,
        sent.microsecondsSinceEpoch,
      );
      m.add(const AssistantRoundEnd());
      m.add(const ToolCallResult(id: 'tool'));
      m.dispatched();
      m.add(chunk);
      m.finish(UsageStatus.ok);
      expect(events.map((e) => e.timestamp), [sent, clock]);
      expect(events.map((e) => e.costMicros), [200, 100]);
    },
  );

  test(
    'a flat fee is charged per served round, even with zero or missing usage',
    () {
      const price = UsagePrice.perRequest(micros: 500000, currency: 'CNY');
      final m = meter(price: price);
      m.dispatched();
      m.add(const RetryAttemptStart());
      m.dispatched();
      m.add(const ToolCallStart(id: 'call', toolName: 'lookup'));
      m.add(const Usage(TokenUsage(promptTokens: 300), startsRequest: true));
      m.add(const Usage(TokenUsage(completionTokens: 200)));
      m.add(const AssistantRoundEnd());
      m.add(const ToolCallResult(id: 'call'));
      m.dispatched();
      m.add(const TextDelta(id: 't', text: 'done'));
      m.add(
        const Usage(
          TokenUsage(promptTokens: 0, completionTokens: 0),
          startsRequest: true,
        ),
      );
      m.finish(UsageStatus.ok);
      final missing = meter(price: price)..dispatched();
      missing.add(const TextDelta(id: 't', text: 'answer'));
      missing.finish(UsageStatus.ok);
      final failed = meter(price: price)..dispatched();
      failed.finish(UsageStatus.error);
      expect(events.map((e) => e.costMicros), [500000, 500000, 500000]);
      expect(events.map((e) => e.currency), everyElement('CNY'));
      expect(events.first.usage.totalTokens, 500);
      expect(events[1].usage.totalTokens, 0);
      expect(events.last.estimated, isTrue);
    },
  );

  test('cancelling a retry delay never charges the failed attempt', () {
    const price = UsagePrice.perRequest(micros: 500000, currency: 'CNY');
    const retry = RetryPending(
      attempt: 1,
      maxRetries: 2,
      delay: Duration(seconds: 5),
    );
    for (final followUp in [false, true]) {
      final m = meter(price: price);
      if (followUp) {
        m.dispatched();
        m.add(const Usage(TokenUsage(promptTokens: 100)));
        m.add(const AssistantRoundEnd());
        m.add(const ToolCallResult(id: 'tool'));
      }
      m.dispatched();
      m.add(retry);
      m.finish(UsageStatus.cancelled);
      expect(events, hasLength(followUp ? 1 : 0));
    }
    expect(events.single.costMicros, 500000);
    expect(events.single.status, UsageStatus.ok);
  });

  test('one request with trailing usage is recorded once and priced', () {
    final m = meter(
      price: const UsagePrice(
        input: 2,
        output: 10,
        cacheRead: 0.2,
        cacheWrite: 2,
        currency: 'USD',
      ),
    );
    m.dispatched();
    m.add(const TextDelta(id: 't', text: 'hello'));
    m.add(
      const Usage(
        TokenUsage(
          promptTokens: 1000,
          completionTokens: 100,
          cachedTokens: 400,
        ),
        startsRequest: true,
      ),
    );
    m.finish(UsageStatus.ok);
    m.finish(UsageStatus.ok);

    expect(events, hasLength(1));
    final event = events.single;
    expect(event.purpose, UsagePurpose.chat);
    expect(event.usage.promptTokens, 1000);
    expect(event.usage.completionTokens, 100);
    expect(event.estimated, isFalse);
    expect(event.status, UsageStatus.ok);
    // 600 * 2 + 400 * 0.2 + 100 * 10
    expect(event.costMicros, 2280);
    expect(event.currency, 'USD');
  });

  test('tool rounds are priced individually across a threshold', () {
    final m = meter(
      price: const UsagePrice(
        input: 1,
        output: 2,
        cacheRead: .1,
        cacheWrite: 1,
        currency: 'USD',
        tiers: [
          (
            threshold: 100000,
            input: 5,
            output: 10,
            cacheRead: .5,
            cacheWrite: 5,
          ),
        ],
      ),
    );
    for (final count in [60000, 70000, 110000]) {
      m.dispatched();
      m.add(Usage(TokenUsage(promptTokens: count), startsRequest: true));
      m.add(const Usage(TokenUsage(completionTokens: 100)));
      m.add(const AssistantRoundEnd());
    }
    m.finish(UsageStatus.ok);
    expect(events.map((e) => e.costMicros), [60200, 70200, 551000]);
  });

  test('tool rounds are separate requests and later usage replaces', () {
    final m = meter();
    m.dispatched();
    m.add(
      const Usage(
        TokenUsage(promptTokens: 100, completionTokens: 1),
        startsRequest: true,
      ),
    );
    m.add(const TextDelta(id: 't', text: 'a'));
    m.add(const Usage(TokenUsage(completionTokens: 20)));
    m.add(const AssistantRoundEnd());
    // The loop repeats the finished round's usage beside its tool results.
    m.add(const Usage(TokenUsage(promptTokens: 100, completionTokens: 20)));
    m.add(const ToolCallResult(id: 'call'));
    m.add(const TextDelta(id: 't2', text: 'b'));
    m.add(
      const Usage(
        TokenUsage(promptTokens: 150, completionTokens: 30),
        startsRequest: true,
      ),
    );
    m.finish(UsageStatus.ok);

    expect(events.map((e) => e.purpose), [
      UsagePurpose.chat,
      UsagePurpose.toolRound,
    ]);
    expect(events.map((e) => e.usage.promptTokens), [100, 150]);
    expect(events.map((e) => e.usage.completionTokens), [20, 30]);
  });

  test('a round that reported nothing keeps the next round apart', () {
    final m = meter();
    m.dispatched();
    m.add(const ToolCallStart(id: 'call', toolName: 'search'));
    m.add(const AssistantRoundEnd());
    m.add(const ToolCallResult(id: 'call', output: '12345678'));
    m.dispatched();
    m.add(const TextDelta(id: 't', text: 'done'));
    m.add(
      const Usage(
        TokenUsage(promptTokens: 237, completionTokens: 52),
        startsRequest: true,
      ),
    );
    m.finish(UsageStatus.ok);

    expect(events.map((e) => e.purpose), [
      UsagePurpose.chat,
      UsagePurpose.toolRound,
    ]);
    expect(events.map((e) => e.estimated), [true, false]);
    expect(events.first.usage.promptTokens, 40);
    expect(events.last.usage.promptTokens, 237);
    expect(events.last.usage.completionTokens, 52);
  });

  test('stopping the next round leaves the finished one as served', () {
    final m = meter();
    m.dispatched();
    m.add(const TextDelta(id: 't', text: 'a'));
    m.add(const Usage(TokenUsage(promptTokens: 100, completionTokens: 20)));
    m.add(const AssistantRoundEnd());
    m.add(const ToolCallResult(id: 'call', output: '12345678'));
    m.dispatched();
    m.finish(UsageStatus.cancelled);

    expect(events.map((e) => e.status), [
      UsageStatus.ok,
      UsageStatus.cancelled,
    ]);
    expect(events.first.estimated, isFalse);
    expect(events.first.usage.promptTokens, 100);
    // The prompt, the first round's output and its tool result went out again.
    expect(events.last.estimated, isTrue);
    expect(events.last.usage.promptTokens, 43);
    expect(events.last.usage.completionTokens, 0);
  });

  test('stopping while tools run records only the finished round', () {
    final m = meter();
    m.dispatched();
    m.add(const TextDelta(id: 't', text: 'a'));
    m.add(const Usage(TokenUsage(promptTokens: 100, completionTokens: 20)));
    m.add(const AssistantRoundEnd());
    m.finish(UsageStatus.cancelled);

    expect(events.single.status, UsageStatus.ok);
  });

  test('a reported lone total is split by what came back', () {
    final m = meter(
      price: const UsagePrice(
        input: 1,
        output: 5,
        cacheRead: 0.1,
        cacheWrite: 1,
        currency: 'USD',
      ),
    );
    m.dispatched();
    m.add(TextDelta(id: 't', text: 'x' * 400));
    m.add(const Usage(TokenUsage(totalTokens: 110)));
    m.finish(UsageStatus.ok);

    final event = events.single;
    expect(event.estimated, isTrue);
    expect(event.usage.promptTokens, 10);
    expect(event.usage.completionTokens, 100);
    expect(event.costMicros, 510);
  });

  test('an adapter\'s guessed total gives way to both estimates', () {
    final m = meter();
    m.dispatched();
    m.add(TextDelta(id: 't', text: '汉' * 400));
    // The adapter used characters/4. The ledger counts 1,200 UTF-8 output bytes.
    m.add(const Usage(TokenUsage(totalTokens: 110), estimated: true));
    m.finish(UsageStatus.ok);

    final event = events.single;
    expect(event.estimated, isTrue);
    expect(event.usage.promptTokens, 40);
    expect(event.usage.completionTokens, 300);
  });

  test('a total fills in the side that was not reported', () {
    final m = meter();
    m.dispatched();
    m.add(const TextDelta(id: 't', text: 'hello'));
    m.add(const Usage(TokenUsage(promptTokens: 40, totalTokens: 100)));
    m.finish(UsageStatus.ok);

    final event = events.single;
    expect(event.estimated, isFalse);
    expect(event.usage.promptTokens, 40);
    expect(event.usage.completionTokens, 60);
  });

  test('tool arguments count as output when nothing was reported', () {
    final m = meter();
    m.dispatched();
    m.add(const ToolCallStart(id: 'call', toolName: 'write'));
    m.add(ToolCallDelta(id: 'call', inputDelta: 'x' * 4000));
    m.finish(UsageStatus.cancelled);

    expect(events.single.usage.completionTokens, 1000);
  });

  test('a round keeps the time it ended, however long its tools wait', () {
    var clock = DateTime(2026, 7, 27, 23, 59);
    final m = meter(now: () => clock);
    m.dispatched();
    m.add(const TextDelta(id: 't', text: 'a'));
    m.add(const Usage(TokenUsage(promptTokens: 100, completionTokens: 20)));
    m.add(const AssistantRoundEnd());
    clock = DateTime(2026, 7, 28, 0, 5);
    m.add(const ToolCallResult(id: 'call', output: 'ok'));
    m.add(
      const Usage(
        TokenUsage(promptTokens: 150, completionTokens: 30),
        startsRequest: true,
      ),
    );
    m.finish(UsageStatus.ok);

    expect(events.map((e) => e.localDay), [20260727, 20260728]);
  });

  test('a stopped request without usage is estimated, not dropped', () {
    final m = meter();
    m.dispatched();
    m.add(const TextDelta(id: 't', text: '12345678'));
    m.finish(UsageStatus.cancelled);

    final event = events.single;
    expect(event.status, UsageStatus.cancelled);
    expect(event.estimated, isTrue);
    expect(event.usage.promptTokens, 40);
    expect(event.usage.completionTokens, 2);
  });

  test('nothing is recorded when no request was served', () {
    meter().finish(UsageStatus.cancelled);
    final failed = meter()..dispatched();
    failed.finish(UsageStatus.error);
    final empty = meter()..dispatched();
    empty.add(const Usage(TokenUsage(), startsRequest: true));
    empty.finish(UsageStatus.ok);
    expect(events, isEmpty);
  });

  test('a retry after an input-only response is still a chat request', () {
    final m = meter();
    m.dispatched();
    m.add(const Usage(TokenUsage(promptTokens: 8), startsRequest: true));
    m.dispatched();
    m.add(
      const Usage(
        TokenUsage(promptTokens: 10, completionTokens: 1),
        startsRequest: true,
      ),
    );
    m.add(const TextDelta(id: 't', text: 'done'));
    m.finish(UsageStatus.ok);

    expect(events.map((e) => (e.purpose, e.usage.promptTokens)), [
      (UsagePurpose.chat, 8),
      (UsagePurpose.chat, 10),
    ]);
  });

  test('a server-tool continuation counts as a tool round', () {
    final m = meter();
    m.dispatched();
    m.add(
      const Usage(
        TokenUsage(promptTokens: 100, completionTokens: 20),
        startsRequest: true,
      ),
    );
    m.add(const AssistantRoundEnd.serverTools());
    m.dispatched();
    m.add(
      const Usage(
        TokenUsage(promptTokens: 150, completionTokens: 30),
        startsRequest: true,
      ),
    );
    m.add(const TextDelta(id: 't', text: 'done'));
    m.finish(UsageStatus.ok);

    expect(events.map((e) => e.purpose), [
      UsagePurpose.chat,
      UsagePurpose.toolRound,
    ]);
  });

  test('a utility purpose keeps its name across rounds', () {
    final m = meter(purpose: UsagePurpose.title);
    m.add(
      const Usage(
        TokenUsage(promptTokens: 10, completionTokens: 1),
        startsRequest: true,
      ),
    );
    m.add(const AssistantRoundEnd());
    m.add(
      const Usage(
        TokenUsage(promptTokens: 10, completionTokens: 1),
        startsRequest: true,
      ),
    );
    m.add(const AssistantRoundEnd.serverTools());
    m.add(
      const Usage(
        TokenUsage(promptTokens: 10, completionTokens: 1),
        startsRequest: true,
      ),
    );
    m.finish(UsageStatus.ok);
    expect(events.map((e) => e.purpose), [
      UsagePurpose.title,
      UsagePurpose.title,
      UsagePurpose.title,
    ]);
  });
}
