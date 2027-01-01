import '../../models/media_creation.dart';
import 'media_request.dart';

/// ImagineArt models that run from a prompt alone. Its edit and frame
/// models take public image URLs, and Kelivo references are local files,
/// so those stay out until there is an upload route for them.
enum ImagineArtMediaModel {
  imagineArt2('imagineart-2.0'),
  imagineArt15Pro('imagineart-1.5-pro'),
  gptImage2('gpt-image-2.0'),
  grokImagine2('grok-imagine-2.0'),
  happyWan('happy-wan');

  const ImagineArtMediaModel(this.id);
  final String id;

  static ImagineArtMediaModel? find(String id) =>
      values.where((m) => m.id == id.toLowerCase()).firstOrNull;
  static bool isHost(String? host) => host == 'api.imagine.art';

  MediaMode get mode => this == happyWan ? MediaMode.video : MediaMode.image;

  MediaCapabilities get capabilities => switch (this) {
    happyWan => MediaCapabilities(
      aspectRatios: const [
        'auto',
        '16:9',
        '4:3',
        '1:1',
        '3:4',
        '9:16',
        '21:9',
      ],
      durations: [for (var seconds = 2; seconds <= 45; seconds++) seconds],
      resolutions: const ['720p', '480p', '1080p'],
    ),
    imagineArt2 => const MediaCapabilities(
      aspectRatios: [
        'auto',
        '1:1',
        '9:16',
        '16:9',
        '4:3',
        '3:4',
        '2:3',
        '3:2',
        '21:9',
        '4:5',
        '5:4',
      ],
    ),
    imagineArt15Pro => const MediaCapabilities(
      aspectRatios: [
        'auto',
        '1:1',
        '9:16',
        '16:9',
        '4:3',
        '3:4',
        '1:3',
        '3:1',
        '2:3',
        '3:2',
      ],
    ),
    gptImage2 => const MediaCapabilities(
      aspectRatios: [
        'auto',
        '1:1',
        '4:3',
        '3:4',
        '3:2',
        '16:9',
        '9:16',
        '21:9',
        '2:3',
        '4:5',
      ],
      sizes: ['1K'],
    ),
    grokImagine2 => const MediaCapabilities(
      aspectRatios: [
        'auto',
        '1:1',
        '16:9',
        '9:16',
        '4:3',
        '3:4',
        '3:2',
        '2:3',
      ],
      sizes: ['1k', '2k'],
    ),
  };
}
