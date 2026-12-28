import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:Kelivo/core/services/tts/network_tts.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('TtsServiceOptions', () {
    test('Gemini uses the effective model for testing and saving edits', () {
      const old = 'gemini-2.5-flash-preview-tts';
      for (final (url, expected) in [
        ('https://gateway.example/v1beta', old),
        (
          'https://generativelanguage.googleapis.com/v1beta',
          'gemini-3.8-flash-lite-tts',
        ),
      ]) {
        final options = GeminiTtsOptions(
          enabled: true,
          name: 'My reader',
          apiKey: 'saved-key',
          baseUrl: url,
          model: old,
          voiceName: 'Puck',
        );
        expect(options.model, expected);
        expect(options.toJson()['model'], expected);
      }
    });

    test('DeepSeek restores its defaults and round-trips custom settings', () {
      final defaults =
          TtsServiceOptions.fromJson({'kind': 'deepseek'})
              as DeepSeekTtsOptions;
      expect(defaults.baseUrl, 'https://api.deepseek.com/v1');
      expect(defaults.voiceId, 'stella');
      final options = DeepSeekTtsOptions(
        id: 'saved-voice',
        enabled: true,
        name: 'My voice',
        apiKey: 'test-key',
        baseUrl: 'https://example.com/proxy/v1',
        voiceId: 'tide',
      );
      expect(
        TtsServiceOptions.fromJson(options.toJson()).toJson(),
        options.toJson(),
      );
    });

    test(
      'saved official Speech configurations use Realtime after upgrading',
      () {
        for (final kind in [null, 'openai']) {
          for (final model in [
            null,
            'gpt-4o-mini-tts',
            'gpt-4o-mini-tts-2025-03-20',
            'gpt-4o-mini-tts-2025-12-15',
            'tts-1',
            'tts-1-hd',
          ]) {
            final options = TtsServiceOptions.fromJson({
              if (kind != null) 'kind': kind,
              if (model != null) 'model': model,
              if (kind != null) 'baseUrl': 'https://API.OPENAI.COM:443/v1/',
              'id': 'selected-voice',
              'name': 'My reader',
              'apiKey': 'saved-key',
              'enabled': false,
              'voice': 'coral',
            });
            expect(options.toJson(), {
              'id': 'selected-voice',
              'name': 'My reader',
              'apiKey': 'saved-key',
              'enabled': false,
              'kind': 'openai_realtime',
              'websocketUrl': 'wss://api.openai.com/v1/realtime',
              'model': 'gpt-realtime-2.1-mini',
              'voice': 'coral',
              'instruction': '',
            });
          }
        }
        for (final voice in ['fable', 'nova', 'onyx']) {
          final options = TtsServiceOptions.fromJson({
            'kind': 'openai',
            'voice': voice,
          });
          expect((options as OpenAiRealtimeTtsOptions).voice, 'alloy');
        }
      },
    );

    test(
      'preserves older third-party endpoints and explicit Speech services',
      () {
        for (final kind in [null, 'openai']) {
          for (final url in [
            'https://tts.example.com/v1',
            'https://api.openai.com.example.com/v1',
            'https://api.openai.com:8443/v1',
            'https://api.openai.com/custom/v1',
          ]) {
            final options =
                TtsServiceOptions.fromJson({
                      if (kind != null) 'kind': kind,
                      'baseUrl': url,
                      'voice': 'nova',
                    })
                    as OpenAiTtsOptions;
            expect(options.model, 'gpt-4o-mini-tts');
            expect(options.baseUrl, url);
            expect(options.voice, 'nova');
            expect(
              TtsServiceOptions.fromJson(options.toJson()).toJson(),
              options.toJson(),
            );
          }
        }
        final explicitSpeech = OpenAiTtsOptions(
          enabled: true,
          name: 'HTTP Speech',
          apiKey: 'key',
          baseUrl: 'https://api.openai.com/v1',
          model: 'tts-1',
          voice: 'nova',
        );
        expect(
          (TtsServiceOptions.fromJson(explicitSpeech.toJson())
                  as OpenAiTtsOptions)
              .toJson(),
          explicitSpeech.toJson(),
        );
      },
    );

    test('deserializes RikkaHub-aligned provider defaults', () {
      final openAiRealtime = TtsServiceOptions.fromJson({
        'kind': 'openai_realtime',
        'enabled': true,
      });
      expect(openAiRealtime, isA<OpenAiRealtimeTtsOptions>());
      expect(
        (openAiRealtime as OpenAiRealtimeTtsOptions).websocketUrl,
        'wss://api.openai.com/v1/realtime',
      );
      expect(openAiRealtime.model, 'gpt-realtime-2.1-mini');
      expect(openAiRealtime.voice, 'alloy');
      expect(openAiRealtime.instruction, isEmpty);
      expect(
        networkTtsKindDisplayName(NetworkTtsKind.openaiRealtime),
        'OpenAI Realtime',
      );
      expect(
        networkTtsKindDisplayName(NetworkTtsKind.openai),
        'OpenAI Compatible',
      );
      expect(
        isValidOpenAiRealtimeTtsEndpoint('wss://api.openai.com/v1/realtime'),
        isTrue,
      );
      expect(
        isValidOpenAiRealtimeTtsEndpoint('ws://127.0.0.1:8080/realtime'),
        isTrue,
      );
      expect(
        isValidOpenAiRealtimeTtsEndpoint('https://api.openai.com/v1/realtime'),
        isFalse,
      );
      expect(
        isValidOpenAiRealtimeTtsEndpoint(
          'wss://user:pass@api.openai.com/v1/realtime',
        ),
        isFalse,
      );
      expect(
        isValidOpenAiRealtimeTtsEndpoint(
          'wss://api.openai.com/v1/realtime#frag',
        ),
        isFalse,
      );

      final openAiCompatible = TtsServiceOptions.fromJson({
        'kind': 'openai_compatible',
        'enabled': true,
      });
      expect(openAiCompatible, isA<OpenAiTtsOptions>());
      expect((openAiCompatible as OpenAiTtsOptions).name, 'OpenAI Compatible');
      expect(openAiCompatible.model, 'tts-1');
      final openAiCustom = TtsServiceOptions.fromJson({
        'kind': 'openai',
        'enabled': true,
        'model': 'kokoro',
      });
      expect((openAiCustom as OpenAiTtsOptions).model, 'kokoro');

      final qwen = TtsServiceOptions.fromJson({
        'kind': 'qwen',
        'enabled': true,
      });
      final groq = TtsServiceOptions.fromJson({
        'kind': 'groq',
        'enabled': true,
      });
      final xai = TtsServiceOptions.fromJson({'kind': 'xai', 'enabled': true});
      final minimax = TtsServiceOptions.fromJson({
        'kind': 'minimax',
        'enabled': true,
      });

      expect(qwen, isA<QwenTtsOptions>());
      expect(
        (qwen as QwenTtsOptions).baseUrl,
        'https://dashscope.aliyuncs.com/api/v1',
      );
      expect(qwen.model, 'qwen3-tts-flash');
      expect(qwen.voice, 'Cherry');
      expect(qwen.languageType, 'Auto');

      expect(groq, isA<GroqTtsOptions>());
      expect(
        (groq as GroqTtsOptions).baseUrl,
        'https://api.groq.com/openai/v1',
      );
      expect(groq.model, 'canopylabs/orpheus-v1-english');
      expect(groq.voice, 'austin');

      expect(xai, isA<XaiTtsOptions>());
      expect((xai as XaiTtsOptions).baseUrl, 'https://api.x.ai/v1');
      expect(xai.voiceId, 'eve');
      expect(xai.language, 'auto');

      expect(minimax, isA<MiniMaxTtsOptions>());
      expect((minimax as MiniMaxTtsOptions).model, 'speech-2.8-turbo');
      expect(minimax.emotion, isEmpty);

      final gemini = TtsServiceOptions.fromJson({
        'kind': 'gemini',
        'enabled': true,
      });
      expect((gemini as GeminiTtsOptions).model, 'gemini-3.8-flash-lite-tts');

      final azure = TtsServiceOptions.fromJson({
        'kind': 'azure',
        'enabled': true,
      });
      expect(azure, isA<AzureTtsOptions>());
      expect((azure as AzureTtsOptions).baseUrl, isEmpty);
      expect(azure.language, 'zh-CN');
      expect(azure.voice, 'zh-CN-XiaoxiaoNeural');
      expect(
        isValidAzureTtsEndpoint('https://eastus.tts.speech.microsoft.com'),
        isTrue,
      );
      expect(
        isValidAzureTtsEndpoint('eastus.tts.speech.microsoft.com'),
        isFalse,
      );
      expect(isValidAzureTtsEndpoint('ftp://example.com'), isFalse);

      final mimo = TtsServiceOptions.fromJson({
        'kind': 'mimo',
        'enabled': true,
        'model': 'mimo-v2-tts',
      });
      expect((mimo as MimoTtsOptions).model, 'mimo-v2.5-tts');
      expect(migrateMimoTtsModel('mimo-v2-tts'), 'mimo-v2.5-tts');

      final qwenAudio = TtsServiceOptions.fromJson({
        'kind': 'qwen_audio',
        'enabled': true,
      });
      expect(qwenAudio, isA<QwenAudioTtsOptions>());
      expect((qwenAudio as QwenAudioTtsOptions).voice, 'longanhuan_v3.6');
      expect(qwenAudio.model, 'qwen-audio-3.0-tts-flash');
    });

    test('round-trips advanced fields for new TTS providers', () {
      final openAiRealtime = OpenAiRealtimeTtsOptions(
        id: 'rt-1',
        enabled: true,
        name: 'Realtime Voice',
        apiKey: 'rt-key',
        websocketUrl: 'wss://proxy.example.com/v1/realtime',
        model: 'gpt-realtime-2.1',
        voice: 'coral',
        instruction: 'Speak warmly',
      );
      final openAiRealtimeAgain =
          TtsServiceOptions.fromJson(openAiRealtime.toJson())
              as OpenAiRealtimeTtsOptions;
      expect(openAiRealtimeAgain.toJson(), openAiRealtime.toJson());

      final miniMax = MiniMaxTtsOptions(
        enabled: true,
        name: 'MiniMax',
        apiKey: 'k',
        baseUrl: 'https://api.minimaxi.com/v1',
        model: 'speech-2.8-turbo',
        voiceId: 'female-shaonv',
        volume: 0.8,
        pitch: 2,
        languageBoost: 'Chinese',
        format: 'flac',
        sampleRate: 24000,
        bitrate: 64000,
        channel: 2,
        subtitleEnable: true,
        pronunciationDictionary: const <String>['Kelivo/ke-li-vo'],
      );
      final miniMaxAgain =
          TtsServiceOptions.fromJson(miniMax.toJson()) as MiniMaxTtsOptions;
      expect(miniMaxAgain.emotion, isEmpty);
      expect(miniMaxAgain.volume, 0.8);
      expect(miniMaxAgain.pitch, 2);
      expect(miniMaxAgain.languageBoost, 'Chinese');
      expect(miniMaxAgain.format, 'flac');
      expect(miniMaxAgain.sampleRate, 24000);
      expect(miniMaxAgain.bitrate, 64000);
      expect(miniMaxAgain.channel, 2);
      expect(miniMaxAgain.subtitleEnable, isTrue);
      expect(miniMaxAgain.pronunciationDictionary, <String>['Kelivo/ke-li-vo']);

      final step = StepTtsOptions(
        enabled: true,
        name: 'Step',
        apiKey: 'k',
        baseUrl: 'https://api.stepfun.com/v1',
        model: 'stepaudio-2.5-tts',
        voice: 'cixingnansheng',
        responseFormat: 'wav',
        speed: 1.25,
        volume: 0.8,
        sampleRate: 16000,
        instruction: 'whisper',
      );
      final stepAgain =
          TtsServiceOptions.fromJson(step.toJson()) as StepTtsOptions;
      expect(stepAgain.responseFormat, 'wav');
      expect(stepAgain.speed, 1.25);
      expect(stepAgain.volume, 0.8);
      expect(stepAgain.sampleRate, 16000);
      expect(stepAgain.instruction, 'whisper');

      final qwenAudio = QwenAudioTtsOptions(
        enabled: true,
        name: 'Qwen Audio',
        apiKey: 'k',
        workspaceId: 'ws',
        region: 'ap-southeast-1',
        model: 'qwen-audio-3.0-tts-flash',
        voice: 'longanhuan_v3.6',
        format: 'wav',
        sampleRate: 24000,
      );
      final qwenAgain =
          TtsServiceOptions.fromJson(qwenAudio.toJson()) as QwenAudioTtsOptions;
      expect(qwenAgain.region, 'ap-southeast-1');
      expect(qwenAgain.format, 'wav');
      expect(qwenAgain.sampleRate, 24000);

      final fish = FishAudioTtsOptions(
        enabled: true,
        name: 'Fish',
        apiKey: 'k',
        baseUrl: 'https://api.fish.audio',
        model: 's2.1-pro',
        referenceId: 'ref',
        format: 'opus',
        temperature: 0.4,
        topP: 0.5,
        speed: 1.1,
        sampleRate: 48000,
        latency: 'balanced',
      );
      final fishAgain =
          TtsServiceOptions.fromJson(fish.toJson()) as FishAudioTtsOptions;
      expect(fishAgain.format, 'opus');
      expect(fishAgain.temperature, 0.4);
      expect(fishAgain.topP, 0.5);
      expect(fishAgain.speed, 1.1);
      expect(fishAgain.sampleRate, 48000);
      expect(fishAgain.latency, 'balanced');

      final mimo = MimoTtsOptions(
        enabled: true,
        name: 'MiMo',
        apiKey: 'k',
        baseUrl: 'https://api.xiaomimimo.com/v1',
        model: 'mimo-v2.5-tts',
        voice: 'mimo_default',
        instruction: 'slow',
        stream: false,
        optimizeTextPreview: true,
      );
      final mimoAgain =
          TtsServiceOptions.fromJson(mimo.toJson()) as MimoTtsOptions;
      expect(mimoAgain.instruction, 'slow');
      expect(mimoAgain.stream, isFalse);
      expect(mimoAgain.optimizeTextPreview, isTrue);
    });

    test('only advertises MiniMax formats safe for chunked playback', () {
      expect(miniMaxAudioFormats, <String>['mp3', 'pcm']);
    });

    test('uses Groq provider-specific 200 character chunks', () {
      final groq = GroqTtsOptions(
        enabled: true,
        name: 'Groq',
        apiKey: 'key',
        baseUrl: 'https://api.groq.com/openai/v1',
        model: 'canopylabs/orpheus-v1-english',
        voice: 'austin',
      );
      final openAi = OpenAiTtsOptions(
        enabled: true,
        name: 'OpenAI Compatible',
        apiKey: 'key',
        baseUrl: 'https://api.openai.com/v1',
        model: 'tts-1',
        voice: 'alloy',
      );

      expect(networkTtsMaxCharsPerRequest(groq), 200);
      expect(networkTtsMaxCharsPerRequest(openAi), 220);
    });
  });

  group('NetworkTtsService', () {
    test(
      'bounds stalled HTTP synthesis and only retries transport failures',
      () {
        fakeAsync((clock) {
          Object? error;
          NetworkTtsService.synthesize(
            options: OpenAiTtsOptions(
              enabled: true,
              name: 'compatible',
              apiKey: '',
              baseUrl: 'https://example.invalid',
              model: 'tts',
              voice: 'voice',
            ),
            text: 'test',
            client: MockClient((_) => Completer<http.Response>().future),
          ).then<void>(
            (_) => fail('Expected a request timeout'),
            onError: (Object e) {
              error = e;
            },
          );
          clock.elapse(const Duration(minutes: 2));
          expect(error, isA<TimeoutException>());
          const kind = NetworkTtsKind.openai;
          expect(networkTtsRetryDelay(kind, error!, 0), isNotNull);
          expect(networkTtsRetryDelay(kind, error!, 2), isNull);
          expect(
            networkTtsRetryDelay(kind, http.RequestAbortedException(), 0),
            isNull,
          );
          expect(
            networkTtsRetryDelay(kind, const FormatException('503'), 0),
            isNull,
          );
          expect(
            networkTtsRetryDelay(kind, const SocketException('reset'), 0),
            isNotNull,
          );
        });
      },
    );

    test('respects server backoff without repeating Azure retries', () async {
      final client = MockClient(
        (_) async => http.Response('retry', 429, headers: {'retry-after': '2'}),
      );
      await expectLater(
        NetworkTtsService.synthesize(
          options: OpenAiTtsOptions(
            enabled: true,
            name: 'compatible',
            apiKey: '',
            baseUrl: 'https://example.invalid',
            model: 'tts',
            voice: 'voice',
          ),
          text: 'test',
          client: client,
        ),
        throwsA(
          isA<TtsHttpException>()
              .having(
                (e) => networkTtsRetryDelay(NetworkTtsKind.openai, e, 0),
                'delay',
                const Duration(seconds: 2),
              )
              .having(
                (e) => networkTtsRetryDelay(NetworkTtsKind.azure, e, 0),
                'Azure retry',
                isNull,
              ),
        ),
      );
    });

    test('Gemini preserves a complete WAV including its metadata', () async {
      final wav = _buildWav([
        ('JUNK', [1, 2, 3]),
        ('fmt ', _pcmFormat(16000)),
        ('data', [4, 5, 6, 7]),
      ]);
      for (final mime in ['audio/wav', null, 'application/octet-stream']) {
        final result = await _synthesizeGeminiAudio(wav, mime);
        expect(result.bytes, wav);
        expect(result.mime, 'audio/wav');
        expect(result.sampleRate, 16000);
      }
    });

    test('Gemini wraps only the PCM samples at the advertised rate', () async {
      final samples = [...ascii.encode('RIFF'), 1, 2, 3, 4, 5, 6, 7, 8];
      for (final (mime, rate) in [
        ('audio/L16;codec=pcm;rate=16000', 16000),
        ('audio/pcm; rate="22050"', 22050),
        ('audio/L16', 24000),
        (null, 24000),
      ]) {
        final result = await _synthesizeGeminiAudio(samples, mime);
        expect(result.mime, 'audio/wav');
        expect(result.sampleRate, rate);
        expect(_riffChunkData(result.bytes, 'fmt '), _pcmFormat(rate));
        expect(_riffChunkData(result.bytes, 'data'), samples);
      }
      final stereo = await _synthesizeGeminiAudio(
        samples,
        'audio/L16;rate=16000;channels=2',
      );
      final format = ByteData.sublistView(_riffChunkData(stereo.bytes, 'fmt '));
      expect(format.getUint16(2, Endian.little), 2);
      expect(format.getUint32(8, Endian.little), 64000);
      expect(_riffChunkData(stereo.bytes, 'data'), samples);
    });

    test('Gemini rejects malformed WAV and incomplete PCM', () async {
      for (final (mime, bytes) in [
        ('audio/wav', [1, 2, 3, 4]),
        ('audio/L16', [1, 2, 3]),
        ('audio/L16;rate=0', [1, 2]),
        ('audio/L16;channels=2', [1, 2]),
        ('audio/mulaw', [1, 2]),
      ]) {
        await expectLater(
          _synthesizeGeminiAudio(bytes, mime),
          throwsFormatException,
        );
      }
    });

    test(
      'DeepSeek sends the selected voice and returns a playable WAV',
      () async {
        const text = '你好，[原文](https://example.com)！';
        final targets = <String>[];
        final server = await _bindServer((request) async {
          targets.add(request.uri.toString());
          expect(request.method, 'POST');
          expect(
            request.headers.value(HttpHeaders.authorizationHeader),
            'Bearer test-key',
          );
          expect(request.headers.contentType?.mimeType, 'application/json');
          expect(jsonDecode(await utf8.decoder.bind(request).join()), {
            'text': text,
            'voice_id': 'tide',
            'format': 'pcm',
            'filter_markdown': false,
          });
          request.response.headers.contentType = ContentType('audio', 'pcm');
          request.response.add([1]);
          await request.response.flush();
          request.response.add([2, 3, 4]);
          await request.response.close();
        });
        addTearDown(() => server.close(force: true));

        for (final base in [
          _hostOnlyBaseUrl(server),
          '${_baseUrl(server)}/?tenant=voice',
          '${_baseUrl(server)}/tools/tts?tenant=voice',
        ]) {
          final result = await NetworkTtsService.synthesize(
            options: DeepSeekTtsOptions(
              enabled: true,
              name: 'DeepSeek',
              apiKey: 'test-key',
              baseUrl: base,
              voiceId: 'tide',
            ),
            text: text,
          );
          expect(result.mime, 'audio/wav');
          expect(
            result.bytes,
            _buildWav([
              ('fmt ', _pcmFormat(24000)),
              ('data', [1, 2, 3, 4]),
            ]),
          );
        }
        expect(targets, [
          '/v1/tools/tts',
          '/api/v1/tools/tts?tenant=voice',
          '/api/v1/tools/tts?tenant=voice',
        ]);
      },
    );

    test(
      'DeepSeek rejects failed, interrupted and malformed responses',
      () async {
        final options = DeepSeekTtsOptions(
          enabled: true,
          name: 'DeepSeek',
          apiKey: 'k',
        );
        Future<NetworkTtsResult> synthesize(http.StreamedResponse response) {
          return NetworkTtsService.synthesize(
            options: options,
            text: 'Hello',
            client: MockClient.streaming((request, _) async {
              expect(
                request.url.toString(),
                'https://api.deepseek.com/v1/tools/tts',
              );
              return response;
            }),
          );
        }

        await expectLater(
          synthesize(
            http.StreamedResponse(
              Stream.value(utf8.encode('invalid key')),
              401,
            ),
          ),
          throwsA(predicate((e) => e.toString().contains('401 invalid key'))),
        );
        Stream<List<int>> interrupted() async* {
          yield [1, 2];
          throw const HttpException(
            'Connection closed before response completed',
          );
        }

        const pcmHeaders = {'content-type': 'audio/pcm'};
        await expectLater(
          synthesize(
            http.StreamedResponse(interrupted(), 200, headers: pcmHeaders),
          ),
          throwsA(isA<HttpException>()),
        );
        for (final bytes in [
          <int>[],
          [1],
        ]) {
          await expectLater(
            synthesize(
              http.StreamedResponse(
                Stream.value(bytes),
                200,
                headers: pcmHeaders,
              ),
            ),
            throwsFormatException,
          );
        }
      },
    );

    test(
      'DeepSeek stops waiting for audio when playback is cancelled',
      () async {
        final bodyStarted = Completer<void>();
        final release = Completer<void>();
        final server = await _bindServer((request) async {
          await request.drain<void>();
          request.response.headers.contentType = ContentType('audio', 'pcm');
          request.response.add([1, 2]);
          await request.response.flush();
          bodyStarted.complete();
          await release.future;
          await request.response.close();
        });
        addTearDown(() async {
          release.complete();
          await server.close(force: true);
        });
        var cancelled = false;
        final synthesis = NetworkTtsService.synthesize(
          options: DeepSeekTtsOptions(
            enabled: true,
            name: 'DeepSeek',
            apiKey: 'k',
            baseUrl: _hostOnlyBaseUrl(server),
          ),
          text: 'Hello',
          cancelled: () => cancelled,
        );
        await bodyStarted.future.timeout(const Duration(seconds: 2));
        cancelled = true;
        await expectLater(
          synthesis,
          throwsA(isA<Exception>()),
        ).timeout(const Duration(seconds: 2));
      },
    );

    test('Azure sends escaped SSML and returns MP3 audio', () async {
      late HttpRequest captured;
      late String requestBody;
      final server = await _bindServer((request) async {
        captured = request;
        requestBody = await utf8.decoder.bind(request).join();
        request.response.statusCode = HttpStatus.ok;
        request.response.add(const <int>[1, 2, 3]);
        await request.response.close();
      });

      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: AzureTtsOptions(
          enabled: true,
          name: 'Azure',
          apiKey: 'azure-key',
          baseUrl: '${_hostOnlyBaseUrl(server)}/cognitiveservices/v1/',
          language: 'zh-CN',
          voice: 'zh-CN-XiaoxiaoNeural',
        ),
        text: '你好 & <Kelivo>',
      );

      expect(captured.uri.path, '/cognitiveservices/v1');
      expect(captured.headers.value('Ocp-Apim-Subscription-Key'), 'azure-key');
      expect(
        captured.headers.value('X-Microsoft-OutputFormat'),
        'audio-24khz-96kbitrate-mono-mp3',
      );
      expect(
        requestBody,
        '<speak version="1.0" xml:lang="zh-CN">'
        '<voice name="zh-CN-XiaoxiaoNeural">'
        '你好 &amp; &lt;Kelivo&gt;</voice></speak>',
      );
      expect(result.mime, 'audio/mpeg');
      expect(result.bytes, <int>[1, 2, 3]);
    });

    test('Azure retries transient responses with bounded backoff', () async {
      var requestCount = 0;
      final stopwatch = Stopwatch()..start();
      final server = await _bindServer((request) async {
        await request.drain<void>();
        requestCount++;
        request.response.statusCode = switch (requestCount) {
          1 => HttpStatus.tooManyRequests,
          2 => HttpStatus.serviceUnavailable,
          _ => HttpStatus.ok,
        };
        if (requestCount == 1) {
          request.response.headers.set(HttpHeaders.retryAfterHeader, '1');
        }
        if (requestCount == 3) {
          request.response.add(const <int>[4, 5, 6]);
        }
        await request.response.close();
      });

      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: AzureTtsOptions(
          enabled: true,
          name: 'Azure',
          apiKey: 'azure-key',
          baseUrl: _hostOnlyBaseUrl(server),
          language: 'zh-CN',
          voice: 'zh-CN-XiaoxiaoNeural',
        ),
        text: '你好',
      );

      expect(requestCount, 3);
      expect(
        stopwatch.elapsed,
        greaterThanOrEqualTo(const Duration(seconds: 1)),
      );
      expect(result.bytes, <int>[4, 5, 6]);
    });

    test('Azure does not retry after cancellation during backoff', () async {
      var requestCount = 0;
      var isCancelled = false;
      final server = await _bindServer((request) async {
        await request.drain<void>();
        requestCount++;
        request.response.statusCode = HttpStatus.serviceUnavailable;
        request.response.headers.set(HttpHeaders.retryAfterHeader, '60');
        await request.response.close();
      });

      addTearDown(() async => server.close(force: true));

      final synthesis = NetworkTtsService.synthesize(
        options: AzureTtsOptions(
          enabled: true,
          name: 'Azure',
          apiKey: 'azure-key',
          baseUrl: _hostOnlyBaseUrl(server),
          language: 'zh-CN',
          voice: 'zh-CN-XiaoxiaoNeural',
        ),
        text: '你好',
        cancelled: () {
          if (!isCancelled) {
            Timer(const Duration(milliseconds: 50), () => isCancelled = true);
          }
          return isCancelled;
        },
      );

      await expectLater(synthesis, throwsA(isA<Exception>()));
      expect(requestCount, 1);
    });

    test(
      'Azure cancellation aborts pending headers and audio streams',
      () async {
        for (final waitForHeaders in <bool>[true, false]) {
          final requestReceived = Completer<void>();
          final bodyStarted = Completer<void>();
          final releaseServer = Completer<void>();
          var isCancelled = false;
          final server = await _bindServer((request) async {
            requestReceived.complete();
            await request.drain<void>();
            try {
              if (waitForHeaders) await releaseServer.future;
              request.response.statusCode = HttpStatus.ok;
              request.response.add(const <int>[1]);
              await request.response.flush();
              if (!bodyStarted.isCompleted) bodyStarted.complete();
              if (!waitForHeaders) await releaseServer.future;
              await request.response.close();
            } catch (_) {}
          });

          final synthesis = NetworkTtsService.synthesize(
            options: AzureTtsOptions(
              enabled: true,
              name: 'Azure',
              apiKey: 'azure-key',
              baseUrl: _hostOnlyBaseUrl(server),
              language: 'zh-CN',
              voice: 'zh-CN-XiaoxiaoNeural',
            ),
            text: '你好',
            cancelled: () => isCancelled,
          );

          await requestReceived.future.timeout(const Duration(seconds: 1));
          if (!waitForHeaders) {
            await bodyStarted.future.timeout(const Duration(seconds: 1));
          }
          isCancelled = true;
          await expectLater(
            synthesis.timeout(const Duration(seconds: 1)),
            throwsA(isA<Exception>()),
          );

          if (!releaseServer.isCompleted) releaseServer.complete();
          await server.close(force: true);
        }
      },
    );

    test('synthesizes Qwen SSE PCM response as wav', () async {
      late HttpRequest captured;
      late Map<String, dynamic> requestBody;
      final pcm = <int>[1, 2, 3, 4];
      final audio = base64Encode(pcm);
      final server = await _bindServer((request) async {
        captured = request;
        requestBody =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>;
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType(
          'text',
          'event-stream',
        );
        request.response.write(
          'data: ${jsonEncode({
            'output': {
              'audio': {'data': audio},
              'finish_reason': 'stop',
            },
          })}\n\n',
        );
        await request.response.close();
      });

      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: QwenTtsOptions(
          enabled: true,
          name: 'Qwen',
          apiKey: 'qwen-key',
          baseUrl: _baseUrl(server),
          model: 'qwen3-tts-flash',
          voice: 'Cherry',
          languageType: 'Chinese',
        ),
        text: '你好',
      );

      expect(
        captured.uri.path,
        '/api/v1/services/aigc/multimodal-generation/generation',
      );
      expect(
        captured.headers.value(HttpHeaders.authorizationHeader),
        'Bearer qwen-key',
      );
      expect(captured.headers.value('X-DashScope-SSE'), 'enable');
      expect(requestBody['model'], 'qwen3-tts-flash');
      expect(requestBody['input'], {
        'text': '你好',
        'voice': 'Cherry',
        'language_type': 'Chinese',
      });
      expect(result.mime, 'audio/wav');
      expect(result.sampleRate, 24000);
      expect(utf8.decode(result.bytes.take(4).toList()), 'RIFF');
      expect(_riffChunkData(result.bytes, 'data'), pcm);
    });

    test('Qwen keeps PCM samples split across SSE events', () async {
      final result = await _synthesizeQwenAudio([
        [0, 1, 2],
        [3, 4, 5],
      ]);
      expect(_riffChunkData(result.bytes, 'data'), [0, 1, 2, 3, 4, 5]);
      expect(result.sampleRate, 24000);
    });

    test('Qwen extracts WAV chunks and preserves the actual format', () async {
      final format = _pcmFormat(16000);
      ByteData.sublistView(format)
        ..setUint16(2, 2, Endian.little)
        ..setUint32(8, 64000, Endian.little)
        ..setUint16(12, 4, Endian.little);
      final samples = <int>[1, 2, 3, 4, ...ascii.encode('RIFF'), 5, 6, 7, 8];
      final upstream = _buildWav([
        ('JUNK', [9, 8, 7]),
        ('fmt ', format),
        ('LIST', [1, 2]),
        ('data', samples.sublist(0, 4)),
        ('data', samples.sublist(4)),
      ]);
      final result = await _synthesizeQwenAudio([upstream]);

      expect(result.mime, 'audio/wav');
      expect(result.sampleRate, 16000);
      expect(_riffChunkData(result.bytes, 'fmt '), format);
      expect(_riffChunkData(result.bytes, 'data'), samples);
      expect(result.bytes.length, 44 + samples.length);
    });

    for (final sizes in <(int?, int?)>[
      (null, null),
      (0x7fffffbf, 0x7fffff9b), // Header reported in issue #1232.
      (0x7fffffff, 0x7fffffff),
      (0xffffffff, 0xffffffff),
      (0x7fffffff, 0x7fffffdb),
      (0xffffffff, 0xffffffdb),
      (0xffffffff, null),
      (null, 0xffffffff),
    ]) {
      test('Qwen normalizes WAV lengths $sizes across SSE events', () async {
        final samples = Uint8List(480);
        final upstream = _buildWav([
          ('fmt ', _pcmFormat(24000)),
          ('data', samples),
        ]);
        final view = ByteData.sublistView(upstream);
        if (sizes.$1 != null) view.setUint32(4, sizes.$1!, Endian.little);
        if (sizes.$2 != null) view.setUint32(40, sizes.$2!, Endian.little);
        final result = await _synthesizeQwenAudio([
          upstream.sublist(0, 2),
          upstream.sublist(2, 9),
          upstream.sublist(9, 39),
          upstream.sublist(39),
        ]);

        expect(result.sampleRate, 24000);
        expect(_riffChunkData(result.bytes, 'data'), samples);
        expect(
          ByteData.sublistView(result.bytes).getUint32(4, Endian.little),
          result.bytes.length - 8,
        );
        final exported = combineWavAudio(List.filled(5, result.bytes));
        expect(_riffChunkData(exported, 'data'), Uint8List(5 * samples.length));
        expect(exported.length, 44 + 5 * samples.length);
      });
    }

    test('Qwen preserves odd-sized 8-bit WAV data with RIFF padding', () async {
      final format = _pcmFormat(8000);
      ByteData.sublistView(format)
        ..setUint32(8, 8000, Endian.little)
        ..setUint16(12, 1, Endian.little)
        ..setUint16(14, 8, Endian.little);
      final result = await _synthesizeQwenAudio([
        _buildWav([
          ('fmt ', format),
          ('data', [128, 129, 127]),
        ]),
      ]);
      expect(_riffChunkData(result.bytes, 'data'), [128, 129, 127]);
      expect(result.bytes.length, 48);
      expect(result.sampleRate, 8000);
    });

    final validQwenWav = _buildWav([
      ('fmt ', _pcmFormat(24000)),
      ('data', [0, 1, 2, 3]),
    ]);
    final invalidQwenAudio = <String, List<int>>{
      'odd PCM byte count': [1, 2, 3],
      'truncated RIFF header': ascii.encode('RIFF'),
      'wrong RIFF form': _replaceWavUint32(validQwenWav, 8, 0),
      'truncated RIFF body': _replaceWavUint32(validQwenWav, 4, 100),
      'bytes outside RIFF': [...validQwenWav, 0, 0],
      'truncated chunk header': _replaceWavUint32(
        Uint8List.fromList([..._buildWav([]), ...ascii.encode('fmt ')]),
        4,
        8,
      ),
      'truncated data chunk': _replaceWavUint32(validQwenWav, 40, 6),
      'unknown fmt length': _replaceWavUint32(validQwenWav, 16, 0xffffffff),
      'missing fmt': _buildWav([
        ('data', [0, 0]),
      ]),
      'missing data': _buildWav([('fmt ', _pcmFormat(24000))]),
      'empty data': _buildWav([('fmt ', _pcmFormat(24000)), ('data', [])]),
      'short fmt': _buildWav([
        ('fmt ', [1, 0]),
        ('data', [0, 0]),
      ]),
      'zero sample rate': _replaceWavUint32(validQwenWav, 24, 0),
      'wrong byte rate': _replaceWavUint32(validQwenWav, 28, 100),
      'zero block alignment': _replaceWavUint32(validQwenWav, 32, 16 << 16),
      'wrong block alignment': _replaceWavUint32(
        validQwenWav,
        32,
        (16 << 16) | 4,
      ),
      'unsupported format': _replaceWavUint32(validQwenWav, 20, (1 << 16) | 2),
      'unaligned individual data chunks': _buildWav([
        ('fmt ', _pcmFormat(24000)),
        ('data', [1]),
        ('data', [2]),
      ]),
    };
    for (final entry in invalidQwenAudio.entries) {
      test('Qwen rejects ${entry.key}', () async {
        await expectLater(
          _synthesizeQwenAudio([entry.value]),
          throwsFormatException,
        );
      });
    }

    test('WAV concatenation still rejects streaming placeholder lengths', () {
      expect(
        () => combineWavAudio([_replaceWavUint32(validQwenWav, 4, 0x7fffffbf)]),
        throwsFormatException,
      );
    });

    test('synthesizes Groq audio speech response as wav', () async {
      late HttpRequest captured;
      late Map<String, dynamic> requestBody;
      final audioBytes = <int>[9, 8, 7];
      final server = await _bindServer((request) async {
        captured = request;
        requestBody =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>;
        request.response.statusCode = HttpStatus.ok;
        request.response.add(audioBytes);
        await request.response.close();
      });

      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: GroqTtsOptions(
          enabled: true,
          name: 'Groq',
          apiKey: 'groq-key',
          baseUrl: _baseUrl(server),
          model: 'canopylabs/orpheus-v1-english',
          voice: 'austin',
        ),
        text: 'hello',
      );

      expect(captured.uri.path, '/api/v1/audio/speech');
      expect(
        captured.headers.value(HttpHeaders.authorizationHeader),
        'Bearer groq-key',
      );
      expect(requestBody['model'], 'canopylabs/orpheus-v1-english');
      expect(requestBody['input'], 'hello');
      expect(requestBody['voice'], 'austin');
      expect(requestBody['response_format'], 'wav');
      expect(result.bytes, audioBytes);
      expect(result.mime, 'audio/wav');
    });

    test(
      'a WebSocket closed before completion can retry unless rejected',
      () async {
        var code = WebSocketStatus.goingAway;
        final server = await _bindServer((request) async {
          final socket = await WebSocketTransformer.upgrade(request);
          await for (final _ in socket) {
            await socket.close(code);
            break;
          }
        });
        addTearDown(() => server.close(force: true));
        for (final options in <TtsServiceOptions>[
          OpenAiRealtimeTtsOptions(
            enabled: true,
            name: 'Realtime',
            apiKey: 'key',
          ),
          QwenAudioTtsOptions(
            enabled: true,
            name: 'Qwen',
            apiKey: 'key',
            workspaceId: '',
            model: 'tts',
            voice: 'test',
          ),
        ]) {
          for (final closeCode in [
            WebSocketStatus.goingAway,
            WebSocketStatus.policyViolation,
          ]) {
            code = closeCode;
            await expectLater(
              NetworkTtsService.synthesize(
                options: options,
                text: 'test',
                webSocketConnector: (_, {headers}) => WebSocket.connect(
                  'ws://${server.address.address}:${server.port}',
                ),
              ),
              throwsA(
                isA<Exception>().having(
                  (e) => networkTtsRetryDelay(options.kind, e, 0),
                  'retry delay',
                  code == WebSocketStatus.goingAway ? isNotNull : isNull,
                ),
              ),
            );
          }
        }
      },
    );

    test('Qwen Audio consumes real WebSocket binary audio frames', () async {
      late HttpRequest upgradeRequest;
      final clientActions = <String>[];
      final server = await _bindServer((request) async {
        upgradeRequest = request;
        final socket = await WebSocketTransformer.upgrade(request);
        await for (final event in socket) {
          if (event is! String) continue;
          final message = jsonDecode(event) as Map<String, dynamic>;
          final header = message['header'] as Map<String, dynamic>;
          final action = header['action'].toString();
          clientActions.add(action);
          if (action == 'run-task') {
            socket.add(
              jsonEncode({
                'header': {'event': 'task-started'},
              }),
            );
          } else if (action == 'finish-task') {
            socket.add(Uint8List.fromList(<int>[1, 2, 3]));
            socket.add(
              jsonEncode({
                'header': {'event': 'result-generated'},
                'payload': {
                  'output': {
                    'sentence': {'text': 'hello'},
                  },
                },
              }),
            );
            socket.add(Uint8List.fromList(<int>[4, 5]));
            socket.add(
              jsonEncode({
                'header': {'event': 'task-finished'},
              }),
            );
          }
        }
      });
      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: QwenAudioTtsOptions(
          enabled: true,
          name: 'Qwen Audio',
          apiKey: 'qwen-audio-key',
          workspaceId: 'workspace',
          model: 'qwen-audio-3.0-tts-flash',
          voice: 'longanhuan_v3.6',
          format: 'mp3',
          sampleRate: 22050,
        ),
        text: 'hello',
        webSocketConnector: (_, {headers}) => WebSocket.connect(
          'ws://${server.address.address}:${server.port}',
          headers: headers,
        ),
      );

      expect(
        upgradeRequest.headers.value(HttpHeaders.authorizationHeader),
        'Bearer qwen-audio-key',
      );
      expect(
        upgradeRequest.headers.value('X-DashScope-WorkSpace'),
        'workspace',
      );
      expect(clientActions, <String>[
        'run-task',
        'continue-task',
        'finish-task',
      ]);
      expect(result.bytes, <int>[1, 2, 3, 4, 5]);
      expect(result.mime, 'audio/mpeg');
    });

    test(
      'OpenAI Realtime synthesizes PCM audio chunks into a 24kHz WAV',
      () async {
        late HttpRequest upgradeRequest;
        final clientEvents = <Map<String, dynamic>>[];
        final server = await _bindServer((request) async {
          upgradeRequest = request;
          final socket = await WebSocketTransformer.upgrade(request);
          socket.add(jsonEncode({'type': 'session.created'}));
          await for (final event in socket) {
            if (event is! String) continue;
            final decoded = jsonDecode(event) as Map<String, dynamic>;
            clientEvents.add(decoded);
            final type = decoded['type'];
            if (type == 'session.update') {
              socket.add(jsonEncode({'type': 'session.updated'}));
            } else if (type == 'response.create') {
              socket.add(
                jsonEncode({
                  'type': 'response.output_audio.delta',
                  'delta': base64Encode(<int>[1, 2]),
                }),
              );
              socket.add(
                jsonEncode({
                  'type': 'response.audio.delta',
                  'delta': base64Encode(<int>[3, 4]),
                }),
              );
              socket.add(
                jsonEncode({
                  'type': 'response.done',
                  'response': {'status': 'completed'},
                }),
              );
            }
          }
        });
        addTearDown(() async => server.close(force: true));

        final result = await NetworkTtsService.synthesize(
          options: OpenAiRealtimeTtsOptions(
            enabled: true,
            name: 'OpenAI Realtime',
            apiKey: 'rt-secret-key',
            websocketUrl:
                'ws://${server.address.address}:${server.port}/v1/realtime?model=&scope=a&scope=b',
            model: 'gpt-realtime-2.1-mini',
            voice: 'coral',
            instruction: 'Calm and steady',
          ),
          text: 'Hello realtime world',
        );

        expect(upgradeRequest.uri.path, '/v1/realtime');
        expect(upgradeRequest.uri.queryParametersAll['scope'], ['a', 'b']);
        expect(
          upgradeRequest.uri.queryParameters['model'],
          'gpt-realtime-2.1-mini',
        );
        expect(
          upgradeRequest.headers.value(HttpHeaders.authorizationHeader),
          'Bearer rt-secret-key',
        );
        expect(upgradeRequest.headers.value('OpenAI-Beta'), isNull);
        expect(clientEvents.map((e) => e['type']).toList(), <String>[
          'session.update',
          'conversation.item.create',
          'response.create',
        ]);
        final session = clientEvents.first['session'] as Map<String, dynamic>;
        expect(session['type'], 'realtime');
        expect(session['output_modalities'], <String>['audio']);
        expect(session['instructions'], contains('Calm and steady'));
        final audioOutput =
            (session['audio'] as Map<String, dynamic>)['output']
                as Map<String, dynamic>;
        expect(audioOutput['voice'], 'coral');
        expect(audioOutput['format'], <String, dynamic>{
          'type': 'audio/pcm',
          'rate': 24000,
        });
        final item = clientEvents[1]['item'] as Map<String, dynamic>;
        final content =
            (item['content'] as List).single as Map<String, dynamic>;
        expect(content['text'], '<text>\nHello realtime world\n</text>');
        expect(result.mime, 'audio/wav');
        expect(result.sampleRate, 24000);
        expect(
          result.bytes,
          _buildWav([
            ('fmt ', _pcmFormat(24000)),
            ('data', <int>[1, 2, 3, 4]),
          ]),
        );
      },
    );

    test(
      'OpenAI Realtime preserves an explicit model query param and surfaces redacted errors',
      () async {
        late Uri capturedUri;
        final server = await _bindServer((request) async {
          capturedUri = request.uri;
          final socket = await WebSocketTransformer.upgrade(request);
          await for (final event in socket) {
            if (event is! String) continue;
            final decoded = jsonDecode(event) as Map<String, dynamic>;
            if (decoded['type'] == 'session.update') {
              socket.add(
                jsonEncode({
                  'type': 'error',
                  'error': {'message': 'Rejected key sk-secret-123'},
                }),
              );
            }
          }
        });
        addTearDown(() async => server.close(force: true));

        await expectLater(
          () => NetworkTtsService.synthesize(
            options: OpenAiRealtimeTtsOptions(
              enabled: true,
              name: 'OpenAI Realtime',
              apiKey: 'sk-secret-123',
              websocketUrl:
                  'ws://${server.address.address}:${server.port}/v1/realtime?model=custom-rt',
              model: 'gpt-realtime-2.1-mini',
            ),
            text: 'hello',
          ),
          throwsA(
            predicate(
              (error) =>
                  error.toString().contains('Rejected key [REDACTED]') &&
                  !error.toString().contains('sk-secret-123'),
            ),
          ),
        );
        expect(capturedUri.queryParameters['model'], 'custom-rt');
      },
    );

    test(
      'OpenAI Realtime reports a rejected handshake without exposing the endpoint query',
      () async {
        final server = await _bindServer((request) async {
          request.response.statusCode = HttpStatus.unauthorized;
          await request.response.close();
        });
        addTearDown(() => server.close(force: true));

        await expectLater(
          NetworkTtsService.synthesize(
            options: OpenAiRealtimeTtsOptions(
              enabled: true,
              name: 'Realtime',
              apiKey: 'header-key',
              websocketUrl:
                  'ws://127.0.0.1:${server.port}/v1/realtime?token=secret%2Fvalue',
            ),
            text: 'hello',
          ),
          throwsA(
            isA<WebSocketException>()
                .having(
                  (e) => e.httpStatusCode,
                  'HTTP status',
                  HttpStatus.unauthorized,
                )
                .having(
                  (e) => e.toString(),
                  'diagnostic',
                  isNot(contains('secret')),
                ),
          ),
        );
      },
    );

    test(
      'OpenAI Realtime limits the handshake even without a cancellation callback',
      () {
        fakeAsync((clock) {
          Object? error;
          NetworkTtsService.synthesize(
            options: OpenAiRealtimeTtsOptions(
              enabled: true,
              name: 'Realtime',
              apiKey: 'key',
            ),
            text: 'hello',
            webSocketConnector: (_, {headers}) => Completer<WebSocket>().future,
          ).then<void>(
            (_) => fail('Expected a handshake timeout'),
            onError: (Object e) {
              error = e;
            },
          );
          clock.elapse(const Duration(seconds: 30));
          expect(error, isA<TimeoutException>());
        });
      },
    );

    test(
      'cancelling an OpenAI Realtime handshake closes its TCP connection',
      () async {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final started = Completer<void>();
        final disconnected = Completer<void>();
        server.listen((socket) {
          addTearDown(socket.destroy);
          socket.listen((_) {
            if (!started.isCompleted) started.complete();
          }, onDone: disconnected.complete);
        });
        addTearDown(server.close);

        var cancelled = false;
        final pending = NetworkTtsService.synthesize(
          options: OpenAiRealtimeTtsOptions(
            enabled: true,
            name: 'Realtime',
            apiKey: 'key',
            websocketUrl: 'ws://127.0.0.1:${server.port}/v1/realtime',
          ),
          text: 'hello',
          cancelled: () => cancelled,
        );
        await started.future.timeout(const Duration(seconds: 3));
        cancelled = true;
        await expectLater(pending, throwsException);
        await disconnected.future.timeout(const Duration(seconds: 3));
      },
    );

    test(
      'OpenAI Realtime rejects invalid endpoints, failed responses, odd PCM, and cancellation',
      () async {
        expect(
          () => NetworkTtsService.synthesize(
            options: OpenAiRealtimeTtsOptions(
              enabled: true,
              name: 'OpenAI Realtime',
              apiKey: 'key',
              websocketUrl: 'https://api.openai.com/v1/realtime',
            ),
            text: 'hello',
          ),
          throwsArgumentError,
        );

        Object? terminalResponse;
        final failServer = await _bindServer((request) async {
          final socket = await WebSocketTransformer.upgrade(request);
          await for (final event in socket) {
            if (event is! String) continue;
            final type = (jsonDecode(event) as Map<String, dynamic>)['type'];
            if (type == 'session.update') {
              socket.add(jsonEncode({'type': 'session.updated'}));
            } else if (type == 'response.create') {
              socket.add(
                jsonEncode({
                  'type': 'response.output_audio.delta',
                  'delta': base64Encode([1, 2]),
                }),
              );
              socket.add(
                jsonEncode({
                  'type': 'response.done',
                  'response': terminalResponse,
                }),
              );
            }
          }
        });
        addTearDown(() async => failServer.close(force: true));
        for (final (response, matcher) in <(Object?, Matcher)>[
          (
            {
              'status': 'failed',
              'status_details': {
                'error': {'message': 'quota exceeded'},
              },
            },
            throwsA(
              predicate((error) => error.toString().contains('quota exceeded')),
            ),
          ),
          (
            {'status': 'in_progress'},
            throwsA(
              predicate((error) => error.toString().contains('in_progress')),
            ),
          ),
          ({}, throwsFormatException),
          ([], throwsFormatException),
          (null, throwsFormatException),
        ]) {
          terminalResponse = response;
          await expectLater(
            NetworkTtsService.synthesize(
              options: OpenAiRealtimeTtsOptions(
                enabled: true,
                name: 'OpenAI Realtime',
                apiKey: 'key',
                websocketUrl:
                    'ws://${failServer.address.address}:${failServer.port}/v1/realtime',
              ),
              text: 'hello',
            ),
            matcher,
          );
        }

        final oddPcmServer = await _bindServer((request) async {
          final socket = await WebSocketTransformer.upgrade(request);
          await for (final event in socket) {
            if (event is! String) continue;
            final type = (jsonDecode(event) as Map<String, dynamic>)['type'];
            if (type == 'session.update') {
              socket.add(jsonEncode({'type': 'session.updated'}));
            } else if (type == 'response.create') {
              socket.add(
                jsonEncode({
                  'type': 'response.output_audio.delta',
                  'delta': base64Encode(<int>[1]),
                }),
              );
              socket.add(
                jsonEncode({
                  'type': 'response.done',
                  'response': {'status': 'completed'},
                }),
              );
            }
          }
        });
        addTearDown(() async => oddPcmServer.close(force: true));
        await expectLater(
          () => NetworkTtsService.synthesize(
            options: OpenAiRealtimeTtsOptions(
              enabled: true,
              name: 'OpenAI Realtime',
              apiKey: 'key',
              websocketUrl:
                  'ws://${oddPcmServer.address.address}:${oddPcmServer.port}/v1/realtime',
            ),
            text: 'hello',
          ),
          throwsFormatException,
        );

        final stalledClosed = Completer<void>();
        final responseRequested = Completer<void>();
        final stalledServer = await _bindServer((request) async {
          final socket = await WebSocketTransformer.upgrade(request);
          socket.listen(
            (event) {
              final type =
                  (jsonDecode(event as String) as Map<String, dynamic>)['type'];
              if (type == 'session.update') {
                socket.add(jsonEncode({'type': 'session.updated'}));
              } else if (type == 'response.create') {
                responseRequested.complete();
              }
            },
            onDone: () {
              if (!stalledClosed.isCompleted) stalledClosed.complete();
            },
          );
        });
        addTearDown(() async => stalledServer.close(force: true));
        var cancelled = false;
        final pending = NetworkTtsService.synthesize(
          options: OpenAiRealtimeTtsOptions(
            enabled: true,
            name: 'OpenAI Realtime',
            apiKey: 'key',
            websocketUrl:
                'ws://${stalledServer.address.address}:${stalledServer.port}/v1/realtime',
          ),
          text: 'hello',
          cancelled: () => cancelled,
        );
        await responseRequested.future.timeout(const Duration(seconds: 3));
        cancelled = true;
        await expectLater(pending, throwsA(anything));
        await stalledClosed.future.timeout(const Duration(seconds: 2));
      },
    );

    test(
      'MiniMax omits automatic emotion and sends advanced settings',
      () async {
        late Map<String, dynamic> requestBody;
        final server = await _bindServer((request) async {
          requestBody =
              jsonDecode(await utf8.decoder.bind(request).join())
                  as Map<String, dynamic>;
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType(
            'text',
            'event-stream',
          );
          request.response.write(
            'data: ${jsonEncode({
              'data': {'audio': '010203'},
              'base_resp': {'status_code': 0, 'status_msg': 'success'},
            })}\n\n',
          );
          request.response.write('data: [DONE]\n\n');
          await request.response.close();
        });
        addTearDown(() async => server.close(force: true));

        final result = await NetworkTtsService.synthesize(
          options: MiniMaxTtsOptions(
            enabled: true,
            name: 'MiniMax',
            apiKey: 'minimax-key',
            baseUrl: _baseUrl(server),
            model: 'speech-2.8-turbo',
            voiceId: 'female-shaonv',
            emotion: '',
            speed: 1.1,
            volume: 0.8,
            pitch: 2,
            languageBoost: 'Chinese',
            format: 'mp3',
            sampleRate: 32000,
            bitrate: 128000,
            channel: 2,
            subtitleEnable: true,
            pronunciationDictionary: const <String>['Kelivo/ke-li-vo'],
          ),
          text: 'hello',
        );

        final voiceSetting =
            requestBody['voice_setting'] as Map<String, dynamic>;
        expect(voiceSetting.containsKey('emotion'), isFalse);
        expect(voiceSetting['vol'], 0.8);
        expect(voiceSetting['pitch'], 2);
        expect(requestBody['language_boost'], 'Chinese');
        expect(requestBody['audio_setting'], {
          'sample_rate': 32000,
          'bitrate': 128000,
          'format': 'mp3',
          'channel': 2,
        });
        expect(requestBody['pronunciation_dict'], {
          'tone': <String>['Kelivo/ke-li-vo'],
        });
        expect(requestBody['subtitle_enable'], isTrue);
        expect(result.bytes, <int>[1, 2, 3]);
      },
    );

    test('MiniMax accepts official fluent and whipser emotions', () async {
      final emotions = <String>[];
      final server = await _bindServer((request) async {
        final body =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>;
        emotions.add(
          ((body['voice_setting'] as Map)['emotion'] ?? '').toString(),
        );
        request.response.statusCode = HttpStatus.ok;
        request.response.write(
          'data: ${jsonEncode({
            'data': {'audio': '0102'},
            'base_resp': {'status_code': 0},
          })}\n\n',
        );
        request.response.write('data: [DONE]\n\n');
        await request.response.close();
      });
      addTearDown(() async => server.close(force: true));

      for (final emotion in const <String>['fluent', 'whipser']) {
        await NetworkTtsService.synthesize(
          options: MiniMaxTtsOptions(
            enabled: true,
            name: 'MiniMax',
            apiKey: 'minimax-key',
            baseUrl: _baseUrl(server),
            model: 'speech-2.6-turbo',
            voiceId: 'female-shaonv',
            emotion: emotion,
          ),
          text: 'hello',
        );
      }

      expect(emotions, <String>['fluent', 'whipser']);
    });

    test('MiniMax wraps PCM audio as WAV', () async {
      final server = await _bindServer((request) async {
        await utf8.decoder.bind(request).join();
        request.response.statusCode = HttpStatus.ok;
        request.response.write(
          'data: ${jsonEncode({
            'data': {'audio': '01020304'},
            'base_resp': {'status_code': 0},
          })}\n\n',
        );
        request.response.write('data: [DONE]\n\n');
        await request.response.close();
      });
      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: MiniMaxTtsOptions(
          enabled: true,
          name: 'MiniMax',
          apiKey: 'minimax-key',
          baseUrl: _baseUrl(server),
          model: 'speech-2.8-turbo',
          voiceId: 'female-shaonv',
          format: 'pcm',
          sampleRate: 16000,
        ),
        text: 'hello',
      );

      expect(result.mime, 'audio/wav');
      expect(result.sampleRate, 16000);
      expect(_riffChunkData(result.bytes, 'data'), <int>[1, 2, 3, 4]);
    });

    test('MiniMax surfaces business errors from HTTP 200 SSE', () async {
      final server = await _bindServer((request) async {
        await utf8.decoder.bind(request).join();
        request.response.statusCode = HttpStatus.ok;
        request.response.write(
          'data: ${jsonEncode({
            'base_resp': {'status_code': 1004, 'status_msg': 'bad request'},
          })}\n\n',
        );
        await request.response.close();
      });
      addTearDown(() async => server.close(force: true));

      expect(
        () => NetworkTtsService.synthesize(
          options: _miniMaxOptions(_baseUrl(server)),
          text: 'hello',
        ),
        throwsA(
          predicate((error) => error.toString().contains('1004 bad request')),
        ),
      );
    });

    test(
      'MiniMax rejects malformed SSE instead of returning empty MP3',
      () async {
        final server = await _bindServer((request) async {
          await utf8.decoder.bind(request).join();
          request.response.statusCode = HttpStatus.ok;
          request.response.write('data: {not-json}\n\n');
          await request.response.close();
        });
        addTearDown(() async => server.close(force: true));

        expect(
          () => NetworkTtsService.synthesize(
            options: _miniMaxOptions(_baseUrl(server)),
            text: 'hello',
          ),
          throwsFormatException,
        );
      },
    );

    test('MiniMax cancellation aborts a stalled SSE parser', () async {
      final server = await _bindServer((request) async {
        await utf8.decoder.bind(request).join();
        request.response.statusCode = HttpStatus.ok;
        request.response.write(
          'data: ${jsonEncode({
            'base_resp': {'status_code': 0},
          })}\n\n',
        );
        await request.response.flush();
        await Future<void>.delayed(const Duration(seconds: 1));
        await request.response.close();
      });
      addTearDown(() async => server.close(force: true));
      var checks = 0;

      expect(
        () => NetworkTtsService.synthesize(
          options: _miniMaxOptions(_baseUrl(server)),
          text: 'hello',
          cancelled: () => checks++ > 0,
        ),
        throwsA(anything),
      );
    });

    test('Fish Audio validates reference ID and format/sample rate pair', () {
      expect(
        () => NetworkTtsService.synthesize(
          options: FishAudioTtsOptions(
            enabled: true,
            name: 'Fish',
            apiKey: 'fish-key',
            baseUrl: 'https://api.fish.audio',
            model: 's2.1-pro',
            referenceId: 'ref',
            format: 'opus',
            sampleRate: 32000,
          ),
          text: 'hello',
        ),
        throwsArgumentError,
      );
      expect(
        () => NetworkTtsService.synthesize(
          options: FishAudioTtsOptions(
            enabled: true,
            name: 'Fish',
            apiKey: 'fish-key',
            baseUrl: 'https://api.fish.audio',
            model: 's2.1-pro',
            referenceId: '',
          ),
          text: 'hello',
        ),
        throwsArgumentError,
      );
    });

    test('Fish Audio wraps raw PCM response as WAV', () async {
      final server = await _bindServer((request) async {
        await utf8.decoder.bind(request).join();
        request.response.statusCode = HttpStatus.ok;
        request.response.add(<int>[1, 2, 3, 4]);
        await request.response.close();
      });
      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: FishAudioTtsOptions(
          enabled: true,
          name: 'Fish',
          apiKey: 'fish-key',
          baseUrl: _hostOnlyBaseUrl(server),
          model: 's2.1-pro',
          referenceId: 'reference-id',
          format: 'pcm',
          sampleRate: 16000,
        ),
        text: 'hello',
      );

      expect(result.mime, 'audio/wav');
      expect(result.sampleRate, 16000);
      expect(_riffChunkData(result.bytes, 'data'), <int>[1, 2, 3, 4]);
    });

    test('synthesizes xAI tts response as mp3', () async {
      late HttpRequest captured;
      late Map<String, dynamic> requestBody;
      final audioBytes = <int>[6, 5, 4];
      final server = await _bindServer((request) async {
        captured = request;
        requestBody =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>;
        request.response.statusCode = HttpStatus.ok;
        request.response.add(audioBytes);
        await request.response.close();
      });

      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: XaiTtsOptions(
          enabled: true,
          name: 'xAI',
          apiKey: 'xai-key',
          baseUrl: _baseUrl(server),
          voiceId: 'eve',
          language: 'zh',
        ),
        text: 'hello',
      );

      expect(captured.uri.path, '/api/v1/tts');
      expect(
        captured.headers.value(HttpHeaders.authorizationHeader),
        'Bearer xai-key',
      );
      expect(requestBody, {
        'text': 'hello',
        'voice_id': 'eve',
        'language': 'zh',
      });
      expect(result.bytes, audioBytes);
      expect(result.mime, 'audio/mpeg');
    });

    test('synthesizes ElevenLabs response with host-only base url', () async {
      late HttpRequest captured;
      late Map<String, dynamic> requestBody;
      final audioBytes = <int>[1, 3, 5];
      final server = await _bindServer((request) async {
        captured = request;
        requestBody =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>;
        request.response.statusCode = HttpStatus.ok;
        request.response.add(audioBytes);
        await request.response.close();
      });

      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: ElevenLabsTtsOptions(
          enabled: true,
          name: 'ElevenLabs',
          apiKey: 'eleven-key',
          baseUrl: _hostOnlyBaseUrl(server),
          modelId: 'eleven_multilingual_v2',
          voiceId: 'pNInz6obpgDQGcFmaJgB',
        ),
        text: 'hello',
      );

      expect(captured.uri.path, '/v1/text-to-speech/pNInz6obpgDQGcFmaJgB');
      expect(captured.uri.queryParameters['output_format'], 'mp3_44100_128');
      expect(captured.headers.value('xi-api-key'), 'eleven-key');
      expect(requestBody, {
        'text': 'hello',
        'model_id': 'eleven_multilingual_v2',
      });
      expect(result.bytes, audioBytes);
      expect(result.mime, 'audio/mpeg');
    });

    test('wraps ElevenLabs PCM response as WAV with v1 base url', () async {
      late HttpRequest captured;
      final audioBytes = <int>[2, 4, 6, 8];
      final server = await _bindServer((request) async {
        captured = request;
        await utf8.decoder.bind(request).join();
        request.response.statusCode = HttpStatus.ok;
        request.response.add(audioBytes);
        await request.response.close();
      });

      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: ElevenLabsTtsOptions(
          enabled: true,
          name: 'ElevenLabs',
          apiKey: 'eleven-key',
          baseUrl: _baseUrl(server),
          modelId: 'eleven_multilingual_v2',
          voiceId: 'pNInz6obpgDQGcFmaJgB',
          outputFormat: 'pcm_24000',
        ),
        text: 'hello',
      );

      expect(captured.uri.path, '/api/v1/text-to-speech/pNInz6obpgDQGcFmaJgB');
      expect(captured.uri.queryParameters['output_format'], 'pcm_24000');
      expect(result.mime, 'audio/wav');
      expect(result.sampleRate, 24000);
      expect(utf8.decode(result.bytes.take(4).toList()), 'RIFF');
      expect(result.bytes.sublist(44), audioBytes);
    });

    test(
      'synthesizes MiMo streaming PCM response as wav with api-key auth',
      () async {
        late HttpRequest captured;
        late Map<String, dynamic> requestBody;
        final audio = base64Encode(<int>[3, 2, 1]);
        final server = await _bindServer((request) async {
          captured = request;
          requestBody =
              jsonDecode(await utf8.decoder.bind(request).join())
                  as Map<String, dynamic>;
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType(
            'text',
            'event-stream',
          );
          request.response.write(
            'data: ${jsonEncode({
              'choices': [
                {
                  'delta': {
                    'audio': {'data': audio},
                  },
                },
              ],
            })}\n\n',
          );
          request.response.write('data: [DONE]\n\n');
          await request.response.close();
        });

        addTearDown(() async => server.close(force: true));

        final result = await NetworkTtsService.synthesize(
          options: MimoTtsOptions(
            enabled: true,
            name: 'MiMo',
            apiKey: 'mimo-key',
            baseUrl: _baseUrl(server),
            model: 'mimo-v2.5-tts',
            voice: 'mimo_default',
          ),
          text: 'hello',
        );

        expect(captured.uri.path, '/api/v1/chat/completions');
        expect(captured.headers.value('api-key'), 'mimo-key');
        expect(captured.headers.value(HttpHeaders.authorizationHeader), isNull);
        expect(requestBody['model'], 'mimo-v2.5-tts');
        expect(requestBody['stream'], isTrue);
        expect(requestBody['audio'], {
          'format': 'pcm16',
          'voice': 'mimo_default',
        });
        expect(result.mime, 'audio/wav');
        expect(result.sampleRate, 24000);
        expect(utf8.decode(result.bytes.take(4).toList()), 'RIFF');
      },
    );

    test('synthesizes MiMo V2.5 non-streaming wav response', () async {
      late Map<String, dynamic> requestBody;
      final audio = base64Encode(<int>[5, 6, 7, 8]);
      final server = await _bindServer((request) async {
        requestBody =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>;
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'audio': {'data': audio},
                },
              },
            ],
          }),
        );
        await request.response.close();
      });

      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: MimoTtsOptions(
          enabled: true,
          name: 'MiMo',
          apiKey: 'mimo-key',
          baseUrl: _baseUrl(server),
          model: 'mimo-v2.5-tts',
          voice: 'Chloe',
          stream: false,
        ),
        text: 'hello',
      );

      expect(requestBody['stream'], isFalse);
      expect(requestBody['audio'], {'format': 'wav', 'voice': 'Chloe'});
      expect(result.mime, 'audio/wav');
      expect(result.bytes, <int>[5, 6, 7, 8]);
    });

    test(
      'MiMo Voice Design sends description without a built-in voice',
      () async {
        late Map<String, dynamic> requestBody;
        final audio = base64Encode(<int>[5, 6, 7, 8]);
        final server = await _bindServer((request) async {
          requestBody =
              jsonDecode(await utf8.decoder.bind(request).join())
                  as Map<String, dynamic>;
          request.response.statusCode = HttpStatus.ok;
          request.response.write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'audio': {'data': audio},
                  },
                },
              ],
            }),
          );
          await request.response.close();
        });
        addTearDown(() async => server.close(force: true));

        await NetworkTtsService.synthesize(
          options: MimoTtsOptions(
            enabled: true,
            name: 'MiMo Design',
            apiKey: 'mimo-key',
            baseUrl: _baseUrl(server),
            model: 'mimo-v2.5-tts-voicedesign',
            voice: '',
            instruction: 'A warm young narrator',
            stream: false,
            optimizeTextPreview: true,
          ),
          text: 'hello',
        );

        expect(requestBody['messages'], [
          {'role': 'user', 'content': 'A warm young narrator'},
          {'role': 'assistant', 'content': 'hello'},
        ]);
        expect(requestBody['audio'], {
          'format': 'wav',
          'optimize_text_preview': true,
        });
      },
    );

    test('MiMo Voice Clone requires a valid audio data URI', () {
      expect(
        () => NetworkTtsService.synthesize(
          options: MimoTtsOptions(
            enabled: true,
            name: 'MiMo Clone',
            apiKey: 'mimo-key',
            baseUrl: 'https://api.xiaomimimo.com/v1',
            model: 'mimo-v2.5-tts-voiceclone',
            voice: 'not-a-data-uri',
            stream: false,
          ),
          text: 'hello',
        ),
        throwsArgumentError,
      );
    });

    test('MiMo Voice Clone sends Base64 reference audio', () async {
      late Map<String, dynamic> requestBody;
      final outputAudio = base64Encode(<int>[5, 6, 7, 8]);
      final server = await _bindServer((request) async {
        requestBody =
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>;
        request.response.statusCode = HttpStatus.ok;
        request.response.write(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'audio': {'data': outputAudio},
                },
              },
            ],
          }),
        );
        await request.response.close();
      });
      addTearDown(() async => server.close(force: true));
      final reference =
          'data:audio/mpeg;base64,${base64Encode(<int>[1, 2, 3, 4])}';

      await NetworkTtsService.synthesize(
        options: MimoTtsOptions(
          enabled: true,
          name: 'MiMo Clone',
          apiKey: 'mimo-key',
          baseUrl: _baseUrl(server),
          model: 'mimo-v2.5-tts-voiceclone',
          voice: reference,
          stream: false,
        ),
        text: 'hello',
      );

      expect(requestBody['messages'], [
        {'role': 'user', 'content': ''},
        {'role': 'assistant', 'content': 'hello'},
      ]);
      expect(requestBody['audio'], {'format': 'wav', 'voice': reference});
    });

    test(
      'throws when MiMo streaming response contains no audio chunks',
      () async {
        final server = await _bindServer((request) async {
          await utf8.decoder.bind(request).join();
          request.response.statusCode = HttpStatus.ok;
          request.response.headers.contentType = ContentType(
            'text',
            'event-stream',
          );
          request.response.write('data: [DONE]\n\n');
          await request.response.close();
        });

        addTearDown(() async => server.close(force: true));

        expect(
          () => NetworkTtsService.synthesize(
            options: MimoTtsOptions(
              enabled: true,
              name: 'MiMo',
              apiKey: 'mimo-key',
              baseUrl: _baseUrl(server),
              model: 'mimo-v2.5-tts',
              voice: 'mimo_default',
            ),
            text: 'hello',
          ),
          throwsA(isA<Exception>()),
        );
      },
    );

    test(
      'StepFun uses snake_case speech fields and chunks long text',
      () async {
        final bodies = <Map<String, dynamic>>[];
        final server = await _bindServer((request) async {
          bodies.add(
            jsonDecode(await utf8.decoder.bind(request).join())
                as Map<String, dynamic>,
          );
          request.response.statusCode = HttpStatus.ok;
          request.response.add(<int>[1, 2, 3]);
          await request.response.close();
        });
        addTearDown(() async => server.close(force: true));

        final long = 'a' * 1001;
        final result = await NetworkTtsService.synthesize(
          options: StepTtsOptions(
            enabled: true,
            name: 'Step',
            apiKey: 'step-key',
            baseUrl: _baseUrl(server),
            model: 'stepaudio-2.5-tts',
            voice: 'cixingnansheng',
            instruction: 'calm',
            responseFormat: 'mp3',
          ),
          text: long,
        );

        expect(bodies, hasLength(2));
        expect(bodies.first['response_format'], 'mp3');
        expect(bodies.first['sample_rate'], 24000);
        expect(bodies.first['instruction'], 'calm');
        expect(bodies.first.containsKey('responseFormat'), isFalse);
        expect(result.bytes.length, greaterThan(3));
      },
    );

    test('StepFun merges PCM chunks and wraps them as one WAV', () async {
      var requestCount = 0;
      final server = await _bindServer((request) async {
        requestCount++;
        await utf8.decoder.bind(request).join();
        request.response.statusCode = HttpStatus.ok;
        request.response.add(<int>[1, 2, 3, 4]);
        await request.response.close();
      });
      addTearDown(() async => server.close(force: true));

      final result = await NetworkTtsService.synthesize(
        options: StepTtsOptions(
          enabled: true,
          name: 'Step',
          apiKey: 'step-key',
          baseUrl: _baseUrl(server),
          model: 'stepaudio-2.5-tts',
          voice: 'cixingnansheng',
          responseFormat: 'pcm',
          sampleRate: 16000,
        ),
        text: 'a' * 1001,
      );

      expect(requestCount, 2);
      expect(result.mime, 'audio/wav');
      expect(result.sampleRate, 16000);
      expect(_riffChunkData(result.bytes, 'data'), <int>[
        1,
        2,
        3,
        4,
        1,
        2,
        3,
        4,
      ]);
    });
  });

  test('combines WAV data after variable RIFF chunks', () {
    final format = _pcmFormat(24000);
    final first = _buildWav(<(String, List<int>)>[
      ('JUNK', <int>[9, 8, 7]),
      ('fmt ', format),
      ('LIST', <int>[1, 2, 3, 4]),
      ('fact', _uint32Bytes(1)),
      ('data', <int>[1, 2]),
    ]);
    final second = _buildWav(<(String, List<int>)>[
      ('fmt ', format),
      ('fact', _uint32Bytes(1)),
      ('data', <int>[3, 4]),
    ]);

    final combined = combineWavAudio(<Uint8List>[first, second]);

    expect(_riffChunkOffset(first, 'data'), greaterThan(44));
    expect(_riffChunkData(combined, 'data'), <int>[1, 2, 3, 4]);
    expect(
      () => combineWavAudio(<Uint8List>[
        first,
        _buildWav(<(String, List<int>)>[
          ('fmt ', _pcmFormat(16000)),
          ('fact', _uint32Bytes(1)),
          ('data', <int>[3, 4]),
        ]),
      ]),
      throwsFormatException,
    );
  });
}

Future<HttpServer> _bindServer(
  Future<void> Function(HttpRequest request) handler,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen(handler);
  return server;
}

Future<NetworkTtsResult> _synthesizeGeminiAudio(List<int> bytes, String? mime) {
  final client = MockClient((request) async {
    expect(
      request.url.path,
      '/v1beta/models/gemini-3.8-flash-lite-tts:generateContent',
    );
    final body = jsonDecode(request.body);
    expect(body['generationConfig']['speechConfig']['voiceConfig'], {
      'prebuiltVoiceConfig': {'voiceName': 'Puck'},
    });
    return http.Response(
      jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'inlineData': {
                    if (mime != null) 'mimeType': mime,
                    'data': base64Encode(bytes),
                  },
                },
              ],
            },
          },
        ],
      }),
      200,
    );
  });
  addTearDown(client.close);
  return NetworkTtsService.synthesize(
    options: TtsServiceOptions.fromJson({
      'kind': 'gemini',
      'apiKey': 'test-key',
      'model': 'gemini-3.8-flash-lite-tts',
      'voiceName': 'Puck',
    }),
    text: '你好。',
    client: client,
  );
}

Future<NetworkTtsResult> _synthesizeQwenAudio(
  List<List<int>> audioParts,
) async {
  final server = await _bindServer((request) async {
    await request.drain<void>();
    request.response.headers.contentType = ContentType('text', 'event-stream');
    for (final part in audioParts) {
      request.response.write(
        'data: ${jsonEncode({
          'output': {
            'audio': {'data': base64Encode(part)},
          },
        })}\n\n',
      );
    }
    request.response.write('data: [DONE]\n\n');
    await request.response.close();
  });
  try {
    return await NetworkTtsService.synthesize(
      options: QwenTtsOptions(
        enabled: true,
        name: 'Qwen',
        apiKey: 'qwen-key',
        baseUrl: _baseUrl(server),
        model: 'qwen3-tts-flash',
        voice: 'Cherry',
        languageType: 'Chinese',
      ),
      text: '你好',
    );
  } finally {
    await server.close(force: true);
  }
}

Uint8List _replaceWavUint32(Uint8List wav, int offset, int value) {
  final bytes = Uint8List.fromList(wav);
  ByteData.sublistView(bytes).setUint32(offset, value, Endian.little);
  return bytes;
}

String _baseUrl(HttpServer server) {
  return 'http://${server.address.address}:${server.port}/api/v1';
}

String _hostOnlyBaseUrl(HttpServer server) {
  return 'http://${server.address.address}:${server.port}';
}

MiniMaxTtsOptions _miniMaxOptions(String baseUrl) {
  return MiniMaxTtsOptions(
    enabled: true,
    name: 'MiniMax',
    apiKey: 'minimax-key',
    baseUrl: baseUrl,
    model: 'speech-2.8-turbo',
    voiceId: 'female-shaonv',
  );
}

Uint8List _pcmFormat(int sampleRate) {
  final format = ByteData(16)
    ..setUint16(0, 1, Endian.little)
    ..setUint16(2, 1, Endian.little)
    ..setUint32(4, sampleRate, Endian.little)
    ..setUint32(8, sampleRate * 2, Endian.little)
    ..setUint16(12, 2, Endian.little)
    ..setUint16(14, 16, Endian.little);
  return format.buffer.asUint8List();
}

Uint8List _uint32Bytes(int value) {
  final bytes = ByteData(4)..setUint32(0, value, Endian.little);
  return bytes.buffer.asUint8List();
}

Uint8List _buildWav(List<(String, List<int>)> chunks) {
  final body = BytesBuilder(copy: false)..add(utf8.encode('WAVE'));
  for (final chunk in chunks) {
    body
      ..add(utf8.encode(chunk.$1))
      ..add(_uint32Bytes(chunk.$2.length))
      ..add(chunk.$2);
    if (chunk.$2.length.isOdd) body.addByte(0);
  }
  final bodyBytes = body.takeBytes();
  return (BytesBuilder(copy: false)
        ..add(utf8.encode('RIFF'))
        ..add(_uint32Bytes(bodyBytes.length))
        ..add(bodyBytes))
      .takeBytes();
}

int _riffChunkOffset(Uint8List wav, String id) {
  final view = ByteData.sublistView(wav);
  final end = 8 + view.getUint32(4, Endian.little);
  var offset = 12;
  while (offset + 8 <= end) {
    if (utf8.decode(wav.sublist(offset, offset + 4)) == id) return offset;
    final size = view.getUint32(offset + 4, Endian.little);
    offset += 8 + size + (size.isOdd ? 1 : 0);
  }
  throw StateError('Missing RIFF chunk $id');
}

Uint8List _riffChunkData(Uint8List wav, String id) {
  final offset = _riffChunkOffset(wav, id);
  final size = ByteData.sublistView(wav).getUint32(offset + 4, Endian.little);
  return wav.sublist(offset + 8, offset + 8 + size);
}
