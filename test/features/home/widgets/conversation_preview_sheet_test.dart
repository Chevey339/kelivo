import 'dart:async';

import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/user_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/subagent/delegation.dart';
import 'package:Kelivo/features/chat/widgets/chat_message_widget.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/features/home/widgets/conversation_preview_sheet.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/action_sheet.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';

class _PreviewChatService extends ChatService {
  final page = Completer<LoadedTimelinePage?>();

  @override
  Future<LoadedTimelinePage?> loadTimelinePage(
    String conversationId, {
    String? beforeRevisionId,
    String? afterRevisionId,
    String? aroundRevisionId,
    bool fromStart = false,
    int limit = 40,
  }) => page.future;

  void complete(List<ChatMessage> messages) => page.complete(
    LoadedTimelinePage(
      conversationId: 'c',
      stateRevision: 0,
      contextStartRevisionId: null,
      slots: [
        for (final (index, message) in messages.indexed)
          LoadedTimelineSlot(
            identity: ActiveTimelineSlot(
              slotId: message.id,
              revisionId: message.id,
              parentRevisionId: null,
              role: message.role,
              createdAt: message.timestamp,
              updatedAt: message.timestamp,
              finalizedAt: message.timestamp,
              versionCount: 1,
              logicalIndex: index,
            ),
            message: message,
          ),
      ],
      hasMoreBefore: false,
      hasMoreAfter: false,
      totalSlotCount: messages.length,
    ),
  );
}

ChatMessage _message(String id, String role, String content) =>
    ChatMessage(id: id, role: role, content: content, conversationId: 'c');

ChatMessage _report(String id) => ChatMessage(
  id: id,
  role: 'user',
  conversationId: 'c',
  parts: const [
    TextPart('Report conclusion'),
    UnknownPart(rawKind: Delegation.reportKind, payload: 'batch'),
  ],
);

Finder _question(String id) =>
    find.byKey(ValueKey('user-message-text-bubble:$id'));

Rect _cardRect(WidgetTester tester, String questionId) => tester.getRect(
  find.ancestor(of: _question(questionId), matching: find.byType(SectionCard)),
);

final _longReply = List.generate(
  60,
  (i) => 'Paragraph $i of the reply.',
).join('\n\n');

void main() {
  late List<String> log;

  Future<_PreviewChatService> open(
    WidgetTester tester, {
    List<ChatMessage>? messages,
    Size size = const Size(390, 844),
    FakeViewPadding padding = FakeViewPadding.zero,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = tester.view.viewPadding = padding;
    addTearDown(tester.view.reset);
    log = [];
    final service = _PreviewChatService();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatService>.value(value: service),
          ChangeNotifierProvider(
            create: (_) => SettingsProvider(createBusinessTestPreferences()),
          ),
          ChangeNotifierProvider(
            create: (_) =>
                AssistantProvider(preferences: createBusinessTestPreferences()),
          ),
          ChangeNotifierProvider(
            create: (_) =>
                UserProvider(preferences: createBusinessTestPreferences()),
          ),
          ChangeNotifierProvider(create: (_) => ToolApprovalService()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showConversationPreview(
                context,
                conversationId: 'c',
                actions: [
                  for (var i = 0; i < 7; i++)
                    ActionSheetItem(
                      label: 'Action $i',
                      onTap: () => log.add('action $i'),
                    ),
                ],
                onOpen: () => log.add('open'),
              ),
              child: const Text('Topic'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Topic'));
    await tester.pump();
    if (messages != null) service.complete(messages);
    await tester.pumpAndSettle();
    return service;
  }

  testWidgets('shows the question between its neighbours', (tester) async {
    await open(
      tester,
      messages: [
        _message('q1', 'user', 'First question'),
        _message('a1', 'assistant', _longReply),
        _message('q2', 'user', 'Second question'),
        _message('a2', 'assistant', _longReply),
      ],
    );
    final shown = tester
        .widgetList<ChatMessageWidget>(find.byType(ChatMessageWidget))
        .map((widget) => widget.message.id);
    expect(shown, ['a1', 'q2', 'a2']);
    final question = tester.getRect(_question('q2'));
    final previous = tester.getRect(find.byKey(const ValueKey('a1')));
    final card = _cardRect(tester, 'q2');
    expect(previous.top, lessThan(0));
    expect(previous.bottom, greaterThan(card.top + 96));
    expect(previous.bottom, lessThanOrEqualTo(question.top));
    final sheetTop = tester.getRect(find.text('Action 0')).top;
    expect(sheetTop - question.bottom, greaterThan(100));
    for (var i = 0; i < 7; i++) {
      expect(find.text('Action $i').hitTestable(), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a background report is not taken for the question', (
    tester,
  ) async {
    await open(
      tester,
      messages: [
        _message('a1', 'assistant', 'Earlier'),
        _message('q', 'user', 'Question'),
        _message('a2', 'assistant', 'Started'),
        _report('r'),
        _message('a3', 'assistant', 'Finished'),
      ],
    );
    final shown = tester
        .widgetList<ChatMessageWidget>(find.byType(ChatMessageWidget))
        .map((widget) => widget.message.id);
    expect(shown, ['a1', 'q', 'a2', 'r', 'a3']);
  });

  testWidgets('the keyboard cannot reach controls inside the preview', (
    tester,
  ) async {
    await open(
      tester,
      messages: [_message('q', 'user', 'Question'), _report('r')],
    );
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Report conclusion'), findsNothing);
    }
  });

  testWidgets('a short earlier message leaves no gap above it', (tester) async {
    await open(
      tester,
      messages: [
        _message('a1', 'assistant', 'Hi'),
        _message('q', 'user', 'Question'),
      ],
    );
    final card = _cardRect(tester, 'q');
    final previous = tester.getRect(find.byKey(const ValueKey('a1')));
    expect(previous.top - card.top, inInclusiveRange(0, 12));
  });

  for (final size in const [Size(390, 844), Size(375, 667)]) {
    testWidgets('a wrapped question is shown whole at $size', (tester) async {
      await open(
        tester,
        size: size,
        messages: [
          _message('a1', 'assistant', _longReply),
          _message('q', 'user', 'one\ntwo\nthree\nfour'),
          _message('a2', 'assistant', _longReply),
        ],
      );
      final question = tester.getRect(_question('q'));
      final card = _cardRect(tester, 'q');
      expect(question.top, greaterThanOrEqualTo(card.top));
      expect(question.bottom, lessThanOrEqualTo(card.bottom));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shows the latest message when the user never wrote', (
    tester,
  ) async {
    await open(
      tester,
      messages: [
        _message('a1', 'assistant', 'Earlier'),
        _message('a2', 'assistant', 'Latest'),
      ],
    );
    expect(
      tester
          .widget<ChatMessageWidget>(find.byType(ChatMessageWidget))
          .message
          .id,
      'a2',
    );
  });

  testWidgets('tapping the preview closes it and opens the conversation', (
    tester,
  ) async {
    await open(tester, messages: [_message('q', 'user', 'Question')]);
    await tester.tapAt(tester.getCenter(_question('q')));
    await tester.pumpAndSettle();
    expect(log, ['open']);
    expect(find.text('Action 0'), findsNothing);
  });

  testWidgets('tapping above a full preview only closes it', (tester) async {
    await open(
      tester,
      messages: [
        _message('a1', 'assistant', _longReply),
        _message('q', 'user', _longReply),
        _message('a2', 'assistant', _longReply),
      ],
    );
    await tester.tapAt(const Offset(195, 24));
    await tester.pumpAndSettle();
    expect(log, isEmpty);
    expect(find.text('Action 0'), findsNothing);
  });

  testWidgets('an action closes the preview before it runs', (tester) async {
    await open(tester, messages: [_message('q', 'user', 'Question')]);
    await tester.tap(find.text('Action 3'));
    await tester.pumpAndSettle();
    expect(log, ['action 3']);
    expect(find.text('Action 0'), findsNothing);
  });

  testWidgets('actions work before the messages arrive', (tester) async {
    final service = await open(tester);
    await tester.tap(find.text('Action 0'));
    await tester.pumpAndSettle();
    expect(log, ['action 0']);
    service.complete([_message('q', 'user', 'Question')]);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty or unreadable conversation shows only the actions', (
    tester,
  ) async {
    await open(tester, messages: []);
    expect(find.byType(SectionCard), findsNothing);
    expect(find.text('Action 0'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    final service = await open(tester);
    service.page.completeError(StateError('unreadable'));
    await tester.pumpAndSettle();
    expect(find.byType(SectionCard), findsNothing);
    expect(find.text('Action 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a screen without room shows only the actions', (tester) async {
    await open(
      tester,
      size: const Size(844, 360),
      padding: const FakeViewPadding(top: 24, bottom: 24),
      messages: [_message('q', 'user', 'Question')],
    );
    expect(find.byType(ChatMessageWidget), findsNothing);
    expect(find.text('Action 0').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
