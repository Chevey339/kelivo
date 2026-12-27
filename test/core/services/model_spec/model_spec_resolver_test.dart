import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/models/context_price_tier.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/reasoning/reasoning_dialects.dart';
import 'package:Kelivo/core/services/model_catalog/catalog_entry.dart';
import 'package:Kelivo/core/services/model_catalog/model_catalog_service.dart';
import 'package:Kelivo/core/services/model_spec/model_list_metadata_cache.dart';
import 'package:Kelivo/core/services/model_spec/model_spec_resolver.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late ModelCatalogService catalog;
  late ModelSpecResolver resolver;
  late ModelListMetadataCache modelLists;

  setUp(() async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('model_spec_resolver_');
    catalog = ModelCatalogService(
      loadBundledJson: () async => '{}',
      cacheDirectory: () async => tempDir,
      clientFactory: () => MockClient((_) async => http.Response('{}', 500)),
      prefs: SharedPreferences.getInstance,
    )..debugSetData(_catalogData());
    modelLists = ModelListMetadataCache();
    resolver = ModelSpecResolver(catalog: catalog, modelLists: modelLists);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('ModelSpecResolver', () {
    test(
      'Kimi per-model protocol and alias use the same window route as dispatch',
      () {
        final raw = ProviderConfig(
          id: 'k',
          name: 'Kimi',
          apiKey: '',
          baseUrl: 'https://gateway.test',
          enabled: true,
          providerType: ProviderKind.openai,
          oauthProvider: OAuthProvider.kimi,
          modelOverrides: const {
            'alias': {
              'apiProtocol': 'anthropic',
              'apiModelId': 'kimi-for-coding',
            },
          },
        );
        final route = raw.contextWindowRoute('alias');
        expect(
          raw.forModelProtocol('alias').contextWindowRoute('alias'),
          route,
        );
        final learned = raw.copyWith(learnedContextWindows: {route: 8192});
        expect(resolver.spec(learned, 'alias').contextWindow, 8192);
      },
    );
    test(
      'per-route verified window precedes fallback and follows manual overrides',
      () {
        final base = ProviderConfig(
          id: 'gateway',
          name: 'Example',
          baseUrl: 'https://gateway.test/v1',
          enabled: true,
          apiKey: 'test',
          models: const ['private-model'],
          defaultContextWindow: 200000,
        );
        expect(resolver.spec(base, 'private-model').contextWindow, 200000);
        final learned = base.copyWith(
          learnedContextWindows: {
            base.contextWindowRoute('private-model'): 131072,
          },
        );
        expect(
          resolver
              .spec(ProviderConfig.fromJson(learned.toJson()), 'private-model')
              .contextWindow,
          131072,
        );
        expect(
          resolver
              .spec(
                learned.copyWith(
                  modelOverrides: {
                    'private-model': {'contextWindow': 90000},
                  },
                ),
                'private-model',
              )
              .contextWindow,
          90000,
        );
        expect(
          resolver
              .spec(
                learned.copyWith(baseUrl: 'https://other.test'),
                'private-model',
              )
              .contextWindow,
          200000,
        );
      },
    );
    test(
      'decision-only models and models with a chat endpoint stay distinct',
      () async {
        final cfg = _cfg(
          id: 'relay',
          kind: ProviderKind.openai,
          baseUrl: 'https://tokendance.space/gateway/v1',
        );
        await (await resolver.startModelListRefresh(cfg))(const [
          (
            id: 'bocha-jev-v1',
            json: {
              'supported_protocols': ['typesafe:systemone'],
            },
          ),
          (
            id: 'hybrid',
            json: {
              'supported_protocols': ['typesafe:systemone', 'openai:responses'],
            },
          ),
          (
            id: 'typesafe/jev-router',
            json: {
              'output_modalities': ['text'],
            },
          ),
        ]);
        final decision = resolver.spec(cfg, 'bocha-jev-v1');
        expect(decision.type, ModelType.decision);
        expect(decision.output, isEmpty);
        expect(decision.abilities, isEmpty);
        expect(resolver.spec(cfg, 'hybrid').type, ModelType.chat);
        expect(resolver.spec(cfg, 'typesafe/jev-router').type, ModelType.chat);
        final edited = cfg.copyWith(
          modelOverrides: {
            'bocha-jev-v1': {'type': 'chat'},
          },
        );
        expect(resolver.spec(edited, 'bocha-jev-v1').type, ModelType.chat);
      },
    );

    test('a model no provider catalog prices takes its list price', () {
      CatalogModel priced(String id, double input, {String? canonical}) =>
          CatalogModel(
            id: id,
            name: id,
            canonical: canonical,
            costInput: input,
            costOutput: input * 4,
            costCacheRead: input / 10,
            costTiers: [
              ContextPriceTier(
                threshold: 100000,
                input: input * 2,
                output: input * 8,
              ),
            ],
          );
      catalog.debugSetData(
        ModelCatalogData(
          schemaVersion: kModelCatalogSchemaVersion,
          generatedAt: DateTime.utc(2026, 1, 1),
          providers: {
            'deepseek': CatalogProvider(
              id: 'deepseek',
              name: 'DeepSeek',
              api: 'https://api.deepseek.com',
              models: {
                'deepseek-flash': priced(
                  'deepseek-flash',
                  0.15,
                  canonical: 'deepseek/deepseek-v4.1-flash-1017',
                ),
              },
            ),
            'reseller': CatalogProvider(
              id: 'reseller',
              name: 'Reseller',
              api: 'https://api.reseller.example/v1',
              models: {
                'deepseek-v4.1-flash-1017': priced(
                  'deepseek-v4.1-flash-1017',
                  0.3,
                ),
              },
            ),
          },
        ),
      );

      for (final baseUrl in [
        'https://proxy.example.com/v1',
        'https://api.deepseek.com',
      ]) {
        final resolved = resolver.resolve(
          _cfg(id: 'p', kind: ProviderKind.openai, baseUrl: baseUrl),
          'deepseek-v4.1-flash-1017',
        );
        expect(resolved.spec.pricing?.input, 0.15, reason: baseUrl);
        expect(resolved.spec.pricing?.output, 0.6, reason: baseUrl);
        expect(resolved.spec.pricing?.cacheRead, 0.015, reason: baseUrl);
        expect(
          resolved.spec.pricing!.tiers.single.threshold,
          100000,
          reason: baseUrl,
        );
        expect(resolved.spec.pricing!.tiers.single.input, 0.3, reason: baseUrl);
        expect(resolved.sources[ModelSpecField.pricing], SpecSource.catalog);
      }

      final reseller = _cfg(
        id: 'reseller',
        kind: ProviderKind.openai,
        baseUrl: 'https://api.reseller.example/v1',
      );
      expect(
        resolver
            .resolve(reseller, 'deepseek-v4.1-flash-1017')
            .spec
            .pricing
            ?.input,
        0.3,
      );
      expect(resolver.resolve(reseller, 'unknown-model').spec.pricing, isNull);
    });

    test(
      'list metadata, window hints and model edits resolve by field',
      () async {
        const id = 'gemini-3.8-flash[1m]';
        final cfg = _cfg(
          id: 'relay',
          kind: ProviderKind.openai,
          baseUrl: 'https://proxy.example.com',
        );
        final tagged = resolver.resolve(cfg, '[times] gemini-3.8-flash');
        expect(tagged.spec.contextWindow, 200000);
        expect(
          tagged.sources[ModelSpecField.contextWindow],
          SpecSource.catalog,
        );
        expect(tagged.spec.pricing, isNull);

        var resolved = resolver.resolve(cfg, id);
        expect(resolved.spec.contextWindow, 1000000);
        expect(
          resolved.sources[ModelSpecField.contextWindow],
          SpecSource.vendor,
        );
        expect(resolved.spec.maxOutput, 65536);
        expect(resolved.sources[ModelSpecField.maxOutput], SpecSource.catalog);
        expect(
          resolved.spec.abilities,
          containsAll([ModelAbility.tool, ModelAbility.reasoning]),
        );

        await (await modelLists.startRefresh(cfg))([
          (
            id: id,
            json: {
              'context_length': 262144,
              'cost': {'input': 0.75},
            },
          ),
          (id: '[times] gemini-3.8-flash', json: {'context_length': 262144}),
        ]);
        expect(
          resolver.spec(cfg, '[times] gemini-3.8-flash').contextWindow,
          262144,
        );
        resolved = resolver.resolve(cfg, id);
        expect(resolved.spec.contextWindow, 262144);
        expect(resolved.spec.maxOutput, 65536);
        expect(resolved.spec.pricing, const ModelPricing(input: 0.75));
        expect(resolved.sources[ModelSpecField.pricing], SpecSource.vendor);

        final edited = cfg.copyWith(
          modelOverrides: {
            id: {
              'contextWindow': 128000,
              'pricing': {'output': 3.5, 'currency': 'CNY'},
            },
          },
        );
        final override = resolver.resolve(edited, id);
        expect(override.spec.contextWindow, 128000);
        expect(override.spec.maxOutput, 65536);
        expect(
          override.spec.pricing,
          const ModelPricing(output: 3.5, currency: 'CNY'),
        );
        expect(
          override.sources[ModelSpecField.contextWindow],
          SpecSource.override,
        );
        expect(override.sources[ModelSpecField.pricing], SpecSource.override);
        expect(resolver.spec(cfg, id).contextWindow, 262144);
        expect(cfg.modelOverrides, isEmpty);

        await (await modelLists.startRefresh(cfg))([
          (id: id, json: {'context_length': 0, 'context_window': 'abc'}),
        ]);
        expect(resolver.spec(cfg, id).contextWindow, 1000000);
        expect(
          resolver.spec(cfg, '[times] gemini-3.8-flash').contextWindow,
          200000,
        );
        final unknown = resolver.resolve(cfg, 'unlisted[1m]');
        expect(unknown.spec.contextWindow, isNull);
        expect(
          unknown.sources[ModelSpecField.contextWindow],
          SpecSource.fallback,
        );
      },
    );

    test(
      'reads metadata for the upstream ID before falling back per field',
      () async {
        const key = 'local-alias';
        const upstream = 'relay/Gemini-3.8-Flash[1m]';
        final cfg = _cfg(
          id: 'proxy',
          kind: ProviderKind.openai,
          baseUrl: 'https://proxy.example.com',
          overrides: {
            key: {'apiModelId': upstream},
          },
        );
        await (await modelLists.startRefresh(cfg))([
          (id: upstream, json: {'context_window': 320000}),
          (id: key, json: {'context_window': 96000, 'max_output': 20480}),
        ]);
        final resolved = resolver.resolve(cfg, key);
        expect(resolved.spec.contextWindow, 320000);
        expect(resolved.spec.maxOutput, 20480);
        expect(resolved.sources[ModelSpecField.maxOutput], SpecSource.vendor);
        expect(resolved.catalog?.model.id, 'gemini-3.8-flash');
        expect(resolver.spec(cfg, 'gemini-3.8-flash').contextWindow, 200000);
      },
    );

    test('borrowed catalog limits and capabilities carry no prices', () {
      final cfg = _cfg(
        id: 'proxy',
        kind: ProviderKind.openai,
        baseUrl: 'https://proxy.example.com',
      );
      final bare = resolver.spec(cfg, 'GLM-5.3-Flash');
      final prefixed = resolver.resolve(cfg, 'loomy/GLM-5.3-Flash');
      expect(prefixed.spec.contextWindow, 1000000);
      expect(prefixed.spec.contextWindow, bare.contextWindow);
      expect(prefixed.spec.maxOutput, 131072);
      expect(prefixed.spec.maxOutput, bare.maxOutput);
      expect(prefixed.spec.input, bare.input);
      expect(prefixed.spec.abilities, bare.abilities);
      expect(prefixed.spec.reasoning, bare.reasoning);
      expect(prefixed.spec.pricing, isNull);
      expect(
        prefixed.sources[ModelSpecField.contextWindow],
        SpecSource.catalog,
      );

      final openrouter = cfg.copyWith(baseUrl: 'https://openrouter.ai/api/v1');
      final local = resolver.resolve(openrouter, 'z-ai/glm-5.3-flash');
      expect(local.spec.contextWindow, 180000);
      expect(local.spec.pricing, const ModelPricing(input: 1.2, output: 2.5));
      expect(local.sources[ModelSpecField.pricing], SpecSource.catalog);

      final mapped = resolver.resolve(cfg, 'z-ai/glm-5.3-flash');
      expect(mapped.catalog?.provider.id, 'zai');
      expect(mapped.spec.pricing, const ModelPricing(input: 0.5));
    });

    test(
      'default inputs respect transport while explicit overrides remain editable',
      () {
        final config = _cfg(
          id: 'proxy',
          kind: ProviderKind.openai,
          baseUrl: 'https://proxy.example.com',
        );
        expect(
          resolver.spec(config, 'gemini-3-flash-preview').input,
          containsAll([Modality.audio, Modality.video, Modality.pdf]),
        );
        final responses = config.copyWith(useResponseApi: true);
        expect(resolver.spec(responses, 'gemini-3-flash-preview').input, [
          Modality.text,
          Modality.image,
          Modality.pdf,
        ]);
        final claude = config.copyWith(providerType: ProviderKind.claude);
        expect(resolver.spec(claude, 'gemini-3-flash-preview').input, [
          Modality.text,
          Modality.image,
          Modality.pdf,
        ]);
        final overridden = responses.copyWith(
          modelOverrides: {
            'gemini-3-flash-preview': {
              'input': ['text', 'audio'],
            },
          },
        );
        expect(resolver.spec(overridden, 'gemini-3-flash-preview').input, [
          Modality.text,
          Modality.audio,
        ]);
      },
    );

    group('GPT-5 reasoning', () {
      const ids = ['gpt-5', 'gpt-5-mini', 'gpt-5-nano'];
      const defaultLevels = [
        ReasoningLevel.minimal,
        ReasoningLevel.low,
        ReasoningLevel.medium,
        ReasoningLevel.high,
      ];

      void expectReasoning(
        ResolvedModelSpec resolved, {
        List<ReasoningLevel> levels = defaultLevels,
        SpecSource source = SpecSource.guess,
      }) {
        final spec = resolved.spec;
        expect(spec.supportsReasoning, isTrue, reason: spec.id);
        expect(spec.reasoning.levels, levels, reason: spec.id);
        expect(spec.reasoning.canDisable, isFalse, reason: spec.id);
        expect(resolved.sources[ModelSpecField.reasoningLevels], source);
        expect(resolved.sources[ModelSpecField.reasoningCanDisable], source);
        expect(
          applyReasoning(
            <String, dynamic>{},
            spec,
            ReasoningRequest.off,
            transport: ReasoningTransport.chatCompletions,
          ),
          {'reasoning_effort': levels.first.name},
          reason: spec.id,
        );
        expect(
          applyReasoning(
            <String, dynamic>{},
            spec,
            ReasoningRequest.off,
            transport: ReasoningTransport.responses,
          ),
          {
            'reasoning': {'effort': levels.first.name, 'summary': 'auto'},
          },
          reason: spec.id,
        );
      }

      test('uses minimal before the catalog loads', () async {
        final pendingCatalog = ModelCatalogService(
          loadBundledJson: () async => jsonEncode(_catalogData().toJson()),
          cacheDirectory: () async => tempDir,
          prefs: SharedPreferences.getInstance,
        );
        final pendingResolver = ModelSpecResolver(catalog: pendingCatalog);
        try {
          for (final id in ids) {
            final resolved = pendingResolver.resolve(_openai(), id);
            expect(resolved.catalog, isNull);
            expectReasoning(resolved);
          }
          expect(pendingCatalog.isLoaded, isFalse);
        } finally {
          await pendingCatalog.ensureLoaded();
          pendingCatalog.dispose();
        }
      });

      test('uses minimal when the catalog has no matching model', () {
        for (final id in ids) {
          final resolved = resolver.resolve(_openai(), id);
          expect(resolved.catalog, isNull);
          expectReasoning(resolved);
        }
      });

      for (final hasEffortOptions in [false, true]) {
        test(
          hasEffortOptions
              ? 'provider effort options take precedence over defaults'
              : 'uses minimal when the provider entry has no effort options',
          () {
            catalog.debugSetData(
              ModelCatalogData(
                schemaVersion: kModelCatalogSchemaVersion,
                generatedAt: DateTime.utc(2026, 9, 15),
                providers: {
                  'abacus': _provider(
                    'abacus',
                    api: 'https://routellm.abacus.ai/v1',
                    models: [
                      for (final id in ids)
                        _model(
                          id,
                          reasoning: true,
                          reasoningOptions: hasEffortOptions
                              ? const [
                                  CatalogReasoningOption(
                                    type: 'effort',
                                    values: ['low', 'high'],
                                  ),
                                ]
                              : const [],
                        ),
                    ],
                  ),
                },
              ),
            );
            final cfg = _cfg(
              id: 'abacus',
              kind: ProviderKind.openai,
              baseUrl: 'https://routellm.abacus.ai/v1',
            );
            for (final id in ids) {
              final resolved = resolver.resolve(cfg, id);
              expect(resolved.catalog?.provider.id, 'abacus');
              expect(resolved.catalog?.kind, CatalogMatchKind.providerExact);
              expectReasoning(
                resolved,
                levels: hasEffortOptions
                    ? const [ReasoningLevel.low, ReasoningLevel.high]
                    : defaultLevels,
                source: hasEffortOptions
                    ? SpecSource.catalog
                    : SpecSource.guess,
              );
            }
          },
        );
      }
    });

    test('catalog beats guesser for gpt-5.1 levels and limits', () {
      final resolved = resolver.resolve(_openai(), 'gpt-5.1');
      final spec = resolved.spec;

      expect(spec.type, ModelType.chat);
      expect(resolved.sources[ModelSpecField.type], SpecSource.catalog);
      expect(spec.abilities, contains(ModelAbility.tool));
      expect(spec.abilities, contains(ModelAbility.reasoning));
      expect(resolved.sources[ModelSpecField.abilities], SpecSource.catalog);
      expect(spec.reasoning.levels, [
        ReasoningLevel.low,
        ReasoningLevel.medium,
        ReasoningLevel.high,
      ]);
      expect(
        resolved.sources[ModelSpecField.reasoningLevels],
        SpecSource.catalog,
      );
      expect(spec.reasoning.canDisable, isTrue);
      expect(
        resolved.sources[ModelSpecField.reasoningCanDisable],
        SpecSource.catalog,
      );
      expect(spec.contextWindow, 400000);
      expect(
        resolved.sources[ModelSpecField.contextWindow],
        SpecSource.catalog,
      );
      expect(spec.maxOutput, 128000);
      expect(resolved.sources[ModelSpecField.maxOutput], SpecSource.catalog);
      expect(spec.pricing?.input, 1.25);
      expect(spec.pricing?.output, 10);
      expect(spec.pricing?.currency, 'USD');
      expect(resolved.sources[ModelSpecField.pricing], SpecSource.catalog);
      expect(spec.sampling, SamplingPolicy.always);
    });

    test('gpt-image-1 is an image model from catalog output', () {
      final resolved = resolver.resolve(_openai(), 'gpt-image-1');
      expect(resolved.spec.type, ModelType.image);
      expect(resolved.sources[ModelSpecField.type], SpecSource.catalog);
      expect(resolved.spec.output, contains(Modality.image));
    });

    test('override beats catalog input on claude', () {
      final ov = <String, dynamic>{
        'claude-sonnet-4.6': <String, dynamic>{
          'input': <String>['text'],
        },
      };
      final cfg = _anthropic(overrides: ov);
      final resolved = resolver.resolve(cfg, 'claude-sonnet-4.6');

      expect(resolved.spec.input, [Modality.text]);
      expect(resolved.sources[ModelSpecField.input], SpecSource.override);
      expect(resolved.base.input, contains(Modality.pdf));
      expect(resolved.base.input, contains(Modality.image));
      expect(resolved.sources[ModelSpecField.abilities], SpecSource.catalog);
    });

    test('catalog supplies claude pdf input and effort levels', () {
      final resolved = resolver.resolve(_anthropic(), 'claude-sonnet-4.6');
      expect(resolved.spec.input, contains(Modality.pdf));
      expect(resolved.sources[ModelSpecField.input], SpecSource.catalog);
      expect(resolved.spec.reasoning.levels, [
        ReasoningLevel.low,
        ReasoningLevel.medium,
        ReasoningLevel.high,
        ReasoningLevel.max,
      ]);
      expect(
        resolved.sources[ModelSpecField.reasoningLevels],
        SpecSource.catalog,
      );
      expect(resolved.spec.reasoning.canDisable, isTrue);
      expect(resolved.spec.pricing?.cacheWrite, 3.75);
    });

    test(
      'Claude 5.5 catalog capabilities retain native thinking request rules',
      () {
        const models = [
          'claude-opus-5-5',
          'claude-sonnet-5-5',
          'claude-haiku-5-5',
        ];
        catalog.debugSetData(
          ModelCatalogData(
            schemaVersion: kModelCatalogSchemaVersion,
            generatedAt: DateTime.utc(2026, 10, 26),
            providers: {
              'anthropic': _provider(
                'anthropic',
                models: [
                  for (final id in models)
                    _model(
                      id,
                      reasoning: true,
                      temperature: false,
                      contextLimit: 1000000,
                      outputLimit: 128000,
                      reasoningOptions: [
                        if (id == 'claude-haiku-5-5')
                          const CatalogReasoningOption(type: 'toggle'),
                        const CatalogReasoningOption(
                          type: 'effort',
                          values: ['low', 'medium', 'high', 'xhigh', 'max'],
                        ),
                      ],
                    ),
                ],
              ),
            },
          ),
        );
        final expectedOff = {
          'claude-opus-5-5': {
            'thinking': {'type': 'adaptive', 'display': 'summarized'},
            'output_config': {'effort': 'low'},
          },
          'claude-sonnet-5-5': {
            'thinking': {'type': 'between_tools'},
          },
          'claude-haiku-5-5': {
            'thinking': {'type': 'disabled'},
          },
        };
        for (final id in models) {
          final resolved = resolver.resolve(_anthropic(), id);
          expect(resolved.catalog, isNotNull, reason: id);
          expect(
            resolved.sources[ModelSpecField.abilities],
            SpecSource.catalog,
          );
          expect(
            resolved.sources[ModelSpecField.reasoningLevels],
            SpecSource.catalog,
          );
          expect(
            resolved.sources[ModelSpecField.maxOutput],
            SpecSource.catalog,
          );
          expect(
            resolved.sources[ModelSpecField.reasoningDialect],
            SpecSource.guess,
          );
          expect(resolved.spec.sampling, SamplingPolicy.never);
          expect(
            applyReasoning(
              {},
              resolved.spec,
              ReasoningRequest.off,
              transport: ReasoningTransport.anthropicMessages,
            ),
            expectedOff[id],
            reason: id,
          );
          expect(
            applyReasoning(
              {},
              resolved.spec,
              const ReasoningRequest(ReasoningLevel.medium),
              transport: ReasoningTransport.anthropicMessages,
            ),
            {
              'thinking': {'type': 'adaptive', 'display': 'summarized'},
              'output_config': {'effort': 'medium'},
            },
            reason: id,
          );
        }
      },
    );

    test('guesser is used when the host has no catalog match', () {
      final cfg = _cfg(
        id: 'proxy',
        kind: ProviderKind.openai,
        baseUrl: 'https://proxy.example.com',
      );
      final resolved = resolver.resolve(cfg, 'gpt-5.6-sol');
      expect(resolved.catalog, isNull);
      expect(resolved.sources[ModelSpecField.type], SpecSource.guess);
      expect(resolved.sources[ModelSpecField.abilities], SpecSource.guess);
      expect(resolved.spec.abilities, contains(ModelAbility.reasoning));
      expect(resolved.spec.reasoning.levels, [
        ReasoningLevel.low,
        ReasoningLevel.medium,
        ReasoningLevel.high,
        ReasoningLevel.xhigh,
        ReasoningLevel.max,
      ]);
      expect(
        resolved.sources[ModelSpecField.reasoningLevels],
        SpecSource.guess,
      );
    });

    test('gemini-2.5-pro budgets come from catalog max', () {
      final resolved = resolver.resolve(_google(), 'gemini-2.5-pro');
      final budgets = resolved.spec.reasoning.budgets;
      expect(
        resolved.spec.reasoning.dialect,
        ReasoningDialect.geminiThinkingBudget,
      );
      expect(
        resolved.sources[ModelSpecField.reasoningBudgets],
        SpecSource.catalog,
      );
      expect(budgets[ReasoningLevel.low], greaterThanOrEqualTo(1024));
      expect(budgets[ReasoningLevel.max], 32768);
      for (final entry in budgets.entries) {
        final value = entry.value;
        final multipleOf256 = value % 256 == 0;
        final clamped = value == 32768;
        expect(multipleOf256 || clamped, isTrue, reason: '${entry.key}=$value');
      }
    });

    test(
      'anthropicBudget dialect without catalog max uses the fixed table',
      () {
        final resolved = resolver.resolve(_anthropic(), 'claude-3-5-sonnet');
        expect(
          resolved.spec.reasoning.dialect,
          ReasoningDialect.anthropicBudget,
        );
        expect(
          resolved.sources[ModelSpecField.reasoningBudgets],
          SpecSource.fallback,
        );
        expect(resolved.spec.reasoning.budgets, {
          ReasoningLevel.low: 1024,
          ReasoningLevel.medium: 4096,
          ReasoningLevel.high: 8192,
        });
      },
    );

    test('canDisable is true via toggle and false for effort-only ladders', () {
      final deepseek = resolver.resolve(_deepseek(), 'deepseek-v4-pro');
      expect(deepseek.spec.reasoning.canDisable, isTrue);
      expect(
        deepseek.sources[ModelSpecField.reasoningCanDisable],
        SpecSource.catalog,
      );

      final o3 = resolver.resolve(_openai(), 'o3');
      expect(o3.spec.reasoning.canDisable, isFalse);
      expect(
        o3.sources[ModelSpecField.reasoningCanDisable],
        SpecSource.catalog,
      );
    });

    test('sampling never comes from catalog temperature false', () {
      final resolved = resolver.resolve(_deepseek(), 'deepseek-v4-pro');
      expect(resolved.spec.sampling, SamplingPolicy.never);
      expect(resolved.sources[ModelSpecField.sampling], SpecSource.catalog);
    });

    test('replay comes from catalog interleavedField', () {
      final resolved = resolver.resolve(_anthropic(), 'claude-sonnet-4.6');
      expect(resolved.spec.reasoning.replay, ReasoningReplayPolicy.all);
      expect(
        resolved.spec.reasoning.replayField,
        ReasoningReplayField.reasoningContent,
      );
      expect(
        resolved.sources[ModelSpecField.reasoningReplay],
        SpecSource.catalog,
      );
    });

    test('deepseek host dialect is vendor; guesser replay beats catalog', () {
      final resolved = resolver.resolve(_deepseek(), 'deepseek-v4-pro');
      expect(resolved.spec.reasoning.dialect, ReasoningDialect.thinkingType);
      expect(
        resolved.sources[ModelSpecField.reasoningDialect],
        SpecSource.vendor,
      );
      expect(resolved.spec.reasoning.replay, ReasoningReplayPolicy.all);
      expect(
        resolved.spec.reasoning.replayField,
        ReasoningReplayField.reasoningContent,
      );
      expect(
        resolved.sources[ModelSpecField.reasoningReplay],
        SpecSource.guess,
      );
    });

    test('supported replay defaults to all and explicit overrides win', () {
      for (final target in [
        (config: _deepseek(), model: 'deepseek-v4-pro'),
        (config: _openai(), model: 'kimi-k2.6'),
        (config: _openai(), model: 'glm-5.2'),
        (config: _anthropic(), model: 'claude-sonnet-4.6'),
        (config: _openai().copyWith(useResponseApi: true), model: 'gpt-5.1'),
        (
          config: _openai().copyWith(oauthProvider: OAuthProvider.chatgpt),
          model: 'gpt-5.1',
        ),
      ]) {
        for (final policy in [
          ReasoningReplayPolicy.none,
          ReasoningReplayPolicy.toolTurns,
        ]) {
          final config = target.config.copyWith(
            modelOverrides: {
              target.model: {
                'reasoning': {'replay': policy.name},
              },
            },
          );
          final resolved = resolver.resolve(config, target.model);
          expect(resolved.spec.reasoning.replay, policy);
          expect(resolved.base.reasoning.replay, ReasoningReplayPolicy.all);
          expect(
            resolved.sources[ModelSpecField.reasoningReplay],
            SpecSource.override,
          );
        }
      }
      // Chat Completions GPT does not accept the third-party reasoning field.
      expect(
        resolver.spec(_openai(), 'gpt-5.1').reasoning.replay,
        ReasoningReplayPolicy.none,
      );
    });

    test(
      'Kimi OAuth protocol is resolved per model without changing saved config',
      () {
        final config = _openai().copyWith(
          oauthProvider: OAuthProvider.kimi,
          modelOverrides: {
            'kimi-for-coding': {'apiProtocol': 'anthropic'},
            'kimi-k2.5': {'apiProtocol': 'openai'},
          },
        );
        expect(
          resolver.spec(config, 'kimi-for-coding').reasoning.dialect,
          ReasoningDialect.anthropicBudget,
        );
        expect(config.providerType, ProviderKind.openai);
        expect(config.forModelProtocol('kimi-k2.5'), same(config));
        expect(config.forModelProtocol('unknown'), same(config));
        final ordinary = _openai().copyWith(
          modelOverrides: config.modelOverrides,
        );
        expect(
          ordinary.forModelProtocol('kimi-for-coding').kind,
          ProviderKind.claude,
        );
        expect(ordinary.forModelProtocol('unknown'), same(ordinary));
      },
    );

    test('sparse reasoning override leaves catalog levels intact', () {
      final ov = <String, dynamic>{
        'claude-sonnet-4.6': <String, dynamic>{
          'reasoning': <String, dynamic>{'replay': 'all'},
        },
      };
      final resolved = resolver.resolve(
        _anthropic(overrides: ov),
        'claude-sonnet-4.6',
      );
      expect(resolved.spec.reasoning.replay, ReasoningReplayPolicy.all);
      expect(
        resolved.sources[ModelSpecField.reasoningReplay],
        SpecSource.override,
      );
      expect(resolved.spec.reasoning.levels, [
        ReasoningLevel.low,
        ReasoningLevel.medium,
        ReasoningLevel.high,
        ReasoningLevel.max,
      ]);
      expect(
        resolved.sources[ModelSpecField.reasoningLevels],
        SpecSource.catalog,
      );
      expect(resolved.base.reasoning.replay, ReasoningReplayPolicy.all);
    });

    test('base has no override while spec does', () {
      final ov = <String, dynamic>{
        'gpt-5.1': <String, dynamic>{
          'name': 'My GPT',
          'input': <String>['text'],
        },
      };
      final resolved = resolver.resolve(
        _openai(overrides: ov),
        'gpt-5.1',
        displayName: 'GPT-5.1',
      );
      expect(resolved.spec.displayName, 'My GPT');
      expect(resolved.base.displayName, 'GPT-5.1');
      expect(resolved.spec.input, [Modality.text]);
      expect(resolved.base.input, isNot([Modality.text]));
      expect(resolved.override.displayName, 'My GPT');
    });

    test(
      'memo returns the same instance until catalog or override changes',
      () {
        final overrides = <String, dynamic>{};
        final cfg = _openai(overrides: overrides);
        final first = resolver.resolve(cfg, 'gpt-5.1');
        final second = resolver.resolve(cfg, 'gpt-5.1');
        expect(identical(first, second), isTrue);

        catalog.debugSetData(_catalogData());
        final afterCatalog = resolver.resolve(cfg, 'gpt-5.1');
        expect(identical(first, afterCatalog), isFalse);

        final newOverrides = <String, dynamic>{
          'gpt-5.1': <String, dynamic>{
            'input': <String>['text'],
          },
        };
        final afterOverride = resolver.resolve(
          cfg.copyWith(modelOverrides: newOverrides),
          'gpt-5.1',
        );
        expect(identical(afterCatalog, afterOverride), isFalse);
        expect(
          afterOverride.sources[ModelSpecField.input],
          SpecSource.override,
        );
      },
    );

    test('Helium sends thinking levels in the selected API format', () {
      const request = ReasoningRequest(ReasoningLevel.xhigh);
      final compatible = _openai().copyWith(
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai/',
      );
      expect(
        applyReasoning(
          {},
          resolver.spec(compatible, 'gemini-helium'),
          request,
          transport: ReasoningTransport.chatCompletions,
        ),
        {'reasoning_effort': 'xhigh'},
      );
      final router = _openai().copyWith(
        baseUrl: 'https://openrouter.ai/api/v1',
      );
      expect(
        resolver.spec(router, 'google/gemini-helium').reasoning.dialect,
        ReasoningDialect.openrouterReasoning,
      );
    });

    test('catalog and native Helium requests agree on tagged IDs', () {
      for (final id in ['[times] gemini-helium', 'gemini-helium[1m]']) {
        final resolved = resolver.resolve(_google(), id);
        expect(resolved.catalog?.model.id, 'gemini-helium');
        expect(
          resolved.spec.reasoning.dialect,
          ReasoningDialect.geminiThinkingLevel,
        );
        expect(resolved.spec.reasoning.defaultLevel, ReasoningLevel.high);
      }
    });

    test(
      'gemini-3-pro-preview keeps guesser levels when options are empty',
      () {
        final resolved = resolver.resolve(_google(), 'gemini-3-pro-preview');
        expect(
          resolved.spec.reasoning.dialect,
          ReasoningDialect.geminiThinkingLevel,
        );
        expect(resolved.spec.reasoning.levels, [
          ReasoningLevel.low,
          ReasoningLevel.high,
        ]);
        expect(
          resolved.sources[ModelSpecField.reasoningLevels],
          SpecSource.guess,
        );
        expect(resolved.spec.reasoning.canDisable, isFalse);
      },
    );

    test(
      'guessed toggle-only models keep empty levels; unknown ids get the effort ladder',
      () {
        final cfg = _cfg(
          id: 'Moonshot',
          kind: ProviderKind.openai,
          baseUrl: 'https://api.moonshot.cn/v1',
        );

        final kimi = resolver.resolve(cfg, 'kimi-k2.6');
        expect(kimi.catalog, isNull);
        expect(kimi.spec.reasoning.levels, isEmpty);
        expect(kimi.sources[ModelSpecField.reasoningLevels], SpecSource.guess);
        expect(kimi.spec.reasoning.dialect, ReasoningDialect.kimiThinking);

        final unknown = resolver.resolve(cfg, 'stealth/ox-alpha');
        expect(unknown.catalog, isNull);
        expect(unknown.spec.reasoning.levels, [
          ReasoningLevel.low,
          ReasoningLevel.medium,
          ReasoningLevel.high,
        ]);
        expect(
          unknown.sources[ModelSpecField.reasoningLevels],
          SpecSource.fallback,
        );
      },
    );

    test('unknown chat models get the provider-default reasoning spec', () {
      const id = 'stealth/ox-alpha';

      final openai = resolver.resolve(_openai(), id);
      expect(openai.spec.abilities, isNot(contains(ModelAbility.reasoning)));
      expect(
        openai.spec.reasoning.dialect,
        ReasoningDialect.openaiReasoningEffort,
      );
      expect(
        openai.sources[ModelSpecField.reasoningDialect],
        SpecSource.vendor,
      );
      expect(openai.spec.reasoning.levels, [
        ReasoningLevel.low,
        ReasoningLevel.medium,
        ReasoningLevel.high,
      ]);
      expect(
        openai.sources[ModelSpecField.reasoningLevels],
        SpecSource.fallback,
      );
      expect(openai.spec.reasoning.canDisable, isTrue);
      expect(
        openai.sources[ModelSpecField.reasoningCanDisable],
        SpecSource.fallback,
      );
      expect(openai.spec.reasoning.defaultLevel, ReasoningLevel.auto);
      expect(
        openai.sources[ModelSpecField.reasoningDefaultLevel],
        SpecSource.fallback,
      );

      final claude = resolver.resolve(_anthropic(), id);
      expect(claude.spec.reasoning.dialect, ReasoningDialect.anthropicBudget);
      expect(
        claude.sources[ModelSpecField.reasoningDialect],
        SpecSource.vendor,
      );
      expect(claude.spec.reasoning.levels, [
        ReasoningLevel.low,
        ReasoningLevel.medium,
        ReasoningLevel.high,
        ReasoningLevel.xhigh,
        ReasoningLevel.max,
      ]);
      expect(
        claude.sources[ModelSpecField.reasoningLevels],
        SpecSource.fallback,
      );
      expect(claude.spec.reasoning.canDisable, isTrue);
      expect(claude.spec.reasoning.defaultLevel, ReasoningLevel.auto);

      final google = resolver.resolve(_google(), id);
      expect(
        google.spec.reasoning.dialect,
        ReasoningDialect.geminiThinkingBudget,
      );
      expect(
        google.sources[ModelSpecField.reasoningDialect],
        SpecSource.vendor,
      );
      expect(google.spec.reasoning.levels, [
        ReasoningLevel.low,
        ReasoningLevel.medium,
        ReasoningLevel.high,
        ReasoningLevel.xhigh,
        ReasoningLevel.max,
      ]);
      expect(
        google.sources[ModelSpecField.reasoningLevels],
        SpecSource.fallback,
      );
      expect(google.spec.reasoning.canDisable, isTrue);

      final responses = resolver.resolve(
        _openai().copyWith(useResponseApi: true),
        id,
      );
      expect(
        responses.spec.reasoning.dialect,
        ReasoningDialect.openaiResponsesReasoning,
      );
      expect(
        responses.sources[ModelSpecField.reasoningDialect],
        SpecSource.vendor,
      );
      expect(responses.spec.reasoning.levels, [
        ReasoningLevel.low,
        ReasoningLevel.medium,
        ReasoningLevel.high,
      ]);
      expect(responses.spec.reasoning.canDisable, isTrue);
      expect(responses.spec.reasoning.defaultLevel, ReasoningLevel.auto);
    });

    test('known gpt-5-pro keeps guesser canDisable false', () {
      final resolved = resolver.resolve(_openai(), 'gpt-5-pro');
      expect(resolved.spec.abilities, contains(ModelAbility.reasoning));
      expect(resolved.spec.reasoning.canDisable, isFalse);
      expect(
        resolved.sources[ModelSpecField.reasoningCanDisable],
        SpecSource.guess,
      );
      expect(
        resolved.spec.reasoning.dialect,
        ReasoningDialect.openaiReasoningEffort,
      );
      expect(
        resolved.sources[ModelSpecField.reasoningDialect],
        SpecSource.guess,
      );
    });

    test(
      'ability-only override keeps the provider-default dialect and levels',
      () {
        const id = 'stealth/ox-alpha';
        final ov = <String, dynamic>{
          id: <String, dynamic>{
            'abilities': <String>['reasoning'],
          },
        };
        final resolved = resolver.resolve(_openai(overrides: ov), id);

        expect(resolved.spec.abilities, contains(ModelAbility.reasoning));
        expect(resolved.sources[ModelSpecField.abilities], SpecSource.override);
        expect(
          resolved.spec.reasoning.dialect,
          ReasoningDialect.openaiReasoningEffort,
        );
        expect(
          resolved.sources[ModelSpecField.reasoningDialect],
          SpecSource.vendor,
        );
        expect(resolved.spec.reasoning.levels, [
          ReasoningLevel.low,
          ReasoningLevel.medium,
          ReasoningLevel.high,
        ]);
        expect(
          resolved.sources[ModelSpecField.reasoningLevels],
          SpecSource.fallback,
        );
        expect(resolved.spec.reasoning.canDisable, isTrue);
        expect(
          resolved.sources[ModelSpecField.reasoningCanDisable],
          SpecSource.fallback,
        );
        expect(resolved.spec.reasoning.defaultLevel, ReasoningLevel.auto);
        expect(
          resolved.base.reasoning.dialect,
          resolved.spec.reasoning.dialect,
        );
        expect(resolved.base.reasoning.levels, resolved.spec.reasoning.levels);
      },
    );

    test('auto request does not emit reasoning fields without the ability', () {
      final resolved = resolver.resolve(_google(), 'stealth/ox-alpha');
      expect(resolved.spec.supportsReasoning, isFalse);
      expect(
        resolved.spec.reasoning.dialect,
        ReasoningDialect.geminiThinkingBudget,
      );
      expect(
        applyReasoning(
          <String, dynamic>{},
          resolved.spec,
          const ReasoningRequest(ReasoningLevel.auto),
          transport: ReasoningTransport.geminiGenerateContent,
        ),
        isEmpty,
      );
    });
  });
}

ProviderConfig _cfg({
  required String id,
  required ProviderKind kind,
  String baseUrl = '',
  Map<String, dynamic> overrides = const {},
}) {
  return ProviderConfig(
    id: id,
    enabled: true,
    name: id,
    apiKey: '',
    baseUrl: baseUrl,
    providerType: kind,
    modelOverrides: overrides,
  );
}

ProviderConfig _openai({Map<String, dynamic> overrides = const {}}) {
  return _cfg(
    id: 'openai',
    kind: ProviderKind.openai,
    baseUrl: 'https://api.openai.com/v1',
    overrides: overrides,
  );
}

ProviderConfig _anthropic({Map<String, dynamic> overrides = const {}}) {
  return _cfg(
    id: 'anthropic',
    kind: ProviderKind.claude,
    baseUrl: 'https://api.anthropic.com',
    overrides: overrides,
  );
}

ProviderConfig _google() {
  return _cfg(
    id: 'google',
    kind: ProviderKind.google,
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
  );
}

ProviderConfig _deepseek() {
  return _cfg(
    id: 'deepseek',
    kind: ProviderKind.openai,
    baseUrl: 'https://api.deepseek.com/v1',
  );
}

CatalogModel _model(
  String id, {
  List<String> input = const [],
  List<String> output = const [],
  bool tool = false,
  bool reasoning = false,
  bool structured = false,
  bool temperature = true,
  List<CatalogReasoningOption> reasoningOptions = const [],
  bool interleaved = false,
  String? interleavedField,
  int? contextLimit,
  int? outputLimit,
  double? costInput,
  double? costOutput,
  double? costCacheRead,
  double? costCacheWrite,
}) {
  return CatalogModel(
    id: id,
    name: id,
    toolCall: tool,
    reasoning: reasoning,
    structuredOutput: structured,
    temperature: temperature,
    reasoningOptions: reasoningOptions,
    interleaved: interleaved,
    interleavedField: interleavedField,
    inputModalities: input,
    outputModalities: output,
    contextLimit: contextLimit,
    outputLimit: outputLimit,
    costInput: costInput,
    costOutput: costOutput,
    costCacheRead: costCacheRead,
    costCacheWrite: costCacheWrite,
  );
}

CatalogProvider _provider(
  String id, {
  String? api,
  required List<CatalogModel> models,
}) {
  return CatalogProvider(
    id: id,
    name: id,
    api: api,
    models: <String, CatalogModel>{for (final model in models) model.id: model},
  );
}

ModelCatalogData _catalogData() {
  return ModelCatalogData(
    schemaVersion: kModelCatalogSchemaVersion,
    generatedAt: DateTime.utc(2026, 9, 15),
    providers: <String, CatalogProvider>{
      'openai': _provider(
        'openai',
        models: [
          _model(
            'gpt-5.1',
            tool: true,
            reasoning: true,
            temperature: true,
            reasoningOptions: const [
              CatalogReasoningOption(
                type: 'effort',
                values: ['none', 'low', 'medium', 'high'],
              ),
            ],
            contextLimit: 400000,
            outputLimit: 128000,
            costInput: 1.25,
            costOutput: 10,
          ),
          _model('gpt-image-1', output: const ['image']),
          _model(
            'o3',
            reasoning: true,
            reasoningOptions: const [
              CatalogReasoningOption(
                type: 'effort',
                values: ['low', 'medium', 'high'],
              ),
            ],
          ),
        ],
      ),
      'anthropic': _provider(
        'anthropic',
        models: [
          _model(
            'claude-sonnet-4.6',
            tool: true,
            reasoning: true,
            interleaved: true,
            interleavedField: 'reasoning_content',
            input: const ['text', 'image', 'pdf'],
            reasoningOptions: const [
              CatalogReasoningOption(
                type: 'effort',
                values: ['low', 'medium', 'high', 'max'],
              ),
              CatalogReasoningOption(type: 'budget_tokens', min: 1024),
              CatalogReasoningOption(type: 'toggle'),
            ],
            costInput: 3,
            costOutput: 15,
            costCacheWrite: 3.75,
          ),
        ],
      ),
      'google': _provider(
        'google',
        models: [
          _model('gemini-helium', reasoning: true, tool: true),
          _model(
            'gemini-2.5-pro',
            reasoning: true,
            temperature: true,
            reasoningOptions: const [
              CatalogReasoningOption(
                type: 'budget_tokens',
                min: 128,
                max: 32768,
              ),
            ],
          ),
          _model(
            'gemini-3-pro-preview',
            reasoning: true,
            reasoningOptions: const [],
          ),
          _model(
            'gemini-3.8-flash',
            reasoning: true,
            tool: true,
            contextLimit: 200000,
            outputLimit: 65536,
            costInput: 1,
            costOutput: 3,
          ),
        ],
      ),
      'zhipuai': _provider(
        'zhipuai',
        models: [
          _model(
            'glm-5.3-flash',
            input: const ['text', 'image'],
            tool: true,
            reasoning: true,
            contextLimit: 1000000,
            outputLimit: 131072,
            costInput: 0.25,
          ),
        ],
      ),
      'zai': _provider(
        'zai',
        models: [_model('glm-5.3-flash', contextLimit: 200000, costInput: 0.5)],
      ),
      'openrouter': _provider(
        'openrouter',
        api: 'https://openrouter.ai/api/v1',
        models: [
          _model(
            'z-ai/glm-5.3-flash',
            contextLimit: 180000,
            costInput: 1.2,
            costOutput: 2.5,
          ),
        ],
      ),
      'deepseek': _provider(
        'deepseek',
        api: 'https://api.deepseek.com/v1',
        models: [
          _model(
            'deepseek-v4-pro',
            tool: true,
            reasoning: true,
            temperature: false,
            interleaved: true,
            interleavedField: 'reasoning_content',
            reasoningOptions: const [
              CatalogReasoningOption(type: 'toggle'),
              CatalogReasoningOption(
                type: 'effort',
                values: ['low', 'high', 'max'],
              ),
            ],
          ),
        ],
      ),
    },
  );
}
