import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

/// Disposable lookups for manual attachment removal. SQLite updates the keys
/// for forks, imports and external writes without a separate backfill queue.
abstract final class AttachmentLookupIndex {
  // Search ASCII delimiters as bytes to avoid counting UTF-8 characters on
  // every streaming text update. Tool paths require a slash, a backslash
  // (including JSON escapes) or an HTML entity.
  static const _body = 'CAST(payload AS BLOB)';
  static const parts =
      """
    kind IN ('image','file')
    OR (kind='tool_call' AND (instr($_body,x'2f') OR instr($_body,x'5c') OR instr($_body,x'26')))
    OR (kind='text' AND (instr($_body,CAST('](' AS BLOB)) OR instr($_body,CAST(']:' AS BLOB))
        OR instr($_body,CAST('<' AS BLOB))))""";

  // Only simple portable paths can be compared verbatim. An empty key means
  // that the storage worker must decode the row. Never index attachment bytes.
  static const _uri = r"json_extract(payload,'$.uri')";
  // Alternative ASCII escapes such as %61 are decoded by the worker.
  static String _simplePath(String field) =>
      """
      ($field GLOB 'kelivo-file:///upload/*' OR $field GLOB 'kelivo-file:///images/*'
       OR $field GLOB 'kelivo-file:///avatars/*')
      AND $field NOT GLOB 'kelivo-file:///*/*/*'
      AND length(CAST($field AS BLOB))<=1024
      AND substr($field,length('kelivo-file:///')+1) NOT GLOB '*[^a-zA-Z0-9_./%-]*'
      AND replace($field,'%20',' ') NOT GLOB '*%[0-7]*'""";

  // SQLite NOCASE only folds ASCII. On filesystems with case or Unicode
  // equivalence, leave non-ASCII comparisons to the actual filesystem.
  static final _foldNames =
      Platform.isMacOS || Platform.isIOS || Platform.isWindows;
  // Non-ASCII characters for which NFD(casefold(character)) is all ASCII.
  // Treat their stored names as ambiguous. When selected, also look up
  // their ASCII spelling. Only a real path match authorizes a change.
  static const _asciiFolds = {
    'ß': 'ss',
    'ẞ': 'ss',
    'ſ': 's',
    '\u037e': ';',
    '\u1fef': '`',
    'K': 'k',
    'ﬀ': 'ff',
    'ﬁ': 'fi',
    'ﬂ': 'fl',
    'ﬃ': 'ffi',
    'ﬄ': 'ffl',
    'ﬅ': 'st',
    'ﬆ': 'st',
  };
  static const _unicodeKey = '#unicode';
  static final _escapedUtf8 = RegExp('%[89a-fA-F]');
  static Iterable<String> lookupKeys(String uri) sync* {
    if (!_foldNames || !_escapedUtf8.hasMatch(uri)) {
      yield uri;
      return;
    }
    yield _unicodeKey;
    var ascii = uri;
    for (final entry in _asciiFolds.entries) {
      ascii = ascii.replaceAll(
        Uri.encodeComponent(entry.key),
        Uri.encodeComponent(entry.value),
      );
    }
    if (!_escapedUtf8.hasMatch(ascii)) yield ascii;
  }

  static String _pathKey(String field) {
    if (!_foldNames) return field;
    final alternate = _asciiFolds.keys
        .map((char) => "instr(upper($field),'${Uri.encodeComponent(char)}')")
        .join(' OR ');
    return """CASE WHEN $field NOT GLOB '*%[89a-fA-F]*' THEN $field
      WHEN $alternate THEN '' ELSE '$_unicodeKey' END""";
  }

  // A bare web link is common in text and tool results. After removing web
  // scheme separators, a local path would still need a leading slash, a
  // delimiter before it, a backslash, or an entity. Preserve all ambiguous
  // rows, including escaped JSON, NULs and mixed web/local destinations.
  static const _webOnly =
      '''
    instr($_body,CAST('http' AS BLOB))
    AND NOT instr($_body,x'00') AND NOT instr($_body,x'5c') AND NOT instr($_body,x'26')
    AND payload NOT GLOB '/*'
    AND replace(replace(payload,'https://','https:'),'http://','http:')
        NOT GLOB '*[^a-zA-Z0-9_.%-]/*' ''';

  static final _partKey =
      """
    CASE WHEN kind IN ('image','file') AND json_valid(payload) THEN CASE
      WHEN $_uri GLOB 'data:*' OR $_uri GLOB 'http:*' OR $_uri GLOB 'https:*'
        OR $_uri IN ('kelivo:deleted-image','kelivo:deleted-file') THEN NULL
      WHEN ${_simplePath(_uri)} THEN ${_pathKey(_uri)}
      ELSE '' END
    WHEN kind IN ('text','tool_call') AND $_webOnly THEN NULL
    ELSE '' END COLLATE NOCASE""";

  // A content-addressed asset can share a thumbnail or secondary upload even
  // when the primary path is unrelated to the selection.
  static final _assetKey =
      """
    CASE WHEN extras_json='{}' AND thumbnail_path IS NULL AND ${_simplePath('path')}
    THEN ${_pathKey('path')} ELSE '' END COLLATE NOCASE""";

  static const _selected = 'IN (SELECT value FROM json_each(?))';
  static final selectedParts = '($parts) AND $_partKey $_selected';
  static final selectedAssets = '$_assetKey $_selected';

  static const _partsIndex = 'idx_storage_attachment_uri';
  static const _assetsIndex = 'idx_storage_asset_path';

  // Build once on the storage worker, never on app startup or gallery open.
  static void ensureInstalled(Database db) {
    db.execute(
      'CREATE INDEX IF NOT EXISTS $_partsIndex '
      'ON message_part_rows($_partKey) WHERE $parts',
    );
    db.execute(
      'CREATE INDEX IF NOT EXISTS $_assetsIndex ON asset_rows($_assetKey)',
    );
  }

  static const discardStatements = [
    'DROP INDEX IF EXISTS $_partsIndex',
    'DROP INDEX IF EXISTS $_assetsIndex',
  ];
}
