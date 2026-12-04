enum ModelScopeRegion {
  china,
  international;

  static ModelScopeRegion? forHost(String? host) => switch (host) {
    'api-inference.modelscope.cn' => china,
    'api-inference.modelscope.ai' => international,
    _ => null,
  };

  List<String> get videoModels => this == china
      ? const [..._sharedVideos, 'Lightricks/LTX-2.3']
      : _sharedVideos;
  static const _sharedVideos = ['MiniMax/MiniMax-H3'];

  List<String> get creationModels => List.unmodifiable([
    for (final model in ModelScopeImageModel.values)
      if (model._availableIn(this)) model.id,
    ...videoModels,
  ]);
}

enum ModelScopeImageModel {
  qwenImage('Qwen/Qwen-Image', maxReferences: 0),
  qwenImage2512('Qwen/Qwen-Image-2512', maxReferences: 0),
  qwenEdit('Qwen/Qwen-Image-Edit', maxReferences: 1, requiresReference: true),
  qwenEdit2509(
    'Qwen/Qwen-Image-Edit-2509',
    maxReferences: 3,
    requiresReference: true,
  ),
  qwenEdit2511(
    'Qwen/Qwen-Image-Edit-2511',
    maxReferences: 3,
    requiresReference: true,
  ),
  qwenImage21('Qwen/Qwen-Image-2.1', maxReferences: 10),
  qwenImage21Turbo('Qwen/Qwen-Image-2.1-Turbo', maxReferences: 10),
  miniMaxH3Image('MiniMax/MiniMax-H3-Image'),
  zImage('Tongyi-MAI/Z-Image', maxReferences: 0),
  zImageTurbo('Tongyi-MAI/Z-Image-Turbo', maxReferences: 0),
  krea2Turbo('krea/Krea-2-Turbo', region: ModelScopeRegion.china),
  krea2TurboInternational(
    'krea-community/Krea-2-Turbo',
    region: ModelScopeRegion.international,
  ),
  fluxKlein4B(
    'black-forest-labs/FLUX.2-klein-4B',
    region: ModelScopeRegion.china,
    maxReferences: 4,
  ),
  fluxKlein9B(
    'black-forest-labs/FLUX.2-klein-9B',
    region: ModelScopeRegion.china,
    maxReferences: 4,
  ),
  // The international endpoints document a scalar image_url for a single image.
  fluxKlein4BInternational(
    'flux-community/FLUX.2-klein-4B',
    region: ModelScopeRegion.international,
    maxReferences: 1,
  ),
  fluxKlein9BInternational(
    'flux-community/FLUX.2-klein-9B',
    region: ModelScopeRegion.international,
    maxReferences: 1,
  );

  const ModelScopeImageModel(
    this.id, {
    this.region,
    this.maxReferences,
    this.requiresReference = false,
  });

  final String id;
  final ModelScopeRegion? region;
  // Null leaves the hosted endpoint's reference limit for the user to set.
  final int? maxReferences;
  final bool requiresReference;

  static final _byId = {
    for (final model in values) model.id.toLowerCase(): model,
  };
  bool _availableIn(ModelScopeRegion? site) =>
      region == null || site == null || region == site;

  static ModelScopeImageModel? find(String id, {String? host}) {
    final model = _byId[id.toLowerCase()];
    return model != null && model._availableIn(ModelScopeRegion.forHost(host))
        ? model
        : null;
  }
}

bool isModelScopeInferenceHost(String? host) =>
    ModelScopeRegion.forHost(host) != null;
