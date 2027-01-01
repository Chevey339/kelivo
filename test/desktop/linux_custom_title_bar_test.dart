import 'package:Kelivo/core/services/linux_window_service.dart';
import 'package:Kelivo/desktop/desktop_home_page.dart';
import 'package:Kelivo/desktop/window_title_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:window_manager/window_manager.dart';

import '../support/home_page_test_app.dart';

void main() {
  testWidgets('Linux app-drawn title bar renders the app-drawn title bar', (
    tester,
  ) async {
    const windowChannel = MethodChannel('window_manager');
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      windowChannel,
      (call) async {
        calls.add(call.method);
        if (call.method.startsWith('is')) return false;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        windowChannel,
        null,
      ),
    );

    final settings = await pumpHomePage(
      tester,
      home: const DesktopHomePage(),
      seed: (chat, assistantId) async {
        final conversation = await chat.createConversation(
          title: 'Title bar test',
          assistantId: assistantId,
        );
        await chat.addMessage(
          conversationId: conversation.id,
          role: 'user',
          content: 'Hello',
        );
      },
    );
    expect(find.byType(WindowTitleBar), findsNothing);

    await settings.setLinuxTitleBarMode(LinuxTitleBarMode.appDrawn);
    await tester.pumpAndSettle();

    expect(find.byType(WindowTitleBar), findsOneWidget);
    expect(find.byType(WindowCaptionButton), findsNWidgets(3));
    expect(calls, contains('setTitleBarStyle'));

    await tester.tap(find.byType(WindowCaptionButton).last);
    await tester.pump();
    expect(calls, contains('close'));

    await settings.setLinuxTitleBarMode(LinuxTitleBarMode.hidden);
    await tester.pumpAndSettle();
    expect(find.byType(WindowTitleBar), findsNothing);

    await settings.setLinuxTitleBarMode(LinuxTitleBarMode.system);
    await tester.pumpAndSettle();
    expect(find.byType(WindowTitleBar), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
