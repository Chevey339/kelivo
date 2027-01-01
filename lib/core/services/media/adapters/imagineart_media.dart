import '../../../models/media_creation.dart';
import '../../providers/settings_provider.dart';
import '../../api/stream/stream_chunk.dart' show mimeTypeFromImageUri;
import '../imagineart_models.dart';
import '../media_adapter.dart';
import '../media_polling.dart';
import '../media_request.dart';

class ImagineArtMediaAdapter implements MediaAdapter {
  const ImagineArtMediaAdapter(this.model);
  final ImagineArtMediaModel model;

  @override
  MediaCapabilities capabilities(ProviderConfig provider, String modelId) =>
      model.capabilities;

  /// Responses wrap the generation in a `data` object.
  Map<String, dynamic> _generation(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return response;
  }

  @override
  Stream<MediaEvent> generate(
    MediaContext context,
    MediaRequest request,
  ) async* {
    final headers = context.headers(request.modelId);
    final video = model.mode == MediaMode.video;
    final size = request.parameters['size'];
    final input = <String, dynamic>{
      'prompt': request.prompt,
      if (request.aspectRatio != 'auto' &&
          model.capabilities.aspectRatios.contains(request.aspectRatio))
        'aspect_ratio': request.aspectRatio,
      if (video && request.durationSec != null)
        'duration': request.durationSec,
      if (video && request.resolution != null)
        'resolution': request.resolution!.toUpperCase(),
      if (!video && size is String) 'resolution': size,
    };
    final created = _generation(
      await context.jsonRequest(
        'POST',
        context.endpoint(video ? 'video/generate' : 'image/generate'),
        headers: headers,
        body: context.body(request, {'model': model.id, 'input': input}),
      ),
    );
    final id = Uri.encodeComponent(requireMediaTaskId(created['id']));
    final task = context.endpoint('generations/$id/status');
    yield* pollMediaTask(
      context,
      initial: created,
      poll: () async => _generation(
        await context.jsonRequest('GET', task, headers: headers),
      ),
      result: (data) {
        switch (data['status']) {
          case 'pending':
          case 'queued':
          case 'starting':
          case 'processing':
          case 'running':
          case 'in_progress':
            return null;
          case 'failed':
            failedMediaTask(data['message'] ?? data['error']);
          case 'completed':
            final output = data[video ? 'videos' : 'images'];
            final results = [
              for (final item in output is List ? output : [output])
                if (mediaResultUri(item is Map ? item['url'] : item)
                    case final url?)
                  MediaResult(
                    mime: video
                        ? 'video/mp4'
                        : mimeTypeFromImageUri(url.toString()) ?? 'image/png',
                    url: url,
                    downloadHeaders: url.origin == task.origin
                        ? headers
                        : const {},
                    durationMs: video
                        ? videoDurationMs(request.durationSec)
                        : null,
                  ),
            ];
            if (results.isEmpty) {
              throw MediaFailure(
                MediaFailureKind.invalidResponse,
                video
                    ? 'Provider returned no videos'
                    : 'Provider returned no images',
              );
            }
            return results;
          default:
            throw const MediaFailure(
              MediaFailureKind.invalidResponse,
              'Unknown generation status',
            );
        }
      },
    );
  }
}
