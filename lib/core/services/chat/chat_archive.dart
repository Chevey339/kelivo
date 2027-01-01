part of 'chat_service.dart';

extension ChatArchive on ChatService {
  static const retentionOptions = [0, 7, 30, 90];

  int get archiveRetentionDays => _archiveRetentionDays;

  bool isArchived(String id) {
    final conversation = getConversation(id);
    if (conversation == null) return false;
    if (conversation.archivedAtMillis != null) return true;
    final parent = conversation.subagent?['parent'];
    return parent is String &&
        _conversationsCache[parent]?.archivedAtMillis != null;
  }

  List<Conversation> getArchivedConversations() =>
      _conversationsCache.values
          .where(
            (c) =>
                c.archivedAtMillis != null &&
                c.subagent == null &&
                !_unpublishedForks.contains(c.id),
          )
          .toList()
        ..sort((a, b) => b.archivedAtMillis!.compareTo(a.archivedAtMillis!));

  Future<int> archiveConversations(Iterable<String> ids) =>
      _setArchive(ids.toSet(), archive: true);

  Future<int> restoreArchivedConversation(Conversation chat) =>
      _setArchive({chat.id}, archive: false, expected: chat.archivedAtMillis);

  // Reserve every selected chat before yielding. Existing publications finish
  // first; later sends and metadata edits see the new state after one SQL write.
  Future<int> _setArchive(
    Set<String> ids, {
    required bool archive,
    int? expected,
  }) async {
    if (!_initialized || ids.isEmpty || _closing || isReplacingData) return 0;
    final pending = [for (final id in ids) ?_conversationPublications[id]];
    final done = Completer<void>();
    for (final id in ids) {
      _conversationPublications[id] = done.future;
    }
    try {
      if (pending.isNotEmpty) await Future.wait(pending);
      if (_closing || isReplacingData) return 0;
      final targets = <String>{
        for (final id in ids)
          if (archive
              ? getListedConversation(id) != null
              : expected != null &&
                    _conversationsCache[id]?.archivedAtMillis == expected)
            id,
      };
      if (targets.isEmpty) return 0;
      final timestamp = archive ? DateTime.now().millisecondsSinceEpoch : null;
      if (!await _repo.setConversationArchive(targets, timestamp)) return 0;
      for (final id in targets) {
        final current = _conversationsCache[id];
        if (current == null) continue;
        final extras = Map<String, dynamic>.of(current.extras);
        if (timestamp == null) {
          extras.remove(Conversation.archiveKey);
        } else {
          extras[Conversation.archiveKey] = timestamp;
        }
        _conversationsCache[id] = current.copyWith(extras: extras);
      }
      if (archive && targets.contains(_currentConversationId)) {
        _currentConversationId = null;
      }
      _bumpConversationListRevision();
      _scheduleArchiveCleanup();
      notifyListeners();
      return targets.length;
    } finally {
      for (final id in ids) {
        if (identical(_conversationPublications[id], done.future)) {
          _conversationPublications.remove(id);
        }
      }
      done.complete();
    }
  }

  /// Validate the same archive instance again after any queued restore.
  Future<bool> deleteArchivedConversation(Conversation chat) async {
    final removed = await _removeArchived(chat);
    if (removed) _publishArchiveDeletion();
    return removed;
  }

  void _publishArchiveDeletion() {
    if (_closing) return;
    _bumpConversationListRevision();
    _queueAssetMaintenance();
    notifyListeners();
  }

  Future<bool> _removeArchived(
    Conversation chat, {
    int? retention,
    List<String>? childIds,
  }) => _serializeConversationPublication(chat.id, () async {
    final stamp = chat.archivedAtMillis;
    if (stamp == null ||
        _closing ||
        isReplacingData ||
        (retention != null && _archiveRetentionDays != retention) ||
        _conversationsCache[chat.id]?.archivedAtMillis != stamp) {
      return false;
    }
    final removed = await _deletePersistedConversation(
      chat.id,
      bump: false,
      archive: (
        timestamp: stamp,
        childIds:
            childIds ?? [for (final child in subtasksFor(chat.id)) child.id],
        // Cancel the transaction if the user changed the cleanup policy
        // while we waited for a subtask or the composer writer.
        checkBeforeCommit: () {
          if (_closing ||
              isReplacingData ||
              (retention != null && retention != _archiveRetentionDays)) {
            throw StateError('archive_changed');
          }
        },
      ),
    );
    if (removed) _contextCompression?.forget(chat.id);
    return removed;
  });

  Future<int> _readArchiveRetention() async {
    try {
      final value = (await SharedPreferences.getInstance()).get(
        BusinessKeyRegistry.archiveRetentionKey,
      );
      if (value is int && retentionOptions.contains(value)) return value;
    } catch (_) {
      // Never start destructive maintenance without a valid local opt-in.
    }
    return 0;
  }

  Future<void> setArchiveRetentionDays(int days) async {
    if (!retentionOptions.contains(days)) throw ArgumentError.value(days);
    if (days == _archiveRetentionDays) return;
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setInt(BusinessKeyRegistry.archiveRetentionKey, days)) {
      throw StateError('archive_retention_save_failed');
    }
    _archiveRetentionDays = days;
    _scheduleArchiveCleanup();
    notifyListeners();
  }

  // Only an opted-in device with archived chats needs a timer. No polling,
  // no message reads and no per-chat timers. A suspended timer resumes on wake.
  void _scheduleArchiveCleanup({bool retry = false}) {
    _archiveTimer?.cancel();
    _archiveTimer = null;
    if (_closing ||
        safeLaunch ||
        _archiveRetentionDays == 0 ||
        _archiveCleanup != null) {
      return;
    }
    int? oldest;
    for (final c in _conversationsCache.values) {
      final stamp = c.archivedAtMillis;
      if (stamp != null &&
          c.subagent == null &&
          (oldest == null || stamp < oldest)) {
        oldest = stamp;
      }
    }
    if (oldest == null) return;
    final remaining =
        oldest +
        Duration(days: _archiveRetentionDays).inMilliseconds -
        DateTime.now().millisecondsSinceEpoch;
    final delay = Duration(
      milliseconds: remaining.clamp(
        retry ? const Duration(minutes: 5).inMilliseconds : 0,
        const Duration(days: 1).inMilliseconds,
      ),
    );
    _archiveTimer = Timer(delay, () {
      _archiveTimer = null;
      _archiveCleanup = Future<void>.microtask(_cleanExpiredArchive);
    });
  }

  Future<void> _cleanExpiredArchive() async {
    var retry = false;
    var changed = false;
    try {
      final days = _archiveRetentionDays;
      if (days == 0 || _closing) return;
      final cutoff = DateTime.now()
          .subtract(Duration(days: days))
          .millisecondsSinceEpoch;
      final expired = [
        for (final chat in _conversationsCache.values)
          if (chat.archivedAtMillis case final int stamp
              when stamp <= cutoff && chat.subagent == null)
            chat,
      ];
      if (expired.isEmpty) return;
      // Archived parents cannot start new subtasks. Resolve the children once
      // for the batch, then SQLite verifies ownership by primary key.
      final children = _subagentsByParent ??= _indexSubagents();
      for (final chat in expired) {
        if (_closing || days != _archiveRetentionDays || isReplacingData) {
          retry = true;
          break;
        }
        if (await _removeArchived(
          chat,
          retention: days,
          childIds: children[chat.id] ?? const [],
        )) {
          changed = true;
        }
      }
    } catch (error) {
      retry = true;
      debugPrint('Archive cleanup failed: ${error.runtimeType}');
    } finally {
      _archiveCleanup = null;
      if (changed) _publishArchiveDeletion();
      _scheduleArchiveCleanup(retry: retry);
    }
  }
}
