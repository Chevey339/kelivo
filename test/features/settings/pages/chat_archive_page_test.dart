import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/storage/attachment_file_lock.dart';
import 'package:Kelivo/desktop/widgets/desktop_select_dropdown.dart';
import 'package:Kelivo/features/settings/pages/chat_archive_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/recovery_snapshot_fixture.dart';

void main() {
  setUpRecoverySnapshotPaths();

  Future<ChatService> open(WidgetTester tester, {bool desktop = false}) async {
    SharedPreferences.setMockInitialValues({});
    final chat = ChatService();
    addTearDown(chat.close);
    await tester.runAsync(() async {
      await chat.init();
      final a = await chat.createConversation(title: 'Alpha');
      final b = await chat.createConversation(title: 'Beta');
      await chat.archiveConversations([a.id, b.id]);
    });
    tester.view.physicalSize = desktop
        ? const Size(1100, 800)
        : const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: chat,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, child) => AppSnackBarOverlay(child: child!),
          home: Scaffold(body: ChatArchivePage(embedded: desktop)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return chat;
  }

  Future<void> tapAndWait(
    WidgetTester tester,
    ChatService chat,
    Finder target,
  ) async {
    // The dialog returns on Flutter's test clock. SQLite completes on a
    // worker, so allow both clocks to advance until the list is published.
    final revision = chat.conversationListRevision;
    await tester.runAsync(() => tester.tap(target));
    for (var i = 0; i < 80 && chat.conversationListRevision == revision; i++) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    expect(chat.conversationListRevision, greaterThan(revision));
    await tester.pumpAndSettle();
  }

  testWidgets('narrow archive filters titles and restores the selected chat', (
    tester,
  ) async {
    final chat = await open(tester);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Keep forever'),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.byType(TextField)).dy -
          tester.getBottomLeft(find.byType(AppBar)).dy,
      lessThan(24),
    );
    expect(find.text('Beta'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ALp');
    await tester.pumpAndSettle();
    expect(find.text('Beta'), findsNothing);
    await tapAndWait(tester, chat, find.byTooltip('Restore'));
    expect(chat.getAllConversations().single.title, 'Alpha');
    expect(find.text('Alpha'), findsNothing);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Beta'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('archive results scroll above the landscape keyboard', (
    tester,
  ) async {
    await open(tester);
    tester.view.physicalSize = const Size(640, 320);
    tester.view.viewInsets = const FakeViewPadding(bottom: 180);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Alp');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Restore').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('enabling a finite retention requires confirmation', (
    tester,
  ) async {
    final chat = await open(tester);
    await tester.tap(find.text('Keep forever'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(chat.archiveRetentionDays, 0);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(chat.archiveRetentionDays, 30);
    expect(find.textContaining('Deletes '), findsNWidgets(2));
    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep forever'));
    await tester.pumpAndSettle();
    expect(chat.archiveRetentionDays, 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('desktop retention menu opens below the header selector', (
    tester,
  ) async {
    final chat = await open(tester, desktop: true);
    final selector = find.byType(DesktopSelectDropdown<int>);
    final button = tester.getRect(selector);
    expect(
      button.center.dy,
      closeTo(tester.getCenter(find.text('Archived chats')).dy, 1),
    );
    await tester.tap(selector);
    await tester.pumpAndSettle();
    final menu = tester.getRect(find.byType(SingleChildScrollView));
    expect(menu.right, closeTo(button.right, 2));
    expect(menu.top - button.bottom, inInclusiveRange(0, 16));
    await tester.tap(find.text('7 days'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(chat.archiveRetentionDays, 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets(
    'desktop confirms permanent deletion and leaves other archived chats alone',
    (tester) async {
      final chat = await open(tester, desktop: true);
      expect(find.byType(AppBar), findsNothing);
      await tester.runAsync(
        () => tester.tap(find.byTooltip('Delete permanently').first),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(chat.getArchivedConversations(), hasLength(2));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(chat.getArchivedConversations(), hasLength(2));
      await tester.runAsync(
        () => tester.tap(find.byTooltip('Delete permanently').first),
      );
      await tester.pumpAndSettle();
      await tapAndWait(
        tester,
        chat,
        find.widgetWithText(TextButton, 'Delete permanently'),
      );
      expect(chat.getArchivedConversations(), hasLength(1));
      expect(chat.getAllConversations(), isEmpty);
      // Let the post-delete file maintenance finish before leaving the widget clock.
      var idle = false;
      final drained = AttachmentFileLock.synchronized(() async {
        idle = true;
      });
      for (var i = 0; i < 80 && !idle; i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      expect(idle, isTrue);
      await drained;
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );
}
