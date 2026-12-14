import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/business_data.dart';
import 'package:Kelivo/core/database/business_repository.dart';
import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/database/business_restore_service.dart';
import 'package:Kelivo/core/database/business_settings_router.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/database/media_repository.dart';
import 'package:Kelivo/core/models/backup.dart';
import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/backup/backup_cancel_token.dart';
import 'package:Kelivo/core/services/backup/backup_task_progress.dart';
import 'package:Kelivo/core/services/backup/data_sync.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/utils/app_directories.dart';
import 'package:Kelivo/utils/kelivo_file_uri.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.root, {this.separateDirectories = false});
  final String root;
  final bool separateDirectories;
  @override
  Future<String?> getApplicationSupportPath() async =>
      separateDirectories ? '$root/Library/Application Support' : root;
  @override
  Future<String?> getApplicationDocumentsPath() async =>
      separateDirectories ? '$root/Documents' : root;
  @override
  Future<String?> getTemporaryPath() async => '$root/tmp';
}

class _SnapshotChat extends ChatService {
  _SnapshotChat(this.file);
  final File file;
  int fullSnapshots = 0;

  @override
  Future<ChatDatabaseSnapshotInfo> createBackupDatabaseSnapshot(
    File destinationFile, {
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
    bool recovery = false,
    Duration timeout = const Duration(minutes: 10),
  }) {
    fullSnapshots++;
    return ChatDatabaseRepository.createConsistentSnapshot(
      sourceFile: file,
      destinationFile: destinationFile,
    );
  }
}

class _MergingChat extends ChatService {
  _MergingChat(this.repository);
  final ChatDatabaseRepository repository;

  @override
  Future<BackupMergeReport> mergeDatabaseSnapshot(File snapshotFile) =>
      repository.mergeBackupSnapshot(snapshotFile);
}

BackupScope _only(Set<BackupCategory> categories) =>
    BackupScope(excluded: BackupCategory.values.toSet().difference(categories));

Future<void> _addCreation(AppDatabase database, String id) async {
  final repository = MediaRepository(database);
  final date = DateTime.utc(2026);
  await repository.enqueue(
    GenerationBatchRowsCompanion.insert(
      id: id,
      providerId: 'provider',
      modelId: 'model',
      mode: MediaMode.image,
      prompt: 'Paint a bird',
      paramsJson: '{}',
      referencesJson: '[]',
      status: GenerationStatus.succeeded,
      source: GenerationSource.workbench,
      createdAt: date,
    ),
  );
  await repository.addItem(
    GenerationItemRow(
      id: '$id-image',
      batchId: id,
      ordinal: 0,
      mode: MediaMode.image,
      path: 'kelivo-file:///generations/$id/image.png',
      mime: 'image/png',
      byteSize: 3,
      favorite: false,
      status: GenerationItemStatus.ready,
      createdAt: date,
    ),
  );
}

Map<String, Object?> _fixture(String prefix) => {
  'provider_configs_v1': jsonEncode({
    prefix: {'id': prefix, 'apiKey': '$prefix-provider-secret'},
  }),
  'providers_order_v1': [prefix],
  BusinessKeyRegistry.modelSelectorCollapsedGroupsKey: [prefix, ''],
  BusinessKeyRegistry.subagentModelsKey: jsonEncode([
    [prefix, 'chat'],
  ]),
  'assistants_v1': jsonEncode([
    {'id': prefix, 'name': '$prefix assistant'},
  ]),
  'orphaned_conversations_assistant_id_v1': prefix,
  'mcp_servers_v1': jsonEncode([
    {'id': prefix, 'name': '$prefix MCP'},
  ]),
  'world_books_v1': jsonEncode([
    {'id': prefix, 'name': '$prefix book'},
  ]),
  'world_books_grouping_v1': jsonEncode({
    'names': {'$prefix-group': '$prefix folder'},
    'memberships': {prefix: '$prefix-group'},
  }),
  'skills_v1': jsonEncode([
    {
      'id': prefix,
      'source': 'local',
      'installedAt': '2026-01-01T00:00:00Z',
      'updatedAt': '2026-01-01T00:00:00Z',
    },
  ]),
  'workspaces_v1': jsonEncode([
    {'id': prefix, 'name': prefix, 'kind': 'managed'},
  ]),
  'quick_phrases_v1': jsonEncode([
    {'id': prefix, 'content': '$prefix phrase'},
  ]),
  'instruction_injections_v1': jsonEncode([
    {'id': prefix, 'content': '$prefix prompt'},
  ]),
  'search_services_v1': jsonEncode([
    {'id': prefix, 'type': 'tavily', 'apiKey': '$prefix search'},
  ]),
  'tts_services_v1': jsonEncode([
    {'id': prefix, 'apiKey': '$prefix speech'},
  ]),
  'memory_entries_v1': jsonEncode([
    {
      'id': prefix,
      'scope': 'global',
      'type': 'identity',
      'content': '$prefix memory',
      'createdAt': 1786012880106000,
      'updatedAt': 1786012880106000,
    },
  ]),
  'environment_variables_v1': jsonEncode([
    {'name': prefix.toUpperCase(), 'value': '$prefix-env-secret'},
  ]),
  'theme_mode_v1': prefix == 'source' ? 'dark' : 'light',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late AppDatabase source;
  late AppDatabase target;
  late BusinessRepository sourceRepository;
  late BusinessRepository targetRepository;
  late DataSync exporter;
  late _SnapshotChat sourceChat;
  late DataSync importer;
  late PathProviderPlatform previousPaths;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('kelivo_backup_scope_');
    previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(root.path);
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Kelivo',
      packageName: 'Kelivo',
      version: 'test',
      buildNumber: '1',
      buildSignature: 'test',
    );
    source = AppDatabase.open(file: File('${root.path}/source.db'));
    target = AppDatabase.open(file: File('${root.path}/kelivo.db'));
    sourceRepository = BusinessRepository(source);
    targetRepository = BusinessRepository(target);
    await BusinessRestoreService(
      sourceRepository,
    ).overwrite(_fixture('source'));
    await BusinessRestoreService(targetRepository).overwrite(_fixture('local'));
    sourceChat = _SnapshotChat(File('${root.path}/source.db'));
    exporter = DataSync(
      chatService: sourceChat,
      businessRepository: sourceRepository,
    );
    importer = DataSync(
      chatService: ChatService(),
      businessRepository: targetRepository,
    );
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    SandboxPathResolver.debugSetDirs();
    await source.close();
    await target.close();
    PathProviderPlatform.instance = previousPaths;
    await root.delete(recursive: true);
  });

  test(
    'creations and files include only published draft attachments',
    () async {
      await _addCreation(source, 'topic');
      final upload = await Directory('${root.path}/upload').create();
      const prefix = 'draft-12345678-1234-1234-1234-123456789abc';
      for (final suffix in ['1.txt', '2.txt']) {
        await File('${upload.path}/$prefix-$suffix').writeAsString(suffix);
      }
      await ExtensionEntityStore(source).upsert(
        'composerPublishedFile',
        'kelivo-file:///upload/$prefix-1.txt',
        {},
      );
      final backup = await exporter.prepareBackupFile(
        WebDavConfig(
          scope: _only({BackupCategory.creations, BackupCategory.files}),
        ),
      );
      final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
      try {
        expect(
          archive.findFile('upload/$prefix-1.txt')!.readBytes(),
          utf8.encode('1.txt'),
        );
        expect(archive.findFile('upload/$prefix-2.txt'), isNull);
        expect(sourceChat.fullSnapshots, 0);
      } finally {
        archive.clearSync();
        await DataSync.cleanupTemporaryBackupFile(backup);
      }
    },
  );

  test(
    'creation export reads the committed snapshot during a concurrent write',
    () async {
      await _addCreation(source, 'current');
      final writer = sqlite.sqlite3.open('${root.path}/source.db');
      try {
        writer.execute('BEGIN IMMEDIATE');
        writer.execute(
          "UPDATE generation_batch_rows SET prompt = 'uncommitted'",
        );
        await source.customStatement('PRAGMA busy_timeout = 100');
        final media = MediaRepository(target);
        await MediaRepository(source).copyToBackup(media);
        expect((await media.batch('current'))!.prompt, 'Paint a bird');
      } finally {
        writer.close();
      }
    },
  );

  test(
    'creation export rejects invalid raw values before copying them',
    () async {
      await _addCreation(source, 'invalid');
      await source.customStatement('PRAGMA ignore_check_constraints = ON');
      try {
        await source.customStatement(
          'UPDATE generation_item_rows SET favorite = 2',
        );
      } finally {
        await source.customStatement('PRAGMA ignore_check_constraints = OFF');
      }
      final media = MediaRepository(target);
      await expectLater(
        MediaRepository(source).copyToBackup(media),
        throwsStateError,
      );
      expect(await media.hasCreations, isFalse);
    },
  );

  test(
    'file-backed creation snapshots read independently of the chat writer',
    () async {
      await _addCreation(source, 'current');
      final media = MediaRepository(target);
      await source.transaction(() async {
        await source.customStatement(
          "UPDATE generation_batch_rows SET prompt = 'pending'",
        );
        await MediaRepository(source).copyToBackup(media);
        expect((await media.batch('current'))!.prompt, 'Paint a bird');
      });
      expect(
        (await MediaRepository(source).batch('current'))!.prompt,
        'pending',
      );
    },
  );

  for (final mode in RestoreMode.values) {
    test('creations-only $mode restores both metadata and files', () async {
      final chat = ChatService(
        existingRepository: ChatDatabaseRepository(target),
      );
      try {
        final sourceContent = Directory('${root.path}/source-content');
        PathProviderPlatform.instance = _Paths(sourceContent.path);
        await _addCreation(source, 'incoming');
        await source.customStatement(
          "UPDATE generation_item_rows SET id='image' WHERE batch_id='incoming'",
        );
        await ExtensionEntityStore(source).upsert(
          'contextCompressionTask',
          'chat-only',
          {'summary': 'Private chat summary'},
        );
        final incoming = File(
          '${sourceContent.path}/generations/incoming/image.png',
        );
        await incoming.parent.create(recursive: true);
        await incoming.writeAsString('new');
        await File(
          '${incoming.parent.path}/unfinished.part',
        ).writeAsString('pending');
        final backup = await exporter.prepareBackupFile(
          WebDavConfig(scope: _only({BackupCategory.creations})),
        );
        expect(sourceChat.fullSnapshots, 0);
        final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
        final snapshot = AppDatabase.open(
          file: await File(
            '${root.path}/creations.db',
          ).writeAsBytes(archive.findFile('database/kelivo.db')!.readBytes()!),
        );
        try {
          expect(
            await snapshot.select(snapshot.extensionEntityRows).get(),
            isEmpty,
          );
        } finally {
          await snapshot.close();
        }
        await expectLater(
          DataSync.inspectRecoverySnapshot(backup),
          throwsFormatException,
        );
        expect(archive.findFile('generations/incoming/image.png'), isNotNull);
        expect(
          archive.findFile('generations/incoming/unfinished.part'),
          isNull,
        );

        PathProviderPlatform.instance = _Paths(root.path);
        await _addCreation(target, 'local');
        final local = File('${root.path}/generations/local/image.png');
        await local.parent.create(recursive: true);
        await local.writeAsString('old');
        final oldIncoming = File('${root.path}/generations/incoming/image.png');
        if (mode == RestoreMode.overwrite) {
          await _addCreation(target, 'incoming');
          await oldIncoming.parent.create(recursive: true);
          await oldIncoming.writeAsString('old version');
        }
        final sync = DataSync(
          chatService: chat,
          businessRepository: targetRepository,
        );
        await sync.restoreFromLocalFile(
          backup,
          const WebDavConfig(),
          mode: mode,
        );
        final restored = MediaRepository(target);
        final restoredPath = (await restored.itemsForBatch(
          'incoming',
        )).single.path;
        final installed = KelivoFileUri.resolveToAbsolute(
          restoredPath,
          root: root.path,
        )!;
        expect(await File(installed).readAsString(), 'new');
        expect(await oldIncoming.exists(), mode == RestoreMode.merge);
        expect(
          await restored.batch('local') != null,
          mode == RestoreMode.merge,
        );
        expect(await local.exists(), mode == RestoreMode.merge);
        expect(await targetRepository.getPreference('theme_mode_v1'), 'light');
        if (mode == RestoreMode.overwrite) {
          // A second device edited the same original, under its pre-restore name.
          PathProviderPlatform.instance = _Paths(sourceContent.path);
          await _addCreation(source, 'edit');
          const oldUri = 'kelivo-file:///generations/incoming/image.png';
          await source.customStatement(
            'UPDATE generation_batch_rows SET references_json=? WHERE id=?',
            [
              jsonEncode([
                {'path': oldUri, 'role': 'image'},
              ]),
              'edit',
            ],
          );
          final updated = await exporter.prepareBackupFile(
            WebDavConfig(scope: _only({BackupCategory.creations})),
          );
          PathProviderPlatform.instance = _Paths(root.path);
          await sync.restoreFromLocalFile(
            updated,
            const WebDavConfig(),
            mode: RestoreMode.merge,
          );
          final edit = await restored.batch('edit');
          expect(
            (jsonDecode(edit!.referencesJson) as List).single['path'],
            restoredPath,
          );
          expect(await oldIncoming.exists(), isFalse);
          await restored.deleteItem('image');
          await File(installed).delete();
          expect(
            (jsonDecode((await restored.batch('edit'))!.referencesJson) as List)
                .single['unavailable'],
            true,
          );
          await sync.restoreFromLocalFile(
            updated,
            const WebDavConfig(),
            mode: RestoreMode.merge,
          );
          final revived =
              (jsonDecode((await restored.batch('edit'))!.referencesJson)
                      as List)
                  .single;
          expect(revived['path'], oldUri);
          expect(revived['unavailable'], isNot(true));
          expect(await restored.ownsImage(oldUri), isTrue);
        }
      } finally {
        await chat.close();
        chat.dispose();
      }
    });
  }

  test(
    'explicit empty creation backup clears local creations on overwrite',
    () async {
      final chat = ChatService(
        existingRepository: ChatDatabaseRepository(target),
      );
      try {
        final scope = _only({BackupCategory.creations});
        final backup = await exporter.prepareBackupFile(
          WebDavConfig(scope: scope),
        );
        final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
        expect(archive.findFile('database/kelivo.db'), isNull);
        await _addCreation(target, 'local');
        final asset = File('${root.path}/generations/local/image.png');
        await asset.parent.create(recursive: true);
        await asset.writeAsString('old');
        final sync = DataSync(
          chatService: chat,
          businessRepository: targetRepository,
        );
        await sync.restoreFromLocalFile(backup, const WebDavConfig());
        expect(await MediaRepository(target).hasCreations, isFalse);
        expect(await asset.exists(), isFalse);
      } finally {
        await chat.close();
        chat.dispose();
      }
    },
  );

  test(
    'excluding creations removes rows and assets from a chat backup',
    () async {
      await _addCreation(source, 'incoming');
      final asset = File('${root.path}/generations/incoming/image.png');
      await asset.parent.create(recursive: true);
      await asset.writeAsString('new');
      final backup = await exporter.prepareBackupFile(
        const WebDavConfig(
          scope: BackupScope(excluded: {BackupCategory.creations}),
        ),
      );
      final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
      expect(archive.findFile('generations/incoming/image.png'), isNull);
      final snapshot = File('${root.path}/exported.db');
      await snapshot.writeAsBytes(
        archive.findFile('database/kelivo.db')!.readBytes()!,
      );
      final database = AppDatabase.open(file: snapshot);
      try {
        expect(await MediaRepository(database).hasCreations, isFalse);
      } finally {
        await database.close();
      }
    },
  );

  for (final platform in [
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.macOS,
  ]) {
    for (final mode in RestoreMode.values) {
      test(
        '$platform $mode restores avatars and backgrounds into a new container',
        () async {
          debugDefaultTargetPlatformOverride = platform;
          PathProviderPlatform.instance = _Paths(
            '${root.path}/old-container',
            separateDirectories: true,
          );
          final oldContent = await AppDirectories.getContentDirectory();
          final assets = {
            'avatars/user.png': 'user-avatar',
            'avatars/assistant.png': 'assistant-avatar',
            'avatars/provider.png': 'provider-avatar',
            'avatars/model.png': 'model-avatar',
            'images/background.png': 'assistant-background',
          };
          for (final entry in assets.entries) {
            final asset = File('${oldContent.path}/${entry.key}');
            await asset.parent.create(recursive: true);
            await asset.writeAsString(entry.value);
          }
          await BusinessRestoreService(sourceRepository).overwrite({
            ..._fixture('source'),
            'avatar_type': 'file',
            'avatar_value': '${oldContent.path}/avatars/user.png',
            'assistants_v1': jsonEncode([
              {
                'id': 'source',
                'name': 'Assistant',
                'avatar': '${oldContent.path}/avatars/assistant.png',
                'background': '${oldContent.path}/images/background.png',
              },
            ]),
            'provider_configs_v1': jsonEncode({
              'source': {
                'id': 'source',
                'avatarType': 'file',
                'avatarValue': '${oldContent.path}/avatars/provider.png',
                'modelOverrides': {
                  'model': {
                    'avatar': {
                      'type': 'file',
                      'value': '${oldContent.path}/avatars/model.png',
                    },
                  },
                },
              },
            }),
          });
          final scope = _only({
            BackupCategory.files,
            BackupCategory.assistants,
            BackupCategory.providers,
            BackupCategory.settings,
          });
          final stagedBackup = await exporter.prepareBackupFile(
            WebDavConfig(scope: scope),
          );
          final backup = File('${root.path}/exported.zip');
          await DataSync.completeLocalFileExport(
            exported: stagedBackup,
            persist: (file) => file.copy(backup.path),
          );
          final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
          for (final entry in assets.entries) {
            expect(
              utf8.decode(archive.findFile(entry.key)!.readBytes()!),
              entry.value,
            );
          }
          // Simulate uninstalling the old app: original absolute paths no longer exist.
          await oldContent.delete(recursive: true);
          PathProviderPlatform.instance = _Paths(
            '${root.path}/new-container',
            separateDirectories: true,
          );
          await SandboxPathResolver.init();
          await importer.restoreFromLocalFile(
            backup,
            WebDavConfig(scope: scope),
            mode: mode,
          );
          final newContent = await AppDirectories.getContentDirectory();
          for (final entry in assets.entries) {
            expect(
              await File('${newContent.path}/${entry.key}').readAsString(),
              entry.value,
            );
          }
          final preferences = BusinessPreferences(targetRepository);
          await preferences.load();
          final assistants = AssistantProvider(preferences: preferences);
          await assistants.loaded;
          addTearDown(assistants.dispose);
          final assistant = assistants.assistants.singleWhere(
            (a) => a.id == 'source',
          );
          expect(assistant.avatar, '${newContent.path}/avatars/assistant.png');
          expect(
            assistant.background,
            '${newContent.path}/images/background.png',
          );
          expect(
            SandboxPathResolver.fix(preferences.getString('avatar_value')!),
            '${newContent.path}/avatars/user.png',
          );
          final providers =
              jsonDecode(preferences.getString('provider_configs_v1')!) as Map;
          expect(
            SandboxPathResolver.fix(
              providers['source']['avatarValue'] as String,
            ),
            '${newContent.path}/avatars/provider.png',
          );
          expect(
            SandboxPathResolver.fix(
              providers['source']['modelOverrides']['model']['avatar']['value']
                  as String,
            ),
            '${newContent.path}/avatars/model.png',
          );
        },
      );
    }
  }

  test(
    'all categories default on and both remote configs persist selection',
    () {
      expect(const WebDavConfig().scope.excluded, isEmpty);
      expect(const S3Config().scope.excluded, isEmpty);
      final scope = _only({
        BackupCategory.mcp,
        BackupCategory.environmentVariables,
      });
      expect(
        WebDavConfig.fromPreference(
          WebDavConfig(scope: scope).toJsonString(),
        ).scope.excluded,
        scope.excluded,
      );
      expect(
        S3Config.fromPreference(
          S3Config(scope: scope).toJsonString(),
        ).scope.excluded,
        scope.excluded,
      );
    },
  );

  test(
    'file export honors an exclusion that survives only in the S3 settings',
    () async {
      const scope = BackupScope(
        excluded: {
          BackupCategory.chats,
          BackupCategory.files,
          BackupCategory.workspaces,
        },
      );
      final flags = {...scope.toJson(), 'chats': 'invalid'};
      final prefs = BusinessPreferences(sourceRepository);
      await prefs.setMany({
        'webdav_config_v1': jsonEncode({'scope': flags}),
        's3_config_v1': const S3Config(scope: scope).toJsonString(),
      });
      final settings = SettingsProvider(prefs);
      final config = settings.webDavConfig;
      await settings.loaded;
      for (final name in [
        'images/photo.png',
        'workspaces/example/file',
        'skills/example/SKILL.md',
      ]) {
        final file = File('${root.path}/$name');
        await file.parent.create(recursive: true);
        await file.writeAsString('fixture');
      }
      final exported = await exporter.exportToFile(config);
      final archive = ZipDecoder().decodeBytes(await exported.readAsBytes());
      final manifest = jsonDecode(
        utf8.decode(archive.findFile('manifest.json')!.readBytes()!),
      );
      expect(manifest['scope'], scope.toJson());
      expect(archive.findFile('database/kelivo.db'), isNull);
      expect(archive.findFile('images/photo.png'), isNull);
      expect(archive.findFile('workspaces/example/file'), isNull);
      expect(archive.findFile('skills/example/SKILL.md'), isNotNull);
      expect(() => BackupScope.fromJson(flags), throwsFormatException);
    },
  );

  const keys = {
    BackupCategory.assistants: 'assistants_v1',
    BackupCategory.providers: 'provider_configs_v1',
    BackupCategory.mcp: 'mcp_servers_v1',
    BackupCategory.environmentVariables: 'environment_variables_v1',
    BackupCategory.skills: 'skills_v1',
    BackupCategory.worldBooks: 'world_books_v1',
    BackupCategory.memories: 'memory_entries_v1',
    BackupCategory.quickPhrases: 'quick_phrases_v1',
    BackupCategory.instructions: 'instruction_injections_v1',
    BackupCategory.workspaces: 'workspaces_v1',
    BackupCategory.searchServices: 'search_services_v1',
    BackupCategory.speechServices: 'tts_services_v1',
    BackupCategory.settings: 'theme_mode_v1',
  };

  for (final category in keys.keys) {
    for (final filterExport in [false, true]) {
      test(
        '${category.name}: ${filterExport ? 'partial archive' : 'selected import'} preserves other categories',
        () async {
          final selected = _only({category});
          final backup = await exporter.prepareBackupFile(
            WebDavConfig(
              scope: filterExport
                  ? selected
                  : const BackupScope(excluded: {BackupCategory.chats}),
            ),
          );
          final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
          final exported =
              jsonDecode(
                    utf8.decode(
                      archive.findFile('settings.json')!.readBytes()!,
                    ),
                  )
                  as Map;
          if (filterExport) {
            expect(
              exported.containsKey('orphaned_conversations_assistant_id_v1'),
              category == BackupCategory.assistants,
            );
            expect(
              exported.containsKey('world_books_grouping_v1'),
              category == BackupCategory.worldBooks,
            );
            expect(
              exported.containsKey(
                BusinessKeyRegistry.modelSelectorCollapsedGroupsKey,
              ),
              category == BackupCategory.providers,
            );
            expect(
              exported.containsKey(BusinessKeyRegistry.subagentModelsKey),
              category == BackupCategory.providers,
            );
            for (final entry in keys.entries) {
              expect(
                exported.containsKey(entry.value),
                entry.key == category,
                reason: entry.key.name,
              );
            }
            expect(archive.findFile('database/kelivo.db'), isNull);
          }
          final before = await BusinessRestoreService(
            targetRepository,
          ).exportSettings();
          final incoming = await BusinessRestoreService(
            sourceRepository,
          ).exportSettings();
          await importer.restoreFromLocalFile(
            backup,
            WebDavConfig(scope: filterExport ? const BackupScope() : selected),
          );
          final after = await BusinessRestoreService(
            targetRepository,
          ).exportSettings();
          expect(
            after['orphaned_conversations_assistant_id_v1'],
            category == BackupCategory.assistants ? 'source' : 'local',
          );
          expect(
            after['world_books_grouping_v1'],
            category == BackupCategory.worldBooks
                ? incoming['world_books_grouping_v1']
                : before['world_books_grouping_v1'],
          );
          expect(after[BusinessKeyRegistry.modelSelectorCollapsedGroupsKey], [
            category == BackupCategory.providers ? 'source' : 'local',
            '',
          ]);
          expect(
            after[BusinessKeyRegistry.subagentModelsKey],
            category == BackupCategory.providers
                ? incoming[BusinessKeyRegistry.subagentModelsKey]
                : before[BusinessKeyRegistry.subagentModelsKey],
          );
          for (final entry in keys.entries) {
            expect(
              after[entry.value],
              entry.key == category
                  ? incoming[entry.value]
                  : before[entry.value],
              reason: entry.key.name,
            );
          }
        },
      );
    }
  }

  test('merging a World Book backup retains both libraries’ folders', () async {
    final scope = _only({BackupCategory.worldBooks});
    final config = WebDavConfig(scope: scope);
    final backup = await exporter.prepareBackupFile(config);

    await importer.restoreFromLocalFile(
      backup,
      config,
      mode: RestoreMode.merge,
    );

    final restored = await BusinessRestoreService(
      targetRepository,
    ).exportSettings();
    expect(jsonDecode(restored['world_books_grouping_v1']! as String), {
      'names': {'local-group': 'local folder', 'source-group': 'source folder'},
      'memberships': {'local': 'local-group', 'source': 'source-group'},
    });
    expect(
      (await targetRepository.readEntities(
        BusinessEntityKind.worldBook,
      )).map((row) => row.id),
      ['local', 'source'],
    );
  });

  for (final category in [
    BackupCategory.files,
    BackupCategory.skills,
    BackupCategory.workspaces,
    BackupCategory.providers,
  ]) {
    test('${category.name} exports only its own file roots', () async {
      const roots = [
        'upload',
        'images',
        'avatars',
        'fonts',
        'sessions',
        'skills',
        'workspaces',
      ];
      for (final name in roots) {
        final file = File('${root.path}/$name/example.txt');
        await file.parent.create(recursive: true);
        await file.writeAsString(name);
      }
      final backup = await exporter.prepareBackupFile(
        WebDavConfig(scope: _only({category})),
      );
      final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
      final expectedRoots = switch (category) {
        BackupCategory.files => {
          'upload',
          'images',
          'avatars',
          'fonts',
          'sessions',
        },
        BackupCategory.skills => {'skills'},
        BackupCategory.workspaces => {'workspaces'},
        _ => <String>{},
      };
      for (final name in roots) {
        expect(
          archive.findFile('$name/example.txt') != null,
          expectedRoots.contains(name),
          reason: name,
        );
      }
    });
  }

  test(
    'merging chats does not import disabled skill and workspace rows from SQLite',
    () async {
      final backup = await exporter.prepareBackupFile(const WebDavConfig());
      final chatRepository = ChatDatabaseRepository.open(
        file: File('${root.path}/kelivo.db'),
      );
      try {
        await chatRepository.ensureReady();
        await DataSync(
          chatService: _MergingChat(chatRepository),
          businessRepository: targetRepository,
        ).restoreFromLocalFile(
          backup,
          WebDavConfig(
            scope: _only({BackupCategory.chats, BackupCategory.files}),
          ),
          mode: RestoreMode.merge,
        );
        for (final kind in [
          BusinessEntityKind.skill,
          BusinessEntityKind.workspace,
        ]) {
          expect(
            (await targetRepository.readEntities(kind)).map((row) => row.id),
            ['local'],
          );
        }
      } finally {
        await chatRepository.close();
      }
    },
  );

  test(
    'incomplete archive scope is rejected before changing local data',
    () async {
      final backup = await exporter.prepareBackupFile(
        WebDavConfig(scope: _only({BackupCategory.providers})),
      );
      final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
      final manifest =
          jsonDecode(
                utf8.decode(archive.findFile('manifest.json')!.readBytes()!),
              )
              as Map<String, dynamic>;
      manifest['scope'] = {'providers': true};
      final malformed = Archive();
      for (final entry in archive.files) {
        if (entry.name != 'manifest.json') malformed.add(entry);
      }
      malformed.add(ArchiveFile.string('manifest.json', jsonEncode(manifest)));
      final file = File('${root.path}/incomplete-scope.zip');
      await file.writeAsBytes(ZipEncoder().encodeBytes(malformed));
      final before = await BusinessRestoreService(
        targetRepository,
      ).exportSettings();
      await expectLater(
        importer.restoreFromLocalFile(file, const WebDavConfig()),
        throwsFormatException,
      );
      expect(
        await BusinessRestoreService(targetRepository).exportSettings(),
        before,
      );
    },
  );

  test(
    'an older archive without environment variables preserves local variables',
    () async {
      final archive = Archive()
        ..add(
          ArchiveFile.string(
            'settings.json',
            jsonEncode({'theme_mode_v1': 'dark'}),
          ),
        );
      final file = File('${root.path}/older-backup.zip');
      await file.writeAsBytes(ZipEncoder().encodeBytes(archive));
      final before = await targetRepository.getPreference(
        'environment_variables_v1',
      );
      await importer.restoreFromLocalFile(file, const WebDavConfig());
      expect(
        await targetRepository.getPreference('environment_variables_v1'),
        before,
      );
    },
  );

  test('all switches off leaves existing data untouched', () async {
    final backup = await exporter.prepareBackupFile(const WebDavConfig());
    final before = await BusinessRestoreService(
      targetRepository,
    ).exportSettings();
    await importer.restoreFromLocalFile(backup, WebDavConfig(scope: _only({})));
    expect(
      await BusinessRestoreService(targetRepository).exportSettings(),
      before,
    );
    expect(await Directory('${root.path}/.kelivo_restore').exists(), isFalse);
  });

  test('environment merge keeps existing values and adds new names', () async {
    await targetRepository.setPreference(
      'environment_variables_v1',
      jsonEncode([
        {'name': 'SOURCE', 'value': 'keep-local'},
        {'name': 'LOCAL', 'value': 'local-only'},
      ]),
    );
    await sourceRepository.setPreference(
      'environment_variables_v1',
      jsonEncode([
        {'name': 'SOURCE', 'value': 'replace-me'},
        {'name': 'NEW', 'value': 'new-value'},
      ]),
    );
    final backup = await exporter.prepareBackupFile(
      WebDavConfig(scope: _only({BackupCategory.environmentVariables})),
    );
    await importer.restoreFromLocalFile(
      backup,
      const WebDavConfig(),
      mode: RestoreMode.merge,
    );
    final variables =
        jsonDecode(
              (await targetRepository.getPreference('environment_variables_v1'))
                  as String,
            )
            as List;
    expect(
      {for (final value in variables) value['name']: value['value']},
      {'SOURCE': 'keep-local', 'LOCAL': 'local-only', 'NEW': 'new-value'},
    );
  });

  test('skills carry their directory with files disabled', () async {
    final skill = File('${root.path}/skills/source/SKILL.md');
    await skill.parent.create(recursive: true);
    await skill.writeAsString('skill-content');
    final attachment = File('${root.path}/upload/local.txt');
    await attachment.parent.create(recursive: true);
    await attachment.writeAsString('keep-attachment');
    final backup = await exporter.prepareBackupFile(
      WebDavConfig(scope: _only({BackupCategory.skills})),
    );
    final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
    expect(archive.findFile('skills/source/SKILL.md'), isNotNull);
    expect(archive.findFile('upload/local.txt'), isNull);
    await skill.writeAsString('outdated-skill');
    await importer.restoreFromLocalFile(backup, const WebDavConfig());
    expect(await skill.readAsString(), 'skill-content');
    expect(await attachment.readAsString(), 'keep-attachment');
  });

  test(
    'chat archive removes unselected settings from raw SQLite as well as JSON',
    () async {
      final backup = await exporter.prepareBackupFile(
        WebDavConfig(scope: _only({BackupCategory.chats})),
      );
      final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
      final databaseBytes = archive
          .findFile('database/kelivo.db')!
          .readBytes()!;
      final file = File('${root.path}/inspection.db');
      await file.writeAsBytes(databaseBytes);
      final inspection = AppDatabase.open(file: file);
      try {
        final snapshot = await BusinessRepository(inspection).readSnapshot();
        expect(snapshot.preferences, isEmpty);
        for (final kind in BusinessEntityKind.values) {
          expect(snapshot.entities[kind], isEmpty, reason: kind.name);
        }
        expect(
          latin1.decode(databaseBytes),
          isNot(contains('source-provider-secret')),
        );
        expect(
          latin1.decode(databaseBytes),
          isNot(contains('source-env-secret')),
        );
      } finally {
        await inspection.close();
      }
    },
  );

  test(
    'staged chat and skill overwrite retains unselected business and files',
    () async {
      final skill = File('${root.path}/skills/source/SKILL.md');
      await skill.parent.create(recursive: true);
      await skill.writeAsString('backup-skill');
      final backup = await exporter.prepareBackupFile(const WebDavConfig());
      await skill.writeAsString('old-skill');
      final upload = File('${root.path}/upload/keep.txt');
      await upload.parent.create(recursive: true);
      await upload.writeAsString('local-attachment');
      final scope = _only({BackupCategory.chats, BackupCategory.skills});
      final preferences = BusinessPreferences(targetRepository);
      await preferences.load();
      final queuedWrite = preferences.setString('theme_mode_v1', 'system');
      Future<Object?>? blockedWrite;
      await DataSync(
        chatService: ChatService(),
        businessRepository: targetRepository,
        businessPreferences: preferences,
      ).restoreFromLocalFile(
        backup,
        WebDavConfig(scope: scope),
        onProgress: (progress) {
          if (progress.phase == BackupPhase.stagingCandidate) {
            blockedWrite ??= preferences
                .setString('theme_mode_v1', 'dark')
                .then<Object?>((_) => null, onError: (Object error) => error);
          }
        },
      );
      await queuedWrite;
      expect(await blockedWrite, isA<StateError>());
      await expectLater(
        preferences.setString('theme_mode_v1', 'light'),
        throwsStateError,
      );
      final workspace = Directory('${root.path}/.kelivo_restore');
      final candidate =
          (await workspace
                  .list(recursive: true)
                  .where((e) => e is Directory && e.path.endsWith('/candidate'))
                  .toList())
              .single;
      expect(await Directory('${candidate.path}/upload').exists(), isFalse);
      expect(
        await File('${candidate.path}/skills/source/SKILL.md').readAsString(),
        'backup-skill',
      );
      final inspectionFile = await File(
        '${candidate.path}/database/kelivo.db',
      ).copy('${root.path}/inspection.db');
      final inspection = AppDatabase.open(file: inspectionFile);
      try {
        final settings = BusinessSettingsRouter.exportSnapshot(
          await BusinessRepository(inspection).readSnapshot(),
        );
        final before = await BusinessRestoreService(
          targetRepository,
        ).exportSettings();
        for (final entry in keys.entries) {
          if (entry.key != BackupCategory.skills) {
            expect(
              settings[entry.value],
              before[entry.value],
              reason: entry.key.name,
            );
          }
        }
        expect(
          jsonDecode(settings['skills_v1'] as String).single['id'],
          'source',
        );
      } finally {
        await inspection.close();
      }
      expect(await skill.readAsString(), 'old-skill');
      expect(await upload.readAsString(), 'local-attachment');
    },
  );

  test('cancelled staging releases the business write fence', () async {
    final backup = await exporter.prepareBackupFile(const WebDavConfig());
    final preferences = BusinessPreferences(targetRepository);
    await preferences.load();
    final token = BackupCancelToken();
    await expectLater(
      DataSync(
        chatService: ChatService(),
        businessRepository: targetRepository,
        businessPreferences: preferences,
      ).restoreFromLocalFile(
        backup,
        WebDavConfig(scope: _only({BackupCategory.chats})),
        cancelToken: token,
        onProgress: (progress) {
          if (progress.phase == BackupPhase.stagingCandidate) token.cancel();
        },
      ),
      throwsA(isA<BackupCancelledException>()),
    );
    await preferences.setString('theme_mode_v1', 'system');
    expect(await targetRepository.getPreference('theme_mode_v1'), 'system');
  });
}
