import '../custom_request_merger.dart';
import '../../models/media_creation.dart';
import 'media_request.dart';

/// A model on a self-hosted gateway can use a different API from chat.
enum MediaApiProtocol {
  auto('Auto'),
  openAiImage('OpenAI Images', MediaMode.image),
  chatImage('OpenAI Chat Completions', MediaMode.image),
  geminiImage('Gemini generateContent', MediaMode.image),
  arkImage('Ark / Seedream', MediaMode.image),
  dashScopeImage('DashScope', MediaMode.image),
  modelScopeImage('ModelScope', MediaMode.image),
  openAiVideo('OpenAI Videos / Sora', MediaMode.video),
  modelScopeVideo('ModelScope', MediaMode.video),
  newApiVideo('New API /video/generations', MediaMode.video),
  klingVideo('Kling /kling/v1/videos', MediaMode.video),
  miniMaxVideo('MiniMax H3 /minimax/v2', MediaMode.video),
  arkVideo('Ark / Seedance', MediaMode.video),
  dashScopeVideo('DashScope', MediaMode.video),
  geminiVideo('Gemini Interactions', MediaMode.video);

  const MediaApiProtocol(this.label, [this.mode]);
  final String label;
  final MediaMode? mode;

  static const _klingV45Preview = 'kling-video-v4.5-preview';

  static String _relayModelId(String id) =>
      id.substring(id.lastIndexOf('/') + 1).toLowerCase();

  static bool isKlingV45Preview(String id) =>
      _relayModelId(id) == _klingV45Preview;

  static MediaApiProtocol? knownRelayVideo(String id) =>
      switch (_relayModelId(id)) {
        'kling-video-v4' ||
        'kling-video-v4-flash' ||
        _klingV45Preview => klingVideo,
        'minimax-h3' => miniMaxVideo,
        _ => null,
      };

  /// New API forks can serve the same model over different protocols. Only
  /// match dedicated endpoints when the model and catalog agree.
  static MediaApiProtocol? advertisedRelayVideo(String id, Object? endpoints) {
    if (endpoints is! List || endpoints.contains('OpenAI video format')) {
      return null;
    }
    return switch (knownRelayVideo(id)) {
      klingVideo
          when endpoints.contains('Text to video') &&
              endpoints.contains('Image to video') =>
        klingVideo,
      miniMaxVideo when endpoints.contains('hailuo-video') => miniMaxVideo,
      _ => null,
    };
  }
}

class MediaModelOverrides {
  const MediaModelOverrides({
    this.protocol = MediaApiProtocol.auto,
    this.aspectRatios,
    this.maxPerRequest,
    this.maxReferences,
    this.sizes,
    this.durations,
    this.resolutions,
    this.firstFrame,
    this.lastFrame,
    this.negativePrompt,
    this.seed,
    this.transparent,
    this.formats,
    this.extra = const {},
  });

  final MediaApiProtocol protocol;
  final List<String>? aspectRatios, sizes, resolutions, formats;
  final List<int>? durations;
  final int? maxPerRequest, maxReferences;
  final bool? firstFrame, lastFrame, negativePrompt, seed, transparent;
  final Map<String, dynamic> extra;

  factory MediaModelOverrides.fromModelOverride(Object? modelOverride) =>
      MediaModelOverrides.fromJson(
        modelOverride is Map ? modelOverride['media'] : null,
      );

  factory MediaModelOverrides.fromJson(Object? value) {
    if (value is! Map) return const MediaModelOverrides();
    return MediaModelOverrides(
      protocol:
          MediaApiProtocol.values
              .where((p) => p.name == value['protocol'])
              .firstOrNull ??
          MediaApiProtocol.auto,
      aspectRatios: _values<String>(value['aspectRatios'], keepEmpty: false),
      maxPerRequest: _boundedInt(value['maxPerRequest'], 1, 16),
      maxReferences: switch (value['maxReferences']) {
        final int n when n >= 0 => n,
        _ => null,
      },
      sizes: _values<String>(value['sizes']),
      durations: _values<int>(
        value['durations'],
      )?.where((n) => n == -1 || n > 0).toList(),
      resolutions: _values<String>(value['resolutions']),
      firstFrame: _flag(value['firstFrame']),
      lastFrame: _flag(value['lastFrame']),
      negativePrompt: _flag(value['negativePrompt']),
      seed: _flag(value['seed']),
      transparent: _flag(value['transparent']),
      formats: _values<String>(value['formats']),
      extra: value['extra'] is Map<String, dynamic>
          ? Map<String, dynamic>.unmodifiable(
              value['extra'] as Map<String, dynamic>,
            )
          : const {},
    );
  }

  Map<String, dynamic> toJson() => {
    if (protocol != MediaApiProtocol.auto) 'protocol': protocol.name,
    if (aspectRatios != null) 'aspectRatios': aspectRatios,
    if (maxPerRequest != null) 'maxPerRequest': maxPerRequest,
    if (maxReferences != null) 'maxReferences': maxReferences,
    if (sizes != null) 'sizes': sizes,
    if (durations != null) 'durations': durations,
    if (resolutions != null) 'resolutions': resolutions,
    if (firstFrame != null) 'firstFrame': firstFrame,
    if (lastFrame != null) 'lastFrame': lastFrame,
    if (negativePrompt != null) 'negativePrompt': negativePrompt,
    if (seed != null) 'seed': seed,
    if (transparent != null) 'transparent': transparent,
    if (formats != null) 'formats': formats,
    if (extra.isNotEmpty) 'extra': extra,
  };

  MediaCapabilities apply(MediaCapabilities base, {required bool video}) {
    List<T> choices<T>(List<T> defaults, List<T>? selected) {
      if (selected == null) return defaults;
      if (base.allowCustomVideoOptions) return selected;
      // A saved selection can belong to a different model or protocol.
      final valid = defaults.where(selected.contains).toList();
      return valid.isEmpty ? defaults : valid;
    }

    final first =
        base.requiresFirstFrame ||
        (firstFrame != false &&
            (firstFrame == true ? base.configurableFrameRoles : base.frameRoles)
                .contains(MediaReferenceRole.firstFrame));
    final last =
        first &&
        (base.requiresLastFrame ||
            lastFrame != false &&
                (lastFrame == true
                        ? base.configurableFrameRoles
                        : base.frameRoles)
                    .contains(MediaReferenceRole.lastFrame));
    final ratios = base.fixedAspectRatio
        ? base.aspectRatios
        : choices(base.aspectRatios, aspectRatios);
    final selectedDurations = choices(base.durations, durations);
    final selectedResolutions = choices(base.resolutions, resolutions);
    return MediaCapabilities(
      aspectRatios: ratios,
      customImageEndpoint: base.customImageEndpoint,
      protocolFrameRoles: base.protocolFrameRoles,
      fixedAspectRatio: base.fixedAspectRatio,
      configurableReferences: base.configurableReferences,
      variableImageCount: base.variableImageCount,
      layerCounts: base.layerCounts,
      maxPerRequest: video
          ? 1
          : (maxPerRequest ?? base.maxPerRequest).clamp(
              1,
              base.configurableOutputs,
            ),
      videoReferences: base.videoReferences,
      maxReferenceImages: (maxReferences ?? base.maxReferenceImages).clamp(
        base.minimumReferences > 0
            ? base.minimumReferences
            : base.requiresReference && base.usesReferenceImages
            ? 1
            : 0,
        base.configurableReferences,
      ),
      nativeProgress: base.nativeProgress,
      allowCustomVideoOptions: base.allowCustomVideoOptions,
      durations: selectedDurations,
      durationsWithLastFrame: base.durationsWithLastFrame
          ?.where(selectedDurations.contains)
          .toList(),
      resolutions: selectedResolutions,
      resolutionsWithLastFrame: base.resolutionsWithLastFrame
          ?.where(selectedResolutions.contains)
          .toList(),
      frameRoles: [
        if (first) MediaReferenceRole.firstFrame,
        if (last) MediaReferenceRole.lastFrame,
      ],
      ratiosByResolution: {
        for (final entry in base.ratiosByResolution.entries)
          entry.key: entry.value.where(ratios.contains).toList(),
      },
      framesUseAutomaticRatio: base.framesUseAutomaticRatio,
      requiresFirstFrame: base.requiresFirstFrame,
      requiresLastFrame: base.requiresLastFrame,
      minimumReferences: base.minimumReferences,
      acceptsPrompt: base.acceptsPrompt,
      requiresPrompt: base.requiresPrompt,
      alternativePrompt: base.alternativePrompt,
      exclusivePrompts: base.exclusivePrompts,
      requiresReference: base.requiresReference,
      referenceBounds: base.referenceBounds,
      maxCombinedInputsAndOutputs: base.maxCombinedInputsAndOutputs,
      // A saved selection may belong to a previous upstream or protocol.
      sizes: sizes?.where(base.sizes.contains).toList() ?? base.sizes,
      imageSizePresets: base.imageSizePresets,
      flexibleImageSize: base.flexibleImageSize,
      qualities: base.qualities,
      generationOnlyFormats: base.generationOnlyFormats,
      formats: formats == null
          ? base.formats
          : base.customImageEndpoint
          ? formats!
          : formats!.where(base.formats.contains).toList(),
      supportsNegativePrompt:
          (negativePrompt ?? base.supportsNegativePrompt) &&
          (base.supportsNegativePrompt || base.customImageEndpoint),
      supportsSeed:
          (seed ?? base.supportsSeed) &&
          (base.supportsSeed || base.customImageEndpoint),
      supportsTransparent:
          (transparent ?? base.supportsTransparent) &&
          (base.supportsTransparent || base.customImageEndpoint),
      platformOptions: base.platformOptions,
    );
  }

  Map<String, dynamic> requestExtra(Map<String, dynamic> temporary) {
    final result = <String, dynamic>{};
    CustomRequestMerger.applyBody(result, extra);
    CustomRequestMerger.applyBody(result, temporary);
    return result;
  }

  static List<T>? _values<T>(Object? value, {bool keepEmpty = true}) {
    if (value is! List) return null;
    final values = value.whereType<T>().toSet().toList(growable: false);
    return values.isNotEmpty || keepEmpty ? values : null;
  }

  static int? _boundedInt(Object? value, int low, int high) =>
      value is int && value >= low && value <= high ? value : null;

  static bool? _flag(Object? value) => value is bool ? value : null;
}
