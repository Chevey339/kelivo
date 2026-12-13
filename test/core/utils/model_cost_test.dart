import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/models/context_price_tier.dart';
import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/utils/model_cost.dart';

void main() {
  group('per-request pricing', () {
    test('uses one exclusive rate and preserves an explicit zero', () {
      const free = ModelPricing.perRequest(0);
      expect(ModelPricing.fromJson(free.toJson()), free);
      expect(resolveUsagePrice(free)!.perRequestMicros, 0);
      expect(free, isNot(const ModelPricing()));
      final pricing = ModelPricing.fromJson({
        'perRequest': 0.5,
        'input': 100,
        'tiers': [
          {'threshold': 1000, 'input': 1, 'output': 2},
        ],
      });
      expect(pricing.copyWith(currency: 'CNY').toJson(), {
        'perRequest': 0.5,
        'currency': 'CNY',
      });
      for (final invalid in [-1, 'NaN', 'Infinity', 'unknown']) {
        expect(
          resolveUsagePrice(ModelPricing.fromJson({'perRequest': invalid})),
          isNull,
        );
      }
    });

    test('converts the fixed amount once, irrespective of token counts', () {
      final price = resolveUsagePrice(
        const ModelPricing.perRequest(.5),
        priceRate: .8,
        topUpRate: 6,
        topUpCurrency: 'CNY',
        currency: const UsageCurrency(cnyPerUsd: 8),
      )!;
      expect(price.currency, 'USD');
      expect(price.micros(const TokenUsage()), 300000);
      expect(
        price.micros(
          const TokenUsage(
            promptTokens: 500000,
            cachedTokens: 400000,
            cacheWriteTokens: 50000,
            completionTokens: 100000,
          ),
        ),
        300000,
      );
      expect(price.tiers, isEmpty);
      expect(
        price,
        isNot(const UsagePrice.perRequest(micros: 100000, currency: 'USD')),
      );
    });
  });

  group('context pricing', () {
    const pricing = ModelPricing(
      input: 1,
      output: 5,
      cacheRead: .1,
      cacheWrite: 1.25,
      tiers: [
        ContextPriceTier(
          threshold: 100000,
          input: 5,
          output: 25,
          cacheRead: .5,
          cacheWrite: 6.25,
        ),
        ContextPriceTier(threshold: 272000, input: 10, output: 40),
      ],
    );

    test(
      'round-trips overrides and keeps tiers when changing the currency',
      () {
        expect(ModelPricing.fromJson(pricing.toJson()), pricing);
        expect(pricing.copyWith(currency: 'CNY').tiers, pricing.tiers);
        expect(pricing.copyWith(tiers: const []), isNot(pricing));
        expect(
          pricing.copyWith(tiers: const []).toJson(),
          isNot(contains('tiers')),
        );
      },
    );

    test(
      'uses strict cache-inclusive input thresholds for the entire request',
      () {
        final price = resolveUsagePrice(pricing, claude: true)!;
        expect(price.ratesFor(99999).threshold, 0);
        expect(price.ratesFor(100000).threshold, 0);
        expect(price.ratesFor(100001).threshold, 100000);
        expect(price.ratesFor(272000).threshold, 100000);
        expect(price.ratesFor(272001).threshold, 272000);
        TokenUsage request(int input) => TokenUsage(
          promptTokens: input,
          cachedTokens: 60000,
          cacheWriteTokens: 20000,
          completionTokens: 300000,
        );
        expect(price.micros(request(100000)), 20000 + 6000 + 25000 + 1500000);
        expect(
          price.micros(request(100001)),
          20001 * 5 + 30000 + 125000 + 7500000,
        );
      },
    );

    test('cache defaults use the selected input rate before conversion', () {
      final price = resolveUsagePrice(
        pricing,
        claude: true,
        priceRate: .5,
        topUpRate: 6,
        topUpCurrency: 'CNY',
      )!;
      expect(price.currency, 'CNY');
      expect(price.ratesFor(272001), (
        threshold: 272000,
        input: 30.0,
        output: 120.0,
        cacheRead: 3.0,
        cacheWrite: 37.5,
      ));
    });
  });

  group('estimateModelCost', () {
    test('returns null when pricing is missing or both rates are null', () {
      const usage = TokenUsage(promptTokens: 1000, completionTokens: 500);
      expect(estimateModelCost(usage, null), isNull);
      expect(estimateModelCost(usage, const ModelPricing()), isNull);
      expect(
        estimateModelCost(
          usage,
          const ModelPricing(cacheRead: 0.1, cacheWrite: 0.2),
        ),
        isNull,
      );
    });

    test('applies input and output rates per 1M tokens', () {
      final cost = estimateModelCost(
        const TokenUsage(promptTokens: 1000000, completionTokens: 2000000),
        const ModelPricing(input: 1, output: 3, currency: 'USD'),
      );
      expect(cost, const ModelCost(amount: 7, currency: 'USD'));
    });

    test('treats a missing single rate as 0', () {
      expect(
        estimateModelCost(
          const TokenUsage(promptTokens: 1000000, completionTokens: 500000),
          const ModelPricing(input: 2),
        ),
        const ModelCost(amount: 2, currency: 'USD'),
      );
      expect(
        estimateModelCost(
          const TokenUsage(promptTokens: 1000000, completionTokens: 500000),
          const ModelPricing(output: 4, currency: 'CNY'),
        ),
        const ModelCost(amount: 2, currency: 'CNY'),
      );
    });

    test('bills cache reads at cacheRead or a tenth of the input', () {
      const usage = TokenUsage(promptTokens: 2000000, cachedTokens: 500000);
      expect(
        estimateModelCost(usage, const ModelPricing(input: 1, output: 2)),
        const ModelCost(amount: 1.55, currency: 'USD'),
      );
      expect(
        estimateModelCost(
          usage,
          const ModelPricing(input: 1, output: 2, cacheRead: 0.1),
        ),
        const ModelCost(amount: 1.55, currency: 'USD'),
      );
    });

    test('bills cache writes at cacheWrite, input, or 1.25x for Claude', () {
      const usage = TokenUsage(
        promptTokens: 1000000,
        cacheWriteTokens: 1000000,
      );
      expect(
        estimateModelCost(usage, const ModelPricing(input: 2, output: 5)),
        const ModelCost(amount: 2, currency: 'USD'),
      );
      expect(
        estimateModelCost(
          usage,
          const ModelPricing(input: 2, output: 5),
          claude: true,
        ),
        const ModelCost(amount: 2.5, currency: 'USD'),
      );
      expect(
        estimateModelCost(
          usage,
          const ModelPricing(input: 2, output: 5, cacheWrite: 0.4),
        ),
        const ModelCost(amount: 0.4, currency: 'USD'),
      );
    });

    test('clamps prompt minus cache read at 0', () {
      final cost = estimateModelCost(
        const TokenUsage(
          promptTokens: 100,
          cachedTokens: 250,
          completionTokens: 1000000,
        ),
        const ModelPricing(input: 1, output: 2, cacheRead: 0.2),
      );
      expect(cost!.currency, 'USD');
      expect(cost.amount, closeTo(2 + 250 * 0.2 / 1000000, 1e-12));
    });

    test('combines cache read, write, prompt, and completion', () {
      final cost = estimateModelCost(
        const TokenUsage(
          promptTokens: 3000000,
          cachedTokens: 1000000,
          cacheWriteTokens: 500000,
          completionTokens: 2000000,
        ),
        const ModelPricing(
          input: 1,
          output: 4,
          cacheRead: 0.1,
          cacheWrite: 1.25,
          currency: 'EUR',
        ),
      );
      expect(cost, const ModelCost(amount: 10.225, currency: 'EUR'));
    });
  });

  group('formatModelCost', () {
    const cases = <({double amount, String currency, String expected})>[
      (amount: 0.0123, currency: 'USD', expected: r'$0.0123'),
      (amount: 0.12, currency: 'CNY', expected: '¥0.12'),
      (amount: 1.2, currency: 'EUR', expected: '€1.2'),
      (amount: 12, currency: 'GBP', expected: '£12'),
      (amount: 0.5, currency: 'JPY', expected: '¥0.5'),
      (amount: 0.0123, currency: 'KRW', expected: '0.0123 KRW'),
      (amount: 0, currency: 'USD', expected: r'$0'),
      (amount: 0.00009, currency: 'USD', expected: r'<$0.0001'),
      (amount: 0.00009, currency: 'KRW', expected: '<0.0001 KRW'),
      (amount: 1.23456, currency: 'USD', expected: r'$1.2346'),
    ];

    for (final c in cases) {
      test('${c.amount} ${c.currency} -> ${c.expected}', () {
        expect(
          formatModelCost(ModelCost(amount: c.amount, currency: c.currency)),
          c.expected,
        );
      });
    }
  });

  group('resolveUsagePrice', () {
    const pricing = ModelPricing(input: 2, output: 10);

    test('applies the provider rate and converts to the display currency', () {
      final price = resolveUsagePrice(
        pricing,
        priceRate: 0.5,
        currency: const UsageCurrency(display: 'CNY', cnyPerUsd: 7),
      )!;
      expect(price.currency, 'CNY');
      expect(price.input, 7);
      expect(price.output, 35);
    });

    test('a top-up rate replaces the exchange rate', () {
      final price = resolveUsagePrice(
        pricing,
        priceRate: 0.6,
        topUpRate: 0.5,
        topUpCurrency: 'CNY',
        currency: const UsageCurrency(display: 'CNY', cnyPerUsd: 7),
      )!;
      expect(price.currency, 'CNY');
      expect(price.input, closeTo(0.6, 1e-12));
    });

    test('a top-up rate keeps the currency it was paid in', () {
      final converted = resolveUsagePrice(
        pricing,
        topUpRate: 0.5,
        topUpCurrency: 'CNY',
        currency: const UsageCurrency(display: 'USD', cnyPerUsd: 7),
      )!;
      expect(converted.currency, 'USD');
      expect(converted.input, closeTo(1 / 7, 1e-12));

      final unconverted = resolveUsagePrice(
        pricing,
        topUpRate: 0.5,
        topUpCurrency: 'CNY',
        currency: const UsageCurrency(display: 'USD'),
      )!;
      expect(unconverted.currency, 'CNY');
      expect(unconverted.input, 1);
    });

    test('without a rate the list currency is kept', () {
      final price = resolveUsagePrice(
        pricing,
        currency: const UsageCurrency(display: 'CNY'),
      )!;
      expect(price.currency, 'USD');
      expect(price.input, 2);
    });
  });
}
