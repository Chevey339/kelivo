import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/database/database_installation_gate.dart';
import 'package:Kelivo/core/database/schema_migrations.dart';

import 'generated_schema/schema.dart';
import 'generated_schema/schema_v1.dart' as v1;
import 'generated_schema/schema_v2.dart' as v2;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory workspace;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('schema-migrations-test');
  });

  tearDown(() async {
    if (await workspace.exists()) {
      await workspace.delete(recursive: true);
    }
  });

  File databasePath() =>
      File('${workspace.path}/${AppDatabase.databaseFileName}');

  /// Writes a real schema-1 database containing one conversation and returns it.
  Future<File> createV1Database({String conversationId = 'conv-1'}) async {
    final file = databasePath();
    final database = v1.DatabaseAtV1(NativeDatabase(file));
    try {
      await database.customStatement('PRAGMA user_version = 1;');
      await database.customStatement(
        'INSERT INTO conversation_rows '
        '(id, title, created_at, updated_at, is_pinned, truncate_index, '
        'version_selections_json, last_summarized_message_count, '
        'chat_suggestions_json, last_memory_extracted_order) '
        "VALUES ('$conversationId', 'Legacy chat', 1, 2, 0, -1, '{}', 0, "
        "'[]', -1);",
      );
    } finally {
      await database.close();
    }
    // NativeDatabase leaves the file in WAL mode; fold it back so the tests
    // below see a self-contained database, exactly like a shipped one.
    final raw = sqlite.sqlite3.open(file.path);
    try {
      raw.execute('PRAGMA wal_checkpoint(TRUNCATE);');
      raw.select('PRAGMA journal_mode = DELETE;');
    } finally {
      raw.close();
    }
    return file;
  }

  List<String> columnsOf(File file, String table) {
    final raw = sqlite.sqlite3.open(file.path, mode: sqlite.OpenMode.readOnly);
    try {
      return raw
          .select('PRAGMA table_info($table);')
          .map((row) => row['name'] as String)
          .toList(growable: false);
    } finally {
      raw.close();
    }
  }

  test('upgrades a schema 1 file to the current schema in place', () async {
    final file = await createV1Database();
    final before = columnsOf(file, 'conversation_rows');
    expect(before, isNot(contains('chat_model_provider')));

    final outcome = await SchemaMigrations.upgradeFileInPlace(file);

    expect(outcome.fromVersion, 1);
    expect(outcome.toVersion, AppDatabase.currentSchemaVersion);
    expect(outcome.upgraded, isTrue);
    expect(
      SchemaMigrations.readSchemaVersion(file),
      AppDatabase.currentSchemaVersion,
    );
    expect(columnsOf(file, 'conversation_rows'), [
      ...before,
      'chat_model_provider',
      'chat_model_id',
      'extras_json',
    ]);

    final raw = sqlite.sqlite3.open(file.path, mode: sqlite.OpenMode.readOnly);
    try {
      final rows = raw.select('SELECT * FROM conversation_rows;');
      expect(rows, hasLength(1));
      expect(rows.single['id'], 'conv-1');
      expect(rows.single['chat_model_provider'], isNull);
      expect(rows.single['chat_model_id'], isNull);
      expect(rows.single['extras_json'], '{}');
    } finally {
      raw.close();
    }
  });

  test(
    'a later migration failure rolls back earlier DDL and version writes',
    () async {
      final file = await createV1Database();
      final before = columnsOf(file, 'conversation_rows');
      final db = sqlite.sqlite3.open(file.path);
      db.execute('CREATE TABLE generation_topic_rows (id TEXT PRIMARY KEY)');
      db.close();

      await expectLater(
        SchemaMigrations.upgradeFileInPlace(file),
        throwsA(
          predicate(
            (error) => error.toString().contains('no such column: updated_at'),
          ),
        ),
      );
      expect(SchemaMigrations.readSchemaVersion(file), 1);
      expect(columnsOf(file, 'conversation_rows'), before);
      expect(columnsOf(file, 'gen_ui_surface_state_rows'), isEmpty);
    },
  );

  test(
    'resumes partially applied legacy DDL with newer chat data intact',
    () async {
      final file = await createV1Database();
      await file.copy('${file.path}.premigrate-v1');
      final db = sqlite.sqlite3.open(file.path);
      db.execute(
        'ALTER TABLE conversation_rows ADD COLUMN chat_model_provider TEXT',
      );
      db.execute(
        "UPDATE conversation_rows SET title = 'After the backup', chat_model_provider = 'local'",
      );
      db.close();

      final receipt = await DatabaseInstallationGate.ensureReady(
        appDataDirectory: workspace,
      );
      expect(
        (await DatabaseInstallationGate.ensureReady(
          appDataDirectory: workspace,
        )).databaseId,
        receipt.databaseId,
      );
      final restored = sqlite.sqlite3.open(
        file.path,
        mode: sqlite.OpenMode.readOnly,
      );
      try {
        expect(restored.userVersion, AppDatabase.currentSchemaVersion);
        final row = restored
            .select('SELECT title, chat_model_provider FROM conversation_rows')
            .single;
        expect(row['title'], 'After the backup');
        expect(row['chat_model_provider'], 'local');
      } finally {
        restored.close();
      }
    },
  );

  test('rejects an incompatible same-name column in an old database', () async {
    final file = await createV1Database();
    final db = sqlite.sqlite3.open(file.path);
    db.execute(
      'ALTER TABLE conversation_rows ADD COLUMN chat_model_provider INTEGER',
    );
    db.close();

    await expectLater(
      SchemaMigrations.upgradeFileInPlace(file),
      throwsA(
        predicate(
          (error) =>
              error.toString().contains('database_migration_column_mismatch'),
        ),
      ),
    );
    expect(SchemaMigrations.readSchemaVersion(file), 1);
    expect(
      columnsOf(file, 'conversation_rows'),
      isNot(contains('chat_model_id')),
    );
  });

  test('upgrades a schema 2 file preserving message rows', () async {
    final file = databasePath();
    final database = v2.DatabaseAtV2(NativeDatabase(file));
    try {
      await database.customStatement('PRAGMA user_version = 2;');
      await database.customStatement(
        'INSERT INTO conversation_rows '
        '(id, title, created_at, updated_at, is_pinned, truncate_index, '
        'version_selections_json, last_summarized_message_count, '
        'chat_suggestions_json, last_memory_extracted_order) '
        "VALUES ('conv-2', 'Schema 2 chat', 1, 2, 0, -1, '{}', 0, '[]', -1);",
      );
      await database.customStatement(
        'INSERT INTO message_rows '
        '(id, conversation_id, role, timestamp, is_streaming, version, '
        'message_order) '
        "VALUES ('msg-1', 'conv-2', 'user', 3, 0, 0, 0);",
      );
    } finally {
      await database.close();
    }
    final checkpoint = sqlite.sqlite3.open(file.path);
    try {
      checkpoint.execute('PRAGMA wal_checkpoint(TRUNCATE);');
      checkpoint.select('PRAGMA journal_mode = DELETE;');
    } finally {
      checkpoint.close();
    }

    final outcome = await SchemaMigrations.upgradeFileInPlace(file);

    expect(outcome.fromVersion, 2);
    expect(outcome.toVersion, AppDatabase.currentSchemaVersion);
    expect(outcome.upgraded, isTrue);

    final raw = sqlite.sqlite3.open(file.path, mode: sqlite.OpenMode.readOnly);
    try {
      final message = raw.select('SELECT * FROM message_rows;').single;
      expect(message['id'], 'msg-1');
      // v3 columns arrive with their documented defaults: updated_at null
      // (reads as "= timestamp"), sender_id null, extras_json '{}'.
      expect(message['updated_at'], isNull);
      expect(message['sender_id'], isNull);
      expect(message['extras_json'], '{}');
      for (final table in ['tombstone_rows', 'extension_entity_rows']) {
        expect(
          raw.select(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?;",
            [table],
          ),
          hasLength(1),
        );
        expect(raw.select('SELECT * FROM $table;'), isEmpty);
      }
      // stepByStep does not create indexes automatically; prove the migration
      // step remembered to.
      expect(
        raw.select(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name = ?;",
          ['idx_extension_entities_kind_order'],
        ),
        hasLength(1),
      );
    } finally {
      raw.close();
    }
  });

  for (final (version, oldIndex) in [
    (5, null),
    (5, "(target_revision_id) WHERE state = 'streaming'"),
    (6, null),
    (6, '(target_revision_id)'),
  ]) {
    test('schema $version indexes branch deletion before opening a timeline '
        '(old index: ${oldIndex ?? 'absent'})', () async {
      const index = 'idx_timeline_generation_target';
      final file = databasePath();
      final legacy = GeneratedHelper().databaseForVersion(
        NativeDatabase(file),
        version,
      );
      try {
        await legacy.customStatement('PRAGMA user_version = $version');
        await legacy.customStatement('''
            INSERT INTO conversation_rows(id, title, created_at, updated_at)
            VALUES ('parent', 'Parent', 1, 1), ('branch', 'Branch', 1, 1)
          ''');
        await legacy.customStatement('''
            INSERT INTO message_rows(id, conversation_id, role, timestamp, message_order)
            VALUES ('p', 'parent', 'assistant', 1, 0), ('b', 'branch', 'assistant', 1, 0)
          ''');
        await legacy.customStatement('''
            INSERT INTO generation_run_rows(id, conversation_id, target_revision_id,
              state, created_at, updated_at, terminal_at)
            VALUES ('run', 'parent', 'p', 'completed', 1, 1, 1)
          ''');
        if (oldIndex != null) {
          await legacy.customStatement(
            'CREATE INDEX $index ON generation_run_rows $oldIndex',
          );
        }
      } finally {
        await legacy.close();
      }

      await SchemaMigrations.upgradeFileInPlace(file);
      // Restore discards the timeline's derived objects after migration.
      await ChatDatabaseRepository.prepareSnapshotForRestore(file);

      final raw = sqlite.sqlite3.open(file.path);
      try {
        raw.execute('PRAGMA foreign_keys = ON');
        final lookups = raw
            .select(
              'EXPLAIN QUERY PLAN DELETE FROM message_rows WHERE id = ?',
              ['b'],
            )
            .map((row) => row['detail'] as String)
            .where((detail) => detail.contains('generation_run_rows'));
        expect(lookups, hasLength(1));
        expect(lookups.single, startsWith('SEARCH generation_run_rows'));
        expect(lookups.single, contains(index));

        raw.execute("DELETE FROM conversation_rows WHERE id = 'branch'");
        expect(raw.select('SELECT id FROM message_rows').single['id'], 'p');
        expect(
          raw.select('SELECT id FROM generation_run_rows').single['id'],
          'run',
        );
        expect(raw.select('PRAGMA foreign_key_check'), isEmpty);
      } finally {
        raw.close();
      }
    });
  }

  test('migrated shape matches a freshly created database', () async {
    final file = await createV1Database();
    final database = AppDatabase(AppDatabase.upgradeExecutor(file));
    try {
      await verifier.migrateAndValidate(
        database,
        AppDatabase.currentSchemaVersion,
        options: const ValidationOptions(validateDropped: true),
      );
    } finally {
      await database.close();
    }
  });

  test(
    'schema 8 chat charges and day totals survive the media ledger upgrade',
    () async {
      final file = databasePath();
      final legacy = GeneratedHelper().databaseForVersion(
        NativeDatabase(file),
        8,
      );
      try {
        await legacy.customStatement('PRAGMA user_version = 8');
        await legacy.customStatement('''
        INSERT INTO usage_event_rows(timestamp, local_day, purpose, provider_id, model_id, input_tokens, cost_micros, currency)
        VALUES (1, 20261130, 'chat', 'p', 'm', 123, 456, 'USD')
      ''');
        await legacy.customStatement('''
        INSERT INTO usage_day_rows(local_day, purpose, provider_id, model_id, assistant_id, currency, requests, input_tokens, cost_micros)
        VALUES (20261130, 'chat', 'p', 'm', '', 'USD', 1, 123, 456)
      ''');
      } finally {
        await legacy.close();
      }
      await SchemaMigrations.upgradeFileInPlace(file);
      final db = AppDatabase.open(file: file);
      try {
        final event = await db.select(db.usageEventRows).getSingle();
        expect(
          (event.inputTokens, event.costMicros, event.currency),
          (123, 456, 'USD'),
        );
        expect((event.mediaRequestId, event.mediaUsageJson), (null, null));
        final day = await db.select(db.usageDayRows).getSingle();
        expect((day.requests, day.inputTokens, day.costMicros), (1, 123, 456));
        expect((day.imageCount, day.videoCount, day.videoSeconds), (0, 0, 0.0));
      } finally {
        await db.close();
      }
    },
  );

  test('upgrading is idempotent and does not rewrite a current file', () async {
    final file = await createV1Database();
    await SchemaMigrations.upgradeFileInPlace(file);
    final bytes = await file.readAsBytes();

    final second = await SchemaMigrations.upgradeFileInPlace(file);

    expect(second.upgraded, isFalse);
    expect(second.fromVersion, AppDatabase.currentSchemaVersion);
    expect(await file.readAsBytes(), bytes);
  });

  test('rejects an unpublished schema without touching the file', () async {
    final file = await createV1Database();
    final raw = sqlite.sqlite3.open(file.path);
    try {
      raw.userVersion = AppDatabase.currentSchemaVersion + 1;
    } finally {
      raw.close();
    }
    final bytes = await file.readAsBytes();

    await expectLater(
      SchemaMigrations.upgradeFileInPlace(file),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'database_schema_version',
        ),
      ),
    );
    expect(await file.readAsBytes(), bytes);
  });

  group('migrateInstalledDatabase', () {
    test('upgrades and leaves no pre-migration copy behind', () async {
      final file = await createV1Database();

      final outcome = await ChatDatabaseRepository.migrateInstalledDatabase(
        file,
      );

      expect(outcome.fromVersion, 1);
      expect(outcome.upgraded, isTrue);
      expect(
        ChatDatabaseRepository.inspectInstalledDatabase(
          file,
          validateContents: true,
        ).schemaVersion,
        AppDatabase.currentSchemaVersion,
      );
      expect(
        await workspace
            .list()
            .where(
              (e) => e.path.contains(
                ChatDatabaseRepository.premigrationBackupPrefix,
              ),
            )
            .isEmpty,
        isTrue,
      );
    });

    test('a current-schema file is validated without being written', () async {
      final file = await createV1Database();
      await SchemaMigrations.upgradeFileInPlace(file);
      final modified = await file.lastModified();
      final bytes = await file.readAsBytes();

      final outcome = await ChatDatabaseRepository.migrateInstalledDatabase(
        file,
      );

      expect(outcome.upgraded, isFalse);
      expect(await file.readAsBytes(), bytes);
      expect(await file.lastModified(), modified);
    });

    test('rolls back to the original file when validation fails', () async {
      final file = await createV1Database();
      // Post-migration validation requires every table; dropping one makes the
      // upgraded database fail _validateRawStructure.
      final raw = sqlite.sqlite3.open(file.path);
      try {
        raw.execute('DROP TABLE preference_rows;');
        raw.execute('PRAGMA wal_checkpoint(TRUNCATE);');
      } finally {
        raw.close();
      }
      final bytes = await file.readAsBytes();

      await expectLater(
        ChatDatabaseRepository.migrateInstalledDatabase(file),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'database_migration_failed:1',
          ),
        ),
      );

      expect(SchemaMigrations.readSchemaVersion(file), 1);
      expect(await file.readAsBytes(), bytes);
      expect(
        await workspace
            .list()
            .where(
              (e) => e.path.contains(
                ChatDatabaseRepository.premigrationBackupPrefix,
              ),
            )
            .isEmpty,
        isTrue,
      );
    });
  });

  test('an ordinary open never migrates implicitly', () async {
    final file = await createV1Database();
    final database = AppDatabase.open(file: file);

    // The guard runs in drift's worker isolate, so the StateError arrives
    // wrapped in a DriftRemoteException.
    await expectLater(
      database.customSelect('SELECT 1;').getSingle(),
      throwsA(
        predicate(
          (e) => e.toString().contains('database_schema_version'),
          'reports database_schema_version',
        ),
      ),
    );
    await database.close();
    expect(SchemaMigrations.readSchemaVersion(file), 1);
  });
}
