import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/services/media/adapters/ark_video.dart';
import 'package:Kelivo/core/services/media/adapters/dashscope_video.dart';
import 'package:Kelivo/core/services/media/adapters/minimax_video.dart';
import 'package:Kelivo/core/services/media/media_adapter.dart';
import 'package:Kelivo/core/services/media/media_adapter_resolver.dart';
import 'package:Kelivo/core/services/media/media_request.dart';
import 'package:Kelivo/core/services/media/media_usage_meter.dart';
import 'package:Kelivo/core/services/network/dio_http_client.dart';
import 'package:Kelivo/core/services/network/media_http_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'adapters/video_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late File clip;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('video-reference');
    clip = File('${directory.path}/camera.mp4');
  });
  tearDown(() async => directory.delete(recursive: true));

  test(
    'reads v0 and v1 movie headers after the media data and rejects truncated boxes',
    () async {
      for (final wide in [false, true]) {
        final header = ByteData(wide ? 32 : 20)
          ..setUint8(0, wide ? 1 : 0)
          ..setUint32(wide ? 20 : 12, 1000)
          ..setUint32(wide ? 28 : 16, 3500);
        await clip.writeAsBytes([
          0,
          0,
          0,
          12,
          ...ascii.encode('ftypisom'),
          0,
          0,
          0,
          16,
          ...ascii.encode('mdat01234567'),
          0,
          0,
          0,
          16 + header.lengthInBytes,
          ...ascii.encode('moov'),
          0,
          0,
          0,
          8 + header.lengthInBytes,
          ...ascii.encode('mvhd'),
          ...header.buffer.asUint8List(),
        ]);
        final ref = await localVideoReference(clip.path);
        expect(ref.durationMs, 3500);
        expect(ref.videoBytes, await clip.length());
        expect(
          MediaReference.fromJson(jsonDecode(jsonEncode(ref))).durationMs,
          3500,
        );
      }
      await clip.writeAsBytes([0, 0, 0, 1, ...ascii.encode('moov')]);
      await expectLater(localVideoReference(clip.path), throwsFormatException);
    },
  );

  test(
    'validation tracks native protocol, input time, size, and joint Wan duration',
    () {
      const resolver = MediaAdapterResolver();
      VideoReferenceLimits? limits(String base, String id) => resolver
          .capabilities(videoProvider(base, id), MediaMode.video, id)
          ?.videoReferences;
      const wan = 'wan3.0-video-prime';
      final direct = limits(
        'https://dashscope.aliyuncs.com/compatible-mode/v1',
        wan,
      )!;
      expect(direct.localMaxMb, 100);
      const remote = MediaReference(
        'https://example.org/clip.mp4',
        role: MediaReferenceRole.video,
      );
      expect(
        direct.validate([remote], outputSeconds: 30),
        VideoReferenceError.combinedDuration,
      );
      expect(
        limits('https://tokendance.space/gateway/v1', wan)!.localMaxMb,
        isNull,
      );
      expect(limits('https://api.minimax.io/v1', 'MiniMax-H3')!.localMaxMb, 50);
      expect(
        limits('https://api.minimax.io/v1', 'MiniMax-H3-Max-Turbo')!.count,
        3,
      );
      expect(
        limits('https://tokendance.space/gateway/v1', 'minimax-h3-max'),
        isNull,
      );
      expect(limits('https://dashscope.aliyuncs.com/v1', 'wan2.6-i2v'), isNull);
      expect(direct.acceptsLink('asset://asset-id'), isFalse);
      expect(direct.acceptsLink('file:///tmp/a.mov'), isFalse);
      expect(direct.acceptsLink('https://secret@example.org/video'), isFalse);
      MediaReference video(int ms, {int bytes = 42}) => MediaReference(
        'clip.mov',
        role: MediaReferenceRole.video,
        durationMs: ms,
        videoBytes: bytes,
      );
      expect(
        direct.validate([video(8000), video(7000)], outputSeconds: 15),
        isNull,
      );
      expect(
        direct.validate([video(8000), video(7001)]),
        VideoReferenceError.countOrDuration,
      );
      expect(
        direct.validate([video(8000)], outputSeconds: 23),
        VideoReferenceError.combinedDuration,
      );
      expect(direct.validate([video(999)]), VideoReferenceError.file);
      expect(
        direct.validate([video(1000, bytes: 101 * 1024 * 1024)]),
        VideoReferenceError.file,
      );
      expect(
        direct.validate(List.filled(6, video(1000))),
        VideoReferenceError.countOrDuration,
      );
    },
  );

  test(
    'Ark offers the resolution set of each reference model and region-specific upload support',
    () {
      const base = 'https://ark.cn-beijing.volces.com/api/v3';
      for (final (id, choices) in [
        ('seedance-2.5', ['720p', '480p', '1080p', '4k']),
        ('seedance-2.5-flash', ['720p', '480p']),
        ('seedance-2.6', ['720p', '1080p', '4k']),
        ('seedance-2.6-flash', ['720p', '480p', '1080p']),
      ]) {
        expect(
          const ArkVideoAdapter()
              .capabilities(videoProvider(base, id), id)
              .resolutions,
          choices,
        );
      }
      const id = 'wan3.0-video';
      final us = videoProvider(
        'https://dashscope-us.aliyuncs.com/compatible-mode/v1',
        id,
      );
      expect(
        const DashScopeVideoAdapter()
            .capabilities(us, id)
            .videoReferences!
            .localMaxMb,
        isNull,
      );
    },
  );

  test(
    'Seedance accepts asset IDs on Ark only and marks references separately from frames',
    () async {
      const adapter = ArkVideoAdapter();
      for (final (id, count) in [
        ('seedance-2.0-fast', 3),
        ('doubao-seedance-2-5', 10),
        ('seedance-2.6-flash', 5),
      ]) {
        final cfg = videoProvider(
          'https://ark.cn-beijing.volces.com/api/v3',
          id,
        );
        final limits = adapter.capabilities(cfg, id).videoReferences!;
        expect(limits.count, count);
        expect(limits.acceptsLink('asset://asset-id'), isTrue);
        expect(
          adapter
              .capabilities(videoProvider('https://relay.test', id), id)
              .videoReferences!
              .acceptsLink('asset://asset-id'),
          isFalse,
        );
        final client = MockClient((req) async {
          if (req.method == 'POST') {
            final body = jsonDecode(req.body);
            expect(body['content'].last, {
              'type': 'video_url',
              'role': 'reference_video',
              'video_url': {'url': 'asset://asset-id'},
            });
            expect(
              body['omni_reference_task_type'],
              count == 3 ? null : 'reference',
            );
            return videoJson({'id': 'task'});
          }
          return videoJson({
            'status': 'succeeded',
            'content': {'video_url': 'https://cdn.test/output.mp4'},
          });
        });
        final request = videoRequest(
          id,
          frames: const [
            MediaReference('asset://asset-id', role: MediaReferenceRole.video),
          ],
        );
        await adapter
            .generate(videoContext(cfg, client), request)
            .drain<void>();
        final usage = MediaUsageMeter().failed(request);
        expect(usage.inputImages, 0);
        expect(usage.attributes['input_video'], true);
        expect(usage.attributes['mode'], 'video-to-video');
      }
    },
  );

  for (final miniMax in [false, true]) {
    test(
      '${miniMax ? 'MiniMax' : 'Wan'} streams a local input before the generation POST without exposing credentials',
      () async {
        final model = miniMax ? 'MiniMax-H3' : 'wan3.0-video';
        final cfg = videoProvider(
          miniMax
              ? 'https://api.minimax.io/v1'
              : 'https://dashscope.aliyuncs.com/compatible-mode/v1',
          model,
        );
        final photo = await File(
          '${directory.path}/photo.png',
        ).writeAsString('photo');
        await clip.writeAsBytes(Uint8List(512 * 1024));
        final request = videoRequest(
          model,
          frames: [
            MediaReference(photo.path),
            MediaReference(clip.path, role: MediaReferenceRole.video),
          ],
        );
        var uploads = 0, submissions = 0;
        http.StreamedResponse ok(Map<String, dynamic> data) =>
            http.StreamedResponse(
              Stream.value(utf8.encode(jsonEncode(data))),
              200,
            );
        final client = MockClient.streaming((req, stream) async {
          final path = req.url.path;
          if (path.endsWith('/uploads')) {
            expect(req.url.queryParameters, {
              'action': 'getPolicy',
              'model': model,
            });
            expect(req.headers['authorization'], 'Bearer fixture-key');
            return ok({
              'data': {
                'upload_host': 'https://files.oss-cn-beijing.aliyuncs.com',
                'oss_access_key_id': 'key',
                'signature': 'signature',
                'policy': 'policy',
                'upload_dir': 'dashscope-instant/folder',
                'x_oss_object_acl': 'private',
                'x_oss_forbid_overwrite': 'true',
              },
            });
          }
          if (req is StreamingMultipartRequest) {
            uploads++;
            expect(req.files.single.length, uploads == 1 ? 5 : 512 * 1024);
            var chunks = 0;
            await for (final chunk in stream) {
              expect(chunk.length, lessThan(512 * 1024));
              chunks++;
            }
            expect(chunks, greaterThan(2));
            if (miniMax) {
              expect(path, '/v1/files/upload');
              expect(req.headers['authorization'], 'Bearer fixture-key');
              expect(req.fields['purpose'], 'video_generation_input');
              return ok({
                'file': {'file_id': 40 + uploads},
              });
            }
            expect(req.url.host, 'files.oss-cn-beijing.aliyuncs.com');
            expect(req.headers.containsKey('authorization'), false);
            expect(
              req.fields['key'],
              'dashscope-instant/folder/${req.files.single.filename}',
            );
            expect(req.fields['OSSAccessKeyId'], 'key');
            return ok({});
          }
          if (req.method == 'POST') {
            submissions++;
            expect(uploads, 2);
            final body = jsonDecode(await stream.bytesToString());
            if (miniMax) {
              expect(body['content'][1]['role'], 'reference_image');
              expect(body['content'][1]['image_url']['url'], 'mm_file://41');
              expect(body['content'].last['video_url']['url'], 'mm_file://42');
              return ok({'task_id': 'task'});
            }
            expect(req.headers['X-DashScope-OssResourceResolve'], 'enable');
            final media = body['input']['media'];
            expect(media.first['type'], 'reference_image');
            expect(media.first['url'], startsWith('oss://'));
            expect(media.last['type'], 'reference_video');
            expect(
              media.last['url'],
              startsWith('oss://dashscope-instant/folder/'),
            );
            return ok({
              'output': {'task_id': 'task'},
            });
          }
          const url = 'https://cdn.test/output.mp4';
          return ok(
            miniMax
                ? {
                    'task': {
                      'status': 'succeeded',
                      'content': {'url': url},
                    },
                  }
                : {
                    'output': {'task_status': 'SUCCEEDED', 'video_url': url},
                  },
          );
        });
        final MediaAdapter adapter = miniMax
            ? const MiniMaxVideoAdapter()
            : const DashScopeVideoAdapter();
        await adapter
            .generate(videoContext(cfg, client), request)
            .drain<void>();
        expect((uploads, submissions), (2, 1));
      },
    );
  }

  test('policy secrets and video links are elided from diagnostic bodies', () {
    for (final value in [
      {
        'file': {'file_id': 'secret', 'purpose': 'video_generation_input'},
      },
      {'message': 'failed asset://secret, mm_file://secret and oss://secret'},
      {
        'data': {
          'oss_access_key_id': 'secret',
          'policy': 'secret',
          'signature': 'secret',
        },
      },
      {
        'content': [
          {
            'type': 'video_url',
            'video_url': {'url': 'asset://secret'},
          },
        ],
      },
      {
        'input': {
          'media': [
            {'type': 'reference_video', 'url': 'https://cdn.test/secret'},
          ],
        },
      },
    ]) {
      final bytes = utf8.encode(jsonEncode(value));
      expect(
        MediaHttpLog.describeBytes(bytes.length, 'application/json', bytes),
        isNot(contains('secret')),
      );
    }
  });
}
