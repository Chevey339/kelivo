import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/services/tts/network_tts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const text = '你好，Kelivo！';
  const end3 =
      '{"event":"final","is_final":true,"reason":"TTS_STREAM_FINAL_REASON_CLOSED"}';
  const end2 = '{"code":20000000,"message":"OK","data":null}';
  const audio3 = '{"event":"audio","audio":"AQI="}';
  const audio2 = '{"code":0,"message":"","data":"AQI="}';

  VolcengineTtsOptions options({
    VolcengineTtsModel model = VolcengineTtsModel.v3,
    String baseUrl = '',
    String voiceId = '',
  }) => VolcengineTtsOptions(
    id: 'reader',
    enabled: true,
    name: 'Doubao',
    apiKey: 'speech-secret',
    model: model,
    baseUrl: baseUrl,
    voiceId: voiceId,
  );

  test('Volcengine profiles restore per-model defaults and custom IDs', () {
    final defaults =
        TtsServiceOptions.fromJson({'kind': 'volcengine'})
            as VolcengineTtsOptions;
    expect(defaults.model, VolcengineTtsModel.v3);
    expect(defaults.voiceId, 'multi_female_tuanzi_v3_uranus_bigtts');
    expect(defaults.baseUrl, 'https://voice.cn-beijing.volces.com/api/v3');
    for (final version in VolcengineTtsModel.values) {
      final profile = options(
        model: version,
        baseUrl: 'https://voice.example/api',
        voiceId: 'my/custom-id',
      );
      expect(
        TtsServiceOptions.fromJson(profile.toJson()).toJson(),
        profile.toJson(),
      );
    }
  });

  test(
    '3.0 streams JSONL across UTF-8 and packet boundaries, stops at final',
    () async {
      final client = MockClient.streaming((request, body) async {
        expect(request.method, 'POST');
        expect(
          request.url.toString(),
          'https://voice.cn-beijing.volces.com/api/v3/text-to-speech/multi_female_tuanzi_v3_uranus_bigtts/streaming',
        );
        expect(request.followRedirects, isFalse);
        expect(request.headers['X-Api-Key'], 'speech-secret');
        expect(request.headers['X-Request-Id'], isNotEmpty);
        expect(request.headers['X-Api-Resource-Id'], isNull);
        expect(jsonDecode(await body.bytesToString()), {
          'model_id': 'doubao-seed-tts-3.0',
          'text': text,
          'output_format': {'format': 'mp3', 'sample_rate': 24000},
        });
        final bytes = utf8.encode(
          '{"event":"ready"}\n$audio3\r\n'
          '{"event":"alignment","text":"你好"}\n\n'
          '{"event":"audio","audio":"AwQ="}\n$end3\n',
        );
        final split = bytes.indexOf(0xe4) + 1;
        return http.StreamedResponse(
          Stream.fromIterable([
            bytes.sublist(0, 3),
            bytes.sublist(3, split),
            bytes.sublist(split),
          ]),
          200,
          headers: {'content-type': 'text/plain; charset=utf-8'},
        );
      });
      final result = await NetworkTtsService.synthesize(
        options: options(),
        text: text,
        client: client,
      );
      expect(result.mime, 'audio/mpeg');
      expect(result.bytes, [1, 2, 3, 4]);
    },
  );

  test('2.0 uses the resource ID and skips sentence metadata', () async {
    final client = MockClient((request) async {
      expect(
        request.url.toString(),
        'https://openspeech.bytedance.com/api/v3/tts/unidirectional',
      );
      expect(request.headers['X-Api-Key'], 'speech-secret');
      expect(request.headers['X-Api-Request-Id'], isNotEmpty);
      expect(request.headers['X-Api-Resource-Id'], 'seed-tts-2.0');
      expect(jsonDecode(request.body), {
        'req_params': {
          'text': text,
          'speaker': 'zh_female_vv_uranus_bigtts',
          'audio_params': {'format': 'mp3', 'sample_rate': 24000},
        },
      });
      return http.Response(
        '$audio2\n{"code":0,"sentence":{},"data":null}\n$audio2\n$end2',
        200,
      );
    });
    final result = await NetworkTtsService.synthesize(
      options: options(model: VolcengineTtsModel.v2),
      text: text,
      client: client,
    );
    expect(result.bytes, [1, 2, 1, 2]);
    expect(result.mime, 'audio/mpeg');
  });

  test('2.0 routes saved S_ voices to the voice cloning resource', () async {
    final profile = options(model: VolcengineTtsModel.v2, voiceId: ' S_demo ');
    final client = MockClient((request) async {
      expect(
        request.url.toString(),
        'https://openspeech.bytedance.com/api/v3/tts/unidirectional',
      );
      expect(request.headers['X-Api-Key'], 'speech-secret');
      expect(request.headers['X-Api-Resource-Id'], 'seed-icl-2.0');
      expect(jsonDecode(request.body)['req_params'], {
        'speaker': 'S_demo',
        'model': 'seed-tts-2.0-standard',
        'text': text,
        'audio_params': {'format': 'mp3', 'sample_rate': 24000},
      });
      return http.Response('$audio2\n$end2', 200);
    });
    final result = await NetworkTtsService.synthesize(
      options: TtsServiceOptions.fromJson(profile.toJson()),
      text: text,
      client: client,
    );
    expect(result.bytes, [1, 2]);
  });

  test(
    'gateway prefix and query survive, voice ID is one path segment',
    () async {
      for (final model in VolcengineTtsModel.values) {
        final v3 = model == VolcengineTtsModel.v3;
        final voiceId = v3 ? 'S_id/a ?#' : 'id/a ?#';
        final client = MockClient((request) async {
          expect(request.url.queryParameters, {'region': 'cn'});
          if (v3) {
            expect(request.headers['X-Api-Resource-Id'], isNull);
            expect(request.url.pathSegments, [
              'proxy',
              'api',
              'text-to-speech',
              voiceId,
              'streaming',
            ]);
            return http.Response('$audio3\n$end3', 200);
          }
          expect(request.url.path, '/proxy/api/tts/unidirectional');
          expect(request.headers['X-Api-Resource-Id'], 'seed-tts-2.0');
          expect(jsonDecode(request.body)['req_params']['speaker'], voiceId);
          return http.Response('$audio2\n$end2', 200);
        });
        await NetworkTtsService.synthesize(
          options: options(
            model: model,
            baseUrl: 'https://gateway.example/proxy/api/?region=cn',
            voiceId: voiceId,
          ),
          text: text,
          client: client,
        );
      }
    },
  );

  test(
    'never returns incomplete, malformed or failed audio or echoes response secrets',
    () async {
      for (final body in [
        end3,
        audio3,
        '$audio3\n{"event":"error","error":{"message":"speech-secret"}}',
        '$audio3\n{"event":"final","reason":"failed"}',
        '$audio3\n{"event":"audio"}\n$end3',
        '$audio3\n{"event":"audio","audio":"%!!"}\n$end3',
        'speech-secret',
        end2,
        audio2,
        '$audio2\n{"code":45000001,"message":"speech-secret"}',
        '$audio2\n{"code":0,"data":null}\n$end2',
      ]) {
        final v2 = body.startsWith('{"code"');
        final request = NetworkTtsService.synthesize(
          options: options(
            model: v2 ? VolcengineTtsModel.v2 : VolcengineTtsModel.v3,
          ),
          text: text,
          client: MockClient((_) async => http.Response(body, 200)),
        );
        await expectLater(
          request,
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'description',
              isNot(contains('speech-secret')),
            ),
          ),
          reason: body,
        );
      }
      await expectLater(
        NetworkTtsService.synthesize(
          options: options(),
          text: text,
          client: MockClient((_) async => http.Response('speech-secret', 401)),
        ),
        throwsA(
          isA<HttpException>().having(
            (e) => e.message,
            'message',
            allOf(contains('401'), isNot(contains('speech-secret'))),
          ),
        ),
      );
    },
  );

  test('connection errors do not reveal gateway credentials', () async {
    final client = MockClient((request) async {
      throw http.ClientException('Connection failed', request.url);
    });
    await expectLater(
      NetworkTtsService.synthesize(
        options: options(
          baseUrl: 'https://gateway.example?token=private-token',
        ),
        text: text,
        client: client,
      ),
      throwsA(
        isA<HttpException>().having(
          (e) => e.toString(),
          'description',
          isNot(contains('private-token')),
        ),
      ),
    );
  });

  test(
    'rejects invalid endpoints and incompatible voices before sending',
    () async {
      final client = MockClient((_) async => fail('Unexpected HTTP request'));
      for (final profile in [
        options(baseUrl: 'wss://invalid.example'),
        options(baseUrl: 'https://user:pwd@gateway.example'),
        options(baseUrl: 'https://gateway.example/#fragment'),
        options(voiceId: '..'),
        options(voiceId: VolcengineTtsModel.v2.defaultVoiceId),
      ]) {
        await expectLater(
          NetworkTtsService.synthesize(
            options: profile,
            text: text,
            client: client,
          ),
          throwsFormatException,
        );
      }
    },
  );

  test(
    'stopping during a stalled response aborts the request and subscription',
    () async {
      final listening = Completer<void>();
      final closed = Completer<void>();
      final stream = StreamController<List<int>>(
        onListen: listening.complete,
        onCancel: closed.complete,
      );
      addTearDown(stream.close);
      late Future<void> aborted;
      var stop = false;
      final client = MockClient.streaming((request, body) async {
        aborted = (request as http.AbortableRequest).abortTrigger!;
        return http.StreamedResponse(stream.stream, 200);
      });
      final pending = NetworkTtsService.synthesize(
        options: options(),
        text: text,
        client: client,
        cancelled: () => stop,
      );
      await listening.future;
      stream.add(utf8.encode('$audio3\n'));
      stop = true;
      await expectLater(pending, throwsA(isA<Exception>()));
      await Future.wait([aborted, closed.future]);
    },
    timeout: const Timeout(Duration(seconds: 5)),
  );
}
