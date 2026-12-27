import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:Kelivo/core/models/api_keys.dart';
import 'package:Kelivo/core/models/auto_retry_options.dart';
import 'package:Kelivo/core/services/api_key_manager.dart';
import 'package:Kelivo/core/models/compress_context_options.dart';
import 'package:Kelivo/core/models/native_compaction.dart';
import 'package:Kelivo/core/services/api/native_compaction_context.dart';
import 'package:Kelivo/core/services/api/request_history_context.dart';
import 'package:Kelivo/core/services/api/request_image_context.dart';
import 'package:Kelivo/core/services/api/retry_policy.dart';
import 'package:Kelivo/core/services/network/provider_http_exception.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/model_spec_form_controller.dart';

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

const _reply = {
  'choices': [
    {
      'message': {'content': 'ok'},
      'finish_reason': 'stop',
    },
  ],
};
const _prompt = [
  {'role': 'user', 'content': 'hello', imageContextOwnerKey: 'u'},
];

void main() {
  for (final (type, message, missing, overflow) in [
    (
      'invalid_request_error',
      'Unrecognized request argument supplied: context_length',
      false,
      false,
    ),
    ('invalid_request_error', "model 'other' not found", false, false),
    ('invalid_request_error', "model 'm' not found", true, false),
    ('model_not_found', 'model context_length_demo not found', true, false),
    ('model_not_available', 'prompt is too long', true, false),
    ('invalid_parameter', 'prompt is too long', false, false),
    (
      null,
      'request (5900 tokens) exceeds the available context size (4096 tokens)',
      false,
      true,
    ),
    (null, 'invalid context window setting', false, false),
  ]) {
    test('HTTP 400 $type $message', () async {
      final posts = <String>[];
      var lists = 0;
      final cfg = await _server((req) async {
        if (req.method == 'GET') {
          if (req.uri.path.endsWith('props')) return {'role': 'router'};
          lists++;
          return {
            'data': [
              {
                'id': missing && posts.isNotEmpty ? 'replacement' : 'm',
                'status': {'value': 'loaded'},
              },
            ],
          };
        }
        posts.add(await utf8.decoder.bind(req).join());
        if (posts.length > 1) return _reply;
        req.response.statusCode = 400;
        return {
          'error': {
            'code': 400,
            if (type != null) 'type': type,
            'message': message,
          },
        };
      });
      var recoveries = 0;
      final history = RequestHistoryContext(
        currentUserId: 'u',
        targetMessageId: 'a',
        isCancelled: () => false,
        beforeRequest: (body, project, overflow) async {
          if (!overflow) return null;
          recoveries++;
          return _prompt;
        },
      );
      final send = ChatApiService.sendMessageStream(
        config: cfg,
        modelId: 'm',
        stream: false,
        messages: const [
          {'role': 'user', 'content': 'old turn', imageContextOwnerKey: 'old'},
          ..._prompt,
        ],
        historyContext: history,
        retryOverride: const AutoRetryOptions.defaults().copyWith(
          enabled: true,
        ),
      ).drain<void>();
      await expectLater(
        send,
        overflow
            ? completes
            : throwsA(
                missing
                    ? equals(LlamaCppFailure.unavailable)
                    : isA<ProviderHttpException>()
                          .having((e) => e.statusCode, 'status', 400)
                          .having(
                            (e) => e.toString(),
                            'diagnostics',
                            isNot(contains(message)),
                          ),
              ),
      );
      expect(posts, hasLength(overflow ? 2 : 1));
      expect(recoveries, overflow ? 1 : 0);
      expect(lists, missing || overflow ? 3 : 2);
      expect(cfg.models, [missing ? 'replacement' : 'm']);
      expect(posts.first, contains('old turn'));
      if (overflow) expect(posts.last, isNot(contains('old turn')));
    });
  }

  for (final keepWaiter in [false, true]) {
    test(
      'cancel validation queued behind props, another waiter=$keepWaiter',
      () async {
        final inProps = Completer<void>(), release = Completer<void>();
        var lists = 0, props = 0;
        final cfg = await _server((req) async {
          if (req.uri.path.endsWith('/models')) {
            lists++;
            return _list('m');
          }
          if (++props == 1) {
            inProps.complete();
            await release.future;
          }
          return {'model_alias': 'm'};
        });
        final catalog = cfg.llamaCatalog!;
        final first = catalog.refresh(cfg);
        await inProps.future;
        final token = CancelToken();
        final cancelled = catalog.validateModel(
          cfg,
          'm',
          {},
          cancelToken: token,
        );
        final active = keepWaiter ? catalog.validateModel(cfg, 'm', {}) : null;
        token.cancel();
        await expectLater(cancelled, throwsA(same(token.cancelError)));
        expect(lists, 1);
        release.complete();
        expect(await first, true);
        await active;
        // Let all pending.then callbacks enter refresh and join any started read.
        await Future<void>.delayed(Duration.zero);
        if (catalog.busy) await catalog.refresh(cfg);
        expect(lists, keepWaiter ? 2 : 1);
        expect(props, lists);
      },
    );
  }

  for (final stream in [false, true]) {
    for (final replace in [false, true]) {
      test(
        'tool follow-up retains typed failure stream=$stream replace=$replace',
        () async {
          var active = 'm';
          var posts = 0;
          final config = await _server((req) async {
            if (req.method == 'GET') {
              return req.uri.path.endsWith('models')
                  ? _list(active)
                  : {
                      'model_alias': active,
                      'chat_template_caps': {
                        'supports_tools': true,
                        'supports_tool_calls': true,
                      },
                    };
            }
            await req.drain<void>();
            if (++posts == 2) {
              req.response.statusCode = 413;
              return {'error': 'private'};
            }
            final frame = {
              'choices': [
                {
                  'index': 0,
                  stream ? 'delta' : 'message': {
                    'role': 'assistant',
                    'content': '',
                    'tool_calls': [
                      {
                        'index': 0,
                        'id': 'call',
                        'type': 'function',
                        'function': {'name': 'lookup', 'arguments': '{}'},
                      },
                    ],
                  },
                  'finish_reason': 'tool_calls',
                },
              ],
            };
            if (!stream) return frame;
            req.response.headers.contentType = ContentType(
              'text',
              'event-stream',
            );
            req.response.write(
              'data: ${jsonEncode(frame)}\n\ndata: [DONE]\n\n',
            );
            return null;
          });
          await expectLater(
            ChatApiService.sendMessageStream(
              config: config,
              modelId: 'm',
              messages: _prompt,
              stream: stream,
              tools: const [
                {
                  'type': 'function',
                  'function': {
                    'name': 'lookup',
                    'parameters': {'type': 'object'},
                  },
                },
              ],
              onToolCall: (name, args, {toolCallId}) async {
                if (replace) active = 'replacement';
                return 'ok';
              },
            ).drain<void>(),
            throwsA(
              replace
                  ? equals(LlamaCppFailure.unavailable)
                  : isA<ProviderHttpException>().having(
                      (e) => e.statusCode,
                      'status',
                      413,
                    ),
            ),
          );
          expect(posts, replace ? 1 : 2);
        },
      );
    }
  }

  test(
    'cold Auto and recovered explicit sends resolve media, tools and context before shaping',
    () async {
      final release = Completer<void>();
      final started = Completer<void>();
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final clip = await File('${dir.path}/clip.mp4').writeAsBytes([1, 2, 3]);
      const image =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
      final posts = <Map>[];
      var offline = false;
      final cfg = await _server((req) async {
        if (req.method == 'GET') {
          if (!started.isCompleted) started.complete();
          await release.future;
          if (offline) {
            req.response.statusCode = 503;
            return {};
          }
          return req.uri.path.endsWith('models')
              ? _list('m', 8192)
              : {
                  'model_alias': 'm',
                  'modalities': {'video': true, 'vision': true},
                  'chat_template_caps': {
                    'supports_tools': true,
                    'supports_tool_calls': true,
                    'reasoning_effort_levels': ['low'],
                  },
                };
        }
        posts.add(jsonDecode(await utf8.decoder.bind(req).join()) as Map);
        return _reply;
      });
      Future<void> send(ReasoningRequest level) =>
          ChatApiService.sendMessageStream(
            config: cfg,
            modelId: 'm',
            stream: false,
            reasoning: level,
            messages: [
              {
                'role': 'user',
                'content': 'describe',
                multimodalInternalMediaPathsKey: [image, clip.path],
              },
            ],
            userImagePaths: [image, clip.path],
            tools: const [
              {
                'type': 'function',
                'function': {
                  'name': 'lookup',
                  'parameters': {'type': 'object'},
                },
              },
            ],
          ).drain<void>();
      final cold = send(ReasoningRequest.auto);
      await started.future;
      expect(posts, isEmpty);
      release.complete();
      await cold;
      offline = true;
      expect(await cfg.llamaCatalog!.refresh(cfg), isFalse);
      await expectLater(
        send(ReasoningRequest.auto),
        throwsA(LlamaCppFailure.loading),
      );
      offline = false;
      await send(ReasoningRequest.auto);
      await send(const ReasoningRequest(ReasoningLevel.low));
      expect(posts, hasLength(3));
      for (final post in posts) {
        expect(jsonEncode(post['messages']), contains(image));
        expect(
          jsonEncode(post['messages']),
          contains('data:video/mp4;base64,AQID'),
        );
        expect(jsonEncode(post['tools']), contains('lookup'));
      }
      expect(posts.first.containsKey('reasoning_effort'), false);
      expect(posts.last['reasoning_effort'], 'low');
      final spec = ModelSpecResolver.instance.spec(cfg, 'm');
      expect(spec.supportsTool, true);
      expect(spec.contextWindow, 8192);
    },
  );

  test(
    'same alias with changed template capabilities stops before POST',
    () async {
      var video = true;
      var posts = 0;
      final cfg = await _server((req) {
        if (req.method == 'POST') {
          posts++;
          return _reply;
        }
        return req.uri.path.endsWith('models')
            ? _list('worker')
            : {
                'model_alias': 'worker',
                'modalities': {'video': video},
              };
      });
      final prepared = await cfg.llamaCatalog!.prepare(cfg, 'worker');
      video = false;
      await expectLater(
        ChatApiService.sendMessageStream(
          config: cfg,
          modelId: 'worker',
          preparedLlamaModel: prepared,
          messages: _prompt,
          stream: false,
        ).drain<void>(),
        throwsA(LlamaCppFailure.changed),
      );
      expect(posts, 0);
      expect(
        ModelSpecResolver.instance.spec(cfg, 'worker').supportsVideoInput,
        false,
      );
    },
  );

  test(
    'explicit and retained native compaction reject both dispatch paths',
    () async {
      final paths = <String>[];
      final cfg = await _server((req) {
        paths.add(req.uri.path);
        return {};
      });
      final nativeError = isA<StateError>().having(
        (e) => e.message,
        'reason',
        'native_compaction_llamacpp',
      );
      final history = RequestHistoryContext(
        currentUserId: 'u',
        targetMessageId: 'a',
        nativeCompression: true,
        beforeRequest: (_, _, _) async => null,
        isCancelled: () => false,
      );
      expect(
        inheritsNativeCompression(
          cfg.copyWith(baseUrl: 'https://api.openai.com/v1'),
        ),
        isFalse,
      );
      final opaque = [
        {
          'role': 'user',
          'content': 'original',
          nativeCompactionMessageKey: {'encrypted_content': 'keep'},
        },
      ];
      final original = jsonEncode(opaque);
      for (final retained in [false, true]) {
        await expectLater(
          ChatApiService.sendMessageStream(
            config: cfg,
            modelId: 'old',
            messages: retained ? opaque : _prompt,
            historyContext: retained ? null : history,
            stream: false,
          ).drain<void>(),
          throwsA(nativeError),
        );
      }
      await expectLater(
        ChatApiService.compactHistory(
          config: cfg,
          modelId: 'old',
          requestId: 'compact',
          conversationId: 'thread',
          messages: _prompt,
        ),
        throwsA(nativeError),
      );
      expect(jsonEncode(opaque), original);
      expect(paths, isEmpty);
    },
  );

  test(
    'a rejected oversized prompt reaches history recovery exactly once',
    () async {
      final posts = <String>[];
      var lists = 0;
      final cfg = await _server((req) async {
        if (req.method == 'GET') {
          if (req.uri.path.endsWith('props')) return {'model_alias': 'm'};
          lists++;
          return _list('m');
        }
        posts.add(await utf8.decoder.bind(req).join());
        if (posts.length == 1) {
          req.response.statusCode = 400;
          return {
            'error': {
              'code': 400,
              'type': 'exceed_context_size_error',
              'message': 'private',
            },
          };
        }
        return _reply;
      });
      var recoveries = 0;
      final history = RequestHistoryContext(
        currentUserId: 'u',
        targetMessageId: 'a',
        isCancelled: () => false,
        beforeRequest: (body, project, overflow) async {
          if (!overflow) return null;
          recoveries++;
          return _prompt;
        },
      );
      final result = await ChatApiService.sendMessageStream(
        config: cfg,
        modelId: 'm',
        messages: const [
          {'role': 'user', 'content': 'old turn', imageContextOwnerKey: 'old'},
          ..._prompt,
        ],
        stream: false,
        historyContext: history,
      ).toList();
      expect(result.joinedContent, 'ok');
      expect(recoveries, 1);
      expect(posts, hasLength(2));
      expect(posts.first, contains('old turn'));
      expect(posts.last, isNot(contains('old turn')));
      expect(posts.last, contains('hello'));
      expect(lists, 3);
    },
  );

  test('a rejected model refreshes the list without replay', () async {
    var posts = 0;
    var lists = 0;
    final cfg = await _server((req) async {
      final current = posts == 0 ? 'm' : 'replacement';
      if (req.method == 'GET') {
        if (req.uri.path.endsWith('props')) return {'model_alias': current};
        lists++;
        return _list(current);
      }
      posts++;
      await req.drain<void>();
      req.response.statusCode = 404;
      return {
        'error': {'code': 404, 'type': 'model_not_found'},
      };
    });
    await expectLater(
      ChatApiService.sendMessageStream(
        config: cfg,
        modelId: 'm',
        messages: _prompt,
        stream: false,
        retryOverride: const AutoRetryOptions.defaults().copyWith(
          enabled: true,
        ),
      ).drain<void>(),
      throwsA(LlamaCppFailure.unavailable),
    );
    expect(posts, 1);
    expect(lists, 3);
    expect(cfg.llamaCatalog!.entries['replacement'], isNotNull);
  });

  for (final status in [400, 413, 503]) {
    test(
      'HTTP $status keeps sanitized status, capacity and retry veto',
      () async {
        var posts = 0;
        var lists = 0;
        final cfg = await _server((req) async {
          if (req.method == 'GET') {
            if (req.uri.path.endsWith('props')) return {'model_alias': 'm'};
            lists++;
            return _list('m');
          }
          posts++;
          await req.drain<void>();
          req.response.statusCode = status;
          req.response.headers.set('x-should-retry', 'false');
          req.response.headers.set('x-private', 'sensitive');
          return {
            'error': {
              'type': 'invalid_request',
              'message': 'sensitive /private/file',
            },
          };
        });
        final options = const AutoRetryOptions.defaults().copyWith(
          enabled: true,
        );
        await expectLater(
          ChatApiService.sendMessageStream(
            config: cfg,
            modelId: 'm',
            messages: _prompt,
            stream: false,
            retryOverride: options,
          ).drain<void>(),
          throwsA(
            isA<ProviderHttpException>()
                .having((e) => e.statusCode, 'status', status)
                .having(
                  (e) => isCompressionCapacityError(e),
                  'capacity',
                  status == 413,
                )
                .having((e) => shouldRetryError(e, options), 'retry', false)
                .having((e) => e.prohibitsRetry, 'server veto', true)
                .having(
                  (e) => '${e.headers} $e',
                  'diagnostics',
                  isNot(contains('sensitive')),
                ),
          ),
        );
        expect(posts, 1);
        expect(lists, 2);
      },
    );
  }

  test(
    'canceling one catalog waiter preserves others and oversized listings are rejected',
    () async {
      final ready = Completer<void>();
      final release = Completer<void>();
      var oversized = false;
      final config = await _server((req) async {
        if (req.uri.path.endsWith('props')) {
          return {
            'model_alias': 'm',
            'modalities': {'video': false},
          };
        }
        if (oversized) return {'data': [], 'padding': 'x' * (8 * 1024 * 1024)};
        ready.complete();
        await release.future;
        return _list('m');
      });
      final catalog = config.llamaCatalog!;
      final first = catalog.refresh(config);
      await ready.future;
      final cancel = CancelToken();
      final second = catalog.refresh(config, cancelToken: cancel);
      cancel.cancel();
      await expectLater(second, throwsA(same(cancel.cancelError)));
      release.complete();
      expect(await first, isTrue);
      oversized = true;
      expect(await catalog.refresh(config), false);
      expect(catalog.failure, LlamaCppFailure.invalid);
      expect(config.models, ['m']);
    },
  );

  test(
    'list-only video, a negative property and editing a one-letter worker',
    () async {
      var partial = true;
      final cfg = await _server((req) {
        if (req.uri.path.endsWith('props')) {
          if (partial) req.response.statusCode = 404;
          return {
            'model_alias': 'm',
            'modalities': {'video': false},
          };
        }
        return {
          'data': [
            {
              'id': 'm',
              'architecture': {
                'input_modalities': ['text', 'video'],
              },
            },
          ],
        };
      });
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      await settings.loaded;
      await settings.setProviderConfig(cfg.id, cfg);
      await cfg.llamaCatalog!.refresh(cfg);
      expect(
        ModelSpecResolver.instance.spec(cfg, 'm').supportsVideoInput,
        true,
      );
      partial = false;
      await cfg.llamaCatalog!.refresh(cfg);
      expect(
        ModelSpecResolver.instance.spec(cfg, 'm').supportsVideoInput,
        false,
      );
      final editor = ModelSpecFormController(
        config: cfg,
        modelKey: 'm',
        isNew: false,
      );
      addTearDown(editor.dispose);
      editor.displayNameController.text = 'Worker';
      editor.setDisplayName('Worker');
      expect(await editor.save(settings), true);
      expect(
        settings.getProviderConfig(cfg.id).modelOverrides['m']['name'],
        'Worker',
      );
    },
  );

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
    'grouped aliases validate the selected key on Chat Completions',
    () async {
      var worker = 'local';
      var posts = 0;
      final server = await _server((req) async {
        final key = req.headers.value('authorization');
        if (req.method == 'GET') {
          if (req.uri.path.endsWith('props')) return {};
          return _list(key == 'Bearer routed' ? worker : 'local', 512);
        }
        expect(key, 'Bearer routed');
        expect(req.uri.path, '/relay/v1/chat/completions');
        expect(
          jsonDecode(await utf8.decoder.bind(req).join())['model'],
          'local',
        );
        posts++;
        return _reply;
      }, key: 'routed');
      final cfg = server.copyWith(
        multiKeyEnabled: true,
        apiKeys: const [
          ApiKeyConfig(id: 'a', key: 'default', createdAt: 0, updatedAt: 0),
          ApiKeyConfig(
            id: 'b',
            key: 'routed',
            groupId: 'g',
            createdAt: 0,
            updatedAt: 0,
          ),
        ],
        keyGroups: const [ApiKeyGroup(id: 'g', priceRate: 0.5)],
        modelOverrides: const {
          'alias': {
            'apiModelId': 'local',
            'apiProtocol': 'anthropic',
            'keyGroupId': 'g',
          },
        },
      );
      Future<void> send(ProviderConfig config) =>
          ChatApiService.sendMessageStream(
            config: config,
            modelId: 'alias',
            messages: _prompt,
            stream: false,
          ).drain<void>();
      expect(cfg.forModelProtocol('alias'), same(cfg));
      expect(cfg.priceRateForModel('alias'), 0.5);
      await send(cfg);
      expect(posts, 1);
      worker = 'replacement';
      await expectLater(send(cfg), throwsA(LlamaCppFailure.unavailable));
      expect(cfg.enabledModels, ['local', 'alias']);
      final disabled = cfg.copyWith(
        keyGroups: const [ApiKeyGroup(id: 'g', enabled: false)],
      );
      expect(disabled.llamaCatalog, isNot(same(cfg.llamaCatalog)));
      expect(await disabled.canRunScheduledModel('alias'), isFalse);
      await expectLater(send(disabled), throwsA(isA<KeyGroupUnavailable>()));
      expect(disabled.enabledModels, ['local']);
      expect(disabled.isModelEnabled('alias'), isFalse);
      expect(posts, 1);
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

  test('custom Off JSON cannot redirect the validated model', () async {
    final posts = <Map>[];
    final server = await _server((req) async {
      if (req.method == 'GET') {
        return req.uri.path.endsWith('props') ? {} : _list('worker');
      }
      posts.add(jsonDecode(await utf8.decoder.bind(req).join()) as Map);
      return _reply;
    });
    final config = server.copyWith(
      modelOverrides: const {
        'alias': {
          'apiModelId': 'worker',
          'abilities': ['reasoning'],
          'reasoning': {
            'dialect': 'custom',
            'canDisable': true,
            'customPatches': {
              'off': {'model': 'different', 'reasoning_effort': 'none'},
            },
          },
        },
      },
    );
    await ChatApiService.sendMessageStream(
      config: config,
      modelId: 'alias',
      messages: _prompt,
      stream: false,
      reasoning: ReasoningRequest.off,
    ).drain<void>();
    expect(posts.single['reasoning_effort'], 'none');
    expect(posts.single['model'], 'worker');
  });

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
        return _reply;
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
        return _reply;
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
      // One cold preparation and a live ID/template check per dispatch.
      expect(lists, 3);
      expect(props, 3);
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
      var loaded = false;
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
              'status': {'value': loaded ? 'loaded' : 'unloaded'},
              if (loaded) 'meta': {'n_ctx': 512},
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
      // A deliberate chat can load a worker before the next request.
      loaded = true;
      expect((await catalog.prepare(config, 'A/B')).runtime, 512);
      expect(paths, [
        'GET /relay/v1/models',
        'GET /relay/models',
        'GET /relay/props',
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
