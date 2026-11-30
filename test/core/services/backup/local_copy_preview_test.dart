import 'dart:io';

import 'package:drift/native.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/database/message_timeline_index.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/quote_ref.dart';
import 'package:Kelivo/core/services/backup/backup_cancel_token.dart';
import 'package:Kelivo/core/services/backup/backup_staging.dart';
import 'package:Kelivo/core/services/backup/local_copy_catalog.dart';
import 'package:Kelivo/core/services/backup/local_copy_preview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../../support/recovery_snapshot_fixture.dart';
import '../../database/generated_schema/schema_v1.dart' as v1;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpRecoverySnapshotPaths();
  late Directory root;
  setUp(
    () async =>
        root = await Directory.systemTemp.createTemp('kelivo_preview_test'),
  );
  tearDown(() => root.delete(recursive: true));

  LocalCopy copy(File file, LocalCopyKind kind) => LocalCopy(
    kind: kind,
    id: 'test-copy',
    file: file,
    createdAt: null,
    bytes: 0,
  );

  test(
    'archived copy pages chats and earlier messages and owns its working directory',
    () async {
      final archive = await writeRecoverySnapshot(
        File('${root.path}/copy.zip'),
        conversations: 43,
        messages: 45,
      );
      final source = await archive.readAsBytes();
      final preview = await LocalCopyPreview.open(
        copy(archive, LocalCopyKind.snapshot),
      );
      final staging = await BackupStaging.root();
      try {
        expect(preview.info.conversationCount, 43);
        await BackupStaging.sweep();
        final first = await preview.conversations(
          '',
          0,
          untitledTitle: 'New Chat',
        );
        final second = await preview.conversations(
          '',
          first.items.length,
          untitledTitle: 'New Chat',
        );
        expect(first.hasMore, isTrue);
        expect(second.hasMore, isFalse);
        expect(
          [...first.items, ...second.items].map((chat) => chat.id).toSet(),
          hasLength(43),
        );
        final chat = (await preview.conversations(
          'coNVERsation 0',
          0,
          untitledTitle: 'New Chat',
        )).items.single;
        expect(chat.excerpt, 'Retained message 0');
        expect(
          (await preview.conversations(
            '%',
            0,
            untitledTitle: 'New Chat',
          )).items,
          isEmpty,
        );
        final recent = await preview.messages(chat.id, null);
        expect(recent.items.first.id, 'message-44');
        expect(recent.hasMore, isTrue);
        final older = await preview.messages(chat.id, recent.items.last.id);
        expect(older.hasMore, isFalse);
        expect([...recent.items, ...older.items].map((m) => m.id), [
          for (var i = 44; i >= 0; i--) 'message-$i',
        ]);
        expect((await preview.messages('conversation-1', null)).items, isEmpty);
      } finally {
        await preview.close();
      }
      expect(await staging.list().toList(), isEmpty);
      expect(await archive.readAsBytes(), source);
    },
  );

  test(
    'retained database includes committed WAL, selected versions, text and attachment names',
    () async {
      final file = File('${root.path}/kelivo.db');
      final repo = ChatDatabaseRepository.open(file: file);
      addTearDown(repo.close);
      await repo.ensureReady();
      await repo.checkpoint();
      const id = 'chat';
      await repo.putMigrationBatch(
        conversations: [
          Conversation(id: 'untitled', title: ''),
          Conversation(
            id: id,
            title: 'МОСКВА 归档_100%',
            versionSelections: {'group': 0},
          ),
        ],
        messages: [
          (
            message: ChatMessage(
              id: 'chosen',
              groupId: 'group',
              conversationId: id,
              role: 'user',
              parts: const [TextPart('已选'), TextPart('问题$quotePlaceholder')],
              quotes: [
                QuoteRef(
                  id: 'q',
                  messageId: 'source',
                  start: 0,
                  end: 2,
                  text: '原话',
                  model: null,
                  createdAt: DateTime(2026),
                ),
              ],
            ),
            messageOrder: 0,
          ),
          (
            message: ChatMessage(
              id: 'other',
              groupId: 'group',
              version: 1,
              conversationId: id,
              role: 'user',
              content: '另一版本',
            ),
            messageOrder: 1,
          ),
          (
            message: ChatMessage(
              id: 'answer',
              conversationId: id,
              role: 'assistant',
              parts: const [
                TextPart('正文'),
                ImagePart(uri: 'file:///private/image.png'),
                FilePart(uri: 'file:///private/notes.pdf', name: 'notes.pdf'),
              ],
            ),
            messageOrder: 2,
          ),
          (
            message: ChatMessage(
              id: 'elsewhere',
              conversationId: 'untitled',
              groupId: 'group',
              role: 'user',
              content: 'Another chat',
            ),
            messageOrder: 0,
          ),
        ],
        toolEventsByMessageId: const {},
        geminiSignaturesByMessageId: const {},
      );
      final wal = File('${file.path}-wal');
      final walBefore = await wal.readAsBytes();
      expect(walBefore, isNotEmpty);
      final before = await file.readAsBytes();
      final preview = await LocalCopyPreview.open(
        copy(file, LocalCopyKind.displaced),
      );
      try {
        final chat = (await preview.conversations(
          'москва 归档_100%',
          0,
          untitledTitle: '新对话',
        )).items.single;
        expect(chat.excerpt, '已选问题');
        expect(
          (await preview.conversations(
            '新对话',
            0,
            untitledTitle: '新对话',
          )).items.single.id,
          'untitled',
        );
        final messages = (await preview.messages(chat.id, null)).items;
        expect(messages.map((m) => m.id), ['answer', 'chosen']);
        // The two chats reuse a group ID. Overlapping reads must only use
        // the temporary ordering index for the requested conversation.
        final switched = await Future.wait([
          preview.messages('untitled', null),
          preview.messages(id, 'answer'),
          preview.messages('untitled', 'answer'),
          preview.messages(id, 'other'),
        ]);
        expect(switched.map((page) => page.items.map((m) => m.id).toList()), [
          ['elsewhere'],
          ['chosen'],
          <String>[],
          <String>[],
        ]);
        expect(messages.last.quoteTexts, ['原话']);
        expect(messages.first.parts, [
          (kind: 'text', text: '正文'),
          (kind: 'image', text: ''),
          (kind: 'file', text: 'notes.pdf'),
        ]);
      } finally {
        await preview.close();
      }
      expect(await wal.readAsBytes(), walBefore);
      expect(await file.readAsBytes(), before);
    },
  );

  test('hot rollback journal is replayed only in the private preview', () async {
    final live = File('${root.path}/writer.sqlite');
    final retained = File('${root.path}/retained.sqlite');
    final repo = ChatDatabaseRepository.open(file: live);
    try {
      await repo.putMigrationBatch(
        conversations: [Conversation(id: 'chat', title: 'Committed title')],
        messages: [
          (
            message: ChatMessage(
              id: 'first',
              conversationId: 'chat',
              role: 'user',
              content: 'saved' * 32000,
            ),
            messageOrder: 0,
          ),
        ],
        toolEventsByMessageId: const {},
        geminiSignaturesByMessageId: const {},
      );
    } finally {
      await repo.close();
    }
    final writer = sqlite.sqlite3.open(live.path);
    try {
      writer.select('PRAGMA journal_mode=DELETE');
      writer.execute('PRAGMA synchronous=FULL');
      writer.execute('PRAGMA cache_size=3');
      writer.execute('BEGIN IMMEDIATE');
      writer.execute("UPDATE conversation_rows SET title='Uncommitted'");
      writer.execute(
        "UPDATE message_part_rows SET payload=replace(payload,'saved','other')",
      );
      // Capture the same files a crash would leave, after dirty pages spill.
      await live.copy(retained.path);
      await File('${live.path}-journal').copy('${retained.path}-journal');
      writer.execute('ROLLBACK');
    } finally {
      writer.close();
    }
    final journal = File('${retained.path}-journal');
    final before = await retained.readAsBytes();
    final journalBefore = await journal.readAsBytes();
    expect(journalBefore.take(8), [
      0xd9,
      0xd5,
      0x05,
      0xf9,
      0x20,
      0xa1,
      0x63,
      0xd7,
    ]);
    final preview = await LocalCopyPreview.open(
      copy(retained, LocalCopyKind.displaced),
    );
    try {
      final chat = (await preview.conversations(
        '',
        0,
        untitledTitle: 'New Chat',
      )).items.single;
      expect(chat.title, 'Committed title');
      expect(chat.excerpt, startsWith('savedsaved'));
    } finally {
      await preview.close();
    }
    expect(await retained.readAsBytes(), before);
    expect(await journal.readAsBytes(), journalBefore);
  });

  test(
    'an old schema is upgraded on the backup worker in the staged copy',
    () async {
      final source = File('${root.path}/old.sqlite');
      final old = v1.DatabaseAtV1(NativeDatabase(source));
      try {
        await old.customStatement('PRAGMA user_version=1');
        await old.customStatement(
          "INSERT INTO conversation_rows (id,title,created_at,updated_at,is_pinned,truncate_index,version_selections_json,last_summarized_message_count,chat_suggestions_json,last_memory_extracted_order) "
          "VALUES ('old','旧对话',1,1,0,-1,'{}',0,'[]',-1)",
        );
      } finally {
        await old.close();
      }
      final before = await source.readAsBytes();
      final preview = await LocalCopyPreview.open(
        copy(source, LocalCopyKind.displaced),
      );
      try {
        expect(
          (await preview.conversations(
            '旧',
            0,
            untitledTitle: '新对话',
          )).items.single.id,
          'old',
        );
      } finally {
        await preview.close();
      }
      expect(await source.readAsBytes(), before);
    },
  );

  test(
    'malformed optional metadata still allows reading the saved conversation',
    () async {
      final file = File('${root.path}/retained.sqlite');
      final repo = ChatDatabaseRepository.open(file: file);
      try {
        await repo.putMigrationBatch(
          conversations: [Conversation(id: 'chat', title: 'Chat')],
          messages: [
            (
              message: ChatMessage(
                id: 'a',
                conversationId: 'chat',
                role: 'user',
                parts: const [ImagePart(uri: 'file:///image')],
              ),
              messageOrder: 0,
            ),
            (
              message: ChatMessage(
                id: 'b',
                conversationId: 'chat',
                role: 'assistant',
                content: 'saved',
              ),
              messageOrder: 1,
            ),
          ],
          toolEventsByMessageId: const {},
          geminiSignaturesByMessageId: const {},
        );
      } finally {
        await repo.close();
      }
      final raw = sqlite.sqlite3.open(file.path);
      try {
        for (final sql in MessageTimelineIndex.discardStatements) {
          raw.execute(sql);
        }
        raw.execute(
          "UPDATE conversation_rows SET version_selections_json='invalid'",
        );
        raw.execute(
          "UPDATE message_rows SET extras_json='invalid' WHERE id='a'",
        );
        raw.execute("UPDATE message_rows SET extras_json=? WHERE id='b'", [
          '{"quotes":false}',
        ]);
      } finally {
        raw.close();
      }
      final preview = await LocalCopyPreview.open(
        copy(file, LocalCopyKind.displaced),
      );
      try {
        final chat = (await preview.conversations(
          '',
          0,
          untitledTitle: 'New Chat',
        )).items.single;
        expect(chat.excerpt, isEmpty);
        final messages = (await preview.messages(chat.id, null)).items;
        expect(messages.map((m) => m.id), ['b', 'a']);
        expect(messages.first.parts.single.text, 'saved');
        expect(messages.first.quoteTexts, isEmpty);
      } finally {
        await preview.close();
      }
    },
  );

  test(
    'closing during a read drains the worker before deleting the copy',
    () async {
      final file = await writeRecoverySnapshot(
        File('${root.path}/closing.zip'),
      );
      final preview = await LocalCopyPreview.open(
        copy(file, LocalCopyKind.snapshot),
      );
      final reading = preview.messages('conversation-0', null);
      await Future<void>.delayed(Duration.zero);
      final queued = preview.conversations('', 0, untitledTitle: 'New Chat');
      final closing = preview.close();
      expect(identical(closing, preview.close()), isTrue);
      expect((await reading).items, hasLength(40));
      final closed = throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'local_copy_preview_closed',
        ),
      );
      await expectLater(queued, closed);
      await closing;
      await expectLater(preview.messages('conversation-0', null), closed);
      expect(await (await BackupStaging.root()).list().length, 0);
    },
  );

  test('failed and cancelled inspection leave no temporary data', () async {
    final archive = copy(
      await File('${root.path}/bad.zip').writeAsBytes([1, 2, 3]),
      LocalCopyKind.snapshot,
    );
    await expectLater(LocalCopyPreview.open(archive), throwsA(anything));
    final token = BackupCancelToken()..cancel();
    addTearDown(token.dispose);
    await expectLater(
      LocalCopyPreview.open(archive, cancelToken: token),
      throwsA(isA<BackupCancelledException>()),
    );
    final staging = await BackupStaging.root();
    expect(await staging.list().toList(), isEmpty);
  });
}
