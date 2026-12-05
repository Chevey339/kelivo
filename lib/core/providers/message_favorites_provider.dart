import 'dart:async';

import 'package:flutter/foundation.dart';

import '../database/message_favorites_repository.dart';

/// Which replies are starred, for the chat and for the favorites list.
class MessageFavoritesProvider extends ChangeNotifier {
  MessageFavoritesProvider(this._repository) {
    unawaited(_start());
  }

  final MessageFavoritesRepository _repository;
  StreamSubscription<Map<String, String>>? _changes;
  Map<String, String> _conversationOf = const {};
  bool _disposed = false;

  Future<void> _start() async {
    await _repository.sweep();
    if (_disposed) return;
    _changes = _repository.watchIndex().listen((index) {
      // The table is shared with other kinds, whose writes re-run the query.
      if (mapEquals(index, _conversationOf)) return;
      _conversationOf = index;
      notifyListeners();
    });
  }

  int get count => _conversationOf.length;

  bool isFavorite(String messageId) => _conversationOf.containsKey(messageId);

  /// How many of [messageIds] are starred.
  Future<int> countAmong(
    Iterable<String> messageIds, {
    bool allVersions = false,
  }) => _repository.countAmong(messageIds, allVersions: allVersions);

  /// How many starred replies [conversationIds] hold between them.
  Future<int> countInConversations(Iterable<String> conversationIds) =>
      _repository.countInConversations(conversationIds);

  Future<void> add(String messageId, {DateTime? at}) =>
      _repository.add(messageId, at: at);

  Future<DateTime?> remove(String messageId) => _repository.remove(messageId);

  Future<List<MessageFavorite>> page({
    MessageFavorite? after,
    int limit = 30,
  }) => _repository.page(after: after, limit: limit);

  @override
  void dispose() {
    _disposed = true;
    unawaited(_changes?.cancel());
    super.dispose();
  }
}
