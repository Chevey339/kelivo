import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../features/search/utils/searchable_text.dart';
import 'app_database.dart';

/// One visible message that matches every query word.
final class MessageSearchHit {
  const MessageSearchHit({
    required this.messageId,
    required this.conversationId,
    required this.role,
    required this.timestamp,
    required this.partId,
    this.surfaceKey,
  });

  final String messageId;
  final String conversationId;
  final String role;
  final DateTime timestamp;

  /// The matching text part, or null when only a generated interface matched.
  final int? partId;

  /// The generated interface holding the match, when the text did not.
  final String? surfaceKey;
}

final class MessageSearchSnippet {
  const MessageSearchSnippet(this.text);

  final String text;
}

/// Full-text index over message text parts.
///
/// The index is derived and disposable. Triggers only queue changed parts;
/// [catchUp] tokenizes them on the database worker, so writing a message never
/// pays for indexing and every connection can write without custom functions.
/// A message still streaming is indexed like any other and hidden by queries.
final class MessageSearchIndex {
  MessageSearchIndex(this._db);

  final AppDatabase _db;
  bool _installed = false;

  static const _batchParts = 200;

  /// External snapshots carry canonical rows, never a trusted ready index.
  static const discardStatements = <String>[
    'DROP TRIGGER IF EXISTS message_search_queue_insert',
    'DROP TRIGGER IF EXISTS message_search_queue_update',
    'DROP TRIGGER IF EXISTS message_search_queue_delete',
    'DROP TRIGGER IF EXISTS message_search_fts_insert',
    'DROP TRIGGER IF EXISTS message_search_fts_delete',
    'DROP TRIGGER IF EXISTS message_search_fts_update',
    'DROP TRIGGER IF EXISTS message_search_fts_finalize',
    'DROP TRIGGER IF EXISTS message_search_fts_unindex',
    'DROP TRIGGER IF EXISTS message_search_fts_message_delete',
    'DROP TABLE IF EXISTS message_search_fts',
    'DROP TABLE IF EXISTS message_search_pending',
  ];

  // A trigger's own OR IGNORE yields to the conflict policy of the statement
  // that fired it, so the queue inserts guard against duplicates themselves.
  static const _createStatements = <String>[
    '''
    CREATE VIRTUAL TABLE message_search_fts USING fts5(
      body,
      content='',
      contentless_delete=1,
      tokenize='unicode61 remove_diacritics 2'
    )
    ''',
    'CREATE TABLE message_search_pending (part_id INTEGER PRIMARY KEY)',
    '''
    CREATE TRIGGER message_search_queue_insert
    AFTER INSERT ON message_part_rows WHEN new.kind = 'text'
    BEGIN
      INSERT INTO message_search_pending (part_id)
        SELECT new.part_id WHERE NOT EXISTS (
          SELECT 1 FROM message_search_pending WHERE part_id = new.part_id);
    END
    ''',
    '''
    CREATE TRIGGER message_search_queue_update
    AFTER UPDATE OF payload, kind ON message_part_rows
    WHEN old.kind = 'text' OR new.kind = 'text'
    BEGIN
      INSERT INTO message_search_pending (part_id)
        SELECT new.part_id WHERE NOT EXISTS (
          SELECT 1 FROM message_search_pending WHERE part_id = new.part_id);
    END
    ''',
    '''
    CREATE TRIGGER message_search_queue_delete
    AFTER DELETE ON message_part_rows WHEN old.kind = 'text'
    BEGIN
      DELETE FROM message_search_fts WHERE rowid = old.part_id;
      DELETE FROM message_search_pending WHERE part_id = old.part_id;
    END
    ''',
  ];

  Future<void> ensureInstalled() async {
    if (_installed) return;
    await _db.transaction(() async {
      final objects = await _db
          .customSelect(
            'SELECT name, sql FROM sqlite_master WHERE name IN '
            "('message_search_fts', 'message_search_pending', "
            "'message_search_queue_delete')",
          )
          .get();
      final current =
          objects.length == 3 &&
          objects.any(
            (row) =>
                row.read<String>('name') == 'message_search_fts' &&
                row.read<String>('sql').contains('contentless_delete'),
          );
      if (current) return;
      for (final statement in [...discardStatements, ..._createStatements]) {
        await _db.customStatement(statement);
      }
      await _db.customStatement(
        'INSERT INTO message_search_pending (part_id) '
        "SELECT part_id FROM message_part_rows WHERE kind = 'text'",
      );
    });
    _installed = true;
  }

  Future<int> pendingCount() async {
    await ensureInstalled();
    final row = await _db
        .customSelect('SELECT COUNT(*) AS n FROM message_search_pending')
        .getSingle();
    return row.read<int>('n');
  }

  /// Indexes the newest queued parts. Returns false once the queue is empty.
  Future<bool> _indexNextBatch() => _db.transaction(() async {
    final batch = await _db
        .customSelect(
          'SELECT MIN(part_id) AS low, MAX(part_id) AS high FROM ('
          'SELECT part_id FROM message_search_pending '
          'ORDER BY part_id DESC LIMIT ?)',
          variables: [const Variable<int>(_batchParts)],
        )
        .getSingle();
    final low = batch.readNullable<int>('low');
    if (low == null) return false;
    final range = [low, batch.read<int>('high')];
    const queued =
        'SELECT part_id FROM message_search_pending '
        'WHERE part_id BETWEEN ? AND ?';
    await _db.customStatement(
      'DELETE FROM message_search_fts WHERE rowid IN ($queued)',
      range,
    );
    await _db.customStatement(
      'INSERT INTO message_search_fts (rowid, body) '
      'SELECT p.part_id, kelivo_search_text(p.payload) '
      "FROM message_part_rows p WHERE p.kind = 'text' "
      'AND p.part_id IN ($queued)',
      range,
    );
    await _db.customStatement(
      'DELETE FROM message_search_pending WHERE part_id BETWEEN ? AND ?',
      range,
    );
    return true;
  });

  /// Brings the index up to date, newest messages first.
  ///
  /// [onProgress] receives the number of parts still queued after each batch.
  /// Progress is durable: an interrupted run resumes from the queue.
  Future<void> catchUp({void Function(int remaining)? onProgress}) async {
    await ensureInstalled();
    while (await _indexNextBatch()) {
      if (onProgress != null) onProgress(await pendingCount());
    }
  }

  static String _likePattern(String token) =>
      '%${token.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';

  /// JSON rows binding [tokens] to the `tokens` CTE used by [hitsSql].
  ///
  /// Returns null when no token contains anything the index tokenizes.
  static String? tokenBindings(List<String> tokens, {bool prefix = true}) {
    // The interface index tokenizes plain text, where an unsegmented run and
    // the words touching it form one token. Such a query scans card text.
    final scan = tokens.any(hasUnsegmentedScript) ? 1 : 0;
    final rows = [
      for (final token in tokens)
        if (searchMatchExpression(token, prefix: prefix) case final expr?)
          {'expr': expr, 'pattern': _likePattern(token), 'scan': scan},
    ];
    return rows.isEmpty ? null : jsonEncode(rows);
  }

  static const tokensCte = '''
    tokens AS (
      SELECT CAST(key AS INTEGER) AS token_index,
        json_extract(value, '\$.expr') AS expr,
        json_extract(value, '\$.pattern') AS pattern,
        json_extract(value, '\$.scan') AS scan
      FROM json_each(?)
    )''';

  /// Revisions holding each token, from message text and generated interfaces.
  static const hitsSql = '''
    SELECT t.token_index, p.revision_id, p.part_id, NULL AS surface_key
    FROM tokens t CROSS JOIN message_search_fts f
    JOIN message_part_rows p ON p.part_id = f.rowid
    WHERE f.body MATCH t.expr
    UNION ALL
    SELECT t.token_index, s.revision_id, NULL, s.surface_key
    FROM tokens t CROSS JOIN gen_ui_surface_search g
    JOIN gen_ui_surface_state_rows s ON s.rowid = g.rowid
    WHERE t.scan = 0 AND g.search_text MATCH t.expr
    UNION ALL
    SELECT t.token_index, s.revision_id, NULL, s.surface_key
    FROM tokens t CROSS JOIN gen_ui_surface_state_rows s
    WHERE t.scan = 1 AND LOWER(s.search_text) LIKE t.pattern ESCAPE '\\'
  ''';

  static const _group = 'COALESCE(m.group_id, m.id)';

  /// Subquery over the revisions of the group of `m`, which are the rows
  /// naming it plus the first one, whose own id is the group. Each half is
  /// one index lookup, so a long conversation is never scanned per hit.
  static String _groupVersion(String select, [String where = '']) =>
      '''
      COALESCE((SELECT $select FROM message_rows v
        WHERE v.conversation_id = m.conversation_id AND v.group_id = $_group
          $where), -1),
      COALESCE((SELECT v.version FROM message_rows v
        WHERE v.id = $_group AND v.group_id IS NULL
          AND v.conversation_id = m.conversation_id $where), -1)''';

  /// True when revision `m` is the version on screen: the one selected in
  /// `s` when it still exists, otherwise the newest.
  static final _visibleRevisionSql =
      '''
    m.version = COALESCE(
      CASE WHEN MAX(${_groupVersion('v.version', 'AND v.version = s.version')}) >= 0
        THEN s.version END,
      MAX(${_groupVersion('MAX(v.version)')}))
  ''';

  // Both interactive search and the assistant's chat_search apply this before
  // LIMIT, including searches scoped to a single conversation.
  static const unarchivedSql = r'''
    (CASE WHEN json_valid(c.extras_json) THEN
      json_type(c.extras_json, '$.archivedAt') = 'integer' AND
      json_extract(c.extras_json, '$.archivedAt') BETWEEN 1 AND 8640000000000000
    END) IS NOT TRUE
  ''';

  static String _searchSql({required bool scoped}) =>
      '''
    WITH $tokensCte, matched AS (
      SELECT revision_id, MIN(part_id) AS part_id,
        MIN(surface_key) AS surface_key
      FROM ($hitsSql)
      GROUP BY revision_id
      HAVING COUNT(DISTINCT token_index) = ?
    ), selections AS MATERIALIZED (
      SELECT c.id AS conversation_id, j.key AS group_id,
        CAST(j.value AS INTEGER) AS version
      FROM conversation_rows c, json_each(c.version_selections_json) j
    )
    SELECT m.id, m.conversation_id, m.role, m.timestamp, x.part_id,
      CASE WHEN x.part_id IS NULL THEN x.surface_key END AS surface_key
    FROM matched x
    JOIN message_rows m ON m.id = x.revision_id
    JOIN conversation_rows c ON c.id = m.conversation_id
    LEFT JOIN selections s
      ON s.conversation_id = m.conversation_id AND s.group_id = $_group
    WHERE m.role IN ('user', 'assistant') AND m.is_streaming = 0
      AND (CASE WHEN json_valid(c.extras_json) THEN json_type(c.extras_json, '\$.subagent') END) IS NULL
      ${scoped ? 'AND (c.assistant_id IS NULL OR c.assistant_id IN (SELECT value FROM json_each(?)))' : ''}
      AND c.id NOT IN (SELECT value FROM json_each(?))
      AND $unarchivedSql
      AND $_visibleRevisionSql
    ORDER BY m.timestamp DESC, m.id DESC
    LIMIT ?
  ''';

  static List<Variable> _searchVariables(
    String bindings,
    Set<String>? assistantIds,
    Set<String> excludedConversationIds,
    int limit,
  ) => [
    Variable<String>(bindings),
    Variable<int>((jsonDecode(bindings) as List).length),
    if (assistantIds != null)
      Variable<String>(jsonEncode(assistantIds.toList())),
    Variable<String>(jsonEncode(excludedConversationIds.toList())),
    Variable<int>(limit),
  ];

  /// Newest visible messages containing every one of [tokens].
  ///
  /// [assistantIds] restricts the search to conversations owned by one of
  /// them or by nobody; null searches every conversation.
  Future<List<MessageSearchHit>> search({
    required List<String> tokens,
    Set<String>? assistantIds,
    Set<String> excludedConversationIds = const {},
    int limit = 2000,
  }) async {
    final bindings = tokenBindings(tokens);
    if (bindings == null || limit <= 0) return const [];
    final rows = await _db
        .customSelect(
          _searchSql(scoped: assistantIds != null),
          variables: _searchVariables(
            bindings,
            assistantIds,
            excludedConversationIds,
            limit,
          ),
        )
        .get();
    return [
      for (final row in rows)
        MessageSearchHit(
          messageId: row.read<String>('id'),
          conversationId: row.read<String>('conversation_id'),
          role: row.read<String>('role'),
          timestamp: DateTime.fromMicrosecondsSinceEpoch(
            row.read<int>('timestamp'),
          ),
          partId: row.readNullable<int>('part_id'),
          surfaceKey: row.readNullable<String>('surface_key'),
        ),
    ];
  }

  @visibleForTesting
  Future<String> debugQueryPlan(List<String> tokens) async {
    final rows = await _db
        .customSelect(
          'EXPLAIN QUERY PLAN ${_searchSql(scoped: false)}',
          variables: _searchVariables(
            tokenBindings(tokens)!,
            null,
            const {},
            1,
          ),
        )
        .get();
    return rows.map((row) => row.read<String>('detail')).join('\n');
  }

  /// Excerpts for [hits], cut on the database worker so only the short
  /// excerpt of each message reaches the caller.
  Future<Map<String, MessageSearchSnippet>> snippets(
    List<MessageSearchHit> hits,
    List<String> tokens,
  ) async {
    final result = <String, MessageSearchSnippet>{};
    final byPart = {
      for (final hit in hits)
        if (hit.partId case final part?) part: hit.messageId,
    };
    if (byPart.isNotEmpty) {
      final rows = await _db
          .customSelect(
            'SELECT p.part_id, kelivo_search_snippet(p.payload, ?) AS snippet '
            'FROM message_part_rows p '
            'WHERE p.part_id IN (SELECT value FROM json_each(?))',
            variables: [
              Variable<String>(jsonEncode(tokens)),
              Variable<String>(jsonEncode(byPart.keys.toList())),
            ],
          )
          .get();
      for (final row in rows) {
        result[byPart[row.read<int>('part_id')]!] = MessageSearchSnippet(
          row.read<String>('snippet'),
        );
      }
    }
    final interfaces = [
      for (final hit in hits)
        if (hit.surfaceKey case final key?) [hit.messageId, key],
    ];
    if (interfaces.isNotEmpty) {
      final rows = await _db
          .customSelect(
            'SELECT revision_id, search_text FROM gen_ui_surface_state_rows '
            'WHERE (revision_id, surface_key) IN (SELECT '
            "json_extract(value, '\$[0]'), json_extract(value, '\$[1]') "
            'FROM json_each(?))',
            variables: [Variable<String>(jsonEncode(interfaces))],
          )
          .get();
      for (final row in rows) {
        result[row.read<String>('revision_id')] = MessageSearchSnippet(
          searchSnippet(row.read<String>('search_text'), tokens),
        );
      }
    }
    return result;
  }
}
