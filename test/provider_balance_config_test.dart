import 'dart:convert';

import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/database/business_settings_router.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/business_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'gateway approval is local, per provider and cleared on origin change',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      await settings.loaded;
      final config = ProviderConfig.defaultsFor('DeepSeek').copyWith(
        balanceMode: BalanceMode.custom,
        balanceApiPath: 'https://Gateway.test:443/balance?private=value',
      );
      await settings.setProviderConfig(config.id, config);
      expect(settings.needsBalanceApproval(config), isTrue);
      final gateway = config.balanceGateway!;
      expect(gateway.origin, 'https://gateway.test');
      expect(gateway.scope, isNot(contains('private')));
      expect(await settings.approveBalanceGateway(config), isTrue);
      expect(settings.needsBalanceApproval(config), isFalse);
      expect(
        settings.needsBalanceApproval(config.copyWith(id: 'another')),
        isTrue,
      );
      final reloaded = SettingsProvider(
        BusinessPreferences(harness.repository),
      );
      addTearDown(reloaded.dispose);
      await reloaded.loaded;
      final saved = reloaded.getProviderConfig(config.id);
      expect(reloaded.needsBalanceApproval(saved), isFalse);
      final key = '${BusinessKeyRegistry.balanceGatewayPrefix}${config.id}';
      final snapshot = BusinessSettingsRouter.normalizeAndRoute({
        key: gateway.scope,
        'provider_configs_v1': jsonEncode({config.id: config.toJson()}),
      });
      expect(
        BusinessSettingsRouter.exportSnapshot(snapshot),
        isNot(contains(key)),
      );
      final pathOnly = saved.copyWith(
        balanceApiPath: 'https://gateway.test/v2',
      );
      await reloaded.setProviderConfig(config.id, pathOnly);
      expect(reloaded.needsBalanceApproval(pathOnly), isFalse);
      final changed = pathOnly.copyWith(
        balanceApiPath: 'https://gateway.test:8443/v2',
      );
      await reloaded.setProviderConfig(config.id, changed);
      expect(reloaded.needsBalanceApproval(changed), isTrue);
      expect(await reloaded.approveBalanceGateway(pathOnly), isFalse);
      await reloaded.setProviderConfig(config.id, pathOnly);
      expect(reloaded.needsBalanceApproval(pathOnly), isTrue);
      await reloaded.approveBalanceGateway(pathOnly);
      await reloaded.removeProviderConfig(config.id);
      expect(reloaded.needsBalanceApproval(pathOnly), isTrue);
    },
  );

  test(
    'restoring providers cannot borrow another provider’s approval or revive an old one',
    () async {
      final a = ProviderConfig.defaultsFor('A').copyWith(
        balanceMode: BalanceMode.custom,
        balanceApiPath: 'https://gateway.test/account',
      );
      final b = a.copyWith(id: 'B', balanceApiPath: 'https://previous.test');
      final harness = await createBusinessTestHarness(
        initial: {
          'provider_configs_v1': jsonEncode({
            'A': a.toJson(),
            'B': a.toJson(),
            'C': a.toJson()..remove('id'),
          }),
        },
        localInitial: {
          '${BusinessKeyRegistry.balanceGatewayPrefix}A':
              a.balanceGateway!.scope,
          '${BusinessKeyRegistry.balanceGatewayPrefix}B':
              b.balanceGateway!.scope,
        },
      );
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      await settings.loaded;
      expect(
        settings.needsBalanceApproval(settings.getProviderConfig('A')),
        isFalse,
      );
      expect(
        settings.needsBalanceApproval(settings.getProviderConfig('B')),
        isTrue,
      );
      final c = settings.getProviderConfig('C');
      expect(settings.needsBalanceApproval(c), isTrue);
      expect(await settings.approveBalanceGateway(c), isTrue);
      await settings.setProviderConfig('B', b);
      expect(settings.needsBalanceApproval(b), isTrue);
    },
  );

  test(
    'the shared display preference persists and is validated in backups',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      await settings.loaded;
      expect(settings.quotaRemaining, isFalse);
      await settings.setQuotaRemaining(true);
      final reloaded = SettingsProvider(
        BusinessPreferences(harness.repository),
      );
      addTearDown(reloaded.dispose);
      await reloaded.loaded;
      expect(reloaded.quotaRemaining, isTrue);
      expect(
        () => BusinessSettingsRouter.normalizeAndRoute({
          BusinessKeyRegistry.quotaRemainingKey: 'false',
        }),
        throwsFormatException,
      );
    },
  );

  test(
    'balance request settings round trip and clear independently of chat',
    () {
      final config = ProviderConfig.defaultsFor('OpenAI').copyWith(
        balanceMode: BalanceMode.custom,
        balanceApiPath: 'https://balance.example.test/account',
        balanceResultPath: 'usd_balance',
        balanceMethod: 'POST',
        balanceHeaders: const [
          {'name': 'x-api-key', 'value': '{{apiKey}}'},
        ],
        balanceBody: '{"api_key":"{{apiKey}}"}',
        customHeaders: const [
          {'name': 'X-Chat', 'value': 'chat'},
        ],
      );
      final restored = ProviderConfig.fromJson(
        jsonDecode(jsonEncode(config.toJson())),
      );
      expect(restored.toJson(), config.toJson());
      final renamed = restored.copyWith(name: 'Renamed');
      expect(renamed.balanceMethod, 'POST');
      expect(renamed.balanceHeaders, config.balanceHeaders);
      expect(renamed.balanceBody, config.balanceBody);

      final reset = renamed.copyWith(
        balanceMethod: 'GET',
        balanceHeaders: [],
        balanceBody: '',
      );
      expect(reset.balanceMethod, 'GET');
      expect(reset.balanceHeaders, isEmpty);
      expect(reset.balanceBody, isEmpty);
      expect(reset.customHeaders, config.customHeaders);
    },
  );

  test('unset request settings use GET with no overrides', () {
    final json = ProviderConfig.defaultsFor('OpenAI').toJson()
      ..remove('balanceMethod')
      ..remove('balanceHeaders')
      ..remove('balanceBody');
    final config = ProviderConfig.fromJson(json);
    expect(config.balanceMethod, 'GET');
    expect(config.balanceHeaders, isEmpty);
    expect(config.balanceBody, isEmpty);
  });

  test('balance request settings survive backup snapshot validation', () {
    final config = ProviderConfig.defaultsFor('OpenAI').copyWith(
      balanceMethod: 'POST',
      balanceHeaders: const [
        {'name': 'x-api-key', 'value': '{{apiKey}}'},
        {'name': 'Authorization', 'value': ''},
        {'name': '', 'value': ''},
      ],
      balanceBody: '{"account":"main"}',
      balanceRefreshInterval: 0,
      balanceRefreshOnReply: false,
    );
    final snapshot = BusinessSettingsRouter.normalizeAndRoute({
      'provider_configs_v1': jsonEncode({'OpenAI': config.toJson()}),
      BusinessKeyRegistry.balanceRefreshIntervalKey: 15,
      BusinessKeyRegistry.balanceRefreshOnReplyKey: true,
    });
    final exported = BusinessSettingsRouter.exportSnapshot(snapshot);
    final providers =
        jsonDecode(exported['provider_configs_v1']! as String) as Map;
    expect(
      ProviderConfig.fromJson(providers['OpenAI']).toJson(),
      config.toJson(),
    );
    expect(exported[BusinessKeyRegistry.balanceRefreshIntervalKey], 15);
    expect(exported[BusinessKeyRegistry.balanceRefreshOnReplyKey], true);
  });

  test('rejects malformed balance settings before restoring a snapshot', () {
    for (final invalid in <Map<String, Object?>>[
      {'balanceMode': 'unknown'},
      {'balanceMethod': 1},
      {'balanceMethod': 'DELETE'},
      {'balanceRefreshInterval': -1},
      {'balanceRefreshInterval': 0.5},
      {'balanceRefreshOnReply': 'true'},
      {'balanceBody': <String, Object>{}},
      {'balanceHeaders': <String, Object>{}},
      {
        'balanceHeaders': ['not-a-row'],
      },
      {
        'balanceHeaders': [null],
      },
      {
        'balanceHeaders': [
          {'name': 'X-Account', 'value': 123},
        ],
      },
      {
        'balanceHeaders': [
          {'name': 123, 'value': 'main'},
        ],
      },
      {
        'balanceHeaders': [
          {'name': 'X-Account', 'value': null},
        ],
      },
    ]) {
      expect(
        () => BusinessSettingsRouter.normalizeAndRoute({
          'provider_configs_v1': jsonEncode({
            'OpenAI': {
              ...ProviderConfig.defaultsFor('OpenAI').toJson(),
              ...invalid,
            },
          }),
        }),
        throwsFormatException,
        reason: invalid.toString(),
      );
    }
  });

  test('balance request settings persist in business preferences', () async {
    final harness = await createBusinessTestHarness();
    final settings = SettingsProvider(harness.preferences);
    addTearDown(settings.dispose);
    await settings.loaded;
    final config = ProviderConfig.defaultsFor('OpenAI').copyWith(
      balanceMethod: 'POST',
      balanceHeaders: const [
        {'name': 'x-api-key', 'value': '{{apiKey}}'},
      ],
      balanceBody: '{"account":"main"}',
    );
    await settings.setProviderConfig('OpenAI', config);
    final reloaded = SettingsProvider(BusinessPreferences(harness.repository));
    addTearDown(reloaded.dispose);
    await reloaded.loaded;
    expect(reloaded.getProviderConfig('OpenAI').toJson(), config.toJson());
  });

  test(
    'refresh overrides distinguish disabling from inheritance across reload',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      await settings.loaded;
      expect(settings.balanceRefreshInterval, 0);
      expect(settings.balanceRefreshOnReply, isTrue);
      await settings.setBalanceRefreshInterval(10);
      final config = settings
          .getProviderConfig('OpenAI')
          .copyWith(balanceRefreshInterval: 0, balanceRefreshOnReply: false);
      await settings.setProviderConfig('OpenAI', config);

      final reloaded = SettingsProvider(
        BusinessPreferences(harness.repository),
      );
      addTearDown(reloaded.dispose);
      await reloaded.loaded;
      final override = reloaded.getProviderConfig('OpenAI');
      expect(reloaded.balanceRefreshIntervalFor(override), 0);
      expect(reloaded.balanceRefreshOnReplyFor(override), isFalse);
      final inherit = override.copyWith(
        balanceRefreshInterval: null,
        balanceRefreshOnReply: null,
      );
      expect(reloaded.balanceRefreshIntervalFor(inherit), 10);
      expect(reloaded.balanceRefreshOnReplyFor(inherit), isTrue);
    },
  );

  test('explicitly disabling reply refresh survives reload', () async {
    final harness = await createBusinessTestHarness();
    final settings = SettingsProvider(harness.preferences);
    addTearDown(settings.dispose);
    await settings.loaded;
    await settings.setBalanceRefreshOnReply(false);

    final reloaded = SettingsProvider(BusinessPreferences(harness.repository));
    addTearDown(reloaded.dispose);
    await reloaded.loaded;
    expect(reloaded.balanceRefreshOnReply, isFalse);
    final config = reloaded.getProviderConfig('OpenAI');
    expect(reloaded.balanceRefreshOnReplyFor(config), isFalse);
    expect(
      reloaded.balanceRefreshOnReplyFor(
        config.copyWith(balanceRefreshOnReply: true),
      ),
      isTrue,
    );
  });
}
