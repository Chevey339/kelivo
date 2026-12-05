import 'dart:convert';

import 'package:drift/drift.dart';

import '../../utils/utf16_safe_cut.dart';
import 'app_database.dart';

/// A starred reply, resolved against the message it points at.
final class MessageFavorite {
  const MessageFavorite({
    required this.messageId,
    required this.conversationId,
    required this.conversationTitle,
    required this.assistantId,
    required this.favoritedAt,
    required this.versionIndex,
    required this.versionCount,
    required this.question,
    required this.excerpt,
    required this.imageUri,
  });

  final String messageId;
  final String conversationId;
  final String conversationTitle;
  final String? assistantId;
  final DateTime favoritedAt;

  /// Position among the versions of its reply, counted from zero.
  final int versionIndex;
  final int versionCount;

  /// What the user asked, when a question with text precedes the reply.
  final String? question;

  /// The opening of the reply as plain text; empty when it has no text.
  final String excerpt;

  /// The first image of the reply that has not been removed.
  final String? imageUri;
}

/// Starred replies: bookmarks into conversations, never copies of them.
///
/// A favorite is one `extension_entity_rows` row. `id` is the message, so
/// every version of a reply is starred on its own; `owner_id` is its
/// conversation; `sort_order` is when it was starred, which the kind index
/// already orders by.
final class MessageFavoritesRepository {
  MessageFavoritesRepository(this._db);

  static const kind = 'messageFavorite';
  static const _previewLength = 200;

  final AppDatabase _db;

  /// Every favorite, as message to conversation.
  ///
  /// Follows the favorites alone: deleting a message removes its favorite in
  /// the same transaction, so message writes never need to re-run this.
  Stream<Map<String, String>> watchIndex() => _db
      .customSelect(
        'SELECT id, owner_id FROM extension_entity_rows WHERE kind = ?',
        variables: [const Variable<String>(kind)],
        readsFrom: {_db.extensionEntityRows},
      )
      .watch()
      .map(
        (rows) => {
          for (final row in rows)
            row.read<String>('id'): row.readNullable<String>('owner_id') ?? '',
        },
      );

  /// Stars [messageId] now, or at [at] when a removal is being undone.
  /// A message that is already starred, or gone, is left as it is.
  Future<void> add(String messageId, {DateTime? at}) async {
    final time = (at ?? DateTime.now()).microsecondsSinceEpoch;
    await _db.customInsert(
      'INSERT OR IGNORE INTO extension_entity_rows '
      '(kind, id, sort_order, owner_id, payload, updated_at) '
      "SELECT ?, m.id, ?, m.conversation_id, '{}', ? "
      "FROM message_rows m WHERE m.id = ? AND m.role = 'assistant'",
      variables: [
        const Variable<String>(kind),
        Variable<int>(time),
        Variable<int>(time),
        Variable<String>(messageId),
      ],
      updates: {_db.extensionEntityRows},
    );
  }

  /// Removes the star and returns when it was given, for [add] to restore.
  Future<DateTime?> remove(String messageId) async {
    final rows = await _db.customWriteReturning(
      'DELETE FROM extension_entity_rows WHERE kind = ? AND id = ? '
      'RETURNING sort_order',
      variables: [const Variable<String>(kind), Variable<String>(messageId)],
      updates: {_db.extensionEntityRows},
      updateKind: UpdateKind.delete,
    );
    final row = rows.singleOrNull;
    return row == null
        ? null
        : DateTime.fromMicrosecondsSinceEpoch(row.read<int>('sort_order'));
  }

  /// Drops favorites whose message no longer exists.
  ///
  /// Deleting a message or a conversation removes them as it goes; this
  /// covers the paths that replace chat rows wholesale.
  Future<void> sweep() => _db.customUpdate(
    'DELETE FROM extension_entity_rows WHERE kind = ? AND NOT EXISTS '
    '(SELECT 1 FROM message_rows m WHERE m.id = extension_entity_rows.id)',
    variables: [const Variable<String>(kind)],
    updates: {_db.extensionEntityRows},
    updateKind: UpdateKind.delete,
  );

  static const _ids = '(SELECT value FROM json_each(?))';

  Future<int> countInConversations(Iterable<String> ids) =>
      _count('f.owner_id IN $_ids', ids);

  Future<int> countAmong(Iterable<String> ids, {bool allVersions = false}) =>
      _count(
        allVersions
            ? '(m.conversation_id, COALESCE(m.group_id, m.id)) IN '
                  '(SELECT s.conversation_id, COALESCE(s.group_id, s.id) '
                  'FROM message_rows s WHERE s.id IN $_ids)'
            : 'f.id IN $_ids',
        ids,
      );

  // Delete confirmations need a current count even before the UI's star
  // subscription has delivered its first snapshot.
  Future<int> _count(String predicate, Iterable<String> ids) async {
    if (ids.isEmpty) return 0;
    final row = await _db
        .customSelect(
          'SELECT COUNT(*) AS n FROM extension_entity_rows f '
          'JOIN message_rows m ON m.id = f.id AND m.conversation_id = f.owner_id '
          'WHERE f.kind = ? AND $predicate',
          variables: [
            const Variable<String>(kind),
            Variable<String>(jsonEncode(ids.toList())),
          ],
        )
        .getSingle();
    return row.read<int>('n');
  }

  // Only a local thumbnail URI leaves SQLite. A question's images and
  // inline image bodies are never needed to render a favorite row.
  static const _thumbnail = r'''
    (SELECT i.payload ->> 'uri' FROM message_part_rows i
     WHERE i.revision_id = p.id AND i.kind = 'image'
       AND CASE WHEN json_valid(i.payload) THEN
         json_type(i.payload, '$.uri') = 'text' AND i.payload ->> 'uri' <> ''
         AND COALESCE(i.payload ->> 'unavailable', 0) = 0
         AND i.payload ->> 'uri' NOT LIKE 'data:%'
         AND i.payload ->> 'uri' NOT LIKE 'http://%'
         AND i.payload ->> 'uri' NOT LIKE 'https://%' END
     ORDER BY i.ordinal LIMIT 1)
  ''';

  /// Use the preceding question when only one of its revisions could have
  /// been used for this reply. Chat history does not record which version
  /// the user selected for a regeneration.
  static String _pageSql({required bool cursor}) =>
      '''
    WITH page AS MATERIALIZED (
      SELECT f.id, f.sort_order, m.conversation_id, m.version, m.timestamp,
        m.message_order, COALESCE(m.group_id, m.id) AS gid,
        c.title, c.assistant_id
      FROM extension_entity_rows f
      JOIN message_rows m ON m.id = f.id AND m.conversation_id = f.owner_id
      JOIN conversation_rows c ON c.id = m.conversation_id
      WHERE f.kind = ? ${cursor ? 'AND (f.sort_order, f.id) < (?, ?)' : ''}
      ORDER BY f.sort_order DESC, f.id DESC
      LIMIT ?
    ), reply_versions AS (
      -- Drive both indexed lookups from this page, including null-group
      -- anchors whose id is the group id of a later revision.
      SELECT p.id, p.version, v.version AS sibling_version, v.message_order
      FROM page p CROSS JOIN message_rows v
      WHERE v.conversation_id = p.conversation_id AND v.group_id = p.gid
      UNION ALL
      SELECT p.id, p.version, v.version, v.message_order
      FROM page p CROSS JOIN message_rows v
      WHERE v.id = p.gid AND v.group_id IS NULL
        AND v.conversation_id = p.conversation_id
    ), reply_groups AS (
      SELECT id, COUNT(*) AS version_count,
        SUM(sibling_version < version) AS version_index,
        MIN(message_order) AS first_order
      FROM reply_versions GROUP BY id
    ), placed AS MATERIALIZED (
      SELECT p.*, g.version_count, g.version_index, g.first_order,
        (SELECT CASE WHEN u.role = 'user' THEN COALESCE(u.group_id, u.id) END
          FROM message_rows u
          WHERE u.conversation_id = p.conversation_id AND u.role IN ('user','assistant')
            AND u.message_order < g.first_order
            -- A later revision occupies the same position as its first row.
            AND NOT EXISTS (SELECT 1 FROM message_rows a INDEXED BY idx_messages_group
              WHERE a.conversation_id = u.conversation_id AND a.group_id = COALESCE(u.group_id,u.id)
                AND a.message_order < u.message_order)
            AND NOT EXISTS (SELECT 1 FROM message_rows a
              WHERE a.id = u.group_id AND a.group_id IS NULL AND a.conversation_id = u.conversation_id
                AND a.message_order < u.message_order)
          ORDER BY u.message_order DESC LIMIT 1) AS question_gid
      FROM page p JOIN reply_groups g ON g.id = p.id
    )
    SELECT p.*, $_thumbnail AS image_uri,
      -- A surviving edit cannot establish that the original was never used.
      (SELECT CASE WHEN COUNT(*) = 1 AND MIN(q.version) = 0 THEN MIN(q.id) END FROM (
        SELECT v.id, v.version, v.timestamp, v.message_order FROM message_rows v
        WHERE v.conversation_id = p.conversation_id AND v.group_id = p.question_gid
        UNION ALL
        SELECT v.id, v.version, v.timestamp, v.message_order FROM message_rows v
        WHERE v.id = p.question_gid AND v.group_id IS NULL
          AND v.conversation_id = p.conversation_id
      ) q WHERE q.timestamp < p.timestamp OR (q.timestamp = p.timestamp AND
        (q.message_order < p.message_order OR
          (p.version > 0 AND p.message_order = p.first_order)))) AS question_id
    FROM placed p
    ORDER BY p.sort_order DESC, p.id DESC
  ''';

  /// Favorites starred before [after], newest first.
  Future<List<MessageFavorite>> page({
    MessageFavorite? after,
    int limit = 30,
  }) async {
    final rows = await _db
        .customSelect(
          _pageSql(cursor: after != null),
          variables: [
            const Variable<String>(kind),
            if (after != null) ...[
              Variable<int>(after.favoritedAt.microsecondsSinceEpoch),
              Variable<String>(after.messageId),
            ],
            Variable<int>(limit),
          ],
        )
        .get();
    if (rows.isEmpty) return const [];
    final texts = <String, String>{};
    // Text is cut to a preview on the worker; only that crosses isolates.
    final parts = await _db
        .customSelect(
          'SELECT p.revision_id, kelivo_preview_text(p.payload) AS value '
          'FROM message_part_rows p '
          "WHERE p.kind = 'text' "
          'AND p.revision_id IN (SELECT value FROM json_each(?)) '
          'ORDER BY p.revision_id, p.ordinal',
          variables: [
            Variable<String>(
              jsonEncode([
                for (final row in rows) ...[
                  row.read<String>('id'),
                  ?row.readNullable<String>('question_id'),
                ],
              ]),
            ),
          ],
        )
        .get();
    for (final part in parts) {
      final id = part.read<String>('revision_id');
      final value = part.read<String>('value');
      if (value.isNotEmpty) {
        final text = texts[id];
        // A clipped preview is already full; a short one may be a remark
        // before a tool call, with the answer in the parts after it.
        if (text == null) {
          texts[id] = value;
        } else if (!text.endsWith('…') && text.length < _previewLength) {
          final combined = '$text $value';
          texts[id] = combined.length <= _previewLength
              ? combined
              : '${truncateHeadUtf16Safe(combined, _previewLength).trimRight()}…';
        }
      }
    }
    return [
      for (final row in rows)
        MessageFavorite(
          messageId: row.read<String>('id'),
          conversationId: row.read<String>('conversation_id'),
          conversationTitle: row.read<String>('title'),
          assistantId: row.readNullable<String>('assistant_id'),
          favoritedAt: DateTime.fromMicrosecondsSinceEpoch(
            row.read<int>('sort_order'),
          ),
          versionIndex: row.read<int>('version_index'),
          versionCount: row.read<int>('version_count'),
          question: texts[row.readNullable<String>('question_id')],
          excerpt: texts[row.read<String>('id')] ?? '',
          imageUri: row.readNullable<String>('image_uri'),
        ),
    ];
  }
}
