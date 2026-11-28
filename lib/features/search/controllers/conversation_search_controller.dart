import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/database/business_preferences.dart';
import '../../../core/database/business_settings_router.dart';
import '../../../core/database/message_search_index.dart';
import '../../../core/models/conversation.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../utils/searchable_text.dart';

enum ConversationSearchScope { assistant, all }

/// The messages of one conversation that match, newest first.
final class ConversationSearchGroup {
  const ConversationSearchGroup(this.conversation, this.hits);

  final Conversation conversation;
  final List<MessageSearchHit> hits;
}

/// Search state shared by the mobile page and the desktop panel.
///
/// Titles are filtered from the in-memory conversation list as the user
/// types. Message hits come from the index as bare identifiers; excerpts are
/// loaded only for rows that are built.
class ConversationSearchController extends ChangeNotifier {
  ConversationSearchController({
    required ChatService chatService,
    required AssistantProvider assistantProvider,
    required BusinessPreferences businessPreferences,
  }) : _chat = chatService,
       _assistants = assistantProvider,
       _preferences = businessPreferences {
    unawaited(_loadRecentQueries());
  }

  /// More hits than anyone scrolls through; the list says when it is cut.
  static const hitLimit = 2000;
  static const recentLimit = 8;
  static const _debounce = Duration(milliseconds: 150);
  static const _prefetchedGroups = 24;

  /// A wait shorter than this shows no indicator at all.
  static const _busyDelay = Duration(milliseconds: 300);

  /// A queue this short is indexed before the search instead of beside it.
  @visibleForTesting
  int inlineIndexParts = 2000;

  final ChatService _chat;
  final AssistantProvider _assistants;
  final BusinessPreferences _preferences;

  String _query = '';
  List<String> _tokens = const [];
  ConversationSearchScope _scope = ConversationSearchScope.assistant;
  List<Conversation> _topics = const [];
  List<ConversationSearchGroup> _groups = const [];
  int _messageCount = 0;
  bool _truncated = false;
  bool _settled = true;
  bool _busy = false;
  double? _indexProgress;
  List<String> _recentQueries = const [];

  int _generation = 0;
  int _resultsRevision = 0;
  List<String> _resultTokens = const [];
  Timer? _debounceTimer;
  Timer? _busyTimer;
  Future<void>? _indexing;
  final _snippets = <String, MessageSearchSnippet>{};
  final _wanted = <String, MessageSearchHit>{};
  bool _snippetLoadScheduled = false;

  String get query => _query;
  List<String> get tokens => _tokens;
  bool get hasQuery => _tokens.isNotEmpty;
  ConversationSearchScope get scope => _scope;

  /// Conversations whose title contains every query word.
  List<Conversation> get topics => _topics;
  List<ConversationSearchGroup> get groups => _groups;
  int get messageCount => _messageCount;

  /// More messages matched than [hitLimit].
  bool get truncated => _truncated;

  /// The message results belong to the current query and scope. Until then
  /// the previous results stay in place.
  bool get settled => _settled;

  /// Changes whenever a new set of message results replaces the old one.
  int get resultsRevision => _resultsRevision;

  /// A message search has been running long enough to show an indicator.
  bool get busy => _busy;

  /// Fraction of the history indexed so far, while a long build is running.
  double? get indexProgress => _indexProgress;
  List<String> get recentQueries => _recentQueries;

  bool _inScope(Conversation conversation, String? assistantId) =>
      _scope == ConversationSearchScope.all ||
      conversation.assistantId == null ||
      _assistants.resolveConversationAssistant(conversation.assistantId)?.id ==
          assistantId;

  /// Conversations in the current scope, most recently updated first.
  List<Conversation> scopedConversations() {
    final assistantId = _assistants.currentAssistantId;
    return [
      for (final conversation in _chat.getAllConversations())
        if (_inScope(conversation, assistantId)) conversation,
    ];
  }

  void setQuery(String value) {
    if (value == _query) return;
    _query = value;
    _refresh(_debounce);
  }

  void setScope(ConversationSearchScope value) {
    if (value == _scope) return;
    _scope = value;
    _refresh(Duration.zero);
  }

  /// Re-runs the current query against data that may have changed.
  void refresh() => _refresh(Duration.zero);

  void clear() {
    _query = '';
    _refresh(Duration.zero);
  }

  void _refresh(Duration delay) {
    final generation = ++_generation;
    _debounceTimer?.cancel();
    _tokens = searchTokens(_query);
    if (_tokens.isEmpty) {
      _topics = const [];
      _publish(const [], const [], count: 0, truncated: false);
      _setBusy(false);
      notifyListeners();
      return;
    }
    _topics = [
      for (final conversation in scopedConversations())
        if (_tokens.every(conversation.title.toLowerCase().contains))
          conversation,
    ];
    _settled = false;
    notifyListeners();
    _debounceTimer = Timer(delay, () => unawaited(_searchMessages(generation)));
  }

  void _publish(
    List<ConversationSearchGroup> groups,
    List<String> tokens, {
    required int count,
    required bool truncated,
  }) {
    _groups = groups;
    _resultTokens = tokens;
    _messageCount = count;
    _truncated = truncated;
    _settled = true;
    _resultsRevision++;
    _snippets.clear();
    _wanted.clear();
  }

  void _setBusy(bool value) {
    _busyTimer?.cancel();
    _busyTimer = null;
    _busy = value;
  }

  Future<void> _searchMessages(int generation) async {
    _busyTimer ??= Timer(_busyDelay, () {
      _busy = true;
      notifyListeners();
    });
    try {
      await _prepareIndex();
      if (generation != _generation) return;
      final conversations = {
        for (final conversation in _chat.getAllConversations())
          conversation.id: conversation,
      };
      final assistantId = _assistants.currentAssistantId;
      final hits = await _chat.searchMessages(
        tokens: _tokens,
        assistantIds: _scope == ConversationSearchScope.all
            ? null
            : {
                for (final conversation in conversations.values)
                  if (conversation.assistantId != null &&
                      _inScope(conversation, assistantId))
                    conversation.assistantId!,
              },
        limit: hitLimit + 1,
      );
      if (generation != _generation) return;
      final grouped = <String, List<MessageSearchHit>>{};
      var count = 0;
      for (final hit in hits.take(hitLimit)) {
        if (!conversations.containsKey(hit.conversationId)) continue;
        grouped.putIfAbsent(hit.conversationId, () => []).add(hit);
        count++;
      }
      final groups = [
        for (final entry in grouped.entries)
          ConversationSearchGroup(conversations[entry.key]!, entry.value),
      ];
      // The rows painted first arrive complete, so nothing shifts under them.
      final tokens = _tokens;
      final leading = [
        for (final group in groups.take(_prefetchedGroups)) group.hits.first,
      ];
      final snippets = await _chat.loadSearchSnippets(leading, tokens);
      if (generation != _generation) return;
      _publish(groups, tokens, count: count, truncated: hits.length > hitLimit);
      for (final hit in leading) {
        _snippets[hit.messageId] =
            snippets[hit.messageId] ?? const MessageSearchSnippet('');
      }
    } finally {
      if (generation == _generation) {
        _setBusy(false);
        notifyListeners();
      }
    }
  }

  /// Brings the index up to date. A long first build runs beside the search,
  /// which then reads whatever is indexed and runs again when the build ends.
  Future<void> _prepareIndex() async {
    if (_indexing != null) return;
    final pending = await _chat.pendingSearchIndexParts();
    if (pending == 0 || _indexing != null) return;
    if (pending <= inlineIndexParts) return _chat.catchUpSearchIndex();
    _indexProgress = 0;
    notifyListeners();
    final building = _chat.catchUpSearchIndex(
      onProgress: (remaining) {
        final progress = (1 - remaining / pending).clamp(0.0, 1.0);
        if (progress - _indexProgress! < 0.01) return;
        _indexProgress = progress;
        notifyListeners();
      },
    );
    _indexing = building;
    // Only a finished build searches again: a failed one would fail again.
    unawaited(
      building
          .then(
            (_) => true,
            onError: (Object error, StackTrace stack) {
              Zone.current.handleUncaughtError(error, stack);
              return false;
            },
          )
          .then((finished) {
            _indexing = null;
            _indexProgress = null;
            if (finished && hasQuery) {
              refresh();
            } else {
              notifyListeners();
            }
          }),
    );
  }

  /// The excerpt for [hit], or null while it is being loaded.
  MessageSearchSnippet? snippetOf(MessageSearchHit hit) {
    final cached = _snippets[hit.messageId];
    if (cached != null) return cached;
    _wanted[hit.messageId] = hit;
    if (!_snippetLoadScheduled) {
      _snippetLoadScheduled = true;
      // One load for every row built in this frame.
      scheduleMicrotask(_loadSnippets);
    }
    return null;
  }

  Future<void> _loadSnippets() async {
    _snippetLoadScheduled = false;
    final revision = _resultsRevision;
    final hits = _wanted.values.toList();
    _wanted.clear();
    if (hits.isEmpty) return;
    final loaded = await _chat.loadSearchSnippets(hits, _resultTokens);
    if (revision != _resultsRevision) return;
    for (final hit in hits) {
      _snippets[hit.messageId] =
          loaded[hit.messageId] ?? const MessageSearchSnippet('');
    }
    notifyListeners();
  }

  Future<void> _loadRecentQueries() async {
    await _preferences.load();
    _recentQueries =
        _preferences.getStringList(
          BusinessKeyRegistry.conversationSearchRecentKey,
        ) ??
        const [];
    notifyListeners();
  }

  /// Remembers the current query once it led somewhere.
  Future<void> rememberQuery() async {
    final query = _query.trim();
    if (query.isEmpty) return;
    _recentQueries = [
      query,
      ..._recentQueries.where((recent) => recent != query),
    ].take(recentLimit).toList(growable: false);
    notifyListeners();
    await _preferences.setStringList(
      BusinessKeyRegistry.conversationSearchRecentKey,
      _recentQueries,
    );
  }

  Future<void> clearRecentQueries() async {
    _recentQueries = const [];
    notifyListeners();
    await _preferences.remove(BusinessKeyRegistry.conversationSearchRecentKey);
  }

  @override
  void dispose() {
    _generation++;
    _debounceTimer?.cancel();
    _busyTimer?.cancel();
    super.dispose();
  }
}
