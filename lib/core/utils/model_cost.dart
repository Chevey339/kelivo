import 'package:flutter/foundation.dart' show listEquals;

import '../models/model_spec.dart';
import '../models/token_usage.dart';
import '../models/time_pricing.dart';

class ModelCost {
  const ModelCost({required this.amount, required this.currency});

  final double amount;
  final String currency;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ModelCost &&
            amount == other.amount &&
            currency == other.currency);
  }

  @override
  int get hashCode => Object.hash(amount, currency);
}

/// How statistics turn list prices into what the user paid.
final class UsageCurrency {
  const UsageCurrency({this.display = 'USD', this.cnyPerUsd});

  static const supported = ['USD', 'CNY'];

  final String display;

  /// The exchange rate between the two supported currencies, if the user set
  /// one. Without it an amount in the other currency is left unconverted.
  final double? cnyPerUsd;

  /// What one unit of [from] is worth in [display], or null when unknown.
  double? rate(String from) {
    final rate = cnyPerUsd;
    if (from == display) return 1;
    if (rate == null || rate <= 0) return null;
    if (from == 'USD' && display == 'CNY') return rate;
    if (from == 'CNY' && display == 'USD') return 1 / rate;
    return null;
  }
}

/// Resolved prices per million tokens. Zero identifies the base tier.
typedef UsageRates = ({
  int threshold,
  double input,
  double output,
  double cacheRead,
  double cacheWrite,
});

/// Prices in a single currency, resolved once for all requests in a turn.
final class UsagePrice {
  const UsagePrice({
    required this.input,
    required this.output,
    required this.cacheRead,
    required this.cacheWrite,
    required this.currency,
    this.tiers = const [],
    this.schedule,
  }) : perRequestMicros = null;

  const UsagePrice.perRequest({
    required num micros,
    required this.currency,
    this.schedule,
  }) : perRequestMicros = micros,
       input = 0,
       output = 0,
       cacheRead = 0,
       cacheWrite = 0,
       tiers = const [];

  /// Retain fractional millionths until any time multiplier has been applied.
  final num? perRequestMicros;
  final TimePricing? schedule;
  final double input;
  final double output;
  final double cacheRead;
  final double cacheWrite;
  final String currency;
  final List<UsageRates> tiers;

  UsageRates get base => (
    threshold: 0,
    input: input,
    output: output,
    cacheRead: cacheRead,
    cacheWrite: cacheWrite,
  );

  /// Input already includes cache reads and writes. Select a single price for
  /// the entire request, including its output.
  UsageRates ratesFor(int promptTokens) {
    for (final tier in tiers.reversed) {
      if (promptTokens > tier.threshold) return tier;
    }
    return base;
  }

  @override
  bool operator ==(Object other) =>
      other is UsagePrice &&
      perRequestMicros == other.perRequestMicros &&
      schedule == other.schedule &&
      input == other.input &&
      output == other.output &&
      cacheRead == other.cacheRead &&
      cacheWrite == other.cacheWrite &&
      currency == other.currency &&
      listEquals(tiers, other.tiers);

  @override
  int get hashCode => Object.hash(
    perRequestMicros,
    schedule,
    input,
    output,
    cacheRead,
    cacheWrite,
    currency,
    Object.hashAll(tiers),
  );

  /// A price per million tokens is also the cost of one token in millionths.
  /// The ledger's SQL repricing repeats this arithmetic; keep them in step.
  double micros(TokenUsage usage, {DateTime? at}) {
    if (schedule == null) return baseMicros(usage);
    return quote(usage, at: at).micros;
  }

  ({double micros, PricePeriod? period}) quote(
    TokenUsage usage, {
    DateTime? at,
  }) {
    final instant = at ?? usage.dispatchedAt;
    final period = instant == null ? null : schedule?.match(instant);
    final amount = baseMicros(usage);
    return (
      micros: period == null ? amount : amount * period.factor,
      period: period,
    );
  }

  double baseMicros(TokenUsage usage) {
    if (perRequestMicros case final fixed?) return fixed.toDouble();
    final rates = ratesFor(usage.promptTokens);
    final cached = usage.cachedTokens + usage.cacheWriteTokens;
    final billedPrompt = usage.promptTokens > cached
        ? usage.promptTokens - cached
        : 0;
    return billedPrompt * rates.input +
        usage.cachedTokens * rates.cacheRead +
        usage.cacheWriteTokens * rates.cacheWrite +
        usage.completionTokens * rates.output;
  }
}

/// Resolves the price a provider bills a model at.
///
/// [priceRate] is the provider's multiplier on the list price. [topUpRate] is
/// what one unit of the provider's credit cost the user, in [topUpCurrency];
/// it turns the list price into money actually paid. The result is then
/// converted to [currency]'s display currency when a rate is known. A missing
/// cache price follows the vendors' own convention instead of the full input
/// price: a cache read costs a tenth of the input, and Claude bills a cache
/// write at 1.25 times.
UsagePrice? resolveUsagePrice(
  ModelPricing? pricing, {
  bool claude = false,
  double priceRate = 1,
  double? topUpRate,
  String? topUpCurrency,
  UsageCurrency? currency,
}) {
  if (pricing == null ||
      (pricing.perRequest == null &&
          pricing.input == null &&
          pricing.output == null)) {
    return null;
  }
  final converted = convertModelCost(
    ModelCost(amount: 1, currency: pricing.currency),
    priceRate: priceRate,
    topUpRate: topUpRate,
    topUpCurrency: topUpCurrency,
    currency: currency,
  );
  final factor = converted.amount;
  final schedule = pricing.schedule?.active == true ? pricing.schedule : null;
  if (pricing.perRequest case final price?) {
    final micros = price * factor * 1000000;
    if (!micros.isFinite || micros < 0) return null;
    return UsagePrice.perRequest(
      micros: schedule == null ? micros.round() : micros,
      schedule: schedule,
      currency: converted.currency,
    );
  }
  UsageRates rates(
    int threshold,
    double input,
    double output,
    double? read,
    double? write,
  ) => (
    threshold: threshold,
    input: input * factor,
    output: output * factor,
    cacheRead: (read ?? input * 0.1) * factor,
    cacheWrite: (write ?? input * (claude ? 1.25 : 1)) * factor,
  );
  final base = rates(
    0,
    pricing.input ?? 0,
    pricing.output ?? 0,
    pricing.cacheRead,
    pricing.cacheWrite,
  );
  return UsagePrice(
    schedule: schedule,
    input: base.input,
    output: base.output,
    cacheRead: base.cacheRead,
    cacheWrite: base.cacheWrite,
    currency: converted.currency,
    tiers: [
      for (final tier in pricing.tiers)
        rates(
          tier.threshold,
          tier.input,
          tier.output,
          tier.cacheRead,
          tier.cacheWrite,
        ),
    ]..sort((a, b) => a.threshold.compareTo(b.threshold)),
  );
}

ModelCost convertModelCost(
  ModelCost cost, {
  double priceRate = 1,
  double? topUpRate,
  String? topUpCurrency,
  UsageCurrency? currency,
}) {
  var factor = priceRate;
  var unit = cost.currency;
  if (topUpRate != null && topUpRate > 0 && topUpCurrency != null) {
    factor *= topUpRate;
    unit = topUpCurrency;
  }
  final rate = currency?.rate(unit);
  if (rate != null) {
    factor *= rate;
    unit = currency!.display;
  }
  return ModelCost(amount: cost.amount * factor, currency: unit);
}

ModelCost? estimateModelCost(
  TokenUsage usage,
  ModelPricing? pricing, {
  bool claude = false,
  double priceRate = 1,
  double? topUpRate,
  String? topUpCurrency,
  UsageCurrency? currency,
}) {
  final price = resolveUsagePrice(
    pricing,
    claude: claude,
    priceRate: priceRate,
    topUpRate: topUpRate,
    topUpCurrency: topUpCurrency,
    currency: currency,
  );
  if (price == null) return null;
  return ModelCost(
    amount: price.micros(usage) / 1000000,
    currency: price.currency,
  );
}

String formatModelCost(ModelCost cost) {
  final symbol = _currencySymbol(cost.currency);
  final formatted = _formatAmount(cost.amount);
  if (symbol != null) {
    return formatted.startsWith('<')
        ? '<$symbol${formatted.substring(1)}'
        : '$symbol$formatted';
  }
  return '$formatted ${cost.currency}';
}

String? _currencySymbol(String currency) {
  return switch (currency) {
    'USD' => r'$',
    'CNY' || 'JPY' => '¥',
    'EUR' => '€',
    'GBP' => '£',
    _ => null,
  };
}

String _formatAmount(double amount) {
  if (amount == 0) return '0';
  final sign = amount < 0 ? '-' : '';
  final abs = amount.abs();
  if (abs < 0.0001) return '$sign<0.0001';
  var text = abs.toStringAsFixed(4);
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'0+$'), '');
    if (text.endsWith('.')) {
      text = text.substring(0, text.length - 1);
    }
  }
  return '$sign$text';
}
