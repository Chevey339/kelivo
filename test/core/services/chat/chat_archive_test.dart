import 'dart:async';
import 'dart:io';

import 'package:Kelivo/core/database/business_settings_router.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/composer_draft.dart';
import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../../support/recovery_snapshot_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpRecoverySnapshotPaths();
  late ChatService chat;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    chat = ChatService();
    await chat.init();
  });
  tearDown(() => chat.close());

  Future<void> reopen() async {
    await chat.close();
    chat = ChatService();
    await chat.init();
  }

  Future<void> waitForDeletion(String id) async {
    if (chat.getConversation(id) == null) return;
    final deleted = Completer<void>();
    void check() {
      if (chat.getConversation(id) == null && !deleted.isCompleted) {
        deleted.complete();
      }
    }

    chat.addListener(check);
    try {
      await deleted.future.timeout(const Duration(seconds: 5));
    } finally {
      chat.removeListener(check);
    }
  }

  test(
    'batch archive publishes once, keeps favorites and order, hides both searches before LIMIT',
    () async {
      final older = await chat.createConversation(
        title: 'First',
        assistantId: 'a',
      );
      await chat.addMessage(
        conversationId: older.id,
        role: 'user',
        content: 'needle',
      );
      final saved = await chat.createConversation(
        title: 'Saved',
        assistantId: 'a',
      );
      final reply = await chat.addMessage(
        conversationId: saved.id,
        role: 'assistant',
        parts: const [
          TextPart('needle'),
          FilePart(
            uri: 'https://example.org/doc',
            name: 'doc',
            mime: 'text/plain',
          ),
        ],
      );
      final repo = chat.chatRepositoryOrNull!;
      await repo.favorites.add(reply.id);
      await chat.togglePinConversation(saved.id);
      await chat.updateConversationSummary(saved.id, 'summary', 1);
      await chat.updateConversationExtras(
        saved.id,
        (extras) => extras..['workspace'] = 'w',
      );
      final updatedAt = chat.getConversation(saved.id)!.updatedAt;
      final other = await chat.createConversation(title: 'Another');
      expect(chat.getAllConversations(), hasLength(3));
      await chat.catchUpSearchIndex();
      expect(await chat.searchMessages(tokens: ['needle']), hasLength(2));
      final revision = chat.conversationListRevision;
      var notified = 0;
      chat.addListener(() => notified++);
      expect(
        await chat.archiveConversations([
          saved.id,
          saved.id,
          other.id,
          'missing',
        ]),
        2,
      );
      expect(notified, 1);
      expect(chat.conversationListRevision, revision + 1);
      expect(chat.currentConversationId, isNull);
      expect(chat.getAllConversations().single.id, older.id);
      expect(chat.getListedConversation(saved.id), isNull);
      expect(chat.getCompleteConversation(saved.id), isNull);
      expect(chat.getAllCompleteConversations(), hasLength(3));
      expect(chat.getPinnedConversations(), isEmpty);
      expect(chat.getConversationsWithSummaryForAssistant('a'), isEmpty);
      expect(
        (await chat.searchMessages(
          tokens: ['needle'],
          limit: 1,
        )).single.conversationId,
        older.id,
      );
      expect(
        (await chat.searchConversationMatches(
          tokens: ['needle'],
        )).map((m) => m.conversationId),
        [older.id],
      );
      expect(
        await repo.searchConversationMatches(
          tokens: ['saved'],
          conversationId: saved.id,
        ),
        isEmpty,
      );
      expect(await repo.readTombstones(), isEmpty);
      expect(await chat.archiveConversations([saved.id]), 0);

      await reopen();
      expect(chat.archiveRetentionDays, 0);
      expect(chat.getAllConversations().single.id, older.id);
      final archived = chat.getArchivedConversations().firstWhere(
        (c) => c.id == saved.id,
      );
      expect(chat.getMessageCount(saved.id), -1);
      expect(await chat.restoreArchivedConversation(archived), 1);
      expect(chat.getMessageCount(saved.id), -1);
      final restored = chat.getPinnedConversations().single;
      expect(restored.id, saved.id);
      expect(restored.assistantId, 'a');
      expect(restored.extras['workspace'], 'w');
      expect(restored.summary, 'summary');
      expect(restored.updatedAt.isAtSameMomentAs(updatedAt), isTrue);
      final restoredReply = (await chat.loadMessages(saved.id)).single;
      expect(restoredReply.id, reply.id);
      expect(restoredReply.parts.whereType<FilePart>().single.name, 'doc');
      expect(
        (await chat.chatRepositoryOrNull!.favorites.page()).single.messageId,
        reply.id,
      );
      expect(await chat.searchMessages(tokens: ['needle']), hasLength(2));
      expect(await chat.deleteArchivedConversation(archived), isFalse);
      expect(await chat.restoreArchivedConversation(archived), 0);
      expect(chat.getArchivedConversations().single.id, other.id);
    },
  );

  test(
    'backup merge retains archive without exposing messages or losing favorites',
    () async {
      final c = await chat.createConversation(title: 'Snapshot');
      final reply = await chat.addMessage(
        conversationId: c.id,
        role: 'assistant',
        content: 'saved',
      );
      await chat.chatRepositoryOrNull!.favorites.add(reply.id);
      await chat.archiveConversations([c.id]);
      final stamp = chat.getArchivedConversations().single.archivedAtMillis;
      final dir = await Directory.systemTemp.createTemp('archive_merge_');
      addTearDown(() => dir.delete(recursive: true));
      final backup = File('${dir.path}/snapshot.db');
      await chat.createBackupDatabaseSnapshot(backup);
      expect(
        await chat.deleteArchivedConversation(
          chat.getArchivedConversations().single,
        ),
        isTrue,
      );
      expect(await chat.chatRepositoryOrNull!.favorites.page(), isEmpty);
      expect(await chat.chatRepositoryOrNull!.getMessage(reply.id), isNull);
      await chat.mergeDatabaseSnapshot(backup);
      expect(chat.getAllConversations(), isEmpty);
      final saved = chat.getArchivedConversations().single;
      expect(saved.archivedAtMillis, stamp);
      await chat.restoreArchivedConversation(saved);
      expect((await chat.loadMessages(saved.id)).single.content, 'saved');
      expect(
        (await chat.chatRepositoryOrNull!.favorites.page())
            .single
            .conversationId,
        saved.id,
      );
    },
  );

  test(
    'active generation rejects the batch and archiving blocks a queued send',
    () async {
      final a = await chat.createConversation(title: 'Busy');
      final b = await chat.createConversation(title: 'Idle');
      Future<void> send(String id) async {
        await chat.beginSendGeneration(
          conversationId: id,
          userParts: const [TextPart('hello')],
          modelId: 'm',
          providerId: 'p',
        );
      }

      await send(a.id);
      expect(await chat.archiveConversations([a.id, b.id]), 0);
      expect(chat.getArchivedConversations(), isEmpty);
      final archived = chat.archiveConversations([b.id]);
      await expectLater(send(b.id), throwsStateError);
      expect(await archived, 1);
      expect(chat.getAllConversations().single.id, a.id);
      expect(await chat.chatRepositoryOrNull!.getMessageCount(b.id), 0);
    },
  );

  test(
    'a queued restore wins over stale purge, including the database precondition',
    () async {
      final c = await chat.createConversation(title: 'Race');
      await chat.archiveConversations([c.id]);
      final saved = chat.getArchivedConversations().single;
      final restore = chat.restoreArchivedConversation(saved);
      expect(await chat.deleteArchivedConversation(saved), isFalse);
      expect(await restore, 1);
      final repo = chat.chatRepositoryOrNull!;
      await expectLater(
        repo.deleteConversation(
          c.id,
          archive: (
            timestamp: saved.archivedAtMillis!,
            childIds: const [],
            checkBeforeCommit: () {},
          ),
        ),
        throwsStateError,
      );
      expect(await repo.getConversation(c.id), isNotNull);
      expect(await repo.readTombstones(), isEmpty);
    },
  );

  test(
    'preset drafts stay with their archived chat across new chat and restart',
    () async {
      final c = await chat.createDraftConversation(
        assistantId: 'a',
        reuseNewEntry: true,
      );
      await chat.addMessage(
        conversationId: c.id,
        role: 'assistant',
        content: 'Welcome',
      );
      final drafts = chat.composerDrafts!;
      await drafts.load(c.id);
      drafts.setInput(c.id, const ComposerDraftInput(text: 'still editing'));
      expect(await chat.archiveConversations([c.id]), 1);
      await reopen();
      final next = await chat.createDraftConversation(
        assistantId: 'a',
        reuseNewEntry: true,
      );
      expect(next.id, isNot(c.id));
      expect(chat.currentConversationId, next.id);
      await chat.restoreArchivedConversation(
        chat.getArchivedConversations().single,
      );
      expect(
        (await chat.composerDrafts!.load(c.id)).compose.text,
        'still editing',
      );
      expect((await chat.loadMessages(c.id)).single.content, 'Welcome');
    },
  );

  test(
    'a queued summary cannot re-grant tools revoked before archiving',
    () async {
      final c = await chat.createConversation(title: 'Permissions');
      await chat.updateConversationExtras(
        c.id,
        ToolPermissionMode.fullAccess.applyTo,
      );
      final revoked = chat.updateConversationExtras(
        c.id,
        ToolPermissionMode.requestApproval.applyTo,
      );
      final summary = chat.updateConversationSummary(c.id, 'finished', 1);
      final archive = chat.archiveConversations([c.id]);
      await Future.wait([revoked, summary]);
      expect(await archive, 1);
      await reopen();
      final archived = chat.getArchivedConversations().single;
      expect(archived.summary, 'finished');
      expect(
        ToolPermissionMode.fromExtras(archived.extras),
        ToolPermissionMode.requestApproval,
      );
    },
  );

  test(
    'turning off cleanup cancels an expired deletion waiting on a subtask',
    () async {
      final c = await chat.createConversation(title: 'Keep');
      await chat.chatRepositoryOrNull!.setConversationArchive({c.id}, 1000);
      await reopen();
      final started = Completer<void>();
      final release = Completer<void>();
      chat.beforeRemovingSubtask = (id, {messages, group}) async {
        started.complete();
        await release.future;
      };
      await chat.setArchiveRetentionDays(7);
      try {
        await started.future.timeout(const Duration(seconds: 5));
        await chat.setArchiveRetentionDays(0);
      } finally {
        release.complete();
      }
      // Wait behind the in-flight deletion on this conversation's writer.
      expect(
        await chat.restoreArchivedConversation(
          chat.getArchivedConversations().single,
        ),
        1,
      );
      expect(await chat.chatRepositoryOrNull!.readTombstones(), isEmpty);
      expect(chat.getListedConversation(c.id), isNotNull);
    },
  );

  test(
    'expiration removes the archived parent and only its own child chats',
    () async {
      final a = await chat.createConversation(title: 'Expire');
      final b = await chat.createConversation(title: 'Other');
      for (final c in [a, b]) {
        final m = await chat.addMessage(
          conversationId: c.id,
          role: 'assistant',
          content: 'delegate',
        );
        await chat.createSubtasks(c.id, m.id, [
          Conversation(
            id: 'child-${c.id}',
            title: 'Task',
            extras: {
              'subagent': {'parent': c.id, 'message': m.id, 'group': m.id},
            },
          ),
        ]);
      }
      await chat.chatRepositoryOrNull!.setConversationArchive({a.id}, 1000);
      await reopen();
      expect(chat.isArchived('child-${a.id}'), isTrue);
      await chat.setArchiveRetentionDays(7);
      await waitForDeletion(a.id);
      expect(chat.getConversation('child-${a.id}'), isNull);
      expect(
        await chat.chatRepositoryOrNull!.getConversation('child-${a.id}'),
        isNull,
      );
      expect(
        await chat.chatRepositoryOrNull!.getConversation('child-${b.id}'),
        isNotNull,
      );
    },
  );

  test(
    'malformed import rolls back the entire selection without hiding chats',
    () async {
      final a = await chat.createConversation(title: 'Good');
      final b = await chat.createConversation(title: 'Invalid');
      final repo = chat.chatRepositoryOrNull!;
      final raw = sqlite.sqlite3.open(repo.databaseFile!.path);
      try {
        raw.execute(
          "UPDATE conversation_rows SET extras_json='[]' WHERE id=?",
          [b.id],
        );
      } finally {
        raw.close();
      }
      await expectLater(
        chat.archiveConversations([a.id, b.id]),
        throwsStateError,
      );
      expect(chat.getArchivedConversations(), isEmpty);
      expect((await repo.getConversation(a.id))!.archivedAtMillis, isNull);
    },
  );

  test('queued edits apply the last selection to the restored chat', () async {
    final c = await chat.createConversation(title: 'Edits');
    final archived = chat.archiveConversations([c.id]);
    final changed = chat.setConversationModel(
      c.id,
      providerKey: 'p',
      modelId: 'm',
    );
    final cleared = chat.setConversationModel(c.id);
    final pin = chat.setConversationsPinned([c.id], true);
    final unpin = chat.setConversationsPinned([c.id], false);
    final suggestions = chat.updateConversationSuggestions(c.id, ['First']);
    final clearSuggestions = chat.clearConversationSuggestions(c.id);
    expect(await archived, 1);
    await changed;
    await cleared;
    expect(await pin, 1);
    expect(await unpin, 1);
    await Future.wait([suggestions, clearSuggestions]);
    await reopen();
    final saved = chat.getArchivedConversations().single;
    expect(saved.chatModelId, isNull);
    expect(saved.isPinned, isFalse);
    expect(saved.chatSuggestions, isEmpty);
  });

  test(
    'retention requires local opt-in and only purges expired archived chats',
    () async {
      Future<Conversation> seed(int age) async {
        final c = await chat.createConversation(title: 'Age $age');
        await chat.chatRepositoryOrNull!.setConversationArchive({
          c.id,
        }, DateTime.now().subtract(Duration(days: age)).millisecondsSinceEpoch);
        return c;
      }

      final old = await seed(91);
      final recent = await seed(8);
      final active = await chat.createConversation(title: 'Not archived');
      SharedPreferences.setMockInitialValues({
        BusinessKeyRegistry.archiveRetentionKey: -1,
      });
      await reopen();
      expect(chat.archiveRetentionDays, 0);
      expect(chat.getArchivedConversations(), hasLength(2));
      await expectLater(chat.setArchiveRetentionDays(1), throwsArgumentError);
      await chat.setArchiveRetentionDays(90);
      await waitForDeletion(old.id);
      expect(chat.getArchivedConversations().single.id, recent.id);
      await reopen();
      expect(chat.archiveRetentionDays, 90);
      await chat.setArchiveRetentionDays(7);
      await waitForDeletion(recent.id);
      expect(chat.getArchivedConversations(), isEmpty);
      expect(chat.getAllConversations().single.id, active.id);
      expect(
        (await chat.chatRepositoryOrNull!.readTombstones()).map(
          (e) => e.entityId,
        ),
        unorderedEquals([old.id, recent.id]),
      );
      await chat.setArchiveRetentionDays(0);
    },
  );
}
