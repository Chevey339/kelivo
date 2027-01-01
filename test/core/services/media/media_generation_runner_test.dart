import '../../../support/fal_catalog_fixture.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/media_repository.dart';
import 'package:Kelivo/core/database/usage_ledger_repository.dart';
import 'package:Kelivo/core/services/usage/usage_recorder.dart';
import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/models/creation_response_note.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/media/media_file_store.dart';
import 'package:Kelivo/core/services/media/media_adapter.dart';
import 'package:Kelivo/core/services/media/media_generation_runner.dart';
import 'package:Kelivo/core/utils/model_cost.dart' show ModelCost;
import 'package:Kelivo/core/services/media/media_adapter_resolver.dart';
import 'package:Kelivo/core/services/media/adapters/veo_video.dart';
import 'package:Kelivo/core/services/media/media_request.dart';
import 'package:Kelivo/core/services/network/dio_http_client.dart';
import 'package:Kelivo/core/services/network/provider_http_exception.dart';
import 'package:Kelivo/core/services/storage/storage_usage_service.dart';
import 'package:Kelivo/utils/kelivo_file_uri.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';
import 'package:dio/dio.dart'
    show CancelToken, DioException, DioExceptionType, RequestOptions;
import 'package:drift/native.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as image;
import 'package:path/path.dart' as p;

class _HeldEnqueueRepository extends MediaRepository {
  _HeldEnqueueRepository(super.database);

  final entered = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> enqueue(
    GenerationBatchRowsCompanion batch, {
    GenerationTopicRowsCompanion? topic,
  }) async {
    entered.complete();
    await release.future;
    await super.enqueue(batch, topic: topic);
  }
}

class _RejectDeleteRepository extends MediaRepository {
  _RejectDeleteRepository(super.database);

  @override
  Future<void> deleteBatch(String id) async => throw StateError('write failed');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final png = base64Encode(image.encodePng(image.Image(width: 12, height: 8)));
  const model = 'gpt-image-2';
  late AppDatabase database;
  late MediaRepository repository;
  late MediaFileStore files;
  late Directory root;
  ProviderConfig provider(String id) => ProviderConfig(
    id: id,
    name: id,
    baseUrl: 'https://example.test/v1',
    apiKey: 'fixture-key',
    enabled: true,
    models: const [model],
    providerType: ProviderKind.openai,
  );
  const request = MediaRequest(
    modelId: model,
    mode: MediaMode.image,
    prompt: 'An orange cat',
    count: 12,
    aspectRatio: '3:2',
  );
  String success(int count) => jsonEncode({
    'data': [
      for (var index = 0; index < count; index++) {'b64_json': png},
    ],
  });
  http.Response geminiImages(
    Iterable<String> images, {
    bool download = false,
  }) => http.Response(
    jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              for (final data in images)
                {
                  'inlineData': {'mimeType': 'image/png', 'data': data},
                },
              if (download)
                {
                  'fileData': {
                    'mimeType': 'image/png',
                    'fileUri': 'https://cdn.test/layer.png',
                  },
                },
            ],
          },
        },
      ],
    }),
    200,
  );

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    repository = MediaRepository(database);
    root = await Directory.systemTemp.createTemp('kelivo-creation-');
    files = MediaFileStore(
      directory: () async => Directory(p.join(root.path, 'generations')),
    );
  });

  tearDown(() async {
    await database.close();
    await root.delete(recursive: true);
  });

  UsageLedgerRepository attachLedger() {
    final ledger = UsageLedgerRepository(database);
    UsageRecorder.instance.attach(ledger);
    addTearDown(UsageRecorder.instance.detach);
    return ledger;
  }

  test(
    'video retry reuses the managed clip and requests fresh links without storing credentials',
    () async {
      const model = 'MiniMax-H3';
      final config = provider(
        'mini',
      ).copyWith(baseUrl: 'https://api.minimax.io/v1', models: [model]);
      final original = SandboxPathResolver.docsDir;
      final support = SandboxPathResolver.supportDir;
      SandboxPathResolver.debugSetDirs(docsDir: root.path);
      addTearDown(
        () => SandboxPathResolver.debugSetDirs(
          docsDir: original,
          supportDir: support,
        ),
      );
      final clip = await File(p.join(root.path, 'clip.mp4')).writeAsBytes([
        0,
        0,
        0,
        12,
        ...ascii.encode('ftypisom'),
        0,
        0,
        0,
        36,
        ...ascii.encode('moov'),
        0,
        0,
        0,
        28,
        ...ascii.encode('mvhd'),
        ...List.filled(12, 0),
        0,
        0,
        0,
        1,
        0,
        0,
        0,
        4,
      ]);
      var uploads = 0;
      final payloads = <List>[];
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        delay: (_) async {},
        clientFactory: (_, _) => MockClient((req) async {
          if (req.url.path == '/v1/files/upload') {
            uploads++;
            return http.Response(
              jsonEncode({
                'file': {'file_id': uploads},
              }),
              200,
            );
          }
          payloads.add(jsonDecode(req.body)['content'] as List);
          if (payloads.length == 1) return http.Response('{}', 429);
          return http.Response('{"error":{"message":"fixture"}}', 400);
        }),
      );
      addTearDown(runner.shutdown);
      final local = await localVideoReference(clip.path);
      const signed = 'https://example.test/motion.mp4?signature=secret';
      const remote = MediaReference(signed, role: MediaReferenceRole.video);
      MediaRequest request(List<MediaReference> refs) => MediaRequest(
        mode: MediaMode.video,
        modelId: model,
        prompt: 'Pan',
        aspectRatio: '16:9',
        references: refs,
      );
      for (final invalid in [
        [local, MediaReference(clip.path, role: MediaReferenceRole.firstFrame)],
        List.filled(4, remote),
        [
          const MediaReference(
            'asset://asset-1',
            role: MediaReferenceRole.video,
          ),
        ],
      ]) {
        await expectLater(
          runner.enqueue(provider: config, request: request(invalid)),
          throwsA(isA<MediaFailure>()),
        );
      }
      final ticket = await runner.enqueue(
        provider: config,
        request: request([remote, local]),
      );
      expect(await ticket.completed, GenerationStatus.failed);
      await clip.delete();
      final batch = (await repository.batch(ticket.batchId))!;
      expect(batch.referencesJson, isNot(contains('secret')));
      expect(batch.referencesJson, isNot(contains('mm_file')));
      final saved = MediaRequest.fromBatch(batch);
      expect(saved.inputImages, isEmpty);
      expect(saved.inputVideos.first.unavailable, isTrue);
      final stored = saved.inputVideos.last;
      expect(stored.durationMs, 4000);
      expect(MediaRepository.referencePaths(batch.id, batch.referencesJson), {
        stored.path,
      });
      expect(
        await File(SandboxPathResolver.resolveForIo(stored.path)!).exists(),
        true,
      );
      await expectLater(
        runner.retry(batch.id, config),
        throwsA(isA<MediaFailure>()),
      );
      expect(uploads, 1);
      expect(payloads, hasLength(2));
      expect(payloads.first, payloads.last);
      final retry = await runner.retry(
        batch.id,
        config,
        videoLinks: const ['https://example.test/new.mp4'],
      );
      expect(await retry!.completed, GenerationStatus.failed);
      expect(uploads, 2);
      expect(payloads.first[1]['video_url']['url'], signed);
      expect(
        payloads.last[1]['video_url']['url'],
        'https://example.test/new.mp4',
      );
      expect(payloads.last[2]['video_url']['url'], 'mm_file://2');
    },
  );

  test(
    'Ark video references keep their roles and ratio on retry and cannot mix with frames',
    () async {
      const id = 'doubao-seedance-2-5-260628';
      final config = provider('ark').copyWith(
        baseUrl: 'https://ark.cn-beijing.volces.com/api/v3',
        models: [id],
      );
      final original = SandboxPathResolver.docsDir;
      final support = SandboxPathResolver.supportDir;
      SandboxPathResolver.debugSetDirs(docsDir: root.path);
      addTearDown(
        () => SandboxPathResolver.debugSetDirs(
          docsDir: original,
          supportDir: support,
        ),
      );
      final file = await File(
        p.join(root.path, 'ref.png'),
      ).writeAsBytes(base64Decode(png));
      final requests = <Map<String, dynamic>>[];
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        delay: (_) async {},
        clientFactory: (_, _) => MockClient((req) async {
          if (req.method == 'POST') {
            requests.add(jsonDecode(req.body) as Map<String, dynamic>);
            if (requests.length == 1) {
              return http.Response('{"error":{"message":"fixture"}}', 400);
            }
            return http.Response('{"id":"job"}', 200);
          }
          if (req.url.host == 'cdn.test') {
            return http.Response.bytes([
              0,
              0,
              0,
              24,
              ...ascii.encode('ftypisom'),
            ], 200);
          }
          return http.Response(
            '{"status":"succeeded","content":{"video_url":"https://cdn.test/movie.mp4"}}',
            200,
          );
        }),
      );
      addTearDown(runner.shutdown);
      MediaRequest video(List<MediaReference> refs) => MediaRequest(
        modelId: id,
        mode: MediaMode.video,
        prompt: 'Pan across the product',
        aspectRatio: '9:16',
        references: refs,
      );
      final ref = MediaReference(file.path);
      final first = MediaReference(
        file.path,
        role: MediaReferenceRole.firstFrame,
      );
      final last = MediaReference(
        file.path,
        role: MediaReferenceRole.lastFrame,
      );
      for (final invalid in [
        [ref, first],
        [last],
        [first, first],
        List.filled(31, ref),
      ]) {
        await expectLater(
          runner.enqueue(provider: config, request: video(invalid)),
          throwsA(
            isA<MediaFailure>().having(
              (e) => e.kind,
              'kind',
              MediaFailureKind.parameters,
            ),
          ),
        );
      }
      final ticket = await runner.enqueue(
        provider: config,
        request: video([ref, ref]),
      );
      expect(await ticket.completed, GenerationStatus.failed);
      final saved = MediaRequest.fromBatch(
        (await repository.batch(ticket.batchId))!,
      );
      expect(saved.inputImages.map((r) => r.role), [
        MediaReferenceRole.image,
        MediaReferenceRole.image,
      ]);
      expect(
        await (await runner.retry(ticket.batchId, config))!.completed,
        GenerationStatus.succeeded,
      );
      expect(requests[1], requests[0]);
      expect(requests[0]['ratio'], '9:16');
      Iterable<Object?> roles(Map<String, dynamic> body) =>
          (body['content'] as List).skip(1).map((part) => part['role']);
      expect(roles(requests[0]), ['reference_image', 'reference_image']);
      final framed = await runner.enqueue(
        provider: config,
        request: video([first, last]),
      );
      expect(await framed.completed, GenerationStatus.succeeded);
      expect(roles(requests.last), ['first_frame', 'last_frame']);
      expect(requests.last['ratio'], 'adaptive');
    },
  );

  test(
    'SVG batches save editable originals and raster thumbnails; edits snapshot a PNG',
    () async {
      const id = 'gpt-image-2.6-sunburst';
      const svg =
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 320"><rect width="640" height="320" fill="green"/></svg>';
      final config = provider('vector').copyWith(
        models: [id],
        modelOverrides: {
          id: {
            'body': [
              {'key': 'output_format', 'value': 'svg'},
            ],
          },
        },
      );
      final originalRoot = SandboxPathResolver.docsDir,
          originalSupport = SandboxPathResolver.supportDir;
      SandboxPathResolver.debugSetDirs(docsDir: root.path);
      addTearDown(
        () => SandboxPathResolver.debugSetDirs(
          docsDir: originalRoot,
          supportDir: originalSupport,
        ),
      );
      var sent = 0;
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        clientFactory: (_, _) => MockClient((req) async {
          sent++;
          final body = jsonDecode(req.body);
          expect(body, containsPair('n', 1));
          expect(body, containsPair('output_format', 'svg'));
          return http.Response(
            jsonEncode({
              'data': [
                {'b64_json': base64Encode(utf8.encode(svg))},
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(runner.dispose);
      final ticket = await runner.enqueue(
        provider: config,
        request: const MediaRequest(
          modelId: id,
          mode: MediaMode.image,
          prompt: 'A rectangle',
          count: 2,
        ),
      );
      expect(await ticket.completed, GenerationStatus.succeeded);
      expect(sent, 2);
      final items = await repository.itemsForBatch(ticket.batchId);
      expect(items, hasLength(2));
      final item = items.first;
      File absolute(String uri) =>
          File(KelivoFileUri.resolveToAbsolute(uri, root: root.path)!);
      expect(item.mime, 'image/svg+xml');
      expect((item.width, item.height), (640, 320));
      expect(KelivoFileUri.generationImageItemId(item.path), item.id);
      expect(await absolute(item.path).readAsString(), svg);
      final thumbnail = image.decodePng(
        await absolute(item.thumbnailPath!).readAsBytes(),
      )!;
      expect((thumbnail.width, thumbnail.height), (512, 256));
      final ref = (await files.snapshotReferences('edit', [
        MediaReference(item.path),
      ], ownsImage: repository.ownsImage)).single;
      expect(ref.path, endsWith('refs/0.png'));
      final raster = image.decodePng(await absolute(ref.path).readAsBytes())!;
      expect((raster.width, raster.height), (640, 320));
    },
  );

  test('GIF generation keeps every frame in the stored original', () async {
    const id = 'gpt-image-2.6-flare';
    final config = provider('animation').copyWith(models: [id]);
    final animation = image.Image(width: 8, height: 8);
    animation.addFrame(
      image.fill(
        image.Image(width: 8, height: 8),
        color: image.ColorRgb8(255, 0, 0),
      ),
    );
    final gif = image.encodeGif(animation);
    final runner = MediaGenerationRunner(
      repository: repository,
      files: files,
      clientFactory: (_, _) => MockClient((req) async {
        expect(jsonDecode(req.body), containsPair('frame_count', 2));
        return http.Response(
          jsonEncode({
            'data': [
              {'b64_json': base64Encode(gif)},
            ],
          }),
          200,
        );
      }),
    );
    addTearDown(runner.dispose);
    final ticket = await runner.enqueue(
      provider: config,
      request: const MediaRequest(
        modelId: id,
        mode: MediaMode.image,
        prompt: 'Blink',
        parameters: {
          'format': 'gif',
          'frame_count': 2,
          'frame_duration_ms': 150,
        },
      ),
    );
    expect(await ticket.completed, GenerationStatus.succeeded);
    final item = (await repository.itemsForBatch(ticket.batchId)).single;
    expect(item.mime, 'image/gif');
    final stored = await File(
      KelivoFileUri.resolveToAbsolute(item.path, root: root.path)!,
    ).readAsBytes();
    expect(stored, gif);
    expect(image.decodeGif(stored)!.numFrames, 2);
  });

  test(
    'Nano Banana 3 sends one transparent PNG request per image in a batch',
    () async {
      const id = 'gemini-nano-banana-3';
      final config = ProviderConfig.defaultsFor('Gemini').copyWith(
        enabled: true,
        apiKey: 'fixture',
        models: [id],
        modelOverrides: {
          id: {
            'media': {
              'maxPerRequest': 4,
              'extra': {
                'generationConfig': {
                  'imageConfig': {'background': 'TRANSPARENT'},
                },
              },
            },
          },
        },
      );
      final requests = <Object?>[];
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        clientFactory: (_, _) => MockClient((req) async {
          requests.add(jsonDecode(req.body)['generationConfig']);
          return geminiImages([png]);
        }),
      );
      addTearDown(runner.dispose);
      final ticket = await runner.enqueue(
        provider: config,
        request: const MediaRequest(
          modelId: id,
          mode: MediaMode.image,
          prompt: 'Draw a sticker',
          count: 2,
          parameters: {'size': '8K', 'format': 'jpeg'},
        ),
      );
      expect(await ticket.completed, GenerationStatus.succeeded);
      expect(requests, hasLength(2));
      expect(
        requests,
        everyElement({
          'responseModalities': ['IMAGE'],
          'imageConfig': {'imageSize': '8K', 'background': 'TRANSPARENT'},
          'responseFormat': {
            'image': {'mimeType': 'IMAGE_PNG'},
          },
        }),
      );
      expect(await repository.itemsForBatch(ticket.batchId), hasLength(2));
    },
  );

  for (final (target, replies) in [
    (1, [6]),
    (4, [6]),
    (4, [2, 3]),
    (4, [1, 1, 1, 1]),
  ]) {
    test(
      'Nano Banana 3 keeps all images from $replies for target $target',
      () async {
        const id = 'nano-banana-3';
        final config = ProviderConfig.defaultsFor('Gemini').copyWith(
          baseUrl: 'https://relay.test/v1beta',
          enabled: true,
          apiKey: 'fixture',
          models: [id],
        );
        final ledger = attachLedger();
        var calls = 0;
        var width = 10;
        final runner = MediaGenerationRunner(
          repository: repository,
          files: files,
          clientFactory: (_, _) => MockClient((req) async {
            expect(req.url.path, '/v1beta/models/$id:generateContent');
            return geminiImages(
              List.generate(
                replies[calls++],
                (_) => base64Encode(
                  image.encodePng(image.Image(width: width++, height: 10)),
                ),
              ),
            );
          }),
        );
        addTearDown(runner.dispose);
        final ticket = await runner.enqueue(
          provider: config,
          request: MediaRequest(
            modelId: id,
            mode: MediaMode.image,
            prompt: 'Separate the layers',
            count: target,
          ),
        );
        expect(await ticket.completed, GenerationStatus.succeeded);
        expect(calls, replies.length);
        final items = await repository.itemsForBatch(ticket.batchId);
        final total = replies.reduce((a, b) => a + b);
        expect(
          items.map((item) => (item.ordinal, item.width)),
          List.generate(total, (i) => (i, i + 10)),
        );
        final batch = (await repository.batch(ticket.batchId))!;
        expect(MediaRequest.fromBatch(batch).count, target);
        final usage = await ledger.queryRequests(dayStart: null, dayEnd: null);
        expect(usage.map((row) => row.media?.count), unorderedEquals(replies));
      },
    );
  }

  for (final (target, status) in [
    (2, GenerationStatus.partial),
    (3, GenerationStatus.partial),
    (1, GenerationStatus.cancelled),
    (1, GenerationStatus.interrupted),
  ]) {
    test(
      'Gemini keeps saved layers until manual retry after ${status.name} (target $target)',
      () async {
        const id = 'gemini-nano-banana-3';
        final config = ProviderConfig.defaultsFor(
          'Gemini',
        ).copyWith(enabled: true, apiKey: 'fixture', models: [id]);
        var calls = 0;
        final downloading = Completer<void>();
        MediaGenerationRunner createRunner() => MediaGenerationRunner(
          repository: repository,
          files: files,
          clientFactory: (_, token) => MockClient((req) async {
            if (req.method == 'GET') {
              downloading.complete();
              throw await token.whenCancel;
            }
            if (++calls > 1) return geminiImages([png, png]);
            if (status == GenerationStatus.partial) {
              return geminiImages([png, 'AAAA', png]);
            }
            return geminiImages([png, png], download: true);
          }),
        );
        final runner = createRunner();
        addTearDown(runner.dispose);
        final ticket = await runner.enqueue(
          provider: config,
          request: MediaRequest(
            modelId: id,
            mode: MediaMode.image,
            prompt: 'Layers',
            count: target,
          ),
        );
        if (status != GenerationStatus.partial) {
          await downloading.future.timeout(const Duration(seconds: 5));
          if (status == GenerationStatus.cancelled) {
            await runner.cancel(ticket.batchId);
          } else {
            await runner.shutdown();
          }
        }
        expect(await ticket.completed, status);
        expect(calls, 1);
        final kept = await repository.itemsForBatch(ticket.batchId);
        expect(kept, hasLength(2));
        final restarted = createRunner();
        addTearDown(restarted.dispose);
        final retry = (await restarted.retry(ticket.batchId, config))!;
        expect(await retry.completed, GenerationStatus.succeeded);
        expect(calls, 2);
        final result = await repository.itemsForBatch(ticket.batchId);
        expect(result.take(2), kept);
        expect(result.map((item) => item.ordinal), [0, 1, 2, 3]);
      },
    );
  }

  test(
    'Imagen predict still caps results to the requested sample count',
    () async {
      const id = 'imagen-4.0-generate-001';
      final config = ProviderConfig.defaultsFor('Gemini').copyWith(
        baseUrl: 'https://relay.test/v1beta',
        enabled: true,
        apiKey: 'fixture',
        models: [id],
      );
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        clientFactory: (_, _) => MockClient((req) async {
          expect(req.url.path, '/v1beta/models/$id:predict');
          expect(jsonDecode(req.body)['parameters']['sampleCount'], 2);
          return http.Response(
            jsonEncode({
              'predictions': List.filled(3, {'bytesBase64Encoded': png}),
            }),
            200,
          );
        }),
      );
      addTearDown(runner.dispose);
      final ticket = await runner.enqueue(
        provider: config,
        request: const MediaRequest(
          modelId: id,
          mode: MediaMode.image,
          prompt: 'Draw',
          count: 2,
        ),
      );
      expect(await ticket.completed, GenerationStatus.succeeded);
      expect(await repository.itemsForBatch(ticket.batchId), hasLength(2));
    },
  );

  test(
    'retrying a Nano Banana 3 batch rejects stale 8K after a model or protocol change',
    () async {
      const id = 'gemini-nano-banana-3';
      final config = ProviderConfig.defaultsFor(
        'Gemini',
      ).copyWith(enabled: true, apiKey: 'fixture', models: [id]);
      var sent = 0;
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        clientFactory: (_, _) => MockClient((req) async {
          sent++;
          return http.Response('{}', 400);
        }),
      );
      addTearDown(runner.dispose);
      final ticket = await runner.enqueue(
        provider: config,
        request: const MediaRequest(
          modelId: id,
          mode: MediaMode.image,
          prompt: 'A poster',
          parameters: {'size': '8K'},
        ),
      );
      expect(await ticket.completed, GenerationStatus.failed);
      for (final override in [
        {'apiModelId': 'gemini-nano-banana-2.1'},
        {
          'media': {
            'protocol': 'chatImage',
            'sizes': ['8K'],
          },
        },
      ]) {
        await expectLater(
          runner.retry(
            ticket.batchId,
            config.copyWith(modelOverrides: {id: override}),
          ),
          throwsA(
            isA<MediaFailure>().having(
              (e) => e.kind,
              'kind',
              MediaFailureKind.parameters,
            ),
          ),
        );
      }
      expect(sent, 1);
    },
  );

  test(
    'Gemini response notes survive storage, and a retry replaces the text-only result',
    () async {
      final ledger = attachLedger();
      const id = 'gemini-nano-banana-2.1';
      final config = ProviderConfig.defaultsFor('Gemini').copyWith(
        models: [id],
        enabled: true,
        apiKey: 'fixture',
        modelOverrides: {
          id: {
            'mediaPricing': {
              'output': {'unit': 'millionTokens', 'price': 10},
            },
          },
        },
      );
      var sent = 0;
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        clientFactory: (_, _) => MockClient((req) async {
          sent++;
          return http.Response(
            jsonEncode({
              'usageMetadata': {
                'candidatesTokenCount': 100,
                'thoughtsTokenCount': 20,
              },
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {
                        'text': sent == 1
                            ? 'Please clarify the subject.'
                            : 'A red kite.',
                      },
                      if (sent > 1)
                        // Both returned images share a single caption.
                        for (var i = 0; i < 2; i++)
                          {
                            'inlineData': {
                              'mimeType': 'image/png',
                              'data': png,
                            },
                          },
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(runner.dispose);
      final ticket = await runner.enqueue(
        provider: config,
        request: const MediaRequest(
          modelId: id,
          mode: MediaMode.image,
          prompt: 'Draw',
          parameters: {'responseModalities': 'mixed'},
        ),
      );
      expect(await ticket.completed, GenerationStatus.failed);
      Future<List<String>> readNotes() async {
        final batch = (await repository.batch(ticket.batchId))!;
        final stored = jsonDecode(batch.paramsJson) as Map<String, dynamic>;
        final notes = CreationResponseNote.decode(
          stored.remove(CreationResponseNote.storageKey),
        );
        final replay = MediaRequest.fromBatch(batch);
        expect(
          replay.parameters,
          isNot(contains(CreationResponseNote.storageKey)),
        );
        expect(replay.parameters['responseModalities'], 'mixed');
        expect(stored, replay.storedParameters);
        return notes.values.map((note) => note.text).toList();
      }

      expect(await readNotes(), ['Please clarify the subject.']);
      expect(
        (await ledger.queryRequests(
          dayStart: null,
          dayEnd: null,
        )).single.costMicros,
        1200,
      );
      await ledger.reprice(
        dayStart: null,
        dayEnd: null,
        priceOf: (_, _) => null,
        mediaCostOf: (_, _, media) => ModelCost(
          amount: media.tokenUsage.completionTokens * 5 / 1000000,
          currency: 'USD',
        ),
      );
      expect(
        (await ledger.queryRequests(
          dayStart: null,
          dayEnd: null,
        )).single.costMicros,
        600,
      );
      expect(
        await (await runner.retry(ticket.batchId, config))!.completed,
        GenerationStatus.succeeded,
      );
      expect(await readNotes(), ['A red kite.']);
      expect(await repository.itemsForBatch(ticket.batchId), hasLength(2));
      expect(sent, 2);
    },
  );

  test(
    'a saved public fal endpoint without a verified result never submits a data-only job',
    () async {
      const id = 'fal-ai/sam-3/image-rle';
      final config = ProviderConfig.defaultsFor('fal').copyWith(
        id: 'OpenAI - fal',
        enabled: true,
        models: [id],
        modelOverrides: {
          id: {
            'falEndpoint': {'id': id, 'output': 'images'},
          },
        },
      );
      final methods = <String>[];
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        clientFactory: (_, _) => MockClient((request) async {
          methods.add(request.method);
          return http.Response(
            jsonEncode({
              'models': [
                falCatalogFixture(
                  id: id,
                  category: 'image-to-image',
                  inputs: {},
                  requiredInputs: [],
                  outputs: {
                    'rle': {'type': 'array'},
                  },
                ),
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(runner.dispose);
      final job = await runner.enqueue(
        provider: config,
        request: const MediaRequest(
          modelId: id,
          mode: MediaMode.image,
          prompt: 'Isolate the cat',
        ),
      );
      expect(await job.completed, GenerationStatus.failed);
      expect(methods, ['GET']);
    },
  );

  test(
    'large chunked JSON and declared oversized responses respect the transport boundary',
    () async {
      final inline = 'b' * (380 * 1024);
      final bytes = utf8.encode(jsonEncode({'data': inline}));
      final result = await readMediaJson(
        http.StreamedResponse(
          Stream.fromIterable([
            for (var offset = 0; offset < bytes.length; offset += 8192)
              bytes.sublist(offset, (offset + 8192).clamp(0, bytes.length)),
          ]),
          200,
        ),
      );
      expect(result['data'], inline);
      final oversized = http.StreamedResponse(
        const Stream.empty(),
        200,
        contentLength: maxMediaResponseBytes + 1,
      );
      await expectLater(readMediaJson(oversized), throwsA(isA<MediaFailure>()));
    },
  );

  test(
    'cold start removes unpublished generation files and retains committed artwork and references',
    () async {
      const id = 'interrupted';
      const referenced = 'bbbbbbbb-1111-4444-8888-111111111111.png';
      await repository.enqueue(
        GenerationBatchRowsCompanion.insert(
          id: id,
          providerId: 'p',
          modelId: model,
          mode: MediaMode.image,
          prompt: 'circle',
          // A restored row may contain request metadata that cannot be replayed.
          paramsJson: '{"count":"invalid"}',
          referencesJson: jsonEncode([
            {'path': 'kelivo-file:///generations/$id/$referenced'},
          ]),
          status: GenerationStatus.interrupted,
          source: GenerationSource.workbench,
          createdAt: DateTime.now(),
        ),
      );
      final batch = await Directory(
        p.join(root.path, 'generations', id),
      ).create(recursive: true);
      const kept = 'faaaaaaa-1aaa-4aaa-8aaa-111111111111.png';
      const orphan = 'aaaaaaaa-1111-4444-8888-111111111111.png';
      for (final name in [
        kept,
        referenced,
        orphan,
        'unfinished.part.mp4',
        'refs/0.png',
        'thumbs/$orphan',
        'notes.txt',
      ]) {
        final file = File(p.join(batch.path, name));
        await file.parent.create(recursive: true);
        await file.writeAsString('example');
      }
      await repository.addItem(
        GenerationItemRow(
          id: 'retained',
          batchId: id,
          ordinal: 0,
          mode: MediaMode.image,
          path: 'kelivo-file:///generations/$id/$kept',
          mime: 'image/png',
          byteSize: 7,
          status: GenerationItemStatus.ready,
          favorite: false,
          createdAt: DateTime.now(),
        ),
      );
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
      );
      await runner.initialized;
      final interrupted = (await repository.batch(id))!;
      // Chat cards recognize malformed saved requests as a formatting error.
      expect(() => MediaRequest.fromBatch(interrupted), throwsFormatException);
      expect(
        () =>
            MediaRequest.fromBatch(interrupted.copyWith(referencesJson: '[]')),
        throwsFormatException,
      );
      expect(await File(p.join(batch.path, kept)).exists(), isTrue);
      expect(await File(p.join(batch.path, referenced)).exists(), isTrue);
      expect(await File(p.join(batch.path, 'refs/0.png')).exists(), isTrue);
      expect(await File(p.join(batch.path, 'notes.txt')).exists(), isTrue);
      for (final name in [orphan, 'unfinished.part.mp4', 'thumbs/$orphan']) {
        expect(await File(p.join(batch.path, name)).exists(), isFalse);
      }
      await runner.shutdown();
      runner.dispose();
    },
  );

  test(
    'retrying the original H3 404 preserves the prompt and records the supported resolution',
    () async {
      const id = 'minimax-h3';
      const prompt = 'Run through a park';
      final cfg = provider(
        'test-relay',
      ).copyWith(baseUrl: 'https://tokendance.space/gateway/v1', models: [id]);
      await repository.enqueue(
        GenerationBatchRowsCompanion.insert(
          id: 'old-h3',
          errorJson: const Value(
            '{"statusCode":404,"request":{"host":"tokendance.space","method":"POST","route":"/…/…/videos"}}',
          ),
          providerId: cfg.id,
          modelId: id,
          mode: MediaMode.video,
          prompt: prompt,
          paramsJson:
              '{"aspectRatio":"16:9","durationSec":5,"resolution":"720p"}',
          referencesJson: '[]',
          status: GenerationStatus.failed,
          source: GenerationSource.workbench,
          createdAt: DateTime.now(),
        ),
      );
      var submissions = 0;
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        delay: (_) async {},
        clientFactory: (_, _) => MockClient((r) async {
          if (r.url.host == 'cdn.test') {
            expect(r.headers.containsKey('authorization'), isFalse);
            return http.Response.bytes([
              0,
              0,
              0,
              24,
              ...ascii.encode('ftypisom'),
            ], 200);
          }
          if (r.method == 'POST') {
            submissions++;
            final body = jsonDecode(r.body);
            expect(r.url.path, '/gateway/minimax/v2/video_generation');
            expect(body['resolution'], '768P');
            expect(body['duration'], 5);
            expect(body['content'].first['text'], prompt);
            return http.Response('{"task_id":"job"}', 200);
          }
          return http.Response(
            '{"task":{"status":"succeeded","content":{"url":"https://cdn.test/video"}}}',
            200,
          );
        }),
      );
      addTearDown(runner.shutdown);
      expect(
        await (await runner.retry('old-h3', cfg))!.completed,
        GenerationStatus.succeeded,
      );
      final batch = (await repository.batch('old-h3'))!;
      expect(jsonDecode(batch.paramsJson)['resolution'], '768p');
      expect(
        (await repository.itemsForBatch(batch.id)).single.mime,
        'video/mp4',
      );
      await repository.enqueue(
        GenerationBatchRowsCompanion.insert(
          id: 'old-relay',
          providerId: cfg.id,
          modelId: id,
          errorJson: const Value(
            '{"statusCode":404,"request":{"host":"another.test","method":"POST","route":"/…/videos"}}',
          ),
          mode: MediaMode.video,
          prompt: prompt,
          paramsJson:
              '{"aspectRatio":"16:9","durationSec":5,"resolution":"720p"}',
          referencesJson: '[]',
          status: GenerationStatus.failed,
          source: GenerationSource.workbench,
          createdAt: DateTime.now(),
        ),
      );
      await expectLater(
        runner.retry('old-relay', cfg),
        throwsA(isA<MediaFailure>()),
      );
      expect(
        jsonDecode(
          (await repository.batch('old-relay'))!.paramsJson,
        )['resolution'],
        '720p',
      );
      expect(submissions, 1);
    },
  );

  test(
    'a retry keeps its output ordinals after another artwork is deleted',
    () async {
      final requested = Completer<void>();
      final response = Completer<http.Response>();
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        clientFactory: (_, _) => MockClient((sent) async {
          expect(jsonDecode(sent.body)['n'], 2);
          requested.complete();
          return response.future;
        }),
      );
      addTearDown(() {
        if (!response.isCompleted) response.complete(http.Response('', 400));
        runner.dispose();
      });
      await runner.initialized;
      final date = DateTime(2026);
      await repository.enqueue(
        GenerationBatchRowsCompanion.insert(
          id: 'retry-slots',
          providerId: 'retry-provider',
          modelId: model,
          mode: MediaMode.image,
          prompt: 'A test',
          paramsJson: jsonEncode(request.copyWith(count: 3).storedParameters),
          referencesJson: '[]',
          status: GenerationStatus.partial,
          source: GenerationSource.workbench,
          createdAt: date,
        ),
      );
      await repository.addItem(
        GenerationItemRow(
          id: 'remaining-item',
          batchId: 'retry-slots',
          ordinal: 1,
          mode: MediaMode.image,
          path: 'kelivo-file:///generations/retry-slots/remaining.png',
          mime: 'image/png',
          byteSize: 1,
          favorite: false,
          status: GenerationItemStatus.ready,
          createdAt: date,
        ),
      );
      final ticket = (await runner.retry(
        'retry-slots',
        provider('retry-provider'),
      ))!;
      await requested.future.timeout(const Duration(seconds: 5));
      const slots = (first: 2, end: 4, next: 2);
      expect(runner.resultSlotsFor('retry-slots'), slots);
      await repository.deleteItem('remaining-item');
      expect(runner.resultSlotsFor('retry-slots'), slots);
      response.complete(http.Response(success(2), 200));
      expect(await ticket.completed, GenerationStatus.succeeded);
      expect(
        (await repository.itemsForBatch(
          'retry-slots',
        )).map((item) => item.ordinal),
        [2, 3],
      );
    },
  );

  for (final (type, status) in [
    (DioExceptionType.connectionTimeout, null),
    (DioExceptionType.sendTimeout, null),
    (DioExceptionType.receiveTimeout, null),
    (DioExceptionType.receiveTimeout, 200),
    (DioExceptionType.receiveTimeout, 504),
  ]) {
    test(
      '${type.name} (HTTP $status) never repeats a generation POST',
      () async {
        var calls = 0;
        final runner = MediaGenerationRunner(
          repository: repository,
          files: files,
          delay: (_) async {},
          clientFactory: (_, _) => MockClient.streaming((req, body) async {
            await body.drain<void>();
            calls++;
            final error = DioException(
              type: type,
              requestOptions: RequestOptions(
                receiveTimeout: const Duration(minutes: 10),
              ),
              message: 'private transport detail',
            );
            if (status == null) throw TransportClientException(error, req.url);
            final cause = status == 200
                ? error
                : ProviderHttpException.bodyReadFailure(
                    status,
                    const {},
                    error,
                  );
            return http.StreamedResponse(Stream.error(cause), status);
          }),
        );
        addTearDown(runner.shutdown);
        final ticket = await runner.enqueue(
          provider: provider('image-timeout'),
          request: request.copyWith(count: 1),
        );
        expect(await ticket.completed, GenerationStatus.failed);
        expect(calls, 1);
        final details = (await repository.batch(ticket.batchId))!.errorJson!;
        expect(details, isNot(contains('private transport detail')));
        final failure = jsonDecode(details);
        expect(failure['automaticRetry'], isFalse);
        expect(failure['response']?['status'], status);
        final receive = type == DioExceptionType.receiveTimeout;
        expect(failure['kind'], receive ? 'receiveTimeout' : 'network');
        expect(failure['timeoutMinutes'], receive ? 10 : null);
      },
    );
  }

  test(
    'failed polling stops local I/O without cancelling the provider task',
    () async {
      const id = 'doubao-seedance-1-0-pro';
      final calls = <String>[];
      late CancelToken local;
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        delay: (_) async {},
        clientFactory: (_, token) {
          local = token;
          return MockClient((req) async {
            calls.add(req.method);
            if (req.method == 'POST') {
              return http.Response('{"id":"pending"}', 200);
            }
            throw TimeoutException('Poll timed out');
          });
        },
      );
      addTearDown(runner.shutdown);
      final ticket = await runner.enqueue(
        provider: provider('relay').copyWith(
          models: [id],
          modelOverrides: const {
            id: {
              'media': {'protocol': 'arkVideo'},
            },
          },
        ),
        request: const MediaRequest(
          modelId: id,
          mode: MediaMode.video,
          prompt: 'Lake',
          durationSec: 5,
          resolution: '720p',
        ),
      );
      expect(await ticket.completed, GenerationStatus.failed);
      await local.whenCancel.timeout(const Duration(seconds: 2));
      expect(calls, ['POST', 'GET', 'GET', 'GET', 'GET']);
      final details = (await repository.batch(ticket.batchId))!.errorJson!;
      expect(jsonDecode(details)['kind'], 'network');
    },
  );

  for (final status in [null, 502, 504, 524]) {
    test(
      'an uncertain generation response ($status) does not submit a second billable job',
      () async {
        var calls = 0;
        final runner = MediaGenerationRunner(
          repository: repository,
          files: files,
          delay: (_) async {},
          clientFactory: (_, _) => MockClient((r) async {
            calls++;
            if (status != null) return http.Response('Gateway failure', status);
            throw http.ClientException('Response lost', r.url);
          }),
        );
        addTearDown(runner.shutdown);
        final cfg = provider(
          'router-loss',
        ).copyWith(baseUrl: 'https://openrouter.ai/api/v1');
        final ticket = await runner.enqueue(
          provider: cfg,
          request: const MediaRequest(
            modelId: model,
            mode: MediaMode.image,
            prompt: 'Lake',
          ),
        );
        expect(await ticket.completed, GenerationStatus.failed);
        final failure = jsonDecode(
          (await repository.batch(ticket.batchId))!.errorJson!,
        );
        expect(failure['automaticRetry'], isFalse);
        expect(failure['statusCode'], status);
        expect(calls, 1);
      },
    );
  }

  test(
    'failed generation diagnostics retain only allowlisted request fields',
    () async {
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        clientFactory: (_, _) => MockClient((sent) async {
          expect(sent.headers['authorization'], 'Bearer fixture-key');
          final body = jsonDecode(sent.body) as Map;
          expect(body['prompt'], 'An orange cat');
          return http.Response(
            '{"error":{"code":"private-error-code","message":"response-private-value"}}',
            400,
          );
        }),
      );
      addTearDown(runner.dispose);
      final saved = <String>[];
      final subscription = runner.mediaOutputsSaved.listen(saved.add);
      addTearDown(subscription.cancel);
      final ticket = await runner.enqueue(
        provider: provider('diagnostics'),
        request: request,
      );
      expect(await ticket.completed, GenerationStatus.failed);
      await Future<void>.delayed(Duration.zero);
      expect(saved, isEmpty);
      final error = (await repository.batch(ticket.batchId))!.errorJson!;
      expect(error, isNot(contains('fixture-key')));
      expect(error, isNot(contains('An orange cat')));
      expect(error, isNot(contains('response-private-value')));
      expect(error, isNot(contains('private-error-code')));
      expect(jsonDecode(error)['request'], {
        'method': 'POST',
        'host': 'example.test',
        'route': '/v1/images/generations',
        'body': {'n': 10, 'size': '1536x1024'},
      });
      expect(jsonDecode(error)['response'], {
        'status': 400,
        'body': {'kind': 'parameters'},
      });
    },
  );

  test(
    'Replicate retries a 524 on reference upload without recording a generation',
    () async {
      final ledger = attachLedger();
      const id = 'bytedance/seedance-1-pro';
      final config = ProviderConfig.defaultsFor(
        'Replicate',
      ).copyWith(enabled: true, models: [id]);
      final originalDocs = SandboxPathResolver.docsDir,
          originalSupport = SandboxPathResolver.supportDir;
      SandboxPathResolver.debugSetDirs(docsDir: root.path);
      addTearDown(
        () => SandboxPathResolver.debugSetDirs(
          docsDir: originalDocs,
          supportDir: originalSupport,
        ),
      );
      final reference = File(p.join(root.path, 'reference.png'));
      await reference.writeAsBytes([
        ...base64Decode(png),
        ...List.filled(300000, 0),
      ]);
      final paths = <String>[];
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        delay: (_) async {},
        clientFactory: (_, _) => MockClient((req) async {
          paths.add(req.url.path);
          if (paths.length == 1) return http.Response('Gateway timeout', 524);
          return http.Response('unauthorized', 401);
        }),
      );
      addTearDown(runner.dispose);
      final ticket = await runner.enqueue(
        provider: config,
        request: MediaRequest(
          modelId: id,
          mode: MediaMode.video,
          prompt: 'pan',
          durationSec: 5,
          resolution: '1080p',
          aspectRatio: '16:9',
          references: [
            MediaReference(reference.path, role: MediaReferenceRole.firstFrame),
          ],
        ),
      );
      expect(await ticket.completed, GenerationStatus.failed);
      expect(paths, ['/v1/files', '/v1/files']);
      expect(await ledger.queryRequests(dayStart: null, dayEnd: null), isEmpty);
      expect(
        await files.referenceMegapixels([MediaReference(reference.path)]),
        closeTo(12 * 8 / 1000000, 1e-12),
      );
    },
  );

  test(
    'provider output counts survive a failed download, while a rejected generation has no fee',
    () async {
      final ledger = attachLedger();
      final config = provider('fixture').copyWith(
        modelOverrides: {
          model: {
            'mediaPricing': {
              'output': {'unit': 'item', 'price': 0.3},
            },
          },
        },
      );
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        delay: (_) async {},
        clientFactory: (_, _) => MockClient((request) async {
          if (request.method == 'GET') return http.Response('gone', 404);
          final body = jsonDecode(request.body) as Map;
          if (body['prompt'] == 'rejected') {
            return http.Response('{"error":{"message":"rejected"}}', 400);
          }
          return http.Response(
            '{"data":[{"url":"https://cdn.test/one.png"},{"url":"https://cdn.test/two.png"}]}',
            200,
          );
        }),
      );
      addTearDown(runner.dispose);
      for (final prompt in ['overdelivered', 'rejected']) {
        final ticket = await runner.enqueue(
          provider: config,
          request: MediaRequest(
            modelId: model,
            mode: MediaMode.image,
            prompt: prompt,
          ),
        );
        expect(await ticket.completed, GenerationStatus.failed);
      }
      final rows = await ledger.queryRequests(dayStart: null, dayEnd: null);
      expect(rows, hasLength(2));
      expect(rows.first.costMicros, isNull);
      expect(rows.first.media?.count, 0);
      expect(rows.last.media?.count, 2);
      expect(rows.last.costMicros, 600000);
    },
  );

  test(
    'one logical batch retries a rate limit, splits the count and saves files',
    () async {
      final ledger = attachLedger();
      final counts = <int>[];
      final delays = <Duration>[];
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        assistantForConversation: (id) =>
            id == 'chat-id' ? 'drawing-assistant' : null,
        delay: (value) async => delays.add(value),
        clientFactory: (_, _) => MockClient((sent) async {
          expect(sent.url.path, '/v1/images/generations');
          expect(sent.headers['authorization'], 'Bearer fixture-key');
          final body = jsonDecode(sent.body) as Map;
          expect(body['size'], '1536x1024');
          final count = body['n'] as int;
          counts.add(count);
          if (counts.length == 1) {
            return http.Response(
              '{"error":{"code":"rate_limit"}}',
              429,
              headers: {'retry-after': '3'},
            );
          }
          return http.Response(success(count), 200);
        }),
      );
      addTearDown(runner.dispose);
      final saved = <String>[];
      final subscription = runner.mediaOutputsSaved.listen(saved.add);
      addTearDown(subscription.cancel);
      final ticket = await runner.enqueue(
        provider: provider('first').copyWith(
          modelOverrides: {
            model: {
              'mediaPricing': {
                'output': {'unit': 'request', 'price': 0.2},
                'currency': 'CNY',
              },
            },
          },
        ),
        request: request,
        conversationId: 'chat-id',
        messageId: 'tool-message',
      );
      expect(await ticket.completed, GenerationStatus.succeeded);
      await Future<void>.delayed(Duration.zero);
      expect(saved, ['first']);
      expect(counts, [10, 10, 2]);
      await UsageRecorder.instance.flush();
      final requests = await ledger.queryRequests(dayStart: null, dayEnd: null);
      expect(requests.map((r) => r.media?.count), unorderedEquals([10, 2]));
      expect(requests.map((r) => r.costMicros), [200000, 200000]);
      expect(requests.map((r) => r.currency), ['CNY', 'CNY']);
      final day = (await database.select(database.usageDayRows).get()).single;
      expect(day.assistantId, 'drawing-assistant');
      expect(day.imageCount, 12);
      expect(delays, [const Duration(seconds: 3)]);
      final stored = await repository.itemsForBatch(ticket.batchId);
      expect(stored.length, 12);
      expect(
        stored.map((row) => row.ordinal),
        List.generate(12, (index) => index),
      );
      for (final item in stored) {
        expect(item.width, 12);
        expect(item.height, 8);
        expect(
          File(
            KelivoFileUri.resolveToAbsolute(item.path, root: root.path)!,
          ).existsSync(),
          isTrue,
        );
        expect(
          File(
            KelivoFileUri.resolveToAbsolute(
              item.thumbnailPath!,
              root: root.path,
            )!,
          ).existsSync(),
          isTrue,
        );
      }
    },
  );

  test(
    'per-provider and global caps hold across queued and cancelled work',
    () async {
      final waiting = <String, List<Completer<http.Response>>>{};
      final slotsFilled = Completer<void>();
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        clientFactory: (provider, token) => MockClient((_) {
          final gate = Completer<http.Response>();
          (waiting[provider.id] ??= []).add(gate);
          if (!slotsFilled.isCompleted &&
              waiting.values.fold(0, (n, jobs) => n + jobs.length) ==
                  MediaGenerationRunner.maxActive) {
            slotsFilled.complete();
          }
          return Future.any([
            gate.future,
            token.whenCancel.then<http.Response>((e) => throw e),
          ]);
        }),
      );
      addTearDown(runner.dispose);
      final tickets = <MediaGenerationTicket>[];
      for (final name in [
        'first',
        'first',
        'first',
        'second',
        'second',
        'third',
      ]) {
        tickets.add(
          await runner.enqueue(
            provider: provider(name),
            request: request.copyWith(count: 1),
          ),
        );
      }
      await slotsFilled.future.timeout(const Duration(seconds: 5));
      expect(waiting['first'], hasLength(2));
      expect(waiting['second'], hasLength(2));
      expect(waiting['third'], isNull);
      expect(
        (await repository.batch(tickets[2].batchId))!.status,
        GenerationStatus.queued,
      );
      await runner.cancel(tickets[0].batchId);
      expect(await tickets[0].completed, GenerationStatus.cancelled);
      for (final ticket in tickets.skip(1)) {
        await runner.cancel(ticket.batchId);
        expect(await ticket.completed, GenerationStatus.cancelled);
      }
    },
  );

  test('shutdown finishes work accepted while enqueue is writing', () async {
    final held = _HeldEnqueueRepository(database);
    final runner = MediaGenerationRunner(
      repository: held,
      files: files,
      clientFactory: (_, _) => throw StateError('No request should run'),
    );
    addTearDown(runner.dispose);
    final accepting = runner.enqueue(
      provider: provider('first'),
      request: request,
    );
    await held.entered.future;
    final closing = runner.shutdown();
    held.release.complete();
    final ticket = await accepting;
    await closing.timeout(const Duration(seconds: 3));
    expect(await ticket.completed, GenerationStatus.interrupted);
    expect(
      (await held.batch(ticket.batchId))?.status,
      GenerationStatus.interrupted,
    );
  });

  test('reference size limits apply per file before copying', () async {
    Future<MediaReference> reference(String name, int size) async {
      final file = File(p.join(root.path, name));
      final handle = await file.open(mode: FileMode.write);
      await handle.truncate(size);
      await handle.close();
      return MediaReference(file.path);
    }

    const limit = 30 * 1024 * 1024;
    final first = await reference('first.png', limit);
    final second = await reference('second.png', limit);
    await files.validateReferences([first, second]);
    final oversized = await reference('oversized.png', limit + 1);
    await expectLater(
      files.snapshotReferences('too-large', [
        first,
        oversized,
      ], ownsImage: (_) async => false),
      throwsA(
        isA<MediaFailure>().having(
          (failure) => failure.kind,
          'kind',
          MediaFailureKind.referenceTooLarge,
        ),
      ),
    );
    expect(await Directory(p.join(root.path, 'generations')).exists(), isFalse);
  });

  test(
    'video content follows a signed redirect without forwarding auth',
    () async {
      var submits = 0;
      final gateway = provider('gateway').copyWith(models: ['sora-2']);
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        delay: (_) async {},
        clientFactory: (_, _) => MockClient((sent) async {
          if (sent.method == 'POST') {
            submits++;
            return http.Response('{"id":"video-job","status":"queued"}', 200);
          }
          if (sent.url.path == '/v1/videos/video-job') {
            return http.Response('{"status":"completed","seconds":"8"}', 200);
          }
          if (sent.url.path.endsWith('/content')) {
            expect(sent.headers['authorization'], 'Bearer fixture-key');
            return http.Response(
              '',
              302,
              headers: {'location': 'https://cdn.test/movie.mp4'},
            );
          }
          expect(sent.url.host, 'cdn.test');
          expect(sent.headers['authorization'], isNull);
          return http.Response.bytes([
            0,
            0,
            0,
            12,
            ...ascii.encode('ftypmp42'),
          ], 200);
        }),
      );
      addTearDown(runner.dispose);
      final ticket = await runner.enqueue(
        provider: gateway,
        request: const MediaRequest(
          modelId: 'sora-2',
          mode: MediaMode.video,
          prompt: 'A scene',
          aspectRatio: '16:9',
          durationSec: 8,
          resolution: '720p',
        ),
      );
      expect(await ticket.completed, GenerationStatus.succeeded);
      expect(submits, 1);
      final item = (await repository.itemsForBatch(ticket.batchId)).single;
      expect(item.mime, 'video/mp4');
      expect(item.path, endsWith('.mp4'));
      expect((item.width, item.height, item.durationMs), (1280, 720, 8000));
    },
  );

  test('QuickTime results keep the MOV container and MIME type', () async {
    final client = MockClient((_) async => fail('inline movie'));
    addTearDown(client.close);
    final item = await files.store(
      batchId: '45b9adc1-2a67-43c3-85df-3a7ab80ce22f',
      ordinal: 0,
      mode: MediaMode.video,
      result: MediaResult(
        mime: 'video/quicktime',
        base64: base64Encode([0, 0, 0, 12, ...ascii.encode('ftypqt  ')]),
      ),
      downloadClient: client,
      publish: (_) async {},
    );
    expect(item.mime, 'video/quicktime');
    expect(item.path, endsWith('.mov'));
  });

  test(
    'New API retries an interrupted result download without resubmitting its billable job',
    () async {
      final ledger = attachLedger();
      const id = 'private-video';
      final cfg = provider('custom-new-api').copyWith(
        models: [id],
        modelOverrides: {
          id: {
            'type': 'video',
            'mediaPricing': {
              'output': {'unit': 'second', 'price': 0.05},
            },
            'media': {'protocol': 'newApiVideo'},
          },
        },
      );
      final calls = <String>[];
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
        delay: (_) async {},
        clientFactory: (_, _) => MockClient((sent) async {
          calls.add('${sent.method} ${sent.url.path}');
          if (sent.url.path == '/v1/video/generations') {
            return http.Response(
              '{"task_id":"original","status":"queued"}',
              202,
            );
          }
          if (sent.url.path == '/v1/video/generations/original') {
            return http.Response(
              '{"code":"success","data":{"status":"SUCCESS","result_url":"/v1/videos/original/content","metadata":{"duration":5}}}',
              200,
            );
          }
          expect(sent.headers['authorization'], 'Bearer fixture-key');
          if (calls
                  .where((call) => call == 'GET /v1/videos/original/content')
                  .length ==
              1) {
            return http.Response('temporary', 503);
          }
          return http.Response.bytes([
            0,
            0,
            0,
            12,
            ...ascii.encode('ftypmp42'),
          ], 200);
        }),
      );
      addTearDown(runner.dispose);
      final ticket = await runner.enqueue(
        provider: cfg,
        request: const MediaRequest(
          mode: MediaMode.video,
          modelId: id,
          prompt: 'Clouds',
          aspectRatio: '16:9',
          durationSec: 5,
          resolution: '720p',
        ),
      );
      expect(await ticket.completed, GenerationStatus.succeeded);
      expect(calls, [
        'POST /v1/video/generations',
        'GET /v1/video/generations/original',
        'GET /v1/videos/original/content',
        'GET /v1/videos/original/content',
      ]);
      final item = (await repository.itemsForBatch(ticket.batchId)).single;
      expect(item.durationMs, 5000);
      await UsageRecorder.instance.flush();
      final row = (await ledger.queryRequests(
        dayStart: null,
        dayEnd: null,
      )).single;
      expect(row.media?.seconds, 5);
      expect(row.costMicros, 250000);
      expect(item.mime, 'video/mp4');
      expect(
        await File(
          KelivoFileUri.resolveToAbsolute(item.path, root: root.path)!,
        ).exists(),
        true,
      );
    },
  );

  test('remote poll errors do not submit a second generation job', () async {
    var submits = 0;
    var reads = 0;
    final delays = <Duration>[];
    final gateway = provider('gateway').copyWith(models: ['sora-2']);
    final runner = MediaGenerationRunner(
      repository: repository,
      files: files,
      delay: (duration) async => delays.add(duration),
      clientFactory: (_, _) => MockClient((sent) async {
        if (sent.method == 'POST') {
          submits++;
          return http.Response('{"id":"video-job","status":"queued"}', 200);
        }
        reads++;
        return http.Response('{"error":{"code":"overload"}}', 503);
      }),
    );
    addTearDown(runner.dispose);
    final ticket = await runner.enqueue(
      provider: gateway,
      request: const MediaRequest(
        modelId: 'sora-2',
        mode: MediaMode.video,
        prompt: 'A scene',
        aspectRatio: '16:9',
      ),
    );
    expect(await ticket.completed, GenerationStatus.failed);
    expect(submits, 1);
    expect(reads, 4);
    expect(delays.map((duration) => duration.inSeconds), [2, 1, 2, 4]);
    final details = jsonDecode(
      (await repository.batch(ticket.batchId))!.errorJson!,
    );
    final retries = (details['retries'] as List).cast<Map<String, dynamic>>();
    expect(retries.map((attempt) => attempt['status']), [503, 503, 503]);
    expect(retries.map((attempt) => attempt['waitMs']), [1000, 2000, 4000]);
  });

  test('retired hosts are excluded and Vertex AI retains Veo', () {
    const resolver = MediaAdapterResolver();
    final openai = provider(
      'openai',
    ).copyWith(baseUrl: 'https://api.openai.com/v1');
    expect(resolver.resolve(openai, MediaMode.video), isNull);
    final gemini = provider('gemini').copyWith(
      providerType: ProviderKind.google,
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
    );
    expect(resolver.resolve(gemini, MediaMode.video), isNull);
    expect(
      resolver.resolve(gemini.copyWith(vertexAI: true), MediaMode.video),
      isA<VeoVideoAdapter>(),
    );
  });

  test(
    'creation cleanup deletes finished batches before the date cutoff',
    () async {
      final runner = MediaGenerationRunner(
        repository: repository,
        files: files,
      );
      addTearDown(runner.dispose);
      await runner.initialized;
      final cutoff = DateTime(2026, 10, 2);
      final before = cutoff.subtract(const Duration(days: 1));
      final generations = await files.directory();
      for (final (id, date, status) in [
        ('older', before, GenerationStatus.succeeded),
        ('older-failed', before, GenerationStatus.failed),
        ('older-active', before, GenerationStatus.downloading),
        ('at-cutoff', cutoff, GenerationStatus.succeeded),
      ]) {
        await repository.enqueue(
          GenerationBatchRowsCompanion.insert(
            id: id,
            providerId: 'provider',
            modelId: model,
            mode: MediaMode.image,
            prompt: 'Fixture',
            paramsJson: '{}',
            referencesJson: '[]',
            status: status,
            source: GenerationSource.workbench,
            createdAt: date,
          ),
        );
        final folder = await Directory(
          p.join(generations.path, id, 'refs'),
        ).create(recursive: true);
        await File(p.join(folder.path, 'reference.png')).writeAsBytes([0]);
        if (status == GenerationStatus.succeeded) {
          await repository.addItem(
            GenerationItemRow(
              id: '$id-item',
              batchId: id,
              ordinal: 0,
              mode: MediaMode.image,
              path: 'kelivo-file:///generations/$id/artwork.png',
              mime: 'image/png',
              byteSize: 1,
              favorite: false,
              status: GenerationItemStatus.ready,
              createdAt: date,
            ),
          );
        }
      }
      expect(
        await StorageUsageService.clearCreationBatches(runner, cutoff: cutoff),
        2,
      );
      expect(await repository.itemsForBatch('older'), isEmpty);
      for (final id in ['older', 'older-failed']) {
        expect(await repository.batch(id), isNull);
        expect(await Directory(p.join(generations.path, id)).exists(), isFalse);
      }
      for (final id in ['older-active', 'at-cutoff']) {
        expect(await repository.batch(id), isNotNull);
        expect(await Directory(p.join(generations.path, id)).exists(), isTrue);
      }
      expect(
        await StorageUsageService.clearCreationBatches(runner, cutoff: cutoff),
        0,
      );
    },
  );

  test('unfinished rows are marked interrupted on startup', () async {
    for (final status in [
      GenerationStatus.queued,
      GenerationStatus.running,
      GenerationStatus.downloading,
      GenerationStatus.succeeded,
    ]) {
      await repository.enqueue(
        GenerationBatchRowsCompanion.insert(
          id: status.name,
          providerId: 'provider',
          modelId: model,
          mode: MediaMode.image,
          prompt: 'A test',
          paramsJson: '{}',
          referencesJson: '[]',
          status: status,
          source: GenerationSource.workbench,
          createdAt: DateTime.now(),
        ),
      );
    }
    final runner = MediaGenerationRunner(repository: repository, files: files);
    addTearDown(runner.dispose);
    await runner.initialized;
    for (final status in [
      GenerationStatus.queued,
      GenerationStatus.running,
      GenerationStatus.downloading,
    ]) {
      expect(
        (await repository.batch(status.name))!.status,
        GenerationStatus.interrupted,
      );
    }
    expect(
      (await repository.batch('succeeded'))!.status,
      GenerationStatus.succeeded,
    );
  });

  test('cleanup restores the files if the database delete fails', () async {
    final rejecting = _RejectDeleteRepository(database);
    final runner = MediaGenerationRunner(repository: rejecting, files: files);
    addTearDown(runner.dispose);
    await runner.initialized;
    final date = DateTime(2026);
    await repository.enqueue(
      GenerationBatchRowsCompanion.insert(
        id: 'protected',
        providerId: 'provider',
        modelId: model,
        mode: MediaMode.image,
        prompt: 'A test',
        paramsJson: '{}',
        referencesJson: '[]',
        status: GenerationStatus.succeeded,
        source: GenerationSource.workbench,
        createdAt: date,
      ),
    );
    final file = File(
      p.join((await files.directory()).path, 'protected', 'image.png'),
    );
    await file.create(recursive: true);
    await file.writeAsString('fixture artwork');
    await expectLater(
      StorageUsageService.clearCreationBatches(
        runner,
        cutoff: DateTime(2026, 10),
      ),
      throwsStateError,
    );
    expect(await repository.batch('protected'), isNotNull);
    expect(await file.readAsString(), 'fixture artwork');

    final folder = file.parent;
    final pending = await Directory(
      p.join(folder.parent.path, '.pending-deletions'),
    ).create();
    await folder.rename(p.join(pending.path, 'protected'));
    final removed = await Directory(
      p.join(pending.path, 'already-removed'),
    ).create();
    await runner.recoverBatchDeletions();
    expect(await file.readAsString(), 'fixture artwork');
    expect(await removed.exists(), isFalse);
  });
}
