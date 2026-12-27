import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:Kelivo/core/models/api_keys.dart';
import 'package:Kelivo/core/providers/model_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/chat_api_helpers.dart';
import 'package:Kelivo/core/services/api/chat_api_service.dart';
import 'package:Kelivo/core/services/api/builtin_tools.dart';
import 'package:Kelivo/core/services/api_key_manager.dart';
import 'package:Kelivo/core/services/provider_key_testing.dart';
import '../../support/business_test_harness.dart';
import 'package:Kelivo/core/services/model_spec/model_list_metadata_cache.dart';
import 'package:Kelivo/core/services/model_spec/model_spec_resolver.dart';
import 'package:Kelivo/core/services/model_spec/provider_model_catalog.dart';
import 'package:Kelivo/features/provider/widgets/model_protocol.dart';

ProviderConfig _relay({String id = 'relay', String? url}) => ProviderConfig(
  id: id,
  enabled: true,
  name: 'Relay',
  baseUrl: url ?? 'https://gateway.test/prefix/v1/',
  providerType: ProviderKind.openai,
  apiKey: 'never-fallback',
  multiKeyEnabled: true,
  keyGroups: const [ApiKeyGroup(id: 'sale', name: 'Economy', priceRate: .5)],
  apiKeys: [
    ApiKeyConfig.create('first'),
    ApiKeyConfig.create('second', groupId: 'sale'),
  ],
  models: const ['plain', 'alias', 'alias#2', 'images'],
  modelOverrides: const {
    'alias': {'apiModelId': 'claude-sonnet', 'apiProtocol': 'anthropic'},
    'alias#2': {
      'apiModelId': 'claude-sonnet',
      'keyGroupId': 'sale',
      'apiProtocol': 'gemini',
    },
    'images': {'type': 'image', 'apiProtocol': 'gemini'},
  },
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'round trip preserves upstream, rate, logical group, and immutable provider defaults',
    () {
      final cfg = ProviderConfig.fromJson(_relay().toJson());
      expect(cfg.forModelProtocol('plain'), same(cfg));
      expect(cfg.forModelProtocol('images'), same(cfg));
      expect(cfg.modelGroupName('alias#2'), 'Economy');
      expect(cfg.modelGroupName('alias'), isNull);
      expect(cfg.upstreamId('alias#2'), 'claude-sonnet');
      expect(
        cfg.contextWindowRoute('alias'),
        isNot(cfg.contextWindowRoute('alias#2')),
      );
      expect(cfg.priceRateForModel('alias#2'), .5);
      expect(cfg.priceRateForModel('alias'), 1);
      expect(cfg.defaultProtocol, ChatProtocol.openai);
      final google = cfg.forModelProtocol('alias#2');
      expect(google.kind, ProviderKind.google);
      expect(google.baseUrl, 'https://gateway.test/prefix/v1beta');
      expect(google.forModelProtocol('alias#2'), same(google));
      expect(cfg.forModelProtocol('alias#2'), same(google));
      expect(
        cfg
            .copyWith(providerType: ProviderKind.google, vertexAI: true)
            .modelProtocol('alias'),
        isNull,
      );
      expect(
        cfg.copyWith(vertexAI: true).forModelProtocol('alias#2').vertexAI,
        isFalse,
      );
      expect(cfg.copyWith(id: 'fal').modelProtocol('alias'), isNull);
      expect(
        cfg
            .copyWith(
              baseUrl: 'https://gateway.test/root/v1beta1',
              providerType: ProviderKind.google,
            )
            .forModelProtocol('alias')
            .baseUrl,
        'https://gateway.test/root/v1',
      );
      expect(
        BuiltInToolsHelper.modelSettingsToolNames(cfg, modelId: 'alias#2'),
        contains(BuiltInToolNames.urlContext),
      );
      expect(cfg.baseUrl, 'https://gateway.test/prefix/v1/');
      expect(
        ModelSpecOverride.fromJson(cfg.modelOverrides['alias#2']).toJson(),
        cfg.modelOverrides['alias#2'],
      );
    },
  );

  test(
    'a customized default group remains editable when it is the only group',
    () {
      final cfg = _relay().copyWith(
        keyGroups: const [ApiKeyGroup(enabled: false)],
      );
      expect(cfg.hasKeyGroups, isFalse);
      expect(cfg.showKeyGroupSettings, isTrue);
      expect(
        cfg
            .copyWith(keyGroups: const [ApiKeyGroup(priceRate: 2)])
            .showKeyGroupSettings,
        isTrue,
      );
      expect(cfg.copyWith(keyGroups: const []).showKeyGroupSettings, isFalse);
    },
  );

  for (final strategy in LoadBalanceStrategy.values) {
    test(
      '$strategy never crosses a group or falls back to the provider key',
      () {
        final cfg = _relay(
          id: strategy.name,
        ).copyWith(keyManagement: KeyManagementConfig(strategy: strategy));
        final pool = cfg.copyWith(
          apiKeys: [
            ...cfg.apiKeys!,
            ApiKeyConfig.create('third'),
            ApiKeyConfig.create('fourth', groupId: 'sale'),
          ],
        );
        final keys = [
          for (final model in ['alias', 'alias#2', 'alias', 'alias#2'])
            apiKeyForRequest(pool, model),
        ];
        if (strategy == LoadBalanceStrategy.roundRobin ||
            strategy == LoadBalanceStrategy.leastUsed) {
          expect(keys, ['first', 'second', 'third', 'fourth']);
        }
        for (var i = 0; i < keys.length; i++) {
          expect(
            keys[i],
            isIn(i.isEven ? ['first', 'third'] : ['second', 'fourth']),
          );
        }
        for (final broken in [
          cfg.copyWith(multiKeyEnabled: false),
          cfg.copyWith(keyGroups: const []),
          cfg.copyWith(apiKeys: [cfg.apiKeys!.first]),
          cfg.copyWith(
            keyGroups: const [
              ApiKeyGroup(id: 'sale', name: 'Economy', enabled: false),
            ],
          ),
          cfg.copyWith(
            apiKeys: [cfg.apiKeys!.last.copyWith(status: ApiKeyStatus.error)],
          ),
        ]) {
          expect(
            () => apiKeyForRequest(broken, 'alias#2'),
            throwsA(isA<KeyGroupUnavailable>()),
          );
        }
        expect(
          cfg
              .copyWith(
                keyGroups: const [ApiKeyGroup(id: 'sale', enabled: false)],
              )
              .enabledModels,
          isNot(contains('alias#2')),
        );
      },
    );
  }

  test(
    'relay suggestions require a declaration and never override a supported default by guesswork',
    () {
      ChatProtocol? pick(String id, Object? values) =>
          ChatEndpoints.parse(values).suggested(id, ChatProtocol.openai);
      expect(pick('claude-sonnet', null), isNull);
      expect(pick('claude-sonnet', ['openai']), isNull);
      expect(
        pick('anthropic/claude-sonnet', ['openai', 'anthropic']),
        ChatProtocol.anthropic,
      );
      expect(pick('gemini-3', ['gemini']), ChatProtocol.gemini);
      expect(pick('writer', ['openai-response']), ChatProtocol.responses);
      expect(pick('writer', ['openai', 'openai-response']), isNull);
      expect(pick('writer', ['openai-response-compact']), isNull);
      expect(pick('writer', ['anthropic']), isNull);
      final cfg = _relay();
      final changes = {
        'alias': (
          before: ChatProtocol.anthropic,
          after: ChatProtocol.responses,
        ),
      };
      final updated = withProtocols(cfg, changes);
      expect(updated.modelProtocol('alias'), ChatProtocol.responses);
      expect(
        withProtocols(updated, changes, undo: true).toJson(),
        cfg.toJson(),
      );
      expect(
        withProtocols(
          updated.copyWith(
            modelOverrides: const {
              'alias': {'apiProtocol': 'gemini'},
            },
          ),
          changes,
          undo: true,
        ).modelProtocol('alias'),
        ChatProtocol.gemini,
      );
    },
  );

  test(
    'compare unordered lists, preserve existing ids, put overlaps in the first group and bound concurrency',
    () async {
      final cfg = _relay().copyWith(
        keyGroups: const [],
        models: const ['common', 'onlyB'],
        modelOverrides: const {
          'onlyB': {'apiModelId': 'b', 'name': 'Original'},
        },
        apiKeys: [
          for (var i = 0; i < 10; i++)
            ApiKeyConfig.create(
              '$i',
            ).copyWith(status: ApiKeyStatus.error, lastError: 'previous probe'),
        ],
      );
      var running = 0, peak = 0, calls = 0;
      final result = await ProviderModelCatalog.fetch(
        cfg,
        load: (single) async {
          calls++;
          running++;
          if (running > peak) peak = running;
          await Future<void>.delayed(const Duration(milliseconds: 1));
          running--;
          final ids = switch (single.apiKey) {
            '0' => ['common', 'a'],
            '1' => ['a', 'common'],
            _ => ['common', 'b'],
          };
          return [for (final id in ids) ModelSpec(id: id, displayName: id)];
        },
      );
      expect(peak, inInclusiveRange(2, 4));
      expect(calls, 10);
      final split = result.suggestions(cfg).single;
      expect(split.buckets.map((b) => b.keys.length), [2, 8]);
      expect(
        result.suggestions(
          cfg.copyWith(dismissedKeySplit: keySetSignature(cfg)),
        ),
        isEmpty,
      );
      final next = split.apply(cfg, ['B']);
      final id = next.keyGroups.single.id;
      expect(
        next.apiKeys!.every(
          (k) => k.status == ApiKeyStatus.active && k.lastError == null,
        ),
        isTrue,
      );
      expect(apiKeyForRequest(next, 'common'), '0');
      expect(next.modelGroupId('common'), '');
      expect(next.modelGroupId('onlyB'), id);
      expect(next.modelOverrides['onlyB']['name'], 'Original');
      result.regroup(next);
      final ids = result.logicalIds(next);
      expect(ids[(upstream: 'b', groupId: id)], 'onlyB');
      expect(ids[(upstream: 'common', groupId: id)], 'common#2');
      expect(result.entries.length, 4);
      expect(apiKeyForRequest(next, 'onlyB'), '2');
    },
  );

  test(
    'all keys fetch one merged catalog, with missing groups and saved metadata preserved',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final cfg =
          _relay(
            id: 'catalog',
            url: 'http://127.0.0.1:${server.port}/relay/v1',
          ).copyWith(
            apiKeys: [
              ApiKeyConfig.create('a'),
              ApiKeyConfig.create('b'),
              ApiKeyConfig.create('fail', groupId: 'sale'),
            ],
          );
      final cache = ModelListMetadataCache.instance;
      await (await cache.startRefresh(cfg))([
        (id: 'claude-sonnet', json: {'context_length': 12345}),
      ]);
      server.listen((req) async {
        if (req.uri.path == '/relay/api/tags') {
          req.response.statusCode = 404;
          await req.response.close();
          return;
        }
        expect(req.uri.path, '/relay/v1/models');
        final id = req.headers.value('authorization')!.split(' ').last;
        if (id == 'fail') {
          req.response.statusCode = 503;
        } else {
          req.response.write(
            jsonEncode({
              'data': [
                {
                  'id': id,
                  'supported_endpoint_types': ['openai-response'],
                  'context_length': 33000,
                },
              ],
            }),
          );
        }
        await req.response.close();
      });
      final result = await ProviderModelCatalog.fetch(cfg);
      expect(result.failedGroups, ['sale']);
      expect(result.suggestions(cfg).length, 1);
      expect(
        result.entries.map((e) => e.route.upstream),
        unorderedEquals(['a', 'b']),
      );
      expect(
        ModelSpecResolver.instance.spec(cfg, 'alias').contextWindow,
        12345,
      );
      for (final id in ['a', 'b']) {
        expect(suggestedProtocol(cfg, id), ChatProtocol.responses);
        expect(
          cache.lookup(cfg.forProtocol(ChatProtocol.gemini), id)?.contextWindow,
          33000,
        );
      }
    },
  );

  test(
    'conflicting relay declarations stay local to the group across reload',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final cfg =
          _relay(
            id: 'conflict',
            url: 'http://127.0.0.1:${server.port}/v1',
          ).copyWith(
            providerType: ProviderKind.claude,
            models: const [],
            modelOverrides: const {},
          );
      var splitMode = false;
      var failed = false;
      server.listen((req) async {
        final sale = req.headers.value('x-api-key') == 'second';
        if (sale && failed) {
          req.response.statusCode = 503;
          await req.response.close();
          return;
        }
        req.response.write(
          jsonEncode({
            'data': [
              {
                'id': 'gemini-flash',
                'supported_endpoint_types': [sale ? 'openai' : 'gemini'],
              },
              if (splitMode && !sale) {'id': 'only-a'},
            ],
          }),
        );
        await req.response.close();
      });
      final result = await ProviderModelCatalog.fetch(cfg);
      expect(result.entries.length, 2);
      expect(suggestedProtocol(cfg, 'gemini-flash'), ChatProtocol.gemini);
      expect(suggestedProtocol(cfg, 'gemini-flash', groupId: 'sale'), isNull);
      final fresh = ModelListMetadataCache();
      await fresh.ensureLoaded();
      final restored = fresh.lookup(cfg, 'gemini-flash')!.endpoints;
      expect(restored.forGroup('').supports(ChatProtocol.gemini), isTrue);
      expect(restored.forGroup('sale').supports(ChatProtocol.gemini), isFalse);
      failed = true;
      await ProviderModelCatalog.fetch(cfg);
      expect(suggestedProtocol(cfg, 'gemini-flash', groupId: 'sale'), isNull);
      failed = false;
      splitMode = true;
      final mixed = cfg.copyWith(
        keyGroups: const [],
        apiKeys: [for (final key in cfg.apiKeys!) key.copyWith(groupId: '')],
      );
      late ProviderConfig split;
      final grouped = await ProviderModelCatalog.fetch(
        mixed,
        onSplit: (proposal) async {
          split = proposal.apply(mixed, ['second']);
          return split;
        },
      );
      expect(grouped.entries.length, 3);
      expect(suggestedProtocol(split, 'gemini-flash'), ChatProtocol.gemini);
      expect(
        suggestedProtocol(
          split,
          'gemini-flash',
          groupId: split.keyGroups.single.id,
        ),
        isNull,
      );
    },
  );

  test(
    'failed Google pagination cannot split keys or replace a complete list',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final cfg =
          _relay(
            id: 'paged',
            url: 'http://127.0.0.1:${server.port}/v1beta',
          ).copyWith(
            providerType: ProviderKind.google,
            models: const [],
            modelOverrides: const {},
          );
      server.listen((req) async {
        if (req.uri.queryParameters['pageToken'] != null) {
          req.response.statusCode = 503;
        } else {
          final missing = req.headers.value('x-goog-api-key') == 'second';
          req.response.write(
            jsonEncode({
              'models': [
                {'name': missing ? 'partial' : 'complete'},
              ],
              if (missing) 'nextPageToken': 'more',
            }),
          );
        }
        await req.response.close();
      });
      final result = await ProviderModelCatalog.fetch(cfg);
      expect(result.entries.map((e) => e.route.upstream), ['complete']);
      expect(result.failedGroups, ['sale']);
      expect(result.suggestions(cfg), isEmpty);
    },
  );

  test(
    'Kimi Formula search shares the chosen group credential with chat',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final cfg =
          _relay(
            id: 'kimi-relay',
            url: 'http://127.0.0.1:${server.port}/v1',
          ).copyWith(
            apiKeys: [
              ApiKeyConfig.create('wrong'),
              ApiKeyConfig.create('a', groupId: 'sale'),
              ApiKeyConfig.create('b', groupId: 'sale'),
            ],
            modelOverrides: const {
              'alias#2': {
                'keyGroupId': 'sale',
                'builtInTools': ['search'],
              },
            },
          );
      final requests = <String>[];
      server.listen((req) async {
        requests.add('${req.method} ${req.headers.value("authorization")}');
        await req.drain<void>();
        req.response.write(
          jsonEncode(
            req.method == 'GET'
                ? {'tools': []}
                : {
                    'choices': [
                      {
                        'message': {'role': 'assistant', 'content': 'ok'},
                        'finish_reason': 'stop',
                      },
                    ],
                  },
          ),
        );
        await req.response.close();
      });
      await ChatApiService.generateText(
        config: cfg,
        modelId: 'alias#2',
        prompt: 'test',
      );
      expect(requests, ['GET Bearer a', 'POST Bearer a']);
    },
  );

  test(
    'individual probes use each group’s own model and never penalize a key without a model',
    () async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await settings.loaded;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final cfg = _relay(id: 'probe', url: 'http://127.0.0.1:${server.port}/v1')
          .copyWith(
            keyGroups: const [
              ApiKeyGroup(id: 'sale', name: 'Economy'),
              ApiKeyGroup(id: 'empty', name: 'Empty'),
            ],
            apiKeys: [
              ApiKeyConfig.create('plain'),
              ApiKeyConfig.create('group', groupId: 'sale'),
              ApiKeyConfig.create('none', groupId: 'empty'),
            ],
          );
      await settings.setProviderConfig(cfg.id, cfg);
      final calls = <String>[];
      server.listen((request) async {
        calls.add(
          '${request.uri.path} ${request.headers.value("x-api-key") ?? request.headers.value("x-goog-api-key")}',
        );
        await request.drain<void>();
        request.response.write('{}');
        await request.response.close();
      });
      final skipped = await testKeysInGroups(
        settings,
        cfg.id,
        cfg.apiKeys!,
        'alias',
      );
      expect(calls, [
        '/v1/messages plain',
        '/v1beta/models/claude-sonnet:generateContent group',
      ]);
      expect(skipped.single.id, 'empty');
      final keys = settings.getProviderConfig(cfg.id).apiKeys!;
      expect(keys.map((k) => k.usage.totalRequests), [1, 1, 0]);
      expect(keys.every((k) => k.status == ApiKeyStatus.active), isTrue);
    },
  );

  test(
    'Vertex Claude alias uses Messages for both chat and connection tests',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final cfg =
          _relay(
            id: 'vertex-alias',
            url: 'http://127.0.0.1:${server.port}',
          ).copyWith(
            providerType: ProviderKind.google,
            vertexAI: true,
            location: 'global',
            projectId: 'project',
            modelOverrides: const {
              'alias#2': {
                'apiModelId': 'claude-sonnet-4-5',
                'keyGroupId': 'sale',
              },
            },
          );
      final calls = <Map>[];
      server.listen((req) async {
        calls.add(jsonDecode(await utf8.decoder.bind(req).join()) as Map);
        expect(req.headers.value('authorization'), 'Bearer second');
        expect(req.uri.path, endsWith('claude-sonnet-4-5:rawPredict'));
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'type': 'message',
            'role': 'assistant',
            'content': [
              {'type': 'text', 'text': 'ok'},
            ],
            'stop_reason': 'end_turn',
          }),
        );
        await req.response.close();
      });
      await ProviderManager.testConnection(cfg, 'alias#2');
      await ChatApiService.generateText(
        config: cfg,
        modelId: 'alias#2',
        prompt: 'test',
      );
      expect(calls, hasLength(2));
      for (final body in calls) {
        expect(body['anthropic_version'], 'vertex-2023-10-16');
        expect(body, contains('messages'));
        expect(body, isNot(contains('contents')));
      }
    },
  );

  for (final protocol in ChatProtocol.values) {
    test(
      'connection test and chat use $protocol path, auth, body and selected group',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final cfg =
            _relay(
              id: 'wire-${protocol.name}',
              url: 'http://127.0.0.1:${server.port}/relay/v1',
            ).copyWith(
              chatPath: '/my-chat',
              useResponseApi: protocol == ChatProtocol.openai,
              modelOverrides: {
                'alias#2': {
                  'apiModelId': 'upstream',
                  'keyGroupId': 'sale',
                  'apiProtocol': protocol.name,
                },
              },
            );
        final (path, header, key, field, reply) = switch (protocol) {
          ChatProtocol.openai => (
            '/relay/v1/my-chat',
            'authorization',
            'Bearer second',
            'messages',
            {
              'choices': [
                {
                  'message': {'role': 'assistant', 'content': 'ok'},
                  'finish_reason': 'stop',
                },
              ],
            },
          ),
          ChatProtocol.responses => (
            '/relay/v1/responses',
            'authorization',
            'Bearer second',
            'input',
            {
              'status': 'completed',
              'output': [
                {
                  'type': 'message',
                  'role': 'assistant',
                  'content': [
                    {'type': 'output_text', 'text': 'ok'},
                  ],
                },
              ],
            },
          ),
          ChatProtocol.anthropic => (
            '/relay/v1/messages',
            'x-api-key',
            'second',
            'messages',
            {
              'type': 'message',
              'role': 'assistant',
              'content': [
                {'type': 'text', 'text': 'ok'},
              ],
              'stop_reason': 'end_turn',
            },
          ),
          ChatProtocol.gemini => (
            '/relay/v1beta/models/upstream:generateContent',
            'x-goog-api-key',
            'second',
            'contents',
            {
              'candidates': [
                {
                  'content': {
                    'role': 'model',
                    'parts': [
                      {'text': 'ok'},
                    ],
                  },
                  'finishReason': 'STOP',
                },
              ],
            },
          ),
        };
        var requests = 0;
        server.listen((req) async {
          requests++;
          expect(req.uri.path, path);
          expect(req.headers.value(header), key);
          final body = jsonDecode(await utf8.decoder.bind(req).join());
          expect(body, contains(field));
          if (protocol != ChatProtocol.gemini) {
            expect(body['model'], 'upstream');
          }
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(reply));
          await req.response.close();
        });
        await ProviderManager.testConnection(cfg, 'alias#2');
        final answer = await ChatApiService.generateText(
          config: cfg,
          modelId: 'alias#2',
          prompt: 'Test',
        );
        expect(answer, 'ok');
        expect(requests, 2);
      },
    );
  }
}
