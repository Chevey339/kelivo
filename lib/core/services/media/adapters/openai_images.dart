import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../../../utils/sandbox_path_resolver.dart';
import '../../../models/image_generation_options.dart';
import '../../../models/provider_oauth.dart';
import '../../../providers/settings_provider.dart';
import '../../api/chat_api_helpers.dart';
import '../../api/stream/sse_framing.dart';
import '../../tool_image.dart';
import '../media_adapter.dart';
import '../media_request.dart';
import 'native_image_size.dart';

class OpenAiImagesAdapter implements MediaAdapter {
  const OpenAiImagesAdapter({this.generationOnly = false});

  final bool generationOnly;

  static final _highResolutionModel = RegExp(
    r'^(?:openai/)?gpt-image-2(?:\.[56]-(?:sunburst|flare))?(?:-\d{4}-\d{2}-\d{2})?$',
    caseSensitive: false,
  );

  static const _dallE3Sizes = {
    '1:1': '1024x1024',
    '3:2': '1792x1024',
    '2:3': '1024x1792',
  };
  static const _ratioSizes = {
    ...standardImagePixels,
    '16:9': '1536x864',
    '9:16': '864x1536',
    '4:3': '1280x960',
    '3:4': '960x1280',
    '21:9': '1568x672',
  };

  // OpenAI accepts pixel dimensions on a 16 px grid, up to 8,294,400 pixels.
  // https://developers.openai.com/api/docs/guides/image-generation#size-and-quality-options
  // An explicit size with automatic aspect uses square 1K or widescreen 2K/4K.
  static const _sizePresets = {
    '1K': {'auto': '1024x1024', ..._ratioSizes},
    '2K': {
      'auto': '2048x1152',
      '1:1': '2048x2048',
      '3:2': '2016x1344',
      '2:3': '1344x2016',
      '16:9': '2048x1152',
      '9:16': '1152x2048',
      '4:3': '2048x1536',
      '3:4': '1536x2048',
      '21:9': '2016x864',
    },
    '4K': {
      'auto': '3840x2160',
      '16:9': '3840x2160',
      '9:16': '2160x3840',
      '21:9': '3808x1632',
    },
  };

  static final _dallE3Presets = pixelPresets(_dallE3Sizes);
  static final _highResolutionChoices = {
    ...standardPixelPresets,
    ..._sizePresets,
  };

  static bool _isGpt(String id) =>
      id.startsWith('gpt-image-') || id.startsWith('chatgpt-image-');

  static String? outputFormat(Map<String, dynamic> body) {
    final format = body['output_format'];
    if (format is! String) return null;
    return body['background'] == 'transparent' &&
            const {'jpeg', 'gif', 'svg'}.contains(format)
        ? 'png'
        : format;
  }

  static final _dimensions = RegExp(r'^(\d+)\s*[xX×]\s*(\d+)$');

  static String? customDimensions(
    Object? input, {
    bool gif = false,
    bool flexible = false,
  }) {
    if (input is! String) return null;
    final match = _dimensions.firstMatch(input.trim());
    if (match == null) return null;
    final width = int.tryParse(match[1]!);
    final height = int.tryParse(match[2]!);
    if (width == null || height == null || width <= 0 || height <= 0) {
      return null;
    }
    if (flexible) return '${width}x$height';
    final area = width * height;
    if (width % 16 != 0 ||
        height % 16 != 0 ||
        width > 3840 ||
        height > 3840 ||
        width > 3 * height ||
        height > 3 * width ||
        (!gif && area < 655360) ||
        area > 8294400) {
      return null;
    }
    return '${width}x$height';
  }

  static const _compression = MediaParameter(
    'output_compression',
    MediaParameterType.integer,
    minimum: 0,
    maximum: 100,
    defaultValue: 100,
    outputFormats: {'jpeg', 'webp'},
  );
  static const _moderation = MediaParameter(
    'moderation',
    MediaParameterType.enumeration,
    choices: ['auto', 'low'],
    defaultValue: 'auto',
  );
  static const _complexity = MediaParameter(
    'complexity',
    MediaParameterType.enumeration,
    choices: ['auto', ...ImageGenerationOptions.complexities],
    defaultValue: 'auto',
  );
  static const _frames = MediaParameter(
    'frame_count',
    MediaParameterType.integer,
    minimum: 2,
    maximum: 16,
    defaultValue: 9,
    outputFormats: {'gif'},
  );
  static const _frameDuration = MediaParameter(
    'frame_duration_ms',
    MediaParameterType.integer,
    minimum: 20,
    maximum: 2000,
    step: 10,
    defaultValue: 200,
    outputFormats: {'gif'},
  );

  static bool hasModelData(String id) =>
      id.startsWith('gpt-image-') ||
      id.startsWith('dall-e-') ||
      _highResolutionModel.hasMatch(id);

  static bool _isOfficial(ProviderConfig config) {
    final uri = Uri.tryParse(config.baseUrl);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host == 'api.openai.com' &&
        uri.port == 443;
  }

  @override
  MediaCapabilities capabilities(ProviderConfig provider, String modelId) {
    final id = apiModelId(provider, modelId).toLowerCase();
    final codex = provider.oauthProvider == OAuthProvider.chatgpt;
    final legacySquare = id == 'dall-e-2';
    final legacyWide = id == 'dall-e-3';
    final canOnlyGenerate =
        generationOnly ||
        legacyWide ||
        id.startsWith('agnes-image-') ||
        id == 'sensenova-u1-fast';
    final highResolution = _highResolutionModel.hasMatch(id);
    final customEndpoint =
        !_isOfficial(provider) && !codex && !legacySquare && !legacyWide;
    final extendedQuality = highResolution && id.contains('gpt-image-2.');
    final creativeFormats = extendedQuality && id.contains('gpt-image-2.6-');
    final gpt = _isGpt(id) || highResolution;
    final ratioSizes = highResolution || customEndpoint
        ? _ratioSizes
        : standardImagePixels;
    return MediaCapabilities(
      aspectRatios: legacySquare ? const ['1:1'] : ['auto', ...ratioSizes.keys],
      customImageEndpoint: customEndpoint,
      flexibleImageSize: customEndpoint && !highResolution,
      maxPerRequest: codex || legacyWide ? 1 : 10,
      maxReferenceImages: canOnlyGenerate
          ? 0
          : legacySquare || !_isGpt(id)
          ? 1
          : codex
          ? 5
          : 16,
      sizes: switch (id) {
        'dall-e-2' => const ['256x256', '512x512', '1024x1024'],
        'dall-e-3' => _dallE3Sizes.values.toList(),
        _ when highResolution => [..._sizePresets.keys, 'custom'],
        _ => [...standardImagePixels.values, if (customEndpoint) 'custom'],
      },
      imageSizePresets: switch (id) {
        'dall-e-2' => const {},
        'dall-e-3' => _dallE3Presets,
        _ when highResolution => _highResolutionChoices,
        _ => standardPixelPresets,
      },
      qualities: gpt
          ? [
              'auto',
              'low',
              'medium',
              'high',
              if (extendedQuality) ...['xhigh', 'max'],
            ]
          : const [],
      formats: gpt
          ? [
              'png',
              'jpeg',
              'webp',
              if (creativeFormats) ...['svg', 'gif'],
            ]
          : const [],
      generationOnlyFormats: creativeFormats ? const {'svg'} : const {},
      supportsTransparent: gpt,
      platformOptions: [
        if (creativeFormats) _complexity,
        if (gpt) ...[_moderation, _compression],
        if (creativeFormats) ...[_frames, _frameDuration],
      ],
    );
  }

  @override
  Stream<MediaEvent> generate(
    MediaContext context,
    MediaRequest request,
  ) async* {
    final model = apiModelId(context.provider, request.modelId);
    final codex = context.provider.oauthProvider == OAuthProvider.chatgpt;
    final legacySquare = model == 'dall-e-2';
    final legacyWide = model == 'dall-e-3';
    final ref = request.references;
    final editing = ref.isNotEmpty;
    final caps = capabilities(context.provider, request.modelId);
    final highResolution = _highResolutionModel.hasMatch(model);
    final explicitSize = request.parameters['size'];
    final preset = highResolution ? _sizePresets[explicitSize] : null;
    final presetSize = preset?[request.aspectRatio];
    if (preset != null && presetSize == null) {
      throw MediaFailure(
        MediaFailureKind.parameters,
        'Size $explicitSize is unavailable for aspect ratio ${request.aspectRatio}',
      );
    }
    final size =
        presetSize ??
        explicitSize ??
        switch (request.aspectRatio) {
          final ratio when legacyWide => _dallE3Sizes[ratio],
          final ratio when caps.aspectRatios.contains(ratio) =>
            _ratioSizes[ratio],
          _ => null,
        };
    final official = _isOfficial(context.provider);
    final gpt = _isGpt(model.toLowerCase());
    final body = context.body(request, {
      'model': model,
      'prompt': request.prompt,
      if (request.count != 1 || !codex) 'n': request.count,
      if (size != null) 'size': size,
      if (!official && !codex) ...{
        if (request.negativePrompt case final value?) 'negative_prompt': value,
        if (request.parameters['seed'] case final int value) 'seed': value,
      },
      if (request.parameters['quality'] case final String quality)
        'quality': quality,
      for (final field in caps.platformOptions)
        if (request.parameters[field.key] case final value?
            when value != 'auto')
          field.key: field.parseDraft(value),
      if (request.parameters['background'] case final String background)
        'background': background,
      if (request.parameters['format'] case final String format)
        'output_format': format,
      if (legacySquare || legacyWide) 'response_format': 'b64_json',
      if (!codex && official && gpt && request.count == 1) ...{
        'stream': true,
        'partial_images': 2,
      },
    });
    // Model defaults and per-request JSON can change the format or background.
    final format = outputFormat(body);
    if (format != null) body['output_format'] = format;
    if (gpt || highResolution) {
      if (format == 'gif' || format == 'svg') {
        body.remove('stream');
        body.remove('partial_images');
      }
      if (format != 'jpeg' && format != 'webp') {
        body.remove('output_compression');
      }
      if (format != 'gif') {
        body.remove('frame_count');
        body.remove('frame_duration_ms');
      }
      if (format == 'svg' && (editing || (body['n'] ?? 1) != 1)) {
        throw const MediaFailure(
          MediaFailureKind.parameters,
          'SVG requires a single image generation without references',
        );
      }
    }
    final mime = switch (body['output_format']) {
      'jpeg' || 'jpg' => 'image/jpeg',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'svg' => 'image/svg+xml',
      _ => 'image/png',
    };
    final url = context.endpoint(
      editing ? 'images/edits' : 'images/generations',
      base: codex ? OAuthProvider.chatgpt.baseUrl : null,
    );
    // GPT edits accept still references. Keep the original GIF in the gallery.
    final stillFrames = <MediaReference, ToolImage>{
      if (gpt || highResolution)
        for (final reference in ref)
          if (reference.path.toLowerCase().endsWith('.gif'))
            reference: await ToolImage.fromBytes(
              await readMediaReference(reference),
            ),
    };
    final http.BaseRequest httpRequest;
    if (editing && !(codex || official && gpt)) {
      final multipart = http.MultipartRequest('POST', url);
      multipart.headers.addAll(
        context.headers(request.modelId, json: false)
          ..removeWhere((key, _) => key.toLowerCase() == 'content-type'),
      );
      multipart.fields.addAll(
        body.map(
          (key, value) =>
              MapEntry(key, value is String ? value : jsonEncode(value)),
        ),
      );
      for (final reference in ref) {
        final path = SandboxPathResolver.resolveForIo(reference.path);
        if (path == null) {
          throw const MediaFailure(
            MediaFailureKind.parameters,
            'Reference file unavailable',
          );
        }
        final field = gpt ? 'image[]' : 'image';
        final still = stillFrames[reference];
        multipart.files.add(
          still == null
              ? await http.MultipartFile.fromPath(
                  field,
                  path,
                  contentType: MediaType.parse(await mediaReferenceMime(path)),
                )
              : http.MultipartFile.fromBytes(
                  field,
                  still.bytes,
                  filename: still.mime == 'image/png'
                      ? 'frame.png'
                      : 'frame.jpg',
                  contentType: MediaType.parse(still.mime),
                ),
        );
      }
      httpRequest = multipart;
    } else {
      if (editing) {
        body['images'] = [
          for (final reference in ref)
            {
              'image_url': switch (stillFrames[reference]) {
                final still? =>
                  'data:${still.mime};base64,${await compute(base64Encode, still.bytes)}',
                null => await mediaReferenceDataUri(reference),
              },
            },
        ];
      }
      httpRequest = http.Request('POST', url)
        ..headers.addAll(
          context.headers(
            request.modelId,
            extra: {if (codex) 'x-codex-image-turn-id': context.requestId},
          ),
        )
        ..bodyBytes = await encodeMediaJson(body);
    }
    final response = await context.send(httpRequest, diagnosticBody: body);
    if (!((response.headers['content-type'] ?? '').contains(
      'text/event-stream',
    ))) {
      final data = await readMediaJson(response);
      context.meter?.observeResponse(
        data,
        openRouter: url.host == 'openrouter.ai',
      );
      yield MediaOutput(parseOpenAiMediaImages(data, mime: mime));
      return;
    }

    final completed = <MediaResult>[];
    await for (final event in parseSseEvents(boundedMediaResponse(response))) {
      if (event.data.isEmpty || event.data == '[DONE]') continue;
      final data = await compute(decodeMediaEvent, event.data);
      context.meter?.observeResponse(
        data,
        openRouter: url.host == 'openrouter.ai',
      );
      final type = (data['type'] ?? event.event ?? '').toString();
      if (type == 'error' || data['error'] != null) {
        throw mediaResponseFailure(data['error'] ?? data);
      }
      final image = data['b64_json'];
      if (image is! String || image.isEmpty) continue;
      if (type.endsWith('.partial_image')) {
        yield MediaPreview(image);
      } else if (type.endsWith('.completed')) {
        completed.add(
          MediaResult(
            mime: mime,
            base64: image,
            revisedPrompt: data['revised_prompt'] as String?,
          ),
        );
      }
    }
    if (completed.isEmpty) {
      throw const MediaFailure(
        MediaFailureKind.invalidResponse,
        'Image stream ended before completion',
      );
    }
    yield MediaOutput(completed);
  }
}

Map<String, dynamic> decodeMediaEvent(String data) {
  final decoded = jsonDecode(data);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Expected an image stream event');
  }
  return decoded;
}
