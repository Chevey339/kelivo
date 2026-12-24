import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/models/reasoning_request.dart';
import 'package:Kelivo/core/utils/multimodal_input_utils.dart';
import 'package:Kelivo/features/home/utils/model_display_helper.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/model_spec/llamacpp_discovery.dart';
import 'package:Kelivo/core/services/model_spec/model_spec_resolver.dart';

import 'package:Kelivo/core/services/api/chat_api_service.dart';
import 'package:Kelivo/core/services/api/reasoning/reasoning_level_options.dart';
import 'support/collect_generation.dart';
import 'support/business_test_harness.dart';

Future<ProviderConfig> _server(
  FutureOr<Object?> Function(HttpRequest request) respond, {
  String id = 'local',
  String key = '',
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    final result = await respond(request);
    if (result != null) {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(result));
    }
    await request.response.close();
  });
  return ProviderConfig(
    id: id,
    name: id,
    enabled: true,
    apiKey: key,
    providerType: ProviderKind.openai,
    llamaCpp: true,
    baseUrl: 'http://127.0.0.1:${server.port}/relay',
  );
}

Map _list(String id, [int? window]) => {
  'data': [
    {
      'id': id,
      'meta': {if (window != null) 'n_ctx': window, 'n_ctx_train': 2048},
    },
  ],
};

void main() {
  test(
    'reasoning picker follows worker changes without losing saved choices',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      await settings.loaded;
      var active = 'first';
      const first = <String, dynamic>{
        'supports_reasoning_effort': true,
        'reasoning_effort_levels': ['none', 'minimal', 'high'],
      };
      var caps = first;
      final config = await _server((req) {
        if (req.uri.path.endsWith('models')) return _list(active);
        return {'model_alias': active, 'chat_template_caps': caps};
      });
      await settings.setProviderConfig(config.id, config);
      final catalog = config.llamaCatalog!;
      final resolver = ModelSpecResolver.instance;
      ReasoningLevelPickerSnapshot picker(ProviderConfig provider) =>
          buildReasoningLevelPickerSnapshot(
            config: provider,
            modelId: active,
            settings: settings,
            spec: resolver.spec(provider, active),
          );
      await catalog.refresh(config);
      expect(picker(config).sliderStops.map((row) => row.level), [
        ReasoningLevel.off,
        ReasoningLevel.auto,
        ReasoningLevel.minimal,
        ReasoningLevel.high,
      ]);
      await commitReasoningChoice(
        settings,
        config,
        active,
        null,
        ReasoningRequest.off,
      );
      expect(picker(config).effectiveLevel, ReasoningLevel.off);
      final edited = config.copyWith(
        modelOverrides: const {
          'first': {
            'reasoning': {
              'levels': ['low', 'high'],
              'canDisable': false,
            },
          },
        },
      );
      expect(picker(edited).sliderStops.map((row) => row.level), [
        ReasoningLevel.auto,
        ReasoningLevel.high,
      ]);
      active = 'second';
      caps = {
        'reasoning_effort_levels': ['medium', 'max'],
      };
      await catalog.refresh(config);
      expect(resolver.spec(config, 'first').supportsReasoning, isFalse);
      expect(picker(config).sliderStops.map((row) => row.level), [
        ReasoningLevel.auto,
        ReasoningLevel.medium,
        ReasoningLevel.max,
      ]);
      expect(picker(config).effectiveLevel, ReasoningLevel.auto);
      for (final flag in [false, null, true]) {
        caps = {
          if (flag != null) 'supports_reasoning_effort': flag,
          'reasoning_effort_levels': flag == false ? ['medium'] : 'malformed',
        };
        await catalog.refresh(config);
        expect(catalog.entries[active]!.reasoningEffort, flag);
        expect(resolver.spec(config, active).supportsReasoning, isFalse);
      }
      active = 'first';
      caps = first;
      await catalog.refresh(config);
      expect(picker(config).effectiveLevel, ReasoningLevel.off);
      expect(picker(edited).spec.reasoning.levels, [ReasoningLevel.high]);
    },
  );

  test(
    'validates the final route without leaking other catalogs into the picker',
    () async {
      final config = await _server((req) {
        expect(req.method, 'GET');
        if (req.uri.path.endsWith('props')) return {};
        return _list(req.headers.value('x-route') ?? 'provider');
      });
      final catalog = config.llamaCatalog!;
      expect(await config.canRunScheduledModel('provider'), true);
      await expectLater(
        catalog.validateModel(config, 'provider', {'X-Route': 'other'}),
        throwsA(LlamaCppFailure.unavailable),
      );
      expect(config.models, ['provider']);
      catalog.retire();
      await expectLater(
        catalog.validateModel(config, 'provider', {}),
        throwsA(LlamaCppFailure.changed),
      );
    },
  );

  test(
    'discovery and chat honor the configured HTTP proxy and custom authorization',
    () async {
      final proxy = await _server((req) async {
        expect(req.uri.host, 'example.invalid');
        expect(req.headers.value('authorization'), 'Token custom');
        if (req.method == 'GET') {
          return req.uri.path.endsWith('props') ? {} : _list('proxy');
        }
        await req.drain<void>();
        return {
          'choices': [
            {
              'message': {'content': 'proxied'},
              'finish_reason': 'stop',
            },
          ],
        };
      });
      final config = proxy.copyWith(
        baseUrl: 'http://example.invalid:8000',
        proxyEnabled: true,
        proxyType: 'http',
        proxyHost: '127.0.0.1',
        proxyPort: Uri.parse(proxy.baseUrl).port.toString(),
        customHeaders: const [
          {'name': 'authorization', 'value': 'Token custom'},
        ],
      );
      final result = await ChatApiService.sendMessageStream(
        config: config,
        modelId: 'proxy',
        messages: const [
          {'role': 'user', 'content': 'hello'},
        ],
        stream: false,
      ).toList();
      expect(result.joinedContent, 'proxied');
    },
  );

  test(
    'llama.cpp uses advertised efforts and clears conflicting template defaults',
    () async {
      final bodies = <Map>[];
      final config = await _server((req) async {
        if (req.method == 'GET') {
          if (req.uri.path.endsWith('models')) return _list('sample');
          return {
            'model_alias': 'sample',
            'chat_template': '{% if enable_thinking %}...{% endif %}',
            'chat_template_caps': {
              'supports_reasoning_effort': true,
              'reasoning_effort_levels': [
                'low',
                'high',
                'xhigh',
                'unknown',
                'max',
              ],
              'reasoning_effort_rejected': ['max', 'medium'],
            },
          };
        }
        bodies.add(jsonDecode(await utf8.decoder.bind(req).join()) as Map);
        return {
          'choices': [
            {
              'message': {'content': 'ok'},
              'finish_reason': 'stop',
            },
          ],
        };
      });
      Future<Map> send(
        ReasoningRequest request, [
        Map<String, dynamic>? extra,
      ]) async {
        await ChatApiService.sendMessageStream(
          config: config,
          modelId: 'sample',
          messages: const [
            {'role': 'user', 'content': 'hello'},
          ],
          reasoning: request,
          extraBody: extra,
          stream: false,
        ).drain<void>();
        return bodies.last;
      }

      final off = await send(ReasoningRequest.off, const {
        'reasoning_effort': 'low',
        'reasoning_budget_tokens': 512,
        'chat_template_kwargs': {
          'enable_thinking': true,
          'reasoning_effort': 'low',
          'other': 1,
        },
      });
      final spec = ModelSpecResolver.instance.spec(config, 'sample');
      expect(spec.supportsReasoning, isTrue);
      expect(spec.reasoning.levels, [
        ReasoningLevel.low,
        ReasoningLevel.high,
        ReasoningLevel.xhigh,
      ]);
      expect(spec.reasoning.canDisable, isTrue);
      expect(off['reasoning_effort'], 'none');
      expect(off['chat_template_kwargs'], {
        'enable_thinking': false,
        'other': 1,
      });
      expect(off.containsKey('reasoning_budget_tokens'), isFalse);
      final on = await send(const ReasoningRequest(ReasoningLevel.low), const {
        'enable_thinking': false,
        'reasoning_effort': 'none',
        'thinking_budget_tokens': 0,
      });
      expect(on['reasoning_effort'], 'low');
      expect(on['chat_template_kwargs'], {'enable_thinking': true});
      expect(on.containsKey('enable_thinking'), isFalse);
      expect(on.containsKey('thinking_budget_tokens'), isFalse);
      final auto = await send(ReasoningRequest.auto);
      expect(auto.containsKey('reasoning_effort'), isFalse);
      expect(auto.containsKey('chat_template_kwargs'), isFalse);
      final manual = await send(ReasoningRequest.auto, const {
        'chat_template_kwargs': {'enable_thinking': false},
      });
      expect(manual['reasoning_effort'], 'none');
      expect(manual['chat_template_kwargs'], {'enable_thinking': false});
    },
  );

  test(
    'template tools and inline images use Chat Completions through the tool round',
    () async {
      final bodies = <Map>[];
      var lists = 0;
      final config = await _server((req) async {
        expect(req.headers.value('authorization'), 'Bearer fixture');
        if (req.method == 'GET') {
          if (req.uri.path.endsWith('props')) {
            return {
              'model_alias': 'vision',
              'modalities': {'vision': true},
              'chat_template_caps': {
                'supports_tools': true,
                'supports_tool_calls': true,
                'supports_reasoning_effort': true,
              },
            };
          }
          lists++;
          return _list('vision');
        }
        bodies.add(jsonDecode(await utf8.decoder.bind(req).join()) as Map);
        final tool = bodies.length == 1;
        return {
          'choices': [
            {
              'index': 0,
              'message': {
                'role': 'assistant',
                'content': tool ? '' : 'answer',
                if (tool)
                  'tool_calls': [
                    {
                      'id': 'call',
                      'type': 'function',
                      'function': {'name': 'lookup', 'arguments': '{}'},
                    },
                  ],
              },
              'finish_reason': tool ? 'tool_calls' : 'stop',
            },
          ],
        };
      }, key: 'fixture');
      expect(await config.llamaCatalog!.refresh(config), true);
      final spec = ModelSpecResolver.instance.spec(config, 'vision');
      expect(spec.supportsImageInput, true);
      expect(spec.supportsTool, true);
      expect(spec.supportsReasoning, false);
      const image =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
      final chunks = await ChatApiService.sendMessageStream(
        config: config,
        modelId: 'vision',
        messages: const [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': 'hello'},
              {
                'type': 'image_url',
                'image_url': {'url': image},
              },
            ],
          },
        ],
        stream: false,
        extraBody: const {
          'chat_template_kwargs': {'enable_thinking': false},
        },
        tools: const [
          {
            'type': 'function',
            'function': {
              'name': 'lookup',
              'parameters': {'type': 'object', 'properties': {}},
            },
          },
        ],
        onToolCall: (name, args, {toolCallId}) async => 'result',
      ).toList();
      expect(chunks.joinedContent, 'answer');
      expect(bodies, hasLength(2));
      for (final body in bodies) {
        expect(body['reasoning_effort'], 'none');
        expect(body['chat_template_kwargs'], {'enable_thinking': false});
      }
      expect(lists, 3);
      expect(
        bodies.first['messages'][0]['content'][1]['image_url']['url'],
        image,
      );
      expect(bodies.last['messages'].last['role'], 'tool');
      expect(bodies.last['messages'].last['tool_call_id'], 'call');
    },
  );

  test(
    'worker video support sends one local clip through Chat Completions',
    () async {
      final dir = await Directory.systemTemp.createTemp('llamacpp_video');
      addTearDown(() => dir.delete(recursive: true));
      final clip = await File('${dir.path}/clip.mp4').writeAsBytes([1, 2, 3]);
      var supported = true;
      final posts = <Map>[];
      final config = await _server((req) async {
        if (req.method == 'GET') {
          if (req.uri.path.endsWith('models')) return _list('local');
          return {
            'model_alias': 'local',
            'modalities': {'vision': true, 'video': supported},
          };
        }
        posts.add(jsonDecode(await utf8.decoder.bind(req).join()) as Map);
        return {
          'choices': [
            {
              'message': {'content': 'ok'},
              'finish_reason': 'stop',
            },
          ],
        };
      });
      final catalog = config.llamaCatalog!;
      final resolver = ModelSpecResolver.instance;
      expect(resolver.spec(config, 'local').supportsVideoInput, isFalse);
      await catalog.refresh(config);
      expect(resolver.spec(config, 'local').supportsVideoInput, isTrue);
      await ChatApiService.sendMessageStream(
        config: config,
        modelId: 'local',
        messages: [
          {
            'role': 'user',
            'content': 'Describe this clip',
            multimodalInternalMediaPathsKey: [clip.path],
          },
        ],
        userImagePaths: [clip.path],
        stream: false,
      ).drain<void>();
      expect(posts.single['messages'].single['content'], [
        {'type': 'text', 'text': 'Describe this clip'},
        {
          'type': 'video_url',
          'video_url': {'url': 'data:video/mp4;base64,AQID'},
        },
      ]);
      supported = false;
      await catalog.refresh(config);
      expect(resolver.spec(config, 'local').supportsVideoInput, isFalse);
      expect(resolver.spec(config, 'local').supportsImageInput, isTrue);
    },
  );

  test(
    'a missing conversation pin never falls back to the current model',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      await settings.loaded;
      final config = await _server((req) {
        expect(req.method, 'GET');
        return req.uri.path.endsWith('props') ? {} : _list('new');
      });
      await settings.setProviderConfig(config.id, config);
      await settings.setPerChatModelEnabled(true);
      await settings.setCurrentModel(config.id, 'new');
      final conversation = Conversation(
        title: 'History',
        chatModelProvider: config.id,
        chatModelId: 'old',
        messageIds: ['old-message'],
      );
      await config.llamaCatalog!.refresh(config);
      final route = resolveChatModel(settings, conversation: conversation);
      expect(route.modelId, 'old');
      await expectLater(
        ChatApiService.sendMessageStream(
          config: config,
          modelId: route.modelId!,
          messages: const [
            {'role': 'user', 'content': 'hello'},
          ],
        ).drain<void>(),
        throwsA(LlamaCppFailure.unavailable),
      );
      expect(conversation.messageIds, ['old-message']);
      expect(conversation.chatModelId, 'old');
      expect(settings.currentModelId, 'new');
    },
  );

  test(
    'guards every turn including replacement, honors exact IDs and sampling',
    () async {
      final posts = <Map>[];
      var active = 'gpt-5';
      var lists = 0;
      var props = 0;
      final config = await _server((req) async {
        expect(req.headers.value('authorization'), isNull);
        expect(
          req.headers.value('x-conversation-id'),
          req.method == 'GET' ? isNull : 'thread',
        );
        if (req.method == 'GET') {
          if (req.uri.path.endsWith('props')) {
            props++;
            return {
              'model_alias': active,
              'default_generation_settings': {
                'params': {'temperature': 0.42},
              },
            };
          }
          lists++;
          return _list(active, 512);
        }
        expect(req.uri.path, '/relay/v1/chat/completions');
        final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map;
        posts.add(body);
        final streaming = body['stream'] == true;
        final data = {
          'choices': [
            {
              'index': 0,
              streaming ? 'delta' : 'message': {
                'role': 'assistant',
                'content': 'ok',
                'reasoning_content': 'analysis',
              },
              'finish_reason': 'stop',
            },
          ],
        };
        if (!streaming) return data;
        req.response.headers.contentType = ContentType('text', 'event-stream');
        req.response.write('data: ${jsonEncode(data)}\n\ndata: [DONE]\n\n');
        return null;
      });
      Future<String> send({bool stream = false}) async {
        final chunks = await ChatApiService.sendMessageStream(
          config: config,
          modelId: 'gpt-5',
          messages: const [
            {'role': 'user', 'content': 'hello'},
          ],
          stream: stream,
          temperature: stream ? 0.3 : null,
          topP: stream ? 0.8 : null,
          maxTokens: stream ? 12 : null,
          extraBody: const {'model': 'wrong'},
          extraHeaders: const {'X-Conversation-Id': 'thread'},
        ).toList();
        expect(chunks.joinedReasoning, 'analysis');
        return chunks.joinedContent;
      }

      expect(await send(), 'ok');
      expect(await send(stream: true), 'ok');
      expect(posts.first['model'], 'gpt-5');
      for (final key in [
        'temperature',
        'top_p',
        'max_tokens',
        'reasoning_effort',
      ]) {
        expect(posts.first.containsKey(key), isFalse);
      }
      expect(posts.last['temperature'], 0.3);
      expect(posts.last['top_p'], 0.8);
      expect(posts.last['max_tokens'], 12);
      expect(lists, 2);
      expect(props, 1);
      active = 'GPT-5';
      await expectLater(send(), throwsA(LlamaCppFailure.unavailable));
      expect(posts, hasLength(2));
      expect(config.models, ['GPT-5']);
    },
  );

  test(
    'never follows discovery redirects or sends credentials to a second origin',
    () async {
      var leaked = false;
      final target = await _server((req) {
        leaked = true;
        return {};
      });
      final config = await _server((req) {
        req.response.statusCode = 302;
        req.response.headers.set('location', target.baseUrl);
        return {};
      }, key: 'private');
      expect(await config.llamaCatalog!.refresh(config), isFalse);
      expect(leaked, isFalse);
    },
  );

  test('preserves proxy prefixes and IPv6 and rejects ambiguous routes', () {
    for (final suffix in ['', '/', '/v1/', '/v1/chat/completions/']) {
      expect(
        llamaCppBaseUrl('http://[::1]:8080/a%2Fb$suffix'),
        'http://[::1]:8080/a%2Fb/v1',
      );
    }
    expect(llamaCppBaseUrl('server:8888'), 'https://server:8888/v1');
    for (final value in [
      'https://u:p@host',
      'ftp://a',
      'http://a?x=1',
      'https://a#x',
      'http://',
      '',
    ]) {
      expect(llamaCppBaseUrl(value), isNull);
    }
  });

  test(
    'same model on independent routes, server defaults and overrides',
    () async {
      const id = 'gpt-4o';
      final a = await _server((req) {
        expect(req.headers.value('authorization'), 'Bearer test');
        expect(req.headers.value('x-custom'), 'one');
        if (req.uri.path.endsWith('models')) return _list(id, 256);
        return {
          'model_alias': id,
          'modalities': {'vision': false},
          'chat_template_caps': {
            'supports_tools': false,
            'supports_reasoning_effort': false,
          },
          'default_generation_settings': {
            'params': {
              'temperature': 0.42,
              'top_p': 0.77,
              'n_predict': -1,
              'secret': 'ignored',
            },
          },
        };
      }, key: 'test');
      final config = a.copyWith(
        customHeaders: const [
          {'name': 'X-Custom', 'value': 'one'},
        ],
      );
      final b = await _server((req) {
        expect(req.headers.value('authorization'), isNull);
        return req.uri.path.endsWith('models') ? _list(id, 8192) : {};
      }, id: 'other');
      final catalog = config.llamaCatalog!;
      expect(await catalog.refresh(config), isTrue);
      expect(await b.llamaCatalog!.refresh(b), isTrue);
      final info = catalog.entries[id]!;
      expect(info.training, 2048);
      expect(info.defaults, {'temperature': 0.42, 'top_p': 0.77});
      expect(info.tools, isFalse);
      expect(b.llamaCatalog!.entries[id]!.tools, isNull);
      final resolver = ModelSpecResolver.instance;
      expect(resolver.spec(b, id).contextWindow, 8192);
      final spec = resolver.spec(config, id);
      expect(spec.contextWindow, 256);
      expect(spec.maxOutput, isNull);
      expect(spec.supportsImageInput, isFalse);
      expect(spec.supportsTool, isFalse);
      expect(spec.supportsReasoning, isFalse);
      final edited = config.copyWith(
        modelOverrides: const {
          id: {
            'contextWindow': 4096,
            'input': ['text', 'image'],
          },
          'alias': {'apiModelId': id, 'contextWindow': 128},
        },
      );
      expect(edited.models, [id, 'alias']);
      expect(resolver.spec(edited, id).contextWindow, 256);
      expect(resolver.spec(edited, id).supportsImageInput, isTrue);
      expect(resolver.spec(edited, 'alias').contextWindow, 128);
      expect(edited.copyWith(apiKey: 'new').models, isEmpty);
      expect(edited.copyWith(proxyEnabled: true).models, isEmpty);
      expect(edited.copyWith(customHeaders: []).models, isEmpty);
      expect(edited.copyWith(llamaCpp: false).llamaCatalog, isNull);
    },
  );

  test(
    'router uses only read-only catalogs, never training estimates or worker probes',
    () async {
      final paths = <String>[];
      final config = await _server((req) {
        paths.add('${req.method} ${req.uri}');
        if (req.uri.path.endsWith('/v1/models')) {
          req.response.statusCode = 404;
          return {};
        }
        if (req.uri.path.endsWith('props')) {
          return {'role': 'router', 'models_autoload': true};
        }
        return {
          'data': [
            {
              'id': 'A/B',
              'context_length': 2048,
              'status': {'value': 'unloaded'},
            },
            {
              'id': 'a/b',
              'status': {'value': 'loaded'},
              'meta': {'n_ctx': 256},
            },
          ],
        };
      });
      final catalog = config.llamaCatalog!;
      expect(await catalog.refresh(config), true);
      expect(config.models, ['A/B', 'a/b']);
      expect(catalog.entries['A/B']!.runtime, isNull);
      expect(catalog.entries['a/b']!.runtime, 256);
      expect(paths, [
        'GET /relay/v1/models',
        'GET /relay/models',
        'GET /relay/props',
      ]);
    },
  );

  test(
    'failed discovery keeps stale rows, successful empty clears membership',
    () async {
      var status = 200;
      Object data = _list('old', 512);
      final config = await _server((req) {
        if (req.uri.path.endsWith('props')) return {};
        req.response.statusCode = status;
        return data;
      });
      final catalog = config.llamaCatalog!;
      expect(await catalog.refresh(config), true);
      expect(catalog.partial, isTrue);
      for (final code in [401, 503, 200]) {
        status = code;
        data = {
          'data': [{}],
        };
        expect(await catalog.refresh(config), false);
        expect(catalog.stale, isTrue);
        expect(config.models, ['old']);
        expect(
          ModelSpecResolver.instance.spec(config, 'old').contextWindow,
          isNull,
        );
      }
      data = {'data': []};
      expect(await catalog.refresh(config), true);
      expect(config.models, isEmpty);
      expect(catalog.failure, isNull);
    },
  );

  test(
    'coalesces reads and retires old connections on edit and deletion',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      await settings.loaded;
      for (final delete in [false, true]) {
        final started = Completer<void>();
        final release = Completer<void>();
        final config = await _server((req) async {
          started.complete();
          await release.future;
          return _list('old');
        });
        await settings.setProviderConfig(config.id, config);
        final catalog = config.llamaCatalog!;
        final first = catalog.refresh(config);
        expect(catalog.refresh(config), same(first));
        await started.future;
        if (delete) {
          await settings.removeProviderConfig(config.id);
        } else {
          await settings.setProviderConfig(
            config.id,
            config.copyWith(apiKey: 'changed'),
          );
        }
        release.complete();
        expect(await first, isFalse);
        expect(catalog.entries, isEmpty);
        expect(settings.providerConfigs.containsKey(config.id), !delete);
      }
    },
  );

  test(
    'reload restores user choices only and starts fresh discovery',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;
      var active = 'original';
      final config =
          (await _server(
            (req) => req.uri.path.endsWith('models') ? _list(active) : {},
          )).copyWith(
            modelOverrides: const {
              'original': {'name': 'custom'},
            },
            disabledModels: {'original'},
          );
      await settings.setProviderConfig(config.id, config);
      await settings.setCurrentModel(config.id, 'original');
      await config.llamaCatalog!.refresh(config);
      expect(config.enabledModels, isEmpty);
      expect(config.toJson()['models'], isEmpty);
      settings.dispose();
      active = 'replacement';
      final restored = SettingsProvider(harness.preferences);
      addTearDown(restored.dispose);
      await restored.loaded;
      final loaded = restored.getProviderConfig(config.id);
      expect(loaded.isLlamaCpp, isTrue);
      expect(loaded.models, isEmpty);
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(loaded.models, ['replacement']);
      expect(loaded.disabledModels, {'original'});
      expect(loaded.modelOverrides, config.modelOverrides);
      expect(restored.currentModelId, 'original');
    },
  );
}
