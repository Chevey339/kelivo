import 'package:html/parser.dart' as html;

import '../../../models/creation_response_note.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/provider_url.dart';
import '../../api/chat_api_helpers.dart';
import '../../custom_request_merger.dart';
import '../gemini_media_models.dart';
import '../media_adapter.dart';
import '../media_request.dart';
import 'google_media_route.dart';

class GeminiImagesAdapter implements MediaAdapter {
  const GeminiImagesAdapter({this.apiBasePath, this.compatibleBase = false});

  final String? apiBasePath;
  final bool compatibleBase;

  static bool _globalOnly(String model) =>
      isNanoBanana21(model) || isNanoBanana3(model);

  static bool _publicApi(ProviderConfig provider) =>
      Uri.tryParse(provider.baseUrl)?.host ==
      'generativelanguage.googleapis.com';

  static bool available(ProviderConfig provider, String id) {
    final name = modelName(provider, id);
    if (provider.vertexAI == true) {
      return !retiredOnVertex(name) &&
          (!_globalOnly(name) || GoogleMediaRoute.globalAvailable(provider));
    }
    return !_publicApi(provider) || !isImagen(name);
  }

  static bool isImagen(String model) => model.startsWith('imagen-');
  static bool retiredOnVertex(String model) =>
      model.startsWith('imagen-3.') || model.startsWith('imagen-4.');
  static String modelName(ProviderConfig config, String id) {
    final name = googleRequestModelId(config, apiModelId(config, id));
    if (name == 'nano-banana-3' &&
        (config.vertexAI == true || _publicApi(config))) {
      return 'gemini-nano-banana-3';
    }
    return name;
  }

  @override
  MediaCapabilities capabilities(ProviderConfig provider, String modelId) {
    final id = geminiMediaName(modelName(provider, modelId));
    final imagen = isImagen(id);
    final banana3 = isNanoBanana3(id);
    final banana = banana3 || id.contains('nano-banana-2.1');
    final flashImage = id.startsWith('gemini-3.1-flash-image');
    final flashLite = id.startsWith('gemini-3.1-flash-lite-image');
    final proImage = id.startsWith('gemini-3-pro-image');
    return MediaCapabilities(
      aspectRatios: [
        'auto',
        '1:1',
        '16:9',
        '9:16',
        if (!imagen) ...['3:2', '2:3', '4:3', '3:4', '4:5', '5:4', '21:9'],
        if (imagen) ...['4:3', '3:4'],
        if (banana || flashImage) ...['1:4', '4:1', '1:8', '8:1'],
      ],
      // High-resolution Nano Banana 3 responses can take several minutes.
      requestTimeout: banana3 ? const Duration(minutes: 5) : null,
      maxPerRequest: imagen ? 4 : 1,
      variableImageCount: !imagen,
      layerCounts: banana3 ? const ['auto', '3', '4', '5', '6'] : const [],
      maxReferenceImages: imagen
          ? 0
          : id.startsWith('gemini-2.5')
          ? 3
          : 14,
      sizes: imagen
          ? id.startsWith('imagen-4.0-') && !id.contains('-fast-')
                ? const ['1K', '2K']
                : const []
          : id.startsWith('gemini-2.5') || flashLite
          ? const []
          : ['1K', '2K', '4K', if (banana3) '8K', if (flashImage) '512'],
      formats: imagen || banana3 ? const ['png', 'jpeg'] : const [],
      supportsTransparent: banana3,
      platformOptions: [
        if (!imagen && isGeminiImageModel(id))
          MediaParameter(
            'responseModalities',
            MediaParameterType.enumeration,
            choices: const ['image', 'mixed'],
            defaultValue: id.startsWith('gemini-2.5') ? 'mixed' : 'image',
          ),
        if (banana || flashImage || flashLite)
          MediaParameter(
            'thinkingLevel',
            MediaParameterType.enumeration,
            choices: ['auto', 'MINIMAL', if (banana) 'MEDIUM', 'HIGH'],
            defaultValue: 'auto',
          ),
        if (banana || flashImage || proImage)
          const MediaParameter(
            'googleSearch',
            MediaParameterType.boolean,
            defaultValue: false,
          ),
      ],
    );
  }

  @override
  Stream<MediaEvent> generate(
    MediaContext context,
    MediaRequest request,
  ) async* {
    final model = modelName(context.provider, request.modelId);
    final banana3 = isNanoBanana3(model);
    final vertex = context.provider.vertexAI == true;
    final route = await GoogleMediaRoute.resolve(
      context,
      globalByDefault: _globalOnly(model),
      apiBase: apiBasePath != null
          ? context.endpoint(apiBasePath!).toString()
          : compatibleBase || banana3 && !vertex && _publicApi(context.provider)
          ? context.nativeBase('v1beta')
          : null,
    );
    final imagen = isImagen(model);
    final resource = 'models/${Uri.encodeComponent(model)}';
    final size = request.parameters['size'];
    final format = request.parameters['format'];
    final headers = context.headers(request.modelId, auth: route.auth);
    final Map<String, dynamic> output;
    if (imagen) {
      output = await context.jsonRequest(
        'POST',
        context.endpoint('$resource:predict', base: route.base),
        headers: headers,
        body: context.body(request, {
          'instances': [
            {'prompt': request.prompt},
          ],
          'parameters': {
            'sampleCount': request.count,
            if (request.aspectRatio != 'auto')
              'aspectRatio': request.aspectRatio,
            if (size != null) 'sampleImageSize': size,
            if (format != null) 'outputOptions': {'mimeType': 'image/$format'},
          },
        }),
      );
      final predictions =
          (output['predictions'] as List?)?.whereType<Map>() ?? const [];
      final generated = [
        for (final value in predictions)
          if (value['bytesBase64Encoded'] case final String data
              when data.isNotEmpty)
            MediaResult(
              mime: value['mimeType'] as String? ?? 'image/png',
              base64: data,
            ),
      ];
      final reason = predictions
          .map((row) => row['raiFilteredReason'])
          .nonNulls
          .firstOrNull;
      if (generated.isEmpty && reason != null) {
        throw filteredMediaFailure('Image filtered', reason);
      }
      yield MediaOutput(generated);
      return;
    }

    final layers = request.parameters['layers'];
    final parts = <Map<String, dynamic>>[
      {
        'text': layers == null
            ? request.prompt
            : _layerPrompt(layers, request.prompt),
      },
    ];
    for (final reference in request.inputImages) {
      final image = await googleImageInput(reference);
      parts.add({
        'inlineData': {'mimeType': image.mime, 'data': image.base64},
      });
    }
    final fields = capabilities(
      context.provider,
      request.modelId,
    ).platformOptions;
    final background = request.parameters['background'];
    final imageConfig = <String, dynamic>{
      if (request.aspectRatio != 'auto') 'aspectRatio': request.aspectRatio,
      if (size != null) 'imageSize': size,
      if (banana3 &&
          background is String &&
          (background == 'transparent' || background == 'opaque'))
        'background': background.toUpperCase(),
    };
    final level = request.parameters['thinkingLevel'];
    final mixed =
        request.parameters['responseModalities'] == 'mixed' ||
        request.parameters['responseModalities'] == null &&
            geminiMediaName(model).startsWith('gemini-2.5');
    final body = context.body(request, {
      'contents': [
        {'role': 'user', 'parts': parts},
      ],
      if (request.parameters['googleSearch'] == true &&
          fields.any((field) => field.key == 'googleSearch'))
        'tools': [
          {'googleSearch': {}},
        ],
      'generationConfig': {
        'responseModalities': [if (mixed) 'TEXT', 'IMAGE'],
        if (level is String &&
            level != 'auto' &&
            fields.any(
              (field) =>
                  field.key == 'thinkingLevel' && field.choices.contains(level),
            ))
          'thinkingConfig': {'thinkingLevel': level},
        if (imageConfig.isNotEmpty) 'imageConfig': imageConfig,
      },
    });
    final config = body['generationConfig'];
    if (banana3 && config is Map<String, dynamic>) {
      if (layers != null) {
        // A transparent background would erase the opaque base layer.
        final image = config['imageConfig'];
        if (image is Map && image.containsKey('background')) {
          config['imageConfig'] = Map<String, dynamic>.from(image)
            ..remove('background');
        }
      }
      _applyImageFormat(config, format, vertex: vertex, layers: layers != null);
    }
    output = await context.jsonRequest(
      'POST',
      context.endpoint('$resource:generateContent', base: route.base),
      headers: headers,
      body: body,
    );
    final modalities = config is Map ? config['responseModalities'] : null;
    final showText = modalities is List && modalities.contains('TEXT');
    final candidates =
        (output['candidates'] as List?)?.whereType<Map>() ?? const [];
    final images = <MediaResult>[];
    final text = <String>[];
    final suggestions = <String, String>{}, sources = <String, String>{};
    for (final candidate in candidates) {
      final grounding = candidate['groundingMetadata'];
      if (grounding is Map) _readGrounding(grounding, suggestions, sources);
      final content = candidate['content'] as Map?;
      for (final part
          in (content?['parts'] as List? ?? const []).whereType<Map>()) {
        if (part['thought'] == true) continue;
        if (part['text'] case final String value
            when showText && value.trim().isNotEmpty) {
          text.add(value.trim());
        }
        final inline = part['inlineData'] ?? part['inline_data'];
        if (inline case {'data': final String data} when data.isNotEmpty) {
          final mime = inline['mimeType'] ?? inline['mime_type'] ?? 'image/png';
          if (mime is String && mime.startsWith('image/')) {
            images.add(MediaResult(mime: mime, base64: data));
          }
        } else {
          final file = part['fileData'] ?? part['file_data'];
          if (file is! Map) continue;
          final url = route.resultUri(file['fileUri'] ?? file['file_uri']);
          final mime = file['mimeType'] ?? file['mime_type'];
          if (url != null && mime is String && mime.startsWith('image/')) {
            images.add(
              MediaResult(
                mime: mime,
                url: url,
                downloadHeaders: route.resultHeaders(
                  url,
                  vertex: vertex,
                  headers: headers,
                ),
              ),
            );
          }
        }
      }
    }
    if (images.isEmpty) {
      final reason =
          (output['promptFeedback'] as Map?)?['blockReason'] ??
          candidates
              .map((row) => row['finishReason'])
              .where(
                const {
                  'SAFETY',
                  'IMAGE_SAFETY',
                  'IMAGE_PROHIBITED_CONTENT',
                }.contains,
              )
              .firstOrNull;
      if (reason != null) throw filteredMediaFailure('Image filtered', reason);
    }
    final note = CreationResponseNote(
      text: text.join('\n\n'),
      suggestions: suggestions,
      sources: sources,
    );
    yield MediaOutput(images, note: note.isEmpty ? null : note);
  }

  // Nano Banana 3 takes the desired layer count in the prompt, not a batch
  // count. Keep the user's original prompt in storage for reuse and retries.
  static String _layerPrompt(String count, String prompt) => [
    'Split the reference image into ${count == 'auto' ? '3 to 6' : count} aligned full-canvas PNG layers, including the background.',
    'Return the opaque background first, filling in the areas behind the foreground. Then return each foreground element on transparency, from back to front. Preserve the original canvas, position and scale so the layers stack to recreate the image.',
    if (prompt.isNotEmpty) prompt,
  ].join('\n');

  static String? imageBackground(Object? config) => switch (config) {
    {'imageConfig': {'background': final String value}} => value.toLowerCase(),
    _ => null,
  };

  // Vertex uses a MIME string in imageConfig. The Gemini API uses an enum
  // in responseFormat. Resolve transparency after model and request overrides.
  static void _applyImageFormat(
    Map<String, dynamic> config,
    Object? format, {
    required bool vertex,
    required bool layers,
  }) {
    final transparent = imageBackground(config) == 'transparent';
    final selected = layers || transparent ? 'png' : format;
    if (selected != 'png' && selected != 'jpeg') return;
    final section = vertex ? 'imageConfig' : 'responseFormat';
    final key = vertex ? 'imageOutputOptions' : 'image';
    final options = config[section];
    final image = options is Map ? options[key] : null;
    if (!layers &&
        !transparent &&
        image is Map &&
        image.containsKey('mimeType')) {
      return;
    }
    final mime = vertex
        ? 'image/$selected'
        : selected == 'png'
        ? 'IMAGE_PNG'
        : 'IMAGE_JPEG';
    CustomRequestMerger.applyBody(config, {
      section: {
        key: {'mimeType': mime},
      },
    });
  }

  static void _readGrounding(
    Map metadata,
    Map<String, String> suggestions,
    Map<String, String> sources,
  ) {
    final entry = metadata['searchEntryPoint'];
    if (entry is Map && entry['renderedContent'] is String) {
      for (final link
          in html
              .parseFragment(entry['renderedContent'] as String)
              .querySelectorAll('a[href]')) {
        final url = link.attributes['href']!;
        if (link.text.trim().isNotEmpty && CreationResponseNote.isWebUrl(url)) {
          suggestions[url] = link.text.trim();
        }
      }
    }
    if (suggestions.isEmpty && metadata['webSearchQueries'] is List) {
      for (final query
          in (metadata['webSearchQueries'] as List).whereType<String>()) {
        if (query.isNotEmpty) {
          final url = Uri.https('www.google.com', '/search', {'q': query});
          suggestions[url.toString()] = query;
        }
      }
    }
    if (metadata['groundingChunks'] case final List chunks) {
      for (final chunk in chunks.whereType<Map>()) {
        final web = chunk['web'];
        if (web is Map &&
            web['uri'] is String &&
            CreationResponseNote.isWebUrl(web['uri'] as String)) {
          final url = web['uri'] as String;
          sources[url] =
              web['title'] is String && (web['title'] as String).isNotEmpty
              ? web['title'] as String
              : url;
        }
      }
    }
  }
}
