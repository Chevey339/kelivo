import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:markstream/markstream_core.dart' show SourceSpan;

import '../models/conversation.dart' show Conversation;
import '../models/message_part.dart' show tryParseContentSplits;
import '../services/workspace/session_file_links.dart';
import '../../utils/app_directories.dart';
import '../../utils/sandbox_path_resolver.dart';
import '../services/storage/attachment_file_lock.dart';
import '../services/storage/storage_attachment_usage.dart';
import '../services/workspace/file_link_resolver.dart';
import '../services/workspace/workspace_file_coordinator.dart';
import '../services/workspace/workspace_session_sync.dart';
import 'app_database.dart';

/// Copies only files referenced by the rows actually retained by a fork. The
/// new directory is published before the database transaction commits.
final class ConversationSessionCopy {
  ConversationSessionCopy._(
    this.root,
    this.sourceId,
    this.targetId,
    this.aliases,
  );

  final String root;
  final String sourceId;
  final String targetId;
  final Map<String, String> aliases;
  String get source => p.join(root, 'sessions', sourceId);
  String get target => p.join(root, 'sessions', targetId);
  bool _published = false;

  static Future<ConversationSessionCopy?> locate(
    File? database,
    String sourceId,
    String targetId, {
    Map<String, String> fileSessions = const {},
  }) async {
    final physicalSource = fileSessions[sourceId] ?? sourceId;
    if (database == null ||
        physicalSource.isEmpty ||
        physicalSource == '.' ||
        physicalSource == '..' ||
        physicalSource.contains(RegExp(r'[/\\:\x00]'))) {
      return null;
    }
    final root = await AppDirectories.contentDirectoryFor(database.parent);
    return ConversationSessionCopy._(root.path, physicalSource, targetId, {
      for (final entry in fileSessions.entries)
        if (entry.value == physicalSource) entry.key: physicalSource,
    });
  }

  Future<T> protect<T>(Future<T> Function() write) =>
      AttachmentFileLock.synchronized(
        () => WorkspaceFileCoordinator.runAll([target], () async {
          try {
            return await write();
          } catch (_) {
            if (_published) await Directory(target).delete(recursive: true);
            rethrow;
          }
        }, sharedPaths: [source]),
      );

  Future<void> copyReferencedFiles(AppDatabase db) async {
    // Tools can create or remove a session while the fork is waiting. Missing
    // explicit links still acquire the new owner without creating directories.
    final canReadFiles =
        await FileSystemEntity.type(p.dirname(source), followLinks: false) ==
            FileSystemEntityType.directory &&
        await FileSystemEntity.type(source, followLinks: false) ==
            FileSystemEntityType.directory;
    Directory? staging;
    Future<_SessionFileBatch> worker() async {
      if (canReadFiles) {
        staging ??= await Directory(p.dirname(target)).createTemp('.fork-');
      }
      return _SessionFileBatch(
        root,
        sourceId,
        targetId,
        staging?.path,
        aliases,
      );
    }

    try {
      await _rewriteStoredRows(db, targetId, sourceId, worker);
      final staged = staging;
      if (staged != null && !await staged.list().isEmpty) {
        if (await FileSystemEntity.type(target, followLinks: false) !=
            FileSystemEntityType.notFound) {
          throw FileSystemException(
            'Conversation session already exists',
            target,
          );
        }
        await copySessionAttachmentIndex(Directory(source), staged);
        await staged.rename(target);
        _published = true;
        staging = null;
      }
    } finally {
      await staging?.delete(recursive: true);
    }
  }

  /// Most chats in a backup have no qualified links to resolve. Scan the
  /// source once, including bodies whose URI spans several text parts.
  static Future<Set<String>> mergeLinkCandidates(AppDatabase db) async {
    final rows = await db.customSelect('''
      SELECT m.conversation_id AS id FROM merge_source.message_part_rows p
      JOIN merge_source.message_rows m ON m.id=p.revision_id GROUP BY p.revision_id
      HAVING sum(p.kind='text')>1 OR max(p.payload LIKE '%kelivo%'
        OR (p.kind='tool_call' AND instr(p.payload,'"subagents"')>0))
      UNION
      SELECT conversation_id FROM merge_source.message_rows
      WHERE translation LIKE '%kelivo%' OR reasoning_segments_json LIKE '%kelivo%'
      UNION
      SELECT id FROM merge_source.conversation_rows
      WHERE extras_json LIKE '%kelivo%'
    ''').get();
    return {for (final row in rows) row.read<String>('id')};
  }

  /// Visit the same rendered bodies, tool results and attachment fields during
  /// a snapshot merge as during a fork; a merge relocates only owner IDs.
  static Future<Set<String>> relinkMergedRows(
    AppDatabase db,
    String id,
    Map<String, String> destinations, {
    bool inspectSource = false,
    Map<String, String> previousDestinations = const {},
    Map<String, List<SessionTextShift>>? textShifts,
  }) async {
    if (destinations.isEmpty && previousDestinations.isEmpty) return {};
    final worker = _MergedSessionLinks(destinations, previousDestinations);
    final schema = inspectSource ? 'merge_source' : 'main';
    final used = await _rewriteStoredRows(
      db,
      id,
      '/sessions/',
      () async => worker,
      schema: schema,
      write: !inspectSource,
      includeDelegateIds: true,
      textShifts: textShifts,
    );
    final row = await db
        .customSelect(
          'SELECT extras_json FROM $schema.conversation_rows WHERE id = ? '
          "AND instr(extras_json, 'subagent') > 0",
          variables: [Variable.withString(id)],
        )
        .getSingleOrNull();
    if (row != null) {
      final extras = Conversation.decodeExtras(row.read<String>('extras_json'));
      if (extras case {'subagent': final Map data}) {
        var changed = false;
        for (final record in [
          data,
          data['originalReport'],
          data['resumeReport'],
        ].whereType<Map>()) {
          for (final key in ['brief', 'gist', 'conclusion']) {
            if (record[key] case final String text) {
              final rewritten = worker._text(text);
              if (rewritten != text) {
                changed = true;
                record[key] = rewritten;
              }
            }
          }
        }
        if (changed && !inspectSource) {
          await db.customStatement(
            'UPDATE conversation_rows SET extras_json = ? WHERE id = ?',
            [jsonEncode(extras), id],
          );
        }
        used.addAll(worker.used);
      }
    }
    return used;
  }

  static Future<Set<String>> _rewriteStoredRows(
    AppDatabase db,
    String targetId,
    String sourceId,
    Future<_StoredSessionLinks> Function() worker, {
    String schema = 'main',
    bool write = true,
    bool includeDelegateIds = false,
    Map<String, List<SessionTextShift>>? textShifts,
  }) async {
    final used = <String>{};
    final shifts = <String, List<SessionTextShift>>{};
    // The display body joins TextParts. A reference definition or even an
    // individual URI may straddle part boundaries.
    final bodies = await db
        .customSelect(
          '''SELECT p.revision_id, m.role,
                    max(p.kind IN ('tool_call','reasoning','image')) AS has_steps,
                    CASE WHEN json_valid(m.reasoning_segments_json) THEN
                      CASE WHEN json_type(m.reasoning_segments_json, '\$.contentSplits') = 'object' THEN
                        json_extract(m.reasoning_segments_json, '\$.contentSplits') END END AS splits
               FROM $schema.message_part_rows p JOIN $schema.message_rows m ON m.id = p.revision_id
               WHERE m.conversation_id = ? GROUP BY p.revision_id
               HAVING sum(p.kind='text') > 1 OR max(CASE WHEN p.kind='text' THEN
                 p.payload LIKE '%kelivo%' OR instr(p.payload, '/chat/')>0 OR instr(p.payload, ?)>0 ELSE 0 END)''',
          variables: [
            Variable.withString(targetId),
            Variable.withString(sourceId),
          ],
        )
        .get();
    for (var start = 0; start < bodies.length; start += 32) {
      final grouped = <String, _BodyGroup>{
        for (final row in bodies.skip(start).take(32))
          row.read<String>('revision_id'): (
            structured:
                row.read<String>('role') == 'assistant' &&
                row.read<int>('has_steps') != 0,
            splits: row.readNullable<String>('splits'),
            parts: [],
          ),
      };
      final ids = grouped.keys;
      final placeholders = List.filled(ids.length, '?').join(',');
      final rows = await db
          .customSelect(
            "SELECT revision_id, ordinal, part_id, payload FROM $schema.message_part_rows "
            "WHERE kind = 'text' AND revision_id IN ($placeholders) ORDER BY revision_id, ordinal",
            variables: ids.map(Variable.withString).toList(),
          )
          .get();
      for (final row in rows) {
        grouped[row.read<String>('revision_id')]!.parts.add((
          id: row.read<int>('part_id'),
          ordinal: row.read<int>('ordinal'),
          text: row.read<String>('payload'),
        ));
      }
      final (edits, offsets, seen) = await (await worker()).copyBodies(grouped);
      used.addAll(seen);
      textShifts?.addAll(offsets);
      if (!write) continue;
      if (textShifts == null) shifts.addAll(offsets);
      await _updateCopiedValues(
        db,
        'message_part_rows',
        'payload',
        'part_id',
        edits,
      );
    }
    // The translation is rendered as a separate Markdown body. Read both
    // it and the retained parts in bounded batches from the same snapshot.
    const columns = [
      (
        table: 'message_part_rows',
        id: 'part_id',
        value: 'payload',
        kind: 'kind',
        filter: "kind IN ('reasoning','tool_call','file','image')",
      ),
      (
        table: 'message_rows',
        id: 'rowid',
        value: 'translation',
        kind: "'translation'",
        filter: 'translation IS NOT NULL',
      ),
      (
        table: 'message_rows',
        id: 'rowid',
        value: 'reasoning_segments_json',
        kind: "'segments'",
        filter: 'reasoning_segments_json IS NOT NULL',
      ),
    ];
    for (final column in columns) {
      final ownerFilter =
          schema == 'merge_source' && column.table == 'message_part_rows'
          ? 'revision_id IN (SELECT id FROM $schema.message_rows WHERE conversation_id = ?)'
          : 'conversation_id = ?';
      final delegateFilter =
          includeDelegateIds && column.table == 'message_part_rows'
          ? '''OR (${column.kind}='tool_call' AND instr(${column.value}, '"subagents"')>0)'''
          : '';
      var after = 0;
      while (true) {
        final rows = await db
            .customSelect(
              'SELECT ${column.id} AS id, ${column.kind} AS kind, ${column.value} AS payload '
              'FROM $schema.${column.table} WHERE $ownerFilter AND ${column.id} > ? AND ${column.filter} '
              "AND (${column.value} LIKE '%kelivo%' OR instr(${column.value}, '/chat/') > 0 OR instr(${column.value}, ?) > 0 $delegateFilter) "
              'ORDER BY ${column.id} LIMIT 64',
              variables: [
                Variable.withString(targetId),
                Variable.withInt(after),
                Variable.withString(sourceId),
              ],
            )
            .get();
        if (rows.isEmpty) break;
        final parts = [
          for (final row in rows)
            (
              id: row.read<int>('id'),
              kind: row.read<String>('kind'),
              payload: row.read<String>('payload'),
            ),
        ];
        final (edits, seen) = await (await worker()).copy(parts);
        used.addAll(seen);
        after = parts.last.id;
        if (!write) continue;
        await _updateCopiedValues(
          db,
          column.table,
          column.value,
          column.id,
          edits,
        );
      }
    }
    if (shifts.isNotEmpty) await moveTextRanges(db, targetId, shifts);
    return used;
  }

  static Future<void> _updateCopiedValues(
    AppDatabase db,
    String table,
    String column,
    String key,
    Map<int, String> edits,
  ) async {
    if (edits.isEmpty) return;
    await db.batch((batch) {
      for (final entry in edits.entries) {
        batch.customStatement('UPDATE $table SET $column = ? WHERE $key = ?', [
          entry.value,
          entry.key,
        ]);
      }
    });
  }

  // Imported conversation IDs can have a different length from a new UUID.
  // Quotes and timeline splits use UTF-16 offsets in the concatenated TextParts.
  static Future<bool> moveTextRanges(
    AppDatabase db,
    String targetId,
    Map<String, List<SessionTextShift>> byRevision,
  ) async {
    var changed = false;
    final messages = await db
        .customSelect(
          """SELECT id,extras_json,reasoning_segments_json FROM message_rows WHERE conversation_id=?
         AND (instr(extras_json,'quotes')>0 OR instr(reasoning_segments_json,'"contentSplits"')>0)""",
          variables: [Variable.withString(targetId)],
        )
        .get();
    for (final row in messages) {
      final id = row.read<String>('id');
      final extras = Conversation.decodeExtras(row.read<String>('extras_json'));
      var quotesChanged = false;
      if (extras['quotes'] case final List quotes) {
        for (final quote in quotes.whereType<Map>()) {
          final changes = byRevision[quote['messageId']];
          if (changes == null || quote['hasSourceRange'] == false) continue;
          for (final key in ['start', 'end']) {
            if (quote[key] case final int offset) {
              quote[key] = _moveOffset(offset, changes);
              quotesChanged |= quote[key] != offset;
            }
          }
        }
      }
      if (quotesChanged) {
        changed = true;
        await db.customStatement(
          'UPDATE message_rows SET extras_json=? WHERE id=?',
          [jsonEncode(extras), id],
        );
      }
      final changes = byRevision[id];
      final segments = row.readNullable<String>('reasoning_segments_json');
      if (changes == null ||
          segments == null ||
          !segments.contains('"contentSplits"')) {
        continue;
      }
      Object? decoded;
      try {
        decoded = jsonDecode(segments);
      } on FormatException {
        continue;
      }
      if (decoded case {'contentSplits': {'offsets': final List offsets}}) {
        var moved = false;
        for (var i = 0; i < offsets.length; i++) {
          if (offsets[i] case final int offset) {
            offsets[i] = _moveOffset(offset, changes);
            moved |= offsets[i] != offset;
          }
        }
        if (!moved) continue;
        changed = true;
        await db.customStatement(
          'UPDATE message_rows SET reasoning_segments_json=? WHERE id=?',
          [jsonEncode(decoded), id],
        );
      }
    }
    return changed;
  }

  static int _moveOffset(int offset, List<SessionTextShift> shifts) {
    var delta = 0;
    for (final shift in shifts) {
      if (offset <= shift.at) break;
      if (offset < shift.at + shift.before) {
        return shift.at + delta + math.min(offset - shift.at, shift.after);
      }
      delta += shift.after - shift.before;
    }
    return offset + delta;
  }
}

typedef _Part = ({int id, String kind, String payload});
typedef _BodyGroup = ({
  bool structured,
  String? splits,
  List<({int id, int ordinal, String text})> parts,
});

abstract class _StoredSessionLinks {
  final used = <String>{};
  String get pathHint;
  String mappedChild(String id) => id;
  ({bool present, SessionLinkEdit? edit})? _transferFile(String uri);

  Future<(Map<int, String>, Map<String, List<SessionTextShift>>, Set<String>)>
  copyBodies(Map<String, _BodyGroup> groups) => Isolate.run(() {
    final edits = <int, String>{};
    final shifts = <String, List<SessionTextShift>>{};
    for (final group in groups.entries) {
      final parts = group.value.parts;
      final body = parts.map((part) => part.text).join();
      final offsets = <SessionTextShift>[];
      final sections = <SourceSpan>{};
      void addSections(Iterable<int> stops) {
        var start = 0;
        for (final end in [...stops, body.length]) {
          if (end > start) sections.add(SourceSpan(start, end));
          start = end;
        }
      }

      var length = 0;
      final boundaries = <int>[];
      for (var i = 0; i < parts.length; i++) {
        if (group.value.structured &&
            i > 0 &&
            parts[i].ordinal != parts[i - 1].ordinal + 1) {
          boundaries.add(length);
        }
        length += parts[i].text.length;
      }
      addSections(boundaries);
      // History can also be displayed using its persisted reasoning/tool
      // splits. Resolve both the stored text blocks and those displayed slices.
      if (group.value.splits case final String raw) {
        final historical = tryParseContentSplits(jsonDecode(raw));
        if (historical != null &&
            historical.offsets.every((at) => at <= body.length)) {
          addSections(historical.offsets);
        }
      }
      final copied = _text(body, lengthChanges: offsets, sections: sections);
      if (copied == body) continue;
      if (offsets.isNotEmpty) shifts[group.key] = offsets;
      var originalEnd = 0, start = 0;
      for (final part in parts) {
        originalEnd += part.text.length;
        final end = ConversationSessionCopy._moveOffset(originalEnd, offsets);
        final next = copied.substring(start, end);
        if (next != part.text) edits[part.id] = next;
        start = end;
      }
    }
    return (edits, shifts, used);
  });

  Future<(Map<int, String>, Set<String>)> copy(List<_Part> parts) =>
      Isolate.run(() {
        final edits = <int, String>{};
        for (final part in parts) {
          final next = _part(part);
          if (next != part.payload) edits[part.id] = next;
        }
        return (edits, used);
      });

  String _part(_Part part) {
    if (part.kind == 'translation' || part.kind == 'reasoning') {
      return _text(part.payload);
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(part.payload);
    } on FormatException {
      return part.payload;
    }
    if (part.kind == 'segments') {
      final segments = decoded is Map ? decoded['segments'] : decoded;
      var changed = false;
      if (segments is List) {
        for (final segment in segments.whereType<Map>()) {
          final original = segment['text'];
          if (original is! String) continue;
          final next = _text(original);
          if (next != original) {
            segment['text'] = next;
            changed = true;
          }
        }
      }
      return changed ? jsonEncode(decoded) : part.payload;
    }
    if (decoded is! Map<String, dynamic>) return part.payload;
    var changed = false;
    String visit(String value, {bool exact = false}) {
      final edit = exact ? _transferFile(value)?.edit : null;
      final next = !exact
          ? _text(value, tool: true)
          : edit == null
          ? value
          : value.replaceFirst(edit.from, edit.to);
      if (next != value) changed = true;
      return next;
    }

    if (part.kind == 'tool_call') {
      // The replayed provider blocks and original tool arguments are immutable.
      Object? walk(Object? value, [String? key]) => switch (value) {
        Map() => value.map(
          (k, v) => MapEntry(k, walk(v, k is String ? k : null)),
        ),
        List() => value.map((item) => walk(item, key)).toList(),
        String() => visit(
          value,
          exact: const {
            'link',
            'path',
            'uri',
            'url',
            'imageUris',
            'previewImage',
          }.contains(key),
        ),
        _ => value,
      };
      final content = decoded['content'];
      if (content is String) {
        Object? json;
        try {
          json = jsonDecode(content);
        } on FormatException {
          // Plain text tool output.
        }
        if (json is Map || json is List) {
          final result = walk(json);
          if (changed) decoded['content'] = jsonEncode(result);
        } else {
          decoded['content'] = visit(content);
        }
      }
      final metadata = decoded['metadata'];
      final rows = decoded['name'] == 'delegate' && metadata is Map
          ? metadata['subagents']
          : null;
      if (rows is List) {
        for (var i = 0; i < rows.length; i++) {
          if (rows[i] case final String child) {
            final moved = mappedChild(child);
            if (moved != child) {
              changed = true;
              rows[i] = moved;
            }
          } else if (rows[i] case final Map row) {
            if (row['id'] case final String child) {
              final moved = mappedChild(child);
              if (moved != child) {
                changed = true;
                row['id'] = moved;
              }
            }
            if (row['gist'] case final String gist) row['gist'] = visit(gist);
          }
        }
      }
      if (metadata is Map) {
        for (final field in const ['workspace', 'mcpResult', 'browser']) {
          if (metadata.containsKey(field)) {
            metadata[field] = walk(metadata[field]);
          }
        }
      }
    } else if (decoded['uri'] case final String uri) {
      decoded['uri'] = visit(uri, exact: true);
    }
    return changed ? jsonEncode(decoded) : part.payload;
  }

  String _text(
    String text, {
    bool tool = false,
    List<SessionTextShift>? lengthChanges,
    Set<SourceSpan>? sections,
  }) {
    if (!text.toLowerCase().contains('kelivo') &&
        !text.contains('/chat/') &&
        !text.contains(pathHint)) {
      return text;
    }
    // A whole native filename may contain unquoted spaces. A URI can carry
    // a query or fragment, so in tool prose it must be tokenized individually.
    final literal = text.trim();
    final whole =
        tool &&
            p.isAbsolute(literal) &&
            !literal.contains('\n') &&
            !literal.contains('\r')
        ? _transferFile(literal)
        : null;
    if (whole != null && whole.present) {
      final edit = whole.edit;
      return edit == null ? text : text.replaceFirst(edit.from, edit.to);
    }
    var result = rewriteSessionFileLinks(
      text,
      (uri) => _transferFile(uri)?.edit,
      toolOutput: tool,
      lengthChanges: lengthChanges,
      sections: sections,
    );
    // A missing whole native path may still contain unquoted spaces in the
    // app data directory. Keep its ownership independent of file existence.
    if (whole?.edit case final edit?) {
      result = result.replaceFirst(edit.from, edit.to);
    }
    return result;
  }
}

final class _MergedSessionLinks extends _StoredSessionLinks {
  _MergedSessionLinks(this.owners, this.previous);
  final Map<String, String> owners;
  final Map<String, String> previous;
  @override
  String get pathHint => '/sessions/';

  @override
  String mappedChild(String id) {
    final target = owners[id] ?? id;
    final prior = previous[id] ?? id;
    if (target == prior) return id;
    used.add(id);
    return target == id ? prior : target;
  }

  @override
  ({bool present, SessionLinkEdit? edit})? _transferFile(String uri) {
    final owner = KelivoLink.tryParse(uri)?.conversationId;
    if (owner == null) return null;
    final target = mappedChild(owner);
    if (target == owner) return null;
    final address = uri.trim();
    final prefix = address.substring(0, 'kelivo://chat/'.length);
    final end = address.indexOf('/', prefix.length);
    return (
      present: false,
      edit: (
        from: address.substring(0, end + 1),
        to: '$prefix${Uri.encodeComponent(target)}/',
      ),
    );
  }
}

final class _SessionFileBatch extends _StoredSessionLinks {
  _SessionFileBatch(
    this.root,
    this.sourceId,
    this.targetId,
    this.staging,
    this.aliases,
  );
  final String root, sourceId, targetId;
  final String? staging;
  final Map<String, String> aliases;
  late final source = p.join(root, 'sessions', sourceId);
  late final realSource = p.join(
    Directory(root).resolveSymbolicLinksSync(),
    'sessions',
    sourceId,
  );

  @override
  String get pathHint => sourceId;
  @override
  ({bool present, SessionLinkEdit? edit})? _transferFile(String uri) {
    final path = resolveStorageSessionReference(
      uri,
      sourceId,
      root,
      fileSessions: aliases,
    );
    final local = SandboxPathResolver.tryDecodeLocalFileUri(path) ?? path;
    if (!p.isAbsolute(local) || local.contains('\x00')) return null;
    final base = p.isWithin(source, local) ? source : realSource;
    if (!p.isWithin(base, local)) return null;
    final relative = p.relative(local, from: base);
    final link = KelivoLink.tryParse(uri);
    var present = false;
    if (staging != null &&
        relative != sessionAttachmentIndexName &&
        FileSystemEntity.typeSync(local) == FileSystemEntityType.file) {
      final file = File(local);
      final real = file.resolveSymbolicLinksSync();
      final folder = switch (link?.kind) {
        KelivoLinkKind.chatAttachment => 'attachments',
        KelivoLinkKind.chatOutput => 'outputs',
        KelivoLinkKind.temporaryFile => 'tmp',
        _ => null,
      };
      final allowed = folder == null
          ? realSource
          : Directory(p.join(source, folder)).resolveSymbolicLinksSync();
      if (p.isWithin(realSource, real) && p.isWithin(allowed, real)) {
        present = true;
        final dest = File(p.join(staging!, relative));
        if (!dest.existsSync()) {
          dest.parent.createSync(recursive: true);
          File(real).copySync(dest.path);
        }
      }
    }
    final explicitId = link?.conversationId;
    if (explicitId != null && (aliases[explicitId] ?? explicitId) == sourceId) {
      final address = uri.trim();
      final ownerEnd = address.indexOf('/', 'kelivo://chat/'.length);
      final prefix = address.substring(0, 'kelivo://chat/'.length);
      return (
        present: present,
        edit: (
          from: address.substring(0, ownerEnd + 1),
          to: '$prefix$targetId/',
        ),
      );
    }
    if (link != null || uri.startsWith('/chat/')) {
      return (present: present, edit: null);
    }
    // Retain the original path spelling, including file: escapes, the desktop
    // volume alias and query/fragment. Only the ownership component changes.
    final owner = RegExp(
      r'sessions([/\\]+)([^/\\]+)([/\\]+)',
      caseSensitive: !Platform.isWindows,
    );
    for (final match in owner.allMatches(uri)) {
      final prefix = uri.substring(0, match.end);
      final directory =
          SandboxPathResolver.tryDecodeLocalFileUri(prefix) ?? prefix;
      if (p.equals(base, directory)) {
        final before = prefix.substring(
          0,
          prefix.length - match[2]!.length - match[3]!.length,
        );
        return (
          present: present,
          edit: (from: prefix, to: '$before$targetId${match[3]}'),
        );
      }
    }
    return null;
  }
}
