import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:markstream/markstream_core.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

import '../../database/app_database.dart';
import '../../database/attachment_lookup_index.dart';
import '../../database/chat_database_repository.dart'
    show
        assetLocalPaths,
        attachmentReferencePayloadSql,
        ChatStorageMetaKeys,
        sharedFileSessionsSql,
        decodeSharedFileSessions;
import '../backup/backup_file_digest.dart';
import '../api/providers/openai/responses_image_payload.dart'
    show detachResponsesImages;
import '../workspace/workspace_file_coordinator.dart';
import '../workspace/workspace_file_permissions.dart';
import '../workspace/workspace_session_sync.dart'
    show deleteSessionAttachmentCopies, sessionAttachmentIndexName;
import '../workspace/file_link_resolver.dart';
import 'attachment_file_lock.dart';
import 'storage_file_change_stamp.dart';
import '../../models/avatar_config.dart';
import '../../models/message_part.dart';
import '../../models/context_operation.dart';
import '../../models/native_compaction.dart';
import '../../utils/chat_image_result.dart';
import '../../models/mcp_presentation.dart';
import '../../../shared/markdown/markdown_image_sources.dart';
import '../../../shared/markdown/tool_result_images.dart';
import '../../../utils/app_directories.dart';
import '../../../utils/kelivo_file_uri.dart';
import '../../../utils/markdown_media_sanitizer.dart';
import '../../../utils/mcp_structured_image.dart';
import '../../../utils/sandbox_path_resolver.dart';

part 'storage_attachment_removal.dart';

typedef SessionCleanupResult = ({
  int bytes,
  int fileCount,
  int directories,
  int failedDirectories,
});

const _noSessionsCleaned = (
  bytes: 0,
  fileCount: 0,
  directories: 0,
  failedDirectories: 0,
);

enum StorageImageKind {
  chat,
  tool,
  avatar;

  // Generated images use a content hash, older files use timestamps or UUIDv5, and
  // older chat uploads used a millisecond timestamp followed by an index.
  static final _chatFileName = RegExp(
    r'^img_(?:[0-9a-f]{64}|[0-9]{16}|[0-9]{13}_[0-9]+|[0-9a-f]{8}-[0-9a-f]{4}-5[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12})\.[^.]+$',
  );

  // Writer-assigned locations are available as soon as the directory is listed.
  static StorageImageKind? fromLocation(String directory, String name) {
    if (p.equals(directory, 'avatars')) return avatar;
    if (p.equals(directory, 'upload')) return chat;
    if (p.equals(directory, 'images')) {
      if (name.startsWith('background_')) return avatar;
      if (name.startsWith('mcp_img_') || name.startsWith('view_image_')) {
        return tool;
      }
      if (_chatFileName.hasMatch(name)) return chat;
    }
    return null;
  }
}

/// One persisted snapshot for association labels and deletion protection.
/// Message parts cover references whose asset-index backfill is still pending.
class StorageAttachmentUsage {
  StorageAttachmentUsage._(this._root, this._references) {
    _appearance = _resolveSet(_references.appearance);
    _tools = _resolveSet(_references.tools);
    _chat = _resolveSet(_references.chat);
    _protected = _resolveSet(_references.protected);
    for (final entry in _references.conversations.entries) {
      for (final path in _paths(entry.key, _root)) {
        _conversations.putIfAbsent(path, () => {}).addAll(entry.value);
      }
    }
    for (final entry in _references.pending.entries) {
      for (final path in _paths(entry.key, _root)) {
        _pending[path] = DateTime.fromMicrosecondsSinceEpoch(entry.value);
      }
    }
  }

  final String _root;
  final _AttachmentReferences _references;
  late final Set<String> _appearance, _tools, _chat, _protected;
  final _conversations = <String, Map<String, String>>{};
  final _pending = <String, DateTime>{};

  Set<String> _resolveSet(Set<String> uris) => {
    for (final uri in uris) ..._paths(uri, _root),
  };

  static Future<StorageAttachmentUsage> load({
    bool includeMessages = true,
  }) async {
    final root = (await AppDirectories.getContentDirectory()).path;
    final databasePath = p.join(
      (await AppDirectories.getAppDataDirectory()).path,
      AppDatabase.databaseFileName,
    );
    final transient = AttachmentFileLock.captureTransient();
    return Isolate.run(
      () => readInWorker(databasePath, root, includeMessages: includeMessages)
        ..includeConversations(
          transient.resolve(),
          generationActive: transient.generationActive,
        ),
    );
  }

  /// Synchronous read for callers already running on a worker isolate.
  static StorageAttachmentUsage readInWorker(
    String path,
    String root, {
    bool includeMessages = true,
  }) => _readSnapshot(path, root, includeMessages: includeMessages);

  static StorageAttachmentUsage _readSnapshot(
    String path,
    String root, {
    bool includeMessages = true,
    bool kindsOnly = false,
  }) {
    if (!File(path).existsSync()) {
      return StorageAttachmentUsage._(root, _AttachmentReferences());
    }
    final database = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      database.execute('BEGIN');
      return StorageAttachmentUsage._(
        root,
        _readReferences(database, includeMessages, root, kindsOnly: kindsOnly),
      );
    } finally {
      database.close();
    }
  }

  /// A type filter needs only persisted image roles. It never inspects live
  /// generations, conversation titles, drafts, or garbage-collection records.
  static StorageImageKind? Function(String, {String? realPath})
  imageClassifierInWorker(String databasePath, String root) =>
      _readSnapshot(databasePath, root, kindsOnly: true).kindFor;

  void includeConversations(
    Map<String, Map<String, String>> references, {
    bool generationActive = false,
  }) {
    _references.hasActiveGenerations |= generationActive;
    for (final entry in references.entries) {
      for (final conversation in entry.value.entries) {
        for (final path in _paths(
          resolveStorageSessionReference(
            entry.key,
            conversation.key,
            _root,
            fileSessions: _references.fileSessions,
          ),
          _root,
        )) {
          // Memory-only references cannot be detached in the SQLite transaction.
          _protected.add(path);
          _conversations.putIfAbsent(path, () => {})[conversation.key] =
              conversation.value;
        }
      }
    }
  }

  bool isProtected(String path) {
    final normalized = p.normalize(path);
    if (_references.hasActiveGenerations && p.isWithin(_root, normalized)) {
      return true;
    }
    return _appearance.contains(normalized) || _protected.contains(normalized);
  }

  bool isInUse(String path) =>
      isProtected(path) || _conversations.containsKey(p.normalize(path));

  // Check the reference inventory once, not once per orphan directory.
  p.PathSet _referencedSessionIds(String root) {
    final ids = p.PathSet();
    final paths = _appearance
        .followedBy(_protected)
        .followedBy(_conversations.keys);
    for (final path in paths) {
      if (p.isWithin(root, path)) {
        ids.add(p.split(p.relative(path, from: root)).first);
      }
    }
    return ids;
  }

  Map<String, String> conversationsFor(String path) =>
      Map.unmodifiable(_conversations[p.normalize(path)] ?? const {});

  DateTime? pendingDeletionFor(String path) => _pending[p.normalize(path)];

  /// Run the final reference check and physical deletions under the SQLite
  /// writer lock in a worker. A concurrent message/fork cannot commit a new
  /// reference between that check and unlinking the file.
  static Future<Set<String>> deleteUnusedFiles(
    Iterable<String> paths, {
    Set<String> protectedPaths = const {},
    bool sessionCopies = false,
    bool generationActive = false,
    File? referenceDatabase,
    Set<String> creationReferenceCopies = const {},
  }) async {
    final targets = paths.toSet();
    if (targets.isEmpty) return {};
    final root = (await AppDirectories.getContentDirectory()).path;
    final databasePath =
        referenceDatabase?.path ??
        p.join(
          (await AppDirectories.getAppDataDirectory()).path,
          AppDatabase.databaseFileName,
        );
    final requireDatabase = referenceDatabase != null;
    final transient = AttachmentFileLock.captureTransient();
    return Isolate.run(() async {
      final exists = File(databasePath).existsSync();
      final selection = exists && !requireDatabase
          ? await _AttachmentSelection.create(root, targets)
          : null;
      final database = exists
          ? sqlite3.open(databasePath, mode: OpenMode.readWrite)
          : null;
      if (requireDatabase && database == null) return <String>{};
      try {
        database?.execute('PRAGMA busy_timeout = 5000');
        database?.execute('BEGIN IMMEDIATE');
        final usage = StorageAttachmentUsage._(
          root,
          database == null
              ? _AttachmentReferences()
              : _readReferences(database, true, root, selection: selection),
        );
        usage.includeConversations(
          transient.resolve(),
          generationActive: generationActive || transient.generationActive,
        );
        final protected = usage._resolveSet(protectedPaths);
        final snapshots = <String>{
          if (requireDatabase)
            for (final uri in creationReferenceCopies)
              if (KelivoFileUri.isGenerationReferenceSnapshot(uri))
                KelivoFileUri.resolveToAbsolute(uri, root: root)!,
        };
        if (snapshots.isNotEmpty) {
          // A newer edit may have acquired this reference between maintenance passes.
          final retained = database!.select(
            r"""
            SELECT DISTINCT json_extract(r.value,'$.path') AS path
            FROM generation_batch_rows b,json_each(b.references_json) r
            WHERE json_extract(r.value,'$.path') IN (SELECT value FROM json_each(?))
          """,
            [jsonEncode(creationReferenceCopies.toList())],
          );
          for (final row in retained) {
            snapshots.remove(
              KelivoFileUri.resolveToAbsolute(
                row['path'] as String,
                root: root,
              ),
            );
          }
        }
        final roots = [
          for (final dir
              in (sessionCopies
                  ? ['sessions']
                  : ['upload', 'images', 'avatars']))
            p.normalize(p.join(root, dir)),
        ];
        final realRoots = [
          for (final dir in roots)
            if (Directory(dir).existsSync())
              Directory(dir).resolveSymbolicLinksSync(),
        ];
        final removed = <String>{};
        for (final path in targets) {
          final normalized = p.normalize(p.absolute(path));
          final snapshot = snapshots.contains(normalized);
          if (!snapshot && !roots.any((dir) => p.isWithin(dir, normalized))) {
            continue;
          }
          if (FileSystemEntity.typeSync(normalized, followLinks: false) !=
              FileSystemEntityType.file) {
            continue;
          }
          final real = File(normalized).resolveSymbolicLinksSync();
          if (snapshot) {
            final expected = p.join(
              Directory(root).resolveSymbolicLinksSync(),
              p.relative(normalized, from: root),
            );
            if (!p.equals(real, expected)) continue;
          } else if (!realRoots.any((dir) => p.isWithin(dir, real))) {
            continue;
          }
          if (usage.isInUse(normalized) ||
              usage.isInUse(real) ||
              protected.contains(normalized) ||
              protected.contains(real)) {
            continue;
          }
          File(normalized).deleteSync();
          removed.add(normalized);
        }
        database?.execute('COMMIT');
        return removed;
      } finally {
        database?.close();
      }
    });
  }

  /// Empty roots may contain only the attachment index and empty directories.
  /// File tools and attachment copying use the same directory lock.
  static Future<SessionCleanupResult> cleanSessions({
    bool includeOrphans = false,
    Directory? sessionsDirectory,
    Set<String> protectedPaths = const {},
  }) async {
    final sessions =
        sessionsDirectory ?? await AppDirectories.getSessionsDirectory();
    if (!includeOrphans) {
      // An empty observation can complete without a worker or a lock. An
      // overlapping tool may still create a session, so honor existing
      // waiters and always recheck under the directory lock before deleting.
      if (!WorkspaceFileCoordinator.hasPendingOperations &&
          ((sessionsDirectory != null && !await sessions.exists()) ||
              await sessions.list(followLinks: false).isEmpty) &&
          !WorkspaceFileCoordinator.hasPendingOperations) {
        return _noSessionsCleaned;
      }
      return WorkspaceFileCoordinator.run(sessions.path, () {
        final live = AttachmentFileLock.liveSessionIds;
        return Isolate.run(
          () => _cleanSessionDirectories(_sessionsIn(sessions, live)),
        );
      });
    }
    final root = (await AppDirectories.getContentDirectory()).path;
    final databasePath = p.join(
      (await AppDirectories.getAppDataDirectory()).path,
      AppDatabase.databaseFileName,
    );
    return WorkspaceFileCoordinator.run(sessions.path, () {
      final live = AttachmentFileLock.liveSessionIds;
      final transient = AttachmentFileLock.captureTransient();
      return Isolate.run(() {
        final directories = _sessionsIn(sessions, live);
        if (directories.isEmpty) return _noSessionsCleaned;
        // A missing database cannot establish that a session is unreferenced.
        final database = sqlite3.open(databasePath, mode: OpenMode.readWrite);
        try {
          database.execute('PRAGMA busy_timeout = 5000');
          database.execute('BEGIN IMMEDIATE');
          final usage = StorageAttachmentUsage._(
            root,
            _readReferences(database, true, root),
          );
          usage.includeConversations(
            transient.resolve(),
            generationActive: transient.generationActive,
          );
          usage._protected.addAll(usage._resolveSet(protectedPaths));
          final ids = {
            for (final row in database.select(
              "SELECT id FROM conversation_rows UNION ALL "
              "SELECT id FROM extension_entity_rows WHERE kind = 'composerDraft'",
            ))
              row['id'] as String,
          };
          late final referenced = usage._referencedSessionIds(sessions.path);
          final result = _cleanSessionDirectories(
            directories,
            canRemoveContents: (id) =>
                !usage._references.hasActiveGenerations &&
                !ids.contains(id) &&
                !referenced.contains(id),
          );
          database.execute('COMMIT');
          return result;
        } finally {
          database.close();
        }
      });
    });
  }

  StorageImageKind? kindFor(String path, {String? realPath}) {
    final normalized = p.normalize(path);
    bool contains(Set<String> paths) =>
        paths.contains(normalized) ||
        (realPath != null && paths.contains(p.normalize(realPath)));
    if (contains(_appearance) ||
        p.isWithin(p.join(_root, 'avatars'), normalized)) {
      return StorageImageKind.avatar;
    }
    if (contains(_tools)) return StorageImageKind.tool;
    if (contains(_chat)) return StorageImageKind.chat;

    final components = p.split(p.relative(normalized, from: _root));
    return components.length > 1
        ? StorageImageKind.fromLocation(components.first, components.last)
        : null;
  }
}

Iterable<Directory> _sessionsIn(Directory root, Set<String> live) {
  if (!root.existsSync()) return const [];
  if (FileSystemEntity.typeSync(root.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    throw FileSystemException('Invalid session directory', root.path);
  }
  return root
      .listSync(followLinks: false)
      .whereType<Directory>()
      .where((dir) => live.isEmpty || !live.contains(p.basename(dir.path)));
}

SessionCleanupResult _cleanSessionDirectories(
  Iterable<Directory> sessions, {
  bool Function(String id)? canRemoveContents,
}) {
  var bytes = 0, files = 0, directories = 0, failed = 0;
  for (final session in sessions) {
    final orphan = canRemoveContents?.call(p.basename(session.path)) ?? false;
    var deleting = false;
    try {
      final usage = _inspectSession(session, orphan: orphan);
      if (usage == null) {
        if (orphan) failed++;
        continue;
      }
      deleting = true;
      session.deleteSync(recursive: true);
      bytes += usage.bytes;
      files += usage.files;
      directories++;
    } on FileSystemException {
      // An unreadable tree is never evidence of an empty session.
      if (orphan || deleting) failed++;
    }
  }
  return (
    bytes: bytes,
    fileCount: files,
    directories: directories,
    failedDirectories: failed,
  );
}

/// Stop at the first real file for empty-only pruning. Only a confirmed
/// orphan can have its directory permissions repaired, never a link target.
({int bytes, int files})? _inspectSession(
  Directory session, {
  required bool orphan,
}) {
  final pending = [session];
  final index = p.join(session.path, sessionAttachmentIndexName);
  var files = 0, bytes = 0;
  while (pending.isNotEmpty) {
    final dir = pending.removeLast();
    if (orphan) ensureSessionDirectoryAccess(session, dir);
    for (final entry in dir.listSync(followLinks: false)) {
      if (entry is Directory) {
        pending.add(entry);
      } else if (entry is File && (orphan || p.equals(entry.path, index))) {
        bytes += entry.lengthSync();
        files++;
      } else if (orphan && entry is Link) {
        // Recursive deletion removes only the link. Skip its target here too.
        continue;
      } else {
        return null;
      }
    }
  }
  return (bytes: bytes, files: files);
}

class _AttachmentReferences {
  final fileSessions = <String, String>{};
  bool hasActiveGenerations = false;
  final appearance = <String>{};
  final tools = <String>{};
  final chat = <String>{};
  final protected = <String>{};
  final conversations = <String, Map<String, String>>{};
  final pending = <String, int>{};
}

String resolveStorageSessionReference(
  String uri,
  String conversationId,
  String root, {
  Map<String, String> fileSessions = const {},
}) {
  final link = KelivoLink.tryParse(uri);
  if (link != null) {
    final folder = switch (link.kind) {
      KelivoLinkKind.chatFile => '',
      KelivoLinkKind.chatAttachment => 'attachments',
      KelivoLinkKind.chatOutput => 'outputs',
      KelivoLinkKind.temporaryFile => 'tmp',
      _ => null,
    };
    if (folder != null) {
      final owner = link.conversationId ?? conversationId;
      return p.join(
        root,
        'sessions',
        fileSessions[owner] ?? owner,
        folder,
        link.relativePath,
      );
    }
  }
  // Model-visible session paths are relative to the message's conversation.
  if (uri == '/chat' || uri.startsWith('/chat/')) {
    return p.join(
      root,
      'sessions',
      fileSessions[conversationId] ?? conversationId,
      p.posix.relative(uri, from: '/chat'),
    );
  }
  return uri;
}

Iterable<String> _paths(String uri, String root) sync* {
  if (uri.startsWith('http:') ||
      uri.startsWith('https:') ||
      uri.startsWith('data:')) {
    return;
  }
  final canonical = KelivoFileUri.isKelivoFileUri(uri)
      ? uri
      : KelivoFileUri.tryEncodeLegacyAbsolutePath(
          uri,
          allowGenericFallback: false,
        );
  final path = canonical != null
      ? KelivoFileUri.resolveToAbsolute(canonical, root: root)
      : uri.toLowerCase().startsWith('file:')
      ? SandboxPathResolver.tryDecodeLocalFileUri(uri)
      : uri;
  if (path == null || !p.isAbsolute(path) || path.contains('\x00')) return;
  yield p.normalize(path);
  try {
    yield p.normalize(File(path).resolveSymbolicLinksSync());
  } on FileSystemException {
    /* Keep missing references protected. */
  }
}

const _attachmentUriPrefix =
    r'(?:kelivo-file:///|file://(?:localhost)?/|kelivo://)';
final _attachmentUriStart = RegExp(_attachmentUriPrefix, caseSensitive: false);
final _attachmentUriEnd = RegExp(
  r'''[\s<>"`]|'''
  '$_attachmentUriPrefix',
  caseSensitive: false,
  unicode: true,
);
final _attachmentUriDelimiters = RegExp(r'''[()\[\]{}]|'(?=$|[',:;)\]}])''');
final _plainTextUriCloser = RegExp(r'''[')\]]''');
final _trailingProsePunctuation = RegExp(r'[.,;!?]+$');

Iterable<String> _embeddedAttachmentUris(String text) sync* {
  for (final start in _attachmentUriStart.allMatches(text)) {
    final stop = text.indexOf(_attachmentUriEnd, start.end);
    final uri = text.substring(start.start, stop < 0 ? text.length : stop);
    final singleQuoted = start.start > 0 && text[start.start - 1] == "'";
    final closers = <String>[];
    var end = uri.length;
    for (final match in _attachmentUriDelimiters.allMatches(uri)) {
      final mark = match[0]!;
      if (mark == "'") {
        end = match.start;
        break;
      }
      if (singleQuoted) continue;
      const pairs = {'(': ')', '[': ']', '{': '}'};
      if (pairs[mark] case final closer?) {
        closers.add(closer);
      } else if (closers.isNotEmpty && closers.last == mark) {
        closers.removeLast();
      } else {
        // The closing delimiter belongs to the surrounding markup or prose.
        end = match.start;
        break;
      }
    }
    // A tool's free text can use the same punctuation for a filename and
    // the text surrounding it. Keep each plausible path protected during cleanup.
    final plainEnd = uri.indexOf(_plainTextUriCloser);
    final quoteEnd = singleQuoted ? uri.lastIndexOf("'") : -1;
    final punctuation = _trailingProsePunctuation.firstMatch(
      uri.substring(0, end),
    );
    for (final length in {
      uri.length,
      end,
      if (plainEnd >= 0) plainEnd,
      if (quoteEnd >= 0) quoteEnd,
      if (punctuation != null) punctuation.start,
    }) {
      yield uri.substring(0, length);
    }
  }
}

Iterable<String> _uris(Object? value) sync* {
  if (value is Map) {
    for (final item in value.values) {
      yield* _uris(item);
    }
  } else if (value is List) {
    for (final item in value) {
      yield* _uris(item);
    }
  } else if (value is String) {
    final lower = value.toLowerCase();
    if (p.isAbsolute(value) ||
        value.startsWith('kelivo-file:') ||
        value.startsWith('kelivo:') ||
        lower.startsWith('file:')) {
      yield value;
    }
    if (value.contains('![') || lower.contains('<img')) {
      yield* markdownImageSources(value);
    }
    yield* _embeddedAttachmentUris(value);
  }
}

Iterable<String> storageToolAttachmentUris(
  Object? payload,
  String root,
  String conversationId,
) sync* {
  // A tool result cannot acquire authority to arbitrary uploads by naming them.
  yield* chatImageAssetsFromToolEvent(
    payload,
  ).where((asset) => asset.directAsset).map((asset) => asset.uri);
  final content = payload is Map ? payload['content'] : null;
  final metadata = payload is Map ? payload['metadata'] : null;
  final legacyImages = content is String && hasLegacyMcpImageEncoding(content)
      ? parseToolResultImages(
          content,
          metadata: metadata is Map<String, dynamic> ? metadata : null,
        ).$2
      : const <String>[];
  for (final uri in _uris(payload).followedBy(legacyImages)) {
    if (_paths(
      resolveStorageSessionReference(uri, conversationId, root),
      root,
    ).any(
      (path) =>
          p.isWithin(p.join(root, 'images'), path) ||
          p.isWithin(p.join(root, 'sessions'), path),
    )) {
      yield uri;
    }
  }
}

/// A selection is local to one read snapshot. Only matching parts are carried
/// into the edit plan, even if one conversation has thousands of attachments.
class _AttachmentSelection {
  _AttachmentSelection._(
    this.root,
    this.realRoot,
    this.paths,
    this.keys,
    this.includesImages,
  );

  final String root;
  final String realRoot;
  final Set<String> paths;
  final String keys;
  final bool includesImages;
  final partIds = <int>{};

  static Future<_AttachmentSelection> create(
    String root,
    Iterable<String> names,
  ) async {
    final paths = <String>{};
    final keys = <String>{''};
    final images = p.join(root, 'images');
    var includesImages = false;
    final realRoot = Directory(root).resolveSymbolicLinksSync();
    for (final path in names) {
      includesImages |= p.isWithin(images, path);
      paths.add(p.canonicalize(path));
      if (!p.equals(realRoot, root)) {
        paths.add(
          p.canonicalize(p.join(realRoot, p.relative(path, from: root))),
        );
      }
      final key = KelivoFileUri.encodeFromAbsolute(path, root: root);
      if (key != null) keys.addAll(AttachmentLookupIndex.lookupKeys(key));
    }
    // A second spelling can refer to the selected file through a symlink.
    // Exact keys cover flat managed paths only. Check directory entries in
    // batches without stat'ing every upload or retaining the inventory.
    for (final folder in _attachmentRoots) {
      final directory = Directory(p.join(root, folder));
      if (!await directory.exists()) continue;
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! Link) continue;
        if (folder == 'images') includesImages = true;
        final key = KelivoFileUri.encodeFromAbsolute(entity.path, root: root);
        if (key != null) keys.addAll(AttachmentLookupIndex.lookupKeys(key));
      }
    }
    return _AttachmentSelection._(
      root,
      realRoot,
      paths,
      jsonEncode(keys.toList()),
      includesImages,
    );
  }

  bool matches(String uri) =>
      _paths(uri, root).any((path) => paths.contains(p.canonicalize(path)));

  // A session index can store an absolute path under either spelling of
  // the app root. Persist only managed, relative names for crash recovery.
  String? copyAlias(String uri, String? original) {
    final path = _paths(uri, root).firstOrNull;
    if (path == null || path == original) return null;
    final base = p.isWithin(root, path) ? root : realRoot;
    return p.isWithin(base, path) ? p.relative(path, from: base) : null;
  }
}

_AttachmentReferences _readReferences(
  Database database,
  bool includeMessages,
  String root, {
  bool kindsOnly = false,
  _AttachmentSelection? selection,
}) {
  final result = _AttachmentReferences();
  final appearance = result.appearance;
  void add(Set<String> target, Object? value) {
    if (value is String && value.trim().isNotEmpty) target.add(value.trim());
  }

  for (final row in database.select('SELECT payload FROM assistant_rows')) {
    final payload = jsonDecode(row['payload'] as String) as Map;
    add(appearance, payload['avatar']);
    add(appearance, payload['background']);
  }
  for (final row in database.select('SELECT payload FROM provider_rows')) {
    final payload = jsonDecode(row['payload'] as String) as Map;
    if (payload['avatarType'] == 'file') {
      add(appearance, payload['avatarValue']);
    }
    final overrides = payload['modelOverrides'];
    if (overrides is Map) {
      for (final override in overrides.values) {
        final avatar = AvatarConfig.fromJson(
          override is Map ? override['avatar'] : null,
        );
        if (avatar?.type == AvatarType.file) add(appearance, avatar!.value);
      }
    }
  }
  for (final row in database.select(
    'SELECT payload FROM search_service_rows',
  )) {
    final payload = jsonDecode(row['payload'] as String) as Map;
    final avatar = AvatarConfig.fromJson(payload['avatar']);
    if (avatar?.type == AvatarType.file) add(appearance, avatar!.value);
  }
  for (final row in database.select(
    "SELECT key, value FROM preference_rows "
    "WHERE key IN ('avatar_value', 'mcp_presentation_v1')",
  )) {
    final value = jsonDecode(row['value'] as String);
    if (row['key'] == 'avatar_value') {
      add(appearance, value);
    } else if (value is String) {
      final presentation = McpPresentation.fromJson(
        jsonDecode(value) as Map<String, dynamic>,
      );
      for (final server in presentation.servers.values) {
        final icon = server.icon;
        if (icon?.type == McpIconType.file) {
          add(
            appearance,
            'kelivo-file:///avatars/${Uri.encodeComponent(icon!.value)}',
          );
        }
      }
    }
  }

  if (includeMessages) {
    result.fileSessions.addAll(
      decodeSharedFileSessions(
        database
            .select(sharedFileSessionsSql)
            .map((row) => (row['id'] as String, row['parent'])),
      ),
    );
    if (!kindsOnly) {
      result.hasActiveGenerations = database
          .select('SELECT 1 FROM message_rows WHERE is_streaming = 1 LIMIT 1')
          .isNotEmpty;
    }
    void associate(String uri, String id, String title) {
      result.conversations.putIfAbsent(uri, () => {})[id] = title;
    }

    // Read every version and fork one row at a time. Tool payloads can be large.
    final parts = database.prepare(
      selection != null
          ? "SELECT p.part_id, p.kind, $attachmentReferencePayloadSql AS payload, p.conversation_id, '' AS title "
                "FROM message_part_rows p WHERE ${AttachmentLookupIndex.selectedParts}"
          : kindsOnly
          ? 'SELECT p.kind, $attachmentReferencePayloadSql AS payload, p.conversation_id FROM message_part_rows p NOT INDEXED WHERE ${AttachmentLookupIndex.parts}'
          : 'SELECT p.kind, $attachmentReferencePayloadSql AS payload, m.conversation_id, c.title '
                'FROM message_part_rows p NOT INDEXED JOIN message_rows m ON m.id = p.revision_id '
                'JOIN conversation_rows c ON c.id = m.conversation_id '
                'WHERE ${AttachmentLookupIndex.parts}',
    );
    try {
      final rows = parts.selectCursor(
        selection == null ? [] : [selection.keys],
      );
      while (rows.moveNext()) {
        final row = rows.current;
        final raw = row['payload'] as String;
        Object? payload = raw;
        if (row['kind'] != 'text' && row['kind'] != 'reasoning') {
          try {
            payload = jsonDecode(raw);
          } on FormatException {
            // A malformed attachment cannot establish a trustworthy unused set.
            if (row['kind'] == 'image' || row['kind'] == 'file') {
              if (kindsOnly) continue;
              rethrow;
            }
          }
        }
        final uris = row['kind'] == 'text'
            ? markdownImageSources(
                MarkdownMediaSanitizer.withoutImageBytes(raw),
                includeLinks: true,
              ).where((uri) => !uri.startsWith('data:')).toSet()
            : row['kind'] == 'tool_call'
            ? storageToolAttachmentUris(
                payload,
                root,
                row['conversation_id'] as String,
              ).toSet()
            : _uris(payload).toSet();
        final id = row['conversation_id'] as String;
        final byKind = row['kind'] == 'tool_call' ? result.tools : result.chat;
        for (final uri in uris) {
          final path = resolveStorageSessionReference(
            uri,
            id,
            root,
            fileSessions: result.fileSessions,
          );
          if (selection != null) {
            if (!selection.matches(path)) continue;
            selection.partIds.add(row['part_id'] as int);
          }
          byKind.add(path);
          if (!kindsOnly) associate(path, id, row['title'] as String);
        }
      }
    } finally {
      parts.close();
    }
    // A native Responses result may carry alternate image fields that aren't
    // shown as message attachments. Only pull the small list of owned files.
    if (selection == null || selection.includesImages) {
      final native = database.prepare(r'''
      SELECT c.id, c.title, f.value AS uri FROM provider_artifact_rows a
      JOIN conversation_rows c ON c.id = a.conversation_id
      JOIN json_each(CASE WHEN instr(a.payload, '"imageFiles":') > 0
        AND json_valid(a.payload) THEN a.payload ELSE '{}' END, '$.imageFiles') f
      WHERE a.kind='responses_turn' AND f.type='text'
    ''');
      try {
        final rows = native.selectCursor();
        while (rows.moveNext()) {
          final row = rows.current;
          final uri = row['uri'] as String;
          if (selection != null && !selection.matches(uri)) continue;
          final parts = KelivoFileUri.decodeToSegments(uri);
          if (parts == null ||
              parts.length != 2 ||
              parts.first != 'images' ||
              StorageImageKind.fromLocation('images', parts.last) !=
                  StorageImageKind.chat) {
            continue;
          }
          result.chat.add(uri);
          if (!kindsOnly) {
            associate(uri, row['id'] as String, row['title'] as String);
          }
        }
      } finally {
        native.close();
      }
    }
    if (kindsOnly) return result;
    final assets = database.prepare(
      selection == null
          ? 'SELECT a.path, a.thumbnail_path, c.id, c.title FROM asset_rows a '
                'JOIN message_asset_rows r ON r.asset_id = a.id '
                'JOIN conversation_rows c ON c.id = r.conversation_id'
          : "SELECT a.path, a.thumbnail_path, r.conversation_id AS id, '' AS title "
                'FROM asset_rows a CROSS JOIN message_asset_rows r ON r.asset_id = a.id '
                'WHERE ${AttachmentLookupIndex.selectedAssets}',
    );
    try {
      final rows = assets.selectCursor(
        selection == null ? [] : [selection.keys],
      );
      while (rows.moveNext()) {
        final row = rows.current;
        for (final uri in [
          row['path'],
          row['thumbnail_path'],
        ].whereType<String>()) {
          if (selection != null && !selection.matches(uri)) continue;
          associate(uri, row['id'] as String, row['title'] as String);
        }
      }
    } finally {
      assets.close();
    }
    if (selection == null) {
      for (final row in database.select(
        'SELECT a.path, a.extras_json, g.not_before FROM asset_gc_rows g '
        'JOIN asset_rows a ON a.id = g.asset_id',
      )) {
        for (final path in [
          row['path'] as String,
          ...assetLocalPaths(row['extras_json'] as String),
        ]) {
          result.pending[path] = row['not_before'] as int;
        }
      }
    }
    for (final row in database.select(
      "SELECT kind, id, payload FROM extension_entity_rows "
      "WHERE kind IN ('composerDraft', 'composerPrivateFile')",
    )) {
      if (row['kind'] == 'composerPrivateFile') {
        result.protected.add(row['id'] as String);
      } else {
        for (final uri in _uris(jsonDecode(row['payload'] as String))) {
          result.protected.add(
            resolveStorageSessionReference(
              uri,
              row['id'] as String,
              root,
              fileSessions: result.fileSessions,
            ),
          );
        }
      }
    }
  }
  return result;
}
