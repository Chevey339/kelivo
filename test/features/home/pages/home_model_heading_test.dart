import 'package:Kelivo/features/home/pages/home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/home_page_test_app.dart';

void main() {
  testWidgets(
    'mobile model heading wraps with and without the assistant avatar',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = await pumpHomePage(
        tester,
        home: const HomePage(),
        seed: (chat, assistantId) async {
          final topic = await chat.createConversation(
            title: 'Chat',
            assistantId: assistantId,
          );
          await chat.addMessage(
            conversationId: topic.id,
            role: 'user',
            content: 'Hello',
          );
        },
      );
      const model = 'My long model name with extra details';
      await finishHomeIo(tester, settings.setCurrentModel('Custom', model));
      for (final avatar in [true, false]) {
        await finishHomeIo(tester, settings.setUseNewAssistantAvatarUx(avatar));
        await tester.pumpAndSettle();
        final label = find.descendant(
          of: find.byType(AppBar),
          matching: find.textContaining(model),
        );
        expect(tester.widget<Text>(label).maxLines, 2);
        expect(tester.getSize(label).height, greaterThan(20));
        expect(tester.takeException(), isNull);
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}
