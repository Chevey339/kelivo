import '../../../providers/settings_provider.dart';
import '../../api/chat_api_helpers.dart';
import '../media_adapter.dart';
import '../media_model_overrides.dart';
import '../media_polling.dart';
import '../media_request.dart';

/// Kling's /v1/videos task format differs from TokenDance's gateway format.
class KlingVideoAdapter implements MediaAdapter {
  const KlingVideoAdapter();

  static const _frameLimit = 10 * 1024 * 1024;

  static final _v45Preview = MediaCapabilities(
    aspectRatios: const ['16:9', '9:16', '1:1', '4:3', '3:4', '21:9', 'auto'],
    durations: List<int>.unmodifiable([for (var s = 3; s <= 45; s++) s]),
    resolutions: const ['1080p', '480p'],
    allowCustomVideoOptions: false,
    frameRoles: const [
      MediaReferenceRole.firstFrame,
      MediaReferenceRole.lastFrame,
    ],
    framesUseAutomaticRatio: true,
    supportsNegativePrompt: true,
  );

  static bool _isV4(String id) =>
      MediaApiProtocol.knownRelayVideo(id) == MediaApiProtocol.klingVideo;

  @override
  MediaCapabilities capabilities(ProviderConfig provider, String modelId) {
    final model = apiModelId(provider, modelId).toLowerCase();
    if (MediaApiProtocol.isKlingV45Preview(model)) return _v45Preview;
    final v4 = _isV4(model);
    final flash = model.endsWith('-flash');
    return MediaCapabilities(
      aspectRatios: ['16:9', '9:16', '1:1', if (v4) '21:9'],
      durations: v4
          ? [for (var s = 3; s <= (flash ? 20 : 30); s++) s]
          : const [5, 10],
      resolutions: ['720p', if (!flash) '1080p', if (v4 && !flash) '4k'],
      frameRoles: [
        MediaReferenceRole.firstFrame,
        if (!flash) MediaReferenceRole.lastFrame,
      ],
      framesUseAutomaticRatio: true,
      supportsNegativePrompt: true,
    );
  }

  @override
  Stream<MediaEvent> generate(
    MediaContext context,
    MediaRequest request,
  ) async* {
    final model = apiModelId(context.provider, request.modelId);
    final preview = MediaApiProtocol.isKlingV45Preview(model);
    final headers = context.headers(request.modelId);
    final first = request.frame(MediaReferenceRole.firstFrame);
    final last = request.frame(MediaReferenceRole.lastFrame);
    final api = context.nativeBase('kling/v1/videos');
    final route = first == null ? 'text2video' : 'image2video';
    final seconds = request.durationSec ?? 5;
    final created = await context.jsonRequest(
      'POST',
      context.endpoint(route, base: api),
      headers: headers,
      body: context.body(request, {
        'model_name': model,
        'prompt': request.prompt,
        if (request.negativePrompt case final value?) 'negative_prompt': value,
        'duration': seconds.toString(),
        if (_isV4(model))
          'resolution':
              request.resolution ??
              (preview ? _v45Preview.resolutions.first : '720p')
        else
          'mode': request.resolution == '1080p' ? 'pro' : 'std',
        if (first == null && (preview || request.aspectRatio != 'auto'))
          'aspect_ratio': request.aspectRatio == 'auto'
              ? 'adaptive'
              : request.aspectRatio,
        if (first != null)
          'image': await mediaReferenceBase64(first, maxBytes: _frameLimit),
        if (last != null)
          'image_tail': await mediaReferenceBase64(last, maxBytes: _frameLimit),
      }),
    );
    final id = Uri.encodeComponent(
      requireMediaTaskId(_task(created)['task_id']),
    );
    final task = context.endpoint('$route/$id', base: api);
    yield* pollMediaTask(
      context,
      poll: () => context.jsonRequest('GET', task, headers: headers),
      result: (response) {
        final data = _task(response);
        switch (data['task_status']) {
          case 'submitted' || 'processing':
            return null;
          case 'failed':
            failedMediaTask(data['task_status_msg']);
          case 'succeed':
            if (data['task_result'] case {'videos': [final Map video, ...]}) {
              final url = mediaResultUri(video['url']);
              if (url != null) {
                return [
                  MediaResult(
                    mime: 'video/mp4',
                    url: url,
                    durationMs: videoDurationMs(video['duration'] ?? seconds),
                  ),
                ];
              }
            }
        }
        throw const MediaFailure(
          MediaFailureKind.invalidResponse,
          'Invalid Kling video task',
        );
      },
    );
  }

  static Map<String, dynamic> _task(Map<String, dynamic> response) {
    if (response['status'] == 'failed') failedMediaTask(response['error']);
    if (response['code'] case final int code when code != 0) {
      throw mediaResponseFailure(response);
    }
    if (response['data'] case final Map<String, dynamic> data) return data;
    throw const MediaFailure(
      MediaFailureKind.invalidResponse,
      'Missing Kling video task',
    );
  }
}
