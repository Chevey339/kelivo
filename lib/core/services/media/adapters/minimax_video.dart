import '../../../providers/settings_provider.dart';
import '../../api/chat_api_helpers.dart';
import '../media_adapter.dart';
import '../media_polling.dart';
import '../media_request.dart';
import 'video_upload.dart';

class MiniMaxVideoAdapter implements MediaAdapter {
  const MiniMaxVideoAdapter({this.apiPath = '/v2'});
  const MiniMaxVideoAdapter.relay() : apiPath = null;

  // Direct and TokenDance paths are absolute. Relays retain the proxy prefix.
  final String? apiPath;

  @override
  MediaCapabilities capabilities(ProviderConfig provider, String modelId) {
    final model = apiModelId(provider, modelId).toLowerCase();
    final references =
        apiPath == '/v2' &&
        RegExp(
          r'^minimax-h3(?:-(?:max(?:-turbo)?|highspeed|lite|mg|nc))?$',
        ).hasMatch(model);
    final shortest = model.contains('-max') ? 5 : 4;
    return MediaCapabilities(
      maxReferenceImages: references ? 9 : 0,
      videoReferences: references
          ? const VideoReferenceLimits(count: 3, seconds: 15, localMaxMb: 50)
          : null,
      aspectRatios: const ['16:9', '9:16', '1:1', '4:3', '3:4', '21:9'],
      durations: [
        for (var seconds = shortest; seconds <= 15; seconds++) seconds,
      ],
      resolutions: apiPath == null
          ? const ['768p', '2K']
          : [
              '768p',
              if (!model.endsWith('-mg')) '480p',
              if (model == 'minimax-h3' || model.endsWith('-mg')) '2K',
            ],
      frameRoles: const [
        MediaReferenceRole.firstFrame,
        MediaReferenceRole.lastFrame,
      ],
      framesUseAutomaticRatio: true,
    );
  }

  @override
  Stream<MediaEvent> generate(
    MediaContext context,
    MediaRequest request,
  ) async* {
    final headers = context.headers(request.modelId);
    final first = request.frame(MediaReferenceRole.firstFrame);
    final api = switch (apiPath) {
      final path? => context.endpoint(path).toString(),
      null => context.nativeBase('minimax/v2'),
    };
    final created = await context.jsonRequest(
      'POST',
      context.endpoint('video_generation', base: api),
      headers: headers,
      body: context.body(request, {
        'model': apiModelId(context.provider, request.modelId),
        'resolution': (request.resolution ?? '768p').toUpperCase(),
        'duration': request.durationSec ?? 6,
        if (first == null)
          'ratio': request.aspectRatio == 'auto' ? '16:9' : request.aspectRatio,
        'content': [
          {'type': 'text', 'text': request.prompt},
          for (final ref in request.references)
            if (ref.isVideo)
              {
                'type': 'video_url',
                'video_url': {
                  'url': await miniMaxReferenceUrl(
                    context,
                    request.modelId,
                    ref,
                  ),
                },
                'role': 'reference_video',
              }
            else
              {
                'type': 'image_url',
                'image_url': {
                  'url': ref.role == MediaReferenceRole.image
                      ? await miniMaxReferenceUrl(context, request.modelId, ref)
                      : await mediaReferenceDataUri(ref),
                },
                'role': switch (ref.role) {
                  MediaReferenceRole.lastFrame => 'last_frame',
                  MediaReferenceRole.firstFrame => 'first_frame',
                  _ => 'reference_image',
                },
              },
        ],
      }),
    );
    _checkResponse(created);
    final id = Uri.encodeComponent(requireMediaTaskId(created['task_id']));
    final taskUrl = context.endpoint('query/video_generation/$id', base: api);
    yield* pollMediaTask(
      context,
      poll: () => context.jsonRequest('GET', taskUrl, headers: headers),
      result: (data) {
        _checkResponse(data);
        final task = data['task'];
        if (task is Map) {
          switch (task['status']) {
            case 'queued' || 'running':
              return null;
            case 'succeeded':
              final content = task['content'];
              final url = mediaResultUri(
                content is Map ? content['url'] : null,
              );
              if (url != null) {
                return [
                  MediaResult(
                    mime: 'video/mp4',
                    url: url,
                    durationMs: videoDurationMs(
                      task['duration'] ?? request.durationSec,
                    ),
                  ),
                ];
              }
            case 'failed' || 'cancelled' || 'expired':
              failedMediaTask(task['error']);
          }
        }
        throw const MediaFailure(
          MediaFailureKind.invalidResponse,
          'Invalid MiniMax video task',
        );
      },
    );
  }

  static void _checkResponse(Map<String, dynamic> data) {
    if (data['base_resp'] case {'status_code': final int code} when code != 0) {
      throw mediaResponseFailure(data['base_resp']);
    }
  }
}
