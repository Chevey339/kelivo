import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/media_repository.dart';
import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/services/media/adapters/openai_images.dart';
import 'package:Kelivo/core/services/media/adapters/openai_videos.dart';
import 'package:Kelivo/core/services/media/media_adapter_resolver.dart';
import 'package:Kelivo/core/services/media/media_file_store.dart';
import 'package:Kelivo/core/services/media/media_generation_runner.dart';
import 'package:Kelivo/core/services/media/media_model_overrides.dart';
import 'package:Kelivo/core/services/media/media_models.dart';
import 'package:Kelivo/core/services/media/media_request.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as image;
import 'package:path/path.dart' as p;

import 'video_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const resolver = MediaAdapterResolver();
  const model = 'ideogram-ai/ideogram-4.6-dev';
  const host = 'console.tenstorrent.com';
  final provider = videoProvider('https://$host/v1/', model);
  const request = MediaRequest(
    modelId: model,
    mode: MediaMode.image,
    prompt: 'A car',
    aspectRatio: '9:16',
  );

  test('only the Console image route auto-selects Tenstorrent', () {
    final choice = resolveMediaModel(provider, model, MediaMode.image)!;
    expect(choice.spec.type, ModelType.image);
    expect(choice.spec.input, contains(Modality.image));
    expect(choice.spec.output, [Modality.image]);
    final caps = choice.capabilities;
    expect(caps.maxPerRequest, 1);
    expect(caps.aspectRatios, contains('9:16'));
    expect(caps.sizes, ['1K', '2K', '4K']);
    expect(caps.maxReferenceImages, 1);
    expect(resolver.hasModelData(provider, MediaMode.image, model), isTrue);
    final adapter = resolver.resolve(provider, MediaMode.image, modelId: model);
    expect(MediaAdapterResolver.protocolName(adapter, model), 'Tenstorrent');
    expect(
      resolver.resolve(provider, MediaMode.video, modelId: 'sora-2'),
      isA<OpenAiVideosAdapter>(),
    );
    expect(
      resolver.resolve(
        provider,
        MediaMode.image,
        modelId: model,
        protocol: MediaApiProtocol.openAiImage,
      ),
      isA<OpenAiImagesAdapter>(),
    );

    final other = provider.copyWith(
      baseUrl: 'https://$host.example/v1',
      modelOverrides: {
        model: {'type': 'image'},
      },
    );
    expect(
      resolver.resolve(other, MediaMode.image, modelId: model),
      isA<OpenAiImagesAdapter>(),
    );
  });

  test('queued jobs poll and download once per requested image', () async {
    final root = await Directory.systemTemp.createTemp('kelivo-tenstorrent-');
    addTearDown(() => root.delete(recursive: true));
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = MediaRepository(db);
    final bytes = image.encodePng(image.Image(width: 9, height: 16));
    var jobs = 0;
    var polls = 0;
    var downloads = 0;
    final runner = MediaGenerationRunner(
      repository: repository,
      files: MediaFileStore(
        directory: () async => Directory(p.join(root.path, 'generations')),
      ),
      delay: (_) async {},
      clientFactory: (_, _) => MockClient((req) async {
        if (req.url.host == 'cdn.test') {
          expect(req.headers['authorization'], isNull);
          return http.Response.bytes(bytes, 200);
        }
        expect(req.url.host, host);
        expect(req.headers['authorization'], 'Bearer fixture-key');
        if (req.method == 'POST') {
          expect(req.url.path, '/v1/image/jobs');
          expect(jsonDecode(req.body), {
            'model': model,
            'prompt': 'A car',
            'aspect_ratio': '9:16',
            'size': '2K',
            'seed': 42,
            'format': 'png',
            'magic_prompt': 'off',
          });
          return videoJson({'id': 'job-${++jobs}', 'status': 'queued'}, 202);
        }
        expect(req.method, 'GET');
        final task = '/v1/image/jobs/job-$jobs';
        if (req.url.path == task) {
          polls++;
          if (polls == 1) return http.Response('', 503);
          return videoJson({'status': polls == 2 ? 'running' : 'completed'});
        }
        expect(req.url.path, '$task/download');
        downloads++;
        return http.Response(
          '',
          302,
          headers: {'location': 'https://cdn.test/result.png'},
        );
      }),
    );
    addTearDown(runner.shutdown);
    final ticket = await runner.enqueue(
      provider: provider,
      request: request.copyWith(
        count: 2,
        parameters: {
          'size': '2K',
          'seed': 42,
          'format': 'png',
          'magic_prompt': 'off',
        },
      ),
    );
    expect(await ticket.completed, GenerationStatus.succeeded);
    expect((jobs, polls, downloads), (2, 4, 2));
    final items = await repository.itemsForBatch(ticket.batchId);
    expect(items, hasLength(2));
    expect(items.first.mime, 'image/png');
    expect((items.first.width, items.first.height), (9, 16));
  });

  test('an aliased model preserves the configured reference order', () async {
    final cfg = provider.copyWith(
      baseUrl: 'https://$host',
      models: ['edit'],
      modelOverrides: {
        'edit': {
          'apiModelId': model,
          'media': {'maxReferences': 2},
        },
      },
    );
    final choice = resolveMediaModel(cfg, 'edit', MediaMode.image)!;
    expect(choice.capabilities.maxReferenceImages, 2);
    final dir = await Directory.systemTemp.createTemp('kelivo-tenstorrent-');
    addTearDown(() => dir.delete(recursive: true));
    final first = await File(
      p.join(dir.path, 'first.png'),
    ).writeAsBytes([1, 2, 3]);
    final second = await File(p.join(dir.path, 'second.jpg')).writeAsBytes([4]);
    final client = MockClient((req) async {
      expect(req.url.path, '/v1/image/jobs');
      expect(jsonDecode(req.body), {
        'model': model,
        'prompt': 'Change color',
        'aspect_ratio': 'adaptive',
        'images': ['data:image/png;base64,AQID', 'data:image/jpeg;base64,BA=='],
      });
      return videoJson({'id': 'edit-id', 'status': 'completed'});
    });
    addTearDown(client.close);
    final adapter = resolver.resolve(cfg, MediaMode.image, modelId: 'edit')!;
    final events = await adapter
        .generate(
          videoContext(cfg, client),
          MediaRequest(
            modelId: 'edit',
            mode: MediaMode.image,
            prompt: 'Change color',
            references: [
              MediaReference(first.path),
              MediaReference(second.path),
            ],
          ),
        )
        .toList();
    expect(events.first, isA<MediaTaskAccepted>());
    final output = events.whereType<MediaOutput>().single.results.single;
    expect(
      output.url.toString(),
      'https://$host/v1/image/jobs/edit-id/download',
    );
  });

  test('cancelling an accepted job stops polling', () async {
    final adapter = resolver.resolve(
      provider,
      MediaMode.image,
      modelId: model,
    )!;
    final client = MockClient((req) async {
      expect(req.method, 'POST');
      return videoJson({'id': 'job', 'status': 'queued'}, 202);
    });
    addTearDown(client.close);
    final context = videoContext(provider, client);
    await expectLater(
      adapter.generate(context, request).forEach((event) {
        expect(event, isA<MediaTaskAccepted>());
        context.cancelToken.cancel();
      }),
      throwsA(predicate((error) => error == context.cancelToken.cancelError)),
    );
  });

  test(
    'missing job IDs and terminal failures stop without submitting another job',
    () async {
      final adapter = resolver.resolve(
        provider,
        MediaMode.image,
        modelId: model,
      )!;
      for (final status in [null, 'failed', 'cancelled', 'unknown']) {
        var calls = 0;
        final client = MockClient((req) async {
          calls++;
          if (calls == 1) {
            return videoJson({
              'status': 'queued',
              if (status != null) 'id': 'job',
            }, 202);
          }
          expect(req.method, 'GET');
          expect(calls, 2);
          return videoJson({'status': status});
        });
        addTearDown(client.close);
        await expectLater(
          adapter
              .generate(videoContext(provider, client), request)
              .drain<void>(),
          throwsA(isA<MediaFailure>()),
        );
        expect(calls, status == null ? 1 : 2);
      }
    },
  );
}
