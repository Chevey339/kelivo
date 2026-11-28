import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/database/message_search_index.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/search/controllers/conversation_search_controller.dart';

import '../../../support/business_test_harness.dart';

/// The real index and queries, without the application's startup.
class _SearchChatService extends ChatService {
  _SearchChatService(this.repository);

  final ChatDatabaseRepository repository;
  final conversations = <Conversation>[];
  int searches = 0;

  @override
  List<Conversation> getAllConversations() =>
      [...conversations]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  @override
  Future<List<MessageSearchHit>> searchMessages({
    required List<String> tokens,
    Set<String>? assistantIds,
    int limit = 2000,
  }) {
    searches++;
    return repository.searchMessages(
      tokens: tokens,
      assistantIds: assistantIds,
      limit: limit,
    );
  }

  @override
  Future<Map<String, MessageSearchSnippet>> loadSearchSnippets(
    List<MessageSearchHit> hits,
    List<String> tokens,
  ) => repository.messageSearch.snippets(hits, tokens);

  @override
  Future<int> pendingSearchIndexParts() =>
      repository.messageSearch.pendingCount();

  @override
  Future<void> catchUpSearchIndex({void Function(int remaining)? onProgress}) =>
      repository.messageSearch.catchUp(onProgress: onProgress);
}

void main() {
  late Directory root;
  late ChatDatabaseRepository repository;
  late _SearchChatService chat;
  late AssistantProvider assistants;
  late ConversationSearchController controller;
  late BusinessPreferences preferences;
  late String first, second;
  final day = DateTime.utc(2026, 7, 12);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('conversation_search_');
    repository = ChatDatabaseRepository.open(
      file: File('${root.path}/search.sqlite'),
    );
    chat = _SearchChatService(repository);
    assistants = AssistantProvider(
      preferences: createBusinessTestPreferences(),
    );
    await assistants.loaded;
    first = await assistants.addAssistant(name: 'First');
    second = await assistants.addAssistant(name: 'Second');
    await assistants.setCurrentAssistant(first);
    preferences = createBusinessTestPreferences();
    controller = ConversationSearchController(
      chatService: chat,
      assistantProvider: assistants,
      businessPreferences: preferences,
    );
  });
  tearDown(() async {
    controller.dispose();
    assistants.dispose();
    chat.dispose();
    await repository.close();
    await root.delete(recursive: true);
  });

  Future<void> seed(
    String id, {
    String? assistantId,
    String? title,
    required List<String> messages,
    int hour = 0,
  }) async {
    final conversation = Conversation(
      id: id,
      title: title ?? id,
      createdAt: day,
      updatedAt: day.add(Duration(hours: hour)),
      assistantId: assistantId,
    );
    chat.conversations.add(conversation);
    await repository.putMigrationBatch(
      conversations: [conversation],
      messages: [
        for (final (index, text) in messages.indexed)
          (
            message: ChatMessage(
              id: '$id-$index',
              role: index.isEven ? 'user' : 'assistant',
              content: text,
              timestamp: day.add(Duration(hours: hour, minutes: index)),
              conversationId: id,
            ),
            messageOrder: index,
          ),
      ],
      toolEventsByMessageId: const {},
      geminiSignaturesByMessageId: const {},
    );
  }

  Future<void> settle() async {
    while (!controller.settled) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  test('titles answer at once and messages are grouped by topic', () async {
    await seed(
      'rag',
      assistantId: first,
      title: 'RAG 排查',
      messages: ['向量召回很差', '先看向量的切块', '再看重排'],
      hour: 2,
    );
    await seed(
      'pick',
      assistantId: first,
      title: '向量数据库选型',
      messages: ['Milvus 还是 Qdrant'],
      hour: 1,
    );

    controller.setQuery('向量');
    expect(controller.topics.map((c) => c.id), ['pick']);
    expect(controller.settled, isFalse);
    expect(controller.groups, isEmpty);

    await settle();
    expect(controller.groups.single.conversation.id, 'rag');
    expect(controller.groups.single.hits.map((hit) => hit.messageId), [
      'rag-1',
      'rag-0',
    ]);
    expect(controller.messageCount, 2);
    expect(controller.truncated, isFalse);
    expect(controller.busy, isFalse);
  });

  test('scope follows the sidebar: own, unowned and orphaned topics', () async {
    await seed('mine', assistantId: first, messages: ['needle'], hour: 4);
    await seed('theirs', assistantId: second, messages: ['needle'], hour: 3);
    await seed('unowned', messages: ['needle'], hour: 2);
    await seed('orphan', assistantId: 'deleted', messages: ['needle'], hour: 1);

    controller.setQuery('needle');
    await settle();
    final owner = assistants.resolveConversationAssistant('deleted')!.id;
    expect(controller.groups.map((group) => group.conversation.id), [
      'mine',
      'unowned',
      if (owner == first) 'orphan',
    ]);
    expect(controller.scopedConversations().map((c) => c.id), [
      'mine',
      'unowned',
      if (owner == first) 'orphan',
    ]);

    controller.setScope(ConversationSearchScope.all);
    await settle();
    expect(controller.groups.map((group) => group.conversation.id), [
      'mine',
      'theirs',
      'unowned',
      'orphan',
    ]);
  });

  test('only the last query typed reaches the index', () async {
    await seed('c', assistantId: first, messages: ['alpha', 'beta']);

    controller.setQuery('al');
    controller.setQuery('alp');
    controller.setQuery('beta');
    await settle();
    expect(chat.searches, 1);
    expect(controller.groups.single.hits.single.messageId, 'c-1');

    controller.clear();
    expect(controller.hasQuery, isFalse);
    expect(controller.groups, isEmpty);
    expect(controller.settled, isTrue);
  });

  test(
    'the first rows arrive with excerpts and keep them while typing',
    () async {
      await seed('c', assistantId: first, messages: ['the needle', 'no match']);
      controller.setQuery('needle');
      await settle();
      final hit = controller.groups.single.hits.single;
      expect(controller.snippetOf(hit)!.text, 'the needle');

      controller.setQuery('the');
      expect(controller.snippetOf(hit)!.text, 'the needle');
      await settle();
      expect(controller.groups.single.hits.single.messageId, hit.messageId);
    },
  );

  test('rows past the first screen load their excerpts on demand', () async {
    for (var i = 0; i < 30; i++) {
      await seed('c$i', assistantId: first, messages: ['needle $i'], hour: i);
    }
    controller.setQuery('needle');
    await settle();
    final shown = controller.groups.first.hits.single;
    final deferred = controller.groups.last.hits.single;
    expect(controller.snippetOf(shown)!.text, 'needle 29');

    final revision = controller.resultsRevision;
    expect(controller.snippetOf(deferred), isNull);
    while (controller.snippetOf(deferred) == null) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(controller.snippetOf(deferred)!.text, 'needle 0');
    expect(controller.resultsRevision, revision);
  });

  test(
    'a long first build reports progress, then searches the full index',
    () async {
      await seed(
        'c',
        assistantId: first,
        messages: [for (var i = 0; i < 450; i++) 'needle $i'],
      );
      controller.inlineIndexParts = 100;
      final progress = <double?>[];
      controller.addListener(() => progress.add(controller.indexProgress));

      controller.setQuery('needle');
      await settle();
      while (controller.indexProgress != null || !controller.settled) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      expect(progress.whereType<double>(), isNotEmpty);
      expect(controller.messageCount, 450);
      expect(await chat.pendingSearchIndexParts(), 0);
    },
  );

  test('recent queries are remembered newest first without repeats', () async {
    controller.setQuery('one');
    await controller.rememberQuery();
    controller.setQuery('two');
    await controller.rememberQuery();
    controller.setQuery(' one ');
    await controller.rememberQuery();
    expect(controller.recentQueries, ['one', 'two']);

    final reopened = ConversationSearchController(
      chatService: chat,
      assistantProvider: assistants,
      businessPreferences: preferences,
    );
    addTearDown(reopened.dispose);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(reopened.recentQueries, ['one', 'two']);

    await controller.clearRecentQueries();
    expect(controller.recentQueries, isEmpty);
    expect(preferences.getStringList('conversation_search_recent_v1'), isNull);
  });
}
