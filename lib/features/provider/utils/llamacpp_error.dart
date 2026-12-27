import '../../../core/services/model_spec/llamacpp_discovery.dart';
import '../../../l10n/app_localizations.dart';

String llamaCppError(AppLocalizations l, LlamaCppFailure failure) =>
    switch (failure) {
      LlamaCppFailure.unauthorized => l.compressionHttpAuthFailed,
      LlamaCppFailure.loading => l.llamaCppLoading,
      LlamaCppFailure.invalid => l.llamaCppInvalid,
      LlamaCppFailure.unavailable => l.llamaCppUnavailable,
      LlamaCppFailure.contextLimit => l.compressionCarryOverBudget,
      LlamaCppFailure.changed => l.llamaCppChanged,
      LlamaCppFailure.connection =>
        '${l.modelFetchFailed}. ${l.modelFetchFailureHint}',
    };
