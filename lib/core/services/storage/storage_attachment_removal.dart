part of 'storage_attachment_usage.dart';

class ChatAttachmentRemoval {
  const ChatAttachmentRemoval(
    this.paths,
    this.changedRevisions, {
    this.conversations = const {},
    this.copiesPending = false,
    this.frozen = false,
  });
  static const retained = ChatAttachmentRemoval({}, {});
  final Set<String> paths, changedRevisions, conversations;
  final bool copiesPending, frozen;
  bool get deleted => paths.isNotEmpty;
}

class StorageAttachmentRemovalPreview {
  const StorageAttachmentRemovalPreview(this.count, this.conversations);
  final int count;
  final Set<String> conversations;
}

typedef StorageAttachmentFile = ({
  String path,
  bool isImage,
  int bytes,
  DateTime modifiedAt,
  int? changeStamp,
});
typedef _AttachmentReview = ({
  StorageAttachmentRemovalPreview preview,
  SendPort reply,
});
typedef _PartEdit = ({int id, String revision, String kind, String payload});

const _attachmentRoots = ['upload', 'images', 'avatars'];

class _RemovalTarget {
  _RemovalTarget(this.file, this.realPath, this.owners);
  final StorageAttachmentFile file;
  final String realPath;
  final Set<String> owners;

  bool get unchanged {
    final source = File(file.path);
    final stat = source.statSync();
    return stat.type == FileSystemEntityType.file &&
        stat.size == file.bytes &&
        stat.modified == file.modifiedAt &&
        file.changeStamp != null &&
        storageFileChangeStamp(source, stat) == file.changeStamp &&
        p.equals(source.resolveSymbolicLinksSync(), realPath);
  }
}

Map<String, _RemovalTarget> _removalTargets(
  String root,
  Database db,
  List<StorageAttachmentFile> files,
  TransientAttachmentSnapshot transient,
  _AttachmentSelection selection,
) {
  if (transient.generationActive) return {};
  final usage = StorageAttachmentUsage._(
    root,
    _readReferences(db, true, root, selection: selection),
  );
  if (usage._references.hasActiveGenerations) return {};
  final live = StorageAttachmentUsage._(root, _AttachmentReferences())
    ..includeConversations(transient.resolve());
  final realRoot = selection.realRoot;
  final targets = <String, _RemovalTarget>{};
  for (final file in files) {
    final path = file.path;
    if (!_attachmentRoots.any((dir) => p.isWithin(p.join(root, dir), path))) {
      continue;
    }
    final real = p.join(realRoot, p.relative(path, from: root));
    final names = {p.normalize(path), real};
    if (names.any(
      (name) =>
          live.isInUse(name) ||
          usage._appearance.contains(name) ||
          usage._protected.contains(name),
    )) {
      continue;
    }
    final owners = {
      for (final name in names) ...usage.conversationsFor(name).keys,
    };
    if (owners.isNotEmpty) {
      final kind = usage.kindFor(path, realPath: real);
      if (kind != StorageImageKind.chat && kind != StorageImageKind.tool) {
        continue;
      }
    }
    final target = _RemovalTarget(file, real, owners);
    if (target.unchanged) targets[path] = target;
  }
  final busy = {
    for (final row in db.select(
      r"SELECT id FROM extension_entity_rows WHERE kind='contextCompressionTask' "
      r"AND json_extract(payload,'$.phase') IN ('waiting','preparing','summarizing','merging','review','applying')",
    ))
      row['id'] as String,
  };
  if (busy.isNotEmpty) {
    targets.removeWhere((_, target) => target.owners.any(busy.contains));
  }
  return targets;
}

Future<ChatAttachmentRemoval?> removeStoredChatAttachments(
  List<StorageAttachmentFile> files, {
  required String deletedLabel,
  required Future<bool> Function(StorageAttachmentRemovalPreview) confirm,
}) async {
  if (files.isEmpty) return ChatAttachmentRemoval.retained;
  final root = (await AppDirectories.getContentDirectory()).path;
  final databasePath = p.join(
    (await AppDirectories.getAppDataDirectory()).path,
    AppDatabase.databaseFileName,
  );
  final port = ReceivePort();
  final worker = _startAttachmentRemoval(
    root: root,
    databasePath: databasePath,
    files: files,
    transient: AttachmentFileLock.captureTransient(),
    deletedLabel: deletedLabel,
    reviewPort: port.sendPort,
  );
  AttachmentFileLock? lease;
  try {
    final request = await Future.any<_AttachmentReview?>([
      port.cast<_AttachmentReview>().first,
      worker.then((_) => null),
    ]);
    if (request != null) {
      TransientAttachmentSnapshot? snapshot;
      try {
        if (await confirm(request.preview)) {
          lease = await AttachmentFileLock.acquire();
          snapshot = AttachmentFileLock.captureTransient();
        }
      } finally {
        request.reply.send(snapshot);
      }
    }
    final result = await worker;
    if (result != null &&
        result.deleted &&
        !await cleanRemovedAttachmentCopies(root, databasePath)) {
      return ChatAttachmentRemoval(
        result.paths,
        result.changedRevisions,
        conversations: result.conversations,
        copiesPending: true,
      );
    }
    return result;
  } finally {
    port.close();
    lease?.release();
  }
}

/// Keep this connection (but no transaction or attachment lease) across the
/// confirmation dialog. SQLite data_version is only comparable on one connection.
Future<ChatAttachmentRemoval?> _startAttachmentRemoval({
  required String root,
  required String databasePath,
  required List<StorageAttachmentFile> files,
  required TransientAttachmentSnapshot transient,
  required String deletedLabel,
  required SendPort reviewPort,
}) => Isolate.run(() async {
  if (!File(databasePath).existsSync()) return ChatAttachmentRemoval.retained;
  final db = sqlite3.open(databasePath, mode: OpenMode.readWrite);
  try {
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA busy_timeout = 5000');
    if (transient.generationActive ||
        db
            .select('SELECT 1 FROM message_rows WHERE is_streaming = 1 LIMIT 1')
            .isNotEmpty) {
      return ChatAttachmentRemoval.retained;
    }
    final selection = await _AttachmentSelection.create(
      root,
      files.map((e) => e.path),
    );
    AttachmentLookupIndex.ensureInstalled(db);
    int version() =>
        db.select('PRAGMA data_version').single.values.first as int;
    db.execute('BEGIN');
    final listedVersion = version();
    final listed = _removalTargets(root, db, files, transient, selection);
    var edits = _planAttachmentEdits(db, root, listed, deletedLabel, selection);
    final approvedOwners = edits.affectedByPath;
    db.execute('COMMIT');
    if (listed.isEmpty) {
      return ChatAttachmentRemoval({}, {}, frozen: edits.frozen);
    }
    final reply = ReceivePort();
    final TransientAttachmentSnapshot? current;
    try {
      reviewPort.send((
        preview: StorageAttachmentRemovalPreview(listed.length, {
          for (final owners in approvedOwners.values) ...owners,
        }),
        reply: reply.sendPort,
      ));
      current = await reply.first as TransientAttachmentSnapshot?;
    } finally {
      reply.close();
    }
    if (current == null) return null;
    if (current.generationActive || !_finishAttachmentRemoval(db, root)) {
      return ChatAttachmentRemoval.retained;
    }
    db.execute('BEGIN');
    final before = version();
    if (before != listedVersion) selection.partIds.clear();
    final targets = before == listedVersion
        ? Map.of(listed)
        : _removalTargets(root, db, files, current, selection);
    final live = StorageAttachmentUsage._(root, _AttachmentReferences())
      ..includeConversations(current.resolve());
    targets.removeWhere(
      (path, target) =>
          listed[path]?.owners.containsAll(target.owners) != true ||
          !target.unchanged ||
          live.isInUse(path) ||
          live.isInUse(target.realPath),
    );
    if (targets.isEmpty) return ChatAttachmentRemoval.retained;
    if (before != listedVersion ||
        targets.length != listed.length ||
        !_replacementsValid(edits.assets, checkContent: true)) {
      edits = _planAttachmentEdits(db, root, targets, deletedLabel, selection);
      final size = targets.length;
      targets.removeWhere(
        (path, _) => !(approvedOwners[path] ?? const <String>{}).containsAll(
          edits.affectedByPath[path] ?? const <String>{},
        ),
      );
      if (targets.length != size) {
        edits = _planAttachmentEdits(
          db,
          root,
          targets,
          deletedLabel,
          selection,
        );
      }
    }
    if (targets.isEmpty) {
      return ChatAttachmentRemoval({}, {}, frozen: edits.frozen);
    }
    return _commitAttachmentRemoval(db, root, targets, edits, before, version);
  } finally {
    db.close();
  }
});

typedef _AttachmentEdits = ({
  List<_PartEdit> parts,
  List<({String revision, String payload})> artifacts,
  List<_AssetEdit> assets,
  Map<String, Set<String>> affectedByPath,
  Set<String> copyAliases,
  bool frozen,
});

// Called in one read snapshot. Remove protected paths from the same inventory
// used to build the confirmation and its edits.
_AttachmentEdits _planAttachmentEdits(
  Database db,
  String root,
  Map<String, _RemovalTarget> targets,
  String deletedLabel,
  _AttachmentSelection selection,
) {
  if (targets.isEmpty) {
    return (
      parts: [],
      artifacts: [],
      assets: [],
      affectedByPath: {},
      copyAliases: {},
      frozen: false,
    );
  }
  final owners = {for (final target in targets.values) ...target.owners};
  final names = jsonEncode(owners.toList());
  final byPath = {
    for (final target in targets.values)
      for (final name in [target.file.path, target.realPath])
        p.canonicalize(name): target.file.path,
  };
  final matched = <String, String?>{};
  String? match(String uri) {
    if (uri.startsWith('data:') ||
        uri.startsWith('http:') ||
        uri.startsWith('https:')) {
      return null;
    }
    if (matched.containsKey(uri)) return matched[uri];
    for (final name in _paths(uri, root)) {
      final path = byPath[p.canonicalize(name)];
      if (path != null) return matched[uri] = path;
    }
    return matched[uri] = null;
  }

  final contextByChat = <String, List<List<ContextOperation>>>{};
  if (owners.isNotEmpty) {
    for (final row in db.select(
      r"SELECT e.id,e.payload FROM extension_entity_rows e WHERE e.kind=? AND (e.id IN (SELECT value FROM json_each(?)) OR "
      r"(instr(e.payload,'nativeSourceConversationId')>0 AND EXISTS(SELECT 1 FROM json_each(e.payload) op WHERE "
      r"json_extract(op.value,'$.compressionDetails.nativeSourceConversationId') IN (SELECT value FROM json_each(?)))))",
      [ContextOperation.entityKind, names, names],
    )) {
      final operations = [
        for (final value in jsonDecode(row['payload'] as String) as List)
          ContextOperation.fromJson(value as Map<String, dynamic>),
      ];
      if (!operations.any(
        (op) => !op.revoked && (op.isNative || op.carried != null),
      )) {
        continue;
      }
      for (final owner in {
        row['id'] as String,
        for (final op in operations) ?op.nativeSourceConversationId,
      }) {
        contextByChat.putIfAbsent(owner, () => []).add(operations);
      }
    }
  }
  final edits = <_PartEdit>[];
  final artifactEdits = <({String revision, String payload})>[];
  final affectedByPath = <String, Set<String>>{};
  final revisionsByPath = <String, Set<String>>{},
      groupsByPath = <String, Set<String>>{};
  void collectEdits({required bool checkFrozen}) {
    edits.clear();
    artifactEdits.clear();
    affectedByPath.clear();
    if (owners.isEmpty || targets.isEmpty) return;
    void recordOwners(
      Set<String> hits,
      String revision,
      String chat,
      String group,
    ) {
      for (final path in hits) {
        affectedByPath.putIfAbsent(path, () => {}).add(chat);
        if (!checkFrozen) continue;
        revisionsByPath.putIfAbsent(path, () => {}).add(revision);
        groupsByPath.putIfAbsent(path, () => {}).add(group);
      }
    }

    if (selection.includesImages) {
      for (final row in db.select(
        "SELECT a.payload, a.revision_id, a.conversation_id, coalesce(m.group_id,m.id) AS group_id "
        "FROM provider_artifact_rows a JOIN message_rows m ON m.id=a.revision_id "
        "WHERE a.kind='responses_turn' AND a.conversation_id IN (SELECT value FROM json_each(?)) "
        """AND instr(a.payload,'"imageFiles":')>0 AND json_valid(a.payload)""",
        [names],
      )) {
        final hits = <String>{};
        bool selected(String uri) {
          final path = match(uri);
          if (path == null || !targets.containsKey(path)) return false;
          hits.add(path);
          return true;
        }

        final next = detachResponsesImages(
          row['payload'] as String,
          selected,
          (text) => _removeMarkdownAttachment(text, selected, deletedLabel),
        );
        if (next == null) continue;
        final revision = row['revision_id'] as String;
        recordOwners(
          hits,
          revision,
          row['conversation_id'] as String,
          row['group_id'] as String,
        );
        artifactEdits.add((revision: revision, payload: next));
      }
    }
    final statement = db.prepare(
      'SELECT p.part_id,p.revision_id,p.conversation_id,p.kind,p.payload,coalesce(m.group_id,m.id) AS group_id FROM message_part_rows p '
      'JOIN message_rows m ON m.id=p.revision_id WHERE p.part_id IN (SELECT value FROM json_each(?))',
    );
    try {
      final rows = statement.selectCursor([
        jsonEncode(selection.partIds.toList()),
      ]);
      while (rows.moveNext()) {
        final row = rows.current;
        final hits = <String>{};
        final part = _detachAttachment(
          row['kind'] as String,
          row['payload'] as String,
          (uri) {
            final path = match(uri);
            if (path == null || !targets.containsKey(path)) return false;
            hits.add(path);
            return true;
          },
          deletedLabel,
        );
        if (part == null) continue;
        final revision = row['revision_id'] as String;
        recordOwners(
          hits,
          revision,
          row['conversation_id'] as String,
          row['group_id'] as String,
        );
        edits.add((
          id: row['part_id'] as int,
          revision: revision,
          kind: part.kind,
          payload: part.encodePayload(),
        ));
      }
    } finally {
      statement.close();
    }
  }

  collectEdits(checkFrozen: contextByChat.isNotEmpty);
  final frozen = <String>{};
  for (final entry in revisionsByPath.entries) {
    final target = targets[entry.key]!;
    if (target.owners
        .expand((id) => contextByChat[id] ?? const <List<ContextOperation>>[])
        .any(
          (ops) => _hasFrozenAttachmentSource(
            ops,
            groupsByPath[entry.key]!,
            entry.value,
            target.file,
          ),
        )) {
      frozen.add(entry.key);
    }
  }
  for (final path in frozen) {
    targets.remove(path);
  }
  final blocked = <String>{};
  List<_AssetEdit> assetChanges() => _assetEdits(
    db,
    root,
    selection,
    (uri) => targets.containsKey(match(uri)),
    (uri) => blocked.add(match(uri)!),
  );
  var assetEdits = assetChanges();
  if (blocked.isNotEmpty) {
    for (final path in blocked) {
      targets.remove(path);
    }
    assetEdits = assetChanges();
  }
  if (frozen.isNotEmpty || blocked.isNotEmpty) collectEdits(checkFrozen: false);
  return (
    parts: edits,
    artifacts: artifactEdits,
    assets: assetEdits,
    affectedByPath: affectedByPath,
    // Session indexes use the original message spelling. Capture that spelling
    // before staging removes the path a symlink or Unicode alias resolves to.
    copyAliases: {
      for (final entry in matched.entries)
        if (targets.containsKey(entry.value))
          ?selection.copyAlias(entry.key, entry.value),
    },
    frozen: frozen.isNotEmpty,
  );
}

ChatAttachmentRemoval _commitAttachmentRemoval(
  Database db,
  String root,
  Map<String, _RemovalTarget> targets,
  _AttachmentEdits edits,
  int before,
  int Function() version,
) {
  db.execute('COMMIT');
  db.execute('BEGIN IMMEDIATE');
  if (version() != before ||
      targets.values.any((t) => !t.unchanged) ||
      !_replacementsValid(edits.assets)) {
    return ChatAttachmentRemoval.retained;
  }
  final receipts = [
    for (final path in targets.keys)
      {'token': const Uuid().v4(), 'source': p.relative(path, from: root)},
  ];
  for (final item in receipts) {
    if (FileSystemEntity.typeSync(
          _removalStage(root, item['token']!).path,
          followLinks: false,
        ) !=
        FileSystemEntityType.notFound) {
      return ChatAttachmentRemoval.retained;
    }
  }
  // Persist the original destinations before any rename. A committed receipt
  // contains only tokens, so startup can distinguish rollback from cleanup.
  db.execute('INSERT INTO chat_storage_meta_rows(key,value) VALUES (?,?)', [
    ChatStorageMetaKeys.pendingImageRemoval,
    _encodeRemovalReceipt(receipts),
  ]);
  db.execute('COMMIT');
  db.execute('BEGIN IMMEDIATE');
  if (version() != before ||
      targets.values.any((t) => !t.unchanged) ||
      !_replacementsValid(edits.assets)) {
    return ChatAttachmentRemoval.retained;
  }
  final changed = <String>{};
  try {
    for (final item in receipts) {
      File(
        p.join(root, item['source']!),
      ).renameSync(_removalStage(root, item['token']!).path);
    }
    final now = DateTime.now().microsecondsSinceEpoch;
    for (final edit in edits.parts) {
      db.execute(
        'UPDATE message_part_rows SET kind=?, payload=?, updated_at=max(updated_at,?) WHERE part_id=?',
        [edit.kind, edit.payload, now, edit.id],
      );
      changed.add(edit.revision);
    }
    for (final edit in edits.artifacts) {
      db.execute(
        "UPDATE provider_artifact_rows SET payload=?, updated_at=max(updated_at,?) WHERE revision_id=? AND kind='responses_turn'",
        [edit.payload, now, edit.revision],
      );
      changed.add(edit.revision);
    }
    if (changed.isNotEmpty) {
      final ids = jsonEncode(changed.toList());
      // Frozen prompts can replay extracted text or a Markdown destination
      // even after its file is gone. Rebuild only affected turns on next send.
      db.execute(
        'DELETE FROM message_prompt_rows WHERE revision_id IN (SELECT value FROM json_each(?))',
        [ids],
      );
      db.execute(
        'UPDATE message_rows SET updated_at=max(updated_at,?) WHERE id IN (SELECT value FROM json_each(?))',
        [now, ids],
      );
      db.execute(
        'INSERT OR IGNORE INTO asset_reference_dirty_rows(revision_id) SELECT value FROM json_each(?)',
        [ids],
      );
    }
    if (!_replacementsValid(edits.assets)) {
      db.execute('ROLLBACK');
      _finishAttachmentRemoval(db, root);
      return ChatAttachmentRemoval.retained;
    }
    for (final edit in edits.assets) {
      if (edit.primary == null) {
        db.execute('DELETE FROM asset_rows WHERE id=?', [edit.id]);
      } else {
        db.execute(
          'UPDATE asset_rows SET path=?,extras_json=?,thumbnail_path=? WHERE id=?',
          [edit.primary, edit.extras, edit.thumbnail, edit.id],
        );
      }
    }
    final previous = db.select(
      'SELECT value FROM chat_storage_meta_rows WHERE key=?',
      [ChatStorageMetaKeys.pendingImageCopies],
    );
    final copies = <String>{
      if (previous.isNotEmpty)
        ...(jsonDecode(previous.single['value'] as String) as List)
            .cast<String>(),
      for (final item in receipts) item['source']!,
      ...edits.copyAliases,
    };
    db.execute(
      'INSERT OR REPLACE INTO chat_storage_meta_rows(key,value) VALUES (?,?)',
      [ChatStorageMetaKeys.pendingImageCopies, jsonEncode(copies.toList())],
    );
    db.execute('UPDATE chat_storage_meta_rows SET value=? WHERE key=?', [
      _encodeRemovalReceipt([
        for (final item in receipts) {'token': item['token']!},
      ]),
      ChatStorageMetaKeys.pendingImageRemoval,
    ]);
    db.execute('COMMIT');
  } catch (_) {
    db.execute('ROLLBACK');
    _finishAttachmentRemoval(db, root);
    rethrow;
  }
  _finishAttachmentRemoval(db, root);
  return ChatAttachmentRemoval(
    targets.keys.toSet(),
    changed,
    conversations: {
      for (final owners in edits.affectedByPath.values) ...owners,
    },
  );
}

// One durable intent covers the whole transaction, including a single photograph.
String _encodeRemovalReceipt(List<Map<String, Object?>> files) => jsonEncode({
  ...files.first,
  if (files.length > 1) 'additional': files.sublist(1),
});

File _removalStage(String root, String token) =>
    File(p.join(root, '.kelivo-pending-chat-image-$token'));

Future<void> recoverStoredChatAttachmentRemoval(String root) =>
    AttachmentFileLock.synchronized(() async {
      final path = p.join(
        (await AppDirectories.getAppDataDirectory()).path,
        AppDatabase.databaseFileName,
      );
      await Isolate.run(() {
        final db = sqlite3.open(path, mode: OpenMode.readWrite);
        try {
          db.execute('PRAGMA busy_timeout = 5000');
          _finishAttachmentRemoval(db, root);
        } finally {
          db.close();
        }
      });
      await cleanRemovedAttachmentCopies(root, path);
    });

/// The copy sweep is retryable after a failed directory read or an interrupted
/// run. It must not unlink new session copies if a source has been restored.
Future<bool> cleanRemovedAttachmentCopies(
  String root,
  String databasePath,
) async {
  try {
    final sources = await Isolate.run(() {
      final db = sqlite3.open(databasePath, mode: OpenMode.readOnly);
      try {
        final rows = db.select(
          'SELECT value FROM chat_storage_meta_rows WHERE key=?',
          [ChatStorageMetaKeys.pendingImageCopies],
        );
        if (rows.isEmpty) return <String>{};
        return (jsonDecode(rows.single['value'] as String) as List)
            .cast<String>()
            .toSet();
      } finally {
        db.close();
      }
    });
    if (sources.isEmpty) return true;
    final realRoot = await Directory(root).resolveSymbolicLinks();
    final missing = <String>{};
    for (final relative in sources) {
      final path = p.normalize(p.join(root, relative));
      if (!p.isAbsolute(relative) &&
          _attachmentRoots.any((d) => p.isWithin(p.join(root, d), path)) &&
          await FileSystemEntity.type(path) == FileSystemEntityType.notFound) {
        missing.add(path);
        if (realRoot != root) missing.add(p.join(realRoot, relative));
      }
    }
    if (missing.isNotEmpty) {
      await deleteSessionAttachmentCopies(
        missing,
        sessionsDirectory: await AppDirectories.getSessionsDirectory(),
      );
    }
    await Isolate.run(() {
      final db = sqlite3.open(databasePath, mode: OpenMode.readWrite);
      try {
        db.execute('PRAGMA busy_timeout = 5000');
        db.execute('BEGIN IMMEDIATE');
        db.execute(
          'UPDATE chat_storage_meta_rows SET value=(SELECT json_group_array(value) FROM json_each(chat_storage_meta_rows.value) '
          'WHERE value NOT IN (SELECT value FROM json_each(?))) WHERE key=?',
          [
            jsonEncode(sources.toList()),
            ChatStorageMetaKeys.pendingImageCopies,
          ],
        );
        db.execute(
          "DELETE FROM chat_storage_meta_rows WHERE key=? AND value='[]'",
          [ChatStorageMetaKeys.pendingImageCopies],
        );
        db.execute('COMMIT');
      } finally {
        db.close();
      }
    });
    return true;
  } on Exception {
    // The original is already gone. Keep the receipt for asset maintenance.
    return false;
  }
}

/// Hold the writer lock while consuming a receipt, including across processes.
/// A changed or externally occupied destination is never overwritten.
bool _finishAttachmentRemoval(Database db, String root) {
  db.execute('BEGIN IMMEDIATE');
  try {
    final rows = db.select(
      'SELECT value FROM chat_storage_meta_rows WHERE key=?',
      [ChatStorageMetaKeys.pendingImageRemoval],
    );
    if (rows.isEmpty) return true;
    final receipt =
        jsonDecode(rows.single['value'] as String) as Map<String, dynamic>;
    final additional = receipt.remove('additional') as List? ?? const [];
    final items = [receipt, ...additional.cast<Map<String, dynamic>>()];
    final pending = [
      for (final item in items)
        if (!_recoverAttachmentFile(root, item)) item,
    ];
    if (pending.isEmpty) {
      db.execute('DELETE FROM chat_storage_meta_rows WHERE key=?', [
        ChatStorageMetaKeys.pendingImageRemoval,
      ]);
    } else if (pending.length != items.length) {
      db.execute('UPDATE chat_storage_meta_rows SET value=? WHERE key=?', [
        _encodeRemovalReceipt(pending),
        ChatStorageMetaKeys.pendingImageRemoval,
      ]);
    }
    return pending.isEmpty;
  } finally {
    db.execute('COMMIT');
  }
}

bool _recoverAttachmentFile(String root, Map<String, Object?> item) {
  final token = item['token'];
  if (token is! String || !Uuid.isValidUUID(fromString: token)) return false;
  try {
    final stage = _removalStage(root, token);
    final type = FileSystemEntity.typeSync(stage.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return true;
    if (type != FileSystemEntityType.file) return false;
    final source = item['source'];
    if (source == null) {
      stage.deleteSync();
    } else {
      if (source is! String || p.isAbsolute(source)) return false;
      final path = p.normalize(p.join(root, source));
      if (!_attachmentRoots.any((dir) => p.isWithin(p.join(root, dir), path)) ||
          FileSystemEntity.typeSync(path, followLinks: false) !=
              FileSystemEntityType.notFound ||
          !p.equals(
            Directory(p.dirname(path)).resolveSymbolicLinksSync(),
            p.join(
              Directory(root).resolveSymbolicLinksSync(),
              p.relative(p.dirname(path), from: root),
            ),
          )) {
        return false;
      }
      stage.renameSync(path);
    }
    return true;
  } on FileSystemException {
    return false;
  }
}

bool _hasFrozenAttachmentSource(
  List<ContextOperation> operations,
  Set<String> groups,
  Set<String> revisions,
  StorageAttachmentFile file,
) {
  // An imported native summary retains the frozen wire but drops its original
  // group IDs. Compare actual pixels only when this provenance is ambiguous.
  final image = File(file.path);
  String? encoded;
  bool hasPixels(Map<String, dynamic> wire) {
    final content = wire[nativeCompactionPartsField(wire)];
    if (content is! List) return false;
    for (final part in content) {
      if (part is! Map || part['type'] != 'input_image') continue;
      final url = part['image_url'];
      if (url is! String || !url.startsWith('data:')) continue;
      final comma = url.indexOf(',');
      if (comma < 0 ||
          url.length - comma - 1 != ((image.lengthSync() + 2) ~/ 3) * 4) {
        continue;
      }
      encoded ??= base64Encode(image.readAsBytesSync());
      if (url.startsWith(encoded!, comma + 1)) return true;
    }
    return false;
  }

  final affected = ContextHistory.affectedOperations(
    operations,
    changedGroups: groups,
  );
  for (final op in operations) {
    if (op.revoked) continue;
    if (op.isNative && affected.contains(op.id)) return true;
    if (file.isImage &&
        op.isImportedNative &&
        op.nativePayload!.output.any(hasPixels)) {
      return true;
    }
    if (op.carried?.items.any(
          (item) =>
              revisions.contains(item.sourceMessageId) &&
              ((!file.isImage && item.attachmentCount > 0) ||
                  item.imageHandles.isNotEmpty ||
                  (item.wire?['content'] is List &&
                      (item.wire!['content'] as List).any(
                        (part) => part is Map && part['type'] == 'input_image',
                      ))),
        ) ==
        true) {
      return true;
    }
  }
  return false;
}

typedef _Replacement = ({
  String path,
  String real,
  FileStat stat,
  int changeStamp,
  String digest,
});
typedef _AssetEdit = ({
  String id,
  String? primary,
  _Replacement? replacement,
  String? extras,
  String? thumbnail,
});

bool _replacementsValid(List<_AssetEdit> edits, {bool checkContent = false}) {
  for (final edit in edits) {
    final saved = edit.replacement;
    if (saved == null) continue;
    try {
      final file = File(saved.path), stat = file.statSync();
      if (stat.type != FileSystemEntityType.file ||
          !p.equals(file.resolveSymbolicLinksSync(), saved.real) ||
          stat.size != saved.stat.size ||
          stat.modified != saved.stat.modified ||
          storageFileChangeStamp(file, stat) != saved.changeStamp ||
          checkContent && digestBackupFile(file).sha256 != saved.digest) {
        return false;
      }
    } on FileSystemException {
      return false;
    }
  }
  return true;
}

List<_AssetEdit> _assetEdits(
  Database db,
  String root,
  _AttachmentSelection selection,
  bool Function(String) matches,
  void Function(String) keepPrimary,
) {
  final edits = <_AssetEdit>[];
  // Asset IDs identify content. Two independent upload paths may share one ID.
  final statement = db.prepare(
    'SELECT id,path,extras_json,thumbnail_path FROM asset_rows a '
    'WHERE ${AttachmentLookupIndex.selectedAssets}',
  );
  try {
    final rows = statement.selectCursor([selection.keys]);
    while (rows.moveNext()) {
      final row = rows.current;
      final id = row['id'] as String;
      final path = row['path'] as String;
      final extras = jsonDecode(row['extras_json'] as String) as Map;
      final aliases = (extras['localPaths'] as List? ?? const [])
          .cast<String>();
      final remaining = aliases.where((uri) => !matches(uri)).toList();
      final primaryRemoved = matches(path);
      final thumbnail = row['thumbnail_path'] as String?;
      final thumbnailRemoved = thumbnail != null && matches(thumbnail);
      if (!primaryRemoved &&
          remaining.length == aliases.length &&
          !thumbnailRemoved) {
        continue;
      }
      if (primaryRemoved && remaining.isEmpty) {
        edits.add((
          id: id,
          primary: null,
          replacement: null,
          extras: null,
          thumbnail: null,
        ));
        continue;
      }
      var primary = path;
      _Replacement? replacement;
      if (primaryRemoved) {
        // Hash only when another upload will become the primary for this
        // content ID. An independently replaced file is not a surviving copy.
        String? sourceDigest;
        final original = File(_paths(path, root).first);
        for (final uri in remaining) {
          try {
            final physical = _paths(uri, root).firstOrNull;
            if (physical == null) continue;
            final file = File(physical);
            final real = file.resolveSymbolicLinksSync();
            final stat = file.statSync();
            if (stat.type != FileSystemEntityType.file ||
                stat.size != original.lengthSync()) {
              continue;
            }
            final changeStamp = storageFileChangeStamp(file, stat);
            if (changeStamp == null) continue;
            sourceDigest ??= digestBackupFile(original).sha256;
            if (digestBackupFile(file).sha256 != sourceDigest) continue;
            primary = uri;
            replacement = (
              path: file.path,
              real: real,
              stat: stat,
              changeStamp: changeStamp,
              digest: sourceDigest,
            );
            break;
          } on FileSystemException {
            continue;
          }
        }
        if (replacement == null) {
          keepPrimary(path);
          continue;
        }
        remaining.remove(primary);
      }
      if (remaining.isEmpty) {
        extras.remove('localPaths');
      } else {
        extras['localPaths'] = remaining;
      }
      edits.add((
        id: id,
        primary: primary,
        replacement: replacement,
        extras: jsonEncode(extras),
        thumbnail: thumbnailRemoved ? null : thumbnail,
      ));
    }
  } finally {
    statement.close();
  }
  return edits;
}

MessagePart? _detachAttachment(
  String kind,
  String payload,
  bool Function(String) matches,
  String deletedLabel,
) {
  if (kind == 'text') {
    final text = _removeMarkdownAttachment(payload, matches, deletedLabel);
    return text == payload ? null : TextPart(text);
  }
  if (kind == 'image' || kind == 'file') {
    final part = jsonDecode(payload);
    if (part is! Map ||
        part['uri'] is! String ||
        !matches(part['uri'] as String)) {
      return null;
    }
    return kind == 'file'
        ? FilePart.deleted(part['name'] as String)
        : ImagePart.deleted;
  }
  // A tool's arguments and provider-signed history describe the original call.
  // Only the client-owned image results and their displayed Markdown change.
  final Object? event;
  try {
    event = jsonDecode(payload);
  } on FormatException {
    return null;
  }
  if (event is! Map<String, dynamic>) return null;
  var changed = false;
  final metadata = event['metadata'] is Map<String, dynamic>
      ? event['metadata'] as Map<String, dynamic>
      : <String, dynamic>{};
  final content = event['content'];
  var result = readMcpResultMetadata(metadata);
  final legacy =
      result == null && content is String && hasLegacyMcpImageEncoding(content);
  McpToolResult? envelope;
  if (legacy) {
    envelope = tryDecodeLegacyMcpToolResultEnvelope(content);
    result = mcpResultMetadata(
      envelope?.imageUris ?? parseToolResultImages(content).$2,
    );
  }
  if (result?['imageUris'] case final List images) {
    for (var i = 0; i < images.length; i++) {
      if (images[i] is String && matches(images[i] as String)) {
        // Preserve ordinals used by other images' pins and exclusions.
        images[i] = ImagePart.deleted.uri;
        changed = true;
      }
    }
  }
  final preview = browserPreviewImageFromToolEvent(event);
  if (preview != null && matches(preview)) {
    (metadata['browser'] as Map).remove('previewImage');
    changed = true;
  }
  if (content is String) {
    var body = content, prefix = '';
    final suffixStart = mcpImageSuffixOffset(result, content);
    if (envelope != null) {
      body = envelope.legacyBody!;
    } else if (suffixStart != null) {
      // Converted envelopes have a separate attachment list. Keep its source
      // boundary even when the caption ends inside a Markdown code block.
      final caption = content.substring(0, suffixStart);
      prefix = _removeMarkdownAttachment(caption, matches, deletedLabel);
      if (prefix != caption) changed = true;
      result![kMcpImageSuffixOffsetKey] = prefix.length;
      body = content.substring(suffixStart);
    } else if (event['name'] == 'browser' && content.startsWith('{')) {
      // Page JSON is an observation, even if its text contains Markdown.
      final newline = content.indexOf('\n');
      final end = newline < 0 ? content.length : newline;
      prefix = content.substring(0, end);
      body = content.substring(end);
    } else if (content.contains(String.fromCharCode(kMcpStructuredImageOpen))) {
      body = replaceLegacyMcpPrivateImageLines(
        content,
        (uri) => matches(uri) ? deletedLabel : null,
      );
      if (body != content) changed = true;
    }
    final next = _removeMarkdownAttachment(body, matches, deletedLabel);
    if (next != body) changed = true;
    if (changed) {
      if (envelope != null) result![kMcpImageSuffixOffsetKey] = next.length;
      event['content'] = envelope == null
          ? '$prefix$next'
          : [
              if (next.isNotEmpty) next,
              for (final uri in mcpResultImageUris(result))
                uri == ImagePart.deleted.uri
                    ? deletedLabel
                    : '![](${encodeMarkdownImageDestination(uri)})',
            ].join('\n');
    }
  }
  if (!changed) return null;
  if (result != null) {
    metadata[kMcpResultMetadataKey] = result;
    event['metadata'] = metadata;
  }
  return ToolCallPart(jsonEncode(event));
}

String _removeMarkdownAttachment(
  String text,
  bool Function(String) matches,
  String label,
) {
  if (!text.contains('[') && !text.contains('<')) return text;
  final document = MarkdownParser(
    inlineSyntaxes: const [LocalImagePathSyntax()],
  ).parse(text);
  final edits = <({int start, int end, String text})>[];
  void visit(MarkdownNode node) {
    final uri = switch (node) {
      ImageNode(:final destination) ||
      LinkNode(:final destination) => destination,
      HtmlElementNode(tag: 'img', :final attributes) => attributes['src'],
      HtmlElementNode(tag: 'a', :final attributes) => attributes['href'],
      _ => null,
    };
    if (uri != null && matches(uri)) {
      final span = node.span;
      final link =
          node is LinkNode || node is HtmlElementNode && node.tag == 'a';
      if (link &&
          node.children.isNotEmpty &&
          !(node is LinkNode && node.autolink) &&
          node.children.map(toPlainText).join() != uri) {
        // Strip only the link wrapper. Keep the authored caption, formatting
        // and any other picture nested inside, in their original source spans.
        final first = node.children.first.span.start,
            last = node.children.last.span.end;
        edits.add((start: span.start, end: first, text: ''));
        for (final child in node.children) {
          visit(child);
        }
        edits.add((start: last, end: span.end, text: ' ($label)'));
      } else {
        edits.add((start: span.start, end: span.end, text: label));
      }
      return;
    }
    for (final child in node.children) {
      visit(child);
    }
  }

  visit(document);
  for (final edit in edits.reversed) {
    text = text.replaceRange(edit.start, edit.end, edit.text);
  }
  return text;
}
