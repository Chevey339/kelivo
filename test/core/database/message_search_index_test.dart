import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';

void main() {
  late Directory root;
  late File file;
  late ChatDatabaseRepository repository;
  final day = DateTime.utc(2026, 7, 12);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('message_search_index_');
    file = File('${root.path}/search.sqlite');
    repository = ChatDatabaseRepository.open(file: file);
  });
  tearDown(() async {
    await repository.close();
    await root.delete(recursive: true);
  });

  Conversation conversation(
    String id, {
    String? assistantId,
    Map<String, int> versionSelections = const {},
  }) => Conversation(
    id: id,
    title: id,
    createdAt: day,
    updatedAt: day,
    assistantId: assistantId,
    versionSelections: versionSelections,
  );

  ChatMessage message(
    String id,
    String content, {
    String conversationId = 'c1',
    String role = 'assistant',
    int minute = 0,
    String? groupId,
    int version = 0,
  }) => ChatMessage(
    id: id,
    role: role,
    content: content,
    timestamp: day.add(Duration(minutes: minute)),
    conversationId: conversationId,
    groupId: groupId,
    version: version,
  );

  Future<void> put(
    List<Conversation> conversations,
    List<ChatMessage> messages,
  ) => repository.putMigrationBatch(
    conversations: conversations,
    messages: [
      for (final (index, message) in messages.indexed)
        (message: message, messageOrder: index),
    ],
    toolEventsByMessageId: const {},
    geminiSignaturesByMessageId: const {},
  );

  Future<List<String>> search(
    String query, {
    Set<String>? assistantIds,
    Set<String> excluded = const {},
    int limit = 2000,
  }) async {
    await repository.messageSearch.catchUp();
    final hits = await repository.searchMessages(
      tokens: query.split(' '),
      assistantIds: assistantIds,
      excludedConversationIds: excluded,
      limit: limit,
    );
    return [for (final hit in hits) hit.messageId];
  }

  test('short Chinese words match through the index, newest first', () async {
    await put(
      [conversation('c1')],
      [
        message('old', '今天天气不错', minute: 1),
        message('new', '明天的天气预报', minute: 2),
        message('other', '气温和天空', minute: 3),
      ],
    );

    expect(await search('天气'), ['new', 'old']);
    expect(await search('气'), ['other', 'new', 'old']);
    expect(await search('天气预报'), ['new']);
    expect(await search('气天'), isEmpty);

    final plan = await repository.messageSearch.debugQueryPlan(['天气']);
    expect(plan, contains('SCAN f VIRTUAL TABLE INDEX 0:M'));
    expect(plan, contains('SEARCH p USING INTEGER PRIMARY KEY'));
    expect(plan, isNot(contains('SCAN p')));
  });

  test('words match by prefix and every word must be in one message', () async {
    await put(
      [conversation('c1')],
      [
        message('both', 'Flutter animation guide', minute: 1),
        message('one', 'Flutter layout', minute: 2),
        message('mixed', 'Flutter动画曲线', minute: 3),
      ],
    );

    expect(await search('flut'), ['mixed', 'one', 'both']);
    expect(await search('flutter anim'), ['both']);
    expect(await search('utter'), isEmpty);
    expect(await search('flutter动画'), ['mixed']);
    expect(await search('++'), isEmpty);
  });

  test('scope keeps the assistant and unowned conversations', () async {
    await put(
      [
        conversation('mine', assistantId: 'a1'),
        conversation('theirs', assistantId: 'a2'),
        conversation('unowned'),
      ],
      [
        message('m1', 'needle', conversationId: 'mine', minute: 1),
        message('m2', 'needle', conversationId: 'theirs', minute: 2),
        message('m3', 'needle', conversationId: 'unowned', minute: 3),
      ],
    );

    expect(await search('needle'), ['m3', 'm2', 'm1']);
    expect(await search('needle', assistantIds: {'a1'}), ['m3', 'm1']);
    expect(await search('needle', excluded: {'unowned'}), ['m2', 'm1']);
    expect(await search('needle', limit: 1), ['m3']);
  });

  test('only the version on screen is searchable', () async {
    await put(
      [
        conversation('c1', versionSelections: const {'picked': 0, 'gone': 9}),
      ],
      [
        message('p0', 'needle picked', groupId: 'picked', version: 0),
        message('p1', 'needle newer', groupId: 'picked', version: 1),
        message('g0', 'needle stale', groupId: 'gone', version: 0),
        message('g1', 'needle latest', groupId: 'gone', version: 1),
        message('solo', 'needle alone'),
        message('solo-v1', 'needle regenerated', groupId: 'solo', version: 1),
        message('tool', 'needle tool', role: 'tool'),
      ],
    );

    expect((await search('needle')).toSet(), {'p0', 'g1', 'solo-v1'});

    // Each hit finds its versions by index, never by reading the whole
    // conversation, which is what keeps one very long topic fast.
    final plan = await repository.messageSearch.debugQueryPlan(['needle']);
    expect(plan, contains('(conversation_id=? AND group_id=?)'));
    expect(plan, isNot(contains('(conversation_id=?)')));
    expect(plan, isNot(contains('SCAN v')));
  });

  test('edits and deletions reach the index on the next catch-up', () async {
    final original = message('m1', 'first needle');
    await put([conversation('c1')], [original, message('m2', 'second needle')]);
    expect(await search('needle'), hasLength(2));

    await repository.updateMessage(original.copyWith(content: 'rewritten'));
    expect(await repository.messageSearch.pendingCount(), greaterThan(0));
    expect(await search('needle'), ['m2']);
    expect(await search('rewritten'), ['m1']);

    await repository.deleteConversation('c1');
    expect(await search('rewritten'), isEmpty);
    expect(await repository.messageSearch.pendingCount(), 0);
  });

  test('a streaming message appears once it is finalized', () async {
    final streaming = message('m1', '').copyWith(isStreaming: true);
    await put([conversation('c1')], [streaming]);
    await repository.updateStreamingCheckpoint(
      streaming.copyWith(content: 'partial needle'),
      const [],
    );
    expect(await search('needle'), isEmpty);

    await repository.updateStreamingCheckpoint(
      streaming.copyWith(content: 'final needle', isStreaming: false),
      const [],
    );
    expect(await search('needle'), ['m1']);
    expect(await search('partial'), isEmpty);
  });

  test('hidden reasoning is not searchable and excerpts stay short', () async {
    final body = '${'intro ' * 400}the needle is here ${'outro ' * 400}';
    await put(
      [conversation('c1')],
      [message('m1', '<think>secretword</think>$body')],
    );

    expect(await search('secretword'), isEmpty);
    await repository.messageSearch.catchUp();
    final hits = await repository.searchMessages(tokens: const ['needle']);
    final snippets = await repository.messageSearch.snippets(hits, const [
      'needle',
    ]);
    final snippet = snippets['m1']!;
    expect(snippet.text, contains('needle'));
    expect(snippet.text.length, lessThan(200));
    expect(hits.single.surfaceKey, isNull);
  });

  test('a legacy index is replaced and rebuilt from the queue', () async {
    await put([conversation('c1')], [message('m1', '历史消息 legacy')]);
    await repository.close();
    final raw = sqlite.sqlite3.open(file.path);
    raw.execute('''
      CREATE VIRTUAL TABLE message_search_fts USING fts5(
        revision_id UNINDEXED, conversation_id UNINDEXED, payload,
        content='message_part_rows', content_rowid='part_id');
      CREATE TRIGGER message_search_fts_insert AFTER INSERT ON message_part_rows
      BEGIN SELECT 1; END;
    ''');
    raw.close();
    repository = ChatDatabaseRepository.open(file: file);

    final remaining = <int>[];
    await repository.messageSearch.catchUp(onProgress: remaining.add);
    expect(remaining, [0]);
    expect(await search('历史'), ['m1']);

    await repository.close();
    final check = sqlite.sqlite3.open(file.path);
    addTearDown(check.close);
    check.execute(
      "INSERT INTO message_search_fts(message_search_fts) "
      "VALUES('integrity-check');",
    );
    expect(
      check.select(
        "SELECT name FROM sqlite_master WHERE name LIKE 'message_search_fts_%' "
        "AND type = 'trigger'",
      ),
      isEmpty,
    );
    repository = ChatDatabaseRepository.open(file: file);
  });

  test('a restored snapshot drops the index it arrived with', () async {
    await put([conversation('c1')], [message('m1', 'needle')]);
    expect(await search('needle'), ['m1']);
    await repository.close();

    // An incoming snapshot can still carry its writer's search index.
    await ChatDatabaseRepository.prepareSnapshotForRestore(file);
    final restored = sqlite.sqlite3.open(file.path);
    expect(
      restored.select(
        "SELECT name FROM sqlite_master WHERE name LIKE 'message_search_%'",
      ),
      isEmpty,
    );
    restored.close();

    repository = ChatDatabaseRepository.open(file: file);
    expect(await repository.messageSearch.pendingCount(), 1);
    expect(await search('needle'), ['m1']);
  });
}
