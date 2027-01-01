import 'package:Kelivo/desktop/hotkeys/chat_action_bus.dart';
import 'package:Kelivo/features/home/pages/home_mobile_layout.dart';
import 'package:Kelivo/features/home/pages/home_page.dart';
import 'package:Kelivo/features/home/widgets/message_list_view.dart';
import 'package:Kelivo/features/home/widgets/side_drawer.dart';
import 'package:Kelivo/features/media/pages/media_creation_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/home_page_test_app.dart';

void main() {
  testWidgets(
    'topic reading positions are independent of streaming auto-follow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late String other;
      late String earlyMessage;
      late String lastMessage;
      final settings = await pumpHomePage(
        tester,
        home: const HomePage(),
        seed: (chat, assistantId) async {
          other = (await chat.createConversation(
            title: 'Other',
            assistantId: assistantId,
          )).id;
          final topic = await chat.createConversation(
            title: 'Reading',
            assistantId: assistantId,
          );
          for (var i = 0; i < 90; i++) {
            final message = await chat.addMessage(
              conversationId: topic.id,
              role: 'user',
              content: 'Message $i ${'line ' * (i % 9)}',
            );
            if (i == 12) earlyMessage = message.id;
            lastMessage = message.id;
          }
        },
      );
      HomeMobileScaffold home() =>
          tester.widget<HomeMobileScaffold>(find.byType(HomeMobileScaffold));
      MessageListView timeline() =>
          tester.widget<MessageListView>(find.byType(MessageListView));
      Future<void> open(String id) async {
        home().onSelectConversation(id);
        await pumpHomeUntil(tester, () => home().conversationId == id);
        await tester.pumpAndSettle();
      }

      final id = home().conversationId!;
      await finishHomeIo(tester, settings.setAutoScrollEnabled(false));
      await finishHomeIo(
        tester,
        home().onOpenSearchResult(id, earlyMessage, null),
      );
      await tester.pumpAndSettle();
      expect(timeline().hasMoreAfter, isTrue);
      final scroll = timeline().scrollController;
      scroll.jumpTo(scroll.position.maxScrollExtent * 0.45);
      await tester.pumpAndSettle();
      final index = timeline().listController.visibleRange!.$1;
      final row = find.byKey(
        ValueKey('timeline-slot:${timeline().messages[index].id}'),
      );
      final y = tester.getTopLeft(row).dy;
      await open(other);
      await open(id);
      expect(tester.getTopLeft(row).dy, closeTo(y, 1));
      await finishHomeIo(tester, home().onCreateNewConversation());
      await tester.pumpAndSettle();
      expect(home().conversationId, isNot(id));
      await open(id);
      expect(tester.getTopLeft(row).dy, closeTo(y, 1));

      await finishHomeIo(tester, settings.setAutoScrollEnabled(true));
      await open(other);
      await open(id);
      expect(tester.getTopLeft(row).dy, closeTo(y, 1));

      await finishHomeIo(
        tester,
        home().onOpenSearchResult(id, lastMessage, null),
      );
      await tester.pumpAndSettle();
      final tail = timeline().scrollController;
      tail.jumpTo(tail.position.maxScrollExtent);
      await tester.pumpAndSettle();
      await open(other);
      await open(id);
      expect(timeline().scrollController.position.extentAfter, lessThan(1));
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'creation returns to the reading position and honors message links',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('haptic_feedback'),
        (_) async => null,
      );
      final messageIds = <String>[];
      late String otherId;
      await pumpHomePage(
        tester,
        home: const HomePage(),
        withCreation: true,
        seed: (chat, assistantId) async {
          final other = await chat.createConversation(
            title: 'Other conversation',
            assistantId: assistantId,
          );
          otherId = other.id;
          await chat.addMessage(
            conversationId: otherId,
            role: 'user',
            content: 'A separate conversation',
          );
          final conversation = await chat.createConversation(
            title: 'Long conversation',
            assistantId: assistantId,
          );
          for (var i = 0; i < 120; i++) {
            final message = await chat.addMessage(
              conversationId: conversation.id,
              role: 'user',
              content:
                  'Message $i ${'long line ' * (i % 7 == 0 ? 180 : i % 3)}',
            );
            messageIds.add(message.id);
          }
        },
      );

      MessageListView timeline() =>
          tester.widget<MessageListView>(find.byType(MessageListView));
      HomeMobileScaffold home() =>
          tester.widget<HomeMobileScaffold>(find.byType(HomeMobileScaffold));
      SideDrawer drawer() => tester.widget<SideDrawer>(find.byType(SideDrawer));
      final scroll = timeline().scrollController;
      final id = home().conversationId!;
      final initialWindow = timeline().messages;

      Future<void> openCreation() async {
        final element = tester.element(find.byType(MessageListView));
        home().onToggleDrawer();
        await tester.pumpAndSettle();
        drawer().onOpenCreation!();
        await tester.pumpAndSettle();
        expect(find.byType(MediaCreationPage), findsOneWidget);
        expect(element.mounted, isFalse);
        expect(scroll.hasClients, isFalse);
      }

      for (var visit = 0; visit < 4; visit++) {
        await openCreation();
        if (visit.isEven) {
          await tester.binding.handlePopRoute();
        } else {
          home().onToggleDrawer();
          await tester.pumpAndSettle();
          drawer().onSelectConversation!(id);
        }
        await tester.pump();
        expect(scroll.offset, closeTo(scroll.position.maxScrollExtent, 0.5));
        expect(
          timeline().listController.visibleRange?.$2,
          initialWindow.length - 1,
        );
        await tester.pumpAndSettle();
        expect(scroll.offset, closeTo(scroll.position.maxScrollExtent, 0.5));
        expect(
          timeline().messages.map((m) => m.id),
          initialWindow.map((m) => m.id),
        );
      }

      scroll.jumpTo(scroll.position.maxScrollExtent * 0.55);
      await tester.pumpAndSettle();
      final index = timeline().listController.visibleRange!.$1;
      final row = find.byKey(
        ValueKey('timeline-slot:${initialWindow[index].id}'),
      );
      final rowY = tester.getTopLeft(row).dy;
      await openCreation();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(row).dy, closeTo(rowY, 1));
      expect(
        timeline().messages.map((m) => m.id),
        initialWindow.map((m) => m.id),
      );

      void expectVisible(String messageId) {
        final list = timeline();
        final index = list.messages.indexWhere((m) => m.id == messageId);
        final visible = list.listController.visibleRange!;
        expect(index, inInclusiveRange(visible.$1, visible.$2));
      }

      await openCreation();
      final resultId = messageIds[28];
      await finishHomeIo(tester, home().onOpenSearchResult(id, resultId, null));
      await tester.pumpAndSettle();
      expectVisible(resultId);

      // The work's source is the first row in the current window. A jump to
      // that edge must not prepend history while the target is being aligned.
      final sourceId = timeline().messages.first.id;
      expect(timeline().hasMoreBefore, isTrue);
      await openCreation();
      ChatActionBus.instance.fireNavigation(
        OpenConversationMessage(id, sourceId, selectVersion: true),
      );
      await pumpHomeUntil(
        tester,
        () =>
            find.byType(MessageListView).evaluate().isNotEmpty &&
            timeline().spotlightMessageId == sourceId,
      );
      expectVisible(sourceId);
      final source = find.byKey(ValueKey('timeline-slot:$sourceId'));
      final sourceY = tester.getTopLeft(source).dy;
      await openCreation();
      tester.view.physicalSize = const Size(430, 844);
      tester.view.viewPadding = const FakeViewPadding(top: 28);
      tester.view.padding = const FakeViewPadding(top: 28);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(source).dy, closeTo(sourceY, 1));
      expect(timeline().messages.first.id, sourceId);

      await tester.drag(find.byType(MessageListView), const Offset(0, 80));
      await pumpHomeUntil(
        tester,
        () => timeline().messages.first.id != sourceId,
      );

      await openCreation();
      home().onSelectConversation(otherId);
      await pumpHomeUntil(
        tester,
        () =>
            home().conversationId == otherId && timeline().messages.length == 1,
      );
      expect(timeline().messages.single.conversationId, otherId);
      expect(timeline().scrollController.position.extentAfter, lessThan(1));
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'a long history message keeps its reading point across remounts and reflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late String longId;
      final settings = await pumpHomePage(
        tester,
        home: const HomePage(),
        withCreation: true,
        seed: (chat, assistantId) async {
          final conversation = await chat.createConversation(
            title: 'Reflow',
            assistantId: assistantId,
          );
          for (var i = 0; i < 40; i++) {
            final message = await chat.addMessage(
              conversationId: conversation.id,
              role: 'user',
              content: switch (i) {
                9 => 'earlier text ' * 2400,
                19 => 'long line ' * 1200,
                _ => 'Message $i',
              },
            );
            if (i == 19) longId = message.id;
          }
        },
      );

      await finishHomeIo(tester, settings.setChatFontScale(1.25));
      await tester.pumpAndSettle();
      final list = tester.widget<MessageListView>(find.byType(MessageListView));
      final scroll = list.scrollController;
      final index = list.messages.indexWhere((message) => message.id == longId);
      // Measuring the earlier row makes the old pixel offset a poor estimate
      // when the new list has not yet laid out either of these long rows.
      list.listController.jumpToItem(
        index: 9,
        scrollController: scroll,
        alignment: 0,
      );
      await tester.pumpAndSettle();
      list.listController.jumpToItem(
        index: index,
        scrollController: scroll,
        alignment: 0,
      );
      await tester.pumpAndSettle();
      final row = find.byKey(ValueKey('timeline-slot:$longId'));
      const fraction = 0.75;
      scroll.jumpTo(
        scroll.offset +
            tester.getTopLeft(row).dy +
            tester.getSize(row).height * fraction,
      );
      await tester.pumpAndSettle();
      expect(list.listController.visibleRange?.$1, index);
      final originalY = tester.getTopLeft(row).dy;
      Future<void> openCreation() async {
        tester
            .widget<HomeMobileScaffold>(find.byType(HomeMobileScaffold))
            .onOpenCreation!();
        await tester.pumpAndSettle();
      }

      Future<void> returnToChat() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      void expectReadingPointOnScreen() {
        expect(row, findsOneWidget);
        final point =
            tester.getTopLeft(row).dy + tester.getSize(row).height * fraction;
        expect(
          point,
          inInclusiveRange(-1.0, scroll.position.viewportDimension + 1),
        );
      }

      await openCreation();
      await returnToChat();
      expect(tester.getTopLeft(row).dy, closeTo(originalY, 1));

      await openCreation();
      await finishHomeIo(tester, settings.setChatFontScale(0.8));
      await returnToChat();
      expectReadingPointOnScreen();

      await openCreation();
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      await returnToChat();
      expectReadingPointOnScreen();
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );
}
