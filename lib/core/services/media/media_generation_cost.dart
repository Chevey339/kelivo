import '../../models/media_pricing.dart';
import '../../providers/settings_provider.dart';
import '../../utils/model_cost.dart';
import '../api/chat_api_helpers.dart';
import '../model_catalog/model_catalog_service.dart';

ModelCost? mediaGenerationCost(
  ProviderConfig config,
  String modelId,
  MediaUsage usage,
  UsageCurrency currency,
) {
  final raw = config.modelOverrides[modelId];
  final configured = MediaPricing.parse(
    raw is Map ? raw['mediaPricing'] : null,
  );
  final manual =
      configured != null && configured.output.unit.supports(usage.mode)
      ? configured
      : null;
  final price =
      manual ??
      ModelCatalogService.instance.mediaPrice(
        config,
        apiModelId(config, modelId),
      );
  final reported = usage.reportedUsd;
  final amount =
      reported ?? price?.amount(usage, combinedOutputTokens: manual != null);
  if (amount == null || !amount.isFinite || amount < 0) return null;
  final converted = convertModelCost(
    ModelCost(
      amount: amount,
      currency: reported != null ? 'USD' : price!.currency,
    ),
    priceRate: reported == null ? config.priceRateForModel(modelId) : 1,
    topUpRate: config.topUpRate,
    topUpCurrency: config.topUpCurrency,
    currency: currency,
  );
  // SQLite stores signed 64-bit millionths. An unusable rate leaves the
  // request unpriced while still recording its outputs.
  final micros = converted.amount * 1000000;
  return micros.isFinite && micros >= 0 && micros < 9223372036854775807
      ? converted
      : null;
}
