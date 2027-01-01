import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/business_data.dart';
import 'package:Kelivo/core/database/business_migration_engine.dart';
import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/database/business_repository.dart';
import 'package:Kelivo/core/database/business_settings_router.dart';
import 'package:Kelivo/core/services/instruction_injection_store.dart';

void main() {
  late AppDatabase database;
  late BusinessRepository repository;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    repository = BusinessRepository(database);
    await database.customSelect('SELECT 1;').getSingle();
  });

  tearDown(() => database.close());

  test(
    'migrates, verifies and cleans only legacy business preferences',
    () async {
      final legacy = FakeLegacyBusinessPreferences({
        'assistants_v1': jsonEncode([
          {'id': 'assistant-a', 'name': 'A'},
        ]),
        'provider_configs_v1': jsonEncode({
          'provider-a': {'id': 'provider-a', 'apiKey': 'secret'},
        }),
        'providers_order_v1': <String>['provider-a'],
        'theme_mode_v1': 'dark',
        'plugin_future_key_v1': 42,
        'pinned_chat_ids': <String>['discard-me'],
        'flutter_log_enabled_v1': true,
        'display_chat_font_scale_v1': 1.2,
        'restore_internal_marker': 'keep',
      });

      final result = await BusinessMigrationEngine(
        repository: repository,
        legacyPreferences: legacy,
      ).run();

      expect(result, BusinessMigrationResult.migrated);
      expect(await repository.hasMigrationReceipt(), isTrue);
      final exported = BusinessSettingsRouter.exportSnapshot(
        await repository.readSnapshot(),
      );
      expect(exported['theme_mode_v1'], 'dark');
      expect(exported['plugin_future_key_v1'], 42);
      expect(jsonDecode(exported['provider_configs_v1']! as String), {
        'provider-a': {'id': 'provider-a', 'apiKey': 'secret'},
      });
      expect(legacy.values, {
        'flutter_log_enabled_v1': true,
        'display_chat_font_scale_v1': 1.2,
        'restore_internal_marker': 'keep',
      });
    },
  );

  test(
    'receipt makes a retry cleanup-only and never overwrites newer DB data',
    () async {
      final legacy = FakeLegacyBusinessPreferences({'theme_mode_v1': 'dark'});
      final engine = BusinessMigrationEngine(
        repository: repository,
        legacyPreferences: legacy,
      );
      await engine.run();
      await repository.setPreference('theme_mode_v1', 'light');
      legacy.values['theme_mode_v1'] = 'old-value-returned-after-crash';

      final result = await engine.run();

      expect(result, BusinessMigrationResult.cleanedAfterReceipt);
      expect(await repository.getPreference('theme_mode_v1'), 'light');
      expect(legacy.values, isEmpty);
    },
  );

  test(
    'cleans pre-v3 embedding overrides when the legacy version is missing',
    () async {
      final legacy = FakeLegacyBusinessPreferences({
        'provider_configs_v1': jsonEncode({
          'provider-a': {
            'modelOverrides': {
              'embedding-model': {
                'type': 'embedding',
                'abilities': ['tool'],
                'output': ['text'],
                'tools': ['search'],
                'input': ['text'],
              },
            },
          },
        }),
        'provider_configs_backup_v1': 'obsolete backup',
      });

      await BusinessMigrationEngine(
        repository: repository,
        legacyPreferences: legacy,
      ).run();

      final exported = BusinessSettingsRouter.exportSnapshot(
        await repository.readSnapshot(),
      );
      final providers =
          jsonDecode(exported['provider_configs_v1']! as String)
              as Map<String, dynamic>;
      expect(
        (providers['provider-a'] as Map<String, dynamic>)['modelOverrides'],
        {
          'embedding-model': {
            'type': 'embedding',
            'input': ['text'],
          },
        },
      );
      expect(exported, isNot(contains('migrations_version_v1')));
      expect(exported, isNot(contains('provider_configs_backup_v1')));
      expect(legacy.values, isEmpty);
    },
  );

  test('preserves an explicitly empty legacy instruction list', () async {
    final legacy = FakeLegacyBusinessPreferences({
      'instruction_injections_v1': jsonEncode(const <Object>[]),
    });

    await BusinessMigrationEngine(
      repository: repository,
      legacyPreferences: legacy,
    ).run();

    final store = InstructionInjectionStore(BusinessPreferences(repository));
    expect(await store.getAll(), isEmpty);
  });

  test(
    'cleanup interruption is retryable without repeating migration',
    () async {
      final legacy = FakeLegacyBusinessPreferences({
        'theme_mode_v1': 'dark',
        'app_locale_v1': 'zh-CN',
      })..failRemovalAfter = 1;
      final engine = BusinessMigrationEngine(
        repository: repository,
        legacyPreferences: legacy,
      );

      await expectLater(engine.run(), throwsA(isA<StateError>()));
      expect(await repository.hasMigrationReceipt(), isTrue);
      await repository.setPreference('theme_mode_v1', 'light');

      legacy.failRemovalAfter = null;
      expect(await engine.run(), BusinessMigrationResult.cleanedAfterReceipt);
      expect(await repository.getPreference('theme_mode_v1'), 'light');
      expect(legacy.values, isEmpty);
    },
  );

  test('invalid source fails closed before writing or cleanup', () async {
    final legacy = FakeLegacyBusinessPreferences({
      'assistants_v1': jsonEncode({'not': 'a list'}),
      'theme_mode_v1': 'dark',
    });

    await expectLater(
      BusinessMigrationEngine(
        repository: repository,
        legacyPreferences: legacy,
      ).run(),
      throwsA(isA<FormatException>()),
    );

    expect(await repository.hasMigrationReceipt(), isFalse);
    expect(legacy.values, containsPair('theme_mode_v1', 'dark'));
    expect((await repository.readSnapshot()).preferences, isEmpty);
  });

  test('domain-invalid entity fields fail closed before cleanup', () async {
    final legacy = FakeLegacyBusinessPreferences({
      'assistants_v1': jsonEncode([
        {'id': 'assistant-a', 'temperature': 'hot'},
      ]),
      'theme_mode_v1': 'dark',
    });

    await expectLater(
      BusinessMigrationEngine(
        repository: repository,
        legacyPreferences: legacy,
      ).run(),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'source key',
          'assistants_v1',
        ),
      ),
    );

    expect(await repository.hasMigrationReceipt(), isFalse);
    expect(legacy.values, containsPair('theme_mode_v1', 'dark'));
    expect(legacy.values, contains('assistants_v1'));
    final stored = await repository.readSnapshot();
    expect(stored.preferences, isEmpty);
    expect(stored.entities.values.every((rows) => rows.isEmpty), isTrue);
  });

  test(
    'fresh install records a receipt without seeding provider data',
    () async {
      final legacy = FakeLegacyBusinessPreferences({
        'flutter_log_enabled_v1': false,
      });

      final result = await BusinessMigrationEngine(
        repository: repository,
        legacyPreferences: legacy,
      ).run();

      expect(result, BusinessMigrationResult.freshInstall);
      expect(await repository.hasMigrationReceipt(), isTrue);
      final snapshot = await repository.readSnapshot();
      expect(snapshot.preferences, isEmpty);
      expect(snapshot.entities.values.every((rows) => rows.isEmpty), isTrue);
      expect(legacy.values, {'flutter_log_enabled_v1': false});
    },
  );

  test(
    'assistant decoder failure retains legacy data before migration cleanup',
    () async {
      final source = jsonEncode([
        {
          'id': 'original-id',
          'name': 'Existing',
          'useGradientBackground': 'true',
        },
      ]);
      final legacy = FakeLegacyBusinessPreferences({'assistants_v1': source});
      await expectLater(
        BusinessMigrationEngine(
          repository: repository,
          legacyPreferences: legacy,
        ).run(),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'source',
            'assistants_v1',
          ),
        ),
      );
      expect(legacy.values['assistants_v1'], source);
      expect(await repository.hasMigrationReceipt(), isFalse);
      expect(
        await repository.readEntities(BusinessEntityKind.assistant),
        isEmpty,
      );
    },
  );

  test('routes a complete registered business snapshot without loss', () async {
    const codexCache = '{"version":"0.170.0","checkedAt":1786012880106}';
    final source = <String, Object?>{
      for (final key in BusinessKeyRegistry.preferenceKeys)
        key: switch (key) {
          BusinessKeyRegistry.balanceRefreshIntervalKey => 10,
          BusinessKeyRegistry.balanceRefreshOnReplyKey => true,
          BusinessKeyRegistry.quotaRemainingKey => true,
          _ => 'value:$key',
        },
      for (final kind in BusinessEntityKind.values)
        kind.sourceKey: kind == BusinessEntityKind.provider
            ? jsonEncode({
                'provider-a': {'id': 'provider-a', 'apiKey': 'secret-a'},
                'provider-b': {'id': 'provider-b', 'apiKey': 'secret-b'},
              })
            : jsonEncode([
                if (kind == BusinessEntityKind.memoryEntry)
                  {
                    'id': 'mem_a1b2c3d4',
                    'scope': 'global',
                    'type': 'identity',
                    'content': 'Migrated memory.',
                    'createdAt': 1786012880106000,
                    'updatedAt': 1786012880106000,
                    'opaque': kind.name,
                  }
                else if (kind == BusinessEntityKind.userProfileField)
                  {
                    'id': 'preferred_name',
                    'value': 'Psyche',
                    'updatedAt': 1786012880106000,
                    'opaque': kind.name,
                  }
                else
                  {
                    'id': kind == BusinessEntityKind.assistantMemory
                        ? 1
                        : '${kind.name}-a',
                    if (kind == BusinessEntityKind.assistantMemory)
                      'assistantId': 'assistant-a',
                    if (kind == BusinessEntityKind.searchService)
                      'type': 'bing_local',
                    if (kind == BusinessEntityKind.ttsService) 'kind': 'openai',
                    if (kind == BusinessEntityKind.workspace) 'name': 'Project',
                    if (kind == BusinessEntityKind.skill) ...{
                      'source': 'file',
                      'installedAt': '2026-09-08T00:00:00Z',
                      'updatedAt': '2026-09-08T00:00:00Z',
                    },
                    if (kind == BusinessEntityKind.clientCertificate) ...{
                      'name': 'Client',
                      'data': 'AAEC',
                    },
                    'opaque': kind.name,
                  },
              ]),
      'providers_order_v1': <String>['provider-b', 'provider-a'],
      'pinned_models_v1': <String>['provider-a::model-a'],
      'instruction_injections_active_ids_by_assistant_v1': jsonEncode({
        'assistant-a': <String>['injection-a'],
      }),
      'search_enabled_v1': true,
      'future_string_list_v1': <String>['future-a', 'future-b'],
      'pinned_chat_ids': <String>['discarded'],
      'flutter_log_enabled_v1': true,
      BusinessKeyRegistry.codexClientVersionCacheKey: codexCache,
    };
    final expected = BusinessSettingsRouter.exportSnapshot(
      BusinessSettingsRouter.normalizeAndRoute(source),
    );
    final legacy = FakeLegacyBusinessPreferences(source);

    await BusinessMigrationEngine(
      repository: repository,
      legacyPreferences: legacy,
    ).run();

    final actual = BusinessSettingsRouter.exportSnapshot(
      await repository.readSnapshot(),
    );
    expect(actual, expected);
    expect(
      actual,
      isNot(contains(BusinessKeyRegistry.codexClientVersionCacheKey)),
    );
    expect(legacy.values, <String, Object?>{
      'flutter_log_enabled_v1': true,
      BusinessKeyRegistry.codexClientVersionCacheKey: codexCache,
    });
  });

  test('checkpoints before the first SharedPreferences deletion', () async {
    final events = <String>[];
    final legacy = FakeLegacyBusinessPreferences({
      'theme_mode_v1': 'dark',
      'app_locale_v1': 'zh-CN',
    })..onRemove = (_) => events.add('remove');

    final result = await BusinessMigrationEngine(
      repository: repository,
      legacyPreferences: legacy,
      checkpoint: () async {
        events.add('checkpoint');
        return repository.checkpoint();
      },
    ).run();

    expect(result, BusinessMigrationResult.migrated);
    expect(events.first, 'checkpoint');
    expect(events.skip(1), everyElement('remove'));
    expect(legacy.values, isEmpty);
  });

  test(
    'busy checkpoint keeps source keys across launches until barrier succeeds',
    () async {
      final legacy = FakeLegacyBusinessPreferences({
        'theme_mode_v1': 'dark',
        'app_locale_v1': 'zh-CN',
        'flutter_log_enabled_v1': true,
      });
      var barrierOk = false;
      final engine = BusinessMigrationEngine(
        repository: repository,
        legacyPreferences: legacy,
        checkpoint: () async => barrierOk,
      );

      expect(await engine.run(), BusinessMigrationResult.migrated);
      expect(await repository.hasMigrationReceipt(), isTrue);
      expect(await repository.getPreference('theme_mode_v1'), 'dark');
      expect(legacy.values, {
        'theme_mode_v1': 'dark',
        'app_locale_v1': 'zh-CN',
        'flutter_log_enabled_v1': true,
      });

      expect(await engine.run(), BusinessMigrationResult.deferredCleanup);
      expect(legacy.values, {
        'theme_mode_v1': 'dark',
        'app_locale_v1': 'zh-CN',
        'flutter_log_enabled_v1': true,
      });

      barrierOk = true;
      expect(await engine.run(), BusinessMigrationResult.cleanedAfterReceipt);
      expect(legacy.values, {'flutter_log_enabled_v1': true});
    },
  );

  test(
    'failed checkpoint keeps source keys across launches until barrier succeeds',
    () async {
      final legacy = FakeLegacyBusinessPreferences({
        'theme_mode_v1': 'dark',
        'flutter_log_enabled_v1': true,
      });
      var barrierOk = false;
      final engine = BusinessMigrationEngine(
        repository: repository,
        legacyPreferences: legacy,
        checkpoint: () async {
          if (!barrierOk) {
            throw StateError('injected_checkpoint_failure');
          }
          return true;
        },
      );

      expect(await engine.run(), BusinessMigrationResult.migrated);
      expect(await repository.hasMigrationReceipt(), isTrue);
      expect(legacy.values, {
        'theme_mode_v1': 'dark',
        'flutter_log_enabled_v1': true,
      });

      expect(await engine.run(), BusinessMigrationResult.deferredCleanup);
      expect(legacy.values, {
        'theme_mode_v1': 'dark',
        'flutter_log_enabled_v1': true,
      });

      barrierOk = true;
      expect(await engine.run(), BusinessMigrationResult.cleanedAfterReceipt);
      expect(legacy.values, {'flutter_log_enabled_v1': true});
    },
  );

  test(
    'receipt cleanup requires a durability barrier in the same run',
    () async {
      await repository.writeMigrationReceipt();
      final legacy = FakeLegacyBusinessPreferences({
        'theme_mode_v1': 'dark',
        'flutter_log_enabled_v1': true,
      });

      expect(
        await BusinessMigrationEngine(
          repository: repository,
          legacyPreferences: legacy,
          checkpoint: () async => true,
        ).run(),
        BusinessMigrationResult.cleanedAfterReceipt,
      );
      expect(legacy.values, {'flutter_log_enabled_v1': true});
    },
  );

  test(
    'receipt cleanup retains keys when the barrier is busy or throws',
    () async {
      await repository.writeMigrationReceipt();
      final legacy = FakeLegacyBusinessPreferences({
        'theme_mode_v1': 'dark',
        'app_locale_v1': 'zh-CN',
        'flutter_log_enabled_v1': true,
      });
      final retained = {
        'theme_mode_v1': 'dark',
        'app_locale_v1': 'zh-CN',
        'flutter_log_enabled_v1': true,
      };

      expect(
        await BusinessMigrationEngine(
          repository: repository,
          legacyPreferences: legacy,
          checkpoint: () async => false,
        ).run(),
        BusinessMigrationResult.deferredCleanup,
      );
      expect(legacy.values, retained);

      expect(
        await BusinessMigrationEngine(
          repository: repository,
          legacyPreferences: legacy,
          checkpoint: () async =>
              throw StateError('injected_checkpoint_failure'),
        ).run(),
        BusinessMigrationResult.deferredCleanup,
      );
      expect(legacy.values, retained);

      expect(
        await BusinessMigrationEngine(
          repository: repository,
          legacyPreferences: legacy,
          checkpoint: () async => true,
        ).run(),
        BusinessMigrationResult.cleanedAfterReceipt,
      );
      expect(legacy.values, {'flutter_log_enabled_v1': true});
    },
  );

  test('alreadyComplete does not invoke the durability barrier', () async {
    await repository.writeMigrationReceipt();
    var checkpointCalls = 0;

    final result = await BusinessMigrationEngine(
      repository: repository,
      legacyPreferences: FakeLegacyBusinessPreferences({
        'flutter_log_enabled_v1': true,
      }),
      checkpoint: () async {
        checkpointCalls += 1;
        return true;
      },
    ).run();

    expect(result, BusinessMigrationResult.alreadyComplete);
    expect(checkpointCalls, 0);
  });
}

final class FakeLegacyBusinessPreferences implements LegacyBusinessPreferences {
  FakeLegacyBusinessPreferences(Map<String, Object?> initial)
    : values = Map<String, Object?>.from(initial);

  final Map<String, Object?> values;
  int? failRemovalAfter;
  void Function(String key)? onRemove;
  int _removalCount = 0;

  @override
  Future<Map<String, Object?>> snapshot() async =>
      Map<String, Object?>.from(values);

  @override
  Future<void> remove(String key) async {
    final failureThreshold = failRemovalAfter;
    if (failureThreshold != null && _removalCount >= failureThreshold) {
      throw StateError('injected_cleanup_failure');
    }
    _removalCount++;
    onRemove?.call(key);
    values.remove(key);
  }
}
