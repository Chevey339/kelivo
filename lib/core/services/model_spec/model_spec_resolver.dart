import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../models/model_spec.dart';
import '../../models/provider_oauth.dart';
import '../../providers/settings_provider.dart';
import '../../utils/provider_url.dart';
import '../media/fal_model_catalog.dart';
import '../media/gemini_media_models.dart';
import '../media/ark_media_models.dart';
import '../media/replicate_models.dart';
import '../media/tokendance_media_protocol.dart';
import '../media/openrouter_media_catalog.dart';
import '../../models/media_creation.dart' show MediaMode;
import '../model_catalog/catalog_entry.dart';
import '../model_catalog/model_catalog_service.dart';
import 'model_defaults_guesser.dart';
import 'model_list_metadata_cache.dart';
import 'ollama_model_service.dart';
import 'vendor_defaults.dart';

/// Responses media support depends on both the upstream model and the
/// connection. In particular, Codex accepts audio but rejects video_read.
enum ResponsesMediaSupport {
  none,
  manualAudio,
  audio,
  audioAndVideo;

  static final _astra = RegExp(r'^gpt-6\.3-astra(?:-\d{4}-\d{2}-\d{2})?$');

  static bool isAstra(String upstreamId) => _astra.hasMatch(upstreamId);

  static ResponsesMediaSupport resolve(
    ProviderConfig config,
    String upstreamId,
  ) {
    if (config.useResponseApi != true ||
        !isAstra(upstreamId) ||
        config.kind != ProviderKind.openai) {
      return none;
    }
    if (config.oauthProvider == OAuthProvider.chatgpt) return audio;
    if (config.isOAuth) return none;
    final uri = Uri.tryParse(config.baseUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return none;
    }
    if (uri.host != 'api.openai.com') return manualAudio;
    return uri.port == 443 && (uri.path == '/v1' || uri.path == '/v1/')
        ? audioAndVideo
        : none;
  }

  // An old audio checkbox or a change of endpoint must not authorize sending
  // recordings from chat history. Keep the URL itself out of model overrides.
  static const consentKey = 'responsesAudioConsent';

  static String consentScope(ProviderConfig config, String upstreamId) {
    final endpoint = Uri.parse(resolveRequestUrl(config)).toString();
    return sha256
        .convert(utf8.encode(jsonEncode([config.id, endpoint, upstreamId])))
        .toString();
  }

  static ModelSpecOverride applyConsent(
    ProviderConfig config,
    String modelKey,
    ModelSpecOverride override,
  ) {
    final upstream = override.apiModelId ?? modelKey;
    final requiredScope =
        override.input?.contains(Modality.audio) == true &&
            resolve(config, upstream) == manualAudio
        ? consentScope(config, upstream)
        : null;
    if (override.extra[consentKey] == requiredScope) return override;

    // Drop both fields together. A relay grant cannot become an ordinary
    // audio override when the provider switches protocols.
    return override.copyWith(
      input: override.input?.where((m) => m != Modality.audio).toList(),
      extra: {...override.extra}..remove(consentKey),
    );
  }
}

enum SpecSource {
  override,
  catalog,
  guess,
  vendor,
  fallback,
  learned,
  providerDefault,
}

enum ModelSpecField {
  type,
  input,
  output,
  abilities,
  reasoningDialect,
  reasoningLevels,
  reasoningCanDisable,
  reasoningDefaultLevel,
  reasoningBudgets,
  reasoningReplay,
  sampling,
  contextWindow,
  maxOutput,
  pricing,
  dynamicWebSearch,
  remoteImageUrls,
  promptCacheControl,
}

@immutable
class ResolvedModelSpec {
  const ResolvedModelSpec({
    required this.spec,
    required this.base,
    required this.override,
    required this.sources,
    this.catalog,
  });

  final ModelSpec spec;
  final ModelSpec base;
  final ModelSpecOverride override;
  final Map<ModelSpecField, SpecSource> sources;
  final CatalogMatch? catalog;
}

class _MemoEntry {
  const _MemoEntry({
    required this.resolved,
    required this.rawOverride,
    required this.catalogVersion,
    required this.fingerprint,
  });

  final ResolvedModelSpec resolved;
  final Object? rawOverride;
  final int catalogVersion;
  final int fingerprint;
}

class ModelSpecResolver {
  ModelSpecResolver({
    ModelCatalogService? catalog,
    OllamaModelService? ollama,
    ModelListMetadataCache? modelLists,
  }) : _catalog = catalog ?? ModelCatalogService.instance,
       _ollama = ollama ?? OllamaModelService.instance,
       _modelLists = modelLists ?? ModelListMetadataCache.instance {
    _catalog.addListener(_onCatalogChanged);
  }

  static final ModelSpecResolver instance = ModelSpecResolver();

  static const int _memoCap = 4096;
  static const List<ReasoningLevel> _effortLadder = [
    ReasoningLevel.low,
    ReasoningLevel.medium,
    ReasoningLevel.high,
  ];
  static const List<ReasoningLevel> _budgetLadder = [
    ReasoningLevel.low,
    ReasoningLevel.medium,
    ReasoningLevel.high,
    ReasoningLevel.xhigh,
    ReasoningLevel.max,
  ];
  static const Map<ReasoningLevel, double> _budgetPct = {
    ReasoningLevel.minimal: 0.05,
    ReasoningLevel.low: 0.05,
    ReasoningLevel.medium: 0.5,
    ReasoningLevel.high: 0.8,
    ReasoningLevel.xhigh: 0.9,
    ReasoningLevel.max: 1.0,
  };
  static const Map<ReasoningLevel, int> _fixedBudgets = {
    ReasoningLevel.minimal: 512,
    ReasoningLevel.low: 1024,
    ReasoningLevel.medium: 4096,
    ReasoningLevel.high: 8192,
    ReasoningLevel.xhigh: 16000,
    ReasoningLevel.max: 32000,
  };
  static const Set<ReasoningDialect> _budgetDialects = {
    ReasoningDialect.anthropicBudget,
    ReasoningDialect.geminiThinkingBudget,
    ReasoningDialect.qwenEnableThinking,
    ReasoningDialect.siliconflowEnableThinking,
    ReasoningDialect.openrouterReasoning,
  };

  final ModelCatalogService _catalog;
  final OllamaModelService _ollama;
  final ModelListMetadataCache _modelLists;

  Map<String, OpenRouterMediaModel> cachedOpenRouterMedia(
    ProviderConfig cfg,
    MediaMode mode,
  ) => _modelLists.openRouterCatalog(cfg, mode);
  final Map<(String, String), _MemoEntry> _memo = {};
  int _seenCatalogVersion = -1;

  ModelSpec spec(ProviderConfig cfg, String modelKey, {String? displayName}) =>
      resolve(cfg, modelKey, displayName: displayName).spec;

  /// Finds a configured name for a saved compression model reference.
  String? compressionModelDisplayName(
    String storedModel,
    Map<String, ProviderConfig> providers,
  ) {
    const separator = ' / ';
    ({ProviderConfig provider, String modelId})? match;
    // Provider keys and model IDs can both contain the separator.
    for (
      var boundary = storedModel.indexOf(separator);
      boundary >= 0;
      boundary = storedModel.indexOf(separator, boundary + 1)
    ) {
      final provider = providers[storedModel.substring(0, boundary)];
      if (provider == null) continue;
      final modelId = storedModel.substring(boundary + separator.length);
      if (!provider.modelOverrides.containsKey(modelId) &&
          !provider.models.contains(modelId)) {
        continue;
      }
      if (match != null) return null;
      match = (provider: provider, modelId: modelId);
    }
    return match == null
        ? null
        : resolve(match.provider, match.modelId).override.displayName;
  }

  Future<ModelListRefresh> startModelListRefresh(ProviderConfig cfg) =>
      _modelLists.startRefresh(cfg);

  ResolvedModelSpec resolve(
    ProviderConfig cfg,
    String modelKey, {
    String? displayName,
  }) {
    cfg = cfg.forModelProtocol(modelKey);
    final rawOverride = _rawOverride(cfg, modelKey);
    if (cfg.isLlamaCpp) {
      return _llamaCpp(cfg, modelKey, displayName, rawOverride);
    }
    final catalogVersion = _catalog.version;
    final fingerprint = Object.hash(
      _fingerprint(cfg, displayName),
      _ollama.version,
      _ollama.cacheScope(cfg),
      _modelLists.version,
    );
    final key = (cfg.id, modelKey);
    final cached = _memo[key];
    if (cached != null &&
        identical(cached.rawOverride, rawOverride) &&
        cached.catalogVersion == catalogVersion &&
        cached.fingerprint == fingerprint) {
      return cached.resolved;
    }

    final resolved = _resolveUncached(
      cfg,
      modelKey,
      displayName: displayName,
      rawOverride: rawOverride,
    );
    if (_memo.length >= _memoCap) {
      _memo.clear();
    }
    _memo[key] = _MemoEntry(
      resolved: resolved,
      rawOverride: rawOverride,
      catalogVersion: catalogVersion,
      fingerprint: fingerprint,
    );
    _seenCatalogVersion = catalogVersion;
    return resolved;
  }

  void invalidate() {
    _memo.clear();
    _seenCatalogVersion = _catalog.version;
  }

  void _onCatalogChanged() {
    if (_catalog.version != _seenCatalogVersion) {
      invalidate();
    }
  }

  // Local aliases can have the same names as unrelated hosted models.
  // Never apply name guesses, hosted vendor rules or learned alias limits.
  ResolvedModelSpec _llamaCpp(
    ProviderConfig cfg,
    String key,
    String? name,
    Object? raw,
  ) {
    // Keep saved non-chat types dormant while the chat-only profile is on.
    final ov = raw is Map
        ? ModelSpecOverride.fromJson(raw).copyWith(clearType: true)
        : const ModelSpecOverride();
    final info = cfg.llamaModel(ov.apiModelId ?? key);
    final runtime = info?.runtime;
    final effort = info != null && info.efforts.isNotEmpty;
    final base = ModelSpec(
      id: key,
      displayName: name ?? key,
      contextWindow: runtime ?? cfg.defaultContextWindow,
      input: [
        Modality.text,
        if (info?.vision == true) Modality.image,
        if (info?.video == true) Modality.video,
      ],
      remoteImageUrls: false,
      abilities: [
        if (info?.supportsTools == true) ModelAbility.tool,
        if (effort) ModelAbility.reasoning,
      ],
      reasoning: effort
          ? ReasoningSpec(
              dialect: ReasoningDialect.openaiReasoningEffort,
              levels: info.efforts,
              canDisable: info.canDisable,
            )
          : const ReasoningSpec(),
    );
    final sources = <ModelSpecField, SpecSource>{
      if (info?.vision != null || info?.video != null)
        ModelSpecField.input: SpecSource.vendor,
      if (info?.supportsTools != null || info?.reasoningEffort != null)
        ModelSpecField.abilities: SpecSource.vendor,
      if (effort) ...{
        ModelSpecField.reasoningDialect: SpecSource.vendor,
        ModelSpecField.reasoningLevels: SpecSource.vendor,
        ModelSpecField.reasoningCanDisable: SpecSource.vendor,
      },
      if (runtime != null)
        ModelSpecField.contextWindow: SpecSource.vendor
      else if (cfg.defaultContextWindow != null)
        ModelSpecField.contextWindow: SpecSource.providerDefault,
    };
    var spec = ov.applyTo(base, applyDisplayName: true);
    _markOverrideSources(ov, sources);
    if (effort && ov.reasoning != null) {
      // An override can narrow the choices. Keep unsupported saved levels
      // dormant until a worker that accepts them is available again.
      final levels = spec.reasoning.levels
          .where(info.efforts.contains)
          .toList();
      spec = spec.copyWith(
        reasoning: spec.reasoning.copyWith(
          levels: levels.isEmpty ? info.efforts : levels,
          canDisable: spec.reasoning.canDisable && info.canDisable,
        ),
      );
    }
    if (runtime != null && (spec.contextWindow ?? 0) > runtime) {
      spec = spec.copyWith(contextWindow: runtime);
      sources[ModelSpecField.contextWindow] = SpecSource.vendor;
    }
    return ResolvedModelSpec(
      spec: spec,
      base: base,
      override: ov,
      sources: sources,
    );
  }

  ResolvedModelSpec _resolveUncached(
    ProviderConfig cfg,
    String modelKey, {
    required String? displayName,
    required Object? rawOverride,
  }) {
    final ov = rawOverride is Map
        ? VendorDefaults.effectiveOverride(
            cfg,
            modelKey,
            ResponsesMediaSupport.applyConsent(
              cfg,
              modelKey,
              ModelSpecOverride.fromJson(rawOverride),
            ),
          )
        : const ModelSpecOverride();
    final upstreamId = ov.apiModelId ?? modelKey;
    final upstreamMatch = _catalog.lookup(cfg, upstreamId);
    final keyMatch = upstreamId != modelKey
        ? _catalog.lookup(cfg, modelKey)
        : null;
    final match = upstreamMatch ?? keyMatch;
    final upstreamMetadata = _modelLists.lookup(cfg, upstreamId);
    final keyMetadata = upstreamId != modelKey
        ? _modelLists.lookup(cfg, modelKey)
        : null;
    final guessId =
        isArkMediaHost(Uri.tryParse(cfg.baseUrl)?.host ?? '') ||
            cfg.id.toLowerCase() == 'bytedance'
        ? arkMediaFamily(upstreamId, modelKey, ov.displayName ?? displayName)
        : upstreamId;
    final guess = ModelDefaultsGuesser.guess(guessId);
    final vendor = VendorDefaults.forProvider(cfg, modelId: upstreamId);
    final sources = <ModelSpecField, SpecSource>{};

    final catalogOutputs =
        upstreamMetadata?.catalogOutputs ?? keyMetadata?.catalogOutputs;
    final type = _resolveType(
      catalogOutputs: catalogOutputs,
      mediaProtocol:
          upstreamMetadata?.mediaProtocol ?? keyMetadata?.mediaProtocol,
      id: upstreamId,
      guess: guess,
      match: match,
      sources: sources,
    );
    final input = _resolveModalities(
      catalogValues: match?.model.inputModalities,
      guessValues: guess.input,
      field: ModelSpecField.input,
      sources: sources,
    );
    var output = _resolveModalities(
      catalogValues: match?.model.outputModalities,
      guessValues: guess.output,
      field: ModelSpecField.output,
      sources: sources,
    );
    if (type == ModelType.chat &&
        catalogOutputs?.image == true &&
        !output.contains(Modality.image)) {
      output = {...output, Modality.text, Modality.image}.toList();
      sources[ModelSpecField.output] = SpecSource.vendor;
    }
    final abilities = _resolveAbilities(
      match: match,
      guess: guess,
      sources: sources,
    );

    final reasoning = _resolveReasoning(
      guess: guess,
      vendor: vendor,
      match: match,
      sources: sources,
    );
    final sampling = _resolveSampling(
      match: match,
      guess: guess,
      sources: sources,
    );
    final contextWindow =
        _pick<int>(
          vendor:
              upstreamMetadata?.contextWindow ??
              keyMetadata?.contextWindow ??
              upstreamMatch?.contextWindowHint ??
              keyMatch?.contextWindowHint,
          catalog: match?.model.contextLimit,
          field: ModelSpecField.contextWindow,
          sources: sources,
        ) ??
        (cfg.oauthProvider == OAuthProvider.grok &&
                upstreamId == grokComposerFastModelId
            ? 200000
            : null);
    final maxOutput = _pick<int>(
      vendor: upstreamMetadata?.maxOutput ?? keyMetadata?.maxOutput,
      catalog: match?.model.outputLimit,
      guess: guess.maxOutput,
      field: ModelSpecField.maxOutput,
      sources: sources,
    );
    final pricing = _pick<ModelPricing>(
      vendor: upstreamMetadata?.pricing ?? keyMetadata?.pricing,
      catalog:
          _catalogPricing(match) ??
          _listPricing(_catalog.listPrice(upstreamId)) ??
          (upstreamId != modelKey
              ? _listPricing(_catalog.listPrice(modelKey))
              : null),
      field: ModelSpecField.pricing,
      sources: sources,
    );

    var base = ModelSpec(
      id: modelKey,
      displayName: displayName ?? modelKey,
      type: type,
      input: type == ModelType.chat
          ? _protocolInput(cfg, upstreamId, input)
          : input,
      output: output,
      abilities: abilities,
      reasoning: reasoning,
      sampling: sampling,
      contextWindow: contextWindow,
      maxOutput: maxOutput,
      pricing: pricing,
      dynamicWebSearch: guess.dynamicWebSearch,
      remoteImageUrls: guess.remoteImageUrls,
      promptCacheControl: guess.promptCacheControl,
    );
    sources[ModelSpecField.dynamicWebSearch] = SpecSource.guess;
    sources[ModelSpecField.remoteImageUrls] = SpecSource.guess;
    sources[ModelSpecField.promptCacheControl] = SpecSource.guess;
    if (TokenDanceMediaProtocol.isHost(Uri.tryParse(cfg.baseUrl)?.host)) {
      final protocol =
          upstreamMetadata?.mediaProtocol ??
          keyMetadata?.mediaProtocol ??
          TokenDanceMediaProtocol.known(upstreamId);
      if (protocol?.chatImage == true) {
        base = base.copyWith(
          type: ModelType.chat,
          input: {...base.input, Modality.text, Modality.image}.toList(),
          output: {...base.output, Modality.text, Modality.image}.toList(),
        );
      } else if (protocol?.mode case final mode?) {
        final video = mode == MediaMode.video;
        base = base.copyWith(
          type: video ? ModelType.video : ModelType.image,
          input: [
            Modality.text,
            if (protocol != TokenDanceMediaProtocol.openAiImage &&
                !upstreamId.endsWith('-t2v'))
              Modality.image,
          ],
          output: [video ? Modality.video : Modality.image],
          abilities: const [],
        );
        sources[ModelSpecField.type] =
            upstreamMetadata?.mediaProtocol != null ||
                keyMetadata?.mediaProtocol != null
            ? SpecSource.vendor
            : SpecSource.guess;
      } else if (protocol == TokenDanceMediaProtocol.unsupported &&
          base.type == ModelType.chat) {
        base = base.copyWith(
          type: ModelType.other,
          input: const [],
          output: const [],
          abilities: const [],
        );
        sources[ModelSpecField.type] = SpecSource.vendor;
      }
    }
    final media =
        upstreamMetadata?.openRouterMedia ?? keyMetadata?.openRouterMedia;
    if (media != null &&
        OpenRouterMediaModel.isHost(Uri.tryParse(cfg.baseUrl)?.host)) {
      final video = media.mode == MediaMode.video;
      final chat = media.fields['chat'] == true;
      final chatInputs = media.fields['chatInputs'];
      final chatOutputs = media.fields['chatOutputs'];
      base = base.copyWith(
        type: chat
            ? ModelType.chat
            : video
            ? ModelType.video
            : ModelType.image,
        input: _protocolInput(
          cfg,
          upstreamId,
          {
            if (chat)
              ...(chatInputs is List
                  ? Modality.values.where((m) => chatInputs.contains(m.name))
                  : base.input),
            Modality.text,
            if (media.capabilities.maxReferences > 0) Modality.image,
          }.toList(),
        ),
        output: {
          if (chat)
            ...(chatOutputs is List
                ? Modality.values.where((m) => chatOutputs.contains(m.name))
                : base.output),
          if (chat) Modality.text,
          video ? Modality.video : Modality.image,
        }.toList(),
        abilities: chat ? base.abilities : const [],
      );
      sources[ModelSpecField.type] = SpecSource.vendor;
    }
    if (ReplicateMediaModel.isHost(Uri.tryParse(cfg.baseUrl)?.host)) {
      final model = ReplicateMediaModel.find(upstreamId);
      if (model != null) {
        final video = model.mode == MediaMode.video;
        base = base.copyWith(
          type: video ? ModelType.video : ModelType.image,
          input: [
            Modality.text,
            if (model.capabilities.maxReferences > 0) Modality.image,
          ],
          output: [video ? Modality.video : Modality.image],
          abilities: const [],
        );
        sources[ModelSpecField.type] = SpecSource.vendor;
      }
    }
    if (cfg.isFal) {
      final fal = resolveFalModel(upstreamId, cfg.modelOverrides[modelKey]);
      final video = fal?.video ?? type == ModelType.video;
      base = base.copyWith(
        displayName: displayName ?? fal?.name ?? modelKey,
        type: video ? ModelType.video : ModelType.image,
        input: [
          Modality.text,
          if ((fal?.capabilities.maxReferences ?? 1) > 0) Modality.image,
        ],
        output: [if (video) Modality.video else Modality.image],
        abilities: const [],
      );
      sources[ModelSpecField.type] = fal == null
          ? SpecSource.guess
          : SpecSource.catalog;
    }
    final discovered = _ollama.lookup(
      cfg,
      upstreamId,
      groupId: cfg.modelGroupId(modelKey),
    );
    if (discovered != null) {
      base = discovered.applyTo(base);
      if (base.type == ModelType.chat) {
        base = base.copyWith(
          input: _protocolInput(cfg, upstreamId, base.input),
        );
      }
      for (final field in const [
        ModelSpecField.type,
        ModelSpecField.input,
        ModelSpecField.output,
        ModelSpecField.abilities,
        ModelSpecField.reasoningDialect,
        ModelSpecField.reasoningLevels,
        ModelSpecField.reasoningCanDisable,
        ModelSpecField.reasoningDefaultLevel,
        ModelSpecField.reasoningBudgets,
        ModelSpecField.reasoningReplay,
        ModelSpecField.sampling,
        ModelSpecField.dynamicWebSearch,
        ModelSpecField.remoteImageUrls,
        ModelSpecField.promptCacheControl,
      ]) {
        sources[field] = SpecSource.vendor;
      }
    }
    final learnedWindow =
        cfg.learnedContextWindows[cfg.contextWindowRoute(
          modelKey,
          apiId: upstreamId,
        )];
    if (learnedWindow != null) {
      base = base.copyWith(contextWindow: learnedWindow);
      sources[ModelSpecField.contextWindow] = SpecSource.learned;
    } else if (base.contextWindow == null && cfg.defaultContextWindow != null) {
      base = base.copyWith(contextWindow: cfg.defaultContextWindow);
      sources[ModelSpecField.contextWindow] = SpecSource.providerDefault;
    }
    final spec = ov.applyTo(base, applyDisplayName: true);
    _markOverrideSources(ov, sources);

    return ResolvedModelSpec(
      spec: spec,
      base: base,
      override: ov,
      sources: Map<ModelSpecField, SpecSource>.unmodifiable(sources),
      catalog: match,
    );
  }

  static Object? _rawOverride(ProviderConfig cfg, String modelKey) {
    final raw = cfg.modelOverrides[modelKey];
    return raw is Map ? raw : null;
  }

  // Model capabilities alone do not imply the selected API can transport
  // them. Explicit user overrides are applied afterwards and are validated
  // when an attachment is sent.
  static List<Modality> _protocolInput(
    ProviderConfig cfg,
    String modelId,
    List<Modality> input,
  ) {
    final kind = ProviderConfig.classify(
      cfg.id,
      explicitType: cfg.providerType,
    );
    if (kind == ProviderKind.openai && cfg.useResponseApi == true) {
      final support = ResponsesMediaSupport.resolve(cfg, modelId);
      return [
        for (final modality in input)
          if (modality != Modality.audio && modality != Modality.video)
            modality,
        if (support == ResponsesMediaSupport.audio ||
            support == ResponsesMediaSupport.audioAndVideo)
          Modality.audio,
        if (support == ResponsesMediaSupport.audioAndVideo) Modality.video,
      ];
    }
    final pdfOnly =
        kind == ProviderKind.claude ||
        (kind == ProviderKind.google &&
            cfg.vertexAI == true &&
            modelId.toLowerCase().startsWith('claude-'));
    final officialOpenAi =
        kind == ProviderKind.openai &&
        Uri.tryParse(cfg.baseUrl)?.host.toLowerCase() == 'api.openai.com';
    return [
      for (final modality in input)
        if (!(pdfOnly &&
                (modality == Modality.audio || modality == Modality.video)) &&
            !(officialOpenAi && modality == Modality.video))
          modality,
    ];
  }

  static int _fingerprint(ProviderConfig cfg, String? displayName) {
    return Object.hash(
      cfg.baseUrl,
      cfg.modelListOrigin,
      cfg.defaultContextWindow,
      cfg.learnedContextWindows,
      cfg.providerType,
      cfg.vertexAI,
      cfg.projectId,
      cfg.location,
      cfg.useResponseApi,
      cfg.oauthProvider,
      cfg.oauthCredentials?.sessionId,
      cfg.chatPath,
      displayName,
    );
  }

  static ModelType _resolveType({
    required ModelListOutputs? catalogOutputs,
    required TokenDanceMediaProtocol? mediaProtocol,
    required String id,
    required ModelGuess guess,
    required CatalogMatch? match,
    required Map<ModelSpecField, SpecSource> sources,
  }) {
    if (catalogOutputs != null) {
      sources[ModelSpecField.type] = SpecSource.vendor;
      if (catalogOutputs.text) return ModelType.chat;
      if (catalogOutputs.embedding) return ModelType.embedding;
      if (catalogOutputs.decision && !catalogOutputs.video) {
        return ModelType.decision;
      }
      if (!catalogOutputs.decision &&
          mediaProtocol != TokenDanceMediaProtocol.unsupported) {
        if (catalogOutputs.video) return ModelType.video;
        if (catalogOutputs.image) return ModelType.image;
      }
    }
    if (match != null) {
      final outs = match.model.outputModalities;
      sources[ModelSpecField.type] = SpecSource.catalog;
      if (!outs.contains('text') &&
          (outs.contains('embeddings') || outs.contains('embedding'))) {
        return ModelType.embedding;
      }
      if (!outs.contains('text') &&
          (outs.contains('decisions') || outs.contains('decision'))) {
        return ModelType.decision;
      }
      if (outs.contains('video') &&
          !outs.contains('text') &&
          (guess.type == ModelType.chat || guess.type == ModelType.video)) {
        return ModelType.video;
      }
      if (outs.contains('image') &&
          !outs.contains('text') &&
          (guess.type == ModelType.chat || guess.type == ModelType.image) &&
          !id.toLowerCase().split('/').last.startsWith('gemini-') &&
          !isGeminiImageModel(id)) {
        return ModelType.image;
      }
      if (guess.type == ModelType.chat) return guess.type;
    }
    sources[ModelSpecField.type] = SpecSource.guess;
    return guess.type;
  }

  static List<Modality> _resolveModalities({
    required List<String>? catalogValues,
    required List<Modality> guessValues,
    required ModelSpecField field,
    required Map<ModelSpecField, SpecSource> sources,
  }) {
    if (catalogValues != null && catalogValues.isNotEmpty) {
      final mapped = <Modality>[
        for (final raw in catalogValues)
          if (_modalityFromCatalog(raw) != null) _modalityFromCatalog(raw)!,
      ];
      if (mapped.isNotEmpty) {
        sources[field] = SpecSource.catalog;
        return mapped;
      }
    }
    sources[field] = SpecSource.guess;
    return guessValues;
  }

  static Modality? _modalityFromCatalog(String raw) {
    return switch (raw) {
      'text' => Modality.text,
      'image' => Modality.image,
      'audio' => Modality.audio,
      'video' => Modality.video,
      'pdf' => Modality.pdf,
      _ => null,
    };
  }

  static List<ModelAbility> _resolveAbilities({
    required CatalogMatch? match,
    required ModelGuess guess,
    required Map<ModelSpecField, SpecSource> sources,
  }) {
    if (match != null) {
      sources[ModelSpecField.abilities] = SpecSource.catalog;
      return <ModelAbility>[
        if (match.model.toolCall) ModelAbility.tool,
        if (match.model.reasoning) ModelAbility.reasoning,
        if (match.model.structuredOutput) ModelAbility.structuredOutput,
      ];
    }
    sources[ModelSpecField.abilities] = SpecSource.guess;
    return guess.abilities;
  }

  static ReasoningSpec _resolveReasoning({
    required ModelGuess guess,
    required VendorDefaults vendor,
    required CatalogMatch? match,
    required Map<ModelSpecField, SpecSource> sources,
  }) {
    final dialect = _resolveDialect(
      vendor: vendor,
      guess: guess,
      sources: sources,
    );
    final levels = _resolveLevels(
      vendor: vendor,
      match: match,
      guess: guess,
      dialect: dialect,
      sources: sources,
    );
    final canDisable = _resolveCanDisable(
      vendor: vendor,
      match: match,
      guess: guess,
      dialect: dialect,
      sources: sources,
    );
    final budgets = _resolveBudgets(
      dialect: dialect,
      levels: levels,
      match: match,
      sources: sources,
    );
    final defaultLevel = guess.reasoning?.defaultLevel;
    if (defaultLevel != null) {
      sources[ModelSpecField.reasoningDefaultLevel] = SpecSource.guess;
    } else {
      sources[ModelSpecField.reasoningDefaultLevel] = SpecSource.fallback;
    }

    final replay = _resolveReplay(
      guess: guess,
      match: match,
      vendor: vendor,
      sources: sources,
    );

    return ReasoningSpec(
      levels: levels,
      canDisable: canDisable,
      defaultLevel: defaultLevel ?? ReasoningLevel.auto,
      dialect: dialect,
      budgets: budgets,
      replay: replay.policy,
      replayField: replay.field,
    );
  }

  static ReasoningDialect _resolveDialect({
    required VendorDefaults vendor,
    required ModelGuess guess,
    required Map<ModelSpecField, SpecSource> sources,
  }) {
    if (vendor.dialect != null) {
      sources[ModelSpecField.reasoningDialect] = SpecSource.vendor;
      return vendor.dialect!;
    }
    if (guess.reasoning?.dialect != null) {
      sources[ModelSpecField.reasoningDialect] = SpecSource.guess;
      return guess.reasoning!.dialect;
    }
    sources[ModelSpecField.reasoningDialect] = SpecSource.vendor;
    return vendor.protocolDefault;
  }

  static List<ReasoningLevel> _resolveLevels({
    required VendorDefaults vendor,
    required CatalogMatch? match,
    required ModelGuess guess,
    required ReasoningDialect dialect,
    required Map<ModelSpecField, SpecSource> sources,
  }) {
    if (vendor.levels != null) {
      sources[ModelSpecField.reasoningLevels] = SpecSource.vendor;
      return vendor.levels!;
    }
    final catalogLevels = _catalogEffortLevels(match?.model);
    if (catalogLevels != null) {
      sources[ModelSpecField.reasoningLevels] = SpecSource.catalog;
      return catalogLevels;
    }
    final guessLevels = guess.reasoning?.levels;
    if (guessLevels != null && guessLevels.isNotEmpty) {
      sources[ModelSpecField.reasoningLevels] = SpecSource.guess;
      return guessLevels;
    }
    if (_budgetDialects.contains(dialect)) {
      sources[ModelSpecField.reasoningLevels] = SpecSource.fallback;
      return _budgetLadder;
    }
    if (guess.reasoning != null) {
      sources[ModelSpecField.reasoningLevels] = SpecSource.guess;
      return const [];
    }
    sources[ModelSpecField.reasoningLevels] = SpecSource.fallback;
    return _effortLadder;
  }

  static List<ReasoningLevel>? _catalogEffortLevels(CatalogModel? model) {
    if (model == null) return null;
    for (final option in model.reasoningOptions) {
      if (option.type != 'effort') continue;
      final levels = <ReasoningLevel>[
        for (final raw in option.values)
          if (_levelFromCatalog(raw) != null) _levelFromCatalog(raw)!,
      ];
      return levels;
    }
    return null;
  }

  static ReasoningLevel? _levelFromCatalog(String? raw) {
    if (raw == null) return null;
    final value = raw.trim().toLowerCase();
    if (value.isEmpty ||
        value == 'default' ||
        value == 'null' ||
        value == 'none') {
      return null;
    }
    for (final level in ReasoningLevel.values) {
      if (level.name == value) return level;
    }
    return null;
  }

  static bool _resolveCanDisable({
    required VendorDefaults vendor,
    required CatalogMatch? match,
    required ModelGuess guess,
    required ReasoningDialect dialect,
    required Map<ModelSpecField, SpecSource> sources,
  }) {
    if (vendor.canDisable != null) {
      sources[ModelSpecField.reasoningCanDisable] = SpecSource.vendor;
      return vendor.canDisable!;
    }
    // Catalog toggles describe fully disabling thinking. This dialect turns
    // off only up-front thinking while retaining thinking between tool calls.
    if (dialect == ReasoningDialect.anthropicBetweenTools) {
      sources[ModelSpecField.reasoningCanDisable] = SpecSource.guess;
      return true;
    }
    final catalog = _catalogCanDisable(match?.model);
    if (catalog != null) {
      sources[ModelSpecField.reasoningCanDisable] = SpecSource.catalog;
      return catalog;
    }
    if (guess.reasoning?.canDisable != null) {
      sources[ModelSpecField.reasoningCanDisable] = SpecSource.guess;
      return guess.reasoning!.canDisable;
    }
    sources[ModelSpecField.reasoningCanDisable] = SpecSource.fallback;
    return true;
  }

  static bool? _catalogCanDisable(CatalogModel? model) {
    if (model == null || model.reasoningOptions.isEmpty) return null;
    var hasToggle = false;
    CatalogReasoningOption? effort;
    for (final option in model.reasoningOptions) {
      if (option.type == 'toggle') hasToggle = true;
      if (option.type == 'effort') effort = option;
    }
    if (hasToggle || (effort?.values.contains('none') ?? false)) {
      return true;
    }
    if (effort != null) {
      return false;
    }
    return null;
  }

  static Map<ReasoningLevel, int> _resolveBudgets({
    required ReasoningDialect dialect,
    required List<ReasoningLevel> levels,
    required CatalogMatch? match,
    required Map<ModelSpecField, SpecSource> sources,
  }) {
    if (!_budgetDialects.contains(dialect)) {
      sources[ModelSpecField.reasoningBudgets] = SpecSource.fallback;
      return const {};
    }
    CatalogReasoningOption? budget;
    for (final option in match?.model.reasoningOptions ?? const []) {
      if (option.type == 'budget_tokens') {
        budget = option;
        break;
      }
    }
    if (budget?.max != null) {
      sources[ModelSpecField.reasoningBudgets] = SpecSource.catalog;
      final max = budget!.max!;
      final optionMin = budget.min ?? 0;
      final floor = optionMin > 1024 ? optionMin : 1024;
      final budgets = <ReasoningLevel, int>{};
      for (final level in levels) {
        final pct = _budgetPct[level];
        if (pct == null) continue;
        budgets[level] = _budgetFromCatalogMax(
          pct: pct,
          max: max,
          floor: floor,
        );
      }
      return budgets;
    }
    sources[ModelSpecField.reasoningBudgets] = SpecSource.fallback;
    return <ReasoningLevel, int>{
      for (final level in levels)
        if (_fixedBudgets.containsKey(level)) level: _fixedBudgets[level]!,
    };
  }

  static int _budgetFromCatalogMax({
    required double pct,
    required int max,
    required int floor,
  }) {
    final raw = (pct * max).floor();
    final aligned = raw - (raw % 256);
    final lifted = aligned < floor ? floor : aligned;
    return lifted > max ? max : lifted;
  }

  static ({ReasoningReplayPolicy policy, ReasoningReplayField field})
  _resolveReplay({
    required ModelGuess guess,
    required CatalogMatch? match,
    required VendorDefaults vendor,
    required Map<ModelSpecField, SpecSource> sources,
  }) {
    if (guess.replay != null) {
      sources[ModelSpecField.reasoningReplay] = SpecSource.guess;
      return (
        policy: guess.replay!,
        field: guess.replayField ?? ReasoningReplayField.reasoningContent,
      );
    }
    final interleaved = match?.model.interleavedField;
    if (interleaved == 'reasoning_content') {
      sources[ModelSpecField.reasoningReplay] = SpecSource.catalog;
      return (
        policy: ReasoningReplayPolicy.all,
        field: ReasoningReplayField.reasoningContent,
      );
    }
    if (interleaved == 'reasoning_details') {
      sources[ModelSpecField.reasoningReplay] = SpecSource.catalog;
      return (
        policy: ReasoningReplayPolicy.all,
        field: ReasoningReplayField.reasoningDetails,
      );
    }
    if (vendor.replay != null) {
      sources[ModelSpecField.reasoningReplay] = SpecSource.vendor;
      return (
        policy: vendor.replay!,
        field: vendor.replayField ?? ReasoningReplayField.reasoningContent,
      );
    }
    sources[ModelSpecField.reasoningReplay] = SpecSource.fallback;
    return (
      policy: ReasoningReplayPolicy.none,
      field: ReasoningReplayField.reasoningContent,
    );
  }

  static SamplingPolicy _resolveSampling({
    required CatalogMatch? match,
    required ModelGuess guess,
    required Map<ModelSpecField, SpecSource> sources,
  }) {
    if (match != null && match.model.temperature == false) {
      sources[ModelSpecField.sampling] = SpecSource.catalog;
      return SamplingPolicy.never;
    }
    if (guess.sampling != null) {
      sources[ModelSpecField.sampling] = SpecSource.guess;
      return guess.sampling!;
    }
    sources[ModelSpecField.sampling] = SpecSource.fallback;
    return SamplingPolicy.always;
  }

  static T? _pick<T>({
    T? vendor,
    T? catalog,
    T? guess,
    required ModelSpecField field,
    required Map<ModelSpecField, SpecSource> sources,
  }) {
    if (vendor != null) {
      sources[field] = SpecSource.vendor;
      return vendor;
    }
    if (catalog != null) {
      sources[field] = SpecSource.catalog;
      return catalog;
    }
    if (guess != null) {
      sources[field] = SpecSource.guess;
      return guess;
    }
    sources[field] = SpecSource.fallback;
    return null;
  }

  static ModelPricing? _catalogPricing(CatalogMatch? match) =>
      match == null || match.inferred ? null : _listPricing(match.model);

  static ModelPricing? _listPricing(CatalogModel? model) {
    if (model == null ||
        (model.costInput == null && model.costOutput == null)) {
      return null;
    }
    return ModelPricing(
      input: model.costInput,
      output: model.costOutput,
      cacheRead: model.costCacheRead,
      cacheWrite: model.costCacheWrite,
      tiers: model.costTiers,
    );
  }

  static void _markOverrideSources(
    ModelSpecOverride ov,
    Map<ModelSpecField, SpecSource> sources,
  ) {
    if (ov.type != null) sources[ModelSpecField.type] = SpecSource.override;
    if (ov.input != null) sources[ModelSpecField.input] = SpecSource.override;
    if (ov.output != null) sources[ModelSpecField.output] = SpecSource.override;
    if (ov.abilities != null) {
      sources[ModelSpecField.abilities] = SpecSource.override;
    }
    if (ov.sampling != null) {
      sources[ModelSpecField.sampling] = SpecSource.override;
    }
    if (ov.contextWindow != null) {
      sources[ModelSpecField.contextWindow] = SpecSource.override;
    }
    if (ov.maxOutput != null) {
      sources[ModelSpecField.maxOutput] = SpecSource.override;
    }
    if (ov.pricing != null) {
      sources[ModelSpecField.pricing] = SpecSource.override;
    }
    if (ov.dynamicWebSearch != null) {
      sources[ModelSpecField.dynamicWebSearch] = SpecSource.override;
    }
    if (ov.remoteImageUrls != null) {
      sources[ModelSpecField.remoteImageUrls] = SpecSource.override;
    }
    if (ov.promptCacheControl != null) {
      sources[ModelSpecField.promptCacheControl] = SpecSource.override;
    }
    final reasoning = ov.reasoning;
    if (reasoning == null || reasoning.isEmpty) return;
    if (reasoning.dialect != null) {
      sources[ModelSpecField.reasoningDialect] = SpecSource.override;
    }
    if (reasoning.levels != null) {
      sources[ModelSpecField.reasoningLevels] = SpecSource.override;
    }
    if (reasoning.canDisable != null) {
      sources[ModelSpecField.reasoningCanDisable] = SpecSource.override;
    }
    if (reasoning.defaultLevel != null) {
      sources[ModelSpecField.reasoningDefaultLevel] = SpecSource.override;
    }
    if (reasoning.budgets != null) {
      sources[ModelSpecField.reasoningBudgets] = SpecSource.override;
    }
    if (reasoning.replay != null || reasoning.replayField != null) {
      sources[ModelSpecField.reasoningReplay] = SpecSource.override;
    }
  }
}
