import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/message_search_index.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/desktop/conversation_search_dialog.dart';
import 'package:Kelivo/features/search/controllers/conversation_search_controller.dart';
import 'package:Kelivo/features/search/widgets/conversation_search_list.dart';
import 'package:Kelivo/l10n/app_localizations.dart';

import '../support/business_test_harness.dart';

class _FakeChat extends ChatService {
  final conversations = <Conversation>[];
  final hits = <MessageSearchHit>[];
  final scopes = <Set<String>?>[];

  @override
  List<Conversation> getAllConversations() => [...conversations];

  @override
  Future<List<MessageSearchHit>> searchMessages({
    required List<String> tokens,
    Set<String>? assistantIds,
    int limit = 2000,
  }) async {
    scopes.add(assistantIds);
    return hits;
  }

  @override
  Future<Map<String, MessageSearchSnippet>> loadSearchSnippets(
    List<MessageSearchHit> hits,
    List<String> tokens,
  ) async => {
    for (final hit in hits)
      hit.messageId: MessageSearchSnippet('needle in ${hit.messageId}'),
  };

  @override
  Future<int> pendingSearchIndexParts() async => 0;
}

void main() {
  testWidgets('the panel is searched, scoped and opened from the keyboard', (
    tester,
  ) async {
    final chat = _FakeChat();
    late AssistantProvider assistants;
    late String first;
    await tester.runAsync(() async {
      assistants = AssistantProvider(
        preferences: createBusinessTestPreferences(),
      );
      await assistants.loaded;
      first = await assistants.addAssistant(name: 'Writer');
      await assistants.addAssistant(name: 'Coder');
      await assistants.setCurrentAssistant(first);
    });
    final search = ConversationSearchController(
      chatService: chat,
      assistantProvider: assistants,
      businessPreferences: createBusinessTestPreferences(),
    );
    addTearDown(() {
      search.dispose();
      assistants.dispose();
      chat.dispose();
    });
    final day = DateTime(2026, 7, 12);
    chat.conversations.addAll([
      Conversation(
        id: 'titled',
        title: 'Needle notes',
        assistantId: first,
        updatedAt: day,
      ),
      Conversation(
        id: 'body',
        title: 'Other topic',
        assistantId: first,
        updatedAt: day,
      ),
    ]);
    chat.hits.add(
      MessageSearchHit(
        messageId: 'm1',
        conversationId: 'body',
        role: 'user',
        timestamp: day,
        partId: 1,
      ),
    );

    ConversationSearchTarget? result;
    var closed = 0;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: assistants),
          ChangeNotifierProvider.value(value: search),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showConversationSearchDialog(context);
                closed++;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    Future<void> open(String query) async {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), query);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 600));
    }

    // Enter opens the first result; nothing needs selecting first.
    await open('needle');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect((result!.conversationId, result!.messageId), ('titled', null));
    expect(search.recentQueries, ['needle']);
    // A result keeps the query for the next look; it comes back selected.
    expect(search.query, 'needle');

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.controller.selection.textInside('needle'), 'needle');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect((result!.conversationId, result!.messageId), ('body', 'm1'));

    // Tab widens the search without leaving the field.
    await open('needle');
    expect(chat.scopes.last, {first});
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 600));
    expect(search.scope, ConversationSearchScope.all);
    expect(chat.scopes.last, isNull);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );

    // Escape cancels: no result, and the query is forgotten.
    result = const ConversationSearchTarget('stale');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(closed, 3);
    expect(result, isNull);
    expect(search.query, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
