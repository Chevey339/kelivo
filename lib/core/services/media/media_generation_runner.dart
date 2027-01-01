import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart' show CancelToken;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../../utils/kelivo_file_uri.dart';
import '../../database/app_database.dart';
import '../../database/media_repository.dart';
import '../../models/media_creation.dart';
import '../../models/usage_event.dart';
import '../../models/media_pricing.dart';
import '../../utils/model_cost.dart' show ModelCost;
import '../usage/usage_recorder.dart';
import '../model_catalog/model_catalog_service.dart';
import 'media_usage_meter.dart';
import 'media_generation_cost.dart';
import '../../models/creation_response_note.dart';
import '../../providers/settings_provider.dart';
import '../api/chat_api_helpers.dart';
import '../auth/provider_oauth_service.dart';
import '../mobile_background.dart';
import '../network/provider_http_client.dart';
import '../network/media_http_log.dart';
import '../network/request_logger.dart';
import '../storage/attachment_file_lock.dart';
import 'media_adapter.dart';
import 'fal_model_discovery.dart';
import 'fal_batch_state.dart';
import 'adapters/fal_media.dart';
import 'adapters/openai_images.dart';
import 'media_adapter_resolver.dart';
import 'media_file_store.dart';
import 'chat_image_options.dart';
import 'media_request.dart';
import 'tokendance_media_protocol.dart';

class MediaGenerationTicket {
  const MediaGenerationTicket._(this._job);

  final _MediaJob _job;
  String get batchId => _job.id;
  Future<GenerationStatus> get completed => _job.result.future;
  String? get revisedPrompt => _job.revisedPrompt;
}

typedef MediaRunProgress = ({double? fraction, String? preview});
typedef MediaHttpClientFactory =
    http.Client Function(ProviderConfig, CancelToken);

class MediaGenerationRunner extends ChangeNotifier {
  MediaGenerationRunner({
    required this.repository,
    required this.files,
    this.resolver = const MediaAdapterResolver(),
    this._clientFactory,
    this.assistantForConversation,
    Future<void> Function(Duration)? delay,
    MobileBackgroundCoordinator? background,
  }) : _delay = delay ?? Future<void>.delayed,
       _background = background ?? MobileBackgroundCoordinator.instance;

  final MediaRepository repository;
  final String? Function(String)? assistantForConversation;
  final MediaFileStore files;
  final MediaAdapterResolver resolver;
  final MediaHttpClientFactory? _clientFactory;
  final Future<void> Function(Duration) _delay;
  final MobileBackgroundCoordinator _background;
  final _queued = <_MediaJob>[];
  final _active = <String, _MediaJob>{};
  final _progress = <String, MediaRunProgress>{};
  final _retrying = <String>{};
  final _mediaOutputsSaved = StreamController<String>.broadcast();

  /// One provider notification per completed batch that saved new output.
  Stream<String> get mediaOutputsSaved => _mediaOutputsSaved.stream;
  bool _disposed = false;
  bool _closing = false;
  Future<void>? _shutdownTask;

  static const maxActive = 4;
  static const maxActivePerProvider = 2;
  static const maxCount = 16;
  static const _uuid = Uuid();
  UsageAttribution _attribution(String? conversationId, String? messageId) =>
      UsageAttribution(
        UsagePurpose.media,
        conversationId: conversationId,
        messageId: messageId,
        assistantId: conversationId == null
            ? null
            : assistantForConversation?.call(conversationId),
      );
  late final Future<void> initialized = _initialize();

  Future<void> _initialize() async {
    final interrupted = await repository.markInterrupted();
    for (final id in interrupted) {
      if (!KelivoFileUri.isGenerationId(id)) continue;
      try {
        final batch = await repository.batch(id);
        final items = await repository.itemsForBatch(id);
        await files.discardInterruptedWrites(id, {
          for (final item in items) ...[item.path, ?item.thumbnailPath],
          if (batch != null)
            ...MediaRepository.referencePaths(id, batch.referencesJson),
        });
      } on FileSystemException {
        // The interrupted row is retained; a later launch can retry cleanup.
      } on FormatException {
        // Never delete files when the set of stored references is unreadable.
      }
    }
  }

  Future<void> recoverBatchDeletions() => AttachmentFileLock.synchronized(
    () => files.recoverBatchDeletions(
      (id) async => await repository.batch(id) != null,
      repository.hasItem,
    ),
  );

  MediaRunProgress? progressFor(String id) => _progress[id];

  ({int first, int end, int next})? resultSlotsFor(String id) {
    final job = _active[id] ?? _queued.where((job) => job.id == id).firstOrNull;
    if (job == null) return null;
    return (
      first: job.firstOrdinal,
      end: job.endOrdinal,
      next: job.nextOrdinal,
    );
  }

  int queueAhead(String id) {
    final index = _queued.indexWhere((job) => job.id == id);
    return index < 0 ? 0 : index + _active.length;
  }

  http.Client _client(ProviderConfig provider, CancelToken token) =>
      _clientFactory?.call(provider, token) ??
      providerHttpClient(
        provider,
        cancelToken: token,
        timeout: MediaRequest.timeout,
        logMode: HttpLogMode.media,
      );

  MediaCapabilities? capabilities(
    ProviderConfig provider,
    MediaMode mode,
    String id,
  ) => resolver.capabilities(provider, mode, id);

  MediaCapabilities _validate(ProviderConfig provider, MediaRequest request) {
    final caps = capabilities(provider, request.mode, request.modelId);
    final referenceLimits = caps?.referenceLimits(request.parameters);
    final images = request.inputImages;
    final layers = request.parameters['layers'];
    final hasFrames =
        request.mode == MediaMode.video &&
        images.any((ref) => ref.role != MediaReferenceRole.image);
    if (caps == null ||
        !provider.enabled ||
        !provider.enabledModels.contains(request.modelId) ||
        (request.inputVideos.isNotEmpty &&
            (request.mode != MediaMode.video ||
                hasFrames ||
                caps.requiresFirstFrame ||
                caps.videoReferences == null ||
                caps.videoReferences!.validate(
                      request.inputVideos,
                      outputSeconds: request.durationSec,
                    ) !=
                    null)) ||
        request.count < 1 ||
        request.count > maxCount ||
        (layers != null &&
            (!caps.supportsLayers ||
                !caps.layerCounts.contains(layers) ||
                images.length != 1 ||
                request.count != 1)) ||
        (layers == null &&
            caps.requiresPrompt &&
            request.prompt.trim().isEmpty) ||
        !_validAspectRatio(request, caps) ||
        (!hasFrames &&
            (images.length > referenceLimits!.max ||
                images.length < referenceLimits.min)) ||
        (caps.maxCombinedInputsAndOutputs ?? 32) <=
            request.inputImages.length) {
      throw const MediaFailure(
        MediaFailureKind.parameters,
        'Invalid generation request',
      );
    }
    // A saved 8K batch may now point to a different model or protocol.
    if (request.mode == MediaMode.image &&
        request.parameters['size'] == '8K' &&
        !caps.sizes.contains('8K')) {
      throw const MediaFailure(
        MediaFailureKind.parameters,
        'This model does not support 8K output.',
      );
    }
    final platformImages = {
      for (final field in caps.platformOptions)
        if (field.type == MediaParameterType.image) field.key: field,
    };
    final suppliedImages = request.references
        .where((ref) => ref.role == MediaReferenceRole.platform)
        .map((ref) => ref.parameterKey)
        .toList();
    final modelExtra = MediaAdapterResolver.overrides(
      provider,
      request.modelId,
    ).extra;
    final requestExtra = request.parameters['extra'];
    if (suppliedImages.any((key) => !platformImages.containsKey(key)) ||
        suppliedImages.length != suppliedImages.toSet().length ||
        platformImages.values.any(
          (field) =>
              field.required &&
              !suppliedImages.contains(field.key) &&
              !(requestExtra is Map && requestExtra[field.key] is String) &&
              modelExtra[field.key] is! String,
        )) {
      throw const MediaFailure(
        MediaFailureKind.parameters,
        'Invalid platform image input',
      );
    }
    if (request.mode == MediaMode.video && !_validVideoRequest(request, caps)) {
      throw const MediaFailure(
        MediaFailureKind.parameters,
        'Invalid video settings or frame selection',
      );
    }
    return caps;
  }

  static bool _validAspectRatio(MediaRequest request, MediaCapabilities caps) {
    if (caps.ratiosFor(request.resolution).contains(request.aspectRatio)) {
      return true;
    }
    if (request.aspectRatio != 'auto') return false;
    // Exact pixels or a first frame can determine the shape independently.
    return switch (request.mode) {
      MediaMode.image =>
        caps.sizes.contains('custom') &&
            OpenAiImagesAdapter.customDimensions(
                  request.parameters['size'],
                  flexible: true,
                ) !=
                null,
      MediaMode.video =>
        caps.framesUseAutomaticRatio &&
            request.frame(MediaReferenceRole.firstFrame) != null,
    };
  }

  static bool _validVideoRequest(MediaRequest request, MediaCapabilities caps) {
    final roles = request.inputImages
        .map((reference) => reference.role)
        .toSet();
    final first = roles.contains(MediaReferenceRole.firstFrame);
    final last = roles.contains(MediaReferenceRole.lastFrame);
    return request.count == 1 &&
        (request.durationSec == null ||
            caps
                .durationsFor(hasLastFrame: last)
                .contains(request.durationSec)) &&
        (request.resolution == null ||
            caps
                .resolutionsFor(hasLastFrame: last)
                .contains(request.resolution)) &&
        (roles.contains(MediaReferenceRole.image)
            ? caps.usesReferenceImages &&
                  roles.length == 1 &&
                  !caps.requiresFirstFrame
            : roles.length == request.inputImages.length &&
                  roles.every(caps.frameRoles.contains) &&
                  (first || !caps.requiresFirstFrame && !last) &&
                  (last || !caps.requiresLastFrame));
  }

  Future<MediaGenerationTicket> enqueue({
    required ProviderConfig provider,
    required MediaRequest request,
    String? topicId,
    GenerationTopicRowsCompanion? newTopic,
    GenerationSource source = GenerationSource.workbench,
    String? parentItemId,
    String? conversationId,
    String? messageId,
    bool applyModelExtra = true,
    bool Function()? canEnqueue,
  }) async {
    await initialized;
    _requireOpen();
    if (applyModelExtra) {
      final extra = request.parameters['extra'];
      request = request.copyWith(
        parameters: {
          ...request.parameters,
          'extra': MediaAdapterResolver.overrides(
            provider,
            request.modelId,
          ).requestExtra(extra is Map<String, dynamic> ? extra : const {}),
        },
      );
    }
    final adapter = resolver.resolve(
      provider,
      request.mode,
      modelId: request.modelId,
    );
    if (adapter is FalMediaAdapter && request.mode == MediaMode.image) {
      final raw = request.parameters['extra'];
      final input = FalMediaAdapter.inputOptions(
        provider,
        request.modelId,
        request.parameters,
        raw is Map<String, dynamic> ? raw : const {},
        includeDefaults: false,
      );
      if (input.containsKey('num_images') &&
          (applyModelExtra || raw is Map && raw.containsKey('num_images'))) {
        final n = input['num_images'];
        if (n is! int || n < 1 || n > maxCount) {
          throw const MediaFailure(
            MediaFailureKind.parameters,
            'Invalid fal image count.',
          );
        }
        request = request.copyWith(count: n);
      }
    }
    final caps = _validate(provider, request);
    final id = _uuid.v4();
    final now = DateTime.now();
    return AttachmentFileLock.synchronized(() async {
      if (canEnqueue?.call() == false) {
        throw const MediaFailure(
          MediaFailureKind.parameters,
          'Creation is unavailable',
        );
      }
      try {
        final refs = await files.snapshotReferences(
          id,
          request.references,
          ownsImage: repository.ownsImage,
        );
        request = request.copyWith(references: refs);
        _requireOpen();
        if (canEnqueue?.call() == false) {
          throw const MediaFailure(
            MediaFailureKind.parameters,
            'Creation is unavailable',
          );
        }
        await repository.enqueue(
          GenerationBatchRowsCompanion.insert(
            id: id,
            topicId: Value(newTopic?.id.value ?? topicId),
            providerId: provider.id,
            modelId: request.modelId,
            mode: request.mode,
            prompt: request.prompt,
            negativePrompt: Value(request.negativePrompt),
            paramsJson: jsonEncode(request.storedParameters),
            referencesJson: jsonEncode([for (final ref in refs) ref.toJson()]),
            status: GenerationStatus.queued,
            source: source,
            parentItemId: Value(parentItemId),
            conversationId: Value(conversationId),
            messageId: Value(messageId),
            createdAt: now,
          ),
          topic: newTopic,
        );
      } catch (_) {
        await files.deleteBatch(id);
        rethrow;
      }
      final job = _MediaJob(
        id: id,
        provider: provider,
        request: request,
        capabilities: caps,
        attribution: _attribution(conversationId, messageId),
        replacementVersion: repository.replacementVersion,
      );
      _queued.add(job);
      _drain();
      return MediaGenerationTicket._(job);
    });
  }

  Future<MediaGenerationTicket?> retry(
    String id,
    ProviderConfig provider, {
    List<String> videoLinks = const [],
    bool Function()? canRetry,
  }) async {
    await initialized;
    _requireOpen();
    if (!_retrying.add(id)) return null;
    try {
      return await AttachmentFileLock.synchronized(() async {
        if (canRetry?.call() == false ||
            _active.containsKey(id) ||
            _queued.any((job) => job.id == id)) {
          return null;
        }
        final batch = await repository.batch(id);
        if (batch == null ||
            batch.providerId != provider.id ||
            !{
              GenerationStatus.failed,
              GenerationStatus.partial,
              GenerationStatus.interrupted,
              GenerationStatus.cancelled,
            }.contains(batch.status)) {
          return null;
        }
        final existing = await repository.itemsForBatch(id);
        final saved = MediaRequest.fromBatch(batch, videoLinks: videoLinks);
        final falState = FalBatchState.fromParameters(batch.paramsJson);
        var request = saved;
        if (existing.isEmpty &&
            batch.status == GenerationStatus.failed &&
            batch.mode == MediaMode.video &&
            TokenDanceMediaProtocol.isHost(
              Uri.tryParse(provider.baseUrl)?.host,
            ) &&
            _missingVideoRoute(batch.errorJson)) {
          final options = capabilities(provider, batch.mode, batch.modelId);
          if (options != null) request = saved.withCurrentVideoOptions(options);
        }
        final caps = falState?.pending == null
            ? _validate(provider, request)
            : capabilities(provider, request.mode, request.modelId);
        if (caps == null ||
            !provider.enabled ||
            !provider.enabledModels.contains(request.modelId)) {
          throw const MediaFailure(
            MediaFailureKind.parameters,
            'Restore the original provider to retry.',
          );
        }
        if (batch.source == GenerationSource.chat &&
            falState?.pending == null &&
            !canReplayImageToolRequest(request, caps)) {
          throw const MediaFailure(
            MediaFailureKind.parameters,
            'Restore the original image model settings to retry.',
          );
        }
        final firstOrdinal = existing.isEmpty ? 0 : existing.last.ordinal + 1;
        _requireOpen();
        final job = _MediaJob(
          id: id,
          provider: provider,
          request: request,
          capabilities: caps,
          attribution: _attribution(batch.conversationId, batch.messageId),
          replacementVersion: repository.replacementVersion,
          firstOrdinal: falState?.pending?.first ?? firstOrdinal,
          retainedCount: falState?.completed ?? existing.length,
          falState: falState,
          responseNotes: CreationResponseNote.decode(
            jsonDecode(batch.paramsJson)[CreationResponseNote.storageKey],
          ),
        );
        await repository.updateBatch(
          id,
          GenerationBatchRowsCompanion(
            status: const Value(GenerationStatus.queued),
            startedAt: const Value(null),
            finishedAt: const Value(null),
            errorJson: const Value(null),
            paramsJson: identical(request, saved)
                ? const Value.absent()
                : Value(job.encodeParameters()),
          ),
        );
        _queued.add(job);
        _drain();
        return MediaGenerationTicket._(job);
      });
    } finally {
      _retrying.remove(id);
    }
  }

  static bool _missingVideoRoute(String? raw) {
    if (raw == null) return false;
    try {
      final log = jsonDecode(raw);
      return switch (log) {
        {
          'statusCode': 404,
          'request': {
            'host': final String host,
            'method': 'POST',
            'route': final String route,
          },
        } =>
          TokenDanceMediaProtocol.isHost(host) && route.endsWith('/videos'),
        _ => false,
      };
    } on FormatException {
      return false;
    }
  }

  Future<void> cancel(String id) async {
    final queued = _queued.indexWhere((job) => job.id == id);
    if (queued != -1) {
      final job = _queued.removeAt(queued);
      job.token.cancel();
      await _finish(job, GenerationStatus.cancelled);
      return;
    }
    final active = _active[id];
    if (active == null) return;
    active.token.cancel();
    await active.result.future;
  }

  void _drain() {
    if (_closing) return;
    while (_active.length < maxActive) {
      final index = _queued.indexWhere(
        (job) =>
            _active.values
                .where((active) => active.provider.id == job.provider.id)
                .length <
            maxActivePerProvider,
      );
      if (index == -1) return;
      final job = _queued.removeAt(index);
      _active[job.id] = job;
      unawaited(_run(job));
    }
  }

  Future<void> _run(_MediaJob job) async {
    var saved = 0;
    MediaFailure? failure;
    try {
      final existing = await repository.itemsForBatch(job.id);
      saved = existing.length;
      final ordinals = existing.map((row) => row.ordinal).toSet();
      final remaining = job.remainingCount(saved);
      job.endOrdinal = job.firstOrdinal + remaining;
      await _updateActiveBatch(
        job,
        GenerationBatchRowsCompanion(
          status: const Value(GenerationStatus.running),
          startedAt: Value(DateTime.now()),
        ),
      );
      if (job.request.mode == MediaMode.video) {
        await _background.start(
          id: job.backgroundId,
          conversationId: '',
          title: job.provider.name,
          keepAliveOnly: true,
          cancel: () => cancel(job.id),
        );
        _background.update(
          job.backgroundId,
          phase: BackgroundTaskPhase.generating,
        );
      }
      final raw = _client(job.provider, job.token);
      try {
        final auth = ProviderOAuthService.instance.authenticatedClient(
          raw,
          job.provider,
          cancelToken: job.token,
        );
        final apiKey = job.provider.isOAuth
            ? ''
            : apiKeyForRequest(job.provider, job.request.modelId);
        var provider = job.provider;
        late final inputMegapixels = files.referenceMegapixels(
          job.request.inputImages,
        );
        var caps = job.capabilities;
        final modelId = job.request.modelId;
        var submissionValidated = false;
        Future<void> validateSubmission() async {
          if (submissionValidated) return;
          await files.validateReferences(job.request.references);
          if (provider.usesOfficialFalQueue) {
            final upstream = apiModelId(provider, modelId);
            final previous = provider.modelOverrides[modelId];
            if (FalModelDiscovery.needsSchema(provider, upstream, previous)) {
              final endpoint = await FalModelDiscovery(
                raw,
                apiKey: apiKey,
              ).endpoint(upstream);
              _checkCancelled(job);
              provider = provider.copyWith(
                modelOverrides: {
                  ...provider.modelOverrides,
                  modelId: {
                    if (previous is Map) ...Map<String, dynamic>.from(previous),
                    'falEndpoint': endpoint,
                  },
                },
              );
            }
          }
          caps = _validate(provider, job.request);
          submissionValidated = true;
        }

        final adapter = resolver.resolve(
          provider,
          job.request.mode,
          modelId: modelId,
        )!;
        final extra = job.request.parameters['extra'];
        final falOptions = adapter is FalMediaAdapter
            ? FalMediaAdapter.inputOptions(
                provider,
                modelId,
                job.request.parameters,
                extra is Map<String, dynamic> ? extra : const {},
                includeDefaults: false,
              )
            : null;
        var attempt = job.falState?.completed ?? job.request.count - remaining;
        // Older multi-file partial batches have no logical progress cursor.
        // Without its queue result we can neither recover the missing files nor infer which generations to repeat.
        if (job.falState == null &&
            falOptions != null &&
            saved > 0 &&
            (falOptions['max_images'] is int && falOptions['max_images'] > 1 ||
                falOptions['limit_generations'] == false ||
                falOptions['return_last_frame'] == true)) {
          throw const MediaFailure(
            MediaFailureKind.download,
            'This older multi-file batch has no saved fal result. Use Generate again to start a new batch.',
          );
        }
        while (attempt < job.request.count) {
          _checkCancelled(job);
          final pending = job.falState?.pending;
          if (pending == null) await validateSubmission();
          final recorder = UsageRecorder.instance;
          final meter = recorder.isAttached
              ? MediaUsageMeter(inputMegapixels: await inputMegapixels)
              : null;
          final started = DateTime.now();
          final context = MediaContext(
            meter: meter,
            provider: provider,
            client: auth,
            apiKey: apiKey,
            cancelToken: job.token,
            requestId: _uuid.v4(),
            delay: _delay,
            log: job.log,
          );
          final state = job.falState;
          if (state != null &&
              (adapter is! FalMediaAdapter ||
                  state.model != apiModelId(provider, modelId) ||
                  FalResultLocation.address(state.submission) !=
                      FalResultLocation.address(
                        context.endpoint(state.model),
                      ))) {
            throw const MediaFailure(
              MediaFailureKind.parameters,
              'Restore the original fal endpoint to retry this batch.',
            );
          }
          final references = job.request.inputImages.length;
          final requestCap = falOptions == null
              ? caps.outputLimit(
                  references,
                  format: caps.generationOnlyFormats.isEmpty
                      ? null
                      : OpenAiImagesAdapter.outputFormat(
                          context.body(job.request, {
                            'output_format': job.request.parameters['format'],
                            'background': job.request.parameters['background'],
                          }),
                        ),
                )
              : FalMediaAdapter.requestLimit(caps, references, falOptions);
          if (pending == null && requestCap < 1 ||
              pending != null && pending.count > job.request.count - attempt) {
            throw const MediaFailure(
              MediaFailureKind.parameters,
              'Invalid generation count for these inputs.',
            );
          }
          final count =
              pending?.count ??
              math.min(requestCap, job.request.count - attempt);
          final pendingFiles = pending?.files;
          if (pending != null &&
              pendingFiles != null &&
              ordinals
                      .where(
                        (i) =>
                            i >= pending.first &&
                            i < pending.first + pendingFiles,
                      )
                      .length ==
                  pendingFiles) {
            if (meter != null) {
              final outputs = existing.where(
                (item) =>
                    item.ordinal >= pending.first &&
                    item.ordinal < pending.first + pendingFiles,
              );
              if (outputs.isNotEmpty) {
                await _recordMediaUsage(
                  job,
                  provider,
                  _falUsageId(job.id, pending.location),
                  null,
                  outputs.last.createdAt,
                  meter.recovered(job.request, outputs),
                  UsageStatus.ok,
                  recovered: true,
                );
              }
            }
            attempt += math.min(count, pendingFiles);
            job.nextOrdinal = pending.first + pendingFiles;
            await _storeFalState(job, job.falState!.advance(attempt));
            continue;
          }
          final request = job.request.copyWith(
            count: count,
            parameters: falOptions?.containsKey('num_images') == true
                ? {
                    ...job.request.parameters,
                    'extra': {
                      if (extra is Map) ...Map<String, dynamic>.from(extra),
                      'num_images': count,
                    },
                  }
                : null,
          );
          late final MediaOutput output;
          try {
            output = switch ((pending, adapter)) {
              (final receipt?, FalMediaAdapter fal) => await fal.recover(
                context,
                request,
                receipt,
              ),
              (null, _) => await _requestWithRetry(
                job,
                adapter,
                context,
                request,
                completed: attempt,
              ),
              _ => throw const MediaFailure(
                MediaFailureKind.parameters,
                'Restore the original fal provider to retry.',
              ),
            };
          } catch (_) {
            if (pending == null &&
                job.falState?.pending == null &&
                meter != null &&
                meter.dispatched) {
              await _recordMediaUsage(
                job,
                provider,
                context.requestId,
                started,
                DateTime.now(),
                meter.failed(request),
                job.token.isCancelled
                    ? UsageStatus.cancelled
                    : UsageStatus.error,
              );
            }
            rethrow;
          }
          final completedAt = DateTime.now();
          final results = output.results;
          final savedItems = <int, GenerationItemRow>{};
          try {
            final first = pending?.first ?? job.nextOrdinal;
            if (output is FalCompletedOutput && pending?.files == null) {
              await _markFalDownload(
                job,
                output.location,
                completed: attempt,
                first: first,
                count: count,
                files: results.length,
                draftId: output.draftId,
              );
            } else {
              final key = first.toString();
              final removed = job.responseNotes.remove(key);
              if (output.note case final note?) job.responseNotes[key] = note;
              await _updateActiveBatch(
                job,
                GenerationBatchRowsCompanion(
                  status: const Value(GenerationStatus.downloading),
                  paramsJson: removed != null || output.note != null
                      ? Value(job.encodeParameters())
                      : const Value.absent(),
                ),
              );
              if (results.isEmpty) {
                throw const MediaFailure(
                  MediaFailureKind.invalidResponse,
                  'The model returned text without an image',
                );
              }
            }
            job.endOrdinal = math.max(job.endOrdinal, first + results.length);
            for (final (index, result) in results.indexed) {
              final ordinal = output is FalCompletedOutput
                  ? first + index
                  : job.nextOrdinal;
              if (ordinals.contains(ordinal)) {
                final row = existing
                    .where((item) => item.ordinal == ordinal)
                    .firstOrNull;
                if (row != null) savedItems[index] = row;
                continue;
              }
              try {
                _checkCancelled(job);
                savedItems[index] = await files.store(
                  batchId: job.id,
                  ordinal: ordinal,
                  mode: result.mode ?? request.mode,
                  result: result,
                  downloadClient: raw,
                  waitForDownloadRetry: (duration) async {
                    _checkCancelled(job);
                    await Future.any<void>([
                      _delay(duration),
                      job.token.whenCancel.then<void>((error) => throw error),
                    ]);
                  },
                  publish: (item) async {
                    _checkCancelled(job);
                    await repository.addItem(item);
                  },
                );
                job.revisedPrompt ??= result.revisedPrompt;
                saved++;
                ordinals.add(ordinal);
                while (ordinals.contains(job.nextOrdinal)) {
                  job.nextOrdinal++;
                }
              } catch (error) {
                _checkCancelled(job);
                final cause = classifyMediaFailure(error);
                failure = MediaFailure(
                  MediaFailureKind.download,
                  'Could not save a generation result',
                  statusCode: cause.statusCode,
                );
              }
            }
          } finally {
            if (meter != null) {
              final eventId = output is FalCompletedOutput
                  ? _falUsageId(job.id, output.location)
                  : context.requestId;
              await _recordMediaUsage(
                job,
                provider,
                eventId,
                pending == null ? started : null,
                completedAt,
                meter.finish(request, results, savedItems),
                results.isEmpty ? UsageStatus.error : UsageStatus.ok,
                recovered: pending != null,
              );
            }
          }
          if (output is FalCompletedOutput) {
            if (failure != null) throw failure;
            attempt += math.min(count, results.length);
            await _storeFalState(job, job.falState!.advance(attempt));
            if (results.length < count) {
              throw const MediaFailure(
                MediaFailureKind.invalidResponse,
                'Incomplete output',
              );
            }
          } else {
            // A failed download must not trigger another paid generation.
            attempt += caps.variableImageCount ? results.length : count;
          }
          if (attempt < job.request.count) {
            if (_progress[job.id] case (:final fraction, preview: String _)) {
              _progress[job.id] = (fraction: fraction, preview: null);
              if (!_disposed) notifyListeners();
            }
            await _updateActiveBatch(
              job,
              const GenerationBatchRowsCompanion(
                status: Value(GenerationStatus.running),
              ),
            );
          }
        }
      } finally {
        raw.close();
      }
      _checkCancelled(job);
      final success = saved >= job.request.count && failure == null;
      await _finish(
        job,
        success
            ? GenerationStatus.succeeded
            : saved > 0
            ? GenerationStatus.partial
            : GenerationStatus.failed,
        success
            ? null
            : failure ??
                  const MediaFailure(
                    MediaFailureKind.invalidResponse,
                    'Incomplete output',
                  ),
      );
    } catch (error) {
      final status = _closing || _background.wasInterrupted(job.backgroundId)
          ? GenerationStatus.interrupted
          : job.token.isCancelled
          ? GenerationStatus.cancelled
          : saved > 0
          ? GenerationStatus.partial
          : GenerationStatus.failed;
      failure = job.token.isCancelled ? null : classifyMediaFailure(error);
      await _finish(job, status, failure);
    } finally {
      if (job.remoteTask case MediaTaskAccepted(
        cancelUrl: final url?,
        :final cancelMethod,
        :final cancelHeaders,
      ) when job.token.isCancelled) {
        unawaited(
          _cancelRemote(job.provider, url, cancelMethod, cancelHeaders),
        );
      }
      // A polling deadline can leave a local request in flight. Abort it only
      // after deciding whether the user asked to cancel the provider task.
      if (job.remoteTask != null && failure?.kind == MediaFailureKind.network) {
        job.token.cancel();
      }
      _active.remove(job.id);
      _progress.remove(job.id);
      if (!_disposed) notifyListeners();
      _drain();
    }
  }

  static String _falUsageId(String batchId, FalResultLocation location) =>
      _uuid.v5(
        Namespace.url.value,
        '$batchId/${FalResultLocation.address(location.result)}',
      );

  Future<void> _recordMediaUsage(
    _MediaJob job,
    ProviderConfig provider,
    String eventId,
    DateTime? started,
    DateTime completedAt,
    MediaUsage facts,
    UsageStatus status, {
    bool recovered = false,
  }) async {
    final recorder = UsageRecorder.instance;
    if (!recorder.isAttached ||
        repository.replacementVersion != job.replacementVersion) {
      return;
    }
    // A statistics failure must not change the result of a paid generation.
    try {
      await ModelCatalogService.instance.ensureLoaded();
      if (repository.replacementVersion != job.replacementVersion ||
          !recorder.isAttached) {
        return;
      }
      ModelCost? priceOf(MediaUsage usage) => mediaGenerationCost(
        provider,
        job.request.modelId,
        usage,
        recorder.currency,
      );
      if (recovered) {
        if (await recorder.recoverMediaReceipt(eventId, facts, priceOf)) return;
        if (repository.replacementVersion != job.replacementVersion ||
            !recorder.isAttached) {
          return;
        }
      }
      final cost = priceOf(facts);
      recorder.record(
        UsageEvent(
          timestamp: completedAt,
          purpose: job.attribution.purpose,
          providerId: provider.id,
          modelId: job.request.modelId,
          assistantId: job.attribution.assistantId,
          conversationId: job.attribution.conversationId,
          messageId: job.attribution.messageId,
          usage: facts.tokenUsage,
          mediaRequestId: eventId,
          media: facts,
          status: status,
          durationMs: started == null
              ? null
              : completedAt.difference(started).inMilliseconds,
          costMicros: cost == null ? null : (cost.amount * 1000000).round(),
          currency: cost?.currency,
        ),
      );
      await recorder.flush();
    } catch (error) {
      debugPrint('[MediaGenerationRunner] Could not record usage: $error');
    }
  }

  Future<MediaOutput> _requestWithRetry(
    _MediaJob job,
    MediaAdapter adapter,
    MediaContext context,
    MediaRequest request, {
    required int completed,
  }) async {
    for (var retry = 0; ; retry++) {
      var accepted = false;
      try {
        _checkCancelled(job);
        MediaOutput? output;
        await for (final event in adapter.generate(context, request)) {
          if (event is MediaTaskAccepted) {
            job.remoteTask = event;
            accepted = true;
          }
          _checkCancelled(job);
          final previous = _progress[job.id];
          switch (event) {
            case MediaOutput(results: final values):
              context.meter?.observeOutput(values);
              output =
                  event is FalCompletedOutput ||
                      job.capabilities.variableImageCount ||
                      values.length <= request.count
                  ? event
                  : MediaOutput(
                      values.sublist(0, request.count),
                      note: event.note,
                    );
            case FalResultAvailable(:final location):
              await _markFalDownload(
                job,
                location,
                completed: completed,
                first: job.nextOrdinal,
                count: request.count,
              );
            case MediaTaskAccepted():
              break;
            case MediaProgress(:final fraction):
              _progress[job.id] = (
                fraction:
                    (completed + fraction.clamp(0, 1) * request.count) /
                    job.request.count,
                preview: previous?.preview,
              );
            case MediaPreview(:final base64):
              // This is a transient blurred preview, not the final artwork.
              if (base64.length > 8 * 1024 * 1024) continue;
              _progress[job.id] = (
                fraction: previous?.fraction,
                preview: base64,
              );
          }
          if (!_disposed) notifyListeners();
        }
        if (output == null || output.results.isEmpty && output.note == null) {
          throw const MediaFailure(
            MediaFailureKind.invalidResponse,
            'Provider returned no media',
          );
        }
        return output;
      } catch (error) {
        _checkCancelled(job);
        final failure = classifyMediaFailure(
          error,
          isSubmission: !accepted && job.log.isSubmission,
        );
        job.log.recordProviderFailure(failure);
        if (accepted || !failure.retryable) throw failure;
        if ((failure.kind == MediaFailureKind.network ||
                failure.statusCode == 502 ||
                failure.statusCode == 504 ||
                (failure.statusCode == 524 && job.log.isSubmission)) &&
            job.log.startedPost) {
          // A lost response does not tell us whether the provider has already
          // accepted (and billed) this submission.
          throw MediaFailure(
            failure.kind,
            failure.message,
            statusCode: failure.statusCode,
            automaticRetry: false,
          );
        }
        if (retry == 3) throw failure;
        final interval = Duration(seconds: 1 << retry);
        final retryAfter = failure.retryAfter;
        final wait = retryAfter != null && retryAfter > interval
            ? retryAfter
            : interval;
        job.log.retry(failure, wait);
        await Future.any<void>([
          _delay(wait),
          job.token.whenCancel.then<void>((error) => throw error),
        ]);
      }
    }
  }

  Future<void> _markFalDownload(
    _MediaJob job,
    FalResultLocation location, {
    required int completed,
    required int first,
    required int count,
    int? files,
    String? draftId,
  }) => _storeFalState(
    job,
    FalBatchState(
      model: location.model,
      submission: location.submission,
      completed: completed,
      draftId: draftId ?? job.falState?.draftId,
      pending: FalPendingResult(
        location: location,
        count: count,
        first: first,
        files: files,
      ),
    ),
    status: GenerationStatus.downloading,
  );

  Future<void> _storeFalState(
    _MediaJob job,
    FalBatchState state, {
    GenerationStatus? status,
  }) async {
    await _updateActiveBatch(
      job,
      GenerationBatchRowsCompanion(
        status: status == null ? const Value.absent() : Value(status),
        paramsJson: Value(job.encodeParameters(fal: state)),
      ),
    );
    job.falState = state;
  }

  Future<void> _cancelRemote(
    ProviderConfig provider,
    Uri url,
    String method,
    Map<String, String> headers,
  ) async {
    final token = CancelToken();
    http.Client? client;
    try {
      client = _client(provider, token);
      final request = http.Request(method, url)
        ..followRedirects = false
        ..headers.addAll(headers);
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 5));
      await MediaHttpLog.discard(response);
    } catch (_) {
      // A provider can accept cancellation only while its task is queued.
    } finally {
      token.cancel();
      client?.close();
    }
  }

  void _checkCancelled(_MediaJob job) {
    if (job.replacementVersion != repository.replacementVersion) {
      throw StateError('Generation history was replaced');
    }
    final error = job.token.cancelError;
    if (error != null) throw error;
  }

  Future<void> _updateActiveBatch(
    _MediaJob job,
    GenerationBatchRowsCompanion values,
  ) => AttachmentFileLock.synchronized(() async {
    _checkCancelled(job);
    await repository.updateBatch(job.id, values);
  });

  void _requireOpen() {
    if (_closing || !repository.canWrite) {
      throw StateError('Media generation is unavailable');
    }
  }

  Future<void> _finish(
    _MediaJob job,
    GenerationStatus status, [
    MediaFailure? error,
  ]) async {
    // A resumed provider task can fail while fetching its already-issued receipt.
    if (error != null) job.log.recordProviderFailure(error);
    final diagnostics = error == null
        ? null
        : jsonEncode({...error.toJson(), ...job.log.toJson()});
    if (diagnostics != null) RequestLogger.logLine('[Media] $diagnostics');
    try {
      status = await AttachmentFileLock.synchronized(() async {
        if (!repository.canWrite ||
            job.replacementVersion != repository.replacementVersion) {
          return GenerationStatus.interrupted;
        }
        await repository.updateBatch(
          job.id,
          GenerationBatchRowsCompanion(
            status: Value(status),
            finishedAt: Value(DateTime.now()),
            errorJson: Value(diagnostics),
          ),
        );
        return status;
      });
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'media generation storage',
        ),
      );
      status = GenerationStatus.failed;
    }
    if (job.request.mode == MediaMode.video) {
      final outcome = switch (status) {
        GenerationStatus.succeeded ||
        GenerationStatus.partial => BackgroundTaskOutcome.completed,
        GenerationStatus.cancelled => BackgroundTaskOutcome.cancelled,
        GenerationStatus.interrupted => BackgroundTaskOutcome.interrupted,
        _ => BackgroundTaskOutcome.failed,
      };
      await _background.finish(job.backgroundId, outcome);
    }
    if (!_disposed &&
        (status == GenerationStatus.succeeded ||
            status == GenerationStatus.partial) &&
        job.nextOrdinal > job.firstOrdinal) {
      _mediaOutputsSaved.add(job.provider.id);
    }
    job.result.complete(status);
  }

  Future<void> shutdown() => _shutdownTask ??= _shutdown();

  Future<void> _shutdown() async {
    _closing = true;
    final (active, queued) = await AttachmentFileLock.synchronized(() async {
      final queued = _queued.toList();
      _queued.clear();
      return (_active.values.toList(), queued);
    });
    for (final job in active) {
      job.token.cancel();
    }
    await Future.wait([
      for (final job in queued) _finish(job, GenerationStatus.interrupted),
      for (final job in active) job.result.future.then<void>((_) {}),
    ]);
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_mediaOutputsSaved.close());
    unawaited(shutdown());
    super.dispose();
  }
}

class _MediaJob {
  _MediaJob({
    required this.id,
    required this.provider,
    required this.request,
    required this.capabilities,
    required this.replacementVersion,
    required this.attribution,
    this.firstOrdinal = 0,
    int retainedCount = 0,
    this.falState,
    Map<String, CreationResponseNote>? responseNotes,
  }) : responseNotes = responseNotes ?? {},
       nextOrdinal = firstOrdinal {
    endOrdinal = firstOrdinal + remainingCount(retainedCount);
  }

  final String id;
  final ProviderConfig provider;
  final MediaRequest request;
  final MediaCapabilities capabilities;
  final int replacementVersion;
  final UsageAttribution attribution;
  final int firstOrdinal;
  int nextOrdinal;
  late int endOrdinal;
  FalBatchState? falState;
  final Map<String, CreationResponseNote> responseNotes;

  // Only a manual retry can start with saved images. A variable-size reply
  // may have met the target before saving was interrupted or a layer failed.
  int remainingCount(int saved) =>
      math.max(capabilities.variableImageCount ? 1 : 0, request.count - saved);

  String encodeParameters({FalBatchState? fal}) => jsonEncode({
    ...request.storedParameters,
    if (fal ?? falState case final state?) FalBatchState.key: state.json,
    if (responseNotes.isNotEmpty)
      CreationResponseNote.storageKey: responseNotes,
  });
  final result = Completer<GenerationStatus>();
  String? revisedPrompt;
  final token = CancelToken();
  final log = MediaRequestLog();
  MediaTaskAccepted? remoteTask;
  String get backgroundId => 'creation-$id';
}
