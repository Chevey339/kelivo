import '../models/model_spec.dart';
import '../models/token_usage.dart';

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

/// What one million tokens of each kind cost, in [currency].
final class UsagePrice {
  const UsagePrice({
    required this.input,
    required this.output,
    required this.cacheRead,
    required this.cacheWrite,
    required this.currency,
  });

  final double input;
  final double output;
  final double cacheRead;
  final double cacheWrite;
  final String currency;

  @override
  bool operator ==(Object other) =>
      other is UsagePrice &&
      input == other.input &&
      output == other.output &&
      cacheRead == other.cacheRead &&
      cacheWrite == other.cacheWrite &&
      currency == other.currency;

  @override
  int get hashCode =>
      Object.hash(input, output, cacheRead, cacheWrite, currency);

  /// A price per million tokens is also the cost of one token in millionths.
  /// The ledger's SQL repricing repeats this arithmetic; keep them in step.
  double micros(TokenUsage usage) {
    final cached = usage.cachedTokens + usage.cacheWriteTokens;
    final billedPrompt = usage.promptTokens > cached
        ? usage.promptTokens - cached
        : 0;
    return billedPrompt * input +
        usage.cachedTokens * cacheRead +
        usage.cacheWriteTokens * cacheWrite +
        usage.completionTokens * output;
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
  if (pricing == null || (pricing.input == null && pricing.output == null)) {
    return null;
  }
  final input = pricing.input ?? 0;
  final converted = convertModelCost(
    ModelCost(amount: 1, currency: pricing.currency),
    priceRate: priceRate,
    topUpRate: topUpRate,
    topUpCurrency: topUpCurrency,
    currency: currency,
  );
  final factor = converted.amount;
  final unit = converted.currency;
  return UsagePrice(
    input: input * factor,
    output: (pricing.output ?? 0) * factor,
    cacheRead: (pricing.cacheRead ?? input * 0.1) * factor,
    cacheWrite: (pricing.cacheWrite ?? input * (claude ? 1.25 : 1)) * factor,
    currency: unit,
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
