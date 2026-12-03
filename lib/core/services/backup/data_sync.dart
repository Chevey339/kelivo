import 'package:uuid/uuid.dart';
import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'package:sqlite3/sqlite3.dart' as composer_sqlite;
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../../database/database_family_preserver.dart';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;

import 'package:xml/xml.dart';

import '../../database/business_repository.dart';
import '../../database/backup_content_filter.dart';
import '../../database/business_preferences.dart';
import '../../database/business_restore_service.dart';
import '../../database/business_settings_router.dart';
import '../../database/app_database.dart';
import '../../database/message_search_index.dart';
import '../../database/message_timeline_index.dart';
import '../../database/chat_database_repository.dart';
import '../../database/schema_migrations.dart';
import '../../models/backup.dart';
import '../../models/backup_encryption_algorithm.dart';
import '../../models/chat_message.dart';
import '../../models/message_part.dart';
import '../../models/conversation.dart';
import '../chat/chat_service.dart';
import '../storage/attachment_file_lock.dart';
import '../workspace/workspace_file_coordinator.dart';
import '../migration/legacy_message_content_decoder.dart';
import '../migration/legacy_record_sanitizer.dart';
import '../../utils/multimodal_input_utils.dart';
import '../../../utils/app_directories.dart';
import '../../../utils/kelivo_file_uri.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../database/backup_portability.dart';
import '../../database/media_repository.dart';
import 'backup_settings_validator.dart';
import 'restore_bundle_preparation.dart';
import 'restore_durability.dart';
import 'restore_workspace_lock.dart';
import 'restore_business_lease.dart';
import 'backup_staging.dart';
import 'backup_partials.dart';
import 'backup_cancel_token.dart';
import 'backup_encryption.dart';
import 'backup_file_digest.dart';
import 'backup_archive_limits.dart';
import 'backup_isolate_runner.dart';
import 'backup_task_progress.dart';
import 'streaming_zip_entry.dart';

typedef _ParsedChatBackup = ({
  List<Conversation> conversations,
  List<ChatMessage> messages,
  Map<String, List<Map<String, dynamic>>> toolEvents,
  Map<String, String> geminiThoughtSigs,
});

typedef _BackupEntryMetadata = ({int bytes, String sha256});

/// A packed archive plus what the packer learned while writing it.
typedef PreparedBackupArchive = ({
  File file,
  ChatDatabaseSnapshotInfo? info,
  String appVersion,
});

final class BackupArchiveTooNew extends FormatException {
  const BackupArchiveTooNew() : super('manifest_version');
}

/// What restoring a backup file would mean for this build, determined from its
/// manifest alone.
///
/// A local file is inspected up front by [DataSync.inspectBackupCompatibility],
/// so the question reaches the user before the restore starts at all. A remote
/// backup only exists on disk after it has been downloaded, so those paths ask
/// through a [ForwardCompatibilityPrompt] instead.
typedef BackupCompatibility = ({
  int schemaVersion,
  BackupSchemaVerdict verdict,
});

/// How a caller answers [ForwardCompatibilityPrompt].
enum ForwardCompatibilityAnswer {
  /// Restore normally.
  proceed,

  /// The backup is newer than this build and made no compatibility promise,
  /// and the user accepted the risk anyway.
  proceedUnverified,

  /// Do not restore. The caller is responsible for telling the user why.
  refuse,
}

/// Asked once a backup is on disk and before anything is read out of it.
///
/// Exists for the WebDAV and S3 restores, which cannot inspect the archive
/// before downloading it. Runs on the caller's isolate, so it may show UI.
typedef ForwardCompatibilityPrompt =
    Future<ForwardCompatibilityAnswer> Function(BackupCompatibility);

typedef _VersionedBackupInfo = ({
  bool includeChats,
  bool includeFiles,
  bool secretsIncluded,
  BackupScope scope,
  Map<String, Object?>? businessEntityRowIds,
  String normalizedManifestSha256,
  ChatDatabaseSnapshotInfo? databaseInfo,
});

/// Recompute [ImagePart]/[FilePart.unavailable] against the live filesystem.
///
/// Remote/data URIs stay available. Local URIs use
/// [SandboxPathResolver.localFileExists] (structured remap only; no generic
/// images/upload basename probe).
/// Intended for post-file-restore refresh of legacy chats.json imports that
/// decoded before assets were copied.

List<MessagePart> _normalizeAttachmentPartUris(List<MessagePart> parts) {
  var changed = false;
  final out = <MessagePart>[];
  for (final part in parts) {
    if (part is ImagePart) {
      final uri = SandboxPathResolver.canonicalize(part.uri);
      if (uri != part.uri) {
        changed = true;
        out.add(
          ImagePart(
            uri: uri,
            mime: part.mime,
            assetId: part.assetId,
            generationItemId: part.generationItemId,
            unavailable: part.unavailable,
          ),
        );
      } else {
        out.add(part);
      }
    } else if (part is FilePart) {
      final uri = SandboxPathResolver.canonicalize(part.uri);
      if (uri != part.uri) {
        changed = true;
        out.add(
          FilePart(
            uri: uri,
            name: part.name,
            mime: part.mime,
            assetId: part.assetId,
            unavailable: part.unavailable,
          ),
        );
      } else {
        out.add(part);
      }
    } else {
      out.add(part);
    }
  }
  return changed ? out : parts;
}

List<MessagePart> _remapRestoredAttachmentPartUris(List<MessagePart> parts) {
  var changed = false;
  final out = <MessagePart>[];
  for (final part in parts) {
    if (part is ImagePart) {
      final uri =
          SandboxPathResolver.tryRemapRestoredManagedAbsolute(part.uri) ??
          part.uri;
      if (uri != part.uri) {
        changed = true;
        out.add(
          ImagePart(
            uri: uri,
            mime: part.mime,
            assetId: part.assetId,
            generationItemId: part.generationItemId,
            unavailable: part.unavailable,
          ),
        );
      } else {
        out.add(part);
      }
    } else if (part is FilePart) {
      final uri =
          SandboxPathResolver.tryRemapRestoredManagedAbsolute(part.uri) ??
          part.uri;
      if (uri != part.uri) {
        changed = true;
        out.add(
          FilePart(
            uri: uri,
            name: part.name,
            mime: part.mime,
            assetId: part.assetId,
            unavailable: part.unavailable,
          ),
        );
      } else {
        out.add(part);
      }
    } else {
      out.add(part);
    }
  }
  return changed ? out : parts;
}

List<MessagePart> recomputeAttachmentAvailability(
  List<MessagePart> parts, {
  bool Function(String path)? fileExists,
}) {
  final exists = fileExists ?? _attachmentExistsOnDisk;
  final out = <MessagePart>[];
  var changed = false;
  for (final part in parts) {
    if (part is ImagePart) {
      final unavailable = _unavailableForUri(part.uri, exists);
      if (unavailable != part.unavailable) changed = true;
      out.add(
        ImagePart(
          uri: part.uri,
          mime: part.mime,
          assetId: part.assetId,
          generationItemId: part.generationItemId,
          unavailable: unavailable,
        ),
      );
    } else if (part is FilePart) {
      final unavailable = _unavailableForUri(part.uri, exists);
      if (unavailable != part.unavailable) changed = true;
      out.add(
        FilePart(
          uri: part.uri,
          name: part.name,
          mime: part.mime,
          assetId: part.assetId,
          unavailable: unavailable,
        ),
      );
    } else {
      out.add(part);
    }
  }
  return changed ? out : parts;
}

bool _unavailableForUri(String uri, bool Function(String path) exists) {
  if (isRemoteOrDataUri(uri)) return false;
  return !exists(uri);
}

bool _attachmentExistsOnDisk(String path) {
  // Do not use fix(): its generic `/images/`·basename probe can mark a
  // missing external path available when a same-named managed file exists.
  return SandboxPathResolver.localFileExists(path);
}

/// Supplies the business settings a backup archive carries.
typedef _BackupSettingsSource =
    Future<({String settingsJson, Map<String, List<String>> entityRowIds})>
    Function();

/// Writes a consistent copy of the database being backed up to [destination].
typedef _BackupDatabaseSource =
    Future<ChatDatabaseSnapshotInfo> Function(File destination);

class DataSync {
  static const _backupFormat = 'kelivo-backup';
  static const _backupFormatVersion = 3;

  /// Manifest key naming the oldest archive format that can still read a
  /// backup this build writes.
  static const backupMinimumReadableFormatKey = 'minimumReadableFormatVersion';

  /// The archive-format counterpart of
  /// [SchemaMigrations.minimumReadableSchemaVersion].
  ///
  /// [_backupFormatVersion] governs the archive -- entry names and manifest
  /// fields -- while the database schema governs the SQLite payload; the two
  /// move independently, so a build can add an ignorable directory without
  /// touching the schema, or vice versa.
  ///
  /// Raise this in lockstep with [_backupFormatVersion] whenever an archive
  /// change is NOT purely additive: a renamed or repurposed entry or manifest
  /// field, anything an older build would MISREAD rather than merely fail to
  /// recognise. Leaving it behind on a purely additive change is what lets
  /// tomorrow's backups still restore into today's build.
  static const _minimumReadableFormatVersion = 3;
  static const _manifestEntryName = 'manifest.json';
  static const _databaseEntryName = 'database/kelivo.db';

  /// Declared file roots copied when `includeFiles` is true.
  ///
  /// Adding a name here is additive: an older bundle that omitted the
  /// directory still restores. Staging materializes an empty root, matching
  /// an empty `upload/` in a current bundle. `environment/` is omitted on
  /// purpose — the Linux rootfs is hundreds of megabytes and is not backup
  /// data.
  static const _assetRootNames = [
    'upload',
    'images',
    'avatars',
    'fonts',
    'skills',
    'workspaces',
    'sessions',
    'generations',
  ];

  final ChatService chatService;
  final BusinessRepository businessRepository;
  final BusinessPreferences? businessPreferences;
  final RestoreDurability? _restoreDurability;
  BackupMergeReport? _lastMergeReport;
  BackupMergeReport? get lastMergeReport => _lastMergeReport;
  Future<bool> get _hasCreations =>
      chatService.chatRepositoryOrNull?.mediaRepository.hasCreations ??
      businessRepository.hasCreations;

  DataSync({
    required this.chatService,
    required this.businessRepository,
    this.businessPreferences,
    @visibleForTesting RestoreDurability? restoreDurability,
    // Public injection name deliberately omits the private-field prefix.
    // ignore: prefer_initializing_formals
  }) : _restoreDurability = restoreDurability;

  Future<T> _runLiveBusinessRestore<T>(
    Future<T> Function() operation, {
    bool Function()? canResumeOnError,
  }) {
    final preferences = businessPreferences;
    return preferences == null
        ? operation()
        : preferences.runWithRestoreWriteFence(
            operation,
            canResumeOnError: canResumeOnError,
          );
  }

  Future<void> _prepareLiveRestoreBundle({
    required String appDataPath,
    required String extractedPath,
    required String sourceManifestSha256,
    required bool includeChats,
    required bool includeFiles,
    required bool restoreChats,
    required bool restoreFiles,
    BackupScope scope = const BackupScope(),
    Map<String, dynamic>? validatedSettings,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) {
    var canResume = true;
    void Function()? resumeUi;
    return _runLiveBusinessRestore<void>(
      () => AttachmentFileLock.synchronized(() async {
        final media = chatService.chatRepositoryOrNull?.mediaRepository;
        await RestoreBundlePreparation.prepare(
          appDataDirectory: Directory(appDataPath),
          extractedDirectory: Directory(extractedPath),
          consumeExtractedFiles: true,
          sourceManifestSha256: sourceManifestSha256,
          bundleIncludesChats: includeChats,
          bundleIncludesFiles: includeFiles,
          restoreChats: restoreChats,
          restoreFiles: restoreFiles,
          scope: scope,
          validatedSettings: validatedSettings,
          onProgress: onProgress,
          cancelToken: cancelToken,
          durability: _restoreDurability,
          beforePublish: () async {
            final uiStore = chatService.chatRepositoryOrNull?.genUiStates;
            await uiStore?.pauseAndDrain();
            resumeUi = uiStore?.resume;
            media?.pauseWrites();
            // This conclusion also controls settings, even with no mounted UI store.
            canResume = false;
          },
          onUnpublishedDiscarded: () {
            canResume = true;
            resumeUi?.call();
            media?.resumeWrites();
          },
        );
      }),
      canResumeOnError: () => canResume,
    );
  }

  /// Prepares a local snapshot without opening the live database or providers.
  /// The normal startup gate installs the durable candidate on restart, keeping
  /// the previous data for rollback. The source archive is never modified.
  static Future<void> prepareStartupSnapshotRestore({
    required Directory appDataDirectory,
    required File snapshot,
    Directory? filesDirectory,
    RestoreBusinessLease? businessLease,
    BackupProgressSink? onProgress,
  }) async {
    final ownedLease = businessLease == null
        ? await RestoreBusinessLease.acquire(appDataDirectory: appDataDirectory)
        : null;
    final lease = businessLease ?? ownedLease!;
    Directory? extractDir;
    Object? restoreError;
    try {
      final expectedLeasePath = p.join(
        appDataDirectory.absolute.path,
        RestoreBusinessLease.leaseDirectoryName,
        RestoreBusinessLease.lockFileName,
      );
      if (lease.isClosed ||
          !p.equals(lease.lockFile.absolute.path, expectedLeasePath)) {
        throw StateError('restore_startup_business_lease');
      }
      extractDir = await BackupStaging.createDirectory(
        'kelivo-startup-snapshot-${const Uuid().v4()}',
      );
      await runBackupIsolate<void, _BackupExtractArgs>(
        body: _extractZipInIsolate,
        payload: _BackupExtractArgs(
          zipPath: snapshot.path,
          extractDirPath: extractDir.path,
        ),
        onProgress: onProgress,
      );
      final info =
          await runBackupIsolate<_VersionedBackupInfo, _BackupPreflightArgs>(
            body: _preflightVersionedBackupInIsolate,
            payload: _BackupPreflightArgs(
              manifestPath: p.join(extractDir.path, _manifestEntryName),
              extractDirPath: extractDir.path,
              allowUnverifiedForwardCompatible: false,
            ),
            onProgress: onProgress,
          );
      if (!info.scope.includes(BackupCategory.chats) ||
          !info.includeChats ||
          info.databaseInfo == null) {
        throw const FormatException('restore_preparation_database_required');
      }
      final settings = await runBackupIsolate<Map<String, dynamic>, String>(
        body: _readSettingsJsonInIsolate,
        payload: p.join(extractDir.path, 'settings.json'),
        onProgress: onProgress,
      );
      BackupSettingsValidator.normalizeAndValidate(settings);
      final workspaceLock = RestoreWorkspaceLock(
        appDataDirectory: appDataDirectory,
      );
      await workspaceLock.synchronized(() async {
        await workspaceLock.beginSnapshotRecoveryWhileLocked();
        await DatabaseFamilyPreserver.prepareExplicitRecovery(
          appDataDirectory,
          recoveryBarrier: File(
            p.join(
              appDataDirectory.path,
              RestoreWorkspaceLock.snapshotRecoveryMarkerName,
            ),
          ),
          durability: workspaceLock.durability,
        );
      });
      await RestoreBundlePreparation.prepare(
        appDataDirectory: appDataDirectory,
        extractedDirectory: extractDir,
        sourceManifestSha256: info.normalizedManifestSha256,
        bundleIncludesChats: info.includeChats,
        bundleIncludesFiles: info.includeFiles,
        restoreChats: true,
        restoreFiles: false,
        useExistingLocalAttachments: true,
        filesDirectory: filesDirectory,
        validatedSettings: settings,
        onProgress: onProgress,
      );
      await workspaceLock.synchronized(
        workspaceLock.finishSnapshotRecoveryWhileLocked,
      );
    } catch (error) {
      restoreError = error;
      rethrow;
    } finally {
      try {
        if (extractDir != null) {
          await deleteTempDirectoryWhenIsolateSafe(
            extractDir,
            error: restoreError,
          );
        }
      } finally {
        await ownedLease?.close();
      }
    }
  }

  /// Full validation on a temporary extraction. Never opens a source database
  /// or rewrites the retained archive / its sidecar metadata.
  static Future<ChatDatabaseSnapshotInfo> inspectRecoverySnapshot(
    File snapshot,
  ) async {
    final extracted = await BackupStaging.createDirectory(
      'kelivo-recovery-check-${const Uuid().v4()}',
    );
    Object? failure;
    try {
      final prepared = await prepareLocalCopyDatabase(
        source: snapshot,
        directory: extracted,
        isArchive: true,
      );
      return prepared.info;
    } catch (error) {
      failure = error;
      rethrow;
    } finally {
      await deleteTempDirectoryWhenIsolateSafe(extracted, error: failure);
    }
  }

  /// Prepares a disposable database for inspection. The caller owns [directory].
  static Future<({File file, ChatDatabaseSnapshotInfo info})>
  prepareLocalCopyDatabase({
    required File source,
    required Directory directory,
    required bool isArchive,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) async {
    final file = File(
      p.join(
        directory.path,
        isArchive ? _databaseEntryName : AppDatabase.databaseFileName,
      ),
    );
    final info = await runBackupIsolate(
      payload: (
        source: source.path,
        directory: directory.path,
        file: file.path,
        isArchive: isArchive,
      ),
      cancelToken: cancelToken,
      onProgress: onProgress,
      body: (ctx, args) async {
        ctx.throwIfCancelled();
        if (!args.isArchive) {
          ctx.reportProgress(
            const BackupProgress(
              phase: BackupPhase.checkingDatabase,
              processed: 0,
            ),
          );
          return _prepareDatabaseFamily(File(args.source), File(args.file));
        }
        _extractZipSync(args.source, args.directory, ctx: ctx);
        final info = await _preflightVersionedBackup(
          manifestPath: p.join(args.directory, _manifestEntryName),
          extractDirPath: args.directory,
          ctx: ctx,
        );
        if (!info.scope.includes(BackupCategory.chats) ||
            !info.includeChats ||
            info.databaseInfo == null) {
          throw const FormatException('restore_preparation_database_required');
        }
        BackupSettingsValidator.normalizeAndValidate(
          _readSettingsJsonInIsolate(
            ctx,
            p.join(args.directory, 'settings.json'),
          ),
        );
        return info.databaseInfo!;
      },
    );
    cancelToken?.throwIfCancelled();
    return (file: file, info: info);
  }

  // ===== WebDAV helpers =====
  Uri _collectionUri(WebDavConfig cfg) {
    String base = cfg.url.trim();
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    String pathPart = cfg.path.trim();
    if (pathPart.isNotEmpty) {
      pathPart = '/${pathPart.replaceAll(RegExp(r'^/+'), '')}';
    }
    // Ensure trailing slash for collection
    final full = '$base$pathPart/';
    return Uri.parse(full);
  }

  Uri _fileUri(WebDavConfig cfg, String childName) {
    final base = _collectionUri(cfg).toString();
    final child = childName.replaceAll(RegExp(r'^/+'), '');
    return Uri.parse('$base$child');
  }

  Map<String, String> _authHeaders(WebDavConfig cfg) {
    if (cfg.username.trim().isEmpty) return {};
    final token = base64Encode(utf8.encode('${cfg.username}:${cfg.password}'));
    return {'Authorization': 'Basic $token'};
  }

  Map<String, String> _extraHeaders(WebDavConfig cfg) {
    final h = <String, String>{};
    final ua = cfg.userAgent.trim();
    if (ua.isNotEmpty) h['User-Agent'] = ua;
    return h;
  }

  Future<void> _ensureCollection(
    WebDavConfig cfg, {
    BackupCancelToken? cancelToken,
  }) async {
    final client = http.Client();
    StreamSubscription<void>? cancelSub;
    try {
      cancelSub = cancelToken?.whenCancelled.asStream().listen((_) {
        client.close();
      });
      if (cancelToken?.isCancelled == true) {
        throw const BackupCancelledException();
      }
      // Ensure each segment exists
      final url = cfg.url.trim().replaceAll(RegExp(r'/+$'), '');
      final segments = cfg.path
          .split('/')
          .where((s) => s.trim().isNotEmpty)
          .toList();
      String acc = url;
      for (final seg in segments) {
        acc = '$acc/$seg';
        // PROPFIND depth 0 on this collection (with trailing slash)
        final u = Uri.parse('$acc/');
        final req = http.Request('PROPFIND', u);
        req.headers.addAll({
          'Depth': '0',
          'Content-Type': 'application/xml; charset=utf-8',
          ..._authHeaders(cfg),
          ..._extraHeaders(cfg),
        });
        req.body =
            '<?xml version="1.0" encoding="utf-8" ?><d:propfind xmlns:d="DAV:"><d:prop><d:displayname/></d:prop></d:propfind>';
        final res = await client.send(req).then(http.Response.fromStream);
        if (res.statusCode == 404) {
          // create this level
          final mk = await client
              .send(
                http.Request('MKCOL', u)
                  ..headers.addAll({
                    ..._authHeaders(cfg),
                    ..._extraHeaders(cfg),
                  }),
              )
              .then(http.Response.fromStream);
          if (mk.statusCode != 201 &&
              mk.statusCode != 200 &&
              mk.statusCode != 405) {
            throw Exception('MKCOL failed at $u: ${mk.statusCode}');
          }
        } else if (res.statusCode == 401) {
          throw Exception('Unauthorized');
        } else if (!(res.statusCode >= 200 && res.statusCode < 400)) {
          // Some servers return 207 Multi-Status; accept 2xx/3xx/207
          if (res.statusCode != 207) {
            throw Exception('PROPFIND error at $u: ${res.statusCode}');
          }
        }
        if (cancelToken?.isCancelled == true) {
          throw const BackupCancelledException();
        }
      }
    } catch (error) {
      if (error is BackupCancelledException ||
          cancelToken?.isCancelled == true) {
        throw const BackupCancelledException();
      }
      rethrow;
    } finally {
      await cancelSub?.cancel();
      client.close();
    }
  }

  // ===== Public APIs =====
  Future<void> testWebdav(WebDavConfig cfg) async {
    final uri = _collectionUri(cfg);
    final req = http.Request('PROPFIND', uri);
    req.headers.addAll({
      'Depth': '1',
      'Content-Type': 'application/xml; charset=utf-8',
      ..._authHeaders(cfg),
      ..._extraHeaders(cfg),
    });
    req.body =
        '<?xml version="1.0" encoding="utf-8" ?>\n'
        '<d:propfind xmlns:d="DAV:">\n'
        '  <d:prop>\n'
        '    <d:displayname/>\n'
        '  </d:prop>\n'
        '</d:propfind>';
    final client = http.Client();
    try {
      final res = await client.send(req).then(http.Response.fromStream);
      if (res.statusCode != 207 &&
          (res.statusCode < 200 || res.statusCode >= 300)) {
        throw Exception('WebDAV test failed: ${res.statusCode}');
      }
    } finally {
      client.close();
    }
  }

  Future<File> prepareBackupFile(
    WebDavConfig cfg, {
    String? password,
    bool recovery = false,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) async {
    if (password != null && password.isEmpty) {
      throw ArgumentError('backup_password_empty');
    }
    // All interactive backup providers inject the shared business preferences.
    // Enforce the saved choice here too, so a missing UI password cannot turn
    // an encrypted backup into a plaintext export or upload.
    await businessPreferences?.load();
    if (password == null &&
        businessPreferences?.getBool('backup_encryption_enabled_v1') == true) {
      throw const FormatException('backup_password_required');
    }
    final algorithm = BackupEncryptionAlgorithm.fromPreference(
      businessPreferences?.get(BackupEncryptionAlgorithm.preferenceKey),
    );
    final archive = await _prepareBackupArchive(
      chatService: chatService,
      verifyPayload: false,
      includeChats: cfg.scope.includes(BackupCategory.chats),
      hasCreations: () => _hasCreations,
      includeFiles: cfg.scope.assetRoots.isNotEmpty,
      scope: cfg.scope,
      exportSettings: () =>
          exportBusinessSettingsFrom(businessRepository, scope: cfg.scope),
      snapshotDatabase: (destination) =>
          chatService.createBackupDatabaseSnapshot(
            destination,
            recovery: recovery,
            onProgress: onProgress,
            cancelToken: cancelToken,
          ),
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    if (password == null) return archive.file;
    final encrypted = File(
      p.setExtension(archive.file.path, '.${BackupEncryption.extension}'),
    );
    try {
      await BackupEncryption.encryptFile(
        source: archive.file,
        destination: encrypted,
        password: password,
        algorithm: algorithm,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
      await archive.file.delete();
      return takePreparedBackupFile(encrypted, cancelToken);
    } catch (error) {
      await deleteTempDirectoryWhenIsolateSafe(
        archive.file.parent,
        error: error,
      );
      rethrow;
    }
  }

  /// Packs the live database for the local copy store.
  ///
  /// Same archive as an ordinary backup minus the assets, and it hands back
  /// the row counts the packer already computed so retention can reason about
  /// how much data each copy holds without reopening it.
  Future<PreparedBackupArchive> prepareLocalSnapshotArchive({
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) => _prepareBackupArchive(
    chatService: chatService,
    includeChats: true,
    includeFiles: false,
    exportSettings: _exportBusinessSettings,
    snapshotDatabase: (destination) => chatService.createBackupDatabaseSnapshot(
      destination,
      onProgress: onProgress,
      cancelToken: cancelToken,
    ),
    onProgress: onProgress,
    cancelToken: cancelToken,
  );

  /// Packs a backup archive from whichever database and settings the caller
  /// supplies.
  ///
  /// Split out of [prepareBackupFile] so a database that is not the live one
  /// -- a copy set aside by crash recovery -- can be turned into an ordinary
  /// backup rather than needing a restore path of its own.
  static Future<PreparedBackupArchive> _prepareBackupArchive({
    ChatService? chatService,
    bool verifyPayload = true,
    required bool includeChats,
    required bool includeFiles,
    Future<bool> Function()? hasCreations,
    BackupScope scope = const BackupScope(),
    required _BackupSettingsSource exportSettings,
    required _BackupDatabaseSource snapshotDatabase,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) async {
    await BackupStaging.sweep();
    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final workDir = await BackupStaging.createDirectory(
      'kelivo_backup_$timestamp',
    );

    final outPath = p.join(workDir.path, 'kelivo_backup_$timestamp.zip');
    final outFile = File(outPath);
    if (await outFile.exists()) await outFile.delete();

    File? manifestTmp;
    File? settingsTmp;
    File? databaseTmp;
    AttachmentFileLock? attachmentLease;
    var abandonWorkDir = false;
    try {
      onProgress?.call(
        const BackupProgress(
          phase: BackupPhase.preparing,
          processed: 0,
          cancellable: true,
        ),
      );
      if (cancelToken?.isCancelled == true) {
        throw const BackupCancelledException();
      }
      if (includeFiles) {
        final pending = AttachmentFileLock.acquire();
        try {
          attachmentLease = cancelToken == null
              ? await pending
              : await Future.any([
                  pending,
                  cancelToken.whenCancelled.then<AttachmentFileLock>(
                    (_) => throw const BackupCancelledException(),
                  ),
                ]);
          cancelToken?.throwIfCancelled();
        } catch (_) {
          // Cancellation must not leave a queued acquisition holding the lock.
          unawaited(pending.then((lease) => lease.release()));
          rethrow;
        }
      }
      // --- Step 1: Prepare temp files that need the main isolate ---
      // settings.json
      final businessExport = await exportSettings();
      final settingsFile = await _writeTempText(
        workDir,
        '_bk_settings.json',
        businessExport.settingsJson,
      );
      settingsTmp = settingsFile;

      ChatDatabaseSnapshotInfo? snapshotInfo;
      var publishedDraftFiles = <String>{};
      var publishedCreationFiles = const <String>{};
      if (!includeChats &&
          scope.includes(BackupCategory.creations) &&
          hasCreations != null) {
        includeChats = await hasCreations();
      }
      if (includeChats) {
        final databaseFile = File(p.join(workDir.path, '_bk_kelivo.db'));
        databaseTmp = databaseFile;
        onProgress?.call(
          const BackupProgress(
            phase: BackupPhase.snapshottingDatabase,
            processed: 0,
            cancellable: true,
          ),
        );
        snapshotInfo = await snapshotDatabase(databaseFile);
        publishedDraftFiles = _publishedDraftFilesFrom(databaseFile);
        final hasCreations = await _sanitizeBackupDatabase(
          databaseFile,
          scope: scope,
        );
        if (!scope.includes(BackupCategory.chats)) {
          includeChats = hasCreations;
          snapshotInfo = hasCreations
              ? (
                  schemaVersion: AppDatabase.currentSchemaVersion,
                  conversationCount: 0,
                  messageCount: 0,
                )
              : null;
        }
        if (hasCreations && includeFiles) {
          final database = AppDatabase.open(file: databaseFile);
          try {
            publishedCreationFiles = await MediaRepository(
              database,
            ).referencedFiles();
          } finally {
            await database.close();
          }
        }
      }

      if (!includeChats && includeFiles) {
        final store = chatService?.composerDrafts;
        publishedDraftFiles = store != null
            ? await store.publishedFiles()
            : _publishedDraftFilesFrom(
                File(
                  p.join(
                    (await AppDirectories.getAppDataDirectory()).path,
                    'kelivo.db',
                  ),
                ),
              );
      }
      final packageInfo = await PackageInfo.fromPlatform();
      final appVersion = packageInfo.buildNumber.trim().isEmpty
          ? packageInfo.version
          : '${packageInfo.version}+${packageInfo.buildNumber}';
      final manifestFile = File(p.join(workDir.path, '_bk_manifest.json'));
      manifestTmp = manifestFile;

      // Resolve directory paths (need AppDirectories on main isolate).
      // Join against the app-data root instead of the ensure-creating
      // helpers so a backup does not mkdir empty live roots.
      final appData = await AppDirectories.getContentDirectory();
      final assetRootPaths = {
        for (final name in _assetRootNames) name: p.join(appData.path, name),
      };
      final manifestPath = manifestFile.path;
      final settingsPath = settingsFile.path;
      final databasePath = includeChats ? databaseTmp!.path : null;

      // --- Step 2: Run CPU-heavy ZIP packing in a separate isolate ---
      // Enumeration starts before the worker knows the byte total.
      onProgress?.call(
        BackupProgress(
          phase: includeFiles ? BackupPhase.scanning : BackupPhase.packing,
          processed: 0,
          cancellable: true,
        ),
      );
      final packed = await runBackupIsolate<BackupProgress, _BackupPackArgs>(
        body: _packAndVerifyInIsolate,
        payload: _BackupPackArgs(
          outPath: outPath,
          verifyPayload: verifyPayload,
          manifestPath: manifestPath,
          settingsPath: settingsPath,
          databasePath: databasePath,
          snapshotInfo: snapshotInfo,
          includeChats: includeChats,
          includeFiles: includeFiles,
          appVersion: appVersion,
          businessEntityRowIds: businessExport.entityRowIds,
          scope: scope,
          assetRootPaths: assetRootPaths,
          publishedDraftFiles: publishedDraftFiles,
          publishedCreationFiles: publishedCreationFiles,
        ),
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
      // The result also delivers any omissions after throttled worker updates.
      if (packed.skippedEntries.isNotEmpty) onProgress?.call(packed);

      return (
        file: takePreparedBackupFile(outFile, cancelToken),
        info: snapshotInfo,
        appVersion: appVersion,
      );
    } catch (error) {
      if (backupIsolateStillAlive(error)) {
        final lease = attachmentLease;
        attachmentLease = null;
        final exited = backupIsolateExitFuture(error);
        if (lease != null && exited != null) {
          unawaited(exited.then((_) => lease.release()));
        }
        // Without exit proof, retain the lease for the process lifetime.
      }
      if (shouldDeleteTempPathsAfterIsolateError(error)) {
        unregisterLiveTempPath(workDir.path);
        await _deleteDirectoryQuietly(workDir);
      } else {
        abandonWorkDir = true;
        await deleteTempDirectoryWhenIsolateSafe(workDir, error: error);
      }
      rethrow;
    } finally {
      attachmentLease?.release();
      // Cleanup temp intermediate files. The final zip is returned to callers
      // and must be deleted by the upload/export caller after it is consumed.
      // If a snapshot/pack isolate is still alive, leave the directory alone.
      if (!abandonWorkDir) {
        await _deleteFileQuietly(settingsTmp);
        await _deleteFileQuietly(databaseTmp);
        await _deleteFileQuietly(manifestTmp);
      }
    }
  }

  static Set<String> _publishedDraftFilesFrom(File file) {
    if (!file.existsSync()) return {};
    final database = composer_sqlite.sqlite3.open(
      file.path,
      mode: composer_sqlite.OpenMode.readOnly,
    );
    try {
      return {
        for (final row in database.select(
          "SELECT id FROM extension_entity_rows WHERE kind = 'composerPublishedFile'",
        ))
          row['id'] as String,
      };
    } finally {
      database.close();
    }
  }

  /// Turns a database that is not the live one into an ordinary backup.
  ///
  /// The copies crash recovery sets aside are bare SQLite files, possibly on
  /// an older schema and possibly still carrying an unreplayed journal. Rather
  /// than teaching the restore pipeline a second input shape -- the one place
  /// in this codebase where a second implementation is least welcome -- this
  /// converts them into the archive that pipeline already accepts, so export
  /// and restore both reduce to what already exists.
  ///
  /// Assets are deliberately excluded: they live beside the live database and
  /// are shared with it, so copying them would multiply gigabytes without
  /// protecting anything the copy does not already protect.
  Future<File> prepareBackupFileFromDatabase(
    File sourceDatabase, {
    bool allowForwardCompatible = false,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) => prepareRecoveryDatabaseArchive(
    sourceDatabase,
    allowForwardCompatible: allowForwardCompatible,
    onProgress: onProgress,
    cancelToken: cancelToken,
  );

  static Future<File> prepareRecoveryDatabaseArchive(
    File sourceDatabase, {
    bool allowForwardCompatible = false,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) async {
    final stagingDirectory = await BackupStaging.createDirectory(
      'kelivo_adopt_${const Uuid().v4()}',
    );
    try {
      final working = File(
        p.join(stagingDirectory.path, AppDatabase.databaseFileName),
      );
      await _prepareDatabaseFamily(
        sourceDatabase,
        working,
        allowForwardCompatible: allowForwardCompatible,
      );

      final database = AppDatabase.open(file: working);
      final ({String settingsJson, Map<String, List<String>> entityRowIds})
      businessExport;
      try {
        businessExport = await exportBusinessSettingsFrom(
          BusinessRepository(database),
        );
      } finally {
        await database.close();
      }

      return (await _prepareBackupArchive(
        includeChats: true,
        includeFiles: false,
        exportSettings: () async => businessExport,
        snapshotDatabase: (destination) =>
            ChatDatabaseRepository.createConsistentSnapshot(
              sourceFile: working,
              destinationFile: destination,
            ),
        onProgress: onProgress,
        cancelToken: cancelToken,
      )).file;
    } finally {
      unregisterLiveTempPath(stagingDirectory.path);
      await _deleteDirectoryQuietly(stagingDirectory);
    }
  }

  static Future<ChatDatabaseSnapshotInfo> _prepareDatabaseFamily(
    File source,
    File working, {
    bool allowForwardCompatible = false,
  }) async {
    await DatabaseFamilyPreserver.validateSource(source);
    if (await FileSystemEntity.type(source.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FileSystemException('Database copy does not exist', source.path);
    }
    // Copy committed WAL/journal content along with the database. Replay and
    // any schema upgrade must only touch the private working copy.
    for (final suffix in DatabaseFamilyPreserver.suffixes) {
      final file = File('${source.path}$suffix');
      if (await FileSystemEntity.type(file.path, followLinks: false) ==
          FileSystemEntityType.file) {
        await file.copy('${working.path}$suffix');
      }
    }
    return ChatDatabaseRepository.prepareSnapshotForRestore(
      working,
      allowForwardCompatible: allowForwardCompatible,
    );
  }

  static Future<void> cleanupTemporaryBackupFile(File? file) async {
    if (file == null) return;
    final parent = file.parent;
    unregisterLiveTempPath(file.path);
    unregisterLiveTempPath(parent.path);
    await _deleteFileQuietly(file);
    try {
      if (await parent.exists() && await parent.list().isEmpty) {
        await parent.delete();
      }
    } catch (_) {}
  }

  static Future<void> completeLocalFileExport({
    required File exported,
    required Future<void> Function(File exported) persist,
  }) async {
    try {
      await persist(exported);
    } finally {
      await cleanupTemporaryBackupFile(exported);
    }
  }

  @visibleForTesting
  static File takePreparedBackupFile(
    File outFile,
    BackupCancelToken? cancelToken,
  ) {
    if (cancelToken?.isCancelled == true) {
      throw const BackupCancelledException();
    }
    return outFile;
  }

  static Future<void> _deleteFileQuietly(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  static Future<void> _deleteDirectoryQuietly(Directory? directory) async {
    if (directory == null) return;
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {}
  }

  @visibleForTesting
  static bool shouldDeleteTempPathsAfterIsolateError(Object? error) {
    if (error is BackupIsolateTimeoutException) return error.isolateExited;
    if (error is BackupCancelledException) return error.isolateExited;
    return true;
  }

  static Future<void> deleteTempDirectoryWhenIsolateSafe(
    Directory directory, {
    Object? error,
  }) async {
    if (shouldDeleteTempPathsAfterIsolateError(error)) {
      unregisterLiveTempPath(directory.path);
      await _deleteDirectoryQuietly(directory);
      return;
    }
    final isolateExit = error == null ? null : backupIsolateExitFuture(error);
    if (isolateExit == null) return;
    unawaited(
      isolateExit.then((_) {
        unregisterLiveTempPath(directory.path);
        return _deleteDirectoryQuietly(directory);
      }),
    );
  }

  static void registerLiveTempPath(String path) => BackupStaging.register(path);
  static void unregisterLiveTempPath(String path) =>
      BackupStaging.release(path);

  @visibleForTesting
  static Future<void> debugCleanupPreviousBackupTempFiles(Directory tmp) =>
      BackupStaging.sweep(temporary: tmp);

  static BackupProgress _packAndVerifyInIsolate(
    BackupIsolateContext ctx,
    _BackupPackArgs args,
  ) => _packZipSync(
    verifyPayload: args.verifyPayload,
    outPath: args.outPath,
    manifestPath: args.manifestPath,
    settingsPath: args.settingsPath,
    databasePath: args.databasePath,
    snapshotInfo: args.snapshotInfo,
    includeChats: args.includeChats,
    includeFiles: args.includeFiles,
    appVersion: args.appVersion,
    businessEntityRowIds: args.businessEntityRowIds,
    scope: args.scope,
    assetRootPaths: args.assetRootPaths,
    publishedDraftFiles: args.publishedDraftFiles,
    publishedCreationFiles: args.publishedCreationFiles,
    ctx: ctx,
  );

  static int _fileSizeSync(String? path) {
    if (path == null) return 0;
    final file = File(path);
    return file.existsSync() ? file.lengthSync() : 0;
  }

  static Iterable<File> _listFilesSync(
    String dirPath, {
    required bool excludeSessionTemp,
    required void Function(String path) onUnreadable,
    BackupIsolateContext? ctx,
  }) sync* {
    final dir = Directory(dirPath);
    if (!dir.existsSync()) return;
    final pending = [dir];
    while (pending.isNotEmpty) {
      ctx?.throwIfCancelled();
      final current = pending.removeLast();
      final isSession =
          excludeSessionTemp && p.equals(current.parent.path, dir.path);
      final List<FileSystemEntity> children;
      try {
        children = current.listSync(followLinks: false);
      } on FileSystemException {
        onUnreadable(current.path);
        continue;
      }
      for (final entity in children) {
        ctx?.throwIfCancelled();
        if (entity is File) {
          yield entity;
        } else if (entity is Directory) {
          // /tmp is ephemeral scratch bound to sessions/<id>/tmp. Prune it
          // before listing: guest tools can leave unreadable directories here.
          // Other directories named tmp can contain persistent user files.
          if (isSession && p.basename(entity.path) == 'tmp') continue;
          pending.add(entity);
        }
      }
    }
  }

  static BackupProgress _packZipSync({
    required bool verifyPayload,
    required String outPath,
    required String manifestPath,
    required String settingsPath,
    String? databasePath,
    required ChatDatabaseSnapshotInfo? snapshotInfo,
    required bool includeChats,
    required bool includeFiles,
    required String appVersion,
    required Map<String, List<String>> businessEntityRowIds,
    required BackupScope scope,
    required Map<String, String> assetRootPaths,
    Set<String> publishedDraftFiles = const {},
    Set<String> publishedCreationFiles = const {},
    BackupIsolateContext? ctx,
  }) {
    if (includeChats != (databasePath != null && snapshotInfo != null)) {
      throw StateError('backup_database_component');
    }
    if (includeFiles &&
        (assetRootPaths.length != _assetRootNames.length ||
            !_assetRootNames.every(assetRootPaths.containsKey))) {
      throw StateError('backup_asset_roots');
    }
    final skippedEntries = <String>{};
    void recordUnreadable(String root, String path) {
      skippedEntries.add(
        _zipEntryName(
          p.join(root, p.relative(path, from: assetRootPaths[root]!)),
        ),
      );
    }

    final assetFiles = <String, List<File>>{};
    final fileSizes = <String, int>{};
    var totalBytes = BackupArchiveLimits.addFile(
      0,
      'settings.json',
      _fileSizeSync(settingsPath),
    );
    if (databasePath != null) {
      totalBytes = BackupArchiveLimits.addFile(
        totalBytes,
        _databaseEntryName,
        _fileSizeSync(databasePath),
      );
    }
    final draftName = RegExp(r'^draft-[0-9a-f-]{36}-[0-9]+');
    if (includeFiles) {
      for (final name in scope.assetRoots) {
        final root = assetRootPaths[name]!;
        final files = assetFiles[name] = [];
        for (final file in _listFilesSync(
          root,
          excludeSessionTemp: name == 'sessions',
          onUnreadable: (path) => recordUnreadable(name, path),
          ctx: ctx,
        )) {
          if (name == 'generations' &&
              !publishedCreationFiles.contains(
                KelivoFileUri.encodeFromAbsolute(
                  file.path,
                  root: p.dirname(root),
                ),
              )) {
            continue;
          }
          if (draftName.hasMatch(p.basename(file.path))) {
            final relative = p.relative(file.path, from: p.dirname(root));
            final uri =
                'kelivo-file:///${p.split(relative).map(Uri.encodeComponent).join('/')}';
            if (!publishedDraftFiles.contains(uri)) continue;
          }
          try {
            final size = file.lengthSync();
            fileSizes[file.path] = size;
            // This is a progress estimate. Only entries the writer can open
            // count against the archive's limits; unreadable assets are skipped.
            totalBytes += size;
            files.add(file);
          } on FileSystemException {
            recordUnreadable(name, file.path);
            continue;
          }
          ctx?.reportProgress(
            BackupProgress(
              phase: BackupPhase.scanning,
              processed: fileSizes.length,
              unit: BackupProgressUnit.items,
            ),
          );
        }
      }
    }
    final meter = BackupByteProgress(
      onProgress: ctx?.reportProgress,
      checkCancelled: ctx?.throwIfCancelled,
      phase: BackupPhase.packing,
      total: totalBytes,
    );
    meter.report();
    final writer = _StreamingZipWriter(outPath, meter: meter);
    try {
      final entries = <String, _BackupEntryMetadata>{};
      final collisionKeys = <String>{};
      _addFileToZip(
        writer,
        settingsPath,
        'settings.json',
        entries,
        collisionKeys,
      );

      if (databasePath != null) {
        _addFileToZip(
          writer,
          databasePath,
          _databaseEntryName,
          entries,
          collisionKeys,
        );
      }

      if (includeFiles) {
        for (final name in scope.assetRoots) {
          _addDirectoryToZip(
            writer,
            assetRootPaths[name]!,
            name,
            entries,
            collisionKeys,
            files: assetFiles[name]!,
            fileSizes: fileSizes,
            onUnreadable: (path) => recordUnreadable(name, path),
          );
        }
      }

      if (entries.length + 1 > BackupArchiveLimits.entries) {
        throw const FormatException('zip_entry_count');
      }
      final manifestJson = _buildBackupManifestJson(
        entries: entries,
        snapshotInfo: snapshotInfo,
        includeChats: includeChats,
        includeFiles: includeFiles,
        appVersion: appVersion,
        businessEntityRowIds: businessEntityRowIds,
        scope: scope,
        skippedEntries: skippedEntries.toList(),
      );
      final manifestBytes = utf8.encode(manifestJson);
      if (manifestBytes.length > BackupArchiveLimits.manifestBytes) {
        throw const FormatException('manifest_size');
      }
      final manifestFile = File(manifestPath)
        ..writeAsBytesSync(manifestBytes, flush: true);
      entries[_manifestEntryName] = writer.addFile(
        manifestFile,
        _manifestEntryName,
        // Packing progress counts the source files measured before writing.
        // Generated metadata must not exceed that total.
        reportProgress: false,
      );
      writer.closeSync();
      if (verifyPayload) {
        _verifyPackedBackupSync(
          zipPath: outPath,
          expectedEntries: entries,
          ctx: ctx,
        );
      } else {
        writer.verifyIndex(outPath, entries[_manifestEntryName]!, ctx);
      }
      final completed = verifyPayload
          ? entries.values.fold<int>(0, (sum, entry) => sum + entry.bytes)
          : entries.length;
      return BackupProgress(
        phase: BackupPhase.verifying,
        processed: completed,
        total: completed,
        unit: verifyPayload
            ? BackupProgressUnit.bytes
            : BackupProgressUnit.items,
        skippedEntries: skippedEntries.toList(),
      );
    } finally {
      writer.closeIfNeededSync();
    }
  }

  static void _verifyPackedBackupSync({
    required String zipPath,
    required Map<String, _BackupEntryMetadata> expectedEntries,
    BackupIsolateContext? ctx,
  }) {
    final expectedNames = {...expectedEntries.keys, _manifestEntryName};
    final verifyTotal = expectedEntries.values.fold<int>(
      0,
      (sum, metadata) => sum + metadata.bytes,
    );
    final meter = BackupByteProgress(
      onProgress: ctx?.reportProgress,
      checkCancelled: ctx?.throwIfCancelled,
      phase: BackupPhase.verifying,
      total: verifyTotal,
    );
    meter.report();
    final inputStream = InputFileStream(zipPath);
    try {
      final rawEntryNames = <String>[];
      final archive = ZipDecoder().decodeStream(
        inputStream,
        callback: (entry) => rawEntryNames.add(entry.name),
      );
      try {
        final actualNames = <String>{};
        for (final rawName in rawEntryNames) {
          final canonical = _zipEntryName(rawName);
          if (!actualNames.add(canonical)) {
            throw FormatException('duplicate_zip_entry:$canonical');
          }
        }
        if (actualNames.length != expectedNames.length ||
            !actualNames.containsAll(expectedNames)) {
          throw const FormatException('backup_entries');
        }

        for (final entry in archive) {
          if (!entry.isFile) continue;
          final canonical = _zipEntryName(entry.name);
          ctx?.throwIfCancelled();
          final digest = _NullDigestOutputStream(
            onBytes: (bytes) => meter.add(bytes, detail: canonical),
          );
          try {
            writeZipEntryStreaming(
              entry,
              digest,
              checkCancelled: ctx?.throwIfCancelled,
            );
            final actualSha256 = digest.closeAndDigest();
            final expected = expectedEntries[canonical];
            if (expected == null) {
              throw FormatException('backup_entry_unexpected:$canonical');
            }
            if (digest.bytesWritten != expected.bytes) {
              throw FormatException('manifest_entry_size:$canonical');
            }
            if (actualSha256 != expected.sha256) {
              throw FormatException('manifest_entry_hash:$canonical');
            }
          } finally {
            digest.closeSync();
          }
        }
      } finally {
        archive.clearSync();
      }
    } finally {
      inputStream.closeSync();
    }
  }

  static void _addFileToZip(
    _StreamingZipWriter writer,
    String filePath,
    String entryName,
    Map<String, _BackupEntryMetadata> entries,
    Set<String> collisionKeys,
  ) {
    final file = File(filePath);
    final canonicalName = _zipEntryName(entryName);
    final collisionKey = canonicalName.toLowerCase();
    if (collisionKeys.contains(collisionKey)) {
      throw StateError('backup_entry_collision:$canonicalName');
    }
    entries[canonicalName] = writer.addFile(file, canonicalName);
    collisionKeys.add(collisionKey);
  }

  /// Add the enumerated files from [srcDirPath] under [zipPrefix].
  static void _addDirectoryToZip(
    _StreamingZipWriter writer,
    String srcDirPath,
    String zipPrefix,
    Map<String, _BackupEntryMetadata> entries,
    Set<String> collisionKeys, {
    required List<File> files,
    required Map<String, int> fileSizes,
    required void Function(String path) onUnreadable,
  }) {
    for (final ent in files) {
      final rel = p.relative(ent.path, from: srcDirPath);
      // ZIP entries must use forward slashes regardless of platform
      final relPosix = rel.replaceAll('\\', '/');
      final before = writer.meter?.processed ?? 0;
      try {
        _addFileToZip(
          writer,
          ent.path,
          '$zipPrefix/$relPosix',
          entries,
          collisionKeys,
        );
      } on _BackupSourceReadException {
        onUnreadable(ent.path);
        final read = (writer.meter?.processed ?? 0) - before;
        writer.meter?.skipUnreadBytes(fileSizes[ent.path]! - read);
      }
    }
  }

  static String _zipEntryName(String name) {
    return name.replaceAll('\\', '/').replaceAll(RegExp(r'^/+'), '');
  }

  /// Decode a DOS date/time packed value (from ZIP entry's lastModTime) into
  /// a [DateTime]. Returns null when the date portion is zero (unset).
  static DateTime? _decodeDosDateTime(int packed) {
    final dosDate = packed >> 16;
    final dosTime = packed & 0xFFFF;
    if (dosDate == 0) return null;
    final year = ((dosDate >> 9) & 0x7f) + 1980;
    final month = (dosDate >> 5) & 0x0f;
    final day = dosDate & 0x1f;
    final hour = (dosTime >> 11) & 0x1f;
    final minute = (dosTime >> 5) & 0x3f;
    final second = (dosTime & 0x1f) * 2;
    try {
      return DateTime(year, month, day, hour, minute, second);
    } catch (_) {
      return null;
    }
  }

  /// Synchronous ZIP extraction — runs inside an Isolate.
  /// Uses InputFileStream so the ZIP bytes are read from disk on demand rather
  /// than loading the entire archive into a single byte array.
  static void _extractZipInIsolate(
    BackupIsolateContext ctx,
    _BackupExtractArgs args,
  ) {
    _extractZipSync(args.zipPath, args.extractDirPath, ctx: ctx);
  }

  /// User imports can be edited archives. Hash their actual extracted bytes
  /// while checking the ZIP CRC, then keep that inventory on the same worker.
  static Future<_VersionedBackupInfo?> _extractUserBackupInIsolate(
    BackupIsolateContext ctx,
    _BackupExtractArgs args,
  ) async {
    final entries = <String, _BackupEntryMetadata>{};
    _extractZipSync(
      args.zipPath,
      args.extractDirPath,
      ctx: ctx,
      extractedEntries: entries,
    );
    if (!File(p.join(args.extractDirPath, 'settings.json')).existsSync()) {
      throw const FormatException('settings.json');
    }
    final manifest = File(p.join(args.extractDirPath, _manifestEntryName));
    if (!manifest.existsSync()) return null;
    return _preflightVersionedBackup(
      manifestPath: manifest.path,
      extractDirPath: args.extractDirPath,
      allowUnverifiedForwardCompatible: args.allowUnverifiedForwardCompatible,
      extractedEntries: entries,
      ctx: ctx,
    );
  }

  static void _extractZipSync(
    String zipPath,
    String extractDirPath, {
    BackupIsolateContext? ctx,
    Map<String, _BackupEntryMetadata>? extractedEntries,
  }) {
    final inputStream = InputFileStream(zipPath);
    try {
      final rawEntryNames = <String>[];
      final archive = ZipDecoder().decodeStream(
        inputStream,
        callback: (entry) => rawEntryNames.add(entry.name),
      );
      try {
        if (rawEntryNames.length > BackupArchiveLimits.entries) {
          throw const FormatException('zip_entry_count');
        }
        final seenNames = <String>{};
        for (final rawName in rawEntryNames) {
          final canonical = _validatedZipEntryName(rawName);
          if (!seenNames.add(canonical.toLowerCase())) {
            throw FormatException('duplicate_zip_entry:$canonical');
          }
        }

        final archiveFiles = <String, ArchiveFile>{};
        final allEntryNames = <String>[];
        for (final entry in archive) {
          if (entry.isSymbolicLink) {
            throw FormatException('symbolic_link:${entry.name}');
          }
          final canonical = _validatedZipEntryName(entry.name);
          allEntryNames.add(canonical);
          if (entry.isFile) {
            archiveFiles[canonical] = entry;
          }
        }
        _validateZipPathPrefixes(allEntryNames, archiveFiles.keys);

        var declaredTotalBytes = 0;
        for (final entry in archiveFiles.entries) {
          declaredTotalBytes = BackupArchiveLimits.addFile(
            declaredTotalBytes,
            entry.key,
            entry.value.size,
          );
        }

        final manifestEntry = archiveFiles[_manifestEntryName];
        if (manifestEntry != null) {
          final manifestPath = p.join(extractDirPath, _manifestEntryName);
          final manifestOutput = _BoundedOutputFileStream(
            manifestPath,
            expectedBytes: manifestEntry.size,
            expectedCrc32: manifestEntry.crc32!,
            maxEntryBytes: BackupArchiveLimits.manifestBytes,
            budget: _ExtractionBudget(
              maxTotalBytes: BackupArchiveLimits.manifestBytes,
            ),
          );
          try {
            writeZipEntryStreaming(
              manifestEntry,
              manifestOutput,
              checkCancelled: ctx?.throwIfCancelled,
            );
            manifestOutput.verifyComplete();
          } finally {
            manifestOutput.closeSync();
          }
        } else if (archiveFiles.containsKey(_databaseEntryName)) {
          throw const FormatException('database_manifest');
        }

        final extractionBudget = _ExtractionBudget(
          maxTotalBytes: BackupArchiveLimits.totalBytes,
        );
        if (manifestEntry != null) {
          extractionBudget.reserve(manifestEntry.size);
        }
        final extractTotal = archiveFiles.entries
            .where((entry) => entry.key != _manifestEntryName)
            .fold<int>(0, (sum, entry) => sum + entry.value.size);
        final meter = BackupByteProgress(
          onProgress: ctx?.reportProgress,
          checkCancelled: ctx?.throwIfCancelled,
          phase: BackupPhase.extracting,
          total: extractTotal,
        );
        meter.report();
        final directories = {extractDirPath};
        void ensureDirectory(Directory directory) {
          if (directories.add(directory.path)) {
            directory.createSync(recursive: true);
          }
        }

        for (final entry in archive) {
          final canonical = _validatedZipEntryName(entry.name);
          if (canonical == _manifestEntryName) continue;
          final parts = canonical.split('/');
          final outPath = p.joinAll([extractDirPath, ...parts]);
          if (entry.isFile) {
            ensureDirectory(File(outPath).parent);
            // Distinct ZIP names can refer to the same file on the target
            // volume (for example NFC and NFD on APFS).
            if (FileSystemEntity.typeSync(outPath, followLinks: false) !=
                FileSystemEntityType.notFound) {
              throw FormatException('duplicate_zip_entry:$canonical');
            }
            final output = _BoundedOutputFileStream(
              outPath,
              expectedBytes: entry.size,
              expectedCrc32: entry.crc32!,
              maxEntryBytes: BackupArchiveLimits.entryBytes,
              budget: extractionBudget,
              meter: meter,
              // Preparing the SQLite database changes it; its final bytes are
              // hashed after normalization. Legacy JSON imports need no inventory.
              hashContents:
                  extractedEntries != null &&
                  manifestEntry != null &&
                  canonical != _databaseEntryName,
            );
            try {
              writeZipEntryStreaming(
                entry,
                output,
                checkCancelled: ctx?.throwIfCancelled,
              );
              final metadata = output.verifyComplete();
              if (metadata != null) extractedEntries![canonical] = metadata;
            } finally {
              output.closeSync();
            }
            final dt = _decodeDosDateTime(entry.lastModTime);
            if (dt != null) {
              try {
                File(outPath).setLastModifiedSync(dt);
              } catch (_) {}
            }
          } else {
            ensureDirectory(Directory(outPath));
          }
        }
        if (extractTotal > 0 && meter.processed != extractTotal) {
          meter.processed = extractTotal;
        }
        if (extractTotal > 0) {
          meter.report();
        }
      } finally {
        archive.clearSync();
      }
    } finally {
      inputStream.closeSync();
    }
  }

  static String _validatedZipEntryName(String rawName) {
    if (rawName.isEmpty || rawName.contains('\u0000')) {
      throw const FormatException('zip_entry_name');
    }
    final normalized = rawName.replaceAll('\\', '/');
    if (normalized.startsWith('/') ||
        normalized.startsWith('//') ||
        RegExp(r'^[A-Za-z]:($|/)').hasMatch(normalized)) {
      throw FormatException('absolute_zip_entry:$rawName');
    }
    final parts = normalized.split('/');
    if (parts.isNotEmpty && parts.last.isEmpty) {
      parts.removeLast();
    }
    if (parts.isEmpty ||
        parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      throw FormatException('invalid_zip_entry:$rawName');
    }
    return parts.join('/');
  }

  static void _validateZipPathPrefixes(
    Iterable<String> allEntries,
    Iterable<String> fileEntries,
  ) {
    final files = fileEntries.map((name) => name.toLowerCase()).toSet();
    for (final entry in allEntries) {
      final parts = entry.toLowerCase().split('/');
      for (var i = 1; i < parts.length; i++) {
        if (files.contains(parts.take(i).join('/'))) {
          throw FormatException('zip_path_prefix:$entry');
        }
      }
    }
  }

  Future<void> backupToWebDav(
    WebDavConfig cfg, {
    String? password,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) async {
    final file = await prepareBackupFile(
      cfg,
      password: password,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    try {
      await _ensureCollection(cfg, cancelToken: cancelToken);
      if (cancelToken?.isCancelled == true) {
        throw const BackupCancelledException();
      }
      final finalName = p.basename(file.path);
      final name = '$finalName.partial';
      final target = _fileUri(cfg, name);
      await BackupPartials(businessPreferences).publish(
        scope: _webDavScope(cfg),
        name: name,
        removePartial: () => _deletePartial(cfg, target),
        write: () async {
          final fileLen = await file.length();
          // Use a streamed request so we don't load the entire file into RAM.
          final req = http.StreamedRequest('PUT', target);
          req.headers.addAll({
            'content-type': password == null
                ? 'application/zip'
                : 'application/octet-stream',
            'content-length': fileLen.toString(),
            ..._authHeaders(cfg),
            ..._extraHeaders(cfg),
          });
          // Pipe the file stream into the request body. addStream honors the
          // sink's pause signal, so a slow network throttles disk reads instead of
          // buffering the whole zip in RAM (which OOM-killed large mobile uploads).
          unawaited(
            req.sink
                .addStream(
                  _watchedByteStream(
                    file.openRead(),
                    phase: BackupPhase.uploading,
                    total: fileLen,
                    onProgress: onProgress,
                    cancelToken: cancelToken,
                  ),
                )
                .then(
                  (_) => req.sink.close(),
                  onError: (Object error) {
                    req.sink.addError(error);
                    req.sink.close();
                  },
                ),
          );
          final client = http.Client();
          StreamSubscription<void>? cancelSub;
          try {
            cancelSub = cancelToken?.whenCancelled.asStream().listen((_) {
              client.close();
            });
            final res = await client.send(req).then(http.Response.fromStream);
            if (cancelToken?.isCancelled == true) {
              throw const BackupCancelledException();
            }
            if (res.statusCode < 200 || res.statusCode >= 300) {
              throw Exception('Upload failed: ${res.statusCode}');
            }
            cancelToken?.throwIfCancelled();
            cancelToken?.setCancellable(false);
            onProgress?.call(
              const BackupProgress(
                phase: BackupPhase.finalizing,
                processed: 0,
                cancellable: false,
              ),
            );
            final move = http.Request('MOVE', target)..followRedirects = false;
            move.headers.addAll({
              ..._authHeaders(cfg),
              ..._extraHeaders(cfg),
              'Destination': _fileUri(cfg, finalName).toString(),
              'Overwrite': 'T',
            });
            final result = await client
                .send(move)
                .then(http.Response.fromStream);
            if (!const {200, 201, 204}.contains(result.statusCode)) {
              throw Exception('WebDAV MOVE failed: ${result.statusCode}');
            }
          } catch (error) {
            cancelToken?.throwIfCancelled();
            rethrow;
          } finally {
            await cancelSub?.cancel();
            client.close();
          }
        },
      );
    } finally {
      await cleanupTemporaryBackupFile(file);
    }
  }

  Future<List<BackupFileItem>> listBackupFiles(
    WebDavConfig cfg, {
    bool partialsOnly = false,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) async {
    onProgress?.call(
      const BackupProgress(
        phase: BackupPhase.listingRemote,
        processed: 0,
        cancellable: true,
      ),
    );
    await _ensureCollection(cfg, cancelToken: cancelToken);
    if (cancelToken?.isCancelled == true) {
      throw const BackupCancelledException();
    }
    final uri = _collectionUri(cfg);
    final req = http.Request('PROPFIND', uri);
    req.headers.addAll({
      'Depth': '1',
      'Content-Type': 'application/xml; charset=utf-8',
      ..._authHeaders(cfg),
      ..._extraHeaders(cfg),
    });
    req.body =
        '<?xml version="1.0" encoding="utf-8" ?>\n'
        '<d:propfind xmlns:d="DAV:">\n'
        '  <d:prop>\n'
        '    <d:displayname/>\n'
        '    <d:getcontentlength/>\n'
        '    <d:getlastmodified/>\n'
        '  </d:prop>\n'
        '</d:propfind>';
    final client = http.Client();
    StreamSubscription<void>? cancelSub;
    final http.Response res;
    try {
      cancelSub = cancelToken?.whenCancelled.asStream().listen((_) {
        client.close();
      });
      if (cancelToken?.isCancelled == true) {
        throw const BackupCancelledException();
      }
      res = await client.send(req).then(http.Response.fromStream);
    } catch (error) {
      if (error is BackupCancelledException ||
          cancelToken?.isCancelled == true) {
        throw const BackupCancelledException();
      }
      rethrow;
    } finally {
      await cancelSub?.cancel();
      client.close();
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('PROPFIND failed: ${res.statusCode}');
    }
    final doc = XmlDocument.parse(res.body);
    final items = <BackupFileItem>[];
    final baseStr = uri.toString();
    for (final resp in doc.findAllElements('response', namespace: '*')) {
      final href = resp.getElement('href', namespace: '*')?.innerText ?? '';
      if (href.isEmpty) continue;
      // Skip the collection itself
      final abs = Uri.parse(href).isAbsolute
          ? Uri.parse(href).toString()
          : uri.resolve(href).toString();
      if (abs == baseStr) continue;
      final disp = resp
          .findAllElements('displayname', namespace: '*')
          .map((e) => e.innerText)
          .toList();
      final sizeStr = resp
          .findAllElements('getcontentlength', namespace: '*')
          .map((e) => e.innerText)
          .cast<String>()
          .toList();
      final mtimeStr = resp
          .findAllElements('getlastmodified', namespace: '*')
          .map((e) => e.innerText)
          .cast<String>()
          .toList();
      final size = (sizeStr.isNotEmpty) ? int.tryParse(sizeStr.first) ?? 0 : 0;
      DateTime? mtime;
      if (mtimeStr.isNotEmpty) {
        try {
          mtime =
              DateTime.tryParse(mtimeStr.first) ??
              HttpDate.parse(mtimeStr.first);
        } catch (_) {}
      }
      final name = (disp.isNotEmpty && disp.first.trim().isNotEmpty)
          ? disp.first.trim()
          : Uri.parse(href).pathSegments.last;

      final fullHref = Uri.parse(abs);
      if (fullHref.pathSegments.isEmpty || fullHref.path.endsWith('/')) {
        continue;
      }
      final basename = fullHref.pathSegments.last;
      if (partialsOnly) {
        if (!BackupPartials.isRemoteName(basename) ||
            fullHref != _fileUri(cfg, basename)) {
          continue;
        }
      } else if (basename.toLowerCase().endsWith('.partial') ||
          name.toLowerCase().endsWith('.partial')) {
        continue;
      }

      // If mtime is null, try to extract from filename (format: kelivo_backup_2025-01-19T12-34-56.123456.zip)
      if (!partialsOnly && mtime == null) {
        final match = RegExp(
          r'kelivo_backup_(\d{4}-\d{2}-\d{2}T\d{2}-\d{2}-\d{2}\.\d+)\.(?:zip|kbackup)',
        ).firstMatch(name);
        if (match != null) {
          try {
            // Replace hyphens in time part back to colons
            final timestamp = match
                .group(1)!
                .replaceAll(
                  RegExp(r'T(\d{2})-(\d{2})-(\d{2})'),
                  'T\$1:\$2:\$3',
                );
            mtime = DateTime.parse(timestamp);
          } catch (_) {}
        }
      }

      // Skip directories
      if (abs.endsWith('/')) continue;
      items.add(
        BackupFileItem(
          href: fullHref,
          displayName: name,
          size: size,
          lastModified: mtime,
        ),
      );
    }
    items.sort(
      (a, b) => (b.lastModified ?? DateTime(0)).compareTo(
        a.lastModified ?? DateTime(0),
      ),
    );
    return items;
  }

  /// Whether this build may read an archive of the manifest's format version.
  ///
  /// Reads the original SQLite archive and the current scoped format, plus a
  /// newer archive that vouches for us through [backupMinimumReadableFormatKey].
  /// An undeclared newer archive is
  /// refused -- unlike the database axis there are no undeclared newer
  /// archives in the wild to serve, since every build that can write a newer
  /// format also writes the declaration, so refusing costs nothing and keeps
  /// the strict default.
  static bool _acceptsArchiveFormat(Map<String, dynamic> manifest) {
    final formatVersion = manifest['formatVersion'];
    if (formatVersion is! int) return false;
    if (formatVersion == 2 || formatVersion == _backupFormatVersion) {
      return true;
    }
    // Formats predating the SQLite archive are unsupported.
    if (formatVersion < _backupFormatVersion) return false;
    final declared = manifest[backupMinimumReadableFormatKey];
    return declared is int && declared >= 1 && declared <= _backupFormatVersion;
  }

  /// Whether the manifest was written by a build newer than this one, on
  /// either axis: a newer archive format, or a newer database schema.
  ///
  /// Gates what unrecognised content is tolerated. Both axes matter and they
  /// move independently -- a newer build can add an ignorable directory
  /// without touching the schema, and a settings-only backup has no schema at
  /// all -- so keying tolerance to the database alone would reject official
  /// backups this build could otherwise read.
  ///
  /// A newer format version reaching here has already passed
  /// [_acceptsArchiveFormat], so it is one that vouched for us.
  static bool _declaresNewerBuild(Map<String, dynamic> manifest) {
    final formatVersion = manifest['formatVersion'];
    if (formatVersion is int && formatVersion > _backupFormatVersion) {
      return true;
    }
    final database = manifest['database'];
    if (database is! Map) return false;
    final schemaVersion = database['schemaVersion'];
    return schemaVersion is int &&
        schemaVersion > AppDatabase.currentSchemaVersion;
  }

  /// Manifest keys this build understands. Anything else is dropped from a
  /// backup that declares a newer schema, and rejected in any other backup.
  static const _knownManifestKeys = <String>{
    'format',
    'formatVersion',
    'payloadKind',
    'createdAtUtc',
    'appVersion',
    'includeChats',
    'includeFiles',
    'secretsIncluded',
    'businessEntityRowIds',
    'scope',
    'skippedEntries',
    'database',
    'entries',
  };

  static const _knownManifestDatabaseKeys = <String>{
    'entry',
    'schemaVersion',
    SchemaMigrations.minimumReadableManifestKey,
    'conversationCount',
    'messageCount',
  };

  /// Reduces a newer build's manifest to the fields this one knows.
  ///
  /// Every validator downstream is single-version by design, and
  /// RestoreBundleStaging checks the root key set exactly, so an unrecognised
  /// field would fail the restore long after the user consented to it.
  /// Trimming here keeps that strictness intact instead of loosening it in
  /// each validator. A same-or-older backup is left alone, so an unexpected
  /// field there still fails.
  static void _stripUnknownManifestKeys(Map<String, dynamic> manifest) {
    if (!_declaresNewerBuild(manifest)) return;
    manifest.removeWhere((key, _) => !_knownManifestKeys.contains(key));
    final database = manifest['database'];
    if (database is Map) {
      database.removeWhere(
        (key, _) => !_knownManifestDatabaseKeys.contains(key),
      );
    }
    // Everything the newer format added has now been removed, so what is left
    // really is an archive in this build's format. Saying otherwise would
    // strand the staged candidate at RestoreBundleStaging's exact-match check.
    manifest['formatVersion'] = _backupFormatVersion;
  }

  /// Resolves [prompt] against [file] and returns the effective value for
  /// `allowUnverifiedForwardCompatible`.
  ///
  /// A refusal is reported as a cancellation: the prompt owns the explanation,
  /// so there is nothing left for the restore to say.
  static Future<bool> _askForwardCompatibility(
    File file, {
    required ForwardCompatibilityPrompt? prompt,
    required bool allowUnverifiedForwardCompatible,
  }) async {
    if (prompt == null || allowUnverifiedForwardCompatible) {
      return allowUnverifiedForwardCompatible;
    }
    final compatibility = await inspectBackupCompatibility(file);
    // No manifest or no SQLite payload: nothing to ask about, and the restore
    // itself will report any real problem.
    if (compatibility == null) return allowUnverifiedForwardCompatible;
    switch (await prompt(compatibility)) {
      case ForwardCompatibilityAnswer.refuse:
        throw const BackupCancelledException();
      case ForwardCompatibilityAnswer.proceedUnverified:
        return true;
      case ForwardCompatibilityAnswer.proceed:
        return allowUnverifiedForwardCompatible;
    }
  }

  Future<void> restoreFromWebDav(
    WebDavConfig cfg,
    BackupFileItem item, {
    RestoreMode mode = RestoreMode.overwrite,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
    bool allowUnverifiedForwardCompatible = false,
    ForwardCompatibilityPrompt? onForwardCompatibility,
    BackupPasswordPrompt? onPassword,
  }) async {
    // Stream the download to a file instead of buffering in memory.
    final client = http.Client();
    File? file;
    StreamSubscription<void>? cancelSub;
    try {
      cancelSub = cancelToken?.whenCancelled.asStream().listen((_) {
        client.close();
      });
      if (cancelToken?.isCancelled == true) {
        throw const BackupCancelledException();
      }
      final req = http.Request('GET', item.href);
      req.headers.addAll({..._authHeaders(cfg), ..._extraHeaders(cfg)});
      final streamed = await client.send(req);
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        // Drain the response body to allow the client to close cleanly.
        await streamed.stream.drain<void>();
        throw Exception('Download failed: ${streamed.statusCode}');
      }
      file = await BackupStaging.createDownload();
      final knownLength = item.size > 0 ? item.size : streamed.contentLength;
      final sink = file.openWrite();
      try {
        await _watchedByteStream(
          streamed.stream,
          phase: BackupPhase.downloading,
          total: (knownLength != null && knownLength > 0) ? knownLength : null,
          onProgress: onProgress,
          cancelToken: cancelToken,
        ).pipe(sink);
      } catch (error) {
        await _deleteFileQuietly(file);
        unregisterLiveTempPath(file.path);
        file = null;
        if (error is BackupCancelledException ||
            cancelToken?.isCancelled == true) {
          throw const BackupCancelledException();
        }
        rethrow;
      }
      await restoreFromLocalFile(
        file,
        cfg,
        mode: mode,
        onProgress: onProgress,
        cancelToken: cancelToken,
        allowUnverifiedForwardCompatible: allowUnverifiedForwardCompatible,
        onForwardCompatibility: onForwardCompatibility,
        onPassword: onPassword,
        requireEncrypted: item.href.path.toLowerCase().endsWith('.kbackup'),
      );
    } catch (error) {
      if (error is BackupCancelledException ||
          cancelToken?.isCancelled == true) {
        throw const BackupCancelledException();
      }
      rethrow;
    } finally {
      await cancelSub?.cancel();
      client.close();
      if (file != null) unregisterLiveTempPath(file.path);
      await _deleteFileQuietly(file);
    }
  }

  Future<void> deleteWebDavBackupFile(
    WebDavConfig cfg,
    BackupFileItem item,
  ) async {
    final req = http.Request('DELETE', item.href);
    req.headers.addAll({..._authHeaders(cfg), ..._extraHeaders(cfg)});
    final client = http.Client();
    try {
      final res = await client.send(req).then(http.Response.fromStream);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Delete failed: ${res.statusCode}');
      }
    } finally {
      client.close();
    }
  }

  Future<File> exportToFile(
    WebDavConfig cfg, {
    String? password,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) => prepareBackupFile(
    cfg,
    password: password,
    onProgress: onProgress,
    cancelToken: cancelToken,
  );

  @visibleForTesting
  static void verifyPackedBackupSync({
    required String zipPath,
    required Map<String, ({int bytes, String sha256})> expectedEntries,
  }) {
    _verifyPackedBackupSync(zipPath: zipPath, expectedEntries: expectedEntries);
  }

  @visibleForTesting
  static List<String> debugPackAssetFiles({
    required File destination,
    required Directory source,
    required List<File> files,
  }) {
    final skipped = <String>[];
    final writer = _StreamingZipWriter(destination.path);
    try {
      _addDirectoryToZip(
        writer,
        source.path,
        'upload',
        {},
        {},
        files: files,
        fileSizes: {for (final file in files) file.path: file.lengthSync()},
        onUnreadable: skipped.add,
      );
      writer.closeSync();
      return skipped;
    } finally {
      writer.closeIfNeededSync();
    }
  }

  @visibleForTesting
  static ({String digest, List<int> sliceSizes}) debugHashBackReference({
    required List<int> prefix,
    required int distance,
    required int count,
  }) {
    final sliceSizes = <int>[];
    final stream = _NullDigestOutputStream(onBytes: sliceSizes.add);
    stream.writeBytes(prefix);
    sliceSizes.clear();
    stream.writeBackReference(distance, count);
    return (digest: stream.closeAndDigest(), sliceSizes: sliceSizes);
  }

  Future<void> restoreFromLocalFile(
    File file,
    WebDavConfig cfg, {
    RestoreMode mode = RestoreMode.overwrite,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
    bool allowUnverifiedForwardCompatible = false,
    ForwardCompatibilityPrompt? onForwardCompatibility,
    BackupPasswordPrompt? onPassword,
    bool requireEncrypted = false,
  }) async {
    if (!await file.exists()) throw Exception('备份文件不存在');
    Directory? decryptedDirectory;
    Object? failure;
    try {
      var readable = file;
      final encrypted = await BackupEncryption.isEncrypted(file);
      if (!encrypted &&
          (requireEncrypted ||
              p.extension(file.path).toLowerCase() == '.kbackup')) {
        throw const FormatException('backup_encryption_header');
      }
      if (encrypted) {
        if (onPassword == null) {
          throw const FormatException('backup_password_required');
        }
        await BackupStaging.sweep();
        decryptedDirectory = await BackupStaging.createDirectory(
          'kelivo_decrypted_${const Uuid().v4()}',
        );
        readable = File(p.join(decryptedDirectory.path, 'backup.zip'));
        var retry = false;
        while (true) {
          if (cancelToken?.isCancelled == true) {
            throw const BackupCancelledException();
          }
          final password = await onPassword(retry: retry);
          if (password == null || cancelToken?.isCancelled == true) {
            throw const BackupCancelledException();
          }
          if (password.isEmpty) {
            retry = true;
            continue;
          }
          try {
            await BackupEncryption.decryptFile(
              source: file,
              destination: readable,
              password: password,
              onProgress: onProgress,
              cancelToken: cancelToken,
            );
            break;
          } on BackupDecryptionException {
            retry = true;
          }
        }
      }
      // Both compatibility checks and restore see only authenticated plaintext.
      final allowUnverified = await _askForwardCompatibility(
        readable,
        prompt: onForwardCompatibility,
        allowUnverifiedForwardCompatible: allowUnverifiedForwardCompatible,
      );
      await _restoreFromBackupFile(
        readable,
        cfg,
        mode: mode,
        onProgress: onProgress,
        cancelToken: cancelToken,
        allowUnverifiedForwardCompatible: allowUnverified,
      );
    } catch (error) {
      failure = error;
      rethrow;
    } finally {
      if (decryptedDirectory != null) {
        await deleteTempDirectoryWhenIsolateSafe(
          decryptedDirectory,
          error: failure,
        );
      }
    }
  }

  // ===== Internal helpers =====
  static Stream<List<int>> _watchedByteStream(
    Stream<List<int>> source, {
    required BackupPhase phase,
    required int? total,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) async* {
    var processed = 0;
    onProgress?.call(
      BackupProgress(
        phase: phase,
        processed: 0,
        total: total,
        unit: total == null
            ? BackupProgressUnit.none
            : BackupProgressUnit.bytes,
        cancellable: true,
      ),
    );
    await for (final chunk in source) {
      if (cancelToken?.isCancelled == true) {
        throw const BackupCancelledException();
      }
      processed += chunk.length;
      onProgress?.call(
        BackupProgress(
          phase: phase,
          processed: processed,
          total: total,
          unit: BackupProgressUnit.bytes,
          cancellable: true,
        ),
      );
      yield chunk;
    }
  }

  String _webDavScope(WebDavConfig cfg) => BackupPartials.scope([
    'webdav',
    _collectionUri(cfg).toString(),
    cfg.username,
  ]);

  Future<void> cleanWebDavPartials(WebDavConfig cfg) =>
      BackupPartials(businessPreferences).sweep(
        scope: _webDavScope(cfg),
        owns: BackupPartials.isRemoteName,
        remove: (name) => _deletePartial(cfg, _fileUri(cfg, name)),
        list: () async {
          final items = await listBackupFiles(cfg, partialsOnly: true);
          return {
            for (final item in items)
              item.href.pathSegments.last: item.lastModified,
          };
        },
      );

  Future<void> _deletePartial(WebDavConfig cfg, Uri target) async {
    final client = http.Client();
    try {
      final req = http.Request('DELETE', target)..followRedirects = false;
      req.headers.addAll({..._authHeaders(cfg), ..._extraHeaders(cfg)});
      final response = await client.send(req).then(http.Response.fromStream);
      if (response.statusCode != 404 &&
          (response.statusCode < 200 || response.statusCode >= 300)) {
        throw Exception('WebDAV DELETE failed: ${response.statusCode}');
      }
    } finally {
      client.close();
    }
  }

  static Future<File> _writeTempText(
    Directory directory,
    String name,
    String content,
  ) async {
    final f = File(p.join(directory.path, name));
    await f.writeAsString(content);
    return f;
  }

  static String _buildBackupManifestJson({
    required Map<String, _BackupEntryMetadata> entries,
    required ChatDatabaseSnapshotInfo? snapshotInfo,
    required bool includeChats,
    required bool includeFiles,
    required String appVersion,
    required Map<String, List<String>> businessEntityRowIds,
    required BackupScope scope,
    required List<String> skippedEntries,
  }) {
    return jsonEncode({
      'format': _backupFormat,
      'formatVersion': _backupFormatVersion,
      backupMinimumReadableFormatKey: _minimumReadableFormatVersion,
      'payloadKind': includeChats ? 'sqlite' : 'settings-only',
      'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
      'appVersion': appVersion,
      'includeChats': includeChats,
      'includeFiles': includeFiles,
      'secretsIncluded': true,
      'businessEntityRowIds': businessEntityRowIds,
      'scope': scope.toJson(),
      if (skippedEntries.isNotEmpty) 'skippedEntries': skippedEntries,
      if (snapshotInfo != null)
        'database': {
          'entry': _databaseEntryName,
          'schemaVersion': snapshotInfo.schemaVersion,
          // Lets an older build decide whether it may restore this backup by
          // dropping what it does not know, instead of refusing outright.
          SchemaMigrations.minimumReadableManifestKey:
              scope.includes(BackupCategory.creations) &&
                  !scope.includes(BackupCategory.chats)
              ? 6 // The first reader that distinguishes creation-only SQLite payloads.
              : SchemaMigrations.minimumReadableSchemaVersion,
          'conversationCount': snapshotInfo.conversationCount,
          'messageCount': snapshotInfo.messageCount,
        },
      'entries': entries.map(
        (name, metadata) => MapEntry(name, {
          'bytes': metadata.bytes,
          'sha256': metadata.sha256,
        }),
      ),
    });
  }

  static Future<_VersionedBackupInfo> _preflightVersionedBackupInIsolate(
    BackupIsolateContext ctx,
    _BackupPreflightArgs args,
  ) => _preflightVersionedBackup(
    manifestPath: args.manifestPath,
    extractDirPath: args.extractDirPath,
    allowUnverifiedForwardCompatible: args.allowUnverifiedForwardCompatible,
    ctx: ctx,
  );

  static Future<_VersionedBackupInfo> _preflightVersionedBackup({
    required String manifestPath,
    required String extractDirPath,
    bool allowUnverifiedForwardCompatible = false,
    BackupIsolateContext? ctx,
    Map<String, _BackupEntryMetadata>? extractedEntries,
  }) async {
    final allowEditedBackup = extractedEntries != null;
    final manifestFile = File(manifestPath);
    if (!manifestFile.existsSync() ||
        manifestFile.lengthSync() > BackupArchiveLimits.manifestBytes) {
      throw const FormatException('manifest.json');
    }
    final decoded = jsonDecode(manifestFile.readAsStringSync());
    if (decoded is! Map) {
      throw const FormatException('manifest.json');
    }
    final manifest = decoded.cast<String, dynamic>();
    if (manifest['format'] != _backupFormat ||
        !_acceptsArchiveFormat(manifest)) {
      final version = manifest['formatVersion'];
      if (manifest['format'] == _backupFormat &&
          version is int &&
          version > _backupFormatVersion) {
        throw const BackupArchiveTooNew();
      }
      throw const FormatException('manifest_version');
    }
    final payloadKind = manifest['payloadKind'];
    final includeChats = manifest['includeChats'];
    final includeFiles = manifest['includeFiles'];
    if (payloadKind is! String ||
        includeChats is! bool ||
        includeFiles is! bool ||
        manifest['appVersion'] is! String ||
        manifest['createdAtUtc'] is! String ||
        manifest['secretsIncluded'] != true) {
      throw const FormatException('manifest_fields');
    }
    final businessEntityRowIds = _parseBusinessEntityRowIds(manifest);
    if (manifest['formatVersion'] == _backupFormatVersion) {
      final declaredScope = manifest['scope'];
      if (declaredScope is! Map ||
          BackupCategory.values.any(
            (category) =>
                declaredScope[category.name] is! bool &&
                (category != BackupCategory.creations ||
                    declaredScope.containsKey(category.name)),
          )) {
        throw const FormatException('manifest_scope');
      }
    }
    final declaration = manifest['scope'];
    final scope =
        (manifest.containsKey('scope')
                ? BackupScope.fromJson(declaration)
                : const BackupScope(
                    excluded: {BackupCategory.environmentVariables},
                  ))
            .withCategory(
              BackupCategory.creations,
              declaration is Map && declaration['creations'] == true,
            );

    // A user may edit the database or add/remove attachments before repacking.
    // ZIP extraction verifies the repacked bytes. Rebuild the manifest from
    // those files instead of treating the original export's inventory as truth.
    // The new hashes still bind the payload throughout staging and cutover.
    final files = <String, File>{};
    ctx?.reportProgress(
      const BackupProgress(
        phase: BackupPhase.scanning,
        processed: 0,
        unit: BackupProgressUnit.items,
      ),
    );
    await for (final entity in Directory(
      extractDirPath,
    ).list(recursive: true, followLinks: false)) {
      ctx?.throwIfCancelled();
      if (entity is! File) continue;
      final name = p
          .relative(entity.path, from: extractDirPath)
          .split(p.separator)
          .join('/');
      if (name == _manifestEntryName) continue;
      // Finder adds these metadata files when recompressing an edited backup.
      if (allowEditedBackup &&
          (name.startsWith('__MACOSX/') ||
              p.posix.basename(name) == '.DS_Store')) {
        entity.deleteSync();
        continue;
      }
      files[name] = entity;
      ctx?.reportProgress(
        BackupProgress(
          phase: BackupPhase.scanning,
          processed: files.length,
          unit: BackupProgressUnit.items,
        ),
      );
    }
    if (!files.containsKey('settings.json')) {
      throw const FormatException('settings.json');
    }
    final originalEntries = manifest['entries'];
    // Internal recovery snapshots must still match the retained export. Only
    // ordinary user imports can adopt a manually edited file inventory.
    if (!allowEditedBackup &&
        (originalEntries is! Map ||
            originalEntries.length != files.length ||
            !files.keys.toSet().containsAll(originalEntries.keys))) {
      throw const FormatException('manifest_entries');
    }
    // Entries this build has no use for. Tolerated only when the backup comes
    // from a NEWER build, where they are the archive-level counterpart of the
    // unknown tables and columns the database normalizer drops; from a same-or
    // older build they mean the archive is malformed. The verdict below still
    // decides whether the backup may be restored at all -- this only decides
    // whether an unrecognised entry is fatal on its own.
    final unknownEntryNames = <String>[];
    for (final name in files.keys) {
      final isFileEntry = _assetRootNames.any(
        (root) => name.startsWith('$root/'),
      );
      final knownEntry =
          name == 'settings.json' || name == _databaseEntryName || isFileEntry;
      if (!knownEntry) {
        unknownEntryNames.add(name);
        continue;
      }
      if (!includeFiles && isFileEntry) {
        throw FormatException('manifest_files:$name');
      }
    }
    if (unknownEntryNames.isNotEmpty) {
      if (!_declaresNewerBuild(manifest)) {
        throw FormatException(
          'manifest_entry_scope:${unknownEntryNames.first}',
        );
      }
      for (final name in unknownEntryNames) {
        // Removed from disk too, so nothing downstream can pick them up: the
        // rewritten manifest below no longer mentions them, and a staged
        // candidate must contain only what its manifest declares.
        files.remove(name)!.deleteSync();
      }
    }
    // Same idea one level up: a newer build may describe itself with manifest
    // fields this one has never heard of.
    _stripUnknownManifestKeys(manifest);

    final entries = <String, _BackupEntryMetadata>{};
    final toHash = <String, File>{};
    for (final entry in files.entries) {
      ctx?.throwIfCancelled();
      if (extractedEntries != null && entry.key == _databaseEntryName) continue;
      final known = extractedEntries?[entry.key];
      if (known != null) {
        entries[entry.key] = known;
      } else {
        // Directory enumeration uses the target filesystem's spelling, which
        // can differ from the ZIP on a case- or normalization-insensitive disk.
        toHash[entry.key] = entry.value;
      }
    }
    if (toHash.isNotEmpty) {
      final validateTotal = toHash.values.fold<int>(
        0,
        (sum, file) => sum + file.lengthSync(),
      );
      final meter = BackupByteProgress(
        onProgress: ctx?.reportProgress,
        checkCancelled: ctx?.throwIfCancelled,
        phase: BackupPhase.validating,
        total: validateTotal,
      );
      meter.report();
      for (final entry in toHash.entries) {
        ctx?.throwIfCancelled();
        final actual = digestBackupFile(
          entry.value,
          checkCancelled: ctx?.throwIfCancelled,
          onBytes: (n) => meter.add(n, detail: entry.key),
        );
        entries[entry.key] = actual;
        if (allowEditedBackup) continue;
        final original = (originalEntries as Map)[entry.key];
        if (original is! Map) {
          throw FormatException('manifest_entry_metadata:${entry.key}');
        }
        if (original['bytes'] != actual.bytes) {
          throw FormatException('manifest_entry_size:${entry.key}');
        }
        if (original['sha256'] != actual.sha256) {
          throw FormatException('manifest_entry_hash:${entry.key}');
        }
      }
    }

    ChatDatabaseSnapshotInfo? validatedDatabase;
    final rawDatabase = manifest['database'];
    if (payloadKind == 'sqlite') {
      ctx?.reportProgress(
        const BackupProgress(
          phase: BackupPhase.checkingDatabase,
          processed: 0,
          cancellable: true,
        ),
      );
      if (!includeChats ||
          !files.containsKey(_databaseEntryName) ||
          rawDatabase is! Map) {
        throw const FormatException('manifest_database');
      }
      final database = rawDatabase.cast<String, dynamic>();
      final schemaVersion = database['schemaVersion'];
      final declaredMinimumReadable =
          database[SchemaMigrations.minimumReadableManifestKey];
      if (database['entry'] != _databaseEntryName ||
          schemaVersion is! int ||
          schemaVersion < 1 ||
          (declaredMinimumReadable != null &&
              (declaredMinimumReadable is! int ||
                  declaredMinimumReadable < 1 ||
                  declaredMinimumReadable > schemaVersion))) {
        throw const FormatException('manifest_database');
      }
      final verdict = SchemaMigrations.classifyBackup(
        schemaVersion: schemaVersion,
        declaredMinimumReadable: declaredMinimumReadable as int?,
      );
      switch (verdict) {
        case BackupSchemaVerdict.unreadable:
          throw const FormatException('manifest_database_schema_too_new');
        case BackupSchemaVerdict.forwardUndeclared:
          // The caller must have obtained the user's informed consent; without
          // it there is no way to know this backup is safe to read.
          if (!allowUnverifiedForwardCompatible) {
            throw const FormatException('manifest_database_schema_too_new');
          }
        case BackupSchemaVerdict.current:
        case BackupSchemaVerdict.needsUpgrade:
        case BackupSchemaVerdict.forwardCompatible:
          break;
      }
      final databaseFile = File(
        p.joinAll([extractDirPath, ..._databaseEntryName.split('/')]),
      );
      final databaseInfo =
          await ChatDatabaseRepository.prepareSnapshotForRestore(
            databaseFile,
            allowForwardCompatible:
                verdict == BackupSchemaVerdict.forwardCompatible ||
                verdict == BackupSchemaVerdict.forwardUndeclared,
          );
      validatedDatabase = databaseInfo;
      if (!allowEditedBackup &&
          (database['conversationCount'] != databaseInfo.conversationCount ||
              database['messageCount'] != databaseInfo.messageCount)) {
        throw const FormatException('manifest_database_metadata');
      }
      // Record counts can change during manual cleanup. Freeze the validated
      // database's actual counts for the subsequent staging checks.
      database['conversationCount'] = databaseInfo.conversationCount;
      database['messageCount'] = databaseInfo.messageCount;
      final dbBytes = databaseFile.lengthSync();
      final dbMeter = BackupByteProgress(
        onProgress: ctx?.reportProgress,
        checkCancelled: ctx?.throwIfCancelled,
        phase: BackupPhase.validating,
        total: dbBytes,
      )..report();
      entries[_databaseEntryName] = (
        bytes: dbBytes,
        sha256: digestBackupFile(
          databaseFile,
          checkCancelled: ctx?.throwIfCancelled,
          onBytes: dbMeter.add,
        ).sha256,
      );
    } else if (payloadKind == 'settings-only') {
      if (includeChats ||
          files.containsKey(_databaseEntryName) ||
          rawDatabase != null) {
        throw const FormatException('manifest_database');
      }
    } else {
      throw const FormatException('manifest_payload_kind');
    }

    final sortedEntryNames = entries.keys.toList()..sort();
    manifest['entries'] = {
      for (final name in sortedEntryNames)
        name: {'bytes': entries[name]!.bytes, 'sha256': entries[name]!.sha256},
    };
    final normalizedManifestBytes = utf8.encode(jsonEncode(manifest));
    if (normalizedManifestBytes.length > BackupArchiveLimits.manifestBytes) {
      throw const FormatException('manifest_size');
    }
    final normalizedManifestSha256 = sha256
        .convert(normalizedManifestBytes)
        .toString();
    manifestFile.writeAsBytesSync(normalizedManifestBytes, flush: true);

    ctx?.reportProgress(
      const BackupProgress(
        phase: BackupPhase.finalizing,
        processed: 0,
        cancellable: true,
      ),
    );

    return (
      includeChats: includeChats,
      includeFiles: includeFiles,
      secretsIncluded: true,
      scope: scope,
      businessEntityRowIds: businessEntityRowIds,
      normalizedManifestSha256: normalizedManifestSha256,
      databaseInfo: validatedDatabase,
    );
  }

  static Map<String, Object?>? _parseBusinessEntityRowIds(
    Map<String, dynamic> manifest,
  ) {
    if (!manifest.containsKey('businessEntityRowIds')) return null;
    final raw = manifest['businessEntityRowIds'];
    if (raw is! Map || raw.keys.any((key) => key is! String)) {
      throw const FormatException('manifest_business_entity_row_ids');
    }
    final result = <String, Object?>{};
    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is! List || value.any((item) => item is! String)) {
        throw const FormatException('manifest_business_entity_row_ids');
      }
      result[entry.key as String] = List<String>.unmodifiable(
        value.cast<String>(),
      );
    }
    return Map<String, Object?>.unmodifiable(result);
  }

  static Map<String, dynamic> _readSettingsJsonInIsolate(
    BackupIsolateContext ctx,
    String path,
  ) {
    ctx.throwIfCancelled();
    ctx.reportProgress(
      const BackupProgress(
        phase: BackupPhase.readingSettings,
        processed: 0,
        cancellable: true,
      ),
    );
    final settings = _readSettingsJsonSync(path);
    ctx.throwIfCancelled();
    return settings;
  }

  static Map<String, dynamic> _readSettingsJsonSync(String path) {
    final file = File(path);
    if (!file.existsSync()) throw const FormatException('settings.json');
    final length = file.lengthSync();
    if (length <= 0 || length > BackupArchiveLimits.settingsBytes) {
      throw const FormatException('settings_size');
    }
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
      throw const FormatException('settings.json');
    }
    return decoded.cast<String, dynamic>();
  }

  Future<void> _restoreCreations(
    Directory payload, {
    required bool includeDatabase,
    required bool overwrite,
    required bool restoreFiles,
    BackupMergeReport? chatMerge,
  }) async {
    final snapshot = includeDatabase
        ? AppDatabase.open(file: File(p.join(payload.path, _databaseEntryName)))
        : null;
    try {
      final incoming = snapshot == null ? null : MediaRepository(snapshot);
      if (await incoming?.hasCreations != true &&
          (!overwrite || !await _hasCreations)) {
        return;
      }
      await chatService.init();
      final live = chatService.chatRepositoryOrNull!.mediaRepository;
      final wanted = restoreFiles
          ? await incoming?.referencedFiles() ?? const <String>{}
          : const <String>{};
      await AttachmentFileLock.synchronized(() async {
        final previous = overwrite && restoreFiles
            ? await live.referencedFiles()
            : const <String>{};
        final content = await AppDirectories.getContentDirectory();
        final relocated = !overwrite && incoming != null
            ? await live.existingPathsForMerge(incoming)
            : <String, String>{};
        final installed = <File>[];
        final nonce = const Uuid().v4();
        try {
          for (final uri in wanted) {
            final parts = _creationPathSegments(uri);
            if (parts == null) continue;
            final source = File(p.joinAll([payload.path, ...parts]));
            if (!await source.exists()) continue;
            final destination = relocated[uri] ?? uri;
            final targetParts = _creationPathSegments(destination);
            if (targetParts == null) {
              throw const FormatException('creation_path');
            }
            var target = File(p.joinAll([content.path, ...targetParts]));
            if (await FileSystemEntity.type(target.path, followLinks: false) !=
                FileSystemEntityType.notFound) {
              if (!overwrite) continue;
              // Keep the old record's file readable until the new SQLite
              // transaction is durable, even if both backups share a batch ID.
              target = File(
                p.join(
                  target.parent.path,
                  'restored-$nonce-${p.basename(target.path)}',
                ),
              );
              relocated[uri] = KelivoFileUri.encodeFromAbsolute(
                target.path,
                root: content.path,
              )!;
            }
            final partial = File('${target.path}.$nonce.part');
            try {
              await _copyRestoredFile(source, partial);
              final output = await partial.open(mode: FileMode.append);
              try {
                await output.flush();
              } finally {
                await output.close();
              }
              installed.add(await partial.rename(target.path));
            } finally {
              await _deleteFileQuietly(partial);
            }
          }
          await live.importFrom(
            incoming,
            overwrite: overwrite,
            restoredPaths: relocated,
            remappedConversations:
                chatMerge?.remappedConversationIds ?? const {},
            mergedMessages: chatMerge?.mergedMessageIds,
          );
        } catch (_) {
          for (final file in installed) {
            await _deleteFileQuietly(file);
          }
          rethrow;
        }
        for (final uri in previous) {
          if (wanted.contains(uri) && !relocated.containsKey(uri)) continue;
          final parts = _creationPathSegments(uri);
          if (parts != null) {
            await _deleteFileQuietly(File(p.joinAll([content.path, ...parts])));
          }
        }
      });
      // Restoring may relocate a published file to avoid replacing a live one.
      // Resolve saved chat links after the media transaction and file lock.
      await chatService.runAssetReferenceMaintenance();
    } finally {
      await snapshot?.close();
    }
  }

  static List<String>? _creationPathSegments(String uri) {
    final parts = KelivoFileUri.decodeToSegments(uri);
    return parts != null && parts.length >= 3 && parts.first == 'generations'
        ? parts
        : null;
  }

  Future<Directory> _liveAssetRoot(String name) async {
    if (!_assetRootNames.contains(name)) {
      throw StateError('unknown_asset_root:$name');
    }
    final appData = await AppDirectories.getContentDirectory();
    return Directory(p.join(appData.path, name));
  }

  Future<void> _copyRestoredFile(File source, File target) async {
    await target.parent.create(recursive: true);
    await source.copy(target.path);
    try {
      await target.setLastModified(await source.lastModified());
    } on FileSystemException {
      // Payload copy is authoritative; timestamps are optional metadata on
      // filesystems that do not support setting them.
    }
  }

  /// Ordinary attachments merge additively so untouched chats keep their files.
  /// Skill and workspace roots can instead be replaced with their selected data.
  Future<void> _restoreAssetDirectories(
    Directory payloadDirectory, {
    required Set<String> assetRoots,
    Set<String> overwriteRoots = const {},
    Map<String, String> remappedConversationIds = const {},
  }) async {
    for (final name in assetRoots) {
      final src = Directory(p.join(payloadDirectory.path, name));
      final dst = await _liveAssetRoot(name);
      // Session cleanup and workspace writers must not see an empty directory
      // between its creation and the arrival of its contents.
      await WorkspaceFileCoordinator.run(dst.path, () async {
        final overwrite = overwriteRoots.contains(name);
        if (overwrite && await dst.exists()) await dst.delete(recursive: true);
        if (!await src.exists()) return;
        await dst.create(recursive: true);
        for (final ent in src.listSync(recursive: true)) {
          if (ent is! File) continue;
          final segments = p.split(p.relative(ent.path, from: src.path));
          if (name == 'sessions' && segments.length > 1) {
            segments[0] = remappedConversationIds[segments[0]] ?? segments[0];
          }
          final target = File(p.joinAll([dst.path, ...segments]));
          if (overwrite || !await target.exists()) {
            await _copyRestoredFile(ent, target);
          }
        }
      });
    }
  }

  static Future<_ParsedChatBackup> _parseLegacyChatsInIsolate(
    BackupIsolateContext ctx,
    _LegacyChatParseArgs args,
  ) async {
    ctx.throwIfCancelled();
    ctx.reportProgress(
      const BackupProgress(
        phase: BackupPhase.importingMessages,
        processed: 0,
        cancellable: true,
      ),
    );
    final parsed = _sanitizeLegacyChatBackup(
      await _parseChatBackup(File(args.chatsPath), ctx: ctx),
    );
    _validateBackupReferences(
      conversations: parsed.conversations,
      messages: parsed.messages,
      toolEvents: parsed.toolEvents,
      geminiThoughtSigs: parsed.geminiThoughtSigs,
    );
    if (args.buildOverwriteCandidate) {
      final candidatePath = p.join(args.stagingPath, 'candidate.sqlite');
      for (final suffix in const ['', '-wal', '-shm', '-journal']) {
        final file = File('$candidatePath$suffix');
        if (file.existsSync()) file.deleteSync();
      }
      try {
        await _buildAndValidateOverwriteChatCandidate(
          candidatePath: candidatePath,
          conversations: parsed.conversations,
          messages: parsed.messages,
          toolEvents: parsed.toolEvents,
          geminiThoughtSigs: parsed.geminiThoughtSigs,
        );
      } finally {
        for (final suffix in const ['', '-wal', '-shm', '-journal']) {
          final file = File('$candidatePath$suffix');
          if (file.existsSync()) file.deleteSync();
        }
      }
    }
    ctx.throwIfCancelled();
    return parsed;
  }

  static Future<_ParsedChatBackup> _parseChatBackup(
    File chatsFile, {
    BackupIsolateContext? ctx,
  }) async {
    ctx?.throwIfCancelled();
    final chats =
        jsonDecode(await chatsFile.readAsString()) as Map<String, dynamic>;
    final version = chats['version'];
    if (version != null && version != 1) {
      throw const FormatException('version');
    }
    if (chats['conversations'] is! List) {
      throw const FormatException('conversations');
    }
    if (chats['messages'] is! List) {
      throw const FormatException('messages');
    }
    final geminiThoughtSigs = <String, String>{};
    final rawGeminiThoughtSigs =
        (chats['geminiThoughtSigs'] as Map?) ?? const <String, dynamic>{};
    for (final entry in rawGeminiThoughtSigs.entries) {
      if (entry.value is! String) {
        throw const FormatException('geminiThoughtSigs');
      }
      geminiThoughtSigs[entry.key.toString()] = entry.value as String;
    }
    final conversations = (chats['conversations'] as List).map((entry) {
      final conversation = Conversation.fromJson(
        (entry as Map).cast<String, dynamic>(),
      );
      return conversation.copyWith(
        extras: ToolPermissionMode.withoutGrant(conversation.extras),
      );
    }).toList();

    // Import boundary for legacy chats.json: promote marker-bearing content
    // into structured parts only when the raw JSON lacks a `parts` list.
    // New exports already carry `parts` (including literal marker-shaped text)
    // and must round-trip without re-promotion.
    var converted = 0;
    var malformed = 0;
    var missingFiles = 0;
    final messages = <ChatMessage>[];
    for (final entry in chats['messages'] as List) {
      ctx?.throwIfCancelled();
      final raw = (entry as Map).cast<String, dynamic>();
      final hasPartsList = raw['parts'] is List;
      var message = ChatMessage.fromJson(raw);
      if (message.isStreaming) {
        message = message.copyWith(isStreaming: false);
      }
      if (!hasPartsList) {
        final decoded = await decodeLegacyContent(
          message.content,
          existingParts: message.parts,
        );
        converted += decoded.converted;
        malformed += decoded.malformed;
        missingFiles += decoded.missingFiles;
        if (decoded.converted > 0) {
          message = message.copyWith(parts: decoded.parts);
        }
      }
      // Import boundary: persist managed local attachments as kelivo-file URIs.
      final normalized = _normalizeAttachmentPartUris(message.parts);
      if (!identical(normalized, message.parts)) {
        message = message.copyWith(parts: normalized);
      }
      messages.add(message);
    }
    if (converted > 0 || malformed > 0 || missingFiles > 0) {
      debugPrint(
        'legacy chats.json decode: converted=$converted '
        'malformed=$malformed missingFiles=$missingFiles',
      );
    }

    return (
      conversations: conversations,
      messages: messages,
      toolEvents: ((chats['toolEvents'] as Map?) ?? const <String, dynamic>{})
          .map(
            (key, value) => MapEntry(
              key.toString(),
              (value as List)
                  .cast<Map>()
                  .map((entry) => entry.cast<String, dynamic>())
                  .toList(),
            ),
          ),
      geminiThoughtSigs: geminiThoughtSigs,
    );
  }

  /// Legacy (1.1.17) backups can carry shapes the old runtime silently
  /// tolerated: dangling or duplicate messageIds references, messages no
  /// conversation references, and messages whose conversationId disagrees
  /// with the conversation referencing them. Restore what 1.1.17 actually
  /// displayed instead of rejecting the archive: each conversation's
  /// messageIds order is authoritative, dangling references are pruned
  /// (SQLite derives order from message_order, so pruning matches the old
  /// runtime), duplicate references keep their first occurrence, and
  /// unreferenced messages were never visible so they are skipped. It also
  /// converts the raw message index and version ordinal used by 1.1.17 into
  /// the logical slot index and concrete message version used by SQLite.
  static _ParsedChatBackup _sanitizeLegacyChatBackup(_ParsedChatBackup parsed) {
    final conversations = <Conversation>[];
    final conversationIds = <String>{};
    var duplicateConversations = 0;
    for (final conversation in parsed.conversations) {
      if (conversationIds.add(conversation.id)) {
        conversations.add(conversation);
      } else {
        duplicateConversations++;
      }
    }

    final messagesById = <String, ChatMessage>{};
    var duplicateMessages = 0;
    for (final message in parsed.messages) {
      if (messagesById.containsKey(message.id)) {
        duplicateMessages++;
      } else {
        messagesById[message.id] = message;
      }
    }

    final sanitizedConversations = <Conversation>[];
    final sanitizedMessages = <ChatMessage>[];
    final referencedMessageIds = <String>{};
    var danglingReferences = 0;
    var duplicateReferences = 0;
    var rehomedMessages = 0;
    var duplicateMcpServerIds = 0;
    var versionConflicts = 0;
    var dirtyFieldRepairs = 0;
    for (final conversation in conversations) {
      final mcpServerIds = <String>[];
      final seenMcpServerIds = <String>{};
      for (final serverId in conversation.mcpServerIds) {
        if (seenMcpServerIds.add(serverId)) {
          mcpServerIds.add(serverId);
        } else {
          duplicateMcpServerIds++;
        }
      }
      final keptMessageIds = <String>[];
      // SQLite enforces unique(conversationId, groupId, version) while the
      // 1.1.17 runtime tolerated duplicate (groupId, version) pairs (and
      // rehoming above can create new ones); reassign versions the same way
      // the Hive migration does so INSERT OR REPLACE cannot swallow rows.
      final seenGroupVersions = <String>{};
      final maxGroupVersions = <String, int>{};
      final legacyGroupIds = <String?>[];
      final versionsBySelectedGroup = <String, List<ChatMessage>>{
        for (final groupId in conversation.versionSelections.keys)
          groupId: <ChatMessage>[],
      };
      final repairedVersionsByMessageId = <String, int>{};
      for (final messageId in conversation.messageIds) {
        var message = messagesById[messageId];
        if (message == null) {
          danglingReferences++;
          continue;
        }
        final groupId = message.groupId ?? message.id;
        versionsBySelectedGroup[groupId]?.add(message);
        final referenceKept = referencedMessageIds.add(messageId);
        legacyGroupIds.add(referenceKept ? groupId : null);
        if (!referenceKept) {
          duplicateReferences++;
          continue;
        }
        keptMessageIds.add(messageId);
        if (message.conversationId != conversation.id) {
          rehomedMessages++;
          message = message.copyWith(conversationId: conversation.id);
        }
        // Field-level repair (empty role, negative tokens/duration,
        // out-of-range version, inverted reasoning timestamps) shares logic
        // with the Hive migration; it must run before the version-conflict
        // repair below because clamping version can introduce collisions
        // that repair resolves.
        final fieldSanitized = sanitizeLegacyMessageFields(message);
        if (!identical(fieldSanitized, message)) {
          dirtyFieldRepairs++;
          message = fieldSanitized;
        }
        final explicitGroupId = message.groupId;
        if (explicitGroupId != null) {
          var version = message.version;
          if (!seenGroupVersions.add('$explicitGroupId $version')) {
            version = (maxGroupVersions[explicitGroupId] ?? version) + 1;
            versionConflicts++;
            message = message.copyWith(version: version);
            repairedVersionsByMessageId[message.id] = version;
            seenGroupVersions.add('$explicitGroupId $version');
          }
          final knownMax = maxGroupVersions[explicitGroupId];
          if (knownMax == null || version > knownMax) {
            maxGroupVersions[explicitGroupId] = version;
          }
        }
        sanitizedMessages.add(message);
      }

      var truncateIndex = conversation.truncateIndex;
      if (truncateIndex >= 0 && truncateIndex <= legacyGroupIds.length) {
        truncateIndex = legacyGroupIds
            .take(truncateIndex)
            .whereType<String>()
            .toSet()
            .length;
      }
      final versionSelections = Map<String, int>.from(
        conversation.versionSelections,
      );
      for (final entry in conversation.versionSelections.entries) {
        final versions = versionsBySelectedGroup[entry.key]!
          ..sort((left, right) => left.version.compareTo(right.version));
        if (versions.isEmpty) continue;
        final ordinal = entry.value;
        final selected = ordinal >= 0 && ordinal < versions.length
            ? versions[ordinal]
            : versions.last;
        versionSelections[entry.key] =
            repairedVersionsByMessageId[selected.id] ?? selected.version;
      }
      // Counter clamping shares logic with the Hive migration so a legacy
      // backup carrying out-of-range values (e.g. negative truncateIndex)
      // cannot trip the conversation_rows CHECK constraints on restore.
      final rebuilt = conversation.copyWith(
        messageIds: keptMessageIds,
        mcpServerIds: mcpServerIds,
        truncateIndex: truncateIndex,
        versionSelections: versionSelections,
      );
      final sanitizedConversation = sanitizeLegacyConversationFields(rebuilt);
      if (!identical(sanitizedConversation, rebuilt)) {
        dirtyFieldRepairs++;
      }
      sanitizedConversations.add(sanitizedConversation);
    }
    final unreferencedMessages =
        messagesById.length - referencedMessageIds.length;

    final toolEvents = <String, List<Map<String, dynamic>>>{};
    var danglingArtifacts = 0;
    for (final entry in parsed.toolEvents.entries) {
      if (referencedMessageIds.contains(entry.key)) {
        toolEvents[entry.key] = entry.value;
      } else {
        danglingArtifacts++;
      }
    }
    final geminiThoughtSigs = <String, String>{};
    for (final entry in parsed.geminiThoughtSigs.entries) {
      if (referencedMessageIds.contains(entry.key)) {
        geminiThoughtSigs[entry.key] = entry.value;
      } else {
        danglingArtifacts++;
      }
    }
    final pruned =
        duplicateConversations +
        duplicateMessages +
        danglingReferences +
        duplicateReferences +
        rehomedMessages +
        duplicateMcpServerIds +
        versionConflicts +
        dirtyFieldRepairs +
        unreferencedMessages +
        danglingArtifacts;
    if (pruned > 0) {
      debugPrint(
        'Legacy backup sanitized: '
        'duplicateConversations=$duplicateConversations '
        'duplicateMessages=$duplicateMessages '
        'danglingReferences=$danglingReferences '
        'duplicateReferences=$duplicateReferences '
        'rehomedMessages=$rehomedMessages '
        'duplicateMcpServerIds=$duplicateMcpServerIds '
        'versionConflicts=$versionConflicts '
        'dirtyFieldRepairs=$dirtyFieldRepairs '
        'unreferencedMessages=$unreferencedMessages '
        'danglingArtifacts=$danglingArtifacts',
      );
    }
    return (
      conversations: sanitizedConversations,
      messages: sanitizedMessages,
      toolEvents: toolEvents,
      geminiThoughtSigs: geminiThoughtSigs,
    );
  }

  static void _validateBackupReferences({
    required List<Conversation> conversations,
    required List<ChatMessage> messages,
    required Map<String, List<Map<String, dynamic>>> toolEvents,
    required Map<String, String> geminiThoughtSigs,
  }) {
    final conversationIds = conversations
        .map((conversation) => conversation.id)
        .toSet();
    if (conversationIds.length != conversations.length) {
      throw StateError('conversation_ids');
    }

    final messagesByConversation = <String, List<String>>{};
    final messageIds = <String>{};
    for (final message in messages) {
      if (!conversationIds.contains(message.conversationId)) {
        throw StateError('message_conversation');
      }
      if (!messageIds.add(message.id)) {
        throw StateError('message_ids');
      }
      (messagesByConversation[message.conversationId] ??= <String>[]).add(
        message.id,
      );
    }
    for (final conversation in conversations) {
      if (conversation.mcpServerIds.toSet().length !=
          conversation.mcpServerIds.length) {
        throw StateError('conversation_mcp_server_ids');
      }
      final actualIds =
          messagesByConversation[conversation.id] ?? const <String>[];
      if (actualIds.length != conversation.messageIds.length) {
        throw StateError('conversation_message_ids');
      }
      for (var i = 0; i < actualIds.length; i++) {
        if (actualIds[i] != conversation.messageIds[i]) {
          throw StateError('conversation_message_order');
        }
      }
    }
    for (final messageId in {...toolEvents.keys, ...geminiThoughtSigs.keys}) {
      if (!messageIds.contains(messageId)) {
        throw StateError('artifact_message');
      }
    }
  }

  static Future<void> _buildAndValidateOverwriteChatCandidate({
    required String candidatePath,
    required List<Conversation> conversations,
    required List<ChatMessage> messages,
    required Map<String, List<Map<String, dynamic>>> toolEvents,
    required Map<String, String> geminiThoughtSigs,
  }) async {
    final nextOrderByConversation = <String, int>{};
    final orderedMessages = <({ChatMessage message, int messageOrder})>[];
    for (final message in messages) {
      final messageOrder = nextOrderByConversation.update(
        message.conversationId,
        (value) => value + 1,
        ifAbsent: () => 0,
      );
      orderedMessages.add((message: message, messageOrder: messageOrder));
    }

    final candidateFile = File(candidatePath);
    final repository = ChatDatabaseRepository.open(file: candidateFile);
    try {
      await repository.ensureReady();
      await repository.putMigrationBatch(
        conversations: conversations,
        messages: orderedMessages,
        toolEventsByMessageId: toolEvents,
        geminiSignaturesByMessageId: geminiThoughtSigs,
      );
      await repository.markMigrationComplete();
      await repository.validateIntegrity();
      await repository.checkpoint();
    } finally {
      await repository.close();
    }

    final reopenedRepository = ChatDatabaseRepository.open(file: candidateFile);
    try {
      await reopenedRepository.ensureReady();
      await reopenedRepository.validateIntegrity();
      final storedConversations = await reopenedRepository
          .getAllConversations();
      if (storedConversations.length != conversations.length) {
        throw StateError('conversation_count');
      }
      final storedConversationsById = {
        for (final conversation in storedConversations)
          conversation.id: conversation,
      };
      var storedMessageCount = 0;
      for (final sourceConversation in conversations) {
        final storedConversation =
            storedConversationsById[sourceConversation.id];
        if (storedConversation == null) {
          throw StateError('conversation_ids');
        }
        if (jsonEncode(storedConversation.mcpServerIds) !=
            jsonEncode(sourceConversation.mcpServerIds)) {
          throw StateError('conversation_mcp_server_ids');
        }
        final storedMessages = await reopenedRepository.getMessagesRange(
          sourceConversation.id,
          start: 0,
          limit: sourceConversation.messageIds.length,
        );
        storedMessageCount += storedMessages.length;
        if (jsonEncode(storedMessages.map((message) => message.id).toList()) !=
            jsonEncode(sourceConversation.messageIds)) {
          throw StateError('conversation_message_order');
        }
      }
      if (storedMessageCount != messages.length) {
        throw StateError('message_count');
      }
      for (final entry in toolEvents.entries) {
        final stored = await reopenedRepository.getToolEvents(entry.key);
        if (jsonEncode(stored) != jsonEncode(entry.value)) {
          throw StateError('tool_events');
        }
      }
      for (final entry in geminiThoughtSigs.entries) {
        final stored = await reopenedRepository.getGeminiThoughtSignature(
          entry.key,
        );
        if (stored != entry.value) {
          throw StateError('gemini_thought_signature');
        }
      }
      if (!await reopenedRepository.isMigrationComplete()) {
        throw StateError('migration_receipt');
      }
    } finally {
      await reopenedRepository.close();
    }
  }

  Future<({String settingsJson, Map<String, List<String>> entityRowIds})>
  _exportBusinessSettings() => exportBusinessSettingsFrom(businessRepository);

  /// The settings half of a backup, read from whichever repository is given.
  static Future<({String settingsJson, Map<String, List<String>> entityRowIds})>
  exportBusinessSettingsFrom(
    BusinessRepository repository, {
    BackupScope scope = const BackupScope(),
  }) async {
    final exported = BusinessSettingsRouter.exportSnapshotWithRowIds(
      BackupPortability.portable(await repository.readSnapshot()),
    );
    final settings = BackupContentFilter.select(exported.settings, scope);
    settings.removeWhere((key, _) => BackupSettingsValidator.shouldIgnore(key));
    BackupSettingsValidator.retainCloudAsrForExport(settings);
    return (
      settingsJson: jsonEncode(settings),
      entityRowIds: BackupContentFilter.select(exported.entityRowIds, scope),
    );
  }

  static Future<bool> _sanitizeBackupDatabase(
    File file, {
    BackupScope scope = const BackupScope(),
  }) async {
    if (!scope.includes(BackupCategory.chats)) {
      return _retainOnlyCreations(file);
    }
    final database = AppDatabase.open(file: file);
    final bool hasCreations;
    try {
      await BackupPortability.sanitizeDatabase(database, scope: scope);
      hasCreations =
          scope.includes(BackupCategory.creations) &&
          await MediaRepository(database).hasCreations;
      // sanitizeDatabase enabled secure_delete. ZIP compresses the cleared
      // index pages without another VACUUM of the snapshot.
      await database.transaction(() async {
        for (final sql in const [
          ...MessageTimelineIndex.discardStatements,
          ...MessageSearchIndex.discardStatements,
        ]) {
          await database.customStatement(sql);
        }
      });
    } finally {
      await database.close();
    }
    await ChatDatabaseRepository.normalizeSnapshotJournal(file);
    return hasCreations;
  }

  static Future<bool> _retainOnlyCreations(File snapshot) async {
    final source = AppDatabase.open(file: snapshot);
    final cleanFile = File('${snapshot.path}.creations');
    try {
      final sourceMedia = MediaRepository(source);
      if (!await sourceMedia.hasCreations) return false;
      final clean = AppDatabase.open(file: cleanFile);
      try {
        await MediaRepository(clean).importFrom(sourceMedia, overwrite: false);
      } finally {
        await clean.close();
      }
    } finally {
      await source.close();
    }
    await ChatDatabaseRepository.normalizeSnapshotJournal(cleanFile);
    await cleanFile.rename(snapshot.path);
    return true;
  }

  /// Reads a backup file's manifest and reports what restoring it would mean.
  ///
  /// Only the manifest entry is decoded, so this stays cheap enough to run
  /// before the restore begins. Returns null when the file carries no SQLite
  /// payload or its manifest cannot be read — the restore itself reports those
  /// properly.
  static Future<BackupCompatibility?> inspectBackupCompatibility(
    File file,
  ) async {
    try {
      if (!await file.exists() || await BackupEncryption.isEncrypted(file)) {
        return null;
      }
      final inputStream = InputFileStream(file.path);
      Map<String, dynamic>? manifest;
      try {
        final archive = ZipDecoder().decodeStream(inputStream);
        for (final entry in archive.files) {
          if (_zipEntryName(entry.name) != _manifestEntryName) continue;
          if (!entry.isFile || entry.size > BackupArchiveLimits.manifestBytes) {
            return null;
          }
          final decoded = jsonDecode(utf8.decode(entry.readBytes()!));
          if (decoded is Map<String, dynamic>) manifest = decoded;
          break;
        }
      } finally {
        await inputStream.close();
      }
      if (manifest == null) return null;
      final database = manifest['database'];
      if (database is! Map) return null;
      final schemaVersion = database['schemaVersion'];
      if (schemaVersion is! int) return null;
      final declared = database[SchemaMigrations.minimumReadableManifestKey];
      return (
        schemaVersion: schemaVersion,
        verdict: SchemaMigrations.classifyBackup(
          schemaVersion: schemaVersion,
          declaredMinimumReadable: declared is int ? declared : null,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _restoreFromBackupFile(
    File file,
    WebDavConfig cfg, {
    RestoreMode mode = RestoreMode.overwrite,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
    bool allowUnverifiedForwardCompatible = false,
  }) async {
    _lastMergeReport = null;
    // Extract to temp using file-stream decoding to avoid loading the full ZIP
    // into RAM (the old approach called file.readAsBytes() which for a 600-800 MB
    // file would allocate a contiguous byte array of the same size).
    final extractDir = await BackupStaging.createDirectory(
      'restore_${const Uuid().v4()}',
    );

    Object? restoreError;
    try {
      if (cancelToken?.isCancelled == true) {
        throw const BackupCancelledException();
      }
      final versionedBackup =
          await runBackupIsolate<_VersionedBackupInfo?, _BackupExtractArgs>(
            body: _extractUserBackupInIsolate,
            payload: _BackupExtractArgs(
              zipPath: file.path,
              extractDirPath: extractDir.path,
              allowUnverifiedForwardCompatible:
                  allowUnverifiedForwardCompatible,
            ),
            cancelToken: cancelToken,
            onProgress: onProgress,
          );

      final restorePayloadDirectory = extractDir;
      final settingsFile = File(p.join(extractDir.path, 'settings.json'));
      final chatsFile = File(p.join(extractDir.path, 'chats.json'));
      cancelToken?.throwIfCancelled();
      final settings = await runBackupIsolate<Map<String, dynamic>, String>(
        body: _readSettingsJsonInIsolate,
        payload: settingsFile.path,
        cancelToken: cancelToken,
        onProgress: onProgress,
      );
      final scope = cfg.scope.intersect(
        versionedBackup?.scope ??
            BackupScope(
              excluded: {
                BackupCategory.creations,
                if (!settings.containsKey('environment_variables_v1'))
                  BackupCategory.environmentVariables,
              },
            ),
      );
      settings.removeWhere(
        (key, _) => !scope.includes(BackupContentFilter.categoryForKey(key)),
      );
      BackupSettingsValidator.normalizeAndValidate(settings);
      final selectedAssetRoots = versionedBackup?.includeFiles == false
          ? <String>{}
          : scope.assetRoots;
      final restoreAttachments = selectedAssetRoots.contains('upload');
      void beginNonCancellableCommit() {
        if (cancelToken?.isCancelled == true) {
          throw const BackupCancelledException();
        }
        cancelToken?.setCancellable(false);
        onProgress?.call(
          const BackupProgress(
            phase: BackupPhase.committing,
            processed: 0,
            cancellable: false,
          ),
        );
      }

      final businessRestore = BusinessRestoreService(businessRepository);
      Future<void> Function()? pendingBusinessRestore;
      if (versionedBackup != null) {
        final entityRowIds = versionedBackup.businessEntityRowIds == null
            ? null
            : BackupContentFilter.select(
                versionedBackup.businessEntityRowIds!,
                scope,
              );
        final preserveExplicitEmptyInstructionList = entityRowIds == null;
        final includeChats = versionedBackup.includeChats;
        final includeFiles = versionedBackup.includeFiles;
        final restoreChats =
            scope.includes(BackupCategory.chats) && includeChats;
        final restoreFiles = selectedAssetRoots.isNotEmpty;
        final restoreCreations = scope.includes(BackupCategory.creations);
        final ordinaryAssetRoots = selectedAssetRoots.difference({
          'generations',
        });
        // Validate selected business data before changing any live files or chats.
        BusinessSettingsRouter.normalizeAndRoute(
          settings,
          preserveExplicitEmptyInstructionList:
              preserveExplicitEmptyInstructionList,
          entityRowIds: entityRowIds,
        );
        if (mode == RestoreMode.overwrite) {
          if (!restoreChats) {
            beginNonCancellableCommit();
            if (restoreFiles) {
              // Preserve attachments used by untouched chats. Replace selected
              // skill/workspace directories together with their business rows.
              await _restoreAssetDirectories(
                extractDir,
                assetRoots: ordinaryAssetRoots,
                overwriteRoots: const {'skills', 'workspaces'},
              );
            }
            if (restoreCreations) {
              await _restoreCreations(
                extractDir,
                includeDatabase: includeChats,
                overwrite: true,
                restoreFiles: selectedAssetRoots.contains('generations'),
              );
            }
            await _runLiveBusinessRestore(
              () => businessRestore.overwrite(
                settings,
                scope: scope,
                preserveExplicitEmptyInstructionList:
                    preserveExplicitEmptyInstructionList,
                entityRowIds: entityRowIds,
              ),
            );
            return;
          }
          final appDataPath = (await AppDirectories.getAppDataDirectory()).path;
          final extractedPath = extractDir.path;
          final sourceManifestSha256 = versionedBackup.normalizedManifestSha256;
          if (cancelToken?.isCancelled == true) {
            throw const BackupCancelledException();
          }
          // Drain accepted business writes before preserving unselected data,
          // then keep writers fenced until the required restart.
          await _prepareLiveRestoreBundle(
            appDataPath: appDataPath,
            extractedPath: extractedPath,
            sourceManifestSha256: sourceManifestSha256,
            includeChats: includeChats,
            includeFiles: includeFiles,
            restoreChats: restoreChats,
            restoreFiles: restoreFiles,
            validatedSettings: settings,
            scope: scope,
            onProgress: onProgress,
            cancelToken: cancelToken,
          );
          return;
        }
        if (restoreChats) {
          await _sanitizeBackupDatabase(
            File(p.join(extractDir.path, _databaseEntryName)),
            scope: scope,
          );
          beginNonCancellableCommit();
          _lastMergeReport = await chatService.mergeDatabaseSnapshot(
            File(p.join(extractDir.path, _databaseEntryName)),
          );
          // Chats-only: never leave local attachments marked available when
          // files were not restored (path collision on target is insufficient).
          if (!restoreAttachments && _lastMergeReport != null) {
            await chatService.recomputeImportedAttachmentAvailability(
              conversationIds: _lastMergeReport!.importedConversationIds,
              filesRestored: false,
            );
          }
        }
        pendingBusinessRestore = () => businessRestore.merge(
          settings,
          scope: scope,
          preserveExplicitEmptyInstructionList:
              preserveExplicitEmptyInstructionList,
          entityRowIds: entityRowIds,
        );
        if (!restoreChats) {
          beginNonCancellableCommit();
          if (restoreFiles) {
            await _restoreAssetDirectories(
              extractDir,
              assetRoots: ordinaryAssetRoots,
            );
          }
          if (restoreCreations) {
            await _restoreCreations(
              extractDir,
              includeDatabase: includeChats,
              overwrite: false,
              restoreFiles: selectedAssetRoots.contains('generations'),
            );
          }
          await _runLiveBusinessRestore(pendingBusinessRestore);
          return;
        }
      }
      final restoreChats =
          versionedBackup == null &&
          scope.includes(BackupCategory.chats) &&
          await chatsFile.exists();

      var conversations = const <Conversation>[];
      var messages = const <ChatMessage>[];
      var toolEvents = const <String, List<Map<String, dynamic>>>{};
      var geminiThoughtSigs = const <String, String>{};
      if (restoreChats) {
        final parsed =
            await runBackupIsolate<_ParsedChatBackup, _LegacyChatParseArgs>(
              body: _parseLegacyChatsInIsolate,
              payload: _LegacyChatParseArgs(
                chatsPath: chatsFile.path,
                stagingPath: extractDir.path,
                buildOverwriteCandidate: mode == RestoreMode.overwrite,
              ),
              cancelToken: cancelToken,
              onProgress: onProgress,
            );
        conversations = parsed.conversations;
        // Worker isolate has no SandboxPathResolver docsDir. Encode managed
        // attachments against the live root here (URI rewrite only, not a
        // second chats.json parse).
        messages = parsed.messages.map((message) {
          final normalized = _normalizeAttachmentPartUris(message.parts);
          return identical(normalized, message.parts)
              ? message
              : message.copyWith(parts: normalized);
        }).toList();
        toolEvents = parsed.toolEvents;
        geminiThoughtSigs = parsed.geminiThoughtSigs;
      }

      if (versionedBackup == null) {
        // Chat and file restoration can commit independently. Reject the
        // complete legacy business payload before changing either domain,
        // then persist business data last so a later failure cannot strand
        // the post-restore write fence without a restart prompt.
        BusinessSettingsRouter.normalizeAndRoute(
          settings,
          preserveExplicitEmptyInstructionList: true,
          assumePreV3EmbeddingMigrationWhenVersionMissing: true,
        );
        pendingBusinessRestore = mode == RestoreMode.overwrite
            ? () => businessRestore.overwrite(
                settings,
                scope: scope,
                preserveExplicitEmptyInstructionList: true,
                assumePreV3EmbeddingMigrationWhenVersionMissing: true,
              )
            : () => businessRestore.merge(
                settings,
                scope: scope,
                preserveExplicitEmptyInstructionList: true,
                assumePreV3EmbeddingMigrationWhenVersionMissing: true,
              );
      }

      // Restore files
      if (selectedAssetRoots.isNotEmpty) {
        beginNonCancellableCommit();
        if (mode == RestoreMode.overwrite) {
          for (final name in selectedAssetRoots) {
            final src = Directory(p.join(restorePayloadDirectory.path, name));
            if (!await src.exists()) continue;
            final dst = await _liveAssetRoot(name);
            await WorkspaceFileCoordinator.run(dst.path, () async {
              if (await dst.exists()) {
                await dst.delete(recursive: true);
              }
              await dst.create(recursive: true);
              for (final ent in src.listSync(recursive: true)) {
                if (ent is File) {
                  final rel = p.relative(ent.path, from: src.path);
                  final target = File(p.join(dst.path, rel));
                  await _copyRestoredFile(ent, target);
                }
              }
            });
          }
        } else {
          // Merge mode: Only copy non-existing files
          await _restoreAssetDirectories(
            restorePayloadDirectory,
            assetRoots: selectedAssetRoots.difference({'generations'}),
            remappedConversationIds:
                _lastMergeReport?.remappedConversationIds ?? const {},
          );
        }
      }
      if (versionedBackup?.includeChats == true &&
          scope.includes(BackupCategory.creations)) {
        await _restoreCreations(
          extractDir,
          includeDatabase: true,
          overwrite: false,
          chatMerge: _lastMergeReport,
          restoreFiles: selectedAssetRoots.contains('generations'),
        );
      }
      // Legacy chats.json decodes before assets exist. After files land,
      // directed-remap old absolute roots onto restored managed relatives,
      // then refresh availability (no global generic canonicalize fallback).
      if (restoreChats && restoreAttachments) {
        if (SandboxPathResolver.docsDir == null) {
          await SandboxPathResolver.init();
        }
        final refreshed = <ChatMessage>[];
        for (final message in messages) {
          final remapped = _remapRestoredAttachmentPartUris(message.parts);
          final nextParts = recomputeAttachmentAvailability(remapped);
          refreshed.add(
            identical(nextParts, message.parts)
                ? message
                : message.copyWith(parts: nextParts),
          );
        }
        messages = refreshed;
      } else if (restoreChats && !restoreAttachments) {
        // Chats-only legacy import: local attachments unavailable by default.
        final refreshed = <ChatMessage>[];
        for (final message in messages) {
          final nextParts = recomputeAttachmentAvailability(
            message.parts,
            fileExists: (_) => false,
          );
          refreshed.add(
            identical(nextParts, message.parts)
                ? message
                : message.copyWith(parts: nextParts),
          );
        }
        messages = refreshed;
      }

      // Restore chats
      if (restoreChats) {
        beginNonCancellableCommit();
        try {
          if (mode == RestoreMode.overwrite) {
            await chatService.replaceAllDataFromBackup(
              conversations: conversations,
              messages: messages,
              toolEventsByMessageId: toolEvents,
              geminiSignaturesByMessageId: geminiThoughtSigs,
            );
          } else {
            // Merge mode: Add only non-existing conversations and messages
            final existingConvs = chatService.getAllCompleteConversations();
            final existingConvIds = existingConvs.map((c) => c.id).toSet();

            // Create a map of message IDs to avoid duplicates (ids only:
            // full message loads would flush the LRU cache for no gain)
            final existingMsgIds = <String>{};
            for (final conv in existingConvs) {
              existingMsgIds.addAll(await chatService.getMessageIds(conv.id));
            }

            // Group messages by conversation
            final byConv = <String, List<ChatMessage>>{};
            for (final m in messages) {
              if (!existingMsgIds.contains(m.id)) {
                (byConv[m.conversationId] ??= <ChatMessage>[]).add(m);
              }
            }

            // Restore non-existing conversations and their messages
            final mergedConvIds = <String>[];
            for (final c in conversations) {
              if (!existingConvIds.contains(c.id)) {
                final list = byConv[c.id] ?? const <ChatMessage>[];
                await chatService.restoreConversation(c, list);
                mergedConvIds.add(c.id);
              } else if (byConv.containsKey(c.id)) {
                // Conversation exists but has new messages
                final newMessages = byConv[c.id]!;
                for (final msg in newMessages) {
                  await chatService.addMessageDirectly(c.id, msg);
                }
                mergedConvIds.add(c.id);
              }
            }

            // Merge tool events
            for (final entry in toolEvents.entries) {
              final existing = chatService.getToolEvents(entry.key);
              if (existing.isEmpty) {
                await chatService.setToolEvents(entry.key, entry.value);
              }
            }
            for (final entry in geminiThoughtSigs.entries) {
              final existingSig = chatService.getGeminiThoughtSignature(
                entry.key,
              );
              if (existingSig == null || existingSig.isEmpty) {
                await chatService.setGeminiThoughtSignature(
                  entry.key,
                  entry.value,
                );
              }
            }
            // The merged replies bring their usage into the statistics.
            await (await chatService.usageLedger()).backfillFromMessages(
              mergedConvIds,
            );
            // §6.7: restored history must not re-trigger background extraction,
            // and injection hashes must clear so the next request self-heals.
            await businessRepository.applyPostMergeMemoryConversationState(
              mergedConvIds,
            );
          }
        } catch (_) {
          rethrow;
        }
      }

      final restoreBusiness = pendingBusinessRestore;
      if (restoreBusiness != null) {
        beginNonCancellableCommit();
        await _runLiveBusinessRestore(restoreBusiness);
      }
    } catch (error) {
      restoreError = error;
      rethrow;
    } finally {
      await deleteTempDirectoryWhenIsolateSafe(extractDir, error: restoreError);
    }
  }
}

class _ExtractionBudget {
  _ExtractionBudget({required this.maxTotalBytes});

  final int maxTotalBytes;
  int _writtenBytes = 0;

  void reserve(int bytes) {
    if (bytes < 0 || _writtenBytes + bytes > maxTotalBytes) {
      throw const FormatException('zip_total_size');
    }
    _writtenBytes += bytes;
  }
}

class _BoundedOutputFileStream extends OutputFileStream {
  _BoundedOutputFileStream(
    String path, {
    required this.expectedBytes,
    required this.expectedCrc32,
    required this.maxEntryBytes,
    required this.budget,
    this.meter,
    bool hashContents = false,
  }) : _digest = hashContents ? _DigestOutputSink() : null,
       super.withFileHandle(
         FileHandle(path, mode: FileAccess.write),
         bufferSize: expectedBytes.clamp(
           1,
           OutputFileStream.kDefaultBufferSize,
         ),
       );

  final int expectedBytes;
  final int expectedCrc32;
  final int maxEntryBytes;
  final _ExtractionBudget budget;
  final BackupByteProgress? meter;
  final _DigestOutputSink? _digest;
  late final ByteConversionSink? _hash = _digest == null
      ? null
      : sha256.startChunkedConversion(_digest);
  int _entryBytes = 0;
  int _crc32 = 0;

  void _reserve(int bytes) {
    if (bytes < 0 ||
        _entryBytes + bytes > expectedBytes ||
        _entryBytes + bytes > maxEntryBytes) {
      throw const FormatException('zip_entry_size');
    }
    budget.reserve(bytes);
    _entryBytes += bytes;
    meter?.add(bytes);
  }

  @override
  void writeByte(int value) {
    _reserve(1);
    _hash?.add([value]);
    _crc32 = getCrc32([value], _crc32);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    final writeLength = length ?? bytes.length;
    if (writeLength < 0 || writeLength > bytes.length) {
      throw RangeError.range(writeLength, 0, bytes.length, 'length');
    }
    _reserve(writeLength);
    final chunk = writeLength == bytes.length
        ? bytes
        : bytes is Uint8List
        ? Uint8List.sublistView(bytes, 0, writeLength)
        : bytes.sublist(0, writeLength);
    _hash?.add(chunk);
    _crc32 = getCrc32(chunk, _crc32);
    super.writeBytes(bytes, length: writeLength);
  }

  @override
  void writeStream(InputStream stream) {
    const chunkSize = 1024 * 1024;
    while (!stream.isEOS) {
      meter?.checkCancelled?.call();
      final readSize = stream.length < chunkSize ? stream.length : chunkSize;
      final bytes = stream.readBytes(readSize).toUint8List();
      if (bytes.isEmpty) break;
      writeBytes(bytes);
    }
  }

  _BackupEntryMetadata? verifyComplete() {
    if (_entryBytes != expectedBytes) {
      throw const FormatException('zip_entry_size');
    }
    if (_crc32 != expectedCrc32) {
      throw const FormatException('zip_entry_crc');
    }
    if (_digest == null) return null;
    _hash!.close();
    return (bytes: _entryBytes, sha256: _digest.digest!.toString());
  }
}

class _BackupExtractArgs {
  const _BackupExtractArgs({
    required this.zipPath,
    required this.extractDirPath,
    this.allowUnverifiedForwardCompatible = false,
  });

  final String zipPath;
  final String extractDirPath;
  final bool allowUnverifiedForwardCompatible;
}

class _LegacyChatParseArgs {
  const _LegacyChatParseArgs({
    required this.chatsPath,
    required this.stagingPath,
    required this.buildOverwriteCandidate,
  });

  final String chatsPath;
  final String stagingPath;
  final bool buildOverwriteCandidate;
}

class _BackupPreflightArgs {
  const _BackupPreflightArgs({
    required this.manifestPath,
    required this.extractDirPath,
    this.allowUnverifiedForwardCompatible = false,
  });

  final String manifestPath;
  final String extractDirPath;

  /// Set only after the user has been told the backup comes from a newer
  /// version that made no compatibility promise, and chose to continue.
  final bool allowUnverifiedForwardCompatible;
}

class _BackupPackArgs {
  const _BackupPackArgs({
    required this.outPath,
    required this.verifyPayload,
    required this.manifestPath,
    required this.settingsPath,
    required this.databasePath,
    required this.snapshotInfo,
    required this.includeChats,
    required this.includeFiles,
    required this.appVersion,
    required this.businessEntityRowIds,
    required this.scope,
    required this.assetRootPaths,
    this.publishedDraftFiles = const {},
    this.publishedCreationFiles = const {},
  });

  final String outPath;
  final bool verifyPayload;
  final String manifestPath;
  final String settingsPath;
  final String? databasePath;
  final ChatDatabaseSnapshotInfo? snapshotInfo;
  final bool includeChats;
  final bool includeFiles;
  final String appVersion;
  final Map<String, List<String>> businessEntityRowIds;
  final BackupScope scope;
  final Map<String, String> assetRootPaths;
  final Set<String> publishedDraftFiles;
  final Set<String> publishedCreationFiles;
}

// Keep source failures distinct from ZIP destination failures (e.g. disk full).
class _BackupSourceReadException extends FileSystemException {
  _BackupSourceReadException(FileSystemException error)
    : super(error.message, error.path, error.osError);
}

T _readBackupSource<T>(T Function() read) {
  try {
    return read();
  } on FileSystemException catch (error) {
    throw _BackupSourceReadException(error);
  }
}

/// The archive stream has no truncate API. Retain its underlying file so a
/// failed source read can discard the partial ZIP entry before continuing.
class _BackupOutputHandle extends AbstractFileHandle {
  _BackupOutputHandle(String path)
    : file = File(path).openSync(mode: FileMode.write);

  final RandomAccessFile file;
  bool _open = true;

  @override
  bool get isOpen => _open;
  @override
  int get length => file.lengthSync();
  @override
  int get position => file.positionSync();
  @override
  set position(int value) => file.setPositionSync(value);
  @override
  int readInto(Uint8List buffer, [int? length]) =>
      file.readIntoSync(buffer, 0, length);
  @override
  void writeFromSync(List<int> buffer, [int start = 0, int? end]) =>
      file.writeFromSync(buffer, start, end);
  @override
  Future<void> close() async {
    if (!_open) return;
    _open = false;
    await file.close();
  }

  @override
  void closeSync() {
    if (!_open) return;
    _open = false;
    file.closeSync();
  }
}

class _StreamingZipWriter {
  _StreamingZipWriter(String outPath, {this.meter})
    : _handle = _BackupOutputHandle(outPath) {
    _output = OutputFileStream.withFileHandle(_handle);
  }

  final BackupByteProgress? meter;

  static const int _localFileHeaderSignature = 0x04034b50;
  static const int _centralDirectoryHeaderSignature = 0x02014b50;
  static const int _endOfCentralDirectorySignature = 0x06054b50;
  static const int _zip64EndOfCentralDirectorySignature = 0x06064b50;
  static const int _zip64EndOfCentralDirectoryLocatorSignature = 0x07064b50;
  static const int _dataDescriptorSignature = 0x08074b50;
  static const int _versionNeeded = 45;
  static const int _utf8Flag = 1 << 11;
  static const int _dataDescriptorFlag = 1 << 3;
  static const int _storeMethod = 0;
  static const int _deflateMethod = 8;
  static const _compressedExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif',
    '.avif',
    '.heic',
    '.heif',
    '.mp4',
    '.m4v',
    '.mov',
    '.mkv',
    '.webm',
    '.mp3',
    '.aac',
    '.m4a',
    '.ogg',
    '.opus',
    '.flac',
    '.zip',
    '.gz',
    '.tgz',
    '.bz2',
    '.xz',
    '.zst',
    '.7z',
    '.rar',
    '.docx',
    '.xlsx',
    '.pptx',
    '.epub',
    '.apk',
    '.woff2',
  };
  static const int _maxZip32 = 0xffffffff;
  static const int _chunkSize = 1024 * 1024;

  final _BackupOutputHandle _handle;
  final _buffer = Uint8List(_chunkSize);
  late OutputFileStream _output;
  int _outputStart = 0;
  int get _position => _outputStart + _output.length;
  final List<_StreamingZipEntry> _entries = <_StreamingZipEntry>[];
  int _uncompressedBytes = 0;
  bool _closed = false;

  _BackupEntryMetadata addFile(
    File file,
    String entryName, {
    bool reportProgress = true,
  }) {
    if (_closed) {
      throw StateError('Cannot add files after the ZIP writer is closed.');
    }
    if (entryName.isEmpty) {
      throw ArgumentError.value(entryName, 'entryName', 'must not be empty');
    }

    final stat = _readBackupSource(file.statSync);
    final modified = stat.modified;
    final modTime = _zipTime(modified);
    final modDate = _zipDate(modified);
    final nameBytes = utf8.encode(entryName);
    if (nameBytes.length > 0xffff) {
      throw FileSystemException('ZIP entry name exceeds ZIP32 limit');
    }
    final localHeaderOffset = _position;
    // Opening before writing the header handles ordinary permission failures
    // without ever publishing a partial entry.
    final input = _readBackupSource(file.openSync);
    try {
      final size = _readBackupSource(input.lengthSync);
      BackupArchiveLimits.addFile(_uncompressedBytes, entryName, size);
      // Deflate can grow incompressible input; reserve ZIP64 before overflow.
      final usesZip64Entry = size > _maxZip32 - (16 * 1024 * 1024);
      final method =
          _compressedExtensions.contains(p.extension(entryName).toLowerCase())
          ? _storeMethod
          : _deflateMethod;
      _writeLocalHeader(
        method: method,
        nameBytes: nameBytes,
        modTime: modTime,
        modDate: modDate,
        usesZip64: usesZip64Entry,
      );
      final written = _writeFile(
        input,
        entryName,
        method: method,
        reportProgress: reportProgress,
      );
      _uncompressedBytes = BackupArchiveLimits.addFile(
        _uncompressedBytes,
        entryName,
        written.uncompressedSize,
      );
      _writeDataDescriptor(written, usesZip64: usesZip64Entry);

      _entries.add(
        _StreamingZipEntry(
          method: method,
          nameBytes: nameBytes,
          modTime: modTime,
          modDate: modDate,
          crc32: written.crc32,
          compressedSize: written.compressedSize,
          uncompressedSize: written.uncompressedSize,
          localHeaderOffset: localHeaderOffset,
          mode: stat.mode,
        ),
      );
      return (bytes: written.uncompressedSize, sha256: written.sha256);
    } on _BackupSourceReadException {
      _output.flush();
      _handle.file.truncateSync(localHeaderOffset);
      _handle.position = localHeaderOffset;
      _output = OutputFileStream.withFileHandle(_handle);
      _outputStart = localHeaderOffset;
      rethrow;
    } finally {
      input.closeSync();
    }
  }

  void closeSync() {
    if (_closed) return;
    final centralDirectoryOffset = _position;
    for (final entry in _entries) {
      _writeCentralDirectoryHeader(entry);
    }
    final centralDirectorySize = _position - centralDirectoryOffset;
    _writeEndOfCentralDirectory(
      centralDirectoryOffset: centralDirectoryOffset,
      centralDirectorySize: centralDirectorySize,
    );
    _output.closeSync();
    _closed = true;
  }

  // Ordinary exports have already hashed every source chunk. Read the ZIP
  // headers and the generated manifest back; restore checks each payload CRC.
  void verifyIndex(
    String path,
    _BackupEntryMetadata manifest,
    BackupIsolateContext? ctx,
  ) {
    void report(int done) => ctx?.reportProgress(
      BackupProgress(
        phase: BackupPhase.verifying,
        processed: done,
        total: _entries.length,
        unit: BackupProgressUnit.items,
      ),
    );
    report(0);
    final input = InputFileStream(path);
    try {
      if (input.totalLength != _position) {
        throw const FormatException('backup_entries');
      }
      final directory = ZipDirectory()..read(input);
      if (directory.fileHeaders.length != _entries.length ||
          directory.totalCentralDirectoryEntries != _entries.length) {
        throw const FormatException('backup_entries');
      }
      for (var i = 0; i < _entries.length; i++) {
        ctx?.throwIfCancelled();
        final header = directory.fileHeaders[i];
        final expected = _entries[i];
        final name = utf8.decode(expected.nameBytes);
        if (header.filename != name ||
            header.file?.filename != name ||
            header.localHeaderOffset != expected.localHeaderOffset ||
            header.compressionMethod != expected.method ||
            header.crc32 != expected.crc32 ||
            header.file?.crc32 != expected.crc32 ||
            header.compressedSize != expected.compressedSize ||
            header.uncompressedSize != expected.uncompressedSize) {
          throw FormatException('backup_entry_metadata:$name');
        }
        if (name == DataSync._manifestEntryName) {
          final digest = _NullDigestOutputStream();
          try {
            writeZipEntryStreaming(
              ArchiveFile.file(name, manifest.bytes, header.file!),
              digest,
              checkCancelled: ctx?.throwIfCancelled,
            );
            if (digest.bytesWritten != manifest.bytes ||
                digest.closeAndDigest() != manifest.sha256) {
              throw FormatException('manifest_entry_hash:$name');
            }
          } finally {
            digest.closeSync();
          }
        }
        report(i + 1);
      }
    } finally {
      input.closeSync();
    }
  }

  void closeIfNeededSync() {
    if (!_closed) {
      try {
        _output.closeSync();
      } finally {
        _handle.closeSync();
        _closed = true;
      }
    }
  }

  void _writeLocalHeader({
    required int method,
    required List<int> nameBytes,
    required int modTime,
    required int modDate,
    required bool usesZip64,
  }) {
    _output.writeUint32(_localFileHeaderSignature);
    _output.writeUint16(_versionNeeded);
    _output.writeUint16(_utf8Flag | _dataDescriptorFlag);
    _output.writeUint16(method);
    _output.writeUint16(modTime);
    _output.writeUint16(modDate);
    _output.writeUint32(0);
    _output.writeUint32(usesZip64 ? _maxZip32 : 0);
    _output.writeUint32(usesZip64 ? _maxZip32 : 0);
    _output.writeUint16(nameBytes.length);
    _output.writeUint16(usesZip64 ? 20 : 0);
    _output.writeBytes(nameBytes);
    if (usesZip64) {
      _output.writeUint16(0x0001);
      _output.writeUint16(16);
      // Sizes are finalized by the ZIP64 data descriptor and central directory.
      _output.writeUint64(0);
      _output.writeUint64(0);
    }
  }

  _StreamingZipWrittenFile _writeFile(
    RandomAccessFile raf,
    String entryName, {
    required int method,
    required bool reportProgress,
  }) {
    final compressedSink = _CountingOutputSink(_output);
    final Sink<List<int>> inputSink = method == _storeMethod
        ? compressedSink
        : ZLibCodec(raw: true).encoder.startChunkedConversion(compressedSink);
    final digestSink = _DigestOutputSink();
    final hashSink = sha256.startChunkedConversion(digestSink);

    final buffer = _buffer;
    var crc32 = 0;
    var uncompressedSize = 0;
    try {
      while (true) {
        final read = _readBackupSource(() => raf.readIntoSync(buffer));
        if (read == 0) break;
        final chunk = Uint8List.sublistView(buffer, 0, read);
        crc32 = getCrc32(chunk, crc32);
        uncompressedSize += read;
        hashSink.add(chunk);
        inputSink.add(chunk);
        if (reportProgress) {
          meter?.add(read, detail: entryName);
        } else {
          meter?.checkCancelled?.call();
        }
      }
    } finally {
      hashSink.close();
      inputSink.close();
    }

    return _StreamingZipWrittenFile(
      crc32: crc32,
      compressedSize: compressedSink.bytesWritten,
      uncompressedSize: uncompressedSize,
      sha256: digestSink.digest?.toString() ?? (throw StateError('sha256')),
    );
  }

  void _writeDataDescriptor(
    _StreamingZipWrittenFile written, {
    required bool usesZip64,
  }) {
    _output.writeUint32(_dataDescriptorSignature);
    _output.writeUint32(written.crc32);
    if (usesZip64) {
      _output.writeUint64(written.compressedSize);
      _output.writeUint64(written.uncompressedSize);
    } else {
      _output.writeUint32(written.compressedSize);
      _output.writeUint32(written.uncompressedSize);
    }
  }

  void _writeCentralDirectoryHeader(_StreamingZipEntry entry) {
    final usesZip64 =
        entry.compressedSize >= _maxZip32 ||
        entry.uncompressedSize >= _maxZip32 ||
        entry.localHeaderOffset >= _maxZip32;
    _output.writeUint32(_centralDirectoryHeaderSignature);
    _output.writeUint16(_versionNeeded);
    _output.writeUint16(_versionNeeded);
    _output.writeUint16(_utf8Flag | _dataDescriptorFlag);
    _output.writeUint16(entry.method);
    _output.writeUint16(entry.modTime);
    _output.writeUint16(entry.modDate);
    _output.writeUint32(entry.crc32);
    _output.writeUint32(usesZip64 ? _maxZip32 : entry.compressedSize);
    _output.writeUint32(usesZip64 ? _maxZip32 : entry.uncompressedSize);
    _output.writeUint16(entry.nameBytes.length);
    _output.writeUint16(usesZip64 ? 28 : 0);
    _output.writeUint16(0);
    _output.writeUint16(0);
    _output.writeUint16(0);
    _output.writeUint32(entry.mode << 16);
    _output.writeUint32(usesZip64 ? _maxZip32 : entry.localHeaderOffset);
    _output.writeBytes(entry.nameBytes);
    if (usesZip64) {
      _output.writeUint16(0x0001);
      _output.writeUint16(24);
      _output.writeUint64(entry.uncompressedSize);
      _output.writeUint64(entry.compressedSize);
      _output.writeUint64(entry.localHeaderOffset);
    }
  }

  void _writeEndOfCentralDirectory({
    required int centralDirectoryOffset,
    required int centralDirectorySize,
  }) {
    final zip64EocdOffset = _position;
    _output.writeUint32(_zip64EndOfCentralDirectorySignature);
    _output.writeUint64(44);
    _output.writeUint16(_versionNeeded);
    _output.writeUint16(_versionNeeded);
    _output.writeUint32(0);
    _output.writeUint32(0);
    _output.writeUint64(_entries.length);
    _output.writeUint64(_entries.length);
    _output.writeUint64(centralDirectorySize);
    _output.writeUint64(centralDirectoryOffset);

    _output.writeUint32(_zip64EndOfCentralDirectoryLocatorSignature);
    _output.writeUint32(0);
    _output.writeUint64(zip64EocdOffset);
    _output.writeUint32(1);

    _output.writeUint32(_endOfCentralDirectorySignature);
    _output.writeUint16(0);
    _output.writeUint16(0xffff);
    _output.writeUint16(0xffff);
    _output.writeUint16(0xffff);
    _output.writeUint32(_maxZip32);
    _output.writeUint32(_maxZip32);
    _output.writeUint16(0);
  }

  static int _zipTime(DateTime value) {
    return ((value.hour & 0x1f) << 11) |
        ((value.minute & 0x3f) << 5) |
        ((value.second ~/ 2) & 0x1f);
  }

  static int _zipDate(DateTime value) {
    final year = value.year < 1980 ? 1980 : value.year;
    return (((year - 1980) & 0x7f) << 9) |
        ((value.month & 0x0f) << 5) |
        (value.day & 0x1f);
  }
}

class _NullDigestOutputStream extends OutputStream {
  _NullDigestOutputStream({this.onBytes})
    : super(byteOrder: ByteOrder.littleEndian);

  final void Function(int bytes)? onBytes;

  static const _windowSize = 32768;
  static const _backRefFlushSize = 64 * 1024;
  final Uint8List _window = Uint8List(_windowSize);
  final Uint8List _one = Uint8List(1);
  final Uint8List _backRefBuf = Uint8List(_backRefFlushSize);
  final _digestSink = _DigestOutputSink();
  late final ByteConversionSink _hash = sha256.startChunkedConversion(
    _digestSink,
  );
  var _length = 0;
  var _closed = false;

  @override
  int get length => _length;

  int get bytesWritten => _length;

  String closeAndDigest() {
    if (!_closed) {
      _hash.close();
      _closed = true;
    }
    final digest = _digestSink.digest;
    if (digest == null) {
      throw StateError('sha256');
    }
    return digest.toString();
  }

  void _absorb(List<int> bytes, int start, int end) {
    if (start >= end) return;
    final view = bytes is Uint8List
        ? Uint8List.sublistView(bytes, start, end)
        : Uint8List.fromList(bytes.sublist(start, end));
    _hash.add(view);
    onBytes?.call(end - start);
    var offset = start;
    var remaining = end - start;
    while (remaining > 0) {
      final windowIndex = _length % _windowSize;
      final room = _windowSize - windowIndex;
      final n = remaining < room ? remaining : room;
      if (bytes is Uint8List) {
        _window.setRange(windowIndex, windowIndex + n, bytes, offset);
      } else {
        for (var i = 0; i < n; i++) {
          _window[windowIndex + i] = bytes[offset + i];
        }
      }
      _length += n;
      offset += n;
      remaining -= n;
    }
  }

  int _byteAtDistance(int distance) {
    if (distance <= 0 || distance > _length || distance > _windowSize) {
      throw StateError('lz77_window');
    }
    return _window[(_length - distance) % _windowSize];
  }

  @override
  void writeByte(int value) {
    _one[0] = value;
    _hash.add(_one);
    onBytes?.call(1);
    _window[_length % _windowSize] = value;
    _length++;
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    final n = length ?? bytes.length;
    if (n < 0 || n > bytes.length) {
      throw RangeError.range(n, 0, bytes.length, 'length');
    }
    _absorb(bytes, 0, n);
  }

  @override
  void writeStream(InputStream stream) {
    const chunkSize = 1024 * 1024;
    while (!stream.isEOS) {
      final readSize = stream.length < chunkSize ? stream.length : chunkSize;
      final bytes = stream.readBytes(readSize).toUint8List();
      if (bytes.isEmpty) break;
      writeBytes(bytes);
    }
  }

  @override
  void writeBackReference(int distance, int count) {
    var remaining = count;
    while (remaining > 0) {
      final n = remaining < _backRefFlushSize ? remaining : _backRefFlushSize;
      for (var i = 0; i < n; i++) {
        final value = _byteAtDistance(distance);
        _backRefBuf[i] = value;
        _window[_length % _windowSize] = value;
        _length++;
      }
      _hash.add(Uint8List.sublistView(_backRefBuf, 0, n));
      onBytes?.call(n);
      remaining -= n;
    }
  }

  @override
  void clear() {}

  @override
  void flush() {}

  @override
  void closeSync() {
    if (!_closed) {
      _hash.close();
      _closed = true;
    }
  }

  @override
  Uint8List subset(int start, [int? end]) {
    if (start < 0) start = _length + start;
    final resolvedEnd = end == null ? _length : (end < 0 ? _length + end : end);
    final n = resolvedEnd - start;
    if (n < 0 || start < 0 || resolvedEnd > _length) {
      throw RangeError('subset');
    }
    if (n > _windowSize || _length - start > _windowSize) {
      throw StateError('subset_window');
    }
    final out = Uint8List(n);
    for (var i = 0; i < n; i++) {
      out[i] = _window[(start + i) % _windowSize];
    }
    return out;
  }
}

class _CountingOutputSink implements Sink<List<int>> {
  _CountingOutputSink(this._output);

  final OutputFileStream _output;
  int bytesWritten = 0;

  @override
  void add(List<int> data) {
    if (data.isEmpty) return;
    _output.writeBytes(data);
    bytesWritten += data.length;
  }

  @override
  void close() {}
}

class _DigestOutputSink implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) {
    if (digest != null) {
      throw StateError('Digest sink received more than one value');
    }
    digest = data;
  }

  @override
  void close() {}
}

class _StreamingZipEntry {
  const _StreamingZipEntry({
    required this.method,
    required this.nameBytes,
    required this.modTime,
    required this.modDate,
    required this.crc32,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.localHeaderOffset,
    required this.mode,
  });

  final int method;
  final List<int> nameBytes;
  final int modTime;
  final int modDate;
  final int crc32;
  final int compressedSize;
  final int uncompressedSize;
  final int localHeaderOffset;
  final int mode;
}

class _StreamingZipWrittenFile {
  const _StreamingZipWrittenFile({
    required this.crc32,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.sha256,
  });

  final int crc32;
  final int compressedSize;
  final int uncompressedSize;
  final String sha256;
}
