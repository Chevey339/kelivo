import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/media/adapters/openai_images.dart';
import 'package:Kelivo/core/services/media/media_adapter.dart';
import 'package:Kelivo/core/services/media/media_adapter_resolver.dart';
import 'package:Kelivo/core/services/media/media_request.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as image;

const _model = 'gpt-image-2';
const _adapter = OpenAiImagesAdapter();
const _image = MediaRequest(
  modelId: _model,
  mode: MediaMode.image,
  prompt: 'A watercolor tree',
  aspectRatio: '3:2',
);

MediaContext _context(
  String baseUrl,
  http.Client client, {
  OAuthProvider? oauth,
}) => MediaContext(
  provider: ProviderConfig(
    id: 'provider',
    name: 'Test Images',
    baseUrl: baseUrl,
    apiKey: 'fixture',
    enabled: true,
    models: const [_model],
    oauthProvider: oauth,
    promptCacheKeyEnabled: true,
  ),
  client: client,
  apiKey: 'fixture',
  cancelToken: CancelToken(),
  requestId: 'media-turn-fixture',
);

void main() {
  test(
    'high-resolution choices follow the upstream GPT Image model and ratio',
    () {
      final provider = ProviderConfig.defaultsFor('OpenAI');
      const resolver = MediaAdapterResolver();
      for (final model in [
        _model,
        'gpt-image-2-2026-04-21',
        'gpt-image-2.5-flare',
        'openai/gpt-image-2.5-sunburst-2026-09-08',
        'gpt-image-2.6-flare',
        'gpt-image-2.6-sunburst',
      ]) {
        // Model settings can use a local alias and restrict the visible sizes.
        final aliased = provider.copyWith(
          modelOverrides: {
            'art': {
              'apiModelId': model,
              'media': {
                'protocol': 'openAiImage',
                'sizes': ['2K', '4K'],
              },
            },
          },
        );
        expect(
          resolver.hasModelData(aliased, MediaMode.image, 'art'),
          isTrue,
          reason: model,
        );
        final caps = resolver.capabilities(aliased, MediaMode.image, 'art')!;
        expect(caps.sizesForRatio('9:16'), ['2K', '4K'], reason: model);
        expect(caps.sizesForRatio('1:1'), ['2K'], reason: model);
      }
      for (final model in [
        'gpt-image-1.5',
        'gpt-image-1-mini',
        'gpt-image-2-custom',
        'gemini-nano-banana-2.1',
      ]) {
        final caps = _adapter.capabilities(provider, model);
        expect(caps.sizes, [
          '1024x1024',
          '1536x1024',
          '1024x1536',
        ], reason: model);
        expect(caps.aspectRatios, isNot(contains('16:9')), reason: model);
      }
    },
  );

  test(
    'OpenAI Images sends concrete dimensions for the selected preset and ratio',
    () async {
      final sizes = <String?>[];
      final client = MockClient((request) async {
        sizes.add(jsonDecode(request.body)['size'] as String?);
        return http.Response('{"data":[{"b64_json":"ZmluYWw="}]}', 200);
      });
      final context = _context('https://api.openai.com/v1', client);
      final caps = _adapter.capabilities(context.provider, _model);
      for (final ratio in caps.aspectRatios) {
        for (final preset in caps.sizesForRatio(ratio)) {
          final pixels = caps.imageSizePresets[preset]?[ratio];
          if (pixels == null) continue;
          final dimensions = pixels.split('x').map(int.parse).toList();
          final width = dimensions.first, height = dimensions.last;
          expect(width % 16, 0);
          expect(height % 16, 0);
          expect(width, lessThanOrEqualTo(3840));
          expect(height, lessThanOrEqualTo(3840));
          expect(width * height, inInclusiveRange(655360, 8294400));
          if (ratio != 'auto') {
            final parts = ratio.split(':').map(int.parse).toList();
            expect(
              width * parts.last,
              height * parts.first,
              reason: '$ratio $preset',
            );
          }
        }
      }
      for (final (ratio, preset, expected) in [
        ('auto', null, null),
        ('auto', '4K', '3840x2160'),
        ('1:1', '2K', '2048x2048'),
        ('16:9', '2K', '2048x1152'),
        ('9:16', '2K', '1152x2048'),
        ('16:9', '4K', '3840x2160'),
        ('9:16', '4K', '2160x3840'),
        ('9:16', null, '864x1536'),
        ('auto', '1024x1536', '1024x1536'),
        ('1:1', '1536x1024', '1536x1024'),
      ]) {
        final request = MediaRequest(
          modelId: _model,
          mode: MediaMode.image,
          prompt: _image.prompt,
          aspectRatio: ratio,
          parameters: {if (preset != null) 'size': preset},
        );
        await _adapter.generate(context, request).toList();
        expect(sizes.last, expected, reason: '$ratio $preset');
      }
      await expectLater(
        _adapter
            .generate(context, _image.copyWith(parameters: {'size': '4K'}))
            .toList(),
        throwsA(
          isA<MediaFailure>().having(
            (error) => error.kind,
            'kind',
            MediaFailureKind.parameters,
          ),
        ),
      );
    },
  );

  test(
    'new output options follow the upstream model and the effective format',
    () async {
      final provider = ProviderConfig.defaultsFor('OpenAI');
      final newer = _adapter.capabilities(provider, 'gpt-image-2.6-sunburst');
      final older = _adapter.capabilities(provider, 'gpt-image-2.5-flare');
      expect(newer.formats, containsAll(['gif', 'svg']));
      expect(older.formats, isNot(contains('gif')));
      expect(older.qualities, containsAll(['max', 'xhigh']));
      expect(
        older.platformOptions.map((field) => field.key),
        isNot(contains('complexity')),
      );
      expect(
        newer.formatsFor(editing: true, transparent: false),
        isNot(contains('svg')),
      );
      expect(newer.formatsFor(editing: false, transparent: true), [
        'png',
        'webp',
      ]);
      expect(OpenAiImagesAdapter.customDimensions(' 1536 × 864 '), '1536x864');
      expect(OpenAiImagesAdapter.customDimensions('512x512'), isNull);
      expect(
        OpenAiImagesAdapter.customDimensions('512x512', gif: true),
        '512x512',
      );
      expect(OpenAiImagesAdapter.customDimensions('4096x4096'), isNull);

      late Map<String, dynamic> body;
      final client = MockClient((req) async {
        body = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response('{"data":[{"b64_json":"AQID"}]}', 200);
      });
      final context = _context('https://api.openai.com/v1', client);
      Future<String> send(Map<String, dynamic> params) async {
        final events = await _adapter
            .generate(
              context,
              MediaRequest(
                modelId: 'gpt-image-2.6-sunburst',
                prompt: 'Draw',
                mode: MediaMode.image,
                aspectRatio: '16:9',
                parameters: params,
              ),
            )
            .toList();
        return (events.single as MediaOutput).results.single.mime;
      }

      expect(
        await send({
          'size': '1K',
          'quality': 'max',
          'complexity': 'low',
          'format': 'webp',
          'moderation': 'low',
          'output_compression': 0,
          'frame_count': 8,
        }),
        'image/webp',
      );
      expect(body, containsPair('size', '1536x864'));
      expect(body, containsPair('quality', 'max'));
      expect(body, containsPair('complexity', 'low'));
      expect(body, containsPair('moderation', 'low'));
      expect(body, containsPair('output_compression', 0));
      expect(body.containsKey('frame_count'), isFalse);
      expect(
        await send({
          'format': 'webp',
          'output_compression': 80,
          'frame_count': 8,
          'frame_duration_ms': 120,
          'extra': {
            'output_format': 'gif',
            'stream': true,
            'partial_images': 3,
          },
        }),
        'image/gif',
      );
      expect(body, containsPair('frame_count', 8));
      expect(body, containsPair('frame_duration_ms', 120));
      expect(
        body.keys,
        isNot(
          contains(anyOf('stream', 'partial_images', 'output_compression')),
        ),
      );
      expect(
        await send({
          'format': 'svg',
          'extra': {'frame_count': 4},
        }),
        'image/svg+xml',
      );
      expect(
        body.keys,
        isNot(contains(anyOf('frame_count', 'stream', 'partial_images'))),
      );
      expect(
        await send({'format': 'gif', 'background': 'transparent'}),
        'image/png',
      );
      await expectLater(
        _adapter
            .generate(
              context,
              const MediaRequest(
                modelId: 'gpt-image-2.6-sunburst',
                prompt: 'Edit',
                mode: MediaMode.image,
                references: [MediaReference('unused')],
                parameters: {'format': 'svg'},
              ),
            )
            .toList(),
        throwsA(isA<MediaFailure>()),
      );
    },
  );

  test(
    'GPT image edits send a still frame for GIF references on both transports',
    () async {
      final dir = await Directory.systemTemp.createTemp('kelivo-edit-gif-');
      addTearDown(() => dir.delete(recursive: true));
      final animation = image.fill(
        image.Image(width: 8, height: 8),
        color: image.ColorRgb8(255, 0, 0),
      );
      animation.addFrame(image.Image(width: 8, height: 8));
      final file = await File(
        '${dir.path}/animation.gif',
      ).writeAsBytes(image.encodeGif(animation));
      for (final host in ['api.openai.com', 'gateway.example']) {
        final client = MockClient.streaming((req, stream) async {
          final bytes = await stream.toBytes();
          if (host == 'api.openai.com') {
            final body = jsonDecode(utf8.decode(bytes));
            final uri = UriData.parse(body['images'][0]['image_url'] as String);
            expect(uri.mimeType, 'image/png');
            final frame = image.decodePng(uri.contentAsBytes())!;
            expect((frame.numFrames, frame.getPixel(0, 0).r), (1, 255));
          } else {
            final multipart = latin1.decode(bytes);
            expect(multipart, contains('filename="frame.png"'));
            expect(
              multipart.toLowerCase(),
              contains('content-type: image/png'),
            );
          }
          return http.StreamedResponse(
            Stream.value(utf8.encode('{"data":[{"b64_json":"AQID"}]}')),
            200,
          );
        });
        final context = _context('https://$host/v1', client);
        await _adapter
            .generate(
              context,
              _image.copyWith(references: [MediaReference(file.path)]),
            )
            .drain<void>();
      }
      expect(image.decodeGif(await file.readAsBytes())!.numFrames, 2);
    },
  );

  test('official image stream emits partial and completed images', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/images/generations');
      expect(request.headers['authorization'], 'Bearer fixture');
      final body = jsonDecode(request.body) as Map;
      expect(body['size'], '1536x1024');
      expect(body['stream'], true);
      expect(body['partial_images'], 2);
      expect(body.containsKey('prompt_cache_key'), isFalse);
      return http.Response(
        'data: {"type":"image_generation.partial_image","b64_json":"cHJldmlldw=="}\n\n'
        'data: {"type":"image_generation.completed","b64_json":"ZmluYWw="}\n\n',
        200,
        headers: {'content-type': 'text/event-stream'},
      );
    });
    final events = await _adapter
        .generate(_context('https://api.openai.com/v1', client), _image)
        .toList();
    expect(events, hasLength(2));
    expect((events.first as MediaPreview).base64, 'cHJldmlldw==');
    expect((events.last as MediaOutput).results.single.base64, 'ZmluYWw=');
  });

  test('stream moderation and incomplete streams produce typed errors', () async {
    for (final (data, kind) in [
      (
        'data: {"type":"error","error":{"code":"content_policy_violation"}}\n\n',
        MediaFailureKind.rejected,
      ),
      ('data: [DONE]\n\n', MediaFailureKind.invalidResponse),
    ]) {
      final client = MockClient(
        (_) async => http.Response(
          data,
          200,
          headers: {'content-type': 'text/event-stream'},
        ),
      );
      await expectLater(
        _adapter
            .generate(_context('https://api.openai.com/v1', client), _image)
            .toList(),
        throwsA(
          isA<MediaFailure>().having((failure) => failure.kind, 'kind', kind),
        ),
      );
    }
  });

  test('Codex edits use a JSON data URI and an image turn ID', () async {
    final directory = await Directory.systemTemp.createTemp('codex-image-test');
    addTearDown(() => directory.delete(recursive: true));
    final reference = await File(
      '${directory.path}/reference.png',
    ).writeAsString('pixels');
    final client = MockClient((request) async {
      expect(
        request.url.toString(),
        '${OAuthProvider.chatgpt.baseUrl}/images/edits',
      );
      expect(request.headers['x-codex-image-turn-id'], 'media-turn-fixture');
      final body = jsonDecode(request.body) as Map;
      expect(body['model'], _model);
      expect(body['images'], [
        {'image_url': 'data:image/png;base64,cGl4ZWxz'},
      ]);
      expect(body.containsKey('n'), isFalse);
      expect(body.containsKey('stream'), isFalse);
      return http.Response('{"data":[{"b64_json":"ZmluYWw="}]}', 200);
    });
    final events = await _adapter
        .generate(
          _context(
            OAuthProvider.chatgpt.baseUrl,
            client,
            oauth: OAuthProvider.chatgpt,
          ),
          _image.copyWith(references: [MediaReference(reference.path)]),
        )
        .toList();
    expect((events.single as MediaOutput).results.single.base64, 'ZmluYWw=');
  });

  for (final (model, fieldName, referenceLimit) in [
    (_model, 'image[]', 16),
    ('openai/gpt-image-2', 'image', 1),
  ]) {
    test(
      'compatible $model edits keep their multipart field and accept a result URL',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'compatible-image-test',
        );
        addTearDown(() => directory.delete(recursive: true));
        final reference = await File(
          '${directory.path}/reference.png',
        ).writeAsString('pixels');
        final client = MockClient.streaming((request, body) async {
          expect(request.url.path, '/v1/images/edits');
          expect(
            request.headers['content-type'],
            startsWith('multipart/form-data; boundary='),
          );
          final fields = await utf8.decoder.bind(body).join();
          expect(
            fields,
            contains('name="$fieldName"; filename="reference.png"'),
          );
          expect(fields, contains('name="prompt"'));
          expect(fields, contains(_image.prompt));
          expect(fields, contains('name="size"\r\n\r\n2016x1344\r\n'));
          return http.StreamedResponse(
            Stream.value(
              utf8.encode('{"data":[{"url":"https://result.test/image.png"}]}'),
            ),
            200,
          );
        });
        final context = _context('https://gateway.test/v1', client);
        expect(
          _adapter.capabilities(context.provider, model).maxReferences,
          referenceLimit,
        );
        final events = await _adapter
            .generate(
              context,
              MediaRequest(
                modelId: model,
                mode: MediaMode.image,
                prompt: _image.prompt,
                aspectRatio: _image.aspectRatio,
                references: [MediaReference(reference.path)],
                parameters: {'size': '2K'},
              ),
            )
            .toList();
        expect(
          (events.single as MediaOutput).results.single.url?.host,
          'result.test',
        );
      },
    );
  }
}
