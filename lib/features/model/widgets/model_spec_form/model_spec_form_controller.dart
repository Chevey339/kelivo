import 'dart:convert';

import 'package:dio/dio.dart' show CancelToken;
import '../../../../core/services/media/fal_model_discovery.dart';
import '../../../provider/widgets/fal_catalog_notice.dart';

import '../../../../core/services/media/fal_model_catalog.dart';

import 'package:flutter/widgets.dart';

import '../../../../core/models/context_price_tier.dart';
import '../../../../core/models/time_pricing.dart';
import '../../../../core/models/media_creation.dart';
import '../../../../core/models/model_spec.dart';
import '../../../../core/services/media/adapters/native_image_size.dart';
import '../../../../core/services/media/adapters/openai_videos.dart';
import '../../../../core/services/media/ark_media_models.dart';
import '../../../../core/services/media/media_adapter.dart' show MediaAdapter;
import '../../../../core/services/media/media_adapter_resolver.dart';
import '../../../../core/services/media/media_model_overrides.dart';
import '../../../../core/services/media/media_request.dart';
import '../../../../core/models/image_generation_options.dart';
import '../../../../core/models/request_budget.dart';
import '../../../../core/models/media_pricing.dart';
import '../../../../core/services/model_catalog/model_catalog_service.dart';
import '../../../../core/models/avatar_config.dart';
import '../../../../utils/avatar_files.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/services/api/builtin_tools.dart';
import '../../../../core/services/logging/flutter_logger.dart';
import '../../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../../core/services/model_spec/provider_model_catalog.dart';
import '../../../../core/services/model_spec/vendor_defaults.dart';
import '../../../../l10n/app_localizations.dart';

const List<ReasoningLevel> kModelSpecEditableLevels = [
  ReasoningLevel.minimal,
  ReasoningLevel.low,
  ReasoningLevel.medium,
  ReasoningLevel.high,
  ReasoningLevel.xhigh,
  ReasoningLevel.max,
];

class ModelSpecFormController extends ChangeNotifier {
  ModelSpecFormController({
    required ProviderConfig config,
    required String modelKey,
    required bool isNew,
  }) : _config = config,
       _modelKey = modelKey,
       isNew = isNew {
    avatar = isNew ? null : config.modelAvatar(modelKey);
    final override = isNew ? null : config.modelOverrides[modelKey];
    final savedPrice = MediaPricing.parse(
      override is Map ? override['mediaPricing'] : null,
    );
    mediaPriceUnit = savedPrice?.output.unit;
    mediaRateController = TextEditingController(
      text: _formatDouble(savedPrice?.output.price),
    );
    mediaInputRateController = TextEditingController(
      text: _formatDouble(savedPrice?.additional['text.input']?.price),
    );
    mediaCurrencyController = TextEditingController(
      text: savedPrice?.currency ?? 'USD',
    );
    media = MediaModelOverrides.fromModelOverride(override);
    mediaExtraController = TextEditingController(
      text: _encodePatch(media.extra),
    );
    requestBudget = RequestBudgetOverrides.fromJson(
      override is Map ? override['requestBudget'] : null,
    );
    imageGeneration = ImageGenerationOptions.fromJson(
      override is Map ? override['imageGeneration'] : null,
    );
    final displayModelId = _initialDisplayModelId(config, modelKey, isNew);
    final resolveKey = isNew
        ? (displayModelId.isEmpty ? 'custom' : displayModelId)
        : modelKey;
    final resolved = ModelSpecResolver.instance.resolve(
      isNew ? config.copyWith(modelOverrides: const {}) : config,
      resolveKey,
      displayName: displayModelId.isEmpty ? '' : displayModelId,
    );
    base = resolved.base;
    sources = resolved.sources;
    draft = resolved.override;
    _resetUnsupportedMediaPrice();
    apiModelIdController = TextEditingController(
      text: isNew ? '' : resolved.spec.upstreamId,
    );
    displayNameController = TextEditingController(
      text: resolved.spec.displayName,
    );
    contextWindowController = TextEditingController(
      text: _formatInt(resolved.spec.contextWindow),
    );
    maxOutputController = TextEditingController(
      text: _formatInt(resolved.spec.maxOutput),
    );
    _syncPricingControllers(resolved.spec.pricing);
    for (final level in [ReasoningLevel.on, ...kModelSpecEditableLevels]) {
      budgetControllers[level] = TextEditingController(
        text: _formatInt(draft.reasoning?.budgets?[level]),
      );
      customPatchControllers[level] = TextEditingController(
        text: _encodePatch(
          draft.reasoning?.customPatches?[level] ??
              resolved.spec.reasoning.customPatches[level],
        ),
      );
    }
    _syncOffPatchController();
  }

  final ProviderConfig _config;
  final String _modelKey;
  final bool isNew;
  bool _displayNameTouched = false;
  AvatarConfig? avatar;
  bool _avatarTouched = false;

  void setAvatar(AvatarConfig? value) {
    avatar = value;
    _avatarTouched = true;
    notifyListeners();
  }

  late RequestBudgetOverrides requestBudget;
  bool _requestBudgetTouched = false;
  void setRequestBudget(RequestBudgetOverrides value) {
    requestBudget = value;
    _requestBudgetTouched = true;
    notifyListeners();
  }

  late ImageGenerationOptions imageGeneration;
  bool _imageGenerationTouched = false;

  void setImageGenerationModel(String? model) {
    final next = ImageGenerationOptions(model: model);
    imageGeneration = ImageGenerationOptions(
      model: model,
      complexity: next.supportsComplexity ? imageGeneration.complexity : null,
    );
    _imageGenerationTouched = true;
    notifyListeners();
  }

  void setImageGenerationComplexity(String? complexity) {
    imageGeneration = ImageGenerationOptions(
      model: imageGeneration.model,
      complexity: complexity,
    );
    _imageGenerationTouched = true;
    notifyListeners();
  }

  MediaPriceUnit? mediaPriceUnit;
  late final TextEditingController mediaRateController,
      mediaInputRateController,
      mediaCurrencyController;
  bool _mediaPriceTouched = false;

  MediaPricing? get catalogMediaPrice => ModelCatalogService.instance
      .mediaPrice(config, apiModelIdController.text.trim());
  void selectMediaPriceUnit(MediaPriceUnit? unit) {
    if (unit == mediaPriceUnit) return;
    final wasAutomatic = mediaPriceUnit == null;
    mediaPriceUnit = unit;
    final reference = catalogMediaPrice;
    if (wasAutomatic) {
      mediaCurrencyController.text = reference?.currency ?? 'USD';
    }
    final sameReference =
        reference != null &&
        reference.output.unit == unit &&
        reference.currency == mediaCurrencyController.text.trim().toUpperCase();
    mediaRateController.text = sameReference
        ? _formatDouble(reference.output.price)
        : '';
    mediaInputRateController.text =
        sameReference && unit == MediaPriceUnit.millionTokens
        ? _formatDouble(reference.additional['text.input']?.price)
        : '';
    mediaPriceChanged();
  }

  void mediaPriceChanged() {
    _mediaPriceTouched = true;
    notifyListeners();
  }

  bool get _validMediaPrice {
    if (!hasMediaSettings || mediaPriceUnit == null) return true;
    bool validRate(String raw) {
      final rate = double.tryParse(raw.trim());
      return rate != null && rate.isFinite && rate >= 0;
    }

    final input = mediaInputRateController.text.trim();
    return validRate(mediaRateController.text) &&
        (mediaPriceUnit != MediaPriceUnit.millionTokens ||
            input.isEmpty ||
            validRate(input)) &&
        mediaCurrencyController.text.trim().isNotEmpty;
  }

  late MediaModelOverrides media;
  late final TextEditingController mediaExtraController;
  bool _mediaTouched = false;

  MediaMode get mediaMode =>
      spec.type == ModelType.video ? MediaMode.video : MediaMode.image;
  bool get hasMediaSettings =>
      spec.type.isMedia ||
      spec.type == ModelType.chat && spec.output.contains(Modality.image);
  MediaApiProtocol get mediaProtocol =>
      media.protocol.mode == mediaMode ? media.protocol : MediaApiProtocol.auto;
  String get _mediaKey => isNew ? apiModelIdController.text.trim() : _modelKey;

  MediaAdapter? get automaticMediaAdapter =>
      const MediaAdapterResolver().resolve(
        _mediaPreviewConfig,
        mediaMode,
        modelId: _mediaKey,
        protocol: MediaApiProtocol.auto,
      );

  bool get canSuggestArkVideo =>
      mediaMode == MediaMode.video &&
      automaticMediaAdapter is OpenAiVideosAdapter &&
      arkMediaFamily(
        apiModelIdController.text.trim(),
        _mediaKey,
        displayNameController.text,
      ).contains('seedance-');

  bool get isArkEndpoint =>
      apiModelIdController.text.trim().toLowerCase().startsWith('ep-') &&
      (_config.id.toLowerCase() == 'bytedance' ||
          isArkMediaHost(Uri.tryParse(_config.baseUrl)?.host ?? '') ||
          media.protocol == MediaApiProtocol.arkImage ||
          media.protocol == MediaApiProtocol.arkVideo);

  String? get arkEndpointDisplayFamily =>
      isArkEndpoint ? namedArkMediaFamily(displayNameController.text) : null;

  ProviderConfig get _mediaPreviewConfig {
    return _config.copyWith(
      modelOverrides: {
        ..._config.modelOverrides,
        _mediaKey: {
          ...draft.toJson(),
          'apiModelId': apiModelIdController.text.trim(),
          'name': displayNameController.text.trim(),
        },
      },
    );
  }

  bool get hasMediaModelData => const MediaAdapterResolver().hasModelData(
    _mediaPreviewConfig,
    mediaMode,
    _mediaKey,
    protocol: mediaProtocol,
  );

  MediaCapabilities get mediaDefaults {
    final config = _mediaPreviewConfig;
    return const MediaAdapterResolver()
            .resolve(
              config,
              mediaMode,
              modelId: _mediaKey,
              protocol: mediaProtocol,
            )
            ?.capabilities(config, _mediaKey) ??
        const MediaCapabilities(aspectRatios: standardImageRatios);
  }

  MediaCapabilities get mediaCapabilities =>
      media.apply(mediaDefaults, video: mediaMode == MediaMode.video);

  void setMediaValue(String key, Object? value) {
    media = MediaModelOverrides.fromJson({...media.toJson(), key: value});
    _mediaTouched = true;
    notifyListeners();
  }

  void resetMedia() {
    media = const MediaModelOverrides();
    mediaExtraController.clear();
    _mediaTouched = true;
    notifyListeners();
  }

  void mediaExtraChanged(String _) {
    _mediaTouched = true;
  }

  bool get _validMediaExtra =>
      !hasMediaSettings ||
      mediaExtraController.text.trim().isEmpty ||
      _tryParseJsonObject(mediaExtraController.text.trim()) != null;

  late ModelSpec base;
  late Map<ModelSpecField, SpecSource> sources;
  late ModelSpecOverride draft;
  ModelSpec? _spec;
  bool _reasoningTouched = false;

  late final TextEditingController apiModelIdController;
  late final TextEditingController displayNameController;
  late final TextEditingController contextWindowController;
  late final TextEditingController maxOutputController;
  bool _manualPrice = false;
  TimePricing? _schedule;
  TimePricing? get schedule => _schedule;
  final basePrice = TokenPriceFields();
  final priceTiers = <TokenPriceFields>[];
  final perRequestController = TextEditingController();
  bool _pricePerRequest = false;
  bool get pricePerRequest => _pricePerRequest;
  final currencyController = TextEditingController();
  final Map<ReasoningLevel, TextEditingController> budgetControllers = {};
  final Map<ReasoningLevel, TextEditingController> customPatchControllers = {};
  final Map<ReasoningLevel, String?> _customPatchErrors = {};

  String get providerId => _config.id;
  String get modelKey => _modelKey;
  ProviderConfig get providerConfig => _config;
  ProviderConfig get config => _config.forProtocol(draft.apiProtocol);

  void setProtocol(ChatProtocol? protocol) {
    draft = draft.copyWith(
      apiProtocol: protocol,
      clearApiProtocol: protocol == null,
    );
    _reresolveBase();
    _changed();
  }

  void setKeyGroup(String id) {
    draft = draft.copyWith(keyGroupId: id);
    _changed();
  }

  ModelSpec get spec => _spec ??= VendorDefaults.effectiveOverride(
    config,
    base.id,
    draft,
  ).applyTo(base, applyDisplayName: true);

  bool get fixedGrokReasoning =>
      VendorDefaults.hasFixedGrokReasoning(config, spec.upstreamId);

  bool get isApiModelIdOverridden => draft.apiModelId != null;
  bool get isDisplayNameOverridden => draft.displayName != null;
  bool get isHeadersOverridden => draft.headers != null;
  bool get isBodyOverridden => draft.body != null;
  bool get isBuiltInToolsOverridden => draft.builtInTools != null;

  bool isOverridden(ModelSpecField field) {
    final reasoning = draft.reasoning;
    return switch (field) {
      ModelSpecField.type => draft.type != null,
      ModelSpecField.input => draft.input != null,
      ModelSpecField.output => draft.output != null,
      ModelSpecField.abilities => draft.abilities != null,
      ModelSpecField.reasoningDialect => reasoning?.dialect != null,
      ModelSpecField.reasoningLevels => reasoning?.levels != null,
      ModelSpecField.reasoningCanDisable => reasoning?.canDisable != null,
      ModelSpecField.reasoningDefaultLevel => reasoning?.defaultLevel != null,
      ModelSpecField.reasoningBudgets => reasoning?.budgets != null,
      ModelSpecField.reasoningReplay =>
        reasoning?.replay != null || reasoning?.replayField != null,
      ModelSpecField.sampling => draft.sampling != null,
      ModelSpecField.contextWindow => draft.contextWindow != null,
      ModelSpecField.maxOutput => draft.maxOutput != null,
      ModelSpecField.pricing => pricePerRequest || draft.pricing != null,
      ModelSpecField.dynamicWebSearch => draft.dynamicWebSearch != null,
      ModelSpecField.remoteImageUrls => draft.remoteImageUrls != null,
      ModelSpecField.promptCacheControl => draft.promptCacheControl != null,
    };
  }

  SpecSource sourceOf(ModelSpecField field) {
    if (isOverridden(field)) return SpecSource.override;
    return sources[field] ?? SpecSource.fallback;
  }

  void reset(ModelSpecField field) {
    switch (field) {
      case ModelSpecField.type:
        draft = draft.copyWith(clearType: true);
      case ModelSpecField.input:
        draft = draft.copyWith(clearInput: true);
      case ModelSpecField.output:
        draft = draft.copyWith(clearOutput: true);
      case ModelSpecField.abilities:
        draft = draft.copyWith(clearAbilities: true);
      case ModelSpecField.reasoningDialect:
        _patchReasoning((current) => current.copyWith(clearDialect: true));
      case ModelSpecField.reasoningLevels:
        _patchReasoning((current) => current.copyWith(clearLevels: true));
      case ModelSpecField.reasoningCanDisable:
        _patchReasoning((current) => current.copyWith(clearCanDisable: true));
      case ModelSpecField.reasoningDefaultLevel:
        _patchReasoning((current) => current.copyWith(clearDefaultLevel: true));
      case ModelSpecField.reasoningBudgets:
        _patchReasoning((current) => current.copyWith(clearBudgets: true));
        for (final level in [ReasoningLevel.on, ...kModelSpecEditableLevels]) {
          _setControllerText(budgetControllers[level]!, '');
        }
      case ModelSpecField.reasoningReplay:
        _patchReasoning(
          (current) =>
              current.copyWith(clearReplay: true, clearReplayField: true),
        );
      case ModelSpecField.sampling:
        draft = draft.copyWith(clearSampling: true);
      case ModelSpecField.contextWindow:
        draft = draft.copyWith(clearContextWindow: true);
        _setControllerText(
          contextWindowController,
          _formatInt(base.contextWindow),
        );
      case ModelSpecField.maxOutput:
        draft = draft.copyWith(clearMaxOutput: true);
        _setControllerText(maxOutputController, _formatInt(base.maxOutput));
      case ModelSpecField.pricing:
        draft = draft.copyWith(clearPricing: true);
        _syncPricingControllers(base.pricing);
      case ModelSpecField.dynamicWebSearch:
        draft = draft.copyWith(clearDynamicWebSearch: true);
      case ModelSpecField.remoteImageUrls:
        draft = draft.copyWith(clearRemoteImageUrls: true);
      case ModelSpecField.promptCacheControl:
        draft = draft.copyWith(clearPromptCacheControl: true);
    }
    _changed();
  }

  void resetApiModelId() {
    draft = draft.copyWith(clearApiModelId: true);
    if (isNew) {
      _setControllerText(apiModelIdController, '');
      _reresolveBase();
    } else {
      _setControllerText(apiModelIdController, spec.upstreamId);
    }
    _changed();
  }

  void resetDisplayName() {
    _displayNameTouched = false;
    draft = draft.copyWith(clearDisplayName: true);
    if (isArkEndpoint) _reresolveBase();
    _setControllerText(
      displayNameController,
      isNew ? (draft.apiModelId ?? '') : base.displayName,
    );
    _changed();
  }

  void resetHeaders() {
    draft = draft.copyWith(clearHeaders: true);
    _changed();
  }

  void resetBody() {
    draft = draft.copyWith(clearBody: true);
    _changed();
  }

  void resetBuiltInTools() {
    draft = draft.copyWith(clearBuiltInTools: true);
    _changed();
  }

  void setType(ModelType type) {
    final reset =
        type != ModelType.chat &&
        _config.supportsChatProtocols &&
        draft.apiProtocol != null;
    draft = draft.copyWith(type: type, clearApiProtocol: reset);
    if (reset) _reresolveBase();
    _changed();
  }

  void setInput(List<Modality> input) {
    draft = draft.copyWith(input: List<Modality>.from(input));
    _changed();
  }

  void confirmRelayAudio() {
    final current = spec;
    draft = draft.copyWith(
      input: [...current.input, Modality.audio],
      extra: {
        ...draft.extra,
        ResponsesMediaSupport.consentKey: ResponsesMediaSupport.consentScope(
          config,
          current.upstreamId,
        ),
      },
    );
    _changed();
  }

  void toggleInput(Modality modality) {
    final next = {...spec.input};
    if (next.contains(modality)) {
      if (modality == Modality.text && next.length == 1) return;
      next.remove(modality);
      if (next.isEmpty) next.add(Modality.text);
    } else {
      next.add(modality);
    }
    setInput(next.toList());
  }

  void setOutput(List<Modality> output) {
    draft = draft.copyWith(output: List<Modality>.from(output));
    _changed();
  }

  void toggleOutput(Modality modality) {
    final next = {...spec.output};
    if (next.contains(modality)) {
      if (modality == Modality.text && next.length == 1) return;
      next.remove(modality);
      if (next.isEmpty) next.add(Modality.text);
    } else {
      next.add(modality);
    }
    setOutput(next.toList());
  }

  void setAbilities(List<ModelAbility> abilities) {
    draft = draft.copyWith(abilities: List<ModelAbility>.from(abilities));
    _changed();
  }

  void toggleAbility(ModelAbility ability) {
    final next = [...spec.abilities];
    if (next.contains(ability)) {
      next.remove(ability);
    } else {
      next.add(ability);
    }
    setAbilities(next);
  }

  void setDialect(ReasoningDialect dialect) {
    _patchReasoning((current) => current.copyWith(dialect: dialect));
    _changed();
  }

  void setLevels(List<ReasoningLevel> levels) {
    _patchReasoning((current) => current.copyWith(levels: levels));
    _changed();
  }

  void toggleLevel(ReasoningLevel level) {
    final next = [...spec.reasoning.levels];
    if (next.contains(level)) {
      next.remove(level);
    } else {
      next.add(level);
    }
    setLevels(next);
  }

  void setCanDisable(bool value) {
    _patchReasoning((current) => current.copyWith(canDisable: value));
    _syncOffPatchController();
    _changed();
  }

  /// Keeps the `off` patch controller in step with `canDisable`.
  ///
  /// The `off` level never joins `levels`, so it needs its own bookkeeping:
  /// create the controller when disabling becomes possible, drop the stored
  /// patch when it is turned off. Text already typed is kept on the
  /// controller, so toggling the switch back restores it.
  void _syncOffPatchController() {
    final enabled = draft.reasoning?.canDisable ?? base.reasoning.canDisable;
    final existing = customPatchControllers[ReasoningLevel.off];
    if (enabled) {
      if (existing != null) return;
      customPatchControllers[ReasoningLevel.off] = TextEditingController(
        text: _encodePatch(
          draft.reasoning?.customPatches?[ReasoningLevel.off] ??
              base.reasoning.customPatches[ReasoningLevel.off],
        ),
      );
      return;
    }
    if (existing == null) return;
    if (existing.text.trim().isNotEmpty) {
      setCustomPatch(ReasoningLevel.off, null);
    }
    existing.dispose();
    customPatchControllers.remove(ReasoningLevel.off);
    _customPatchErrors.remove(ReasoningLevel.off);
  }

  void setDefaultLevel(ReasoningLevel level) {
    _patchReasoning((current) => current.copyWith(defaultLevel: level));
    _changed();
  }

  void setBudget(ReasoningLevel level, int? tokens) {
    final next = Map<ReasoningLevel, int>.from(
      draft.reasoning?.budgets ?? spec.reasoning.budgets,
    );
    if (tokens == null) {
      next.remove(level);
    } else {
      next[level] = tokens;
    }
    _patchReasoning((current) => current.copyWith(budgets: next));
    _changed();
  }

  void setCustomPatch(ReasoningLevel level, Map<String, dynamic>? patch) {
    final next = <ReasoningLevel, Map<String, dynamic>>{
      ...(draft.reasoning?.customPatches ?? spec.reasoning.customPatches),
    };
    if (patch == null) {
      next.remove(level);
    } else {
      next[level] = patch;
    }
    _patchReasoning((current) => current.copyWith(customPatches: next));
    _customPatchErrors.remove(level);
    _changed();
  }

  void setCustomPatchText(ReasoningLevel level, String text) {
    final controller = customPatchControllers[level]!;
    if (controller.text != text) {
      _setControllerText(controller, text);
    }
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      _customPatchErrors.remove(level);
      setCustomPatch(level, null);
      return;
    }
    final parsed = _tryParseJsonObject(trimmed);
    if (parsed == null) {
      _customPatchErrors[level] = '';
      notifyListeners();
      return;
    }
    _customPatchErrors.remove(level);
    setCustomPatch(level, parsed);
  }

  String customPatchText(ReasoningLevel level) =>
      customPatchControllers[level]?.text ?? '';

  String? customPatchError(ReasoningLevel level) => _customPatchErrors[level];

  void setReplay(ReasoningReplayPolicy replay) {
    _patchReasoning((current) => current.copyWith(replay: replay));
    _changed();
  }

  void setReplayField(ReasoningReplayField replayField) {
    _patchReasoning((current) => current.copyWith(replayField: replayField));
    _changed();
  }

  void setDynamicWebSearch(bool value) {
    draft = draft.copyWith(dynamicWebSearch: value);
    _changed();
  }

  void setRemoteImageUrls(bool value) {
    draft = draft.copyWith(remoteImageUrls: value);
    _changed();
  }

  void setPromptCacheControl(bool value) {
    draft = draft.copyWith(promptCacheControl: value);
    _changed();
  }

  void setResponseSpeedTiers(List<ResponseSpeed>? tiers) {
    draft = draft.copyWith(
      responseSpeedTiers: tiers,
      clearResponseSpeedTiers: tiers == null,
    );
    _changed();
  }

  void setResponseSpeedTier(ResponseSpeed speed, bool enabled) {
    final tiers = draft.responseSpeedTiers;
    if (tiers == null) return;
    setResponseSpeedTiers([
      for (final tier in ResponseSpeed.values)
        if (tier == speed ? enabled : tiers.contains(tier)) tier,
    ]);
  }

  void setSampling(SamplingPolicy sampling) {
    draft = draft.copyWith(sampling: sampling);
    _changed();
  }

  void setContextWindow(int? value) {
    draft = value == null
        ? draft.copyWith(clearContextWindow: true)
        : draft.copyWith(contextWindow: value);
    _changed();
  }

  void setMaxOutput(int? value) {
    draft = value == null
        ? draft.copyWith(clearMaxOutput: true)
        : draft.copyWith(maxOutput: value);
    _changed();
  }

  void addPriceTier() {
    priceTiers.add(TokenPriceFields());
    pricingChanged();
  }

  void removePriceTier(TokenPriceFields fields) {
    priceTiers.remove(fields);
    fields.dispose();
    pricingChanged();
  }

  void setPricePerRequest(bool value) {
    _pricePerRequest = value;
    pricingChanged();
  }

  void setSchedule(TimePricing value) {
    _schedule = value.enabled || value.periods.isNotEmpty ? value : null;
    // Opening a schedule and then removing it must not pin catalog rates.
    if (!_manualPrice && value.periods.isEmpty) {
      draft = draft.copyWith(clearPricing: true);
      _changed();
      return;
    }
    _writePrice();
  }

  void pricingChanged() {
    _manualPrice = true;
    _writePrice();
  }

  void _writePrice() {
    final fixed = pricePerRequest ? _rate(perRequestController) : null;
    if (pricePerRequest && fixed == null) {
      // An incomplete edit is not an explicit zero price.
      _changed();
      return;
    }
    final unit = currencyController.text.trim().toUpperCase();
    final currency = unit.isEmpty ? 'USD' : unit;
    // Keep edits in both sets of fields, but only save the active unit.
    final pricing = fixed != null
        ? ModelPricing.perRequest(
            fixed,
            currency: currency,
            schedule: _schedule,
          )
        : ModelPricing(
            schedule: _schedule,
            input: basePrice.inputRate,
            output: basePrice.outputRate,
            cacheRead: basePrice.cacheReadRate,
            cacheWrite: basePrice.cacheWriteRate,
            currency: currency,
            tiers: [
              for (final fields in priceTiers)
                if (fields.tier case final tier?) tier,
            ]..sort((a, b) => a.threshold.compareTo(b.threshold)),
          );
    draft = draft.copyWith(pricing: pricing);
    _changed();
  }

  bool get _validPrices {
    if (spec.type.isMedia) return true;
    if (_schedule?.enabled == true && _schedule!.periods.isEmpty) return false;
    if (pricePerRequest) return _rate(perRequestController) != null;
    if (!basePrice.valid) return false;
    if (priceTiers.isEmpty) return true;
    if (basePrice.inputRate == null || basePrice.outputRate == null) {
      return false;
    }
    final thresholds = <int>{};
    for (final fields in priceTiers) {
      final tier = fields.tier;
      if (tier == null || !thresholds.add(tier.threshold)) return false;
    }
    return true;
  }

  void setApiModelId(String value) {
    final trimmed = value.trim();
    draft = trimmed.isEmpty
        ? draft.copyWith(clearApiModelId: true)
        : draft.copyWith(apiModelId: trimmed);
    if (apiModelIdController.text != value) {
      _setControllerText(apiModelIdController, value);
    }
    _reresolveBase();
    if (isNew && !_displayNameTouched) {
      _setControllerText(displayNameController, trimmed);
    }
    _changed();
  }

  void setDisplayName(String value) {
    _displayNameTouched = true;
    final trimmed = value.trim();
    draft = trimmed.isEmpty
        ? draft.copyWith(clearDisplayName: true)
        : draft.copyWith(displayName: trimmed);
    if (displayNameController.text != value) {
      _setControllerText(displayNameController, value);
    }
    if (isArkEndpoint) _reresolveBase();
    _changed();
  }

  void setHeaders(List<Map<String, String>> rows) {
    draft = draft.copyWith(
      headers: [for (final row in rows) Map<String, String>.from(row)],
    );
    _changed();
  }

  void setBody(List<Map<String, String>> rows) {
    draft = draft.copyWith(
      body: [for (final row in rows) Map<String, String>.from(row)],
    );
    _changed();
  }

  void setBuiltInTools(List<String> tools) {
    draft = draft.copyWith(builtInTools: List<String>.from(tools));
    _changed();
  }

  void toggleBuiltInTool(String name, bool on) {
    final next = draft.builtInTools != null
        ? {...draft.builtInTools!}
        : BuiltInToolNames.parseFromOverride(draft.toJson());
    if (on) {
      next.add(name);
    } else {
      next.remove(name);
    }
    setBuiltInTools(next.toList());
  }

  bool isBuiltInToolOn(String name) {
    if (draft.builtInTools != null) {
      return draft.builtInTools!.contains(name);
    }
    return BuiltInToolNames.parseFromOverride(draft.toJson()).contains(name);
  }

  bool get _validModelId {
    final id = apiModelIdController.text.trim();
    return id.length >= 2 && (!config.isFal || isFalEndpointId(id));
  }

  String? validate(AppLocalizations l10n) {
    if (!_validMediaExtra) return l10n.modelSpecFormInvalidJson;
    if (!_validModelId) {
      return config.isFal
          ? l10n.falInvalidEndpointId
          : l10n.modelDetailSheetInvalidIdError;
    }
    if (!spec.type.isMedia &&
        _schedule?.enabled == true &&
        _schedule!.periods.isEmpty) {
      return l10n.timePricingEmpty;
    }
    if (!_validPrices) {
      return pricePerRequest || priceTiers.isEmpty
          ? l10n.modelSpecFormInvalidNumber
          : l10n.modelSpecFormInvalidPriceTier;
    }
    if (!_validMediaPrice ||
        _invalidNumber(contextWindowController.text) ||
        _invalidNumber(maxOutputController.text)) {
      return l10n.modelSpecFormInvalidNumber;
    }
    for (final controller in budgetControllers.values) {
      if (_invalidNumber(controller.text)) {
        return l10n.modelSpecFormInvalidNumber;
      }
    }
    if (spec.reasoning.dialect == ReasoningDialect.custom) {
      for (final level in _customPatchLevels()) {
        final raw = customPatchControllers[level]?.text.trim() ?? '';
        if (raw.isEmpty) {
          _customPatchErrors.remove(level);
          continue;
        }
        if (_tryParseJsonObject(raw) == null) {
          _customPatchErrors[level] = l10n.modelSpecFormInvalidJson;
          notifyListeners();
          return l10n.modelSpecFormInvalidJson;
        }
        _customPatchErrors.remove(level);
      }
    }
    return null;
  }

  bool _saving = false;
  bool get saving => _saving;
  bool _disposed = false;
  CancelToken? _falLookup;
  Object? _falError;

  String saveErrorMessage(AppLocalizations l10n) => _falError == null
      ? l10n.modelDetailSheetSaveFailedMessage
      : falCatalogErrorMessage(l10n, _falError!);

  Future<bool> save(
    SettingsProvider settings, {
    FalModelDiscovery? falCatalog,
    bool Function()? canSave,
  }) async {
    if (_saving || !_hasValidDraft()) return false;
    _saving = true;
    _falError = null;
    _commitIdentityFields();

    try {
      final apiModelId = apiModelIdController.text.trim();
      final savedOverride = isNew ? null : _config.modelOverrides[_modelKey];
      Map<String, dynamic>? falEndpoint;
      if (FalModelDiscovery.needsSchema(_config, apiModelId, savedOverride)) {
        notifyListeners();
        final token = _falLookup = CancelToken();
        try {
          falEndpoint = falCatalog == null
              ? await FalModelDiscovery.fetchEndpoint(
                  _config,
                  apiModelId,
                  token,
                  groupId: draft.keyGroupId,
                )
              : await falCatalog.endpoint(apiModelId);
        } catch (error) {
          _falError = error;
          return false;
        }
        if (_disposed ||
            token.isCancelled ||
            apiModelId != apiModelIdController.text.trim()) {
          return false;
        }
      }
      var savedAvatar = avatar;
      if (_avatarTouched && savedAvatar?.type == AvatarType.file) {
        savedAvatar = AvatarConfig(
          type: AvatarType.file,
          value: await importAvatarFile(savedAvatar!.value),
        );
      }
      if (_disposed || canSave?.call() == false) return false;
      final current = settings.providerConfigs[providerId] ?? _config;
      if (falEndpoint != null && current.baseUrl != _config.baseUrl) {
        return false;
      }
      final key = isNew
          ? nextModelKey({
              ...current.models,
              ...current.modelOverrides.keys,
            }, apiModelId)
          : _modelKey;
      final payload = _payloadForSave(
        currentConfig: current,
        previous: current.modelOverrides[key],
      );
      if (falEndpoint != null) {
        payload['falEndpoint'] = falEndpoint;
        if (falEndpoint['category'] is String) {
          // A public endpoint has one output type, regardless of the form's initial tab.
          payload.remove('type');
          payload.remove('output');
          payload.remove('input');
        }
      }
      if (_avatarTouched) {
        payload.remove('avatar');
        if (savedAvatar != null) payload['avatar'] = savedAvatar.toJson();
      }
      if (_requestBudgetTouched) {
        payload.remove('requestBudget');
        if (!requestBudget.isEmpty) {
          payload['requestBudget'] = requestBudget.toJson();
        }
      }
      if (_imageGenerationTouched) {
        payload.remove('imageGeneration');
        final options = imageGeneration.toJson();
        if (options.isNotEmpty) payload['imageGeneration'] = options;
      }
      if (_mediaPriceTouched && hasMediaSettings) {
        payload.remove('mediaPricing');
        if (mediaPriceUnit case final unit?) {
          payload['mediaPricing'] = MediaPricing(
            MediaRate(unit, double.parse(mediaRateController.text.trim())),
            currency: mediaCurrencyController.text.trim().toUpperCase(),
            additional: {
              if (unit == MediaPriceUnit.millionTokens &&
                  mediaInputRateController.text.trim().isNotEmpty)
                'text.input': MediaRate(
                  MediaPriceUnit.millionTokens,
                  double.parse(mediaInputRateController.text.trim()),
                ),
            },
          ).toJson();
        }
      }
      if (_mediaTouched && hasMediaSettings) {
        final data = media.toJson()..remove('extra');
        final extra = _tryParseJsonObject(mediaExtraController.text.trim());
        if (extra != null && extra.isNotEmpty) data['extra'] = extra;
        payload.remove('media');
        if (data.isNotEmpty) payload['media'] = data;
      }
      final overrides = Map<String, dynamic>.from(current.modelOverrides);
      overrides[key] = payload;
      await settings.setProviderConfig(
        providerId,
        current.copyWith(
          modelOverrides: overrides,
          models: isNew ? [...current.models, key] : current.models,
        ),
      );
      avatar = savedAvatar;
      _avatarTouched = false;
    } catch (e, st) {
      FlutterLogger.log('[ModelSpecForm] save failed: $e\n$st', tag: 'Model');
      return false;
    } finally {
      _saving = false;
      _falLookup = null;
      if (!_disposed) notifyListeners();
    }
    return true;
  }

  @override
  void dispose() {
    _disposed = true;
    _falLookup?.cancel();
    mediaExtraController.dispose();
    mediaRateController.dispose();
    mediaInputRateController.dispose();
    mediaCurrencyController.dispose();
    apiModelIdController.dispose();
    displayNameController.dispose();
    contextWindowController.dispose();
    maxOutputController.dispose();
    perRequestController.dispose();
    basePrice.dispose();
    for (final fields in priceTiers) {
      fields.dispose();
    }
    currencyController.dispose();
    for (final controller in budgetControllers.values) {
      controller.dispose();
    }
    for (final controller in customPatchControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _changed() {
    draft = ResponsesMediaSupport.applyConsent(config, base.id, draft);
    _spec = null;
    _resetUnsupportedMediaPrice();
    notifyListeners();
  }

  void _resetUnsupportedMediaPrice() {
    final unit = mediaPriceUnit;
    if (unit == null || !hasMediaSettings || unit.supports(mediaMode)) return;
    mediaPriceUnit = null;
    mediaRateController.clear();
    mediaInputRateController.clear();
    _mediaPriceTouched = true;
  }

  void _reresolveBase() {
    final id = draft.apiModelId ?? (isNew ? '' : _modelKey);
    final key = isNew ? (id.isEmpty ? 'custom' : id) : _modelKey;
    final resolved = ModelSpecResolver.instance.resolve(
      _config.copyWith(
        modelOverrides: {
          key: {
            if (id.isNotEmpty && id != key) 'apiModelId': id,
            if (draft.apiProtocol != null)
              'apiProtocol': draft.apiProtocol!.name,
            if (draft.keyGroupId.isNotEmpty) 'keyGroupId': draft.keyGroupId,
          },
        },
      ),
      key,
      displayName: draft.displayName ?? (id.isEmpty ? '' : id),
    );
    base = resolved.base;
    sources = resolved.sources;
    if (!isOverridden(ModelSpecField.contextWindow)) {
      _setControllerText(
        contextWindowController,
        _formatInt(base.contextWindow),
      );
    }
    if (!isOverridden(ModelSpecField.maxOutput)) {
      _setControllerText(maxOutputController, _formatInt(base.maxOutput));
    }
    if (!isOverridden(ModelSpecField.pricing)) {
      _syncPricingControllers(base.pricing);
    }
  }

  void _patchReasoning(
    ReasoningSpecOverride Function(ReasoningSpecOverride current) update,
  ) {
    _reasoningTouched = true;
    final next = update(draft.reasoning ?? const ReasoningSpecOverride());
    draft = next.isEmpty
        ? draft.copyWith(clearReasoning: true)
        : draft.copyWith(reasoning: next);
  }

  void _syncPricingControllers(ModelPricing? pricing) {
    _manualPrice = draft.pricing != null;
    _schedule = pricing?.schedule;
    _pricePerRequest = pricing?.perRequest != null;
    _setControllerText(
      perRequestController,
      _formatDouble(pricing?.perRequest),
    );
    _setControllerText(basePrice.input, _formatDouble(pricing?.input));
    _setControllerText(basePrice.output, _formatDouble(pricing?.output));
    _setControllerText(basePrice.cacheRead, _formatDouble(pricing?.cacheRead));
    _setControllerText(
      basePrice.cacheWrite,
      _formatDouble(pricing?.cacheWrite),
    );
    _setControllerText(currencyController, pricing?.currency ?? '');
    for (final fields in priceTiers) {
      fields.dispose();
    }
    priceTiers.clear();
    for (final tier in pricing?.tiers ?? const <ContextPriceTier>[]) {
      priceTiers.add(
        TokenPriceFields()
          ..threshold.text = tier.threshold.toString()
          ..input.text = _formatDouble(tier.input)
          ..output.text = _formatDouble(tier.output)
          ..cacheRead.text = _formatDouble(tier.cacheRead)
          ..cacheWrite.text = _formatDouble(tier.cacheWrite),
      );
    }
  }

  void _commitIdentityFields() {
    final apiModelId = apiModelIdController.text.trim();
    if (apiModelId.isNotEmpty) {
      draft = draft.copyWith(apiModelId: apiModelId);
    }
    final name = displayNameController.text.trim();
    if (name.isNotEmpty &&
        (isNew || _displayNameTouched || isDisplayNameOverridden)) {
      draft = draft.copyWith(displayName: name);
    }
    _spec = null;
  }

  bool _hasValidDraft() {
    if (!_validMediaExtra || !_validModelId) return false;
    if (!_validPrices ||
        !_validMediaPrice ||
        _invalidNumber(contextWindowController.text) ||
        _invalidNumber(maxOutputController.text)) {
      return false;
    }
    for (final controller in budgetControllers.values) {
      if (_invalidNumber(controller.text)) return false;
    }
    if (spec.reasoning.dialect == ReasoningDialect.custom) {
      for (final level in _customPatchLevels()) {
        final raw = customPatchControllers[level]?.text.trim() ?? '';
        if (raw.isEmpty) continue;
        if (_tryParseJsonObject(raw) == null) return false;
      }
    }
    return true;
  }

  Map<String, dynamic> _payloadForSave({
    required ProviderConfig currentConfig,
    required Object? previous,
  }) {
    final json = Map<String, dynamic>.from(draft.toJson());
    if (draft.headers != null) {
      json['headers'] = [
        for (final row in draft.headers!)
          if ((row['name'] ?? '').trim().isNotEmpty)
            {'name': row['name']!.trim(), 'value': row['value'] ?? ''},
      ];
    }
    if (draft.body != null) {
      json['body'] = [
        for (final row in draft.body!)
          if ((row['key'] ?? '').trim().isNotEmpty)
            {'key': row['key']!.trim(), 'value': row['value'] ?? ''},
      ];
    }
    final currentTools = BuiltInToolNames.parseFromOverride(previous);
    final selected = draft.builtInTools ?? currentTools;
    // Use the draft route. Looking up the saved model here would reapply
    // the previous protocol and discard tools enabled in this edit.
    final builtInSet = spec.type != ModelType.chat
        ? currentTools
        : BuiltInToolsHelper.replaceModelSettingsTools(
            cfg: currentConfig.forProtocol(draft.apiProtocol),
            current: currentTools,
            selected: selected,
          );
    final builtInTools = BuiltInToolNames.orderedForStorage(builtInSet);
    if (spec.type.hasFixedAbilities || builtInTools.isEmpty) {
      json.remove('builtInTools');
    } else {
      json['builtInTools'] = builtInTools;
    }
    if (spec.type.hasFixedAbilities) {
      json.remove('output');
      json.remove('abilities');
    }
    // Media models have their own editor. Do not save hidden chat price edits.
    if (spec.type.isMedia) {
      json.remove('pricing');
      if (previous is Map && previous.containsKey('pricing')) {
        json['pricing'] = previous['pricing'];
      }
    }
    if (currentConfig.isOAuth) {
      // OAuth discovery owns the protocol and may refresh while this form is open.
      json.remove('apiProtocol');
      if (previous is Map && previous['apiProtocol'] != null) {
        json['apiProtocol'] = previous['apiProtocol'];
      }
    }
    if (previous is Map) {
      final prev = Map<String, dynamic>.from(previous);
      for (final entry in prev.entries) {
        if (_ownedSaveKeys.contains(entry.key)) continue;
        json[entry.key] = entry.value;
      }
      if (!_reasoningTouched && prev.containsKey('reasoning')) {
        json['reasoning'] = prev['reasoning'];
      }
    }
    return json;
  }

  static const _ownedSaveKeys = {
    'apiProtocol',
    'keyGroupId',
    'apiModelId',
    'api_model_id',
    'name',
    'displayName',
    'type',
    'input',
    ResponsesMediaSupport.consentKey,
    'output',
    'abilities',
    'reasoning',
    'sampling',
    'contextWindow',
    'maxOutput',
    'pricing',
    'dynamicWebSearch',
    'remoteImageUrls',
    'promptCacheControl',
    'responseSpeedTiers',
    'headers',
    'body',
    'builtInTools',
    'tools',
    'built_in_tools',
  };

  static String _initialDisplayModelId(
    ProviderConfig config,
    String modelKey,
    bool isNew,
  ) {
    if (isNew) return '';
    final raw = config.modelOverrides[modelKey];
    if (raw is Map) {
      final api = (raw['apiModelId'] ?? raw['api_model_id'])?.toString().trim();
      if (api != null && api.isNotEmpty) return api;
    }
    return modelKey;
  }

  static void _setControllerText(
    TextEditingController controller,
    String text,
  ) {
    if (controller.text == text) return;
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  static String _formatInt(int? value) => value?.toString() ?? '';

  static String _formatDouble(double? value) {
    if (value == null) return '';
    if (value == value.roundToDouble()) return '${value.toInt()}';
    return value.toString();
  }

  static String _encodePatch(Map<String, dynamic>? patch) {
    if (patch == null || patch.isEmpty) return '';
    return const JsonEncoder.withIndent('  ').convert(patch);
  }

  /// Levels with a visible custom patch field: explicit levels plus the
  /// `off` slot when disabling is allowed. `off` never joins `levels`.
  List<ReasoningLevel> _customPatchLevels() {
    return [
      ...spec.reasoning.levels,
      if (spec.reasoning.canDisable &&
          customPatchControllers.containsKey(ReasoningLevel.off))
        ReasoningLevel.off,
    ];
  }

  static Map<String, dynamic>? _tryParseJsonObject(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return <String, dynamic>{
          for (final entry in decoded.entries)
            entry.key.toString(): entry.value,
        };
      }
    } catch (_) {}
    return null;
  }

  static bool _invalidNumber(String raw) =>
      raw.trim().isNotEmpty && int.tryParse(raw.trim()) == null;
}

double? _rate(TextEditingController field) {
  final value = double.tryParse(field.text.trim());
  return value != null && value.isFinite && value >= 0 ? value : null;
}

/// Keeps incomplete edits in the form until every required rate is valid.
final class TokenPriceFields {
  final threshold = TextEditingController();
  final input = TextEditingController();
  final output = TextEditingController();
  final cacheRead = TextEditingController();
  final cacheWrite = TextEditingController();

  double? get inputRate => _rate(input);
  double? get outputRate => _rate(output);
  double? get cacheReadRate => _rate(cacheRead);
  double? get cacheWriteRate => _rate(cacheWrite);

  bool get valid => [
    input,
    output,
    cacheRead,
    cacheWrite,
  ].every((field) => field.text.trim().isEmpty || _rate(field) != null);

  ContextPriceTier? get tier {
    final tokens = int.tryParse(threshold.text.trim(), radix: 10);
    if (tokens == null ||
        tokens <= 0 ||
        !valid ||
        inputRate == null ||
        outputRate == null) {
      return null;
    }
    return ContextPriceTier(
      threshold: tokens,
      input: inputRate!,
      output: outputRate!,
      cacheRead: cacheReadRate,
      cacheWrite: cacheWriteRate,
    );
  }

  void dispose() {
    threshold.dispose();
    input.dispose();
    output.dispose();
    cacheRead.dispose();
    cacheWrite.dispose();
  }
}
