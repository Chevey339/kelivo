import 'dart:convert';

/// Kimi Code sometimes sends a search status as a separate text block
/// immediately before the hosted call. Never strip a free-standing answer.
const _prefix = 'Search results for query:';
const _maxStatusLength = 512;

bool isKimiSearchStatusCandidate(StringBuffer text, int added) {
  if (text.length > _maxStatusLength) return false;
  if (text.length - added >= _prefix.length) return true;
  final value = text.toString();
  return value.length < _prefix.length
      ? _prefix.startsWith(value)
      : value.startsWith(_prefix);
}

bool hasKimiQuery(Map? input) =>
    (input?['query'] ?? '').toString().trim().isNotEmpty;

/// Return null for ordinary text. An empty query is still a status.
String? _statusQuery(String text, Object? next) {
  if (text.length > _maxStatusLength ||
      !text.startsWith(_prefix) ||
      next is! Map ||
      next['type'] != 'server_tool_use' ||
      next['name'] != 'web_search' ||
      (next['id'] ?? '').toString().isEmpty) {
    return null;
  }
  final suffix = text.substring(_prefix.length).trimRight();
  if (suffix.contains('\n') || suffix.contains('\r')) return null;
  return suffix.trimLeft();
}

/// Only mutate the freshly decoded reply. A query supplied by the call
/// takes precedence over one embedded in the status.
bool takeKimiSearchStatus(String text, Object? next) {
  final query = _statusQuery(text, next);
  if (query == null || next is! Map) return false;
  final input = next['input'];
  if (query.isNotEmpty && (input is! Map || !hasKimiQuery(input))) {
    next['input'] = {if (input is Map) ...input, 'query': query};
  }
  return true;
}

/// A recorded empty search may have produced two cards under different
/// ids. Never discard a client call or a search with actual results.
void cleanKimiSearchHistory(
  List<Map<String, dynamic>> blocks,
  Map<String, Map> cards,
  Set<String> skipped,
) {
  for (var i = 1; i < blocks.length; i++) {
    final previous = blocks[i - 1];
    final call = blocks[i];
    // Older cards may not have captured the query. Leave its only copy alone.
    if (previous['type'] != 'text' ||
        _statusQuery((previous['text'] ?? '').toString(), call) != '') {
      continue;
    }
    blocks[i - 1] = const {'type': 'text', 'text': ''};
    if (i + 1 >= blocks.length || cards.isEmpty) continue;
    final result = blocks[i + 1];
    if (result['type'] != 'web_search_tool_result' ||
        result['content'] is! List ||
        (result['content'] as List).isNotEmpty) {
      continue;
    }
    for (final id in [call['id'], result['tool_use_id']]) {
      if (cards[id] case {
        'metadata': {'server': true},
        'function': {'name': 'search_web', 'arguments': final String args},
      }) {
        try {
          final input = jsonDecode(args);
          if (input is Map && !hasKimiQuery(input)) {
            cards.remove(id);
            skipped.add(id);
          }
        } on FormatException {
          // Leave unrecognized cards to the normal history decoder.
        }
      }
    }
  }
}
