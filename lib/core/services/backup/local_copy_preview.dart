import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:sqlite3/common.dart' show AllowedArgumentCount, CommonDatabase;
import 'package:uuid/uuid.dart';

import '../../database/app_database.dart';
import '../../database/chat_database_repository.dart';
import '../../database/message_timeline_index.dart';
import '../../models/quote_ref.dart';
import 'backup_cancel_token.dart';
import 'backup_staging.dart';
import 'backup_task_progress.dart';
import 'data_sync.dart';
import 'local_copy_catalog.dart';

typedef PreviewChat = ({
  String id,
  String title,
  DateTime updatedAt,
  String excerpt,
});
typedef PreviewMessage = ({
  String id,
  String role,
  DateTime time,
  List<String> quoteTexts,
  List<({String kind, String text})> parts,
});
typedef PreviewPage<T> = ({List<T> items, bool hasMore});

/// Reads only the prepared copy, on its own SQLite worker.
class LocalCopyPreview {
  LocalCopyPreview._(this._directory, this._db, this.info);

  final Directory _directory;
  final TimelineReadDatabase _db;
  final ChatDatabaseSnapshotInfo info;
  Future<void> _idle = Future.value();
  Future<void>? _closing;
  String? _indexedChat;
  static const pageSize = 40;

  static Future<LocalCopyPreview> open(
    LocalCopy copy, {
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) async {
    final directory = await BackupStaging.createDirectory(
      'kelivo-preview-${const Uuid().v4()}',
    );
    try {
      final prepared = await DataSync.prepareLocalCopyDatabase(
        source: copy.file,
        directory: directory,
        isArchive: copy.isArchive,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
      return LocalCopyPreview._(
        directory,
        TimelineReadDatabase(prepared.file.path, setup: _setupReader),
        prepared.info,
      );
    } catch (error) {
      await DataSync.deleteTempDirectoryWhenIsolateSafe(
        directory,
        error: error,
      );
      rethrow;
    }
  }

  static void _setupReader(CommonDatabase db) {
    // Only this connection's TEMP database is writable. Its current-chat
    // index disappears when the viewer closes.
    db.execute(
      'CREATE TEMP TABLE preview_groups (anchor_order INTEGER PRIMARY KEY, group_id TEXT NOT NULL UNIQUE)',
    );
    // SQLite's built-in lower() only folds ASCII.
    db.createFunction(
      functionName: 'kelivo_lower_title',
      argumentCount: const AllowedArgumentCount(1),
      deterministic: true,
      directOnly: true,
      function: (args) => (args.single as String).trim().toLowerCase(),
    );
  }

  // Keep a chat's index and its page reads together. Closing waits for the
  // current operation and skips queued pages the user will no longer see.
  Future<T> _read<T>(Future<T> Function() query) {
    final result = _idle.then((_) {
      if (_closing != null) throw StateError('local_copy_preview_closed');
      return query();
    });
    _idle = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<List<String>> _pageRevisionIds(String chatId, String? before) async {
    // Prepared copies omit the live timeline index. Group just the selected
    // conversation once instead of rescanning its entire history per page.
    if (_indexedChat != chatId) {
      _indexedChat = null;
      await _db.customStatement('DELETE FROM temp.preview_groups');
      await _db.customStatement(
        '''
            INSERT INTO temp.preview_groups (anchor_order,group_id)
            SELECT MIN(message_order),COALESCE(group_id,id) FROM message_rows
            WHERE conversation_id=? GROUP BY COALESCE(group_id,id)
          ''',
        [chatId],
      );
      _indexedChat = chatId;
    }
    const beforeAnchor = '''
          WHERE anchor_order < (
            SELECT g.anchor_order FROM message_rows m
            JOIN temp.preview_groups g ON g.group_id=COALESCE(m.group_id,m.id)
            WHERE m.id=?2 AND m.conversation_id=?1
          )''';
    final rows = await _db
        .customSelect(
          '''
          WITH page AS MATERIALIZED (
            SELECT ?1 AS conversation_id,group_id,anchor_order FROM temp.preview_groups
            ${before == null ? '' : beforeAnchor}
            ORDER BY anchor_order DESC LIMIT ${pageSize + 1}
          ), selections AS MATERIALIZED (
            SELECT j.key AS group_id,CAST(j.value AS INTEGER) AS version
            FROM conversation_rows c,json_each(${MessageTimelineIndex.savedSelections('c')}) j WHERE c.id=?1
          )
          SELECT ${MessageTimelineIndex.selectedRevision('g')} AS revision_id
          FROM page g LEFT JOIN selections s ON s.group_id=g.group_id
          ORDER BY g.anchor_order DESC
        ''',
          variables: [Variable(chatId), if (before != null) Variable(before)],
        )
        .get();
    return [for (final row in rows) row.read<String>('revision_id')];
  }

  Future<PreviewPage<PreviewChat>> conversations(
    String query,
    int offset, {
    required String untitledTitle,
  }) => _read(() async {
    // Limit the list before looking up excerpts. Use the same selected reply
    // version as the transcript, including edits to the first user message.
    final rows = await _db
        .customSelect(
          '''
      WITH page AS MATERIALIZED (
        SELECT id,title,updated_at,version_selections_json FROM conversation_rows
        WHERE ?1 = '' OR instr(COALESCE(NULLIF(kelivo_lower_title(title),''),?2), ?1) > 0
        ORDER BY updated_at DESC,id LIMIT ? OFFSET ?
      )
      SELECT c.id,c.title,c.updated_at,(
        WITH first_user AS (
          SELECT conversation_id,COALESCE(group_id,id) AS group_id FROM message_rows
          WHERE conversation_id=c.id AND role='user' ORDER BY message_order,id LIMIT 1
        ), selections AS (
          SELECT key AS group_id,CAST(value AS INTEGER) AS version FROM json_each(${MessageTimelineIndex.savedSelections('c')})
        )
        SELECT substr(COALESCE(NULLIF(trim(replace((
          SELECT group_concat(fragment,'') FROM (
            SELECT substr(p.payload,1,140) AS fragment FROM message_part_rows p
            WHERE p.revision_id=m.id AND p.kind='text' AND p.payload!=''
            ORDER BY p.ordinal LIMIT 140
          )
        ),'$quotePlaceholder',' ')),''), CASE WHEN json_valid(m.extras_json)
          THEN json_extract(m.extras_json,'\$.quotes[0].text') END),1,140)
        FROM first_user g
        LEFT JOIN selections s ON s.group_id=g.group_id
        JOIN message_rows m ON m.id=${MessageTimelineIndex.selectedRevision('g')}
      ) AS excerpt FROM page c ORDER BY c.updated_at DESC,c.id
    ''',
          variables: [
            Variable(query.trim().toLowerCase()),
            Variable(untitledTitle.toLowerCase()),
            Variable(pageSize + 1),
            Variable(offset),
          ],
        )
        .get();
    return (
      items: [
        for (final row in rows.take(pageSize))
          (
            id: row.read<String>('id'),
            title: row.read<String>('title'),
            updatedAt: DateTime.fromMicrosecondsSinceEpoch(
              row.read<int>('updated_at'),
            ),
            excerpt: row.readNullable<String>('excerpt')?.trim() ?? '',
          ),
      ],
      hasMore: rows.length > pageSize,
    );
  });

  /// Newest first so scrolling back can append without moving visible text.
  Future<PreviewPage<PreviewMessage>> messages(
    String chatId,
    String? before,
  ) => _read(() async {
    final revisions = await _pageRevisionIds(chatId, before);
    if (revisions.isEmpty) {
      return (items: <PreviewMessage>[], hasMore: false);
    }
    final ids = revisions.take(pageSize).toList();
    // Transfer just the displayed fields. Embedded images, tool payloads and
    // file URIs can be very large and are never rendered by the viewer.
    final parameters = List.filled(ids.length, '?').join(',');
    final variables = ids.map(Variable<String>.new).toList();
    final headers = await _db.customSelect('''
      SELECT id,role,timestamp,CASE WHEN json_valid(extras_json) THEN
        CASE WHEN json_type(extras_json,'\$.quotes')='array'
             THEN json_extract(extras_json,'\$.quotes') END END AS quotes
      FROM message_rows WHERE id IN ($parameters)
    ''', variables: variables).get();
    final byId = <String, PreviewMessage>{};
    for (final row in headers) {
      final id = row.read<String>('id');
      final quotes = row.readNullable<String>('quotes');
      byId[id] = (
        id: id,
        role: row.read<String>('role'),
        time: DateTime.fromMicrosecondsSinceEpoch(row.read<int>('timestamp')),
        quoteTexts: quotes == null
            ? const []
            : [
                for (final quote in jsonDecode(quotes) as List)
                  if (quote case {'text': final String text}) text else '',
              ],
        parts: [],
      );
    }
    final rows = await _db.customSelect('''
      SELECT p.revision_id,p.kind,
        CASE WHEN p.kind='text' THEN p.payload
             WHEN p.kind='file' AND json_valid(p.payload) THEN
               CASE WHEN json_type(p.payload,'\$.name')='text' THEN json_extract(p.payload,'\$.name') END
        END AS text
      FROM message_part_rows p WHERE p.revision_id IN ($parameters)
        AND p.kind IN ('text','image','file') ORDER BY p.revision_id,p.ordinal
    ''', variables: variables).get();
    for (final row in rows) {
      byId[row.read<String>('revision_id')]!.parts.add((
        kind: row.read<String>('kind'),
        text: row.readNullable<String>('text') ?? '',
      ));
    }
    return (
      items: [for (final id in ids) byId[id]!],
      hasMore: revisions.length > pageSize,
    );
  });

  Future<void> close() => _closing ??= _idle.then((_) async {
    try {
      await _db.close();
    } finally {
      await DataSync.deleteTempDirectoryWhenIsolateSafe(_directory);
    }
  });
}
