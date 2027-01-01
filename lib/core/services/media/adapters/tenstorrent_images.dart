import '../../../providers/settings_provider.dart';
import '../../api/chat_api_helpers.dart';
import '../media_adapter.dart';
import '../media_polling.dart';
import '../media_request.dart';
import '../tenstorrent_models.dart';
import 'native_image_size.dart';

class TenstorrentImagesAdapter implements MediaAdapter {
  const TenstorrentImagesAdapter();

  @override
  MediaCapabilities capabilities(ProviderConfig provider, String modelId) =>
      tenstorrentImageCapabilities(apiModelId(provider, modelId)) ??
      const MediaCapabilities(aspectRatios: ['auto']);

  @override
  Stream<MediaEvent> generate(
    MediaContext context,
    MediaRequest request,
  ) async* {
    final model = apiModelId(context.provider, request.modelId);
    final caps = tenstorrentImageCapabilities(model);
    final options = request.parameters;
    final references = request.inputImages;
    final base = context.nativeBase('v1');
    final created = await context.jsonRequest(
      'POST',
      context.endpoint('image/jobs', base: base),
      headers: context.headers(request.modelId),
      body: context.body(request, {
        'model': model,
        'prompt': request.prompt,
        if (request.aspectRatio != 'auto')
          'aspect_ratio': request.aspectRatio
        else if (references.isNotEmpty)
          'aspect_ratio': 'adaptive',
        if (references.isNotEmpty)
          'images': [
            for (final ref in references) await mediaReferenceDataUri(ref),
          ],
        if (caps != null) ...{
          if (caps.sizes.contains(options['size'])) 'size': options['size'],
          if (caps.formats.contains(options['format']))
            'format': options['format'],
          if (options['seed'] case final int seed) 'seed': seed,
          for (final field in caps.platformOptions)
            if (options[field.key] case final value?)
              field.key: field.parseDraft(value),
        },
      }),
    );
    final id = Uri.encodeComponent(requireMediaTaskId(created['id']));
    final task = context.endpoint('image/jobs/$id', base: base);
    final headers = context.headers(request.modelId, json: false);
    yield* pollMediaTask(
      context,
      initial: created,
      poll: () => context.jsonRequest('GET', task, headers: headers),
      result: (data) {
        switch (data['status']) {
          case 'queued':
          case 'pending':
          case 'running':
          case 'processing':
          case 'in_progress':
            return null;
          case 'completed':
            return [
              MediaResult(
                mime: imageMime(data['format'] ?? options['format'] ?? 'jpeg'),
                url: context.endpoint('image/jobs/$id/download', base: base),
                downloadHeaders: headers,
              ),
            ];
          case 'failed':
          case 'canceled':
          case 'cancelled':
          case 'expired':
            failedMediaTask(data['error'] ?? data['message']);
          default:
            throw const MediaFailure(
              MediaFailureKind.invalidResponse,
              'Unknown Tenstorrent job status',
            );
        }
      },
    );
  }
}
