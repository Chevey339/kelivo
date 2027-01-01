import 'package:Kelivo/utils/utf16_safe_cut.dart';
import '../models/carried_original.dart';
import '../models/attachment_retention.dart';
import 'compression_repository.dart';
import 'message_favorites_repository.dart';
import 'message_search_index.dart';
import 'conversation_session_copy.dart';
import '../services/workspace/session_file_links.dart' show SessionTextShift;
import 'extension_entity_store.dart';
import '../models/compression_config.dart';
import '../models/image_context.dart';
import '../utils/chat_image_result.dart';
import '../utils/conversation_fork_title.dart';
import '../models/quote_ref.dart';
import '../../features/chat/models/conversation_find_candidate.dart';
import '../../features/chat/services/conversation_find_worker.dart';
import 'package:Kelivo/features/search/utils/searchable_text.dart';
import 'package:Kelivo/features/intelligent_ui/storage/ui_search_index.dart';
import 'package:Kelivo/features/intelligent_ui/text/ui_search_text.dart';
import '../../features/intelligent_ui/host/ui_context_submission.dart';
import '../../features/intelligent_ui/models/ui_context_attachment.dart';
import 'dart:async';
import 'dart:collection';
import '../../features/intelligent_ui/storage/ui_state_repository.dart';
import '../../features/intelligent_ui/storage/ui_state_transfer.dart';
import '../../features/intelligent_ui/host/ui_source_map.dart';
import 'package:Kelivo/core/models/tool_permission_mode.dart';
import '../models/composer_draft.dart';
import 'composer_draft_store.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

import '../services/backup/backup_sha256.dart';
import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/foundation.dart'
    show compute, debugPrint, visibleForTesting, listEquals, mapEquals;
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:uuid/uuid.dart';

import '../models/chat_message.dart';
import '../models/message_version_selection.dart';
import '../models/context_operation.dart';
import '../models/context_operation_summary.dart';
import '../models/compress_context_options.dart';
import '../models/token_usage.dart';
import '../models/conversation.dart';
import '../models/conversation_mcp_settings.dart';
import '../models/message_part.dart';
import '../models/message_part_snapshot.dart';
import '../models/tool_event_snapshot.dart';
import '../utils/multimodal_input_utils.dart';
import '../../utils/sandbox_path_resolver.dart';
import '../../utils/kelivo_file_uri.dart';
import '../models/memory_entry.dart';
import '../models/user_profile_field.dart';
import 'app_database.dart';
import 'attachment_lookup_index.dart';
import 'media_repository.dart';
import 'usage_ledger_repository.dart';
import 'empty_database_recovery_guard.dart';
import 'empty_database_permission.dart';
import 'message_timeline_index.dart';
import 'context_operation_index.dart';
import 'business_data.dart';
import 'business_repository.dart';
import 'chat_database_observer.dart';
import 'generation_run.dart';
import 'generation_run_commands.dart';
import 'schema_migrations.dart';
import 'database_upgrade_io.dart';
import '../services/storage/storage_space.dart';
import 'gen_ui_derived_schema.dart';
import '../services/api/stream/stream_chunk_handler.dart';
import '../services/api/providers/claude/claude_thinking_recovery.dart';
import '../services/api/providers/claude/claude_history.dart';
import '../services/backup/restore_durability.dart';
import '../services/backup/restore_previous_plan.dart';

part 'chat_context_repository.dart';
part 'chat_image_context_repository.dart';
part 'chat_compression_repository.dart';

// Read only the two identities needed for session links. Subtask metadata can
// also contain large prompts and conclusions that file ownership never needs.
const sharedFileSessionsSql = r"""
  SELECT id, json_extract(extras_json,'$.subagent.parent') AS parent
  FROM conversation_rows WHERE CASE WHEN json_valid(extras_json)
    THEN json_type(extras_json,'$.subagent.shareParentFiles') = 'true'
         AND json_type(extras_json,'$.subagent.parent') = 'text' END
""";

Map<String, String> decodeSharedFileSessions(Iterable<(String, Object?)> rows) {
  final owners = <String, String>{};
  for (final (id, parent) in rows) {
    final owner = Conversation.fileSessionIdFor(id, {
      'subagent': {'shareParentFiles': true, 'parent': parent},
    });
    if (owner != id) owners[id] = owner;
  }
  return owners;
}

/// Attachment inventory queries use alias p. An inline URI cannot name a
/// managed file. Keep other fields intact, including the malformed-row signal.
const attachmentReferencePayloadSql = r'''
  CASE WHEN p.kind IN ('image','file') THEN CASE
    WHEN NOT json_valid(p.payload) THEN '{'
    WHEN substr(ltrim(json_extract(p.payload, '$.uri')), 1, 5) = 'data:'
      THEN json_replace(p.payload, '$.uri', 'data:,')
    ELSE p.payload END
  ELSE p.payload END
''';

typedef ChatDatabaseSnapshotInfo = ({
  int schemaVersion,
  int conversationCount,
  int messageCount,
});

typedef InstalledChatDatabaseInfo = ({int schemaVersion, String? databaseId});

typedef _FindPage = ({
  List<MessageRow> messages,
  List<MessagePartRow> parts,
  List<GenerationRunRow> runs,
  Map<String, Map<String, UiSearchSurfaceText>> surfaces,
  ConversationFindPrefilter? prefilter,
});

/// What crash recovery is allowed to do with the installed database.
///
/// The distinction that matters is between damage and a version this build
/// simply does not know: a pre-migration copy may replace the former, but
/// replacing the latter would let an older build silently overwrite everything
/// a newer one wrote.
enum InstalledDatabaseDisposition {
  /// Opens cleanly at a schema this build knows. Any pre-migration copy beside
  /// it is redundant and may be deleted.
  usable,

  /// Opens, but at a schema this build does not know — in practice, a
  /// downgrade after a newer build migrated the database. Nothing may be
  /// deleted or overwritten: the copy is older than what is on disk, and the
  /// startup gate reports `database_schema_too_new` so the user updates
  /// instead.
  foreignSchema,

  /// A live connection still holds the database. Keep the entire family.
  busy,

  /// Missing, truncated, or failing `quick_check`. A pre-migration copy is the
  /// better state.
  unusable,
}

typedef ParsedChatImportBatch = ({
  Conversation conversation,
  List<ChatMessage> messages,
});

final class LinearMessageWindowSlot {
  const LinearMessageWindowSlot({
    required this.groupId,
    required this.revisionId,
    required this.versionCount,
    required this.logicalIndex,
  });

  final String groupId;
  final String revisionId;
  final int versionCount;
  final int logicalIndex;
}

final class LinearMessageWindow {
  const LinearMessageWindow({
    required this.slots,
    required this.totalSlotCount,
    required this.hasMoreBefore,
    required this.hasMoreAfter,
  });

  final List<LinearMessageWindowSlot> slots;
  final int totalSlotCount;
  final bool hasMoreBefore;
  final bool hasMoreAfter;
}

typedef PersistedChatMessage = ({
  Conversation conversation,
  ChatMessage message,
});

typedef DeletedMessagesResult = ({
  Conversation conversation,
  List<ChatMessage> messages,
  Map<String, String> anchorReplacements,
});

typedef GenerationBeginResult = ({
  Conversation conversation,
  ChatMessage? userMessage,
  ChatMessage assistantMessage,
  GenerationRun run,
});

const _mergeLinksReceipt = 'backupSessionLinkReceipt';

final class _MergeSessionConflict implements Exception {
  const _MergeSessionConflict(this.pairs);
  final Set<(String, String)> pairs;
}

class BackupMergeReport {
  const BackupMergeReport({
    required this.importedConversations,
    required this.deduplicatedConversations,
    required this.skippedConversations,
    required this.remappedConversationIds,
    this.importedConversationIds = const <String>[],
    this.mergedMessageIds = const {},
  });

  final int importedConversations;
  final int deduplicatedConversations;
  final int skippedConversations;
  final Map<String, String> remappedConversationIds;
  final Map<String, String> mergedMessageIds;

  /// Target conversation ids newly inserted by this merge (post-remap ids).
  final List<String> importedConversationIds;

  int get remappedConversations => remappedConversationIds.length;
}

class SandboxPathMigrationResult {
  const SandboxPathMigrationResult({
    required this.ran,
    required this.scannedMessages,
    required this.updatedMessages,
    required this.skippedParts,
  });

  final bool ran;
  final int scannedMessages;
  final int updatedMessages;
  final int skippedParts;
}

/// An archive cleanup can wait behind other writes. Match the same archive
/// and recheck the device's retention policy inside the delete transaction.
typedef ArchiveDeletion = ({
  int timestamp,
  List<String> childIds,
  void Function() checkBeforeCommit,
});

typedef SafeLaunchEntry = ({String id, String title, DateTime? updatedAt});

/// JsonUtf8Encoder closes its output after one value. The surrounding hash
/// also receives the array separators and is finalized after the last field.
final class _FingerprintFragmentSink implements Sink<List<int>> {
  const _FingerprintFragmentSink(this.hash);
  final ByteConversionSink hash;

  @override
  void add(List<int> data) => hash.add(data);

  @override
  void close() {}
}

class ChatDatabaseRepository {
  ChatDatabaseRepository(
    this._db, {
    File? databaseFile,
    ChatDatabaseObserver? observer,
  }) : _databaseFile = databaseFile?.absolute,
       _observer = observer ?? ChatDatabaseObserver.instance;

  final AppDatabase _db;
  bool get _readOnly => _db is TimelineReadDatabase;
  ChatDatabaseRepository? _navigationReader;

  ChatDatabaseRepository get timelineReader {
    final file = _databaseFile;
    if (file == null) return this;
    if (_closeFuture != null) throw StateError('database_closed');
    return _navigationReader ??= ChatDatabaseRepository(
      TimelineReadDatabase(file.path),
      observer: _observer,
    );
  }

  late final MediaRepository mediaRepository = MediaRepository(_db);
  late final UsageLedgerRepository usageLedger = UsageLedgerRepository(_db);
  late final compression = CompressionRepository(ExtensionEntityStore(_db));
  late final _timelineIndex = MessageTimelineIndex(_db);
  late final _contextIndex = ContextOperationIndex(_db);
  late final messageSearch = MessageSearchIndex(_db);
  late final favorites = MessageFavoritesRepository(_db);
  ({String id, String revision, List<ContextOperation> operations})?
  _contextOperationCache;
  final Zone _lifetimeZone = Zone.current;
  late final UiStateRepository genUiStates = UiStateRepository(
    _db,
    getMessage,
    lifetimeZone: _lifetimeZone,
  );
  late final _genUiSearch = UiSearchIndex(
    _db,
    readMessages: getMessagesByIds,
    transaction: (action) => _writeTransaction(action),
  );

  Future<void> rebuildGenUiSearchIndex() => _genUiSearch.rebuild();

  Future<void> _sealGenUiSearch(Iterable<String> ids) =>
      _genUiSearch.sealRevisions(ids);

  late final ComposerDraftStore composerDrafts = ComposerDraftStore(
    _db,
    writeTransaction: _writeTransaction,
  );

  Future<T> _writeTransaction<T>(Future<T> Function() action) =>
      genUiStates.transaction(action);

  // Drift starts SQLite transactions with BEGIN IMMEDIATE. Use a deferred
  // snapshot for related SELECTs so a WAL writer can keep its lock. A
  // savepoint also works inside a caller's existing transaction.
  Future<T> _readSnapshot<T>(Future<T> Function() read) =>
      _db.exclusively(() async {
        await _db.customStatement('SAVEPOINT kelivo_read_snapshot');
        try {
          return await read();
        } finally {
          await _db.customStatement('RELEASE kelivo_read_snapshot');
        }
      });

  final File? _databaseFile;

  /// Recovery lists must never materialize message bodies, previews or avatars.
  Future<List<SafeLaunchEntry>> safeLaunchEntries({
    required bool assistants,
    required int offset,
    required int limit,
  }) async {
    final sql = assistants
        ? '''SELECT id, CASE WHEN json_valid(payload) THEN
               substr(json_extract(payload, '\$.name'), 1, 160) END AS title,
               NULL AS updated_at FROM assistant_rows ORDER BY sort_order, id'''
        : '''SELECT id, substr(title, 1, 160) AS title, updated_at
             FROM conversation_rows WHERE (CASE WHEN json_valid(extras_json) THEN json_type(extras_json, '\$.subagent') END) IS NULL ORDER BY updated_at DESC, id''';
    final rows = await _db
        .customSelect(
          '$sql LIMIT ? OFFSET ?',
          variables: [Variable.withInt(limit), Variable.withInt(offset)],
        )
        .get();
    return [
      for (final row in rows)
        (
          id: row.read<String>('id'),
          title: row.readNullable<String>('title') ?? '',
          updatedAt: assistants
              ? null
              : _dateTimeFromSqlite(row.data['updated_at']),
        ),
    ];
  }

  File? get databaseFile => _databaseFile;
  final ChatDatabaseObserver _observer;

  static ChatDatabaseRepository open({
    File? file,
    ChatDatabaseObserver? observer,
  }) {
    final db = AppDatabase.open(file: file);
    return ChatDatabaseRepository(db, databaseFile: file, observer: observer);
  }

  Future<GenerationRun> createGenerationRun({
    required String id,
    required String conversationId,
    required String targetRevisionId,
    required DateTime createdAt,
  }) => GenerationRunCommands(_db).create(
    id: id,
    conversationId: conversationId,
    targetRevisionId: targetRevisionId,
    createdAt: createdAt,
  );

  Future<GenerationRun?> getGenerationRun(String id) =>
      GenerationRunCommands(_db).get(id);

  Future<GenerationRun> transitionGenerationRun({
    required String id,
    required GenerationRunState expectedState,
    required int expectedStateRevision,
    required GenerationRunState nextState,
    required DateTime updatedAt,
    String? errorCode,
  }) => _writeTransaction(() async {
    final run = await GenerationRunCommands(_db).transition(
      id: id,
      expectedState: expectedState,
      expectedStateRevision: expectedStateRevision,
      nextState: nextState,
      updatedAt: updatedAt,
      errorCode: errorCode,
    );
    await _sealGenUiSearch([run.targetRevisionId]);
    return run;
  });

  Future<GenerationRun> checkpointGenerationRun({
    required String id,
    required String targetRevisionId,
    required int checkpointSeq,
    required DateTime updatedAt,
  }) => GenerationRunCommands(_db).checkpoint(
    id: id,
    targetRevisionId: targetRevisionId,
    checkpointSeq: checkpointSeq,
    updatedAt: updatedAt,
  );

  Future<GenerationRun> finalizeGenerationRun({
    required ChatMessage message,
    required List<Map<String, dynamic>> toolEvents,
    required String generationRunId,
    required GenerationRunState expectedState,
    required int expectedStateRevision,
    required GenerationRunState terminalState,
    int? checkpointSeq,
    String? errorCode,
  }) {
    if (!terminalState.isTerminal) {
      throw ArgumentError.value(terminalState, 'terminalState');
    }
    return _observer.measure(
      ChatDatabaseOperation.commandFinalCheckpoint,
      () => _writeTransaction(() async {
        await _updateStreamingCheckpoint(
          message,
          toolEvents,
          generationRunId: checkpointSeq == null ? null : generationRunId,
          checkpointSeq: checkpointSeq,
        );
        final run = await GenerationRunCommands(_db).transition(
          id: generationRunId,
          expectedState: expectedState,
          expectedStateRevision: expectedStateRevision,
          nextState: terminalState,
          updatedAt: DateTime.now().toUtc(),
          errorCode: errorCode,
        );
        await _sealGenUiSearch([run.targetRevisionId]);
        return run;
      }),
    );
  }

  /// Strips a database written by a NEWER build down to the shape this build
  /// knows, so a forward-compatible backup can still be restored.
  ///
  /// Drops tables this build does not know, drops unknown columns from tables
  /// it does know, and stamps [AppDatabase.currentSchemaVersion]. Afterwards
  /// the ordinary validators see an exact current-schema database, which is
  /// what keeps them single-version.
  ///
  /// This only reconciles *structure*. It cannot detect a newer build changing
  /// what an existing column MEANS — that is what the manifest's
  /// `minimumReadableSchemaVersion` declaration is for. Callers must have
  /// established permission to proceed before calling this.
  ///
  /// Operates on a staged copy; the archive itself is never touched, so the
  /// data dropped here is still present if the same backup is later restored
  /// into a build that understands it.
  static Future<void> normalizeForwardCompatibleSnapshot(File file) async {
    final database = sqlite.sqlite3.open(file.absolute.path);
    try {
      // Foreign keys stay off for the rewrite: dropping an unknown table can
      // transiently orphan rows in another unknown table dropped later.
      database.execute('PRAGMA foreign_keys = OFF;');
      database.execute('BEGIN IMMEDIATE;');
      try {
        for (final sql in AttachmentLookupIndex.discardStatements) {
          database.execute(sql);
        }
        for (final sql in MessageTimelineIndex.discardStatements) {
          database.execute(sql);
        }
        for (final sql in ContextOperationIndex.discardStatements) {
          database.execute(sql);
        }
        for (final sql in MessageSearchIndex.discardStatements) {
          database.execute(sql);
        }
        // A newer index's WHERE clause may depend on a column we must drop.
        database.execute(
          'DROP INDEX IF EXISTS idx_timeline_generation_target;',
        );
        GenUiDerivedSchema.discard(database);
        final presentTables = database
            .select("SELECT name FROM sqlite_master WHERE type = 'table';")
            .map((row) => row['name'])
            .whereType<String>()
            .where((name) => !name.startsWith('sqlite_'))
            .toList(growable: false);

        for (final table in presentTables) {
          if (!currentSchemaColumns.containsKey(table)) {
            database.execute('DROP TABLE IF EXISTS "$table";');
          }
        }

        for (final entry in currentSchemaColumns.entries) {
          if (!presentTables.contains(entry.key)) continue;
          final known = entry.value.toSet();
          final actual = database
              .select('PRAGMA table_info("${entry.key}");')
              .map((row) => row['name'])
              .whereType<String>()
              .toList(growable: false);
          for (final column in actual) {
            if (known.contains(column)) continue;
            // Any index over the column has to go first; SQLite refuses to
            // drop an indexed column.
            final indexes = database
                .select('PRAGMA index_list("${entry.key}");')
                .map((row) => row['name'])
                .whereType<String>()
                .toList(growable: false);
            for (final index in indexes) {
              if (index.startsWith('sqlite_autoindex_')) continue;
              final covers = database
                  .select('PRAGMA index_info("$index");')
                  .map((row) => row['name'])
                  .whereType<String>()
                  .contains(column);
              if (covers) database.execute('DROP INDEX IF EXISTS "$index";');
            }
            database.execute(
              'ALTER TABLE "${entry.key}" DROP COLUMN "$column";',
            );
          }
        }

        // This wraps the same raw connection without opening/migrating a new
        // database. All generated DDL and backfill stay inside this raw BEGIN.
        final schemaDatabase = AppDatabase(
          NativeDatabase.opened(
            database,
            enableMigrations: false,
            closeUnderlyingOnClose: false,
          ),
        );
        try {
          await Migrator(
            schemaDatabase,
          ).create(schemaDatabase.idxTimelineGenerationTarget);
          await GenUiDerivedSchema.rebuild(schemaDatabase);
        } finally {
          await schemaDatabase.close();
        }
        _validateRawSchema(database);
        if (database.select('PRAGMA foreign_key_check;').isNotEmpty) {
          throw StateError('database_forward_compat_foreign_keys');
        }
        // Version and all derived objects commit together. A failed rebuild
        // leaves the staged snapshot at its original version and structure.
        database.userVersion = AppDatabase.currentSchemaVersion;
        database.execute('COMMIT;');
      } catch (_) {
        database.execute('ROLLBACK;');
        rethrow;
      }
      database.execute('PRAGMA foreign_keys = ON;');
    } on sqlite.SqliteException {
      throw StateError('database_forward_compat_failed');
    } finally {
      database.close();
    }
    await normalizeSnapshotJournal(file);
  }

  /// Suffix of the copy kept while an installed database is being upgraded.
  ///
  /// The version is part of the name so a sweep can recognise leftovers from a
  /// crash without opening them.
  static const premigrationBackupPrefix = '.premigrate-v';

  static final _premigrationBackupName = RegExp(
    '^${RegExp.escape(AppDatabase.databaseFileName + premigrationBackupPrefix)}'
    r'[0-9]+$',
  );

  static bool isPremigrationBackup(String name) =>
      _premigrationBackupName.hasMatch(name);

  /// Brings the installed database at [file] up to the current schema.
  ///
  /// A file already at [AppDatabase.currentSchemaVersion] is validated and left
  /// untouched — this is the every-launch path and performs no writes. A file
  /// at an older published schema is copied aside, upgraded through
  /// the versioned migrations, and validated before commit. A failed
  /// transaction rolls back in place. The safety copy stays on disk until
  /// the live database is verified and flushed. An unsupported version throws
  /// `StateError('database_schema_version')`.
  static Future<DatabaseUpgradeOutcome> migrateInstalledDatabase(
    File file, {
    RestoreDurability? durability,
    DatabaseUpgradeStageSink? onUpgradeStage,
  }) async {
    final int schemaVersion;
    try {
      schemaVersion = SchemaMigrations.readSchemaVersion(file);
    } on sqlite.SqliteException catch (error) {
      if (_isSqliteBusy(error)) throw StateError('database_upgrade_busy');
      if (InsufficientStorageSpace.causedBy(error)) rethrow;
      throw StateError('database_corrupt');
    }

    if (schemaVersion == AppDatabase.currentSchemaVersion) {
      final database = sqlite.sqlite3.open(
        file.absolute.path,
        mode: sqlite.OpenMode.readOnly,
      );
      try {
        // Deliberately validated only at the current schema; see
        // _validateRawStructure.
        _validateRawStructure(database);
      } on sqlite.SqliteException catch (error) {
        if (InsufficientStorageSpace.causedBy(error)) rethrow;
        throw StateError('database_corrupt');
      } finally {
        database.close();
      }
      // A reset or snapshot restore can install a current database after an
      // interrupted upgrade. Its unpublished copy no longer has a consumer.
      if (await _upgradeScratch(file).exists()) {
        onUpgradeStage?.report(DatabaseUpgradeStage.checking);
        try {
          await runDatabaseUpgradeIo(
            file,
            _discardInterruptedCopy,
            durability: durability ?? RestorePlatformDurability(),
          );
        } on sqlite.SqliteException catch (error) {
          // Housekeeping may wait for another connection on a usable database.
          if (!_isSqliteBusy(error)) rethrow;
        }
      }
      return (
        fromVersion: schemaVersion,
        toVersion: schemaVersion,
        upgraded: false,
      );
    }

    if (!SchemaMigrations.needsUpgrade(schemaVersion)) {
      throw StateError('database_schema_version');
    }

    onUpgradeStage?.report(DatabaseUpgradeStage.backingUp);
    final io = durability ?? RestorePlatformDurability();
    try {
      if (await _upgradeScratch(file).exists()) {
        await runDatabaseUpgradeIo(
          file,
          _discardInterruptedCopy,
          durability: io,
        );
      }
      await InsufficientStorageSpace.require(
        64 * 1024 * 1024 + await SchemaMigrations.additionalUpgradeBytes(file),
      );
      await runDatabaseUpgradeIo(
        (file: file, version: schemaVersion),
        _upgradeWithBackup,
        durability: io,
        onStage: onUpgradeStage,
      );
    } on sqlite.SqliteException catch (error) {
      if (_isSqliteBusy(error)) throw StateError('database_upgrade_busy');
      if (InsufficientStorageSpace.causedBy(error)) rethrow;
      throw StateError('database_corrupt');
    }
    return (
      fromVersion: schemaVersion,
      toVersion: AppDatabase.currentSchemaVersion,
      upgraded: true,
    );
  }

  static File _upgradeScratch(File file) =>
      File('${file.absolute.path}.upgrade-copy.tmp');

  static Future<void> _discardInterruptedCopy(
    File file,
    RestoreDurability durability,
    DatabaseUpgradeStageSink? _,
  ) async {
    final database = sqlite.sqlite3.open(
      file.path,
      mode: sqlite.OpenMode.readWrite,
    );
    try {
      _lockForUpgrade(database);
      await _deleteDatabaseFamily(_upgradeScratch(file));
      await durability.syncDirectory(file.absolute.parent, fullBarrier: true);
    } finally {
      database.close();
    }
  }

  static Future<void> _upgradeWithBackup(
    ({File file, int version}) source,
    RestoreDurability durability,
    DatabaseUpgradeStageSink? onUpgradeStage,
  ) async {
    final (:file, :version) = source;
    final parent = file.absolute.parent;
    final backup = File(
      '${file.absolute.path}$premigrationBackupPrefix$version',
    );

    final database = sqlite.sqlite3.open(
      file.absolute.path,
      mode: sqlite.OpenMode.readWrite,
    );
    var rolledBack = false;
    try {
      _lockForUpgrade(database);
      if (database.userVersion != version) {
        throw StateError('database_schema_version');
      }
      if (!_checkpointComplete(database)) {
        throw StateError('database_upgrade_busy');
      }

      if (await backup.exists()) {
        throw StateError('database_premigration_pending');
      }
      // Closing an ordinary file descriptor for the live file releases
      // SQLite's POSIX locks. Read through SQLite's own handle on every OS.
      final scratch = _upgradeScratch(file);
      await scratch.create(exclusive: true);
      await durability.restrictFile(scratch);
      final copy = sqlite.sqlite3.open(scratch.path);
      try {
        // A fresh, private destination has no competing writer. A second
        // emission from this single-step copy means SQLite had to retry.
        var attempted = false;
        await for (final _ in database.backup(copy, nPage: -1)) {
          if (attempted) throw StateError('database_upgrade_busy');
          attempted = true;
        }
        if (copy.userVersion != version || !_checkpointComplete(copy)) {
          throw StateError('database_upgrade_backup_failed');
        }
      } finally {
        copy.close();
      }
      await durability.syncFile(scratch, fullBarrier: true);
      await durability.renameAndSync(source: scratch, targetPath: backup.path);
      await durability.syncDirectory(parent, fullBarrier: true);

      onUpgradeStage?.call(DatabaseUpgradeStage.updating);
      final migration = AppDatabase.lockedUpgrade(
        database,
        validate: () {
          onUpgradeStage?.call(DatabaseUpgradeStage.checking);
          _validateRawStructure(database);
        },
      );
      try {
        // The DDL, version and validation share one SQLite transaction.
        await migration.customSelect('SELECT 1').getSingle();
      } catch (error) {
        onUpgradeStage?.call(DatabaseUpgradeStage.checking);
        if (InsufficientStorageSpace.causedBy(error)) rethrow;
        if (error is sqlite.SqliteException && _isSqliteBusy(error)) rethrow;
        // SQLite has rolled back in place. Keep the safety copy on disk if
        // the original cannot be verified, so the next launch can recover.
        if (!database.autocommit ||
            database.userVersion != version ||
            database.select('PRAGMA quick_check').singleOrNull?.values.single !=
                'ok') {
          throw StateError('database_rollback_failed');
        }
        rolledBack = true;
      } finally {
        await migration.close();
      }

      if (!_checkpointComplete(database)) {
        throw StateError('database_upgrade_busy');
      }
    } finally {
      database.close();
    }
    await durability.syncFile(file, fullBarrier: true);
    await backup.delete();
    await durability.syncDirectory(parent, fullBarrier: true);
    if (rolledBack) throw StateError('database_migration_failed:$version');
  }

  static void _lockForUpgrade(sqlite.Database database) {
    // EXCLUSIVE locking mode keeps the file lock after COMMIT, including in
    // rollback-journal mode where wal_checkpoint cannot detect a writer.
    database.select('PRAGMA locking_mode=EXCLUSIVE');
    database.execute('BEGIN EXCLUSIVE');
    database.execute('COMMIT');
  }

  static bool _checkpointComplete(sqlite.Database database) {
    // A blocked checkpoint returns a row, even when committed changes are
    // still only in the WAL. A backup of the main file would lose those rows.
    final checkpoint = database
        .select('PRAGMA wal_checkpoint(TRUNCATE);')
        .single;
    return checkpoint['busy'] == 0 &&
        checkpoint['log'] == checkpoint['checkpointed'];
  }

  static bool _isSqliteBusy(sqlite.SqliteException error) =>
      error.resultCode == sqlite.SqlError.SQLITE_BUSY ||
      error.resultCode == sqlite.SqlError.SQLITE_LOCKED;

  static InstalledChatDatabaseInfo inspectInstalledDatabase(
    File file, {
    bool validateContents = false,
  }) {
    final database = sqlite.sqlite3.open(
      file.absolute.path,
      mode: sqlite.OpenMode.readOnly,
    );
    try {
      final schemaVersion = database.userVersion;
      if (schemaVersion > AppDatabase.currentSchemaVersion) {
        throw StateError('database_schema_too_new');
      }
      if (validateContents) {
        _validateRawSnapshot(database);
      } else {
        _validateRawStructure(database);
      }
      if (schemaVersion != AppDatabase.currentSchemaVersion) {
        throw StateError('database_schema_version');
      }
      final identityRows = database.select(
        'SELECT value FROM chat_storage_meta_rows WHERE key = ?;',
        [ChatStorageMetaKeys.databaseIdentity],
      );
      if (identityRows.length > 1) {
        throw StateError('database_identity_duplicate');
      }
      final databaseId = identityRows.isEmpty
          ? null
          : identityRows.single['value'] as String?;
      if (databaseId != null && !_isUuid(databaseId)) {
        throw StateError('database_identity_invalid');
      }
      return (schemaVersion: schemaVersion, databaseId: databaseId);
    } on sqlite.SqliteException {
      throw StateError('database_corrupt');
    } finally {
      database.close();
    }
  }

  static InstalledChatDatabaseInfo inspectUncleanInstalledDatabase(File file) {
    final database = sqlite.sqlite3.open(
      file.absolute.path,
      mode: sqlite.OpenMode.readOnly,
    );
    try {
      final quickCheckRows = database.select('PRAGMA quick_check;');
      if (quickCheckRows.length != 1 ||
          quickCheckRows.single.values.single != 'ok') {
        throw StateError('quick_check');
      }
      if (database.select('PRAGMA foreign_key_check;').isNotEmpty) {
        throw StateError('foreign_key_check');
      }
      _validateRawStructure(database);
      if (database.userVersion != AppDatabase.currentSchemaVersion) {
        throw StateError('database_schema_version');
      }
      final identityRows = database.select(
        'SELECT value FROM chat_storage_meta_rows WHERE key = ?;',
        [ChatStorageMetaKeys.databaseIdentity],
      );
      if (identityRows.length > 1) {
        throw StateError('database_identity_duplicate');
      }
      final databaseId = identityRows.isEmpty
          ? null
          : identityRows.single['value'] as String?;
      if (databaseId != null && !_isUuid(databaseId)) {
        throw StateError('database_identity_invalid');
      }
      return (schemaVersion: database.userVersion, databaseId: databaseId);
    } on sqlite.SqliteException {
      throw StateError('database_corrupt');
    } finally {
      database.close();
    }
  }

  static void assignInstalledDatabaseIdentity(File file, String databaseId) {
    if (!_isUuid(databaseId)) throw StateError('database_identity_invalid');
    final database = sqlite.sqlite3.open(file.absolute.path);
    try {
      database.execute('PRAGMA foreign_keys = ON;');
      database.execute('PRAGMA synchronous = FULL;');
      _validateRawStructure(database);
      if (database.userVersion != AppDatabase.currentSchemaVersion) {
        throw StateError('database_schema_version');
      }
      final existing = database.select(
        'SELECT value FROM chat_storage_meta_rows WHERE key = ?;',
        [ChatStorageMetaKeys.databaseIdentity],
      );
      if (existing.isNotEmpty && existing.single['value'] != databaseId) {
        throw StateError('database_identity_mismatch');
      }
      database.execute(
        'INSERT OR IGNORE INTO chat_storage_meta_rows (key, value) VALUES (?, ?);',
        [ChatStorageMetaKeys.databaseIdentity, databaseId],
      );
      database.execute('PRAGMA wal_checkpoint(TRUNCATE);');
    } on sqlite.SqliteException {
      throw StateError('database_corrupt');
    } finally {
      database.close();
    }
  }

  static bool _isUuid(String value) => RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    caseSensitive: false,
  ).hasMatch(value);

  static Future<ChatDatabaseSnapshotInfo> createConsistentSnapshot({
    required File sourceFile,
    required File destinationFile,
    void Function(int handleAddress)? registerSourceHandle,
    Future<void> Function()? waitForSourceCloseAck,
  }) async {
    final sourcePath = sourceFile.absolute.path;
    final destinationPath = destinationFile.absolute.path;
    if (sourcePath == destinationPath) {
      throw ArgumentError.value(
        destinationFile.path,
        'destinationFile',
        'must differ from sourceFile',
      );
    }
    if (!await sourceFile.exists()) {
      throw FileSystemException('Source database does not exist', sourcePath);
    }

    await destinationFile.parent.create(recursive: true);
    await _deleteDatabaseFamily(destinationFile);

    try {
      final source = sqlite.sqlite3.open(sourcePath);
      try {
        source.execute('PRAGMA busy_timeout = 30000;');
        registerSourceHandle?.call(source.handle.address);
        // VACUUM INTO does not write the source. query_only is omitted because
        // SQLite rejects VACUUM INTO while query_only is ON.
        // Parent timeout/cancel calls sqlite3_interrupt on [source.handle]
        // before isolate.kill so a stuck step can return and release WAL.
        source.execute('VACUUM INTO ?', [destinationPath]);
      } finally {
        if (waitForSourceCloseAck != null) {
          await waitForSourceCloseAck();
        }
        source.close();
      }

      final snapshot = sqlite.sqlite3.open(destinationPath);
      try {
        final info = _validateRawSnapshot(snapshot);
        GenUiDerivedSchema.rebuildExportIndex(snapshot);
        return info;
      } finally {
        snapshot.close();
      }
    } catch (_) {
      await _deleteDatabaseFamily(destinationFile);
      rethrow;
    }
  }

  /// Prepares a snapshot for restore, bringing its schema to this build's.
  ///
  /// An older published schema is migrated forward. A NEWER schema is only
  /// accepted when [allowForwardCompatible] is set — the caller establishes
  /// that from the backup manifest's compatibility declaration, or from the
  /// user's explicit consent — and is then stripped down to what this build
  /// knows. See [normalizeForwardCompatibleSnapshot].
  static Future<ChatDatabaseSnapshotInfo> prepareSnapshotForRestore(
    File snapshotFile, {
    bool allowForwardCompatible = false,
  }) async {
    if (!await snapshotFile.exists()) {
      throw FileSystemException(
        'Snapshot database does not exist',
        snapshotFile.path,
      );
    }

    // A snapshot authored by an older build carries an older schema; bring it
    // forward before validating, because the validators only ever describe the
    // current schema. Migrating first is also what keeps the DELETE-mode
    // contract below intact: the upgrade may leave a WAL sidecar, and the tail
    // of this method checkpoints, switches to DELETE and deletes sidecars.
    final snapshotSchemaVersion = SchemaMigrations.readSchemaVersion(
      snapshotFile,
      // A retained family can carry a hot rollback journal. Let SQLite replay
      // it on this disposable copy before the first schema check.
      writable: true,
    );
    if (SchemaMigrations.needsUpgrade(snapshotSchemaVersion)) {
      await SchemaMigrations.upgradeFileInPlace(snapshotFile);
    } else if (snapshotSchemaVersion > AppDatabase.currentSchemaVersion) {
      if (!allowForwardCompatible) {
        throw StateError('database_schema_too_new');
      }
      await normalizeForwardCompatibleSnapshot(snapshotFile);
    } else if (snapshotSchemaVersion != AppDatabase.currentSchemaVersion) {
      throw StateError('database_schema_version');
    }

    final database = sqlite.sqlite3.open(snapshotFile.absolute.path);
    late final ChatDatabaseSnapshotInfo initialInfo;
    try {
      // This is a disposable copy. Check its shape and counts before editing;
      // inspectPreparedSnapshot fully checks the reopened result before use.
      initialInfo = _readSnapshotInfo(database);
      // Now a post-condition: the migration above guarantees it.
      if (initialInfo.schemaVersion != AppDatabase.currentSchemaVersion) {
        throw StateError('database_schema_version');
      }
      database.execute('BEGIN IMMEDIATE;');
      try {
        for (final sql in AttachmentLookupIndex.discardStatements) {
          database.execute(sql);
        }
        for (final sql in MessageTimelineIndex.discardStatements) {
          database.execute(sql);
        }
        for (final sql in ContextOperationIndex.discardStatements) {
          database.execute(sql);
        }
        for (final sql in MessageSearchIndex.discardStatements) {
          database.execute(sql);
        }
        database.execute(
          // Terminating an abandoned stream is a real state change; stamp
          // updated_at in the same statement so LWW/sync consumers see the
          // termination instead of the stale pre-crash value. Merge
          // fingerprints are unaffected: they exclude updated_at and
          // normalize is_streaming.
          'UPDATE message_rows SET is_streaming = 0, updated_at = ? '
          'WHERE is_streaming != 0;',
          [DateTime.now().toUtc().microsecondsSinceEpoch],
        );
        database.execute(
          'DELETE FROM chat_storage_meta_rows WHERE key IN (?, ?);',
          [
            ChatStorageMetaKeys.activeStreamingIds,
            GenUiDerivedSchema.searchBackfillKey,
          ],
        );
        database.execute(
          'INSERT OR REPLACE INTO chat_storage_meta_rows (key, value) '
          'VALUES (?, ?);',
          [ChatStorageMetaKeys.hiveMigrationComplete, 'true'],
        );
        database.execute('COMMIT;');
      } catch (_) {
        database.execute('ROLLBACK;');
        rethrow;
      }
      database.execute('PRAGMA wal_checkpoint(TRUNCATE);');
      database.select('PRAGMA journal_mode = DELETE;');
    } finally {
      database.close();
    }

    await _deleteDatabaseSidecars(snapshotFile);
    final reopenedInfo = await inspectPreparedSnapshot(snapshotFile);
    if (reopenedInfo != initialInfo) {
      throw StateError('snapshot_reopen_mismatch');
    }
    return initialInfo;
  }

  static Future<ChatDatabaseSnapshotInfo> inspectPreparedSnapshot(
    File snapshotFile,
  ) async {
    if (await FileSystemEntity.type(snapshotFile.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FileSystemException(
        'Snapshot database is not a regular file',
        snapshotFile.path,
      );
    }
    await _requireNoDatabaseSidecars(snapshotFile);

    final database = sqlite.sqlite3.open(
      snapshotFile.absolute.path,
      mode: sqlite.OpenMode.readOnly,
    );
    var inspectionCompleted = false;
    try {
      final info = _validateRawSnapshot(database);
      if (info.schemaVersion != AppDatabase.currentSchemaVersion) {
        throw StateError('database_schema_version');
      }
      final streamingRows = database.select(
        'SELECT COUNT(*) AS count FROM message_rows WHERE is_streaming != 0;',
      );
      if (streamingRows.single['count'] != 0) {
        throw StateError('database_streaming_messages');
      }
      final activeStreamingRows = database.select(
        'SELECT value FROM chat_storage_meta_rows WHERE key = ?;',
        [ChatStorageMetaKeys.activeStreamingIds],
      );
      if (activeStreamingRows.isNotEmpty) {
        throw StateError('database_active_streaming_ids');
      }
      final migrationRows = database.select(
        'SELECT value FROM chat_storage_meta_rows WHERE key = ?;',
        [ChatStorageMetaKeys.hiveMigrationComplete],
      );
      if (migrationRows.length != 1 ||
          migrationRows.single['value'] != 'true') {
        throw StateError('database_migration_receipt');
      }
      inspectionCompleted = true;
      return info;
    } finally {
      database.close();
      if (inspectionCompleted) {
        await _requireNoDatabaseSidecars(snapshotFile);
      }
    }
  }

  static Future<void> _requireNoDatabaseSidecars(File databaseFile) async {
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final sidecar = File('${databaseFile.path}$suffix');
      if (await FileSystemEntity.type(sidecar.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw StateError('database_sidecar:$suffix');
      }
    }
  }

  static ChatDatabaseSnapshotInfo _validateRawSnapshot(
    sqlite.Database database,
  ) {
    final integrityRows = database.select('PRAGMA integrity_check;');
    if (integrityRows.length != 1 ||
        integrityRows.single.values.single != 'ok') {
      throw StateError('integrity_check');
    }
    if (database.select('PRAGMA foreign_key_check;').isNotEmpty) {
      throw StateError('foreign_key_check');
    }

    final info = _readSnapshotInfo(database);
    MediaRepository.validateSnapshotPaths(database);
    return info;
  }

  static ChatDatabaseSnapshotInfo _readSnapshotInfo(sqlite.Database database) {
    _validateRawStructure(database);

    return (
      schemaVersion: database.userVersion,
      conversationCount: _rawTableCount(database, 'conversation_rows'),
      messageCount: _rawTableCount(database, 'message_rows'),
    );
  }

  /// Validates that [database] matches the CURRENT schema exactly.
  ///
  /// It never validates a historical schema: callers must upgrade to
  /// [AppDatabase.currentSchemaVersion] first (see [SchemaMigrations]). Keeping
  /// this rule is what lets future migrations ship without version-aware
  /// validators.
  static void _validateRawStructure(sqlite.Database database) {
    if (database.userVersion != AppDatabase.currentSchemaVersion) {
      throw StateError('database_schema_version');
    }

    const requiredTables = {
      'conversation_rows',
      'conversation_mcp_server_rows',
      'message_rows',
      'chat_storage_meta_rows',
      'message_part_rows',
      'generation_run_rows',
      'provider_artifact_rows',
      'asset_rows',
      'message_asset_rows',
      'asset_gc_rows',
      'gc_audit_rows',
      'asset_reference_dirty_rows',
      'assistant_rows',
      'provider_rows',
      'provider_group_rows',
      'mcp_server_rows',
      'world_book_rows',
      'assistant_memory_rows',
      'quick_phrase_rows',
      'search_service_rows',
      'tts_service_rows',
      'instruction_injection_rows',
      'assistant_tag_rows',
      'preference_rows',
      'memory_entry_rows',
      'user_profile_field_rows',
      'message_prompt_rows',
      'tombstone_rows',
      'extension_entity_rows',
      'gen_ui_surface_state_rows',
      'gen_ui_surface_search',
    };
    final tableRows = database.select(
      "SELECT name FROM sqlite_master WHERE type = 'table';",
    );
    final tables = tableRows
        .map((row) => row['name'])
        .whereType<String>()
        .toSet();
    if (tables.intersection(const {
      'message_slot_rows',
      'message_revision_rows',
      'conversation_branch_rows',
      'conversation_state_rows',
    }).isNotEmpty) {
      throw StateError('retired_tables');
    }
    if (!tables.containsAll(requiredTables)) {
      throw StateError('required_tables');
    }
    _validateRawSchema(database);
  }

  /// Every table this build knows, with its exact column order.
  ///
  /// This is the authoritative shape of [AppDatabase.currentSchemaVersion]:
  /// [_validateRawSchema] asserts a database matches it exactly, and
  /// [normalizeForwardCompatibleSnapshot] strips a newer database down to it.
  /// Keep it in step with the table DSL — see SchemaMigrations for the
  /// checklist that a schema bump has to follow.
  static const currentSchemaColumns = <String, List<String>>{
    'conversation_rows': [
      'id',
      'title',
      'created_at',
      'updated_at',
      'is_pinned',
      'assistant_id',
      'truncate_index',
      'version_selections_json',
      'summary',
      'last_summarized_message_count',
      'chat_suggestions_json',
      'injected_memory_hash',
      'last_memory_extracted_order',
      'chat_model_provider',
      'chat_model_id',
      'extras_json',
    ],
    'conversation_mcp_server_rows': ['conversation_id', 'server_id', 'ordinal'],
    'message_rows': [
      'id',
      'conversation_id',
      'role',
      'timestamp',
      'model_id',
      'provider_id',
      'total_tokens',
      'is_streaming',
      'reasoning_start_at',
      'reasoning_finished_at',
      'translation',
      'reasoning_segments_json',
      'group_id',
      'version',
      'prompt_tokens',
      'completion_tokens',
      'cached_tokens',
      'duration_ms',
      'message_order',
      'updated_at',
      'sender_id',
      'extras_json',
    ],
    'chat_storage_meta_rows': ['key', 'value'],
    'message_part_rows': [
      'part_id',
      'conversation_id',
      'revision_id',
      'ordinal',
      'kind',
      'payload',
      'created_at',
      'updated_at',
    ],
    'generation_run_rows': [
      'id',
      'conversation_id',
      'target_revision_id',
      'state',
      'state_revision',
      'checkpoint_seq',
      'error_code',
      'created_at',
      'updated_at',
      'terminal_at',
    ],
    'provider_artifact_rows': [
      'conversation_id',
      'revision_id',
      'kind',
      'payload',
      'created_at',
      'updated_at',
    ],
    'asset_rows': [
      'id',
      'content_hash',
      'path',
      'byte_size',
      'width',
      'height',
      'thumbnail_path',
      'created_at',
      'last_referenced_at',
      'extras_json',
    ],
    'message_asset_rows': [
      'conversation_id',
      'revision_id',
      'asset_id',
      'kind',
    ],
    'asset_gc_rows': ['asset_id', 'not_before', 'attempts', 'generation'],
    'gc_audit_rows': ['id', 'kind', 'entity_id', 'completed_at'],
    'asset_reference_dirty_rows': ['revision_id'],
    'assistant_rows': ['id', 'sort_order', 'payload', 'updated_at'],
    'provider_rows': ['provider_key', 'sort_order', 'payload', 'updated_at'],
    'provider_group_rows': ['id', 'sort_order', 'payload', 'updated_at'],
    'mcp_server_rows': ['id', 'sort_order', 'payload', 'updated_at'],
    'world_book_rows': ['id', 'sort_order', 'payload', 'updated_at'],
    'assistant_memory_rows': [
      'id',
      'sort_order',
      'assistant_id',
      'payload',
      'updated_at',
    ],
    'quick_phrase_rows': ['id', 'sort_order', 'payload', 'updated_at'],
    'search_service_rows': ['id', 'sort_order', 'payload', 'updated_at'],
    'tts_service_rows': ['id', 'sort_order', 'payload', 'updated_at'],
    'instruction_injection_rows': ['id', 'sort_order', 'payload', 'updated_at'],
    'assistant_tag_rows': ['id', 'sort_order', 'payload', 'updated_at'],
    'preference_rows': ['key', 'value', 'updated_at'],
    'memory_entry_rows': [
      'id',
      'sort_order',
      'scope',
      'assistant_id',
      'type',
      'status',
      'content',
      'content_normalized',
      'entry_created_at',
      'entry_updated_at',
      'payload',
      'updated_at',
    ],
    'user_profile_field_rows': ['id', 'sort_order', 'payload', 'updated_at'],
    'message_prompt_rows': [
      'revision_id',
      'conversation_id',
      'payload',
      'carries_memory_snapshot',
      'created_at',
    ],
    'tombstone_rows': ['scope', 'entity_id', 'deleted_at', 'payload'],
    'extension_entity_rows': [
      'kind',
      'id',
      'sort_order',
      'owner_id',
      'payload',
      'updated_at',
    ],
    'generation_topic_rows': [
      'id',
      'title',
      'title_source',
      'created_at',
      'updated_at',
    ],
    'generation_batch_rows': [
      'id',
      'topic_id',
      'provider_id',
      'model_id',
      'mode',
      'prompt',
      'negative_prompt',
      'params_json',
      'references_json',
      'status',
      'error_json',
      'source',
      'parent_item_id',
      'conversation_id',
      'message_id',
      'created_at',
      'started_at',
      'finished_at',
    ],
    'generation_item_rows': [
      'id',
      'batch_id',
      'ordinal',
      'mode',
      'path',
      'thumbnail_path',
      'width',
      'height',
      'duration_ms',
      'mime',
      'byte_size',
      'revised_prompt',
      'favorite',
      'status',
      'created_at',
    ],
    'gen_ui_surface_state_rows': [
      'revision_id',
      'surface_key',
      'source_hash',
      'state_version',
      'state_json',
      'search_text',
      'updated_at',
    ],
    'usage_event_rows': [
      'id',
      'timestamp',
      'local_day',
      'purpose',
      'provider_id',
      'model_id',
      'assistant_id',
      'conversation_id',
      'message_id',
      'input_tokens',
      'output_tokens',
      'cache_read_tokens',
      'cache_write_tokens',
      'reasoning_tokens',
      'estimated',
      'status',
      'duration_ms',
      'ttft_ms',
      'cost_micros',
      'currency',
      'source',
      'media_request_id',
      'media_usage_json',
    ],
    'usage_day_rows': [
      'local_day',
      'provider_id',
      'model_id',
      'purpose',
      'assistant_id',
      'currency',
      'requests',
      'estimated_requests',
      'input_tokens',
      'output_tokens',
      'cache_read_tokens',
      'cache_write_tokens',
      'reasoning_tokens',
      'cost_micros',
      'speed_tokens',
      'speed_ms',
      'image_count',
      'video_count',
      'video_seconds',
    ],
  };

  static void _validateRawSchema(sqlite.Database database) {
    const expectedColumns = currentSchemaColumns;
    for (final entry in expectedColumns.entries) {
      final tableInfo = database.select('PRAGMA table_info(${entry.key});');
      final actual = tableInfo
          .map((row) => row['name'])
          .whereType<String>()
          .toList(growable: false);
      if (!_sameOrderedStrings(actual, entry.value)) {
        throw StateError('table_schema:${entry.key}');
      }
    }

    const expectedPrimaryKeys = <String, List<String>>{
      'asset_rows': ['id'],
      'message_asset_rows': ['revision_id', 'asset_id', 'kind'],
      'asset_gc_rows': ['asset_id'],
      'gc_audit_rows': ['id'],
      'asset_reference_dirty_rows': ['revision_id'],
      'assistant_rows': ['id'],
      'provider_rows': ['provider_key'],
      'provider_group_rows': ['id'],
      'mcp_server_rows': ['id'],
      'world_book_rows': ['id'],
      'assistant_memory_rows': ['id'],
      'quick_phrase_rows': ['id'],
      'search_service_rows': ['id'],
      'tts_service_rows': ['id'],
      'instruction_injection_rows': ['id'],
      'assistant_tag_rows': ['id'],
      'preference_rows': ['key'],
      'memory_entry_rows': ['id'],
      'user_profile_field_rows': ['id'],
      'message_prompt_rows': ['revision_id'],
      'tombstone_rows': ['scope', 'entity_id'],
      'extension_entity_rows': ['kind', 'id'],
      'gen_ui_surface_state_rows': ['revision_id', 'surface_key'],
    };
    const sortOrderTables = {
      'assistant_rows',
      'provider_rows',
      'provider_group_rows',
      'mcp_server_rows',
      'world_book_rows',
      'assistant_memory_rows',
      'quick_phrase_rows',
      'search_service_rows',
      'tts_service_rows',
      'instruction_injection_rows',
      'assistant_tag_rows',
      'memory_entry_rows',
      'user_profile_field_rows',
      'extension_entity_rows',
    };
    for (final entry in expectedPrimaryKeys.entries) {
      final primaryRows =
          database
              .select('PRAGMA table_info(${entry.key});')
              .where((row) => (row['pk'] as int? ?? 0) > 0)
              .toList()
            ..sort(
              (left, right) =>
                  (left['pk'] as int).compareTo(right['pk'] as int),
            );
      final actual = primaryRows
          .map((row) => row['name'])
          .whereType<String>()
          .toList(growable: false);
      if (!_sameOrderedStrings(actual, entry.value)) {
        throw StateError('primary_key_schema:${entry.key}');
      }
      if (sortOrderTables.contains(entry.key)) {
        final schemaRow = database.select(
          "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?;",
          [entry.key],
        ).single;
        final normalizedSql = (schemaRow['sql'] as String? ?? '')
            .replaceAll(RegExp(r'[\s"]'), '')
            .toLowerCase();
        if (!normalizedSql.contains('check(sort_order>=0)')) {
          throw StateError('check_schema:${entry.key}');
        }
      }
    }

    const memoryIndexName = 'idx_assistant_memories_assistant';
    final memoryIndexRows = database.select(
      'PRAGMA index_list(assistant_memory_rows);',
    );
    final memoryIndex = memoryIndexRows.where(
      (row) => row['name'] == memoryIndexName,
    );
    if (memoryIndex.length != 1 || memoryIndex.single['unique'] != 0) {
      throw StateError('index_schema:$memoryIndexName');
    }
    final memoryIndexColumns = database
        .select('PRAGMA index_info($memoryIndexName);')
        .map((row) => row['name'])
        .whereType<String>()
        .toList(growable: false);
    if (!_sameOrderedStrings(memoryIndexColumns, const [
      'assistant_id',
      'id',
    ])) {
      throw StateError('index_schema:$memoryIndexName');
    }

    void requireIndex({
      required String table,
      required String name,
      required List<String> columns,
    }) {
      final indexRows = database.select('PRAGMA index_list($table);');
      final index = indexRows.where((row) => row['name'] == name);
      if (index.length != 1 || index.single['unique'] != 0) {
        throw StateError('index_schema:$name');
      }
      final actual = database
          .select('PRAGMA index_info($name);')
          .map((row) => row['name'])
          .whereType<String>()
          .toList(growable: false);
      if (!_sameOrderedStrings(actual, columns)) {
        throw StateError('index_schema:$name');
      }
    }

    requireIndex(
      table: 'memory_entry_rows',
      name: 'idx_memory_entries_visible',
      columns: const ['status', 'type', 'scope', 'assistant_id'],
    );
    requireIndex(
      table: 'memory_entry_rows',
      name: 'idx_memory_entries_recent',
      columns: const ['status', 'type', 'entry_updated_at', 'id'],
    );
    requireIndex(
      table: 'memory_entry_rows',
      name: 'idx_memory_entries_dedupe',
      columns: const ['scope', 'assistant_id', 'type', 'content_normalized'],
    );
    requireIndex(
      table: 'message_prompt_rows',
      name: 'idx_message_prompts_conversation_snapshot',
      columns: const ['conversation_id', 'carries_memory_snapshot'],
    );
    requireIndex(
      table: 'extension_entity_rows',
      name: 'idx_extension_entities_kind_order',
      columns: const ['kind', 'sort_order'],
    );

    const assetIndexName = 'idx_message_assets_asset';
    final assetIndexRows = database.select(
      'PRAGMA index_list(message_asset_rows);',
    );
    final assetIndex = assetIndexRows.where(
      (row) => row['name'] == assetIndexName,
    );
    if (assetIndex.length != 1 || assetIndex.single['unique'] != 0) {
      throw StateError('index_schema:$assetIndexName');
    }
    final assetIndexColumns = database
        .select('PRAGMA index_info($assetIndexName);')
        .map((row) => row['name'])
        .whereType<String>()
        .toList(growable: false);
    if (!_sameOrderedStrings(assetIndexColumns, const [
      'asset_id',
      'revision_id',
    ])) {
      throw StateError('index_schema:$assetIndexName');
    }

    final hasUniqueAssetContentHash = database
        .select('PRAGMA index_list(asset_rows);')
        .where(
          (row) => row['unique'] == 1 && (row['partial'] as int? ?? 0) == 0,
        )
        .any((row) {
          final indexName = row['name'] as String?;
          if (indexName == null) return false;
          final columns = database.select(
            'SELECT name FROM pragma_index_info(?) ORDER BY seqno;',
            [indexName],
          );
          return columns.length == 1 &&
              columns.single['name'] == 'content_hash';
        });
    if (!hasUniqueAssetContentHash) {
      throw StateError('index_schema:asset_rows.content_hash');
    }

    const expectedForeignKeys = <String, Set<String>>{
      'conversation_mcp_server_rows': {
        'conversation_id->conversation_rows.id:CASCADE',
      },
      'message_rows': {'conversation_id->conversation_rows.id:CASCADE'},
      'message_part_rows': {'revision_id->message_rows.id:CASCADE'},
      'generation_run_rows': {
        'conversation_id->conversation_rows.id:CASCADE',
        'target_revision_id->message_rows.id:NO ACTION',
      },
      'provider_artifact_rows': {'revision_id->message_rows.id:CASCADE'},
      'asset_rows': <String>{},
      'message_asset_rows': {
        'revision_id->message_rows.id:CASCADE',
        'asset_id->asset_rows.id:CASCADE',
      },
      'asset_gc_rows': {'asset_id->asset_rows.id:CASCADE'},
      'gc_audit_rows': <String>{},
      'asset_reference_dirty_rows': {'revision_id->message_rows.id:CASCADE'},
      'assistant_rows': <String>{},
      'provider_rows': <String>{},
      'provider_group_rows': <String>{},
      'mcp_server_rows': <String>{},
      'world_book_rows': <String>{},
      'assistant_memory_rows': <String>{},
      'quick_phrase_rows': <String>{},
      'search_service_rows': <String>{},
      'tts_service_rows': <String>{},
      'instruction_injection_rows': <String>{},
      'assistant_tag_rows': <String>{},
      'preference_rows': <String>{},
      'memory_entry_rows': <String>{},
      'user_profile_field_rows': <String>{},
      'message_prompt_rows': {'revision_id->message_rows.id:CASCADE'},
      'tombstone_rows': <String>{},
      'extension_entity_rows': <String>{},
      'gen_ui_surface_state_rows': {'revision_id->message_rows.id:CASCADE'},
    };
    for (final entry in expectedForeignKeys.entries) {
      final actual = database
          .select('PRAGMA foreign_key_list(${entry.key});')
          .map(
            (row) =>
                '${row['from']}->${row['table']}.${row['to']}:'
                '${row['on_delete']}',
          )
          .toSet();
      if (actual.length != entry.value.length ||
          !actual.containsAll(entry.value)) {
        throw StateError('foreign_key_schema:${entry.key}');
      }
    }
    GenUiDerivedSchema.validate(database);
  }

  static bool _sameOrderedStrings(List<String> actual, List<String> expected) {
    if (actual.length != expected.length) return false;
    for (var i = 0; i < actual.length; i++) {
      if (actual[i] != expected[i]) return false;
    }
    return true;
  }

  static int _rawTableCount(sqlite.Database database, String table) {
    return database
            .select('SELECT COUNT(*) AS count FROM $table;')
            .single['count']
        as int;
  }

  /// Puts [backup] back at [target], leaving [backup] in place until the
  /// restored database has been verified.
  ///
  /// A crash at any point leaves [backup] intact and a re-run redoes the copy.
  /// [retireTarget] preserves the displaced family, including its journals.
  static Future<void> restorePreMigrationBackup({
    required File backup,
    required File target,
    RestoreDurability? durability,
    required Future<void> Function(File target) retireTarget,
  }) async {
    final resolvedDurability = durability ?? RestorePlatformDurability();
    final parent = target.absolute.parent;
    await retireTarget(target);
    await backup.copy(target.absolute.path);
    await resolvedDurability.syncFile(target, fullBarrier: true);
    await resolvedDurability.syncDirectory(parent, fullBarrier: true);
    if (classifyInstalledDatabase(target) !=
        InstalledDatabaseDisposition.usable) {
      throw StateError('database_rollback_failed');
    }
    await backup.delete();
    await resolvedDurability.syncDirectory(parent, fullBarrier: true);
  }

  /// What a crash-recovery sweep may do with the installed database at [file].
  ///
  /// A busy database or insufficient disk space must never trigger replacement.
  static InstalledDatabaseDisposition classifyInstalledDatabase(File file) {
    if (!file.existsSync()) return InstalledDatabaseDisposition.unusable;

    // The schema version is read FIRST and read-only. A database written by a
    // newer build must never be touched, and opening it read-write to find
    // that out would be the very thing that damages it -- so a foreign version
    // wins before any write is attempted.
    final peeked = _peekSchemaVersion(file, writable: false);
    if (peeked != null && _isForeignSchema(peeked)) {
      return InstalledDatabaseDisposition.foreignSchema;
    }

    try {
      final database = sqlite.sqlite3.open(
        file.absolute.path,
        mode: sqlite.OpenMode.readWrite,
      );
      try {
        _lockForUpgrade(database);
        if (!_checkpointComplete(database)) {
          return InstalledDatabaseDisposition.busy;
        }
        // Re-read after the checkpoint: the read-only peek above can fail
        // outright on a hot WAL, and this is the first reliable reading.
        final schemaVersion = database.userVersion;
        if (_isForeignSchema(schemaVersion)) {
          return InstalledDatabaseDisposition.foreignSchema;
        }
        // 0 is a file that was created but never given a schema -- a copy
        // interrupted at the very start, not a version from elsewhere.
        if (schemaVersion == 0) return InstalledDatabaseDisposition.unusable;
        final check = database.select('PRAGMA quick_check;');
        if (check.length != 1 || check.single.values.single != 'ok') {
          return InstalledDatabaseDisposition.unusable;
        }
        // quick_check only proves the file is physically sound; it says
        // nothing about missing tables, columns, or indexes. A migration that
        // committed but left the schema incomplete would otherwise read as
        // healthy here, and the pre-migration copy -- the only way back --
        // would be deleted moments before migrateInstalledDatabase notices.
        //
        // Only meaningful at the current schema: _validateRawStructure asserts
        // this build's exact column set, so an older published version has to
        // wait until it has been migrated. Its copy is a duplicate of itself
        // at that point, so nothing is lost by trusting it.
        if (schemaVersion == AppDatabase.currentSchemaVersion) {
          _validateRawStructure(database);
        }
        return InstalledDatabaseDisposition.usable;
      } finally {
        database.close();
      }
    } on sqlite.SqliteException catch (error) {
      if (_isSqliteBusy(error)) return InstalledDatabaseDisposition.busy;
      if (InsufficientStorageSpace.causedBy(error)) rethrow;
      return InstalledDatabaseDisposition.unusable;
    } catch (_) {
      return InstalledDatabaseDisposition.unusable;
    }
  }

  /// A version that belongs to some other build, as opposed to damage.
  ///
  /// 0 is excluded on purpose: it means no schema was ever written, which is
  /// an interrupted copy rather than a foreign version.
  static bool _isForeignSchema(int userVersion) =>
      userVersion != 0 && !SchemaMigrations.isPublished(userVersion);

  static int? _peekSchemaVersion(File file, {required bool writable}) {
    try {
      return SchemaMigrations.readSchemaVersion(file, writable: writable);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _deleteDatabaseFamily(File databaseFile) async {
    for (final suffix in const ['', '-wal', '-shm', '-journal']) {
      final file = File('${databaseFile.path}$suffix');
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  /// Returns [databaseFile] to the shape an archived snapshot must have:
  /// journal folded in, DELETE journal mode, no sidecars.
  ///
  /// Opening a snapshot for anything — including a schema upgrade — can leave a
  /// WAL behind, and [inspectPreparedSnapshot] rejects sidecars.
  static Future<void> normalizeSnapshotJournal(File databaseFile) async {
    final database = sqlite.sqlite3.open(databaseFile.absolute.path);
    try {
      database.execute('PRAGMA wal_checkpoint(TRUNCATE);');
      database.select('PRAGMA journal_mode = DELETE;');
    } finally {
      database.close();
    }
    await _deleteDatabaseSidecars(databaseFile);
  }

  static Future<void> _deleteDatabaseSidecars(File databaseFile) async {
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final file = File('${databaseFile.path}$suffix');
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  Future<void>? _closeFuture;

  Future<void> close() => _closeFuture ??= Future<void>.microtask(() async {
    composerDrafts.suspended = true;
    try {
      await composerDrafts.flush();
    } finally {
      try {
        await genUiStates.pauseAndDrain();
      } finally {
        composerDrafts.dispose();
        genUiStates.discardAfterCutover();
        try {
          await _navigationReader?._db.close();
        } finally {
          await _db.close();
        }
      }
    }
  });

  Future<void> ensureReady() async {
    await _db.customSelect('SELECT 1').get();
  }

  Future<ChatDatabaseConnectionContract> validateConnectionContract() async {
    final stopwatch = Stopwatch()..start();
    try {
      Future<Object?> pragma(String name) async {
        final row = await _db.customSelect('PRAGMA $name;').getSingle();
        return row.data.values.single;
      }

      final contract = ChatDatabaseConnectionContract(
        schemaVersion: await pragma('user_version') as int,
        journalModeWal:
            (await pragma('journal_mode')).toString().toLowerCase() == 'wal',
        foreignKeysEnabled: await pragma('foreign_keys') == 1,
        busyTimeoutMillis: await pragma('busy_timeout') as int,
        synchronous: await pragma('synchronous') as int,
        walAutoCheckpointPages: await pragma('wal_autocheckpoint') as int,
        journalSizeLimitBytes: await pragma('journal_size_limit') as int,
      );
      if (contract.schemaVersion != AppDatabase.currentSchemaVersion) {
        throw StateError('database_connection_contract:schema_version');
      }
      if (!contract.journalModeWal) {
        throw StateError('database_connection_contract:journal_mode');
      }
      if (!contract.foreignKeysEnabled) {
        throw StateError('database_connection_contract:foreign_keys');
      }
      if (contract.busyTimeoutMillis != AppDatabase.busyTimeoutMillis) {
        throw StateError('database_connection_contract:busy_timeout');
      }
      if (contract.synchronous != AppDatabase.synchronousNormal) {
        throw StateError('database_connection_contract:synchronous');
      }
      if (contract.walAutoCheckpointPages !=
          AppDatabase.walAutoCheckpointPages) {
        throw StateError('database_connection_contract:wal_autocheckpoint');
      }
      if (contract.journalSizeLimitBytes != AppDatabase.journalSizeLimitBytes) {
        throw StateError('database_connection_contract:journal_size_limit');
      }
      stopwatch.stop();
      _observer.recordConnectionContract(
        contract,
        elapsedMicros: stopwatch.elapsedMicroseconds,
      );
      return contract;
    } catch (error) {
      stopwatch.stop();
      _observer.recordFailure(
        operation: ChatDatabaseOperation.connectionContract,
        elapsedMicros: stopwatch.elapsedMicroseconds,
        error: error,
      );
      rethrow;
    }
  }

  Future<String?> getDatabaseIdentity() async {
    final row =
        await (_db.select(_db.chatStorageMetaRows)..where(
              (table) => table.key.equals(ChatStorageMetaKeys.databaseIdentity),
            ))
            .getSingleOrNull();
    return row?.value;
  }

  Future<SandboxPathMigrationResult> migrateSandboxPaths({
    required int targetVersion,
    required String targetRoot,
    required String Function(String uri) rewriteUri,
    int batchSize = 360,
  }) async {
    if (targetVersion <= 0) {
      throw ArgumentError.value(targetVersion, 'targetVersion');
    }
    if (targetRoot.trim().isEmpty) {
      throw ArgumentError.value(targetRoot, 'targetRoot');
    }
    if (batchSize <= 0) throw ArgumentError.value(batchSize, 'batchSize');
    return _db.transaction(() async {
      final receipt =
          await (_db.select(_db.chatStorageMetaRows)..where(
                (row) => row.key.equals(ChatStorageMetaKeys.sandboxPathVersion),
              ))
              .getSingleOrNull();
      var currentVersion = 0;
      String? currentRoot;
      if (receipt != null) {
        final Object? decoded;
        try {
          decoded = jsonDecode(receipt.value);
        } on FormatException {
          throw StateError('sandbox_path_migration_receipt');
        }
        if (decoded is! Map<String, dynamic> ||
            decoded.length != 2 ||
            decoded['version'] is! int ||
            decoded['targetRoot'] is! String) {
          throw StateError('sandbox_path_migration_receipt');
        }
        currentVersion = decoded['version'] as int;
        currentRoot = decoded['targetRoot'] as String;
      }
      if (currentVersion > targetVersion) {
        throw StateError('sandbox_path_migration_version');
      }
      if (currentVersion == targetVersion && currentRoot == targetRoot) {
        return const SandboxPathMigrationResult(
          ran: false,
          scannedMessages: 0,
          updatedMessages: 0,
          skippedParts: 0,
        );
      }

      var scanned = 0;
      var updated = 0;
      var skipped = 0;
      // Cursor on part_id (AUTOINCREMENT PK): stable order, no missed rows,
      // and no re-scan loop after payload rewrites (part_id is unchanged).
      var cursor = 0;
      while (true) {
        final rows = await _db
            .customSelect(
              'SELECT part_id, revision_id, ordinal, kind, payload '
              'FROM message_part_rows '
              "WHERE kind IN ('image', 'file') AND part_id > ? "
              'ORDER BY part_id LIMIT ?;',
              variables: [Variable<int>(cursor), Variable<int>(batchSize)],
            )
            .get();
        if (rows.isEmpty) break;
        for (final row in rows) {
          final partId = row.read<int>('part_id');
          final revisionId = row.read<String>('revision_id');
          final ordinal = row.read<int>('ordinal');
          final kind = row.read<String>('kind');
          final payload = row.read<String>('payload');
          final rewrite = _rewriteAttachmentPartUri(
            kind: kind,
            payload: payload,
            rewriteUri: rewriteUri,
          );
          scanned += 1;
          if (rewrite.parseError case final parseError?) {
            skipped += 1;
            await markMessageAssetReferencesDirty(revisionId);
            debugPrint(
              'Sandbox path migration skipped malformed part: '
              'revisionId=$revisionId ordinal=$ordinal kind=$kind '
              'parseError=$parseError',
            );
          }
          final rewritten = rewrite.payload;
          if (rewritten != payload) {
            await _db.customStatement(
              'UPDATE message_part_rows SET payload = ? WHERE part_id = ?;',
              [rewritten, partId],
            );
            updated += 1;
          }
          cursor = partId;
        }
      }
      await _db
          .into(_db.chatStorageMetaRows)
          .insertOnConflictUpdate(
            ChatStorageMetaRowsCompanion.insert(
              key: ChatStorageMetaKeys.sandboxPathVersion,
              value: jsonEncode({
                'version': targetVersion,
                'targetRoot': targetRoot,
              }),
            ),
          );
      return SandboxPathMigrationResult(
        ran: true,
        scannedMessages: scanned,
        updatedMessages: updated,
        skippedParts: skipped,
      );
    });
  }

  ({String payload, String? parseError}) _rewriteAttachmentPartUri({
    required String kind,
    required String payload,
    required String Function(String uri) rewriteUri,
  }) {
    final MessagePart part;
    try {
      part = MessagePart.fromRow(kind, payload);
    } on FormatException catch (error) {
      return (
        payload: payload,
        parseError: messagePartParseErrorCategory(error),
      );
    }
    if (part is ImagePart) {
      final nextUri = rewriteUri(part.uri);
      final nextUnavailable = _unavailableForRewrittenUri(nextUri);
      if (nextUri == part.uri && nextUnavailable == part.unavailable) {
        return (payload: payload, parseError: null);
      }
      return (
        payload: ImagePart(
          uri: nextUri,
          mime: part.mime,
          assetId: part.assetId,
          generationItemId: part.generationItemId,
          unavailable: nextUnavailable,
        ).encodePayload(),
        parseError: null,
      );
    }
    if (part is FilePart) {
      final nextUri = rewriteUri(part.uri);
      final nextUnavailable = _unavailableForRewrittenUri(nextUri);
      if (nextUri == part.uri && nextUnavailable == part.unavailable) {
        return (payload: payload, parseError: null);
      }
      return (
        payload: FilePart(
          uri: nextUri,
          name: part.name,
          mime: part.mime,
          assetId: part.assetId,
          unavailable: nextUnavailable,
        ).encodePayload(),
        parseError: null,
      );
    }
    return (payload: payload, parseError: null);
  }

  /// Remote/data URIs stay available; local paths use [localFileExists]
  /// (no fix→File SMB probe).
  bool _unavailableForRewrittenUri(String nextUri) {
    if (isRemoteOrDataUri(nextUri)) return false;
    return !SandboxPathResolver.localFileExists(nextUri);
  }

  Future<({bool backfill, bool pendingImageRemoval})>
  readAssetMaintenanceState({
    required int version,
    required String targetRoot,
  }) async {
    final rows =
        await (_db.select(_db.chatStorageMetaRows)..where(
              (table) => table.key.isIn([
                ChatStorageMetaKeys.assetReferenceBackfillVersion,
                ChatStorageMetaKeys.pendingImageRemoval,
                ChatStorageMetaKeys.pendingImageCopies,
              ]),
            ))
            .get();
    var backfill = true;
    var pendingImageRemoval = false;
    for (final row in rows) {
      if (row.key != ChatStorageMetaKeys.assetReferenceBackfillVersion) {
        pendingImageRemoval = true;
        continue;
      }
      try {
        final value = jsonDecode(row.value);
        backfill =
            value is! Map ||
            value['version'] != version ||
            value['targetRoot'] != targetRoot;
      } on FormatException {
        // An invalid receipt requires a fresh backfill.
      }
    }
    return (backfill: backfill, pendingImageRemoval: pendingImageRemoval);
  }

  Future<void> markAssetReferenceBackfillComplete({
    required int version,
    required String targetRoot,
  }) async {
    await _db
        .into(_db.chatStorageMetaRows)
        .insertOnConflictUpdate(
          ChatStorageMetaRowsCompanion.insert(
            key: ChatStorageMetaKeys.assetReferenceBackfillVersion,
            value: jsonEncode({'version': version, 'targetRoot': targetRoot}),
          ),
        );
  }

  Future<List<({String id, String conversationId, List<MessagePart> parts})>>
  getMessagesForAssetReferenceBackfill({
    required String afterMessageId,
    required bool includeLegacyCandidates,
    int limit = 360,
  }) async {
    if (limit <= 0) return const [];
    final rows = await _db
        .customSelect(
          '''
          WITH candidates AS (SELECT m.id, m.conversation_id FROM message_rows m
          WHERE m.id > ? AND (
            EXISTS (
              SELECT 1 FROM asset_reference_dirty_rows d
              WHERE d.revision_id = m.id
            ) OR (? AND (
              EXISTS (
                SELECT 1 FROM message_part_rows p
                WHERE p.revision_id = m.id
                  AND (p.kind IN ('image', 'file')
                    OR (p.kind = 'tool_call' AND (p.payload LIKE '%"previewImage"%'
                      OR p.payload LIKE '%"chatImage"%')))
              ) OR
              EXISTS (
                SELECT 1 FROM message_asset_rows a WHERE a.revision_id = m.id
              )
            ))
          )
          ORDER BY m.id LIMIT ?)
          SELECT c.id, c.conversation_id, p.ordinal, p.kind,
            $attachmentReferencePayloadSql AS payload
          FROM candidates c LEFT JOIN message_part_rows p ON p.revision_id = c.id
            AND (p.kind IN ('image','file') OR (p.kind = 'tool_call' AND
              (instr(p.payload, '"previewImage"') OR instr(p.payload, '"chatImage"'))))
          ORDER BY c.id, p.ordinal;
        ''',
          variables: [
            Variable<String>(afterMessageId),
            Variable<bool>(includeLegacyCandidates),
            Variable<int>(limit),
          ],
          readsFrom: {
            _db.messageRows,
            _db.messagePartRows,
            _db.assetReferenceDirtyRows,
            _db.messageAssetRows,
          },
        )
        .get();
    // Empty sets still need to clear obsolete links. Keep only attachment
    // parts and never transfer a historical base64 body to the UI isolate.
    final revisions =
        <
          String,
          ({String id, String conversationId, List<MessagePart> parts})
        >{};
    for (final row in rows) {
      final id = row.read<String>('id');
      final revision = revisions.putIfAbsent(
        id,
        () => (
          id: id,
          conversationId: row.read<String>('conversation_id'),
          parts: <MessagePart>[],
        ),
      );
      final kind = row.readNullable<String>('kind');
      if (kind != null) {
        revision.parts.add(
          _hydratePart(
            revisionId: id,
            ordinal: row.read<int>('ordinal'),
            kind: kind,
            payload: row.read<String>('payload'),
          ),
        );
      }
    }
    return revisions.values.toList(growable: false);
  }

  Future<bool> hasPendingAssetReferenceSync() async {
    return await _db
            .customSelect('SELECT 1 FROM asset_reference_dirty_rows LIMIT 1;')
            .getSingleOrNull() !=
        null;
  }

  Future<void> markMessageAssetReferencesDirty(String revisionId) async {
    await _db.customStatement(
      'INSERT OR IGNORE INTO asset_reference_dirty_rows(revision_id) '
      'VALUES (?);',
      [revisionId],
    );
  }

  /// Bulk variant of [markMessageAssetReferencesDirty] for restore/import
  /// paths that write message rows without going through
  /// `_replaceMessageParts`. Queuing the revisions keeps the asset-reference
  /// backfill invariant: every attachment-bearing revision is re-registered
  /// before GC may collect its files.
  Future<void> _markMessageAssetReferencesDirtyBatch(
    List<String> revisionIds,
  ) async {
    if (revisionIds.isEmpty) return;
    const chunkSize = 200;
    for (var start = 0; start < revisionIds.length; start += chunkSize) {
      final end = start + chunkSize < revisionIds.length
          ? start + chunkSize
          : revisionIds.length;
      final chunk = revisionIds.sublist(start, end);
      await _db.customStatement(
        'INSERT OR IGNORE INTO asset_reference_dirty_rows(revision_id) '
        'VALUES ${List.filled(chunk.length, '(?)').join(', ')};',
        chunk,
      );
    }
  }

  Future<void> checkpoint() async {
    final stopwatch = Stopwatch()..start();
    int? walBytesBefore;
    try {
      walBytesBefore = await _walBytes();
      final row = await _db
          .customSelect('PRAGMA wal_checkpoint(TRUNCATE);')
          .getSingle();
      final walBytesAfter = await _walBytes();
      stopwatch.stop();
      _observer.record(
        ChatDatabaseObservation(
          operation: ChatDatabaseOperation.walCheckpoint,
          elapsedMicros: stopwatch.elapsedMicroseconds,
          succeeded: true,
          walBytesBefore: walBytesBefore,
          walBytesAfter: walBytesAfter,
          checkpointBusy: row.read<int>('busy'),
          checkpointLogFrames: row.read<int>('log'),
          checkpointedFrames: row.read<int>('checkpointed'),
        ),
      );
    } catch (error) {
      stopwatch.stop();
      _observer.recordFailure(
        operation: ChatDatabaseOperation.walCheckpoint,
        elapsedMicros: stopwatch.elapsedMicroseconds,
        error: error,
        walBytesBefore: walBytesBefore,
      );
      rethrow;
    }
  }

  Future<void> validateIntegrity() async {
    await _observer.measure(ChatDatabaseOperation.integrityCheck, () async {
      final integrityRows = await _db
          .customSelect('PRAGMA integrity_check')
          .get();
      final integrityValues = integrityRows
          .expand((row) => row.data.values)
          .map((value) => value.toString())
          .toList(growable: false);
      if (integrityValues.length != 1 || integrityValues.single != 'ok') {
        throw StateError('integrity_check');
      }
      final foreignKeyRows = await _db
          .customSelect('PRAGMA foreign_key_check')
          .get();
      if (foreignKeyRows.isNotEmpty) {
        throw StateError('foreign_key_check');
      }
    });
  }

  Future<int?> _walBytes() async {
    final databaseFile = _databaseFile;
    if (databaseFile == null) return null;
    final wal = File('${databaseFile.path}-wal');
    if (await FileSystemEntity.type(wal.path, followLinks: false) !=
        FileSystemEntityType.file) {
      return 0;
    }
    return wal.length();
  }

  Future<List<Conversation>> getAllConversations() async {
    return _observer.measure(
      ChatDatabaseOperation.queryConversationList,
      () async {
        final rows =
            await (_db.select(_db.conversationRows)..orderBy([
                  (t) => OrderingTerm(
                    expression: t.updatedAt,
                    mode: OrderingMode.desc,
                  ),
                ]))
                .get();
        final out = <Conversation>[];
        for (final row in rows) {
          out.add(await _conversationFromRow(row));
        }
        return out;
      },
      resultCount: (rows) => rows.length,
    );
  }

  Future<List<Conversation>> getAllConversationSummaries() async {
    return _observer.measure(
      ChatDatabaseOperation.queryConversationList,
      () async {
        final rows =
            await (_db.select(_db.conversationRows)..orderBy([
                  (t) => OrderingTerm(
                    expression: t.updatedAt,
                    mode: OrderingMode.desc,
                  ),
                ]))
                .get();
        // One bulk read instead of a per-conversation query; the ordinal
        // ordering is preserved by the in-Dart bucketing below.
        final mcpRows = await (_db.select(
          _db.conversationMcpServerRows,
        )..orderBy([(t) => OrderingTerm.asc(t.ordinal)])).get();
        final mcpServerIdsByConversation = <String, List<String>>{};
        for (final mcpRow in mcpRows) {
          mcpServerIdsByConversation
              .putIfAbsent(mcpRow.conversationId, () => <String>[])
              .add(mcpRow.serverId);
        }
        final out = <Conversation>[];
        for (final row in rows) {
          out.add(
            await _conversationFromRow(
              row,
              includeMessageIds: false,
              mcpServerIds:
                  mcpServerIdsByConversation[row.id] ?? const <String>[],
            ),
          );
        }
        return out;
      },
      resultCount: (rows) => rows.length,
    );
  }

  /// Reads only row metadata, never long message bodies or attachment content.
  /// Covers edits to old messages as well as selected versions and truncation.
  Future<String?> scheduledContextRevision(String conversationId) async {
    final operations = await readContextOperations(conversationId);
    final conversation = await getConversation(conversationId);
    if (conversation == null) return null;
    final rows = await _db
        .customSelect(
          'SELECT id, message_order, COALESCE(updated_at, timestamp) AS revision '
          'FROM message_rows WHERE conversation_id = ? ORDER BY message_order',
          variables: [Variable.withString(conversationId)],
        )
        .get();
    return sha256
        .convert(
          utf8.encode(
            jsonEncode({
              'assistant': conversation.assistantId,
              'versions': conversation.versionSelections,
              'truncate': conversation.truncateIndex,
              'summary': conversation.summary,
              'contextOperations': operations.map((op) => op.toJson()).toList(),
              'imageContext': (await readImageContextSettings(
                conversationId,
              )).toJson(),
              'extras': conversation.extras,
              'model': [
                conversation.chatModelProvider,
                conversation.chatModelId,
              ],
              'messages': [for (final row in rows) row.data],
            }),
          ),
        )
        .toString();
  }

  Future<Conversation> publishScheduledMessages({
    required Conversation conversation,
    required ChatMessage instruction,
    required ChatMessage response,
    required bool createConversation,
    String? expectedContextRevision,
  }) => _writeTransaction(() async {
    final existing = await getMessage(response.id);
    if (existing != null) {
      return (await getConversation(existing.conversationId))!;
    }
    var current = await getConversation(conversation.id);
    if (current == null) {
      if (!createConversation) throw StateError('conversation_missing');
      await putConversation(conversation);
      current = conversation;
    }
    if (current.archivedAtMillis != null ||
        current.assistantId != conversation.assistantId) {
      throw StateError('conversation_missing');
    }
    if (expectedContextRevision != null &&
        await scheduledContextRevision(current.id) != expectedContextRevision) {
      throw StateError('scheduled_context_changed');
    }
    final afterInstruction = await _appendLinearMessageToConversation(
      conversation: current,
      message: instruction,
      touchUpdatedAt: true,
      selectVersion: false,
    );
    return _appendLinearMessageToConversation(
      conversation: afterInstruction,
      message: response,
      touchUpdatedAt: true,
      selectVersion: false,
    );
  });

  Future<Set<String>> existingConversationIds(List<String> candidates) async {
    final existing = <String>{};
    final table = _db.conversationRows;
    for (final ids in candidates.slices(512)) {
      final query = _db.selectOnly(table)
        ..addColumns([table.id])
        ..where(table.id.isIn(ids));
      existing.addAll(await query.map((row) => row.read(table.id)!).get());
    }
    return existing;
  }

  Future<Conversation?> getConversation(
    String id, {
    bool includeMessageIds = true,
  }) async {
    return _observer.measure(ChatDatabaseOperation.queryConversation, () async {
      final row = await (_db.select(
        _db.conversationRows,
      )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (row == null) return null;
      return _conversationFromRow(row, includeMessageIds: includeMessageIds);
    }, resultCount: (conversation) => conversation == null ? 0 : 1);
  }

  Future<int> getMessageCount(String conversationId) async {
    return _observer.measure(ChatDatabaseOperation.queryMessageCount, () async {
      final count = await _timelineIndex.readyMessageCount(conversationId);
      if (count != null) return count;
      final row = await _db
          .customSelect(
            'SELECT COUNT(*) AS n FROM message_rows WHERE conversation_id=?',
            variables: [Variable<String>(conversationId)],
          )
          .getSingle();
      return row.read<int>('n');
    }, resultCount: (count) => count);
  }

  Future<String> _timelineSource(String id) async {
    if (_readOnly) return _timelineIndex.readSource(id);
    await _timelineIndex.ensureConversation(id);
    return '';
  }

  Future<int> _indexedMessageCount(String conversationId) async {
    final row = await _db
        .customSelect(
          'SELECT message_count FROM timeline_state WHERE conversation_id = ?',
          variables: [Variable<String>(conversationId)],
        )
        .getSingleOrNull();
    return row?.read<int>('message_count') ?? 0;
  }

  Future<Map<String, int>> getMessageCountsByConversation() async {
    final conversationId = _db.messageRows.conversationId;
    final count = _db.messageRows.id.count();
    final rows =
        await (_db.selectOnly(_db.messageRows)
              ..addColumns([conversationId, count])
              ..groupBy([conversationId]))
            .get();
    return {
      for (final row in rows) row.read(conversationId)!: row.read(count) ?? 0,
    };
  }

  Future<int> getConversationCount() async {
    return _observer.measure(
      ChatDatabaseOperation.queryConversationCount,
      () async {
        final count = _db.conversationRows.id.count();
        final row = await (_db.selectOnly(
          _db.conversationRows,
        )..addColumns([count])).getSingle();
        return row.read(count) ?? 0;
      },
      resultCount: (count) => count,
    );
  }

  Future<int> getTotalMessageCount() async {
    return _observer.measure(
      ChatDatabaseOperation.queryTotalMessageCount,
      () async {
        final count = _db.messageRows.id.count();
        final row = await (_db.selectOnly(
          _db.messageRows,
        )..addColumns([count])).getSingle();
        return row.read(count) ?? 0;
      },
      resultCount: (count) => count,
    );
  }

  Future<int> getTextPartCount() async {
    return _observer.measure(
      ChatDatabaseOperation.queryTextPartCount,
      () async {
        final count = _db.messagePartRows.partId.count();
        final row =
            await (_db.selectOnly(_db.messagePartRows)
                  ..addColumns([count])
                  ..where(_db.messagePartRows.kind.equals('text')))
                .getSingle();
        return row.read(count) ?? 0;
      },
      resultCount: (count) => count,
    );
  }

  Future<int> getToolCallPartCount() async {
    return _observer.measure(
      ChatDatabaseOperation.queryToolCallPartCount,
      () async {
        final count = _db.messagePartRows.partId.count();
        final row =
            await (_db.selectOnly(_db.messagePartRows)
                  ..addColumns([count])
                  ..where(_db.messagePartRows.kind.equals('tool_call')))
                .getSingle();
        return row.read(count) ?? 0;
      },
      resultCount: (count) => count,
    );
  }

  Future<int> getImagePartCount() async {
    return _observer.measure(
      ChatDatabaseOperation.queryImagePartCount,
      () async {
        final count = _db.messagePartRows.partId.count();
        final row =
            await (_db.selectOnly(_db.messagePartRows)
                  ..addColumns([count])
                  ..where(_db.messagePartRows.kind.equals('image')))
                .getSingle();
        return row.read(count) ?? 0;
      },
      resultCount: (count) => count,
    );
  }

  Future<int> getFilePartCount() async {
    return _observer.measure(
      ChatDatabaseOperation.queryFilePartCount,
      () async {
        final count = _db.messagePartRows.partId.count();
        final row =
            await (_db.selectOnly(_db.messagePartRows)
                  ..addColumns([count])
                  ..where(_db.messagePartRows.kind.equals('file')))
                .getSingle();
        return row.read(count) ?? 0;
      },
      resultCount: (count) => count,
    );
  }

  /// Strictly validates every persisted attachment payload in bounded pages.
  ///
  /// This is a migration publication guard, not a normal hydration path:
  /// malformed rows fail the migration instead of becoming [MalformedPart]s.
  Future<void> validateAttachmentPartPayloads({
    void Function(int processed, int total)? onProgress,
    @visibleForTesting void Function(int rowCount)? onMetadataWindow,
  }) async {
    final totalRow = await _db
        .customSelect(
          "SELECT COUNT(*) AS total FROM message_part_rows "
          "WHERE kind IN ('image', 'file');",
          readsFrom: {_db.messagePartRows},
        )
        .getSingle();
    final total = totalRow.read<int>('total');
    onProgress?.call(0, total);

    const metadataPageSize = 256;
    const payloadPageByteBudget = 2 * 1024 * 1024;
    var cursor = 0;
    var processed = 0;
    while (true) {
      final metadataRows = await _db
          .customSelect(
            'SELECT part_id, LENGTH(CAST(payload AS BLOB)) AS payload_bytes '
            'FROM message_part_rows '
            "WHERE kind IN ('image', 'file') AND part_id > ? "
            'ORDER BY part_id LIMIT ?;',
            variables: [
              Variable<int>(cursor),
              const Variable<int>(metadataPageSize),
            ],
            readsFrom: {_db.messagePartRows},
          )
          .get();
      if (metadataRows.isEmpty) break;
      onMetadataWindow?.call(metadataRows.length);

      var metadataIndex = 0;
      while (metadataIndex < metadataRows.length) {
        final partIds = <int>[];
        var selectedBytes = 0;
        while (metadataIndex < metadataRows.length) {
          final row = metadataRows[metadataIndex];
          final payloadBytes = row.read<int>('payload_bytes');
          if (partIds.isNotEmpty &&
              selectedBytes + payloadBytes > payloadPageByteBudget) {
            break;
          }
          partIds.add(row.read<int>('part_id'));
          selectedBytes += payloadBytes;
          metadataIndex += 1;
        }
        final placeholders = List.filled(partIds.length, '?').join(', ');
        final rows = await _db
            .customSelect(
              'SELECT part_id, revision_id, ordinal, kind, payload '
              'FROM message_part_rows WHERE part_id IN ($placeholders) '
              'ORDER BY part_id;',
              variables: [for (final partId in partIds) Variable<int>(partId)],
              readsFrom: {_db.messagePartRows},
            )
            .get();
        if (rows.length != partIds.length) {
          throw StateError(
            'Migration validation failed (attachment payload page incomplete): '
            'expected=${partIds.length} actual=${rows.length}.',
          );
        }
        for (final row in rows) {
          final partId = row.read<int>('part_id');
          final revisionId = row.read<String>('revision_id');
          final ordinal = row.read<int>('ordinal');
          final kind = row.read<String>('kind');
          final payload = row.read<String>('payload');
          try {
            MessagePart.fromRow(kind, payload);
          } on FormatException {
            throw StateError(
              'Migration validation failed (attachment part payload): '
              'revisionId=$revisionId ordinal=$ordinal kind=$kind.',
            );
          }
          cursor = partId;
          processed += 1;
        }
        onProgress?.call(processed, total);
      }
    }
  }

  /// When true, the worker-isolate digest path throws before spawn so tests can
  /// assert the Drift fallback still completes validation.
  @visibleForTesting
  bool debugForceTextPartDigestIsolateFailureForTest = false;

  /// Order-independent digest of every `kind='text'` part payload.
  ///
  /// Each row contributes `SHA-256(revision_id || NUL || payload)` XORed into a
  /// 32-byte accumulator. When a database file path is available the scan and
  /// SHA-256 work prefer a **dedicated worker isolate** (not the Drift SQL
  /// isolate and not the UI isolate). Any infrastructure failure on that path
  /// (including [Isolate.spawn]) is recorded via [_observer] and transparently
  /// falls back to the Drift in-process scan — only a digest *mismatch* at the
  /// call site should fail migration. [onProgress] reports SQLite `LENGTH`
  /// character counts (same unit for total and processed).
  Future<String> getTextPartContentDigest({
    void Function(int processedChars, int totalChars)? onProgress,
  }) async {
    return _observer.measure(
      ChatDatabaseOperation.queryTextPartContentDigest,
      () async {
        final file = _databaseFile;
        if (file != null) {
          final isolateSw = Stopwatch()..start();
          try {
            if (debugForceTextPartDigestIsolateFailureForTest) {
              throw StateError('digest_isolate_forced_failure');
            }
            return await _computeTextPartContentDigestInIsolate(
              file.path,
              onProgress: onProgress,
            );
          } catch (error) {
            isolateSw.stop();
            // Infrastructure-only: digest mismatch is decided by the caller.
            _observer.recordFailure(
              operation: ChatDatabaseOperation.queryTextPartContentDigest,
              elapsedMicros: isolateSw.elapsedMicroseconds,
              error: error,
            );
          }
        }
        return _computeTextPartContentDigestViaDrift(onProgress: onProgress);
      },
    );
  }

  /// Drift-backed scan: SQL on the Drift worker isolate, SHA-256 on the caller.
  /// Used when no file path is available, and as fallback when the dedicated
  /// digest isolate cannot complete.
  Future<String> _computeTextPartContentDigestViaDrift({
    void Function(int processedChars, int totalChars)? onProgress,
  }) async {
    final totalRow = await _db
        .customSelect(
          "SELECT COALESCE(SUM(LENGTH(payload)), 0) AS total "
          "FROM message_part_rows WHERE kind = 'text';",
          readsFrom: {_db.messagePartRows},
        )
        .getSingle();
    final totalChars = totalRow.read<int>('total');
    _emitTextPartDigestProgress(onProgress, 0, totalChars);

    final digest = Uint8List(32);
    const pageSize = 256;
    var cursor = 0;
    var processedChars = 0;
    while (true) {
      final rows = await _db
          .customSelect(
            'SELECT part_id, revision_id, payload, LENGTH(payload) AS '
            'payload_length FROM message_part_rows '
            "WHERE kind = 'text' AND part_id > ? "
            'ORDER BY part_id LIMIT ?;',
            variables: [Variable<int>(cursor), const Variable<int>(pageSize)],
            readsFrom: {_db.messagePartRows},
          )
          .get();
      if (rows.isEmpty) break;
      for (final row in rows) {
        mixTextPartContentDigest(
          digest,
          row.read<String>('revision_id'),
          row.read<String>('payload'),
        );
        processedChars += row.read<int>('payload_length');
        cursor = row.read<int>('part_id');
      }
      _emitTextPartDigestProgress(onProgress, processedChars, totalChars);
      if (rows.length < pageSize) break;
    }
    return textPartContentDigestHex(digest);
  }

  static Future<String> _computeTextPartContentDigestInIsolate(
    String databasePath, {
    void Function(int processedChars, int totalChars)? onProgress,
  }) async {
    final receivePort = ReceivePort();
    Isolate? isolate;
    try {
      isolate = await Isolate.spawn(_textPartContentDigestIsolateMain, (
        path: databasePath,
        sendPort: receivePort.sendPort,
      ), debugName: 'text_part_content_digest');
      await for (final message in receivePort) {
        if (message is! Map) {
          throw StateError('digest_isolate_protocol');
        }
        final type = message['type'];
        if (type == 'progress') {
          _emitTextPartDigestProgress(
            onProgress,
            message['processed'] as int,
            message['total'] as int,
          );
          continue;
        }
        if (type == 'result') {
          return message['digest'] as String;
        }
        if (type == 'error') {
          throw StateError(
            'Migration validation digest isolate failed: '
            '${message['error']}',
          );
        }
        throw StateError('digest_isolate_protocol');
      }
      throw StateError('digest_isolate_ended');
    } finally {
      receivePort.close();
      isolate?.kill(priority: Isolate.immediate);
    }
  }

  /// Worker entry: own read-only sqlite3 connection; never touches the UI
  /// isolate. Progress/result maps are sent back on [args.sendPort].
  ///
  /// Progress uses SQLite `LENGTH(payload)` for both total and processed so
  /// emoji / surrogate pairs cannot push the bar past 100%.
  static void _textPartContentDigestIsolateMain(
    ({String path, SendPort sendPort}) args,
  ) {
    try {
      final database = sqlite.sqlite3.open(
        args.path,
        mode: sqlite.OpenMode.readOnly,
      );
      try {
        final totalChars =
            database
                    .select(
                      "SELECT COALESCE(SUM(LENGTH(payload)), 0) AS total "
                      "FROM message_part_rows WHERE kind = 'text';",
                    )
                    .single['total']
                as int;
        args.sendPort.send({
          'type': 'progress',
          'processed': 0,
          'total': totalChars,
        });

        final digest = Uint8List(32);
        const pageSize = 256;
        var cursor = 0;
        var processedChars = 0;
        while (true) {
          final rows = database.select(
            'SELECT part_id, revision_id, payload, LENGTH(payload) AS '
            'payload_length FROM message_part_rows '
            "WHERE kind = 'text' AND part_id > ? "
            'ORDER BY part_id LIMIT ?;',
            [cursor, pageSize],
          );
          if (rows.isEmpty) break;
          for (final row in rows) {
            mixTextPartContentDigest(
              digest,
              row['revision_id'] as String,
              row['payload'] as String,
            );
            processedChars += row['payload_length'] as int;
            cursor = row['part_id'] as int;
          }
          args.sendPort.send({
            'type': 'progress',
            'processed': processedChars,
            'total': totalChars,
          });
          if (rows.length < pageSize) break;
        }
        args.sendPort.send({
          'type': 'result',
          'digest': textPartContentDigestHex(digest),
        });
      } finally {
        database.close();
      }
    } catch (error, stackTrace) {
      args.sendPort.send({'type': 'error', 'error': '$error\n$stackTrace'});
    }
  }

  static void _emitTextPartDigestProgress(
    void Function(int processedChars, int totalChars)? onProgress,
    int processedChars,
    int totalChars,
  ) {
    if (onProgress == null) return;
    final safeTotal = totalChars < 0 ? 0 : totalChars;
    final safeProcessed = processedChars.clamp(0, safeTotal);
    onProgress(safeProcessed, safeTotal);
  }

  /// Mixes one text part into an order-independent 32-byte XOR digest.
  static void mixTextPartContentDigest(
    Uint8List digest,
    String revisionId,
    String payload,
  ) {
    final hash = sha256.convert(utf8.encode('$revisionId\u0000$payload')).bytes;
    for (var i = 0; i < digest.length; i++) {
      digest[i] ^= hash[i];
    }
  }

  static String textPartContentDigestHex(Uint8List digest) {
    final buffer = StringBuffer();
    for (final byte in digest) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  @visibleForTesting
  Future<void> corruptTextPartPayloadForTest(
    String revisionId,
    String payload,
  ) async {
    await _db.customStatement(
      "UPDATE message_part_rows SET payload = ? "
      "WHERE revision_id = ? AND kind = 'text';",
      [payload, revisionId],
    );
  }

  @visibleForTesting
  Future<void> corruptPartPayloadForTest(
    String revisionId,
    String kind,
    String payload,
  ) async {
    await _db.customStatement(
      'UPDATE message_part_rows SET payload = ? '
      'WHERE revision_id = ? AND kind = ?;',
      [payload, revisionId, kind],
    );
  }

  @visibleForTesting
  Future<void> deleteTextPartsForTest(String revisionId) async {
    await _db.customStatement(
      "DELETE FROM message_part_rows "
      "WHERE revision_id = ? AND kind = 'text';",
      [revisionId],
    );
  }

  @visibleForTesting
  Future<void> deletePartsByKindForTest(String revisionId, String kind) async {
    await _db.customStatement(
      'DELETE FROM message_part_rows '
      'WHERE revision_id = ? AND kind = ?',
      [revisionId, kind],
    );
  }

  Future<int> getMessageIndex(String conversationId, String messageId) async {
    final row =
        await (_db.select(_db.messageRows)
              ..where(
                (t) =>
                    t.conversationId.equals(conversationId) &
                    t.id.equals(messageId),
              )
              ..limit(1))
            .getSingleOrNull();
    return row?.messageOrder ?? -1;
  }

  Future<bool> messageExists(String messageId) async =>
      await (_db.selectOnly(_db.messageRows)
            ..addColumns([_db.messageRows.id])
            ..where(_db.messageRows.id.equals(messageId)))
          .getSingleOrNull() !=
      null;

  Future<ChatMessage?> getMessage(String messageId) async {
    final row = await (_db.select(
      _db.messageRows,
    )..where((t) => t.id.equals(messageId))).getSingleOrNull();
    return row == null ? null : _messageFromRowWithParts(row);
  }

  Future<List<ChatMessage>> getMessagesRange(
    String conversationId, {
    required int start,
    required int limit,
  }) async {
    if (limit <= 0) return const <ChatMessage>[];
    final safeStart = start < 0 ? 0 : start;
    return _observer.measure(ChatDatabaseOperation.queryMessageRange, () async {
      final rows =
          await (_db.select(_db.messageRows)
                ..where((t) => t.conversationId.equals(conversationId))
                ..orderBy([(t) => OrderingTerm.asc(t.messageOrder)])
                ..limit(limit, offset: safeStart))
              .get();
      return _messagesFromRowsWithParts(rows);
    }, resultCount: (rows) => rows.length);
  }

  Future<String> getConversationSummarySource(
    String conversationId, {
    required int start,
    required int end,
  }) async {
    await _timelineIndex.ensureConversation(conversationId);
    return _db.transaction(() async {
      const maxChars = 2000;
      final total = await _indexedMessageCount(conversationId);
      final first = start.clamp(0, total);
      final afterLast = end.clamp(0, total);
      if (first >= afterLast) return '';
      // The summary cursor counts all raw revisions. Locate its endpoints on
      // the order index before filtering for user messages.
      Future<int> orderAt(int index) async {
        final fromEnd = total - 1 - index;
        final descending = fromEnd < index;
        final row = await _db
            .customSelect(
              'SELECT message_order FROM message_rows WHERE conversation_id = ? '
              'ORDER BY message_order ${descending ? 'DESC' : 'ASC'} LIMIT 1 OFFSET ?',
              variables: [
                Variable<String>(conversationId),
                Variable<int>(descending ? fromEnd : index),
              ],
            )
            .getSingle();
        return row.read<int>('message_order');
      }

      var cursor = await orderAt(first) - 1;
      final lastOrder = await orderAt(afterLast - 1);
      final content = StringBuffer();
      while (cursor < lastOrder) {
        final page = await _db
            .customSelect(
              "SELECT id, message_order FROM message_rows WHERE conversation_id = ? AND role = 'user' "
              "AND message_order > ? AND message_order <= ? ORDER BY message_order LIMIT 20",
              variables: [
                Variable<String>(conversationId),
                Variable<int>(cursor),
                Variable<int>(lastOrder),
              ],
            )
            .get();
        if (page.isEmpty) break;
        cursor = page.last.read<int>('message_order');
        final ids = [for (final row in page) row.read<String>('id')];
        final texts = await getMessageTexts(
          ids,
          trimmedPrefixLength: maxChars - content.length,
        );
        for (final message in texts) {
          final text = message.text;
          if (text.isEmpty) continue;
          if (content.isNotEmpty) {
            final space = maxChars - content.length;
            if (space <= 2) {
              return content.toString() + '\n\n'.substring(0, space);
            }
            content.write('\n\n');
          }
          final remaining = maxChars - content.length;
          if (text.length >= remaining) {
            content.write(text.substring(0, utf16SafeHeadEnd(text, remaining)));
            return content.toString();
          }
          content.write(text);
        }
      }
      return content.toString();
    });
  }

  // ChatMessage.content joins just the text parts in ordinal order. Do that
  // on SQLite's worker without materializing reasoning, tools or attachments.
  Future<List<ChatMessageText>> getMessageTexts(
    List<String> ids, {
    int? trimmedPrefixLength,
  }) async {
    if (ids.isEmpty) return const [];
    const body = '''(SELECT GROUP_CONCAT(payload, '') FROM (
  SELECT p.payload FROM message_part_rows p WHERE p.revision_id = m.id AND p.kind = 'text'
  ORDER BY p.ordinal
))''';
    final projection = trimmedPrefixLength == null
        ? body
        : 'kelivo_trimmed_prefix($body, ?2)';
    final rows = await _db
        .customSelect(
          '''
SELECT m.id, m.role, m.is_streaming, CASE WHEN m.role IN ('user', 'assistant') THEN $projection END AS body
FROM json_each(?1) requested JOIN message_rows m ON m.id = requested.value
ORDER BY requested.key
''',
          variables: [
            Variable<String>(jsonEncode(ids)),
            if (trimmedPrefixLength != null) Variable<int>(trimmedPrefixLength),
          ],
        )
        .get();
    return [
      for (final row in rows)
        (
          id: row.read<String>('id'),
          role: row.read<String>('role'),
          isStreaming: row.read<bool>('is_streaming'),
          text: row.readNullable<String>('body') ?? '',
        ),
    ];
  }

  /// Memory watermarks count raw revisions, including unselected versions.
  /// Visit text parts newest first until the prompt is full. Bounds describe
  /// the entire eligible window, including messages omitted from the prompt.
  Future<({int startOrder, int endOrder, int length})?>
  readMemoryOrganizeWindow(
    String conversationId, {
    required int watermark,
    required int minAssistantTurns,
    required int firstWindowLimit,
    required int textPrefixLength,
    required bool Function(String role, String text) addText,
  }) async {
    await _timelineIndex.ensureConversation(conversationId);
    return _db.transaction(() async {
      final streaming = await _db
          .customSelect(
            'SELECT 1 FROM message_rows INDEXED BY idx_message_rows_streaming '
            'WHERE is_streaming = 1 AND conversation_id = ? LIMIT 1',
            variables: [Variable<String>(conversationId)],
          )
          .getSingleOrNull();
      if (streaming != null) return null;

      const empty = (startOrder: -1, endOrder: -1, length: 0);
      final total = await _indexedMessageCount(conversationId);
      final pending = total - watermark - 1;
      if (pending <= 0) return empty;
      const groups = '''
JOIN timeline_group_rows g ON g.conversation_id = ?1 AND g.group_id = COALESCE(m.group_id, m.id)
LEFT JOIN timeline_selection_rows s ON s.conversation_id = g.conversation_id AND s.group_id = g.group_id''';
      final selected =
          '(g.version_count = 1 OR m.id = ${MessageTimelineIndex.selectedRevision('g')})';
      // The maintained raw count lets SQLite walk just the unprocessed suffix.
      // Number it before filtering versions and return only aggregate bounds.
      final row = await _db
          .customSelect(
            '''
WITH tail AS (
  SELECT id, role, group_id, message_order
  FROM message_rows WHERE conversation_id = ?1
  ORDER BY message_order DESC LIMIT ?2
), numbered AS (
  SELECT tail.*, ?3 - ROW_NUMBER() OVER (ORDER BY message_order DESC) AS position
  FROM tail
), window AS (
  SELECT m.position, m.message_order, COUNT(*) FILTER (WHERE m.role = 'assistant') OVER () AS turns
  FROM numbered m $groups WHERE $selected ORDER BY m.message_order DESC LIMIT ?4
)
SELECT COUNT(*) AS length, MIN(position) AS start, MAX(position) AS end,
       MIN(message_order) AS first_order, MAX(message_order) AS last_order
FROM window WHERE turns >= ?5
''',
            variables: [
              Variable<String>(conversationId),
              Variable<int>(pending),
              Variable<int>(total),
              Variable<int>(watermark == -1 ? firstWindowLimit : -1),
              Variable<int>(minAssistantTurns),
            ],
          )
          .getSingle();
      final length = row.read<int>('length');
      if (length == 0) return empty;
      final bounds = (
        startOrder: row.read<int>('start'),
        endOrder: row.read<int>('end'),
        length: length,
      );
      final firstOrder = row.read<int>('first_order');
      var lastOrder = row.read<int>('last_order');
      while (lastOrder >= firstOrder) {
        final page = await _db
            .customSelect(
              '''
SELECT m.id, m.message_order FROM message_rows m $groups
WHERE m.conversation_id = ?1 AND m.message_order BETWEEN ?2 AND ?3
  AND m.role IN ('user','assistant') AND $selected
ORDER BY m.message_order DESC LIMIT 20
''',
              variables: [
                Variable<String>(conversationId),
                Variable<int>(firstOrder),
                Variable<int>(lastOrder),
              ],
            )
            .get();
        if (page.isEmpty) break;
        lastOrder = page.last.read<int>('message_order') - 1;
        final ids = [for (final item in page) item.read<String>('id')];
        for (final message in await getMessageTexts(
          ids,
          trimmedPrefixLength: textPrefixLength,
        )) {
          if (!addText(message.role, message.text)) {
            return bounds;
          }
        }
      }
      return bounds;
    });
  }

  /// Loads the selected linear message versions needed for model context.
  ///
  /// Raw selection, tail limiting and part hydration share a transaction.
  /// Model requests use getEffectiveContextMessages to apply context nodes;
  /// this raw reader remains available for snapshots and original-history views.
  Future<List<ChatMessage>> getSelectedContextMessages(
    String conversationId, {
    required int limit,
    String? throughRevisionId,
    bool includeFollowingAssistant = false,
  }) async {
    if (limit <= 0) return const [];
    await _timelineIndex.ensureConversation(conversationId);
    return _observer.measure(
      ChatDatabaseOperation.queryMessageRange,
      () => _db.transaction(() async {
        final state = await _db
            .customSelect(
              'SELECT group_count FROM timeline_state WHERE conversation_id=?',
              variables: [Variable<String>(conversationId)],
            )
            .getSingleOrNull();
        final total = state?.read<int>('group_count') ?? 0;
        if (total == 0) return <ChatMessage>[];
        QueryRow? upper;
        if (throughRevisionId != null) {
          upper = await _db
              .customSelect(
                'SELECT g.anchor_order,g.group_id,m.role FROM message_rows m '
                'JOIN timeline_group_rows g ON g.conversation_id=m.conversation_id AND g.group_id=COALESCE(m.group_id,m.id) '
                'WHERE m.conversation_id=? AND m.id=?',
                variables: [
                  Variable<String>(conversationId),
                  Variable<String>(throughRevisionId),
                ],
              )
              .getSingleOrNull();
          if (upper == null) return <ChatMessage>[];
          if (includeFollowingAssistant &&
              upper.read<String>('role') == 'user') {
            final following = await _db
                .customSelect(
                  'SELECT g.anchor_order,g.group_id,${MessageTimelineIndex.selectedRevision('g')} AS revision_id '
                  'FROM timeline_group_rows g LEFT JOIN timeline_selection_rows s ON s.conversation_id=g.conversation_id AND s.group_id=g.group_id '
                  'WHERE g.conversation_id=? AND (g.anchor_order,g.group_id)>(?,?) '
                  'ORDER BY g.anchor_order,g.group_id LIMIT 1',
                  variables: [
                    Variable<String>(conversationId),
                    Variable<int>(upper.read<int>('anchor_order')),
                    Variable<String>(upper.read<String>('group_id')),
                  ],
                )
                .getSingleOrNull();
            if (following != null) {
              final role = await _db
                  .customSelect(
                    'SELECT role FROM message_rows WHERE id=?',
                    variables: [
                      Variable<String>(following.read<String>('revision_id')),
                    ],
                  )
                  .getSingle();
              if (role.read<String>('role') == 'assistant') upper = following;
            }
          }
        }
        final conditions = <String>[];
        final values = <Variable<Object>>[Variable<String>(conversationId)];
        if (upper != null) {
          conditions.add('AND (g.anchor_order,g.group_id)<=(?,?)');
          values.addAll([
            Variable<int>(upper.read<int>('anchor_order')),
            Variable<String>(upper.read<String>('group_id')),
          ]);
        }
        values.add(Variable<int>(limit));
        final rows = await _db
            .customSelect(
              'SELECT ${MessageTimelineIndex.selectedRevision('g')} AS revision_id '
              'FROM timeline_group_rows g LEFT JOIN timeline_selection_rows s ON s.conversation_id=g.conversation_id AND s.group_id=g.group_id '
              'WHERE g.conversation_id=? ${conditions.join(' ')} ORDER BY g.anchor_order DESC,g.group_id DESC LIMIT ?',
              variables: values,
              readsFrom: {
                _db.messageRows,
                _db.conversationRows,
                _db.messagePartRows,
              },
            )
            .get();
        return getMessagesByIds(
          rows.reversed.map((r) => r.read<String>('revision_id')).toList(),
          background: true,
        );
      }),
      resultCount: (rows) => rows.length,
    );
  }

  Future<int> getMaxMessageVersionForGroup(
    String conversationId,
    String groupId,
  ) async {
    final maxVersion = _db.messageRows.version.max();
    final row =
        await (_db.selectOnly(_db.messageRows)
              ..addColumns([maxVersion])
              ..where(
                _db.messageRows.conversationId.equals(conversationId) &
                    (_db.messageRows.groupId.equals(groupId) |
                        _db.messageRows.id.equals(groupId)),
              ))
            .getSingle();
    return row.read(maxVersion) ?? -1;
  }

  Future<List<ChatMessage>> getSelectedMessageProjections(
    String conversationId, {
    int summaryCharacters = 200,
  }) async {
    final safeSummaryCharacters = summaryCharacters.clamp(0, 200);
    final rows = await _db
        .customSelect(
          '''
          WITH group_rows AS (
            SELECT
              COALESCE(m.group_id, m.id) AS group_id,
              MIN(m.message_order) AS anchor_order,
              MAX(m.version) AS latest_version
            FROM message_rows m
            WHERE m.conversation_id = ?
            GROUP BY COALESCE(m.group_id, m.id)
          ),
          selections AS (
            SELECT j.key AS group_id, CAST(j.value AS INTEGER) AS version
            FROM conversation_rows c, json_each(c.version_selections_json) j
            WHERE c.id = ?
          ),
          ranked AS (
            SELECT
              m.id,
              m.role,
              m.timestamp,
              m.conversation_id,
              COALESCE(m.group_id, m.id) AS group_id,
              m.version,
              g.anchor_order,
              ROW_NUMBER() OVER (
                PARTITION BY g.group_id
                ORDER BY
                  CASE
                    WHEN m.version = COALESCE(s.version, g.latest_version)
                    THEN 0 ELSE 1
                  END,
                  m.version DESC,
                  m.message_order DESC,
                  m.id DESC
              ) AS version_rank
            FROM group_rows g
            JOIN message_rows m
              ON m.conversation_id = ?
             AND COALESCE(m.group_id, m.id) = g.group_id
            LEFT JOIN selections s ON s.group_id = g.group_id
          )
          SELECT
            ranked.id,
            ranked.role,
            (SELECT SUBSTR(concat_text.txt, 1, ?)
               FROM (
                 SELECT GROUP_CONCAT(ordered.payload, '') AS txt
                 FROM (
                   SELECT p.payload AS payload
                   FROM message_part_rows p
                   WHERE p.revision_id = ranked.id
                     AND p.kind = 'text'
                     AND p.conversation_id = ranked.conversation_id
                   ORDER BY p.revision_id, p.ordinal
                 ) AS ordered
               ) AS concat_text)
              AS content_summary,
            ranked.timestamp,
            ranked.conversation_id,
            ranked.group_id,
            ranked.version
          FROM ranked
          WHERE ranked.version_rank = 1
          ORDER BY ranked.anchor_order, ranked.group_id;
          ''',
          variables: [
            Variable<String>(conversationId),
            Variable<String>(conversationId),
            Variable<String>(conversationId),
            Variable<int>(safeSummaryCharacters),
          ],
          readsFrom: {
            _db.conversationRows,
            _db.messageRows,
            _db.messagePartRows,
          },
        )
        .get();
    return [
      for (final row in rows)
        ChatMessage(
          id: row.read<String>('id'),
          role: row.read<String>('role'),
          content: row.readNullable<String>('content_summary') ?? '',
          timestamp: _dateTimeFromSqlite(row.data['timestamp']),
          conversationId: row.read<String>('conversation_id'),
          groupId: row.read<String>('group_id'),
          version: row.read<int>('version'),
        ),
    ];
  }

  /// Locates regeneration's source mutations without reading message parts or
  /// projecting the whole conversation. Only truncation needs the tail groups.
  Future<({String? targetGroupId, Set<String> removedGroups})>
  getRegenerationSourceGroups(
    String conversationId,
    String revisionId, {
    required bool assistantAsNewReply,
    required bool deleteTrailingMessages,
  }) => _db.transaction(() async {
    await _timelineIndex.ensureConversation(conversationId);
    final anchor = await _db
        .customSelect(
          'SELECT g.group_id,g.anchor_order FROM timeline_revision_rows r '
          'JOIN timeline_group_rows g ON g.conversation_id=r.conversation_id AND g.group_id=r.group_id '
          'WHERE r.conversation_id=? AND r.revision_id=?',
          variables: [
            Variable<String>(conversationId),
            Variable<String>(revisionId),
          ],
        )
        .getSingleOrNull();
    if (anchor == null) return (targetGroupId: null, removedGroups: <String>{});
    final rows = await _db
        .customSelect(
          'SELECT g.group_id,g.anchor_order,m.id,m.role FROM timeline_group_rows g '
          'LEFT JOIN timeline_selection_rows s ON s.conversation_id=g.conversation_id AND s.group_id=g.group_id '
          'JOIN message_rows m ON m.id=${MessageTimelineIndex.selectedRevision('g')} '
          'WHERE g.conversation_id=? AND (g.anchor_order,g.group_id)>=(?,?) '
          'ORDER BY g.anchor_order,g.group_id LIMIT 2',
          variables: [
            Variable<String>(conversationId),
            Variable<int>(anchor.read<int>('anchor_order')),
            Variable<String>(anchor.read<String>('group_id')),
          ],
        )
        .get();
    if (rows.isEmpty || rows.first.read<String>('id') != revisionId) {
      return (targetGroupId: null, removedGroups: <String>{});
    }
    var keep = rows.first;
    String? target;
    if (keep.read<String>('role') == 'assistant') {
      if (!assistantAsNewReply) target = keep.read<String>('group_id');
    } else if (rows.length > 1 && rows[1].read<String>('role') == 'assistant') {
      keep = rows[1];
      target = keep.read<String>('group_id');
    }
    final removed = <String>{};
    if (deleteTrailingMessages) {
      final tail = await _db
          .customSelect(
            'SELECT group_id FROM timeline_group_rows WHERE conversation_id=? '
            'AND (anchor_order,group_id)>(?,?) ORDER BY anchor_order,group_id',
            variables: [
              Variable<String>(conversationId),
              Variable<int>(keep.read<int>('anchor_order')),
              Variable<String>(keep.read<String>('group_id')),
            ],
          )
          .get();
      removed.addAll(tail.map((row) => row.read<String>('group_id')));
    }
    return (targetGroupId: target, removedGroups: removed);
  });

  /// Read only this conversation's visible revisions, in timeline order.
  Stream<List<ConversationFindCandidate>> conversationFindCandidates(
    String conversationId, {
    bool Function()? isCurrent,
    ConversationFindPrefilter? prefilter,
    ConversationFindWorker? worker,
  }) async* {
    bool current() => worker?.isCurrent != false && isCurrent?.call() != false;
    if (!current()) return;
    await _timelineIndex.ensureConversation(conversationId);
    const batchSize = ConversationFindCandidate.batchSize;
    (int, String)? cursor;
    var scanSize = batchSize;
    var more = true;
    final columns = prefilter == null
        ? 'm.*'
        : 'm.id, ${_possiblePreviewSql(prefilter)} AS possible';
    final filterArgs = <Variable<Object>>[
      if (prefilter != null) ...prefilter.literals.map(Variable<String>.new),
      if (prefilter?.ideographs == true)
        ...ConversationFindPrefilter.projectionMarkers.map(
          Variable<String>.new,
        ),
      if (prefilter != null && prefilter.foldSources.isNotEmpty)
        Variable<String>('*[${prefilter.foldSources}]*'),
    ];
    while (more && current()) {
      final after = cursor;
      final page = await _db.transaction<_FindPage?>(() async {
        if (!current()) return null;
        final rows = await _db
            .customSelect(
              'SELECT g.anchor_order,g.group_id AS cursor_group_id,$columns FROM timeline_group_rows g '
              'LEFT JOIN timeline_selection_rows s ON s.conversation_id=g.conversation_id AND s.group_id=g.group_id '
              'JOIN message_rows m ON m.id=${MessageTimelineIndex.selectedRevision('g')} '
              "WHERE g.conversation_id=? AND m.role IN ('user','assistant') "
              "${after == null ? '' : 'AND (g.anchor_order,g.group_id)>(?,?) '} "
              'ORDER BY g.anchor_order,g.group_id LIMIT ?',
              variables: [
                ...filterArgs,
                Variable<String>(conversationId),
                if (after != null) ...[
                  Variable<int>(after.$1),
                  Variable<String>(after.$2),
                ],
                Variable<int>(scanSize),
              ],
            )
            .get();
        if (rows.isEmpty || !current()) {
          more = false;
          return null;
        }
        final matching = prefilter == null
            ? rows
            : rows
                  .where((row) => row.read<int>('possible') != 0)
                  .take(batchSize)
                  .toList();
        final last = matching.length == batchSize ? matching.last : rows.last;
        more = rows.length == scanSize || !identical(last, rows.last);
        cursor = (
          last.read<int>('anchor_order'),
          last.read<String>('cursor_group_id'),
        );
        // Grow the scan only for sparse hits. Each database turn and each
        // decoded page stay bounded even for an absent or very common word.
        if (prefilter != null) {
          scanSize = matching.length == batchSize ? batchSize : 256;
        }
        if (matching.isEmpty) return null;
        final ids = [for (final row in matching) row.read<String>('id')];
        final List<MessageRow> messages;
        if (prefilter == null) {
          messages = [
            for (final row in matching) _db.messageRows.map(row.data),
          ];
        } else {
          final headers = await (_db.select(
            _db.messageRows,
          )..where((m) => m.id.isIn(ids))).get();
          if (!current()) return null;
          final byId = {for (final row in headers) row.id: row};
          messages = [for (final id in ids) byId[id]!];
        }
        final parts = await _readMessageParts(ids);
        if (!current()) return null;
        final runs = await _readGenerationRuns(ids);
        if (!current()) return null;
        return (
          messages: messages,
          parts: parts,
          runs: runs,
          surfaces: await _genUiSearch.read(ids),
          prefilter: prefilter,
        );
      });
      if (!current()) return;
      if (page == null) continue;
      // Release the database before decoding attachment and tool payloads.
      // Missing card text is projected by the matcher for this page only.
      final batch =
          await (worker?.run(_hydrateFindPage, page) ??
              compute(_hydrateFindPage, page));
      if (batch == null || !current()) return;
      if (batch.isNotEmpty) yield batch;
    }
  }

  static String _possiblePreviewSql(ConversationFindPrefilter filter) {
    // Formatting can join the letters of a word. A basic Han character is
    // itself a necessary literal unless a decoder or card generates the text.
    // For other words, only rule out unmarked prose. Non-ASCII case-fold
    // substitutions are verified by the regular matcher.
    final possible = filter.ideographs
        ? """(${List.filled(filter.literals.length, 'instr(p.payload, ?)').join(' AND ')})
             OR ${List.filled(ConversationFindPrefilter.projectionMarkers.length, 'instr(p.payload, ?)').join(' OR ')}"""
        : """instr(lower(p.payload), ?) OR instr(p.payload, char(0))
             OR p.payload GLOB '*[^a-zA-Z0-9 .,!?\t\r\n\u0080-\u{10ffff}]*'
             ${filter.foldSources.isEmpty ? '' : 'OR p.payload GLOB ?'}""";
    // Only text parts contribute body text. Retained messages still load all
    // parts so the matcher can resolve citations and display order.
    return """
      m.is_streaming OR coalesce(m.translation, '') != ''
      OR EXISTS (SELECT 1 FROM message_part_rows p WHERE p.revision_id=m.id AND p.kind='text' AND
        CASE WHEN octet_length(p.payload) > ${ConversationFindPrefilter.maxSqlTextBytes}
               OR (p.ordinal > 0 AND EXISTS (SELECT 1 FROM message_part_rows prior
                 WHERE prior.revision_id=p.revision_id AND prior.ordinal<p.ordinal AND prior.kind='text'))
             THEN 1 ELSE ($possible) END)
    """;
  }

  static List<ConversationFindCandidate> _hydrateFindPage(_FindPage page) => [
    for (final message in _hydrateMessages(
      page.messages,
      page.parts,
      page.runs,
    ))
      if (page.prefilter?.mayMatchLargeBody(message) != false)
        ConversationFindCandidate(
          message,
          surfaces: page.surfaces[message.id] ?? const {},
        ),
  ];

  Future<Set<String>> getMessageIdsForGroups(
    String conversationId,
    Set<String> groupIds,
  ) async {
    if (groupIds.isEmpty) return const <String>{};
    final rows =
        await (_db.selectOnly(_db.messageRows)
              ..addColumns([_db.messageRows.id])
              ..where(
                _db.messageRows.conversationId.equals(conversationId) &
                    (_db.messageRows.groupId.isIn(groupIds) |
                        _db.messageRows.id.isIn(groupIds)),
              ))
            .get();
    return {for (final row in rows) row.read(_db.messageRows.id)!};
  }

  Future<List<QueryRow>> _readTimelineGroupPage(
    String conversationId,
    String condition,
    List<Variable<Object>> values,
    bool descending,
    int size, {
    String source = '',
  }) {
    final direction = descending ? 'DESC' : 'ASC';
    return _db
        .customSelect(
          '${source}SELECT g.group_id,g.anchor_order,g.version_count,t.group_count,'
          '${MessageTimelineIndex.selectedRevision('g')} AS revision_id '
          'FROM timeline_group_rows g '
          'JOIN timeline_state t ON t.conversation_id=g.conversation_id '
          'LEFT JOIN timeline_selection_rows s ON s.conversation_id=g.conversation_id AND s.group_id=g.group_id '
          'WHERE g.conversation_id = ?1 $condition '
          'ORDER BY g.anchor_order $direction,g.group_id $direction LIMIT ?',
          variables: [
            Variable<String>(conversationId),
            ...values,
            Variable<int>(size),
          ],
          readsFrom: {_db.messageRows, _db.conversationRows},
        )
        .get();
  }

  /// Visit selected dialogue newest first in a single snapshot. The first
  /// count fixes the logical cutoff; later pages seek from the prior anchor.
  Future<void> readSelectedMessageTextTail(
    String conversationId, {
    required int start,
    required int pageSize,
    required bool Function(Iterable<ChatMessageText>) visit,
  }) async {
    if (pageSize <= 0) return;
    await _timelineIndex.ensureConversation(conversationId);
    await _db.transaction(() async {
      final state = await _db
          .customSelect(
            'SELECT group_count FROM timeline_state WHERE conversation_id = ?',
            variables: [Variable<String>(conversationId)],
          )
          .getSingleOrNull();
      final total = state?.read<int>('group_count') ?? 0;
      var remaining = total - start.clamp(0, total);
      var cursor = <Variable<Object>>[];
      while (remaining > 0) {
        final page = await _readTimelineGroupPage(
          conversationId,
          cursor.isEmpty ? '' : 'AND (g.anchor_order,g.group_id)<(?,?)',
          cursor,
          true,
          remaining.clamp(1, pageSize),
        );
        if (page.isEmpty) return;
        final ids = [for (final row in page) row.read<String>('revision_id')];
        if (!visit(await getMessageTexts(ids))) return;
        remaining -= page.length;
        cursor = [
          Variable<int>(page.last.read<int>('anchor_order')),
          Variable<String>(page.last.read<String>('group_id')),
        ];
      }
    });
  }

  Future<LinearMessageWindow> loadLinearMessageWindow({
    required String conversationId,
    String? beforeRevisionId,
    String? afterRevisionId,
    String? aroundRevisionId,
    bool fromStart = false,
    int limit = 40,
  }) async {
    const empty = LinearMessageWindow(
      slots: [],
      totalSlotCount: 0,
      hasMoreBefore: false,
      hasMoreAfter: false,
    );
    if (limit <= 0) return empty;
    final cursors = [
      beforeRevisionId,
      afterRevisionId,
      aroundRevisionId,
    ].whereType<String>();
    if (cursors.length > 1 || (fromStart && cursors.isNotEmpty)) {
      throw ArgumentError('Only one linear message cursor may be supplied.');
    }
    final source = await _timelineSource(conversationId);
    Future<LinearMessageWindow> readWindow() async {
      Future<List<QueryRow>> readPage(
        String condition,
        List<Variable<Object>> values,
        bool descending,
        int size,
      ) => _readTimelineGroupPage(
        conversationId,
        condition,
        values,
        descending,
        size,
        source: source,
      );
      int index = 0;
      final int total;
      List<QueryRow> rows;
      if (cursors.isEmpty) {
        rows = await readPage('', [], !fromStart, limit);
        if (rows.isEmpty) return empty;
        total = rows.first.read<int>('group_count');
        if (!fromStart) {
          rows = rows.reversed.toList();
          index = total - rows.length;
        }
      } else {
        final cursor = await _db
            .customSelect(
              '${source}SELECT g.group_id,g.anchor_order,t.group_count FROM message_rows m '
              'JOIN timeline_group_rows g ON g.conversation_id=m.conversation_id AND g.group_id=COALESCE(m.group_id,m.id) '
              'JOIN timeline_state t ON t.conversation_id=g.conversation_id '
              'WHERE m.conversation_id=?1 AND m.id=?',
              variables: [
                Variable<String>(conversationId),
                Variable<String>(cursors.single),
              ],
            )
            .getSingleOrNull();
        if (cursor == null) return empty;
        total = cursor.read<int>('group_count');
        final cursorValues = <Variable<Object>>[
          Variable<int>(cursor.read<int>('anchor_order')),
          Variable<String>(cursor.read<String>('group_id')),
        ];
        // Count only the suffix for the normal tail/backward-page path. This
        // never hydrates history or performs window-function ranking/sorting.
        final suffix = await _db
            .customSelect(
              '${source}SELECT COUNT(*) AS n FROM timeline_group_rows WHERE conversation_id=?1 '
              'AND (anchor_order,group_id)>(?,?)',
              variables: [Variable<String>(conversationId), ...cursorValues],
            )
            .getSingle();
        final cursorIndex = total - suffix.read<int>('n') - 1;
        if (aroundRevisionId != null) {
          final before = (await readPage(
            'AND (g.anchor_order,g.group_id)<(?,?)',
            cursorValues,
            true,
            limit,
          )).reversed.toList();
          final after = await readPage(
            'AND (g.anchor_order,g.group_id)>=(?,?)',
            cursorValues,
            false,
            limit,
          );
          final candidates =
              <({QueryRow row, int index})>[
                for (var i = 0; i < before.length; i++)
                  (row: before[i], index: cursorIndex - before.length + i),
                for (var i = 0; i < after.length; i++)
                  (row: after[i], index: cursorIndex + i),
              ]..sort((a, b) {
                final distance = (a.index - cursorIndex).abs().compareTo(
                  (b.index - cursorIndex).abs(),
                );
                return distance == 0 ? a.index.compareTo(b.index) : distance;
              });
          final selected = candidates.take(limit).toList()
            ..sort((a, b) => a.index.compareTo(b.index));
          rows = selected.map((item) => item.row).toList();
          index = selected.first.index;
        } else if (beforeRevisionId != null) {
          rows = (await readPage(
            'AND (g.anchor_order,g.group_id)<(?,?)',
            cursorValues,
            true,
            limit,
          )).reversed.toList();
          index = cursorIndex - rows.length;
        } else {
          rows = await readPage(
            'AND (g.anchor_order,g.group_id)>(?,?)',
            cursorValues,
            false,
            limit,
          );
          index = cursorIndex + 1;
        }
      }
      if (rows.isEmpty) return empty;
      final slots = <LinearMessageWindowSlot>[
        for (var offset = 0; offset < rows.length; offset++)
          LinearMessageWindowSlot(
            groupId: rows[offset].read<String>('group_id'),
            revisionId: rows[offset].read<String>('revision_id'),
            versionCount: rows[offset].read<int>('version_count'),
            logicalIndex: index + offset,
          ),
      ];
      return LinearMessageWindow(
        slots: slots,
        totalSlotCount: total,
        hasMoreBefore: index > 0,
        hasMoreAfter: index + slots.length < total,
      );
    }

    // The first page and its count come from one SELECT. A Drift transaction
    // would acquire SQLite's write lock just to display an existing chat.
    return cursors.isEmpty ? readWindow() : _readSnapshot(readWindow);
  }

  Future<(LinearMessageWindow, List<ChatMessage>)> loadTimelineMessages({
    required String conversationId,
    String? beforeRevisionId,
    String? afterRevisionId,
    String? aroundRevisionId,
    required bool fromStart,
    required int limit,
  }) {
    Future<(LinearMessageWindow, List<ChatMessage>)> read() async {
      final window = await loadLinearMessageWindow(
        conversationId: conversationId,
        beforeRevisionId: beforeRevisionId,
        afterRevisionId: afterRevisionId,
        aroundRevisionId: aroundRevisionId,
        fromStart: fromStart,
        limit: limit,
      );
      final messages = await getMessagesByIds([
        for (final slot in window.slots) slot.revisionId,
      ]);
      return (window, messages);
    }

    // A writer can delete a selected revision between the header and body
    // queries. Hold the reader's WAL snapshot until both have been hydrated.
    return _readOnly ? _readSnapshot(read) : read();
  }

  Future<List<ChatMessage>> getMessagesByIds(
    List<String> ids, {
    bool background = false,
  }) async {
    if (ids.isEmpty) return const <ChatMessage>[];
    return _observer.measure(
      ChatDatabaseOperation.queryMessagesByIds,
      () async {
        final byId = <String, ChatMessage>{};
        // Compression can select an entire long history. Bound SQL parameters
        // and part hydration together instead of issuing one unbounded IN list.
        const batchSize = 900;
        for (var offset = 0; offset < ids.length; offset += batchSize) {
          final batch = ids.sublist(
            offset,
            (offset + batchSize).clamp(0, ids.length),
          );
          final rows = await (_db.select(
            _db.messageRows,
          )..where((t) => t.id.isIn(batch))).get();
          for (final message in await _messagesFromRowsWithParts(
            rows,
            background: background,
          )) {
            byId[message.id] = message;
          }
        }
        return [
          for (final id in ids)
            if (byId[id] != null) byId[id]!,
        ];
      },
      resultCount: (rows) => rows.length,
    );
  }

  Future<Map<String, int>> getFirstMessageIndicesForGroups(
    String conversationId,
    Iterable<String> groupIds,
  ) async {
    final ids = groupIds.where((id) => id.isNotEmpty).toSet();
    if (ids.isEmpty) return const <String, int>{};
    final group = _db.messageRows.groupId;
    final minOrder = _db.messageRows.messageOrder.min();
    final messageId = _db.messageRows.id;
    final rows =
        await (_db.selectOnly(_db.messageRows)
              ..addColumns([group, messageId, minOrder])
              ..where(
                _db.messageRows.conversationId.equals(conversationId) &
                    (group.isIn(ids) | messageId.isIn(ids)),
              )
              ..groupBy([group, messageId]))
            .get();
    return {
      for (final row in rows)
        if ((row.read(group) ?? row.read(messageId)) != null &&
            row.read(minOrder) != null)
          (row.read(group) ?? row.read(messageId))!: row.read(minOrder)!,
    };
  }

  Future<List<ChatMessage>> getMessageVersionHeaders(
    String conversationId,
    Iterable<String> groupIds,
  ) => _versionHeadersForGroups(
    conversationId,
    groupIds,
    'SELECT value FROM json_each(?2)',
  );

  Future<List<ChatMessage>> getVersionHeadersForRevisions(
    String conversationId,
    Set<String> revisionIds,
  ) => _versionHeadersForGroups(conversationId, revisionIds, '''
    SELECT DISTINCT COALESCE(m.group_id,m.id) FROM json_each(?2) ids
    CROSS JOIN message_rows m ON m.id=ids.value WHERE m.conversation_id=?1
  ''');

  /// Drive both indexed lookups from the requested groups. A revision whose
  /// group_id is null can still anchor siblings whose group_id is its id.
  Future<List<ChatMessage>> _versionHeadersForGroups(
    String conversationId,
    Iterable<String> ids,
    String groupQuery,
  ) async {
    if (ids.isEmpty) return const [];
    const columns =
        'm.id,m.role,m.timestamp,m.group_id,m.version,m.message_order';
    final rows = await _db
        .customSelect(
          '''
WITH groups(id) AS MATERIALIZED ($groupQuery)
SELECT $columns FROM groups g CROSS JOIN message_rows m
  ON m.conversation_id=?1 AND m.group_id=g.id
UNION ALL
SELECT $columns FROM groups g CROSS JOIN message_rows m ON m.id=g.id
WHERE m.conversation_id=?1 AND m.group_id IS NULL
ORDER BY message_order
''',
          variables: [
            Variable<String>(conversationId),
            Variable<String>(jsonEncode(ids.toSet().toList())),
          ],
          readsFrom: {_db.messageRows},
        )
        .get();
    return [
      for (final row in rows)
        ChatMessage(
          id: row.read<String>('id'),
          conversationId: conversationId,
          role: row.read<String>('role'),
          content: '',
          timestamp: _dateTimeFromSqlite(row.data['timestamp']),
          groupId: row.readNullable<String>('group_id'),
          version: row.read<int>('version'),
        )..hydrateStorageOrder(row.read<int>('message_order')),
    ];
  }

  Future<bool> messageVersionExists(
    String conversationId,
    String groupId,
    int version,
  ) async {
    final row = await _db
        .customSelect(
          'SELECT EXISTS(SELECT 1 FROM message_rows WHERE conversation_id=? AND group_id=? AND version=? '
          'UNION ALL SELECT 1 FROM message_rows WHERE conversation_id=? AND id=? AND group_id IS NULL AND version=?) AS found',
          variables: [
            Variable<String>(conversationId),
            Variable<String>(groupId),
            Variable<int>(version),
            Variable<String>(conversationId),
            Variable<String>(groupId),
            Variable<int>(version),
          ],
        )
        .getSingle();
    return row.read<int>('found') != 0;
  }

  Future<List<ChatMessage>> getMessagesForGroups(
    String conversationId,
    Iterable<String> groupIds,
  ) async {
    final ids = groupIds.where((id) => id.isNotEmpty).toSet();
    if (ids.isEmpty) return const <ChatMessage>[];
    return _observer.measure(
      ChatDatabaseOperation.queryMessagesForGroups,
      () async {
        final rows =
            await (_db.select(_db.messageRows)
                  ..where(
                    (t) =>
                        t.conversationId.equals(conversationId) &
                        (t.groupId.isIn(ids) | t.id.isIn(ids)),
                  )
                  ..orderBy([(t) => OrderingTerm.asc(t.messageOrder)]))
                .get();
        return _messagesFromRowsWithParts(rows);
      },
      resultCount: (rows) => rows.length,
    );
  }

  Future<List<String>> getMessageIds(String conversationId) async {
    return _observer.measure(ChatDatabaseOperation.queryMessageIds, () async {
      final rows =
          await (_db.selectOnly(_db.messageRows)
                ..addColumns([_db.messageRows.id])
                ..where(_db.messageRows.conversationId.equals(conversationId))
                ..orderBy([OrderingTerm.asc(_db.messageRows.messageOrder)]))
              .get();
      return rows
          .map((row) => row.read(_db.messageRows.id)!)
          .toList(growable: false);
    }, resultCount: (rows) => rows.length);
  }

  @Deprecated('legacy/test only; rewrites the complete conversation order')
  Future<void> updateMessageOrder(
    String conversationId,
    List<String> messageIds,
  ) async {
    await _db.transaction(() async {
      await _rewriteMessageOrder(conversationId, messageIds);
    });
  }

  /// Searches conversations for [tokens].
  ///
  /// [conversationId] restricts the search to one conversation and
  /// [excludeConversationId] omits one. Both are applied in SQL rather than by
  /// the caller, because the candidate `LIMIT` is global: a conversation whose
  /// matches rank below the cut would otherwise be filtered down to nothing.
  ///
  /// When [assistantId] is non-empty, only that assistant's conversations and
  /// unowned (`assistant_id IS NULL`) chats are included. The predicate uses
  /// `idx_conversations_assistant`; NULL rows stay visible so pre-ownership
  /// history is not dropped.
  Future<List<ConversationSearchMatch>> searchConversationMatches({
    required List<String> tokens,
    int limit = 200,
    int candidateMultiplier = 8,
    bool includeAllRevisions = false,
    String? conversationId,
    String? excludeConversationId,
    String? assistantId,
    Set<String> excludedConversationIds = const {},
  }) {
    return _observer.measure(
      ChatDatabaseOperation.querySearch,
      () => _searchConversationMatches(
        tokens: tokens,
        limit: limit,
        candidateMultiplier: candidateMultiplier,
        includeAllRevisions: includeAllRevisions,
        conversationId: conversationId,
        excludeConversationId: excludeConversationId,
        assistantId: assistantId,
        excludedConversationIds: excludedConversationIds,
      ),
      resultCount: (rows) => rows.length,
    );
  }

  Future<List<ConversationSearchMatch>> _searchConversationMatches({
    required List<String> tokens,
    required int limit,
    required int candidateMultiplier,
    required bool includeAllRevisions,
    String? conversationId,
    String? excludeConversationId,
    String? assistantId,
    required Set<String> excludedConversationIds,
  }) async {
    final cleanTokens = tokens
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
    if (cleanTokens.isEmpty || limit <= 0) return const [];
    final tokenJson = MessageSearchIndex.tokenBindings(
      cleanTokens,
      prefix: false,
    );
    if (tokenJson == null) return const [];
    await messageSearch.catchUp();
    await _genUiSearch.ensure();
    Future<List<ConversationSearchMatch>> read() => _db.transaction(() async {
      final scopeArgs = <Variable>[];
      var scopeSql = 'AND ${MessageSearchIndex.unarchivedSql}';
      if (conversationId != null && conversationId.isNotEmpty) {
        scopeSql += ' AND c.id = ?';
        scopeArgs.add(Variable<String>(conversationId));
      } else if (excludeConversationId != null &&
          excludeConversationId.isNotEmpty) {
        scopeSql += ' AND c.id <> ?';
        scopeArgs.add(Variable<String>(excludeConversationId));
      }
      if (conversationId == null || conversationId.isEmpty) {
        scopeSql +=
            " AND (CASE WHEN json_valid(c.extras_json) THEN json_type(c.extras_json, '\$.subagent') END) IS NULL";
      }
      if (assistantId != null && assistantId.isNotEmpty) {
        scopeSql += ' AND (c.assistant_id = ? OR c.assistant_id IS NULL)';
        scopeArgs.add(Variable<String>(assistantId));
      }
      if (excludedConversationIds.isNotEmpty) {
        scopeSql += ' AND c.id NOT IN (SELECT value FROM json_each(?))';
        scopeArgs.add(
          Variable<String>(jsonEncode(excludedConversationIds.toList())),
        );
      }
      final candidateLimit = (limit * candidateMultiplier)
          .clamp(limit, 2000)
          .toInt();
      final query =
          '''
      WITH selections AS (
        SELECT c.id AS conversation_id, j.key AS group_id, CAST(j.value AS INTEGER) AS selected_version
        FROM conversation_rows c, json_each(c.version_selections_json) j
      ), visible_groups AS (
        SELECT m.conversation_id, COALESCE(m.group_id,m.id) AS group_id,
          MAX(m.version) AS max_version,
          COALESCE(MAX(CASE WHEN m.version=s.selected_version THEN m.version END), MAX(m.version)) AS selected_version
        FROM message_rows m LEFT JOIN selections s
          ON s.conversation_id=m.conversation_id AND s.group_id=COALESCE(m.group_id,m.id)
        GROUP BY m.conversation_id, COALESCE(m.group_id,m.id)
      ), ${MessageSearchIndex.tokensCte}, token_hits AS (
        SELECT h.token_index, h.revision_id FROM (${MessageSearchIndex.hitsSql}) h
        JOIN message_rows hm ON hm.id = h.revision_id WHERE hm.is_streaming = 0
      )
      SELECT c.id AS conversation_id, c.title AS conversation_title, c.updated_at,
        m.id AS message_id, m.role AS message_role, m.group_id, m.version,
        (SELECT GROUP_CONCAT(payload, '') FROM (
          SELECT px.payload FROM message_part_rows px WHERE px.revision_id=m.id AND px.kind='text' ORDER BY px.ordinal
        )) AS message_content,
        v.selected_version, v.max_version
      FROM conversation_rows c
      LEFT JOIN message_rows m ON m.conversation_id=c.id AND m.role IN ('user','assistant')
        AND m.id IN (SELECT revision_id FROM token_hits)
        ${includeAllRevisions ? '' : 'AND EXISTS (SELECT 1 FROM visible_groups visible WHERE visible.conversation_id=m.conversation_id AND visible.group_id=COALESCE(m.group_id,m.id) AND visible.selected_version=m.version)'}
      LEFT JOIN visible_groups v ON v.conversation_id=m.conversation_id AND v.group_id=COALESCE(m.group_id,m.id)
      WHERE NOT EXISTS (
        SELECT 1 FROM tokens t WHERE NOT (LOWER(c.title) LIKE t.pattern ESCAPE '\\' OR EXISTS (
          SELECT 1 FROM token_hits h JOIN message_rows mx ON mx.id=h.revision_id
          WHERE h.token_index=t.token_index AND mx.conversation_id=c.id AND mx.role IN ('user','assistant')
            ${includeAllRevisions ? '' : 'AND EXISTS (SELECT 1 FROM visible_groups v WHERE v.conversation_id=mx.conversation_id AND v.group_id=COALESCE(mx.group_id,mx.id) AND v.selected_version=mx.version)'}
        ))
      ) $scopeSql
      ORDER BY c.updated_at DESC, c.id, m.message_order ASC, m.id
      LIMIT ? OFFSET ?
    ''';
      final matches = <ConversationSearchMatch>[];
      var group =
          <({ConversationSearchMatch match, Set<String> tokens, int order})>[];
      var groupTokens = <String>{};
      var counts = <String, int>{};
      String? groupId;
      ConversationSearchMatch? titleCandidate;
      var groupHasUi = false;
      var order = 0;
      bool coversTokens() => cleanTokens.every(groupTokens.contains);
      void finishGroup() {
        if (!groupHasUi || coversTokens()) {
          final evidence = Set<String>.unmodifiable(groupTokens);
          final selected =
              (groupHasUi ? group.where((row) => row.tokens.isNotEmpty) : group)
                  .toList()
                ..sort((a, b) => a.order.compareTo(b.order));
          if (selected.isEmpty &&
              titleCandidate != null &&
              cleanTokens.every(
                titleCandidate!.conversationTitle.toLowerCase().contains,
              )) {
            matches.add(titleCandidate!.withVerifiedTokens(evidence));
          } else {
            matches.addAll(
              selected
                  .take(candidateLimit - matches.length)
                  .map((row) => row.match.withVerifiedTokens(evidence)),
            );
          }
        }
        group = [];
        groupTokens = {};
        counts = {};
        titleCandidate = null;
        groupHasUi = false;
      }

      void retain(ConversationSearchMatch match, Set<String> hits) {
        final row = (match: match, tokens: hits, order: order++);
        final capacity = candidateLimit - matches.length;
        if (group.length < capacity) {
          group.add(row);
        } else {
          final empty = hits.isEmpty
              ? -1
              : group.lastIndexWhere((old) => old.tokens.isEmpty);
          if (empty < 0 && hits.every(counts.containsKey)) return;
          // Replace a redundant snippet with new keyword evidence, without
          // retaining an unbounded conversation or solving set cover.
          final index = empty >= 0
              ? empty
              : group.lastIndexWhere(
                  (old) => old.tokens.every(
                    (t) => (counts[t] ?? 0) > 1 || hits.contains(t),
                  ),
                );
          if (index < 0) return;
          for (final token in group[index].tokens) {
            final count = counts[token]! - 1;
            if (count == 0) {
              counts.remove(token);
            } else {
              counts[token] = count;
            }
          }
          group[index] = row;
        }
        for (final token in hits) {
          counts[token] = (counts[token] ?? 0) + 1;
        }
      }

      var offset = 0;
      // Raw FTS can nominate source-only symbols. Page it in bounded batches so
      // discarded DSL rows do not consume the final visible candidate budget.
      // Coverage is independent of retained snippets: all visible sources
      // contribute to AND before the final bounded candidates are returned.
      while (matches.length < candidateLimit) {
        final rows = await _db
            .customSelect(
              query,
              variables: [
                Variable<String>(tokenJson),
                ...scopeArgs,
                const Variable<int>(64),
                Variable<int>(offset),
              ],
            )
            .get();
        if (rows.isEmpty) {
          finishGroup();
          break;
        }
        offset += rows.length;
        final uiText = await _searchTextForCandidates({
          for (final row in rows)
            if (row.readNullable<String>('message_role') == 'assistant' &&
                (row
                        .readNullable<String>('message_content')
                        ?.contains('kelivo-ui') ??
                    false))
              row.read<String>('message_id'),
        }, hideInternalBlocks: true);
        for (final row in rows) {
          final conversation = row.read<String>('conversation_id');
          if (groupId != conversation) {
            finishGroup();
            if (matches.length >= candidateLimit) break;
            groupId = conversation;
          }
          final messageId = row.readNullable<String>('message_id');
          final projected = uiText[messageId];
          final isUi = projected?.surfaces.isNotEmpty == true;
          groupHasUi |= isUi;
          final raw = row.readNullable<String>('message_content');
          final searchable =
              projected?.text ??
              (raw == null ? null : stripHiddenSearchBlocks(raw));
          final title = row.read<String>('conversation_title');
          final titleHits = cleanTokens
              .where(title.toLowerCase().contains)
              .toSet();
          final visibleHits = cleanTokens
              .where((searchable ?? '').toLowerCase().contains)
              .toSet();
          groupTokens.addAll(titleHits);
          groupTokens.addAll(visibleHits);
          final updated = _dateTimeFromSqlite(row.read<int>('updated_at'));
          titleCandidate ??= ConversationSearchMatch(
            conversationId: conversation,
            conversationTitle: title,
            updatedAt: updated,
            versionSelections: const {},
            messageId: null,
            messageContent: null,
            searchableText: null,
            messageRole: null,
            groupId: null,
            version: null,
            maxVersion: null,
          );
          if (messageId == null || (isUi && visibleHits.isEmpty)) continue;
          final rawGroupId = row.readNullable<String>('group_id');
          final effectiveGroupId = rawGroupId ?? messageId;
          final selectedVersion = row.readNullable<int>('selected_version');
          retain(
            ConversationSearchMatch(
              conversationId: conversation,
              conversationTitle: title,
              updatedAt: updated,
              versionSelections: selectedVersion == null
                  ? const {}
                  : {effectiveGroupId: selectedVersion},
              messageId: messageId,
              messageContent: raw,
              searchableText: searchable,
              matchedSurfaceKey: projected?.matchedSurface(cleanTokens),
              messageRole: row.readNullable<String>('message_role'),
              groupId: rawGroupId,
              version: row.readNullable<int>('version'),
              maxVersion: row.readNullable<int>('max_version'),
            ),
            visibleHits,
          );
          final publishable = groupHasUi
              ? group.where((row) => row.tokens.isNotEmpty).length
              : group.length;
          if (publishable >= candidateLimit - matches.length &&
              coversTokens()) {
            finishGroup();
            break;
          }
        }
      }
      return matches;
    });
    return _genUiSearch.retryOnFtsCorruption(read);
  }

  /// Newest visible messages containing every one of [tokens].
  ///
  /// Searches whatever is indexed so far; call [MessageSearchIndex.catchUp]
  /// on [messageSearch] to finish indexing.
  Future<List<MessageSearchHit>> searchMessages({
    required List<String> tokens,
    Set<String>? assistantIds,
    Set<String> excludedConversationIds = const {},
    int limit = 2000,
  }) async {
    await messageSearch.ensureInstalled();
    await _genUiSearch.ensure();
    return _observer.measure(
      ChatDatabaseOperation.querySearch,
      () => _genUiSearch.retryOnFtsCorruption(
        () => messageSearch.search(
          tokens: tokens,
          assistantIds: assistantIds,
          excludedConversationIds: excludedConversationIds,
          limit: limit,
        ),
      ),
      resultCount: (rows) => rows.length,
    );
  }

  Future<Map<String, UiSearchText>> _searchTextForCandidates(
    Set<String> ids, {
    bool hideInternalBlocks = false,
  }) async {
    final result = <String, UiSearchText>{};
    final values = ids.toList();
    for (var from = 0; from < values.length; from += 32) {
      final batch = values.skip(from).take(32).toList();
      final messages = await getMessagesByIds(batch);
      final cached = await _genUiSearch.read(batch);
      for (final message in messages) {
        result[message.id] = uiSearchableText(
          message,
          cached[message.id] ?? const {},
          ordinaryText: hideInternalBlocks ? stripHiddenSearchBlocks : null,
        );
      }
    }
    return result;
  }

  Future<void> registerAsset({
    required String id,
    required String contentHash,
    required String path,
    required int byteSize,
    int? width,
    int? height,
    String? thumbnailPath,
    DateTime? createdAt,
  }) async {
    final timestamp = (createdAt ?? DateTime.now()).microsecondsSinceEpoch;
    await _db.customStatement(
      '''
      INSERT INTO asset_rows(
        id, content_hash, path, byte_size, width, height, thumbnail_path,
        created_at, last_referenced_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        content_hash = excluded.content_hash,
        extras_json = CASE WHEN asset_rows.path != excluded.path THEN
          json_set(asset_rows.extras_json, '\$.localPaths',
            json((SELECT json_group_array(value) FROM (
              SELECT DISTINCT value FROM json_each(
                coalesce(json_extract(asset_rows.extras_json, '\$.localPaths'), '[]'))
              UNION SELECT asset_rows.path)))) ELSE asset_rows.extras_json END,
        path = excluded.path,
        byte_size = excluded.byte_size,
        width = excluded.width,
        height = excluded.height,
        thumbnail_path = excluded.thumbnail_path;
    ''',
      [
        id,
        contentHash,
        path,
        byteSize,
        width,
        height,
        thumbnailPath,
        timestamp,
        timestamp,
      ],
    );
  }

  Future<void> linkMessageAsset({
    required String conversationId,
    required String revisionId,
    required String assetId,
    required String kind,
  }) async {
    await _db.transaction(() async {
      await _db.customStatement(
        '''
        INSERT OR IGNORE INTO message_asset_rows(
          conversation_id, revision_id, asset_id, kind
        ) VALUES (?, ?, ?, ?);
      ''',
        [conversationId, revisionId, assetId, kind],
      );
      await _db.customStatement(
        'UPDATE asset_rows SET last_referenced_at = '
        'MAX(last_referenced_at + 1, ?) WHERE id = ?;',
        [DateTime.now().microsecondsSinceEpoch, assetId],
      );
      await _db.customStatement(
        'DELETE FROM asset_gc_rows WHERE asset_id = ?;',
        [assetId],
      );
    });
  }

  Future<void> replaceMessageAssetReferences({
    required String conversationId,
    required String revisionId,
    required List<MessageAssetRegistration> assets,
  }) async {
    await _db.transaction(() async {
      await _db.customStatement(
        'DELETE FROM message_asset_rows WHERE revision_id = ?;',
        [revisionId],
      );
      final now = DateTime.now().microsecondsSinceEpoch;
      for (final asset in assets) {
        await _db.customStatement(
          '''
          INSERT INTO asset_rows(
            id, content_hash, path, byte_size, width, height, thumbnail_path,
            created_at, last_referenced_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
          ON CONFLICT(id) DO UPDATE SET
        extras_json = CASE WHEN asset_rows.path != excluded.path THEN
          json_set(asset_rows.extras_json, '\$.localPaths',
            json((SELECT json_group_array(value) FROM (
              SELECT DISTINCT value FROM json_each(
                coalesce(json_extract(asset_rows.extras_json, '\$.localPaths'), '[]'))
              UNION SELECT asset_rows.path)))) ELSE asset_rows.extras_json END,
            path = excluded.path,
            byte_size = excluded.byte_size,
            width = excluded.width,
            height = excluded.height,
            thumbnail_path = excluded.thumbnail_path,
            last_referenced_at = MAX(
              asset_rows.last_referenced_at + 1,
              excluded.last_referenced_at
            );
        ''',
          [
            asset.assetId,
            asset.contentHash,
            asset.path,
            asset.byteSize,
            asset.width,
            asset.height,
            asset.thumbnailPath,
            now,
            now,
          ],
        );
        await _db.customStatement(
          '''
          INSERT OR IGNORE INTO message_asset_rows(
            conversation_id, revision_id, asset_id, kind
          ) VALUES (?, ?, ?, ?);
        ''',
          [conversationId, revisionId, asset.assetId, asset.kind],
        );
        await _db.customStatement(
          'DELETE FROM asset_gc_rows WHERE asset_id = ?;',
          [asset.assetId],
        );
      }
      await _db.customStatement(
        'DELETE FROM asset_reference_dirty_rows WHERE revision_id = ?;',
        [revisionId],
      );
    });
  }

  Future<void> unlinkMessageAsset({
    required String revisionId,
    required String assetId,
  }) async {
    await _db.customStatement(
      'DELETE FROM message_asset_rows WHERE revision_id = ? AND asset_id = ?;',
      [revisionId, assetId],
    );
  }

  Future<bool> hasTrackedAssets() async =>
      await _db
          .customSelect('SELECT 1 FROM asset_rows LIMIT 1')
          .getSingleOrNull() !=
      null;

  Future<int> getAttachmentRetentionDays() async => AttachmentRetention.days(
    await BusinessRepository(
      _db,
    ).getPreference(AttachmentRetention.preferenceKey),
  );

  /// Shift queued deadlines by the policy change, preserving time already spent
  /// waiting. Apply the policy atomically before scheduling new candidates.
  Future<void> applyAttachmentRetention(int days) => _db.transaction(() async {
    const key = 'asset_gc_retention_days';
    final row = await (_db.select(
      _db.chatStorageMetaRows,
    )..where((row) => row.key.equals(key))).getSingleOrNull();
    final previous = AttachmentRetention.days(int.tryParse(row?.value ?? ''));
    if (previous != days) {
      await _db.customStatement(
        'UPDATE asset_gc_rows SET not_before = not_before + ?, '
        'generation = generation + 1;',
        [Duration(days: days - previous).inMicroseconds],
      );
    }
    await _db
        .into(_db.chatStorageMetaRows)
        .insertOnConflictUpdate(
          ChatStorageMetaRowsCompanion.insert(key: key, value: '$days'),
        );
  });

  Future<int> scheduleUnreferencedAssetGc({required DateTime notBefore}) async {
    await _db.customStatement(
      '''
      INSERT OR IGNORE INTO asset_gc_rows(
        asset_id, not_before, attempts, generation
      )
      SELECT a.id, ?, 0, a.last_referenced_at FROM asset_rows a
      WHERE NOT EXISTS (
        SELECT 1 FROM message_asset_rows r WHERE r.asset_id = a.id
      );
    ''',
      [notBefore.microsecondsSinceEpoch],
    );
    final row = await _db
        .customSelect('SELECT changes() AS changed;')
        .getSingle();
    return row.read<int>('changed');
  }

  Future<bool> hasActiveGenerations() async =>
      await _db
          .customSelect(
            'SELECT 1 FROM message_rows WHERE is_streaming = 1 LIMIT 1;',
          )
          .getSingleOrNull() !=
      null;

  Future<bool> hasDueAssetGc() async =>
      await _db
          .customSelect(
            'SELECT 1 FROM asset_gc_rows WHERE not_before <= ? LIMIT 1;',
            variables: [
              Variable<int>(DateTime.now().toUtc().microsecondsSinceEpoch),
            ],
          )
          .getSingleOrNull() !=
      null;

  Future<List<AssetGcCandidate>> claimAssetGc({
    required DateTime now,
    int limit = 50,
    @visibleForTesting int maxScan = 500,
    bool generationActive = false,
    Set<String> protectedPaths = const {},
  }) async {
    if (limit <= 0) return const <AssetGcCandidate>[];
    return _db.transaction(() async {
      if (generationActive || await hasActiveGenerations()) {
        return const <AssetGcCandidate>[];
      }
      final heldPaths = jsonEncode(protectedPaths.toList());
      const heldFilter =
          "AND NOT EXISTS (SELECT 1 FROM json_each(?) held "
          "WHERE held.value = a.path OR held.value IN "
          "(SELECT value FROM json_each(a.extras_json, '\$.localPaths')))";
      // Page candidates with keyset pagination, then ask SQLite once per page
      // whether any dirty text references those paths (set-based instr). Never
      // pull the full dirty payload corpus into Dart.
      final ids = <String>[];
      final protectedIds = <String>[];
      var scanned = 0;
      const pageSize = 50;
      int? cursorNotBefore;
      String? cursorAssetId;

      while (ids.length < limit && scanned < maxScan) {
        final List<QueryRow> dueRows;
        if (cursorNotBefore == null) {
          dueRows = await _db
              .customSelect(
                '''
            SELECT g.asset_id, a.path, g.not_before FROM asset_gc_rows g
            JOIN asset_rows a ON a.id = g.asset_id
            WHERE g.not_before <= ?
              $heldFilter
              AND NOT EXISTS (
                SELECT 1 FROM message_asset_rows r
                WHERE r.asset_id = g.asset_id
              )
            ORDER BY g.not_before, g.asset_id
            LIMIT ?;
          ''',
                variables: [
                  Variable<int>(now.microsecondsSinceEpoch),
                  Variable<String>(heldPaths),
                  Variable<int>(pageSize),
                ],
              )
              .get();
        } else {
          dueRows = await _db
              .customSelect(
                '''
            SELECT g.asset_id, a.path, g.not_before FROM asset_gc_rows g
            JOIN asset_rows a ON a.id = g.asset_id
            WHERE g.not_before <= ?
              $heldFilter
              AND NOT EXISTS (
                SELECT 1 FROM message_asset_rows r
                WHERE r.asset_id = g.asset_id
              )
              AND (
                g.not_before > ?
                OR (g.not_before = ? AND g.asset_id > ?)
              )
            ORDER BY g.not_before, g.asset_id
            LIMIT ?;
          ''',
                variables: [
                  Variable<int>(now.microsecondsSinceEpoch),
                  Variable<String>(heldPaths),
                  Variable<int>(cursorNotBefore),
                  Variable<int>(cursorNotBefore),
                  Variable<String>(cursorAssetId!),
                  Variable<int>(pageSize),
                ],
              )
              .get();
        }
        if (dueRows.isEmpty) break;

        final page = <({String id, String path, int notBefore})>[];
        for (final row in dueRows) {
          if (scanned >= maxScan) break;
          scanned += 1;
          final assetId = row.read<String>('asset_id');
          final path = row.read<String>('path');
          final notBefore = row.read<int>('not_before');
          cursorNotBefore = notBefore;
          cursorAssetId = assetId;
          page.add((id: assetId, path: path, notBefore: notBefore));
        }
        if (page.isEmpty) break;

        final protected = await _dirtyPartProtectedAssetIds(page);
        for (final item in page) {
          if (ids.length >= limit) break;
          if (protected.contains(item.id)) {
            protectedIds.add(item.id);
            continue;
          }
          ids.add(item.id);
        }
        if (dueRows.length < pageSize) break;
      }

      if (protectedIds.isNotEmpty) {
        final deferUntil = now
            .add(const Duration(hours: 6))
            .microsecondsSinceEpoch;
        final placeholders = List.filled(protectedIds.length, '?').join(',');
        await _db.customStatement(
          'UPDATE asset_gc_rows SET not_before = ? '
          'WHERE asset_id IN ($placeholders);',
          [deferUntil, ...protectedIds],
        );
      }

      if (ids.isEmpty) return const <AssetGcCandidate>[];
      for (final id in ids) {
        await _db.customStatement(
          'UPDATE asset_gc_rows SET attempts = attempts + 1, '
          'generation = generation + 1 WHERE asset_id = ?;',
          [id],
        );
      }
      final rows = await _db.customSelect(
        '''
            SELECT a.id, a.path, a.thumbnail_path, a.byte_size, a.extras_json, g.generation
            FROM asset_gc_rows g JOIN asset_rows a ON a.id = g.asset_id
            WHERE a.id IN (${List.filled(ids.length, '?').join(',')})
            ORDER BY g.not_before, a.id;
          ''',
        variables: ids.map(Variable<String>.new).toList(growable: false),
      ).get();
      return [
        for (final row in rows)
          AssetGcCandidate(
            assetId: row.read<String>('id'),
            path: row.read<String>('path'),
            thumbnailPath: row.readNullable<String>('thumbnail_path'),
            byteSize: row.read<int>('byte_size'),
            generation: row.read<int>('generation'),
            additionalPaths: assetLocalPaths(row.read<String>('extras_json')),
          ),
      ];
    });
  }

  // Start with revisions awaiting asset indexing. An ordinary JOIN can scan
  // every message part per candidate even when the dirty table is empty.
  static const _dirtyAssetPartsJoin =
      'FROM asset_reference_dirty_rows d '
      'CROSS JOIN message_part_rows p ON p.revision_id = d.revision_id';

  /// Set-based dirty-part protection for a candidate page.
  ///
  /// A never-registered malformed attachment whose raw payload no longer
  /// contains its path (for example, a non-string `uri`) cannot be protected
  /// here and may be collected. We accept that residual loss window because a
  /// global malformed-part interlock would let one corrupt row disable all
  /// asset GC indefinitely and cause unbounded disk growth.
  Future<Set<String>> _dirtyPartProtectedAssetIds(
    List<({String id, String path, int notBefore})> page,
  ) async {
    if (page.isEmpty) return const <String>{};
    final tuples = List.filled(page.length, '(?, ?, ?, ?, ?)').join(', ');
    final variables = <Variable<Object>>[];
    for (final item in page) {
      final pathForm = item.path.isEmpty ? ' ' : item.path;
      final altForm = _alternateAssetPathForm(pathForm);
      final jsonPathForm = _jsonEscapedPathForm(pathForm);
      final jsonAltForm = _jsonEscapedPathForm(altForm);
      variables
        ..add(Variable<String>(item.id))
        ..add(Variable<String>(pathForm))
        ..add(Variable<String>(altForm))
        ..add(Variable<String>(jsonPathForm))
        ..add(Variable<String>(jsonAltForm));
    }
    final rows = await _db.customSelect('''
          WITH candidates(
            asset_id, path_form, alt_form, json_path_form, json_alt_form
          ) AS (
            VALUES $tuples
          )
          SELECT DISTINCT c.asset_id AS asset_id
          FROM candidates c
          WHERE EXISTS (
            SELECT 1
            $_dirtyAssetPartsJoin
            WHERE p.kind IN ('text', 'image', 'file', 'tool_call')
              AND (
                instr(p.payload, c.path_form) > 0
                OR instr(p.payload, c.alt_form) > 0
                OR instr(p.payload, c.json_path_form) > 0
                OR instr(p.payload, c.json_alt_form) > 0
              )
          );
        ''', variables: variables).get();
    return {for (final row in rows) row.read<String>('asset_id')};
  }

  /// Keep an active appearance asset out of the next bounded GC batch so it
  /// cannot repeatedly displace other files that are ready for collection.
  Future<void> deferAssetGc(
    AssetGcCandidate candidate, {
    required DateTime notBefore,
  }) => _db.customStatement(
    'UPDATE asset_gc_rows SET not_before = ?, generation = generation + 1 '
    'WHERE asset_id = ? AND generation = ?;',
    [notBefore.microsecondsSinceEpoch, candidate.assetId, candidate.generation],
  );

  Future<bool> isAssetGcClaimStillValid(AssetGcCandidate candidate) async {
    if (await hasActiveGenerations()) return false;
    if ((await _dirtyPartProtectedAssetIds([
      for (final path in candidate.additionalPaths)
        (id: candidate.assetId, path: path, notBefore: 0),
    ])).isNotEmpty) {
      return false;
    }
    final pathForm = candidate.path.isEmpty ? ' ' : candidate.path;
    final altForm = _alternateAssetPathForm(pathForm);
    final jsonPathForm = _jsonEscapedPathForm(pathForm);
    final jsonAltForm = _jsonEscapedPathForm(altForm);
    final row = await _db
        .customSelect(
          '''
          SELECT 1 AS valid FROM asset_gc_rows g
          WHERE g.asset_id = ? AND g.generation = ?
            AND NOT EXISTS (
              SELECT 1 FROM message_asset_rows r
              WHERE r.asset_id = g.asset_id
            )
            AND NOT EXISTS (
              SELECT 1 $_dirtyAssetPartsJoin
              WHERE p.kind IN ('text', 'image', 'file', 'tool_call')
                AND (
                  instr(p.payload, ?) > 0 OR instr(p.payload, ?) > 0
                  OR instr(p.payload, ?) > 0 OR instr(p.payload, ?) > 0
                )
            )
          LIMIT 1;
        ''',
          variables: [
            Variable<String>(candidate.assetId),
            Variable<int>(candidate.generation),
            Variable<String>(pathForm),
            Variable<String>(altForm),
            Variable<String>(jsonPathForm),
            Variable<String>(jsonAltForm),
          ],
        )
        .getSingleOrNull();
    return row != null;
  }

  Future<bool> completeAssetGc({
    required String assetId,
    required int expectedGeneration,
    required String path,
    DateTime? completedAt,
    List<String> additionalPaths = const [],
  }) async {
    // Dirty-part protection must match either stored form. Never pass '' —
    // instr(x, '') is always true and would stall GC forever.
    final pathForm = path.isEmpty ? ' ' : path;
    final altForm = _alternateAssetPathForm(pathForm);
    final jsonPathForm = _jsonEscapedPathForm(pathForm);
    final jsonAltForm = _jsonEscapedPathForm(altForm);
    return _db.transaction(() async {
      if (await hasActiveGenerations()) return false;

      if ((await _dirtyPartProtectedAssetIds([
        for (final path in additionalPaths)
          (id: assetId, path: path, notBefore: 0),
      ])).isNotEmpty) {
        return false;
      }

      final claim = await _db
          .customSelect(
            '''
            SELECT 1 AS valid FROM asset_gc_rows g
            WHERE g.asset_id = ? AND g.generation = ?
              AND NOT EXISTS (
                SELECT 1 FROM message_asset_rows r
                WHERE r.asset_id = g.asset_id
              )
              AND NOT EXISTS (
                SELECT 1 $_dirtyAssetPartsJoin
                WHERE p.kind IN ('text', 'image', 'file', 'tool_call')
                  AND (
                    instr(p.payload, ?) > 0 OR instr(p.payload, ?) > 0
                    OR instr(p.payload, ?) > 0 OR instr(p.payload, ?) > 0
                  )
              )
            LIMIT 1;
          ''',
            variables: [
              Variable<String>(assetId),
              Variable<int>(expectedGeneration),
              Variable<String>(pathForm),
              Variable<String>(altForm),
              Variable<String>(jsonPathForm),
              Variable<String>(jsonAltForm),
            ],
          )
          .getSingleOrNull();
      if (claim == null) return false;
      await _db.customStatement('DELETE FROM asset_rows WHERE id = ?;', [
        assetId,
      ]);
      final changed =
          (await _db.customSelect('SELECT changes() AS changed;').getSingle())
              .read<int>('changed');
      if (changed == 0) return false;
      await _db.customStatement(
        '''
        INSERT INTO gc_audit_rows(kind, entity_id, completed_at)
        VALUES ('asset', ?, ?);
      ''',
        [assetId, (completedAt ?? DateTime.now()).microsecondsSinceEpoch],
      );
      return true;
    });
  }

  Future<void> _invalidateEmptyAcknowledgement() async {
    final file = _databaseFile;
    if (file != null) {
      await EmptyDatabaseRecoveryGuard.invalidate(file.parent);
    }
  }

  /// Called at the end of an explicit deletion/reset, inside its transaction.
  Future<void> _acknowledgeIntentionalEmptyState() async {
    final file = _databaseFile;
    if (file == null) return;
    final hasData = await _db
        .customSelect(EmptyDatabasePermission.hasDataQuery)
        .getSingle();
    if (hasData.read<int>('present') != 0) return;
    final identity = await getDatabaseIdentity();
    if (identity == null) return;
    for (final statement in EmptyDatabasePermission.invalidationTriggers) {
      await _db.customStatement(statement);
    }
    final token = await EmptyDatabaseRecoveryGuard.recordEmptyState(
      file.parent,
      identity,
    );
    await _db
        .into(_db.chatStorageMetaRows)
        .insertOnConflictUpdate(
          ChatStorageMetaRowsCompanion.insert(
            key: EmptyDatabasePermission.tokenKey,
            value: token,
          ),
        );
  }

  Future<void> putSubagentConversations(
    String parentId,
    String messageId,
    List<Conversation> children,
  ) => _writeTransaction(() async {
    final owner =
        await (_db.select(_db.messageRows)..where(
              (m) => m.id.equals(messageId) & m.conversationId.equals(parentId),
            ))
            .getSingleOrNull();
    if (owner == null || owner.role != 'assistant') {
      throw StateError('parent_message_removed');
    }
    for (final child in children) {
      await putConversation(child);
    }
  });

  Future<void> putConversation(Conversation conversation) async {
    await _db.transaction(() async {
      await _invalidateEmptyAcknowledgement();
      // Existing rows keep the database-owned hash written by prompt freeze;
      // cached Conversation instances may still hold an older value.
      final updated =
          await (_db.update(
            _db.conversationRows,
          )..where((row) => row.id.equals(conversation.id))).write(
            _conversationCompanion(
              conversation,
              injectedMemoryHash: const Value.absent(),
            ),
          );
      if (updated == 0) {
        // The insert trigger initializes the empty timeline in this write.
        // Its first reader can then open the chat without taking a write lock.
        await _timelineIndex.ensureInstalled();
        await _db
            .into(_db.conversationRows)
            .insert(_conversationCompanion(conversation));
      }
      await _replaceMcpServers(conversation.id, conversation.mcpServerIds);
    });
  }

  Future<bool> updateConversationTitle(
    String id,
    String title,
    DateTime updatedAt, {
    String? expectedTitle,
  }) async {
    final query = _db.update(_db.conversationRows)
      ..where((r) => r.id.equals(id));
    if (expectedTitle != null) {
      query.where((r) => r.title.equals(expectedTitle));
    }
    final changed = await query.write(
      ConversationRowsCompanion(
        title: Value(title),
        updatedAt: Value(updatedAt),
      ),
    );
    return changed != 0;
  }

  /// One statement for a multi-selection. Don't rewrite summaries, messages,
  /// updated_at or any unrelated extras from the sidebar's cached snapshot.
  Future<bool> setConversationArchive(Set<String> ids, int? archivedAt) =>
      _db.transaction(() async {
        final selection = Variable.withString(jsonEncode(ids.toList()));
        if (archivedAt != null) {
          // A menu can predate a background reply. Probe the partial streaming
          // index and include replies running on behalf of these parents.
          final busy = await _db
              .customSelect(
                r'''
            SELECT 1 FROM message_rows m CROSS JOIN conversation_rows c
            WHERE m.is_streaming = 1 AND c.id = m.conversation_id
              AND COALESCE(CASE WHEN json_valid(c.extras_json)
                THEN json_extract(c.extras_json, '$.subagent.parent') END, c.id)
                  IN (SELECT value FROM json_each(?))
            LIMIT 1
          ''',
                variables: [selection],
              )
              .getSingleOrNull();
          if (busy != null) return false;
        }
        final expression = archivedAt == null
            ? r"json_remove(extras_json, '$.archivedAt')"
            : r"json_set(extras_json, '$.archivedAt', ?)";
        final count = await _db.customUpdate(
          'UPDATE conversation_rows SET extras_json = $expression '
          'WHERE id IN (SELECT value FROM json_each(?)) '
          "AND json_type(extras_json) = 'object'",
          variables: [
            if (archivedAt != null) Variable.withInt(archivedAt),
            selection,
          ],
          updates: {_db.conversationRows},
        );
        // json_set silently ignores non-object roots from malformed imports.
        if (count != ids.length) throw StateError('archive_changed');
        return true;
      });

  /// Reads [conversationId]'s extras, applies [update], and writes the result
  /// in one transaction. [updatedAt] is bumped only when the map changes.
  Future<void> updateConversationExtras(
    String conversationId,
    Map<String, dynamic> Function(Map<String, dynamic> current) update, {
    Conversation? expectedOwner,
  }) {
    return _db.transaction(() async {
      final row = await (_db.select(
        _db.conversationRows,
      )..where((t) => t.id.equals(conversationId))).getSingleOrNull();
      if (row == null) {
        throw StateError('conversation_not_found');
      }
      if (expectedOwner != null &&
          row.assistantId != expectedOwner.assistantId) {
        throw StateError('context_changed');
      }
      final current = _decodeExtrasJson(row.extrasJson);
      final next = update(Map<String, dynamic>.from(current));
      if (jsonEncode(current) == jsonEncode(next)) {
        return;
      }
      await (_db.update(
        _db.conversationRows,
      )..where((t) => t.id.equals(conversationId))).write(
        ConversationRowsCompanion(
          extrasJson: Value(jsonEncode(next)),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  /// Null restores inheritance; an empty list explicitly disables all MCP.
  Future<void> updateConversationMcpServers(
    String conversationId,
    List<String>? serverIds,
  ) => _db.transaction(() async {
    final row = await (_db.select(
      _db.conversationRows,
    )..where((row) => row.id.equals(conversationId))).getSingleOrNull();
    if (row == null) throw StateError('conversation_not_found');
    final extras = ConversationMcpSettings.updateExtras(
      _decodeExtrasJson(row.extrasJson),
      override: serverIds != null,
    );
    await (_db.update(
      _db.conversationRows,
    )..where((row) => row.id.equals(conversationId))).write(
      ConversationRowsCompanion(
        extrasJson: Value(jsonEncode(extras)),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await _replaceMcpServers(conversationId, serverIds ?? const []);
  });

  // Call inside the transaction that inserts the fork so concurrent copies
  // cannot claim the same suffix. Read titles only, including other assistants.
  Future<String> _nextForkTitle(String sourceTitle) async {
    final title = _db.conversationRows.title;
    final rows = await (_db.selectOnly(
      _db.conversationRows,
    )..addColumns([title])).get();
    return nextConversationForkTitle(
      sourceTitle,
      rows.map((row) => row.read(title)!),
    );
  }

  /// Saves a newly constructed message-selection fork with an available title.
  Future<void> putForkConversation(Conversation conversation) =>
      _writeTransaction(() async {
        conversation.title = await _nextForkTitle(conversation.title);
        await putConversation(conversation);
      });

  Future<Conversation?> _copyConversation(
    String sourceId,
    Future<Conversation?> Function(String targetId) copyRows,
  ) async {
    await genUiStates.flush();
    final targetId = const Uuid().v4();
    final files = await _filesForCopy(sourceId, targetId);
    Future<Conversation?> write() => _writeTransaction(() async {
      final copied = await copyRows(targetId);
      if (copied != null) {
        await files?.copyReferencedFiles(_db);
        await _sealGenUiSearch(copied.messageIds);
      }
      return copied;
    });
    return files == null ? write() : files.protect(write);
  }

  Future<ConversationSessionCopy?> _filesForCopy(
    String sourceId,
    String targetId, {
    Map<String, String> transientFileSessions = const {},
  }) async {
    if (_databaseFile == null) return null;
    final rows = await _db.customSelect(sharedFileSessionsSql).get();
    final fileSessions = decodeSharedFileSessions(
      rows.map((row) => (row.read<String>('id'), row.data['parent'])),
    )..addAll(transientFileSessions);
    return ConversationSessionCopy.locate(
      _databaseFile,
      sourceId,
      targetId,
      fileSessions: fileSessions,
    );
  }

  /// A promoted temporary transcript already has cloned revisions in an
  /// unpublished persistent chat. Give the retained files their own owner
  /// before exposing that chat or releasing its source attachments.
  Future<void> copyPromotedSessionFiles({
    required String sourceId,
    required String targetId,
    required Map<String, String> transientFileSessions,
  }) async {
    final files = await _filesForCopy(
      sourceId,
      targetId,
      transientFileSessions: transientFileSessions,
    );
    if (files != null) {
      await files.protect(
        () => _writeTransaction(() async {
          await files.copyReferencedFiles(_db);
          await _sealGenUiSearch(await _messageIds('main', targetId));
        }),
      );
    }
  }

  Future<Conversation?> duplicateConversation(String sourceId) {
    return _copyConversation(sourceId, (targetId) async {
      await readContextOperations(sourceId);
      final sourceRow = await (_db.select(
        _db.conversationRows,
      )..where((row) => row.id.equals(sourceId))).getSingleOrNull();
      if (sourceRow == null) return null;

      final sourceMessages =
          await (_db.select(_db.messageRows)
                ..where((row) => row.conversationId.equals(sourceId))
                ..orderBy([(row) => OrderingTerm.asc(row.messageOrder)]))
              .get();
      const uuid = Uuid();
      final messageIdMap = {
        for (final message in sourceMessages) message.id: uuid.v4(),
      };
      final groupIdMap = <String, String>{};
      for (final message in sourceMessages) {
        final groupId = message.groupId ?? message.id;
        groupIdMap.putIfAbsent(
          groupId,
          () => messageIdMap[groupId] ?? uuid.v4(),
        );
      }

      final source = await _conversationFromRow(
        sourceRow,
        includeMessageIds: false,
      );
      final duplicatedAt = DateTime.now();
      final duplicate = source.copyWith(
        title: await _nextForkTitle(source.title),
        extras: ToolPermissionMode.withoutGrant(source.extras)
          ..remove('subagent')
          ..remove(Conversation.archiveKey),
        id: targetId,
        createdAt: duplicatedAt,
        updatedAt: duplicatedAt,
        messageIds: [
          for (final message in sourceMessages) messageIdMap[message.id]!,
        ],
        versionSelections: {
          for (final entry in source.versionSelections.entries)
            groupIdMap[entry.key] ?? entry.key: entry.value,
        },
        clearInjectedMemoryHash: true,
        lastMemoryExtractedOrder: sourceMessages.isEmpty
            ? -1
            : sourceMessages.last.messageOrder,
      );
      await _invalidateEmptyAcknowledgement();
      await _db
          .into(_db.conversationRows)
          .insert(_conversationCompanion(duplicate));
      await _replaceMcpServers(targetId, duplicate.mcpServerIds);
      await _copyMessageRowsInto(
        targetConversationId: targetId,
        messages: sourceMessages,
        messageIdMap: messageIdMap,
        groupIdMap: groupIdMap,
      );
      await _copyImageContext(sourceId, targetId, messageIdMap);
      await compression.saveOverrides(
        targetId,
        await compression.overrides(sourceId),
      );
      await _copyContextOperations(
        sourceId: sourceId,
        targetId: targetId,
        groups: groupIdMap,
        messages: messageIdMap,
        completeHistory: true,
      );
      return duplicate;
    });
  }

  Future<Map<String, UiRevisionTransfer>> captureGenUiTransfer(
    Iterable<String> revisionIds,
  ) async {
    await genUiStates.flush();
    return _writeTransaction(
      () => UiStateTransfer(_db).read(revisionIds: revisionIds),
    );
  }

  Future<void> copyGenUiTransfer({
    required Map<String, UiRevisionTransfer> sources,
    required Map<String, String> messageIdMap,
    required String targetConversationId,
  }) => _writeTransaction(() async {
    await UiStateTransfer(_db).copy(
      sources: sources,
      messageIdMap: messageIdMap,
      targetConversationId: targetConversationId,
    );
    await _sealGenUiSearch(messageIdMap.values);
  });

  Future<void> _copyMessageRowsInto({
    required String targetConversationId,
    required List<MessageRow> messages,
    required Map<String, String> messageIdMap,
    required Map<String, String> groupIdMap,
    bool resetVersions = false,
  }) async {
    final transfer = UiStateTransfer(_db);
    final sources = await transfer.read(revisionIds: messageIdMap.keys);
    for (final message in messages) {
      final targetMessageId = messageIdMap[message.id]!;
      await _db
          .into(_db.messageRows)
          .insert(
            MessageRowsCompanion.insert(
              id: targetMessageId,
              conversationId: targetConversationId,
              role: message.role,
              timestamp: message.timestamp,
              modelId: Value(message.modelId),
              providerId: Value(message.providerId),
              totalTokens: Value(message.totalTokens),
              isStreaming: const Value(false),
              reasoningStartAt: Value(message.reasoningStartAt),
              reasoningFinishedAt: Value(message.reasoningFinishedAt),
              translation: Value(message.translation),
              reasoningSegmentsJson: Value(message.reasoningSegmentsJson),
              groupId: Value(
                resetVersions
                    ? null
                    : (message.groupId == null
                          ? null
                          : groupIdMap[message.groupId]),
              ),
              version: Value(resetVersions ? 0 : message.version),
              promptTokens: Value(message.promptTokens),
              completionTokens: Value(message.completionTokens),
              cachedTokens: Value(message.cachedTokens),
              durationMs: Value(message.durationMs),
              messageOrder: message.messageOrder,
              // Authoring identity and extras are content and travel with the
              // copy. updatedAt deliberately stays null: the copy is a fresh
              // row, so its effective updated_at is its (copied) timestamp.
              senderId: Value(message.senderId),
              extrasJson: Value(
                _remapQuoteExtras(message.extrasJson, messageIdMap),
              ),
            ),
          );
      await _db.customStatement(
        'INSERT INTO message_part_rows '
        '(conversation_id, revision_id, ordinal, kind, payload, '
        'created_at, updated_at) '
        'SELECT ?, ?, ordinal, kind, payload, created_at, updated_at '
        'FROM message_part_rows WHERE revision_id = ?;',
        [targetConversationId, targetMessageId, message.id],
      );
      await _db.customStatement(
        'INSERT INTO provider_artifact_rows '
        '(conversation_id, revision_id, kind, payload, created_at, '
        'updated_at) '
        'SELECT ?, ?, kind, payload, created_at, updated_at '
        'FROM provider_artifact_rows WHERE revision_id = ?;',
        [targetConversationId, targetMessageId, message.id],
      );
      await _db.customStatement(
        'INSERT INTO message_asset_rows '
        '(conversation_id, revision_id, asset_id, kind) '
        'SELECT ?, ?, asset_id, kind FROM message_asset_rows '
        'WHERE revision_id = ?;',
        [targetConversationId, targetMessageId, message.id],
      );
    }
    await transfer.copy(
      sources: sources,
      messageIdMap: messageIdMap,
      targetConversationId: targetConversationId,
    );
    await _db.customStatement(
      'INSERT OR IGNORE INTO asset_reference_dirty_rows(revision_id) '
      'SELECT revision_id FROM message_asset_rows WHERE conversation_id = ? '
      'UNION '
      'SELECT revision_id FROM message_part_rows '
      "WHERE conversation_id = ? AND (kind IN ('image', 'file') "
      "OR (kind = 'tool_call' AND (payload LIKE '%\"previewImage\"%' "
      "OR payload LIKE '%\"chatImage\"%')));",
      [targetConversationId, targetConversationId],
    );
  }

  Future<Conversation?> forkConversationWithVersions({
    required String sourceId,
    required String targetRevisionId,
    String? assistantId,
    bool preserveVersions = true,
  }) {
    return _copyConversation(sourceId, (targetId) async {
      await readContextOperations(sourceId);
      final sourceRow = await (_db.select(
        _db.conversationRows,
      )..where((row) => row.id.equals(sourceId))).getSingleOrNull();
      if (sourceRow == null) return null;

      final sourceMessages =
          await (_db.select(_db.messageRows)
                ..where((row) => row.conversationId.equals(sourceId))
                ..orderBy([(row) => OrderingTerm.asc(row.messageOrder)]))
              .get();

      final firstOrderByGroup = <String, int>{};
      for (final row in sourceMessages) {
        final groupId = row.groupId ?? row.id;
        final current = firstOrderByGroup[groupId];
        if (current == null || row.messageOrder < current) {
          firstOrderByGroup[groupId] = row.messageOrder;
        }
      }

      MessageRow? target;
      for (final row in sourceMessages) {
        if (row.id == targetRevisionId) {
          target = row;
          break;
        }
      }
      if (target == null || target.conversationId != sourceId) {
        return null;
      }

      final targetGroupId = target.groupId ?? target.id;
      final anchorOrder = firstOrderByGroup[targetGroupId];
      if (anchorOrder == null) return null;

      var kept = sourceMessages
          .where((row) {
            final firstOrder = firstOrderByGroup[row.groupId ?? row.id];
            return firstOrder != null && firstOrder <= anchorOrder;
          })
          .toList(growable: false);

      final selected = await _contextMetadata(sourceId);
      final selectedIds = {for (final m in selected) m.id};
      if (!preserveVersions) {
        // Revisions are appended in storage, but selected is in group order.
        // Once the other versions are removed, each copied row must carry its
        // logical position instead of the revision's original append order.
        final keptById = {for (final row in kept) row.id: row};
        kept = [];
        for (final message in selected) {
          final row = keptById[message.id];
          if (row != null) {
            kept.add(row.copyWith(messageOrder: kept.length));
          }
        }
      }
      const uuid = Uuid();
      final messageIdMap = {for (final message in kept) message.id: uuid.v4()};
      final groupIdMap = <String, String>{};
      for (final message in kept) {
        final groupId = message.groupId ?? message.id;
        groupIdMap.putIfAbsent(
          groupId,
          () => !preserveVersions
              ? messageIdMap[message.id]!
              : messageIdMap[groupId] ?? uuid.v4(),
        );
      }

      final source = await _conversationFromRow(
        sourceRow,
        includeMessageIds: false,
      );
      var suggestions = const <String>[];
      if (source.chatSuggestions.isNotEmpty &&
          target.role == 'assistant' &&
          !target.isStreaming) {
        // Suggestions belong to the selected reply at the conversation tail.
        final tail = await loadLinearMessageWindow(
          conversationId: sourceId,
          limit: 1,
        );
        if (tail.slots.isNotEmpty &&
            tail.slots.single.revisionId == targetRevisionId) {
          suggestions = List<String>.of(source.chatSuggestions);
        }
      }
      final keptSourceGroupIds = {
        for (final row in kept) row.groupId ?? row.id,
      };
      final selections = <String, int>{
        for (final entry in source.versionSelections.entries)
          if (keptSourceGroupIds.contains(entry.key))
            (groupIdMap[entry.key] ?? entry.key): entry.value,
      };
      if (preserveVersions) {
        selections[groupIdMap[targetGroupId]!] = target.version;
      } else {
        selections.clear();
      }

      final now = DateTime.now();
      await _invalidateEmptyAcknowledgement();
      await _db
          .into(_db.conversationRows)
          .insert(
            _conversationCompanion(
              Conversation(
                id: targetId,
                title: await _nextForkTitle(source.title),
                createdAt: now,
                updatedAt: now,
                assistantId: assistantId,
                versionSelections: selections,
                chatModelProvider: source.chatModelProvider,
                chatModelId: source.chatModelId,
                chatSuggestions: suggestions,
                mcpServerIds: source.mcpServerIds,
                messageIds: [
                  for (final message in kept) messageIdMap[message.id]!,
                ],
                extras: ToolPermissionMode.withoutGrant(source.extras)
                  ..remove('subagent')
                  ..remove(Conversation.archiveKey),
              ),
            ),
          );
      await _replaceMcpServers(targetId, source.mcpServerIds);
      await _copyMessageRowsInto(
        targetConversationId: targetId,
        messages: kept,
        messageIdMap: messageIdMap,
        groupIdMap: groupIdMap,
        resetVersions: !preserveVersions,
      );
      await _copyImageContext(sourceId, targetId, messageIdMap);
      await compression.saveOverrides(
        targetId,
        await compression.overrides(sourceId),
      );
      await _copyContextOperations(
        sourceId: sourceId,
        targetId: targetId,
        groups: groupIdMap,
        messages: messageIdMap,
      );
      if (preserveVersions && !selectedIds.contains(target.id)) {
        await _revokeContextForGroups(targetId, {groupIdMap[targetGroupId]!});
      }
      final insertedRow = await (_db.select(
        _db.conversationRows,
      )..where((row) => row.id.equals(targetId))).getSingle();
      return _conversationFromRow(insertedRow);
    });
  }

  Future<bool> moveConversationToAssistant({
    required String conversationId,
    required String assistantId,
    required DateTime updatedAt,
  }) {
    return _writeTransaction(() async {
      final activeRun =
          await (_db.select(_db.generationRunRows)
                ..where(
                  (row) =>
                      row.conversationId.equals(conversationId) &
                      row.state.isIn(const [
                        'preparing',
                        'requesting',
                        'streaming',
                        'waiting_tool',
                      ]),
                )
                ..limit(1))
              .getSingleOrNull();
      if (activeRun != null) return false;
      await updateConversationExtras(
        conversationId,
        ToolPermissionMode.withoutGrant,
      );
      await (_db.delete(_db.messagePromptRows)..where(
            (row) =>
                row.conversationId.equals(conversationId) &
                row.carriesMemorySnapshot.equals(true),
          ))
          .go();
      final updated =
          await (_db.update(
            _db.conversationRows,
          )..where((row) => row.id.equals(conversationId))).write(
            ConversationRowsCompanion(
              assistantId: Value(assistantId),
              updatedAt: Value(updatedAt),
              injectedMemoryHash: const Value(null),
            ),
          );
      return updated != 0;
    });
  }

  Future<void> putMessage(ChatMessage message, {int? messageOrder}) async {
    final order =
        messageOrder ?? await _nextMessageOrder(message.conversationId);
    await _writeTransaction(() async {
      await _invalidateEmptyAcknowledgement();
      // An upsert may be an update in disguise, so it bumps updated_at; a
      // fresh insert getting "updated_at = now ≈ timestamp" is harmless.
      await _db
          .into(_db.messageRows)
          .insertOnConflictUpdate(
            _messageCompanion(
              message,
              order,
            ).copyWith(updatedAt: Value(DateTime.now().toUtc())),
          );
      await _replaceMessageParts(message);
    });
  }

  /// Returns the actual persisted parts, including a frozen UI context or its
  /// stale-source notice. The check and insert share the coordinated writer.
  Future<PersistedChatMessage> appendLinearMessageToConversation({
    required Conversation conversation,
    required ChatMessage message,
    bool selectVersion = false,
    bool touchUpdatedAt = true,
    UiContextSubmission? uiContext,
  }) {
    return _observer.measure(
      ChatDatabaseOperation.commandAppendMessage,
      () => _writeTransaction(() async {
        final resolved = await _withUiContext(message, uiContext);
        final persisted = await _appendLinearMessageToConversation(
          conversation: conversation,
          message: resolved,
          selectVersion: selectVersion,
          touchUpdatedAt: touchUpdatedAt,
        );
        return (conversation: persisted, message: resolved);
      }),
    );
  }

  Future<bool> isUiContextCurrent(UiContextSource source) async {
    final message = await getMessage(source.revisionId);
    if (message == null || message.conversationId != source.conversationId) {
      return false;
    }
    final conversation = await (_db.select(
      _db.conversationRows,
    )..where((row) => row.id.equals(source.conversationId))).getSingleOrNull();
    if (conversation == null) return false;
    final group = message.groupId ?? message.id;
    final version = _decodeStringIntMap(
      conversation.versionSelectionsJson,
    )[group];
    final selected = await _db
        .customSelect(
          'SELECT id FROM message_rows WHERE conversation_id=? '
          'AND COALESCE(group_id,id)=? '
          'ORDER BY CASE WHEN version=? THEN 0 ELSE 1 END,version DESC,message_order DESC LIMIT 1',
          variables: [
            Variable<String>(source.conversationId),
            Variable<String>(group),
            Variable<int>(version),
          ],
        )
        .getSingleOrNull();
    return uiContextSourceMatches(
      source,
      message,
      selectedRevisionId: selected?.read<String>('id'),
    );
  }

  Future<ChatMessage> _withUiContext(
    ChatMessage message,
    UiContextSubmission? request,
  ) async {
    if (request == null) return message;
    if (message.role != 'user') throw StateError('ui_context_requires_user');
    final source = request.attachment.source;
    final current = source != null && await isUiContextCurrent(source);
    return message.copyWith(
      parts: request.resolve(message.parts, sourceIsCurrent: current),
    );
  }

  Future<GenerationBeginResult> beginSendGeneration({
    required Conversation conversation,
    required ChatMessage userMessage,
    required ChatMessage assistantMessage,
    required String runId,
    DraftSubmission? draftSubmission,
    UiContextSubmission? uiContext,
  }) {
    if (draftSubmission != null &&
        (draftSubmission.conversationId != conversation.id ||
            draftSubmission.id != userMessage.id ||
            draftSubmission.editMessageId != null)) {
      throw StateError('composer_submission_mismatch');
    }
    _validateGenerationBeginMessages(
      conversation: conversation,
      userMessage: userMessage,
      assistantMessage: assistantMessage,
    );
    return _observer.measure(
      ChatDatabaseOperation.commandAppendMessage,
      () => _writeTransaction(() async {
        final resolvedUser = await _withUiContext(userMessage, uiContext);
        final afterUser = await _appendLinearMessageToConversation(
          conversation: conversation,
          message: resolvedUser,
          selectVersion: false,
          touchUpdatedAt: true,
        );
        final persisted = await _appendLinearMessageToConversation(
          conversation: afterUser,
          message: assistantMessage,
          selectVersion: false,
          touchUpdatedAt: true,
        );
        final run = await GenerationRunCommands(_db).create(
          id: runId,
          conversationId: conversation.id,
          targetRevisionId: assistantMessage.id,
          createdAt: assistantMessage.timestamp,
        );
        if (draftSubmission != null) {
          await composerDrafts.consumeInTransaction(draftSubmission);
        }
        return (
          conversation: persisted,
          userMessage: resolvedUser,
          assistantMessage: assistantMessage,
          run: run,
        );
      }),
    );
  }

  Future<GenerationBeginResult> beginRegeneration({
    required Conversation conversation,
    required ChatMessage assistantMessage,
    required String runId,
    required bool truncateFuture,
    String? expectedContextState,
  }) {
    _validateGenerationBeginMessages(
      conversation: conversation,
      assistantMessage: assistantMessage,
    );
    if (assistantMessage.groupId == null) {
      throw ArgumentError.value(
        assistantMessage.groupId,
        'assistantMessage.groupId',
      );
    }
    return _observer.measure(
      ChatDatabaseOperation.commandAppendMessage,
      () => _writeTransaction(() async {
        await _assertContextState(conversation.id, expectedContextState);
        await _deleteSubagents(
          conversation.id,
          groupId: assistantMessage.groupId!,
        );
        var current = conversation;
        if (truncateFuture) {
          current = await _truncateLinearMessageGroupsAfter(
            conversation: conversation,
            anchorGroupId: assistantMessage.groupId!,
          );
        }
        final persisted = await _appendLinearMessageToConversation(
          conversation: current,
          message: assistantMessage,
          selectVersion: true,
          touchUpdatedAt: true,
        );
        final run = await GenerationRunCommands(_db).create(
          id: runId,
          conversationId: conversation.id,
          targetRevisionId: assistantMessage.id,
          createdAt: assistantMessage.timestamp,
        );
        return (
          conversation: persisted,
          userMessage: null,
          assistantMessage: assistantMessage,
          run: run,
        );
      }),
    );
  }

  Future<GenerationBeginResult> beginAssistantGeneration({
    required Conversation conversation,
    required ChatMessage assistantMessage,
    required String anchorGroupId,
    required String runId,
    required bool truncateFuture,
    String? expectedContextState,
  }) {
    _validateGenerationBeginMessages(
      conversation: conversation,
      assistantMessage: assistantMessage,
    );
    return _observer.measure(
      ChatDatabaseOperation.commandAppendMessage,
      () => _writeTransaction(() async {
        await _assertContextState(conversation.id, expectedContextState);
        var current = conversation;
        if (truncateFuture) {
          current = await _truncateLinearMessageGroupsAfter(
            conversation: conversation,
            anchorGroupId: anchorGroupId,
          );
        }
        final persisted = await _appendLinearMessageToConversation(
          conversation: current,
          message: assistantMessage,
          selectVersion: false,
          touchUpdatedAt: true,
          afterGroupId: anchorGroupId,
        );
        final run = await GenerationRunCommands(_db).create(
          id: runId,
          conversationId: conversation.id,
          targetRevisionId: assistantMessage.id,
          createdAt: assistantMessage.timestamp,
        );
        return (
          conversation: persisted,
          userMessage: null,
          assistantMessage: assistantMessage,
          run: run,
        );
      }),
    );
  }

  Future<int> _groupAnchorOrder(String conversationId, String groupId) async {
    await _timelineIndex.ensureConversation(conversationId);
    final row = await _db
        .customSelect(
          'SELECT anchor_order FROM timeline_group_rows WHERE conversation_id=? AND group_id=?',
          variables: [
            Variable<String>(conversationId),
            Variable<String>(groupId),
          ],
        )
        .getSingleOrNull();
    if (row == null) throw StateError('linear_message_group_missing');
    return row.read<int>('anchor_order');
  }

  Future<Conversation> _truncateLinearMessageGroupsAfter({
    required Conversation conversation,
    required String anchorGroupId,
  }) async {
    final anchor = await _groupAnchorOrder(conversation.id, anchorGroupId);
    final trailing = await _db
        .customSelect(
          '''
SELECT r.revision_id, g.group_id FROM timeline_group_rows g
CROSS JOIN timeline_revision_rows r ON r.conversation_id=g.conversation_id AND r.group_id=g.group_id
WHERE g.conversation_id=? AND g.anchor_order>?
''',
          variables: [Variable<String>(conversation.id), Variable<int>(anchor)],
        )
        .get();
    if (trailing.isEmpty) return conversation;
    final deleted = await _deleteMessages(
      conversationId: conversation.id,
      messageIds: {for (final row in trailing) row.read<String>('revision_id')},
      versionSelectionChanges: {
        for (final row in trailing) row.read<String>('group_id'): null,
      },
    );
    return deleted?.conversation ?? conversation;
  }

  static void _validateGenerationBeginMessages({
    required Conversation conversation,
    ChatMessage? userMessage,
    required ChatMessage assistantMessage,
  }) {
    if (userMessage != null &&
        (userMessage.conversationId != conversation.id ||
            userMessage.role != 'user' ||
            userMessage.isStreaming)) {
      throw ArgumentError.value(userMessage, 'userMessage');
    }
    if (assistantMessage.conversationId != conversation.id ||
        assistantMessage.role != 'assistant' ||
        !assistantMessage.isStreaming) {
      throw ArgumentError.value(assistantMessage, 'assistantMessage');
    }
  }

  Future<Conversation> _appendLinearMessageToConversation({
    required Conversation conversation,
    required ChatMessage message,
    required bool selectVersion,
    required bool touchUpdatedAt,
    String? afterGroupId,
  }) async {
    if (message.conversationId != conversation.id) {
      throw ArgumentError.value(
        message.conversationId,
        'message.conversationId',
        'Message and conversation IDs must match.',
      );
    }
    return _writeTransaction(() async {
      await _invalidateEmptyAcknowledgement();
      final existingRow = await (_db.select(
        _db.conversationRows,
      )..where((row) => row.id.equals(conversation.id))).getSingleOrNull();
      if (existingRow != null && existingRow.truncateIndex >= 0) {
        await readContextOperations(conversation.id);
      }
      final current = existingRow == null
          ? conversation
          : await _conversationFromRow(existingRow, includeMessageIds: false);
      final selections = Map<String, int>.from(current.versionSelections);
      if (selectVersion) {
        await _revokeContextForGroups(conversation.id, {
          message.groupId ?? message.id,
        });
        selections[message.groupId ?? message.id] = message.version;
      }
      final persisted = current.copyWith(
        versionSelections: selections,
        truncateIndex: -1,
        updatedAt: touchUpdatedAt ? DateTime.now() : current.updatedAt,
      );
      await _db
          .into(_db.conversationRows)
          .insertOnConflictUpdate(_conversationCompanion(persisted));
      if (existingRow == null) {
        await _replaceMcpServers(persisted.id, persisted.mcpServerIds);
      }

      final order = afterGroupId == null
          ? await _nextMessageOrder(persisted.id)
          : await _makeMessageOrderAfterGroup(persisted.id, afterGroupId);
      await _db
          .into(_db.messageRows)
          .insert(_messageCompanion(message, order), mode: InsertMode.insert);
      await _replaceMessageParts(message);
      message.hydrateStorageOrder(order);
      return persisted;
    });
  }

  Future<void> _replaceMessageParts(
    ChatMessage message, {
    List<Map<String, dynamic>>? toolEvents,
    bool streamingCheckpoint = false,
    bool publishStorageParts = true,
  }) async {
    // Other writers (edits, imports, recovery) invalidate the streaming base
    // immediately. A rollback only costs a cache miss, never skipped writes.
    if (!streamingCheckpoint) {
      _checkpointParts.remove(message.id);
      _checkpointRoundPayloads.remove(message.id);
      _checkpointProjections.remove(message.id);
    }
    final baseline = _checkpointParts[message.id];
    final baselineRounds = _checkpointRoundPayloads[message.id];
    final originalMessage = message;
    // A mid-stream reasoning pause is not a reasoning removal: the checkpoint
    // snapshot still carries the pre-allocated reasoningStartAt timestamp, so
    // keep the persisted reasoning part until a timestamp-free message proves
    // the reasoning is gone (full rebuild, edit, finalize).
    final effectiveReasoningText =
        message.reasoningText == null && message.reasoningStartAt != null
        ? (await (_db.select(_db.messagePartRows)
                    ..where(
                      (row) =>
                          row.revisionId.equals(message.id) &
                          row.kind.equals('reasoning'),
                    )
                    ..orderBy([(row) => OrderingTerm.asc(row.ordinal)]))
                  .get())
              .map((part) => part.payload)
              .join('\n')
        : null;
    if (effectiveReasoningText != null && effectiveReasoningText.isNotEmpty) {
      message = message.copyWith(reasoningText: effectiveReasoningText);
    }
    final parts = _partsForPersistence(
      message,
      toolEvents,
      streamingCheckpoint: streamingCheckpoint,
    );
    final canonical = message.copyWith(parts: parts);
    await genUiStates.reconcileSource(canonical);
    if (publishStorageParts && UiMessageSource.of(parts).hasCandidate) {
      // Validate/copy before COMMIT. Publishing cannot throw after durability.
      final publishParts = originalMessage.prepareStorageParts(parts);
      genUiStates.afterCommit(publishParts);
    }
    if (_messageHasAttachmentParts(message) ||
        parts.whereType<ToolCallPart>().any(
          (part) =>
              part.browserPreviewImage != null ||
              chatImageAssetsFromPart(part).isNotEmpty,
        )) {
      await markMessageAssetReferencesDirty(message.id);
    }
    await (_db.delete(_db.messagePartRows)..where(
          (row) =>
              row.revisionId.equals(message.id) &
              row.ordinal.isBiggerOrEqualValue(parts.length),
        ))
        .go();
    final now = DateTime.now().toUtc();
    final updatedAt = now.isBefore(message.timestamp) ? message.timestamp : now;
    final roundPayloads = <int, String>{};
    // Resolve the nullable snapshot outside the loop: AOT can otherwise hoist
    // the inlined DateTime comparison above its null check (#1342).
    final baselineParts =
        baseline != null &&
            baseline.conversationId == message.conversationId &&
            baseline.timestamp == message.timestamp
        ? baseline.parts
        : const <MessagePart>[];
    await _db.batch((batch) {
      for (var ordinal = 0; ordinal < parts.length; ordinal++) {
        final part = parts[ordinal];
        // Provider replay details can hold a live nested list until Finish.
        // Compare with the bytes submitted, never a shared mutable list.
        final roundPayload = part is AssistantRoundEndPart
            ? part.encodePayload()
            : null;
        if (roundPayload != null) roundPayloads[ordinal] = roundPayload;
        if (ordinal < baselineParts.length &&
            baselineParts[ordinal] == part &&
            (roundPayload == null ||
                baselineRounds?[ordinal] == roundPayload)) {
          continue;
        }
        batch.insert(
          _db.messagePartRows,
          MessagePartRowsCompanion.insert(
            conversationId: message.conversationId,
            revisionId: message.id,
            ordinal: ordinal,
            kind: part.kind,
            payload: roundPayload ?? part.encodePayload(),
            createdAt: message.timestamp,
            updatedAt: updatedAt,
          ),
          onConflict: DoUpdate<MessagePartRows, MessagePartRow>.withExcluded(
            (old, incoming) => MessagePartRowsCompanion.custom(
              conversationId: incoming.conversationId,
              kind: incoming.kind,
              payload: incoming.payload,
              createdAt: incoming.createdAt,
              updatedAt: incoming.updatedAt,
            ),
            target: [
              _db.messagePartRows.revisionId,
              _db.messagePartRows.ordinal,
            ],
            where: (old, incoming) =>
                old.kind.isNotExp(incoming.kind) |
                old.payload.isNotExp(incoming.payload) |
                old.conversationId.isNotExp(incoming.conversationId) |
                old.createdAt.isNotExp(incoming.createdAt),
          ),
        );
      }
    });
    if (streamingCheckpoint) {
      genUiStates.afterCommit(() {
        _checkpointParts.remove(message.id);
        _checkpointRoundPayloads.remove(message.id);
        if (!message.isStreaming) _checkpointProjections.remove(message.id);
        if (message.isStreaming) {
          _checkpointParts[message.id] = message.copyWith(parts: parts);
          _checkpointRoundPayloads[message.id] = roundPayloads;
          // Bounded acceleration only; an evicted base is written in full.
          while (_checkpointParts.length > 16) {
            final oldest = _checkpointParts.keys.first;
            _checkpointParts.remove(oldest);
            _checkpointRoundPayloads.remove(oldest);
          }
        }
      });
    }
    if (!message.isStreaming && UiMessageSource.of(parts).hasCandidate) {
      await _sealGenUiSearch([message.id]);
    }
  }

  Future<PersistedChatMessage?> appendMessageVersion({
    required String messageId,
    String content = '',
    List<MessagePart>? parts,
    List<QuoteRef>? quotes,
    DraftSubmission? draftSubmission,
    UiContextSubmission? uiContext,
    String? expectedContextState,
  }) {
    return _observer.measure(
      ChatDatabaseOperation.commandAppendVersion,
      () => _appendMessageVersion(
        expectedContextState: expectedContextState,
        messageId: messageId,
        content: content,
        parts: parts,
        quotes: quotes,
        draftSubmission: draftSubmission,
        uiContext: uiContext,
      ),
    );
  }

  Future<PersistedChatMessage?> _appendMessageVersion({
    required String messageId,
    required String content,
    List<MessagePart>? parts,
    List<QuoteRef>? quotes,
    DraftSubmission? draftSubmission,
    UiContextSubmission? uiContext,
    String? expectedContextState,
  }) async {
    return _writeTransaction(() async {
      final originalRow = await (_db.select(
        _db.messageRows,
      )..where((row) => row.id.equals(messageId))).getSingleOrNull();
      if (originalRow == null) return null;
      if (draftSubmission != null &&
          (draftSubmission.conversationId != originalRow.conversationId ||
              draftSubmission.editMessageId != messageId)) {
        throw StateError('composer_submission_mismatch');
      }
      final conversationRow =
          await (_db.select(_db.conversationRows)
                ..where((row) => row.id.equals(originalRow.conversationId)))
              .getSingleOrNull();
      if (conversationRow == null) return null;
      final checkedState = await _assertContextState(
        originalRow.conversationId,
        expectedContextState,
      );

      await _invalidateEmptyAcknowledgement();
      // Metadata only — body text is written via message parts.
      final groupId = originalRow.groupId ?? originalRow.id;
      await _revokeContextForGroups(originalRow.conversationId, {
        groupId,
      }, checkedState: checkedState);
      final maxVersion = _db.messageRows.version.max();
      final maxVersionRow =
          await (_db.selectOnly(_db.messageRows)
                ..addColumns([maxVersion])
                ..where(
                  _db.messageRows.conversationId.equals(
                        originalRow.conversationId,
                      ) &
                      (_db.messageRows.groupId.equals(groupId) |
                          (_db.messageRows.groupId.isNull() &
                              _db.messageRows.id.equals(groupId))),
                ))
              .getSingle();
      final nextVersion = (maxVersionRow.read(maxVersion) ?? -1) + 1;
      // Content-only append must load original parts first and keep non-text
      // attachments (ImagePart/FilePart/etc.) on the new revision, preserving
      // ordinal ([Image, Text] stays [Image, Text(new)], not [Text(new), Image]).
      // Assistant body-only edits also inherit reasoning metadata so the
      // collapsed card stays toggleable on the new version.
      final original = await _messageFromRowWithParts(originalRow);
      final preserveReasoning = parts == null && original.role == 'assistant';
      final resolvedParts =
          parts ??
          ChatMessage.partsWithRedistributedText(original.parts, content);
      final message = await _withUiContext(
        ChatMessage(
          id: draftSubmission?.id,
          role: original.role,
          parts: resolvedParts,
          quotes: quotes ?? original.quotes,
          conversationId: original.conversationId,
          modelId: original.modelId,
          providerId: original.providerId,
          totalTokens: null,
          isStreaming: false,
          reasoningText: preserveReasoning ? original.reasoningText : null,
          reasoningStartAt: preserveReasoning
              ? original.reasoningStartAt
              : null,
          reasoningFinishedAt: preserveReasoning
              ? original.reasoningFinishedAt
              : null,
          reasoningSegmentsJson: preserveReasoning
              ? original.reasoningSegmentsJson
              : null,
          groupId: groupId,
          version: nextVersion,
        ),
        uiContext,
      );
      final currentConversation = await _conversationFromRow(
        conversationRow,
        includeMessageIds: false,
      );
      final selections = Map<String, int>.from(
        currentConversation.versionSelections,
      )..[groupId] = nextVersion;
      final conversation = currentConversation.copyWith(
        versionSelections: selections,
        truncateIndex: -1,
        updatedAt: DateTime.now(),
      );
      final order = await _nextMessageOrder(conversation.id);
      await _db
          .into(_db.messageRows)
          .insert(_messageCompanion(message, order), mode: InsertMode.insert);
      await _replaceMessageParts(message);
      message.hydrateStorageOrder(order);
      // Recovery belongs to the selected history, even after editing its text.
      // Body edits retain Claude's native response boundaries. Explicit part
      // replacements may intentionally remove thinking/tools and must not
      // inherit an artifact that would restore them on the next request.
      final preserveArtifacts = parts == null && content == original.content;
      final artifacts = await (_db.select(
        _db.providerArtifactRows,
      )..where((row) => row.revisionId.equals(messageId))).get();
      for (final artifact in artifacts) {
        final payload =
            preserveArtifacts ||
                artifact.kind == claudeThinkingRecoveryArtifactKind
            ? artifact.payload
            : parts == null && artifact.kind == claudeTurnArtifactKind
            ? editClaudeTurnText(
                artifact.payload,
                content,
                originalContent: original.content,
              )
            : null;
        if (payload != null) {
          await _upsertProviderArtifact(message.id, artifact.kind, payload);
        }
      }
      await _writeConversationVersions(conversation);
      if (draftSubmission != null) {
        await composerDrafts.consumeInTransaction(draftSubmission);
      }
      return (conversation: conversation, message: message);
    });
  }

  Future<Conversation?> setSelectedVersion({
    required String conversationId,
    required String groupId,
    required int? version,
    String? expectedContextState,
  }) {
    return _observer.measure(
      ChatDatabaseOperation.commandSelectVersion,
      () => _setSelectedVersion(
        expectedContextState: expectedContextState,
        conversationId: conversationId,
        groupId: groupId,
        version: version,
      ),
    );
  }

  Future<Conversation?> _setSelectedVersion({
    required String conversationId,
    required String groupId,
    required int? version,
    String? expectedContextState,
  }) async {
    if (groupId.isEmpty) {
      throw ArgumentError.value(groupId, 'groupId', 'must not be empty');
    }
    if (version != null && version < 0) {
      throw ArgumentError.value(version, 'version', 'must not be negative');
    }
    return _db.transaction(() async {
      final checkedState = await _assertContextState(
        conversationId,
        expectedContextState,
      );
      final row =
          await (_db.select(_db.conversationRows)..where(
                (conversation) => conversation.id.equals(conversationId),
              ))
              .getSingleOrNull();
      if (row == null) return null;
      final state =
          checkedState ?? await _readContextMutationState(conversationId);
      final current = await _conversationFromRow(row, includeMessageIds: false);
      final selections = Map<String, int>.from(current.versionSelections);
      if (version == null) {
        selections.remove(groupId);
      } else {
        selections[groupId] = version;
      }
      if (jsonEncode(selections) != jsonEncode(current.versionSelections)) {
        await _revokeContextForGroups(conversationId, {
          groupId,
        }, checkedState: state);
      }
      final conversation = current.copyWith(
        truncateIndex: -1,
        versionSelections: selections,
        updatedAt: DateTime.now(),
      );
      await _writeConversationVersions(conversation);
      return conversation;
    });
  }

  // Updating the conversation primary key, even to itself, makes SQLite check
  // its foreign keys against the entire message history.
  Future<int> _writeConversationVersions(
    Conversation conversation, {
    bool clearSuggestions = false,
  }) =>
      (_db.update(
        _db.conversationRows,
      )..where((row) => row.id.equals(conversation.id))).write(
        ConversationRowsCompanion(
          updatedAt: Value(conversation.updatedAt),
          truncateIndex: Value(conversation.truncateIndex),
          versionSelectionsJson: Value(
            jsonEncode(conversation.versionSelections),
          ),
          chatSuggestionsJson: clearSuggestions
              ? const Value('[]')
              : const Value.absent(),
        ),
      );

  Future<void> putMigrationBatch({
    required List<Conversation> conversations,
    required Iterable<({ChatMessage message, int messageOrder})> messages,
    required Map<String, List<Map<String, dynamic>>> toolEventsByMessageId,
    required Map<String, String> geminiSignaturesByMessageId,
  }) async {
    if (conversations.isEmpty &&
        messages.isEmpty &&
        toolEventsByMessageId.isEmpty &&
        geminiSignaturesByMessageId.isEmpty) {
      return;
    }

    await _writeTransaction(() async {
      await _writeBackupDataBatched(
        conversations: conversations,
        messages: messages,
        toolEventsByMessageId: toolEventsByMessageId,
        geminiSignaturesByMessageId: geminiSignaturesByMessageId,
      );
    });
  }

  /// Commits a fully parsed external import together with its business-data
  /// patch. Nothing is written unless both repositories share this exact
  /// [AppDatabase] instance.
  Future<void> commitParsedImport({
    required BusinessRepository businessRepository,
    required bool overwrite,
    required List<ParsedChatImportBatch> conversationBatches,
    required Map<String, List<ChatMessage>> messagesToAppend,
    required BusinessSnapshot Function(BusinessSnapshot current)
    transformBusiness,
  }) async {
    if (!businessRepository.sharesDatabaseIdentity(_db)) {
      throw StateError('chat_business_database_mismatch');
    }
    if (overwrite && messagesToAppend.isNotEmpty) {
      throw ArgumentError.value(messagesToAppend, 'messagesToAppend');
    }
    for (final batch in conversationBatches) {
      for (final message in batch.messages) {
        if (message.conversationId != batch.conversation.id) {
          throw ArgumentError.value(
            message.conversationId,
            'message.conversationId',
          );
        }
      }
    }
    for (final entry in messagesToAppend.entries) {
      for (final message in entry.value) {
        if (message.conversationId != entry.key) {
          throw ArgumentError.value(
            message.conversationId,
            'message.conversationId',
          );
        }
      }
    }

    await _writeTransaction(() async {
      if (overwrite) await _clearChatRows();

      final conversations = <Conversation>[];
      final messages = <({ChatMessage message, int messageOrder})>[];
      for (final batch in conversationBatches) {
        conversations.add(
          batch.conversation.copyWith(
            messageIds: batch.messages
                .map((message) => message.id)
                .toList(growable: false),
          ),
        );
        for (final (messageOrder, message) in batch.messages.indexed) {
          messages.add((message: message, messageOrder: messageOrder));
        }
      }
      await _writeBackupData(conversations: conversations, messages: messages);

      for (final conversation in conversations) {
        await compression.saveOverrides(conversation.id, {'mode': 'off'});
      }

      for (final entry in messagesToAppend.entries) {
        final current = await getConversation(entry.key);
        if (current == null) {
          throw StateError('chat_import_conversation_missing');
        }
        var conversation = current;
        for (final message in entry.value) {
          conversation = await _appendLinearMessageToConversation(
            conversation: conversation,
            message: message,
            selectVersion: false,
            touchUpdatedAt: false,
          );
        }
      }

      await usageLedger.backfillFromMessages(
        conversations.map((conversation) => conversation.id),
      );
      await businessRepository.transformSnapshot(
        transformBusiness,
        writeReceipt: true,
      );
      if (overwrite) await _acknowledgeIntentionalEmptyState();
    });
  }

  Future<void> replaceBackupData({
    required List<Conversation> conversations,
    required Iterable<({ChatMessage message, int messageOrder})> messages,
    required Map<String, List<Map<String, dynamic>>> toolEventsByMessageId,
    required Map<String, String> geminiSignaturesByMessageId,
  }) async {
    await _writeTransaction(() async {
      await _clearChatRows();
      await _writeBackupDataBatched(
        conversations: conversations,
        messages: messages,
        toolEventsByMessageId: toolEventsByMessageId,
        geminiSignaturesByMessageId: geminiSignaturesByMessageId,
      );
      await usageLedger.backfillFromMessages(
        conversations.map((conversation) => conversation.id),
      );
      await _writeMigrationCompleteReceipt();
      await _acknowledgeIntentionalEmptyState();
    });
  }

  Future<BackupMergeReport> mergeBackupSnapshot(File snapshotFile) async {
    if (!await snapshotFile.exists()) {
      throw FileSystemException(
        'Snapshot database does not exist',
        snapshotFile.path,
      );
    }

    await genUiStates.flush();
    var attached = false;
    try {
      await _db.customStatement('ATTACH DATABASE ? AS merge_source;', [
        snapshotFile.absolute.path,
      ]);
      attached = true;
      // An otherwise identical local topic may point at a different copy of
      // an owner sorted later in the snapshot. Retry the transaction only when
      // the complete ID map proves a candidate would bind the wrong file.
      final rejected = <(String, String)>{};
      final sourceFingerprints = <String, String>{};
      final receiptStore = ExtensionEntityStore(_db);
      Set<String>? linkCandidates;
      Future<String> sourceFingerprint(String id) async =>
          sourceFingerprints[id] ??=
              await _conversationFingerprint('merge_source', id) ??
              (throw StateError('merge_source_conversation'));
      Future<BackupMergeReport> merge() => _writeTransaction(() async {
        // These rows own the workspace references carried by imported chats.
        // Device-local external folder grants are deliberately excluded.
        await _db.customStatement(
          "INSERT OR IGNORE INTO extension_entity_rows "
          "(kind, id, sort_order, owner_id, payload, updated_at) "
          "SELECT kind, id, sort_order, owner_id, payload, updated_at "
          "FROM merge_source.extension_entity_rows WHERE kind IN ('workspace', 'skill', 'composerPublishedFile');",
        );
        final compressionTemplateIds = await _importCompressionLibrary();
        final sourceRows = await _db.customSelect(
          r"""SELECT id,CASE WHEN json_valid(extras_json) THEN json_extract(extras_json,'$.subagent.parent') END AS parent,
                      CASE WHEN json_valid(extras_json) THEN json_extract(extras_json,'$.subagent.message') END AS origin
                      FROM merge_source.conversation_rows ORDER BY parent IS NOT NULL,id""",
        ).get();
        var imported = 0;
        var deduplicated = 0;
        var skipped = 0;
        final remapped = <String, String>{};
        final importedIds = <String>[];
        final inserted = <String, String>{};
        final matched =
            <String, ({String target, Map<String, String> owners})>{};
        final skippedIds = <String>{};
        final creationRows = await _db
            .customSelect(
              'SELECT DISTINCT message_id FROM merge_source.generation_batch_rows WHERE message_id IS NOT NULL',
            )
            .get();
        final creationSources = {
          for (final row in creationRows) row.read<String>('message_id'),
        };
        final mappedIds = <String, String>{};
        final importedQuoteIds = <String>[];
        void rememberMapping(String source, String target) {
          if (source != target || creationSources.contains(source)) {
            mappedIds[source] = target;
          }
        }

        Future<void> mapExistingMessages(
          List<String> sourceIds,
          String targetId,
        ) async {
          final targetIds = await _messageIds('main', targetId);
          for (var i = 0; i < sourceIds.length; i++) {
            rememberMapping(sourceIds[i], targetIds[i]);
          }
        }

        for (final sourceRow in sourceRows) {
          final sourceId = sourceRow.read<String>('id');
          final sourceParent = sourceRow.readNullable<String>('parent');
          final sourceOrigin = sourceRow.readNullable<String>('origin');
          final parent = remapped[sourceParent] ?? sourceParent;
          final origin = mappedIds[sourceOrigin] ?? sourceOrigin;
          if (sourceParent != null &&
              (origin == null ||
                  skippedIds.contains(sourceParent) ||
                  await getMessageConversationId(origin) != parent)) {
            skipped++;
            skippedIds.add(sourceId);
            continue;
          }
          Future<bool> sameOwner(String candidate) async {
            if (sourceParent == null) return true;
            final owner = await _db
                .customSelect(
                  r"""SELECT json_extract(extras_json,'$.subagent.parent') AS parent,
                json_extract(extras_json,'$.subagent.message') AS origin FROM conversation_rows WHERE id=?""",
                  variables: [Variable<String>(candidate)],
                )
                .getSingleOrNull();
            return owner?.data['parent'] == parent &&
                owner?.data['origin'] == origin;
          }

          final sourceMessageIds = await _orderedMergeSourceIds(sourceId);
          if (sourceMessageIds == null) {
            skipped++;
            skippedIds.add(sourceId);
            continue;
          }
          var targetId = sourceId;
          final remapWholeConversation = await _hasMergeIdConflict(sourceId);
          if (remapWholeConversation) {
            final fingerprint = await sourceFingerprint(sourceId);
            Future<bool> matches(String id, String? current) async {
              if (current == null ||
                  rejected.contains((sourceId, id)) ||
                  !await sameOwner(id)) {
                return false;
              }
              Map<String, String> owners = const {};
              final receipt = (await receiptStore.get(
                _mergeLinksReceipt,
                id,
              ))?.payload;
              if (receipt?['source'] == sourceId &&
                  receipt?['before'] == fingerprint &&
                  receipt?['after'] == current &&
                  receipt?['owners'] is Map) {
                owners = Map<String, String>.from(receipt!['owners'] as Map);
              } else if (current != fingerprint) {
                return false;
              }
              matched[sourceId] = (target: id, owners: owners);
              return true;
            }

            if (await matches(
              sourceId,
              await _conversationFingerprint('main', sourceId),
            )) {
              await mapExistingMessages(sourceMessageIds, sourceId);
              deduplicated += 1;
              continue;
            }
            targetId = _deterministicMergeId(
              'conversation',
              sourceId,
              fingerprint,
            );
            var suffix = 0;
            while (true) {
              final candidateFingerprint = await _conversationFingerprint(
                'main',
                targetId,
              );
              if (candidateFingerprint == null) break;
              if (await matches(targetId, candidateFingerprint)) {
                await mapExistingMessages(sourceMessageIds, targetId);
                deduplicated += 1;
                remapped[sourceId] = targetId;
                targetId = '';
                break;
              }
              suffix += 1;
              targetId =
                  '${_deterministicMergeId('conversation', sourceId, fingerprint)}-$suffix';
            }
            if (targetId.isEmpty) continue;
            remapped[sourceId] = targetId;
          }

          final messageIdMap = <String, String>{};
          for (final messageId in sourceMessageIds) {
            messageIdMap[messageId] = remapWholeConversation
                ? _deterministicMergeId('message', messageId, targetId)
                : messageId;
          }
          messageIdMap.forEach(rememberMapping);
          await _insertMergedConversation(
            sourceId: sourceId,
            targetId: targetId,
            messageIdMap: messageIdMap,
            importedQuoteIds: importedQuoteIds,
            compressionTemplateIds: compressionTemplateIds,
          );
          if (parent != null && origin != null) {
            // A snapshot can collide with both parent and child IDs. Bind the
            // imported transcript to the selected copy, even on a later merge.
            await _db.customStatement(
              r"""
              UPDATE conversation_rows SET extras_json=json_set(extras_json,
                '$.subagent.parent',?, '$.subagent.message',?,
                '$.subagent.group',(SELECT COALESCE(group_id,id) FROM message_rows WHERE id=?))
              WHERE id=?""",
              [parent, origin, origin, targetId],
            );
            if (remapWholeConversation || parent != sourceParent) {
              final row = await _db
                  .customSelect(
                    r"""SELECT json_extract(extras_json,'$.subagent.lastMessage') AS lastMessage,
                      json_extract(extras_json,'$.subagent.originalReport.lastMessage') AS original,
                      json_extract(extras_json,'$.subagent.resumeReport.lastMessage') AS resumed,
                      json_extract(extras_json,'$.subagent.resume.message') AS anchor
                    FROM conversation_rows WHERE id=?""",
                    variables: [Variable<String>(targetId)],
                  )
                  .getSingle();
              for (final (key, path) in const [
                ('lastMessage', r'$.subagent.lastMessage'),
                ('original', r'$.subagent.originalReport.lastMessage'),
                ('resumed', r'$.subagent.resumeReport.lastMessage'),
              ]) {
                final last = messageIdMap[row.data[key]];
                if (last == null || last == row.data[key]) continue;
                await _db.customStatement(
                  'UPDATE conversation_rows SET extras_json=json_set(extras_json,?,?) WHERE id=?',
                  [path, last, targetId],
                );
              }
              if (mappedIds[row.data['anchor']] case final String anchor) {
                await _db.customStatement(
                  r"""UPDATE conversation_rows SET extras_json=json_set(extras_json,
                    '$.subagent.resume.message',?,
                    '$.subagent.resume.group',(SELECT COALESCE(group_id,id) FROM message_rows WHERE id=?))
                    WHERE id=?""",
                  [anchor, anchor, targetId],
                );
              }
            }
          }
          imported += 1;
          importedIds.add(targetId);
          inserted[sourceId] = targetId;
        }

        // A quote can refer to a different conversation, including one sorted
        // later or deduplicated against an earlier import. Resolve only after
        // every source revision has its final destination, in this transaction.
        final quotedSources = <String>{};
        for (final ids in importedQuoteIds.slices(16)) {
          final rows =
              await (_db.selectOnly(_db.messageRows)
                    ..addColumns([
                      _db.messageRows.id,
                      _db.messageRows.extrasJson,
                    ])
                    ..where(_db.messageRows.id.isIn(ids)))
                  .get();
          for (final row in rows) {
            final raw = row.read(_db.messageRows.extrasJson)!;
            if (remapped.isNotEmpty) {
              final extras = _decodeExtrasJson(raw);
              quotedSources.addAll(
                QuoteRef.decodeList(extras['quotes'])
                    .where((quote) => quote.hasSourceRange)
                    .map((quote) => quote.messageId),
              );
            }
            final extras = _remapQuoteExtras(raw, mappedIds);
            if (extras != raw) {
              await _db.customStatement(
                'UPDATE main.message_rows SET extras_json = ? WHERE id = ?',
                [extras, row.read(_db.messageRows.id)!],
              );
            }
          }
        }

        if (remapped.isNotEmpty ||
            matched.values.any((match) => match.owners.isNotEmpty)) {
          linkCandidates ??= await ConversationSessionCopy.mergeLinkCandidates(
            _db,
          );
        }
        final candidates = linkCandidates ?? const <String>{};
        final wrongTargets = <(String, String)>{};
        for (final entry in matched.entries) {
          if (!candidates.contains(entry.key)) continue;
          final old = entry.value.owners;
          if (!mapEquals(old, remapped) &&
              (await ConversationSessionCopy.relinkMergedRows(
                _db,
                entry.key,
                remapped,
                inspectSource: true,
                previousDestinations: old,
              )).isNotEmpty) {
            wrongTargets.add((entry.key, entry.value.target));
          }
        }
        if (wrongTargets.isNotEmpty) throw _MergeSessionConflict(wrongTargets);

        if (remapped.isNotEmpty) {
          final shifts = <String, List<SessionTextShift>>{};
          final uses = <String, Set<String>>{};
          for (final entry in inserted.entries) {
            if (!candidates.contains(entry.key)) continue;
            final target = entry.value;
            final used = await ConversationSessionCopy.relinkMergedRows(
              _db,
              target,
              remapped,
              textShifts: shifts,
            );
            if (used.isEmpty) continue;
            await _genUiSearch.sealImportedConversation(target);
            uses[entry.key] = used;
          }
          // A newly restored selection can refer to a body restored earlier.
          // Reconstruct its UTF-16 edits from the source only when needed.
          final reusedQuoteOwners = <String>{};
          for (final ids in quotedSources.toList().slices(128)) {
            final rows = await _db
                .customSelect(
                  'SELECT DISTINCT conversation_id FROM merge_source.message_rows '
                  'WHERE id IN (${List.filled(ids.length, '?').join(',')})',
                  variables: ids.map(Variable.withString).toList(),
                )
                .get();
            reusedQuoteOwners.addAll(
              rows.map((row) => row.read<String>('conversation_id')),
            );
          }
          for (final source in reusedQuoteOwners) {
            if (!candidates.contains(source) || !matched.containsKey(source)) {
              continue;
            }
            final original = <String, List<SessionTextShift>>{};
            await ConversationSessionCopy.relinkMergedRows(
              _db,
              source,
              remapped,
              inspectSource: true,
              textShifts: original,
            );
            for (final entry in original.entries) {
              shifts[mappedIds[entry.key] ?? entry.key] = entry.value;
            }
          }
          for (final entry in inserted.entries) {
            final target = entry.value;
            final shifted =
                shifts.isNotEmpty &&
                await ConversationSessionCopy.moveTextRanges(
                  _db,
                  target,
                  shifts,
                );
            final used = uses[entry.key] ?? const <String>{};
            if (!shifted && used.isEmpty) continue;
            // ID-rewriting changes actual message bytes. Keep both fingerprints
            // so a repeat import can reuse this copy only while it is unedited.
            await receiptStore.upsert(_mergeLinksReceipt, target, {
              'source': entry.key,
              'before': await sourceFingerprint(entry.key),
              'after': await _conversationFingerprint('main', target),
              'owners': {for (final id in used) id: remapped[id]},
            }, ownerId: target);
          }
        }

        // A favorite follows its message to the id the merge settled on,
        // whether that message was imported or already here.
        final favorites = await _db
            .customSelect(
              'SELECT f.id, f.owner_id, f.sort_order '
              'FROM merge_source.extension_entity_rows f '
              'JOIN merge_source.message_rows m '
              'ON m.id = f.id AND m.conversation_id = f.owner_id '
              'WHERE f.kind = ?',
              variables: [
                const Variable<String>(MessageFavoritesRepository.kind),
              ],
            )
            .get();
        for (final favorite in favorites) {
          if (skippedIds.contains(favorite.readNullable<String>('owner_id'))) {
            continue;
          }
          final id = favorite.read<String>('id');
          await this.favorites.add(
            mappedIds[id] ?? id,
            at: DateTime.fromMicrosecondsSinceEpoch(
              favorite.read<int>('sort_order'),
            ),
          );
        }

        final foreignKeyFailures = await _db
            .customSelect('PRAGMA foreign_key_check;')
            .get();
        if (foreignKeyFailures.isNotEmpty) {
          throw StateError('foreign_key_check');
        }
        // The source's own ledger has no identity to merge by; the imported
        // messages carry the usage that can be told apart.
        await usageLedger.backfillFromMessages(importedIds);
        return BackupMergeReport(
          importedConversations: imported,
          deduplicatedConversations: deduplicated,
          skippedConversations: skipped,
          remappedConversationIds: Map.unmodifiable(remapped),
          mergedMessageIds: Map.unmodifiable({
            for (final source in creationSources)
              if (mappedIds[source] case final target?) source: target,
          }),
          importedConversationIds: List.unmodifiable(importedIds),
        );
      });
      while (true) {
        try {
          return await merge();
        } on _MergeSessionConflict catch (conflict) {
          rejected.addAll(conflict.pairs);
        }
      }
    } finally {
      if (attached) {
        await _db.customStatement('DETACH DATABASE merge_source;');
      }
    }
  }

  // An available data/HTTP attachment never needs a disk check. Extract only
  // the scheme on the SQLite worker so inline image bytes stay out of Dart.
  // Let the existing decoders handle malformed or missing fields.
  static const _attachmentMayNeedCheck =
      "CASE WHEN NOT json_valid(payload) THEN 1 "
      r"WHEN json_type(payload, '$.unavailable') = 'true' THEN 1 "
      r"ELSE COALESCE(lower(substr(json_extract(payload, '$.uri'),1,5)), '') != 'data:' "
      r"AND COALESCE(lower(substr(json_extract(payload, '$.uri'),1,7)), '') != 'http://' "
      r"AND COALESCE(lower(substr(json_extract(payload, '$.uri'),1,8)), '') != 'https://' END";

  /// Chats-only restore/merge: mark local attachment parts unavailable unless
  /// remote/data. Does not reuse path/hash coincidence from asset_rows.
  Future<int> recomputeAttachmentAvailabilityForConversations({
    required Iterable<String> conversationIds,
    required bool filesRestored,
  }) async {
    var updated = 0;
    for (final conversationId in conversationIds) {
      updated += await _writeTransaction(() async {
        final candidates = await _db
            .customSelect(
              'SELECT p.part_id FROM message_rows m JOIN message_part_rows p ON p.revision_id = m.id '
              "WHERE m.conversation_id = ? AND p.kind IN ('image','file') AND $_attachmentMayNeedCheck",
              variables: [Variable<String>(conversationId)],
            )
            .get();
        final changed = <String>{};
        for (final candidate in candidates) {
          final partId = candidate.read<int>('part_id');
          final row = await (_db.select(
            _db.messagePartRows,
          )..where((p) => p.partId.equals(partId))).getSingle();
          final MessagePart part;
          try {
            part = MessagePart.fromRow(row.kind, row.payload);
          } on FormatException {
            continue;
          }
          final (uri, wasUnavailable) = switch (part) {
            ImagePart(:final uri, :final unavailable) ||
            FilePart(:final uri, :final unavailable) => (uri, unavailable),
            _ => throw StateError('unexpected_attachment_kind'),
          };
          final unavailable =
              !isRemoteOrDataUri(uri) &&
              (!filesRestored || !SandboxPathResolver.localFileExists(uri));
          if (unavailable == wasUnavailable) continue;
          // Only this flag changes. Other parts, context summaries, and any
          // pending interactive UI state keep their original content.
          final payload = unavailable
              ? r"json_set(payload, '$.unavailable', json('true'))"
              : r"json_remove(payload, '$.unavailable')";
          await _db.customUpdate(
            'UPDATE message_part_rows SET payload = $payload, updated_at = MAX(created_at, ?) WHERE part_id = ?',
            variables: [
              Variable<int>(DateTime.now().microsecondsSinceEpoch),
              Variable<int>(partId),
            ],
            updates: {_db.messagePartRows},
          );
          changed.add(row.revisionId);
        }
        for (final id in changed) {
          _checkpointParts.remove(id);
          _checkpointRoundPayloads.remove(id);
          _checkpointProjections.remove(id);
        }
        await _markMessageAssetReferencesDirtyBatch(changed.toList());
        return changed.length;
      });
    }
    return updated;
  }

  /// Open [databaseFile] with raw sqlite3 and mark local attachments
  /// unavailable when [filesRestored] is false (overwrite chats-only candidate
  /// processing before publish). Avoids opening a Drift isolate inside
  /// restore staging.
  ///
  /// Ordinary imports cannot reuse files based on path coincidence. For an
  /// explicitly selected snapshot from this device, [localSnapshotAppDataDirectory]
  /// allows rechecking managed files within that directory, including parts
  /// that the snapshot had already marked unavailable.
  static Future<int> recomputeAttachmentAvailabilityOnDatabaseFile({
    required File databaseFile,
    required bool filesRestored,
    Directory? localSnapshotAppDataDirectory,
  }) async {
    if (filesRestored) return 0;
    if (!await databaseFile.exists()) {
      throw FileSystemException(
        'Candidate database does not exist',
        databaseFile.path,
      );
    }
    return Future<int>.sync(() {
      final db = sqlite.sqlite3.open(databaseFile.absolute.path);
      try {
        final localRoot = localSnapshotAppDataDirectory?.absolute.path;
        final resolvedRoot = localSnapshotAppDataDirectory
            ?.resolveSymbolicLinksSync();
        var updated = 0;
        final stmt = db.prepare(
          'UPDATE message_part_rows SET payload = ? '
          'WHERE revision_id = ? AND ordinal = ?;',
        );
        try {
          db.execute('BEGIN IMMEDIATE');
          int? after;
          while (true) {
            final rows = db.select(
              "SELECT part_id, revision_id, ordinal, payload FROM message_part_rows "
              "WHERE kind IN ('image', 'file') AND $_attachmentMayNeedCheck "
              "${after == null ? '' : 'AND part_id > ?'} ORDER BY part_id LIMIT 1",
              [if (after != null) after],
            );
            if (rows.isEmpty) break;
            final row = rows.single;
            after = row['part_id'] as int;
            final payload = row['payload'] as String;
            final decoded = jsonDecode(payload);
            if (decoded is! Map) continue;
            final map = Map<String, dynamic>.from(decoded);
            final uri = (map['uri'] ?? '').toString();
            if (uri.isEmpty) continue;
            var restoredUri = uri;
            var unavailable = true;
            if (localRoot != null) {
              if (isRemoteOrDataUri(uri)) {
                unavailable = false;
              } else {
                final local = _localSnapshotAttachment(
                  uri,
                  appDataPath: localRoot,
                  resolvedAppDataPath: resolvedRoot!,
                );
                restoredUri = local.uri;
                unavailable = !local.available;
              }
            } else if (isRemoteOrDataUri(uri)) {
              continue;
            }
            if ((map['unavailable'] == true) == unavailable &&
                restoredUri == uri) {
              continue;
            }
            map['uri'] = restoredUri;
            map['unavailable'] = unavailable;
            stmt.execute([jsonEncode(map), row['revision_id'], row['ordinal']]);
            updated += 1;
          }
          db.execute('COMMIT');
        } catch (_) {
          if (!db.autocommit) db.execute('ROLLBACK');
          rethrow;
        } finally {
          stmt.close();
        }
        return updated;
      } finally {
        db.close();
      }
    });
  }

  static ({String uri, bool available}) _localSnapshotAttachment(
    String uri, {
    required String appDataPath,
    required String resolvedAppDataPath,
  }) {
    final missing = (uri: uri, available: false);
    try {
      var raw = uri;
      if (uri.startsWith('file:')) {
        final parsed = Uri.parse(uri);
        if (parsed.hasAuthority && parsed.host.isNotEmpty ||
            parsed.hasQuery ||
            parsed.hasFragment) {
          return missing;
        }
        raw = parsed.toFilePath();
      }
      final logical = KelivoFileUri.isKelivoFileUri(uri)
          ? uri
          : KelivoFileUri.encodeFromAbsolute(raw, root: appDataPath) ??
                KelivoFileUri.tryEncodeLegacyAbsolutePath(
                  raw,
                  allowGenericFallback: false,
                );
      final path = logical == null
          ? raw
          : KelivoFileUri.resolveToAbsolute(logical, root: appDataPath);
      if (path == null || !p.isWithin(appDataPath, path)) return missing;
      final relative = p.split(p.relative(path, from: appDataPath));
      if (relative.length < 2 ||
          !RestorePreviousAssetsPlan.rootNames.contains(relative.first)) {
        return missing;
      }
      final file = File(path);
      if (!file.existsSync()) return missing;
      final resolved = file.resolveSymbolicLinksSync();
      if (!p.isWithin(resolvedAppDataPath, resolved)) return missing;
      return (uri: logical ?? uri, available: true);
    } on FileSystemException {
      return missing;
    } on FormatException {
      return missing;
    } on ArgumentError {
      return missing;
    }
  }

  Future<String?> _conversationFingerprint(String schema, String id) async {
    final conversation = await _db
        .customSelect(
          'SELECT title, created_at, updated_at, is_pinned, assistant_id, '
          'truncate_index, version_selections_json, summary, '
          'last_summarized_message_count, chat_suggestions_json '
          'FROM $schema.conversation_rows WHERE id = ?;',
          variables: [Variable<String>(id)],
        )
        .getSingleOrNull();
    if (conversation == null) return null;
    final mcpRows = await _db
        .customSelect(
          'SELECT server_id, ordinal FROM $schema.conversation_mcp_server_rows '
          'WHERE conversation_id = ? ORDER BY ordinal, server_id;',
          variables: [Variable<String>(id)],
        )
        .get();
    // Keep only IDs for the whole conversation. The remap ID is derived from
    // the exact JSON bytes, including punctuation and the original field order.
    final identities = await _db
        .customSelect(
          'SELECT m.id, m.group_id, '
          'COALESCE((SELECT SUM(octet_length(p.payload)) FROM $schema.message_part_rows p WHERE p.revision_id=m.id),0) + '
          'COALESCE((SELECT SUM(octet_length(a.payload)) FROM $schema.provider_artifact_rows a WHERE a.revision_id=m.id),0) + '
          'octet_length(m.extras_json) + COALESCE(octet_length(m.translation),0) + '
          'COALESCE(octet_length(m.reasoning_segments_json),0) AS bytes '
          'FROM $schema.message_rows m WHERE m.conversation_id = ? ORDER BY m.message_order,m.id',
          variables: [Variable<String>(id)],
        )
        .get();
    final messageOrdinals = <String, String>{};
    final groupOrdinals = <String, int>{};
    for (final (index, row) in identities.indexed) {
      final revision = row.read<String>('id');
      messageOrdinals[revision] = '$index';
      groupOrdinals.putIfAbsent(
        row.data['group_id'] as String? ?? revision,
        () => groupOrdinals.length,
      );
    }
    final retainedImageOrigins = <String>{};
    late Digest digest;
    final hash = backupSha256.startChunkedConversion(
      ChunkedConversionSink<Digest>.withCallback(
        (values) => digest = values.single,
      ),
    );
    final encoder = JsonUtf8Encoder(null, null, 16 * 1024);
    final fragments = _FingerprintFragmentSink(hash);
    void addJson(Object? value) {
      encoder.startChunkedConversion(fragments)
        ..add(value)
        ..close();
    }

    hash.add(const [0x5b]); // [
    addJson(
      _normalizedConversationFingerprintData(conversation.data, groupOrdinals),
    );
    hash.add(const [0x2c]); // ,
    addJson(mcpRows.map((row) => row.data).toList());
    hash.add(const [0x2c, 0x5b]); // ,[
    var firstMessage = true;
    for (final page in _backupPages(
      identities,
      (row) => row.read<int>('bytes'),
    )) {
      final ids = page.map((r) => r.read<String>('id')).toList();
      final placeholders = List.filled(ids.length, '?').join(',');
      final variables = ids.map(Variable<String>.new).toList();
      final messageRows = await _db
          .customSelect(
            'SELECT id, role, timestamp, model_id, provider_id, '
            'total_tokens, is_streaming, reasoning_start_at, '
            'reasoning_finished_at, translation, reasoning_segments_json, group_id, '
            'version, prompt_tokens, completion_tokens, cached_tokens, duration_ms, '
            'message_order, sender_id, extras_json '
            'FROM $schema.message_rows WHERE id IN ($placeholders) '
            'ORDER BY message_order, id;',
            variables: variables,
          )
          .get();
      final partRows = await _db
          .customSelect(
            'SELECT revision_id, kind, payload FROM $schema.message_part_rows '
            'WHERE revision_id IN ($placeholders) ORDER BY revision_id, ordinal',
            variables: variables,
          )
          .get();
      final partPayloads = <String, Map<String, List<String>>>{};
      // Image/file identity payloads in ordinal order (unavailable stripped).
      final attachmentPayloads = <String, List<String>>{};
      for (final part in partRows) {
        final revisionId = part.read<String>('revision_id');
        final kind = part.read<String>('kind');
        final payload = part.read<String>('payload');
        if (kind == 'image' || kind == 'file') {
          attachmentPayloads
              .putIfAbsent(revisionId, () => [])
              .add(_fingerprintAttachmentPayload(kind, payload));
          continue;
        }
        partPayloads
            .putIfAbsent(revisionId, () => {})
            .putIfAbsent(kind, () => [])
            .add(
              kind == 'tool_call'
                  ? _fingerprintToolPayload(
                      payload,
                      messageOrdinals,
                      retainedImageOrigins,
                    )
                  : payload,
            );
      }
      final signatureRows = await _db
          .customSelect(
            'SELECT revision_id, payload FROM $schema.provider_artifact_rows '
            "WHERE revision_id IN ($placeholders) AND kind = 'gemini_thought_signature'",
            variables: variables,
          )
          .get();
      final signatures = {
        for (final row in signatureRows)
          row.read<String>('revision_id'): row.read<String>('payload'),
      };
      // Only a native UI fence has fingerprint state. Include split text
      // parts as the UI parser does; the parser still decides eligibility.
      final uiCandidates = ids.where(
        (id) =>
            partPayloads[id]?['text']?.join().contains('kelivo-ui') ?? false,
      );
      final uiTransfers = await UiStateTransfer(_db).read(
        source: switch (schema) {
          'main' => UiTransferDatabase.main,
          'merge_source' => UiTransferDatabase.mergeSource,
          _ => throw ArgumentError.value(schema, 'schema'),
        },
        revisionIds: uiCandidates,
      );
      for (final row in messageRows) {
        final messageId = row.read<String>('id');
        final payloads = partPayloads[messageId];
        final data = Map<String, Object?>.from(row.data)..remove('id');
        final extras = _decodeExtrasJson(row.read<String>('extras_json'));
        final quotes = QuoteRef.decodeList(extras['quotes']);
        if (quotes.isNotEmpty) {
          // QuoteRef.id identifies the frozen reference through copies/imports.
          // Its destination messageId is remapped, including across conversations;
          // every other snapshot field still participates in deduplication.
          extras['quotes'] = [
            for (final quote in quotes) quote.toJson()..remove('messageId'),
          ];
          data['extras_json'] = jsonEncode(extras);
        }
        data['is_streaming'] = 0;
        for (final field in const [
          'timestamp',
          'reasoning_start_at',
          'reasoning_finished_at',
        ]) {
          data[field] = _fingerprintTimestamp(data[field]);
        }
        final groupId = data.remove('group_id')?.toString() ?? messageId;
        data['group_ordinal'] = groupOrdinals[groupId];
        if (!firstMessage) hash.add(const [0x2c]);
        firstMessage = false;
        addJson([
          data,
          payloads?['text'],
          payloads?['reasoning'],
          payloads?['tool_call'],
          attachmentPayloads[messageId],
          signatures[messageId],
          if (uiTransfers[messageId]?.fingerprint case final Object ui) ui,
        ]);
      }
    }
    hash.add(const [0x5d, 0x2c]); // ],
    addJson(await _compressionFingerprint(schema, id));
    hash.add(const [0x2c]);
    addJson(
      await _imageContextFingerprint(
        schema,
        id,
        messageOrdinals,
        retainedImageOrigins,
      ),
    );
    hash.add(const [0x2c]);
    addJson(
      await _contextFingerprintData(
        schema,
        id,
        groupOrdinals,
        legacyTruncateIndex: conversation.read<int>('truncate_index'),
        legacyUpdatedAt: const MicrosecondDateTimeConverter().fromSql(
          conversation.read<int>('updated_at'),
        ),
      ),
    );
    hash.add(const [0x5d]); // ]
    hash.close();
    return digest.toString();
  }

  Map<String, Object?> _normalizedConversationFingerprintData(
    Map<String, Object?> data,
    Map<String, int> groupOrdinals,
  ) {
    final normalized = Map<String, Object?>.from(data);
    // The equivalent clear node is included in the context fingerprint below.
    normalized['truncate_index'] = -1;
    normalized['created_at'] = _fingerprintTimestamp(normalized['created_at']);
    normalized['updated_at'] = _fingerprintTimestamp(normalized['updated_at']);
    final rawSelections = normalized['version_selections_json'];
    if (rawSelections is String) {
      final decoded = _decodeStringIntMap(rawSelections);
      final selections = <String, int>{};
      for (final entry in decoded.entries) {
        final ordinal = groupOrdinals[entry.key];
        if (ordinal != null) selections['$ordinal'] = entry.value;
      }
      normalized['version_selections_json'] = selections;
    }
    return normalized;
  }

  String _fingerprintToolPayload(
    String payload,
    Map<String, String> messageIds,
    Set<String> retainedOrigins,
  ) {
    final mapped = remapChatImagePayload(payload, messageIds, retainedOrigins);
    if (!mapped.contains('"generatedImage"') &&
        !mapped.contains('|creation:')) {
      return mapped;
    }
    try {
      final event = jsonDecode(mapped);
      if (event is! Map<String, dynamic>) return mapped;
      final meta = event['metadata'];
      if (meta is! Map<String, dynamic>) return mapped;
      if (event['name'] == 'generate_image' && meta['generatedImage'] != null) {
        final images = meta['generatedImage'];
        meta['generatedImage'] = [
          for (final image in images is List ? images : [images])
            _fingerprintAttachmentPayload(
              'image',
              image is String ? image : jsonEncode(image),
            ),
        ];
      } else {
        final source = readChatImageMetadata(
          event['name']?.toString() ?? '',
          meta,
        );
        final id = creationItemFromSourceKey(source?.sourceKey);
        final result = meta['mcpResult'];
        if (id == null || result is! Map || result['imageUris'] is! List) {
          return mapped;
        }
        // Recall results keep their item identity after file relocation or deletion.
        result['imageUris'] = ['creation:$id'];
      }
      return jsonEncode(event);
    } on FormatException {
      return mapped;
    }
  }

  /// Merge compares generated attachments by item ID. Paths and asset rows
  /// can differ across devices and local availability can change after restore.
  String _fingerprintAttachmentPayload(String kind, String payload) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return jsonEncode({'kind': kind, 'raw': payload});
      final map = Map<String, Object?>.from(decoded);
      final id = map['generationItemId'];
      if (kind == 'image' && id is String && KelivoFileUri.isGenerationId(id)) {
        return jsonEncode({
          'kind': kind,
          'generationItemId': id,
          if (map['mime'] != null) 'mime': map['mime'],
        });
      }
      return jsonEncode({
        'kind': kind,
        'uri': map['uri'],
        if (map['name'] != null) 'name': map['name'],
        if (map['mime'] != null) 'mime': map['mime'],
        if (map['assetId'] != null) 'assetId': map['assetId'],
      });
    } catch (_) {
      return jsonEncode({'kind': kind, 'raw': payload});
    }
  }

  Object? _fingerprintTimestamp(Object? value) {
    if (value is int) return value ~/ Duration.microsecondsPerSecond;
    if (value is num) {
      return value.toInt() ~/ Duration.microsecondsPerSecond;
    }
    return value;
  }

  Future<List<String>> _messageIds(String schema, String conversationId) async {
    final rows = await _db
        .customSelect(
          'SELECT id FROM $schema.message_rows WHERE conversation_id = ? '
          'ORDER BY message_order, id;',
          variables: [Variable<String>(conversationId)],
        )
        .get();
    return rows.map((row) => row.read<String>('id')).toList(growable: false);
  }

  /// Message deletion intentionally preserves `message_order` gaps, so sparse
  /// orders are valid; only negative or duplicate values that bypassed the
  /// database constraints are rejected here.
  Future<List<String>?> _orderedMergeSourceIds(String conversationId) async {
    final rows = await _db
        .customSelect(
          'SELECT id, message_order FROM merge_source.message_rows '
          'WHERE conversation_id = ? ORDER BY message_order, id',
          variables: [Variable<String>(conversationId)],
        )
        .get();
    final ids = <String>[];
    var previous = -1;
    for (final row in rows) {
      final order = row.read<int>('message_order');
      if (order <= previous) return null;
      previous = order;
      ids.add(row.read<String>('id'));
    }
    return ids;
  }

  Future<bool> _hasMergeIdConflict(String sourceId) async {
    final result = await _db
        .customSelect(
          'SELECT 1 WHERE EXISTS (SELECT 1 FROM main.conversation_rows WHERE id = ?1) '
          'OR EXISTS (SELECT 1 FROM merge_source.message_rows s '
          'JOIN main.message_rows m ON m.id = s.id WHERE s.conversation_id = ?1)',
          variables: [Variable<String>(sourceId)],
        )
        .getSingleOrNull();
    return result != null;
  }

  String _deterministicMergeId(String kind, String id, String fingerprint) {
    final digest = sha256.convert(
      utf8.encode('$kind\u0000$id\u0000$fingerprint'),
    );
    return 'merge-${digest.toString().substring(0, 32)}';
  }

  Future<void> _insertMergedConversation({
    required String sourceId,
    required String targetId,
    required Map<String, String> messageIdMap,
    required List<String> importedQuoteIds,
    required Map<String, String> compressionTemplateIds,
  }) async {
    await _invalidateEmptyAcknowledgement();
    final sourceMessages = await _db
        .customSelect(
          "SELECT id, group_id, CASE WHEN extras_json IN ('','{}') OR NOT json_valid(extras_json) THEN 0 "
          "WHEN json_type(extras_json) = 'text' THEN 1 "
          "ELSE COALESCE(json_array_length(extras_json, '\$.quotes'), 0) > 0 END AS has_quotes "
          'FROM merge_source.message_rows '
          'WHERE conversation_id = ? ORDER BY message_order, id;',
          variables: [Variable<String>(sourceId)],
        )
        .get();
    final remapping = sourceId != targetId;
    final groupIdMap = <String, String>{};
    for (final row in sourceMessages) {
      // A group is keyed by COALESCE(group_id, id): the first revision keeps a
      // null group_id, later versions carry that revision's id. Remapped groups
      // must therefore follow the anchor revision's new id, otherwise the
      // anchor and its later versions end up in two different groups.
      final groupId =
          row.data['group_id']?.toString() ?? row.read<String>('id');
      if (groupIdMap.containsKey(groupId)) continue;
      groupIdMap[groupId] =
          messageIdMap[groupId] ??
          (remapping
              ? _deterministicMergeId('group', groupId, targetId)
              : groupId);
    }
    final sourceConversation = await _db
        .customSelect(
          'SELECT c.version_selections_json, c.truncate_index, e.payload AS context_payload '
          'FROM merge_source.conversation_rows c LEFT JOIN merge_source.extension_entity_rows e '
          'ON e.kind = ? AND e.id = c.id WHERE c.id = ?',
          variables: [
            Variable<String>(ContextOperation.entityKind),
            Variable<String>(sourceId),
          ],
        )
        .getSingle();
    final sourceContext = sourceConversation.readNullable<String>(
      'context_payload',
    );
    final legacyBoundary = sourceConversation.read<int>('truncate_index');
    if (legacyBoundary > 0) {
      if (sourceContext != null &&
          (jsonDecode(sourceContext) as List).isNotEmpty) {
        throw StateError('context_boundary_conflict');
      }
      if (legacyBoundary > groupIdMap.length) {
        throw StateError('context_boundary_missing');
      }
    }
    final sourceSelections = _decodeStringIntMap(
      sourceConversation.read<String>('version_selections_json'),
    );
    final targetSelections = <String, int>{};
    for (final entry in sourceSelections.entries) {
      targetSelections[groupIdMap[entry.key] ?? entry.key] = entry.value;
    }
    await _db.customStatement(
      'INSERT INTO main.conversation_rows '
      '(id, title, created_at, updated_at, is_pinned, assistant_id, '
      'truncate_index, version_selections_json, summary, '
      'last_summarized_message_count, chat_suggestions_json, '
      'injected_memory_hash, last_memory_extracted_order, '
      'chat_model_provider, chat_model_id, extras_json) '
      'SELECT ?, title, created_at, updated_at, is_pinned, assistant_id, '
      'truncate_index, ?, summary, '
      'last_summarized_message_count, chat_suggestions_json, '
      'NULL, COALESCE((SELECT MAX(message_order) '
      'FROM merge_source.message_rows WHERE conversation_id = ?), -1), '
      'chat_model_provider, chat_model_id, extras_json '
      'FROM merge_source.conversation_rows WHERE id = ?;',
      [targetId, jsonEncode(targetSelections), sourceId, sourceId],
    );
    await _db.customStatement(
      'INSERT INTO main.conversation_mcp_server_rows '
      '(conversation_id, server_id, ordinal) '
      'SELECT ?, server_id, ordinal FROM merge_source.conversation_mcp_server_rows '
      'WHERE conversation_id = ?;',
      [targetId, sourceId],
    );
    final remappedRows = <List<String?>>[];
    for (final row in sourceMessages) {
      final id = row.read<String>('id');
      final target = messageIdMap[id]!;
      if (remapping) {
        remappedRows.add([id, target, groupIdMap[row.data['group_id']]]);
      }
      if (row.read<bool>('has_quotes')) importedQuoteIds.add(target);
    }
    // All three copies use revision ownership, including for old snapshots
    // whose denormalized part conversation_id is stale.
    final mapping = remapping
        ? r"SELECT json_extract(value,'$[0]'), json_extract(value,'$[1]'), json_extract(value,'$[2]') FROM json_each(?)"
        : 'SELECT id, id, group_id FROM merge_source.message_rows WHERE conversation_id = ?';
    final mapped = 'WITH mapped(original, target, target_group) AS ($mapping)';
    final copyArgs = [
      remapping ? jsonEncode(remappedRows) : sourceId,
      targetId,
    ];
    await _db.customStatement(
      '$mapped INSERT INTO main.message_rows '
      '(id, conversation_id, role, timestamp, model_id, provider_id, '
      'total_tokens, is_streaming, reasoning_start_at, reasoning_finished_at, '
      'translation, reasoning_segments_json, group_id, version, prompt_tokens, '
      'completion_tokens, cached_tokens, duration_ms, message_order, updated_at, '
      'sender_id, extras_json) '
      'SELECT target, ?, role, timestamp, model_id, provider_id, total_tokens, '
      '0, reasoning_start_at, reasoning_finished_at, translation, '
      'reasoning_segments_json, target_group, version, prompt_tokens, '
      'completion_tokens, cached_tokens, duration_ms, message_order, updated_at, '
      'sender_id, extras_json FROM mapped JOIN merge_source.message_rows m '
      'ON m.id = mapped.original',
      copyArgs,
    );
    await _db.customStatement(
      '$mapped INSERT INTO main.message_part_rows '
      '(conversation_id, revision_id, ordinal, kind, payload, created_at, updated_at) '
      'SELECT ?, target, ordinal, kind, payload, created_at, updated_at '
      'FROM mapped JOIN merge_source.message_part_rows p ON p.revision_id = mapped.original',
      copyArgs,
    );
    await _db.customStatement(
      '$mapped INSERT INTO main.provider_artifact_rows '
      '(conversation_id, revision_id, kind, payload, created_at, updated_at) '
      'SELECT ?, target, kind, payload, created_at, updated_at '
      'FROM mapped JOIN merge_source.provider_artifact_rows a ON a.revision_id = mapped.original',
      copyArgs,
    );
    await UiStateTransfer(_db).copyFromBackup(
      sourceConversationId: sourceId,
      targetConversationId: targetId,
      messageIdMap: messageIdMap,
    );
    await _genUiSearch.sealImportedConversation(targetId);
    final importedCompression = await _compressionSettingsFrom(
      'merge_source',
      sourceId,
    );
    final importedTemplateId = importedCompression['templateId'] as String;
    await compression.saveOverrides(targetId, {
      ...importedCompression,
      'mode': 'off',
      'templateId':
          compressionTemplateIds[importedTemplateId] ?? importedTemplateId,
    });
    final sourceImages = await _db
        .customSelect(
          'SELECT payload FROM merge_source.extension_entity_rows WHERE kind=? AND id=?',
          variables: [
            Variable<String>(ImageContextSettings.entityKind),
            Variable<String>(sourceId),
          ],
        )
        .getSingleOrNull();
    if (sourceImages != null) {
      await _copyImageContext(
        sourceId,
        targetId,
        messageIdMap,
        payload: sourceImages.read<String>('payload'),
      );
    } else {
      await _remapChatImageSources(targetId, messageIdMap);
    }
    if (sourceContext != null) {
      await _copyContextOperations(
        sourceId: sourceId,
        targetId: targetId,
        groups: groupIdMap,
        messages: messageIdMap,
        sourcePayload: sourceContext,
        completeHistory: true,
      );
    }
    // Merged revisions bypass _replaceMessageParts, so queue the
    // attachment-bearing ones for the asset-reference backfill before GC can
    // treat their files as unreferenced.
    await _db.customStatement(
      'INSERT OR IGNORE INTO asset_reference_dirty_rows(revision_id) '
      'SELECT DISTINCT revision_id FROM main.message_part_rows '
      "WHERE conversation_id = ? AND (kind IN ('image', 'file') "
      "OR (kind = 'tool_call' AND (payload LIKE '%\"previewImage\"%' "
      "OR payload LIKE '%\"chatImage\"%')));",
      [targetId],
    );
  }

  Future<Set<String>> existingBackupMessageIds(Iterable<String> ids) async {
    final existing = <String>{};
    for (final page in ids.slices(512)) {
      final rows =
          await (_db.selectOnly(_db.messageRows)
                ..addColumns([_db.messageRows.id])
                ..where(_db.messageRows.id.isIn(page)))
              .get();
      existing.addAll(rows.map((r) => r.read(_db.messageRows.id)!));
    }
    return existing;
  }

  /// Legacy merge appends missing revisions to the existing local order.
  /// Preserve the conversation's settings, timestamp and version selections.
  Future<int> appendBackupMessages(
    String conversationId,
    Iterable<ChatMessage> messages,
  ) => _writeTransaction(() async {
    final row = await (_db.select(
      _db.conversationRows,
    )..where((c) => c.id.equals(conversationId))).getSingle();
    var order = await _nextMessageOrder(conversationId);
    final firstOrder = order;
    for (final page in _backupPages(messages, _backupMessageBytes)) {
      final existing = await existingBackupMessageIds(page.map((m) => m.id));
      final pending = <({ChatMessage message, int messageOrder})>[];
      for (final message in page) {
        if (message.conversationId != conversationId) {
          throw StateError('message_conversation');
        }
        if (existing.add(message.id)) {
          pending.add((message: message, messageOrder: order++));
        }
      }
      if (pending.isEmpty) continue;
      if (pending.first.messageOrder == firstOrder && row.truncateIndex >= 0) {
        await readContextOperations(conversationId);
        await (_db.update(_db.conversationRows)
              ..where((c) => c.id.equals(conversationId)))
            .write(const ConversationRowsCompanion(truncateIndex: Value(-1)));
      }
      await _writeBackupData(
        conversations: const [],
        messages: pending,
        messageInsertMode: InsertMode.insert,
      );
    }
    return order - firstOrder;
  });

  static Iterable<({ChatMessage message, int messageOrder})>
  orderBackupMessages(Iterable<ChatMessage> messages) sync* {
    final next = <String, int>{};
    for (final message in messages) {
      final order = next[message.conversationId] ?? 0;
      next[message.conversationId] = order + 1;
      yield (message: message, messageOrder: order);
    }
  }

  /// Always admit a single oversized record so import can make progress.
  /// Payloads for an entire long conversation never occupy one write batch.
  static Iterable<List<T>> _backupPages<T>(
    Iterable<T> items,
    int Function(T) sizeOf,
  ) sync* {
    var page = <T>[];
    var bytes = 0;
    for (final item in items) {
      final size = sizeOf(item);
      if (page.isNotEmpty &&
          (page.length >= 32 || bytes + size > 2 * 1024 * 1024)) {
        yield page;
        page = [];
        bytes = 0;
      }
      page.add(item);
      bytes += size;
    }
    if (page.isNotEmpty) yield page;
  }

  static int _backupMessageBytes(ChatMessage message) {
    var units =
        (message.reasoningText?.length ?? 0) +
        (message.translation?.length ?? 0) +
        (message.reasoningSegmentsJson?.length ?? 0);
    for (final part in message.parts) {
      units += switch (part) {
        ImagePart(:final uri) || FilePart(:final uri) => uri.length,
        _ => part.encodePayload().length,
      };
    }
    return units * 2;
  }

  Future<void> _writeBackupDataBatched({
    required List<Conversation> conversations,
    required Iterable<({ChatMessage message, int messageOrder})> messages,
    required Map<String, List<Map<String, dynamic>>> toolEventsByMessageId,
    required Map<String, String> geminiSignaturesByMessageId,
  }) async {
    final remainingToolIds = toolEventsByMessageId.keys.toSet();
    var pendingConversations = conversations;
    for (final page in _backupPages(
      messages,
      (entry) => _backupMessageBytes(entry.message),
    )) {
      await _writeBackupData(
        conversations: pendingConversations,
        messages: page,
        toolEventsByMessageId: toolEventsByMessageId,
      );
      for (final entry in page) {
        remainingToolIds.remove(entry.message.id);
      }
      pendingConversations = const [];
    }
    if (pendingConversations.isNotEmpty) {
      await _writeBackupData(
        conversations: pendingConversations,
        messages: const [],
      );
    }
    // File-backed overlays can be much larger than the corresponding messages.
    // Decode each only when its destination row is ready to write.
    for (final id in remainingToolIds) {
      await _writeToolEvents(id, toolEventsByMessageId[id]!);
    }
    for (final id in geminiSignaturesByMessageId.keys) {
      await _upsertGeminiThoughtSignature(id, geminiSignaturesByMessageId[id]!);
    }
  }

  Future<void> _writeBackupData({
    required List<Conversation> conversations,
    required List<({ChatMessage message, int messageOrder})> messages,
    Map<String, List<Map<String, dynamic>>> toolEventsByMessageId = const {},
    InsertMode messageInsertMode = InsertMode.insertOrReplace,
  }) async {
    genUiStates.invalidateAfterCommit(
      conversations: {
        for (final conversation in conversations) conversation.id,
      },
      revisions: {for (final entry in messages) entry.message.id},
    );
    if (conversations.isNotEmpty || messages.isNotEmpty) {
      await _invalidateEmptyAcknowledgement();
    }
    // A fresh plain-text revision has no saved UI state, attachment references
    // or previous parts to reconcile. Insert those parts with the message rows.
    final plain = <String, ChatMessage>{};
    final seen = <String>{};
    for (final entry in messages) {
      final m = entry.message;
      if (!seen.add(m.id)) {
        plain.remove(m.id);
      } else if (m.parts.length == 1 &&
          m.parts.first is TextPart &&
          m.reasoningText == null &&
          m.reasoningStartAt == null &&
          !toolEventsByMessageId.containsKey(m.id) &&
          !_checkpointParts.containsKey(m.id) &&
          !_checkpointProjections.containsKey(m.id) &&
          !UiMessageSource.of(m.parts).hasCandidate) {
        plain[m.id] = m;
      }
    }
    if (plain.isNotEmpty && messageInsertMode != InsertMode.insert) {
      for (final id in await existingBackupMessageIds(plain.keys)) {
        plain.remove(id);
      }
    }
    await _db.batch((batch) {
      for (final conversation in conversations) {
        batch.insert(
          _db.conversationRows,
          _conversationCompanion(conversation),
          mode: InsertMode.insertOrReplace,
        );
        for (var i = 0; i < conversation.mcpServerIds.length; i++) {
          batch.insert(
            _db.conversationMcpServerRows,
            ConversationMcpServerRowsCompanion.insert(
              conversationId: conversation.id,
              serverId: conversation.mcpServerIds[i],
              ordinal: i,
            ),
            mode: InsertMode.insertOrReplace,
          );
        }
      }
      for (final entry in messages) {
        batch.insert(
          _db.messageRows,
          _messageCompanion(entry.message, entry.messageOrder),
          mode: messageInsertMode,
        );
      }
      final now = DateTime.now().toUtc();
      for (final m in plain.values) {
        batch.insert(
          _db.messagePartRows,
          MessagePartRowsCompanion.insert(
            conversationId: m.conversationId,
            revisionId: m.id,
            ordinal: 0,
            kind: 'text',
            payload: (m.parts.first as TextPart).text,
            createdAt: m.timestamp,
            updatedAt: now.isBefore(m.timestamp) ? m.timestamp : now,
          ),
        );
      }
    });
    // Parts/artifacts are the only persistence for tool events and thought
    // signatures; the legacy tables no longer receive writes.
    for (final entry in messages) {
      final id = entry.message.id;
      if (plain.containsKey(id)) continue;
      await _replaceMessageParts(
        entry.message,
        toolEvents: toolEventsByMessageId[id],
        // The import reads back from SQLite. Keeping a UI callback for every
        // input snapshot would pin its entire body until the commit.
        publishStorageParts: false,
      );
    }
    // _replaceMessageParts already queues attachment-bearing revisions; the
    // bulk mark stays as cheap insurance for the asset backfill invariant.
    await _markMessageAssetReferencesDirtyBatch([
      for (final entry in messages)
        if (_messageHasAttachmentParts(entry.message)) entry.message.id,
    ]);
  }

  Future<void> updateMessage(ChatMessage message) async {
    await _writeTransaction(() async {
      final before = await getMessage(message.id);
      if (before != null &&
          !before.isStreaming &&
          (!listEquals(before.parts, message.parts) ||
              !listEquals(before.quotes, message.quotes))) {
        await _revokeContextForGroups(message.conversationId, {
          message.groupId ?? message.id,
        });
      }
      await _updateMessageRow(message);
      await _replaceMessageParts(message);
    });
  }

  Future<void> _updateMessageRow(ChatMessage message) async {
    final current = await (_db.select(
      _db.messageRows,
    )..where((t) => t.id.equals(message.id))).getSingleOrNull();
    if (current == null) return;
    await _invalidateEmptyAcknowledgement();
    await (_db.update(
      _db.messageRows,
    )..where((t) => t.id.equals(message.id))).write(
      _messageUpdate(message).copyWith(
        extrasJson: Value(
          _encodeTokenExtras(
            current.extrasJson,
            reasoningTokens: message.reasoningTokens,
            cacheWriteTokens: message.cacheWriteTokens,
            finishUsage: Value(message.finishUsage),
            requestUsages: message.requestUsages,
            requestCount: message.requestCount,
            firstResponseMs: message.firstResponseMs,
            firstTokenMs: message.firstTokenMs,
            quotes: message.quotes,
          ),
        ),
      ),
    );
  }

  /// Partial-column UPDATE: only the non-null fields are written, so
  /// concurrent writers touching disjoint columns cannot clobber each other.
  /// Message parts are rebuilt when [parts], content, or reasoning text
  /// changes; the other columns never affect parts. Returns the post-update
  /// message,
  /// or null when no row matches [messageId].
  Future<bool> waitForFinishedMessage(String messageId) async {
    final table = _db.messageRows;
    final row =
        await (_db.selectOnly(table)
              ..addColumns([table.isStreaming])
              ..where(table.id.equals(messageId)))
            .watchSingleOrNull()
            .firstWhere((row) => row?.read(table.isStreaming) != true);
    return row != null;
  }

  Future<ChatMessage?> updateFinishedMessageParts(
    String messageId,
    List<MessagePart> Function(List<MessagePart>) transform,
  ) => _writeTransaction(() async {
    final current = await getMessage(messageId);
    if (current == null || current.isStreaming) return null;
    final parts = transform(current.parts);
    if (identical(parts, current.parts)) return current;
    await markMessageAssetReferencesDirty(messageId);
    return updateMessageFields(messageId, parts: parts);
  });

  Future<ChatMessage?> updateMessageFields(
    String messageId, {
    String? content,
    List<MessagePart>? parts,
    int? totalTokens,
    bool? isStreaming,
    String? reasoningText,
    DateTime? reasoningStartAt,
    DateTime? reasoningFinishedAt,
    String? translation,
    String? reasoningSegmentsJson,
    int? promptTokens,
    int? completionTokens,
    int? cachedTokens,
    int? durationMs,
    int? reasoningTokens,
    int? cacheWriteTokens,
  }) {
    final companion = MessageRowsCompanion(
      updatedAt: Value(DateTime.now().toUtc()),
      totalTokens: totalTokens != null
          ? Value(totalTokens)
          : const Value.absent(),
      isStreaming: isStreaming != null
          ? Value(isStreaming)
          : const Value.absent(),
      reasoningStartAt: reasoningStartAt != null
          ? Value(reasoningStartAt)
          : const Value.absent(),
      reasoningFinishedAt: reasoningFinishedAt != null
          ? Value(reasoningFinishedAt)
          : const Value.absent(),
      translation: translation != null
          ? Value(translation)
          : const Value.absent(),
      reasoningSegmentsJson: reasoningSegmentsJson != null
          ? Value(reasoningSegmentsJson)
          : const Value.absent(),
      promptTokens: promptTokens != null
          ? Value(promptTokens)
          : const Value.absent(),
      completionTokens: completionTokens != null
          ? Value(completionTokens)
          : const Value.absent(),
      cachedTokens: cachedTokens != null
          ? Value(cachedTokens)
          : const Value.absent(),
      durationMs: durationMs != null ? Value(durationMs) : const Value.absent(),
    );
    return _writeTransaction(() async {
      var write = companion;
      final current = await (_db.select(
        _db.messageRows,
      )..where((t) => t.id.equals(messageId))).getSingleOrNull();
      if (current == null) return null;
      if (!current.isStreaming && (content != null || parts != null)) {
        final before = await getMessage(messageId);
        if (before != null &&
            ((content != null && content != before.content) ||
                (parts != null && !listEquals(parts, before.parts)))) {
          await _revokeContextForGroups(current.conversationId, {
            current.groupId ?? current.id,
          });
        }
      }
      await _invalidateEmptyAcknowledgement();
      if (reasoningTokens != null || cacheWriteTokens != null) {
        write = companion.copyWith(
          extrasJson: Value(
            _encodeTokenExtras(
              current.extrasJson,
              reasoningTokens: reasoningTokens,
              cacheWriteTokens: cacheWriteTokens,
            ),
          ),
        );
      }
      await (_db.update(
        _db.messageRows,
      )..where((t) => t.id.equals(messageId))).write(write);
      final updated = await getMessage(messageId);
      if (updated == null) return null;
      if (content == null && reasoningText == null && parts == null) {
        if (reasoningSegmentsJson != null) {
          await genUiStates.reconcileSource(updated);
        }
        if ((reasoningSegmentsJson != null || isStreaming != null) &&
            UiMessageSource.of(updated.parts).hasCandidate) {
          await _genUiSearch.seal(updated);
        }
        return updated;
      }
      var nextParts = updated.parts;
      if (parts != null) {
        nextParts = parts;
      } else if (content != null) {
        nextParts = ChatMessage.partsWithRedistributedText(nextParts, content);
      }
      if (reasoningText != null) {
        nextParts = ChatMessage.partsWithReplacedReasoning(
          nextParts,
          reasoningText,
        );
      }
      final corrected = updated.copyWith(
        parts: nextParts,
        reasoningText: reasoningText ?? updated.reasoningText,
      );
      await _replaceMessageParts(corrected);
      return corrected;
    });
  }

  Future<bool> updateStreamingCheckpoint(
    ChatMessage message,
    List<Map<String, dynamic>> toolEvents, {
    String? generationRunId,
    int? checkpointSeq,
  }) {
    if ((generationRunId == null) != (checkpointSeq == null)) {
      throw ArgumentError('generationRunId and checkpointSeq must pair');
    }
    return _observer.measure(
      message.isStreaming
          ? ChatDatabaseOperation.commandStreamingCheckpoint
          : ChatDatabaseOperation.commandFinalCheckpoint,
      () => _updateStreamingCheckpoint(
        message,
        toolEvents,
        generationRunId: generationRunId,
        checkpointSeq: checkpointSeq,
      ),
    );
  }

  Future<bool> _updateStreamingCheckpoint(
    ChatMessage message,
    List<Map<String, dynamic>> toolEvents, {
    String? generationRunId,
    int? checkpointSeq,
  }) => _writeTransaction(() async {
    // Guard against a late flush resurrecting an already-finalized message.
    // A streaming snapshot (is_streaming = true) that arrives after the
    // terminal write has committed (row is_streaming = 0) must not overwrite
    // the terminal content or flip is_streaming back on (which would also
    // unindex it from search). Final writes carry is_streaming = false and
    // are unaffected.
    if (message.isStreaming) {
      final existing =
          await (_db.select(_db.messageRows)
                ..where((row) => row.id.equals(message.id))
                ..limit(1))
              .getSingleOrNull();
      if (existing != null && !existing.isStreaming) {
        return false;
      }
    }
    // Keep message_rows (incl. is_streaming) ahead of parts rewrite so the
    // FTS finalize trigger indexes the pre-rewrite text part correctly.
    await _updateMessageRow(message);
    await _replaceMessageParts(
      message,
      toolEvents: toolEvents,
      streamingCheckpoint: true,
    );
    if (generationRunId != null && checkpointSeq != null) {
      await GenerationRunCommands(_db).checkpoint(
        id: generationRunId,
        targetRevisionId: message.id,
        checkpointSeq: checkpointSeq,
        updatedAt: DateTime.now().toUtc(),
      );
    }
    return true;
  });

  final _checkpointParts = <String, ChatMessage>{};
  final _checkpointRoundPayloads = <String, Map<int, String>>{};

  @Deprecated('legacy/test only; rewrites the complete conversation order')
  Future<void> updateConversationMessages({
    required Conversation conversation,
    required List<String> messageIds,
  }) async {
    await _db.transaction(() async {
      await _invalidateEmptyAcknowledgement();
      await _db
          .into(_db.conversationRows)
          .insertOnConflictUpdate(
            _conversationCompanion(
              conversation.copyWith(messageIds: List<String>.of(messageIds)),
            ),
          );
      await _replaceMcpServers(conversation.id, conversation.mcpServerIds);
      await _rewriteMessageOrder(conversation.id, messageIds);
    });
  }

  /// Tombstone scope recorded by [deleteConversation].
  static const tombstoneScopeConversation = 'conversation';

  /// How long deletion tombstones are kept before being pruned. Pruning
  /// happens opportunistically inside [deleteConversation]'s transaction.
  static const tombstoneRetention = Duration(days: 90);

  /// Deletes [id] and records a tombstone in the same transaction so a future
  /// sync can propagate the deletion to other devices.
  ///
  /// Bulk resets (overwrite restore, importer wipes) go through
  /// [clearAllData], which clears tombstones instead of writing them:
  /// replacing the whole local state is not a cross-device deletion intent.
  /// Draft conversations never reach this method (they are not persisted), so
  /// no tombstone is written for them.
  Future<void> deleteConversation(
    String id, {
    ArchiveDeletion? archive,
  }) => composerDrafts.delete(
    id,
    deleteConversation: () async {
      if (archive != null) {
        // The composer queue may have waited behind a restore. Validate in
        // the delete transaction, before touching the draft or any messages.
        final row =
            await (_db.selectOnly(_db.conversationRows)
                  ..addColumns([_db.conversationRows.extrasJson])
                  ..where(_db.conversationRows.id.equals(id)))
                .getSingleOrNull();
        final extras = row?.read(_db.conversationRows.extrasJson);
        if (extras == null ||
            _decodeExtrasJson(extras)[Conversation.archiveKey] !=
                archive.timestamp) {
          throw StateError('archive_changed');
        }
      }
      if (!await _deleteConversationRows(id)) return;
      await _deleteSubagents(id, childIds: archive?.childIds);
      await _acknowledgeIntentionalEmptyState();
      archive?.checkBeforeCommit();
    },
  );

  Future<void> _deleteSubagents(
    String parentId, {
    List<String>? childIds,
    Iterable<String>? messageIds,
    String? groupId,
  }) async {
    if (childIds != null && childIds.isEmpty) return;
    final children = await _db
        .customSelect(
          "SELECT id FROM conversation_rows WHERE (CASE WHEN json_valid(extras_json) THEN json_extract(extras_json, '\$.subagent.parent') END) = ?"
          "${childIds == null ? '' : ' AND id IN (SELECT value FROM json_each(?))'}"
          "${messageIds == null ? '' : " AND json_extract(extras_json, '\$.subagent.message') IN (SELECT value FROM json_each(?))"}"
          "${groupId == null ? '' : " AND json_extract(extras_json, '\$.subagent.group') = ?"}",
          variables: [
            Variable<String>(parentId),
            if (childIds != null) Variable<String>(jsonEncode(childIds)),
            if (messageIds != null)
              Variable<String>(jsonEncode(messageIds.toList())),
            if (groupId != null) Variable<String>(groupId),
          ],
        )
        .get();
    for (final row in children) {
      await _deleteConversationRows(row.read<String>('id'));
    }
  }

  Future<bool> _deleteConversationRows(String id) async {
    genUiStates.invalidateAfterCommit(conversations: {id});
    final deleted = await (_db.delete(
      _db.conversationRows,
    )..where((t) => t.id.equals(id))).go();
    if (deleted == 0) return false;
    await (_db.delete(_db.extensionEntityRows)..where(
          (row) =>
              row.kind.isIn([
                ContextOperation.entityKind,
                'contextCompressionTask',
                CompressionConfig.conversationKind,
                ImageContextSettings.entityKind,
                MessageFavoritesRepository.kind,
                _mergeLinksReceipt,
              ]) &
              row.ownerId.equals(id),
        ))
        .go();
    final now = DateTime.now().toUtc();
    await _db
        .into(_db.tombstoneRows)
        .insertOnConflictUpdate(
          TombstoneRowsCompanion.insert(
            scope: tombstoneScopeConversation,
            entityId: id,
            deletedAt: now,
          ),
        );
    await (_db.delete(_db.tombstoneRows)..where(
          (t) => t.deletedAt.isSmallerThanValue(
            now.subtract(tombstoneRetention).microsecondsSinceEpoch,
          ),
        ))
        .go();
    return true;
  }

  /// Reads deletion tombstones, newest first, optionally filtered by [scope].
  Future<List<TombstoneRow>> readTombstones({String? scope}) {
    final query = _db.select(_db.tombstoneRows)
      ..orderBy([(t) => OrderingTerm.desc(t.deletedAt)]);
    if (scope != null) {
      query.where((t) => t.scope.equals(scope));
    }
    return query.get();
  }

  Future<String?> getMessageConversationId(String messageId) async {
    final row =
        await (_db.selectOnly(_db.messageRows)
              ..addColumns([_db.messageRows.conversationId])
              ..where(_db.messageRows.id.equals(messageId)))
            .getSingleOrNull();
    return row?.read(_db.messageRows.conversationId);
  }

  Future<void> deleteMessage(String messageId) async {
    final conversationId = await getMessageConversationId(messageId);
    if (conversationId == null) return;
    await deleteMessages(
      conversationId: conversationId,
      messageIds: {messageId},
      versionSelectionChanges: const {},
      includeMessageIds: false,
    );
  }

  Future<bool> canDeleteOtherVersions(
    String conversationId,
    String retainedMessageId,
    Set<String> messageIds,
  ) => _db.transaction(() async {
    if (messageIds.isEmpty || messageIds.contains(retainedMessageId)) {
      return false;
    }
    await _timelineIndex.ensureConversation(conversationId);
    // Confirm exact group membership and its current selection, without
    // counting earlier slots just to find the retained revision's index.
    final row = await _db
        .customSelect(
          '''
SELECT g.version_count, ${MessageTimelineIndex.selectedRevision('g')} AS selected_id,
  (SELECT COUNT(*) FROM json_each(?3) ids
   CROSS JOIN timeline_revision_rows r ON r.revision_id=ids.value
   WHERE r.conversation_id=g.conversation_id AND r.group_id=g.group_id) AS matched
FROM timeline_revision_rows kept
JOIN timeline_group_rows g ON g.conversation_id=kept.conversation_id AND g.group_id=kept.group_id
LEFT JOIN timeline_selection_rows s ON s.conversation_id=g.conversation_id AND s.group_id=g.group_id
WHERE kept.conversation_id=?1 AND kept.revision_id=?2
''',
          variables: [
            Variable<String>(conversationId),
            Variable<String>(retainedMessageId),
            Variable<String>(jsonEncode(messageIds.toList())),
          ],
        )
        .getSingleOrNull();
    return row != null &&
        row.read<String>('selected_id') == retainedMessageId &&
        row.read<int>('version_count') == messageIds.length + 1 &&
        row.read<int>('matched') == messageIds.length;
  });

  Future<DeletedMessagesResult?> deleteMessages({
    required String conversationId,
    required Set<String> messageIds,
    required Map<String, int?>? versionSelectionChanges,
    Set<String>? expectedGroupRevisionIds,
    bool includeMessageIds = true,
    String? retainedMessageId,
    String? expectedContextState,
  }) {
    return _observer.measure(
      ChatDatabaseOperation.commandDeleteMessages,
      () async {
        return _deleteMessages(
          includeMessageIds: includeMessageIds,
          expectedGroupRevisionIds: expectedGroupRevisionIds == null
              ? null
              : Set.unmodifiable(expectedGroupRevisionIds),
          expectedContextState: expectedContextState,
          conversationId: conversationId,
          messageIds: Set.unmodifiable(messageIds),
          versionSelectionChanges: versionSelectionChanges == null
              ? null
              : Map.unmodifiable(versionSelectionChanges),
          retainedMessageId: retainedMessageId,
        );
      },
    );
  }

  Future<DeletedMessagesResult?> _deleteMessages({
    required String conversationId,
    required Set<String> messageIds,
    required Map<String, int?>? versionSelectionChanges,
    Set<String>? expectedGroupRevisionIds,
    bool includeMessageIds = false,
    String? retainedMessageId,
    String? expectedContextState,
  }) async {
    if (messageIds.isEmpty) return null;
    for (final entry
        in (versionSelectionChanges ?? const <String, int?>{}).entries) {
      if (entry.key.isEmpty || (entry.value != null && entry.value! < 0)) {
        throw ArgumentError.value(
          versionSelectionChanges,
          'versionSelectionChanges',
          'Group IDs must be non-empty and versions non-negative.',
        );
      }
    }
    return _writeTransaction(() async {
      final checkedState = await _assertContextState(
        conversationId,
        expectedContextState,
      );
      final conversationRow = await (_db.select(
        _db.conversationRows,
      )..where((row) => row.id.equals(conversationId))).getSingleOrNull();
      if (conversationRow == null) return null;
      final headers = await getVersionHeadersForRevisions(
        conversationId,
        messageIds,
      );
      // A concurrent edit may have committed before the service published its
      // revision. Apply only the group membership the window will display.
      if (expectedGroupRevisionIds != null &&
          (headers.length != expectedGroupRevisionIds.length ||
              headers.any(
                (row) => !expectedGroupRevisionIds.contains(row.id),
              ))) {
        return null;
      }
      final deletedRows = [
        for (final header in headers)
          if (messageIds.contains(header.id)) header,
      ];
      if (deletedRows.isEmpty) return null;
      // Only inactive siblings may be removed without invalidating context.
      // Recheck the confirmed set and selection inside the write transaction.
      if (retainedMessageId != null &&
          !await canDeleteOtherVersions(
            conversationId,
            retainedMessageId,
            messageIds,
          )) {
        return null;
      }
      if (deletedRows.length != messageIds.length) {
        throw StateError('delete_messages_not_found');
      }

      await _deleteSubagents(conversationId, messageIds: messageIds);
      final currentConversation = await _conversationFromRow(
        conversationRow,
        includeMessageIds: false,
      );
      final selections = Map<String, int>.from(
        currentConversation.versionSelections,
      );
      final byGroup = headers.groupListsBy(ContextHistory.group);
      // A version switch may have committed before the new body is visible.
      final changes =
          versionSelectionChanges ??
          {
            for (final group in byGroup.entries)
              group.key: nextMessageVersionAfterDeletion(
                versionsBefore: group.value,
                deletedMessageIds: messageIds,
                oldSelection: selections[group.key],
              ),
          };
      for (final entry in changes.entries) {
        final version = entry.value;
        if (version == null) {
          selections.remove(entry.key);
        } else {
          selections[entry.key] = version;
        }
      }
      final changedGroups = deletedRows.map(ContextHistory.group).toSet();
      final removedGroups = <String>{};
      final anchors = <ChatMessage, ChatMessage>{};
      for (final entry in byGroup.entries) {
        final versions = entry.value;
        final anchor = versions.first;
        if (!messageIds.contains(anchor.id)) continue;
        final survivor = versions.firstWhereOrNull(
          (m) => !messageIds.contains(m.id),
        );
        if (survivor == null) {
          removedGroups.add(entry.key);
          selections.remove(entry.key);
        } else {
          anchors[anchor] = survivor;
        }
      }

      await _revokeContextForGroups(
        conversationId,
        {if (retainedMessageId == null) ...changedGroups, ...changes.keys},
        checkedState: checkedState,
        removedGroups: retainedMessageId == null ? removedGroups : const {},
      );
      genUiStates.invalidateAfterCommit(revisions: messageIds);
      // Child tables without a cascading foreign key must be cleaned first.
      // SQL parameter counts stay bounded even for a select-all deletion.
      await _db.batch((batch) {
        for (final ids in messageIds.slices(500)) {
          batch.deleteWhere(
            _db.generationRunRows,
            (row) => row.targetRevisionId.isIn(ids),
          );
          batch.deleteWhere(
            _db.providerArtifactRows,
            (row) => row.revisionId.isIn(ids),
          );
          batch.deleteWhere(
            _db.extensionEntityRows,
            (row) =>
                row.kind.equals(MessageFavoritesRepository.kind) &
                row.id.isIn(ids),
          );
          batch.deleteWhere(_db.messageRows, (row) => row.id.isIn(ids));
        }
        // The deleted anchor's order is now free. Reuse it even when the
        // surviving sibling was appended at the end of the conversation.
        for (final entry in anchors.entries) {
          batch.update(
            _db.messageRows,
            MessageRowsCompanion(
              messageOrder: Value(entry.key.storageOrder!),
              updatedAt: Value(DateTime.now().toUtc()),
            ),
            where: (row) => row.id.equals(entry.value.id),
          );
        }
      });
      await _normalizeVersionSelections(conversationId, selections);
      final conversation = currentConversation.copyWith(
        truncateIndex: -1,
        messageIds: includeMessageIds
            ? await getMessageIds(conversationId)
            : const [],
        versionSelections: selections,
        chatSuggestions: retainedMessageId == null
            ? const <String>[]
            : currentConversation.chatSuggestions,
        updatedAt: DateTime.now(),
      );
      await _writeConversationVersions(
        conversation,
        clearSuggestions: retainedMessageId == null,
      );
      return (
        conversation: conversation,
        messages: deletedRows,
        anchorReplacements: {
          for (final entry in anchors.entries) entry.key.id: entry.value.id,
        },
      );
    });
  }

  /// A deletion also repairs stale selections from imports. Probe the saved
  /// versions by index; only missing selections need a replacement.
  Future<void> _normalizeVersionSelections(
    String conversationId,
    Map<String, int> selections,
  ) async {
    if (selections.isEmpty) return;
    final rows = await _db
        .customSelect(
          '''
SELECT s.key AS group_id, (SELECT MAX(version) FROM (
  SELECT MAX(m.version) AS version FROM message_rows m WHERE m.conversation_id=?1 AND m.group_id=s.key
  UNION ALL SELECT m.version FROM message_rows m WHERE m.conversation_id=?1 AND m.id=s.key AND m.group_id IS NULL
)) AS latest
FROM json_each(?2) s WHERE NOT EXISTS (
  SELECT 1 FROM message_rows m WHERE m.conversation_id=?1 AND m.group_id=s.key AND m.version=s.value
  UNION ALL SELECT 1 FROM message_rows m WHERE m.conversation_id=?1 AND m.id=s.key AND m.group_id IS NULL AND m.version=s.value
)
''',
          variables: [
            Variable<String>(conversationId),
            Variable<String>(jsonEncode(selections)),
          ],
        )
        .get();
    for (final row in rows) {
      final groupId = row.read<String>('group_id');
      final latest = row.readNullable<int>('latest');
      if (latest == null) {
        selections.remove(groupId);
      } else {
        selections[groupId] = latest;
      }
    }
  }

  Future<void> clearAllData() async {
    await _writeTransaction(() async {
      await _clearChatRows();
      await _acknowledgeIntentionalEmptyState();
    });
  }

  Future<void> _clearChatRows() async {
    genUiStates.invalidateAfterCommit(all: true);
    await _db.customUpdate(
      "DELETE FROM extension_entity_rows WHERE kind IN ('$_mergeLinksReceipt','composerDraft','composerNewEntry','composerPrivateFile','composerPublishedFile','conversationContext','contextCompressionTask','conversationImageContext','conversationCompression','messageFavorite')",
      updates: {_db.extensionEntityRows},
      updateKind: UpdateKind.delete,
    );
    await _db.delete(_db.conversationMcpServerRows).go();
    await _db.delete(_db.messageRows).go();
    await _db.delete(_db.conversationRows).go();
    // A bulk reset replaces the whole local state; stale tombstones would
    // otherwise mark freshly imported conversations as deleted elsewhere.
    await _db.delete(_db.tombstoneRows).go();
    await (_db.delete(
      _db.chatStorageMetaRows,
    )..where((t) => t.key.equals(ChatStorageMetaKeys.activeStreamingIds))).go();
  }

  Future<List<Map<String, dynamic>>> getToolEvents(String messageId) async {
    return (await getToolEventsForMessages([messageId]))[messageId] ??
        const <Map<String, dynamic>>[];
  }

  Future<Map<String, List<Map<String, dynamic>>>> getToolEventsForMessages(
    Iterable<String> messageIds,
  ) async {
    final ids = messageIds.toSet();
    if (ids.isEmpty) return const {};
    final partRows =
        await (_db.select(_db.messagePartRows)
              ..where(
                (row) =>
                    row.revisionId.isIn(ids) & row.kind.equals('tool_call'),
              )
              ..orderBy([(row) => OrderingTerm.asc(row.ordinal)]))
            .get();
    final result = <String, List<Map<String, dynamic>>>{};
    for (final row in partRows) {
      final decoded = jsonDecode(row.payload);
      if (decoded is Map) {
        result
            .putIfAbsent(row.revisionId, () => <Map<String, dynamic>>[])
            .add(Map<String, dynamic>.from(decoded));
      }
    }
    return result;
  }

  Future<void> setToolEvents(
    String messageId,
    List<Map<String, dynamic>> events,
  ) => _writeTransaction(() => _writeToolEvents(messageId, events));

  Future<void> _writeToolEvents(
    String messageId,
    List<Map<String, dynamic>> events,
  ) async {
    final message = await getMessage(messageId);
    if (message == null) throw StateError('tool_event_message_missing');
    await _replaceMessageParts(
      message,
      toolEvents: events,
      publishStorageParts: false,
    );
  }

  Future<void> mergeBackupArtifacts({
    required Map<String, List<Map<String, dynamic>>> toolEvents,
    required Map<String, String> signatures,
    required Set<String> temporaryMessageIds,
  }) => _writeTransaction(() async {
    final ids = {...toolEvents.keys, ...signatures.keys}
      ..removeAll(temporaryMessageIds);
    for (final page in ids.slices(512)) {
      // Ask SQLite for presence only. Existing tool results and signatures
      // can each be several MiB, including ones embedded in restored parts.
      final rows = await _db
          .customSelect(
            "SELECT value AS id, EXISTS (SELECT 1 FROM message_part_rows p "
            "WHERE p.revision_id = ids.value AND p.kind = 'tool_call' "
            "AND CASE WHEN json_valid(p.payload) THEN json_type(p.payload) = 'object' ELSE 0 END) AS has_tools, "
            "EXISTS (SELECT 1 FROM provider_artifact_rows a WHERE a.revision_id = ids.value "
            "AND a.kind = 'gemini_thought_signature' AND length(trim(a.payload)) > 0) AS has_signature "
            "FROM json_each(?) AS ids",
            variables: [Variable<String>(jsonEncode(page))],
          )
          .get();
      for (final row in rows) {
        final id = row.read<String>('id');
        if (!row.read<bool>('has_tools') && toolEvents.containsKey(id)) {
          await _writeToolEvents(id, toolEvents[id]!);
        }
        if (!row.read<bool>('has_signature') && signatures.containsKey(id)) {
          await _upsertGeminiThoughtSignature(id, signatures[id]!);
        }
      }
    }
  });

  Future<void> deleteToolEvents(String messageId) async {
    await _writeTransaction(() async {
      final message = await getMessage(messageId);
      if (message != null) {
        await _replaceMessageParts(
          message.copyWith(
            parts: [
              for (final part in message.parts)
                if (part is! ToolCallPart) part,
            ],
          ),
        );
      }
    });
  }

  Future<String?> getGeminiThoughtSignature(String messageId) async {
    final artifacts = await getProviderArtifactsForMessages([
      messageId,
    ], 'gemini_thought_signature');
    return artifacts[messageId];
  }

  /// revisionId → payload for every message among [messageIds] that carries
  /// a provider artifact of [kind].
  Future<Map<String, String>> getProviderArtifactsForMessages(
    Iterable<String> messageIds,
    String kind,
  ) async {
    final ids = messageIds.toSet();
    if (ids.isEmpty) return const {};
    final rows = await (_db.select(
      _db.providerArtifactRows,
    )..where((row) => row.revisionId.isIn(ids) & row.kind.equals(kind))).get();
    return <String, String>{
      for (final row in rows)
        if (row.payload.trim().isNotEmpty) row.revisionId: row.payload.trim(),
    };
  }

  /// The last measured reply is usually the newest assistant in the preview.
  /// Look it up by primary key before consuming any older message ids.
  Future<ProviderArtifactRow?> mostRecentSelectedArtifact(
    Iterable<String> newestFirst,
    String kind,
  ) async {
    final ids = newestFirst.iterator;
    if (!ids.moveNext()) return null;
    final newest =
        await (_db.select(_db.providerArtifactRows)..where(
              (row) =>
                  row.revisionId.equals(ids.current) & row.kind.equals(kind),
            ))
            .getSingleOrNull();
    if (newest != null) return newest;
    final older = <String>[];
    while (ids.moveNext()) {
      older.add(ids.current);
    }
    if (older.isEmpty) return null;
    // One bound array handles long histories and keeps unselected branches out.
    final row = await _db
        .customSelect(
          'SELECT a.* FROM json_each(?) ids JOIN provider_artifact_rows a '
          'ON a.revision_id = ids.value AND a.kind = ? ORDER BY ids.key LIMIT 1',
          variables: [
            Variable<String>(jsonEncode(older)),
            Variable<String>(kind),
          ],
        )
        .getSingleOrNull();
    return row == null ? null : _db.providerArtifactRows.map(row.data);
  }

  Future<void> setProviderArtifact(
    String messageId,
    String kind,
    String payload,
  ) async {
    await _db.transaction(() async {
      await _upsertProviderArtifact(messageId, kind, payload);
    });
  }

  static const String imageOcrArtifactKind = 'image_ocr_v1';

  /// Batch-load OCR artifacts for revisions.
  ///
  /// Returns revisionId → (contentHash → OCR text).
  Future<Map<String, Map<String, String>>> getImageOcrArtifacts(
    Iterable<String> revisionIds,
  ) async {
    final ids = revisionIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    if (ids.isEmpty) return const {};
    final rows =
        await (_db.select(_db.providerArtifactRows)..where(
              (row) =>
                  row.revisionId.isIn(ids) &
                  row.kind.equals(imageOcrArtifactKind),
            ))
            .get();
    final result = <String, Map<String, String>>{};
    for (final row in rows) {
      final items = _decodeImageOcrPayload(row.payload);
      if (items.isEmpty) continue;
      result[row.revisionId] = items;
    }
    return result;
  }

  /// Merge OCR items into the revision artifact and upsert.
  Future<void> upsertImageOcrArtifactItems({
    required String revisionId,
    required Map<String, String> items,
  }) async {
    final cleaned = <String, String>{
      for (final entry in items.entries)
        if (entry.key.trim().isNotEmpty && entry.value.trim().isNotEmpty)
          entry.key.trim(): entry.value.trim(),
    };
    if (cleaned.isEmpty) return;

    await _db.transaction(() async {
      final message = await (_db.select(
        _db.messageRows,
      )..where((row) => row.id.equals(revisionId))).getSingleOrNull();
      if (message == null) {
        throw StateError('provider_artifact_revision_missing');
      }

      final existingRows =
          await (_db.select(_db.providerArtifactRows)..where(
                (row) =>
                    row.revisionId.equals(revisionId) &
                    row.kind.equals(imageOcrArtifactKind),
              ))
              .get();
      final merged = <String, String>{
        for (final row in existingRows) ..._decodeImageOcrPayload(row.payload),
        ...cleaned,
      };
      final now = DateTime.now().toUtc();
      final createdAt = existingRows.isNotEmpty
          ? existingRows.first.createdAt
          : message.timestamp;
      final updatedAt = now.isBefore(createdAt) ? createdAt : now;
      await _db
          .into(_db.providerArtifactRows)
          .insertOnConflictUpdate(
            ProviderArtifactRowsCompanion.insert(
              conversationId: message.conversationId,
              revisionId: revisionId,
              kind: imageOcrArtifactKind,
              payload: _encodeImageOcrPayload(merged),
              createdAt: createdAt,
              updatedAt: updatedAt,
            ),
          );
    });
  }

  /// Copy still-present image OCR items from one revision to another.
  Future<void> inheritImageOcrArtifacts({
    required String fromRevisionId,
    required String toRevisionId,
    required Set<String> retainedContentHashes,
  }) async {
    if (retainedContentHashes.isEmpty) return;
    if (fromRevisionId == toRevisionId) return;
    final source = await getImageOcrArtifacts([fromRevisionId]);
    final items = source[fromRevisionId];
    if (items == null || items.isEmpty) return;
    final inherited = <String, String>{
      for (final entry in items.entries)
        if (retainedContentHashes.contains(entry.key) &&
            entry.value.trim().isNotEmpty)
          entry.key: entry.value.trim(),
    };
    if (inherited.isEmpty) return;
    await upsertImageOcrArtifactItems(
      revisionId: toRevisionId,
      items: inherited,
    );
  }

  /// Look up content hashes for known asset paths.
  ///
  /// Paths with multiple distinct content hashes are omitted so callers cannot
  /// accidentally reuse a stale hash after the file at that path changed.
  Future<Map<String, String>> getAssetContentHashesByPaths(
    Iterable<String> paths,
  ) async {
    final normalized = paths
        .map((path) => path.trim())
        .where((path) => path.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (normalized.isEmpty) return const {};
    final placeholders = List.filled(normalized.length, '?').join(', ');
    final rows = await _db
        .customSelect(
          '''
          SELECT path, content_hash
          FROM asset_rows
          WHERE path IN ($placeholders)
          ORDER BY last_referenced_at DESC, created_at DESC, id DESC;
          ''',
          variables: [for (final path in normalized) Variable<String>(path)],
        )
        .get();
    final hashesByPath = <String, Set<String>>{};
    for (final row in rows) {
      final path = row.read<String>('path');
      final hash = row.read<String>('content_hash');
      if (path.isEmpty || hash.isEmpty) continue;
      hashesByPath.putIfAbsent(path, () => <String>{}).add(hash);
    }
    return {
      for (final entry in hashesByPath.entries)
        if (entry.value.length == 1) entry.key: entry.value.single,
    };
  }

  /// Content hashes of image assets linked to a revision.
  Future<Set<String>> getMessageImageContentHashes(String revisionId) async {
    final id = revisionId.trim();
    if (id.isEmpty) return const {};
    final rows = await _db
        .customSelect(
          '''
      SELECT a.content_hash AS content_hash
      FROM message_asset_rows m
      JOIN asset_rows a ON a.id = m.asset_id
      WHERE m.revision_id = ? AND m.kind = 'image';
      ''',
          variables: [Variable<String>(id)],
        )
        .get();
    return {
      for (final row in rows)
        if (row.read<String>('content_hash').trim().isNotEmpty)
          row.read<String>('content_hash').trim(),
    };
  }

  Map<String, String> _decodeImageOcrPayload(String payload) {
    final raw = payload.trim();
    if (raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final itemsRaw = decoded['items'];
      if (itemsRaw is! Map) return const {};
      final items = <String, String>{};
      for (final entry in itemsRaw.entries) {
        final hash = entry.key.toString().trim();
        final text = entry.value?.toString().trim() ?? '';
        if (hash.isEmpty || text.isEmpty) continue;
        items[hash] = text;
      }
      return items;
    } catch (_) {
      return const {};
    }
  }

  String _encodeImageOcrPayload(Map<String, String> items) {
    return jsonEncode({'version': 1, 'items': items});
  }

  Future<void> _upsertGeminiThoughtSignature(
    String messageId,
    String signature,
  ) =>
      _upsertProviderArtifact(messageId, 'gemini_thought_signature', signature);

  Future<void> _upsertProviderArtifact(
    String messageId,
    String kind,
    String payload,
  ) async {
    final messages = _db.messageRows;
    final owner =
        await (_db.selectOnly(messages)
              ..addColumns([messages.conversationId, messages.timestamp])
              ..where(messages.id.equals(messageId)))
            .getSingleOrNull();
    if (owner == null) {
      throw StateError('provider_artifact_revision_missing');
    }
    final createdAt = owner.readWithConverter(messages.timestamp)!;
    final now = DateTime.now().toUtc();
    await _db
        .into(_db.providerArtifactRows)
        .insertOnConflictUpdate(
          ProviderArtifactRowsCompanion.insert(
            conversationId: owner.read(messages.conversationId)!,
            revisionId: messageId,
            kind: kind,
            payload: payload,
            createdAt: createdAt,
            updatedAt: now.isBefore(createdAt) ? createdAt : now,
          ),
        );
  }

  Future<List<String>> getActiveStreamingIds() async {
    final rows =
        await (_db.select(_db.generationRunRows)..where(
              (row) => row.state.isIn(const [
                'preparing',
                'requesting',
                'streaming',
                'waiting_tool',
              ]),
            ))
            .get();
    return rows.map((row) => row.targetRevisionId).toList(growable: false);
  }

  Future<void> clearActiveStreamingIds() async {
    await (_db.delete(
      _db.chatStorageMetaRows,
    )..where((t) => t.key.equals(ChatStorageMetaKeys.activeStreamingIds))).go();
  }

  /// Atomically terminalizes every generation abandoned by a prior process.
  Future<int> resetStaleStreamingState() async {
    return _writeTransaction(() async {
      final activeStates = const [
        'preparing',
        'requesting',
        'streaming',
        'waiting_tool',
      ];
      final runs = await (_db.select(
        _db.generationRunRows,
      )..where((row) => row.state.isIn(activeStates))).get();
      final now = DateTime.now().toUtc();
      if (runs.isNotEmpty) {
        await (_db.update(
          _db.generationRunRows,
        )..where((row) => row.state.isIn(activeStates))).write(
          GenerationRunRowsCompanion(
            state: const Value('interrupted'),
            stateRevision: const Value.absent(),
            errorCode: const Value('app_restart'),
            updatedAt: Value(now),
            terminalAt: Value(now),
          ),
        );
        await _db.customUpdate(
          'UPDATE generation_run_rows '
          'SET state_revision = state_revision + 1 '
          "WHERE state = 'interrupted' AND terminal_at = ?;",
          variables: [Variable.withInt(now.microsecondsSinceEpoch)],
          updates: {_db.generationRunRows},
        );
      }
      final recovered = await _db.customWriteReturning(
        'UPDATE message_rows SET is_streaming = 0, updated_at = ? '
        'WHERE is_streaming = 1 RETURNING id',
        variables: [Variable<int>(now.microsecondsSinceEpoch)],
        updates: {_db.messageRows},
        updateKind: UpdateKind.update,
      );
      // An in-place tool continuation can retain its original completed run.
      await _sealGenUiSearch(recovered.map((row) => row.read<String>('id')));
      await clearActiveStreamingIds();
      return runs.length;
    });
  }

  Future<void> markMigrationComplete() async {
    await _writeTransaction(() async {
      await usageLedger.backfillFromMessages();
      await _writeMigrationCompleteReceipt();
    });
  }

  Future<void> _writeMigrationCompleteReceipt() async {
    await _db
        .into(_db.chatStorageMetaRows)
        .insertOnConflictUpdate(
          ChatStorageMetaRowsCompanion.insert(
            key: ChatStorageMetaKeys.hiveMigrationComplete,
            value: 'true',
          ),
        );
  }

  Future<bool> isMigrationComplete() async {
    final row =
        await (_db.select(_db.chatStorageMetaRows)..where(
              (t) => t.key.equals(ChatStorageMetaKeys.hiveMigrationComplete),
            ))
            .getSingleOrNull();
    return row?.value == 'true';
  }

  Future<int> _nextMessageOrder(String conversationId) async {
    final maxOrder = _db.messageRows.messageOrder.max();
    final row =
        await (_db.selectOnly(_db.messageRows)
              ..addColumns([maxOrder])
              ..where(_db.messageRows.conversationId.equals(conversationId)))
            .getSingle();
    return (row.read(maxOrder) ?? -1) + 1;
  }

  Future<int> _makeMessageOrderAfterGroup(
    String conversationId,
    String groupId,
  ) async {
    final anchorOrder = await _groupAnchorOrder(conversationId, groupId);
    final insertionOrder = anchorOrder + 1;
    final occupied =
        await (_db.selectOnly(_db.messageRows)
              ..addColumns([_db.messageRows.id])
              ..where(
                _db.messageRows.conversationId.equals(conversationId) &
                    _db.messageRows.messageOrder.equals(insertionOrder),
              ))
            .getSingleOrNull();
    if (occupied == null) {
      return insertionOrder;
    }

    final maxOrder = _db.messageRows.messageOrder.max();
    final maxRow =
        await (_db.selectOnly(_db.messageRows)
              ..addColumns([maxOrder])
              ..where(_db.messageRows.conversationId.equals(conversationId)))
            .getSingle();
    final currentMaxOrder = maxRow.read(maxOrder)!;
    final temporaryOffset = currentMaxOrder + 1;

    // A direct +1 update can violate the immediate unique constraint depending
    // on row update order. Move the suffix above the current range first, then
    // place it at its final orders with two set-based updates.
    await _db.customUpdate(
      'UPDATE message_rows SET message_order = message_order + ? '
      'WHERE conversation_id = ? AND message_order > ?;',
      variables: [
        Variable.withInt(temporaryOffset),
        Variable.withString(conversationId),
        Variable.withInt(anchorOrder),
      ],
      updates: {_db.messageRows},
    );
    // updated_at is bumped only here: the first statement's rows are exactly
    // the rows this one finalizes.
    await _db.customUpdate(
      'UPDATE message_rows SET message_order = message_order - ? + 1, '
      'updated_at = ? '
      'WHERE conversation_id = ? AND message_order > ?;',
      variables: [
        Variable.withInt(temporaryOffset),
        Variable.withInt(DateTime.now().toUtc().microsecondsSinceEpoch),
        Variable.withString(conversationId),
        Variable.withInt(currentMaxOrder),
      ],
      updates: {_db.messageRows},
    );
    return insertionOrder;
  }

  Future<void> _replaceMcpServers(
    String conversationId,
    List<String> serverIds,
  ) async {
    await (_db.delete(
      _db.conversationMcpServerRows,
    )..where((t) => t.conversationId.equals(conversationId))).go();
    if (serverIds.isEmpty) return;
    await _db.batch((batch) {
      for (var i = 0; i < serverIds.length; i++) {
        batch.insert(
          _db.conversationMcpServerRows,
          ConversationMcpServerRowsCompanion.insert(
            conversationId: conversationId,
            serverId: serverIds[i],
            ordinal: i,
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  Future<void> _rewriteMessageOrder(
    String conversationId,
    List<String> messageIds,
  ) async {
    if (messageIds.isEmpty) return;
    if (messageIds.toSet().length != messageIds.length) {
      throw ArgumentError.value(
        messageIds,
        'messageIds',
        'Message IDs must be unique when rewriting order.',
      );
    }

    final maxOrder = _db.messageRows.messageOrder.max();
    final maxRow =
        await (_db.selectOnly(_db.messageRows)
              ..addColumns([maxOrder])
              ..where(_db.messageRows.conversationId.equals(conversationId)))
            .getSingle();
    final temporaryStart = (maxRow.read(maxOrder) ?? -1) + 1;
    for (var i = 0; i < messageIds.length; i++) {
      await (_db.update(_db.messageRows)..where(
            (t) =>
                t.conversationId.equals(conversationId) &
                t.id.equals(messageIds[i]),
          ))
          .write(MessageRowsCompanion(messageOrder: Value(temporaryStart + i)));
    }
    for (var i = 0; i < messageIds.length; i++) {
      await (_db.update(_db.messageRows)..where(
            (t) =>
                t.conversationId.equals(conversationId) &
                t.id.equals(messageIds[i]),
          ))
          .write(
            MessageRowsCompanion(
              messageOrder: Value(i),
              updatedAt: Value(DateTime.now().toUtc()),
            ),
          );
    }
  }

  Future<List<String>> _getMcpServerIds(String conversationId) async {
    final mcpRows =
        await (_db.select(_db.conversationMcpServerRows)
              ..where((t) => t.conversationId.equals(conversationId))
              ..orderBy([(t) => OrderingTerm.asc(t.ordinal)]))
            .get();
    return mcpRows.map((m) => m.serverId).toList(growable: false);
  }

  Future<Conversation> _conversationFromRow(
    ConversationRow row, {
    bool includeMessageIds = true,
    List<String>? mcpServerIds,
  }) async {
    final resolvedMcpServerIds = mcpServerIds ?? await _getMcpServerIds(row.id);
    final messageIds = includeMessageIds
        ? (await (_db.selectOnly(_db.messageRows)
                    ..addColumns([_db.messageRows.id])
                    ..where(_db.messageRows.conversationId.equals(row.id))
                    ..orderBy([OrderingTerm.asc(_db.messageRows.messageOrder)]))
                  .get())
              .map((m) => m.read(_db.messageRows.id)!)
              .toList(growable: false)
        : const <String>[];
    return Conversation(
      id: row.id,
      title: row.title,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      messageIds: messageIds,
      isPinned: row.isPinned,
      mcpServerIds: resolvedMcpServerIds,
      assistantId: row.assistantId,
      truncateIndex: row.truncateIndex,
      versionSelections: _decodeStringIntMap(row.versionSelectionsJson),
      summary: row.summary,
      lastSummarizedMessageCount: row.lastSummarizedMessageCount,
      chatSuggestions: _decodeStringList(row.chatSuggestionsJson),
      injectedMemoryHash: row.injectedMemoryHash,
      lastMemoryExtractedOrder: row.lastMemoryExtractedOrder,
      chatModelProvider: row.chatModelProvider,
      chatModelId: row.chatModelId,
      extras: _decodeExtrasJson(row.extrasJson),
    );
  }

  ConversationRowsCompanion _conversationCompanion(
    Conversation conversation, {
    Value<String?>? injectedMemoryHash,
  }) {
    return ConversationRowsCompanion.insert(
      id: conversation.id,
      title: conversation.title,
      createdAt: conversation.createdAt,
      updatedAt: conversation.updatedAt,
      isPinned: Value(conversation.isPinned),
      assistantId: Value(conversation.assistantId),
      truncateIndex: Value(conversation.truncateIndex),
      versionSelectionsJson: Value(jsonEncode(conversation.versionSelections)),
      summary: Value(conversation.summary),
      lastSummarizedMessageCount: Value(
        conversation.lastSummarizedMessageCount,
      ),
      chatSuggestionsJson: Value(jsonEncode(conversation.chatSuggestions)),
      injectedMemoryHash:
          injectedMemoryHash ?? Value(conversation.injectedMemoryHash),
      lastMemoryExtractedOrder: Value(conversation.lastMemoryExtractedOrder),
      chatModelProvider: Value(conversation.chatModelProvider),
      chatModelId: Value(conversation.chatModelId),
      extrasJson: Value(jsonEncode(conversation.extras)),
    );
  }

  Future<ChatMessage> _messageFromRowWithParts(MessageRow row) async {
    return (await _messagesFromRowsWithParts([row])).single;
  }

  Future<List<ChatMessage>> _messagesFromRowsWithParts(
    List<MessageRow> rows, {
    bool background = false,
  }) => _readSnapshot(() async {
    if (rows.isEmpty) return const [];
    final ids = rows.map((row) => row.id).toSet();
    final parts = await _readMessageParts(ids);
    final runs = await _readGenerationRuns(ids);
    return background
        ? _hydrateMessagesInBackground(rows, parts, runs)
        : _hydrateMessages(rows, parts, runs);
  });

  Future<List<MessagePartRow>> _readMessageParts(Iterable<String> ids) =>
      (_db.select(_db.messagePartRows)
            ..where((part) => part.revisionId.isIn(ids))
            ..orderBy([(part) => OrderingTerm.asc(part.ordinal)]))
          .get();

  Future<List<GenerationRunRow>> _readGenerationRuns(Iterable<String> ids) =>
      (_db.select(_db.generationRunRows)
            ..where((run) => run.targetRevisionId.isIn(ids))
            ..orderBy([
              (run) => OrderingTerm.desc(run.createdAt),
              (run) => OrderingTerm.desc(run.updatedAt),
              (run) => OrderingTerm.desc(run.id),
            ]))
          .get();

  static Future<List<ChatMessage>> _hydrateMessagesInBackground(
    List<MessageRow> rows,
    List<MessagePartRow> parts,
    List<GenerationRunRow> runs,
  ) => Isolate.run(() => _hydrateMessages(rows, parts, runs));

  static List<ChatMessage> _hydrateMessages(
    List<MessageRow> rows,
    List<MessagePartRow> parts,
    List<GenerationRunRow> runs,
  ) {
    final byRevision = <String, List<MessagePartRow>>{};
    for (final part in parts) {
      byRevision.putIfAbsent(part.revisionId, () => []).add(part);
    }
    final generationStates = <String, GenerationRunState>{};
    for (final run in runs) {
      generationStates.putIfAbsent(
        run.targetRevisionId,
        () => GenerationRunState.fromDatabase(run.state),
      );
    }
    return [
      for (final row in rows)
        _messageFromRow(row, authoritativeParts: byRevision[row.id])
          ..hydrateGenerationState(generationStates[row.id]),
    ];
  }

  /// Parts come only from [authoritativeParts] in ordinal order. Missing or
  /// empty parts yield empty content via the derived [ChatMessage.content].
  static ChatMessage _messageFromRow(
    MessageRow row, {
    List<MessagePartRow>? authoritativeParts,
  }) {
    final partRows = authoritativeParts ?? const <MessagePartRow>[];
    final parts = <MessagePart>[
      for (final part in partRows)
        _hydratePart(
          revisionId: part.revisionId,
          ordinal: part.ordinal,
          kind: part.kind,
          payload: part.payload,
        ),
    ];
    final reasoningParts = parts.whereType<ReasoningPart>().toList(
      growable: false,
    );
    final extras = _decodeExtrasJson(row.extrasJson);
    return ChatMessage(
      quotes: QuoteRef.decodeList(extras['quotes']),
      id: row.id,
      role: row.role,
      parts: parts,
      timestamp: row.timestamp,
      modelId: row.modelId,
      providerId: row.providerId,
      totalTokens: row.totalTokens,
      conversationId: row.conversationId,
      isStreaming: row.isStreaming,
      reasoningText: reasoningParts.isEmpty
          ? null
          : reasoningParts.map((part) => part.text).join('\n'),
      reasoningStartAt: row.reasoningStartAt,
      reasoningFinishedAt: row.reasoningFinishedAt,
      translation: row.translation,
      reasoningSegmentsJson: row.reasoningSegmentsJson,
      groupId: row.groupId,
      version: row.version,
      promptTokens: row.promptTokens,
      completionTokens: row.completionTokens,
      cachedTokens: row.cachedTokens,
      durationMs: row.durationMs,
      firstResponseMs: _tokenExtraInt(extras, _firstResponseMsExtraKey),
      firstTokenMs: _tokenExtraInt(extras, _firstTokenMsExtraKey),
      reasoningTokens: _tokenExtraInt(extras, _reasoningTokensExtraKey),
      cacheWriteTokens: _tokenExtraInt(extras, _cacheWriteTokensExtraKey),
      requestCount: _tokenExtraInt(extras, _requestCountExtraKey),
      requestUsages: TokenUsage.decodeList(extras[_requestUsagesExtraKey]),
      finishUsage: extras[_finishUsageExtraKey] is Map
          ? TokenUsage.fromJson(
              Map<String, dynamic>.from(extras[_finishUsageExtraKey] as Map),
            )
          : null,
    )..hydrateStorageOrder(row.messageOrder);
  }

  bool _messageHasAttachmentParts(ChatMessage message) {
    return message.parts.any(
      (part) =>
          part is ImagePart ||
          part is FilePart ||
          (part is ToolCallPart &&
              (part.browserPreviewImage != null ||
                  chatImageAssetsFromPart(part).isNotEmpty)) ||
          (part is MalformedPart && part.isAttachmentKind),
    );
  }

  /// Persist [message.parts] in arrival order.
  ///
  /// [toolEvents] / [ChatMessage.reasoningText] are compatibility overlays.
  /// Empty [toolEvents] never strips [ToolCallPart]s already on the message —
  /// those cards are the write source during a server-tool gap. Extra events
  /// that do not match a part are inserted after the last tool slot.
  List<MessagePart> _partsForPersistence(
    ChatMessage message,
    List<Map<String, dynamic>>? toolEvents, {
    required bool streamingCheckpoint,
  }) {
    final source = message.parts;
    final cached = streamingCheckpoint
        ? _checkpointProjections[message.id]
        : null;
    if (source is MessagePartSnapshot &&
        (toolEvents == null || toolEvents is ToolEventSnapshot) &&
        cached != null &&
        identical(cached.events, toolEvents) &&
        cached.reasoningText == message.reasoningText &&
        source.length == cached.source.length) {
      final changed = source.changesSince(cached.source);
      if (changed != null &&
          changed.every(
            (index) =>
                source[index] is TextPart && cached.source[index] is TextPart,
          )) {
        final result = List<MessagePart>.of(cached.parts);
        for (final index in changed) {
          result[index] = source[index];
        }
        _checkpointProjections[message.id] = (
          source: source,
          events: toolEvents,
          reasoningText: message.reasoningText,
          parts: result,
        );
        return result;
      }
    }
    var parts = List<MessagePart>.of(message.parts);
    if (!parts.any((part) => part is ReasoningPart)) {
      final reasoning = message.reasoningText;
      if (reasoning != null && reasoning.isNotEmpty) {
        parts = [ReasoningPart(reasoning), ...parts];
      }
    }
    if (toolEvents != null) {
      if (parts.any((part) => part is ToolCallPart)) {
        parts = _applyToolEventsToParts(parts, toolEvents);
      } else if (toolEvents.isNotEmpty) {
        parts = [
          ...parts,
          for (final event in toolEvents) ToolCallPart(jsonEncode(event)),
        ];
      }
    }
    if (parts.isEmpty) {
      return <MessagePart>[TextPart(message.content)];
    }
    if (streamingCheckpoint &&
        source is MessagePartSnapshot &&
        parts.length == source.length) {
      _checkpointProjections.remove(message.id);
      _checkpointProjections[message.id] = (
        source: source,
        events: toolEvents,
        reasoningText: message.reasoningText,
        parts: parts,
      );
      while (_checkpointProjections.length > 16) {
        _checkpointProjections.remove(_checkpointProjections.keys.first);
      }
    }
    return parts;
  }

  final _checkpointProjections =
      <
        String,
        ({
          MessagePartSnapshot source,
          List<Map<String, dynamic>>? events,
          String? reasoningText,
          List<MessagePart> parts,
        })
      >{};

  List<MessagePart> _applyToolEventsToParts(
    List<MessagePart> parts,
    List<Map<String, dynamic>> toolEvents,
  ) {
    if (toolEvents.isEmpty) return parts;
    final partCount = parts.whereType<ToolCallPart>().length;
    if (partCount != toolEvents.length) {
      debugPrint(
        'toolEvents/parts count mismatch: events=${toolEvents.length} '
        'parts=$partCount',
      );
    }
    final byId = <String, Queue<int>>{};
    final used = List<bool>.filled(toolEvents.length, false);
    for (var i = 0; i < toolEvents.length; i++) {
      final id = (toolEvents[i]['id'] ?? '').toString();
      if (id.isNotEmpty) (byId[id] ??= Queue<int>()).add(i);
    }
    Map<String, dynamic>? takeById(String id) {
      final queue = byId[id];
      if (queue == null || queue.isEmpty) return null;
      final index = queue.removeFirst();
      used[index] = true;
      return toolEvents[index];
    }

    final matchedByPart = List<Map<String, dynamic>?>.filled(
      parts.length,
      null,
    );
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      if (part is! ToolCallPart) continue;
      final partId = (_decodedToolPayload(part)['id'] ?? '').toString();
      if (partId.isEmpty) continue;
      matchedByPart[i] = takeById(partId);
    }
    var cursor = 0;
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      if (part is! ToolCallPart) continue;
      if ((_decodedToolPayload(part)['id'] ?? '').toString().isNotEmpty) {
        continue;
      }
      while (cursor < used.length && used[cursor]) {
        cursor++;
      }
      if (cursor == used.length) break;
      used[cursor] = true;
      matchedByPart[i] = toolEvents[cursor++];
    }

    final out = <MessagePart>[];
    var lastToolIndex = -1;
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      if (part is! ToolCallPart) {
        out.add(part);
        continue;
      }
      final matched = matchedByPart[i];
      if (matched != null) {
        final base = _decodedToolPayload(part);
        final merged = _mergeToolPayload(base, matched);
        out.add(
          const DeepCollectionEquality().equals(base, merged)
              ? part
              : ToolCallPart(jsonEncode(merged)),
        );
      } else {
        out.add(part);
      }
      lastToolIndex = out.length - 1;
    }
    final extras = [
      for (var i = 0; i < toolEvents.length; i++)
        if (!used[i]) ToolCallPart(jsonEncode(toolEvents[i])),
    ];
    if (extras.isNotEmpty) {
      final insertAt = lastToolIndex >= 0 ? lastToolIndex + 1 : out.length;
      out.insertAll(insertAt, extras);
    }
    return out;
  }

  Map<String, dynamic> _mergeToolPayload(
    Map<String, dynamic> base,
    Map<String, dynamic> event,
  ) {
    final merged = Map<String, dynamic>.from(base);
    for (final entry in event.entries) {
      if (_isEmptyToolOverlay(entry.value) &&
          !_isEmptyToolOverlay(base[entry.key])) {
        continue;
      }
      merged[entry.key] = entry.value;
    }
    if (base['server'] == true && event['server'] != false) {
      merged['server'] = true;
    }
    if (_isSearchToolName(merged['name'] ?? base['name'] ?? event['name'])) {
      merged['content'] = jsonEncode(
        StreamChunkHandler.mergeSearchItems(
          base['content'],
          _searchItemsOf(event['content']),
        ),
      );
    }
    return merged;
  }

  bool _isEmptyToolOverlay(Object? value) {
    if (value == null) return true;
    if (value is String) return value.isEmpty;
    if (value is Map) return value.isEmpty;
    if (value is List) return value.isEmpty;
    return false;
  }

  bool _isSearchToolName(Object? name) {
    final toolName = (name ?? '').toString();
    return toolName == 'search_web' || toolName == 'builtin_search';
  }

  List<Map<String, dynamic>> _searchItemsOf(Object? raw) {
    final map = _asStringKeyedMap(raw);
    final items = map?['items'];
    if (items is! List) return const <Map<String, dynamic>>[];
    return [
      for (final item in items)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  Map<String, dynamic>? _asStringKeyedMap(Object? raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }

  final _toolPayloads = Expando<Map<String, dynamic>>(
    'checkpoint tool payload',
  );

  Map<String, dynamic> _decodedToolPayload(ToolCallPart part) {
    final cached = _toolPayloads[part];
    if (cached != null) return cached;
    try {
      final decoded = jsonDecode(part.payloadJson);
      if (decoded is Map) {
        return _toolPayloads[part] = Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return _toolPayloads[part] = const <String, dynamic>{};
  }

  static MessagePart _hydratePart({
    required String revisionId,
    required int ordinal,
    required String kind,
    required String payload,
  }) {
    try {
      return MessagePart.fromRow(kind, payload);
    } on FormatException catch (error) {
      final parseError = messagePartParseErrorCategory(error);
      debugPrint(
        'Malformed message part: revisionId=$revisionId ordinal=$ordinal '
        'kind=$kind parseError=$parseError',
      );
      return MalformedPart(
        rawKind: kind,
        rawPayload: payload,
        parseError: parseError,
      );
    }
  }

  DateTime _dateTimeFromSqlite(Object? value) {
    if (value is int) {
      return DateTime.fromMicrosecondsSinceEpoch(value);
    }
    if (value is num) {
      return DateTime.fromMicrosecondsSinceEpoch(value.toInt());
    }
    throw StateError('Invalid SQLite DateTime value: $value.');
  }

  MessageRowsCompanion _messageCompanion(
    ChatMessage message,
    int messageOrder,
  ) {
    return MessageRowsCompanion.insert(
      id: message.id,
      conversationId: message.conversationId,
      role: message.role,
      timestamp: message.timestamp,
      modelId: Value(message.modelId),
      providerId: Value(message.providerId),
      totalTokens: Value(message.totalTokens),
      isStreaming: Value(message.isStreaming),
      reasoningStartAt: Value(message.reasoningStartAt),
      reasoningFinishedAt: Value(message.reasoningFinishedAt),
      translation: Value(message.translation),
      reasoningSegmentsJson: Value(message.reasoningSegmentsJson),
      groupId: Value(message.groupId),
      version: Value(message.version),
      promptTokens: Value(message.promptTokens),
      completionTokens: Value(message.completionTokens),
      cachedTokens: Value(message.cachedTokens),
      durationMs: Value(message.durationMs),
      extrasJson: Value(
        _encodeTokenExtras(
          '{}',
          reasoningTokens: message.reasoningTokens,
          cacheWriteTokens: message.cacheWriteTokens,
          finishUsage: Value(message.finishUsage),
          requestUsages: message.requestUsages,
          requestCount: message.requestCount,
          firstResponseMs: message.firstResponseMs,
          firstTokenMs: message.firstTokenMs,
          quotes: message.quotes,
        ),
      ),
      messageOrder: messageOrder,
    );
  }

  MessageRowsCompanion _messageUpdate(ChatMessage message) {
    return MessageRowsCompanion(
      // Every message UPDATE bumps updated_at so sync/LWW can see the change;
      // inserts leave it null (effective value = COALESCE(updated_at,
      // timestamp)).
      updatedAt: Value(DateTime.now().toUtc()),
      totalTokens: Value(message.totalTokens),
      isStreaming: Value(message.isStreaming),
      reasoningStartAt: Value(message.reasoningStartAt),
      reasoningFinishedAt: Value(message.reasoningFinishedAt),
      translation: Value(message.translation),
      reasoningSegmentsJson: Value(message.reasoningSegmentsJson),
      promptTokens: Value(message.promptTokens),
      completionTokens: Value(message.completionTokens),
      cachedTokens: Value(message.cachedTokens),
      durationMs: Value(message.durationMs),
    );
  }

  Map<String, int> _decodeStringIntMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, int>{};
      return decoded.map((key, value) {
        final intValue = value is num ? value.toInt() : int.parse('$value');
        return MapEntry(key.toString(), intValue);
      });
    } catch (_) {
      return <String, int>{};
    }
  }

  List<String> _decodeStringList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <String>[];
      return decoded.map((e) => e.toString()).toList(growable: false);
    } catch (_) {
      return <String>[];
    }
  }

  static Map<String, dynamic> _decodeExtrasJson(String raw) {
    return Conversation.decodeExtras(raw);
  }

  static const _reasoningTokensExtraKey = 'tokens.reasoning';
  static const _cacheWriteTokensExtraKey = 'tokens.cacheWrite';
  static const _finishUsageExtraKey = 'tokens.finish';
  static const _requestUsagesExtraKey = 'tokens.byRequest';
  static const _requestCountExtraKey = 'tokens.requests';
  static const _firstTokenMsExtraKey = 'timing.firstTokenMs';
  static const _firstResponseMsExtraKey = 'timing.firstResponseMs';

  static int? _tokenExtraInt(Map<String, dynamic> extras, String key) {
    final value = extras[key];
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  String _remapQuoteExtras(String raw, Map<String, String> ids) {
    final extras = _decodeExtrasJson(raw);
    final quotes = QuoteRef.decodeList(extras['quotes']);
    if (quotes.isEmpty) return raw;
    extras['quotes'] = [
      for (final quote in quotes)
        quote.withMessageId(ids[quote.messageId] ?? quote.messageId).toJson(),
    ];
    return jsonEncode(extras);
  }

  String _encodeTokenExtras(
    String existing, {
    int? reasoningTokens,
    int? cacheWriteTokens,
    Value<TokenUsage?> finishUsage = const Value.absent(),
    List<TokenUsage>? requestUsages,
    int? requestCount,
    int? firstResponseMs,
    int? firstTokenMs,
    List<QuoteRef>? quotes,
  }) {
    final extras = Map<String, dynamic>.from(_decodeExtrasJson(existing));
    if (reasoningTokens != null) {
      extras[_reasoningTokensExtraKey] = reasoningTokens;
    }
    if (cacheWriteTokens != null) {
      extras[_cacheWriteTokensExtraKey] = cacheWriteTokens;
    }
    if (requestCount != null) extras[_requestCountExtraKey] = requestCount;
    if (requestUsages != null) {
      if (requestUsages.isEmpty) {
        extras.remove(_requestUsagesExtraKey);
      } else {
        extras[_requestUsagesExtraKey] = [
          for (final usage in requestUsages) usage.toJson(),
        ];
      }
    }
    if (finishUsage.present) {
      final usage = finishUsage.value;
      if (usage == null) {
        extras.remove(_finishUsageExtraKey);
      } else {
        extras[_finishUsageExtraKey] = usage.toJson();
      }
    }
    if (firstResponseMs != null) {
      extras[_firstResponseMsExtraKey] = firstResponseMs;
    }
    if (firstTokenMs != null) {
      extras[_firstTokenMsExtraKey] = firstTokenMs;
    }
    if (quotes != null) {
      if (quotes.isEmpty) {
        extras.remove('quotes');
      } else {
        extras['quotes'] = quotes.map((quote) => quote.toJson()).toList();
      }
    }
    if (extras.isEmpty) return '{}';
    return jsonEncode(extras);
  }

  // —— Memory system V1 read path (§13.3) ——

  /// Read one consistent set of inputs for prompt injection and usage caching.
  Future<({List<UserProfileField> profile, List<MemoryEntry> memories})>
  readMemorySnapshotData({
    required String assistantId,
    required bool includeUserProfile,
  }) => _db.transaction(
    () async => (
      profile: includeUserProfile
          ? await readProfileFields()
          : const <UserProfileField>[],
      memories: await queryVisibleMemories(assistantId: assistantId),
    ),
  );

  /// Visible memories for [assistantId]: `status='active'` (unless
  /// [includeArchived]) and `(scope='global' OR (scope='assistant' AND
  /// assistant_id = :aid))`. When [assistantId] is null, only global rows
  /// are visible. Ordered for in-block injection (§7.2):
  /// `scope_rank ASC, entry_created_at ASC, id ASC` (global before assistant).
  Future<List<MemoryEntry>> queryVisibleMemories({
    required String? assistantId,
    MemoryType? type,
    bool includeArchived = false,
    int? limit,
  }) async {
    final clauses = <String>[_memoryVisibilitySql(assistantId)];
    final variables = <Variable<Object>>[
      ..._memoryVisibilityVariables(assistantId),
    ];
    if (!includeArchived) {
      clauses.add("status = 'active'");
    }
    if (type != null) {
      clauses.add('type = ?');
      variables.add(Variable<String>(MemoryEntry.typeToString(type)));
    }
    final limitSql = limit == null ? '' : ' LIMIT ?';
    if (limit != null) {
      variables.add(Variable<int>(limit));
    }
    final rows = await _db
        .customSelect(
          'SELECT payload FROM memory_entry_rows '
          'WHERE ${clauses.join(' AND ')} '
          'ORDER BY CASE WHEN scope = \'global\' THEN 0 ELSE 1 END ASC, '
          'entry_created_at ASC, id ASC'
          '$limitSql;',
          variables: variables,
          readsFrom: {_db.memoryEntryRows},
        )
        .get();
    return _memoryEntriesFromPayloadRows(
      rows,
      assistantId: assistantId,
      dropInvisibleRelated: true,
    );
  }

  /// Counts active visible memories by [MemoryType] for [assistantId].
  Future<Map<MemoryType, int>> countVisibleMemoriesByType({
    required String? assistantId,
  }) async {
    final rows = await _db
        .customSelect(
          'SELECT type, COUNT(*) AS count FROM memory_entry_rows '
          "WHERE status = 'active' AND ${_memoryVisibilitySql(assistantId)} "
          'GROUP BY type;',
          variables: _memoryVisibilityVariables(assistantId),
          readsFrom: {_db.memoryEntryRows},
        )
        .get();
    final result = <MemoryType, int>{
      for (final type in MemoryType.values) type: 0,
    };
    for (final row in rows) {
      final type = MemoryEntry.typeFromString(row.read<String>('type'));
      result[type] = row.read<int>('count');
    }
    return result;
  }

  /// Search memories by pre-normalized, LIKE-escaped [tokens].
  ///
  /// Callers must lowercase/normalize tokens and escape `%`, `_`, and `\`
  /// (e.g. via [MemoryTokenizer.escapeLike]) before passing them here.
  ///
  /// - [matchAll] `true` (§5.9): every token must match (`AND`), ordered by
  ///   `entry_updated_at DESC, id ASC`.
  /// - [matchAll] `false` (§12.6): `hits` = count of matching tokens (`OR`),
  ///   filter `hits >= 1`, ordered by
  ///   `hits DESC, entry_updated_at DESC, id ASC`.
  Future<List<MemoryEntry>> searchMemories({
    required String? assistantId,
    required List<String> tokens,
    MemoryType? type,
    bool matchAll = true,
    int limit = 10,
  }) async {
    if (tokens.isEmpty || limit <= 0) {
      return const <MemoryEntry>[];
    }
    if (!matchAll) {
      return _searchMemoriesMatchAny(
        assistantId: assistantId,
        tokens: tokens,
        type: type,
        limit: limit,
      );
    }

    final clauses = <String>[
      "status = 'active'",
      _memoryVisibilitySql(assistantId),
    ];
    final variables = <Variable<Object>>[
      ..._memoryVisibilityVariables(assistantId),
    ];
    if (type != null) {
      clauses.add('type = ?');
      variables.add(Variable<String>(MemoryEntry.typeToString(type)));
    }
    for (final token in tokens) {
      clauses.add("content_normalized LIKE ? ESCAPE '\\'");
      variables.add(Variable<String>('%$token%'));
    }
    variables.add(Variable<int>(limit));
    final rows = await _db
        .customSelect(
          'SELECT payload FROM memory_entry_rows '
          'WHERE ${clauses.join(' AND ')} '
          'ORDER BY entry_updated_at DESC, id ASC '
          'LIMIT ?;',
          variables: variables,
          readsFrom: {_db.memoryEntryRows},
        )
        .get();
    return _memoryEntriesFromPayloadRows(
      rows,
      assistantId: assistantId,
      dropInvisibleRelated: true,
    );
  }

  Future<List<MemoryEntry>> _searchMemoriesMatchAny({
    required String? assistantId,
    required List<String> tokens,
    required MemoryType? type,
    required int limit,
  }) async {
    final hitParts = <String>[
      for (final _ in tokens)
        "CASE WHEN content_normalized LIKE ? ESCAPE '\\' THEN 1 ELSE 0 END",
    ];
    final hitsExpr = hitParts.join(' + ');

    // Variable order must match `?` appearance: SELECT hits, then WHERE.
    final clauses = <String>[
      "status = 'active'",
      _memoryVisibilitySql(assistantId),
    ];
    final variables = <Variable<Object>>[
      for (final token in tokens) Variable<String>('%$token%'),
      ..._memoryVisibilityVariables(assistantId),
    ];
    if (type != null) {
      clauses.add('type = ?');
      variables.add(Variable<String>(MemoryEntry.typeToString(type)));
    }
    clauses.add('($hitsExpr) >= 1');
    for (final token in tokens) {
      variables.add(Variable<String>('%$token%'));
    }
    variables.add(Variable<int>(limit));

    final rows = await _db
        .customSelect(
          'SELECT payload, ($hitsExpr) AS hits FROM memory_entry_rows '
          'WHERE ${clauses.join(' AND ')} '
          'ORDER BY hits DESC, entry_updated_at DESC, id ASC '
          'LIMIT ?;',
          variables: variables,
          readsFrom: {_db.memoryEntryRows},
        )
        .get();
    return _memoryEntriesFromPayloadRows(
      rows,
      assistantId: assistantId,
      dropInvisibleRelated: true,
    );
  }

  Future<List<MemoryEntry>> memoriesByIds(List<String> ids) async {
    if (ids.isEmpty) return const <MemoryEntry>[];
    final unique = ids.toSet().toList(growable: false);
    final placeholders = List.filled(unique.length, '?').join(',');
    final rows = await _db
        .customSelect(
          'SELECT payload FROM memory_entry_rows '
          'WHERE id IN ($placeholders) '
          'ORDER BY id ASC;',
          variables: [for (final id in unique) Variable<String>(id)],
          readsFrom: {_db.memoryEntryRows},
        )
        .get();
    return _memoryEntriesFromPayloadRows(
      rows,
      assistantId: null,
      dropInvisibleRelated: false,
    );
  }

  Future<MemoryEntry?> findExactMemory({
    required String? assistantId,
    required MemoryType type,
    required String contentNormalized,
  }) async {
    final rows = await _db
        .customSelect(
          'SELECT payload FROM memory_entry_rows '
          "WHERE status = 'active' "
          'AND ${_memoryVisibilitySql(assistantId)} '
          'AND type = ? '
          'AND content_normalized = ? '
          'LIMIT 1;',
          variables: [
            ..._memoryVisibilityVariables(assistantId),
            Variable<String>(MemoryEntry.typeToString(type)),
            Variable<String>(contentNormalized),
          ],
          readsFrom: {_db.memoryEntryRows},
        )
        .get();
    if (rows.isEmpty) return null;
    final entries = await _memoryEntriesFromPayloadRows(
      rows,
      assistantId: assistantId,
      dropInvisibleRelated: true,
    );
    return entries.single;
  }

  Future<int> countOrphanAssistantMemories() async {
    final row = await _db
        .customSelect(
          'SELECT COUNT(*) AS count FROM memory_entry_rows m '
          "WHERE m.scope = 'assistant' "
          'AND NOT EXISTS ('
          'SELECT 1 FROM assistant_rows a WHERE a.id = m.assistant_id'
          ');',
          readsFrom: {_db.memoryEntryRows, _db.assistantRows},
        )
        .getSingle();
    return row.read<int>('count');
  }

  /// All memory entries across every assistant (global management UI §14.4).
  Future<List<MemoryEntry>> queryAllMemories({
    bool includeArchived = false,
    MemoryType? type,
  }) async {
    final clauses = <String>[];
    final variables = <Variable<Object>>[];
    if (!includeArchived) {
      clauses.add("status = 'active'");
    }
    if (type != null) {
      clauses.add('type = ?');
      variables.add(Variable<String>(MemoryEntry.typeToString(type)));
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')} ';
    final rows = await _db
        .customSelect(
          'SELECT payload FROM memory_entry_rows '
          '$where'
          'ORDER BY entry_updated_at DESC, id ASC;',
          variables: variables,
          readsFrom: {_db.memoryEntryRows},
        )
        .get();
    return _memoryEntriesFromPayloadRows(
      rows,
      assistantId: null,
      dropInvisibleRelated: false,
    );
  }

  /// Search across every assistant (§14.4 / §5.9 AND semantics).
  Future<List<MemoryEntry>> searchAllMemories({
    required List<String> tokens,
    MemoryType? type,
    bool includeArchived = false,
    int limit = 200,
  }) async {
    if (tokens.isEmpty || limit <= 0) {
      return const <MemoryEntry>[];
    }
    final clauses = <String>[];
    final variables = <Variable<Object>>[];
    if (!includeArchived) {
      clauses.add("status = 'active'");
    }
    if (type != null) {
      clauses.add('type = ?');
      variables.add(Variable<String>(MemoryEntry.typeToString(type)));
    }
    for (final token in tokens) {
      clauses.add("content_normalized LIKE ? ESCAPE '\\'");
      variables.add(Variable<String>('%$token%'));
    }
    variables.add(Variable<int>(limit));
    final rows = await _db
        .customSelect(
          'SELECT payload FROM memory_entry_rows '
          'WHERE ${clauses.join(' AND ')} '
          'ORDER BY entry_updated_at DESC, id ASC '
          'LIMIT ?;',
          variables: variables,
          readsFrom: {_db.memoryEntryRows},
        )
        .get();
    return _memoryEntriesFromPayloadRows(
      rows,
      assistantId: null,
      dropInvisibleRelated: false,
    );
  }

  Future<List<UserProfileField>> readProfileFields() async {
    final rows = await _db
        .customSelect(
          'SELECT payload FROM user_profile_field_rows '
          'ORDER BY sort_order ASC, id ASC;',
          readsFrom: {_db.userProfileFieldRows},
        )
        .get();
    return [
      for (final row in rows)
        UserProfileField.fromPayload(
          (jsonDecode(row.read<String>('payload')) as Map)
              .cast<String, dynamic>(),
        ),
    ];
  }

  Future<MessagePromptRow?> getMessagePrompt(String revisionId) {
    return (_db.select(
      _db.messagePromptRows,
    )..where((t) => t.revisionId.equals(revisionId))).getSingleOrNull();
  }

  /// Recover provenance for user inputs retained by native compression.
  /// On imported windows the original conversation may still be available.
  Future<List<({String id, String text, String? frozen, bool injected})>>
  profileReplaySources({
    required Set<String> carriedIds,
    required Set<String> nativeIds,
    required Set<String> sourceConversations,
  }) async {
    if (carriedIds.isEmpty &&
        nativeIds.isEmpty &&
        sourceConversations.isEmpty) {
      return [];
    }
    final rows = await _db
        .customSelect(
          '''
WITH candidates(id) AS (
  SELECT value FROM json_each(?1)
  UNION SELECT value FROM json_each(?2)
  UNION SELECT id FROM message_rows
    WHERE conversation_id IN (SELECT value FROM json_each(?3)) AND role = 'user'
)
SELECT m.id, f.payload AS frozen, f.carries_memory_snapshot AS injected,
  (SELECT group_concat(payload, '') FROM (SELECT payload FROM message_part_rows
   WHERE revision_id = m.id AND kind = 'text' ORDER BY ordinal)) AS body
FROM candidates c CROSS JOIN message_rows m ON m.id = c.id
LEFT JOIN message_prompt_rows f ON f.revision_id = m.id
WHERE m.role = 'user' AND (
  m.id IN (SELECT value FROM json_each(?1)) OR
    instr(substr(f.payload, 1, 160), '<user_profile') > 0 OR EXISTS (
      SELECT 1 FROM message_part_rows p WHERE p.revision_id = m.id AND p.kind = 'text'
      AND instr(substr(p.payload, 1, 160), '<user_profile') > 0
    )
)
''',
          variables: [
            Variable<String>(jsonEncode(carriedIds.toList())),
            Variable<String>(jsonEncode(nativeIds.toList())),
            Variable<String>(jsonEncode(sourceConversations.toList())),
          ],
        )
        .get();
    return [
      for (final r in rows)
        (
          id: r.read<String>('id'),
          text: r.readNullable<String>('body') ?? '',
          frozen: r.readNullable<String>('frozen'),
          injected: r.readNullable<bool>('injected') ?? false,
        ),
    ];
  }

  Future<Map<String, MessagePromptRow>> getMessagePrompts(
    Iterable<String> revisionIds,
  ) async {
    final ids = revisionIds.toSet();
    if (ids.isEmpty) return const {};
    final rows = await (_db.select(
      _db.messagePromptRows,
    )..where((row) => row.revisionId.isIn(ids))).get();
    return {for (final row in rows) row.revisionId: row};
  }

  Future<void> putMessagePrompt({
    required String revisionId,
    required String conversationId,
    required String payload,
    required bool carriesMemorySnapshot,
  }) async {
    final now = DateTime.now().toUtc();
    await _db
        .into(_db.messagePromptRows)
        .insertOnConflictUpdate(
          MessagePromptRowsCompanion.insert(
            revisionId: revisionId,
            conversationId: conversationId,
            payload: payload,
            carriesMemorySnapshot: Value(carriesMemorySnapshot),
            createdAt: now,
          ),
        );
  }

  /// Freezes a message's final prompt string and, when [injectedMemoryHash] is
  /// present, advances the conversation's injected-memory hash in the same
  /// transaction.
  ///
  /// The two writes must not be split: a crash between them leaves a hash that
  /// claims a snapshot was delivered while no message carries one, costing an
  /// extra full re-injection once self-healing notices (§8.3).
  ///
  /// [injectedMemoryHash] is a three-state value on purpose. `Value.absent()`
  /// leaves the stored hash alone, `Value(hash)` records a freshly injected
  /// snapshot, and `Value(null)` records that the context now carries no
  /// snapshot at all — the state a turn reaches when every visible memory is
  /// gone and the stale snapshots in history are stripped at send time.
  /// Without that third state a later re-add of identical content would hash
  /// equal to the cleared snapshot and never be injected again.
  Future<void> freezeMessagePrompt({
    required String revisionId,
    required String conversationId,
    required String payload,
    required bool carriesMemorySnapshot,
    Value<String?> injectedMemoryHash = const Value.absent(),
  }) {
    return _db.transaction(() async {
      await putMessagePrompt(
        revisionId: revisionId,
        conversationId: conversationId,
        payload: payload,
        carriesMemorySnapshot: carriesMemorySnapshot,
      );
      if (injectedMemoryHash.present) {
        await setConversationInjectedMemoryHash(
          conversationId,
          injectedMemoryHash.value,
        );
      }
    });
  }

  Future<bool> anyPromptCarriesMemorySnapshot(List<String> revisionIds) async {
    if (revisionIds.isEmpty) return false;
    final unique = revisionIds.toSet().toList(growable: false);
    final placeholders = List.filled(unique.length, '?').join(',');
    final row = await _db
        .customSelect(
          'SELECT 1 AS hit FROM message_prompt_rows '
          'WHERE carries_memory_snapshot = 1 '
          'AND revision_id IN ($placeholders) '
          'LIMIT 1;',
          variables: [for (final id in unique) Variable<String>(id)],
          readsFrom: {_db.messagePromptRows},
        )
        .getSingleOrNull();
    return row != null;
  }

  /// The last memory snapshot hash delivered to [conversationId].
  ///
  /// Read this rather than a cached [Conversation]: the field is written by
  /// [freezeMessagePrompt] and never loaded back into the in-memory model, so a
  /// cached copy reports the value from whenever it was constructed.
  Future<String?> getConversationInjectedMemoryHash(
    String conversationId,
  ) async {
    final row = await _db
        .customSelect(
          'SELECT injected_memory_hash FROM conversation_rows '
          'WHERE id = ? LIMIT 1;',
          variables: [Variable<String>(conversationId)],
          readsFrom: {_db.conversationRows},
        )
        .getSingleOrNull();
    return row?.read<String?>('injected_memory_hash');
  }

  Future<void> setConversationInjectedMemoryHash(
    String conversationId,
    String? hash,
  ) async {
    await (_db.update(_db.conversationRows)
          ..where((t) => t.id.equals(conversationId)))
        .write(ConversationRowsCompanion(injectedMemoryHash: Value(hash)));
  }

  Future<void> setConversationLastMemoryExtractedOrder(
    String conversationId,
    int order,
  ) async {
    await (_db.update(
      _db.conversationRows,
    )..where((t) => t.id.equals(conversationId))).write(
      ConversationRowsCompanion(lastMemoryExtractedOrder: Value(order)),
    );
  }

  Future<Set<String>> conversationIdsUsingModel({
    required String providerKey,
    String? modelId,
  }) async {
    final rows = _db.conversationRows;
    final query = _db.selectOnly(rows)
      ..addColumns([rows.id])
      ..where(rows.chatModelProvider.equals(providerKey));
    if (modelId != null) query.where(rows.chatModelId.equals(modelId));
    return (await query.get()).map((row) => row.read(rows.id)!).toSet();
  }

  /// Clears the per-conversation model override on every conversation pointing
  /// at [providerKey] (optionally narrowed to a single [modelId]).
  ///
  /// Called when a provider or model is deleted, so the affected conversations
  /// fall back to the assistant's model instead of pointing at something gone.
  /// Returns the number of conversations changed.
  Future<int> clearConversationModelOverrides({
    required String providerKey,
    String? modelId,
  }) async {
    final statement = _db.update(_db.conversationRows)
      ..where(
        (t) => modelId == null
            ? t.chatModelProvider.equals(providerKey)
            : t.chatModelProvider.equals(providerKey) &
                  t.chatModelId.equals(modelId),
      );
    return statement.write(
      const ConversationRowsCompanion(
        chatModelProvider: Value(null),
        chatModelId: Value(null),
      ),
    );
  }

  String _memoryVisibilitySql(String? assistantId) {
    if (assistantId == null) {
      return "scope = 'global'";
    }
    return "(scope = 'global' OR (scope = 'assistant' AND assistant_id = ?))";
  }

  List<Variable<Object>> _memoryVisibilityVariables(String? assistantId) {
    if (assistantId == null) return const <Variable<Object>>[];
    return <Variable<Object>>[Variable<String>(assistantId)];
  }

  Future<List<MemoryEntry>> _memoryEntriesFromPayloadRows(
    List<QueryRow> rows, {
    required String? assistantId,
    required bool dropInvisibleRelated,
  }) async {
    if (rows.isEmpty) return const <MemoryEntry>[];
    final entries = <MemoryEntry>[
      for (final row in rows)
        MemoryEntry.fromPayload(
          (jsonDecode(row.read<String>('payload')) as Map)
              .cast<String, dynamic>(),
        ),
    ];
    final related = <String>{for (final entry in entries) ...entry.relatedIds};
    if (related.isEmpty) return entries;

    final keep = dropInvisibleRelated
        ? await _filterRelatedIdsVisible(related, assistantId)
        : await _filterRelatedIdsExisting(related);
    return [
      for (final entry in entries)
        () {
          final filtered = entry.relatedIds
              .where(keep.contains)
              .toList(growable: false);
          if (filtered.length == entry.relatedIds.length) return entry;
          return entry.copyWith(relatedIds: filtered);
        }(),
    ];
  }

  Future<Set<String>> _filterRelatedIdsExisting(Set<String> ids) async {
    if (ids.isEmpty) return const <String>{};
    final list = ids.toList(growable: false);
    final placeholders = List.filled(list.length, '?').join(',');
    final rows = await _db
        .customSelect(
          'SELECT id FROM memory_entry_rows WHERE id IN ($placeholders);',
          variables: [for (final id in list) Variable<String>(id)],
          readsFrom: {_db.memoryEntryRows},
        )
        .get();
    return {for (final row in rows) row.read<String>('id')};
  }

  Future<Set<String>> _filterRelatedIdsVisible(
    Set<String> ids,
    String? assistantId,
  ) async {
    if (ids.isEmpty) return const <String>{};
    final list = ids.toList(growable: false);
    final placeholders = List.filled(list.length, '?').join(',');
    final rows = await _db
        .customSelect(
          'SELECT id FROM memory_entry_rows '
          "WHERE status = 'active' "
          'AND ${_memoryVisibilitySql(assistantId)} '
          'AND id IN ($placeholders);',
          variables: [
            ..._memoryVisibilityVariables(assistantId),
            for (final id in list) Variable<String>(id),
          ],
          readsFrom: {_db.memoryEntryRows},
        )
        .get();
    return {for (final row in rows) row.read<String>('id')};
  }
}

class ConversationSearchMatch {
  const ConversationSearchMatch({
    required this.conversationId,
    required this.conversationTitle,
    required this.updatedAt,
    required this.versionSelections,
    required this.messageId,
    required this.messageContent,
    required this.searchableText,
    this.matchedSurfaceKey,
    this.verifiedTokens = const {},
    required this.messageRole,
    required this.groupId,
    required this.version,
    required this.maxVersion,
  });

  final String conversationId;
  final String conversationTitle;
  final DateTime updatedAt;
  final Map<String, int> versionSelections;
  final String? messageId;
  final String? messageContent;
  final String? searchableText;
  final String? matchedSurfaceKey;

  /// Tokens verified against all visible sources in the same read transaction,
  /// before the bounded snippet candidates are selected. Never raw FTS proof.
  final Set<String> verifiedTokens;

  ConversationSearchMatch withVerifiedTokens(Set<String> tokens) =>
      ConversationSearchMatch(
        conversationId: conversationId,
        conversationTitle: conversationTitle,
        updatedAt: updatedAt,
        versionSelections: versionSelections,
        messageId: messageId,
        messageContent: messageContent,
        searchableText: searchableText,
        matchedSurfaceKey: matchedSurfaceKey,
        messageRole: messageRole,
        groupId: groupId,
        version: version,
        maxVersion: maxVersion,
        verifiedTokens: tokens,
      );
  final String? messageRole;
  final String? groupId;
  final int? version;
  final int? maxVersion;
}

List<String> assetLocalPaths(String extrasJson) {
  final value = jsonDecode(extrasJson) as Map;
  return (value['localPaths'] as List? ?? const []).cast<String>();
}

final class AssetGcCandidate {
  const AssetGcCandidate({
    required this.assetId,
    required this.path,
    required this.thumbnailPath,
    required this.byteSize,
    required this.generation,
    this.additionalPaths = const [],
  });
  final List<String> additionalPaths;
  final String assetId;
  final String path;
  final String? thumbnailPath;
  final int byteSize;
  final int generation;
}

String _alternateAssetPathForm(String path) {
  if (KelivoFileUri.isKelivoFileUri(path)) {
    final resolved = SandboxPathResolver.fix(path);
    return resolved.isEmpty ? path : resolved;
  }
  final canonical = SandboxPathResolver.canonicalize(path);
  return canonical.isEmpty ? path : canonical;
}

String _jsonEscapedPathForm(String path) {
  final encoded = jsonEncode(path);
  return encoded.substring(1, encoded.length - 1);
}

final class MessageAssetRegistration {
  const MessageAssetRegistration({
    required this.assetId,
    required this.contentHash,
    required this.path,
    required this.byteSize,
    required this.kind,
    this.width,
    this.height,
    this.thumbnailPath,
  });

  final String assetId;
  final String contentHash;
  final String path;
  final int byteSize;
  final String kind;
  final int? width;
  final int? height;
  final String? thumbnailPath;
}

class ChatStorageMetaKeys {
  ChatStorageMetaKeys._();

  static const activeStreamingIds = 'active_streaming_ids';
  static const hiveMigrationComplete = 'hive_migration_complete_v1';
  static const databaseIdentity = 'database_identity_v1';
  static const sandboxPathVersion = 'sandbox_path_migration_version';
  static const pendingImageCopies = 'pending_chat_image_copies_v1';
  static const pendingImageRemoval = 'pending_chat_image_removal_v1';
  static const assetReferenceBackfillVersion =
      'asset_reference_backfill_version';
}
