import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/message_search_index.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/search/controllers/conversation_search_controller.dart';
import 'package:Kelivo/features/search/widgets/conversation_search_list.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/animated_progress_bar.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

import '../../../support/business_test_harness.dart';

/// Canned answers in place of the database, so pumps drive every step.
class _FakeChat extends ChatService {
  final conversations = <Conversation>[];
  final hits = <MessageSearchHit>[];
  final snippets = <String, MessageSearchSnippet>{};
  final scopes = <Set<String>?>[];
  int pending = 0;
  final indexing = Completer<void>();
  void Function(int remaining)? reportProgress;

  @override
  List<Conversation> getAllConversations() => [...conversations];

  @override
  Future<List<MessageSearchHit>> searchMessages({
    required List<String> tokens,
    Set<String>? assistantIds,
    int limit = 2000,
  }) async {
    scopes.add(assistantIds);
    final owned = {
      for (final conversation in conversations)
        if (assistantIds == null ||
            conversation.assistantId == null ||
            assistantIds.contains(conversation.assistantId))
          conversation.id,
    };
    return [
      for (final hit in hits)
        if (owned.contains(hit.conversationId)) hit,
    ];
  }

  @override
  Future<Map<String, MessageSearchSnippet>> loadSearchSnippets(
    List<MessageSearchHit> hits,
    List<String> tokens,
  ) async => {
    for (final hit in hits)
      if (snippets[hit.messageId] case final snippet?) hit.messageId: snippet,
  };

  @override
  Future<int> pendingSearchIndexParts() async => pending;

  @override
  Future<void> catchUpSearchIndex({void Function(int remaining)? onProgress}) {
    reportProgress = onProgress;
    return indexing.future;
  }
}

void main() {
  late _FakeChat chat;
  late AssistantProvider assistants;
  late ConversationSearchController search;
  late String first, second;
  final opened = <ConversationSearchTarget>[];
  final picked = <String>[];
  final day = DateTime(2026, 7, 12, 9);

  Future<void> start(WidgetTester tester, {bool dense = false}) async {
    opened.clear();
    picked.clear();
    chat = _FakeChat();
    await tester.runAsync(() async {
      assistants = AssistantProvider(
        preferences: createBusinessTestPreferences(),
      );
      await assistants.loaded;
      first = await assistants.addAssistant(name: 'Writer');
      second = await assistants.addAssistant(name: 'Coder');
      await assistants.setCurrentAssistant(first);
    });
    search = ConversationSearchController(
      chatService: chat,
      assistantProvider: assistants,
      businessPreferences: createBusinessTestPreferences(),
    );
    addTearDown(() {
      search.dispose();
      assistants.dispose();
      chat.dispose();
    });
    chat.conversations.addAll([
      Conversation(
        id: 'rag',
        title: 'Retrieval debugging',
        assistantId: first,
        updatedAt: day,
      ),
      Conversation(
        id: 'pick',
        title: 'Vector database choice',
        assistantId: first,
        updatedAt: day.subtract(const Duration(days: 40)),
      ),
      Conversation(
        id: 'code',
        title: 'Weekly report script',
        assistantId: second,
        updatedAt: day.subtract(const Duration(days: 2)),
      ),
    ]);
    MessageSearchHit hit(
      String id,
      String conversation,
      String role,
      int m, {
      String? surfaceKey,
    }) => MessageSearchHit(
      messageId: id,
      conversationId: conversation,
      role: role,
      timestamp: day.subtract(Duration(minutes: m)),
      partId: surfaceKey == null ? m : null,
      surfaceKey: surfaceKey,
    );
    chat.hits.addAll([
      hit('rag-3', 'rag', 'assistant', 1),
      hit('rag-2', 'rag', 'user', 2),
      hit('rag-1', 'rag', 'assistant', 3, surfaceKey: '0:0'),
      hit('code-1', 'code', 'user', 4),
    ]);
    chat.snippets.addAll(const {
      'rag-3': MessageSearchSnippet('…the vector recall is poor because…'),
      'rag-2': MessageSearchSnippet('Should I shrink the vector size?'),
      'rag-1': MessageSearchSnippet('Chart of vector scores'),
      'code-1': MessageSearchSnippet('Turn each commit into a vector'),
    });
    await tester.pumpWidget(
      MultiProvider(
        providers: [ChangeNotifierProvider.value(value: assistants)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ConversationSearchList(
              key: _list,
              controller: search,
              dense: dense,
              onOpen: opened.add,
              onPickQuery: picked.add,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> type(WidgetTester tester, String query) async {
    search.setQuery(query);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 600));
  }

  AppLocalizations l10n(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(ConversationSearchList)))!;

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  testWidgets('without a query it offers recent searches and topics in scope', (
    tester,
  ) async {
    await start(tester);
    final strings = l10n(tester);
    expect(find.text(strings.conversationSearchRecentQueries), findsNothing);
    expect(find.text(strings.conversationSearchRecentTopics), findsOneWidget);
    expect(rich('Retrieval debugging'), findsOneWidget);
    expect(rich('Weekly report script'), findsNothing);

    search.setQuery('vector');
    await search.rememberQuery();
    search.clear();
    await tester.pump();
    expect(find.text(strings.conversationSearchRecentQueries), findsOneWidget);
    await tester.tap(find.text('vector'));
    expect(picked, ['vector']);

    await tester.tap(find.text(strings.conversationSearchClearRecent));
    await tester.pump();
    expect(find.text('vector'), findsNothing);
    // Let the rows that just entered finish arriving.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('results list matching titles, then messages grouped by topic', (
    tester,
  ) async {
    await start(tester);
    await type(tester, 'vector');
    final strings = l10n(tester);

    expect(find.text(strings.conversationSearchTopicsSection), findsOneWidget);
    expect(
      find.text(strings.conversationSearchMessagesSection),
      findsOneWidget,
    );
    expect(rich('Vector database choice'), findsOneWidget);
    expect(rich('the vector recall is poor'), findsOneWidget);
    // The other assistant's topic is outside the scope.
    expect(rich('Turn each commit'), findsNothing);
    expect(chat.scopes.last, {first});

    final highlight = AppSemanticColors.light(
      Theme.of(tester.element(find.byType(ConversationSearchList))).colorScheme,
    ).searchHighlight;
    final marked = <String>[];
    for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
      text.text.visitChildren((span) {
        if (span is TextSpan && span.style?.backgroundColor == highlight) {
          marked.add(span.text!);
        }
        return true;
      });
    }
    expect(marked, ['Vector', 'vector']);

    // Further matches of the topic stay folded until asked for.
    expect(rich('Should I shrink'), findsNothing);
    await tester.tap(find.text(strings.conversationSearchMoreMatches(2)));
    await tester.pump();
    await tester.pump();
    expect(rich('Should I shrink'), findsOneWidget);
    expect(find.text(strings.conversationSearchCollapse), findsOneWidget);

    await tester.tap(rich('Vector database choice'));
    await tester.tap(rich('the vector recall is poor'));
    await tester.tap(rich('Chart of vector scores'));
    expect(
      [for (final t in opened) (t.conversationId, t.messageId, t.surfaceKey)],
      [('pick', null, null), ('rag', 'rag-3', null), ('rag', 'rag-1', '0:0')],
    );
  });

  testWidgets('message rows wait for the answer to the query on screen', (
    tester,
  ) async {
    await start(tester);
    await type(tester, 'vector');

    // The rows still shown answer the previous query.
    search.setQuery('vectors');
    await tester.pump();
    await tester.tap(rich('the vector recall is poor'));
    expect(opened, isEmpty);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(rich('the vector recall is poor'));
    expect(opened.single.messageId, 'rag-3');
  });

  testWidgets('nothing found in one assistant offers to search them all', (
    tester,
  ) async {
    await start(tester);
    chat.hits.removeWhere((hit) => hit.conversationId == 'rag');
    await type(tester, 'commit');
    final strings = l10n(tester);

    expect(
      find.text(strings.conversationSearchNoResultsTitle('commit')),
      findsOneWidget,
    );
    expect(
      find.text(strings.conversationSearchNoResultsInAssistant('Writer')),
      findsOneWidget,
    );
    await tester.tap(find.text(strings.conversationSearchSearchAll));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 600));

    expect(search.scope, ConversationSearchScope.all);
    expect(chat.scopes.last, isNull);
    expect(rich('Turn each commit'), findsOneWidget);
    // Every assistant is searched, so each row says whose topic it is.
    expect(rich('Coder'), findsOneWidget);
  });

  testWidgets('a long first build shows its progress above partial results', (
    tester,
  ) async {
    await start(tester);
    chat.pending = 10000;
    await type(tester, 'vector');
    final strings = l10n(tester);
    expect(find.text(strings.conversationSearchIndexingTitle), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(rich('the vector recall is poor'), findsOneWidget);

    chat.reportProgress!(3800);
    await tester.pump();
    expect(find.text('62%'), findsOneWidget);
    expect(
      tester
          .widget<AnimatedProgressBar>(find.byType(AnimatedProgressBar))
          .fraction,
      closeTo(.62, .001),
    );

    chat.pending = 0;
    chat.indexing.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(strings.conversationSearchIndexingTitle), findsNothing);
    expect(rich('the vector recall is poor'), findsOneWidget);
  });

  testWidgets('the desktop panel is driven with arrow keys and Enter', (
    tester,
  ) async {
    await start(tester, dense: true);
    await type(tester, 'vector');

    // The first result is selected, so Enter alone opens it.
    _list.currentState!.activateSelection();
    _list.currentState!.moveSelection(1);
    await tester.pump();
    _list.currentState!.activateSelection();
    _list.currentState!.moveSelection(-5);
    await tester.pump();
    _list.currentState!.activateSelection();

    // The last row unfolds the topic and hands the selection to the first
    // match it reveals; the row then last folds it back onto the topic.
    _list.currentState!.moveSelection(9);
    await tester.pump();
    _list.currentState!.activateSelection();
    await tester.pump();
    await tester.pump();
    expect(rich('Should I shrink'), findsOneWidget);
    _list.currentState!.activateSelection();
    _list.currentState!.moveSelection(9);
    await tester.pump();
    _list.currentState!.activateSelection();
    await tester.pump();
    expect(rich('Should I shrink'), findsNothing);
    _list.currentState!.activateSelection();

    expect(
      [for (final target in opened) (target.conversationId, target.messageId)],
      [
        ('pick', null),
        ('rag', 'rag-3'),
        ('pick', null),
        ('rag', 'rag-2'),
        ('rag', 'rag-3'),
      ],
    );
  });
}

final _list = GlobalKey<ConversationSearchListState>();
