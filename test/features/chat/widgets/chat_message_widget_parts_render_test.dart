import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:Kelivo/core/models/chat_input_data.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/user_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/subagent/subagent_detail.dart';
import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/media_repository.dart';
import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/services/media/media_generation_runner.dart';
import 'package:Kelivo/core/services/media/media_file_store.dart';
import 'package:Kelivo/features/media/providers/media_creation_controller.dart';

import 'package:Kelivo/core/services/tools/generate_image_tool.dart';
import 'package:Kelivo/features/chat/widgets/chat_creation_images.dart';
import 'package:Kelivo/features/media/widgets/creation_lightbox.dart';
import '../../../support/markdown_render_helpers.dart';
import '../../../support/business_test_harness.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/message_part_snapshot.dart';
import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/desktop/widgets/desktop_pane_surface.dart';
import 'package:Kelivo/theme/palettes.dart';
import 'package:Kelivo/core/providers/tts_provider.dart';
import 'package:Kelivo/features/chat/pages/image_viewer_page.dart';
import 'package:Kelivo/features/chat/widgets/chat_message_widget.dart';
import 'package:Kelivo/features/chat/widgets/frosted/chat_frosted_backdrop.dart';
import 'package:Kelivo/features/subagent/subagent_composer.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import '../../../support/markdown_backdrop_host.dart';
import 'package:Kelivo/features/chat/services/conversation_find_service.dart';
import 'package:Kelivo/shared/markdown/markdown_with_code_highlight.dart';
import 'package:Kelivo/shared/widgets/app_selection_area.dart';
import 'package:Kelivo/shared/widgets/app_text_selection_toolbar.dart';
import 'package:Kelivo/features/chat/widgets/quote_source_anchor.dart';
import 'package:markstream/markstream.dart' show MarkstreamSelectionScope;
import 'package:Kelivo/features/chat/widgets/timeline_projection.dart';
import 'package:Kelivo/features/chat/widgets/token_detail_popup.dart';
import 'package:Kelivo/features/chat/widgets/token_display_widget.dart';
import 'package:Kelivo/features/home/controllers/stream_controller.dart';
import 'package:Kelivo/features/home/services/ask_user_interaction_service.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/utils/safe_resize_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _buildHarness({
  required Widget child,
  Brightness brightness = Brightness.light,
  SettingsProvider? settings,
  ColorScheme? colorScheme,
  String? fontFamily,
}) {
  SharedPreferences.setMockInitialValues(const {});
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) =>
            settings ?? SettingsProvider(createBusinessTestPreferences()),
      ),
      ChangeNotifierProvider(
        create: (_) =>
            TtsProvider(preferences: createBusinessTestPreferences()),
      ),
      ChangeNotifierProvider(create: (_) => ToolApprovalService()),
      ChangeNotifierProvider(create: (_) => AskUserInteractionService()),
    ],
    child: MaterialApp(
      theme: ThemeData(
        brightness: colorScheme?.brightness ?? brightness,
        colorScheme: colorScheme,
        fontFamily: fontFamily,
      ),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
}

void expectReadableOnWallpaper(
  WidgetTester tester,
  String label,
  Color wallpaper,
) {
  final finder = find.text(label);
  final ink = tester.widget<Text>(finder).style!.color!;
  final fills = <Color>[];
  tester.element(finder).visitAncestorElements((element) {
    if (element.widget case DecoratedBox(
      decoration: BoxDecoration(color: final fill?),
    )) {
      fills.add(fill);
    }
    return element.widget is! ChatFrostedBackdropScope;
  });
  expect(fills, isNotEmpty);
  final background = fills.reversed.fold(
    wallpaper,
    (base, fill) => Color.alphaBlend(fill, base),
  );
  final a = Color.alphaBlend(ink, background).computeLuminance();
  final b = background.computeLuminance();
  final ratio = a >= b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
  expect(ratio, greaterThanOrEqualTo(4.5), reason: label);
}

void expectAbove(WidgetTester tester, Object upper, Object lower) {
  double top(Object item) {
    if (item is String) {
      final paragraphs = renderedParagraphsWith(item);
      expect(paragraphs, isNotEmpty, reason: item);
      return paragraphs.first.localToGlobal(Offset.zero).dy;
    }
    final finder = item as Finder;
    expect(finder, findsWidgets);
    return tester.getTopLeft(finder.first).dy;
  }

  expect(top(upper), lessThan(top(lower)));
}

class _PartialChildHistory extends ChatService {
  _PartialChildHistory({
    this.brief = 'Original brief',
    this.model,
    this.taskUsage = const {},
  });
  final String brief;
  final String? model;
  final Map<String, int> taskUsage;
  late final child = Conversation(
    id: 'child',
    title: 'Task',
    extras: {
      'subagent': {
        'agent': 'general',
        'status': 'completed',
        'parent': 'parent',
        if (model != null) 'selectedModel': model,
        ...taskUsage,
      },
    },
  );
  late final messages = [
    ChatMessage(role: 'user', conversationId: 'child', content: brief),
    ChatMessage(
      role: 'user',
      conversationId: 'child',
      content: 'A later follow-up',
    ),
  ];
  void appendReply(String content) {
    messages.add(
      ChatMessage(
        role: 'assistant',
        conversationId: child.id,
        content: content,
      ),
    );
    notifyListeners();
  }

  bool warm = false;
  final pageReads = <(int, int)>[];
  final cachedPages = <int, List<ChatMessage>>{};
  @override
  bool isConversationFullyCached(String conversationId) => warm;
  @override
  int getMessageCount(String conversationId) => messages.length;
  @override
  Conversation? getConversation(String id) => id == child.id ? child : null;
  @override
  List<ChatMessage> getMessages(String conversationId) =>
      warm ? messages : [messages.last];
  @override
  List<ChatMessage> getMessagesRange(
    String conversationId, {
    required int start,
    required int limit,
  }) => cachedPages[start]?.take(limit).toList() ?? [];
  @override
  Future<List<ChatMessage>> loadMessagesRange(
    String conversationId, {
    required int start,
    required int limit,
    bool cacheInTimeline = true,
  }) async {
    pageReads.add((start, limit));
    return cachedPages[start] = messages.skip(start).take(limit).toList();
  }
}

Widget _subtaskDetail(ChatService chat, {Key? key, bool panel = false}) =>
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ChatService>.value(value: chat),
        ChangeNotifierProvider(
          create: (_) =>
              UserProvider(preferences: createBusinessTestPreferences()),
        ),
        ChangeNotifierProvider(
          create: (_) =>
              AssistantProvider(preferences: createBusinessTestPreferences()),
        ),
      ],
      child: SubagentDetail(key: key, childId: 'child', panel: panel),
    );

void main() {
  for (final panel in [false, true]) {
    testWidgets(
      'subtask reply footers inherit the app font and show only their own usage: panel=$panel',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 800);
        addTearDown(tester.view.reset);
        const font = 'Configured app font';
        final chat = _PartialChildHistory(
          taskUsage: const {'tokens': 670, 'durationMs': 12000},
        )..warm = true;
        addTearDown(chat.dispose);
        chat.messages.insert(
          1,
          ChatMessage(
            role: 'assistant',
            conversationId: 'child',
            content: 'First answer',
            totalTokens: 35,
          ),
        );
        chat.messages.add(
          ChatMessage(
            role: 'assistant',
            conversationId: 'child',
            content: 'Second answer',
            timestamp: DateTime(2026, 12, 15, 15, 37),
            totalTokens: 635,
            promptTokens: 545,
            completionTokens: 90,
            durationMs: 9000,
            requestCount: 2,
            finishUsage: const TokenUsage(
              promptTokens: 305,
              completionTokens: 45,
            ),
          ),
        );
        await tester.pumpWidget(
          _buildHarness(
            fontFamily: font,
            child: _subtaskDetail(chat, panel: panel),
          ),
        );
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(SubagentDetail));
        final settings = context.read<SettingsProvider>();
        final time = MaterialLocalizations.of(context).formatTimeOfDay(
          const TimeOfDay(hour: 15, minute: 37),
          alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
        );
        expect(find.text('35 tokens'), findsOneWidget);
        expect(find.text('670 tokens'), findsNothing);
        expect(find.byType(TokenDisplayWidget), findsNWidgets(2));
        for (final text in [time, '350 tokens']) {
          final paragraph = renderedParagraphsWith(text, exact: true).last;
          expect(paragraph.text.style?.fontFamily, font);
        }
        expect(
          tester.getTopRight(find.text('350 tokens')).dx,
          closeTo(344, .1),
        );

        await settings.setShowTotalTokens(true);
        await settings.setTokenFooterPlacement(TokenFooterPlacement.below);
        await tester.pumpAndSettle();
        final label = find.text('635 tokens');
        expect(label, findsOneWidget);
        expectAbove(tester, find.text(time).last, label);
        expect(tester.getTopLeft(label).dx, closeTo(16, .1));
        await tester.tap(label);
        await tester.pumpAndSettle();
        expect(find.byType(TokenDetailPopup), findsOneWidget);
        expect(find.text('Last request'), findsOneWidget);
        expect(find.text('Whole turn'), findsOneWidget);
        expect(find.text('10.0 tok/s'), findsOneWidget);

        await settings.setShowTokenStats(false);
        await tester.pumpAndSettle();
        expect(find.byType(TokenDetailPopup), findsNothing);
        expect(find.byType(TokenDisplayWidget), findsNothing);
        expect(find.text(time), findsWidgets);
        expect(find.byTooltip('Copy'), findsNWidgets(3));

        await settings.toggleTokenFooterItem(TokenFooterItem.duration);
        await settings.setShowTokenStats(true);
        await tester.pumpAndSettle();
        expect(find.textContaining('9.0s'), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(
        panel ? TargetPlatform.macOS : TargetPlatform.android,
      ),
    );
  }

  testWidgets('steering a subtask finalizes usage at the page boundary', (
    tester,
  ) async {
    const pageSize = ChatService.defaultHistoryPageSize;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, pageSize * 120.0);
    addTearDown(tester.view.reset);
    final chat = _PartialChildHistory();
    addTearDown(chat.dispose);
    chat.messages[1] = chat.messages[1].copyWith(totalTokens: 42);
    while (chat.messages.length < pageSize - 1) {
      chat.appendReply('No usage reported');
    }
    chat.messages.add(
      ChatMessage(
        role: 'assistant',
        conversationId: 'child',
        content: 'In progress',
        isStreaming: true,
        totalTokens: 20,
      ),
    );
    await tester.pumpWidget(_buildHarness(child: _subtaskDetail(chat)));
    await tester.pump();
    expect(find.byType(ChatMessageWidget), findsNWidgets(pageSize - 1));
    expect(find.byType(TokenDisplayWidget), findsNothing);
    expect(find.byTooltip('Copy'), findsNWidgets(pageSize - 2));

    // Steering saves the interrupted reply and starts the next turn without
    // changing the task status in between.
    chat.messages.last = chat.messages.last.copyWith(isStreaming: false);
    chat.messages.add(
      ChatMessage(
        role: 'user',
        conversationId: 'child',
        content: 'Change of plan',
      ),
    );
    chat.appendReply('Next answer');
    await tester.pumpAndSettle();
    expect(find.text('20 tokens'), findsOneWidget);
    expect(find.byType(TokenDisplayWidget), findsOneWidget);
    expect(find.byTooltip('Copy'), findsNWidgets(pageSize + 1));
  });

  testWidgets(
    'opening a long subtask reads only visible pages and reopens immediately from a complete cache',
    (tester) async {
      final chat = _PartialChildHistory();
      for (var i = 0; i < 125; i++) {
        chat.appendReply('Report paragraph $i.');
      }
      Widget page(Key key) =>
          _buildHarness(child: _subtaskDetail(chat, key: key));
      await tester.pumpWidget(page(const ValueKey('cold')));
      await tester.pumpAndSettle();
      expect(chat.pageReads, [(0, ChatService.defaultHistoryPageSize)]);
      // On a second visit the visible page is warm even when the whole chat is not.
      chat.pageReads.clear();
      await tester.pumpWidget(page(const ValueKey('partial')));
      expect(find.text('Original brief'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(chat.pageReads, isEmpty);
      final scroll = tester
          .widget<ListView>(find.byType(ListView).first)
          .controller!;
      for (
        var i = 0;
        i < 6 &&
            (chat.pageReads.isEmpty ||
                chat.pageReads.last.$1 + ChatService.defaultHistoryPageSize <
                    chat.messages.length);
        i++
      ) {
        scroll.jumpTo(scroll.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      expect(
        chat.pageReads.any((p) => p.$1 + p.$2 >= chat.messages.length),
        isTrue,
      );
      chat.warm = true;
      chat.pageReads.clear();
      await tester.pumpWidget(page(const ValueKey('warm')));
      await tester.pumpAndSettle();
      expect(chat.pageReads, isEmpty);
      expect(
        find.byKey(const Key('chat-input-overlay-top-fade')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('chat-input-overlay-bottom-fade')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'first and later subtask reasoning steps expand independently while opening a warm route',
    (tester) async {
      final chat = _PartialChildHistory()..warm = true;
      chat.messages.removeLast();
      chat.messages.add(
        ChatMessage(
          role: 'assistant',
          conversationId: 'child',
          reasoningText: 'First thought. Second thought.',
          parts: const [
            ReasoningPart('First thought.'),
            TextPart('First answer.'),
            ReasoningPart('Second thought.'),
            TextPart('Second answer.'),
          ],
        ),
      );
      await tester.pumpWidget(
        _buildHarness(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MultiProvider(
                    providers: [
                      ChangeNotifierProvider<ChatService>.value(value: chat),
                      ChangeNotifierProvider(
                        create: (_) => UserProvider(
                          preferences: createBusinessTestPreferences(),
                        ),
                      ),
                      ChangeNotifierProvider(
                        create: (_) => AssistantProvider(
                          preferences: createBusinessTestPreferences(),
                        ),
                      ),
                    ],
                    child: const SubagentDetail(childId: 'child'),
                  ),
                ),
              ),
              child: const Text('Open task'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open task'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      final page = find.byType(SubagentDetail);
      final l = AppLocalizations.of(tester.element(page))!;
      final steps = find.text(l.chatMessageWidgetDeepThinking);
      expect(steps, findsNWidgets(2));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpAndSettle();
      expect(renderedParagraphsWith('First thought.'), isEmpty);
      await tester.tap(steps.first);
      await tester.pumpAndSettle();
      expect(renderedParagraphsWith('First thought.'), isNotEmpty);
      expect(renderedParagraphsWith('Second thought.'), isEmpty);
      await tester.tap(steps.last);
      await tester.pumpAndSettle();
      expect(renderedParagraphsWith('Second thought.'), isNotEmpty);
      await tester.tap(steps.first);
      await tester.pumpAndSettle();
      expect(renderedParagraphsWith('First thought.'), isEmpty);
      expect(renderedParagraphsWith('Second thought.'), isNotEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'iOS subtask keeps the reader in place through incoming replies, keyboard changes and route dismissal',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final brief = List.generate(22, (i) => 'Instruction $i').join('\n');
      final chat = _PartialChildHistory(brief: brief);
      for (var i = 0; i < 25; i++) {
        chat.appendReply('Working note $i.\n\nSecond paragraph.');
      }
      await tester.pumpWidget(
        _buildHarness(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MultiProvider(
                    providers: [
                      ChangeNotifierProvider<ChatService>.value(value: chat),
                      ChangeNotifierProvider(
                        create: (_) => UserProvider(
                          preferences: createBusinessTestPreferences(),
                        ),
                      ),
                      ChangeNotifierProvider(
                        create: (_) => AssistantProvider(
                          preferences: createBusinessTestPreferences(),
                        ),
                      ),
                    ],
                    child: const SubagentDetail(childId: 'child'),
                  ),
                ),
              ),
              child: const Text('Open task'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open task'));
      await tester.pumpAndSettle();
      final page = find.byType(SubagentDetail);
      final l = AppLocalizations.of(tester.element(page))!;
      await tester.tap(find.text(l.subagentBrief));
      await tester.pumpAndSettle();
      final list = find
          .descendant(of: page, matching: find.byType(ListView))
          .first;
      final scroll = tester.widget<ListView>(list).controller!;
      for (var i = 0; i < 5 && scroll.position.extentAfter > 1; i++) {
        scroll.jumpTo(scroll.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      expect(scroll.position.extentAfter, lessThanOrEqualTo(1));
      final gesture = await tester.startGesture(tester.getCenter(list));
      await gesture.moveBy(const Offset(0, 32));
      await gesture.moveBy(const Offset(0, 6));
      await tester.pump();
      final reading = scroll.offset;
      expect(scroll.position.extentAfter, greaterThan(1));
      chat.appendReply('A new incoming reply while the finger is still down.');
      await tester.pump();
      await tester.pump();
      expect(scroll.offset, closeTo(reading, 1));
      await gesture.up();
      await tester.pumpAndSettle();
      final beforeKeyboard = scroll.offset;
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(beforeKeyboard, 1));
      tester.view.resetViewInsets();
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SelectionArea),
          matching: find.text(brief),
        ),
        findsOneWidget,
      );
      await tester.fling(list, const Offset(0, -500), 1400);
      Navigator.of(tester.element(page)).pop();
      await tester.pumpAndSettle();
      expect(find.text('Open task'), findsOneWidget);
      expect(tester.takeException(), isNull);
      chat.dispose();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
  testWidgets(
    'a partial message cache never replaces the original subtask brief or its attachments',
    (tester) async {
      final chat = _PartialChildHistory();
      chat.messages[0] = chat.messages.first.copyWith(
        parts: const [
          TextPart('Original brief'),
          FilePart(
            uri: '/notes.pdf',
            name: 'notes.pdf',
            mime: 'application/pdf',
          ),
          ImagePart.deleted,
        ],
      );
      await tester.pumpWidget(
        _buildHarness(
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider(
                create: (_) =>
                    UserProvider(preferences: createBusinessTestPreferences()),
              ),
              ChangeNotifierProvider<ChatService>(create: (_) => chat),
              ChangeNotifierProvider(
                create: (_) => AssistantProvider(
                  preferences: createBusinessTestPreferences(),
                ),
              ),
            ],
            child: const SubagentDetail(childId: 'child'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SelectionArea),
          matching: find.text('Original brief'),
        ),
        findsOneWidget,
      );
      expect(find.text('notes.pdf'), findsOneWidget);
      final attachments = tester
          .widget<ChatMessageWidget>(find.byType(ChatMessageWidget).first)
          .message;
      expect(attachments.parts, [isA<FilePart>(), ImagePart.deleted]);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'a long assignment can be read in full and folded back while viewing its transcript',
    (tester) async {
      final brief = List.generate(14, (i) => 'Task instruction $i.').join('\n');
      await tester.pumpWidget(
        _buildHarness(
          fontFamily: 'Configured app font',
          colorScheme: ThemePalettes.defaultPalette.light,
          child: MultiProvider(
            providers: [
              ChangeNotifierProvider(
                create: (_) =>
                    UserProvider(preferences: createBusinessTestPreferences()),
              ),
              ChangeNotifierProvider<ChatService>(
                create: (_) => _PartialChildHistory(
                  brief: brief,
                  model: 'a long model name including the provider',
                ),
              ),
            ],
            child: const MarkdownWallpaperTestHost(
              child: DesktopPaneSurface(
                child: SizedBox(
                  width: 340,
                  child: SubagentDetail(childId: 'child', panel: true),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(
        tester.element(find.byType(SubagentDetail)),
      )!;
      final complete = find.descendant(
        of: find.byType(SelectionArea),
        matching: find.text(brief),
      );
      final identity = find.textContaining(
        'a long model name including the provider',
        findRichText: true,
      );
      expect(tester.getSize(identity).height, greaterThan(20));
      expectReadableOnWallpaper(tester, l.subagentBrief, Colors.black);
      expect(complete, findsNothing);
      await tester.tap(find.text(l.subagentBrief));
      await tester.pumpAndSettle();
      expect(complete, findsOneWidget);
      expect(
        tester.widget<Text>(complete).style?.fontFamily,
        'Configured app font',
      );
      final area = find.ancestor(
        of: complete,
        matching: find.byType(SelectionArea),
      );
      final region = tester.state<SelectableRegionState>(
        find.descendant(of: area, matching: find.byType(SelectableRegion)),
      );
      region.selectAll(SelectionChangedCause.toolbar);
      await tester.tapAt(
        tester.getTopLeft(complete) + const Offset(12, 9),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      final menu = find.byType(AppTextSelectionToolbar);
      expect(menu, findsOneWidget);
      final copy = find.descendant(of: menu, matching: find.text('Copy'));
      expect(
        tester.widget<Text>(copy).style?.fontFamily,
        'Configured app font',
      );
      region.clearSelection();
      region.hideToolbar();
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.subagentBrief));
      await tester.pumpAndSettle();
      expect(complete, findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'background reports disclose each saved conclusion and its failure status on demand',
    (tester) async {
      final report = jsonEncode([
        {
          'title': 'Audit',
          'agent': 'Reviewer',
          'model': 'Writer (North)',
          'conclusion': 'Recoverable error',
          'status': 'failed',
        },
      ]);
      final backdrop = ChatFrostedBackdropController()
        ..mode = FrostedRenderMode.cached;
      final wallpaper = ValueNotifier(false);
      addTearDown(wallpaper.dispose);
      addTearDown(backdrop.dispose);
      await tester.pumpWidget(
        _buildHarness(
          colorScheme: ThemePalettes.yellow.dark,
          child: ValueListenableBuilder<bool>(
            valueListenable: wallpaper,
            builder: (context, active, child) => ChatFrostedBackdropScope(
              controller: backdrop,
              backgroundActive: active,
              size: MediaQuery.sizeOf(context),
              child: child!,
            ),
            child: ChatMessageWidget(
              message: ChatMessage(
                role: 'user',
                conversationId: 'root',
                parts: [
                  TextPart(report),
                  const UnknownPart(
                    rawKind: 'subagent_report',
                    payload: 'batch',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final l = AppLocalizations.of(
        tester.element(find.byType(ChatMessageWidget)),
      )!;
      expect(find.text('Audit'), findsNothing);
      await tester.tap(find.text(l.subagentReport));
      await tester.pumpAndSettle();
      expect(find.text('Audit'), findsOneWidget);
      expect(find.text('Reviewer · Writer (North)'), findsOneWidget);
      expect(find.text('Recoverable error'), findsOneWidget);
      expect(find.text(l.subagentFailed), findsOneWidget);
      final editable = find.descendant(
        of: find.byType(SelectableText),
        matching: find.byType(EditableText),
      );
      await tester.longPress(find.text('Recoverable error'));
      await tester.pumpAndSettle();
      final selected = tester
          .widget<EditableText>(editable)
          .controller
          .selection;
      expect(selected.isCollapsed, isFalse);
      for (final active in [true, false]) {
        wallpaper.value = active;
        await tester.pump();
        if (active) {
          expectReadableOnWallpaper(tester, l.subagentFailed, Colors.white);
        }
        final field = tester.widget<EditableText>(editable);
        expect(field.controller.selection, selected);
        expect(field.focusNode.hasFocus, isTrue);
        expect(backdrop.acquiredSigmas, isEmpty);
        expect(
          find.descendant(
            of: find.byType(ChatMessageWidget),
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
        );
      }
      tester.state<EditableTextState>(editable).hideToolbar();
      await tester.tap(find.text(l.subagentReport));
      await tester.pumpAndSettle();
      expect(find.text('Audit'), findsNothing);
    },
  );

  testWidgets(
    'the mention overlay shares the chat wallpaper without capturing it and remains tappable',
    (tester) async {
      String? picked;
      await tester.pumpWidget(
        _buildHarness(
          colorScheme: ThemePalettes.yellow.dark,
          child: MarkdownWallpaperTestHost(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SubagentMentionPicker(
                choices: const [
                  (
                    key: 'general',
                    name: 'General',
                    detail: 'Independent task',
                    assistant: null,
                  ),
                ],
                selected: 0,
                onPick: (choice) => picked = choice.key,
                onHighlight: (_) {},
                onDismiss: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final entry = find.text('Independent task');
      expectReadableOnWallpaper(tester, 'Independent task', Colors.white);
      final card = find.ancestor(of: entry, matching: find.byType(SectionCard));
      expect(
        tester.widget<SectionCard>(card).backgroundColor?.a,
        inExclusiveRange(0, 1),
      );
      final scope = ChatFrostedBackdropScope.maybeOfStatic(
        tester.element(entry),
      )!;
      expect(scope.controller.acquiredSigmas, isEmpty);
      expect(
        find.descendant(of: card, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      await tester.tap(entry);
      expect(picked, 'general');
    },
  );
  for (final desktop in [false, true]) {
    testWidgets(
      'subagent reply composer edits multiple lines and only submits a nonempty draft: desktop=$desktop',
      (tester) async {
        final draft = TextEditingController();
        addTearDown(draft.dispose);
        final sent = <String>[];
        await tester.pumpWidget(
          _buildHarness(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: desktop ? 420 : 320,
                child: SubagentReplyComposer(
                  controller: draft,
                  child: Conversation(id: 'child', title: 'Task'),
                  hint: 'Follow up',
                  onSend: (input) async {
                    sent.add(input.text);
                    return ChatInputSubmissionResult.sent;
                  },
                ),
              ),
            ),
          ),
        );
        final l = AppLocalizations.of(
          tester.element(find.byType(SubagentReplyComposer)),
        )!;
        await tester.tap(find.byTooltip(l.subagentSend));
        expect(sent, isEmpty);
        final field = find.byType(EditableText);
        await tester.tap(field);
        await tester.enterText(field, 'First line');
        if (desktop) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
          expect(draft.text, 'First line\n');
          expect(sent, isEmpty);
        }
        await tester.enterText(field, 'First line\nSecond line');
        await tester.pump();
        if (desktop) {
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        } else {
          await tester.tap(find.byTooltip(l.subagentSend));
        }
        await tester.pump();
        expect(sent, ['First line\nSecond line']);
        expect(draft.text, isEmpty);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(
        desktop ? TargetPlatform.macOS : TargetPlatform.iOS,
      ),
    );
  }

  testWidgets(
    'completed delegation is one timeline step and expands to the saved conclusions',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'parent-message',
              role: 'assistant',
              conversationId: 'parent',
              parts: const [
                ToolCallPart(
                  '{"id":"assignment","name":"delegate","arguments":{},"content":"[]"}',
                ),
                TextPart('Final response'),
              ],
            ),
            showModelIcon: false,
            toolParts: const [
              ToolUIPart(
                id: 'assignment',
                toolName: 'delegate',
                arguments: {},
                content: '[]',
                loading: false,
                metadata: {
                  'subagents': [
                    {
                      'id': 'child',
                      'title': 'Budget',
                      'status': 'completed',
                      'gist': 'Within budget',
                    },
                    {
                      'id': 'model-only',
                      'agent': 'general',
                      'title': 'First draft',
                      'selectedModel': 'Writer (North)',
                      'status': 'completed',
                      'gist': 'First option',
                    },
                    {
                      'id': 'specialist',
                      'agent': 'Reviewer',
                      'title': 'Second draft',
                      'selectedModel': 'Writer (South)',
                      'status': 'completed',
                      'gist': 'Second option',
                    },
                  ],
                },
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(
        tester.element(find.byType(ChatMessageWidget)),
      )!;
      final header = find.text(l.subagentGroup(3));
      expect(header, findsOneWidget);
      expect(find.text('3/3'), findsOneWidget);
      expect(find.text('Within budget'), findsNothing);
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.text('Budget'), findsOneWidget);
      expect(find.text('Within budget'), findsOneWidget);
      expect(find.text('Writer (North) · First option'), findsOneWidget);
      expect(
        find.text('Reviewer · Writer (South) · Second option'),
        findsOneWidget,
      );
    },
  );

  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'multiple generated images follow their calls and unlinked outputs stay below the reply',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(480, 2200);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final preferences = createBusinessTestPreferences();
      final settings = SettingsProvider(preferences);
      await settings.loaded;
      await settings.setShowToolCards(false);
      ImagePart image(String id) => ImagePart(
        uri: 'kelivo-file:///generations/batch-$id/$id.png',
        mime: 'image/png',
        generationItemId: id,
      );
      ToolCallPart call(ImagePart image) => ToolCallPart(
        jsonEncode({
          'id': image.generationItemId,
          'name': GenerateImageTool.name,
          'content': 'ok',
          'metadata': {GenerateImageTool.attachmentKey: image.encodePayload()},
        }),
      );
      final first = image('first'),
          second = image('second'),
          unlinked = image('unlinked');
      final media = (await tester.runAsync(() async {
        final harness = await BusinessTestHarness.create();
        final repo = MediaRepository(harness.database);
        final now = DateTime.now();
        for (final part in [first, second, unlinked]) {
          final id = part.generationItemId!, batchId = 'batch-$id';
          await repo.enqueue(
            GenerationBatchRowsCompanion.insert(
              id: batchId,
              providerId: 'test',
              modelId: 'image',
              mode: MediaMode.image,
              prompt: 'image',
              paramsJson: '{}',
              referencesJson: '[]',
              status: GenerationStatus.succeeded,
              source: GenerationSource.chat,
              createdAt: now,
            ),
          );
          await repo.addItem(
            GenerationItemRow(
              id: id,
              batchId: batchId,
              ordinal: 0,
              mode: MediaMode.image,
              path: part.uri,
              mime: 'image/png',
              byteSize: 80,
              status: GenerationItemStatus.ready,
              favorite: false,
              createdAt: now,
            ),
          );
        }
        final runner = MediaGenerationRunner(
          repository: repo,
          files: const MediaFileStore(),
        );
        await runner.initialized;
        final controller = MediaCreationController(
          runner: runner,
          settings: settings,
          preferences: harness.preferences,
        );
        await repo.watchItems().first;
        addTearDown(() async {
          controller.dispose();
          await runner.shutdown();
          runner.dispose();
          await harness.close();
        });
        return controller;
      }))!;
      final message = ChatMessage(
        id: 'creation-calls',
        role: 'assistant',
        conversationId: 'c',
        parts: [
          const TextPart('BEFORE_IMAGE'),
          call(first),
          const TextPart('BETWEEN_IMAGES'),
          call(second),
          const TextPart('AFTER_IMAGES'),
          first,
          second,
          unlinked,
        ],
      );
      await tester.pumpWidget(
        _buildHarness(
          settings: settings,
          child: ChangeNotifierProvider<MediaCreationController>.value(
            value: media,
            child: SingleChildScrollView(
              child: ChatMessageWidget(message: message, showModelIcon: false),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ChatCreationImages), findsOneWidget);
      await settings.setInlineChatImages(true);
      await tester.pumpAndSettle();
      Finder artwork(ImagePart image) => find.byWidgetPredicate(
        (w) => w is CreationFileImage && w.path == image.uri,
      );
      expect(artwork(first), findsOneWidget);
      expect(artwork(second), findsOneWidget);
      expect(artwork(unlinked), findsOneWidget);
      expectAbove(tester, 'BEFORE_IMAGE', artwork(first));
      expectAbove(tester, artwork(first), 'BETWEEN_IMAGES');
      expectAbove(tester, 'BETWEEN_IMAGES', artwork(second));
      expectAbove(tester, artwork(second), 'AFTER_IMAGES');
      expectAbove(tester, 'AFTER_IMAGES', artwork(unlinked));
      await settings.setShowChatImageInfo(false);
      await settings.setShowChatImageLink(false);
      final restored = SettingsProvider(preferences);
      await restored.loaded;
      expect(restored.inlineChatImages, isTrue);
      expect(restored.showChatImageInfo, isFalse);
      expect(restored.showChatImageLink, isFalse);
      restored.dispose();
      await settings.setInlineChatImages(false);
      await tester.pumpAndSettle();
      expect(find.byType(ChatCreationImages), findsOneWidget);
      expectAbove(tester, 'AFTER_IMAGES', find.byType(ChatCreationImages));
    },
  );

  testWidgets(
    'pending tools use bounded status animation and settle on finish',
    (tester) async {
      Widget message(bool loading) => _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'waiting-tool',
            role: 'assistant',
            conversationId: 'c',
            content: '',
            isStreaming: loading,
          ),
          showModelIcon: false,
          toolParts: [
            ToolUIPart(
              id: 'remote-tool',
              toolName: 'remote_lookup',
              arguments: const {'query': 'test'},
              loading: loading,
              content: loading ? null : 'Finished',
            ),
          ],
        ),
      );
      await tester.pumpWidget(message(true));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(LoadingIndicator), findsWidgets);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(message(false));
      await tester.pumpAndSettle();
      expect(find.byType(LoadingIndicator), findsNothing);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty reasoning card follows activity without text changes', (
    tester,
  ) async {
    final parts = MessagePartSnapshotBuilder(
      arrivalOrdered: true,
    ).update(const [ReasoningPart('')]);
    final startedAt = DateTime.now();
    var loading = true;
    late StateSetter update;
    await tester.pumpWidget(
      _buildHarness(
        child: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return ChatMessageWidget(
              message: ChatMessage(
                id: 'empty-reasoning',
                role: 'assistant',
                conversationId: 'c',
                isStreaming: true,
                parts: parts,
              ),
              showModelIcon: false,
              reasoningSegments: [
                ReasoningSegment(
                  text: '',
                  expanded: false,
                  loading: loading,
                  startAt: startedAt,
                  finishedAt: loading
                      ? null
                      : startedAt.add(const Duration(seconds: 1)),
                ),
              ],
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final context = tester.element(find.byType(ChatMessageWidget));
    final label = AppLocalizations.of(context)!.chatMessageWidgetDeepThinking;
    expect(find.text(label), findsOneWidget);
    update(() => loading = false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(label), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('token footer switches between finish and total usage', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    await settings.loaded;
    final message = ChatMessage(
      role: 'assistant',
      conversationId: 'c',
      content: 'done',
      totalTokens: 350,
      promptTokens: 300,
      completionTokens: 50,
      cachedTokens: 70,
      cacheWriteTokens: 30,
      reasoningTokens: 5,
      durationMs: 5000,
      firstResponseMs: 100,
      firstTokenMs: 250,
      finishUsage: const TokenUsage(
        promptTokens: 200,
        completionTokens: 30,
        cachedTokens: 60,
      ),
    );
    await tester.pumpWidget(
      _buildHarness(
        settings: settings,
        child: ChatMessageWidget(message: message, showModelIcon: false),
      ),
    );
    await tester.pumpAndSettle();
    for (final enabled in [false, true, false]) {
      await settings.setShowTotalTokens(enabled);
      await tester.pumpAndSettle();
      final data = tester
          .widget<TokenDisplayWidget>(find.byType(TokenDisplayWidget))
          .data;
      final scope = data.forScope(enabled);
      expect(find.text(enabled ? '350 tokens' : '230 tokens'), findsOneWidget);
      expect(scope.promptTokens, enabled ? 300 : 200);
      expect(scope.completionTokens, enabled ? 50 : 30);
      expect(scope.cachedTokens, enabled ? 70 : 60);
      expect(scope.cacheWriteTokens, enabled ? 30 : 0);
      expect(scope.reasoningTokens, enabled ? 5 : 0);
      expect(data.durationMs, 5000);
      expect(data.firstResponseMs, 100);
      expect(data.firstTokenMs, 250);
      expect(data.turn.completionTokens, 50);
      expect(message.totalTokens, 350);
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'second thought starts collapsed and toggles independently in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(1170, 2400);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        late StateSetter rebuild;
        var firstExpanded = false;
        var reply = 'FINAL_REPLY';
        await tester.pumpWidget(
          _buildHarness(
            brightness: brightness,
            child: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return SingleChildScrollView(
                  child: ChatMessageWidget(
                    message: ChatMessage(
                      id: 'background-tool-reasoning',
                      role: 'assistant',
                      conversationId: 'c1',
                      parts: [
                        const ReasoningPart('FIRST_THOUGHT'),
                        const ToolCallPart(
                          '{"id":"search-1","name":"search","arguments":{},"content":"Found it"}',
                        ),
                        const ReasoningPart('SECOND_THOUGHT'),
                        TextPart(reply),
                      ],
                    ),
                    showModelIcon: false,
                    reasoningSegments: [
                      ReasoningSegment(
                        text: 'FIRST_THOUGHT',
                        expanded: firstExpanded,
                        loading: false,
                        onToggle: () =>
                            setState(() => firstExpanded = !firstExpanded),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(renderedParagraphsWith('FIRST_THOUGHT', exact: true), isEmpty);
        expect(renderedParagraphsWith('SECOND_THOUGHT', exact: true), isEmpty);
        final thoughts = find.text('Deep Thinking');
        expect(thoughts, findsNWidgets(2));
        final before = markdownParagraph(
          tester,
          'FINAL_REPLY',
        ).localToGlobal(Offset.zero).dy;
        await tester.tap(thoughts.last);
        await tester.pumpAndSettle();
        expect(
          renderedParagraphsWith('SECOND_THOUGHT', exact: true),
          hasLength(1),
        );
        expect(
          markdownParagraph(
            tester,
            'FINAL_REPLY',
          ).localToGlobal(Offset.zero).dy,
          greaterThan(before),
        );
        // A parent update must not undo the second segment's local toggle.
        rebuild(() => reply = 'UPDATED_REPLY');
        await tester.pumpAndSettle();
        expect(
          renderedParagraphsWith('SECOND_THOUGHT', exact: true),
          hasLength(1),
        );
        await tester.tap(thoughts.last);
        await tester.pumpAndSettle();
        expect(renderedParagraphsWith('SECOND_THOUGHT', exact: true), isEmpty);
        expect(
          markdownParagraph(
            tester,
            'UPDATED_REPLY',
          ).localToGlobal(Offset.zero).dy,
          before,
        );
        await tester.tap(thoughts.first);
        await tester.pumpAndSettle();
        expect(
          renderedParagraphsWith('FIRST_THOUGHT', exact: true),
          hasLength(1),
        );
        expect(renderedParagraphsWith('SECOND_THOUGHT', exact: true), isEmpty);
        await tester.tap(thoughts.last);
        await tester.pumpAndSettle();
        expect(
          renderedParagraphsWith('SECOND_THOUGHT', exact: true),
          hasLength(1),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('historical contentSplits still render reasoning then text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'legacy-splits',
            role: 'assistant',
            content: 'hello',
            conversationId: 'c1',
          ),
          showModelIcon: false,
          reasoningSegments: const [
            ReasoningSegment(text: 'plan', expanded: true, loading: false),
          ],
          contentSplitOffsets: const [0],
          reasoningCountAtSplit: const [1],
          toolCountAtSplit: const [0],
        ),
      ),
    );
    await tester.pump();

    expectAbove(tester, 'plan', 'hello');
  });

  testWidgets('historical interleaved splits keep text around thinking', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'legacy-interleave',
            role: 'assistant',
            content: 'beforeAFTER',
            conversationId: 'c1',
          ),
          showModelIcon: false,
          reasoningSegments: const [
            ReasoningSegment(text: 'plan', expanded: true, loading: false),
          ],
          contentSplitOffsets: const [6],
          reasoningCountAtSplit: const [1],
          toolCountAtSplit: const [0],
        ),
      ),
    );
    await tester.pump();

    expectAbove(tester, 'before', 'plan');
    expectAbove(tester, 'plan', 'AFTER');
  });

  testWidgets(
    'empty timeline with ToolCallPart falls back to parts when splits exist',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'empty-timeline-tools',
              role: 'assistant',
              conversationId: 'c1',
              parts: const [
                ToolCallPart(
                  '{"id":"c1","name":"lookup","arguments":{},"content":"ok"}',
                ),
                TextPart('BODY_HELLO'),
              ],
            ),
            showModelIcon: false,
            contentSplitOffsets: const [0],
            reasoningCountAtSplit: const [1],
            toolCountAtSplit: const [0],
          ),
        ),
      );
      await tester.pump();

      expectAbove(tester, 'lookup', 'BODY_HELLO');
    },
  );

  testWidgets(
    'empty timeline with ImagePart keeps image ordinal above the body',
    (tester) async {
      const imageUrl = 'https://example.com/empty-timeline.png';
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'empty-timeline-image',
              role: 'assistant',
              conversationId: 'c1',
              parts: const [
                ImagePart(uri: imageUrl),
                TextPart('BODY_HELLO'),
              ],
            ),
            showModelIcon: false,
            contentSplitOffsets: const [0],
            reasoningCountAtSplit: const [1],
            toolCountAtSplit: const [0],
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(
          const ValueKey('assistant-message-attachments:empty-timeline-image'),
        ),
        findsNothing,
      );
      expectAbove(tester, find.byType(Image), 'BODY_HELLO');
    },
  );

  testWidgets('structured parts render reasoning, text, and tool in order', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'structured-parts',
            role: 'assistant',
            conversationId: 'c1',
            parts: const [
              ReasoningPart('plan'),
              TextPart('hello'),
              ToolCallPart(
                '{"id":"c1","name":"lookup","arguments":{},"content":"ok"}',
              ),
              TextPart('done'),
            ],
          ),
          showModelIcon: false,
        ),
      ),
    );
    await tester.pump();
    expect(renderedParagraphsWith('plan', exact: true), isEmpty);
    await tester.tap(find.text('Deep Thinking'));
    await tester.pumpAndSettle();

    expectAbove(tester, 'plan', 'hello');
    expectAbove(tester, 'hello', 'lookup');
    expectAbove(tester, 'lookup', 'done');
  });

  testWidgets(
    'translation and thinking use the same Markdown document for selection and find',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'selectable',
              role: 'assistant',
              conversationId: 'c1',
              parts: const [ReasoningPart('**plan**'), TextPart('answer')],
              translation: '**translated**',
            ),
            showModelIcon: false,
          ),
        ),
      );
      await tester.tap(find.text('Deep Thinking'));
      await tester.pumpAndSettle();
      for (final part in [FindPart.reasoning, FindPart.translation]) {
        final anchor = find.byWidgetPredicate(
          (w) => w is QuoteSourceAnchor && w.findPart == part,
        );
        final area = find.descendant(
          of: anchor,
          matching: find.byType(AppSelectionArea),
        );
        final markdown = find.descendant(
          of: area,
          matching: find.byType(MarkdownWithCodeHighlight),
        );
        expect(area, findsOneWidget);
        expect(markdown, findsOneWidget);
        final selection = tester
            .element(area)
            .getInheritedWidgetOfExactType<MarkstreamSelectionScope>()!;
        final document = tester
            .element(markdown)
            .getInheritedWidgetOfExactType<MarkstreamSelectionScope>()!;
        expect(document.controller, same(selection.controller));
      }
    },
  );

  testWidgets(
    'empty contentSplits without structured parts keep thinking above body',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'legacy-empty-splits',
              role: 'assistant',
              content: 'BODY_HELLO',
              conversationId: 'c1',
            ),
            showModelIcon: false,
            reasoningSegments: const [
              ReasoningSegment(
                text: 'THINK_PLAN',
                expanded: true,
                loading: false,
              ),
            ],
            contentSplitOffsets: const [],
            reasoningCountAtSplit: const [],
            toolCountAtSplit: const [],
          ),
        ),
      );
      await tester.pump();

      expectAbove(tester, 'THINK_PLAN', 'BODY_HELLO');
    },
  );

  testWidgets('empty contentSplits keep reasoning above body', (tester) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'empty-splits',
            role: 'assistant',
            content: 'BODY_HELLO',
            conversationId: 'c1',
            parts: const [ReasoningPart('THINK_PLAN'), TextPart('BODY_HELLO')],
          ),
          showModelIcon: false,
          contentSplitOffsets: const [],
          reasoningCountAtSplit: const [],
          toolCountAtSplit: const [],
        ),
      ),
    );
    await tester.pump();
    expect(renderedParagraphsWith('THINK_PLAN', exact: true), isEmpty);
    await tester.tap(find.text('Deep Thinking'));
    await tester.pumpAndSettle();

    expectAbove(tester, 'THINK_PLAN', 'BODY_HELLO');
  });

  String toolNameAt(int index, int count) {
    if (index == 1) return 'alpha_search';
    if (index == count) return 'omega_search';
    return 'mid_search_$index';
  }

  List<ToolUIPart> tools(int count) => [
    for (var i = 1; i <= count; i++)
      ToolUIPart(
        id: 'tool-$i',
        toolName: toolNameAt(i, count),
        arguments: const {},
        content: 'ok',
      ),
  ];

  List<MessagePart> toolPartsThenBody(int count) => [
    const ReasoningPart('THINK_PLAN'),
    for (var i = 1; i <= count; i++)
      ToolCallPart(
        '{"id":"tool-$i","name":"${toolNameAt(i, count)}","arguments":{},"content":"ok"}',
      ),
    const TextPart('BODY_HELLO'),
  ];

  testWidgets('incomplete 17-tool splits keep leftover cards above the body', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: SingleChildScrollView(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'incomplete-splits-17',
              role: 'assistant',
              content: 'BODY_HELLO',
              conversationId: 'c1',
            ),
            showModelIcon: false,
            reasoningSegments: const [
              ReasoningSegment(
                text: 'THINK_PLAN',
                expanded: true,
                loading: false,
              ),
            ],
            toolParts: tools(17),
            contentSplitOffsets: const [0],
            reasoningCountAtSplit: const [1],
            toolCountAtSplit: const [7],
          ),
        ),
      ),
    );
    await tester.pump();
    expectAbove(tester, 'omega_search', 'BODY_HELLO');
  });

  testWidgets('incomplete 24-tool splits keep leftover cards above the body', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: SingleChildScrollView(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'incomplete-splits-24',
              role: 'assistant',
              content: 'BODY_HELLO',
              conversationId: 'c1',
            ),
            showModelIcon: false,
            reasoningSegments: const [
              ReasoningSegment(
                text: 'THINK_PLAN',
                expanded: true,
                loading: false,
              ),
            ],
            toolParts: tools(24),
            contentSplitOffsets: const [0],
            reasoningCountAtSplit: const [1],
            toolCountAtSplit: const [18],
          ),
        ),
      ),
    );
    await tester.pump();
    expectAbove(tester, 'omega_search', 'BODY_HELLO');
  });

  testWidgets(
    'incomplete splits with structured parts keep leftover cards above the body',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: SingleChildScrollView(
            child: ChatMessageWidget(
              message: ChatMessage(
                id: 'incomplete-splits-parts',
                role: 'assistant',
                conversationId: 'c1',
                parts: toolPartsThenBody(17),
              ),
              showModelIcon: false,
              reasoningSegments: const [
                ReasoningSegment(
                  text: 'THINK_PLAN',
                  expanded: true,
                  loading: false,
                ),
              ],
              toolParts: tools(17),
              contentSplitOffsets: const [0],
              reasoningCountAtSplit: const [1],
              toolCountAtSplit: const [7],
            ),
          ),
        ),
      );
      await tester.pump();
      expectAbove(tester, 'omega_search', 'BODY_HELLO');
    },
  );

  testWidgets('overflowing split offsets fall back to thinking above body', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'overflow-offset',
            role: 'assistant',
            content: 'hello',
            conversationId: 'c1',
          ),
          showModelIcon: false,
          reasoningSegments: const [
            ReasoningSegment(text: 'plan', expanded: true, loading: false),
          ],
          contentSplitOffsets: const [11],
          reasoningCountAtSplit: const [1],
          toolCountAtSplit: const [0],
        ),
      ),
    );
    await tester.pump();
    expectAbove(tester, 'plan', 'hello');
  });

  testWidgets(
    'complete historical tool splits keep leftover cards interleaved',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'complete-tools',
              role: 'assistant',
              content: 'beforeAFTER',
              conversationId: 'c1',
            ),
            showModelIcon: false,
            reasoningSegments: const [
              ReasoningSegment(text: 'plan', expanded: true, loading: false),
            ],
            toolParts: tools(2),
            contentSplitOffsets: const [6],
            reasoningCountAtSplit: const [1],
            toolCountAtSplit: const [2],
          ),
        ),
      );
      await tester.pump();
      expectAbove(tester, 'before', 'plan');
      expectAbove(tester, 'omega_search', 'AFTER');
    },
  );

  testWidgets('illegal contentSplits fall back to parts order', (tester) async {
    Future<void> pumpIllegal({
      required List<int> offsets,
      required List<int> reasoning,
      required List<int> tools,
    }) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'illegal-splits',
              role: 'assistant',
              content: 'BODY_HELLO',
              conversationId: 'c1',
              parts: const [
                ReasoningPart('THINK_PLAN'),
                TextPart('BODY_HELLO'),
              ],
            ),
            showModelIcon: false,
            contentSplitOffsets: offsets,
            reasoningCountAtSplit: reasoning,
            toolCountAtSplit: tools,
          ),
        ),
      );
      await tester.pump();
      expect(renderedParagraphsWith('THINK_PLAN', exact: true), isEmpty);
      await tester.tap(find.text('Deep Thinking'));
      await tester.pumpAndSettle();
      expectAbove(tester, 'THINK_PLAN', 'BODY_HELLO');
    }

    await pumpIllegal(
      offsets: const [0],
      reasoning: const [1, 2],
      tools: const [0],
    );
    await pumpIllegal(
      offsets: const [-1],
      reasoning: const [1],
      tools: const [0],
    );
    await pumpIllegal(
      offsets: const [0, 3],
      reasoning: const [2, 1],
      tools: const [0, 0],
    );
  });

  testWidgets('OpenRouter Claude persist-reload keeps thinking above the body', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    final writer = StreamController(
      onStateChanged: () {},
      getSettingsProvider: () => settings,
      getCurrentConversationId: () => 'c1',
    );
    final segment = ReasoningSegmentData()
      ..text = 'THINK_PLAN'
      ..expanded = true
      ..toolStartIndex = 0;
    final persisted = writer.serializeReasoningSegmentsWithSplits(
      [segment],
      reasoningDetails: const [
        {
          'id': 'rd_1',
          'type': 'reasoning.encrypted',
          'data': 'sig',
          'format': 'anthropic-claude-v1',
        },
      ],
    );

    const staleEmptySplits =
        '{"v":2,"segments":[{"text":"THINK_PLAN","expanded":true,"toolStartIndex":0}],"contentSplits":{"offsets":[],"reasoningCounts":[],"toolCounts":[]},"reasoningDetails":[{"id":"rd_1","type":"reasoning.encrypted","data":"sig","format":"anthropic-claude-v1"}]}';

    for (final json in [persisted, staleEmptySplits]) {
      final reader = StreamController(
        onStateChanged: () {},
        getSettingsProvider: () => settings,
        getCurrentConversationId: () => 'c1',
      );
      final message = ChatMessage(
        id: 'or-claude',
        role: 'assistant',
        content: 'BODY_HELLO',
        conversationId: 'c1',
        reasoningSegmentsJson: json,
        parts: const [ReasoningPart('THINK_PLAN'), TextPart('BODY_HELLO')],
      );
      reader.restoreMessageUiState(
        message,
        getToolEventsFromDb: (_) => const [],
      );
      expect(reader.getContentSplitData(message.id), isNull);

      final splits = reader.getContentSplitData(message.id);
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: message,
            showModelIcon: false,
            reasoningSegments: reader
                .getReasoningSegments(message.id)
                ?.map(
                  (s) => ReasoningSegment(
                    text: s.text,
                    expanded: true,
                    loading: false,
                  ),
                )
                .toList(),
            contentSplitOffsets: splits?.offsets,
            reasoningCountAtSplit: splits?.reasoningCounts,
            toolCountAtSplit: splits?.toolCounts,
          ),
        ),
      );
      await tester.pump();
      expectAbove(tester, 'THINK_PLAN', 'BODY_HELLO');
      reader.dispose();
    }
    writer.dispose();
  });

  testWidgets('ChatBox imported reasoning-then-text parts render both blocks', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'chatbox-reasoning',
            role: 'assistant',
            conversationId: 'c1',
            parts: const [
              ReasoningPart('first thought\nsecond thought'),
              TextPart('Because.'),
            ],
          ),
          showModelIcon: false,
        ),
      ),
    );
    await tester.pump();
    expect(renderedParagraphsWith('first thought', exact: false), isEmpty);
    await tester.tap(find.text('Deep Thinking'));
    await tester.pumpAndSettle();

    expect(renderedParagraphsWith('first thought', exact: false), isNotEmpty);
    expect(renderedParagraphsWith('second thought', exact: false), isNotEmpty);
    expect(renderedParagraphsWith('Because.', exact: false), isNotEmpty);
  });

  testWidgets(
    'ChatBox imported text-reasoning-text loads as thinking then body',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'chatbox-split',
              role: 'assistant',
              conversationId: 'c1',
              parts: const [
                ReasoningPart('think'),
                TextPart('before'),
                TextPart('\nafter'),
              ],
            ),
            showModelIcon: false,
          ),
        ),
      );
      await tester.pump();
      expect(renderedParagraphsWith('think', exact: false), isEmpty);
      await tester.tap(find.text('Deep Thinking'));
      await tester.pumpAndSettle();

      expect(renderedParagraphsWith('think', exact: false), isNotEmpty);
      expect(renderedParagraphsWith('before', exact: false), isNotEmpty);
      expect(renderedParagraphsWith('after', exact: false), isNotEmpty);
    },
  );

  testWidgets(
    'structured image restores viewer, aspect, bubble, and bounded decoding',
    (tester) async {
      const png =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAYAAAD5N/qhAAAAEklEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
      await tester.pumpWidget(
        _buildHarness(
          child: ChatMessageWidget(
            message: ChatMessage(
              id: 'structured-image',
              role: 'assistant',
              conversationId: 'c1',
              parts: const [
                ReasoningPart('plan'),
                ImagePart(uri: png),
                TextPart('caption'),
              ],
            ),
            showModelIcon: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.byKey(
          const ValueKey('assistant-message-attachments:structured-image'),
        ),
        findsNothing,
      );
      final inline = find.byKey(
        const ValueKey('assistant-inline-image:image-ordinal:0'),
      );
      final image = tester.widget<Image>(
        find.descendant(of: inline, matching: find.byType(Image)),
      );
      expect(image.height, isNot(kTimelineImageBlockHeight));
      final resized = image.image as SafeResizeImage;
      expect(resized.fit, SafeResizeFit.contain);
      expect(resized.maxEdge, kToolImageMaxDecodeEdge);
      expect(resized.maxPixels, kToolImageMaxDecodePixels);
      expect(resized.maxSourcePixels, maxCreationSourcePixels);
      expect(find.byType(ImageViewerPage), findsNothing);

      await tester.tap(inline);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ImageViewerPage), findsOneWidget);
    },
  );

  testWidgets('structured image plus valid splits keeps arrival order', (
    tester,
  ) async {
    const imageUrl = 'https://example.com/inline.png';
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'structured-image-splits',
            role: 'assistant',
            content: 'caption',
            conversationId: 'c1',
            parts: const [
              ReasoningPart('plan'),
              ImagePart(uri: imageUrl),
              TextPart('caption'),
            ],
          ),
          showModelIcon: false,
          reasoningSegments: const [
            ReasoningSegment(text: 'plan', expanded: true, loading: false),
          ],
          contentSplitOffsets: const [0],
          reasoningCountAtSplit: const [1],
          toolCountAtSplit: const [0],
        ),
      ),
    );
    await tester.pump();

    final attachmentsFinder = find.byKey(
      const ValueKey('assistant-message-attachments:structured-image-splits'),
    );
    expect(attachmentsFinder, findsOneWidget);
    expect(
      find.descendant(of: attachmentsFinder, matching: find.byType(Image)),
      findsOneWidget,
    );
    expectAbove(tester, 'plan', 'caption');
  });

  testWidgets('standalone builtin_search historical message stays visible', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(
        child: ChatMessageWidget(
          message: ChatMessage(
            id: 'chatbox-search',
            role: 'tool',
            conversationId: 'c1',
            content: '{"tool":"builtin_search","arguments":{},"result":"hits"}',
          ),
          showToolCards: true,
          showModelIcon: false,
        ),
      ),
    );
    await tester.pump();

    expect(
      renderedParagraphsWith('Built-in Search', exact: false),
      hasLength(1),
    );
    expect(
      tester.getSize(find.byType(ChatMessageWidget)).height,
      greaterThan(20),
    );
  });
}
