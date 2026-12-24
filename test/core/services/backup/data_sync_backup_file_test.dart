import 'package:Kelivo/features/safe_launch/safe_launch.dart';
import 'package:Kelivo/core/models/chat_input_data.dart';
import 'package:Kelivo/core/models/composer_draft.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:chinese_codec/chinese_codec.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/database/database_installation_gate.dart';
import 'package:Kelivo/core/database/startup_recovery_service.dart';
import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/database/business_repository.dart';
import 'package:Kelivo/core/database/business_restore_service.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/database/schema_migrations.dart';
import 'package:Kelivo/core/models/backup.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/utils/kelivo_file_uri.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';
import 'package:Kelivo/core/providers/backup_provider.dart';
import 'package:Kelivo/core/providers/s3_backup_provider.dart';
import 'package:Kelivo/core/services/backup/backup_encryption.dart';
import 'package:Kelivo/core/models/backup_encryption_algorithm.dart';
import 'package:Kelivo/core/services/backup/backup_archive_limits.dart';
import 'package:Kelivo/core/services/backup/backup_file_export.dart';
import 'package:Kelivo/core/services/backup/backup_cancel_token.dart';
import 'package:Kelivo/core/services/backup/backup_task_progress.dart';
import 'package:Kelivo/core/services/backup/backup_staging.dart';
import 'package:Kelivo/core/services/backup/data_sync.dart';
import 'package:Kelivo/core/services/backup/restore_business_lease.dart';
import 'package:Kelivo/core/services/backup/restore_workspace_lock.dart';
import 'package:Kelivo/core/services/backup/restore_previous_plan.dart';
import 'package:Kelivo/core/services/backup/restore_receipt.dart';
import 'package:Kelivo/core/services/backup/restore_startup_gate.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/storage/storage_usage_service.dart';
import 'package:Kelivo/core/services/workspace/workspace_file_coordinator.dart';
import 'package:Kelivo/core/services/instruction_injection_store.dart';

const _withoutAssets = WebDavConfig(
  scope: BackupScope(
    excluded: {
      BackupCategory.files,
      BackupCategory.skills,
      BackupCategory.workspaces,
    },
  ),
);

class _ClosingClient extends MockClient {
  _ClosingClient(super.handler);

  bool closed = false;

  @override
  void close() {
    closed = true;
    super.close();
  }
}

const _withoutChatsOrAssets = WebDavConfig(
  scope: BackupScope(
    excluded: {
      BackupCategory.chats,
      BackupCategory.files,
      BackupCategory.skills,
      BackupCategory.workspaces,
    },
  ),
);

bool _containsContiguousBytes(List<int> source, List<int> pattern) {
  for (var start = 0; start <= source.length - pattern.length; start++) {
    var matches = true;
    for (var index = 0; index < pattern.length; index++) {
      if (source[start + index] != pattern[index]) {
        matches = false;
        break;
      }
    }
    if (matches) return true;
  }
  return false;
}

class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.root);

  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getApplicationSupportPath() async => root;

  @override
  Future<String?> getApplicationCachePath() async => '$root/cache';

  @override
  Future<String?> getTemporaryPath() async => '$root/tmp';
}

class _FailingRestoreChatService extends ChatService {
  int replaceCalls = 0;

  @override
  Future<void> replaceAllDataFromBackup({
    required List<Conversation> conversations,
    required List<ChatMessage> messages,
    required Map<String, List<Map<String, dynamic>>> toolEventsByMessageId,
    required Map<String, String> geminiSignaturesByMessageId,
  }) async {
    replaceCalls++;
    throw StateError('chat replacement failed');
  }
}

// Force the platform's cross-volume rename result while using real files for
// every byte of the subsequent copy and publication.
class _OtherVolumeFile implements File {
  _OtherVolumeFile(this.file);
  final File file;
  @override
  Future<int> length() => file.length();
  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) =>
      file.open(mode: mode);
  @override
  Future<File> rename(String path) async => throw FileSystemException(
    'Cross-volume rename',
    path,
    OSError('cross-volume', Platform.isWindows ? 17 : 18),
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// A document portal allows temporary sibling files and rename, but no mkdir.
class _SingleFileGrantDirectory implements Directory {
  _SingleFileGrantDirectory(this.directory);
  final Directory directory;
  @override
  String get path => directory.path;
  @override
  Future<Directory> create({bool recursive = false}) =>
      directory.create(recursive: recursive);
  @override
  Future<String> resolveSymbolicLinks() => directory.resolveSymbolicLinks();
  @override
  Future<Directory> createTemp([String? prefix]) async =>
      throw FileSystemException('mkdir denied', path);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PausedSnapshotChatService extends ChatService {
  final snapshotStarted = Completer<void>();
  final resumeSnapshot = Completer<void>();
  Object? snapshotFailure;

  @override
  Future<ChatDatabaseSnapshotInfo> createBackupDatabaseSnapshot(
    File destinationFile, {
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
    bool recovery = false,
    Duration timeout = const Duration(minutes: 10),
  }) async {
    if (!snapshotStarted.isCompleted) snapshotStarted.complete();
    await resumeSnapshot.future;
    if (snapshotFailure case final error?) throw error;
    return super.createBackupDatabaseSnapshot(
      destinationFile,
      recovery: recovery,
      onProgress: onProgress,
      cancelToken: cancelToken,
      timeout: timeout,
    );
  }
}

class _FailingArtifactChatService extends ChatService {
  @override
  Future<void> replaceAllDataFromBackup({
    required List<Conversation> conversations,
    required List<ChatMessage> messages,
    required Map<String, List<Map<String, dynamic>>> toolEventsByMessageId,
    required Map<String, String> geminiSignaturesByMessageId,
  }) async {
    throw StateError('tool events restore failed');
  }
}

class _RecordingClearChatService extends ChatService {
  bool cleared = false;
  bool replaced = false;
  List<Conversation>? replacedConversations;
  List<ChatMessage>? replacedMessages;

  @override
  Future<void> clearAllData({bool deleteUploads = true}) async {
    cleared = true;
  }

  @override
  Future<void> restoreConversation(
    Conversation conversation,
    List<ChatMessage> messages,
  ) async {}

  @override
  Future<void> replaceAllDataFromBackup({
    required List<Conversation> conversations,
    required List<ChatMessage> messages,
    required Map<String, List<Map<String, dynamic>>> toolEventsByMessageId,
    required Map<String, String> geminiSignaturesByMessageId,
  }) async {
    replaced = true;
    replacedConversations = conversations;
    replacedMessages = messages.toList();
  }

  @override
  Future<void> setGeminiThoughtSignature(
    String assistantMessageId,
    String signature,
  ) async {}
}

class _CandidateCleanupChatService extends ChatService {
  _CandidateCleanupChatService(this.temporaryRoot);

  final Directory temporaryRoot;
  bool replaced = false;

  @override
  Future<void> replaceAllDataFromBackup({
    required List<Conversation> conversations,
    required List<ChatMessage> messages,
    required Map<String, List<Map<String, dynamic>>> toolEventsByMessageId,
    required Map<String, String> geminiSignaturesByMessageId,
  }) async {
    final candidateFiles = await temporaryRoot
        .list(recursive: true, followLinks: false)
        .where(
          (entity) =>
              entity is File && entity.path.contains('candidate.sqlite'),
        )
        .toList();
    expect(candidateFiles, isEmpty);
    replaced = true;
  }
}

Future<String> _fileSha256(File file) async {
  return (await sha256.bind(file.openRead()).first).toString();
}

Future<File> _repackBackupFixture(
  File source, {
  Map<String, List<int>> replacements = const {},
  Set<String> removed = const {},
  Encoding filenameEncoding = utf8,
  List<String> directories = const [],
}) async {
  final original = ZipDecoder().decodeBytes(await source.readAsBytes());
  final repacked = Archive();
  try {
    for (final entry in original) {
      if (entry.isFile &&
          !removed.contains(entry.name) &&
          !replacements.containsKey(entry.name)) {
        repacked.add(ArchiveFile.bytes(entry.name, entry.readBytes()!));
      }
    }
    for (final entry in replacements.entries) {
      repacked.add(ArchiveFile.bytes(entry.key, entry.value));
    }
    for (final directory in directories) {
      repacked.add(ArchiveFile.directory(directory));
    }
    return await File('${source.path}.edited.zip').writeAsBytes(
      ZipEncoder(filenameEncoding: filenameEncoding).encode(repacked),
    );
  } finally {
    original.clearSync();
    repacked.clearSync();
  }
}

Future<Map<String, ({int bytes, String sha256})>>
_expectedPackedEntriesFromManifest(File zipFile) async {
  final input = InputFileStream(zipFile.path);
  Archive? archive;
  try {
    archive = ZipDecoder().decodeStream(input);
    final manifestEntry = archive.findFile('manifest.json');
    expect(manifestEntry, isNotNull);
    final manifestBytes = manifestEntry!.readBytes()!;
    final manifest =
        jsonDecode(utf8.decode(manifestBytes)) as Map<String, dynamic>;
    final rawEntries = manifest['entries'] as Map;
    return {
      for (final entry in rawEntries.entries)
        entry.key as String: (
          bytes: (entry.value as Map)['bytes'] as int,
          sha256: (entry.value as Map)['sha256'] as String,
        ),
      'manifest.json': (
        bytes: manifestBytes.length,
        sha256: sha256.convert(manifestBytes).toString(),
      ),
    };
  } finally {
    archive?.clearSync();
    input.closeSync();
  }
}

Future<void> _verifyArchivedChat(File snapshotFile) async {
  final archived = sqlite.sqlite3.open(
    snapshotFile.path,
    mode: sqlite.OpenMode.readOnly,
  );
  try {
    expect(
      archived.select(
        "SELECT name FROM sqlite_schema WHERE name GLOB 'message_search_*'",
      ),
      isEmpty,
    );
  } finally {
    archived.close();
  }
  await ChatDatabaseRepository.prepareSnapshotForRestore(snapshotFile);
  final repository = ChatDatabaseRepository.open(file: snapshotFile);
  try {
    await repository.ensureReady();
    await repository.validateIntegrity();
    expect(
      await repository.getConversation('snapshot-conversation'),
      isNotNull,
    );
    final messages = await repository.getMessagesRange(
      'snapshot-conversation',
      start: 0,
      limit: 1,
    );
    expect(messages.single.content, 'snapshot content');
    await repository.messageSearch.catchUp();
    final hits = await repository.searchMessages(tokens: const ['snapshot']);
    expect(hits.single.messageId, messages.single.id);
  } finally {
    await repository.close();
  }
}

Future<Directory> _singleRestoreRunDirectory(Directory appDataDirectory) async {
  final workspace = Directory(
    '${appDataDirectory.path}${Platform.pathSeparator}.kelivo_restore',
  );
  final runs = await workspace
      .list(followLinks: false)
      .where((entity) {
        if (entity is! Directory) return false;
        final name = entity.uri.pathSegments
            .where((segment) => segment.isNotEmpty)
            .last;
        return RegExp(r'^run_[a-f0-9]{32}$').hasMatch(name);
      })
      .cast<Directory>()
      .toList();
  expect(runs, hasLength(1));
  return runs.single;
}

Future<void> _overwriteCentralDirectoryUncompressedSize(
  File zipFile,
  int size,
) async {
  final bytes = await zipFile.readAsBytes();
  const signature = [0x50, 0x4b, 0x01, 0x02];
  var headerOffset = -1;
  for (var i = bytes.length - signature.length; i >= 0; i--) {
    if (bytes[i] == signature[0] &&
        bytes[i + 1] == signature[1] &&
        bytes[i + 2] == signature[2] &&
        bytes[i + 3] == signature[3]) {
      headerOffset = i;
      break;
    }
  }
  if (headerOffset < 0) throw StateError('central_directory');
  for (var i = 0; i < 4; i++) {
    bytes[headerOffset + 24 + i] = (size >> (8 * i)) & 0xff;
  }
  await zipFile.writeAsBytes(bytes, flush: true);
}

Future<File> _createSqliteBackupFixture({
  required Directory root,
  required String prefix,
  required Map<String, dynamic> settings,
  String? databaseSha256,
  bool secretsIncluded = true,
  bool includeFiles = false,
  String? assetContent,
  List<MessagePart>? messageParts,
  String? databaseIdentity,
  Object? businessEntityRowIds,
  int? schemaVersionOverride,
  int? minimumReadableOverride,
  Map<String, String> extraEntries = const {},
  Map<String, Object> extraManifestFields = const {},
  Map<String, Object> extraManifestDatabaseFields = const {},
  int? formatVersionOverride,
  int? minimumReadableFormatOverride,
}) async {
  if (assetContent != null && !includeFiles) {
    throw ArgumentError.value(assetContent, 'assetContent');
  }
  final databasePath = '${root.path}/${prefix}_database.sqlite';
  final snapshotInfo = await Isolate.run(() async {
    final databaseFile = File(databasePath);
    final repository = ChatDatabaseRepository.open(file: databaseFile);
    try {
      await repository.ensureReady();
      await repository.putMigrationBatch(
        conversations: [
          Conversation(
            id: 'fixture-conversation',
            title: 'Fixture',
            messageIds: const ['fixture-message'],
          ),
        ],
        messages: [
          (
            message: ChatMessage(
              id: 'fixture-message',
              role: 'assistant',
              content: 'fixture content',
              parts: messageParts,
              conversationId: 'fixture-conversation',
            ),
            messageOrder: 0,
          ),
        ],
        toolEventsByMessageId: const {},
        geminiSignaturesByMessageId: const {},
      );
      await repository.checkpoint();
    } finally {
      await repository.close();
    }
    if (databaseIdentity != null) {
      ChatDatabaseRepository.assignInstalledDatabaseIdentity(
        databaseFile,
        databaseIdentity,
      );
    }
    return ChatDatabaseRepository.prepareSnapshotForRestore(databaseFile);
  });
  final databaseFile = File(databasePath);
  final settingsFile = File('${root.path}/${prefix}_settings.json');
  await settingsFile.writeAsString(jsonEncode(settings));
  final assetFile = assetContent == null
      ? null
      : await File(
          '${root.path}/${prefix}_asset.txt',
        ).writeAsString(assetContent, flush: true);
  final entries = <String, Map<String, Object>>{
    'settings.json': {
      'bytes': await settingsFile.length(),
      'sha256': await _fileSha256(settingsFile),
    },
    'database/kelivo.db': {
      'bytes': await databaseFile.length(),
      'sha256': databaseSha256 ?? await _fileSha256(databaseFile),
    },
    if (assetFile != null)
      'upload/fixture.txt': {
        'bytes': await assetFile.length(),
        'sha256': await _fileSha256(assetFile),
      },
  };
  final extraFiles = <String, File>{};
  for (final extra in extraEntries.entries) {
    final file = File('${root.path}/${prefix}_extra_${extraFiles.length}.bin');
    await file.writeAsString(extra.value, flush: true);
    extraFiles[extra.key] = file;
    entries[extra.key] = {
      'bytes': await file.length(),
      'sha256': await _fileSha256(file),
    };
  }
  final manifestFile = File('${root.path}/${prefix}_manifest.json');
  await manifestFile.writeAsString(
    jsonEncode({
      'format': 'kelivo-backup',
      'formatVersion': formatVersionOverride ?? 2,
      if (minimumReadableFormatOverride != null)
        'minimumReadableFormatVersion': minimumReadableFormatOverride,
      'payloadKind': 'sqlite',
      'createdAtUtc': '2026-07-09T00:00:00.000Z',
      'appVersion': '1.0.0-test+1',
      'includeChats': true,
      'includeFiles': includeFiles,
      'secretsIncluded': secretsIncluded,
      if (businessEntityRowIds != null)
        'businessEntityRowIds': businessEntityRowIds,
      ...extraManifestFields,
      'database': {
        ...extraManifestDatabaseFields,
        'entry': 'database/kelivo.db',
        'schemaVersion': schemaVersionOverride ?? snapshotInfo.schemaVersion,
        if (minimumReadableOverride != null)
          SchemaMigrations.minimumReadableManifestKey: minimumReadableOverride,
        'conversationCount': snapshotInfo.conversationCount,
        'messageCount': snapshotInfo.messageCount,
      },
      'entries': entries,
    }),
  );
  final zipFile = File('${root.path}/$prefix.zip');
  final encoder = ZipFileEncoder();
  encoder.create(zipFile.path);
  encoder.addFileSync(manifestFile, 'manifest.json');
  encoder.addFileSync(settingsFile, 'settings.json');
  encoder.addFileSync(databaseFile, 'database/kelivo.db');
  if (assetFile != null) {
    encoder.addFileSync(assetFile, 'upload/fixture.txt');
  }
  for (final extra in extraFiles.entries) {
    encoder.addFileSync(extra.value, extra.key);
  }
  encoder.closeSync();
  return zipFile;
}

Future<RestoreReceipt?> _recoverAcrossColdRestart({
  required Directory appDataDirectory,
}) => RestoreStartupGate.recoverAndRequireBusinessReady(
  appDataDirectory: appDataDirectory,
);

void main() {
  group('DataSync backup file', () {
    late Directory root;
    late Directory stagingDirectory;
    late File validSettingsFile;
    late AppDatabase businessDatabase;
    late BusinessRepository businessRepository;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('kelivo_data_sync_test_');
      PathProviderPlatform.instance = _FakePathProviderPlatform(root.path);
      stagingDirectory = await BackupStaging.resolveRoot();
      PackageInfo.setMockInitialValues(
        appName: 'Kelivo',
        packageName: 'Kelivo',
        version: '1.0.0-test',
        buildNumber: '1',
        buildSignature: 'test',
      );
      SharedPreferences.setMockInitialValues({'backup_test_key': 'value'});
      businessDatabase = AppDatabase.open(
        file: File('${root.path}/business_test.sqlite'),
      );
      businessRepository = BusinessRepository(businessDatabase);
      await BusinessRestoreService(
        businessRepository,
      ).overwrite({'backup_test_key': 'value'});
      validSettingsFile = File('${root.path}/valid_settings.json');
      await validSettingsFile.writeAsString('{}');
    });

    tearDown(() async {
      await businessDatabase.close();
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    });

    test(
      'safe launch can list, back up and delete without initializing chat',
      () async {
        final file = File(p.join(root.path, 'business_test.sqlite'));
        final repository = ChatDatabaseRepository(
          businessDatabase,
          databaseFile: file,
        );
        final chat = ChatService(existingRepository: repository);
        final preferences = BusinessPreferences(businessRepository);
        final safe = SafeLaunchData(chat, businessRepository, preferences);
        await businessDatabase.customStatement(
          'INSERT INTO assistant_rows (id,sort_order,payload,updated_at) VALUES (?,?,?,?)',
          [
            'a',
            0,
            jsonEncode({'name': 'Assistant A', 'prompt': 'x' * 10000}),
            0,
          ],
        );
        final title = 'a' * 400;
        for (final id in ['keep', 'remove']) {
          await repository.putConversation(Conversation(id: id, title: title));
          await repository.putMessage(
            ChatMessage(
              id: 'image-$id',
              role: 'assistant',
              conversationId: id,
              content: '![image](data:image/png;base64,AAAA)',
            ),
          );
        }
        final rows = await repository.safeLaunchEntries(
          assistants: false,
          offset: 0,
          limit: 1,
        );
        expect(rows.single.title, 'a' * 160);
        expect(rows.single.updatedAt, isNotNull);
        expect(
          (await repository.safeLaunchEntries(
            assistants: true,
            offset: 0,
            limit: 10,
          )).single.title,
          'Assistant A',
        );
        expect(preferences.isLoaded, isFalse);
        final upload = Directory(p.join(root.path, 'upload'))
          ..createSync(recursive: true);
        await File(p.join(upload.path, 'original.png')).writeAsBytes([1, 2, 3]);
        final sync = DataSync(
          chatService: chat,
          businessRepository: businessRepository,
          businessPreferences: preferences,
        );
        await preferences.load();
        await preferences.setBool('backup_encryption_enabled_v1', true);
        await expectLater(
          sync.prepareBackupFile(const WebDavConfig()),
          throwsFormatException,
        );
        final backup = await sync.prepareBackupFile(
          const WebDavConfig(),
          recovery: true,
          password: 'recovery-password',
        );
        addTearDown(() => DataSync.cleanupTemporaryBackupFile(backup));
        final zip = File(p.join(root.path, 'reopened.zip'));
        await BackupEncryption.decryptFile(
          source: backup,
          destination: zip,
          password: 'recovery-password',
        );
        final archive = ZipDecoder().decodeBytes(await zip.readAsBytes());
        try {
          expect(archive.findFile('upload/original.png')!.readBytes(), [
            1,
            2,
            3,
          ]);
          final copy = File(p.join(root.path, 'reopened.sqlite'));
          await copy.writeAsBytes(
            archive.findFile('database/kelivo.db')!.readBytes()!,
          );
          final archived = ChatDatabaseRepository.open(file: copy);
          try {
            expect(
              (await archived.getMessagesByIds(['image-keep', 'image-remove'])),
              hasLength(2),
            );
          } finally {
            await archived.close();
          }
        } finally {
          archive.clearSync();
        }
        await safe.deleteConversation('remove');
        expect(await repository.getConversation('remove'), isNull);
        expect(await repository.getConversation('keep'), isNotNull);
        expect(
          (await repository.getMessagesByIds([
            'image-keep',
            'image-remove',
          ])).single.id,
          'image-keep',
        );
        expect(chat.initialized, isFalse);
      },
    );

    for (final crossVolume in [false, true]) {
      test(
        'publishes a complete desktop file, crossVolume=$crossVolume',
        () async {
          final file = File(p.join(root.path, 'source.zip'))
            ..writeAsBytesSync([1, 2, 3]);
          final out = Directory(p.join(root.path, 'chosen'))..createSync();
          final dest = File(p.join(out.path, 'backup.zip'))
            ..writeAsStringSync('previous');
          final token = BackupCancelToken();
          addTearDown(token.dispose);
          final events = <BackupProgress>[];
          await saveBackupToPath(
            crossVolume ? _OtherVolumeFile(file) : file,
            dest.path,
            cancelToken: token,
            onProgress: events.add,
          );
          expect(dest.readAsBytesSync(), [1, 2, 3]);
          expect(out.listSync().map((f) => f.path), [dest.path]);
          expect(file.existsSync(), crossVolume);
          expect(events.last.phase, BackupPhase.finalizing);
          expect(events.last.cancellable, isFalse);
        },
      );
    }

    test(
      'cancelling a cross-volume copy preserves an earlier desktop backup',
      () async {
        final source = File(p.join(root.path, 'source.zip'))
          ..writeAsBytesSync(List.filled(2 * 1024 * 1024, 3));
        final out = Directory(p.join(root.path, 'chosen'))..createSync();
        final dest = File(p.join(out.path, 'backup.zip'))
          ..writeAsStringSync('previous');
        final token = BackupCancelToken();
        addTearDown(token.dispose);
        await expectLater(
          saveBackupToPath(
            _OtherVolumeFile(source),
            dest.path,
            cancelToken: token,
            onProgress: (p) {
              if (p.total != null &&
                  p.processed > 0 &&
                  p.processed < p.total!) {
                token.cancel();
              }
            },
          ),
          throwsA(isA<BackupCancelledException>()),
        );
        expect(dest.readAsStringSync(), 'previous');
        expect(out.listSync().map((f) => f.path), [dest.path]);
      },
    );

    test(
      'publishes on a single-file grant using a temporary sibling',
      () async {
        final out = Directory(p.join(root.path, 'portal'))..createSync();
        final dest = File(p.join(out.path, 'backup.zip'))
          ..writeAsStringSync('previous');
        final source = File(p.join(root.path, 'source.zip'))
          ..writeAsStringSync('new backup');
        final token = BackupCancelToken();
        addTearDown(token.dispose);
        final outside = Zone.current;
        await IOOverrides.runZoned(
          () => saveBackupToPath(
            _OtherVolumeFile(source),
            dest.path,
            cancelToken: token,
            onProgress: (_) {},
          ),
          createDirectory: (path) => path == out.path
              ? _SingleFileGrantDirectory(out)
              : outside.run(() => Directory(path)),
        );
        expect(dest.readAsStringSync(), 'new backup');
        expect(out.listSync().map((entity) => entity.path), [dest.path]);
      },
    );

    for (final delete in [false, true]) {
      for (final status in [200, 204, 500, null]) {
        test(
          'WebDAV ${delete ? 'delete' : 'test'} closes client for $status',
          () async {
            final chat = ChatService();
            addTearDown(chat.dispose);
            final sync = DataSync(
              businessRepository: businessRepository,
              chatService: chat,
            );
            final client = _ClosingClient((request) async {
              expect(request.method, delete ? 'DELETE' : 'PROPFIND');
              if (status == null) throw http.ClientException('offline');
              return http.Response('', status);
            });
            final result = http.runWithClient(
              () => delete
                  ? sync.deleteWebDavBackupFile(
                      const WebDavConfig(),
                      BackupFileItem(
                        href: Uri.parse('https://example.com/backup.zip'),
                        displayName: 'backup.zip',
                        size: 0,
                        lastModified: null,
                      ),
                    )
                  : sync.testWebdav(
                      const WebDavConfig(url: 'https://example.com'),
                    ),
              () => client,
            );
            if (status == null || status >= 300) {
              await expectLater(result, throwsException);
            } else {
              await result;
            }
            expect(client.closed, isTrue);
          },
        );
      }
    }

    test(
      'database export strips device state from both archive payloads',
      () async {
        final sourceFile = File(p.join(root.path, 'source.sqlite'));
        final source = AppDatabase.open(file: sourceFile);
        try {
          await BusinessPreferences(
            BusinessRepository(source),
          ).setString('environment_state_v1', 'source-installed');
          final store = ExtensionEntityStore(source);
          await store.upsert('externalMounts', 'global', {
            'bookmark': 'source-bookmark',
          });
          for (final kind in ['linked', 'managed']) {
            await store.upsert('workspace', kind, {
              'id': kind,
              'kind': kind,
              'hostPath': '/source/$kind',
            });
          }
        } finally {
          await source.close();
        }
        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );
        final backup = await sync.prepareBackupFileFromDatabase(sourceFile);
        addTearDown(() => DataSync.cleanupTemporaryBackupFile(backup));
        final input = InputFileStream(backup.path);
        final archive = ZipDecoder().decodeStream(input);
        final snapshotFile = File(p.join(root.path, 'exported.sqlite'));
        try {
          final settings =
              jsonDecode(
                    utf8.decode(
                      archive.findFile('settings.json')!.readBytes()!,
                    ),
                  )
                  as Map;
          expect(settings, isNot(contains('environment_state_v1')));
          expect(
            (jsonDecode(settings['workspaces_v1'] as String) as List)
                .single['id'],
            'managed',
          );
          await snapshotFile.writeAsBytes(
            archive.findFile('database/kelivo.db')!.readBytes()!,
          );
        } finally {
          archive.clear();
          input.closeSync();
        }
        final snapshot = AppDatabase.open(file: snapshotFile);
        try {
          expect(
            await BusinessRepository(snapshot).preferenceSnapshot(),
            isNot(contains('environment_state_v1')),
          );
          final store = ExtensionEntityStore(snapshot);
          expect(await store.get('externalMounts', 'global'), isNull);
          expect(await store.get('workspace', 'linked'), isNull);
          expect(await store.get('workspace', 'managed'), isNotNull);
        } finally {
          await snapshot.close();
        }
        final original = AppDatabase.open(file: sourceFile);
        try {
          expect(
            (await BusinessRepository(
              original,
            ).preferenceSnapshot())['environment_state_v1'],
            'source-installed',
          );
          expect(
            await ExtensionEntityStore(original).get('workspace', 'linked'),
            isNotNull,
          );
        } finally {
          await original.close();
        }
      },
    );

    test(
      'startup snapshot restores a missing database with its old receipt',
      () async {
        await DatabaseInstallationGate.ensureReady(appDataDirectory: root);
        final live = File(p.join(root.path, AppDatabase.databaseFileName));
        await live.delete();
        final orphan = File('${live.path}-wal');
        await orphan.writeAsString('orphan WAL evidence');
        await expectLater(
          DatabaseInstallationGate.ensureReady(appDataDirectory: root),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'database_missing_with_prior_data',
            ),
          ),
        );
        final snapshot = await _createSqliteBackupFixture(
          root: root,
          prefix: 'startup-snapshot',
          settings: {'theme': 'dark'},
        );
        final originalHash = await _fileSha256(snapshot);
        final asset = File(p.join(root.path, 'upload', 'keep.txt'));
        await asset.parent.create(recursive: true);
        await asset.writeAsString('keep attachment');

        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        expect(await live.exists(), isFalse);
        final terminal = await _recoverAcrossColdRestart(
          appDataDirectory: root,
        );
        expect(terminal?.state, RestoreReceiptState.committed);
        await DatabaseInstallationGate.ensureReady(
          appDataDirectory: root,
          allowDatabaseIdentityChange: true,
        );
        final repository = ChatDatabaseRepository.open(file: live);
        try {
          final messages = await repository.getMessagesRange(
            'fixture-conversation',
            start: 0,
            limit: 10,
          );
          expect(messages.single.content, 'fixture content');
        } finally {
          await repository.close();
        }
        expect(await asset.readAsString(), 'keep attachment');
        expect(await _fileSha256(snapshot), originalHash);
        final preserved = root.listSync().whereType<Directory>().singleWhere(
          (directory) =>
              p.basename(directory.path).startsWith('kelivo.db.displaced-'),
        );
        expect(
          await File(p.join(preserved.path, 'kelivo.db-wal')).readAsString(),
          'orphan WAL evidence',
        );
        expect(
          await File(
            p.join(preserved.path, 'original-kelivo.db-wal'),
          ).readAsString(),
          'orphan WAL evidence',
        );
      },
    );

    test(
      'startup snapshot restores over a corrupt database and preserves it',
      () async {
        final live = File(p.join(root.path, AppDatabase.databaseFileName));
        await live.writeAsString('damaged database evidence');
        final snapshot = await _createSqliteBackupFixture(
          root: root,
          prefix: 'corrupt-live-snapshot',
          settings: {},
        );
        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        final terminal = await _recoverAcrossColdRestart(
          appDataDirectory: root,
        );
        expect(terminal?.state, RestoreReceiptState.committed);
        final copies = await DatabaseInstallationGate.listDisplacedDatabases(
          appDataDirectory: root,
        );
        expect(
          await copies.single.file.readAsString(),
          'damaged database evidence',
        );
        expect(
          ChatDatabaseRepository.inspectInstalledDatabase(live).schemaVersion,
          AppDatabase.currentSchemaVersion,
        );
      },
    );

    test(
      'startup snapshot rejects a bad hash without touching live data',
      () async {
        await DatabaseInstallationGate.ensureReady(appDataDirectory: root);
        final live = File(p.join(root.path, AppDatabase.databaseFileName));
        final originalHash = await _fileSha256(live);
        final snapshot = await _createSqliteBackupFixture(
          root: root,
          prefix: 'invalid-startup-snapshot',
          settings: {},
          databaseSha256: '0' * 64,
        );
        await expectLater(
          DataSync.prepareStartupSnapshotRestore(
            appDataDirectory: root,
            snapshot: snapshot,
          ),
          throwsA(anything),
        );
        expect(await _fileSha256(live), originalHash);
        expect(
          await RestoreStartupGate.hasPendingWork(appDataDirectory: root),
          isFalse,
        );
        expect(await snapshot.exists(), isTrue);
      },
    );

    test(
      'startup snapshot retries after a damaged candidate and keeps the failed run',
      () async {
        final snapshot = await _createSqliteBackupFixture(
          root: root,
          prefix: 'retry',
          settings: {},
        );
        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        final first = (await RestoreStartupGate.inspect(
          appDataDirectory: root,
        ))!;
        final run = Directory(
          '${root.path}/.kelivo_restore/run_${first.runId}',
        );
        final candidate = File('${run.path}/candidate/database/kelivo.db');
        await candidate.writeAsString('damaged candidate');
        final evidence = File('${run.path}/previous/preserved.txt');
        await evidence.parent.create(recursive: true);
        await evidence.writeAsString('previous data evidence');
        await expectLater(
          _recoverAcrossColdRestart(appDataDirectory: root),
          throwsA(anything),
        );

        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        final next = (await RestoreStartupGate.inspect(
          appDataDirectory: root,
        ))!;
        expect(next.runId, isNot(first.runId));
        final preserved = root
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .where((f) => f.path.endsWith('/previous/preserved.txt'))
            .single;
        expect(await preserved.readAsString(), 'previous data evidence');
        expect(
          await File(
            '${preserved.parent.parent.path}/candidate/database/kelivo.db',
          ).readAsString(),
          'damaged candidate',
        );
        expect(
          (await _recoverAcrossColdRestart(appDataDirectory: root))?.state,
          RestoreReceiptState.committed,
        );
      },
    );

    test(
      'startup snapshot rebuilds a corrupt installation receipt after commit',
      () async {
        await DatabaseInstallationGate.ensureReady(appDataDirectory: root);
        final receipt = root.listSync().whereType<File>().singleWhere(
          (f) =>
              p.basename(f.path).startsWith('database_installation_receipt_'),
        );
        await receipt.writeAsString('{broken receipt');
        final snapshot = await _createSqliteBackupFixture(
          root: root,
          prefix: 'receipt-repair',
          settings: {},
        );
        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        expect(
          (await _recoverAcrossColdRestart(appDataDirectory: root))?.state,
          RestoreReceiptState.committed,
        );
        // Even if the process stops between cutover and admission, another cold
        // launch must be able to open the installed snapshot without extra flags.
        expect(await _recoverAcrossColdRestart(appDataDirectory: root), isNull);
        await DatabaseInstallationGate.ensureReady(appDataDirectory: root);
        expect(
          await DatabaseInstallationGate.read(appDataDirectory: root),
          isNotNull,
        );
        final preserved = root
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .where(
              (f) =>
                  p.basename(f.path) == p.basename(receipt.path) &&
                  f.path != receipt.path,
            )
            .single;
        expect(await preserved.readAsString(), '{broken receipt');
      },
    );

    test(
      'startup snapshot rechecks local image and file availability',
      () async {
        final upload = Directory('${root.path}/upload');
        await upload.create();
        await File('${upload.path}/photo.png').writeAsString('image bytes');
        await File('${upload.path}/note.txt').writeAsString('file bytes');
        final snapshot = await _createSqliteBackupFixture(
          root: root,
          prefix: 'local-attachments',
          settings: {},
          messageParts: [
            const TextPart('fixture content'),
            const ImagePart(
              uri: 'kelivo-file:///upload/photo.png',
              unavailable: true,
            ),
            FilePart(
              uri: Uri.file('${upload.path}/note.txt').toString(),
              name: 'note.txt',
              unavailable: true,
            ),
            const FilePart(
              uri: 'kelivo-file:///upload/missing.txt',
              name: 'missing.txt',
            ),
            const ImagePart(uri: 'https://example.com/photo.png'),
          ],
        );
        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        expect(
          (await _recoverAcrossColdRestart(appDataDirectory: root))?.state,
          RestoreReceiptState.committed,
        );
        final repository = ChatDatabaseRepository.open(
          file: File('${root.path}/kelivo.db'),
        );
        try {
          final parts = (await repository.getMessagesRange(
            'fixture-conversation',
            start: 0,
            limit: 1,
          )).single.parts;
          expect(parts.whereType<ImagePart>().map((part) => part.unavailable), [
            false,
            false,
          ]);
          expect(parts.whereType<FilePart>().map((part) => part.unavailable), [
            false,
            true,
          ]);
        } finally {
          await repository.close();
        }
        expect(
          await File('${upload.path}/note.txt').readAsString(),
          'file bytes',
        );
      },
    );

    test(
      'startup snapshot reuses its lease and refuses recovery by another owner',
      () async {
        final snapshot = await _createSqliteBackupFixture(
          root: root,
          prefix: 'lease',
          settings: {},
        );
        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        final first = (await RestoreStartupGate.inspect(
          appDataDirectory: root,
        ))!;
        final lease = await RestoreBusinessLease.acquire(
          appDataDirectory: root,
        );
        try {
          await expectLater(
            DataSync.prepareStartupSnapshotRestore(
              appDataDirectory: root,
              snapshot: snapshot,
            ),
            throwsA(isA<RestoreBusinessLeaseUnavailable>()),
          );
          expect(
            (await RestoreStartupGate.inspect(appDataDirectory: root))!.runId,
            first.runId,
          );
          await DataSync.prepareStartupSnapshotRestore(
            appDataDirectory: root,
            snapshot: snapshot,
            businessLease: lease,
          );
          expect(lease.isClosed, isFalse);
          expect(
            (await RestoreStartupGate.inspect(appDataDirectory: root))!.runId,
            isNot(first.runId),
          );
        } finally {
          await lease.close();
        }
      },
    );

    test(
      'startup snapshot leaves a pending run intact when the new snapshot is invalid',
      () async {
        final good = await _createSqliteBackupFixture(
          root: root,
          prefix: 'pending-good',
          settings: {},
        );
        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: good,
        );
        final first = (await RestoreStartupGate.inspect(
          appDataDirectory: root,
        ))!;
        final bad = await _createSqliteBackupFixture(
          root: root,
          prefix: 'pending-bad',
          settings: {},
          databaseSha256: '0' * 64,
        );
        await expectLater(
          DataSync.prepareStartupSnapshotRestore(
            appDataDirectory: root,
            snapshot: bad,
          ),
          throwsA(anything),
        );
        expect(
          (await RestoreStartupGate.inspect(appDataDirectory: root))!.runId,
          first.runId,
        );
        expect(
          (await _recoverAcrossColdRestart(appDataDirectory: root))?.state,
          RestoreReceiptState.committed,
        );
      },
    );

    test(
      'startup snapshot receipt repair survives interruption before terminal archival',
      () async {
        await DatabaseInstallationGate.ensureReady(appDataDirectory: root);
        final receipt = root.listSync().whereType<File>().singleWhere(
          (f) =>
              p.basename(f.path).startsWith('database_installation_receipt_'),
        );
        await receipt.writeAsString('{broken receipt');
        const identity = '7a6b5648-fae2-40d4-8c15-464d1f339af4';
        final snapshot = await _createSqliteBackupFixture(
          root: root,
          prefix: 'known-identity',
          settings: {},
          databaseIdentity: identity,
        );
        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        await expectLater(
          RestoreStartupGate.recoverAndRequireBusinessReady(
            appDataDirectory: root,
            onStage: (stage) {
              if (stage == RestoreStartupStage.finishing) {
                throw StateError('interrupt_after_receipt_repair');
              }
            },
          ),
          throwsA(isA<StateError>()),
        );
        expect(
          (await DatabaseInstallationGate.read(
            appDataDirectory: root,
          ))!.databaseId,
          identity,
        );
        expect(
          (await _recoverAcrossColdRestart(appDataDirectory: root))?.state,
          RestoreReceiptState.committed,
        );
        expect(
          (await DatabaseInstallationGate.ensureReady(
            appDataDirectory: root,
          )).databaseId,
          identity,
        );
      },
    );

    test(
      'startup snapshot resolves old sandbox paths without following external links',
      () async {
        if (Platform.isWindows) return;
        final outside = await Directory.systemTemp.createTemp(
          'kelivo-outside-attachment-',
        );
        addTearDown(() => outside.delete(recursive: true));
        await File('${outside.path}/private.txt').writeAsString('outside');
        final upload = await Directory('${root.path}/upload').create();
        await File('${upload.path}/photo.png').writeAsString('image');
        await Link(
          '${upload.path}/linked.txt',
        ).create('${outside.path}/private.txt');
        final snapshot = await _createSqliteBackupFixture(
          root: root,
          prefix: 'sandbox',
          settings: {},
          messageParts: [
            const ImagePart(
              uri:
                  '/var/mobile/Containers/Data/Application/11111111-1111-1111-1111-111111111111/Documents/upload/photo.png',
              unavailable: true,
            ),
            const FilePart(
              uri: 'kelivo-file:///upload/linked.txt',
              name: 'linked.txt',
            ),
            FilePart(uri: '${outside.path}/private.txt', name: 'private.txt'),
          ],
        );
        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        expect(
          (await _recoverAcrossColdRestart(appDataDirectory: root))?.state,
          RestoreReceiptState.committed,
        );
        final repository = ChatDatabaseRepository.open(
          file: File('${root.path}/kelivo.db'),
        );
        try {
          final parts = (await repository.getMessagesRange(
            'fixture-conversation',
            start: 0,
            limit: 1,
          )).single.parts;
          expect(
            parts.whereType<ImagePart>().single.uri,
            'kelivo-file:///upload/photo.png',
          );
          expect(parts.whereType<ImagePart>().single.unavailable, isFalse);
          expect(
            parts.whereType<FilePart>().every((p) => p.unavailable),
            isTrue,
          );
        } finally {
          await repository.close();
        }
      },
    );

    test(
      'startup snapshot interrupted after preserving a run stays closed until retry',
      () async {
        final snapshot = await _createSqliteBackupFixture(
          root: root,
          prefix: 'interrupted-retry',
          settings: {},
        );
        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        final lease = await RestoreBusinessLease.acquire(
          appDataDirectory: root,
        );
        try {
          final lock = RestoreWorkspaceLock(appDataDirectory: root);
          await lock.synchronized(lock.beginSnapshotRecoveryWhileLocked);
        } finally {
          await lease.close();
        }
        expect(
          await RestoreStartupGate.hasPendingWork(appDataDirectory: root),
          isTrue,
        );
        await expectLater(
          _recoverAcrossColdRestart(appDataDirectory: root),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'restore_startup_snapshot_preparation_incomplete',
            ),
          ),
        );
        expect(await File('${root.path}/kelivo.db').exists(), isFalse);
        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        expect(
          (await _recoverAcrossColdRestart(appDataDirectory: root))?.state,
          RestoreReceiptState.committed,
        );
        await DatabaseInstallationGate.ensureReady(appDataDirectory: root);
      },
    );

    test(
      'startup snapshot reset abandons a published candidate and preserves the snapshot',
      () async {
        final snapshot = await _createSqliteBackupFixture(
          root: root,
          prefix: 'reset-after-publish',
          settings: {},
        );
        final snapshotHash = await _fileSha256(snapshot);
        await DataSync.prepareStartupSnapshotRestore(
          appDataDirectory: root,
          snapshot: snapshot,
        );
        final pending = (await RestoreStartupGate.inspect(
          appDataDirectory: root,
        ))!;
        // Simulate interruption after candidate publication, before its guard
        // was removed. A reset must end the whole attempt, not only its guard.
        await File(
          p.join(root.path, RestoreWorkspaceLock.snapshotRecoveryMarkerName),
        ).writeAsString('preparing snapshot recovery');
        await StartupRecoveryService.reset(appDataDirectory: root);
        expect(await _recoverAcrossColdRestart(appDataDirectory: root), isNull);
        await DatabaseInstallationGate.ensureReady(appDataDirectory: root);
        final repository = ChatDatabaseRepository.open(
          file: File('${root.path}/kelivo.db'),
        );
        try {
          expect(
            await repository.getMessagesRange(
              'fixture-conversation',
              start: 0,
              limit: 10,
            ),
            isEmpty,
          );
        } finally {
          await repository.close();
        }
        expect(await _fileSha256(snapshot), snapshotHash);
        final archived = root
            .listSync(recursive: true, followLinks: false)
            .whereType<Directory>()
            .where((entry) => p.basename(entry.path) == 'run_${pending.runId}')
            .single;
        expect(archived.path, contains('.kelivo_restore_failed_'));
      },
    );

    test('remapped conversations retain session output files', () async {
      final fixture = await _createSqliteBackupFixture(
        root: root,
        prefix: 'review-remap',
        settings: {},
        includeFiles: true,
        extraEntries: {
          'sessions/fixture-conversation/outputs/report.txt': 'backup output',
        },
      );
      final chat = ChatService();
      await chat.init();
      try {
        await chat.restoreConversation(
          Conversation(
            id: 'fixture-conversation',
            title: 'Different local conversation',
          ),
          [],
        );
        final local = File(
          '${root.path}/sessions/fixture-conversation/outputs/report.txt',
        );
        await WorkspaceFileCoordinator.run(local.path, () async {
          await local.parent.create(recursive: true);
          await local.writeAsString('local output');
        });
        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: chat,
        );
        final sessions = Directory('${root.path}/sessions');
        late Future<void> restoring;
        // Hold a workspace writer while the database assigns the imported ID.
        // The corresponding session output must not appear until it releases.
        await WorkspaceFileCoordinator.run(sessions.path, () async {
          restoring = sync.restoreFromLocalFile(
            fixture,
            const WebDavConfig(),
            mode: RestoreMode.merge,
          );
          final deadline = Stopwatch()..start();
          while (sync.lastMergeReport == null) {
            if (deadline.elapsed > const Duration(seconds: 10)) {
              fail('Chat merge did not publish its conversation mapping');
            }
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          final imported = sync
              .lastMergeReport!
              .remappedConversationIds['fixture-conversation']!;
          final importedFile = File(
            p.join(sessions.path, imported, 'outputs', 'report.txt'),
          );
          expect(await importedFile.exists(), isFalse);
        });
        await restoring;
        final newId = sync
            .lastMergeReport!
            .remappedConversationIds['fixture-conversation'];
        expect(newId, isNotNull);
        expect(
          await File(
            '${root.path}/sessions/fixture-conversation/outputs/report.txt',
          ).readAsString(),
          'local output',
        );
        expect(
          await File(
            '${root.path}/sessions/$newId/outputs/report.txt',
          ).readAsString(),
          'backup output',
          reason:
              'Imported conversation $newId must be able to open its outputs',
        );
      } finally {
        await chat.close();
      }
    });

    for (final includeChats in [true, false]) {
      test(
        'backup excludes private draft bytes (includeChats=$includeChats)',
        () async {
          SandboxPathResolver.debugSetDirs(
            docsDir: root.path,
            supportDir: root.path,
          );
          addTearDown(
            () => SandboxPathResolver.debugSetDirs(
              docsDir: null,
              supportDir: null,
            ),
          );
          final chat = ChatService();
          await chat.init();
          try {
            final conversation = await chat.createDraftConversation();
            final drafts = chat.composerDrafts!;
            await drafts.load(conversation.id);
            final source = await File(
              '${root.path}/selected.txt',
            ).writeAsString('published attachment');
            final input = ComposerDraftInput(
              text: 'published',
              documents: [
                DocumentAttachment(
                  path: source.path,
                  fileName: 'selected.txt',
                  mime: 'text/plain',
                ),
              ],
            );
            final first = await drafts.beginSubmission(conversation.id, input);
            final sent = await drafts.prepareSubmissionInput(
              input.toInput(submission: first),
            );
            await chat.beginSendGeneration(
              conversationId: conversation.id,
              userParts: [
                TextPart('published'),
                FilePart(
                  uri: SandboxPathResolver.canonicalize(
                    sent.documents.single.path,
                  ),
                  name: 'selected.txt',
                  mime: 'text/plain',
                ),
              ],
              modelId: 'model',
              providerId: 'provider',
              draftSubmission: first,
            );
            await drafts.finishSubmission(first);
            final secretFile = await File(
              '${root.path}/unsent.txt',
            ).writeAsString('draft-file-secret-2718');
            final privateInput = ComposerDraftInput(
              text: 'draft-text-secret-3141',
              documents: [
                DocumentAttachment(
                  path: secretFile.path,
                  fileName: 'unsent.txt',
                  mime: 'text/plain',
                ),
              ],
            );
            final second = await drafts.beginSubmission(
              conversation.id,
              privateInput,
            );
            final interrupted = await drafts.prepareSubmissionInput(
              privateInput.toInput(submission: second),
            );
            final tempFolder = Directory('${root.path}/drafts/temporary-chat');
            await tempFolder.create(recursive: true);
            await File(
              '${tempFolder.path}/private.txt',
            ).writeAsString('temporary-secret');
            expect(await File(sent.documents.single.path).exists(), isTrue);
            expect(
              await drafts.publishedFiles(),
              contains(
                'kelivo-file:///upload/${p.basename(sent.documents.single.path)}',
              ),
            );
            final sync = DataSync(
              businessRepository: businessRepository,
              chatService: chat,
            );
            final backup = await sync.prepareBackupFile(
              WebDavConfig(
                scope: BackupScope(
                  excluded: {if (!includeChats) BackupCategory.chats},
                ),
              ),
            );
            final stream = InputFileStream(backup.path);
            final archive = ZipDecoder().decodeStream(stream);
            try {
              expect(
                archive.findFile(
                  'upload/${p.basename(sent.documents.single.path)}',
                ),
                isNotNull,
              );
              expect(
                archive.findFile(
                  'upload/${p.basename(interrupted.documents.single.path)}',
                ),
                isNull,
              );
              expect(
                archive.files.where(
                  (entry) => entry.name.startsWith('drafts/'),
                ),
                isEmpty,
              );
              for (final entry in archive.files.where(
                (entry) => entry.isFile,
              )) {
                final bytes = entry.readBytes()!;
                expect(
                  _containsContiguousBytes(
                    bytes,
                    utf8.encode('draft-file-secret-2718'),
                  ),
                  isFalse,
                  reason: entry.name,
                );
                expect(
                  _containsContiguousBytes(
                    bytes,
                    utf8.encode('draft-text-secret-3141'),
                  ),
                  isFalse,
                  reason: entry.name,
                );
              }
            } finally {
              archive.clear();
              await stream.close();
              await backup.delete();
            }
            expect(
              (await drafts.load(conversation.id)).pending?.text,
              'draft-text-secret-3141',
            );
          } finally {
            await chat.close();
          }
        },
      );
    }

    for (final automaticCleanup in [true, false]) {
      test(
        'packing preserves attachments during cleanup (automatic=$automaticCleanup)',
        () async {
          SandboxPathResolver.debugSetDirs(
            docsDir: root.path,
            supportDir: root.path,
          );
          addTearDown(() => SandboxPathResolver.debugSetDirs());
          // Settings are packed before attachments. Keep the real ZIP worker
          // busy long enough for the concurrent database/file cleanup to run.
          await businessRepository.setPreference(
            'backup_test_padding',
            'x' * (16 * 1024 * 1024),
          );
          final file = File('${root.path}/upload/expired-attachment.txt');
          final chat = ChatService();
          Future<void>? maintenance;
          try {
            await chat.init();
            await file.parent.create(recursive: true);
            await file.writeAsString('attachment bytes at backup start');
            final conversation = await chat.createConversation(title: 'Old');
            await chat.addMessage(
              conversationId: conversation.id,
              role: 'user',
              parts: [
                FilePart(
                  uri: SandboxPathResolver.canonicalize(file.path),
                  name: 'expired-attachment.txt',
                  mime: 'text/plain',
                ),
              ],
            );
            // Both cleanup paths can remove only unreferenced attachments.
            // Deleting the conversation leaves the file within its grace period.
            await chat.deleteConversation(conversation.id);
            expect(await file.exists(), isTrue);
            final sync = DataSync(
              businessRepository: businessRepository,
              chatService: chat,
            );
            final backup = await sync.prepareBackupFile(
              const WebDavConfig(),
              onProgress: (progress) {
                if (progress.phase == BackupPhase.packing) {
                  maintenance ??= automaticCleanup
                      ? chat.runAssetMaintenance(
                          now: DateTime.now().toUtc().add(
                            const Duration(days: 8),
                          ),
                        )
                      : StorageUsageService.deleteUploadFiles(
                          [file.path],
                          images: false,
                        ).then<void>((removed) => expect(removed, 1));
                }
              },
            );
            addTearDown(() => DataSync.cleanupTemporaryBackupFile(backup));
            expect(maintenance, isNotNull);
            await maintenance;
            expect(await file.exists(), isFalse);
            final input = InputFileStream(backup.path);
            final archive = ZipDecoder().decodeStream(input);
            try {
              final attachment = archive.findFile(
                'upload/expired-attachment.txt',
              );
              expect(attachment, isNotNull);
              expect(
                utf8.decode(attachment!.readBytes()!),
                'attachment bytes at backup start',
              );
            } finally {
              archive.clearSync();
              input.closeSync();
            }
          } finally {
            try {
              await maintenance;
            } finally {
              await chat.close();
            }
          }
        },
      );
    }

    test('queued backup cancellation leaves later exports usable', () async {
      final chat = _PausedSnapshotChatService();
      await chat.init();
      addTearDown(chat.close);
      final sync = DataSync(
        businessRepository: businessRepository,
        chatService: chat,
      );
      final first = sync.prepareBackupFile(const WebDavConfig());
      await chat.snapshotStarted.future;
      final token = BackupCancelToken();
      addTearDown(token.dispose);
      final preparing = Completer<void>();
      try {
        final cancelled = sync.prepareBackupFile(
          const WebDavConfig(),
          cancelToken: token,
          onProgress: (progress) {
            if (progress.phase == BackupPhase.preparing &&
                !preparing.isCompleted) {
              preparing.complete();
            }
          },
        );
        final rejected = expectLater(
          cancelled,
          throwsA(isA<BackupCancelledException>()),
        );
        await preparing.future;
        token.cancel();
        await rejected.timeout(const Duration(seconds: 3));
      } finally {
        chat.resumeSnapshot.complete();
        final backup = await first;
        await DataSync.cleanupTemporaryBackupFile(backup);
      }
      try {
        final backup = await sync.prepareBackupFile(const WebDavConfig());
        expect(await backup.exists(), isTrue);
        await DataSync.cleanupTemporaryBackupFile(backup);
      } finally {
        await chat.close();
      }
    });

    test(
      'attachment deletion waits for a cancelled snapshot worker to exit',
      () async {
        final chat = _PausedSnapshotChatService();
        await chat.init();
        addTearDown(chat.close);
        final exited = Completer<void>();
        chat.snapshotFailure = BackupCancelledException(
          isolateExited: false,
          isolateExit: exited.future,
        );
        final file = File('${root.path}/upload/retained.txt');
        await file.parent.create(recursive: true);
        await file.writeAsString('still in use by worker');
        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: chat,
        );
        final backup = sync.prepareBackupFile(const WebDavConfig());
        final rejected = expectLater(
          backup,
          throwsA(isA<BackupCancelledException>()),
        );
        await chat.snapshotStarted.future;
        chat.resumeSnapshot.complete();
        await rejected;
        final deleting = StorageUsageService.deleteUploadFiles([
          file.path,
        ], images: false);
        try {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          expect(await file.exists(), isTrue);
        } finally {
          exited.complete();
          expect(await deleting, 1);
        }
        expect(await file.exists(), isFalse);
      },
    );

    test(
      'stores compressed attachments and deflates other entries in the same ZIP',
      () async {
        final uploadDir = Directory('${root.path}/upload');
        await uploadDir.create(recursive: true);
        final uploadFile = File('${uploadDir.path}/large.bin');
        await uploadFile.writeAsBytes(List<int>.filled(1024 * 1024, 7));
        final mediaFile = File('${uploadDir.path}/pictures.ZIP');
        final mediaBytes = utf8.encode('compressed attachment bytes');
        await mediaFile.writeAsBytes(mediaBytes);
        final fontsDir = Directory('${root.path}/fonts');
        await fontsDir.create(recursive: true);
        final fontFile = File('${fontsDir.path}/custom.ttf');
        await fontFile.writeAsBytes(List<int>.filled(256, 9));

        final tmpDir = await BackupStaging.root();
        final staleWorkDir = Directory(
          '${tmpDir.path}/kelivo_backup_2000-01-01T00-00-00.000000',
        );
        await staleWorkDir.create(recursive: true);
        await File('${staleWorkDir.path}/orphan.zip').writeAsString('old');
        final staleZip = File(
          '${tmpDir.path}/kelivo_backup_2000-01-01T00-00-01.000000.zip',
        );
        await staleZip.writeAsString('old');
        final staleLegacy = File('${tmpDir.path}/_bk_chats.json');
        await staleLegacy.writeAsString('{}');
        await staleLegacy.setLastModified(DateTime(2000));
        // Another live task owns this directory.
        final freshWorkDir = Directory(
          '${tmpDir.path}/kelivo_backup_'
          '${DateTime.now().toIso8601String().replaceAll(':', '-')}',
        );
        await freshWorkDir.create(recursive: true);
        DataSync.registerLiveTempPath(freshWorkDir.path);

        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );
        final events = <BackupProgress>[];
        final backupFile = await sync.prepareBackupFile(
          const WebDavConfig(
            scope: BackupScope(excluded: {BackupCategory.chats}),
          ),
          onProgress: events.add,
        );

        expect(await staleWorkDir.exists(), isFalse);
        expect(await staleZip.exists(), isFalse);
        expect(await staleLegacy.exists(), isFalse);
        expect(await freshWorkDir.exists(), isTrue);
        DataSync.unregisterLiveTempPath(freshWorkDir.path);
        await freshWorkDir.delete(recursive: true);

        final input = InputFileStream(backupFile.path);
        Archive? archive;
        try {
          archive = ZipDecoder().decodeStream(input);
          final checks = events.where((e) => e.phase == BackupPhase.verifying);
          expect(checks.last.unit, BackupProgressUnit.items);
          expect(checks.last.total, archive.length);
          expect(checks.last.processed, archive.length);
          final settingsEntry = archive.findFile('settings.json');
          final manifestEntry = archive.findFile('manifest.json');
          final uploadEntry = archive.findFile('upload/large.bin');
          final fontEntry = archive.findFile('fonts/custom.ttf');

          expect(settingsEntry, isNotNull);
          expect(manifestEntry, isNotNull);
          expect(uploadEntry, isNotNull);
          expect(fontEntry, isNotNull);
          expect(settingsEntry!.compression, CompressionType.deflate);
          expect(uploadEntry!.compression, CompressionType.deflate);
          expect(fontEntry!.compression, CompressionType.deflate);
          expect(uploadEntry.readBytes(), List<int>.filled(1024 * 1024, 7));
          expect(fontEntry.readBytes(), List<int>.filled(256, 9));
          final manifest =
              jsonDecode(utf8.decode(manifestEntry!.readBytes()!))
                  as Map<String, dynamic>;
          final manifestEntries = manifest['entries'] as Map;
          final media = archive.findFile('upload/pictures.ZIP')!;
          expect(media.compression, CompressionType.none);
          expect(
            (media.rawContent as ZipFile).compressedSize,
            mediaBytes.length,
          );
          expect(media.readBytes(), mediaBytes);
          expect(
            manifestEntries['upload/pictures.ZIP']['sha256'],
            await _fileSha256(mediaFile),
          );

          expect(
            (manifestEntries['upload/large.bin'] as Map)['sha256'],
            await _fileSha256(uploadFile),
          );
          expect(
            (manifestEntries['fonts/custom.ttf'] as Map)['sha256'],
            await _fileSha256(fontFile),
          );
        } finally {
          archive?.clearSync();
          input.closeSync();
        }
        expect(
          _containsContiguousBytes(await backupFile.readAsBytes(), const [
            0x50,
            0x4b,
            0x06,
            0x06,
          ]),
          isTrue,
          reason: 'normal backups must publish a ZIP64 end record',
        );

        expect(
          await File('${backupFile.parent.path}/_bk_settings.json').exists(),
          isFalse,
        );

        await DataSync.cleanupTemporaryBackupFile(backupFile);

        expect(await backupFile.exists(), isFalse);
        expect(await backupFile.parent.exists(), isFalse);
      },
    );

    test(
      'retained local recovery copies still read back the complete payload',
      () async {
        final chat = ChatService();
        await chat.init();
        addTearDown(chat.close);
        final events = <BackupProgress>[];
        final snapshot = await DataSync(
          chatService: chat,
          businessRepository: businessRepository,
        ).prepareLocalSnapshotArchive(onProgress: events.add);
        addTearDown(() => DataSync.cleanupTemporaryBackupFile(snapshot.file));
        final last = events.lastWhere(
          (event) => event.phase == BackupPhase.verifying,
        );
        expect(last.unit, BackupProgressUnit.bytes);
        expect(last.processed, last.total);
        expect(last.processed, greaterThan(4096));
      },
    );

    for (final extension in ['bin', 'zip']) {
      test(
        'streaming export verify rejects a corrupted .$extension entry',
        () async {
          final uploadDir = Directory('${root.path}/upload');
          await uploadDir.create(recursive: true);
          await File('${uploadDir.path}/payload.$extension').writeAsBytes(
            List<int>.generate(64 * 1024, (index) => index % 251),
            flush: true,
          );
          final sync = DataSync(
            businessRepository: businessRepository,
            chatService: ChatService(),
          );
          final backupFile = await sync.prepareBackupFile(
            const WebDavConfig(
              scope: BackupScope(excluded: {BackupCategory.chats}),
            ),
          );
          addTearDown(() => DataSync.cleanupTemporaryBackupFile(backupFile));

          final expected = await _expectedPackedEntriesFromManifest(backupFile);
          DataSync.verifyPackedBackupSync(
            zipPath: backupFile.path,
            expectedEntries: expected,
          );

          final bytes = await backupFile.readAsBytes();
          // Locate the payload's local ZIP header: the archive midpoint can
          // fall in central-directory metadata as the manifest grows.
          final name = utf8.encode('upload/payload.$extension');
          var flipAt = -1;
          for (
            var offset = 0;
            offset + 30 + name.length < bytes.length;
            offset++
          ) {
            if (bytes[offset] != 0x50 ||
                bytes[offset + 1] != 0x4b ||
                bytes[offset + 2] != 0x03 ||
                bytes[offset + 3] != 0x04) {
              continue;
            }
            final nameLength = bytes[offset + 26] | (bytes[offset + 27] << 8);
            final extraLength = bytes[offset + 28] | (bytes[offset + 29] << 8);
            if (nameLength != name.length ||
                !List.generate(
                  name.length,
                  (i) => bytes[offset + 30 + i],
                ).asMap().entries.every((e) => e.value == name[e.key])) {
              continue;
            }
            flipAt = offset + 30 + nameLength + extraLength;
            break;
          }
          expect(flipAt, greaterThanOrEqualTo(0));
          bytes[flipAt] = bytes[flipAt] ^ 0xff;
          await backupFile.writeAsBytes(bytes, flush: true);

          expect(
            () => DataSync.verifyPackedBackupSync(
              zipPath: backupFile.path,
              expectedEntries: expected,
            ),
            throwsA(anything),
          );
        },
      );
    }

    test(
      'streaming export verify rejects a packed zip when manifest.json hash mismatches',
      () async {
        final uploadDir = Directory('${root.path}/upload');
        await uploadDir.create(recursive: true);
        await File('${uploadDir.path}/payload.bin').writeAsBytes(
          List<int>.generate(8 * 1024, (index) => index % 251),
          flush: true,
        );
        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );
        final backupFile = await sync.prepareBackupFile(
          const WebDavConfig(
            scope: BackupScope(excluded: {BackupCategory.chats}),
          ),
        );
        addTearDown(() => DataSync.cleanupTemporaryBackupFile(backupFile));

        final expected = await _expectedPackedEntriesFromManifest(backupFile);
        DataSync.verifyPackedBackupSync(
          zipPath: backupFile.path,
          expectedEntries: expected,
        );

        final mutated = Map<String, ({int bytes, String sha256})>.from(
          expected,
        );
        mutated['manifest.json'] = (
          bytes: expected['manifest.json']?.bytes ?? 1,
          sha256: '0' * 64,
        );

        expect(
          () => DataSync.verifyPackedBackupSync(
            zipPath: backupFile.path,
            expectedEntries: mutated,
          ),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              contains('manifest'),
            ),
          ),
        );
      },
    );

    test('export does not create a sibling extract directory', () async {
      final uploadDir = Directory('${root.path}/upload');
      await uploadDir.create(recursive: true);
      await File(
        '${uploadDir.path}/payload.bin',
      ).writeAsBytes(List<int>.filled(32 * 1024, 5), flush: true);
      await stagingDirectory.create(recursive: true);
      final createdVerify = <String>[];
      final watch = stagingDirectory.watch(recursive: true).listen((event) {
        if (p.basename(event.path) == '_verify') {
          createdVerify.add(event.path);
        }
      });
      addTearDown(watch.cancel);

      final sync = DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      );
      final backupFile = await sync.prepareBackupFile(
        const WebDavConfig(
          scope: BackupScope(excluded: {BackupCategory.chats}),
        ),
      );
      addTearDown(() => DataSync.cleanupTemporaryBackupFile(backupFile));
      await Future<void>.delayed(Duration.zero);

      expect(createdVerify, isEmpty);
      expect(
        Directory(p.join(backupFile.parent.path, '_verify')).existsSync(),
        isFalse,
      );
      expect(backupFile.parent.listSync().whereType<Directory>(), isEmpty);
      expect(
        backupFile.parent.listSync().map((entity) => p.basename(entity.path)),
        [p.basename(backupFile.path)],
      );
    });

    test(
      'export succeeds for a package that restore still size-rejects',
      () async {
        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );
        final backupFile = await sync.prepareBackupFile(_withoutChatsOrAssets);
        addTearDown(() => DataSync.cleanupTemporaryBackupFile(backupFile));
        expect(await backupFile.exists(), isTrue);
        expect(
          Directory(p.join(backupFile.parent.path, '_verify')).existsSync(),
          isFalse,
        );

        const oversizedManifestBytes = 16 * 1024 * 1024 + 1;
        // Restore reads the size from the central directory, not the trailing
        // data descriptor. Confirm the fixture changes manifest.json itself.
        await _overwriteCentralDirectoryUncompressedSize(
          backupFile,
          oversizedManifestBytes,
        );
        final archive = ZipDecoder().decodeBytes(
          await backupFile.readAsBytes(),
        );
        try {
          expect(
            archive.findFile('manifest.json')!.size,
            oversizedManifestBytes,
          );
        } finally {
          archive.clearSync();
        }
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();

        await expectLater(
          sync.restoreFromLocalFile(backupFile, _withoutChatsOrAssets),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              'manifest_size',
            ),
          ),
        );
        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
      },
    );

    test('cancelling packing deletes the work directory', () async {
      final uploadDir = Directory('${root.path}/upload');
      await uploadDir.create(recursive: true);
      await File(
        '${uploadDir.path}/payload.bin',
      ).writeAsBytes(List<int>.filled(2 * 1024 * 1024, 3));

      final token = BackupCancelToken();
      addTearDown(token.dispose);
      final sync = DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      );

      await expectLater(
        sync.prepareBackupFile(
          const WebDavConfig(
            scope: BackupScope(excluded: {BackupCategory.chats}),
          ),
          onProgress: (progress) {
            if (progress.phase == BackupPhase.packing) {
              token.cancel();
            }
          },
          cancelToken: token,
        ),
        throwsA(isA<BackupCancelledException>()),
      );

      if (await stagingDirectory.exists()) {
        final leftovers = stagingDirectory
            .listSync(recursive: true, followLinks: false)
            .map((entity) => p.basename(entity.path))
            .toList();
        expect(
          leftovers.where(
            (name) =>
                name.startsWith('kelivo_backup_') ||
                name.startsWith('_bk_') ||
                name.endsWith('.zip'),
          ),
          isEmpty,
        );
      }
      final retry = await sync.prepareBackupFile(
        const WebDavConfig(
          scope: BackupScope(excluded: {BackupCategory.chats}),
        ),
      );
      expect(await retry.exists(), isTrue);
      await DataSync.cleanupTemporaryBackupFile(retry);
    });

    test('cancel after pack worker success does not return the zip', () async {
      final token = BackupCancelToken()..cancel();
      addTearDown(token.dispose);
      final zip = File('${root.path}/packed.zip');
      await zip.writeAsBytes([1, 2, 3], flush: true);

      expect(
        () => DataSync.takePreparedBackupFile(zip, token),
        throwsA(isA<BackupCancelledException>()),
      );

      final events = <BackupProgress>[];
      final liveToken = BackupCancelToken();
      addTearDown(liveToken.dispose);
      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).prepareBackupFile(
          _withoutChatsOrAssets,
          cancelToken: liveToken,
          onProgress: (progress) {
            events.add(progress);
            if (progress.phase == BackupPhase.verifying &&
                progress.total != null &&
                progress.processed >= progress.total!) {
              liveToken.cancel();
            }
          },
        ),
        throwsA(isA<BackupCancelledException>()),
      );
      expect(
        events.map((event) => event.phase),
        contains(BackupPhase.verifying),
      );
      if (await stagingDirectory.exists()) {
        final leftovers = stagingDirectory
            .listSync(recursive: true, followLinks: false)
            .map((entity) => p.basename(entity.path))
            .toList();
        expect(
          leftovers.where(
            (name) =>
                name.startsWith('kelivo_backup_') ||
                name.startsWith('_bk_') ||
                name.endsWith('.zip'),
          ),
          isEmpty,
        );
      }
    });

    test(
      'extracting a versioned zip emits a final 100% extracting event',
      () async {
        final zip = await _createSqliteBackupFixture(
          root: root,
          prefix: 'extract_progress',
          settings: const {},
        );
        final events = <BackupProgress>[];
        final chatService = ChatService();
        await chatService.init();
        addTearDown(chatService.close);

        await DataSync(
          businessRepository: businessRepository,
          chatService: chatService,
        ).restoreFromLocalFile(zip, _withoutAssets, onProgress: events.add);

        final extracting = events
            .where((event) => event.phase == BackupPhase.extracting)
            .toList();
        expect(extracting, isNotEmpty);
        expect(extracting.last.total, isNotNull);
        expect(extracting.last.total, greaterThan(0));
        expect(extracting.last.processed, extracting.last.total);
      },
    );

    test(
      'validates normalized SQLite bytes after checking the input during extraction',
      () async {
        final zip = await _createSqliteBackupFixture(
          root: root,
          prefix: 'validate_tail',
          settings: const {},
        );
        final events = <BackupProgress>[];
        final chatService = ChatService();
        await chatService.init();
        addTearDown(chatService.close);

        await DataSync(
          businessRepository: businessRepository,
          chatService: chatService,
        ).restoreFromLocalFile(zip, _withoutAssets, onProgress: events.add);

        final prepared = events
            .takeWhile((e) => e.phase != BackupPhase.stagingCandidate)
            .toList();
        expect(
          prepared.map((e) => e.phase),
          containsAllInOrder([
            BackupPhase.extracting,
            BackupPhase.checkingDatabase,
            BackupPhase.validating,
            BackupPhase.finalizing,
          ]),
        );
        final checking = prepared.indexWhere(
          (e) => e.phase == BackupPhase.checkingDatabase,
        );
        expect(
          prepared
              .take(checking)
              .where((e) => e.phase == BackupPhase.validating),
          isEmpty,
          reason: 'User imports check the original payload during extraction.',
        );
        final validation = prepared.lastWhere(
          (e) => e.phase == BackupPhase.validating,
        );
        expect(validation.unit, BackupProgressUnit.bytes);
        expect(validation.processed, validation.total);
      },
    );

    test('DEFLATE back-references hash in multi-byte slices', () {
      final prefix = List<int>.generate(16, (index) => index + 1);
      const count = 200000;
      final hashed = DataSync.debugHashBackReference(
        prefix: prefix,
        distance: prefix.length,
        count: count,
      );
      expect(hashed.sliceSizes, isNotEmpty);
      expect(hashed.sliceSizes.every((size) => size > 1), isTrue);
      expect(hashed.sliceSizes.reduce((a, b) => a + b), count);

      final expected = sha256.convert([
        ...prefix,
        for (var i = 0; i < count; i++) prefix[i % prefix.length],
      ]).toString();
      expect(hashed.digest, expected);
    });

    test('cancelling extracting deletes the restore directory', () async {
      final settingsFile = File('${root.path}/extract_cancel_settings.json');
      await settingsFile.writeAsString('{}');
      final blob = File('${root.path}/extract_cancel.bin');
      await blob.writeAsBytes(List<int>.filled(2 * 1024 * 1024, 5));
      final zipFile = File('${root.path}/extract_cancel.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(settingsFile, 'settings.json');
      encoder.addFileSync(blob, 'upload/blob.bin');
      encoder.closeSync();

      final token = BackupCancelToken();
      addTearDown(token.dispose);
      final sync = DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      );

      await expectLater(
        sync.restoreFromLocalFile(
          zipFile,
          const WebDavConfig(
            scope: BackupScope(excluded: {BackupCategory.chats}),
          ),
          onProgress: (progress) {
            if (progress.phase == BackupPhase.extracting) {
              token.cancel();
            }
          },
          cancelToken: token,
        ),
        throwsA(isA<BackupCancelledException>()),
      );

      if (await stagingDirectory.exists()) {
        final leftovers = stagingDirectory
            .listSync(followLinks: false)
            .map((entity) => p.basename(entity.path))
            .toList();
        expect(leftovers.where((name) => name.startsWith('restore_')), isEmpty);
      }
    });

    test(
      'cancelling after legacy chat parse does not overwrite live chats',
      () async {
        final chatService = ChatService();
        await chatService.init();
        addTearDown(chatService.close);
        final existing = await chatService.createConversation(title: 'Live');

        final settingsFile = File('${root.path}/legacy_cancel_settings.json');
        await settingsFile.writeAsString(jsonEncode({'theme': 'dark'}));
        final chatsFile = File('${root.path}/legacy_cancel_chats.json');
        await chatsFile.writeAsString(
          jsonEncode({
            'conversations': [
              Conversation(
                id: 'imported-conversation',
                title: 'Imported',
                messageIds: const ['imported-message'],
              ).toJson(),
            ],
            'messages': [
              ChatMessage(
                id: 'imported-message',
                role: 'user',
                content: 'imported',
                conversationId: 'imported-conversation',
              ).toJson(),
            ],
          }),
        );
        final zipFile = File('${root.path}/legacy_cancel_restore.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(settingsFile, 'settings.json');
        encoder.addFileSync(chatsFile, 'chats.json');
        encoder.closeSync();

        final token = BackupCancelToken();
        addTearDown(token.dispose);

        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: chatService,
          ).restoreFromLocalFile(
            zipFile,
            _withoutAssets,
            onProgress: (progress) {
              if (progress.phase == BackupPhase.readingSettings) {
                token.cancel();
              }
            },
            cancelToken: token,
          ),
          throwsA(isA<BackupCancelledException>()),
        );

        expect(chatService.getConversation(existing.id), isNotNull);
        expect(chatService.getConversation('imported-conversation'), isNull);
      },
    );

    test(
      'listBackupFiles cancel closes the client and reports listingRemote',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() async {
          await server.close(force: true);
        });
        server.listen((_) {});

        final token = BackupCancelToken();
        addTearDown(token.dispose);
        final phases = <BackupPhase>[];
        final future =
            DataSync(
              businessRepository: businessRepository,
              chatService: ChatService(),
            ).listBackupFiles(
              WebDavConfig(
                url: 'http://${server.address.address}:${server.port}',
                path: 'kelivo_backups',
              ),
              onProgress: (progress) => phases.add(progress.phase),
              cancelToken: token,
            );
        await Future<void>.delayed(const Duration(milliseconds: 40));
        token.cancel();

        await expectLater(future, throwsA(isA<BackupCancelledException>()));
        expect(phases, contains(BackupPhase.listingRemote));
      },
    );

    test('cancelling staging leaves no published restore receipt', () async {
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'staging_cancel',
        settings: const {},
      );
      final token = BackupCancelToken();
      addTearDown(token.dispose);
      final chatService = ChatService();
      addTearDown(chatService.close);

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: chatService,
        ).restoreFromLocalFile(
          zipFile,
          _withoutAssets,
          onProgress: (progress) {
            if (progress.phase == BackupPhase.stagingCandidate) {
              token.cancel();
            }
          },
          cancelToken: token,
        ),
        throwsA(isA<BackupCancelledException>()),
      );

      expect(await RestoreStartupGate.inspect(appDataDirectory: root), isNull);
    });

    test(
      'saved encryption preference rejects export without a password',
      () async {
        final preferences = BusinessPreferences(businessRepository);
        await preferences.setBool('backup_encryption_enabled_v1', true);
        final chat = ChatService();
        addTearDown(chat.dispose);
        final sync = DataSync(
          businessRepository: businessRepository,
          businessPreferences: preferences,
          chatService: chat,
        );
        await expectLater(
          sync.prepareBackupFile(_withoutChatsOrAssets),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              'backup_password_required',
            ),
          ),
        );
        expect(await stagingDirectory.exists(), isFalse);
        expect(preferences.getBool('backup_encryption_enabled_v1'), isTrue);
      },
    );

    test(
      'encrypted export retries before restoring and cleans plaintext',
      () async {
        final service = BusinessRestoreService(businessRepository);
        await service.overwrite({'global_proxy_password_v1': 'backup-secret'});
        final chat = ChatService();
        addTearDown(chat.dispose);
        final preferences = BusinessPreferences(businessRepository);
        await preferences.setString(
          BackupEncryptionAlgorithm.preferenceKey,
          'ChaCha20-Poly1305',
        );
        final sync = DataSync(
          businessRepository: businessRepository,
          businessPreferences: preferences,
          chatService: chat,
        );
        final backup = await sync.exportToFile(
          _withoutChatsOrAssets,
          password: 'my backup password',
        );
        addTearDown(() => DataSync.cleanupTemporaryBackupFile(backup));
        expect(backup.path, endsWith('.kbackup'));
        expect(await BackupEncryption.isEncrypted(backup), isTrue);
        expect(
          (await backup.parent.list().toList()).map((e) => p.basename(e.path)),
          [p.basename(backup.path)],
        );
        final original = await backup.readAsBytes();
        expect(original[8], 4);
        await preferences.setString(
          BackupEncryptionAlgorithm.preferenceKey,
          'AES-256-GCM',
        );
        expect(
          _containsContiguousBytes(original, utf8.encode('backup-secret')),
          isFalse,
        );
        expect(
          _containsContiguousBytes(original, utf8.encode('settings.json')),
          isFalse,
        );
        await service.overwrite({'global_proxy_password_v1': 'live-secret'});
        final retries = <bool>[];
        await sync.restoreFromLocalFile(
          backup,
          _withoutChatsOrAssets,
          onPassword: ({required retry}) async {
            retries.add(retry);
            expect(
              (await service.exportSettings())['global_proxy_password_v1'],
              'live-secret',
            );
            expect(
              await RestoreStartupGate.inspect(appDataDirectory: root),
              isNull,
            );
            return retry ? 'my backup password' : 'wrong password';
          },
        );
        expect(retries, [false, true]);
        expect(
          (await service.exportSettings())['global_proxy_password_v1'],
          'backup-secret',
        );
        expect(await backup.readAsBytes(), original);
        expect(
          (await stagingDirectory.list().toList()).where(
            (e) => p.basename(e.path).startsWith('kelivo_decrypted_'),
          ),
          isEmpty,
        );

        await service.overwrite({'global_proxy_password_v1': 'keep-on-cancel'});
        await expectLater(
          sync.restoreFromLocalFile(
            backup,
            _withoutChatsOrAssets,
            onPassword: ({required retry}) async => null,
          ),
          throwsA(isA<BackupCancelledException>()),
        );
        expect(
          (await service.exportSettings())['global_proxy_password_v1'],
          'keep-on-cancel',
        );
        expect(
          (await stagingDirectory.list().toList()).where(
            (e) => p.basename(e.path).startsWith('kelivo_decrypted_'),
          ),
          isEmpty,
        );
      },
    );

    test(
      'rejects a plaintext ZIP substituted for a local encrypted backup',
      () async {
        final zip = File('${root.path}/substituted.kbackup');
        final encoder = ZipFileEncoder()..create(zip.path);
        encoder.addFileSync(validSettingsFile, 'settings.json');
        encoder.closeSync();
        final service = BusinessRestoreService(businessRepository);
        await service.overwrite({'global_proxy_password_v1': 'keep-secret'});
        final chat = ChatService();
        addTearDown(chat.dispose);
        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: chat,
        );
        await expectLater(
          sync.restoreFromLocalFile(zip, _withoutChatsOrAssets),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'reason',
              'backup_encryption_header',
            ),
          ),
        );
        expect(
          (await service.exportSettings())['global_proxy_password_v1'],
          'keep-secret',
        );
        expect(
          await RestoreStartupGate.inspect(appDataDirectory: root),
          isNull,
        );
      },
    );

    test(
      'encrypted backup asks schema consent only after authentication',
      () async {
        final zip = await _createSqliteBackupFixture(
          root: root,
          prefix: 'encrypted_future',
          settings: const {},
          schemaVersionOverride: AppDatabase.currentSchemaVersion + 1,
        );
        final encrypted = File('${root.path}/future.kbackup');
        await BackupEncryption.encryptFile(
          source: zip,
          destination: encrypted,
          password: 'future password',
        );
        expect(await DataSync.inspectBackupCompatibility(encrypted), isNull);
        final chat = ChatService();
        addTearDown(chat.dispose);
        final order = <String>[];
        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: chat,
          ).restoreFromLocalFile(
            encrypted,
            _withoutAssets,
            onPassword: ({required retry}) async {
              order.add('password');
              return 'future password';
            },
            onForwardCompatibility: (compatibility) async {
              order.add('schema');
              expect(
                compatibility.verdict,
                BackupSchemaVerdict.forwardUndeclared,
              );
              return ForwardCompatibilityAnswer.refuse;
            },
          ),
          throwsA(isA<BackupCancelledException>()),
        );
        expect(order, ['password', 'schema']);
        expect(
          await RestoreStartupGate.inspect(appDataDirectory: root),
          isNull,
        );
        expect(await stagingDirectory.list().toList(), isEmpty);
      },
    );

    test(
      'WebDAV multistatus MOVE failures never publish a backup and remove only the partial',
      () async {
        HttpOverrides.global = null;
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final methods = <String>[];
        server.listen((req) async {
          await req.drain<void>();
          switch (req.method) {
            case 'PROPFIND':
              req.response.statusCode = 207;
              req.response.write('<d:multistatus xmlns:d="DAV:"/>');
            case 'MKCOL':
              req.response.statusCode = 201;
            case 'PUT':
              methods.add('put ${req.uri.path}');
              req.response.statusCode = 201;
            case 'MOVE':
              methods.add('move ${req.uri.path}');
              req.response.statusCode = 207;
              req.response.write(
                '<d:multistatus xmlns:d="DAV:"><d:response><d:status>HTTP/1.1 507 Insufficient Storage</d:status></d:response></d:multistatus>',
              );
            case 'DELETE':
              methods.add('delete ${req.uri.path}');
              req.response.statusCode = 204;
          }
          await req.response.close();
        });
        final cfg = WebDavConfig(
          url: 'http://127.0.0.1:${server.port}',
          scope: _withoutChatsOrAssets.scope,
        );
        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: ChatService(),
          ).backupToWebDav(cfg),
          throwsException,
        );
        expect(methods.map((m) => m.split(' ').first), [
          'put',
          'move',
          'delete',
        ]);
        expect(methods.every((m) => m.endsWith('.zip.partial')), true);
      },
    );
    for (final useS3 in [false, true]) {
      test(
        '${useS3 ? 'S3' : 'WebDAV'} uploads, lists and restores encrypted backups',
        () async {
          HttpOverrides.global = null;
          final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
          addTearDown(() => server.close(force: true));
          final objects = <String, List<int>>{};
          final mimeTypes = <String, String?>{};
          var denyBucketListing = false;
          server.listen((request) async {
            final path = request.uri.path;
            if (request.method == 'MOVE') {
              final destination = Uri.parse(
                request.headers.value('Destination')!,
              ).path;
              objects[destination] = objects.remove(path)!;
              mimeTypes[destination] = mimeTypes.remove(path);
              request.response.statusCode = 201;
            } else if (request.method == 'DELETE') {
              objects.remove(path);
              request.response.statusCode = 204;
            } else if (request.headers.value('x-amz-copy-source')
                case final String source) {
              objects[path] = objects[source]!;
              mimeTypes[path] = mimeTypes[source];
              request.response.write(
                '<CopyObjectResult><ETag>ok</ETag></CopyObjectResult>',
              );
            } else if (request.method == 'PUT') {
              objects[path] = await request.fold<List<int>>(
                [],
                (all, chunk) => all..addAll(chunk),
              );
              mimeTypes[path] = request.headers.value('content-type');
              request.response.statusCode = 200;
            } else if (request.method == 'PROPFIND') {
              await request.drain<void>();
              request.response.statusCode = 207;
              request.response.write(
                '<d:multistatus xmlns:d="DAV:">${objects.entries.map((e) => '<d:response><d:href>${e.key}</d:href><d:propstat><d:prop><d:getcontentlength>${e.value.length}</d:getcontentlength></d:prop></d:propstat></d:response>').join()}</d:multistatus>',
              );
            } else if (request.uri.queryParameters['list-type'] == '2') {
              if (denyBucketListing) {
                request.response.statusCode = 403;
                request.response.write(
                  '<Error><Code>AccessDenied</Code></Error>',
                );
              } else {
                request.response.write(
                  '<ListBucketResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">${objects.entries.where((e) => e.key.endsWith('.kbackup')).map((e) => '<Contents><Key>${e.key.substring('/backup-bucket/'.length)}</Key><Size>${e.value.length}</Size></Contents>').join()}</ListBucketResult>',
                );
              }
            } else if (request.method == 'GET') {
              if (objects.containsKey(path)) {
                request.response.add(objects[path]!);
              } else {
                request.response.statusCode = 404;
              }
            } else {
              await request.drain<void>();
              request.response.statusCode = 201;
            }
            await request.response.close();
          });
          final service = BusinessRestoreService(businessRepository);
          await service.overwrite({
            'global_proxy_password_v1': 'remote-secret',
          });
          final chat = ChatService();
          addTearDown(chat.dispose);
          final preferences = BusinessPreferences(businessRepository);
          final endpoint = 'http://${server.address.address}:${server.port}';
          await preferences.setString(
            BackupEncryptionAlgorithm.preferenceKey,
            'ChaCha20-Poly1305',
          );
          final davConfig = WebDavConfig(
            url: endpoint,
            scope: _withoutChatsOrAssets.scope,
          );
          final dav = BackupProvider(
            chatService: chat,
            businessRepository: businessRepository,
            businessPreferences: preferences,
          );
          final s3Config = S3Config(
            endpoint: endpoint,
            bucket: 'backup-bucket',
            accessKeyId: 'test',
            secretAccessKey: 'test-secret',
            scope: _withoutChatsOrAssets.scope,
          );
          final s3 = S3BackupProvider(
            chatService: chat,
            businessRepository: businessRepository,
            businessPreferences: preferences,
          );
          addTearDown(dav.dispose);
          addTearDown(s3.dispose);
          expect(
            useS3
                ? await s3.backup(s3Config, password: 'remote password')
                : await dav.backup(davConfig, password: 'remote password'),
            isTrue,
            reason: useS3 ? s3.message : dav.message,
          );
          final archivePath = objects.keys.singleWhere(
            (key) => key.endsWith('.kbackup'),
          );
          expect(
            ascii.decode(objects[archivePath]!.take(8).toList()),
            'KELIVENC',
          );
          expect(mimeTypes[archivePath], 'application/octet-stream');
          expect(objects[archivePath]![8], 4);
          expect(await stagingDirectory.list().toList(), isEmpty);
          final items = useS3
              ? await s3.listRemote(s3Config)
              : await dav.listRemote(davConfig);
          expect(
            items.map((item) => item.displayName),
            contains(p.basename(archivePath)),
          );
          if (useS3) {
            denyBucketListing = true;
            final manifestItems = await s3.listRemote(s3Config);
            expect(
              manifestItems.map((item) => item.displayName),
              contains(p.basename(archivePath)),
            );
          }
          await service.overwrite({'global_proxy_password_v1': 'live-secret'});
          final item = items.singleWhere(
            (item) => item.displayName.endsWith('.kbackup'),
          );
          var prompts = 0;
          Future<String?> password({required bool retry}) async {
            prompts++;
            return 'remote password';
          }

          if (useS3) {
            await s3.restoreFromItem(s3Config, item, onPassword: password);
          } else {
            await dav.restoreFromItem(davConfig, item, onPassword: password);
          }
          expect(prompts, 1);
          expect(
            (await service.exportSettings())['global_proxy_password_v1'],
            'remote-secret',
          );
          expect(await stagingDirectory.list().toList(), isEmpty);

          // A compromised endpoint must not downgrade the selected .kbackup
          // to an ordinary ZIP when the downloaded file has a temporary name.
          final replacement = File('${root.path}/replacement.zip');
          final encoder = ZipFileEncoder()..create(replacement.path);
          encoder.addFileSync(validSettingsFile, 'settings.json');
          encoder.closeSync();
          objects[archivePath] = await replacement.readAsBytes();
          final substituted = BackupFileItem(
            href: item.href,
            displayName: item.displayName,
            size: objects[archivePath]!.length,
            lastModified: item.lastModified,
          );
          await service.overwrite({'global_proxy_password_v1': 'keep-secret'});
          await expectLater(
            useS3
                ? s3.restoreFromItem(
                    s3Config,
                    substituted,
                    onPassword: password,
                  )
                : dav.restoreFromItem(
                    davConfig,
                    substituted,
                    onPassword: password,
                  ),
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'reason',
                'backup_encryption_header',
              ),
            ),
          );
          expect(prompts, 1);
          expect(
            (await service.exportSettings())['global_proxy_password_v1'],
            'keep-secret',
          );
          expect(await stagingDirectory.list().toList(), isEmpty);
        },
      );
    }

    test(
      'normal backup includes credentials and declares that in manifest',
      () async {
        await BusinessRestoreService(businessRepository).overwrite({
          'safe_setting_v1': 'safe-value',
          'global_proxy_password_v1': 'normal-backup-proxy-secret',
          'provider_configs_v1': jsonEncode({
            'openai': {
              'id': 'openai',
              'name': 'Safe Provider',
              'apiKey': 'normal-backup-api-secret',
              'baseUrl': 'https://safe.example',
            },
          }),
        });
        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );

        final backupFile = await sync.prepareBackupFile(_withoutChatsOrAssets);

        final input = InputFileStream(backupFile.path);
        Archive? archive;
        try {
          archive = ZipDecoder().decodeStream(input);
          final manifestEntry = archive.findFile('manifest.json');
          final settingsEntry = archive.findFile('settings.json');
          expect(manifestEntry, isNotNull);
          expect(settingsEntry, isNotNull);
          final manifest =
              jsonDecode(utf8.decode(manifestEntry!.readBytes()!))
                  as Map<String, dynamic>;
          final settingsBytes = settingsEntry!.readBytes()!;
          final settings =
              jsonDecode(utf8.decode(settingsBytes)) as Map<String, dynamic>;
          expect(manifest['secretsIncluded'], isTrue);
          expect(settings['safe_setting_v1'], 'safe-value');
          expect(
            settings['global_proxy_password_v1'],
            'normal-backup-proxy-secret',
          );
          final providers =
              jsonDecode(settings['provider_configs_v1'] as String) as Map;
          final provider = providers['openai'] as Map;
          expect(provider['name'], 'Safe Provider');
          expect(provider['baseUrl'], 'https://safe.example');
          expect(provider['apiKey'], 'normal-backup-api-secret');
          expect(
            utf8.decode(settingsBytes),
            contains('normal-backup-api-secret'),
          );
        } finally {
          archive?.clearSync();
          input.closeSync();
          await DataSync.cleanupTemporaryBackupFile(backupFile);
        }
      },
    );

    test(
      'settings-only overwrite restores saved secrets and replaces unrelated business settings',
      () async {
        await BusinessRestoreService(businessRepository).overwrite({
          'global_proxy_enabled_v1': true,
          'global_proxy_host_v1': 'source.example',
          'provider_configs_v1': jsonEncode({
            'openai': {
              'id': 'openai',
              'name': 'Source Provider',
              'apiKey': 'source-api-secret',
              'baseUrl': 'https://source.example',
            },
          }),
        });
        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );
        final backupFile = await sync.prepareBackupFile(_withoutChatsOrAssets);
        addTearDown(() => DataSync.cleanupTemporaryBackupFile(backupFile));

        await BusinessRestoreService(businessRepository).overwrite({
          'global_proxy_enabled_v1': false,
          'global_proxy_host_v1': 'target.example',
          'global_proxy_password_v1': 'target-proxy-secret',
          'provider_configs_v1': jsonEncode({
            'openai': {
              'id': 'openai',
              'name': 'Target Provider',
              'apiKey': 'target-api-secret',
              'baseUrl': 'https://target.example',
            },
          }),
          'search_services_v1': jsonEncode([
            {
              'id': 'old-search',
              'type': 'tavily',
              'apiKey': 'target-search-secret',
            },
          ]),
          'tts_services_v1': jsonEncode([
            {'id': 'old-tts', 'apiKey': 'target-tts-secret'},
          ]),
          'mcp_servers_v1': jsonEncode([
            {
              'id': 'old-mcp',
              'headers': {'Authorization': 'target-mcp-secret'},
            },
          ]),
          'assistants_v1': jsonEncode([
            {
              'id': 'old-assistant',
              'customHeaders': [
                {'name': 'Authorization', 'value': 'target-assistant-secret'},
              ],
            },
          ]),
          'webdav_config_v1': jsonEncode({'password': 'target-webdav-secret'}),
          's3_config_v1': jsonEncode({'secretAccessKey': 'target-s3-secret'}),
        });

        await sync.restoreFromLocalFile(backupFile, _withoutChatsOrAssets);

        final restored = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        expect(restored['global_proxy_enabled_v1'], isTrue);
        expect(restored['global_proxy_host_v1'], 'source.example');
        expect(restored, isNot(contains('global_proxy_password_v1')));
        final providers =
            jsonDecode(restored['provider_configs_v1'] as String) as Map;
        final provider = providers['openai'] as Map;
        expect(provider['name'], 'Source Provider');
        expect(provider['apiKey'], 'source-api-secret');
        for (final key in [
          'search_services_v1',
          'tts_services_v1',
          'mcp_servers_v1',
          'assistants_v1',
        ]) {
          expect(jsonDecode(restored[key] as String), isEmpty, reason: key);
        }
        for (final key in ['webdav_config_v1', 's3_config_v1']) {
          expect(restored, isNot(contains(key)), reason: key);
        }
        expect(
          await RestoreStartupGate.inspect(appDataDirectory: root),
          isNull,
        );
      },
    );

    test(
      'rejects a falsely declared secret-free bundle before prepared receipt',
      () async {
        final backupFile = await _createSqliteBackupFixture(
          root: root,
          prefix: 'false_secret_free',
          settings: const {'global_proxy_password_v1': 'source-proxy-secret'},
          secretsIncluded: false,
        );
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'global_proxy_password_v1': 'target-proxy-secret'});
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();

        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: ChatService(),
          ).restoreFromLocalFile(backupFile, _withoutAssets),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              'manifest_fields',
            ),
          ),
        );

        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
        expect(
          await RestoreStartupGate.inspect(appDataDirectory: root),
          isNull,
        );
      },
    );

    test(
      'rejects malformed business entity row ids before changing live data',
      () async {
        final backupFile = await _createSqliteBackupFixture(
          root: root,
          prefix: 'malformed_business_row_ids',
          settings: const {'incoming': 'value'},
          businessEntityRowIds: const {
            'assistant_tags_v1': ['valid', 42],
          },
        );
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'preserved': 'local'});
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();

        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: ChatService(),
          ).restoreFromLocalFile(backupFile, _withoutChatsOrAssets),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              'manifest_business_entity_row_ids',
            ),
          ),
        );

        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
      },
    );

    test('complete settings merge applies source credentials', () async {
      await BusinessRestoreService(businessRepository).overwrite({
        'provider_configs_v1': jsonEncode({
          'openai': {
            'id': 'openai',
            'name': 'Source Provider',
            'apiKey': 'source-api-secret',
            'baseUrl': 'https://source.example',
          },
        }),
      });
      final sync = DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      );
      final backupFile = await sync.prepareBackupFile(_withoutChatsOrAssets);
      addTearDown(() => DataSync.cleanupTemporaryBackupFile(backupFile));

      final targetProviders = jsonEncode({
        'openai': {
          'id': 'openai',
          'name': 'Target Provider',
          'apiKey': 'target-api-secret',
          'baseUrl': 'https://target.example',
        },
      });
      await BusinessRestoreService(
        businessRepository,
      ).overwrite({'provider_configs_v1': targetProviders});

      await sync.restoreFromLocalFile(
        backupFile,
        _withoutChatsOrAssets,
        mode: RestoreMode.merge,
      );

      final restored = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();
      final providers =
          jsonDecode(restored['provider_configs_v1'] as String) as Map;
      final provider = providers['openai'] as Map;
      expect(provider['name'], 'Source Provider');
      expect(provider['baseUrl'], 'https://source.example');
      expect(provider['apiKey'], 'source-api-secret');
      expect(sync.lastMergeReport, isNull);
    });

    test(
      'settings-only restore never reads or writes residual preferences',
      () async {
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'source_setting': 'source'});
        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );
        final backupFile = await sync.prepareBackupFile(_withoutChatsOrAssets);
        addTearDown(() => DataSync.cleanupTemporaryBackupFile(backupFile));

        final targetSearchServices = jsonEncode([
          {'id': 'target', 'type': 'tavily', 'apiKey': 'target-search-secret'},
        ]);
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'search_services_v1': targetSearchServices});
        SharedPreferences.setMockInitialValues({
          'search_services_v1': targetSearchServices,
        });

        await sync.restoreFromLocalFile(backupFile, _withoutChatsOrAssets);

        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        expect(prefs.getString('search_services_v1'), targetSearchServices);
        expect(prefs.containsKey('source_setting'), isFalse);
        final restored = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        expect(restored['source_setting'], 'source');
        expect(jsonDecode(restored['search_services_v1'] as String), isEmpty);
        expect(
          await RestoreStartupGate.inspect(appDataDirectory: root),
          isNull,
        );
      },
    );

    test('writes a consistent SQLite snapshot instead of chats.json', () async {
      final chatService = ChatService();
      await chatService.init();
      addTearDown(chatService.close);
      await chatService.restoreConversation(
        Conversation(
          id: 'snapshot-conversation',
          title: 'Snapshot',
          messageIds: const ['snapshot-message'],
        ),
        [
          ChatMessage(
            id: 'snapshot-message',
            role: 'assistant',
            content: 'snapshot content',
            conversationId: 'snapshot-conversation',
          ),
        ],
      );

      await chatService.catchUpSearchIndex();
      final backupFile = await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).prepareBackupFile(_withoutAssets);
      addTearDown(() => DataSync.cleanupTemporaryBackupFile(backupFile));
      final liveHits = await chatService.searchMessages(
        tokens: const ['snapshot'],
      );
      expect(liveHits.single.messageId, 'snapshot-message');

      final input = InputFileStream(backupFile.path);
      Archive? archive;
      try {
        archive = ZipDecoder().decodeStream(input);
        final manifestEntry = archive.findFile('manifest.json');
        final databaseEntry = archive.findFile('database/kelivo.db');

        expect(manifestEntry, isNotNull);
        expect(databaseEntry, isNotNull);
        expect(archive.findFile('chats.json'), isNull);

        final snapshotFile = File('${root.path}/archived.sqlite');
        await snapshotFile.writeAsBytes(databaseEntry!.readBytes()!);
        final archivedHash = await _fileSha256(snapshotFile);
        await _verifyArchivedChat(snapshotFile);

        final manifest =
            jsonDecode(utf8.decode(manifestEntry!.readBytes()!))
                as Map<String, dynamic>;
        expect(manifest['format'], 'kelivo-backup');
        expect(manifest['formatVersion'], 3);
        expect(manifest['payloadKind'], 'sqlite');
        expect(manifest['includeChats'], isTrue);
        expect(manifest['appVersion'], '1.0.0-test+1');
        expect(
          ((manifest['entries'] as Map)['database/kelivo.db'] as Map)['sha256'],
          archivedHash,
        );
      } finally {
        archive?.clearSync();
        input.closeSync();
      }
    });

    test('restores a prepared SQLite snapshot on the next startup', () async {
      final sourceFile = File('${root.path}/source.sqlite');
      final sourceRepository = ChatDatabaseRepository.open(file: sourceFile);
      await sourceRepository.ensureReady();
      await sourceRepository.putMigrationBatch(
        conversations: [
          Conversation(
            id: 'restored-conversation',
            title: 'Restored',
            messageIds: const ['restored-message'],
          ),
        ],
        messages: [
          (
            message: ChatMessage(
              id: 'restored-message',
              role: 'assistant',
              content: 'restored from sqlite',
              conversationId: 'restored-conversation',
              isStreaming: true,
            ),
            messageOrder: 0,
          ),
        ],
        toolEventsByMessageId: const {
          'restored-message': [
            {'id': 'tool-event'},
          ],
        },
        geminiSignaturesByMessageId: const {'restored-message': 'signature'},
      );
      await sourceRepository.markMigrationComplete();
      await sourceRepository.checkpoint();
      await sourceRepository.close();

      final settingsFile = File('${root.path}/sqlite_settings.json');
      await settingsFile.writeAsString('{}');
      final manifestFile = File('${root.path}/sqlite_manifest.json');
      await manifestFile.writeAsString(
        jsonEncode({
          'format': 'kelivo-backup',
          'formatVersion': 2,
          'payloadKind': 'sqlite',
          'createdAtUtc': '2026-07-09T00:00:00.000Z',
          'includeChats': true,
          'includeFiles': false,
          'appVersion': '1.0.0-test+1',
          'secretsIncluded': true,
          'database': {
            'entry': 'database/kelivo.db',
            'schemaVersion': AppDatabase.currentSchemaVersion,
            'conversationCount': 1,
            'messageCount': 1,
          },
          'entries': {
            'settings.json': {
              'bytes': await settingsFile.length(),
              'sha256': await _fileSha256(settingsFile),
            },
            'database/kelivo.db': {
              'bytes': await sourceFile.length(),
              'sha256': await _fileSha256(sourceFile),
            },
          },
        }),
      );
      final zipFile = File('${root.path}/sqlite_backup.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(manifestFile, 'manifest.json');
      encoder.addFileSync(settingsFile, 'settings.json');
      encoder.addFileSync(sourceFile, 'database/kelivo.db');
      encoder.closeSync();

      final chatService = ChatService();
      await chatService.init();
      addTearDown(chatService.close);
      final existing = await chatService.createConversation(title: 'Existing');

      await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).restoreFromLocalFile(zipFile, _withoutAssets);

      expect(chatService.getConversation(existing.id), isNotNull);
      expect(chatService.getConversation('restored-conversation'), isNull);

      await chatService.close();
      final terminal = await _recoverAcrossColdRestart(appDataDirectory: root);
      expect(terminal?.state, RestoreReceiptState.committed);
      expect(await _recoverAcrossColdRestart(appDataDirectory: root), isNull);
      await chatService.init();

      expect(chatService.getConversation(existing.id), isNull);
      expect(
        chatService.getConversation('restored-conversation')?.title,
        'Restored',
      );
      final restoredMessage = (await chatService.loadMessages(
        'restored-conversation',
      )).single;
      expect(restoredMessage.content, 'restored from sqlite');
      expect(restoredMessage.isStreaming, isFalse);
      expect(chatService.getToolEvents('restored-message'), const [
        {'id': 'tool-event'},
      ]);
      expect(
        chatService.getGeminiThoughtSignature('restored-message'),
        'signature',
      );
    });

    test('ignores unknown archive entries from a newer build', () async {
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'forward_extra_entry',
        settings: const {},
        schemaVersionOverride: AppDatabase.currentSchemaVersion + 1,
        extraEntries: const {
          'future/thing.bin': 'something this build knows nothing about',
        },
      );
      final chatService = ChatService();

      await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).restoreFromLocalFile(
        zipFile,
        _withoutAssets,
        allowUnverifiedForwardCompatible: true,
        onForwardCompatibility: (_) async =>
            throw StateError('consent was already granted'),
      );

      // Dropped from the staged candidate rather than carried into app data:
      // the archive-level counterpart of the unknown tables and columns the
      // database normalizer strips.
      final runDirectory = await _singleRestoreRunDirectory(root);
      final candidateManifest =
          jsonDecode(
                await File(
                  '${runDirectory.path}/candidate/manifest.json',
                ).readAsString(),
              )
              as Map<String, dynamic>;
      expect(
        (candidateManifest['entries'] as Map).keys,
        isNot(contains('future/thing.bin')),
      );
      expect(await Directory('${root.path}/future').exists(), isFalse);
    });

    test('rejects unknown archive entries from a same-version build', () async {
      // Nothing vouches for these, and no newer build wrote them: the archive
      // is simply malformed.
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'same_version_extra_entry',
        settings: const {},
        extraEntries: const {'future/thing.bin': 'unexpected'},
      );

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutAssets),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'manifest_entry_scope:future/thing.bin',
          ),
        ),
      );
    });

    test('ignores unknown manifest fields from a newer build', () async {
      // The archive-entry counterpart is covered above; this is the metadata
      // one. Every validator downstream is single-version -- RestoreBundleStaging
      // checks the manifest's root key set exactly -- so an unrecognised field
      // has to be dropped in the preflight or the restore fails after the user
      // already consented to it.
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'forward_extra_manifest_field',
        settings: const {},
        schemaVersionOverride: AppDatabase.currentSchemaVersion + 1,
        extraManifestFields: const {'futureTopLevel': 'ignored'},
        extraManifestDatabaseFields: const {'codecVersion': 2},
      );
      final chatService = ChatService();

      await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).restoreFromLocalFile(
        zipFile,
        _withoutAssets,
        allowUnverifiedForwardCompatible: true,
      );

      final runDirectory = await _singleRestoreRunDirectory(root);
      final candidateManifest =
          jsonDecode(
                await File(
                  '${runDirectory.path}/candidate/manifest.json',
                ).readAsString(),
              )
              as Map<String, dynamic>;
      expect(candidateManifest.keys, isNot(contains('futureTopLevel')));
      expect(
        (candidateManifest['database'] as Map).keys,
        isNot(contains('codecVersion')),
      );
    });

    test('rejects unknown manifest fields from a same-version build', () async {
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'same_version_extra_manifest_field',
        settings: const {},
        extraManifestDatabaseFields: const {'codecVersion': 2},
      );

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutAssets),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'restore_staging_database',
          ),
        ),
      );
    });

    test('accepts a newer archive format that vouches for this build', () async {
      // The archive format and the database schema move independently: a newer
      // build can add an ignorable directory without touching the schema at
      // all. Keying tolerance to the schema alone would reject this.
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'forward_format_only',
        settings: const {},
        formatVersionOverride: 4,
        minimumReadableFormatOverride: 2,
        extraEntries: const {'stickers/future.bin': 'ignorable'},
        extraManifestFields: const {'futureTopLevel': 'ignored'},
      );
      final chatService = ChatService();

      await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).restoreFromLocalFile(zipFile, _withoutAssets);

      final runDirectory = await _singleRestoreRunDirectory(root);
      final candidateManifest =
          jsonDecode(
                await File(
                  '${runDirectory.path}/candidate/manifest.json',
                ).readAsString(),
              )
              as Map<String, dynamic>;
      // Reduced to this build's format, so the staged candidate is an ordinary
      // one that the single-version validators accept unchanged.
      expect(candidateManifest['formatVersion'], 3);
      expect(candidateManifest.keys, isNot(contains('futureTopLevel')));
      expect(
        candidateManifest.keys,
        isNot(contains('minimumReadableFormatVersion')),
      );
      expect(
        (candidateManifest['entries'] as Map).keys,
        isNot(contains('stickers/future.bin')),
      );
      expect(await Directory('${root.path}/stickers').exists(), isFalse);
    });

    test('refuses a newer archive format that vouches for nothing', () async {
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'forward_format_undeclared',
        settings: const {},
        formatVersionOverride: 4,
      );

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutAssets),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'manifest_version',
          ),
        ),
      );
    });

    test('refuses a newer archive format that demands a newer build', () async {
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'forward_format_too_new',
        settings: const {},
        formatVersionOverride: 4,
        minimumReadableFormatOverride: 4,
      );

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutAssets),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            'manifest_version',
          ),
        ),
      );
    });

    test('every backup this build writes declares its readers', () async {
      // Without this the whole mechanism is inert: a future build has nothing
      // to check against and must refuse today's archives.
      final zipFile = await DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      ).exportToFile(_withoutChatsOrAssets);
      final archive = ZipDecoder().decodeBytes(await zipFile.readAsBytes());
      final manifest =
          jsonDecode(
                utf8.decode(
                  archive.findFile('manifest.json')!.content as List<int>,
                ),
              )
              as Map<String, dynamic>;

      expect(manifest['formatVersion'], 3);
      expect(manifest['minimumReadableFormatVersion'], 3);
      expect(
        manifest['minimumReadableFormatVersion'],
        lessThanOrEqualTo(manifest['formatVersion'] as int),
        reason:
            'declaring a minimum above our own version tells every future '
            'build we are unreadable',
      );
    });

    test('accepts a newer settings-only backup with unknown entries', () async {
      // A settings-only backup carries no database block at all, so a
      // schema-version comparison can never recognise it as newer. Only the
      // archive format can.
      final settingsFile = File('${root.path}/future_settings_only.json');
      await settingsFile.writeAsString(
        jsonEncode({'preserved_setting': 'imported'}),
        flush: true,
      );
      final extraFile = File('${root.path}/future_settings_only_extra.bin');
      await extraFile.writeAsString('ignorable', flush: true);
      final manifestFile = File('${root.path}/future_settings_only_man.json');
      await manifestFile.writeAsString(
        jsonEncode({
          'format': 'kelivo-backup',
          'formatVersion': 4,
          'minimumReadableFormatVersion': 2,
          'payloadKind': 'settings-only',
          'createdAtUtc': '2026-07-09T00:00:00.000Z',
          'appVersion': 'future',
          'includeChats': false,
          'includeFiles': false,
          'secretsIncluded': true,
          'entries': {
            'settings.json': {
              'bytes': await settingsFile.length(),
              'sha256': await _fileSha256(settingsFile),
            },
            'stickers/future.bin': {
              'bytes': await extraFile.length(),
              'sha256': await _fileSha256(extraFile),
            },
          },
        }),
        flush: true,
      );
      final zipFile = File('${root.path}/future_settings_only.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(manifestFile, 'manifest.json');
      encoder.addFileSync(settingsFile, 'settings.json');
      encoder.addFileSync(extraFile, 'stickers/future.bin');
      encoder.closeSync();

      await BusinessRestoreService(
        businessRepository,
      ).overwrite({'preserved_setting': 'local'});
      final chatService = ChatService();
      await chatService.init();
      addTearDown(chatService.close);

      await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).restoreFromLocalFile(zipFile, _withoutChatsOrAssets);

      final restored = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();
      expect(restored['preserved_setting'], 'imported');
      expect(await Directory('${root.path}/stickers').exists(), isFalse);
    });

    test('retains a prepared SQLite candidate under app data', () async {
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'same_volume_staging',
        settings: const {},
      );
      final chatService = ChatService();

      await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).restoreFromLocalFile(zipFile, _withoutAssets);

      final workspace = Directory('${root.path}/.kelivo_restore');
      final runDirectory = await _singleRestoreRunDirectory(root);
      final runId = await File('${workspace.path}/.active_run').readAsString();
      expect(
        runDirectory.path.endsWith('${Platform.pathSeparator}run_$runId'),
        isTrue,
      );
      final candidateDatabase = File(
        '${runDirectory.path}/candidate/database/kelivo.db',
      );
      final candidateManifest =
          jsonDecode(
                await File(
                  '${runDirectory.path}/candidate/manifest.json',
                ).readAsString(),
              )
              as Map<String, dynamic>;
      expect(
        ((candidateManifest['entries'] as Map)['database/kelivo.db']
            as Map)['sha256'],
        await _fileSha256(candidateDatabase),
      );
      final receipt = await RestoreReceiptStore(
        appDataDirectory: root,
        runId: runId,
      ).readLatest();
      expect(receipt?.state, RestoreReceiptState.prepared);
    });

    test(
      'settings-only restore creates no candidate or asset writes',
      () async {
        final liveAsset = File('${root.path}/upload/live.txt');
        await liveAsset.parent.create(recursive: true);
        await liveAsset.writeAsString('keep-live');
        final zipFile = await _createSqliteBackupFixture(
          root: root,
          prefix: 'selected_candidate_only',
          settings: const {'theme': 'dark'},
          includeFiles: true,
          assetContent: 'private unselected asset',
        );

        await DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutChatsOrAssets);

        final restored = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        expect(restored['theme'], 'dark');
        expect(await liveAsset.readAsString(), 'keep-live');
        expect(
          await Directory('${root.path}/.kelivo_restore').exists(),
          isFalse,
        );
      },
    );

    test(
      'versioned settings-only overwrite preserves an explicitly empty instruction list',
      () async {
        final zipFile = await _createSqliteBackupFixture(
          root: root,
          prefix: 'empty_instructions_overwrite',
          settings: {'instruction_injections_v1': jsonEncode(const <Object>[])},
        );

        await DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutChatsOrAssets);

        expect(
          await InstructionInjectionStore(
            BusinessPreferences(businessRepository),
          ).getAll(),
          isEmpty,
        );
      },
    );

    test(
      'versioned settings-only merge keeps local instructions when backup is empty',
      () async {
        final zipFile = await _createSqliteBackupFixture(
          root: root,
          prefix: 'empty_instructions_merge',
          settings: {'instruction_injections_v1': jsonEncode(const <Object>[])},
        );
        await BusinessRestoreService(businessRepository).overwrite({
          'instruction_injections_v1': jsonEncode([
            {'id': 'local', 'title': 'Local', 'prompt': 'Keep'},
          ]),
        });

        await DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(
          zipFile,
          _withoutChatsOrAssets,
          mode: RestoreMode.merge,
        );

        final restored = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        expect(jsonDecode(restored['instruction_injections_v1']! as String), [
          {'id': 'local', 'title': 'Local', 'prompt': 'Keep'},
        ]);
        expect(
          (await InstructionInjectionStore(
            BusinessPreferences(businessRepository),
          ).getAll()).map((item) => item.id),
          ['local'],
        );
      },
    );

    test(
      'rejects a linked same-volume staging root before live writes',
      () async {
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'preserved_setting': 'local'});
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        final outside = Directory('${root.path}/outside_staging');
        await outside.create(recursive: true);
        await Link('${root.path}/.kelivo_restore').create(outside.path);
        final zipFile = await _createSqliteBackupFixture(
          root: root,
          prefix: 'linked_staging_root',
          settings: const {'preserved_setting': 'imported'},
        );

        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: ChatService(),
          ).restoreFromLocalFile(zipFile, _withoutAssets),
          throwsStateError,
        );

        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
      },
      skip: Platform.isWindows
          ? 'Creating a symbolic link requires elevated Windows privileges.'
          : false,
    );

    test('legacy empty roots preserve creations', () async {
      for (final rootName in RestorePreviousAssetsPlan.rootNames) {
        final directory = Directory('${root.path}/$rootName');
        await directory.create(recursive: true);
        await File('${directory.path}/old.bin').writeAsBytes([1, 2, 3]);
      }
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'empty_asset_roots',
        settings: const {},
        includeFiles: true,
      );

      await DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      ).restoreFromLocalFile(zipFile, const WebDavConfig());

      for (final rootName in RestorePreviousAssetsPlan.rootNames) {
        expect(
          await File('${root.path}/$rootName/old.bin').exists(),
          isTrue,
          reason: rootName,
        );
      }

      final terminal = await _recoverAcrossColdRestart(appDataDirectory: root);
      expect(terminal?.state, RestoreReceiptState.committed);

      for (final rootName in RestorePreviousAssetsPlan.rootNames) {
        final directory = Directory('${root.path}/$rootName');
        expect(await directory.exists(), isTrue, reason: rootName);
        if (rootName == 'generations') {
          expect(await File('${directory.path}/old.bin').readAsBytes(), [
            1,
            2,
            3,
          ]);
        } else {
          expect(await directory.list().toList(), isEmpty, reason: rootName);
        }
      }
    });

    test(
      'packs skills, workspaces, and sessions and excludes environment',
      () async {
        final nested = <String, List<int>>{
          'skills/demo/SKILL.md': utf8.encode('# skill'),
          'workspaces/ws1/files/note.txt': utf8.encode('workspace file'),
          'sessions/conv1/attachments/a.bin': [1, 2, 3, 4],
        };
        for (final entry in nested.entries) {
          final file = File(p.join(root.path, entry.key));
          await file.parent.create(recursive: true);
          await file.writeAsBytes(entry.value, flush: true);
        }
        final environmentFile = File(
          p.join(root.path, 'environment', 'rootfs.img'),
        );
        await environmentFile.parent.create(recursive: true);
        await environmentFile.writeAsBytes(
          List<int>.filled(64 * 1024, 9),
          flush: true,
        );
        final assetBytes = nested.values.fold<int>(
          0,
          (sum, bytes) => sum + bytes.length,
        );

        final events = <BackupProgress>[];
        final backupFile =
            await DataSync(
              businessRepository: businessRepository,
              chatService: ChatService(),
            ).prepareBackupFile(
              const WebDavConfig(
                scope: BackupScope(excluded: {BackupCategory.chats}),
              ),
              onProgress: events.add,
            );
        addTearDown(() => DataSync.cleanupTemporaryBackupFile(backupFile));

        final packing = events
            .where(
              (event) =>
                  event.phase == BackupPhase.packing && event.total != null,
            )
            .toList();
        expect(packing, isNotEmpty);
        expect(packing.last.total, greaterThanOrEqualTo(assetBytes));
        expect(packing.last.processed, packing.last.total);
        for (final event in packing) {
          expect(
            event.processed,
            lessThanOrEqualTo(event.total!),
            reason:
                'Generated manifest bytes are outside the source-file progress total',
          );
          expect(event.detail, isNot('manifest.json'));
        }

        final input = InputFileStream(backupFile.path);
        Archive? archive;
        try {
          archive = ZipDecoder().decodeStream(input);
          for (final name in nested.keys) {
            expect(archive.findFile(name), isNotNull, reason: name);
          }
          expect(archive.findFile('environment/rootfs.img'), isNull);
          final manifest =
              jsonDecode(
                    utf8.decode(
                      archive.findFile('manifest.json')!.readBytes()!,
                    ),
                  )
                  as Map<String, dynamic>;
          final manifestEntries = manifest['entries'] as Map;
          expect(manifestEntries.keys, containsAll(nested.keys));
          expect(
            manifestEntries.keys.any(
              (name) => name.toString().startsWith('environment'),
            ),
            isFalse,
          );
        } finally {
          archive?.clearSync();
          input.closeSync();
        }
      },
    );

    for (final unreadable in [false, true]) {
      test(
        'excludes session scratch before traversal (unreadable=$unreadable)',
        () async {
          final retained = {
            'sessions/conv1/attachments/input.docx': 'input document',
            'sessions/conv1/outputs/report.docx': 'output document',
            'sessions/conv1/.attachment-index.json': '{}',
            'sessions/conv1/notes.txt': 'session notes',
            'sessions/conv1/outputs/tmp/keep.txt': 'output named tmp',
            'sessions/conv1/attachments/tmp/keep.txt': 'attachment named tmp',
            'sessions/tmp/outputs/keep.txt': 'session named tmp',
            'workspaces/ws1/files/tmp/keep.txt': 'workspace file',
            'skills/demo/tmp/keep.txt': 'skill file',
          };
          final scratch = {
            'sessions/conv1/tmp/readable.txt': 'scratch file',
            'sessions/conv1/tmp/docx_x/word/_rels/document.xml.rels':
                'temporary document relationships',
          };
          for (final entry in {...retained, ...scratch}.entries) {
            final file = File(p.join(root.path, entry.key));
            await file.parent.create(recursive: true);
            await file.writeAsString(entry.value);
          }
          final locked = Directory(
            p.join(root.path, 'sessions/conv1/tmp/docx_x/word/_rels'),
          );
          if (unreadable) {
            addTearDown(() async {
              await Process.run('chmod', ['700', locked.path]);
            });
            expect(
              (await Process.run('chmod', ['000', locked.path])).exitCode,
              0,
            );
            try {
              locked.listSync();
              markTestSkipped('Requires an unprivileged process');
              return;
            } on FileSystemException catch (error) {
              expect(error.osError?.errorCode, 13);
            }
          }

          final backup =
              await DataSync(
                businessRepository: businessRepository,
                chatService: ChatService(),
              ).prepareBackupFile(
                const WebDavConfig(
                  scope: BackupScope(excluded: {BackupCategory.chats}),
                ),
              );
          addTearDown(() => DataSync.cleanupTemporaryBackupFile(backup));
          final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
          try {
            final manifest =
                jsonDecode(
                      utf8.decode(
                        archive.findFile('manifest.json')!.readBytes()!,
                      ),
                    )
                    as Map<String, dynamic>;
            final entries = manifest['entries'] as Map;
            for (final entry in retained.entries) {
              expect(
                utf8.decode(archive.findFile(entry.key)!.readBytes()!),
                entry.value,
                reason: entry.key,
              );
              expect(entries, contains(entry.key));
            }
            for (final name in scratch.keys) {
              expect(archive.findFile(name), isNull, reason: name);
              expect(entries, isNot(contains(name)));
            }
            if (unreadable) {
              expect(locked.statSync().mode & 0x1ff, 0);
            }
          } finally {
            archive.clearSync();
          }
        },
        skip: unreadable && Platform.isWindows,
      );
    }

    for (final lockDirectory in [false, true]) {
      test(
        'skips unreadable assets and preserves readable siblings (directory=$lockDirectory)',
        () async {
          final output = File(
            p.join(root.path, 'sessions/conv1/outputs/report.docx'),
          );
          await output.parent.create(recursive: true);
          await output.writeAsString('unreadable document');
          if (!lockDirectory) {
            // A POSIX sparse file occupies no additional data blocks. Its
            // logical size must not disqualify the readable part of the backup.
            final sparse = output.openSync(mode: FileMode.write);
            try {
              sparse.truncateSync(BackupArchiveLimits.entryBytes + 1);
            } finally {
              sparse.closeSync();
            }
          }
          final locked = lockDirectory ? output.parent : output;
          addTearDown(() async {
            await Process.run('chmod', ['700', locked.path]);
          });
          expect(
            (await Process.run('chmod', ['000', locked.path])).exitCode,
            0,
          );
          try {
            if (lockDirectory) {
              output.parent.listSync();
            } else {
              output.openSync().closeSync();
            }
            markTestSkipped('Requires an unprivileged process');
            return;
          } on FileSystemException catch (error) {
            expect(error.osError?.errorCode, 13);
          }
          final readable = File(
            p.join(root.path, 'sessions/conv1/attachments/input.txt'),
          );
          await readable.parent.create(recursive: true);
          await readable.writeAsString('readable attachment');
          final events = <BackupProgress>[];
          final backup =
              await DataSync(
                businessRepository: businessRepository,
                chatService: ChatService(),
              ).prepareBackupFile(
                const WebDavConfig(
                  scope: BackupScope(excluded: {BackupCategory.chats}),
                ),
                onProgress: events.add,
              );
          addTearDown(() => DataSync.cleanupTemporaryBackupFile(backup));
          final skippedPath = p.relative(locked.path, from: root.path);
          final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
          try {
            expect(archive.findFile('settings.json'), isNotNull);
            expect(
              archive.findFile('sessions/conv1/outputs/report.docx'),
              isNull,
            );
            expect(
              utf8.decode(
                archive
                    .findFile('sessions/conv1/attachments/input.txt')!
                    .readBytes()!,
              ),
              'readable attachment',
            );
            final manifest =
                jsonDecode(
                      utf8.decode(
                        archive.findFile('manifest.json')!.readBytes()!,
                      ),
                    )
                    as Map;
            expect(manifest['skippedEntries'], [skippedPath]);
            expect(
              (manifest['entries'] as Map).keys,
              isNot(contains('sessions/conv1/outputs/report.docx')),
            );
            expect(events.expand((event) => event.skippedEntries), [
              skippedPath,
            ]);
            final packed = events.lastWhere(
              (event) => event.phase == BackupPhase.packing,
            );
            expect(packed.processed, packed.total);
            expect(locked.statSync().mode & 0x1ff, 0);
          } finally {
            archive.clearSync();
          }
        },
        skip: Platform.isWindows,
      );
    }

    test(
      'selected uploads stay deleted across ZIP export and overwrite restore',
      () async {
        await DatabaseInstallationGate.ensureReady(appDataDirectory: root);
        SandboxPathResolver.debugSetDirs(
          docsDir: root.path,
          supportDir: root.path,
        );
        addTearDown(() => SandboxPathResolver.debugSetDirs());
        final chat = ChatService();
        await chat.init();
        const config = WebDavConfig();
        const photo = 'kelivo-file:///upload/photo.png';
        const file = 'kelivo-file:///upload/example.txt';
        final upload = await Directory(
          '${root.path}/upload',
        ).create(recursive: true);
        final keep = File('${upload.path}/keep.txt');
        late File backup;
        late String id;
        try {
          await keep.writeAsString('keep me');
          final conversation = await chat.createConversation(title: 'Uploads');
          final session = Directory('${root.path}/sessions/${conversation.id}');
          final copies = await Directory(
            '${session.path}/attachments',
          ).create(recursive: true);
          for (final name in ['photo.png', 'example.txt']) {
            final source = await File(
              '${upload.path}/$name',
            ).writeAsString('contents of $name');
            await source.copy('${copies.path}/$name');
          }
          await File('${session.path}/.attachment-index.json').writeAsString(
            jsonEncode({
              photo: {'name': 'photo.png'},
              file: {'name': 'example.txt'},
            }),
          );
          final message = await chat.addMessage(
            conversationId: conversation.id,
            role: 'user',
            parts: const [
              TextPart('Keep text'),
              ImagePart(uri: photo),
              FilePart(uri: file, name: 'example.txt'),
              FilePart(uri: 'kelivo-file:///upload/keep.txt', name: 'keep.txt'),
            ],
          );
          id = message.id;
          final inventory = await StorageUsageService.readUploadFiles();
          for (final entry in [
            inventory.images.single,
            inventory.files.singleWhere((e) => e.name == 'example.txt'),
          ]) {
            expect(entry.isInUse, isNull);
            final removal = await StorageUsageService.removeChatAttachments(
              [entry],
              deletedLabel: 'Removed',
              confirm: (_) async => true,
            );
            expect(removal!.paths, {entry.path});
            await chat.refreshRemovedChatAttachments(
              removal.conversations,
              removal.changedRevisions,
            );
          }
          backup = await DataSync(
            businessRepository: businessRepository,
            chatService: chat,
          ).exportToFile(config);
          addTearDown(() => DataSync.cleanupTemporaryBackupFile(backup));
          final entries = (await _expectedPackedEntriesFromManifest(
            backup,
          )).keys;
          expect(entries, contains('upload/keep.txt'));
          expect(
            entries.where(
              (name) =>
                  name.endsWith('/example.txt') || name.endsWith('/photo.png'),
            ),
            isEmpty,
          );
        } finally {
          await chat.close();
        }
        await keep.writeAsString('after export');
        await DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(backup, config);
        expect(
          (await _recoverAcrossColdRestart(appDataDirectory: root))?.state,
          RestoreReceiptState.committed,
        );
        final restored = ChatService();
        await restored.init();
        addTearDown(restored.close);
        expect(
          (await restored.chatRepositoryOrNull!.getMessage(id))!.parts,
          const [
            TextPart('Keep text'),
            ImagePart.deleted,
            FilePart.deleted('example.txt'),
            FilePart(uri: 'kelivo-file:///upload/keep.txt', name: 'keep.txt'),
          ],
        );
        expect(await keep.readAsString(), 'keep me');
      },
    );

    test(
      'backup with skipped assets can overwrite restore chats and readable files',
      () async {
        await DatabaseInstallationGate.ensureReady(appDataDirectory: root);
        final locked = File(p.join(root.path, 'upload', 'locked.txt'));
        await locked.parent.create(recursive: true);
        await locked.writeAsString('unreadable attachment');
        addTearDown(() async {
          if (await locked.exists()) {
            await Process.run('chmod', ['600', locked.path]);
          }
        });
        expect((await Process.run('chmod', ['000', locked.path])).exitCode, 0);
        try {
          locked.readAsBytesSync();
          markTestSkipped('Requires an unprivileged process');
          return;
        } on FileSystemException catch (error) {
          expect(error.osError?.errorCode, 13);
        }
        final readable = File(p.join(root.path, 'upload', 'readable.txt'));
        await readable.writeAsString('backed up attachment');
        final chat = ChatService();
        await chat.init();
        late File backup;
        try {
          await chat.restoreConversation(
            Conversation(id: 'skipped-assets-chat', title: 'Kept conversation'),
            [
              ChatMessage(
                id: 'skipped-assets-message',
                conversationId: 'skipped-assets-chat',
                role: 'user',
                content: 'Kept message',
              ),
            ],
          );
          final events = <BackupProgress>[];
          backup = await DataSync(
            businessRepository: businessRepository,
            chatService: chat,
          ).prepareBackupFile(const WebDavConfig(), onProgress: events.add);
          expect(events.expand((event) => event.skippedEntries), [
            'upload/locked.txt',
          ]);
        } finally {
          await chat.close();
        }
        addTearDown(() => DataSync.cleanupTemporaryBackupFile(backup));
        // Restore into the same installation after source permissions recover.
        expect((await Process.run('chmod', ['600', locked.path])).exitCode, 0);
        await readable.writeAsString('changed after backup');
        await DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(backup, const WebDavConfig());

        final terminal = await _recoverAcrossColdRestart(
          appDataDirectory: root,
        );
        expect(terminal?.state, RestoreReceiptState.committed);
        expect(await readable.readAsString(), 'backed up attachment');
        expect(await locked.exists(), isFalse);
        final restored = ChatDatabaseRepository.open(
          file: File(p.join(root.path, AppDatabase.databaseFileName)),
        );
        try {
          expect(
            (await restored.getConversation('skipped-assets-chat'))?.title,
            'Kept conversation',
          );
          expect(await restored.getMessageCount('skipped-assets-chat'), 1);
        } finally {
          await restored.close();
        }
      },
      skip: Platform.isWindows,
    );

    test(
      'restore recreates skills, workspaces, and sessions after startup',
      () async {
        final nested = <String, String>{
          'skills/demo/SKILL.md': '# skill',
          'workspaces/ws1/files/note.txt': 'workspace file',
          'sessions/conv1/outputs/out.txt': 'session output',
        };
        final zipFile = await _createSqliteBackupFixture(
          root: root,
          prefix: 'new_asset_roots',
          settings: const {},
          includeFiles: true,
          extraEntries: nested,
        );

        await DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, const WebDavConfig());

        for (final path in nested.keys) {
          expect(await File(p.join(root.path, path)).exists(), isFalse);
        }

        final terminal = await _recoverAcrossColdRestart(
          appDataDirectory: root,
        );
        expect(terminal?.state, RestoreReceiptState.committed);

        for (final entry in nested.entries) {
          expect(
            await File(p.join(root.path, entry.key)).readAsString(),
            entry.value,
          );
        }
        expect(
          await Directory(p.join(root.path, 'environment')).exists(),
          isFalse,
        );
      },
    );

    test('restores GBK workspace paths from a manually repacked ZIP', () async {
      const folder = 'workspaces/ws1/files/月记';
      // The GBK spelling of 乗 ends in 0x5c, also the ASCII backslash.
      const note = '$folder/笔记.md';
      const extensionless = '$folder/乗';
      const added = '$folder/新建.md';
      const ambiguousLeaf = '$folder/猫.txt'; // 猫 alone is also valid UTF-8.
      final backup = await _createSqliteBackupFixture(
        root: root,
        prefix: 'gbk_workspace',
        settings: const {},
        includeFiles: true,
        extraEntries: const {note: 'old', extensionless: 'keep'},
      );
      final edited = await _repackBackupFixture(
        backup,
        filenameEncoding: gbk,
        directories: const ['$folder/'],
        replacements: {
          note: utf8.encode('修改后的正文'),
          added: utf8.encode('new'),
          ambiguousLeaf: utf8.encode('cat'),
        },
      );
      await DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      ).restoreFromLocalFile(edited, const WebDavConfig());
      final receipt = await _recoverAcrossColdRestart(appDataDirectory: root);
      expect(receipt?.state, RestoreReceiptState.committed);
      expect(await File(p.join(root.path, note)).readAsString(), '修改后的正文');
      expect(
        await File(p.join(root.path, extensionless)).readAsString(),
        'keep',
      );
      expect(await File(p.join(root.path, added)).readAsString(), 'new');
      expect(
        await File(p.join(root.path, ambiguousLeaf)).readAsString(),
        'cat',
      );
      final folders = Directory(
        p.join(root.path, 'workspaces/ws1/files'),
      ).listSync();
      expect(folders.map((entry) => p.basename(entry.path)), ['月记']);
    });

    test('retains every selected SQLite and asset component', () async {
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'all_selected_candidate',
        settings: const {'theme': 'dark'},
        includeFiles: true,
        assetContent: 'selected asset',
      );

      await DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      ).restoreFromLocalFile(zipFile, const WebDavConfig());

      final runDirectory = await _singleRestoreRunDirectory(root);
      final candidate = Directory(p.join(runDirectory.path, 'candidate'));
      final manifest =
          jsonDecode(
                await File(
                  p.join(candidate.path, 'manifest.json'),
                ).readAsString(),
              )
              as Map<String, dynamic>;
      expect(manifest['payloadKind'], 'sqlite');
      expect(manifest['includeChats'], isTrue);
      expect(manifest['includeFiles'], isTrue);
      expect(manifest['database'], isA<Map<String, dynamic>>());
      expect(
        (manifest['entries'] as Map<String, dynamic>).keys,
        containsAll(['database/kelivo.db', 'upload/fixture.txt']),
      );
      expect(
        (manifest['entries'] as Map<String, dynamic>),
        isNot(contains('settings.json')),
      );
      expect(
        await File(p.join(candidate.path, 'database', 'kelivo.db')).exists(),
        isTrue,
      );
      expect(
        await File(
          p.join(candidate.path, 'upload', 'fixture.txt'),
        ).readAsString(),
        'selected asset',
      );
    });

    test(
      'versioned preparation does not call the open live database service',
      () async {
        await BusinessRestoreService(businessRepository).overwrite({
          'preserved_setting': 'local',
          'target_only_setting': 'keep',
          'global_proxy_password_v1': 'local-secret',
        });
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        final zipFile = await _createSqliteBackupFixture(
          root: root,
          prefix: 'settings_rollback',
          settings: const {
            'preserved_setting': 'imported',
            'incoming_only_setting': 'remove-on-rollback',
            'global_proxy_password_v1': 'source-secret',
          },
          secretsIncluded: true,
        );

        await DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutAssets);

        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
        final pending = await RestoreStartupGate.inspect(
          appDataDirectory: root,
        );
        expect(pending?.receipt.state, RestoreReceiptState.prepared);
      },
    );

    test('rolls back a failed versioned settings transaction', () async {
      await BusinessRestoreService(businessRepository).overwrite({
        'preserved_setting': 'local',
        'target_only_setting': 'keep',
      });
      final before = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();
      await businessDatabase.customStatement('''
        CREATE TRIGGER fail_incoming_setting
        BEFORE INSERT ON preference_rows
        WHEN NEW.key = 'incoming_only_setting'
        BEGIN
          SELECT RAISE(ABORT, 'forced settings failure');
        END;
      ''');
      final zipFile = await _createSqliteBackupFixture(
        root: root,
        prefix: 'partial_settings_rollback',
        settings: const {
          'preserved_setting': 'imported',
          'incoming_only_setting': 'remove-on-rollback',
        },
      );

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutChatsOrAssets),
        throwsA(anything),
      );

      expect(
        await BusinessRestoreService(businessRepository).exportSettings(),
        before,
      );
      expect(await RestoreStartupGate.inspect(appDataDirectory: root), isNull);
    });

    for (final mode in RestoreMode.values) {
      test(
        'imports a manually edited backup with stale metadata in ${mode.name} mode',
        () async {
          final fixture = await _createSqliteBackupFixture(
            root: root,
            prefix: 'manually_edited',
            settings: const {},
            includeFiles: true,
            assetContent: 'original attachment',
            extraEntries: const {'upload/removed.txt': 'removed attachment'},
          );
          final databaseFile = File(
            '${root.path}/manually_edited_database.sqlite',
          );
          final database = sqlite.sqlite3.open(databaseFile.path);
          try {
            database.execute('PRAGMA foreign_keys = ON;');
            database.execute("UPDATE conversation_rows SET title = 'Cleaned';");
            database.execute('DELETE FROM message_rows;');
          } finally {
            database.close();
          }
          final edited = await _repackBackupFixture(
            fixture,
            replacements: {
              'database/kelivo.db': await databaseFile.readAsBytes(),
              'settings.json': utf8.encode(
                jsonEncode({'edited_setting': 'edited'}),
              ),
              'upload/fixture.txt': utf8.encode('edited'),
              'upload/added.txt': utf8.encode('added attachment'),
              '.DS_Store': [1, 2],
              '__MACOSX/._manifest.json': [3, 4],
            },
            removed: const {'upload/removed.txt'},
          );
          final chatService = ChatService();
          await chatService.init();
          addTearDown(chatService.close);
          final existing = await chatService.createConversation(title: 'Local');

          await DataSync(
            businessRepository: businessRepository,
            chatService: chatService,
          ).restoreFromLocalFile(edited, const WebDavConfig(), mode: mode);

          if (mode == RestoreMode.overwrite) {
            final run = await _singleRestoreRunDirectory(root);
            final candidate = Directory('${run.path}/candidate');
            final manifest =
                jsonDecode(
                      await File(
                        '${candidate.path}/manifest.json',
                      ).readAsString(),
                    )
                    as Map;
            expect((manifest['database'] as Map)['messageCount'], 0);
            final entries = manifest['entries'] as Map;
            expect(
              entries.keys,
              unorderedEquals([
                'database/kelivo.db',
                'upload/fixture.txt',
                'upload/added.txt',
              ]),
            );
            for (final name in entries.keys.cast<String>()) {
              final file = File('${candidate.path}/$name');
              expect((entries[name] as Map)['bytes'], await file.length());
              expect((entries[name] as Map)['sha256'], await _fileSha256(file));
            }
            await chatService.close();
            final terminal = await _recoverAcrossColdRestart(
              appDataDirectory: root,
            );
            expect(terminal?.state, RestoreReceiptState.committed);
            await chatService.init();
            expect(chatService.getConversation(existing.id), isNull);
          } else {
            expect(chatService.getConversation(existing.id), isNotNull);
            expect(
              (await BusinessRestoreService(
                businessRepository,
              ).exportSettings())['edited_setting'],
              'edited',
            );
          }
          expect(
            chatService.getConversation('fixture-conversation')?.title,
            'Cleaned',
          );
          expect(
            await chatService.loadMessages('fixture-conversation'),
            isEmpty,
          );
          expect(
            await File('${root.path}/upload/fixture.txt').readAsString(),
            'edited',
          );
          expect(
            await File('${root.path}/upload/added.txt').readAsString(),
            'added attachment',
          );
          expect(
            await File('${root.path}/upload/removed.txt').exists(),
            isFalse,
          );
          expect(await File('${root.path}/.DS_Store').exists(), isFalse);
        },
      );
    }

    test('rebuilds missing manifest entries and record counts', () async {
      final fixture = await _createSqliteBackupFixture(
        root: root,
        prefix: 'missing_inventory',
        settings: const {},
      );
      final manifest =
          jsonDecode(
                await File(
                  '${root.path}/missing_inventory_manifest.json',
                ).readAsString(),
              )
              as Map<String, dynamic>;
      manifest.remove('entries');
      (manifest['database'] as Map).remove('conversationCount');
      (manifest['database'] as Map).remove('messageCount');
      final edited = await _repackBackupFixture(
        fixture,
        replacements: {'manifest.json': utf8.encode(jsonEncode(manifest))},
      );

      await DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      ).restoreFromLocalFile(edited, _withoutAssets);

      final run = await _singleRestoreRunDirectory(root);
      final candidate =
          jsonDecode(
                await File(
                  '${run.path}/candidate/manifest.json',
                ).readAsString(),
              )
              as Map;
      expect((candidate['database'] as Map)['conversationCount'], 1);
      expect((candidate['database'] as Map)['messageCount'], 1);
      expect((candidate['entries'] as Map).keys, ['database/kelivo.db']);
    });

    test('accepts a stale SQLite manifest hash', () async {
      final fixture = await _createSqliteBackupFixture(
        root: root,
        prefix: 'stale_hash',
        settings: const {},
        databaseSha256: List.filled(64, '0').join(),
      );
      await DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      ).restoreFromLocalFile(fixture, _withoutAssets);
      expect(
        (await RestoreStartupGate.inspect(
          appDataDirectory: root,
        ))?.receipt.state,
        RestoreReceiptState.prepared,
      );
    });

    test(
      'rejects a corrupt SQLite payload before changing live data',
      () async {
        final fixture = await _createSqliteBackupFixture(
          root: root,
          prefix: 'bad_hash',
          settings: const {'preserved_setting': 'imported'},
        );
        final corrupt = await _repackBackupFixture(
          fixture,
          replacements: {
            'database/kelivo.db': [1, 2, 3],
          },
        );
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'preserved_setting': 'local'});
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        final chatService = ChatService();
        await chatService.init();
        addTearDown(chatService.close);
        final existing = await chatService.createConversation(title: 'Local');

        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: chatService,
          ).restoreFromLocalFile(corrupt, _withoutAssets),
          throwsA(anything),
        );

        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
        expect(chatService.getConversation(existing.id), isNotNull);
        expect(chatService.getConversation('fixture-conversation'), isNull);
        expect(
          await RestoreStartupGate.inspect(appDataDirectory: root),
          isNull,
        );
      },
    );

    test(
      'validates business row identities before merging versioned chats',
      () async {
        final fixture = await _createSqliteBackupFixture(
          root: root,
          prefix: 'invalid_business_identity_before_chat_merge',
          settings: {
            'assistant_tags_v1': jsonEncode([
              {'name': 'Imported tag'},
            ]),
          },
          businessEntityRowIds: const {
            'assistant_tags_v1': <String>['row-a', 'row-b'],
          },
        );
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'preserved_setting': 'local'});
        final businessBefore = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        final chatService = ChatService();
        await chatService.init();
        addTearDown(chatService.close);
        final existing = await chatService.createConversation(title: 'Local');

        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: chatService,
          ).restoreFromLocalFile(
            fixture,
            _withoutAssets,
            mode: RestoreMode.merge,
          ),
          throwsA(isA<FormatException>()),
        );

        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          businessBefore,
        );
        expect(chatService.getConversation(existing.id), isNotNull);
        expect(chatService.getConversation('fixture-conversation'), isNull);
      },
    );

    test(
      'does not fall back to legacy JSON when a future manifest is present',
      () async {
        final settingsFile = File('${root.path}/future_manifest_settings.json');
        await settingsFile.writeAsString(
          jsonEncode({'preserved_setting': 'imported'}),
        );
        final chatsFile = File('${root.path}/future_manifest_chats.json');
        await chatsFile.writeAsString(
          jsonEncode({
            'version': 1,
            'conversations': [
              Conversation(id: 'legacy-fallback', title: 'Legacy').toJson(),
            ],
            'messages': <Map<String, dynamic>>[],
          }),
        );
        final manifestFile = File('${root.path}/future_manifest.json');
        await manifestFile.writeAsString(
          jsonEncode({
            'format': 'kelivo-backup',
            'formatVersion': 4,
            'payloadKind': 'settings-only',
            'createdAtUtc': '2026-07-09T00:00:00.000Z',
            'appVersion': 'future',
            'includeChats': false,
            'includeFiles': false,
            'secretsIncluded': true,
            'entries': {
              'settings.json': {
                'bytes': await settingsFile.length(),
                'sha256': await _fileSha256(settingsFile),
              },
            },
          }),
        );
        final zipFile = File('${root.path}/future_manifest.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(manifestFile, 'manifest.json');
        encoder.addFileSync(settingsFile, 'settings.json');
        encoder.addFileSync(chatsFile, 'chats.json');
        encoder.closeSync();

        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'preserved_setting': 'local'});
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        final chatService = ChatService();
        await chatService.init();
        addTearDown(chatService.close);

        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: chatService,
          ).restoreFromLocalFile(zipFile, _withoutAssets),
          throwsA(isA<FormatException>()),
        );

        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
        expect(chatService.getConversation('legacy-fallback'), isNull);
      },
    );

    for (final entryName in ['manifest.json', 'settings.json']) {
      test(
        'rejects corrupt ZIP bytes in $entryName before restoring',
        () async {
          final manifest = {
            'format': 'kelivo-backup',
            'formatVersion': 2,
            'payloadKind': 'settings-only',
            'createdAtUtc': '2026-07-09T00:00:00.000Z',
            'appVersion': entryName == 'manifest.json' ? 'original' : 'test',
            'includeChats': false,
            'includeFiles': false,
            'secretsIncluded': true,
          };
          final archive = Archive()
            ..add(
              ArchiveFile.string('manifest.json', jsonEncode(manifest))
                ..compression = CompressionType.none,
            )
            ..add(
              ArchiveFile.string(
                'settings.json',
                jsonEncode({
                  'crc_setting': entryName == 'settings.json'
                      ? 'original'
                      : 'test',
                }),
              )..compression = CompressionType.none,
            );
          final bytes = ZipEncoder().encode(archive);
          final marker = utf8.encode('original');
          var changed = false;
          for (
            var offset = 0;
            offset <= bytes.length - marker.length;
            offset++
          ) {
            if (_containsContiguousBytes(
              bytes.sublist(offset, offset + marker.length),
              marker,
            )) {
              bytes[offset] = 'O'.codeUnitAt(0);
              changed = true;
              break;
            }
          }
          expect(changed, isTrue);
          final corrupt = await File(
            '${root.path}/crc_corrupt.zip',
          ).writeAsBytes(bytes);
          final before = await BusinessRestoreService(
            businessRepository,
          ).exportSettings();

          await expectLater(
            DataSync(
              businessRepository: businessRepository,
              chatService: ChatService(),
            ).restoreFromLocalFile(corrupt, _withoutChatsOrAssets),
            throwsA(
              isA<FormatException>().having(
                (error) => error.message,
                'message',
                'zip_entry_crc',
              ),
            ),
          );
          expect(
            await BusinessRestoreService(businessRepository).exportSettings(),
            before,
          );
          expect(
            await RestoreStartupGate.inspect(appDataDirectory: root),
            isNull,
          );
        },
      );
    }

    test(
      'restores distinct files when parent directories differ only by case',
      () async {
        final zip = await _createSqliteBackupFixture(
          root: root,
          prefix: 'case_folders',
          settings: const {},
          includeFiles: true,
          extraEntries: const {
            'upload/Photos/a.txt': 'a',
            'upload/photos/b.txt': 'b',
          },
        );
        final chat = ChatService();
        try {
          await DataSync(
            businessRepository: businessRepository,
            chatService: chat,
          ).restoreFromLocalFile(zip, const WebDavConfig());
        } finally {
          await chat.close();
        }
        final receipt = await _recoverAcrossColdRestart(appDataDirectory: root);
        expect(receipt?.state, RestoreReceiptState.committed);
        expect(
          await File(p.join(root.path, 'upload/Photos/a.txt')).readAsString(),
          'a',
        );
        expect(
          await File(p.join(root.path, 'upload/photos/b.txt')).readAsString(),
          'b',
        );
      },
    );

    test(
      'restores Unicode names only when the destination distinguishes them',
      () async {
        const composed = 'caf\u00e9.txt';
        const decomposed = 'cafe\u0301.txt';
        await File(p.join(root.path, composed)).writeAsString('probe');
        final aliases = await File(p.join(root.path, decomposed)).exists();
        final zip = await _createSqliteBackupFixture(
          root: root,
          prefix: 'unicode_names',
          settings: const {},
          includeFiles: true,
          extraEntries: const {
            'upload/$composed': 'one',
            'upload/$decomposed': 'two',
          },
        );
        final chat = ChatService();
        try {
          final restoring = DataSync(
            businessRepository: businessRepository,
            chatService: chat,
          ).restoreFromLocalFile(zip, const WebDavConfig());
          if (aliases) {
            await expectLater(
              restoring,
              throwsA(
                isA<FormatException>().having(
                  (error) => error.message,
                  'duplicate destination',
                  startsWith('duplicate_zip_entry:'),
                ),
              ),
            );
            expect(
              await RestoreStartupGate.inspect(appDataDirectory: root),
              isNull,
            );
            return;
          }
          await restoring;
        } finally {
          await chat.close();
        }
        final receipt = await _recoverAcrossColdRestart(appDataDirectory: root);
        expect(receipt?.state, RestoreReceiptState.committed);
        expect(
          await File(p.join(root.path, 'upload', composed)).readAsString(),
          'one',
        );
        expect(
          await File(p.join(root.path, 'upload', decomposed)).readAsString(),
          'two',
        );
      },
    );

    test('rejects case-folded duplicate ZIP paths before restoring', () async {
      final firstSettings = File('${root.path}/duplicate_settings_one.json');
      final secondSettings = File('${root.path}/duplicate_settings_two.json');
      await firstSettings.writeAsString(
        jsonEncode({'preserved_setting': 'first'}),
      );
      await secondSettings.writeAsString(
        jsonEncode({'preserved_setting': 'second'}),
      );
      final zipFile = File('${root.path}/duplicate_paths.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(firstSettings, 'settings.json');
      encoder.addFileSync(secondSettings, 'SETTINGS.JSON');
      encoder.closeSync();
      await BusinessRestoreService(
        businessRepository,
      ).overwrite({'preserved_setting': 'local'});
      final before = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutChatsOrAssets),
        throwsA(isA<FormatException>()),
      );

      expect(
        await BusinessRestoreService(businessRepository).exportSettings(),
        before,
      );
    });

    test(
      'rejects oversized settings before extraction or JSON parsing',
      () async {
        const maximumSettingsBytes = 1024 * 1024 * 1024;
        final settingsFile = File('${root.path}/oversized_settings.json');
        await settingsFile.writeAsString(
          jsonEncode({'preserved_setting': 'imported'}),
        );
        final zipFile = File('${root.path}/oversized_settings.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(settingsFile, 'settings.json');
        encoder.closeSync();
        await _overwriteCentralDirectoryUncompressedSize(
          zipFile,
          maximumSettingsBytes + 1,
        );
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();

        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: ChatService(),
          ).restoreFromLocalFile(zipFile, _withoutChatsOrAssets),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              'settings_size',
            ),
          ),
        );

        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
      },
    );

    test(
      'stops extraction when expanded bytes exceed the ZIP header',
      () async {
        final settingsFile = File('${root.path}/bounded_settings.json');
        await settingsFile.writeAsString(
          jsonEncode({'preserved_setting': 'imported'}),
        );
        final zipFile = File('${root.path}/bounded_restore.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(settingsFile, 'settings.json');
        encoder.closeSync();
        await _overwriteCentralDirectoryUncompressedSize(zipFile, 1);
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'preserved_setting': 'local'});
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();

        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: ChatService(),
          ).restoreFromLocalFile(zipFile, _withoutChatsOrAssets),
          throwsA(isA<FormatException>()),
        );

        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
      },
    );

    test('bounds manifest expansion before parsing it', () async {
      final manifestFile = File('${root.path}/bounded_manifest.json');
      await manifestFile.writeAsString(
        jsonEncode({
          'format': 'kelivo-backup',
          'formatVersion': 2,
          'payloadKind': 'settings-only',
          'createdAtUtc': '2026-07-09T00:00:00.000Z',
          'appVersion': 'test',
          'includeChats': false,
          'includeFiles': false,
          'secretsIncluded': true,
          'entries': const <String, dynamic>{},
        }),
      );
      final zipFile = File('${root.path}/bounded_manifest.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(manifestFile, 'manifest.json');
      encoder.closeSync();
      await _overwriteCentralDirectoryUncompressedSize(zipFile, 1);
      await BusinessRestoreService(
        businessRepository,
      ).overwrite({'preserved_setting': 'local'});
      final before = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutChatsOrAssets),
        throwsA(isA<FormatException>()),
      );

      expect(
        await BusinessRestoreService(businessRepository).exportSettings(),
        before,
      );
    });

    test('rejects a SQLite payload without a manifest', () async {
      final settingsFile = File('${root.path}/unversioned_db_settings.json');
      final databaseFile = File('${root.path}/unversioned.sqlite');
      await settingsFile.writeAsString(
        jsonEncode({'preserved_setting': 'imported'}),
      );
      await databaseFile.writeAsBytes(const [1, 2, 3]);
      final zipFile = File('${root.path}/unversioned_db.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(settingsFile, 'settings.json');
      encoder.addFileSync(databaseFile, 'database/kelivo.db');
      encoder.closeSync();
      await BusinessRestoreService(
        businessRepository,
      ).overwrite({'preserved_setting': 'local'});
      final before = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutAssets),
        throwsA(isA<FormatException>()),
      );

      expect(
        await BusinessRestoreService(businessRepository).exportSettings(),
        before,
      );
    });

    test('merges SQLite snapshot without clobbering local data', () async {
      final fixture = await _createSqliteBackupFixture(
        root: root,
        prefix: 'merge_rejected',
        settings: const {'preserved_setting': 'imported'},
      );
      await BusinessRestoreService(
        businessRepository,
      ).overwrite({'preserved_setting': 'local'});
      final chatService = ChatService();
      await chatService.init();
      addTearDown(chatService.close);
      final existing = await chatService.createConversation(title: 'Local');

      final sync = DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      );
      await sync.restoreFromLocalFile(
        fixture,
        _withoutAssets,
        mode: RestoreMode.merge,
      );

      final restored = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();
      expect(restored['preserved_setting'], 'local');
      expect(chatService.getConversation(existing.id), isNotNull);
      expect(chatService.getConversation('fixture-conversation'), isNotNull);
      expect(sync.lastMergeReport?.importedConversations, 1);
    });

    test(
      'merge settings rolls back every key when a later write fails',
      () async {
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'local_setting': 'keep'});
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        await businessDatabase.customStatement('''
          CREATE TRIGGER fail_merged_setting
          BEFORE INSERT ON preference_rows
          WHEN NEW.key = 'incoming_b'
          BEGIN
            SELECT RAISE(ABORT, 'forced merge failure');
          END;
        ''');
        final settingsFile = File('${root.path}/atomic_merge_settings.json');
        await settingsFile.writeAsString(
          jsonEncode({'incoming_a': 'first', 'incoming_b': 'second'}),
        );
        final zipFile = File('${root.path}/atomic_merge_settings.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(settingsFile, 'settings.json');
        encoder.closeSync();

        await expectLater(
          DataSync(
            businessRepository: businessRepository,
            chatService: ChatService(),
          ).restoreFromLocalFile(
            zipFile,
            _withoutChatsOrAssets,
            mode: RestoreMode.merge,
          ),
          throwsA(anything),
        );

        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
      },
    );

    test(
      'legacy settings-only overwrite and merge restore selected files',
      () async {
        final sourceDir = Directory('${root.path}/source_fonts');
        await sourceDir.create(recursive: true);
        final sourceFile = File('${sourceDir.path}/custom.ttf');
        await sourceFile.writeAsBytes(List<int>.filled(128, 5));

        final zipFile = File('${root.path}/fonts_backup.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(validSettingsFile, 'settings.json');
        encoder.addFileSync(sourceFile, 'fonts/custom.ttf');
        encoder.closeSync();

        final fontsDir = Directory('${root.path}/fonts');
        await fontsDir.create(recursive: true);
        final existingFile = File('${fontsDir.path}/existing.ttf');
        await existingFile.writeAsBytes(List<int>.filled(64, 3));

        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );
        await sync.restoreFromLocalFile(
          zipFile,
          const WebDavConfig(
            scope: BackupScope(excluded: {BackupCategory.chats}),
          ),
          mode: RestoreMode.merge,
        );

        expect(await existingFile.exists(), isTrue);
        expect(await File('${fontsDir.path}/custom.ttf').exists(), isTrue);
        expect(
          await Directory('${root.path}/.kelivo_restore').exists(),
          isFalse,
        );

        await sync.restoreFromLocalFile(
          zipFile,
          const WebDavConfig(
            scope: BackupScope(excluded: {BackupCategory.chats}),
          ),
          mode: RestoreMode.overwrite,
        );

        expect(await existingFile.exists(), isFalse);
        expect(await File('${fontsDir.path}/custom.ttf').exists(), isTrue);
        expect(
          await Directory('${root.path}/.kelivo_restore').exists(),
          isFalse,
        );
      },
    );

    test(
      'merge restore imports assistant memories and mcp servers without clobbering local entries',
      () async {
        await BusinessRestoreService(businessRepository).overwrite({
          'assistant_memories_v1': jsonEncode([
            {'id': 1, 'assistantId': 'local', 'content': 'keep local'},
            {'id': 2, 'assistantId': 'dup', 'content': 'same memory'},
          ]),
          'mcp_servers_v1': jsonEncode([
            {
              'id': 'local-server',
              'enabled': true,
              'name': 'Local Server',
              'transport': 'sse',
              'url': 'http://local.example/sse',
              'tools': [],
            },
            {
              'id': 'shared-server',
              'enabled': true,
              'name': 'Local Shared Server',
              'transport': 'sse',
              'url': 'http://local-shared.example/sse',
              'tools': [],
            },
          ]),
        });

        final settingsFile = File('${root.path}/settings.json');
        await settingsFile.writeAsString(
          jsonEncode({
            'assistant_memories_v1': jsonEncode([
              {'id': 1, 'assistantId': 'remote', 'content': 'remote memory'},
              {'id': 2, 'assistantId': 'dup', 'content': 'same memory'},
              {'id': 4, 'assistantId': 'new', 'content': 'new memory'},
            ]),
            'mcp_servers_v1': jsonEncode([
              {
                'id': 'shared-server',
                'enabled': false,
                'name': 'Imported Shared Server',
                'transport': 'sse',
                'url': 'http://imported-shared.example/sse',
                'tools': [],
              },
              {
                'id': 'remote-server',
                'enabled': true,
                'name': 'Remote Server',
                'transport': 'http',
                'url': 'http://remote.example/mcp',
                'tools': [],
              },
            ]),
          }),
        );

        final zipFile = File('${root.path}/settings_merge_backup.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(settingsFile, 'settings.json');
        encoder.closeSync();

        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );
        await sync.restoreFromLocalFile(
          zipFile,
          _withoutChatsOrAssets,
          mode: RestoreMode.merge,
        );

        final restored = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        final memories =
            jsonDecode(restored['assistant_memories_v1'] as String) as List;
        expect(memories, hasLength(4));
        expect(
          memories.where(
            (e) =>
                (e as Map)['assistantId'] == 'dup' &&
                e['content'] == 'same memory',
          ),
          hasLength(1),
        );
        expect(
          memories.any(
            (e) =>
                (e as Map)['assistantId'] == 'remote' &&
                e['content'] == 'remote memory' &&
                e['id'] != 1,
          ),
          isTrue,
        );
        expect(
          memories.any(
            (e) =>
                (e as Map)['assistantId'] == 'new' &&
                e['content'] == 'new memory' &&
                e['id'] == 4,
          ),
          isTrue,
        );

        final servers =
            jsonDecode(restored['mcp_servers_v1'] as String) as List;
        expect(servers, hasLength(3));
        expect(
          servers
              .where((e) => (e as Map)['id'] == 'shared-server')
              .single['name'],
          'Local Shared Server',
        );
        expect(
          servers.any(
            (e) =>
                (e as Map)['id'] == 'remote-server' &&
                e['name'] == 'Remote Server',
          ),
          isTrue,
        );
      },
    );

    test(
      'normalizes legacy JSON string lists before merging settings',
      () async {
        await BusinessRestoreService(businessRepository).overwrite({
          'pinned_models_v1': <String>['local-model'],
        });
        final settingsFile = File('${root.path}/legacy_list_settings.json');
        await settingsFile.writeAsString(
          jsonEncode({
            'pinned_models_v1': jsonEncode(['remote-model']),
          }),
        );
        final zipFile = File('${root.path}/legacy_list_settings.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(settingsFile, 'settings.json');
        encoder.closeSync();

        await DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(
          zipFile,
          _withoutChatsOrAssets,
          mode: RestoreMode.merge,
        );

        final restored = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        expect(
          restored['pinned_models_v1'],
          containsAllInOrder(const ['local-model', 'remote-model']),
        );
      },
    );

    test('validates all merged settings before writing any live key', () async {
      final existingAssistants = jsonEncode([
        {'id': 'local', 'name': 'Local'},
      ]);
      await BusinessRestoreService(
        businessRepository,
      ).overwrite({'assistants_v1': existingAssistants});
      final before = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();

      final settingsFile = File('${root.path}/invalid_merged_settings.json');
      await settingsFile.writeAsString(
        jsonEncode({
          'new_setting_before_failure': 'must-not-be-written',
          'assistants_v1': '{invalid nested json',
        }),
      );
      final zipFile = File('${root.path}/invalid_merged_settings.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(settingsFile, 'settings.json');
      encoder.closeSync();

      final sync = DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      );

      await expectLater(
        sync.restoreFromLocalFile(
          zipFile,
          _withoutChatsOrAssets,
          mode: RestoreMode.merge,
        ),
        throwsA(isA<FormatException>()),
      );
      expect(
        await BusinessRestoreService(businessRepository).exportSettings(),
        before,
      );
    });

    test(
      'rejects malformed structured settings before overwrite writes',
      () async {
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'preserved_setting': 'old'});
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        final settingsFile = File(
          '${root.path}/invalid_overwrite_settings.json',
        );
        await settingsFile.writeAsString(
          jsonEncode({
            'preserved_setting': 'new',
            'assistants_v1': '{invalid nested json',
          }),
        );
        final zipFile = File('${root.path}/invalid_overwrite_settings.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(settingsFile, 'settings.json');
        encoder.closeSync();

        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );

        await expectLater(
          sync.restoreFromLocalFile(zipFile, _withoutChatsOrAssets),
          throwsA(isA<FormatException>()),
        );
        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
      },
    );

    test('rejects malformed first-time merged structured settings', () async {
      final before = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();
      final settingsFile = File(
        '${root.path}/invalid_new_merged_settings.json',
      );
      await settingsFile.writeAsString(
        jsonEncode({
          'new_setting_before_failure': 'must-not-be-written',
          'assistants_v1': '{invalid nested json',
        }),
      );
      final zipFile = File('${root.path}/invalid_new_merged_settings.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(settingsFile, 'settings.json');
      encoder.closeSync();

      final sync = DataSync(
        businessRepository: businessRepository,
        chatService: ChatService(),
      );

      await expectLater(
        sync.restoreFromLocalFile(
          zipFile,
          _withoutChatsOrAssets,
          mode: RestoreMode.merge,
        ),
        throwsA(isA<FormatException>()),
      );
      expect(
        await BusinessRestoreService(businessRepository).exportSettings(),
        before,
      );
    });

    test('rejects non-object entries in structured setting lists', () async {
      await BusinessRestoreService(
        businessRepository,
      ).overwrite({'preserved_setting': 'old'});
      final before = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();
      final settingsFile = File('${root.path}/invalid_assistant_entries.json');
      await settingsFile.writeAsString(
        jsonEncode({
          'preserved_setting': 'new',
          'assistants_v1': jsonEncode([42]),
        }),
      );
      final zipFile = File('${root.path}/invalid_assistant_entries.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(settingsFile, 'settings.json');
      encoder.closeSync();

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutChatsOrAssets),
        throwsA(isA<FormatException>()),
      );
      expect(
        await BusinessRestoreService(businessRepository).exportSettings(),
        before,
      );
    });

    test('rejects non-object provider configuration values', () async {
      final before = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();
      final settingsFile = File('${root.path}/invalid_provider_configs.json');
      await settingsFile.writeAsString(
        jsonEncode({
          'provider_configs_v1': jsonEncode({'provider': 42}),
        }),
      );
      final zipFile = File('${root.path}/invalid_provider_configs.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(settingsFile, 'settings.json');
      encoder.closeSync();

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        ).restoreFromLocalFile(zipFile, _withoutChatsOrAssets),
        throwsA(isA<FormatException>()),
      );
      expect(
        await BusinessRestoreService(businessRepository).exportSettings(),
        before,
      );
    });

    test(
      'reports an atomic chat replacement failure instead of returning success',
      () async {
        final chatsFile = File('${root.path}/chats.json');
        await chatsFile.writeAsString(
          jsonEncode({
            'conversations': [
              Conversation(id: 'first', title: 'First').toJson(),
              Conversation(id: 'second', title: 'Second').toJson(),
            ],
            'messages': <Map<String, dynamic>>[],
          }),
        );

        final zipFile = File('${root.path}/failing_chat_restore.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(validSettingsFile, 'settings.json');
        encoder.addFileSync(chatsFile, 'chats.json');
        encoder.closeSync();

        final chatService = _FailingRestoreChatService();
        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: chatService,
        );

        await expectLater(
          sync.restoreFromLocalFile(zipFile, _withoutAssets),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'chat replacement failed',
            ),
          ),
        );
        expect(chatService.replaceCalls, 1);
      },
    );

    test(
      'legacy merge only fills missing tool results and signatures',
      () async {
        final chat = ChatService();
        await chat.init();
        addTearDown(chat.close);
        final local = await chat.createConversation();
        ChatMessage reply(String id, String conversationId, {String? result}) =>
            ChatMessage(
              id: id,
              conversationId: conversationId,
              role: 'assistant',
              parts: [
                const TextPart('answer'),
                if (result != null)
                  ToolCallPart(jsonEncode({'id': 'tool', 'result': result})),
              ],
            );
        final existing = reply('existing', local.id, result: 'local');
        await chat.addMessageDirectly(local.id, existing);
        final repository = chat.chatRepositoryOrNull!;
        await repository.setProviderArtifact(
          existing.id,
          'gemini_thought_signature',
          'local signature',
        );
        final imported = Conversation(
          id: 'imported',
          title: 'Imported',
          messageIds: const ['embedded', 'missing'],
        );
        final messages = [
          existing,
          reply('embedded', imported.id, result: 'embedded'),
          reply('missing', imported.id),
        ];
        final chatsFile = File('${root.path}/artifact_merge.json');
        await chatsFile.writeAsString(
          jsonEncode({
            'conversations': [
              local.copyWith(messageIds: [existing.id]).toJson(),
              imported.toJson(),
            ],
            'messages': messages.map((m) => m.toJson()).toList(),
            'toolEvents': {
              for (final m in messages)
                m.id: [
                  {'id': 'tool', 'result': 'backup'},
                ],
            },
            'geminiThoughtSigs': {
              for (final m in messages) m.id: 'backup signature',
            },
          }),
        );
        final zipFile = File('${root.path}/legacy_artifacts.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(validSettingsFile, 'settings.json');
        encoder.addFileSync(chatsFile, 'chats.json');
        encoder.closeSync();

        await DataSync(
          businessRepository: businessRepository,
          chatService: chat,
        ).restoreFromLocalFile(
          zipFile,
          _withoutAssets,
          mode: RestoreMode.merge,
        );

        for (final entry in {
          'existing': 'local',
          'embedded': 'embedded',
          'missing': 'backup',
        }.entries) {
          expect(
            (await repository.getToolEvents(entry.key)).single['result'],
            entry.value,
          );
        }
        expect(
          await repository.getGeminiThoughtSignature(existing.id),
          'local signature',
        );
        expect(
          await repository.getGeminiThoughtSignature('missing'),
          'backup signature',
        );
        expect(chat.getToolEvents('missing'), isEmpty);
        expect(chat.getGeminiThoughtSignature('missing'), isNull);
        await chat.loadMessages(imported.id);
        expect(chat.getToolEvents('missing').single['result'], 'backup');
        expect(chat.getGeminiThoughtSignature('embedded'), 'backup signature');
      },
    );

    test('a legacy merge restore brings the usage of its replies', () async {
      final chatsFile = File('${root.path}/usage_chats.json');
      await chatsFile.writeAsString(
        jsonEncode({
          'conversations': [
            Conversation(
              id: 'legacy-usage',
              title: 'Legacy',
              messageIds: const ['legacy-reply'],
            ).toJson(),
          ],
          'messages': [
            ChatMessage(
              id: 'legacy-reply',
              role: 'assistant',
              content: 'hi',
              conversationId: 'legacy-usage',
              providerId: 'p',
              modelId: 'm',
              totalTokens: 120,
            ).toJson(),
          ],
        }),
      );
      final zipFile = File('${root.path}/legacy_usage_restore.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(validSettingsFile, 'settings.json');
      encoder.addFileSync(chatsFile, 'chats.json');
      encoder.closeSync();
      final chatService = ChatService();
      await chatService.init();
      addTearDown(chatService.close);

      await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).restoreFromLocalFile(zipFile, _withoutAssets, mode: RestoreMode.merge);

      final ledger = await chatService.usageLedger();
      final requests = await ledger.queryRequests(dayStart: null, dayEnd: null);
      expect(requests.single.inputTokens, 120);
      expect(requests.single.backfilled, isTrue);
    });

    test(
      'reports an invalid settings backup instead of returning success',
      () async {
        final settingsFile = File('${root.path}/invalid_settings.json');
        await settingsFile.writeAsString('{not valid json');

        final zipFile = File('${root.path}/invalid_settings_restore.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(settingsFile, 'settings.json');
        encoder.closeSync();

        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );

        await expectLater(
          sync.restoreFromLocalFile(zipFile, _withoutChatsOrAssets),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test(
      'reports a tool event restore failure instead of returning success',
      () async {
        final chatsFile = File('${root.path}/artifact_chats.json');
        await chatsFile.writeAsString(
          jsonEncode({
            'conversations': [
              Conversation(
                id: 'artifact-conversation',
                title: 'Artifacts',
                messageIds: const ['assistant-message'],
              ).toJson(),
            ],
            'messages': [
              ChatMessage(
                id: 'assistant-message',
                role: 'assistant',
                content: 'answer',
                conversationId: 'artifact-conversation',
              ).toJson(),
            ],
            'toolEvents': {
              'assistant-message': [
                {'id': 'tool-call'},
              ],
            },
          }),
        );

        final zipFile = File('${root.path}/failing_artifact_restore.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(validSettingsFile, 'settings.json');
        encoder.addFileSync(chatsFile, 'chats.json');
        encoder.closeSync();

        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: _FailingArtifactChatService(),
        );

        await expectLater(
          sync.restoreFromLocalFile(zipFile, _withoutAssets),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'tool events restore failed',
            ),
          ),
        );
      },
    );

    test(
      'WebDAV provider completes with an error when restore fails',
      () async {
        final chatsFile = File('${root.path}/provider_chats.json');
        await chatsFile.writeAsString(
          jsonEncode({
            'conversations': [
              Conversation(id: 'first', title: 'First').toJson(),
              Conversation(id: 'second', title: 'Second').toJson(),
            ],
            'messages': <Map<String, dynamic>>[],
          }),
        );

        final zipFile = File('${root.path}/provider_restore.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(validSettingsFile, 'settings.json');
        encoder.addFileSync(chatsFile, 'chats.json');
        encoder.closeSync();

        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() async {
          await server.close(force: true);
        });
        server.listen((request) async {
          request.response.statusCode = HttpStatus.ok;
          await request.response.addStream(zipFile.openRead());
          await request.response.close();
        });

        final businessPreferences = BusinessPreferences(businessRepository);
        final provider = BackupProvider(
          chatService: _FailingRestoreChatService(),
          businessRepository: businessRepository,
          businessPreferences: businessPreferences,
        );
        final item = BackupFileItem(
          href: Uri.parse(
            'http://127.0.0.1:${server.port}/provider_restore.zip',
          ),
          displayName: 'provider_restore.zip',
          size: await zipFile.length(),
          lastModified: null,
        );

        await expectLater(
          provider.restoreFromItem(_withoutAssets, item),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'chat replacement failed',
            ),
          ),
        );
        expect(provider.busy, isFalse);
        expect(provider.message, contains('chat replacement failed'));
        await expectLater(
          businessPreferences.setString('after_failed_restore', 'writable'),
          completes,
        );
      },
    );

    test('rejects malformed chat payload before clearing live chats', () async {
      await BusinessRestoreService(
        businessRepository,
      ).overwrite({'preserved_setting': 'old'});
      final before = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();
      final settingsFile = File('${root.path}/malformed_chat_settings.json');
      await settingsFile.writeAsString(
        jsonEncode({'preserved_setting': 'new'}),
      );
      final chatsFile = File('${root.path}/malformed_chats.json');
      await chatsFile.writeAsString('{}');

      final zipFile = File('${root.path}/malformed_chats_restore.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(settingsFile, 'settings.json');
      encoder.addFileSync(chatsFile, 'chats.json');
      encoder.closeSync();

      final chatService = _RecordingClearChatService();
      final sync = DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      );

      await expectLater(
        sync.restoreFromLocalFile(zipFile, _withoutAssets),
        throwsA(isA<FormatException>()),
      );
      expect(chatService.cleared, isFalse);
      expect(
        await BusinessRestoreService(businessRepository).exportSettings(),
        before,
      );
    });

    test('rejects an unsupported future chat backup version', () async {
      final chatsFile = File('${root.path}/future_chats.json');
      await chatsFile.writeAsString(
        jsonEncode({
          'version': 2,
          'conversations': <Map<String, dynamic>>[],
          'messages': <Map<String, dynamic>>[],
        }),
      );
      final zipFile = File('${root.path}/future_chats.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(validSettingsFile, 'settings.json');
      encoder.addFileSync(chatsFile, 'chats.json');
      encoder.closeSync();
      final chatService = _RecordingClearChatService();

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: chatService,
        ).restoreFromLocalFile(zipFile, _withoutAssets),
        throwsA(isA<FormatException>()),
      );
      expect(chatService.cleared, isFalse);
    });

    test('rejects a non-string Gemini thought signature', () async {
      final chatsFile = File('${root.path}/invalid_signature_chats.json');
      await chatsFile.writeAsString(
        jsonEncode({
          'version': 1,
          'conversations': [
            Conversation(
              id: 'conversation',
              title: 'Conversation',
              messageIds: const ['assistant-message'],
            ).toJson(),
          ],
          'messages': [
            ChatMessage(
              id: 'assistant-message',
              role: 'assistant',
              content: 'answer',
              conversationId: 'conversation',
            ).toJson(),
          ],
          'geminiThoughtSigs': {
            'assistant-message': {'bad': true},
          },
        }),
      );
      final zipFile = File('${root.path}/invalid_signature_chats.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(validSettingsFile, 'settings.json');
      encoder.addFileSync(chatsFile, 'chats.json');
      encoder.closeSync();
      final chatService = _RecordingClearChatService();

      await expectLater(
        DataSync(
          businessRepository: businessRepository,
          chatService: chatService,
        ).restoreFromLocalFile(zipFile, _withoutAssets),
        throwsA(isA<FormatException>()),
      );
      expect(chatService.cleared, isFalse);
    });

    test(
      'rejects a missing settings payload before changing live data',
      () async {
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'preserved_setting': 'old'});
        final before = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        final chatsFile = File('${root.path}/preflight_chats.json');
        await chatsFile.writeAsString(
          jsonEncode({
            'conversations': <Map<String, dynamic>>[],
            'messages': <Map<String, dynamic>>[],
          }),
        );

        final zipFile = File('${root.path}/missing_settings_restore.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(chatsFile, 'chats.json');
        encoder.closeSync();

        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );

        await expectLater(
          sync.restoreFromLocalFile(zipFile, _withoutAssets),
          throwsA(isA<FormatException>()),
        );
        expect(
          await BusinessRestoreService(businessRepository).exportSettings(),
          before,
        );
      },
    );

    test(
      'restores a legacy settings-only backup without clearing chats',
      () async {
        await BusinessRestoreService(
          businessRepository,
        ).overwrite({'restored_setting': 'old'});
        final settingsFile = File('${root.path}/settings_only.json');
        await settingsFile.writeAsString(
          jsonEncode({
            'restored_setting': 'new',
            'global_proxy_password_v1': 'legacy-proxy-secret',
            'instruction_injections_v1': jsonEncode(const <Object>[]),
            'provider_configs_v1': jsonEncode({
              'openai': {
                'id': 'openai',
                'apiKey': 'legacy-api-secret',
                'modelOverrides': {
                  'legacy-embedding': {
                    'type': 'embedding',
                    'abilities': ['vision'],
                    'output': ['text'],
                    'builtInTools': ['search'],
                    'built_in_tools': ['search'],
                    'tools': ['search'],
                    'dimensions': 1536,
                  },
                },
              },
            }),
          }),
        );

        final zipFile = File('${root.path}/settings_only_restore.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(settingsFile, 'settings.json');
        encoder.closeSync();

        final chatService = _RecordingClearChatService();
        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: chatService,
        );

        await sync.restoreFromLocalFile(zipFile, _withoutAssets);

        expect(chatService.cleared, isFalse);
        final restored = await BusinessRestoreService(
          businessRepository,
        ).exportSettings();
        expect(restored['restored_setting'], 'new');
        expect(restored['global_proxy_password_v1'], 'legacy-proxy-secret');
        final providers =
            jsonDecode(restored['provider_configs_v1'] as String) as Map;
        final provider = providers['openai'] as Map;
        expect(provider['apiKey'], 'legacy-api-secret');
        final embedding =
            (provider['modelOverrides'] as Map)['legacy-embedding'] as Map;
        expect(embedding['dimensions'], 1536);
        for (final field in const [
          'abilities',
          'output',
          'builtInTools',
          'built_in_tools',
          'tools',
        ]) {
          expect(embedding, isNot(contains(field)), reason: field);
        }
        expect(
          jsonDecode(
            restored['instruction_injections_active_ids_by_assistant_v1']!
                as String,
          ),
          {'__global__': <Object>[]},
        );
        expect(
          await RestoreStartupGate.inspect(appDataDirectory: root),
          isNull,
        );
      },
    );

    test('chat-only overwrite preserves live uploaded files', () async {
      final chatService = ChatService();
      await chatService.init();
      addTearDown(chatService.close);
      final uploadDir = Directory('${root.path}/upload');
      await uploadDir.create(recursive: true);
      final uploadFile = File('${uploadDir.path}/preserved.txt');
      await uploadFile.writeAsString('keep');

      final chatsFile = File('${root.path}/empty_chats.json');
      await chatsFile.writeAsString(
        jsonEncode({
          'conversations': <Map<String, dynamic>>[],
          'messages': <Map<String, dynamic>>[],
        }),
      );
      final zipFile = File('${root.path}/chat_only_restore.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(validSettingsFile, 'settings.json');
      encoder.addFileSync(chatsFile, 'chats.json');
      encoder.closeSync();

      final sync = DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      );

      await sync.restoreFromLocalFile(zipFile, _withoutAssets);

      expect(await uploadFile.readAsString(), 'keep');
    });

    test('atomic overwrite invalidates loaded message caches', () async {
      final chatService = ChatService();
      await chatService.init();
      addTearDown(chatService.close);
      await chatService.restoreConversation(
        Conversation(
          id: 'cache-conversation',
          title: 'Old',
          messageIds: const ['cache-message'],
        ),
        [
          ChatMessage(
            id: 'cache-message',
            role: 'assistant',
            content: 'old content',
            conversationId: 'cache-conversation',
          ),
        ],
      );
      expect(
        (await chatService.loadMessages('cache-conversation')).single.content,
        'old content',
      );

      final chatsFile = File('${root.path}/cache_replacement_chats.json');
      await chatsFile.writeAsString(
        jsonEncode({
          'version': 1,
          'conversations': [
            Conversation(
              id: 'cache-conversation',
              title: 'New',
              messageIds: const ['cache-message'],
            ).toJson(),
          ],
          'messages': [
            ChatMessage(
              id: 'cache-message',
              role: 'assistant',
              content: 'new content',
              conversationId: 'cache-conversation',
              isStreaming: true,
            ).toJson(),
          ],
        }),
      );
      final zipFile = File('${root.path}/cache_replacement.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(validSettingsFile, 'settings.json');
      encoder.addFileSync(chatsFile, 'chats.json');
      encoder.closeSync();

      await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).restoreFromLocalFile(zipFile, _withoutAssets);

      expect(chatService.getConversation('cache-conversation')?.title, 'New');
      expect(
        (await chatService.loadMessages('cache-conversation')).single.content,
        'new content',
      );
      expect(
        (await chatService.loadMessages(
          'cache-conversation',
        )).single.isStreaming,
        isFalse,
      );
    });

    test(
      'removes the validated candidate before replacing live chats',
      () async {
        final chatsFile = File('${root.path}/candidate_cleanup_chats.json');
        await chatsFile.writeAsString(
          jsonEncode({
            'version': 1,
            'conversations': <Map<String, dynamic>>[],
            'messages': <Map<String, dynamic>>[],
          }),
        );
        final zipFile = File('${root.path}/candidate_cleanup.zip');
        final untrustedCandidate = File(
          '${root.path}/untrusted_candidate.sqlite',
        );
        await untrustedCandidate.writeAsString('not a sqlite database');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(validSettingsFile, 'settings.json');
        encoder.addFileSync(chatsFile, 'chats.json');
        encoder.addFileSync(untrustedCandidate, 'candidate.sqlite');
        encoder.closeSync();
        final chatService = _CandidateCleanupChatService(stagingDirectory);

        await DataSync(
          businessRepository: businessRepository,
          chatService: chatService,
        ).restoreFromLocalFile(zipFile, _withoutAssets);

        expect(chatService.replaced, isTrue);
      },
    );

    test('sanitizes an orphan-message candidate into an empty chat restore '
        'while settings still apply', () async {
      await BusinessRestoreService(
        businessRepository,
      ).overwrite({'preserved_setting': 'old'});
      final chatService = ChatService();
      await chatService.init();
      addTearDown(chatService.close);
      final existingConversation = await chatService.createConversation(
        title: 'Existing',
      );

      final settingsFile = File('${root.path}/candidate_settings.json');
      await settingsFile.writeAsString(
        jsonEncode({'preserved_setting': 'new'}),
      );
      final chatsFile = File('${root.path}/invalid_candidate_chats.json');
      await chatsFile.writeAsString(
        jsonEncode({
          'conversations': <Map<String, dynamic>>[],
          'messages': [
            ChatMessage(
              id: 'orphan-message',
              role: 'user',
              content: 'orphan',
              conversationId: 'missing-conversation',
            ).toJson(),
          ],
        }),
      );
      final zipFile = File('${root.path}/invalid_candidate_restore.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(settingsFile, 'settings.json');
      encoder.addFileSync(chatsFile, 'chats.json');
      encoder.closeSync();

      final sync = DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      );

      // 1.1.17 silently tolerated messages whose conversation is missing:
      // they were simply invisible. The sanitizer now prunes the orphan and
      // the overwrite restore proceeds with an empty chat payload.
      await sync.restoreFromLocalFile(zipFile, _withoutAssets);

      final after = await BusinessRestoreService(
        businessRepository,
      ).exportSettings();
      expect(after['preserved_setting'], 'new');
      expect(chatService.getConversation(existingConversation.id), isNull);
    });

    test('prunes a dangling declared message and restores the conversation '
        'empty', () async {
      final chatsFile = File('${root.path}/missing_declared_message.json');
      await chatsFile.writeAsString(
        jsonEncode({
          'conversations': [
            Conversation(
              id: 'conversation',
              title: 'Conversation',
              messageIds: const ['missing-message'],
            ).toJson(),
          ],
          'messages': <Map<String, dynamic>>[],
        }),
      );
      final zipFile = File('${root.path}/missing_declared_message.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(validSettingsFile, 'settings.json');
      encoder.addFileSync(chatsFile, 'chats.json');
      encoder.closeSync();
      final chatService = _RecordingClearChatService();

      await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).restoreFromLocalFile(zipFile, _withoutAssets);

      expect(chatService.replaced, isTrue);
      final conversation = chatService.replacedConversations!.single;
      expect(conversation.id, 'conversation');
      expect(conversation.messageIds, isEmpty);
      expect(chatService.replacedMessages, isEmpty);
    });

    test(
      'restores messages in the order the conversation declares them',
      () async {
        final chatsFile = File('${root.path}/mismatched_message_order.json');
        await chatsFile.writeAsString(
          jsonEncode({
            'conversations': [
              Conversation(
                id: 'conversation',
                title: 'Conversation',
                messageIds: const ['second-message', 'first-message'],
              ).toJson(),
            ],
            'messages': [
              ChatMessage(
                id: 'first-message',
                role: 'user',
                content: 'first',
                conversationId: 'conversation',
              ).toJson(),
              ChatMessage(
                id: 'second-message',
                role: 'assistant',
                content: 'second',
                conversationId: 'conversation',
              ).toJson(),
            ],
          }),
        );
        final zipFile = File('${root.path}/mismatched_message_order.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(validSettingsFile, 'settings.json');
        encoder.addFileSync(chatsFile, 'chats.json');
        encoder.closeSync();
        final chatService = _RecordingClearChatService();

        // 1.1.17 rendered conversations by messageIds, so that list is the
        // authoritative order; the messages array is realigned to it.
        await DataSync(
          businessRepository: businessRepository,
          chatService: chatService,
        ).restoreFromLocalFile(zipFile, _withoutAssets);

        expect(chatService.replaced, isTrue);
        expect(chatService.replacedConversations!.single.messageIds, [
          'second-message',
          'first-message',
        ]);
        expect(chatService.replacedMessages!.map((m) => m.id).toList(), [
          'second-message',
          'first-message',
        ]);
      },
    );

    test(
      'remaps a legacy raw truncate index to logical message slots',
      () async {
        final chatsFile = File('${root.path}/legacy_truncate_index.json');
        await chatsFile.writeAsString(
          jsonEncode({
            'conversations': [
              Conversation(
                id: 'conversation',
                title: 'Conversation',
                messageIds: const ['question', 'answer-v0', 'answer-v1'],
                truncateIndex: 3,
              ).toJson(),
              Conversation(
                id: 'missing-before-kept',
                title: 'Missing before kept',
                messageIds: const ['missing', 'kept'],
                truncateIndex: 1,
              ).toJson(),
              Conversation(
                id: 'duplicate-before-truncate',
                title: 'Duplicate before truncate',
                messageIds: const ['truncate-a', 'truncate-a', 'truncate-b'],
                truncateIndex: 3,
              ).toJson(),
              Conversation(
                id: 'shared-owner',
                title: 'Shared owner',
                messageIds: const ['shared'],
              ).toJson(),
              Conversation(
                id: 'cross-reuse',
                title: 'Cross reuse',
                messageIds: const ['shared', 'cross-h', 'later-g'],
                truncateIndex: 1,
              ).toJson(),
            ],
            'messages': [
              ChatMessage(
                id: 'question',
                role: 'user',
                content: 'question',
                conversationId: 'conversation',
              ).toJson(),
              ChatMessage(
                id: 'answer-v0',
                role: 'assistant',
                content: 'answer v0',
                conversationId: 'conversation',
                groupId: 'answer',
                version: 0,
              ).toJson(),
              ChatMessage(
                id: 'answer-v1',
                role: 'assistant',
                content: 'answer v1',
                conversationId: 'conversation',
                groupId: 'answer',
                version: 1,
              ).toJson(),
              ChatMessage(
                id: 'kept',
                role: 'user',
                content: 'kept question',
                conversationId: 'missing-before-kept',
              ).toJson(),
              ChatMessage(
                id: 'truncate-a',
                role: 'user',
                content: 'truncate a',
                conversationId: 'duplicate-before-truncate',
              ).toJson(),
              ChatMessage(
                id: 'truncate-b',
                role: 'assistant',
                content: 'truncate b',
                conversationId: 'duplicate-before-truncate',
              ).toJson(),
              ChatMessage(
                id: 'shared',
                role: 'user',
                content: 'shared',
                conversationId: 'shared-owner',
                groupId: 'g',
              ).toJson(),
              ChatMessage(
                id: 'cross-h',
                role: 'user',
                content: 'cross h',
                conversationId: 'cross-reuse',
                groupId: 'h',
              ).toJson(),
              ChatMessage(
                id: 'later-g',
                role: 'assistant',
                content: 'later g',
                conversationId: 'cross-reuse',
                groupId: 'g',
              ).toJson(),
            ],
          }),
        );
        final zipFile = File('${root.path}/legacy_truncate_index.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(validSettingsFile, 'settings.json');
        encoder.addFileSync(chatsFile, 'chats.json');
        encoder.closeSync();
        final chatService = ChatService();
        await chatService.init();
        addTearDown(chatService.close);

        await DataSync(
          businessRepository: businessRepository,
          chatService: chatService,
        ).restoreFromLocalFile(zipFile, _withoutAssets);

        final restored = chatService.getConversation('conversation')!;
        expect(restored.truncateIndex, 2);
        expect(
          await chatService.loadSelectedContextMessages(restored.id, limit: 10),
          isEmpty,
        );
        final missingBeforeKept = chatService.getConversation(
          'missing-before-kept',
        )!;
        expect(missingBeforeKept.truncateIndex, 1);
        expect(
          await chatService.loadSelectedContextMessages(
            missingBeforeKept.id,
            limit: 10,
          ),
          isEmpty,
        );
        final duplicateBeforeTruncate = chatService.getConversation(
          'duplicate-before-truncate',
        )!;
        expect(duplicateBeforeTruncate.truncateIndex, 2);
        expect(
          await chatService.loadSelectedContextMessages(
            duplicateBeforeTruncate.id,
            limit: 10,
          ),
          isEmpty,
        );
        final crossReuse = chatService.getConversation('cross-reuse')!;
        expect(crossReuse.truncateIndex, 0);
        expect(
          (await chatService.loadSelectedContextMessages(
            crossReuse.id,
            limit: 10,
          )).map((message) => message.id),
          ['cross-h', 'later-g'],
        );
      },
    );

    test(
      'remaps a legacy version ordinal to the selected message version',
      () async {
        final chatsFile = File('${root.path}/legacy_version_selection.json');
        await chatsFile.writeAsString(
          jsonEncode({
            'conversations': [
              Conversation(
                id: 'conversation',
                title: 'Conversation',
                messageIds: const ['answer-v1', 'answer-v2'],
                versionSelections: const {'answer': 1},
              ).toJson(),
              Conversation(
                id: 'duplicate-reference',
                title: 'Duplicate reference',
                messageIds: const ['duplicate-a', 'duplicate-a', 'duplicate-b'],
                versionSelections: const {'duplicate-answer': 1},
              ).toJson(),
            ],
            'messages': [
              ChatMessage(
                id: 'answer-v1',
                role: 'assistant',
                content: 'answer v1',
                conversationId: 'conversation',
                groupId: 'answer',
                version: 1,
              ).toJson(),
              ChatMessage(
                id: 'answer-v2',
                role: 'assistant',
                content: 'answer v2',
                conversationId: 'conversation',
                groupId: 'answer',
                version: 2,
              ).toJson(),
              ChatMessage(
                id: 'duplicate-a',
                role: 'assistant',
                content: 'duplicate answer a',
                conversationId: 'duplicate-reference',
                groupId: 'duplicate-answer',
                version: 1,
              ).toJson(),
              ChatMessage(
                id: 'duplicate-b',
                role: 'assistant',
                content: 'duplicate answer b',
                conversationId: 'duplicate-reference',
                groupId: 'duplicate-answer',
                version: 2,
              ).toJson(),
            ],
          }),
        );
        final zipFile = File('${root.path}/legacy_version_selection.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(validSettingsFile, 'settings.json');
        encoder.addFileSync(chatsFile, 'chats.json');
        encoder.closeSync();
        final chatService = ChatService();
        await chatService.init();
        addTearDown(chatService.close);

        await DataSync(
          businessRepository: businessRepository,
          chatService: chatService,
        ).restoreFromLocalFile(zipFile, _withoutAssets);

        final restored = chatService.getConversation('conversation')!;
        expect(restored.versionSelections, const {'answer': 2});
        final timeline = await chatService.loadActiveTimelineMessages(
          restored.id,
        );
        expect(timeline.single.id, 'answer-v2');
        expect(timeline.single.content, 'answer v2');
        final duplicateReference = chatService.getConversation(
          'duplicate-reference',
        )!;
        expect(duplicateReference.versionSelections, const {
          'duplicate-answer': 1,
        });
        final duplicateTimeline = await chatService.loadActiveTimelineMessages(
          duplicateReference.id,
        );
        expect(duplicateTimeline.single.id, 'duplicate-a');
      },
    );

    test('reassigns duplicate (groupId, version) pairs a 1.1.17 runtime '
        'tolerated instead of rejecting the backup', () async {
      final chatsFile = File('${root.path}/duplicate_group_versions.json');
      await chatsFile.writeAsString(
        jsonEncode({
          'conversations': [
            Conversation(
              id: 'conversation',
              title: 'Conversation',
              messageIds: const [
                'grouped-a',
                'grouped-b',
                'empty-group-a',
                'empty-group-b',
              ],
            ).toJson(),
          ],
          'messages': [
            ChatMessage(
              id: 'grouped-a',
              role: 'assistant',
              content: 'first take',
              conversationId: 'conversation',
              groupId: 'group',
              version: 0,
            ).toJson(),
            ChatMessage(
              id: 'grouped-b',
              role: 'assistant',
              content: 'second take',
              conversationId: 'conversation',
              groupId: 'group',
              version: 0,
            ).toJson(),
            ChatMessage(
              id: 'empty-group-a',
              role: 'assistant',
              content: 'empty group first',
              conversationId: 'conversation',
              groupId: '',
              version: 0,
            ).toJson(),
            ChatMessage(
              id: 'empty-group-b',
              role: 'assistant',
              content: 'empty group second',
              conversationId: 'conversation',
              groupId: '',
              version: 0,
            ).toJson(),
          ],
        }),
      );
      final zipFile = File('${root.path}/duplicate_group_versions.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(validSettingsFile, 'settings.json');
      encoder.addFileSync(chatsFile, 'chats.json');
      encoder.closeSync();
      final chatService = _RecordingClearChatService();

      // message_rows has unique(conversationId, groupId, version) and the
      // restore writes with INSERT OR REPLACE, so without version repair a
      // duplicate pair silently swallows the earlier row and the overwrite
      // candidate validation rejects the whole archive.
      await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).restoreFromLocalFile(zipFile, _withoutAssets);

      expect(chatService.replaced, isTrue);
      final messages = chatService.replacedMessages!;
      expect(messages.map((m) => m.id).toList(), [
        'grouped-a',
        'grouped-b',
        'empty-group-a',
        'empty-group-b',
      ]);
      final groupedVersions = {
        for (final m in messages.where((m) => m.groupId == 'group'))
          m.id: m.version,
      };
      expect(groupedVersions['grouped-a'], 0);
      expect(groupedVersions['grouped-b'], 1);
      final emptyGroupVersions = {
        for (final m in messages.where((m) => m.groupId == '')) m.id: m.version,
      };
      expect(emptyGroupVersions['empty-group-a'], 0);
      expect(emptyGroupVersions['empty-group-b'], 1);
    });

    test('deduplicates MCP server relations in a candidate', () async {
      final chatsFile = File('${root.path}/duplicate_mcp_relations.json');
      await chatsFile.writeAsString(
        jsonEncode({
          'version': 1,
          'conversations': [
            Conversation(
              id: 'conversation',
              title: 'Conversation',
              mcpServerIds: const ['server', 'server'],
            ).toJson(),
          ],
          'messages': <Map<String, dynamic>>[],
        }),
      );
      final zipFile = File('${root.path}/duplicate_mcp_relations.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zipFile.path);
      encoder.addFileSync(validSettingsFile, 'settings.json');
      encoder.addFileSync(chatsFile, 'chats.json');
      encoder.closeSync();
      final chatService = _RecordingClearChatService();

      await DataSync(
        businessRepository: businessRepository,
        chatService: chatService,
      ).restoreFromLocalFile(zipFile, _withoutAssets);

      expect(chatService.replaced, isTrue);
      expect(chatService.replacedConversations!.single.mcpServerIds, [
        'server',
      ]);
    });

    test(
      'WebDAV settings-only restore ignores untrusted display names',
      () async {
        final sourceDir = Directory('${root.path}/source_upload');
        await sourceDir.create(recursive: true);
        final sourceFile = File('${sourceDir.path}/file.txt');
        await sourceFile.writeAsString('payload');

        final zipFile = File('${root.path}/restore_source.zip');
        final encoder = ZipFileEncoder();
        encoder.create(zipFile.path);
        encoder.addFileSync(validSettingsFile, 'settings.json');
        encoder.addFileSync(sourceFile, 'upload/file.txt');
        encoder.closeSync();

        await File('${root.path}/upload').writeAsString('not a directory');

        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() async {
          await server.close(force: true);
        });

        server.listen((request) async {
          request.response.statusCode = HttpStatus.ok;
          await request.response.addStream(zipFile.openRead());
          await request.response.close();
        });

        final sync = DataSync(
          businessRepository: businessRepository,
          chatService: ChatService(),
        );
        final relativeSentinel = File('${root.path}/webdav_relative.zip');
        final absoluteSentinel = File('${root.path}/webdav_absolute.zip');
        await relativeSentinel.writeAsString('keep relative');
        await absoluteSentinel.writeAsString('keep absolute');
        final remoteNames = <String>[
          '../webdav_relative.zip',
          absoluteSentinel.path,
        ];

        for (var i = 0; i < remoteNames.length; i++) {
          final item = BackupFileItem(
            href: Uri.parse(
              'http://127.0.0.1:${server.port}/restore_source_$i.zip',
            ),
            displayName: remoteNames[i],
            size: await zipFile.length(),
            lastModified: null,
          );

          await expectLater(
            sync.restoreFromWebDav(
              const WebDavConfig(
                scope: BackupScope(excluded: {BackupCategory.chats}),
              ),
              item,
            ),
            throwsA(anything),
          );
        }

        expect(await relativeSentinel.readAsString(), 'keep relative');
        expect(await absoluteSentinel.readAsString(), 'keep absolute');
        expect(await stagingDirectory.list().toList(), isEmpty);
      },
    );
  });

  group('kelivo-file portable attachments', () {
    test('resolve after root change without rewriting persisted URIs', () async {
      final rootA = await Directory.systemTemp.createTemp(
        'kelivo_file_root_a_',
      );
      final rootB = await Directory.systemTemp.createTemp(
        'kelivo_file_root_b_',
      );
      addTearDown(() async {
        SandboxPathResolver.debugSetDirs(docsDir: null, supportDir: null);
        if (await rootA.exists()) await rootA.delete(recursive: true);
        if (await rootB.exists()) await rootB.delete(recursive: true);
      });

      SandboxPathResolver.debugSetDirs(docsDir: rootA.path);
      final dbFile = File('${rootA.path}/kelivo.db');
      final repository = ChatDatabaseRepository.open(file: dbFile);
      await repository.ensureReady();

      final uploadA = Directory('${rootA.path}/upload')
        ..createSync(recursive: true);
      final bytes = const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
      File('${uploadA.path}/pic.png').writeAsBytesSync(bytes);

      const uri = 'kelivo-file:///upload/pic.png';
      await repository.putMigrationBatch(
        conversations: [
          Conversation(
            id: 'c-portable',
            title: 'Portable',
            messageIds: const ['m-portable'],
          ),
        ],
        messages: [
          (
            message: ChatMessage(
              id: 'm-portable',
              conversationId: 'c-portable',
              role: 'user',
              content: 'portable',
              parts: const [ImagePart(uri: uri)],
            ),
            messageOrder: 0,
          ),
        ],
        toolEventsByMessageId: const {},
        geminiSignaturesByMessageId: const {},
      );
      await repository.close();

      // Simulate backup restore onto a different container root: copy DB+file,
      // switch docsDir, and do NOT rewrite message URIs.
      final dbB = File('${rootB.path}/kelivo.db');
      await dbFile.copy(dbB.path);
      final uploadB = Directory('${rootB.path}/upload')
        ..createSync(recursive: true);
      File('${uploadB.path}/pic.png').writeAsBytesSync(bytes);

      SandboxPathResolver.debugSetDirs(docsDir: rootB.path);
      final restoredRepo = ChatDatabaseRepository.open(file: dbB);
      addTearDown(restoredRepo.close);
      await restoredRepo.ensureReady();

      final before = (await restoredRepo.getMessagesRange(
        'c-portable',
        start: 0,
        limit: 1,
      )).single;
      expect(before.parts.whereType<ImagePart>().single.uri, uri);

      final resolved = SandboxPathResolver.fix(uri);
      expect(resolved, '${rootB.path}/upload/pic.png');
      expect(File(resolved).existsSync(), isTrue);

      // Path-migration pass with the production rewriteUri must leave URI intact.
      final result = await restoredRepo.migrateSandboxPaths(
        targetVersion: 1,
        targetRoot: rootB.path,
        rewriteUri: (value) => KelivoFileUri.isKelivoFileUri(value)
            ? value
            : SandboxPathResolver.fix(value),
      );
      expect(result.ran, isTrue);
      final after = (await restoredRepo.getMessagesRange(
        'c-portable',
        start: 0,
        limit: 1,
      )).single;
      expect(after.parts.whereType<ImagePart>().single.uri, uri);
      expect(after.parts.whereType<ImagePart>().single.unavailable, isFalse);
    });
  });
}
