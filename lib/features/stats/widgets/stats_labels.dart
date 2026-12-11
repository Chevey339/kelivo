import '../../../core/models/usage_event.dart';
import '../../../l10n/app_localizations.dart';
import '../models/stats_models.dart';
import '../services/stats_aggregation_service.dart';

/// Names for the ids the ledger stores, resolved against today's settings.
/// A provider or assistant that no longer exists keeps a readable label.
class StatsLabels {
  const StatsLabels({
    required this.l10n,
    required this.providerNames,
    required this.assistantNames,
    required this.modelName,
  });

  final AppLocalizations l10n;
  final Map<String, String> providerNames;
  final Map<String, String> assistantNames;
  final String? Function(String providerId, String modelId) modelName;

  String provider(String id) =>
      id.isEmpty ? l10n.statsPageUnknownProvider : providerNames[id] ?? id;

  String model(String providerId, String modelId) => modelId.isEmpty
      ? l10n.statsPageUnknownModel
      : modelName(providerId, modelId) ?? modelId;

  String assistant(String id) => id.isEmpty
      ? l10n.statsPageUnknownAssistant
      : assistantNames[id] ?? l10n.statsPageDeletedAssistant;

  String purpose(UsagePurpose purpose) => switch (purpose) {
    UsagePurpose.chat => l10n.statsPagePurposeChat,
    UsagePurpose.toolRound => l10n.statsPagePurposeToolRound,
    UsagePurpose.title => l10n.statsPagePurposeTitleGeneration,
    UsagePurpose.summary => l10n.statsPagePurposeSummary,
    UsagePurpose.translate => l10n.statsPagePurposeTranslate,
    UsagePurpose.ocr => l10n.statsPagePurposeOcr,
    UsagePurpose.suggestion => l10n.statsPagePurposeSuggestion,
    UsagePurpose.memory => l10n.statsPagePurposeMemory,
    UsagePurpose.compression => l10n.statsPagePurposeCompression,
    UsagePurpose.subagent => l10n.subagentUsagePurpose,
    UsagePurpose.scheduled => l10n.statsPagePurposeScheduled,
    UsagePurpose.media => l10n.statsPagePurposeMedia,
    UsagePurpose.other => l10n.statsPageOther,
  };

  String series(StatsDimension dimension, StatsSeries series) {
    return switch (dimension) {
      StatsDimension.provider => provider(series.id),
      StatsDimension.model => () {
        final (providerId, modelId) = StatsAggregationService.splitModelKey(
          series.id,
        );
        return model(providerId, modelId);
      }(),
      StatsDimension.purpose => purpose(UsagePurpose.parse(series.id)),
      StatsDimension.assistant => assistant(series.id),
    };
  }

  String dimension(StatsDimension dimension) => switch (dimension) {
    StatsDimension.provider => l10n.statsPageByProvider,
    StatsDimension.model => l10n.statsPageByModel,
    StatsDimension.purpose => l10n.statsPageByPurpose,
    StatsDimension.assistant => l10n.statsPageByAssistant,
  };

  String metric(StatsMetric metric) => switch (metric) {
    StatsMetric.cost => l10n.statsPageMetricCost,
    StatsMetric.tokens => l10n.statsPageMetricTokens,
    StatsMetric.requests => l10n.statsPageMetricRequests,
  };
}
