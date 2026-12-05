import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/tts_provider.dart';
import 'package:Kelivo/core/providers/user_provider.dart';
import 'package:Kelivo/features/chat/widgets/chat_message_widget.dart';
import 'package:Kelivo/features/favorites/widgets/message_favorite_star.dart';
import 'package:Kelivo/features/home/controllers/stream_controller.dart'
    as stream_ctrl;
import 'package:Kelivo/features/home/services/ask_user_interaction_service.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/features/home/widgets/message_list_view.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../../support/business_test_harness.dart';

ChatMessage _message(String id, String role, {bool streaming = false}) =>
    ChatMessage(
      id: id,
      role: role,
      content: '$id text',
      conversationId: 'c',
      isStreaming: streaming,
    );

Future<void> _pump(
  WidgetTester tester, {
  required List<ChatMessage> messages,
  ValueChanged<ChatMessage>? onToggleFavorite,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final scroll = ScrollController();
  final list = ListController();
  final processing = ValueNotifier<String?>(null);
  addTearDown(() {
    scroll.dispose();
    list.dispose();
    processing.dispose();
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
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
        ChangeNotifierProvider(
          create: (_) =>
              TtsProvider(preferences: createBusinessTestPreferences()),
        ),
        ChangeNotifierProvider(create: (_) => AskUserInteractionService()),
        ChangeNotifierProvider(create: (_) => ToolApprovalService()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MessageListView(
            scrollController: scroll,
            listController: list,
            messages: messages,
            byGroup: const {},
            versionSelections: const {},
            reasoning: const <String, stream_ctrl.ReasoningData>{},
            reasoningSegments:
                const <String, List<stream_ctrl.ReasoningSegmentData>>{},
            contentSplits: const <String, stream_ctrl.ContentSplitData>{},
            toolParts: const {},
            translations: const {},
            selecting: false,
            selectedItems: const {},
            dividerPadding: EdgeInsets.zero,
            processingFilesMessageId: processing,
            onToggleFavorite: onToggleFavorite,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

ChatMessageWidget _row(WidgetTester tester, String id) => tester
    .widgetList<ChatMessageWidget>(find.byType(ChatMessageWidget))
    .firstWhere((row) => row.message.id == id);

void main() {
  final mobile = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('only a finished assistant reply can be starred', (tester) async {
    final toggled = <String>[];
    await _pump(
      tester,
      messages: [
        _message('question', 'user'),
        _message('answer', 'assistant'),
        _message('writing', 'assistant', streaming: true),
      ],
      onToggleFavorite: (message) => toggled.add(message.id),
    );
    expect(_row(tester, 'question').onToggleFavorite, isNull);
    expect(_row(tester, 'writing').onToggleFavorite, isNull);
    // The star keeps its place at the end of the reply's action row.
    expect(find.byType(MessageFavoriteStar), findsOneWidget);

    _row(tester, 'question').onMore!();
    await tester.pumpAndSettle();
    expect(find.text('Favorite'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    _row(tester, 'answer').onMore!();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favorite'));
    await tester.pumpAndSettle();
    expect(toggled, ['answer']);
  }, variant: mobile);

  testWidgets('a conversation that is not stored offers no star', (
    tester,
  ) async {
    await _pump(tester, messages: [_message('answer', 'assistant')]);
    expect(find.byType(MessageFavoriteStar), findsNothing);
    _row(tester, 'answer').onMore!();
    await tester.pumpAndSettle();
    expect(find.text('Favorite'), findsNothing);
  }, variant: mobile);
}
