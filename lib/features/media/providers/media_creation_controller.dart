import '../../../core/models/usage_event.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart' show StringCharacters;
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/business_preferences.dart';
import '../../../core/database/business_settings_router.dart';
import '../../../core/models/media_creation.dart';
import '../../../core/models/model_spec.dart';
import '../../../utils/kelivo_file_uri.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/api/chat_api_service.dart';
import '../../../core/services/api/chat_api_helpers.dart' show apiModelId;
import '../../../core/services/media/adapters/fal_media.dart';
import '../../../core/services/media/adapters/openai_images.dart';
import '../../../core/services/media/fal_model_discovery.dart';
import '../../../core/services/media/media_adapter_resolver.dart';
import '../../../core/services/media/media_generation_runner.dart';
import '../../../core/services/media/media_models.dart';
import '../../../core/services/media/media_request.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../core/services/model_spec/model_list_metadata_cache.dart';
import '../../../core/services/storage/attachment_file_lock.dart';

enum CreationReferenceResult {
  added,
  alreadyAdded,
  limitReached,
  unsupported,
  empty,
}

class CreationDraft {
  const CreationDraft({
    this.prompt = '',
    this.layers,
    this.references = const [],
    this.videoFrames = false,
    this.platformImages = const {},
  });

  final String prompt;

  /// An explicit split is for this draft only, never a sticky batch preference.
  final String? layers;
  final List<MediaReference> references;
  final bool videoFrames;
  final Map<(String, String), String> platformImages;

  bool get hasInputs =>
      prompt.trim().isNotEmpty ||
      references.isNotEmpty ||
      platformImages.isNotEmpty;

  CreationDraft relinkImages(Map<String, String?> changedPaths) {
    if (!references.any((ref) => changedPaths.containsKey(ref.path)) &&
        !platformImages.values.any(changedPaths.containsKey)) {
      return this;
    }
    return copyWith(
      references: [
        for (final ref in references)
          if (!changedPaths.containsKey(ref.path))
            ref
          else if (changedPaths[ref.path] case final newPath?)
            ref.atPath(newPath),
      ],
      platformImages: {
        for (final entry in platformImages.entries)
          if (!changedPaths.containsKey(entry.value))
            entry.key: entry.value
          else if (changedPaths[entry.value] case final newPath?)
            entry.key: newPath,
      },
    );
  }

  CreationDraft copyWith({
    String? prompt,
    String? layers,
    bool clearLayers = false,
    List<MediaReference>? references,
    bool? videoFrames,
    Map<(String, String), String>? platformImages,
  }) => CreationDraft(
    prompt: prompt ?? this.prompt,
    layers: clearLayers ? null : layers ?? this.layers,
    references: references == null
        ? this.references
        : List.unmodifiable(references),
    videoFrames: videoFrames ?? this.videoFrames,
    platformImages: platformImages ?? this.platformImages,
  );
}

typedef _ComposerOptions = ({
  String? model,
  String ratio,
  int count,
  int? duration,
  String? resolution,
  Map<String, Map<String, dynamic>> parameters,
});

class MediaCreationController extends ChangeNotifier {
  MediaCreationController({
    required this.runner,
    required this.settings,
    required this.preferences,
    this.fetchFalEndpoint = FalModelDiscovery.fetchEndpoint,
  }) {
    _options.addAll(_readOptions());
    _topicsSubscription = runner.repository.watchTopics().listen((topics) {
      _topics = topics;
      _topicsById = {for (final topic in topics) topic.id: topic};
      notifyListeners();
    }, onError: _storageError);
    _batchesSubscription = runner.repository.watchBatches().listen((batches) {
      final previous = _batchesById;
      _batchesById = {for (final batch in batches) batch.id: batch};
      // Reused reference snapshots live in the source batch's directory.
      if (_drafts.isNotEmpty &&
          previous.keys.any((id) => !_batchesById.containsKey(id))) {
        _drafts.updateAll((_, draft) => _relinkDraftImages(draft));
      }
      _batchesByTopic.clear();
      _batchesByMessage.clear();
      for (final batch in batches) {
        final id = batch.topicId;
        if (id != null) (_batchesByTopic[id] ??= []).add(batch);
        final message = batch.messageId;
        if (batch.source == GenerationSource.chat && message != null) {
          (_batchesByMessage[message] ??= []).add(batch);
        }
      }
      notifyListeners();
    }, onError: _storageError);
    _itemsSubscription = runner.repository.watchItems().listen((items) {
      _itemsLoaded = true;
      _readyItems = items
          .where((item) => item.status == GenerationItemStatus.ready)
          .toList();
      final previous = _itemsById;
      _itemsById = {for (final item in items) item.id: item};
      _itemsByBatch.clear();
      for (final item in items) {
        (_itemsByBatch[item.batchId] ??= []).add(item);
      }
      for (final items in _itemsByBatch.values) {
        items.sort((left, right) => left.ordinal.compareTo(right.ordinal));
      }
      final changedPaths = {
        if (_drafts.isNotEmpty)
          for (final item in previous.values)
            if (_itemsById[item.id]?.path != item.path)
              item.path: _itemsById[item.id]?.path,
      };
      if (changedPaths.isNotEmpty) {
        _drafts.updateAll((_, draft) => draft.relinkImages(changedPaths));
      }
      notifyListeners();
    }, onError: _storageError);
    settings.addListener(_settingsChanged);
    ModelListMetadataCache.instance.addListener(_settingsChanged);
  }

  final MediaGenerationRunner runner;
  final SettingsProvider settings;
  final BusinessPreferences preferences;
  final Future<Map<String, dynamic>> Function(
    ProviderConfig,
    String,
    CancelToken,
  )
  fetchFalEndpoint;
  late final StreamSubscription<List<GenerationTopicRow>> _topicsSubscription;
  late final StreamSubscription<List<GenerationBatchRow>> _batchesSubscription;
  late final StreamSubscription<List<GenerationItemRow>> _itemsSubscription;
  List<GenerationTopicRow> _topics = const [];
  Map<String, GenerationTopicRow> _topicsById = const {};
  bool _itemsLoaded = false;
  bool get itemsLoaded => _itemsLoaded;
  List<GenerationItemRow> _readyItems = const [];
  var _batchesById = <String, GenerationBatchRow>{};
  var _itemsById = <String, GenerationItemRow>{};
  final _batchesByTopic = <String, List<GenerationBatchRow>>{};
  final _batchesByMessage = <String, List<GenerationBatchRow>>{};
  final _itemsByBatch = <String, List<GenerationItemRow>>{};
  final _drafts = <String?, CreationDraft>{};
  final _options = <MediaMode, _ComposerOptions>{};
  final _choices = <MediaMode, List<MediaModelChoice>>{};
  final _work = <String?>{};
  final _deletingTopics = <String>{};
  final _deletingBatches = <String>{};
  final _repeatingBatches = <String>{};
  final _namingTopics = <String>{};
  final _lastSubmissionByTopic = <String, String>{};
  MediaMode _mode = MediaMode.image;
  Object? _modeReuseToken;
  bool _disposed = false;

  MediaMode get mode => _mode;
  List<GenerationTopicRow> get topics => _topics;
  GenerationTopicRow? topic(String id) => _topicsById[id];
  List<GenerationBatchRow> batchesFor(String id) =>
      _batchesByTopic[id] ?? const [];
  List<GenerationBatchRow> chatBatchesFor(String messageId) =>
      _batchesByMessage[messageId] ?? const [];
  List<GenerationItemRow> itemsFor(String id) => _itemsByBatch[id] ?? const [];
  List<GenerationItemRow> worksFor(String id) => [
    for (final batch in batchesFor(id)) ...itemsFor(batch.id),
  ];
  CreationDraft draftFor(String? topicId) =>
      _drafts[topicId] ?? const CreationDraft();
  bool submitting(String? topicId) => _work.contains(topicId);
  bool namingTopic(String id) => _namingTopics.contains(id);
  bool get autoTitle =>
      preferences.getBool(BusinessKeyRegistry.creationAutoTitleKey) ?? true;

  CreationTopicView get topicView {
    final key = preferences.getString(BusinessKeyRegistry.creationTopicViewKey);
    return CreationTopicView.values
            .where((value) => value.name == key)
            .firstOrNull ??
        CreationTopicView.coverAndTitle;
  }

  Future<void> setTopicView(CreationTopicView mode) async {
    await preferences.setString(
      BusinessKeyRegistry.creationTopicViewKey,
      mode.name,
    );
    if (!_disposed) notifyListeners();
  }

  Future<void> setAutoTitle(bool value) async {
    await preferences.setBool(BusinessKeyRegistry.creationAutoTitleKey, value);
    if (!_disposed) notifyListeners();
  }

  CreationWaitGame get waitGame {
    final key = preferences.getString(BusinessKeyRegistry.creationWaitGameKey);
    return CreationWaitGame.values
            .where((value) => value.name == key)
            .firstOrNull ??
        CreationWaitGame.random;
  }

  Future<void> setWaitGame(CreationWaitGame game) async {
    await preferences.setString(
      BusinessKeyRegistry.creationWaitGameKey,
      game.name,
    );
    if (!_disposed) notifyListeners();
  }

  String? lastSubmission(String? topicId) => _lastSubmissionByTopic[topicId];

  void _submitted(String id, MediaGenerationTicket ticket) {
    _lastSubmissionByTopic[id] = ticket.batchId;
    if (!_disposed) notifyListeners();
  }

  int get galleryCount => _readyItems.length;
  GenerationItemRow? item(String id) => _itemsById[id];

  List<GenerationItemRow> galleryItems(
    CreationGalleryFilter filter,
    String query, {
    String? Function(String conversationId)? conversationTitle,
  }) {
    final term = query.trim().toLowerCase();
    return _readyItems.where((item) {
      final matches = switch (filter) {
        CreationGalleryFilter.all => true,
        CreationGalleryFilter.images => item.mode == MediaMode.image,
        CreationGalleryFilter.videos => item.mode == MediaMode.video,
        CreationGalleryFilter.favorites => item.favorite,
      };
      if (!matches) return false;
      if (term.isEmpty) return true;
      final parent = batch(item.batchId);
      if (parent == null) return false;
      final title = parent.topicId == null
          ? (parent.conversationId == null
                ? null
                : conversationTitle?.call(parent.conversationId!))
          : topic(parent.topicId!)?.title;
      return parent.prompt.toLowerCase().contains(term) ||
          (title?.toLowerCase().contains(term) ?? false);
    }).toList();
  }

  List<GenerationItemRow?> coverCells(String topicId) => [
    for (final batch in batchesFor(topicId).reversed) ...[
      if (batch.status.isActive) null,
      ...itemsFor(
        batch.id,
      ).where((item) => item.status == GenerationItemStatus.ready),
    ],
  ];

  Iterable<GenerationTopicRow> searchTopics(String query) {
    final term = query.trim().toLowerCase();
    if (term.isEmpty) return _topics;
    return _topics.where(
      (topic) =>
          topic.title.toLowerCase().contains(term) ||
          batchesFor(
            topic.id,
          ).any((batch) => batch.prompt.toLowerCase().contains(term)),
    );
  }

  List<MediaModelChoice> get models => modelsFor(_mode);

  List<MediaModelChoice> modelsFor(MediaMode mode) =>
      _choices.putIfAbsent(mode, () {
        final keys = {
          ...settings.providersOrder,
          ...settings.providerConfigs.keys,
        };
        return [
          for (final id in keys)
            ..._modelsForProvider(
              settings.getProviderConfig(id, defaultName: id),
              mode,
            ),
        ];
      });

  Iterable<MediaModelChoice> _modelsForProvider(
    ProviderConfig provider,
    MediaMode mode,
  ) sync* {
    for (final id in provider.enabledModels) {
      if (resolveMediaModel(provider, id, mode, resolver: runner.resolver)
          case final choice?) {
        yield choice;
      }
    }
  }

  _ComposerOptions get _currentOptions =>
      _options[_mode] ??
      (
        model: null,
        ratio: 'auto',
        count: 1,
        duration: null,
        resolution: null,
        parameters: const {},
      );
  final _selectedModels = <MediaMode, String>{};

  MediaModelChoice? get model {
    final slot = mode == MediaMode.image
        ? CreationModelSlot.image
        : CreationModelSlot.video;
    for (final key in [
      _selectedModels[mode],
      settings.creationModelKey(slot),
      _currentOptions.model,
    ]) {
      if (key == null) continue;
      final choice = models.where((choice) => choice.key == key).firstOrNull;
      if (choice != null) return choice;
    }
    return models.firstOrNull;
  }

  ({
    MediaModelChoice choice,
    Map<String, dynamic> draft,
    Map<String, dynamic>? inputs,
  })?
  _falInputs;

  Map<String, dynamic>? _currentFalInputs(MediaModelChoice choice) {
    final draft =
        _currentOptions.parameters[choice.key] ?? const <String, dynamic>{};
    final cached = _falInputs;
    if (cached != null &&
        identical(cached.choice, choice) &&
        identical(cached.draft, draft)) {
      return cached.inputs;
    }
    final adapter = runner.resolver.resolve(
      choice.provider,
      mode,
      modelId: choice.spec.id,
    );
    final inputs = adapter is FalMediaAdapter
        ? FalMediaAdapter.inputOptions(
            choice.provider,
            choice.spec.id,
            draft,
            extraParameters ?? const {},
          )
        : null;
    _falInputs = (choice: choice, draft: draft, inputs: inputs);
    return inputs;
  }

  int requestLimitFor(String? topicId) {
    final choice = model;
    if (choice == null) return 1;
    final refs = imageReferences(topicId).length;
    final inputs = _currentFalInputs(choice);
    return inputs == null
        ? choice.capabilities.outputLimit(
            refs,
            format: choice.capabilities.generationOnlyFormats.isEmpty
                ? null
                : _formatsFor(topicId).output,
          )
        : FalMediaAdapter.requestLimit(choice.capabilities, refs, inputs);
  }

  int get count {
    if (mode == MediaMode.video) return 1;
    final choice = model;
    final inputs = choice == null ? null : _currentFalInputs(choice);
    final n = inputs?['num_images'];
    return n is int && n >= 1 && n <= MediaGenerationRunner.maxCount
        ? n
        : _currentOptions.count;
  }

  bool framesLockRatio(String? topicId) =>
      model?.capabilities.framesUseAutomaticRatio == true &&
      showsFrames(topicId) &&
      frame(topicId, MediaReferenceRole.firstFrame) != null;

  List<String> ratiosFor(String? topicId) {
    final caps = model?.capabilities;
    if (caps == null || framesLockRatio(topicId)) {
      return const ['auto'];
    }
    return caps.ratiosFor(resolutionFor(topicId));
  }

  String ratioFor(String? topicId) {
    final ratios = ratiosFor(topicId);
    final ratio = _currentOptions.ratio;
    if (ratios.contains(ratio)) return ratio;
    // Exact pixels determine the shape even if Auto is hidden in the editor.
    if (ratio == 'auto' &&
        parameters['size'] == 'custom' &&
        model?.capabilities.sizes.contains('custom') == true) {
      return 'auto';
    }
    return ratios.firstOrNull ?? 'auto';
  }

  List<String> imageSizesFor(MediaModelChoice choice, String ratio) {
    final saved = _currentOptions;
    final selected = saved.parameters[choice.key]?['size'];
    return choice.capabilities.sizesForRatio(
      ratio,
      selectedSize: saved.model == choice.key ? selected : null,
    );
  }

  List<String> imageFormatsFor(String? topicId) => _formatsFor(topicId).choices;

  ImageFormats _formatsFor(String? topicId) {
    final choice = model;
    if (choice == null) {
      return const (choices: [], selected: null, output: null);
    }
    return resolveImageFormats(
      choice,
      parameters,
      hasReferences: imageReferences(topicId).isNotEmpty,
      extra: extraParameters,
    );
  }

  String? customImageSizeFor(String? topicId) {
    final flexible = model?.capabilities.flexibleImageSize == true;
    return OpenAiImagesAdapter.customDimensions(
      parameters['customSize'],
      flexible: flexible,
      gif: !flexible && _formatsFor(topicId).output == 'gif',
    );
  }

  bool canFetchFalSettings(MediaModelChoice choice) =>
      choice.provider.usesOfficialFalQueue &&
      runner.resolver.resolve(choice.provider, mode, modelId: choice.spec.id)
          is FalMediaAdapter;

  Future<bool?> refreshFalSettings(
    MediaModelChoice choice,
    CancelToken token,
  ) async {
    final provider = choice.provider;
    final key = choice.spec.id;
    final id = apiModelId(provider, key);
    if (!canFetchFalSettings(choice)) return null;
    final previous = provider.modelOverrides[key];
    final original = previous is Map ? previous['falEndpoint'] : null;
    final endpoint = await fetchFalEndpoint(provider, id, token);
    if (_disposed || token.isCancelled || model?.key != choice.key) {
      return null;
    }
    final latest = settings.getProviderConfig(provider.id);
    if (!latest.enabled ||
        !latest.isModelEnabled(key) ||
        latest.baseUrl != provider.baseUrl ||
        apiModelId(latest, key) != id) {
      return null;
    }
    final override = latest.modelOverrides[key];
    final stored = override is Map ? override['falEndpoint'] : null;
    if (!identical(stored, original)) return null;
    // Keep a usable cached contract if fal stops publishing this endpoint.
    if (endpoint['unlisted'] == true &&
        stored is Map &&
        stored['output'] != null) {
      return false;
    }
    await settings.setProviderConfig(
      provider.id,
      latest.copyWith(
        modelOverrides: {
          ...latest.modelOverrides,
          key: {
            if (override is Map) ...Map<String, dynamic>.from(override),
            'falEndpoint': endpoint,
          },
        },
      ),
    );
    return endpoint['unlisted'] != true;
  }

  List<MediaParameter> platformOptionsFor(String? topicId) {
    final options =
        model?.capabilities.platformOptions ?? const <MediaParameter>[];
    final hasLastFrame =
        showsFrames(topicId) &&
        frame(topicId, MediaReferenceRole.lastFrame) != null;
    final format = options.any((p) => p.outputFormats.isNotEmpty)
        ? _formatsFor(topicId).output
        : null;
    return options
        .where(
          (p) =>
              (!hasLastFrame || p.availableWithLastFrame) &&
              (p.outputFormats.isEmpty || p.outputFormats.contains(format)),
        )
        .toList();
  }

  List<int> durationsFor(String? topicId) =>
      model?.capabilities.durationsFor(
        hasLastFrame:
            showsFrames(topicId) &&
            frame(topicId, MediaReferenceRole.lastFrame) != null,
      ) ??
      const [];

  int? durationFor(String? topicId) {
    final choices = durationsFor(topicId);
    final value = _currentOptions.duration;
    return choices.contains(value) ? value : choices.firstOrNull;
  }

  List<String> resolutionsFor(String? topicId) {
    final caps = model?.capabilities;
    if (caps == null) return const [];
    final candidates = caps.resolutionsFor(
      hasLastFrame:
          showsFrames(topicId) &&
          frame(topicId, MediaReferenceRole.lastFrame) != null,
    );
    return candidates
        .where((value) => caps.ratiosFor(value).isNotEmpty)
        .toList();
  }

  String? resolutionFor(String? topicId) {
    final choices = resolutionsFor(topicId);
    final value = _currentOptions.resolution;
    return choices.contains(value) ? value : choices.firstOrNull;
  }

  void setMode(MediaMode mode) {
    if (_mode == mode) return;
    _modeReuseToken = null;
    _mode = mode;
    notifyListeners();
  }

  void selectModel(MediaModelChoice choice) {
    _selectedModels[mode] = choice.key;
    _updateOptions(modelKey: choice.key);
  }

  void selectRatio(String value) => _updateOptions(ratio: value);

  String? layersFor(String? topicId) {
    final layers = draftFor(topicId).layers;
    if (layers == null) return null;
    final caps = model?.capabilities;
    return caps != null &&
            caps.supportsLayers &&
            caps.layerCounts.contains(layers)
        ? layers
        : null;
  }

  void selectLayers(String? topicId, String? layers) {
    _drafts[topicId] = draftFor(
      topicId,
    ).copyWith(layers: layers, clearLayers: layers == null);
    notifyListeners();
  }

  int referenceLimitFor(String? topicId) => layersFor(topicId) != null
      ? 1
      : model?.capabilities.referenceLimits(parameters).max ?? 0;

  void selectCount(int value) {
    final count = value.clamp(1, MediaGenerationRunner.maxCount);
    final choice = model;
    final extra = extraParameters;
    if (choice != null &&
        extra != null &&
        _currentFalInputs(choice)?.containsKey('num_images') == true) {
      _updateOptions(
        count: count,
        parameters: {
          ..._currentOptions.parameters,
          choice.key: {
            ...parameters,
            'extra': jsonEncode({...extra, 'num_images': count}),
          },
        },
      );
    } else {
      _updateOptions(count: count);
    }
  }

  void selectDuration(int value) => _updateOptions(duration: value);
  void selectResolution(String value) => _updateOptions(resolution: value);

  Map<String, dynamic> get parameters {
    final saved = _currentOptions;
    final draft = saved.parameters[model?.key] ?? const <String, dynamic>{};
    // Startup and automatic model switches can bypass selectModel. Keep the
    // typed dimensions, but don't apply them over a newer explicit ratio.
    if (saved.ratio != 'auto' && draft['size'] == 'custom') {
      return {...draft}..remove('size');
    }
    return draft;
  }

  void setParameter(String field, Object? value) {
    final selected = model;
    if (selected == null) return;
    final key = selected.key;
    final update = {...parameters};
    if (value == null || value == '') {
      update.remove(field);
    } else {
      update[field] = value;
    }
    if (field == 'background' &&
        value == 'transparent' &&
        const {'jpeg', 'svg', 'gif'}.contains(update['format'])) {
      final choices = resolveImageFormats(
        selected,
        update,
        hasReferences: false,
        extra: extraParameters,
      ).choices;
      if (!choices.contains(update['format'])) {
        update['format'] = choices.contains('png')
            ? 'png'
            : choices.firstOrNull;
      }
    }
    if (field == 'fal:background' &&
        FalMediaAdapter.transparentEdit(selected.spec.upstreamId, {
          'background': value,
        })) {
      update['format'] = 'png';
    }
    _updateOptions(parameters: {..._currentOptions.parameters, key: update});
  }

  String? platformImage(String? topicId, String field) {
    final key = model?.key;
    return key == null ? null : draftFor(topicId).platformImages[(key, field)];
  }

  void setPlatformImage(
    String? topicId,
    String modelKey,
    String field,
    String? path,
  ) {
    final draft = draftFor(topicId);
    final images = {...draft.platformImages};
    if (path == null) {
      images.remove((modelKey, field));
    } else {
      images[(modelKey, field)] = path;
    }
    _drafts[topicId] = draft.copyWith(platformImages: images);
    notifyListeners();
  }

  String? _lastExtraJson;
  Map<String, dynamic>? _lastParsedExtra;
  Map<String, dynamic>? get extraParameters {
    final raw = parameters['extra'];
    if (raw is! String || raw.isEmpty) {
      _lastExtraJson = null;
      _lastParsedExtra = null;
      return const {};
    }
    if (identical(raw, _lastExtraJson)) return _lastParsedExtra;
    _lastExtraJson = raw;
    try {
      final parsed = raw.trim().isEmpty ? <String, dynamic>{} : jsonDecode(raw);
      return _lastParsedExtra = parsed is Map<String, dynamic> ? parsed : null;
    } on FormatException {
      return _lastParsedExtra = null;
    }
  }

  List<MediaReference> imageReferences(String? topicId) => draftFor(
    topicId,
  ).references.where((ref) => ref.role == MediaReferenceRole.image).toList();

  List<MediaReference> videoReferences(String? topicId) =>
      draftFor(topicId).references.where((ref) => ref.isVideo).toList();

  VideoReferenceError? videoReferenceError(String? topicId) {
    if (mode != MediaMode.video || showsFrames(topicId)) return null;
    final videos = videoReferences(topicId);
    if (videos.isEmpty) return null;
    final selected = model;
    final limits = selected?.capabilities.videoReferences;
    if (selected == null || limits == null) {
      return VideoReferenceError.unsupported;
    }
    final target = (selected.provider.id, selected.provider.baseUrl);
    if (videos.any(
      (video) => video.isVideoLink && video.linkTarget != target,
    )) {
      return VideoReferenceError.differentProvider;
    }
    return limits.validate(videos, outputSeconds: durationFor(topicId));
  }

  void removeReference(String? topicId, MediaReference reference) {
    final draft = draftFor(topicId);
    _drafts[topicId] = draft.copyWith(
      references: [...draft.references]..remove(reference),
    );
    notifyListeners();
  }

  /// Commit the selection as a group after probing local files. The user
  /// can still switch models or change the draft while a picker is open.
  Future<VideoReferenceError?> addReferenceVideos(
    String? topicId,
    List<String> paths,
  ) async {
    final selected = model;
    final limits = selected?.capabilities.videoReferences;
    if (mode != MediaMode.video ||
        selected == null ||
        limits == null ||
        _deletingTopics.contains(topicId) ||
        !_work.add(topicId)) {
      return VideoReferenceError.unsupported;
    }
    notifyListeners();
    try {
      final draft = draftFor(topicId);
      final existing = videoReferences(topicId);
      final seen = existing.map((r) => r.path).toSet();
      final added = <MediaReference>[];
      for (final path in paths.where(seen.add)) {
        if (existing.length + added.length >= limits.count) {
          return VideoReferenceError.countOrDuration;
        }
        if (limits.acceptsLink(path)) {
          added.add(
            MediaReference(
              path,
              role: MediaReferenceRole.video,
              linkTarget: (selected.provider.id, selected.provider.baseUrl),
            ),
          );
        } else {
          if (limits.localMaxMb == null) return VideoReferenceError.unsupported;
          try {
            added.add(await localVideoReference(path));
          } catch (_) {
            return VideoReferenceError.file;
          }
        }
      }
      if (_disposed ||
          _deletingTopics.contains(topicId) ||
          model?.key != selected.key ||
          model?.provider.baseUrl != selected.provider.baseUrl ||
          draftFor(topicId).videoFrames != draft.videoFrames ||
          !listEquals(draftFor(topicId).references, draft.references)) {
        return VideoReferenceError.unsupported;
      }
      final error = limits.validate([...existing, ...added]);
      if (error != null) return error;
      _drafts[topicId] = draftFor(topicId).copyWith(
        videoFrames: false,
        references: [...draft.references, ...added],
      );
      return null;
    } finally {
      _work.remove(topicId);
      if (!_disposed) notifyListeners();
    }
  }

  bool showsFrames(String? topicId) {
    final caps = model?.capabilities;
    return mode == MediaMode.video &&
        caps != null &&
        caps.frameRoles.isNotEmpty &&
        (caps.requiresFirstFrame || draftFor(topicId).videoFrames);
  }

  bool addsImagesAsFrames(String? topicId) =>
      mode == MediaMode.video &&
      (model?.capabilities.usesReferences != true || showsFrames(topicId));

  MediaReferenceRole? nextImageFrame(String? topicId) {
    if (!addsImagesAsFrames(topicId)) return null;
    final caps = model?.capabilities;
    if (caps != null &&
        caps.usesReferences &&
        caps.frameRoles.contains(MediaReferenceRole.lastFrame) &&
        frame(topicId, MediaReferenceRole.firstFrame) != null &&
        frame(topicId, MediaReferenceRole.lastFrame) == null) {
      return MediaReferenceRole.lastFrame;
    }
    return MediaReferenceRole.firstFrame;
  }

  MediaReference? frame(String? topicId, MediaReferenceRole role) =>
      draftFor(topicId).references.where((ref) => ref.role == role).firstOrNull;

  void showFrames(String? topicId, bool value) {
    _drafts[topicId] = draftFor(topicId).copyWith(videoFrames: value);
    notifyListeners();
  }

  void setFrame(String? topicId, MediaReferenceRole role, String? path) {
    final draft = draftFor(topicId);
    _drafts[topicId] = draft.copyWith(
      videoFrames: true,
      references: [
        for (final ref in draft.references)
          if (ref.role != role) ref,
        if (path != null) MediaReference(path, role: role),
      ],
    );
    notifyListeners();
  }

  List<MediaReference> _effectiveReferences(
    String? topicId,
    MediaCapabilities caps,
  ) => [
    if (caps.usesReferenceImages && !showsFrames(topicId))
      ...imageReferences(topicId),
    if (mode == MediaMode.video &&
        caps.videoReferences != null &&
        !showsFrames(topicId))
      ...videoReferences(topicId),
    if (mode == MediaMode.video && showsFrames(topicId))
      for (final role in caps.frameRoles)
        if (frame(topicId, role) case final value?) value,
    for (final option in caps.platformOptions)
      if (option.type == MediaParameterType.image)
        if (platformImage(topicId, option.key) case final path?)
          MediaReference(
            path,
            role: MediaReferenceRole.platform,
            parameterKey: option.key,
          ),
  ];

  bool canSubmit(String? topicId) {
    final selected = model;
    final caps = selected?.capabilities;
    final options = parameters;
    final extra = extraParameters;
    if (selected == null ||
        caps == null ||
        submitting(topicId) ||
        videoReferenceError(topicId) != null ||
        _deletingTopics.contains(topicId) ||
        ratiosFor(topicId).isEmpty ||
        extra == null ||
        (options['size'] == 'custom' &&
            caps.sizes.contains('custom') &&
            customImageSizeFor(topicId) == null) ||
        (caps.supportsSeed &&
            options['seed'] != null &&
            int.tryParse(options['seed'].toString()) == null)) {
      return false;
    }
    final defaults = MediaAdapterResolver.overrides(
      selected.provider,
      selected.spec.id,
    ).extra;
    if (platformOptionsFor(topicId).any(
      (field) =>
          field.type != MediaParameterType.image &&
          (!field.acceptsDraft(options[field.storageKey]) ||
              field.required &&
                  !field.readOnly &&
                  !field.constant &&
                  options[field.storageKey] == null &&
                  field.defaultValue == null &&
                  defaults[field.key] == null &&
                  extra[field.key] == null),
    )) {
      return false;
    }
    if (caps.platformOptions.any(
      (field) =>
          field.type == MediaParameterType.image &&
          field.required &&
          platformImage(topicId, field.key) == null &&
          extra[field.key] is! String &&
          defaults[field.key] is! String,
    )) {
      return false;
    }
    final refs = _effectiveReferences(
      topicId,
      caps,
    ).where((ref) => ref.role != MediaReferenceRole.platform && !ref.isVideo);
    final inputs = _currentFalInputs(selected);
    if (inputs != null) {
      final n = inputs['num_images'];
      if (inputs.containsKey('num_images') &&
          (n is! int || n < 1 || n > MediaGenerationRunner.maxCount)) {
        return false;
      }
      if (FalMediaAdapter.requestLimit(caps, refs.length, inputs) < 1) {
        return false;
      }
      if (FalMediaAdapter.transparentEdit(selected.spec.upstreamId, inputs) &&
          (refs.length != 1 ||
              inputs['output_format'] != null &&
                  inputs['output_format'] != 'png')) {
        return false;
      }
      if (caps.alternativePrompt case final alternative?) {
        var shots = inputs[alternative];
        if (shots is String) {
          try {
            shots = jsonDecode(shots);
          } on FormatException {
            return false;
          }
        }
        final primary = inputs['prompt'] ?? draftFor(topicId).prompt;
        if (!caps.validPromptAlternatives(primary, shots)) {
          return false;
        }
      }
    }
    if (mode == MediaMode.image ||
        caps.usesReferenceImages && !showsFrames(topicId)) {
      if (layersFor(topicId) != null && refs.length != 1) return false;
      final limits = caps.referenceLimits(parameters);
      return refs.length >= limits.min && refs.length <= limits.max;
    }
    if (!showsFrames(topicId)) return !caps.requiresFirstFrame;
    return refs.any((ref) => ref.role == MediaReferenceRole.firstFrame) &&
        (!caps.requiresLastFrame ||
            refs.any((ref) => ref.role == MediaReferenceRole.lastFrame));
  }

  CreationReferenceResult addReferencePaths(
    String? topicId,
    List<String> paths, {
    MediaReferenceRole? frameRole,
  }) {
    if (paths.isEmpty) return CreationReferenceResult.empty;
    final caps = model?.capabilities;
    if (caps == null) return CreationReferenceResult.unsupported;
    final role = frameRole ?? nextImageFrame(topicId);
    if (mode == MediaMode.video && role != null) {
      if (!caps.frameRoles.contains(role)) {
        return CreationReferenceResult.unsupported;
      }
      final current = frame(topicId, role);
      if (showsFrames(topicId) &&
          current != null &&
          SandboxPathResolver.dedupeKey(current.path) ==
              SandboxPathResolver.dedupeKey(paths.first)) {
        return CreationReferenceResult.alreadyAdded;
      }
      setFrame(topicId, role, paths.first);
      return CreationReferenceResult.added;
    }
    final limit = referenceLimitFor(topicId);
    if (limit == 0) return CreationReferenceResult.unsupported;
    final existing = imageReferences(topicId);
    final seen = existing
        .map((ref) => SandboxPathResolver.dedupeKey(ref.path))
        .toSet();
    final unique = paths
        .where((path) => seen.add(SandboxPathResolver.dedupeKey(path)))
        .toList();
    if (unique.isEmpty) return CreationReferenceResult.alreadyAdded;
    final available = (limit - existing.length).clamp(0, limit);
    if (available > 0) {
      setReferences(topicId, [
        ...existing,
        ...unique.take(available).map(MediaReference.new),
      ]);
    }
    return unique.length > available
        ? CreationReferenceResult.limitReached
        : CreationReferenceResult.added;
  }

  void suggestPrompt(String? topicId, String prompt) {
    updatePrompt(topicId, prompt);
    notifyListeners();
  }

  void updatePrompt(String? topicId, String value) {
    _drafts[topicId] = draftFor(topicId).copyWith(prompt: value);
  }

  /// An undo is available when reuse displaced inputs in the target draft.
  ({int skippedReferences, bool Function()? undo}) reuseImageSettings(
    String? topicId,
    String batchId,
  ) {
    final source = batch(batchId);
    if (source == null || source.mode != MediaMode.image) {
      throw StateError('Image generation is unavailable');
    }
    final request = MediaRequest.fromBatch(source);
    final previousDraft = draftFor(topicId);
    final previousMode = _mode;
    final previousModeToken = _modeReuseToken;
    final previousImageOptions = _options[MediaMode.image];
    final modeToken = Object();
    _modeReuseToken = modeToken;
    _mode = MediaMode.image;
    final selected = model;
    final references = <MediaReference>[];
    final platformImages = <(String, String), String>{};
    for (final ref in request.references) {
      if (ref.unavailable || !SandboxPathResolver.localFileExists(ref.path)) {
        continue;
      }
      if (ref.role == MediaReferenceRole.image) {
        references.add(ref);
      } else if (ref.role == MediaReferenceRole.platform &&
          selected != null &&
          selected.capabilities.platformOptions.any(
            (field) =>
                field.type == MediaParameterType.image &&
                field.key == ref.parameterKey,
          )) {
        platformImages[(selected.key, ref.parameterKey!)] = ref.path;
      }
    }
    final reusedDraft = const CreationDraft().copyWith(
      prompt: request.prompt,
      layers: switch (request.parameters['layers']) {
        final String count when selected?.capabilities.supportsLayers == true =>
          count,
        _ => null,
      },
      references: references,
      platformImages: platformImages,
    );
    _drafts[topicId] = reusedDraft;
    final caps = selected?.capabilities;
    final resolution =
        caps != null && caps.resolutions.contains(request.resolution)
        ? request.resolution
        : resolutionFor(topicId);
    final ratios = caps?.ratiosFor(resolution);
    final ratio = ratios == null || ratios.contains(request.aspectRatio)
        ? request.aspectRatio
        : ratios.firstOrNull ?? 'auto';
    _updateOptions(
      ratio: ratio,
      resolution: resolution,
      count: request.count.clamp(1, MediaGenerationRunner.maxCount),
      parameters: {
        ..._currentOptions.parameters,
        if (selected != null)
          selected.key: _reusedImageParameters(
            request,
            selected,
            ratio,
            editing: references.isNotEmpty,
            sameModel:
                selected.provider.id == source.providerId &&
                selected.spec.id == source.modelId,
          ),
      },
    );
    final reusedOptions = _options[MediaMode.image];
    final historyVersion = runner.repository.replacementVersion;
    bool undo() {
      if (_disposed ||
          submitting(topicId) ||
          _deletingTopics.contains(topicId) ||
          runner.repository.replacementVersion != historyVersion ||
          !identical(_drafts[topicId], reusedDraft)) {
        return false;
      }
      _drafts[topicId] = _relinkDraftImages(previousDraft);
      // A manual mode switch or a newer reuse owns the current mode.
      if (identical(_modeReuseToken, modeToken)) {
        _mode = previousMode;
        _modeReuseToken = previousModeToken;
      }
      // Other topics share these options and may have changed them since reuse.
      if (_options[MediaMode.image] == reusedOptions) {
        if (previousImageOptions == null) {
          _options.remove(MediaMode.image);
        } else {
          _options[MediaMode.image] = previousImageOptions;
        }
        _persistOptions();
      }
      notifyListeners();
      return true;
    }

    return (
      skippedReferences:
          request.references.length - references.length - platformImages.length,
      undo: previousDraft.hasInputs ? undo : null,
    );
  }

  CreationDraft _relinkDraftImages(CreationDraft draft) {
    final changedPaths = <String, String?>{};
    for (final path in {
      for (final ref in draft.references) ref.path,
      ...draft.platformImages.values,
    }) {
      final itemId = KelivoFileUri.generationImageItemId(path);
      if (itemId != null && _itemsLoaded) {
        final currentPath = item(itemId)?.path;
        if (currentPath != path) changedPaths[path] = currentPath;
      } else if (KelivoFileUri.isGenerationReferenceSnapshot(path) &&
          !SandboxPathResolver.localFileExists(path)) {
        changedPaths[path] = null;
      }
    }
    return draft.relinkImages(changedPaths);
  }

  static Map<String, dynamic> _reusedImageParameters(
    MediaRequest request,
    MediaModelChoice choice,
    String ratio, {
    required bool editing,
    required bool sameModel,
  }) {
    final previous = request.parameters;
    final caps = choice.capabilities;
    final extra = sameModel && previous['extra'] is Map<String, dynamic>
        ? previous['extra'] as Map<String, dynamic>
        : null;
    final formats = resolveImageFormats(
      choice,
      previous,
      hasReferences: editing,
      extra: extra,
    );
    final size = previous['size'];
    final sizes = caps.sizesForRatio(ratio);
    final customSize = sizes.contains('custom') && !sizes.contains(size)
        ? OpenAiImagesAdapter.customDimensions(
            size,
            flexible: caps.flexibleImageSize,
            gif: formats.output == 'gif',
          )
        : null;
    final options = <String, dynamic>{
      if (customSize != null) ...{
        'size': 'custom',
        'customSize': customSize,
      } else if (size != 'custom' && sizes.contains(size))
        'size': size,
      if (caps.qualities.contains(previous['quality']))
        'quality': previous['quality'],
      if (formats.selected case final format?) 'format': format,
      if (caps.supportsTransparent && previous['background'] is String)
        'background': previous['background'],
      if (caps.supportsSeed && previous['seed'] is int)
        'seed': previous['seed'],
      if (caps.supportsNegativePrompt && request.negativePrompt != null)
        'negativePrompt': request.negativePrompt,
      if (extra != null && extra.isNotEmpty) 'extra': jsonEncode(extra),
    };
    for (final field in caps.platformOptions) {
      final value = previous[field.storageKey];
      if (value == null ||
          field.type == MediaParameterType.image ||
          field.readOnly ||
          field.constant ||
          field.outputFormats.isNotEmpty &&
              !field.outputFormats.contains(formats.output)) {
        continue;
      }
      final draft = switch (field.type) {
        MediaParameterType.array ||
        MediaParameterType.object ||
        MediaParameterType.json => jsonEncode(value),
        _ => value,
      };
      if (field.acceptsDraft(draft)) options[field.storageKey] = draft;
    }
    return options;
  }

  List<String> enhancementReferencePaths(String? topicId) {
    final caps = model?.capabilities;
    if (caps == null) return const [];
    return {
      for (final reference in _effectiveReferences(topicId, caps))
        if (!reference.isVideo) reference.path,
    }.toList();
  }

  void setReferences(String? topicId, List<MediaReference> references) {
    final draft = draftFor(topicId);
    _drafts[topicId] = draft.copyWith(
      references: [
        for (final ref in draft.references)
          if (ref.role != MediaReferenceRole.image) ref,
        ...references,
      ],
    );
    notifyListeners();
  }

  Future<String?> submit(String? topicId) async {
    if (!canSubmit(topicId)) return null;
    final choice = model;
    final draft = draftFor(topicId);
    if (choice == null) return null;
    final caps = choice.capabilities;
    final text = draft.prompt.trim();
    final layers = layersFor(topicId);
    if (text.isEmpty && caps.requiresPrompt && layers == null) return null;
    final prompt = text.isEmpty ? choice.spec.displayName : text;
    final options = parameters;
    final ratio = ratioFor(topicId);
    final sizes = imageSizesFor(choice, ratio);
    final request = MediaRequest(
      modelId: choice.spec.id,
      mode: mode,
      prompt: caps.acceptsPrompt ? text : prompt,
      negativePrompt:
          caps.supportsNegativePrompt &&
              options['negativePrompt'] is String &&
              (options['negativePrompt'] as String).trim().isNotEmpty
          ? (options['negativePrompt'] as String).trim()
          : null,
      count: layers == null ? count : 1,
      aspectRatio: ratio,
      durationSec: durationFor(topicId),
      resolution: resolutionFor(topicId),
      references: _effectiveReferences(topicId, caps),
      parameters: {
        if (sizes.contains(options['size']))
          'size': options['size'] == 'custom'
              ? customImageSizeFor(topicId)
              : options['size'],
        if (caps.qualities.contains(options['quality']))
          'quality': options['quality'],
        if (layers != null) ...{
          'layers': layers,
          'format': 'png',
        } else ...{
          if (_formatsFor(topicId).selected case final format?)
            'format': format,
          if (caps.supportsTransparent && options['background'] is String)
            'background': options['background'],
        },
        if (caps.supportsSeed && options['seed'] != null)
          'seed': int.parse(options['seed'].toString()),
        for (final field in platformOptionsFor(topicId))
          if (!field.readOnly &&
              field.type != MediaParameterType.image &&
              options[field.storageKey] != null)
            field.storageKey: field.parseDraft(options[field.storageKey]),
        if (extraParameters case final extra? when extra.isNotEmpty)
          'extra': extra,
      },
    );
    final id = topicId ?? const Uuid().v4();
    final now = DateTime.now();
    final titleSource = _titleModel();
    final promptTitle = prompt.characters.take(20).toString();
    final naming = topicId == null && text.isNotEmpty && titleSource != null;
    if (naming) _namingTopics.add(id);
    _work.add(topicId);
    notifyListeners();
    try {
      final ticket = await runner.enqueue(
        provider: choice.provider,
        request: request,
        topicId: id,
        canEnqueue: () => !_deletingTopics.contains(id),
        newTopic: topicId == null
            ? GenerationTopicRowsCompanion.insert(
                id: id,
                title: promptTitle,
                titleSource: naming
                    ? GenerationTitleSource.auto
                    : GenerationTitleSource.prompt,
                createdAt: now,
                updatedAt: now,
              )
            : null,
      );
      if (identical(_drafts[topicId], draft)) {
        _drafts.remove(topicId);
        final sent = request.references.toSet();
        final retained = draft.references
            .where((ref) => !sent.contains(ref))
            .toList();
        if (retained.isNotEmpty) {
          _drafts[id] = CreationDraft(
            references: retained,
            videoFrames: draft.videoFrames,
          );
        }
      }
      _submitted(id, ticket);
      if (naming) {
        unawaited(_nameTopic(id, prompt, promptTitle, titleSource));
      }
      return id;
    } catch (_) {
      _namingTopics.remove(id);
      rethrow;
    } finally {
      _work.remove(topicId);
      if (!_disposed) notifyListeners();
    }
  }

  ({ProviderConfig config, String model})? _titleModel() {
    final provider = settings.titleModelProvider;
    final id = settings.titleModelId;
    if (provider == null || id == null || !autoTitle) {
      return null;
    }
    final config = settings.getProviderConfig(provider);
    return config.enabled &&
            config.enabledModels.contains(id) &&
            ModelSpecResolver.instance.spec(config, id).type == ModelType.chat
        ? (config: config, model: id)
        : null;
  }

  Future<void> _nameTopic(
    String id,
    String prompt,
    String fallback,
    ({ProviderConfig config, String model}) source,
  ) async {
    final version = runner.repository.replacementVersion;
    var title = fallback;
    var origin = GenerationTitleSource.prompt;
    try {
      final result = await ChatApiService.generateText(
        attribution: const UsageAttribution(UsagePurpose.media),
        config: source.config,
        modelId: source.model,
        prompt:
            'Give this creation request a short title in the language of the request. Return only the title.\n\n$prompt',
        skipImageParsing: true,
      ).timeout(const Duration(seconds: 40));
      final candidate = result.trim().split('\n').first.trim();
      if (candidate.isNotEmpty) {
        origin = GenerationTitleSource.auto;
        title = candidate.characters.take(40).toString();
      }
    } catch (_) {
      // The creation remains usable under the prompt-derived title.
    }
    if (_disposed) return;
    try {
      await AttachmentFileLock.synchronized(() async {
        if (runner.repository.canWrite &&
            runner.repository.replacementVersion == version) {
          await runner.repository.finishAutoTitle(id, title, origin);
        }
      });
    } catch (error, stack) {
      _storageError(error, stack);
    } finally {
      _namingTopics.remove(id);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> renameTopic(String id, String name) async {
    final title = name.trim();
    if (title.isEmpty) return;
    await AttachmentFileLock.synchronized(
      () => runner.repository.renameTopic(
        id,
        title,
        GenerationTitleSource.manual,
      ),
    );
  }

  Future<void> deleteTopic(String id) async {
    if (!_deletingTopics.add(id)) return;
    try {
      final batches = await AttachmentFileLock.synchronized(
        () => runner.repository.batchesForTopic(id),
      );
      for (final batch in batches) {
        await runner.cancel(batch);
      }
      await AttachmentFileLock.synchronized(() async {
        await runner.files.deleteBatchesAndRecords(
          await runner.repository.batchesForTopic(id),
          () => runner.repository.deleteTopic(id),
        );
      });
      _drafts.remove(id);
      _lastSubmissionByTopic.remove(id);
    } finally {
      _deletingTopics.remove(id);
    }
  }

  Future<void> deleteItem(GenerationItemRow item) =>
      AttachmentFileLock.synchronized(() async {
        await runner.files.deleteItemAndRecord(
          item,
          () => runner.repository.deleteItem(item.id),
        );
      });

  Future<void> setFavorite(String itemId, bool value) =>
      AttachmentFileLock.synchronized(
        () => runner.repository.setFavorite(itemId, value),
      );

  Future<void> deleteBatch(GenerationBatchRow batch) async {
    if (_deletingTopics.contains(batch.topicId) ||
        !_deletingBatches.add(batch.id)) {
      return;
    }
    try {
      // A retry may already be writing its queued state under the file lock.
      // Let it finish registration before cancelling the corresponding job.
      await AttachmentFileLock.synchronized(() async {});
      await runner.cancel(batch.id);
      await AttachmentFileLock.synchronized(() async {
        await runner.files.deleteBatchesAndRecords([
          batch.id,
        ], () => runner.repository.deleteBatch(batch.id));
      });
    } finally {
      _deletingBatches.remove(batch.id);
    }
  }

  Future<MediaGenerationTicket?> repeat(
    GenerationBatchRow row, {
    List<String> videoLinks = const [],
  }) async {
    final topicId = row.topicId;
    if (topicId == null ||
        row.status.isActive ||
        _deletingTopics.contains(topicId) ||
        _deletingBatches.contains(row.id) ||
        !_repeatingBatches.add(row.id)) {
      return null;
    }
    try {
      final current = await runner.repository.batch(row.id);
      if (current == null ||
          _deletingBatches.contains(row.id) ||
          _deletingTopics.contains(topicId)) {
        return null;
      }
      final ticket = await runner.enqueue(
        provider: settings.getProviderConfig(row.providerId),
        request: MediaRequest.fromBatch(current, videoLinks: videoLinks),
        topicId: topicId,
        source: current.source == GenerationSource.edit
            ? GenerationSource.edit
            : GenerationSource.workbench,
        parentItemId: current.parentItemId,
        applyModelExtra: false,
        canEnqueue: () =>
            !_deletingTopics.contains(topicId) &&
            !_deletingBatches.contains(row.id),
      );
      _submitted(topicId, ticket);
      return ticket;
    } finally {
      _repeatingBatches.remove(row.id);
    }
  }

  MediaModelChoice? editingModel(GenerationItemRow item) {
    if (item.mode != MediaMode.image || batch(item.batchId)?.topicId == null) {
      return null;
    }
    final choices = modelsFor(MediaMode.image).where(
      (choice) =>
          choice.capabilities.maxReferences > 0 &&
          !choice.capabilities.platformOptions.any((field) => field.required),
    );
    final current = _options[MediaMode.image]?.model;
    final original = batch(item.batchId);
    return choices.where((choice) => choice.key == current).firstOrNull ??
        choices
            .where(
              (choice) =>
                  choice.provider.id == original?.providerId &&
                  choice.spec.id == original?.modelId,
            )
            .firstOrNull ??
        choices.firstOrNull;
  }

  Future<MediaGenerationTicket?> editItem(
    GenerationItemRow item,
    MediaModelChoice choice, {
    required String prompt,
    required String ratio,
  }) async {
    final topicId = batch(item.batchId)?.topicId;
    if (topicId == null ||
        _deletingTopics.contains(topicId) ||
        _deletingBatches.contains(item.batchId) ||
        prompt.trim().isEmpty) {
      return null;
    }
    final ticket = await runner.enqueue(
      provider: settings.getProviderConfig(choice.provider.id),
      request: MediaRequest(
        modelId: choice.spec.id,
        mode: MediaMode.image,
        prompt: prompt.trim(),
        aspectRatio: ratio,
        references: [MediaReference(item.path)],
      ),
      topicId: topicId,
      source: GenerationSource.edit,
      parentItemId: item.id,
      canEnqueue: () =>
          !_deletingTopics.contains(topicId) &&
          !_deletingBatches.contains(item.batchId),
    );
    _submitted(topicId, ticket);
    return ticket;
  }

  Future<void> retry(
    GenerationBatchRow batch, {
    List<String> videoLinks = const [],
  }) async {
    if (_deletingTopics.contains(batch.topicId) ||
        _deletingBatches.contains(batch.id)) {
      return;
    }
    await runner.retry(
      batch.id,
      settings.getProviderConfig(batch.providerId),
      videoLinks: videoLinks,
      canRetry: () =>
          !_deletingTopics.contains(batch.topicId) &&
          !_deletingBatches.contains(batch.id),
    );
  }

  GenerationBatchRow? batch(String id) => _batchesById[id];

  String batchModelName(GenerationBatchRow batch) => ModelSpecResolver.instance
      .spec(settings.getProviderConfig(batch.providerId), batch.modelId)
      .displayName;

  void _settingsChanged() {
    _choices.clear();
    notifyListeners();
  }

  void _updateOptions({
    String? modelKey,
    String? ratio,
    int? count,
    int? duration,
    String? resolution,
    Map<String, Map<String, dynamic>>? parameters,
  }) {
    final previous = _currentOptions;
    final choice = model;
    final key = modelKey ?? choice?.key;
    // Exact dimensions also take precedence when restoring settings from history.
    final nextRatio = parameters?[key]?['size'] == 'custom'
        ? 'auto'
        : ratio ?? previous.ratio;
    var nextParameters = parameters ?? previous.parameters;
    // The ratio is shared across models, but each model remembers its own size.
    if (choice != null &&
        (key != previous.model || nextRatio != previous.ratio)) {
      final options = nextParameters[choice.key];
      final preset = choice.capabilities.imageSizePresets[options?['size']];
      if (options != null &&
          (preset != null && !preset.containsKey(ratio ?? ratioFor(null)) ||
              options['size'] == 'custom' && nextRatio != 'auto')) {
        nextParameters = {
          ...nextParameters,
          choice.key: {...options}..remove('size'),
        };
      }
    }
    _options[_mode] = (
      model: key,
      ratio: nextRatio,
      count: count ?? previous.count,
      duration: duration ?? previous.duration,
      resolution: resolution ?? previous.resolution,
      parameters: nextParameters,
    );
    notifyListeners();
    _persistOptions();
  }

  void _persistOptions() {
    unawaited(
      preferences
          .setString(
            BusinessKeyRegistry.creationComposerKey,
            jsonEncode({
              for (final entry in _options.entries)
                entry.key.name: {
                  'model': entry.value.model,
                  'ratio': entry.value.ratio,
                  'count': entry.value.count,
                  'duration': entry.value.duration,
                  'resolution': entry.value.resolution,
                  if (entry.value.parameters.isNotEmpty)
                    'parameters': entry.value.parameters,
                },
            }),
          )
          .then<void>((_) {}, onError: _storageError),
    );
  }

  Map<MediaMode, _ComposerOptions> _readOptions() {
    final raw = preferences.getString(BusinessKeyRegistry.creationComposerKey);
    if (raw == null) return {};
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return {};
      return {
        for (final mode in MediaMode.values)
          if (data[mode.name] case final Map value)
            mode: (
              model: value['model'] is String ? value['model'] as String : null,
              ratio: value['ratio'] is String
                  ? value['ratio'] as String
                  : 'auto',
              count: value['count'] is int
                  ? (value['count'] as int).clamp(
                      1,
                      MediaGenerationRunner.maxCount,
                    )
                  : 1,
              duration: value['duration'] is int
                  ? value['duration'] as int
                  : null,
              resolution: value['resolution'] is String
                  ? value['resolution'] as String
                  : null,
              parameters: {
                if (value['parameters'] case final Map<String, dynamic> sets)
                  for (final entry in sets.entries)
                    if (entry.value case final Map<String, dynamic> values)
                      entry.key: values,
              },
            ),
      };
    } on FormatException {
      return {};
    }
  }

  static void _storageError(Object error, StackTrace stack) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'creation history',
        ),
      );

  @override
  void dispose() {
    _disposed = true;
    settings.removeListener(_settingsChanged);
    ModelListMetadataCache.instance.removeListener(_settingsChanged);
    unawaited(_topicsSubscription.cancel());
    unawaited(_batchesSubscription.cancel());
    unawaited(_itemsSubscription.cancel());
    super.dispose();
  }
}
