import 'dart:convert';

import 'package:markstream/markstream_core.dart';

/// Ordinary message metadata must not enter global-search results. Apply this
/// before inserting literal UI projection text, never to the completed mix.
String stripHiddenSearchBlocks(String source) => source
    .replaceAll(_geminiThoughtSignature, ' ')
    .replaceAll(_thinking, ' ')
    .replaceAll(_reasoning, ' ');

final _geminiThoughtSignature = RegExp(
  r'<!--\s*gemini_thought_signatures:.*?-->',
  dotAll: true,
);
final _thinking = RegExp(
  r'<(?:think|thought)>[\s\S]*?<\/(?:think|thought)>',
  caseSensitive: false,
);
final _reasoning = RegExp(
  r'<reasoning>[\s\S]*?<\/reasoning>',
  caseSensitive: false,
);

/// Generated interface source is never visible; its projected card text is
/// indexed separately by the GenUI search index. A closing fence may be
/// longer than the opening one.
final _interfaceFence = RegExp(
  r'^[ \t]*((`|~)\2{2,})[ \t]*kelivo-(ui|web)\b[^\n]*\n([\s\S]*?)(?:^[ \t]*\1\2*[ \t]*$|(?![\s\S]))',
  multiLine: true,
);

/// A web card shows the title and summary from its metadata line.
String _webCardText(String body) {
  final end = body.indexOf('\n');
  try {
    final meta = jsonDecode(end < 0 ? body : body.substring(0, end));
    if (meta is! Map) return '';
    return [meta['title'], meta['summary']].whereType<String>().join('\n');
  } on FormatException {
    return '';
  }
}

String _visibleSearchText(String source) =>
    stripHiddenSearchBlocks(source).replaceAllMapped(
      _interfaceFence,
      (fence) => fence[3] == 'web' ? ' ${_webCardText(fence[4]!)} ' : ' ',
    );

/// Scripts written without word separators: kana, Han and Hangul.
bool _isUnsegmented(int rune) =>
    (rune >= 0x3040 && rune <= 0x30ff) ||
    (rune >= 0x3400 && rune <= 0x9fff) ||
    (rune >= 0xac00 && rune <= 0xd7af) ||
    (rune >= 0xf900 && rune <= 0xfaff) ||
    (rune >= 0x20000 && rune <= 0x3ffff);

/// Whether [text] has a character the plain word tokenizer cannot split.
bool hasUnsegmentedScript(String text) => text.runes.any(_isUnsegmented);

String _separateUnsegmented(String text) {
  StringBuffer? out;
  var copied = 0;
  for (var i = 0; i < text.length; i++) {
    var rune = text.codeUnitAt(i);
    var width = 1;
    if (rune >= 0xd800 && rune <= 0xdbff && i + 1 < text.length) {
      final low = text.codeUnitAt(i + 1);
      if (low >= 0xdc00 && low <= 0xdfff) {
        rune = 0x10000 + ((rune - 0xd800) << 10) + (low - 0xdc00);
        width = 2;
      }
    }
    if (_isUnsegmented(rune)) {
      (out ??= StringBuffer())
        ..write(text.substring(copied, i))
        ..write(' ')
        ..write(text.substring(i, i + width))
        ..write(' ');
      copied = i + width;
    }
    i += width - 1;
  }
  if (out == null) return text;
  out.write(text.substring(copied));
  return out.toString();
}

/// The text the message index tokenizes for one stored text part.
///
/// A word tokenizer keeps a run of Chinese, Japanese or Korean as one token,
/// so every such character becomes its own token and a query matches them as
/// an adjacent phrase.
String searchIndexText(String source) =>
    _separateUnsegmented(_visibleSearchText(source));

/// Lower-cased, de-duplicated whitespace-separated query words.
List<String> searchTokens(String query) => query
    .toLowerCase()
    .split(RegExp(r'\s+'))
    .where((token) => token.isNotEmpty)
    .toSet()
    .take(_maxSearchTokens)
    .toList(growable: false);

const _maxSearchTokens = 8;
final _wordCharacter = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// FTS5 phrase for [token], or null when it has nothing the index tokenizes.
///
/// With [prefix], a trailing word still being typed also matches longer words.
String? searchMatchExpression(String token, {bool prefix = true}) {
  if (!_wordCharacter.hasMatch(token)) return null;
  final phrase = '"${_separateUnsegmented(token).replaceAll('"', '""')}"';
  if (!prefix) return phrase;
  final last = token.runes.last;
  final typing =
      !_isUnsegmented(last) &&
      _wordCharacter.hasMatch(String.fromCharCode(last));
  return typing ? '$phrase *' : phrase;
}

final _whitespace = RegExp(r'\s+');

/// A short excerpt of [source] around the first of [tokens].
String searchSnippet(String source, List<String> tokens, {int length = 160}) {
  final text = _visibleSearchText(source);
  final words = tokens.where((token) => token.isNotEmpty).toList();
  final hit = words.isEmpty
      ? -1
      : text.indexOf(
          RegExp(words.map(RegExp.escape).join('|'), caseSensitive: false),
        );
  var start = hit <= length ~/ 4 ? 0 : hit - length ~/ 4;
  var end = start + length * 2 < text.length ? start + length * 2 : text.length;
  bool splitsPair(int index) =>
      index > 0 &&
      index < text.length &&
      (text.codeUnitAt(index) & 0xfc00) == 0xdc00;
  if (splitsPair(start)) start--;
  if (splitsPair(end)) end--;
  var excerpt = text.substring(start, end).replaceAll(_whitespace, ' ').trim();
  final clipped = excerpt.length > length;
  if (clipped) {
    var cut = length;
    if ((excerpt.codeUnitAt(cut) & 0xfc00) == 0xdc00) cut--;
    excerpt = excerpt.substring(0, cut).trimRight();
  }
  return '${start > 0 ? '…' : ''}$excerpt'
      '${clipped || end < text.length ? '…' : ''}';
}

/// The opening of [source] as plain text, for a list that previews a message.
///
/// Markdown is read rather than shown: a preview of `**Note**: | a | b |`
/// that kept its syntax would be harder to recognise than the reply itself.
String messagePreviewText(String source, {int length = 200}) {
  final text = _visibleSearchText(source).trimLeft();
  // A long reply is cut before parsing; its first lines are all that show.
  var end = text.length < length * 4 ? text.length : length * 4;
  if (end < text.length && (text.codeUnitAt(end) & 0xfc00) == 0xdc00) end--;
  final plain = toPlainText(
    const MarkdownParser().parse(text.substring(0, end)),
  ).replaceAll(_whitespace, ' ').trim();
  if (plain.length <= length) {
    return end < text.length && plain.isNotEmpty ? '$plain…' : plain;
  }
  var cut = length;
  if ((plain.codeUnitAt(cut) & 0xfc00) == 0xdc00) cut--;
  return '${plain.substring(0, cut).trimRight()}…';
}
