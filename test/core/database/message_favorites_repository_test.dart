import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/database/message_favorites_repository.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/message_part.dart';

void main() {
  late Directory root;
  late ChatDatabaseRepository repository;
  late MessageFavoritesRepository favorites;
  final day = DateTime.utc(2026, 11, 28);

  ChatDatabaseRepository open(String name) =>
      ChatDatabaseRepository.open(file: File('${root.path}/$name.sqlite'));

  setUp(() async {
    root = await Directory.systemTemp.createTemp('message_favorites_');
    repository = open('live');
    await repository.ensureReady();
    favorites = repository.favorites;
  });
  tearDown(() async {
    await repository.close();
    await root.delete(recursive: true);
  });

  ChatMessage message(
    String id,
    String content, {
    String conversationId = 'c1',
    String role = 'assistant',
    String? groupId,
    int version = 0,
    List<MessagePart>? parts,
  }) => ChatMessage(
    id: id,
    role: role,
    content: parts == null ? content : null,
    parts: parts,
    timestamp: day,
    conversationId: conversationId,
    groupId: groupId,
    version: version,
  );

  Future<void> put(
    List<ChatMessage> messages, {
    ChatDatabaseRepository? into,
    String title = 'Linear algebra',
    String? assistantId,
  }) => (into ?? repository).putMigrationBatch(
    conversations: [
      Conversation(
        id: messages.first.conversationId,
        title: title,
        createdAt: day,
        updatedAt: day,
        assistantId: assistantId,
        messageIds: [for (final message in messages) message.id],
      ),
    ],
    messages: [
      for (final (index, message) in messages.indexed)
        (message: message, messageOrder: index),
    ],
    toolEventsByMessageId: const {},
    geminiSignaturesByMessageId: const {},
  );

  Future<List<String>> listed() async => [
    for (final favorite in await favorites.page()) favorite.messageId,
  ];

  test(
    'a favorite retains its reply version and shows an identifiable question',
    () async {
      // The question was edited and the reply regenerated: each new version
      // is appended after everything that existed then.
      await put([
        message('u1', 'What is an eigenvector?', role: 'user', groupId: 'u1'),
        message('a1', 'A **direction** that survives.', groupId: 'a1'),
        message(
          'u1b',
          'Explain eigenvectors without the definition',
          role: 'user',
          groupId: 'u1',
          version: 1,
        ),
        message(
          'a1b',
          '## Picture it\n\nThink of a *stretch*:\n\n'
              '- most vectors turn\n- a few only `scale`\n\n'
              '| axis | factor |\n| --- | --- |\n| x | 2 |',
          groupId: 'a1',
          version: 1,
        ),
        message('a1c', 'Third attempt.', groupId: 'a1', version: 2),
      ], assistantId: 'math');

      await favorites.add('a1b');

      expect(await favorites.watchIndex().first, {'a1b': 'c1'});
      final favorite = (await favorites.page()).single;
      expect(favorite.messageId, 'a1b');
      expect(favorite.conversationId, 'c1');
      expect(favorite.conversationTitle, 'Linear algebra');
      expect(favorite.assistantId, 'math');
      expect((favorite.versionIndex, favorite.versionCount), (1, 3));
      // Either version of the question could have been selected for the
      // regeneration. The list uses the conversation title in that case.
      expect(favorite.question, isNull);
      expect(
        favorite.excerpt,
        startsWith('Picture it Think of a stretch: '),
        reason: 'markdown is read, not shown',
      );
      expect(favorite.excerpt, isNot(contains('|')));
      expect(favorite.excerpt, isNot(contains('`')));
      expect(favorite.imageUri, isNull);

      await favorites.add('a1');
      final first = (await favorites.page()).firstWhere(
        (favorite) => favorite.messageId == 'a1',
      );
      expect(first.question, 'What is an eigenvector?');
      expect((first.versionIndex, first.versionCount), (0, 3));

      await repository.deleteMessage('a1');
      // The remaining reply was moved to the original anchor, before u1b.
      expect((await favorites.page()).single.question, isNull);
      await repository.deleteMessage('u1');
      // The remaining edit does not tell us whether the deleted original
      // had been selected when the reply was regenerated.
      expect((await favorites.page()).single.question, isNull);
    },
  );

  test(
    'a deleted question does not borrow the previous turn’s title',
    () async {
      await put([
        message('u1', 'First question', role: 'user'),
        message('a1', 'First reply'),
        message('u2', 'Second question', role: 'user'),
        message('a2', 'Second reply'),
      ]);
      await favorites.add('a2');
      expect((await favorites.page()).single.question, 'Second question');
      await repository.deleteMessage('u2');
      expect((await favorites.page()).single.question, isNull);
    },
  );

  test(
    'a null-group anchor and its later revision share the same turn',
    () async {
      await put([
        message('u', 'Original question', role: 'user'),
        message('a', 'Original answer'),
        message('b', 'Another answer', groupId: 'a', version: 3),
      ]);
      final raw = sqlite.sqlite3.open('${root.path}/live.sqlite');
      raw.execute(
        "UPDATE message_rows SET group_id = NULL WHERE id IN ('u', 'a')",
      );
      raw.close();
      await favorites.add('b');
      final favorite = (await favorites.page()).single;
      expect(favorite.question, 'Original question');
      expect((favorite.versionIndex, favorite.versionCount), (1, 2));
    },
  );

  test(
    'previews skip hidden reasoning and use the first available image',
    () async {
      await put([
        message(
          'a1',
          '',
          parts: const [
            TextPart('<think>secret plan</think>Two covers, as asked.'),
            ImagePart(uri: 'https://example.com/remote.jpg'),
            ImagePart(uri: 'data:image/png;base64,AAAA'),
            ImagePart(uri: 'kelivo:deleted-image', unavailable: true),
            ImagePart(uri: '/images/cover-2.png'),
          ],
        ),
        message('a2', '', parts: const [ImagePart(uri: '/images/only.png')]),
      ]);
      await favorites.add('a1', at: day);
      await favorites.add('a2', at: day.add(const Duration(seconds: 1)));

      final [imageOnly, withText] = await favorites.page();
      expect(withText.excerpt, 'Two covers, as asked.');
      expect(withText.imageUri, '/images/cover-2.png');
      // No question precedes either reply; the list falls back to the title.
      expect(withText.question, isNull);
      expect(imageOnly.excerpt, isEmpty);
      expect(imageOnly.imageUri, '/images/only.png');
    },
  );

  test(
    'starring twice keeps the first star, and an undo keeps its place',
    () async {
      await put([for (var i = 0; i < 4; i++) message('a$i', 'reply $i')]);
      for (var i = 0; i < 4; i++) {
        await favorites.add('a$i', at: day.add(Duration(minutes: i)));
      }
      await favorites.add('a1');
      await favorites.add('missing');
      expect(await listed(), ['a3', 'a2', 'a1', 'a0']);

      final starredAt = await favorites.remove('a2');
      expect(starredAt?.toUtc(), day.add(const Duration(minutes: 2)));
      expect(await favorites.remove('a2'), isNull);
      expect(await listed(), ['a3', 'a1', 'a0']);

      await favorites.add('a2', at: starredAt);
      expect(await listed(), ['a3', 'a2', 'a1', 'a0']);

      final head = await favorites.page(limit: 3);
      final tail = await favorites.page(after: head.last, limit: 3);
      expect(
        [for (final favorite in head) favorite.messageId],
        ['a3', 'a2', 'a1'],
      );
      expect([for (final favorite in tail) favorite.messageId], ['a0']);
    },
  );

  test(
    'deleting a reply or its conversation takes the favorite with it',
    () async {
      await put([
        message('u1', 'question', role: 'user', groupId: 'u1'),
        message('a1', 'first', groupId: 'a1'),
        message('a1b', 'second', groupId: 'a1', version: 1),
      ]);
      await put([message('b1', 'elsewhere', conversationId: 'c2')]);
      for (final id in ['a1', 'a1b', 'b1']) {
        await favorites.add(id);
      }
      expect(await favorites.countInConversations(['c1']), 2);
      expect(await favorites.countAmong(['a1']), 1);
      expect(await favorites.countAmong(['a1'], allVersions: true), 2);

      await repository.deleteMessage('a1');
      expect(await favorites.watchIndex().first, {'a1b': 'c1', 'b1': 'c2'});

      await repository.deleteConversation('c1');
      expect(await favorites.watchIndex().first, {'b1': 'c2'});

      final changes = StreamIterator(favorites.watchIndex());
      addTearDown(changes.cancel);
      expect(await changes.moveNext(), isTrue);
      expect(changes.current, {'b1': 'c2'});
      final cleared = changes.moveNext();
      await repository.clearAllData();
      expect(await cleared.timeout(const Duration(seconds: 5)), isTrue);
      expect(changes.current, isEmpty);
      expect(await favorites.watchIndex().first, isEmpty);
    },
  );

  test('a favorite without its message is not listed, and is swept', () async {
    await put([message('a1', 'kept')]);
    await favorites.add('a1');
    // A path that replaces chat rows wholesale never visits the favorites.
    final raw = sqlite.sqlite3.open('${root.path}/live.sqlite');
    raw.execute(
      'INSERT INTO extension_entity_rows '
      '(kind, id, sort_order, owner_id, payload, updated_at) '
      "VALUES ('messageFavorite', 'gone', 1, 'c2', '{}', 1)",
    );
    raw.close();

    expect(await listed(), ['a1']);
    expect(await favorites.watchIndex().first, hasLength(2));
    await favorites.sweep();
    expect(await favorites.watchIndex().first, {'a1': 'c1'});
  });

  test('merging a backup brings favorites along under the merged ids', () async {
    final source = open('source');
    await source.ensureReady();
    // Same conversation id, different content: the import is given new ids.
    await put([message('a1', 'local reply')], title: 'Local');
    await put(
      [message('a1', 'imported reply')],
      into: source,
      title: 'Imported',
    );
    await source.favorites.add('a1', at: day);
    await source.close();
    final snapshot = File('${root.path}/source.sqlite');
    await put([message('local-only', 'local', conversationId: 'c2')]);
    final raw = sqlite.sqlite3.open(snapshot.path);
    raw.execute(
      "INSERT INTO extension_entity_rows(kind,id,sort_order,owner_id,payload,updated_at) "
      "VALUES ('messageFavorite','local-only',1,'c2','{}',1)",
    );
    raw.close();

    await repository.mergeBackupSnapshot(snapshot);

    final favorite = (await favorites.page()).single;
    expect(favorite.conversationTitle, 'Imported');
    expect(favorite.messageId, isNot('a1'));
    expect(favorite.excerpt, 'imported reply');
    expect(favorite.favoritedAt.toUtc(), day);

    await repository.mergeBackupSnapshot(snapshot);
    expect(await favorites.page(), hasLength(1));
  });
}
