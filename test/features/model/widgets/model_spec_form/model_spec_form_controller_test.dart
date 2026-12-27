import '../../../../support/business_test_harness.dart';
import '../../../../support/fal_catalog_fixture.dart';
import 'dart:convert';
import 'package:Kelivo/core/services/media/adapters/fal_media.dart';
import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/models/media_pricing.dart';
import 'package:flutter/material.dart';
import 'package:Kelivo/core/services/media/fal_model_discovery.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/models/api_keys.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/model_route_fields.dart';
import 'package:Kelivo/core/models/request_budget.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/builtin_tools.dart';
import 'package:Kelivo/core/services/api/reasoning/reasoning_dialects.dart';
import 'package:Kelivo/core/services/model_spec/model_spec_resolver.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/model_spec_form_controller.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/limits_pricing_section.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/reasoning_section.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/spec_field_header.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/modality_ability_section.dart';
import 'package:Kelivo/l10n/app_localizations.dart';

ProviderConfig _cfg({
  String id = 'Test',
  ProviderKind kind = ProviderKind.openai,
  List<String> models = const ['plain-model'],
  Map<String, dynamic> overrides = const {},
}) {
  return ProviderConfig(
    id: id,
    enabled: true,
    name: 'Test',
    apiKey: 'test-key',
    baseUrl: 'https://example.test/v1',
    providerType: kind,
    models: models,
    modelOverrides: overrides,
  );
}

Future<SettingsProvider> _settings(ProviderConfig cfg) async {
  final harness = await createBusinessTestHarness(initial: {});
  final settings = SettingsProvider(harness.preferences);
  await settings.loaded;
  await settings.setProviderConfig(cfg.id, cfg);
  return settings;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppLocalizations l10n;

  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  test(
    'switching from Claude to Gemini saves Gemini tools in the same edit',
    () async {
      final cfg = _cfg(
        overrides: const {
          'plain-model': {'apiProtocol': 'anthropic'},
        },
      );
      final settings = await _settings(cfg);
      addTearDown(settings.dispose);
      final form = ModelSpecFormController(
        config: cfg,
        modelKey: 'plain-model',
        isNew: false,
      );
      addTearDown(form.dispose);
      form.setProtocol(ChatProtocol.gemini);
      form.toggleBuiltInTool(BuiltInToolNames.urlContext, true);
      expect(await form.save(settings), isTrue);
      final saved = settings.getProviderConfig(cfg.id);
      expect(
        BuiltInToolsHelper.getActiveTools(
          cfg: saved,
          modelId: 'plain-model',
        ).urlContextActive,
        isTrue,
      );
    },
  );

  for (final desktop in [false, true]) {
    testWidgets(
      'change model protocol and key group in basic settings desktop=$desktop',
      (tester) async {
        final cfg = _cfg().copyWith(
          multiKeyEnabled: true,
          keyGroups: const [ApiKeyGroup(id: 'sale', name: 'Economy')],
        );
        final settings = await _settings(cfg);
        addTearDown(settings.dispose);
        final form = ModelSpecFormController(
          config: cfg,
          modelKey: cfg.models.single,
          isNew: false,
        );
        addTearDown(form.dispose);
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: ListenableBuilder(
                listenable: form,
                builder: (_, _) =>
                    ModelRouteFields(controller: form, desktop: desktop),
              ),
            ),
          ),
        );
        Future<void> tap(String text) async {
          await tester.tap(find.text(text).first);
          await tester.pumpAndSettle();
        }

        await tap(l10n.modelProtocolAuto);
        await tap('Gemini');
        expect(form.config.kind, ProviderKind.google);
        expect(
          find.textContaining(
            '/v1beta/models/plain-model:generateContent',
            findRichText: true,
          ),
          findsOneWidget,
        );
        await tap(l10n.keyGroupDefault);
        await tap('Economy');
        expect(await form.save(settings), isTrue);
        final saved = settings.getProviderConfig(cfg.id);
        expect(saved.modelGroupId('plain-model'), 'sale');
        expect(saved.modelProtocol('plain-model'), ChatProtocol.gemini);
        expect(saved.kind, ProviderKind.openai);
        form.setType(ModelType.embedding);
        await tester.pumpAndSettle();
        expect(find.text(l10n.modelApiProtocol), findsNothing);
        expect(form.draft.apiProtocol, isNull);
      },
    );
  }

  testWidgets(
    'Astra relay prompts before enabling audio and forgets consent when disabled',
    (tester) async {
      const model = 'gpt-6.3-astra';
      final cfg = _cfg(models: [model]).copyWith(useResponseApi: true);
      final settings = await _settings(cfg);
      addTearDown(settings.dispose);
      final form = ModelSpecFormController(
        config: cfg,
        modelKey: model,
        isNew: false,
      );
      addTearDown(form.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: ModalityAbilitySection(controller: form),
            ),
          ),
        ),
      );
      final audio = find.byKey(const ValueKey('model-spec-input-audio'));
      final warning = find.text(l10n.modelSpecFormRelayAudioMessage);
      Future<void> tap(Finder target) async {
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      expect(form.spec.supportsAudioInput, isFalse);
      await tap(audio);
      expect(
        find.text(l10n.modelSpecFormRelayAudioTitle('example.test')),
        findsOneWidget,
      );
      expect(warning, findsOneWidget);
      await tap(find.text(l10n.modelDetailSheetCancelButton));
      expect(form.draft.input, isNull);
      await tap(audio);
      await tap(find.text(l10n.modelDetailSheetConfirmButton));
      expect(form.spec.supportsAudioInput, isTrue);
      expect(await form.save(settings), isTrue);
      ModelSpec saved() => ModelSpecResolver.instance.spec(
        settings.getProviderConfig(cfg.id),
        model,
      );
      expect(saved().supportsAudioInput, isTrue);
      expect(saved().supportsVideoInput, isFalse);
      await tap(audio);
      expect(warning, findsNothing);
      expect(await form.save(settings), isTrue);
      expect(saved().supportsAudioInput, isFalse);
      expect(
        settings.getProviderConfig(cfg.id).modelOverrides[model],
        isNot(contains(ResponsesMediaSupport.consentKey)),
      );
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.macOS}),
  );

  Future<void> pumpReasoning(
    WidgetTester tester,
    ModelSpecFormController form,
  ) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(child: ReasoningSection(controller: form)),
      ),
    ),
  );

  testWidgets(
    'fixed Grok reasoning uses the same controls as the resolved model',
    (tester) async {
      const fixed = 'grok-4.20-0309-reasoning';
      final cfg = _cfg(
        overrides: {
          'alias': {
            'apiModelId': fixed,
            'reasoning': {
              'dialect': 'openaiResponsesReasoning',
              'levels': ['high'],
              'canDisable': true,
            },
          },
        },
      ).copyWith(baseUrl: 'https://api.x.ai/v1', useResponseApi: true);
      final form = ModelSpecFormController(
        config: cfg,
        modelKey: 'alias',
        isNew: false,
      );
      addTearDown(form.dispose);
      await pumpReasoning(tester, form);
      final toggle = find.byKey(const ValueKey('model-spec-can-disable'));
      expect(
        form.spec.reasoning,
        ModelSpecResolver.instance.spec(cfg, 'alias').reasoning,
      );
      expect(form.spec.reasoning.levels, isEmpty);
      expect(toggle, findsNothing);
      form.setApiModelId('grok-4.7');
      await tester.pump();
      expect(toggle, findsOneWidget);
      form.setApiModelId(fixed);
      await tester.pump();
      expect(toggle, findsNothing);
      form.setDialect(ReasoningDialect.custom);
      await tester.pump();
      expect(toggle, findsOneWidget);
    },
  );

  group('custom reasoning patches', () {
    const off = ReasoningLevel.off;
    const patch = '{"reasoning_effort":"off"}';

    ModelSpecFormController edit(ProviderConfig cfg) {
      final form = ModelSpecFormController(
        config: cfg,
        modelKey: cfg.models.single,
        isNew: false,
      );
      addTearDown(form.dispose);
      return form;
    }

    testWidgets(
      'the off field keeps its text across toggle and reset',
      (tester) async {
        final form = edit(_cfg(models: const ['gpt-5.2']));
        await pumpReasoning(tester, form);
        final toggle = find.byKey(const ValueKey('model-spec-can-disable'));
        final field = find.descendant(
          of: find.byKey(const ValueKey('model-spec-patch-off')),
          matching: find.byType(TextField),
        );
        expect(field, findsNothing);
        form.setDialect(ReasoningDialect.custom);
        form.setLevels(const []);
        await tester.pump();
        expect(
          find.text(l10n.modelSpecFormCustomPatch(l10n.reasoningLevelOff)),
          findsOneWidget,
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, patch);
        await tester.pump();
        final input = tester.widget<TextField>(field).controller!;

        Future<void> tap(Finder target) async {
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        await tap(toggle);
        expect(field, findsNothing);
        await tap(toggle);
        expect(tester.widget<TextField>(field).controller, same(input));
        expect(input.text, patch);
        await tap(toggle);
        await tap(
          find.descendant(
            of: find.ancestor(
              of: toggle,
              matching: find.byType(SpecFieldHeader),
            ),
            matching: find.byTooltip(l10n.modelSpecFormReset),
          ),
        );
        expect(tester.widget<TextField>(field).controller!.text, patch);
        expect(form.spec.reasoning.levels, isEmpty);
      },
      variant: TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.macOS,
      }),
    );

    test(
      'saved off and high patches apply independently after reopening',
      () async {
        const id = 'gpt-5.2';
        final cfg = _cfg(models: const [id]);
        final settings = await _settings(cfg);
        addTearDown(settings.dispose);
        final form = edit(cfg);
        form.setDialect(ReasoningDialect.custom);
        form.setCustomPatchText(off, patch);
        form.setCustomPatchText(
          ReasoningLevel.high,
          '{"reasoning_effort":"high"}',
        );
        expect(await form.save(settings), isTrue);

        final reopened = edit(settings.getProviderConfig(cfg.id));
        expect(jsonDecode(reopened.customPatchText(off)), jsonDecode(patch));
        reopened.setCanDisable(false);
        reopened.setCanDisable(true);
        expect(await reopened.save(settings), isTrue);
        final saved = ModelSpecResolver.instance.spec(
          settings.getProviderConfig(cfg.id),
          id,
        );
        Map<String, dynamic> body(ReasoningRequest request) => applyReasoning(
          {},
          saved,
          request,
          transport: ReasoningTransport.chatCompletions,
        );
        expect(body(ReasoningRequest.off), jsonDecode(patch));
        expect(
          body(settings.titleGenerationReasoningFor(null)),
          jsonDecode(patch),
        );
        expect(body(const ReasoningRequest(ReasoningLevel.high)), {
          'reasoning_effort': 'high',
        });
        expect(body(ReasoningRequest.auto), isEmpty);
      },
    );

    test('reset to disallowed drops only the off patch when saving', () async {
      const id = 'gpt-5.2-pro';
      final cfg = _cfg(models: const [id]);
      final settings = await _settings(cfg);
      addTearDown(settings.dispose);
      final form = edit(cfg);
      form.setDialect(ReasoningDialect.custom);
      form.setCanDisable(true);
      form.setCustomPatchText(off, patch);
      form.setCustomPatchText(ReasoningLevel.high, '{"keep":true}');
      form.reset(ModelSpecField.reasoningCanDisable);
      expect(form.spec.reasoning.canDisable, isFalse);
      expect(await form.save(settings), isTrue);
      final reopened = edit(settings.getProviderConfig(cfg.id));
      expect(reopened.spec.reasoning.customPatches, {
        ReasoningLevel.high: {'keep': true},
      });
      reopened.setCanDisable(true);
      expect(reopened.customPatchText(off), isEmpty);
    });

    test(
      'invalid off JSON blocks saving only while the field is active',
      () async {
        final cfg = _cfg(models: const ['gpt-5.2']);
        final settings = await _settings(cfg);
        addTearDown(settings.dispose);
        final form = edit(cfg);
        form.setDialect(ReasoningDialect.custom);
        form.setCustomPatchText(off, '[]');
        expect(form.validate(l10n), l10n.modelSpecFormInvalidJson);
        expect(await form.save(settings), isFalse);
        form.setCanDisable(false);
        expect(form.validate(l10n), isNull);
        form.setCanDisable(true);
        expect(await form.save(settings), isFalse);
        form.toggleAbility(ModelAbility.reasoning);
        expect(form.validate(l10n), isNull);
        expect(await form.save(settings), isTrue);
        form.toggleAbility(ModelAbility.reasoning);
        expect(form.validate(l10n), l10n.modelSpecFormInvalidJson);
        form.setCustomPatchText(off, '  ');
        expect(form.validate(l10n), isNull);
        expect(await form.save(settings), isTrue);
      },
    );
  });

  Future<void> pumpPricing(WidgetTester tester, ModelSpecFormController form) =>
      tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 330,
                child: LimitsPricingSection(controller: form),
              ),
            ),
          ),
        ),
      );

  testWidgets(
    'per-request pricing switches units without saving hidden token rates',
    (tester) async {
      const id = 'plain-model';
      final cfg = _cfg(
        overrides: const {
          id: {
            'pricing': {
              'input': 1,
              'output': 10,
              'tiers': [
                {'threshold': 500, 'input': 2, 'output': 20},
              ],
            },
          },
        },
      );
      final settings = await _settings(cfg);
      addTearDown(settings.dispose);
      final form = ModelSpecFormController(
        config: cfg,
        modelKey: id,
        isNew: false,
      );
      addTearDown(form.dispose);
      await pumpPricing(tester, form);
      Future<void> select(String unit) async {
        await tester.tap(find.text(unit));
        await tester.pumpAndSettle();
      }

      final rate = find.descendant(
        of: find.byKey(const ValueKey('model-spec-pricing-request')),
        matching: find.byType(TextField),
      );
      final tier = find.byKey(const ValueKey('model-spec-tier-0-input'));
      expect(tier, findsOneWidget);
      await select(l10n.mediaPricingRequest);
      expect(tier, findsNothing);
      expect(
        find.byKey(const ValueKey('model-spec-add-price-tier')),
        findsNothing,
      );
      expect(find.text(l10n.modelSpecFormPerRequestHint), findsOneWidget);
      for (final invalid in ['', '-1', 'NaN', 'Infinity']) {
        await tester.enterText(rate, invalid);
        expect(form.validate(l10n), l10n.modelSpecFormInvalidNumber);
        expect(await form.save(settings), isFalse);
      }
      await tester.enterText(rate, '0');
      expect(form.validate(l10n), isNull);
      await tester.enterText(rate, '0.5');
      await select(l10n.mediaPricingTokens);
      expect(form.spec.pricing!.tiers.single.input, 2);
      expect(rate, findsNothing);
      await select(l10n.mediaPricingRequest);
      expect(tester.widget<TextField>(rate).controller!.text, '0.5');
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('model-spec-currency')),
          matching: find.byType(TextField),
        ),
        'cny',
      );
      expect(await form.save(settings), isTrue);
      final saved = settings.getProviderConfig(cfg.id);
      expect(saved.modelOverrides[id]['pricing'], {
        'perRequest': .5,
        'currency': 'CNY',
      });
      expect(settings.usagePriceFor(cfg.id, id)!.perRequestMicros, 500000);
      final restored = ModelSpecFormController(
        config: saved,
        modelKey: id,
        isNew: false,
      );
      addTearDown(restored.dispose);
      expect(restored.pricePerRequest, isTrue);
      expect(restored.perRequestController.text, '0.5');
      restored.reset(ModelSpecField.pricing);
      expect(restored.pricePerRequest, isFalse);
      expect(restored.perRequestController.text, isEmpty);
      expect(restored.isOverridden(ModelSpecField.pricing), isFalse);
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.macOS}),
  );

  test('switching to a media model ignores incomplete chat pricing', () async {
    const id = 'plain-model';
    const pricing = {'input': 1, 'output': 2};
    final cfg = _cfg(
      overrides: const {
        id: {'pricing': pricing},
      },
    );
    final settings = await _settings(cfg);
    addTearDown(settings.dispose);
    final form = ModelSpecFormController(
      config: cfg,
      modelKey: id,
      isNew: false,
    );
    addTearDown(form.dispose);
    form.setPricePerRequest(true);
    expect(form.validate(l10n), l10n.modelSpecFormInvalidNumber);
    form.setType(ModelType.image);
    expect(form.validate(l10n), isNull);
    expect(await form.save(settings), isTrue);
    expect(
      settings.getProviderConfig(cfg.id).modelOverrides[id]['pricing'],
      pricing,
    );
  });

  testWidgets(
    'pricing tiers validate, persist, and reset with the base price',
    (tester) async {
      final cfg = _cfg();
      final settings = await _settings(cfg);
      addTearDown(settings.dispose);
      final form = ModelSpecFormController(
        config: cfg,
        modelKey: 'plain-model',
        isNew: false,
      );
      addTearDown(form.dispose);
      await pumpPricing(tester, form);

      Future<void> edit(String key, String text) async {
        final field = find.descendant(
          of: find.byKey(ValueKey('model-spec-$key')),
          matching: find.byType(TextField),
        );
        await tester.ensureVisible(field);
        await tester.enterText(field, text);
        await tester.pump();
      }

      Future<void> tap(String key) async {
        final button = find.byKey(ValueKey('model-spec-$key'));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await edit('pricing-input', '1');
      await edit('pricing-output', '5');
      await tap('add-price-tier');
      expect(form.validate(l10n), l10n.modelSpecFormInvalidPriceTier);
      expect(await form.save(settings), isFalse);
      await edit('tier-0-threshold', '272000');
      await edit('tier-0-input', '2.5');
      await edit('tier-0-output', '10');
      await edit('tier-0-cache-read', '0');
      await edit('tier-0-cache-write', '3.125');
      await tap('add-price-tier');
      await edit('tier-1-input', '2');
      await edit('tier-1-output', '8');
      for (final invalid in ['0', '-1', '100.2', '272000']) {
        await edit('tier-1-threshold', invalid);
        expect(form.validate(l10n), l10n.modelSpecFormInvalidPriceTier);
      }
      await edit('tier-1-threshold', '100000');
      for (final invalid in ['-0.1', 'NaN', 'Infinity']) {
        await edit('tier-1-cache-read', invalid);
        expect(form.validate(l10n), l10n.modelSpecFormInvalidPriceTier);
      }
      await edit('tier-1-cache-read', '');
      await edit('currency', 'cny');
      await edit('pricing-input', '0.75');
      expect(form.validate(l10n), isNull);
      expect(await form.save(settings), isTrue);
      final saved = settings.getProviderConfig(cfg.id);
      final restored = ModelSpecFormController(
        config: saved,
        modelKey: 'plain-model',
        isNew: false,
      );
      addTearDown(restored.dispose);
      final price = restored.spec.pricing!;
      expect(price.currency, 'CNY');
      expect(price.input, .75);
      expect(price.tiers.map((t) => t.threshold), [100000, 272000]);
      expect(price.tiers.last.cacheRead, 0);
      expect(price.tiers.last.cacheWrite, 3.125);
      expect(restored.priceTiers.first.output.text, '8');
      expect(restored.priceTiers.first.cacheRead.text, isEmpty);
      await tap('tier-0-remove');
      expect(form.spec.pricing!.tiers.single.threshold, 100000);
      form.reset(ModelSpecField.pricing);
      await tester.pumpAndSettle();
      expect(form.isOverridden(ModelSpecField.pricing), isFalse);
      expect(form.priceTiers, isEmpty);
      expect(
        find.byKey(const ValueKey('model-spec-tier-0-threshold')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'decision models keep inputs and discard inapplicable chat overrides',
    (tester) async {
      const id = 'jev-preview';
      final cfg = _cfg(
        models: [id],
        overrides: {
          id: {
            'type': 'decision',
            'abilities': ['tool'],
            'output': ['image'],
          },
        },
      );
      final settings = await _settings(cfg);
      final form = ModelSpecFormController(
        config: cfg,
        modelKey: id,
        isNew: false,
      );
      addTearDown(form.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: ModalityAbilitySection(controller: form)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.modelDetailSheetInputModesLabel), findsOneWidget);
      expect(find.text(l10n.modelDetailSheetOutputModesLabel), findsNothing);
      expect(
        find.byKey(const ValueKey('model-spec-ability-tool')),
        findsNothing,
      );
      expect(await form.save(settings), isTrue);
      final saved =
          settings.getProviderConfig(cfg.id).modelOverrides[id] as Map;
      expect(saved['type'], 'decision');
      expect(saved.containsKey('output'), isFalse);
      expect(saved.containsKey('abilities'), isFalse);
    },
  );

  test(
    'manual fal video with a new endpoint ID survives editing and reload',
    () async {
      final config = ProviderConfig.defaultsFor('fal').copyWith(enabled: true);
      final settings = await _settings(config);
      addTearDown(settings.dispose);
      final form = ModelSpecFormController(
        config: config,
        modelKey: '',
        isNew: true,
      );
      addTearDown(form.dispose);
      form.apiModelIdController.text = 'private-model';
      expect(form.validate(l10n), l10n.falInvalidEndpointId);
      expect(await form.save(settings), isFalse);
      const id = 'my-team/new-motion';
      form.apiModelIdController.text = id;
      form.setApiModelId(id);
      form.setType(ModelType.video);
      final client = MockClient((request) async {
        expect(request.url.queryParameters['endpoint_id'], id);
        return http.Response('{"models":[]}', 200);
      });
      addTearDown(client.close);
      expect(
        await form.save(settings, falCatalog: FalModelDiscovery(client)),
        isTrue,
      );
      final saved = ProviderConfig.fromJson(
        settings.getProviderConfig('fal').toJson(),
      );
      expect(saved.models, contains(id));
      expect(ModelSpecResolver.instance.spec(saved, id).type, ModelType.video);
    },
  );

  test(
    'manual public fal ID stores the same schema as the catalog and rejects unsupported output',
    () async {
      const id = 'fal-ai/birefnet/v2';
      var supportsOutput = true;
      final client = MockClient((request) async {
        expect(request.url.queryParameters['endpoint_id'], id);
        return http.Response(
          jsonEncode({
            'models': [
              falCatalogFixture(
                id: id,
                category: 'image-to-image',
                inputs: {
                  'image_url': {'type': 'string'},
                },
                requiredInputs: ['image_url'],
                outputs: supportsOutput
                    ? {'image': falFileFixture}
                    : {
                        'rle': {'type': 'array'},
                      },
              ),
            ],
          }),
          200,
        );
      });
      addTearDown(client.close);
      final catalog = FalModelDiscovery(client);
      final expected = await catalog.lookup(id);
      final config = ProviderConfig.defaultsFor(
        'fal',
      ).copyWith(enabled: true, models: []);
      final settings = await _settings(config);
      addTearDown(settings.dispose);
      final form = ModelSpecFormController(
        config: config,
        modelKey: '',
        isNew: true,
      );
      addTearDown(form.dispose);
      form.apiModelIdController.text = id;
      form.setApiModelId(id);
      supportsOutput = false;
      expect(await form.save(settings, falCatalog: catalog), isFalse);
      expect(settings.getProviderConfig('fal').models, isEmpty);
      expect(form.saveErrorMessage(l10n), l10n.falUnsupportedOutput);
      supportsOutput = true;
      expect(await form.save(settings, falCatalog: catalog), isTrue);
      final saved = settings.getProviderConfig('fal');
      expect(saved.modelOverrides[id]['falEndpoint'], expected);
      expect(FalMediaAdapter.knownModel(saved, id)?.imageField, 'image_url');
      expect(
        const FalMediaAdapter(
          MediaMode.image,
        ).capabilities(saved, id).acceptsPrompt,
        isFalse,
      );
    },
  );

  test(
    'chat image aliases preview, persist and clear a per-model creation protocol',
    () async {
      const id = 'my-image-model';
      final cfg = _cfg(
        models: [id],
        overrides: {
          id: {
            'apiModelId': 'deployment-321',
            'type': 'chat',
            'output': ['text', 'image'],
          },
        },
      );
      final settings = await _settings(cfg);
      addTearDown(settings.dispose);
      final form = ModelSpecFormController(
        config: cfg,
        modelKey: id,
        isNew: false,
      );
      addTearDown(form.dispose);
      expect(form.hasMediaSettings, true);
      expect(form.mediaDefaults.maxReferences, 1);
      expect(form.mediaDefaults.aspectRatios, ['auto']);
      form.setMediaValue('protocol', 'geminiImage');
      expect(form.mediaDefaults.maxReferences, 14);
      expect(await form.save(settings), true);
      final saved = settings.getProviderConfig(cfg.id);
      final reopened = ModelSpecFormController(
        config: saved,
        modelKey: id,
        isNew: false,
      );
      addTearDown(reopened.dispose);
      expect(reopened.spec.type, ModelType.chat);
      expect(reopened.mediaProtocol.name, 'geminiImage');
      reopened.setMediaValue('protocol', 'auto');
      expect(reopened.mediaDefaults.maxReferences, 1);
      expect(await reopened.save(settings), true);
      expect(
        settings.getProviderConfig(cfg.id).modelOverrides[id],
        isNot(contains('media')),
      );
    },
  );
  test(
    'an Ark endpoint name immediately updates the model type and preserves its API ID',
    () async {
      const endpoint = 'ep-20261128090000-test';
      final cfg = _cfg(
        models: [],
      ).copyWith(baseUrl: 'https://ark.cn-beijing.volces.com/api/v3');
      final settings = await _settings(cfg);
      addTearDown(settings.dispose);
      final form = ModelSpecFormController(
        config: cfg,
        modelKey: '',
        isNew: true,
      );
      addTearDown(form.dispose);
      form.setApiModelId(endpoint);
      expect(form.isArkEndpoint, true);
      expect(form.spec.type, ModelType.chat);
      form.setDisplayName('ByteDance Seedance 2.5');
      expect(form.spec.type, ModelType.video);
      expect(form.hasMediaModelData, true);
      expect(form.mediaCapabilities.maxReferenceImages, 30);
      form.resetDisplayName();
      expect(form.spec.type, ModelType.chat);
      form.setDisplayName('Dola Seedance 2.5 (Flash)');
      expect(form.mediaCapabilities.maxReferenceImages, 10);
      expect(await form.save(settings), true);
      final stored = settings.getProviderConfig(cfg.id);
      final saved = ModelSpecResolver.instance.spec(stored, endpoint);
      expect(saved.type, ModelType.video);
      expect(saved.upstreamId, endpoint);
      final edit = ModelSpecFormController(
        config: stored,
        modelKey: endpoint,
        isNew: false,
      );
      addTearDown(edit.dispose);
      edit.setDisplayName('Dreamina Seedream 4.5');
      expect(edit.spec.type, ModelType.image);
      edit.setType(ModelType.chat);
      edit.setDisplayName('Seedance 2.0');
      expect(edit.spec.type, ModelType.chat);
    },
  );

  test(
    'a Seedance relay offers Ark explicitly and remembers reference limits above sixteen',
    () async {
      const id = 'seedance-2.5';
      final cfg = _cfg(models: [id]);
      final settings = await _settings(cfg);
      addTearDown(settings.dispose);
      final form = ModelSpecFormController(
        config: cfg,
        modelKey: id,
        isNew: false,
      );
      addTearDown(form.dispose);
      expect(form.canSuggestArkVideo, true);
      expect(form.mediaCapabilities.maxReferenceImages, 0);
      form.setMediaValue('protocol', 'arkVideo');
      expect(form.mediaCapabilities.frameRoles, hasLength(2));
      form.setMediaValue('maxReferences', 24);
      expect(await form.save(settings), true);
      final reopened = ModelSpecFormController(
        config: settings.getProviderConfig(cfg.id),
        modelKey: id,
        isNew: false,
      );
      addTearDown(reopened.dispose);
      expect(reopened.mediaCapabilities.maxReferenceImages, 24);
      reopened.setMediaValue('maxReferences', 0);
      expect(reopened.mediaCapabilities.usesReferenceImages, false);
      expect(reopened.mediaCapabilities.frameRoles, hasLength(2));
      reopened.setMediaValue('protocol', 'auto');
      expect(reopened.mediaCapabilities.frameRoles, hasLength(1));
    },
  );

  test('media settings save per model and reset to adapter defaults', () async {
    const id = 'gpt-image-2';
    final cfg = _cfg(
      models: const [id],
      overrides: const {
        id: {'keepThis': true},
      },
    );
    final settings = await _settings(cfg);
    addTearDown(settings.dispose);
    final form = ModelSpecFormController(
      config: cfg,
      modelKey: id,
      isNew: false,
    );
    addTearDown(form.dispose);
    expect(form.hasMediaModelData, isTrue);
    final defaultLimit = form.mediaCapabilities.maxReferences;
    form.setMediaValue('maxReferences', 0);
    form.setMediaValue('aspectRatios', ['1:1', '3:2']);
    form.mediaExtraController.text = '[]';
    form.mediaExtraChanged('[]');
    expect(form.validate(l10n), l10n.modelSpecFormInvalidJson);
    form.mediaExtraController.text = '{"render":{"strength":4}}';
    expect(form.validate(l10n), isNull);
    expect(await form.save(settings), isTrue);
    final saved = settings.getProviderConfig(cfg.id);
    final reopened = ModelSpecFormController(
      config: saved,
      modelKey: id,
      isNew: false,
    );
    addTearDown(reopened.dispose);
    expect(reopened.mediaCapabilities.maxReferences, 0);
    expect(reopened.mediaCapabilities.aspectRatios, ['1:1', '3:2']);
    expect(reopened.media.extra, {
      'render': {'strength': 4},
    });
    reopened.resetMedia();
    expect(reopened.mediaCapabilities.maxReferences, defaultLimit);
    expect(await reopened.save(settings), isTrue);
    final restored =
        settings.getProviderConfig(cfg.id).modelOverrides[id] as Map;
    expect(restored['keepThis'], isTrue);
    expect(restored.containsKey('media'), isFalse);
  });

  test(
    'speed tiers persist as a model override and reset to inheritance',
    () async {
      final cfg = _cfg(
        overrides: const {
          'plain-model': {
            'body': [
              {'key': 'other', 'value': 'true'},
            ],
          },
        },
      );
      final settings = await _settings(cfg);
      addTearDown(settings.dispose);
      final controller = ModelSpecFormController(
        config: cfg,
        modelKey: 'plain-model',
        isNew: false,
      );
      addTearDown(controller.dispose);
      controller.setResponseSpeedTiers(const [ResponseSpeed.fast]);
      expect(await controller.save(settings), isTrue);
      Map override() =>
          settings.getProviderConfig(cfg.id).modelOverrides['plain-model']
              as Map;
      expect(override()['responseSpeedTiers'], ['fast']);
      final reopened = ModelSpecFormController(
        config: settings.getProviderConfig(cfg.id),
        modelKey: 'plain-model',
        isNew: false,
      );
      addTearDown(reopened.dispose);
      expect(reopened.draft.responseSpeedTiers, [ResponseSpeed.fast]);
      reopened.setResponseSpeedTier(ResponseSpeed.fast, false);
      expect(await reopened.save(settings), isTrue);
      expect(override()['responseSpeedTiers'], isEmpty);
      reopened.setResponseSpeedTiers(null);
      expect(await reopened.save(settings), isTrue);
      expect(override(), isNot(contains('responseSpeedTiers')));
      expect(override()['body'], [
        {'key': 'other', 'value': 'true'},
      ]);
    },
  );

  test(
    'image tool options persist independently and reset without stale complexity',
    () async {
      final cfg = _cfg();
      final settings = await _settings(cfg);
      addTearDown(settings.dispose);
      final controller = ModelSpecFormController(
        config: cfg,
        modelKey: 'plain-model',
        isNew: false,
      );
      addTearDown(controller.dispose);
      controller.setImageGenerationModel('gpt-image-2.6-sunburst');
      controller.setImageGenerationComplexity('low');
      expect(await controller.save(settings), isTrue);
      final saved = settings.getProviderConfig(cfg.id);
      expect(saved.modelOverrides['plain-model']['imageGeneration'], {
        'model': 'gpt-image-2.6-sunburst',
        'complexity': 'low',
      });
      final next = ModelSpecFormController(
        config: saved,
        modelKey: 'plain-model',
        isNew: false,
      );
      addTearDown(next.dispose);
      expect(next.imageGeneration.model, 'gpt-image-2.6-sunburst');
      expect(next.imageGeneration.complexity, 'low');
      next.setDisplayName('Renamed');
      next.setDefaultLevel(ReasoningLevel.xhigh);
      expect(await next.save(settings), isTrue);
      expect(
        settings
            .getProviderConfig(cfg.id)
            .modelOverrides['plain-model']['imageGeneration'],
        {'model': 'gpt-image-2.6-sunburst', 'complexity': 'low'},
      );
      next.setImageGenerationModel('gpt-image-2');
      expect(next.imageGeneration.complexity, isNull);
      expect(await next.save(settings), isTrue);
      expect(
        settings
            .getProviderConfig(cfg.id)
            .modelOverrides['plain-model']['imageGeneration'],
        {'model': 'gpt-image-2'},
      );
      next.setImageGenerationModel(null);
      expect(await next.save(settings), isTrue);
      expect(
        settings.getProviderConfig(cfg.id).modelOverrides['plain-model'],
        isNot(contains('imageGeneration')),
      );
    },
  );

  test(
    'request budget overrides save, survive unrelated edits, and reset to provider',
    () async {
      final cfg = _cfg().copyWith(
        requestBudget: const RequestBudgetOverrides(imageCount: 60),
      );
      final settings = await _settings(cfg);
      final controller = ModelSpecFormController(
        config: cfg,
        modelKey: 'plain-model',
        isNew: false,
      );
      addTearDown(controller.dispose);
      controller.setRequestBudget(
        const RequestBudgetOverrides(
          imageCount: 100,
          bodyBytes: 64 * RequestBudget.mib,
        ),
      );
      expect(await controller.save(settings), isTrue);
      final saved = settings.getProviderConfig(cfg.id);
      expect(saved.requestBudgetForModel('plain-model').imageCount, 100);
      final next = ModelSpecFormController(
        config: saved,
        modelKey: 'plain-model',
        isNew: false,
      );
      addTearDown(next.dispose);
      next.setDisplayName('Renamed');
      expect(await next.save(settings), isTrue);
      expect(
        settings
            .getProviderConfig(cfg.id)
            .requestBudgetForModel('plain-model')
            .bodyBytes,
        64 * RequestBudget.mib,
      );
      next.setRequestBudget(const RequestBudgetOverrides());
      expect(await next.save(settings), isTrue);
      expect(
        settings
            .getProviderConfig(cfg.id)
            .requestBudgetForModel('plain-model')
            .imageCount,
        60,
      );
      expect(
        (settings.getProviderConfig(cfg.id).modelOverrides['plain-model']
                as Map)
            .containsKey('requestBudget'),
        isFalse,
      );
    },
  );

  test('initial values match resolve spec', () {
    final cfg = _cfg(
      overrides: const {
        'plain-model': {
          'name': 'Plain',
          'type': 'chat',
          'abilities': ['reasoning'],
        },
      },
    );
    final controller = ModelSpecFormController(
      config: cfg,
      modelKey: 'plain-model',
      isNew: false,
    );
    addTearDown(controller.dispose);
    final resolved = ModelSpecResolver.instance.resolve(cfg, 'plain-model');
    expect(controller.spec, resolved.spec);
    expect(controller.base, resolved.base);
  });

  test('setter marks the field overridden and spec reflects it', () {
    final cfg = _cfg();
    final controller = ModelSpecFormController(
      config: cfg,
      modelKey: 'plain-model',
      isNew: false,
    );
    addTearDown(controller.dispose);
    expect(controller.isOverridden(ModelSpecField.type), isFalse);
    controller.setType(ModelType.image);
    expect(controller.isOverridden(ModelSpecField.type), isTrue);
    expect(controller.spec.type, ModelType.image);
    expect(controller.sourceOf(ModelSpecField.type), SpecSource.override);
  });

  test(
    'resetting the model type or enabling chat image output clears a video-only rate',
    () async {
      const id = 'gpt-image-2';
      final config = _cfg(
        models: [id],
        overrides: {
          id: {
            'type': 'video',
            'mediaPricing': {
              'output': {'unit': 'second', 'price': .5},
            },
          },
        },
      );
      final settings = await _settings(config);
      final form = ModelSpecFormController(
        config: config,
        modelKey: id,
        isNew: false,
      );
      addTearDown(form.dispose);
      expect(form.mediaPriceUnit, MediaPriceUnit.second);
      form.reset(ModelSpecField.type);
      expect(form.spec.type, ModelType.image);
      expect(form.mediaPriceUnit, isNull);
      expect(await form.save(settings), isTrue);
      final stored = settings.getProviderConfig(config.id).modelOverrides[id];
      expect(stored is Map && stored.containsKey('mediaPricing'), isFalse);
      form.setType(ModelType.video);
      form.selectMediaPriceUnit(MediaPriceUnit.second);
      form.setType(ModelType.chat);
      form.setOutput([Modality.text, Modality.image]);
      expect(form.mediaPriceUnit, isNull);
    },
  );

  test('reset restores the base value and drops the field from toJson', () {
    final cfg = _cfg();
    final controller = ModelSpecFormController(
      config: cfg,
      modelKey: 'plain-model',
      isNew: false,
    );
    addTearDown(controller.dispose);
    final baseType = controller.base.type;
    controller.setType(ModelType.embedding);
    controller.reset(ModelSpecField.type);
    expect(controller.spec.type, baseType);
    expect(controller.isOverridden(ModelSpecField.type), isFalse);
    expect(controller.draft.toJson().containsKey('type'), isFalse);
  });

  test(
    'save preserves extra keys, oauth reasoning, and other models',
    () async {
      final cfg = _cfg(
        models: const ['plain-model', 'other'],
        overrides: const {
          'plain-model': {
            'name': 'Plain',
            'webSearch': {'enabled': true, 'max': 3},
            'apiProtocol': 'anthropic',
            'reasoning': {'dialect': 'anthropicBudget', 'canDisable': true},
          },
          'other': {'name': 'Other'},
        },
      );
      final settings = await _settings(cfg);
      final controller = ModelSpecFormController(
        config: settings.getProviderConfig(cfg.id),
        modelKey: 'plain-model',
        isNew: false,
      );
      addTearDown(controller.dispose);
      controller.setInput(const [Modality.text, Modality.image]);
      expect(await controller.save(settings), isTrue);
      final saved = settings.getProviderConfig(cfg.id);
      final ov = saved.modelOverrides['plain-model'] as Map;
      expect(ov['webSearch'], {'enabled': true, 'max': 3});
      expect(ov['apiProtocol'], 'anthropic');
      expect((ov['reasoning'] as Map)['dialect'], 'anthropicBudget');
      expect((ov['reasoning'] as Map)['canDisable'], isTrue);
      expect((saved.modelOverrides['other'] as Map)['name'], 'Other');
    },
  );

  test('new-model key generation with a clash yields id#2', () async {
    final cfg = _cfg(
      models: const ['foo'],
      overrides: const {
        'foo': {'name': 'Foo'},
      },
    );
    final settings = await _settings(cfg);
    final controller = ModelSpecFormController(
      config: settings.getProviderConfig(cfg.id),
      modelKey: '',
      isNew: true,
    );
    addTearDown(controller.dispose);
    controller.setApiModelId('foo');
    controller.setDisplayName('Foo 2');
    expect(await controller.save(settings), isTrue);
    final saved = settings.getProviderConfig(cfg.id);
    expect(saved.models, contains('foo#2'));
    expect(saved.modelOverrides.containsKey('foo#2'), isTrue);
    expect((saved.modelOverrides['foo#2'] as Map)['apiModelId'], 'foo');
  });

  test('validation blocks empty id and invalid custom JSON', () async {
    final cfg = _cfg(models: const []);
    final settings = await _settings(cfg);
    final controller = ModelSpecFormController(
      config: settings.getProviderConfig(cfg.id),
      modelKey: '',
      isNew: true,
    );
    addTearDown(controller.dispose);
    expect(controller.validate(l10n), l10n.modelDetailSheetInvalidIdError);
    expect(await controller.save(settings), isFalse);

    controller.setApiModelId('ab');
    controller.setAbilities(const [ModelAbility.reasoning]);
    controller.setDialect(ReasoningDialect.custom);
    controller.setLevels(const [ReasoningLevel.high]);
    controller.setCustomPatchText(ReasoningLevel.high, '{not-json');
    expect(controller.validate(l10n), l10n.modelSpecFormInvalidJson);
    expect(await controller.save(settings), isFalse);
  });

  test('builtInTools round-trip through the helper', () async {
    final cfg = _cfg(
      id: 'Gemini',
      kind: ProviderKind.google,
      overrides: const {
        'plain-model': {
          'name': 'Plain',
          'type': 'chat',
          'tools': {'search': true},
        },
      },
    );
    final settings = await _settings(cfg);
    final controller = ModelSpecFormController(
      config: settings.getProviderConfig(cfg.id),
      modelKey: 'plain-model',
      isNew: false,
    );
    addTearDown(controller.dispose);
    controller.setBuiltInTools(const [BuiltInToolNames.urlContext]);
    expect(await controller.save(settings), isTrue);
    final ov =
        settings.getProviderConfig(cfg.id).modelOverrides['plain-model'] as Map;
    expect(ov['builtInTools'], contains(BuiltInToolNames.urlContext));
    expect(
      BuiltInToolNames.parseFromOverride(ov),
      contains(BuiltInToolNames.urlContext),
    );
  });

  test('request quirks override, persist and reset', () async {
    final cfg = _cfg(models: const ['kimi-k3']);
    final settings = await _settings(cfg);
    final controller = ModelSpecFormController(
      config: cfg,
      modelKey: 'kimi-k3',
      isNew: false,
    );
    addTearDown(controller.dispose);
    expect(controller.spec.remoteImageUrls, isFalse);
    expect(
      controller.sourceOf(ModelSpecField.remoteImageUrls),
      SpecSource.guess,
    );

    controller.setRemoteImageUrls(true);
    expect(controller.spec.remoteImageUrls, isTrue);
    expect(controller.isOverridden(ModelSpecField.remoteImageUrls), isTrue);
    expect(await controller.save(settings), isTrue);
    final saved = settings.getProviderConfig(cfg.id);
    expect((saved.modelOverrides['kimi-k3'] as Map)['remoteImageUrls'], isTrue);
    expect(
      ModelSpecResolver.instance.spec(saved, 'kimi-k3').remoteImageUrls,
      isTrue,
    );

    controller.reset(ModelSpecField.remoteImageUrls);
    expect(controller.spec.remoteImageUrls, isFalse);
  });
}
