import '../../../core/models/native_compaction.dart';
import '../../../core/services/api/request_image_context.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../core/database/chat_database_repository.dart';
import '../../../core/models/assistant.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/conversation.dart';
import '../../../core/models/conversation_prompt_settings.dart';
import '../../../core/models/conversation_mcp_settings.dart';
import '../../../core/models/model_spec.dart';
import '../../../core/models/token_usage.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/instruction_injection_provider.dart';
import '../../../core/providers/memory_provider_v2.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/providers/world_book_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/logging/flutter_logger.dart';
import '../../../core/services/memory/memory_snapshot.dart';
import '../../../core/services/model_catalog/model_catalog_service.dart';
import '../../../core/services/model_spec/model_list_metadata_cache.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../core/services/subagent/delegation.dart';
import '../utils/model_display_helper.dart';
import 'context_assembly.dart';
import 'draft_token_counter.dart';

enum ContextUsageState {
  none,
  computing,
  exact,
  estimated,
  stale,
  failed,
  opaque,
}

typedef ContextUsageConfiguration = ({
  ({ModelSpec spec, String options}) settings,
  String? memorySnapshotHash,
});

Future<String?> readContextMemorySnapshotHash({
  required ChatDatabaseRepository? repository,
  required SettingsProvider settings,
  required Assistant? assistant,
}) async {
  if (repository == null ||
      settings.legacyMemoryMode ||
      assistant?.enableMemory != true) {
    return null;
  }
  final snapshot = await readMemorySnapshot(
    repository: repository,
    assistant: assistant!,
    lang: settings.resolvedMemoryPromptLang,
    maxItems: settings.memoryInjectionMaxItems,
  );
  return snapshot.isEmpty ? null : snapshot.hash;
}

/// Capture before assembling a request. Only matching request-time settings
/// can anchor the current context to that response's usage.
ContextUsageConfiguration contextUsageConfiguration({
  required SettingsProvider settings,
  required ProviderConfig config,
  required String providerKey,
  required String modelId,
  required Assistant? assistant,
  AssistantProvider? assistants,
  required InstructionInjectionProvider? instructions,
  required WorldBookProvider? worldBooks,
  Conversation? conversation,
  String? assistantId,
  String? memorySnapshotHash,
}) {
  final spec = ModelSpecResolver.instance.spec(config, modelId);
  final kind = ProviderConfig.classify(
    providerKey,
    explicitType: config.providerType,
  );
  final canDelegate =
      spec.supportsTool &&
      Delegation.canDelegate(assistant, conversation) &&
      !contextToolPolicy(kind, config, modelId, assistant).builtInToolsOnly;
  final delegationModels = canDelegate
      ? Delegation.modelChoices(settings).keys.toList()
      : const <String>[];
  // The delegate schema and system prompt also depend on other assistants.
  // Only include the labels and descriptions actually exposed to this model.
  final roster = canDelegate && assistant!.delegateAssistantIds.isNotEmpty
      ? Delegation.roster(assistant, assistants?.assistants ?? const [])
      : const <String, Assistant>{};
  final edits = canDelegate
      ? settings.toolSchemaOverrides[Delegation.name]
      : null;
  // The catalog can edit the model description before any overrides are enabled.
  // Only descriptions included in the request should invalidate usage.
  final delegationDescriptions = edits == null
      ? const <String, String>{}
      : {
          'description': ?edits.description,
          for (final entry in edits.paramDescriptions.entries)
            if (entry.key != 'tasks.items.model' || delegationModels.isNotEmpty)
              entry.key: entry.value,
        };
  return (
    memorySnapshotHash: memorySnapshotHash,
    // This value also identifies the request configuration after a cold start.
    // Only its digest is written to the receipt, never prompts or headers.
    settings: (
      spec: spec,
      options: jsonEncode([
        providerKey,
        modelId,
        assistant?.id ?? assistantId,
        kind.name,
        config.baseUrl,
        config.chatPath,
        config.useResponseApi,
        config.oauthProvider?.name,
        config.vertexAI,
        config.projectId,
        config.location,
        config.oauthCredentials?.sessionId,
        config.customBody,
        config.customHeaders,
        config.modelOverrides[modelId],
        config.requestBudgetForModel(modelId).toJson(),
        settings.textAttachmentLimitBytes,
        assistant?.toJson(),
        if (roster.isNotEmpty)
          {for (final e in roster.entries) e.key: e.value.subagentDescription},
        if (delegationModels.isNotEmpty) delegationModels,
        if (delegationDescriptions.isNotEmpty) delegationDescriptions,
        settings.legacyMemoryMode,
        settings.memoryInjectionMaxItems,
        settings.resolvedMemoryPromptLang.name,
        settings.memoryRulesPromptEn,
        settings.memoryRulesPromptZh,
        settings.legacyMemoryPromptEn,
        settings.legacyMemoryPromptZh,
        instructions?.promptFor(
              assistant?.id ?? assistantId,
              instructionIds:
                  assistant?.allowConversationPromptInjection == true
                  ? ConversationPromptSettings.fromExtras(
                      conversation?.extras ?? const {},
                    ).instructionIds
                  : null,
            ) ??
            '',
        worldBooks
                ?.activeBooksFor(
                  assistant?.id ?? assistantId,
                  bookIds: assistant?.allowConversationPromptInjection == true
                      ? ConversationPromptSettings.fromExtras(
                          conversation?.extras ?? const {},
                        ).worldBookIds
                      : null,
                )
                .map((book) => book.toJson())
                .toList() ??
            const [],
      ]),
    ),
  );
}

class ContextUsageBuckets {
  const ContextUsageBuckets({
    this.system = 0,
    this.injections = 0,
    this.history = 0,
    this.tools = 0,
    this.attachments = 0,
    this.draft = 0,
    this.memory = 0,
    this.worldBook = 0,
    this.skills = 0,
    this.workspace = 0,
    this.search = 0,
    this.mcpTools = 0,
    this.plugins = 0,
  });

  factory ContextUsageBuckets.fromEstimate(
    ContextEstimateResult counts, {
    ContextUsageBuckets base = const ContextUsageBuckets(),
    int draft = 0,
  }) => ContextUsageBuckets(
    system: base.system + counts.system,
    injections: base.injections + counts.injections,
    history: base.history + counts.history,
    tools: base.tools + counts.tools,
    attachments: base.attachments + counts.attachments,
    memory: base.memory + counts.memory,
    worldBook: base.worldBook + counts.worldBook,
    skills: base.skills + counts.skills,
    workspace: base.workspace + counts.workspace,
    search: base.search + counts.search,
    mcpTools: base.mcpTools + counts.mcpTools,
    plugins: base.plugins + counts.plugins,
    draft: draft,
  );

  final int system;
  final int injections;
  final int history;
  final int tools;
  final int attachments;
  final int draft;
  final int memory;
  final int worldBook;
  final int skills;
  final int workspace;
  final int search;
  final int mcpTools;
  final int plugins;

  // Stable order for proportional calibration and compact on-disk receipts.
  List<int> get _values => [
    system,
    injections,
    history,
    tools,
    attachments,
    memory,
    worldBook,
    skills,
    workspace,
    search,
    mcpTools,
    plugins,
  ];

  factory ContextUsageBuckets._fromValues(List<int> values, {int draft = 0}) {
    assert(values.length == 11 || values.length == 12);
    return ContextUsageBuckets(
      system: values[0],
      injections: values[1],
      history: values[2],
      tools: values[3],
      attachments: values[4],
      draft: draft,
      memory: values[5],
      worldBook: values[6],
      skills: values[7],
      workspace: values[8],
      search: values[9],
      mcpTools: values[10],
      plugins: values.length > 11 ? values[11] : 0,
    );
  }

  int get nonDraftTotal =>
      system +
      injections +
      history +
      tools +
      attachments +
      memory +
      worldBook +
      skills +
      workspace +
      search +
      mcpTools +
      plugins;

  int get total => nonDraftTotal + draft;

  ContextUsageBuckets copyWith({
    int? system,
    int? injections,
    int? history,
    int? tools,
    int? attachments,
    int? draft,
    int? memory,
    int? worldBook,
    int? skills,
    int? workspace,
    int? search,
    int? mcpTools,
    int? plugins,
  }) {
    return ContextUsageBuckets(
      system: system ?? this.system,
      injections: injections ?? this.injections,
      history: history ?? this.history,
      tools: tools ?? this.tools,
      attachments: attachments ?? this.attachments,
      draft: draft ?? this.draft,
      memory: memory ?? this.memory,
      worldBook: worldBook ?? this.worldBook,
      skills: skills ?? this.skills,
      workspace: workspace ?? this.workspace,
      search: search ?? this.search,
      mcpTools: mcpTools ?? this.mcpTools,
      plugins: plugins ?? this.plugins,
    );
  }
}

/// Scales non-draft buckets so they sum to [anchorTotal], keeping proportions.
/// Returns null when there is nothing to scale (single "used" presentation).
ContextUsageBuckets? calibrateContextUsageBuckets({
  required ContextUsageBuckets estimated,
  required int anchorTotal,
}) {
  final values = estimated._values;
  final estimatedNonDraft = values.fold<int>(0, (sum, value) => sum + value);
  if (estimatedNonDraft <= 0) return null;
  final scaled = [
    for (final value in values)
      (value * anchorTotal / estimatedNonDraft).round(),
  ];
  var residual = anchorTotal - scaled.fold<int>(0, (sum, value) => sum + value);
  while (residual != 0) {
    var largest = 0;
    for (var i = 1; i < scaled.length; i++) {
      if (scaled[i] > scaled[largest]) largest = i;
    }
    // With many small categories, rounding can exceed the anchor by more than
    // a single bucket. Distribute that correction without negative counts.
    final correction = residual < -scaled[largest]
        ? -scaled[largest]
        : residual;
    scaled[largest] += correction;
    residual -= correction;
  }
  return ContextUsageBuckets._fromValues(scaled, draft: estimated.draft);
}

class ContextUsageSnapshot {
  const ContextUsageSnapshot({
    required this._state,
    required this.buckets,
    required this.usedTokens,
    required this.contextWindow,
    required this.conversationId,
    required this.revision,
    required this.providerKey,
    required this.modelId,
    required this.assistantId,
    required this.computedAt,
    this.calibrated = false,
    this.hasUnknownNativeTokens = false,
    this.lastRequestInputTokens,
  });

  final ContextUsageState _state;
  // Draft edits change the displayed number without invalidating the receipt.
  ContextUsageState get state =>
      _state == ContextUsageState.exact && buckets.draft > 0
      ? ContextUsageState.estimated
      : _state;
  final ContextUsageBuckets buckets;
  final int usedTokens;
  final int? contextWindow;
  final String conversationId;
  final int revision;
  final String providerKey;
  final String modelId;
  final String? assistantId;

  /// Last successful count; null while no usable result has been computed.
  final DateTime? computedAt;
  final bool calibrated;

  /// The buckets cover readable content, excluding opaque native state.
  final bool hasUnknownNativeTokens;

  /// Input usage from the last matching request, not the current window total.
  final int? lastRequestInputTokens;

  bool get hasUsage => state != ContextUsageState.none && computedAt != null;

  double? get ratio {
    final window = contextWindow;
    if (!hasUsage || hasUnknownNativeTokens || window == null || window <= 0) {
      return null;
    }
    return usedTokens / window;
  }

  ContextUsageSnapshot copyWith({
    ContextUsageState? state,
    ContextUsageBuckets? buckets,
    int? usedTokens,
    int? contextWindow,
    String? conversationId,
    int? revision,
    String? providerKey,
    String? modelId,
    String? assistantId,
    DateTime? computedAt,
    bool? calibrated,
    bool? hasUnknownNativeTokens,
    int? lastRequestInputTokens,
  }) {
    return ContextUsageSnapshot(
      state: state ?? _state,
      buckets: buckets ?? this.buckets,
      usedTokens: usedTokens ?? this.usedTokens,
      contextWindow: contextWindow ?? this.contextWindow,
      conversationId: conversationId ?? this.conversationId,
      revision: revision ?? this.revision,
      providerKey: providerKey ?? this.providerKey,
      modelId: modelId ?? this.modelId,
      assistantId: assistantId ?? this.assistantId,
      computedAt: computedAt ?? this.computedAt,
      calibrated: calibrated ?? this.calibrated,
      hasUnknownNativeTokens:
          hasUnknownNativeTokens ?? this.hasUnknownNativeTokens,
      lastRequestInputTokens:
          lastRequestInputTokens ?? this.lastRequestInputTokens,
    );
  }
}

class ContextUsageService extends ChangeNotifier {
  ContextUsageService({
    required this._chatService,
    required this._settings,
    required this._assistants,
    required this._instructions,
    required this._worldBooks,
    this._memories,
    this._toolChanges,
    this._assemble,
    this._staleRefreshDelay = const Duration(milliseconds: 800),
    Future<T> Function<T>(T Function() computation)? runEstimate,
  }) : _runEstimate = runEstimate ?? Isolate.run {
    _settings.addListener(_onSettingsOrAssistantChanged);
    _assistants.addListener(_onSettingsOrAssistantChanged);
    _instructions.addListener(_onSettingsOrAssistantChanged);
    _worldBooks.addListener(_onSettingsOrAssistantChanged);
    _memories?.addListener(_onMemoryChanged);
    _toolChanges?.addListener(_onToolsChanged);
    ModelCatalogService.instance.addListener(_onSettingsOrAssistantChanged);
    ModelListMetadataCache.instance.addListener(_onSettingsOrAssistantChanged);
  }

  final ChatService _chatService;
  final SettingsProvider _settings;
  final AssistantProvider _assistants;
  final InstructionInjectionProvider _instructions;
  final WorldBookProvider _worldBooks;
  final MemoryProviderV2? _memories;
  final Listenable? _toolChanges;
  ContextAssemblyPreviewFn? _assemble;
  final Duration _staleRefreshDelay;
  final Future<T> Function<T>(T Function() computation) _runEstimate;

  final Map<String, ContextUsageSnapshot> _snapshots =
      <String, ContextUsageSnapshot>{};
  final Map<String, int> _inFlight = <String, int>{};
  final Map<String, int> _memoryChecks = <String, int>{};
  final Map<String, Timer> _debounce = <String, Timer>{};
  final Map<String, ({int? revision, Object ticket})> _usageReceipts = {};
  final Map<String, _UsageAnchor> _anchors = <String, _UsageAnchor>{};
  final Map<String, Object?> _snapshotConfigurations = <String, Object?>{};
  final Map<String, int> _previewHistoryRevisions = {};
  final Map<String, String?> _memorySnapshotHashes = {};
  final Map<String, DraftTokenCounter> _draftCounters = {};

  ({ContextUsageConfiguration config, Future<String> kind})? _receiptScope;

  Future<String> _receiptKind(ContextUsageConfiguration config) {
    final cached = _receiptScope;
    if (cached != null && cached.config == config) return cached.kind;
    final kind = _UsageAnchor.artifactKind(config);
    _receiptScope = (config: config, kind: kind);
    return kind;
  }

  // A missing receipt is common on upgrade. Reopening the same preview, or
  // overlapping refreshes, should not repeatedly probe an unchanged history.
  ({
    (String, int, String, ContextUsageConfiguration) key,
    Future<_UsageAnchor?> read,
  })?
  _lastReceiptLookup;

  Future<_UsageAnchor?> _loadReceipt(
    ChatDatabaseRepository repository,
    String conversationId,
    int historyRevision,
    String newest,
    Iterable<String> replyIds,
    _ResolvedIdentity resolved,
  ) {
    final key = (
      conversationId,
      historyRevision,
      newest,
      resolved.configuration,
    );
    final cached = _lastReceiptLookup;
    if (cached != null && cached.key == key) return cached.read;
    late final Future<_UsageAnchor?> read;
    read =
        _UsageAnchor.load(
          repository,
          replyIds,
          resolved,
          _receiptKind(resolved.configuration),
        ).onError<Object>((error, stack) {
          if (identical(_lastReceiptLookup?.read, read)) {
            _lastReceiptLookup = null;
          }
          FlutterLogger.log(
            'Could not restore context usage receipt: $error',
            tag: 'ContextUsage',
          );
          return null;
        });
    _lastReceiptLookup = (key: key, read: read);
    return read;
  }

  String? _activeConversationId;
  VoidCallback? _revisionListener;
  ValueListenable<int>? _revisionListenable;
  bool _disposed = false;

  String? get activeConversationId => _activeConversationId;

  ContextUsageSnapshot? get current {
    final id = _activeConversationId;
    if (id == null) return null;
    return _snapshots[id];
  }

  ContextUsageSnapshot? snapshot(String conversationId) =>
      _snapshots[conversationId];

  Future<RequestImageContext?> imageContextPreview(
    String conversationId,
  ) async {
    final resolved = _resolvedIdentity(conversationId);
    final assemble = _assemble;
    if (resolved == null || assemble == null) return null;
    return (await assemble(
      conversationId: conversationId,
      providerKey: resolved.providerKey,
      modelId: resolved.modelId,
      assistantId: resolved.assistantId,
    )).imageContext;
  }

  void bindAssembler(ContextAssemblyPreviewFn assemble) {
    _assemble = assemble;
  }

  /// Queues only the composer contribution; counting runs off the UI thread.
  void updateDraft(String conversationId, String text) {
    if (_disposed) return;
    _draftCounters
        .putIfAbsent(
          conversationId,
          () => DraftTokenCounter(
            onCountChanged: (_) {
              final snapshot = _snapshots[conversationId];
              if (snapshot != null) _foldDraft(conversationId, snapshot);
            },
          ),
        )
        .update(text);
  }

  void setActiveConversation(String? conversationId) {
    if (_activeConversationId == conversationId) {
      _syncResolvedIdentity();
      notifyListeners();
      return;
    }
    _unlistenRevision();
    _activeConversationId = conversationId;
    if (conversationId != null) {
      _listenRevision(conversationId);
      final snap = _snapshots[conversationId];
      final revision = _chatService.contextRevision(conversationId);
      if (snap != null &&
          (snap.revision != revision || !_hasCurrentHistory(conversationId)) &&
          snap.state != ContextUsageState.none) {
        _snapshots[conversationId] = snap.copyWith(
          state: ContextUsageState.stale,
        );
        _scheduleRefresh(conversationId);
      }
      _syncResolvedIdentity();
    }
    notifyListeners();
  }

  /// Callers do not await this, so a failure falls back to an estimate
  /// instead of escaping as an uncaught error.
  Future<void> recordUsage({
    required String conversationId,
    required String providerKey,
    required String modelId,
    required String? assistantId,
    required TokenUsage usage,
    required ChatMessage assistantMessage,
    Object? requestConfiguration,
    int? requestRevision,
    ContextSentInput? sentInput,
  }) async {
    if (_disposed || usage.promptTokens <= 0) return;
    final ticket = Object();
    try {
      final before = _resolvedIdentity(conversationId);
      if (before == null ||
          before.providerKey != providerKey ||
          before.modelId != modelId) {
        return;
      }
      final previousRevision = _usageReceipts[conversationId]?.revision;
      if (previousRevision != null &&
          requestRevision != null &&
          requestRevision < previousRevision &&
          previousRevision <= _chatService.contextRevision(conversationId)) {
        return;
      }
      _usageReceipts[conversationId] = (
        revision: requestRevision ?? previousRevision,
        ticket: ticket,
      );
      await _recordUsage(
        before: before,
        ticket: ticket,
        conversationId: conversationId,
        providerKey: providerKey,
        modelId: modelId,
        usage: usage,
        assistantMessage: assistantMessage,
        requestConfiguration: requestConfiguration,
        requestRevision: requestRevision,
        sentInput: sentInput,
      );
    } catch (_) {
      if (!_disposed &&
          identical(_usageReceipts[conversationId]?.ticket, ticket)) {
        _clearAnchor(conversationId);
        unawaited(refresh(conversationId, force: true));
      }
    }
  }

  Future<void> _recordUsage({
    required _ResolvedIdentity before,
    required Object ticket,
    required String conversationId,
    required String providerKey,
    required String modelId,
    required TokenUsage usage,
    required ChatMessage assistantMessage,
    required Object? requestConfiguration,
    required int? requestRevision,
    required ContextSentInput? sentInput,
  }) async {
    // Pin the revision before the memory read so a change made meanwhile
    // invalidates the anchor instead of adopting it.
    final revision = _chatService.contextRevision(conversationId);
    // Auto-compaction can change the revision during a request. Its input
    // usage remains a historical measurement even when it cannot calibrate
    // the current window. Record it before awaiting so a later response wins.
    final priorSnapshot = _snapshots[conversationId];
    final snapshot =
        priorSnapshot?.providerKey == providerKey &&
            priorSnapshot?.modelId == modelId
        ? priorSnapshot!
        : ContextUsageSnapshot(
            state: ContextUsageState.none,
            buckets: const ContextUsageBuckets(),
            usedTokens: 0,
            contextWindow: before.contextWindow,
            conversationId: conversationId,
            revision: revision,
            providerKey: providerKey,
            modelId: modelId,
            assistantId: before.assistantId,
            computedAt: null,
          );
    _snapshots[conversationId] = snapshot.copyWith(
      lastRequestInputTokens: usage.promptTokens,
    );
    final memoryHash = await _readMemoryHash(before);
    if (_disposed ||
        !identical(_usageReceipts[conversationId]?.ticket, ticket)) {
      return;
    }
    _memorySnapshotHashes[conversationId] = memoryHash;
    final resolved = _resolvedIdentity(conversationId);
    if (requestRevision == null ||
        (sentInput == null &&
            (requestRevision != revision ||
                _chatService.contextRevision(conversationId) != revision)) ||
        requestConfiguration == null ||
        resolved == null ||
        resolved.providerKey != providerKey ||
        resolved.modelId != modelId ||
        resolved.configuration != requestConfiguration) {
      _clearAnchor(conversationId);
      unawaited(refresh(conversationId, force: true));
      return;
    }
    final spec = resolved.spec;
    final used = contextTokensAfterTurn(
      usage: usage,
      assistantMessage: assistantMessage,
      replay: spec.reasoning.replay,
      toolEvents: _chatService.getToolEventsForMessage(assistantMessage),
    );
    final window = spec.contextWindow;
    final previous = _snapshots[conversationId];
    final draft = _draftCounters[conversationId]?.tokens ?? 0;
    final computedAt = DateTime.now();
    final storedAssistantId = resolved.assistantId;
    final configuration = resolved.configuration;
    _snapshotConfigurations[conversationId] = configuration;
    // A previously queued estimate (including its error handler) cannot replace this receipt.
    _inFlight[conversationId] = (_inFlight[conversationId] ?? 0) + 1;
    final anchor = _anchors[conversationId] = _UsageAnchor(
      sentInput: sentInput,
      reply: sentInput == null
          ? null
          : (id: assistantMessage.id, text: assistantMessage.content),
      measuredOutput: usage.completionTokens > 0,
      total: used,
      inputTokens: usage.promptTokens,
      revision: requestRevision,
      computedAt: computedAt,
      providerKey: providerKey,
      modelId: modelId,
      assistantId: storedAssistantId,
      configuration: configuration,
    );
    final buckets = (previous?.buckets ?? const ContextUsageBuckets()).copyWith(
      draft: draft,
    );
    final hasUnknownNativeTokens = previous?.hasUnknownNativeTokens ?? false;
    _snapshots[conversationId] = ContextUsageSnapshot(
      state: hasUnknownNativeTokens
          ? ContextUsageState.opaque
          : sentInput != null
          ? ContextUsageState.estimated
          : anchor.state,
      buckets: buckets,
      usedTokens: hasUnknownNativeTokens ? buckets.total : used + draft,
      contextWindow: window,
      conversationId: conversationId,
      revision: revision,
      providerKey: providerKey,
      modelId: modelId,
      assistantId: storedAssistantId,
      computedAt: computedAt,
      hasUnknownNativeTokens: hasUnknownNativeTokens,
      lastRequestInputTokens: previous?.lastRequestInputTokens,
    );
    notifyListeners();
    unawaited(refresh(conversationId, force: true));
  }

  /// Omitted [draftText] preserves the latest input; an explicit empty string
  /// clears it. Background refreshes never own the input field's state.
  Future<void> refresh(
    String conversationId, {
    String? draftText,
    bool force = false,
  }) async {
    if (_disposed) return;
    // Capture edits before any await so overlapping background work sees them.
    if (draftText != null) {
      updateDraft(conversationId, draftText);
    }
    final initial = _resolvedIdentity(conversationId);
    if (initial == null) return;
    final revision = _chatService.contextRevision(conversationId);
    final historyRevision = _chatService.compressionHistoryRevision(
      conversationId,
    );
    final check = (_memoryChecks[conversationId] ?? 0) + 1;
    _memoryChecks[conversationId] = check;
    int? generation;
    try {
      await _draftCounters[conversationId]?.flush();
      if (_disposed || _memoryChecks[conversationId] != check) return;
      final memoryHash = await _readMemoryHash(initial);
      if (_disposed || _memoryChecks[conversationId] != check) return;
      if (_chatService.contextRevision(conversationId) != revision ||
          _resolvedIdentity(conversationId)?.configuration !=
              initial.configuration) {
        _scheduleRefresh(conversationId);
        return;
      }
      _memorySnapshotHashes[conversationId] = memoryHash;
      final resolved = _resolvedIdentity(conversationId)!;
      final existing = _snapshots[conversationId];
      if (!force &&
          existing != null &&
          _anchors[conversationId]?.boundary == null &&
          _isFresh(existing, conversationId, resolved)) {
        _foldDraft(conversationId, existing);
        return;
      }

      // A cache hit must not cancel an already-running forced recalibration.
      generation = (_inFlight[conversationId] ?? 0) + 1;
      _inFlight[conversationId] = generation;
      var anchor = _anchors[conversationId];
      final sameRevision =
          anchor != null &&
          anchor.matches(resolved) &&
          anchor.revision == revision;
      _snapshotConfigurations[conversationId] = resolved.configuration;
      if (!sameRevision) {
        _snapshots[conversationId] = ContextUsageSnapshot(
          state: ContextUsageState.computing,
          buckets: existing?.buckets ?? const ContextUsageBuckets(),
          usedTokens: existing?.usedTokens ?? 0,
          contextWindow: resolved.contextWindow,
          conversationId: conversationId,
          revision: revision,
          providerKey: resolved.providerKey,
          modelId: resolved.modelId,
          assistantId: resolved.assistantId,
          computedAt: existing?.computedAt,
          hasUnknownNativeTokens: existing?.hasUnknownNativeTokens ?? false,
          lastRequestInputTokens:
              existing?.providerKey == resolved.providerKey &&
                  existing?.modelId == resolved.modelId
              ? existing?.lastRequestInputTokens
              : null,
        );
        notifyListeners();
      }

      final assemble = _assemble;
      final preview = assemble == null
          ? const ContextAssemblyPreview(
              systemText: '',
              injectionsText: '',
              historyText: '',
              tools: [],
              images: [],
            )
          : await assemble(
              conversationId: conversationId,
              providerKey: resolved.providerKey,
              modelId: resolved.modelId,
              assistantId: resolved.assistantId,
            );
      if (_disposed || _inFlight[conversationId] != generation) return;
      final opaque = preview.apiMessages.any(
        (m) => m[nativeCompactionMessageKey] is Map,
      );
      final repository = _chatService.isTemporaryConversation(conversationId)
          ? null
          : _chatService.chatRepositoryOrNull;
      if (!opaque &&
          anchor == null &&
          repository != null &&
          !_usageReceipts.containsKey(conversationId)) {
        final replyIds = preview.newestAssistantIds;
        final newest = replyIds.firstOrNull;
        if (newest != null) {
          final saved = await _loadReceipt(
            repository,
            conversationId,
            historyRevision,
            newest,
            replyIds,
            resolved,
          );
          if (_disposed ||
              _inFlight[conversationId] != generation ||
              _usageReceipts.containsKey(conversationId)) {
            return;
          }
          if (saved != null) _anchors[conversationId] = anchor = saved;
        }
      }
      final matching = anchor != null && anchor.matches(resolved);
      final job = ContextEstimateJob(
        preview: preview,
        kind: resolved.kind,
        measuredReply: !opaque && matching ? anchor.reply : null,
        previousBoundary: !opaque && matching ? anchor.boundary : null,
        sentInput: !opaque && matching ? anchor.sentInput : null,
      );
      final measurement = await _runEstimate(job.measure);
      if (_disposed || _inFlight[conversationId] != generation) return;
      final replyId = anchor?.reply?.id;
      final verified = measurement.boundary;
      final prefix = measurement.measuredPrefix;
      final measuredBuckets = anchor != null && prefix != null
          ? calibrateContextUsageBuckets(
              estimated: ContextUsageBuckets.fromEstimate(prefix),
              anchorTotal: anchor.total,
            )
          : null;
      if (repository != null &&
          replyId != null &&
          verified != null &&
          prefix != null) {
        // Save the proof before publishing the exact total. A restored proof
        // has no pending reply and does not rewrite the database on refresh.
        await anchor!.save(
          repository,
          replyId,
          verified,
          measuredBuckets,
          _receiptKind(resolved.configuration),
        );
        if (_disposed || _inFlight[conversationId] != generation) return;
      }
      final latestMemoryHash = await _readMemoryHash(resolved);
      if (_disposed || _inFlight[conversationId] != generation) return;
      if (_chatService.contextRevision(conversationId) != revision ||
          _chatService.compressionHistoryRevision(conversationId) !=
              historyRevision) {
        _scheduleRefresh(conversationId);
        return;
      }
      if (_resolvedIdentity(conversationId)?.configuration !=
          resolved.configuration) {
        return;
      }
      if (latestMemoryHash != memoryHash) {
        _memorySnapshotHashes[conversationId] = latestMemoryHash;
        _clearAnchor(conversationId);
        final snapshot = _snapshots[conversationId];
        if (snapshot != null) {
          _snapshots[conversationId] = snapshot.copyWith(
            state: ContextUsageState.stale,
          );
          notifyListeners();
        }
        _scheduleRefresh(conversationId);
        return;
      }
      if (!identical(anchor, _anchors[conversationId])) return;
      _previewHistoryRevisions[conversationId] = historyRevision;
      _snapshots[conversationId] = _snapshotFromEstimate(
        conversationId: conversationId,
        revision: revision,
        resolved: resolved,
        measurement: measurement,
        measuredBuckets: measuredBuckets,
        opaque: opaque,
        sameRevision: sameRevision,
        messageCount: preview.apiMessages.length,
      );
      notifyListeners();
    } catch (error, stack) {
      if (_disposed ||
          (generation == null
              ? _memoryChecks[conversationId] != check
              : _inFlight[conversationId] != generation)) {
        return;
      }
      FlutterLogger.log(
        'Context usage refresh failed for $conversationId: $error\n$stack',
        tag: 'ContextUsage',
      );
      final fallback = _snapshots[conversationId];
      _clearAnchor(conversationId);
      _snapshots[conversationId] =
          fallback?.copyWith(state: ContextUsageState.failed) ??
          ContextUsageSnapshot(
            state: ContextUsageState.failed,
            buckets: const ContextUsageBuckets(),
            usedTokens: 0,
            contextWindow: initial.contextWindow,
            conversationId: conversationId,
            revision: revision,
            providerKey: initial.providerKey,
            modelId: initial.modelId,
            assistantId: initial.assistantId,
            computedAt: null,
          );
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _settings.removeListener(_onSettingsOrAssistantChanged);
    _assistants.removeListener(_onSettingsOrAssistantChanged);
    _instructions.removeListener(_onSettingsOrAssistantChanged);
    _worldBooks.removeListener(_onSettingsOrAssistantChanged);
    _memories?.removeListener(_onMemoryChanged);
    _toolChanges?.removeListener(_onToolsChanged);
    ModelCatalogService.instance.removeListener(_onSettingsOrAssistantChanged);
    ModelListMetadataCache.instance.removeListener(
      _onSettingsOrAssistantChanged,
    );
    _unlistenRevision();
    for (final timer in _debounce.values) {
      timer.cancel();
    }
    _debounce.clear();
    for (final counter in _draftCounters.values) {
      counter.dispose();
    }
    _draftCounters.clear();
    super.dispose();
  }

  ContextUsageSnapshot _snapshotFromEstimate({
    required String conversationId,
    required int revision,
    required _ResolvedIdentity resolved,
    required ContextEstimateMeasurement measurement,
    required ContextUsageBuckets? measuredBuckets,
    required bool opaque,
    required bool sameRevision,
    required int messageCount,
  }) {
    final anchor = _anchors[conversationId];
    final previous = _snapshots[conversationId];
    var lastRequestInputTokens =
        previous?.providerKey == resolved.providerKey &&
            previous?.modelId == resolved.modelId
        ? previous?.lastRequestInputTokens
        : null;
    final draft = _draftCounters[conversationId]?.tokens ?? 0;
    final counts = measurement.counts;
    var buckets = ContextUsageBuckets.fromEstimate(counts, draft: draft);
    var used = buckets.total;
    var state = opaque ? ContextUsageState.opaque : ContextUsageState.estimated;
    var calibrated = false;
    var computedAt = DateTime.now();
    final boundary = measurement.boundary;
    if (!opaque && anchor != null && boundary != null) {
      lastRequestInputTokens ??= anchor.inputTokens;
      if (measurement.measuredPrefix != null) {
        anchor.buckets = measuredBuckets;
        anchor.boundary = boundary;
        anchor.sentInput = null;
        anchor.reply = null;
      }
      buckets = ContextUsageBuckets.fromEstimate(
        counts,
        base: anchor.buckets ?? const ContextUsageBuckets(),
        draft: draft,
      );
      used = anchor.total + counts.total + draft;
      calibrated = anchor.buckets != null;
      if (boundary.length == messageCount) {
        state = anchor.state;
        computedAt = anchor.computedAt;
      }
    } else if (!opaque &&
        sameRevision &&
        anchor != null &&
        anchor.sentInput == null &&
        anchor.boundary == null) {
      final scaled = calibrateContextUsageBuckets(
        estimated: buckets,
        anchorTotal: anchor.total,
      );
      buckets = scaled ?? ContextUsageBuckets(draft: draft);
      used = anchor.total + draft;
      calibrated = scaled != null;
      state = anchor.state;
      computedAt = anchor.computedAt;
    } else {
      _clearAnchor(conversationId);
    }
    return ContextUsageSnapshot(
      state: state,
      buckets: buckets,
      usedTokens: used,
      contextWindow: resolved.contextWindow,
      conversationId: conversationId,
      revision: revision,
      providerKey: resolved.providerKey,
      modelId: resolved.modelId,
      assistantId: resolved.assistantId,
      computedAt: computedAt,
      hasUnknownNativeTokens: opaque,
      calibrated: calibrated,
      lastRequestInputTokens: lastRequestInputTokens,
    );
  }

  void _clearAnchor(String conversationId) {
    _anchors.remove(conversationId);
  }

  void _foldDraft(String conversationId, ContextUsageSnapshot existing) {
    final draftTokens = _draftCounters[conversationId]?.tokens ?? 0;
    if (existing.buckets.draft == draftTokens) return;
    final usedWithoutDraft = existing.usedTokens - existing.buckets.draft;
    _snapshots[conversationId] = existing.copyWith(
      buckets: existing.buckets.copyWith(draft: draftTokens),
      usedTokens: usedWithoutDraft + draftTokens,
    );
    notifyListeners();
  }

  bool _isFresh(
    ContextUsageSnapshot snapshot,
    String conversationId,
    _ResolvedIdentity resolved,
  ) {
    if (snapshot.state != ContextUsageState.exact &&
        snapshot.state != ContextUsageState.estimated &&
        snapshot.state != ContextUsageState.opaque) {
      return false;
    }
    return _hasCurrentHistory(conversationId) &&
        snapshot.revision == _chatService.contextRevision(conversationId) &&
        snapshot.providerKey == resolved.providerKey &&
        snapshot.modelId == resolved.modelId &&
        snapshot.assistantId == resolved.assistantId &&
        _snapshotConfigurations[conversationId] == resolved.configuration;
  }

  bool _hasCurrentHistory(String id) =>
      _previewHistoryRevisions[id] ==
      _chatService.compressionHistoryRevision(id);

  void _listenRevision(String conversationId) {
    final listenable = _chatService.compressionHistoryRevisionListenable(
      conversationId,
    );
    void listener() => _onActiveRevisionChanged(conversationId);
    listenable.addListener(listener);
    _revisionListenable = listenable;
    _revisionListener = listener;
  }

  void _unlistenRevision() {
    final listenable = _revisionListenable;
    final listener = _revisionListener;
    if (listenable != null && listener != null) {
      listenable.removeListener(listener);
    }
    _revisionListenable = null;
    _revisionListener = null;
  }

  void _onActiveRevisionChanged(String conversationId) {
    if (_activeConversationId != conversationId) return;
    final snap = _snapshots[conversationId];
    final revision = _chatService.contextRevision(conversationId);
    if (snap != null &&
        (snap.revision != revision || !_hasCurrentHistory(conversationId)) &&
        snap.state != ContextUsageState.none) {
      _snapshots[conversationId] = snap.copyWith(
        state: ContextUsageState.stale,
      );
      notifyListeners();
    }
    _scheduleRefresh(conversationId);
  }

  void _onSettingsOrAssistantChanged() {
    final id = _activeConversationId;
    if (id == null) return;
    _syncResolvedIdentity();
  }

  void _onToolsChanged() {
    final ids = _snapshots.keys.where((id) {
      final conversation = _chatService.getConversation(id);
      final assistant = _assistants.resolveConversationAssistant(
        conversation?.assistantId,
      );
      return ConversationMcpSettings.effectiveServerIds(
        assistant,
        conversation,
      ).isNotEmpty;
    }).toList();
    for (final id in ids) {
      _inFlight[id] = (_inFlight[id] ?? 0) + 1;
      _snapshots[id] = _snapshots[id]!.copyWith(state: ContextUsageState.stale);
      _scheduleRefresh(id);
    }
    if (ids.contains(_activeConversationId)) notifyListeners();
  }

  void _onMemoryChanged() {
    final id = _activeConversationId;
    if (id != null) unawaited(refresh(id));
  }

  Future<String?> _readMemoryHash(_ResolvedIdentity identity) =>
      readContextMemorySnapshotHash(
        repository: _chatService.chatRepositoryOrNull,
        settings: _settings,
        assistant: identity.assistant,
      );

  void _syncResolvedIdentity() {
    final id = _activeConversationId;
    if (id == null) return;
    final resolved = _resolvedIdentity(id);
    final snap = _snapshots[id];
    if (resolved == null || snap == null) return;
    if (snap.providerKey == resolved.providerKey &&
        snap.modelId == resolved.modelId &&
        snap.assistantId == resolved.assistantId &&
        _snapshotConfigurations[id] == resolved.configuration) {
      return;
    }
    _clearAnchor(id);
    _inFlight[id] = (_inFlight[id] ?? 0) + 1;
    _snapshots[id] = snap.copyWith(state: ContextUsageState.stale);
    notifyListeners();
    _scheduleRefresh(id);
  }

  void _scheduleRefresh(String conversationId) {
    if (_activeConversationId != conversationId) return;
    _debounce[conversationId]?.cancel();
    _debounce[conversationId] = Timer(_staleRefreshDelay, () {
      _debounce.remove(conversationId);
      if (_activeConversationId != conversationId) return;
      unawaited(refresh(conversationId));
    });
  }

  _ResolvedIdentity? _resolvedIdentity(String conversationId) {
    final conversation = _chatService.getConversation(conversationId);
    if (conversation == null) return null;
    final assistantId = conversation.assistantId;
    final assistant = _assistants.resolveConversationAssistant(assistantId);
    final model = resolveChatModel(
      _settings,
      conversation: conversation,
      assistant: assistant,
    );
    final providerKey = model.providerKey;
    final modelId = model.modelId;
    if (providerKey == null || modelId == null) return null;
    final cfg = _settings.getProviderConfig(providerKey);
    final spec = ModelSpecResolver.instance.spec(cfg, modelId);
    return _ResolvedIdentity(
      providerKey: providerKey,
      modelId: modelId,
      assistantId: assistant?.id ?? assistantId,
      kind: ProviderConfig.classify(
        providerKey,
        explicitType: cfg.providerType,
      ),
      spec: spec,
      assistant: assistant,
      configuration: contextUsageConfiguration(
        settings: _settings,
        config: cfg,
        providerKey: providerKey,
        modelId: modelId,
        assistant: assistant,
        assistants: _assistants,
        assistantId: assistantId,
        instructions: _instructions,
        worldBooks: _worldBooks,
        conversation: conversation,
        memorySnapshotHash: _memorySnapshotHashes[conversationId],
      ),
    );
  }
}

class _UsageAnchor {
  _UsageAnchor({
    required this.sentInput,
    required this.reply,
    required this.measuredOutput,
    required this.total,
    required this.inputTokens,
    this.revision,
    required this.computedAt,
    required this.providerKey,
    required this.modelId,
    required this.assistantId,
    required this.configuration,
  });

  ({String id, String text})? reply;
  ContextSentInput? sentInput;
  final bool measuredOutput;
  ContextEstimateBoundary? boundary;
  ContextUsageBuckets? buckets;

  // The immutable model spec is compared directly in memory. Serialize its
  // request settings only when a durable scope key is needed, off the UI isolate.
  static Future<String> artifactKind(ContextUsageConfiguration cfg) =>
      Isolate.run(() {
        final spec = cfg.settings.spec;
        final scope = jsonEncode([
          cfg.settings.options,
          cfg.memorySnapshotHash,
          spec.id,
          spec.apiModelId,
          spec.displayName,
          spec.type.name,
          [for (final value in spec.input) value.name],
          [for (final value in spec.output) value.name],
          [for (final value in spec.abilities) value.name],
          spec.reasoning.toJson(),
          spec.sampling.name,
          spec.contextWindow,
          spec.maxOutput,
          spec.pricing?.toJson(),
          spec.headers,
          spec.body,
          spec.builtInTools,
          spec.dynamicWebSearch,
          spec.remoteImageUrls,
          spec.promptCacheControl,
        ]);
        return 'context_usage_v1_${sha256.convert(utf8.encode(scope))}';
      });

  ({ContextEstimateBoundary boundary, Future<void> write})? _pendingSave;

  Future<void> save(
    ChatDatabaseRepository repository,
    String replyId,
    ContextEstimateBoundary verified,
    ContextUsageBuckets? measuredBuckets,
    Future<String> kind,
  ) {
    final pending = _pendingSave;
    if (pending != null && pending.boundary == verified) return pending.write;
    Future<void> writeReceipt() =>
        _write(repository, replyId, verified, measuredBuckets, kind);
    final write = pending == null
        ? writeReceipt()
        : pending.write.then((_) => writeReceipt());
    _pendingSave = (boundary: verified, write: write);
    return write;
  }

  Future<void> _write(
    ChatDatabaseRepository repository,
    String replyId,
    ContextEstimateBoundary verified,
    ContextUsageBuckets? measuredBuckets,
    Future<String> kind,
  ) async {
    try {
      await repository.setProviderArtifact(
        replyId,
        await kind,
        jsonEncode({
          'length': verified.length,
          'digest': verified.digest,
          'total': total,
          'input': inputTokens,
          'measuredOutput': measuredOutput,
          'buckets': measuredBuckets?._values,
        }),
      );
    } catch (error) {
      FlutterLogger.log(
        'Could not save context usage receipt: $error',
        tag: 'ContextUsage',
      );
    }
  }

  static Future<_UsageAnchor?> load(
    ChatDatabaseRepository repository,
    Iterable<String> replyIds,
    _ResolvedIdentity identity,
    Future<String> kind,
  ) async {
    final artifact = await repository.mostRecentSelectedArtifact(
      replyIds,
      await kind,
    );
    if (artifact == null) return null;
    if (jsonDecode(artifact.payload) case {
      'length': final int length,
      'digest': final String digest,
      'total': final int total,
      'input': final int input,
      'measuredOutput': final bool measuredOutput,
      'buckets': final rawBuckets,
    } when length > 0 && digest.length == 64 && input > 0 && total >= 0) {
      ContextUsageBuckets? buckets;
      if (rawBuckets != null) {
        if (rawBuckets is! List ||
            (rawBuckets.length != 11 && rawBuckets.length != 12)) {
          return null;
        }
        var remaining = total;
        for (final value in rawBuckets) {
          if (value is! int || value < 0 || value > remaining) return null;
          remaining -= value;
        }
        if (remaining != 0) return null;
        buckets = ContextUsageBuckets._fromValues(rawBuckets.cast<int>());
      }
      return _UsageAnchor(
          sentInput: null,
          reply: null,
          total: total,
          inputTokens: input,
          measuredOutput: measuredOutput,
          computedAt: artifact.updatedAt,
          providerKey: identity.providerKey,
          modelId: identity.modelId,
          assistantId: identity.assistantId,
          configuration: identity.configuration,
        )
        ..boundary = (length: length, digest: digest)
        ..buckets = buckets;
    }
    return null;
  }

  ContextUsageState get state =>
      measuredOutput ? ContextUsageState.exact : ContextUsageState.estimated;

  bool matches(_ResolvedIdentity identity) =>
      providerKey == identity.providerKey &&
      modelId == identity.modelId &&
      assistantId == identity.assistantId &&
      configuration == identity.configuration;

  final int total;
  final int inputTokens;
  final int? revision;
  final DateTime computedAt;
  final String providerKey;
  final String modelId;
  final String? assistantId;
  final ContextUsageConfiguration configuration;
}

class _ResolvedIdentity {
  const _ResolvedIdentity({
    required this.providerKey,
    required this.modelId,
    required this.assistantId,
    required this.kind,
    required this.spec,
    required this.assistant,
    required this.configuration,
  });

  final String providerKey;
  final String modelId;
  final String? assistantId;
  final ProviderKind kind;
  final ModelSpec spec;
  final Assistant? assistant;
  final ContextUsageConfiguration configuration;

  int? get contextWindow => spec.contextWindow;
}
