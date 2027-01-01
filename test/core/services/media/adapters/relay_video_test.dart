import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/media/media_adapter_resolver.dart';
import 'package:Kelivo/core/services/media/media_model_overrides.dart';
import 'package:Kelivo/core/services/media/media_models.dart';
import 'package:Kelivo/core/services/media/media_request.dart';
import 'package:Kelivo/core/services/model_spec/model_list_metadata_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'video_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  const base = 'https://relay.example/proxy/v1/?tenant=test';
  const kling = 'kling-video-v4',
      flash = 'kling-video-v4-flash',
      preview = 'kling-video-v4.5-preview',
      h3 = 'MiniMax-H3';
  const resolver = MediaAdapterResolver();
  const video = MediaMode.video;
  final cache = ModelListMetadataCache.instance;

  ProviderConfig manual(String id, MediaApiProtocol protocol) =>
      videoProvider(base, id).copyWith(
        modelOverrides: {
          id: {
            'media': {'protocol': protocol.name},
          },
        },
      );

  Future<List<MediaEvent>> generate(
    ProviderConfig cfg,
    MediaRequest request,
    MockClientHandler handler,
  ) {
    final adapter = resolver.resolve(cfg, video, modelId: request.modelId)!;
    return adapter
        .generate(videoContext(cfg, MockClient(handler)), request)
        .toList();
  }

  test(
    'video discovery follows the upstream ID, manual choices and refreshes',
    () async {
      final cfg = videoProvider(base, kling).copyWith(
        models: [kling, h3, 'alias'],
        modelOverrides: const {
          'alias': {'apiModelId': flash},
        },
      );
      addTearDown(() => cache.clearProvider(cfg.id));
      String? route(ProviderConfig p, String id) =>
          MediaAdapterResolver.protocolName(
            resolver.resolve(p, video, modelId: id),
            id,
          );
      expect(route(cfg, kling), 'OpenAI Videos');
      await (await cache.startRefresh(cfg))(const [
        (
          id: kling,
          json: {
            'supported_endpoint_types': ['Text to video', 'Image to video'],
          },
        ),
        (
          id: flash,
          json: {
            'supported_endpoint_types': [
              'Image to video',
              'Text to video',
              'omni-video',
            ],
          },
        ),
        (
          id: h3,
          json: {
            'supported_endpoint_types': ['hailuo-video'],
          },
        ),
      ]);
      expect(route(cfg, kling), MediaApiProtocol.klingVideo.label);
      expect(route(cfg, 'alias'), MediaApiProtocol.klingVideo.label);
      expect(route(cfg, h3), MediaApiProtocol.miniMaxVideo.label);
      expect(
        resolveMediaModel(cfg, kling, video)?.capabilities.durations.last,
        30,
      );
      final caps = resolver.capabilities(cfg, video, 'alias')!;
      expect(caps.durations.last, 20);
      expect(caps.resolutions, ['720p']);
      expect(caps.frameRoles, [MediaReferenceRole.firstFrame]);
      expect(
        route(manual(kling, MediaApiProtocol.newApiVideo), kling),
        'New API /video/generations',
      );
      expect(
        route(manual(h3, MediaApiProtocol.openAiVideo), h3),
        'OpenAI Videos',
      );
      expect(
        route(cfg.copyWith(baseUrl: 'https://other.example/v1'), kling),
        'OpenAI Videos',
      );
      await (await cache.startRefresh(cfg))(const [(id: kling, json: {})]);
      expect(route(cfg, kling), 'OpenAI Videos');
    },
  );

  test('manual protocol selection does not declare an unknown model known', () {
    for (final (id, protocol) in [
      ('minimax-h3-z', MediaApiProtocol.miniMaxVideo),
      ('$preview-extra', MediaApiProtocol.klingVideo),
      (kling, MediaApiProtocol.miniMaxVideo),
      (h3, MediaApiProtocol.klingVideo),
    ]) {
      expect(resolver.hasModelData(manual(id, protocol), video, id), isFalse);
    }
  });

  test(
    'Kling 4.5 Preview discovery uses the exact upstream model and endpoints',
    () async {
      const upstream = 'relay/KLING-VIDEO-V4.5-PREVIEW';
      const endpoints = ['Image to video', 'Text to video'];
      final cfg = videoProvider(base, 'alias').copyWith(
        modelOverrides: const {
          'alias': {'apiModelId': upstream},
        },
      );
      addTearDown(() => cache.clearProvider(cfg.id));
      await (await cache.startRefresh(cfg))(const [
        (id: upstream, json: {'supported_endpoint_types': endpoints}),
      ]);
      expect(resolver.hasModelData(cfg, video, 'alias'), isTrue);
      final caps = resolver.capabilities(cfg, video, 'alias')!;
      expect(caps.resolutions, ['1080p', '480p']);
      expect(caps.durations, [for (var s = 3; s <= 45; s++) s]);
      expect(
        caps.aspectRatios,
        unorderedEquals(['16:9', '9:16', '1:1', '21:9', '4:3', '3:4', 'auto']),
      );
      expect(caps.frameRoles, [
        MediaReferenceRole.firstFrame,
        MediaReferenceRole.lastFrame,
      ]);
      expect(caps.framesUseAutomaticRatio, isTrue);
      expect(
        MediaApiProtocol.advertisedRelayVideo(preview, [
          ...endpoints,
          'OpenAI video format',
        ]),
        isNull,
      );
      expect(
        MediaApiProtocol.advertisedRelayVideo('$preview-extra', endpoints),
        isNull,
      );
    },
  );

  test(
    'Kling 4.5 Preview uses resolution and adaptive framing while older models keep mode',
    () async {
      for (final (id, resolution, ratio, expected) in [
        (
          preview,
          null,
          'auto',
          {'resolution': '1080p', 'aspect_ratio': 'adaptive'},
        ),
        (preview, '480p', '4:3', {'resolution': '480p', 'aspect_ratio': '4:3'}),
        ('kling-v3', '1080p', 'auto', {'mode': 'pro'}),
      ]) {
        final cfg = manual(id, MediaApiProtocol.klingVideo);
        final request = MediaRequest(
          mode: video,
          modelId: id,
          prompt: 'drifting clouds',
          durationSec: 10,
          resolution: resolution,
          aspectRatio: ratio,
        );
        final bodies = <Object?>[];
        await expectLater(
          generate(cfg, request, (r) async {
            expect(r.url.path, '/proxy/kling/v1/videos/text2video');
            bodies.add(jsonDecode(r.body));
            return videoJson({'code': 1001}, 400);
          }),
          throwsA(isA<MediaFailure>()),
        );
        expect(bodies.single, {
          'model_name': id,
          'prompt': request.prompt,
          'duration': '10',
          ...expected,
        });
      }
    },
  );

  test(
    'TokenDance and native MiniMax keep their own labels and paths',
    () async {
      for (final (baseUrl, id, label, path) in [
        (
          'https://tokendance.space/gateway/v1',
          'kling-4.0-flash',
          'Kling',
          '/gateway/kling/v2/text2video',
        ),
        ('https://api.minimax.io/v1', h3, 'MiniMax', '/v2/video_generation'),
      ]) {
        final cfg = videoProvider(baseUrl, id);
        final adapter = resolver.resolve(cfg, video, modelId: id)!;
        expect(MediaAdapterResolver.protocolName(adapter, id), label);
        final paths = <String>[];
        await expectLater(
          generate(cfg, videoRequest(id), (r) async {
            paths.add(r.url.path);
            return videoJson({'error': 'invalid'}, 400);
          }),
          throwsA(isA<MediaFailure>()),
        );
        expect(paths, [path]);
      }
    },
  );

  for (final (id, withFrames, resolution) in [
    (flash, false, '720p'),
    (kling, true, '4k'),
    (preview, true, '1080p'),
  ]) {
    final route = withFrames ? 'image2video' : 'text2video';
    test('$id $route submits once and polls the matching task', () async {
      final cfg = manual(id, MediaApiProtocol.klingVideo);
      final frames = <MediaReference>[];
      if (withFrames) {
        final dir = await Directory.systemTemp.createTemp('kling-frames');
        addTearDown(() => dir.delete(recursive: true));
        for (final role in [
          MediaReferenceRole.firstFrame,
          MediaReferenceRole.lastFrame,
        ]) {
          final file = await File(
            '${dir.path}/${role.name}.png',
          ).writeAsString(role.name);
          frames.add(MediaReference(file.path, role: role));
        }
      }
      final request = MediaRequest(
        mode: video,
        modelId: id,
        prompt: 'drifting clouds',
        negativePrompt: 'blur',
        durationSec: 8,
        resolution: resolution,
        aspectRatio: '21:9',
        references: frames,
        parameters: const {
          'extra': {'external_task_id': 'custom'},
        },
      );
      var posts = 0, polls = 0;
      final events = await generate(cfg, request, (r) async {
        expect(r.headers['authorization'], 'Bearer fixture-key');
        expect(r.url.query, 'tenant=test');
        final path = '/proxy/kling/v1/videos/$route';
        if (r.method == 'POST') {
          posts++;
          expect(r.url.path, path);
          expect(jsonDecode(r.body), {
            'model_name': id,
            'prompt': request.prompt,
            'negative_prompt': 'blur',
            'duration': '8',
            'resolution': request.resolution,
            'external_task_id': 'custom',
            if (!withFrames) 'aspect_ratio': '21:9',
            if (withFrames) ...{
              'image': base64Encode(utf8.encode('firstFrame')),
              'image_tail': base64Encode(utf8.encode('lastFrame')),
            },
          });
          return videoJson({
            'code': 0,
            'data': {'task_id': 'a/b', 'task_status': 'submitted'},
          });
        }
        expect(r.method, 'GET');
        expect(r.url.path, '$path/a%2Fb');
        return videoJson({
          'code': 0,
          'data': ++polls == 1
              ? {'task_status': 'processing'}
              : {
                  'task_status': 'succeed',
                  'task_result': {
                    'videos': [
                      {
                        'url': 'https://cdn.example/result.mp4',
                        'duration': '8.5',
                      },
                    ],
                  },
                },
        });
      });
      expect((posts, polls), (1, 2));
      final result = events.whereType<MediaOutput>().single.results.single;
      expect(result.url?.host, 'cdn.example');
      expect(result.downloadHeaders, isEmpty);
      expect(result.durationMs, 8500);
    });
  }

  test(
    'Kling rejects failed or malformed tasks without submitting again',
    () async {
      final cfg = manual(flash, MediaApiProtocol.klingVideo);
      for (final response in [
        {'status': 'failed', 'error': 'provider rejected request'},
        {
          'data': {'task_status': 'failed', 'task_status_msg': 'failed'},
        },
        {
          'data': {
            'task_status': 'succeed',
            'task_result': {'videos': []},
          },
        },
        {'code': 1001, 'message': 'invalid parameters'},
      ]) {
        final methods = <String>[];
        await expectLater(
          generate(cfg, videoRequest(flash), (r) async {
            methods.add(r.method);
            return r.method == 'POST'
                ? videoJson({
                    'data': {'task_id': '123'},
                  })
                : videoJson(response);
          }),
          throwsA(isA<MediaFailure>()),
        );
        expect(methods, ['POST', 'GET']);
      }
    },
  );

  test('Kling checks the 10 MiB frame limit before submitting', () async {
    final dir = await Directory.systemTemp.createTemp('kling-limit');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/large.png');
    final handle = await file.open(mode: FileMode.write);
    await handle.truncate(10 * 1024 * 1024 + 1);
    await handle.close();
    final request = videoRequest(
      kling,
      frames: [MediaReference(file.path, role: MediaReferenceRole.firstFrame)],
    );
    await expectLater(
      generate(
        manual(kling, MediaApiProtocol.klingVideo),
        request,
        (_) async => fail('unexpected request'),
      ),
      throwsA(
        isA<MediaFailure>().having(
          (e) => e.kind,
          'kind',
          MediaFailureKind.referenceTooLarge,
        ),
      ),
    );
  });

  test('MiniMax H3 uses the relay prefix for V2 submission and poll', () async {
    final cfg = manual(h3, MediaApiProtocol.miniMaxVideo);
    final caps = resolveMediaModel(cfg, h3, video)!.capabilities;
    expect(caps.resolutions, ['768p', '2K']);
    final request = videoRequest(h3).withCurrentVideoOptions(caps);
    final events = await generate(cfg, request, (r) async {
      expect(r.headers['authorization'], 'Bearer fixture-key');
      expect(r.url.query, 'tenant=test');
      if (r.method == 'POST') {
        expect(r.url.path, '/proxy/minimax/v2/video_generation');
        expect(jsonDecode(r.body), {
          'model': h3,
          'content': [
            {'type': 'text', 'text': request.prompt},
          ],
          'ratio': '16:9',
          'resolution': '768P',
          'duration': 8,
        });
        return videoJson({'task_id': 'test'});
      }
      expect(r.url.path, '/proxy/minimax/v2/query/video_generation/test');
      return videoJson({
        'task': {
          'status': 'succeeded',
          'content': {'url': 'https://cdn.example/movie.mp4'},
        },
      });
    });
    final result = events.whereType<MediaOutput>().single.results.single;
    expect(result.url?.path, '/movie.mp4');
    expect(result.downloadHeaders, isEmpty);
  });
}
