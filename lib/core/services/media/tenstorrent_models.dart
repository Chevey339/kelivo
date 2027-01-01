import 'adapters/native_image_size.dart';
import 'media_request.dart';

const tenstorrentConsoleHost = 'console.tenstorrent.com';

// https://tenstorrent.com/newsroom/ideogram-on-tenstorrent-galaxy
MediaCapabilities? tenstorrentImageCapabilities(String modelId) =>
    switch (modelId.toLowerCase()) {
      'ideogram-ai/ideogram-4.6-dev' => const MediaCapabilities(
        aspectRatios: ['auto', '1:1', '16:9', '9:16', '3:2', '2:3'],
        sizes: ['1K', '2K', '4K'],
        formats: imageFormats,
        supportsSeed: true,
        // Console documents multiple inputs without a count. Keep one by
        // default and use Ideogram's five-image Generate limit in the editor.
        maxReferenceImages: 1,
        configurableReferences: 5,
        platformOptions: [
          MediaParameter(
            'magic_prompt',
            MediaParameterType.enumeration,
            choices: ['auto', 'on', 'off'],
            defaultValue: 'auto',
          ),
        ],
      ),
      _ => null,
    };
