import '../../../core/models/chat_message.dart';
import '../../../core/models/token_usage.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../core/utils/model_cost.dart';
import '../../../core/utils/token_format.dart';
import '../../../l10n/app_localizations.dart';

typedef TokenUsageModel = ({int? window, UsagePrice? price});

/// The final request determines context occupancy. Output speed uses the entire
/// reply because the timer spans every request, including tool continuations.
class MessageTokenUsage {
  const MessageTokenUsage({
    required this.turn,
    this.subtaskTokens = 0,
    this.last,
    this.requests,
    this.durationMs,
    this.firstResponseMs,
    this.firstTokenMs,
    this.conversationId,
    this.providerId,
    this.modelId,
  });

  MessageTokenUsage.fromMessage(ChatMessage message, {this.subtaskTokens = 0})
    : turn = message.tokenUsage,
      last = message.finishUsage,
      requests = message.requestCount,
      durationMs = message.durationMs,
      firstResponseMs = message.firstResponseMs,
      firstTokenMs = message.firstTokenMs,
      conversationId = message.conversationId,
      providerId = message.providerId,
      modelId = message.modelId;

  final int subtaskTokens;
  final TokenUsage turn;
  final TokenUsage? last;
  final int? requests, durationMs, firstResponseMs, firstTokenMs;
  final String? conversationId, providerId, modelId;

  TokenUsage get _turnUsage => requests == 1 ? turn.withInferredSplit() : turn;

  TokenUsage forScope(bool wholeTurn) =>
      wholeTurn ? _turnUsage : last?.withInferredSplit() ?? _turnUsage;

  bool get canSwitchScope =>
      last != null &&
      ((requests ?? 0) > 1 ||
          subtaskTokens > 0 ||
          turn.totalTokens != last!.totalTokens);

  double? get speed {
    final output = _turnUsage.completionTokens;
    return (durationMs ?? 0) > 0 && output > 0
        ? output * 1000 / durationMs!
        : null;
  }

  TokenUsageModel resolveModel(SettingsProvider settings) {
    final provider = providerId?.trim();
    final model = modelId?.trim();
    if (provider == null ||
        provider.isEmpty ||
        model == null ||
        model.isEmpty) {
      return (window: null, price: null);
    }
    final config = settings.getProviderConfig(provider);
    final spec = ModelSpecResolver.instance.spec(config, model);
    return (
      window: spec.contextWindow,
      price: resolveUsagePrice(
        spec.pricing,
        claude: config.kind == ProviderKind.claude,
        priceRate: config.priceRate,
        topUpRate: config.topUpRate,
        topUpCurrency: config.topUpCurrency,
        currency: settings.usageCurrency,
      ),
    );
  }

  String? inlineValue(
    TokenFooterItem item,
    AppLocalizations l,
    TokenUsage u,
    UsagePrice? price, {
    bool wholeTurn = true,
  }) => switch (item) {
    TokenFooterItem.total => l.tokenDetailTotalTokens(
      formatTokenCount(
        u.totalTokens + (wholeTurn ? subtaskTokens : 0),
        round: true,
      ),
    ),
    TokenFooterItem.inputOutput
        when u.promptTokens > 0 || u.completionTokens > 0 =>
      '↑${formatTokenCount(u.promptTokens, round: true)} ↓${formatTokenCount(u.completionTokens, round: true)}',
    TokenFooterItem.cache when u.promptTokens > 0 && u.cachedTokens > 0 =>
      l.tokenUsageCachePercent(tokenPercent(u.cachedTokens, u.promptTokens)),
    TokenFooterItem.speed when speed != null => l.tokenDetailSpeed(
      speed!.toStringAsFixed(1),
    ),
    TokenFooterItem.duration when (durationMs ?? 0) > 0 =>
      l.tokenDetailDuration((durationMs! / 1000).toStringAsFixed(1)),
    TokenFooterItem.cost => tokenCost(u, price),
    TokenFooterItem.requests when (requests ?? 0) > 1 =>
      l.statsPageRequestCount(requests.toString()),
    _ => null,
  };
}

String tokenPercent(int part, int total) => '${(100 * part / total).round()}%';

String? tokenCost(TokenUsage u, UsagePrice? price) =>
    price == null || (u.promptTokens == 0 && u.completionTokens == 0)
    ? null
    : formatModelCost(
        ModelCost(amount: price.micros(u) / 1000000, currency: price.currency),
      );

String? tokenCacheSavings(TokenUsage u, UsagePrice? price) {
  if (price == null || u.cachedTokens <= 0) return null;
  final saved =
      u.cachedTokens * (price.input - price.cacheRead) +
      u.cacheWriteTokens * (price.input - price.cacheWrite);
  return saved > 0
      ? formatModelCost(
          ModelCost(amount: saved / 1000000, currency: price.currency),
        )
      : null;
}

extension TokenFooterItemLabel on TokenFooterItem {
  String label(AppLocalizations l) => switch (this) {
    TokenFooterItem.total => l.tokenUsageTotalItem,
    TokenFooterItem.inputOutput => l.tokenUsageInputOutput,
    TokenFooterItem.cache => l.tokenUsageCacheRate,
    TokenFooterItem.speed => l.tokenUsageSpeed,
    TokenFooterItem.duration => l.statsPageDurationColumn,
    TokenFooterItem.cost => l.statsPageCostColumn,
    TokenFooterItem.requests => l.tokenUsageRequests,
  };
}
