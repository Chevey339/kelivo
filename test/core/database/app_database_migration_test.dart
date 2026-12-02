import 'dart:io';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/database/database_installation_gate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  test(
    'installation gate creates and validates only the current schema',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'kelivo_current_schema_',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });

      await DatabaseInstallationGate.ensureReady(appDataDirectory: directory);

      final file = File(p.join(directory.path, AppDatabase.databaseFileName));
      final installed = ChatDatabaseRepository.inspectInstalledDatabase(file);
      expect(installed.schemaVersion, AppDatabase.currentSchemaVersion);
      expect(installed.databaseId, isNotEmpty);
    },
  );

  test(
    'installation gate rejects every unpublished SQLite schema without mutation',
    () async {
      const unpublished = <int>[
        4,
        AppDatabase.currentSchemaVersion + 1,
        AppDatabase.currentSchemaVersion + 2,
        42,
      ];
      for (final schemaVersion in unpublished) {
        expect(
          AppDatabase.publishedSchemaVersions,
          isNot(contains(schemaVersion)),
        );
        final directory = await Directory.systemTemp.createTemp(
          'kelivo_reject_schema_${schemaVersion}_',
        );
        addTearDown(() async {
          if (await directory.exists()) {
            await directory.delete(recursive: true);
          }
        });
        final file = File(p.join(directory.path, AppDatabase.databaseFileName));
        final database = sqlite.sqlite3.open(file.path);
        database.execute('CREATE TABLE intermediate_only (value TEXT);');
        database.userVersion = schemaVersion;
        database.close();
        final originalBytes = await file.readAsBytes();

        await expectLater(
          DatabaseInstallationGate.ensureReady(appDataDirectory: directory),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              schemaVersion > AppDatabase.currentSchemaVersion
                  ? 'database_schema_too_new'
                  : 'database_schema_version',
            ),
          ),
        );

        expect(await file.readAsBytes(), originalBytes);
        final after = sqlite.sqlite3.open(
          file.path,
          mode: sqlite.OpenMode.readOnly,
        );
        try {
          expect(after.userVersion, schemaVersion);
          expect(
            after.select(
              "SELECT name FROM sqlite_master WHERE type='table' AND name=?;",
              ['intermediate_only'],
            ),
            hasLength(1),
          );
        } finally {
          after.close();
        }
        expect(
          await directory
              .list()
              .where(
                (e) => e.path.contains(
                  ChatDatabaseRepository.premigrationBackupPrefix,
                ),
              )
              .isEmpty,
          isTrue,
        );
      }
    },
  );

  test(
    'an installed database is rejected when a business table is missing',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'kelivo_missing_business_table_',
      );
      addTearDown(() async {
        if (await directory.exists()) await directory.delete(recursive: true);
      });
      final file = File(p.join(directory.path, AppDatabase.databaseFileName));
      final database = AppDatabase.open(file: file);
      await database.customSelect('SELECT 1;').getSingle();
      await database.close();

      final raw = sqlite.sqlite3.open(file.path);
      raw.execute('DROP TABLE preference_rows;');
      raw.close();

      expect(
        () => ChatDatabaseRepository.inspectInstalledDatabase(file),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'required_tables',
          ),
        ),
      );
    },
  );
}
