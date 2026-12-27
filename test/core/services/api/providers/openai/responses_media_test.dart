import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/models/reasoning_request.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/chat_api_service.dart';
import 'package:Kelivo/core/services/api/generation/model_request_attempts.dart';
import 'package:Kelivo/core/services/api/native_compaction_context.dart';
import 'package:Kelivo/core/services/api/native_input_attachments.dart';
import 'package:Kelivo/core/services/api/providers/openai/openai_provider.dart';
import 'package:Kelivo/core/services/api/providers/openai/responses_history.dart';
import 'package:Kelivo/core/services/api/providers/openai/responses_decoder.dart';
import 'package:Kelivo/core/services/api/stream/sse_event.dart';
import 'package:Kelivo/core/services/tools/view_image_tool.dart';
import 'package:Kelivo/core/services/api/providers/openai/responses_request.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import 'package:Kelivo/core/services/auth/codex_request.dart';
import 'package:Kelivo/core/services/model_spec/model_spec_resolver.dart';
import 'package:Kelivo/core/services/network/provider_http_exception.dart';
import 'package:Kelivo/core/utils/multimodal_input_utils.dart';

const _model = 'gpt-6.3-astra';
final _config = ProviderConfig(
  id: 'OpenAI',
  name: 'OpenAI',
  enabled: true,
  apiKey: 'key',
  baseUrl: 'https://api.openai.com/v1',
  providerType: ProviderKind.openai,
  useResponseApi: true,
);
final _codex = _config.copyWith(
  id: 'ChatGPT',
  oauthProvider: OAuthProvider.chatgpt,
  baseUrl: OAuthProvider.chatgpt.baseUrl,
);
final _relay = _config.copyWith(
  id: 'relay',
  baseUrl: 'https://relay.example/v1/',
);
final _confirmedRelay = _relay.copyWith(
  modelOverrides: {
    'alias': {
      'apiModelId': _model,
      'input': ['text', 'audio', 'video'],
      ResponsesMediaSupport.consentKey: ResponsesMediaSupport.consentScope(
        _relay,
        _model,
      ),
    },
  },
);

Map<String, dynamic> _message(String uri, String mime) => {
  'role': 'user',
  'content': 'Describe this',
  multimodalInternalMediaPathsKey: [
    encodeInternalMediaRef(uri: uri, mime: mime),
  ],
};

List _parts(Map body) => body['input'][0]['content'] as List;

const _answer = {
  'type': 'message',
  'role': 'assistant',
  'content': [
    {'type': 'output_text', 'text': 'answer'},
  ],
};

void main() {
  late Directory dir;
  late File video;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('responses_media_');
    video = File('${dir.path}/clip.mp4')..writeAsStringSync('example video');
  });
  tearDown(() => dir.delete(recursive: true));

  test(
    'a historical upload failure never falls through to a model request',
    () async {
      for (final invalid in ['{"status":"error"}', '<html>bad gateway']) {
        final client = MockClient((request) async {
          expect(request.url.path, '/v1/files');
          return http.Response(invalid, 200);
        });
        addTearDown(client.close);
        await expectLater(
          sendOpenAIStream(client, _config, _model, [
            _message(video.path, 'video/mp4'),
            {'role': 'user', 'content': 'At 2 seconds?'},
          ]).drain<void>(),
          throwsA(isA<HttpException>()),
        );
      }
    },
  );

  test(
    'native compaction does not save recordings or short-lived file IDs',
    () async {
      final body = await ChatApiService.prepareNativeCompactionBody(
        config: _config,
        modelId: _model,
        messages: [
          _message(video.path, 'video/mp4'),
          _message('data:audio/mpeg;base64,AQID', 'audio/mpeg'),
        ],
      );
      final text = jsonEncode(body);
      expect(text, contains('Describe this'));
      expect(text, isNot(contains('file_id')));
      expect(text, isNot(contains('video_read')));
      expect(text, isNot(contains('base64')));
      expect(text, isNot(contains(dir.path)));
    },
  );

  test(
    'large audio streams as a file and expired IDs are not reused',
    () async {
      final audio = File('${dir.path}/long.m4a');
      final file = await audio.open(mode: FileMode.write);
      await file.truncate(4 * 1024 * 1024);
      await file.close();
      var uploads = 0;
      var requests = 0;
      final client = MockClient.streaming((request, bytes) async {
        http.StreamedResponse ok(Map body) => http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode(body))),
          200,
        );
        if (!ModelRequestAttempts.isModelRequest(request)) {
          expect(request.url.path, '/v1/files');
          expect(request.followRedirects, isFalse);
          await bytes.drain<void>();
          return ok({'id': 'file-${++uploads}', 'expires_at': 1});
        }
        requests++;
        final body = jsonDecode(await bytes.bytesToString()) as Map;
        expect(_parts(body).last, {
          'type': 'input_audio',
          'file_id': 'file-$uploads',
        });
        expect(body.containsKey('tools'), isFalse);
        return ok({
          'output': [_answer],
        });
      });
      addTearDown(client.close);
      for (var i = 0; i < 2; i++) {
        await sendOpenAIStream(
          client,
          _config,
          _model,
          [_message(audio.path, 'audio/mp4')],
          conversationId: 'audio',
          stream: false,
        ).drain<void>();
      }
      expect(uploads, 2);
      expect(requests, 2);
    },
  );

  test(
    'overrides cannot silently replace a video or send it to a different model',
    () async {
      final client = MockClient((request) async => fail('Unexpected request'));
      addTearDown(client.close);
      for (final overrides in [
        {'input': 'replacement'},
        {'model': 'another-model'},
        {'tool_choice': 'none'},
        {
          'tools': [
            {'type': 'function', 'name': 'inspect'},
          ],
        },
        {
          'tool_choice': {
            'type': 'allowed_tools',
            'mode': 'auto',
            'tools': [
              {'type': 'web_search'},
            ],
          },
        },
        {'conversation': 'conv-test'},
      ]) {
        await expectLater(
          sendOpenAIStream(client, _config, _model, [
            _message(video.path, 'video/mp4'),
          ], extraBody: overrides).drain<void>(),
          throwsUnsupportedError,
        );
      }
    },
  );

  test(
    'disabled input fails before the model request rather than dropping the new clip',
    () async {
      var dispatched = false;
      await expectLater(
        ChatApiService.sendMessageStream(
          config: _config.copyWith(
            modelOverrides: {
              _model: {
                'input': ['text'],
              },
            },
          ),
          modelId: _model,
          messages: [_message(video.path, 'video/mp4')],
          onRequestDispatched: () => dispatched = true,
        ).drain<void>(),
        throwsUnsupportedError,
      );
      expect(dispatched, isFalse);
    },
  );

  test(
    'routes by upstream model, protocol and account, honoring overrides',
    () {
      final resolver = ModelSpecResolver.instance;
      expect(
        resolver.spec(_config, _model).input,
        containsAll([Modality.audio, Modality.video]),
      );
      expect(resolver.spec(_codex, _model).supportsVideoInput, isFalse);
      expect(acceptsNativeAudioInput(_codex, _model), isTrue);
      final alias = _config.copyWith(
        modelOverrides: {
          'alias': {'apiModelId': _model},
          _model: {
            'input': ['text', 'image'],
          },
        },
      );
      expect(acceptsNativeAudioInput(alias, 'alias'), isTrue);
      expect(acceptsNativeAudioInput(alias, _model), isFalse);
      expect(resolver.spec(alias, _model).supportsVideoInput, isFalse);
      expect(acceptsNativeAudioInput(_config, 'gpt-6.2-astra'), isFalse);
      for (final config in [
        _config.copyWith(useResponseApi: false),
        _config.copyWith(baseUrl: 'https://relay.example/v1'),
        _config.copyWith(oauthProvider: OAuthProvider.grok),
      ]) {
        expect(acceptsNativeAudioInput(config, _model), isFalse);
        expect(resolver.spec(config, _model).supportsVideoInput, isFalse);
      }
    },
  );

  test(
    'relay audio requires consent for this provider, endpoint and upstream model',
    () async {
      expect(acceptsNativeAudioInput(_confirmedRelay, 'alias'), isTrue);
      expect(
        acceptsNativeAudioInput(
          nativeResponsesConfig(_confirmedRelay),
          'alias',
        ),
        isTrue,
      );
      expect(acceptsNativeAudioInput(_confirmedRelay, _model), isFalse);
      final legacy = _relay.copyWith(
        modelOverrides: {
          'alias': {
            'apiModelId': _model,
            'input': ['text', 'audio'],
          },
        },
      );
      for (final cfg in [
        legacy,
        _confirmedRelay.copyWith(id: 'copy'),
        _confirmedRelay.copyWith(baseUrl: 'https://another.example/v1'),
        _confirmedRelay.copyWith(useResponseApi: false),
        _confirmedRelay.copyWith(
          useResponseApi: false,
          baseUrl: 'https://another.example/v1',
        ),
        _confirmedRelay.copyWith(baseUrl: 'http://relay.example/v1'),
        _confirmedRelay.copyWith(oauthProvider: OAuthProvider.grok),
        _confirmedRelay.copyWith(
          modelOverrides: {
            'alias': {
              ..._confirmedRelay.modelOverrides['alias'] as Map,
              'apiModelId': 'gpt-6.3-astra-2026-12-01',
            },
          },
        ),
      ]) {
        expect(acceptsNativeAudioInput(cfg, 'alias'), isFalse);
        final body = await buildOpenAIResponsesBody(cfg, 'alias', [
          _message('data:audio/wav;base64,AQID', 'audio/wav'),
          {'role': 'user', 'content': 'next'},
        ]);
        expect(jsonEncode(body), isNot(contains('AQID')));
      }
      var dispatched = false;
      await expectLater(
        ChatApiService.sendMessageStream(
          config: legacy,
          modelId: 'alias',
          messages: [_message('data:audio/wav;base64,AQID', 'audio/wav')],
          onRequestDispatched: () => dispatched = true,
        ).drain<void>(),
        throwsA(
          isA<UnsupportedError>().having(
            (e) => e.message,
            'message',
            contains('Enable audio input'),
          ),
        ),
      );
      expect(dispatched, isFalse);
    },
  );

  test(
    'custom reasoning cannot retarget the recording or replace its input',
    () async {
      final client = MockClient((request) async => fail('Unexpected request'));
      addTearDown(client.close);
      for (final patch in [
        {'model': 'other'},
        {'input': 'replacement'},
        {
          r'$remove': ['model'],
        },
      ]) {
        final config = _confirmedRelay.copyWith(
          modelOverrides: {
            'alias': {
              ..._confirmedRelay.modelOverrides['alias'] as Map,
              'abilities': ['reasoning'],
              'reasoning': {
                'dialect': 'custom',
                'levels': ['high'],
                'customPatches': {'high': patch},
              },
            },
          },
        );
        await expectLater(
          sendOpenAIStream(
            client,
            config,
            'alias',
            [_message('data:audio/wav;base64,AQID', 'audio/wav')],
            reasoning: const ReasoningRequest(ReasoningLevel.high),
          ).drain<void>(),
          throwsUnsupportedError,
        );
      }
    },
  );

  test(
    'relay sends WAV and large M4A inline to Responses, never to Files',
    () async {
      final audio = File('${dir.path}/long.m4a');
      final file = await audio.open(mode: FileMode.write);
      await file.truncate(4 * 1024 * 1024);
      await file.close();
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        expect(request.url.toString(), 'https://relay.example/v1/responses');
        final body = jsonDecode(utf8.decode(request.bodyBytes)) as Map;
        expect(body['model'], _model);
        expect(_parts(body).last, {
          'type': 'input_audio',
          'audio_url': 'data:audio/wav;base64,AQID',
        });
        final part = body['input'].last['content'].last as Map;
        expect(part['type'], 'input_audio');
        expect(part['audio_url'], startsWith('data:audio/mp4;base64,'));
        expect(part.containsKey('file_id'), isFalse);
        expect(body.containsKey('tools'), isFalse);
        return http.Response(
          jsonEncode({
            'output': [_answer],
          }),
          200,
        );
      });
      addTearDown(client.close);
      final chunks = await sendOpenAIStream(client, _confirmedRelay, 'alias', [
        _message('data:audio/wav;base64,AQID', 'audio/wav'),
        _message(audio.path, 'audio/mp4'),
      ], stream: false).toList();
      expect(requests, 1);
      final usage = chunks.whereType<Usage>().last;
      expect(usage.estimated, isTrue);
      expect(usage.usage.totalTokens, inInclusiveRange(1, 1000));
    },
  );

  test(
    'relay rejects video, unsupported formats and excess inline audio before upload',
    () async {
      final client = MockClient((request) async => fail('Unexpected request'));
      addTearDown(client.close);
      final file = await video.open(mode: FileMode.write);
      await file.truncate(38 * 1024 * 1024);
      await file.close();
      for (final mime in ['video/mp4', 'audio/flac', 'audio/wav']) {
        await expectLater(
          sendOpenAIStream(client, _confirmedRelay, 'alias', [
            _message(video.path, mime),
          ]).drain<void>(),
          throwsUnsupportedError,
        );
      }
    },
  );

  test(
    'Responses and Codex keep original audio with text, even without image input',
    () async {
      for (final base in [_config, _codex]) {
        final config = base.copyWith(
          modelOverrides: {
            _model: {
              'input': ['text', 'audio'],
            },
          },
        );
        for (final pair in {
          'audio/x-wav': 'audio/wav',
          'audio/mp3': 'audio/mpeg',
          'audio/x-m4a': 'audio/mp4',
          'audio/ogg': 'audio/ogg',
          'audio/webm': 'audio/webm',
        }.entries) {
          final file = File('${dir.path}/recording')
            ..writeAsBytesSync([1, 2, 3]);
          final body = await buildOpenAIResponsesBody(
            config,
            _model,
            [_message(file.path, pair.key)],
            userImagePaths: [file.uri.toString()],
          );
          if (base.isOAuth) applyCodexRequest(body, {}, 'test');
          expect(_parts(body), [
            {'type': 'input_text', 'text': 'Describe this'},
            {
              'type': 'input_audio',
              'audio_url': 'data:${pair.value};base64,AQID',
            },
          ]);
          expect(body.containsKey('tools'), isFalse);
        }
      }
    },
  );

  test(
    'unavailable or unsupported media cannot be sent as an empty prompt',
    () async {
      for (final (cfg, path, mime, error) in [
        (
          _codex,
          'https://example.test/clip.mp3',
          'audio/mpeg',
          isA<UnsupportedError>(),
        ),
        (
          _config,
          'data:audio/pcm;base64,AQID',
          'audio/pcm',
          isA<UnsupportedError>(),
        ),
        (
          _config,
          '${dir.path}/gone.wav',
          'audio/wav',
          isA<FileSystemException>(),
        ),
        (
          _config,
          'data:audio/wav;base64,',
          'audio/wav',
          isA<FormatException>(),
        ),
        (_codex, 'data:audio/wav;base64,AQID', 'audio/wav', null),
      ]) {
        final future = buildOpenAIResponsesBody(cfg, _model, [
          _message(path, mime),
        ]);
        if (error == null) {
          expect(_parts(await future).last['audio_url'], path);
        } else {
          await expectLater(future, throwsA(error));
        }
      }
      for (final cfg in [
        _codex,
        _config.copyWith(baseUrl: 'https://proxy.example/v1'),
      ]) {
        final override = cfg.copyWith(
          modelOverrides: {
            _model: {
              'input': ['text', 'audio', 'video'],
            },
          },
        );
        await expectLater(
          buildOpenAIResponsesBody(override, _model, [
            _message(video.path, 'video/mp4'),
          ]),
          throwsUnsupportedError,
        );
      }
    },
  );

  test('client tools conflict with server video before upload', () async {
    final client = MockClient((request) async => fail('Unexpected request'));
    addTearDown(client.close);
    await expectLater(
      sendOpenAIStream(
        client,
        _config,
        _model,
        [_message(video.path, 'video/mp4')],
        tools: [
          {
            'type': 'function',
            'function': {'name': 'inspect'},
          },
        ],
      ).drain<void>(),
      throwsA(
        isA<UnsupportedError>().having(
          (e) => e.message,
          'tool',
          contains('inspect'),
        ),
      ),
    );
  });

  test('unusable earlier media does not block a new text question', () async {
    final body = await buildOpenAIResponsesBody(_config, _model, [
      _message(video.path, 'audio/flac'),
      _message('${dir.path}/missing.mp4', 'video/mp4'),
      {'role': 'user', 'content': 'next'},
    ]);
    expect(_parts(body).last['text'], contains('unavailable'));
    expect(body['input'][1]['content'].last['text'], contains('unavailable'));
    expect(body['input'].last['content'], 'next');
    expect(body.containsKey('tools'), isFalse);
  });

  test('SSE discards server video media before the next event', () async {
    final decoder = ResponsesStreamDecoder();
    await decoder.acceptForReplay(
      SseEvent(
        data: jsonEncode({
          'type': 'response.output_item.done',
          'output_index': 1,
          'item': {
            'type': 'video_read_call_output',
            'execution': 'server',
            'output': {
              'audio': {'audio_url': 'data:audio/pcm;base64,AQID'},
            },
          },
        }),
      ),
    );
    expect(decoder.outputItems, isEmpty);
  });

  for (final stream in [true, false]) {
    test(
      'a 200 file error invalidates the rejected upload, stream=$stream',
      () async {
        var uploads = 0;
        var attempts = 0;
        final client = MockClient((request) async {
          if (request.url.path.endsWith('/files')) {
            return http.Response(jsonEncode({'id': 'file-${++uploads}'}), 200);
          }
          final response = ++attempts == 1
              ? {
                  'status': 'failed',
                  'error': {
                    'code': 'file_not_found',
                    'message': 'File not found',
                  },
                }
              : {
                  'status': 'completed',
                  'output': [_answer],
                };
          if (!stream) return http.Response(jsonEncode(response), 200);
          final event = {
            'type': attempts == 1 ? 'response.failed' : 'response.completed',
            'response': response,
          };
          return http.Response('data: ${jsonEncode(event)}\n\n', 200);
        });
        addTearDown(client.close);
        Future<void> send() => sendOpenAIStream(
          client,
          _config,
          _model,
          [_message(video.path, 'video/mp4')],
          stream: stream,
          conversationId: 'expired',
        ).drain<void>();
        await expectLater(send(), throwsA(isA<HttpException>()));
        await send();
        expect(uploads, 2);
      },
    );

    test(
      'server video works with hosted tools and follow-up questions without persisting frames, stream=$stream',
      () async {
        var uploads = 0;
        final bodies = <Map>[];
        const output = [
          {
            'type': 'video_read_call',
            'execution': 'server',
            'id': 'vr',
            'call_id': 'read',
            'file_id': 'file-video',
            'status': 'completed',
          },
          {
            'type': 'video_read_call_output',
            'execution': 'server',
            'id': 'vo',
            'call_id': 'read',
            'status': 'completed',
            'output': {
              'frames': [
                {
                  'image_url': 'data:image/png;base64,AQID',
                  'timestamp_seconds': 1,
                },
              ],
            },
          },
          _answer,
        ];
        final client = MockClient((request) async {
          expect(request.headers['authorization'], 'Bearer key');
          expect(request.headers['OpenAI-Project'], 'project');
          if (request.url.path == '/v1/files') {
            uploads++;
            expect(request.method, 'POST');
            expect(
              request.headers['content-type'],
              startsWith('multipart/form-data;'),
            );
            final multipart = utf8.decode(request.bodyBytes);
            for (final field in [
              'user_data',
              'expires_after[anchor]',
              'created_at',
              'expires_after[seconds]',
              '3600',
              'video/mp4',
              'example video',
            ]) {
              expect(multipart, contains(field));
            }
            return http.Response('{"id":"file-video"}', 200);
          }
          expect(request.url.toString(), 'https://api.openai.com/v1/responses');
          bodies.add(jsonDecode(request.body) as Map);
          final items = bodies.length == 1 ? output : [_answer];
          final response = {'status': 'completed', 'output': items};
          if (!stream) return http.Response(jsonEncode(response), 200);
          final events = [
            for (final (i, item) in items.indexed)
              {
                'type': 'response.output_item.done',
                'item': item,
                'output_index': i,
              },
            {'type': 'response.completed', 'response': response},
          ];
          return http.Response(
            events.map((e) => 'data: ${jsonEncode(e)}\n\n').join(),
            200,
          );
        });
        addTearDown(client.close);
        final message = _message(video.path, 'video/mp4');
        Future<List<StreamChunk>> send(List<Map<String, dynamic>> messages) =>
            sendOpenAIStream(
              client,
              _config,
              _model,
              messages,
              conversationId: 'chat',
              stream: stream,
              extraHeaders: {'OpenAI-Project': 'project'},
              tools: [
                ViewImageTool.withHistory(),
                {'type': 'web_search'},
              ],
            ).toList();
        final chunks = await send([message]);
        expect(bodies, hasLength(1));
        final artifact = chunks.whereType<ProviderArtifact>().last;
        expect(artifact.payload, isNot(contains('video_read_call')));
        expect(artifact.payload, isNot(contains('base64')));
        final history = buildResponsesHistory(
          payload: artifact.payload,
          scope: responsesReplayScope(_config, _model),
          toolEvents: const [],
          content: 'answer',
        );
        await send([
          message,
          ...history!,
          {'role': 'user', 'content': 'At 2 seconds?'},
        ]);
        expect(uploads, 1);
        expect(bodies, hasLength(2));
        for (final body in bodies) {
          expect(body['tools'], contains(equals({'type': 'web_search'})));
          expect(_parts(body).last, {
            'type': 'input_video_reference',
            'execution': 'server',
            'file_id': 'file-video',
          });
          expect(
            (body['tools'] as List)
                .where((t) => t['type'] == 'video_read')
                .single,
            {'type': 'video_read', 'execution': 'server'},
          );
          expect(jsonEncode(body), isNot(contains(dir.path)));
        }
        expect(jsonEncode(bodies.last), isNot(contains('base64')));
      },
    );
  }

  test(
    'a rejected file, a modified attachment, another chat or new credentials upload afresh',
    () async {
      var uploads = 0;
      var reject = true;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/files')) {
          return http.Response(jsonEncode({'id': 'file-${++uploads}'}), 200);
        }
        if (reject) {
          reject = false;
          return http.Response('{"error":{"code":"file_not_found"}}', 400);
        }
        expect(
          _parts(jsonDecode(request.body)).last['file_id'],
          'file-$uploads',
        );
        return http.Response(
          jsonEncode({
            'output': [_answer],
          }),
          200,
        );
      });
      addTearDown(client.close);
      Future<void> send({String id = 'chat', String key = 'key'}) =>
          sendOpenAIStream(
            client,
            _config.copyWith(apiKey: key),
            _model,
            [_message(video.path, 'video/mp4')],
            conversationId: id,
            stream: false,
          ).drain();
      await expectLater(send(), throwsA(isA<ProviderHttpException>()));
      await send();
      await send();
      expect(uploads, 2);
      await video.writeAsString('replacement');
      await send();
      await send(id: 'another');
      await send(id: 'another', key: 'different');
      expect(uploads, 5);
    },
  );

  test(
    'oversized media fails before reading or dispatching the file',
    () async {
      final client = MockClient((request) async => fail('Unexpected request'));
      addTearDown(client.close);
      final file = await video.open(mode: FileMode.write);
      await file.truncate(513 * 1024 * 1024);
      await file.close();
      for (final mime in ['video/mp4', 'audio/mpeg']) {
        await expectLater(
          sendOpenAIStream(client, _config, _model, [
            _message(video.path, mime),
          ]).drain<void>(),
          throwsUnsupportedError,
        );
      }
    },
  );
}
