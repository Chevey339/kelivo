import '../../../providers/settings_provider.dart';
import '../../api/chat_api_helpers.dart';
import '../media_adapter.dart';
import '../ark_media_models.dart';
import '../media_polling.dart';
import '../media_request.dart';

class ArkVideoAdapter implements MediaAdapter {
  const ArkVideoAdapter({this.taskPath = 'contents/generations/tasks'});

  final String taskPath;

  static bool _isLongForm(String model) =>
      RegExp(r'seedance-2[.-][56](?:-|$)').hasMatch(model);

  static int _referenceImageLimit(String version) {
    if (_isLongForm(version)) {
      return version.contains('flash') ? 10 : 30;
    }
    return version.contains('seedance-2-0') ? 9 : 0;
  }

  @override
  MediaCapabilities capabilities(ProviderConfig provider, String modelId) {
    final raw = provider.modelOverrides[modelId];
    final model = arkMediaFamily(
      apiModelId(provider, modelId),
      modelId,
      raw is Map ? raw['name'] as String? : null,
    );
    final textOnly = RegExp(r'(?:^|-)t2v(?:-|$)').hasMatch(model);
    final requiresFrame = RegExp(r'(?:^|-)i2v(?:-|$)').hasMatch(model);
    final v2 = model.contains('seedance-2');
    final pro15 = model.replaceAll('.', '-').contains('seedance-1-5');
    final version = model.replaceAll('.', '-');
    final references = textOnly || requiresFrame
        ? 0
        : _referenceImageLimit(version);
    final longForm = _isLongForm(model);
    final direct =
        taskPath == 'contents/generations/tasks' &&
        isArkMediaHost(Uri.tryParse(provider.baseUrl)?.host ?? '');
    final flash = longForm && version.contains('flash');
    final v26 = version.contains('seedance-2-6');
    final limitedResolution =
        version.contains('2-0-fast') ||
        version.contains('2-0-mini') ||
        flash && !v26;
    final last =
        !textOnly &&
        (v2 ||
            pro15 ||
            version.contains('seedance-1-0-pro') &&
                !version.contains('-fast') ||
            model.contains('lite-i2v') ||
            model.startsWith('ep-'));
    return MediaCapabilities(
      aspectRatios: const ['auto', '16:9', '9:16', '1:1', '4:3', '3:4', '21:9'],
      durations: v2
          ? [
              for (var i = 4; i <= (longForm ? 30 : 15); i++) i,
              if (longForm) -1,
            ]
          : pro15
          ? List.generate(9, (index) => index + 4)
          : const [5, 10],
      resolutions: [
        '720p',
        if (!v26 || flash) '480p',
        if (!limitedResolution) '1080p',
        if (v2 &&
            !limitedResolution &&
            !flash &&
            (direct || !version.contains('seedance-2-5')))
          '4k',
      ],
      maxReferenceImages: references,
      videoReferences: references == 0
          ? null
          : VideoReferenceLimits(
              count: longForm ? (flash ? 5 : 10) : 3,
              seconds: longForm ? 30 : 15,
              allowAsset: direct,
            ),
      protocolFrameRoles: !textOnly && !version.contains('seedance')
          ? const [MediaReferenceRole.firstFrame, MediaReferenceRole.lastFrame]
          : null,
      frameRoles: [
        if (!textOnly) MediaReferenceRole.firstFrame,
        if (last) MediaReferenceRole.lastFrame,
      ],
      requiresFirstFrame: requiresFrame,
      framesUseAutomaticRatio: longForm,
    );
  }

  @override
  Stream<MediaEvent> generate(
    MediaContext context,
    MediaRequest request,
  ) async* {
    final headers = context.headers(request.modelId);
    final model = apiModelId(context.provider, request.modelId);
    final raw = context.provider.modelOverrides[request.modelId];
    final family = arkMediaFamily(
      model,
      request.modelId,
      raw is Map ? raw['name'] as String? : null,
    );
    final api = context.nativeBase('api/v3');
    final created = await context.jsonRequest(
      'POST',
      context.endpoint(taskPath, base: api),
      headers: headers,
      body: context.body(request, {
        'model': model,
        'content': [
          {'type': 'text', 'text': request.prompt},
          for (final reference in request.references)
            {
              if (reference.isVideo) ...{
                'type': 'video_url',
                'video_url': {'url': reference.path},
              } else ...{
                'type': 'image_url',
                'image_url': {'url': await mediaReferenceDataUri(reference)},
              },
              'role': switch (reference.role) {
                MediaReferenceRole.firstFrame => 'first_frame',
                MediaReferenceRole.lastFrame => 'last_frame',
                MediaReferenceRole.image => 'reference_image',
                MediaReferenceRole.video => 'reference_video',
                MediaReferenceRole.platform => throw const MediaFailure(
                  MediaFailureKind.parameters,
                  'Unsupported Ark reference role',
                ),
              },
            },
        ],
        if (_isLongForm(family) && request.inputVideos.isNotEmpty)
          'omni_reference_task_type': 'reference',
        if (_isLongForm(family) &&
            request.frame(MediaReferenceRole.firstFrame) != null)
          'ratio': 'adaptive'
        else if (request.aspectRatio != 'auto')
          'ratio': request.aspectRatio,
        if (request.resolution case final value?) 'resolution': value,
        if (request.durationSec case final value?) 'duration': value,
      }),
    );
    final id = Uri.encodeComponent(requireMediaTaskId(created['id']));
    final task = context.endpoint('$taskPath/$id', base: api);
    yield* pollMediaTask(
      context,
      accepted: taskPath.startsWith('/')
          ? const MediaTaskAccepted()
          : MediaTaskAccepted(cancelUrl: task, cancelHeaders: headers),
      poll: () => context.jsonRequest('GET', task, headers: headers),
      progress: (data) => mediaPercent(data['progress']),
      result: (data) {
        final status = data['status'];
        if (const {
          'failed',
          'canceled',
          'cancelled',
          'expired',
        }.contains(status)) {
          failedMediaTask(data['error']);
        }
        if (status != 'succeeded') return null;
        final content = data['content'] as Map?;
        final url = mediaResultUri(content?['video_url']);
        if (url == null) {
          throw const MediaFailure(
            MediaFailureKind.invalidResponse,
            'Video URL missing',
          );
        }
        return [
          MediaResult(
            mime: 'video/mp4',
            url: url,
            previewUrl: mediaResultUri(
              content?['first_frame_url'] ?? content?['cover_url'],
            ),
            durationMs: videoDurationMs(
              data['duration'] ?? request.durationSec,
            ),
          ),
        ];
      },
    );
  }
}
