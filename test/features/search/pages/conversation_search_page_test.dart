import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/home/widgets/mobile_sidebar_search.dart';
import 'package:Kelivo/features/search/controllers/conversation_search_controller.dart';
import 'package:Kelivo/features/search/pages/conversation_search_page.dart';
import 'package:Kelivo/features/search/widgets/conversation_search_capsule.dart';
import 'package:Kelivo/features/search/widgets/conversation_search_list.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/plain_text_input.dart';

import '../../../support/business_test_harness.dart';

void main() {
  late ConversationSearchController search;
  late List<ConversationSearchTarget?> exits;
  final entry = find.byType(MobileSidebarSearch);
  final page = find.byType(ConversationSearchPage);
  final field = find.byType(EditableText);
  final inputOpacity = find
      .ancestor(of: find.byType(PlainTextInput), matching: find.byType(Opacity))
      .first;
  final flyingCapsule = find.byElementPredicate(
    (element) =>
        element.widget is ConversationSearchCapsule &&
        element.findAncestorWidgetOfExactType<Hero>() == null,
  );

  Future<void> pumpSidebar(
    WidgetTester tester, {
    Locale? locale,
    bool centered = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chat = ChatService();
    late AssistantProvider assistants;
    await tester.runAsync(() async {
      final preferences = createBusinessTestPreferences();
      assistants = AssistantProvider(preferences: preferences);
      await assistants.loaded;
      search = ConversationSearchController(
        chatService: chat,
        assistantProvider: assistants,
        businessPreferences: preferences,
      );
    });
    addTearDown(() {
      search.dispose();
      assistants.dispose();
      chat.dispose();
    });
    exits = [];
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: assistants),
          ChangeNotifierProvider.value(value: search),
        ],
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => SizedBox(
                width: 280,
                child: MobileSidebarSearch(
                  hint: AppLocalizations.of(context)!.conversationSearchHint,
                  centered: centered,
                  onTap: () async =>
                      exits.add(await showConversationSearch(context)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openSearch(WidgetTester tester, {bool centered = false}) async {
    await pumpSidebar(tester, centered: centered);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(page, findsOneWidget);
  }

  Future<TestGesture> swipe(WidgetTester tester, double distance) async {
    final gesture = await tester.startGesture(const Offset(1, 320));
    await gesture.moveBy(const Offset(24, 0));
    await tester.pump();
    await gesture.moveTo(
      Offset(1 + distance, 320),
      timeStamp: const Duration(milliseconds: 300),
    );
    await tester.pump();
    return gesture;
  }

  for (final centered in [false, true]) {
    testWidgets(
      'opening search preserves hint typography and caret alignment (centered: $centered)',
      (tester) async {
        await pumpSidebar(
          tester,
          locale: const Locale('zh'),
          centered: centered,
        );
        final hint = tester.widget<MobileSidebarSearch>(entry).hint;
        TextStyle hintStyle(Finder owner) => tester
            .widget<RichText>(
              find.descendant(
                of: owner,
                matching: find.text(hint, findRichText: true),
              ),
            )
            .text
            .style!;
        final entryStyle = hintStyle(entry);
        await tester.tap(entry);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final flight = tester.widget<ConversationSearchCapsule>(flyingCapsule);
        expect(flight.alignment.start, centered ? inExclusiveRange(-1, 0) : -1);
        expect(hintStyle(flyingCapsule), entryStyle);
        await tester.pumpAndSettle();
        final input = find.byType(PlainTextInput);
        final hintCenterY = tester
            .getCenter(find.descendant(of: input, matching: find.text(hint)))
            .dy;
        void expectCaretOnHintLine() {
          final editable = tester.state<EditableTextState>(field);
          final render = editable.renderEditable;
          final caret = render.getLocalRectForCaret(
            editable.widget.controller.selection.extent,
          );
          expect(
            render.localToGlobal(caret.center).dy,
            closeTo(hintCenterY, 2),
          );
        }

        expect(hintStyle(input), entryStyle);
        expectCaretOnHintLine();
        expect(tester.getSemantics(field).hint, hint);
        await tester.enterText(field, '话题');
        await tester.pump();
        expectCaretOnHintLine();
        expect(
          find.descendant(of: input, matching: find.text(hint)),
          findsNothing,
        );
        await tester.enterText(field, '');
        await tester.pump();
        expectCaretOnHintLine();
        expect(hintStyle(input), entryStyle);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );
  }

  testWidgets(
    'Cancel shows one hint when search is opening or already open',
    (tester) async {
      await pumpSidebar(tester);
      final l10n = AppLocalizations.of(tester.element(entry))!;
      final capsuleHint = find.descendant(
        of: find.byType(ConversationSearchCapsule),
        matching: find.text(l10n.conversationSearchHint),
      );
      for (final finishOpening in [false, true]) {
        await tester.tap(entry);
        await tester.pump();
        final route = ModalRoute.of(
          tester.element(
            find.byType(ConversationSearchPage, skipOffstage: false),
          ),
        )!;
        await tester.pump(route.transitionDuration);
        expect(flyingCapsule, findsOneWidget);
        expect(tester.widget<Opacity>(inputOpacity).opacity, 0);
        if (finishOpening) await tester.pumpAndSettle();

        await tester.tap(find.text(l10n.conversationSearchCancel));
        await tester.pump();
        expect(flyingCapsule, finishOpening ? findsNothing : findsOneWidget);
        expect(tester.widget<Opacity>(inputOpacity).opacity, 0);
        expect(capsuleHint, findsOneWidget);

        await tester.pump(const Duration(milliseconds: 16));
        expect(flyingCapsule, findsOneWidget);
        expect(tester.widget<Opacity>(inputOpacity).opacity, 0);
        expect(capsuleHint, findsOneWidget);
        await tester.pumpAndSettle();
        expect(entry.hitTestable(), findsOneWidget);
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('an iOS back swipe reveals the drawer and cancels the search', (
    tester,
  ) async {
    await openSearch(tester, centered: true);
    await tester.enterText(field, 'needle');
    await tester.pumpAndSettle();

    final gesture = await swipe(tester, 220);
    expect(tester.getTopLeft(page).dx, closeTo(220, 1));
    expect(
      tester.widget<ConversationSearchCapsule>(flyingCapsule).alignment.start,
      inExclusiveRange(-1, 0),
    );
    expect(exits, isEmpty);
    await gesture.up(timeStamp: const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(entry.hitTestable(), findsOneWidget);
    expect(page, findsNothing);
    expect(exits, [null]);
    expect(search.query, isEmpty);
    expect(tester.testTextInput.isVisible, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a short iOS back swipe returns to the active search field', (
    tester,
  ) async {
    await openSearch(tester);
    await tester.enterText(field, 'needle');
    await tester.pumpAndSettle();
    final gesture = await swipe(tester, 80);
    expect(tester.getTopLeft(page).dx, closeTo(80, 1));
    await gesture.up(timeStamp: const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(page).dx, 0);
    expect(exits, isEmpty);
    expect(search.query, 'needle');
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('the input reappears after a reversed iOS swipe ends', (
    tester,
  ) async {
    await openSearch(tester);
    await tester.enterText(field, 'needle');
    await tester.pumpAndSettle();
    final gesture = await swipe(tester, 80);
    await gesture.moveTo(
      const Offset(0, 320),
      timeStamp: const Duration(milliseconds: 500),
    );
    await tester.pump();
    final route = ModalRoute.of(tester.element(page))!;
    expect(route.animation!.isCompleted, isTrue);
    expect(route.popGestureInProgress, isTrue);
    expect(tester.widget<Opacity>(inputOpacity).opacity, 0);
    await gesture.up(timeStamp: const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(tester.widget<Opacity>(inputOpacity).opacity, 1);
    expect(exits, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Reduce Motion allows a swipe with the keyboard dismissed', (
    tester,
  ) async {
    final dispatcher = tester.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    await openSearch(tester);
    await tester.enterText(field, 'needle');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);

    final gesture = await swipe(tester, 80);
    final route = ModalRoute.of(tester.element(page))!;
    expect(route.popGestureInProgress, isTrue);
    expect(tester.getTopLeft(page).dx, 0);
    expect(flyingCapsule, findsNothing);
    final capsule = find.descendant(
      of: page,
      matching: find.byType(ConversationSearchCapsule),
    );
    final fade = find
        .ancestor(of: capsule, matching: find.byType(FadeTransition))
        .first;
    expect(
      tester.widget<FadeTransition>(fade).opacity.value,
      route.animation!.value,
    );
    expect(find.descendant(of: fade, matching: field), findsOneWidget);
    await gesture.up(timeStamp: const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(search.query, 'needle');
    expect(tester.testTextInput.isVisible, isFalse);

    await tester.flingFrom(const Offset(1, 320), const Offset(100, 0), 1500);
    await tester.pumpAndSettle();
    expect(exits, [null]);
    expect(entry.hitTestable(), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
