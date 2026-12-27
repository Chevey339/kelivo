import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/database/business_repository.dart';
import 'package:Kelivo/core/database/business_restore_service.dart';
import 'package:Kelivo/core/database/business_settings_router.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/asr/asr_service_options.dart';
import 'package:Kelivo/core/services/search/search_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase database;
  late BusinessRepository repository;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'display_chat_font_scale_v1': 1.2,
      'flutter_log_enabled_v1': false,
      // A business value in prefs must no longer win over SQLite.
      'theme_mode_v1': 'light',
    });
    database = AppDatabase(NativeDatabase.memory());
    repository = BusinessRepository(database);
    await repository.replaceSnapshot(
      BusinessSettingsRouter.normalizeAndRoute({
        'theme_mode_v1': 'dark',
        'theme_palette_v1': 'ocean',
        'app_launch_count_v1': 4,
        'learning_mode_enabled_v1': true,
        'learning_mode_prompt_v1': 'Learn from the database',
      }),
    );
  });

  test(
    'invalid conversation header cannot erase providers after merge and reload',
    () async {
      final service = BusinessRestoreService(repository);
      Map<String, Object?> backup(String id, Object header) => {
        'provider_configs_v1': jsonEncode({
          id: {
            ...ProviderConfig.defaultsFor(id).toJson(),
            'name': 'Saved $id',
            'conversationIdHeader': header,
          },
        }),
        'providers_order_v1': [id],
      };
      await service.overwrite(backup('local', 'x-local'));
      final before = await service.exportSettings();
      await expectLater(
        service.merge(backup('incoming', 123)),
        throwsFormatException,
      );
      expect(await service.exportSettings(), before);
      for (final valid in [false, true]) {
        if (valid) await service.merge(backup('incoming', 'session_id'));
        final settings = SettingsProvider(BusinessPreferences(repository));
        await settings.loaded;
        expect(
          settings.getProviderConfig('local').conversationIdHeader,
          'x-local',
        );
        if (valid) {
          expect(
            settings.getProviderConfig('incoming').conversationIdHeader,
            'session_id',
          );
        }
        settings.dispose();
      }
    },
  );

  tearDown(() async {
    await database.close();
  });

  test(
    'loads business values from SQLite and local-only values from prefs',
    () async {
      final preferences = BusinessPreferences(repository);
      final settings = SettingsProvider(preferences);

      await settings.loaded;

      expect(settings.themeMode, ThemeMode.dark);
      expect(settings.themePaletteId, 'ocean');
      expect(settings.appLaunchCount, 4);
      expect(settings.learningModeEnabled, isTrue);
      expect(settings.learningModePrompt, 'Learn from the database');
      expect(settings.chatFontScale, 1.2);
    },
  );

  test(
    'fresh search settings offer keyless services with Bing selected',
    () async {
      final settings = SettingsProvider(BusinessPreferences(repository));
      addTearDown(settings.dispose);
      await settings.loaded;

      final services = settings.searchServices;
      expect(services, [
        isA<BingLocalOptions>(),
        isA<ExaMcpOptions>(),
        isA<DuckDuckGoOptions>(),
        isA<FirecrawlOptions>(),
        isA<AnySearchOptions>(),
        isA<KeenableOptions>(),
      ]);
      expect(services.first.id, 'default');
      expect(services.map((s) => s.id).toSet(), hasLength(services.length));
      expect(services.map((s) => s.primaryApiKey), everyElement(isEmpty));
      expect(settings.searchServiceSelected, 0);
      expect(settings.searchEnabled, isFalse);
    },
  );

  for (final pinReader in [false, true]) {
    test(
      'a preset ${pinReader ? 'page reader' : 'search selection'} survives a backup merge',
      () async {
        final settings = SettingsProvider(BusinessPreferences(repository));
        addTearDown(settings.dispose);
        await settings.loaded;
        final exa = settings.searchServices.whereType<ExaMcpOptions>().single;
        if (pinReader) {
          await settings.setWebFetchMode(exa.id);
        } else {
          await settings.setSearchServiceSelected(
            settings.searchServices.indexOf(exa),
          );
        }

        await BusinessRestoreService(repository).merge({
          'search_services_v1': jsonEncode([
            SearchServiceOptions.defaultOption.toJson(),
            TavilyOptions(id: 'imported', apiKey: 'key').toJson(),
          ]),
          'search_selected_v1': 0,
        });
        final reloaded = SettingsProvider(BusinessPreferences(repository));
        addTearDown(reloaded.dispose);
        await reloaded.loaded;
        final ids = reloaded.searchServices.map((s) => s.id);
        expect(ids, contains('imported'));
        if (pinReader) {
          expect(ids, contains(reloaded.webFetchMode));
          expect(reloaded.webFetchMode, exa.id);
        } else {
          expect(
            reloaded.searchServices[reloaded.searchServiceSelected].id,
            exa.id,
          );
        }
      },
    );
  }

  test('a saved Bing-only list stays unchanged after reload', () async {
    final settings = SettingsProvider(BusinessPreferences(repository));
    addTearDown(settings.dispose);
    await settings.loaded;
    await settings.setSearchServices([SearchServiceOptions.defaultOption]);

    final reloaded = SettingsProvider(BusinessPreferences(repository));
    addTearDown(reloaded.dispose);
    await reloaded.loaded;
    expect(reloaded.searchServices, [isA<BingLocalOptions>()]);
  });

  test('model selector folds survive reload and follow provider IDs', () async {
    const id = 'favorites'; // A provider may have the same name as the section.
    final settings = SettingsProvider(BusinessPreferences(repository));
    addTearDown(settings.dispose);
    await settings.loaded;
    await settings.setProviderConfig(id, ProviderConfig.defaultsFor(id));
    expect(settings.collapsedModelSelectorGroups, isEmpty);

    var notifications = 0;
    settings.addListener(() => notifications++);
    await Future.wait([
      settings.setModelSelectorGroupsCollapsed([id, null], collapsed: true),
      settings.setModelSelectorGroupsCollapsed([id], collapsed: false),
      settings.setModelSelectorGroupsCollapsed(['OpenAI'], collapsed: true),
    ]);
    expect(notifications, 0);
    final reloaded = SettingsProvider(BusinessPreferences(repository));
    addTearDown(reloaded.dispose);
    await reloaded.loaded;
    expect(reloaded.collapsedModelSelectorGroups, {null, 'OpenAI'});

    await reloaded.setModelSelectorGroupsCollapsed([id], collapsed: true);
    await reloaded.setProviderConfig(
      id,
      reloaded.getProviderConfig(id).copyWith(name: 'Renamed', enabled: false),
    );
    expect(reloaded.collapsedModelSelectorGroups, contains(id));
    await reloaded.removeProviderConfig(id);
    await reloaded.setProviderConfig(id, ProviderConfig.defaultsFor(id));
    final fresh = SettingsProvider(BusinessPreferences(repository));
    addTearDown(fresh.dispose);
    await fresh.loaded;
    expect(fresh.collapsedModelSelectorGroups, {null, 'OpenAI'});
  });

  test(
    'stale fold IDs cannot attach to a provider created after restore',
    () async {
      const key = BusinessKeyRegistry.modelSelectorCollapsedGroupsKey;
      const id = 'missing-provider';
      final prefs = BusinessPreferences(repository);
      await prefs.setStringList(key, [id, 'OpenAI', '']);
      final settings = SettingsProvider(prefs);
      addTearDown(settings.dispose);
      await settings.loaded;
      expect(await repository.getPreference(key), ['OpenAI', '']);
      await settings.setProviderConfig(id, ProviderConfig.defaultsFor(id));
      final fresh = SettingsProvider(BusinessPreferences(repository));
      addTearDown(fresh.dispose);
      await fresh.loaded;
      expect(fresh.collapsedModelSelectorGroups, {'OpenAI', null});
    },
  );

  test('a repeated explicit fold retries an interrupted save', () async {
    const key = BusinessKeyRegistry.modelSelectorCollapsedGroupsKey;
    final prefs = BusinessPreferences(repository);
    final settings = SettingsProvider(prefs);
    addTearDown(settings.dispose);
    await settings.loaded;
    await expectLater(
      prefs.runWithRestoreWriteFence(() async {
        await settings.setModelSelectorGroupsCollapsed([
          'OpenAI',
        ], collapsed: true);
        expect(await repository.getPreference(key), isNull);
        throw StateError('cancel test restore');
      }),
      throwsStateError,
    );
    await settings.setModelSelectorGroupsCollapsed(['OpenAI'], collapsed: true);
    expect(await repository.getPreference(key), ['OpenAI']);
  });

  test('fresh built-in provider reordering survives a cold reload', () async {
    final settings = SettingsProvider(BusinessPreferences(repository));
    await settings.loaded;

    // These built-ins are intentionally not part of the first-run persisted
    // provider-config seed. Their row order must still survive a restart.
    await settings.setProvidersOrder(<String>['Gemini', 'OpenAI']);
    expect(settings.providersOrder.take(2), <String>['Gemini', 'OpenAI']);

    final reloaded = SettingsProvider(BusinessPreferences(repository));
    await reloaded.loaded;

    expect(reloaded.providersOrder.take(2), <String>['Gemini', 'OpenAI']);
  });

  test('fresh installs show sponsors without selecting a model', () async {
    final settings = SettingsProvider(BusinessPreferences(repository));
    addTearDown(settings.dispose);
    await settings.loaded;

    expect(settings.currentModelKey, isNull);
    expect(settings.providerConfigs['Sean AI']?.enabled, isTrue);
    expect(settings.providerConfigs['Sean AI']?.enabledModels, hasLength(4));
    expect(SettingsProvider.isBuiltInProvider('Tensdaq'), isFalse);
    expect(settings.providerConfigs, isNot(contains('Tensdaq')));
    expect(settings.providersOrder, isNot(contains('Tensdaq')));
    expect(SettingsProvider.isBuiltInProvider('砂糖酒馆'), isTrue);
    expect(SettingsProvider.isBuiltInProvider('LAYSO AI'), isTrue);
    expect(
      settings.providersOrder.skipWhile((key) => key != 'AIhubmix').take(4),
      ['AIhubmix', 'LAYSO AI', 'x6.ai', '随想AI中转站'],
    );

    final reloaded = SettingsProvider(BusinessPreferences(repository));
    addTearDown(reloaded.dispose);
    await reloaded.loaded;

    expect(reloaded.currentModelKey, isNull);
  });

  test('OpenCode Go is a custom provider identified only by URL', () async {
    const key = 'OpenCode Go';
    final settings = SettingsProvider(BusinessPreferences(repository));
    addTearDown(settings.dispose);
    await settings.loaded;
    expect(SettingsProvider.isBuiltInProvider(key), isFalse);
    expect(settings.providersOrder, isNot(contains(key)));
    expect(settings.providerConfigs, isNot(contains(key)));
    expect(settings.getProviderConfig(key).quotaVendor, isNull);

    await settings.setProviderConfig(
      key,
      settings
          .getProviderConfig(key)
          .copyWith(
            name: 'My subscription',
            baseUrl: 'https://opencode.ai/inference/go/v1',
            models: ['saved-model'],
          ),
    );
    final reloaded = SettingsProvider(BusinessPreferences(repository));
    addTearDown(reloaded.dispose);
    await reloaded.loaded;
    final saved = reloaded.providerConfigs[key]!;
    expect(saved.models, ['saved-model']);
    expect(saved.quotaVendor, QuotaVendor.openCode);
    expect(saved.balanceEnabled, isTrue);
    expect(reloaded.providersOrder.where((id) => id == key), hasLength(1));
  });

  test(
    'adds missing sponsors in place and preserves existing choices',
    () async {
      final openai = ProviderConfig.defaultsFor(
        'OpenAI',
      ).copyWith(models: ['gpt-4o']);
      await repository.replaceSnapshot(
        BusinessSettingsRouter.normalizeAndRoute({
          'provider_configs_v1': jsonEncode({'OpenAI': openai.toJson()}),
          'providers_order_v1': [
            'AIhubmix',
            '随想AI中转站',
            'OpenAI',
            '10dian-API',
            'Gemini',
          ],
          'selected_model_v1': 'OpenAI::gpt-4o',
        }),
      );
      final settings = SettingsProvider(BusinessPreferences(repository));
      addTearDown(settings.dispose);
      await settings.loaded;

      const sponsorOrder = [
        'AIhubmix',
        'LAYSO AI',
        'x6.ai',
        '随想AI中转站',
        'Mumu API',
        '芯云',
        'OpenAI',
        '10dian-API',
        'Sean AI',
        'Gemini',
      ];
      expect(settings.providersOrder.take(sponsorOrder.length), sponsorOrder);
      expect(settings.currentModelKey, 'OpenAI::gpt-4o');
      expect(settings.providerConfigs['Sean AI']?.enabledModels.length, 4);

      final sean = settings
          .getProviderConfig('Sean AI')
          .copyWith(enabled: false);
      await settings.setProviderConfig('Sean AI', sean);
      final reloaded = SettingsProvider(BusinessPreferences(repository));
      addTearDown(reloaded.dispose);
      await reloaded.loaded;

      expect(reloaded.providersOrder.take(sponsorOrder.length), sponsorOrder);
      expect(reloaded.currentModelKey, 'OpenAI::gpt-4o');
      expect(reloaded.providerConfigs['Sean AI']?.enabled, isFalse);
    },
  );

  test(
    'adds LAYSO AI before a reordered x6.ai and drops the unused Tensdaq preset',
    () async {
      final preset = ProviderConfig.defaultsFor(
        'Tensdaq',
      ).copyWith(enabled: true, baseUrl: 'https://tensdaq-api.x-aio.com/v1');
      await repository.replaceSnapshot(
        BusinessSettingsRouter.normalizeAndRoute({
          'provider_configs_v1': jsonEncode({'Tensdaq': preset.toJson()}),
          'providers_order_v1': ['x6.ai', 'Tensdaq', 'OpenAI', 'AIhubmix'],
        }),
      );
      final settings = SettingsProvider(BusinessPreferences(repository));
      addTearDown(settings.dispose);
      await settings.loaded;

      expect(settings.providersOrder.take(4), [
        'LAYSO AI',
        'x6.ai',
        'OpenAI',
        'AIhubmix',
      ]);
      expect(settings.providersOrder, isNot(contains('Tensdaq')));
      expect(settings.providerConfigs, isNot(contains('Tensdaq')));

      final customized = preset.copyWith(
        apiKey: 'user-key',
        models: ['gpt-4o'],
      );
      await settings.setProviderConfig('Tensdaq', customized);
      await settings.setProvidersOrder(['x6.ai', 'Tensdaq', 'LAYSO AI']);
      final reloaded = SettingsProvider(BusinessPreferences(repository));
      addTearDown(reloaded.dispose);
      await reloaded.loaded;

      expect(reloaded.providersOrder.take(3), ['x6.ai', 'Tensdaq', 'LAYSO AI']);
      expect(
        reloaded.getProviderConfig('Tensdaq').toJson(),
        customized.toJson(),
      );
    },
  );

  test(
    'replaces retired KelivoIN settings and persists the new provider',
    () async {
      final retired = ProviderConfig.defaultsFor('KelivoIN').copyWith(
        baseUrl: 'https://text.pollinations.ai/openai',
        apiKey: 'kelivo',
        models: ['mistral', 'qwen-coder'],
        modelOverrides: {
          'mistral': {
            'abilities': ['tool'],
          },
          'qwen-coder': {
            'abilities': ['tool'],
          },
        },
      );
      final other = ProviderConfig.defaultsFor(
        'OpenAI',
      ).copyWith(apiKey: 'user-key', models: ['gpt-4o']);
      await repository.replaceSnapshot(
        BusinessSettingsRouter.normalizeAndRoute({
          'provider_configs_v1': jsonEncode({
            'KelivoIN': retired.toJson(),
            'OpenAI': other.toJson(),
          }),
          'selected_model_v1': 'KelivoIN::mistral',
          'title_model_v1': 'KelivoIN::qwen-coder',
          'summary_model_v1': 'OpenAI::gpt-4o',
          'pinned_models_v1': ['KelivoIN::mistral', 'OpenAI::gpt-4o'],
          'reasoning_choice_by_model_v1': jsonEncode({
            'KelivoIN::mistral': {'level': 'high'},
            'OpenAI::gpt-4o': {'level': 'off'},
          }),
        }),
      );

      final settings = SettingsProvider(BusinessPreferences(repository));
      await settings.loaded;
      final expected = ProviderConfig.defaultsFor('KelivoIN');
      expect(
        settings.getProviderConfig('KelivoIN').toJson(),
        expected.toJson(),
      );
      expect(settings.getProviderConfig('OpenAI').toJson(), other.toJson());
      expect(settings.currentModelKey, isNull);
      expect(settings.titleModelProvider, isNull);
      expect(settings.summaryModelProvider, 'OpenAI');
      expect(settings.pinnedModels, {'OpenAI::gpt-4o'});
      expect(settings.reasoningChoiceFor('KelivoIN', 'mistral'), isNull);
      expect(settings.reasoningChoiceFor('OpenAI', 'gpt-4o'), isNotNull);

      final saved = BusinessPreferences(repository);
      await saved.load();
      final configs =
          jsonDecode(saved.getString('provider_configs_v1')!) as Map;
      expect(configs['KelivoIN'], expected.toJson());
      expect(saved.getString('selected_model_v1'), isNull);
      expect(saved.getString('title_model_v1'), isNull);

      final reloaded = SettingsProvider(BusinessPreferences(repository));
      await reloaded.loaded;
      expect(
        reloaded.getProviderConfig('KelivoIN').toJson(),
        expected.toJson(),
      );
    },
  );

  test(
    'keeps current KelivoIN customizations and other custom endpoints',
    () async {
      for (final baseUrl in [
        'https://api.psycheas.top/v1',
        'https://custom.test/v1',
      ]) {
        final customized = ProviderConfig.defaultsFor(
          'KelivoIN',
        ).copyWith(baseUrl: baseUrl, models: ['auto'], enabled: false);
        await repository.replaceSnapshot(
          BusinessSettingsRouter.normalizeAndRoute({
            'provider_configs_v1': jsonEncode({
              'KelivoIN': customized.toJson(),
            }),
            'selected_model_v1': 'KelivoIN::auto',
          }),
        );
        final settings = SettingsProvider(BusinessPreferences(repository));
        await settings.loaded;
        expect(
          settings.getProviderConfig('KelivoIN').toJson(),
          customized.toJson(),
        );
        expect(settings.currentModelKey, 'KelivoIN::auto');
      }
    },
  );

  test(
    'creation adapters show only fal by default and retain customized providers on reload',
    () async {
      const former = ['Replicate', 'ModelScope', 'BytePlus'];
      expect(former.where(SettingsProvider.isBuiltInProvider), isEmpty);
      expect(SettingsProvider.isBuiltInProvider('fal'), isTrue);
      final custom = ProviderConfig.defaultsFor(
        'ModelScope',
      ).copyWith(models: ['my-model']);
      final settings = SettingsProvider(BusinessPreferences(repository));
      await settings.loaded;
      expect(settings.providersOrder, isNot(contains('Replicate')));
      await settings.setProviderConfig(
        'Replicate',
        ProviderConfig.defaultsFor('Replicate'),
      );
      await settings.setProviderConfig('ModelScope', custom);
      final loaded = SettingsProvider(BusinessPreferences(repository));
      await loaded.loaded;
      expect(loaded.providerConfigs.containsKey('Replicate'), isFalse);
      expect(loaded.providersOrder, contains('ModelScope'));
      expect(loaded.getProviderConfig('ModelScope').models, ['my-model']);
      expect(loaded.providersOrder, isNot(contains('BytePlus')));
      settings.dispose();
      loaded.dispose();
    },
  );

  test(
    'migrated order-only provider state survives startup seeding and reload',
    () async {
      const legacyOrder = <String>[
        'Gemini',
        'OpenAI',
        'SiliconFlow',
        'OpenRouter',
        'KelivoIN',
        'Tensdaq',
        'DeepSeek',
        'AIhubmix',
        'Aliyun',
        'Zhipu AI',
        'Claude',
        'Grok',
        'ByteDance',
      ];
      final migratedOrder = <String>[
        for (final key in legacyOrder)
          if (key != 'Tensdaq') ...[
            key,
            if (key == 'AIhubmix') ...['LAYSO AI', 'x6.ai'],
          ],
        'STA1N API',
        '10dian-API',
        'Sean AI',
        '随想AI中转站',
        'Mumu API',
        '芯云',
        'MaruCode',
        '砂糖酒馆',
        'Vercel',
        'fal',
      ];
      await repository.replaceSnapshot(
        BusinessSettingsRouter.normalizeAndRoute({
          'providers_order_v1': legacyOrder,
        }),
      );

      final settings = SettingsProvider(BusinessPreferences(repository));
      await settings.loaded;
      expect(settings.providersOrder, migratedOrder);

      final vercel = settings.getProviderConfig('Vercel');
      expect(vercel.name, 'Vercel AI Gateway');
      expect(vercel.enabled, isFalse);
      expect(vercel.providerType, ProviderKind.openai);
      expect(vercel.baseUrl, 'https://ai-gateway.vercel.sh/v1');
      expect(vercel.balanceEnabled, isFalse);
      expect(vercel.balanceApiPath, '/credits');
      expect(vercel.balanceResultPath, 'balance');

      final layso = settings.getProviderConfig('LAYSO AI');
      expect(layso.enabled, isFalse);
      expect(layso.apiKey, isEmpty);
      expect(layso.providerType, ProviderKind.openai);
      expect(layso.baseUrl, 'https://api.layso.ai/v1');
      expect(layso.chatPath, '/chat/completions');

      final x6 = settings.getProviderConfig('x6.ai');
      expect(x6.enabled, isFalse);
      expect(x6.apiKey, isEmpty);
      expect(x6.providerType, ProviderKind.openai);
      expect(x6.baseUrl, 'https://api.x6.ai/v1');

      final suixiang = settings.getProviderConfig('随想AI中转站');
      expect(suixiang.enabled, isFalse);
      expect(suixiang.providerType, ProviderKind.openai);
      expect(suixiang.baseUrl, 'https://sui-xiang.com/v1');

      final maruCode = settings.getProviderConfig('MaruCode');
      expect(maruCode.enabled, isFalse);
      expect(maruCode.providerType, ProviderKind.openai);
      expect(maruCode.baseUrl, 'https://api.muteki.site/v1');

      final reloaded = SettingsProvider(BusinessPreferences(repository));
      await reloaded.loaded;
      expect(reloaded.providersOrder, migratedOrder);
    },
  );

  test(
    'persists representative settings and restores them on cold reload',
    () async {
      final settings = SettingsProvider(BusinessPreferences(repository));
      await settings.loaded;

      await settings.setThemeMode(ThemeMode.light);
      await settings.setThemePalette('forest');
      await settings.incrementAppLaunchCount();
      await settings.setLearningModeEnabled(false);
      await settings.setLearningModePrompt('Updated prompt');
      await settings.setChatFontScale(1.35);

      final reloaded = SettingsProvider(BusinessPreferences(repository));
      await reloaded.loaded;

      expect(reloaded.themeMode, ThemeMode.light);
      expect(reloaded.themePaletteId, 'forest');
      expect(reloaded.appLaunchCount, 5);
      expect(reloaded.learningModeEnabled, isFalse);
      expect(reloaded.learningModePrompt, 'Updated prompt');
      expect(reloaded.chatFontScale, 1.35);

      final localPreferences = await SharedPreferences.getInstance();
      expect(localPreferences.getDouble('display_chat_font_scale_v1'), 1.35);
      expect(localPreferences.getString('theme_mode_v1'), 'light');
    },
  );

  test(
    'fractional chat scale and optional code size round-trip locally',
    () async {
      final settings = SettingsProvider(BusinessPreferences(repository));
      await settings.loaded;
      expect(settings.codeFontSize, isNull);
      await settings.setChatFontScale(.9375);
      await settings.setCodeFontSize(13.6);
      final copy = settings.copyWith();
      expect(copy.codeFontSize, 13.6);
      final reloaded = SettingsProvider(BusinessPreferences(repository));
      await reloaded.loaded;
      expect(reloaded.chatFontScale, .9375);
      expect(reloaded.codeFontSize, 13.6);
      final local = await SharedPreferences.getInstance();
      expect(local.getDouble(BusinessKeyRegistry.codeFontSizeKey), 13.6);
      await reloaded.setCodeFontSize(999);
      expect(reloaded.codeFontSize, SettingsProvider.maxCodeFontSize);
      await reloaded.setCodeFontSize(0);
      expect(reloaded.codeFontSize, SettingsProvider.minCodeFontSize);
      await reloaded.setCodeFontSize(null);
      expect(local.containsKey(BusinessKeyRegistry.codeFontSizeKey), isFalse);
      expect(reloaded.chatFontScale, .9375);
    },
  );

  test(
    'copyWith keeps the in-memory snapshot without starting another load',
    () async {
      final preferences = BusinessPreferences(repository);
      final settings = SettingsProvider(preferences);
      await settings.loaded;

      await settings.setAsrServices(<AsrServiceOptions>[
        SystemAsrOptions(id: 'copy-system'),
      ]);

      await repository.setPreference('search_enabled_v1', true);
      final copy = settings.copyWith(searchAutoTestOnLaunch: true);
      await copy.loaded;

      expect(copy.searchEnabled, settings.searchEnabled);
      expect(copy.searchAutoTestOnLaunch, isTrue);
      expect(copy.selectedAsrServiceId, 'copy-system');
    },
  );

  test('ASR is opt-in and persists services with a stable selection', () async {
    final settings = SettingsProvider(BusinessPreferences(repository));
    await settings.loaded;

    expect(settings.asrServices, isEmpty);
    expect(settings.selectedAsrService, isNull);

    final system = SystemAsrOptions(id: 'system-asr', localeId: 'zh_CN');
    final openAi = OpenAiRealtimeAsrOptions(
      id: 'openai-asr',
      apiKey: 'test-key',
    );
    await settings.setAsrServices(<AsrServiceOptions>[system, openAi]);
    expect(settings.selectedAsrServiceId, system.id);
    await settings.setSelectedAsrServiceId(openAi.id);

    final reloaded = SettingsProvider(BusinessPreferences(repository));
    await reloaded.loaded;

    expect(reloaded.asrServices, hasLength(2));
    expect(reloaded.selectedAsrServiceId, openAi.id);
    expect(reloaded.selectedAsrService, isA<OpenAiRealtimeAsrOptions>());
    expect(
      (reloaded.selectedAsrService! as OpenAiRealtimeAsrOptions).apiKey,
      'test-key',
    );
  });

  test(
    'removing the selected ASR falls back to the first remaining service',
    () async {
      final settings = SettingsProvider(BusinessPreferences(repository));
      await settings.loaded;
      final first = SystemAsrOptions(id: 'first');
      final second = MimoAsrOptions(id: 'second', apiKey: 'test-key');
      await settings.setAsrServices(<AsrServiceOptions>[first, second]);
      await settings.setSelectedAsrServiceId(second.id);

      await settings.setAsrServices(<AsrServiceOptions>[first]);
      expect(settings.selectedAsrServiceId, first.id);
      await settings.setAsrServices(const <AsrServiceOptions>[]);
      expect(settings.selectedAsrServiceId, isNull);
    },
  );
}
