import '../../../core/models/chat_message.dart';
import '../../../core/models/token_usage.dart';
import '../../../core/models/time_pricing.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../core/utils/model_cost.dart';
import '../../../core/utils/token_format.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/app_localizations_en.dart';

typedef TokenUsageModel = ({int? window, UsagePrice? price});
typedef TokenCost = ({
  String amount,
  String? savings,
  Set<int> thresholds,
  Set<PricePeriod?> periods,
});

final _english = AppLocalizationsEn();

AppLocalizations tokenFooterLocalizations(
  AppLocalizations app, {
  required bool useEnglish,
}) => useEnglish ? _english : app;

/// The final request determines context occupancy. Output speed uses the entire
/// reply because the timer spans every request, including tool continuations.
class MessageTokenUsage {
  const MessageTokenUsage({
    required this.turn,
    this.subtaskTokens = 0,
    this.last,
    this.requestUsages = const [],
    this.messageId,
    this.timestamp,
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
      requestUsages = message.requestUsages,
      messageId = message.id,
      timestamp = message.timestamp,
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
  final List<TokenUsage> requestUsages;
  final String? messageId;
  final DateTime? timestamp;
  final int? requests, durationMs, firstResponseMs, firstTokenMs;
  final String? conversationId, providerId, modelId;

  TokenUsage get _turnUsage => requests == 1 ? turn.withInferredSplit() : turn;

  TokenUsage forScope(bool wholeTurn) =>
      wholeTurn ? _turnUsage : last?.withInferredSplit() ?? _turnUsage;

  /// Null means the ledger is needed. Even a small aggregate can omit a
  /// request if the provider didn't report usage for one of the tool rounds.
  List<TokenUsage>? _turnRequests(UsagePrice price) {
    final fixed = price.perRequestMicros != null;
    if (!fixed && price.tiers.isEmpty && price.schedule == null) {
      return const [];
    }
    if (requestUsages.isNotEmpty) {
      if (requestUsages.length < (requests ?? 0) ||
          (!fixed && requestUsages.any((u) => u.hasOnlyTotal))) {
        return null;
      }
      return requestUsages;
    }
    // A dispatch with no usage may have failed before the model responded.
    if (fixed && last == null && turn.totalTokens == 0) return null;
    final multi =
        (requests ?? 0) > 1 ||
        (last != null && last!.promptTokens != _turnUsage.promptTokens);
    if (!multi) return const [];
    if (price.schedule != null && !fixed && price.tiers.isEmpty) return null;
    return requests == 2 ? _turnUsage.splitPair(last) : null;
  }

  bool needsRequests(UsagePrice? price) =>
      price != null &&
      (_turnRequests(price) == null ||
          (price.schedule != null &&
              (last?.dispatchedAtMicros == null ||
                  requestUsages.any((u) => u.dispatchedAtMicros == null))));

  TokenCost? costForScope(
    bool wholeTurn,
    UsagePrice? price, {
    List<TokenUsage> history = const [],
  }) {
    if (price == null) return null;
    final u = forScope(wholeTurn);
    final fixed = price.perRequestMicros;
    var split = wholeTurn || last == null
        ? _turnRequests(price)
        : const <TokenUsage>[];
    if (split == null &&
        history.isEmpty &&
        timestamp != null &&
        fixed == null &&
        price.tiers.isEmpty &&
        requestUsages.isEmpty) {
      // Plain token rates are additive. Imported aggregate rows have only
      // the message timestamp, also used by the ledger backfill.
      final input = u.promptTokens > 0
          ? u.promptTokens
          : u.totalTokens - u.completionTokens;
      if (input <= 0 && u.completionTokens == 0) return null;
      split = [
        u.copyWith(
          promptTokens: input > 0 ? input : 0,
          dispatchedAtMicros: timestamp!.microsecondsSinceEpoch,
        ),
      ];
    }
    if (split == null) {
      // An import may have no live ledger. A retried turn can still carry
      // all its dated, served requests despite a higher HTTP attempt count.
      if (history.isEmpty &&
          requestUsages.isNotEmpty &&
          requestUsages.every(
            (r) =>
                r.dispatchedAtMicros != null &&
                (fixed != null || !r.hasOnlyTotal),
          )) {
        history = requestUsages;
      }
      // A partial history would undercharge a resumed reply. Estimated events
      // may add to the known counts when a provider omitted one of its reports.
      // Retries can dispatch more HTTP attempts than the provider bills.
      if (history.isEmpty ||
          (fixed != null && history.length < requestUsages.length)) {
        return null;
      }
      final combined = history.reduce((a, b) => a + b);
      // With no usage report the adapter estimates a total, while the ledger
      // estimates input and output separately. These totals need not agree.
      if (combined.promptTokens < u.promptTokens ||
          combined.completionTokens < u.completionTokens ||
          (fixed == null && combined.totalTokens < u.totalTokens)) {
        return null;
      }
    }
    final timed = price.schedule != null;
    final rounds = split ?? history;
    String format(num amount) => formatModelCost(
      ModelCost(amount: amount / 1000000, currency: price.currency),
    );
    if (fixed != null && !timed) {
      return (
        amount: format(fixed * (rounds.isEmpty ? 1 : rounds.length)),
        savings: null,
        thresholds: const <int>{},
        periods: const <PricePeriod?>{},
      );
    }
    if (fixed == null &&
        rounds.isEmpty &&
        u.promptTokens == 0 &&
        u.completionTokens == 0) {
      return null;
    }
    var micros = 0.0;
    var saved = 0.0;
    final thresholds = <int>{};
    final periods = <PricePeriod?>{};
    final items = rounds.isEmpty ? [u] : rounds;
    for (final (index, request) in items.indexed) {
      final rates = price.ratesFor(request.promptTokens);
      if (price.tiers.isNotEmpty) thresholds.add(rates.threshold);
      // Older messages may only have the ledger's recorded time, or the
      // message date after an import. Never price history using today's clock.
      DateTime? at;
      if (timed) {
        at = request.dispatchedAt;
        if (items.length == 1) {
          at ??= last?.dispatchedAt ?? history.lastOrNull?.dispatchedAt;
        }
        if (items.length == history.length) at ??= history[index].dispatchedAt;
        at ??= timestamp;
      }
      final quote = price.quote(request, at: at);
      if (timed) periods.add(quote.period);
      micros += rounds.isEmpty && !timed
          ? quote.micros
          : quote.micros.roundToDouble();
      saved +=
          (quote.period?.factor ?? 1) *
          (request.cachedTokens * (rates.input - rates.cacheRead) +
              request.cacheWriteTokens * (rates.input - rates.cacheWrite));
    }
    return (
      amount: format(micros),
      savings: saved > 0 && u.cachedTokens > 0 ? format(saved) : null,
      thresholds: thresholds,
      periods: periods,
    );
  }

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
        claude: config.forModelProtocol(model).kind == ProviderKind.claude,
        priceRate: config.priceRateForModel(model),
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
    List<TokenUsage> history = const [],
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
      l.tokenUsageCachePercent(
        formatCacheHitRate(u.cachedTokens / u.promptTokens),
      ),
    TokenFooterItem.speed when speed != null => l.tokenDetailSpeed(
      speed!.toStringAsFixed(1),
    ),
    TokenFooterItem.duration when (durationMs ?? 0) > 0 =>
      l.tokenDetailDuration((durationMs! / 1000).toStringAsFixed(1)),
    TokenFooterItem.cost => costForScope(
      wholeTurn,
      price,
      history: history,
    )?.amount,
    TokenFooterItem.requests when (requests ?? 0) > 1 =>
      l.statsPageRequestCount(requests.toString()),
    _ => null,
  };
}

String tokenPercent(int part, int total) => '${(100 * part / total).round()}%';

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
