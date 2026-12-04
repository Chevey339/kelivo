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
import 'package:Kelivo/core/models/request_budget.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/builtin_tools.dart';
import 'package:Kelivo/core/services/model_spec/model_spec_resolver.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/model_spec_form_controller.dart';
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
            'oauthProtocol': 'claude',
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
      expect(ov['oauthProtocol'], 'claude');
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
