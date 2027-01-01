import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/models/context_price_tier.dart';
import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/models/time_pricing.dart';
import 'package:Kelivo/core/utils/model_cost.dart';
import 'package:Kelivo/features/chat/models/message_token_usage.dart';

void main() {
  final work = {1, 2, 3, 4, 5};
  final morning = PricePeriod(start: 540, end: 720, weekdays: work, factor: 2);
  final schedule = TimePricing(
    enabled: true,
    zone: 'Asia/Shanghai',
    periods: [
      morning,
      PricePeriod(start: 840, end: 1080, weekdays: work, factor: 2),
    ],
    excluded: {20261225},
  );
  final peak = DateTime.utc(2026, 12, 24, 3, 59);
  final noon = DateTime.utc(2026, 12, 24, 4);

  test(
    'prices use the billing zone, calendar exclusions and half-open periods',
    () {
      expect(
        [
          0,
          1,
          3,
          4,
          5,
          6,
          9,
          10,
        ].map((h) => schedule.match(DateTime.utc(2026, 12, 24, h))?.factor),
        [null, 2, 2, null, null, 2, 2, null],
      );
      expect(schedule.match(peak), morning);
      expect(schedule.match(noon), isNull);
      expect(schedule.match(DateTime.utc(2026, 12, 25, 2)), isNull);
      expect(schedule.match(DateTime.utc(2026, 12, 26, 2)), isNull);
      final ny = schedule.copyWith(zone: 'America/New_York');
      expect(ny.match(DateTime.utc(2026, 7, 6, 13)), morning);
      expect(ny.match(DateTime.utc(2026, 1, 5, 13)), isNull);
    },
  );

  test(
    'Sunday overnight continues into Monday and conflicts across the week boundary',
    () {
      final night = PricePeriod(
        start: 1320,
        end: 360,
        weekdays: {7},
        factor: .5,
      );
      final mon = PricePeriod(start: 300, end: 540, weekdays: {1}, factor: 2);
      expect(night.overlaps(mon), isTrue);
      expect(mon.overlaps(morning), isFalse);
      final nights = schedule.copyWith(periods: [night]);
      final monday = DateTime.utc(2026, 12, 27, 21, 59);
      expect(nights.match(monday), night);
      expect(nights.match(monday.add(const Duration(minutes: 1))), isNull);
      expect(nights.copyWith(excluded: {20261228}).match(monday), isNull);
      expect(
        TimePricing.parse(schedule.copyWith(periods: [mon, night]).toJson()),
        isNull,
      );
    },
  );

  test(
    'switching from a named time zone to the device preserves the instant',
    () {
      final time = schedule.at(DateTime(2026, 12, 24), 630);
      final device = schedule.copyWith(zone: '').localTime(time);
      expect(device, isA<DateTime>());
      expect(
        device.timeZoneOffset,
        DateTime.fromMicrosecondsSinceEpoch(
          time.microsecondsSinceEpoch,
        ).timeZoneOffset,
      );
      expect(
        device.hour,
        DateTime.fromMicrosecondsSinceEpoch(time.microsecondsSinceEpoch).hour,
      );
    },
  );

  test(
    'an imported aggregate can use the message time only with additive rates',
    () {
      final aggregate = MessageTokenUsage(
        timestamp: peak,
        requests: 3,
        last: TokenUsage(
          promptTokens: 1000,
          dispatchedAtMicros: noon.microsecondsSinceEpoch,
        ),
        turn: const TokenUsage(promptTokens: 20000),
      );
      final price = resolveUsagePrice(
        ModelPricing(input: 1, currency: 'CNY', schedule: schedule),
      );
      expect(aggregate.costForScope(true, price)!.amount, '¥0.04');
      expect(aggregate.costForScope(false, price)!.amount, '¥0.001');
      final totalOnly = MessageTokenUsage(
        timestamp: peak,
        requests: 3,
        turn: const TokenUsage(totalTokens: 20000),
      );
      expect(totalOnly.costForScope(true, price)!.amount, '¥0.04');
      final failed = MessageTokenUsage(
        timestamp: peak,
        requests: 2,
        turn: const TokenUsage(),
      );
      expect(failed.costForScope(true, price), isNull);
      final fixed = resolveUsagePrice(
        ModelPricing.perRequest(.1, schedule: schedule),
      );
      expect(aggregate.costForScope(true, fixed), isNull);
    },
  );

  test('both modes keep disabled rules and reject malformed imports', () {
    for (final model in [
      ModelPricing(input: 1, schedule: schedule),
      ModelPricing.perRequest(.25, schedule: schedule),
    ]) {
      final copy = ModelPricing.fromJson(model.toJson());
      expect(copy, model);
      expect(copy.hashCode, model.hashCode);
      final off = copy.copyWith(schedule: schedule.copyWith(enabled: false));
      expect(ModelPricing.fromJson(off.toJson()), off);
      expect(resolveUsagePrice(off)!.schedule, isNull);
    }
    expect(
      TimePricing.parse({...schedule.toJson(), 'zone': 'unknown'}),
      isNull,
    );
    for (final value in [double.infinity, double.nan, -1, '2']) {
      expect(PricePeriod.parse({...morning.toJson(), 'factor': value}), isNull);
    }
    expect(const ModelPricing(input: 1).toJson(), isNot(contains('schedule')));
  });

  test(
    'apply tier, provider and time multipliers to every charge before rounding',
    () {
      final p = resolveUsagePrice(
        ModelPricing(
          input: 1,
          output: 4,
          schedule: schedule,
          tiers: const [
            ContextPriceTier(
              threshold: 100,
              input: 2,
              output: 10,
              cacheRead: .5,
              cacheWrite: 3,
            ),
          ],
        ),
        priceRate: .5,
      )!;
      const usage = TokenUsage(
        promptTokens: 120,
        cachedTokens: 10,
        cacheWriteTokens: 10,
        completionTokens: 10,
      );
      expect(p.micros(usage, at: peak), 335);
      expect(p.micros(usage, at: noon), 167.5);
      final fee = resolveUsagePrice(
        ModelPricing.perRequest(.0000004, schedule: schedule),
      )!;
      expect(fee.micros(usage, at: peak).round(), 1);
      expect(fee.micros(usage, at: noon).round(), 0);
    },
  );

  test(
    'footer, savings and last request use the individual dispatch instants',
    () {
      final requests = [
        for (final t in [peak, noon])
          TokenUsage(
            promptTokens: 10000,
            completionTokens: 1000,
            cachedTokens: 5000,
            dispatchedAtMicros: t.microsecondsSinceEpoch,
          ),
      ];
      final data = MessageTokenUsage(
        turn: requests.first + requests.last,
        last: requests.last,
        requestUsages: requests,
        requests: 2,
      );
      final price = resolveUsagePrice(
        ModelPricing(
          input: 1,
          output: 4,
          cacheRead: .02,
          currency: 'CNY',
          schedule: schedule,
        ),
      );
      expect(data.needsRequests(price), isFalse);
      expect(data.costForScope(true, price)!.amount, '¥0.0273');
      expect(data.costForScope(true, price)!.savings, '¥0.0147');
      expect(data.costForScope(false, price)!.amount, '¥0.0091');
      expect(data.costForScope(true, price)!.periods, {morning, null});
      final fixed = resolveUsagePrice(
        ModelPricing.perRequest(.01, currency: 'CNY', schedule: schedule),
      );
      expect(data.costForScope(true, fixed)!.amount, '¥0.03');
      expect(data.costForScope(false, fixed)!.amount, '¥0.01');
    },
  );
}
