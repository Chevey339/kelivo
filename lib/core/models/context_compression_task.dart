import '../providers/settings_provider.dart';
import 'compress_context_options.dart';
import 'context_operation.dart';
import 'compression_config.dart';
import 'token_usage.dart';
import 'native_compaction.dart';
import 'provider_oauth.dart';
import '../services/api/generation/text_generation_result.dart';
import '../services/chat/compression_templates.dart';

typedef CompressionRequestPreview = ({String prompt, int estimatedRequests});

typedef CompressionBudget = ({int usedTokens, int? contextWindow});

/// OAuth exceptions leave their sanitized service explanation out of toString().
String compressionErrorText(Object error) {
  if (error is ProviderOAuthException) {
    final detail = error.message?.trim();
    final reason = detail == null || detail.isEmpty ? error.code : detail;
    if (reason != null && reason.isNotEmpty) return '$error\n$reason';
  }
  return error.toString();
}

enum CompressionPhase {
  waiting,
  preparing,
  summarizing,
  merging,
  review,
  applying,
  completed,
  failed,
  cancelled,
  interrupted,
}

typedef CompressionGenerate =
    Future<TextGenerationResult> Function(
      String prompt,
      String requestId,
      int maxTokens,
      void Function(TokenUsage) onUsage,
    );

/// Configuration is resolved before dispatch; no page/BuildContext is retained.
class CompressionRequest {
  const CompressionRequest({
    required this.options,
    required this.model,
    this.generate,
    this.generateWithoutThinking,
    this.onWindowReported,
    this.summaryTokenBudget,
    this.modelRoute,
    this.compactNative,
    required this.quoteMarker,
    this.contextWindowTokens,
    this.maxOutputTokens,
    this.config = const CompressionConfig(),
    this.template,
    this.locale = 'en',
    this.loadReference,
    this.canUseUserProfile,
    this.beforeMessageId,
    this.effectiveMessageIds,
    this.isCancelled,
    this.automatic = false,
    this.confirmMultipleRequests = false,
    this.ownsContinuation = false,
    this.acceptCandidate,
    this.codex = false,
    this.carryProviderKind = ProviderKind.openai,
    this.carryBudgetTokens,
    this.prepareNative,
  }) : assert((generate == null) != (compactNative == null));
  final CompressContextOptions options;
  final String model;
  final String Function(int) quoteMarker;
  final int? contextWindowTokens;
  final CompressionGenerate? generate;
  final CompressionGenerate? generateWithoutThinking;
  final Future<void> Function(int limit)? onWindowReported;
  final int? summaryTokenBudget;
  final String? modelRoute;
  final bool codex;
  final ProviderKind carryProviderKind;
  final int? carryBudgetTokens;
  final Future<Map<String, dynamic>> Function(CompressionSelection)?
  prepareNative;
  final Future<NativeCompactionResult> Function(
    CompressionSelection selection,
    String requestId,
  )?
  compactNative;
  final int? maxOutputTokens;
  final CompressionConfig config;
  final CompressionTemplate? template;
  CompressionTemplate get resolvedTemplate =>
      template ?? builtInCompressionTemplatesForLocale(locale).first;
  final String locale;
  final Future<String> Function(CompressionSelection)? loadReference;
  final bool Function()? canUseUserProfile;

  /// An in-turn caller protects this message and everything after it.
  final String? beforeMessageId;

  /// Automatic compaction can only read history present in its live request.
  final Set<String>? effectiveMessageIds;
  final bool Function()? isCancelled;
  final bool automatic;
  final bool confirmMultipleRequests;
  final bool ownsContinuation;
  final Future<bool> Function(ContextOperation)? acceptCandidate;
}

class ContextCompressionTask {
  ContextCompressionTask({
    required this.id,
    required this.conversationId,
    required this.options,
    this.request,
    this.phase = CompressionPhase.waiting,
  });
  final String id;
  final String conversationId;
  final CompressContextOptions options;
  CompressionRequest? request;
  CompressionPhase phase;
  DateTime startedAt = DateTime.now();
  String? anchorGroupId;
  CompressionBudget? previousBudget;
  Map<String, dynamic>? checkpoint;

  void inheritProgress(ContextCompressionTask? prior) {
    if (prior == null ||
        prior.checkpoint == null ||
        (prior.phase != CompressionPhase.failed &&
            prior.phase != CompressionPhase.interrupted)) {
      return;
    }
    checkpoint = prior.checkpoint;
    summary = prior.summary;
    completedParts = prior.completedParts;
    requestAttempts = prior.requestAttempts;
    unknownUsageAttempts = prior.unknownUsageAttempts;
    usage = prior.usage;
    finishReasons.addAll(prior.finishReasons);
  }

  void resetProgress() {
    checkpoint = null;
    summary = '';
    completedParts = 0;
    requestAttempts = 0;
    unknownUsageAttempts = 0;
    usage = null;
    finishReasons.clear();
  }

  int completedParts = 0;
  int totalParts = 0;
  String? error;
  String summary = '';
  String? resultConversationId;
  ContextOperation? candidate;
  String? sourceFingerprint;
  CompressionBudget? budget;
  int requestAttempts = 0;
  int unknownUsageAttempts = 0;
  TokenUsage? usage;
  final List<String?> finishReasons = [];
  String? referenceFingerprint;
  Map<String, dynamic>? templateSnapshot;
  Map<String, dynamic>? settingsSnapshot;
  bool automatic = false;
  bool ownsContinuation = false;
  bool cancelRequested = false;
  Future<void> Function()? validateReferences;
  String? protectedMessageId;
  Set<String>? effectiveMessageIds;
  DateTime? completedAt;
  bool get active => switch (phase) {
    CompressionPhase.waiting ||
    CompressionPhase.preparing ||
    CompressionPhase.summarizing ||
    CompressionPhase.merging ||
    CompressionPhase.review ||
    CompressionPhase.applying => true,
    _ => false,
  };
  Map<String, dynamic> toJson() => {
    'id': id,
    'conversationId': conversationId,
    'options': options.toJson(),
    'phase': phase.name,
    'summary': summary,
    if (checkpoint != null) 'checkpoint': checkpoint,
    'candidate': candidate?.toJson(),
    'error': error,
    'resultConversationId': resultConversationId,
    'startedAt': startedAt.toIso8601String(),
    'anchorGroupId': anchorGroupId,
    'requestAttempts': requestAttempts,
    'unknownUsageAttempts': unknownUsageAttempts,
    'usage': usage?.toJson(),
    'finishReasons': finishReasons,
    'referenceFingerprint': referenceFingerprint,
    'template': templateSnapshot,
    'settings': settingsSnapshot,
    'automatic': automatic,
    'ownsContinuation': ownsContinuation,
    'protectedMessageId': protectedMessageId,
    'effectiveMessageIds': effectiveMessageIds?.toList(),
    'sourceFingerprint': sourceFingerprint,
    'completedParts': completedParts,
    'totalParts': totalParts,
    'completedAt': completedAt?.toIso8601String(),
  };
}
