import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/backup/widgets/backup_encryption_tile.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/features/safe_launch/safe_launch.dart';
import 'package:Kelivo/features/safe_launch/safe_launch_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _PasswordSettings extends Fake implements SettingsProvider {
  @override
  bool get hasBackupPasswordVerifier => true;
  @override
  Future<String?> resolveBackupEncryptionPassword(
    Future<String?> Function() prompt,
  ) => prompt();
}

class _Repository extends Fake implements ChatDatabaseRepository {
  final offsets = <int>[];
  final conversations = [
    for (var i = 0; i < 42; i++)
      (id: 'c$i', title: 'Conversation $i', updatedAt: DateTime(2026, 12, 3)),
  ];

  @override
  Future<List<SafeLaunchEntry>> safeLaunchEntries({
    required bool assistants,
    required int offset,
    required int limit,
  }) async {
    offsets.add(offset);
    return assistants
        ? [(id: 'assistant-b', title: 'Assistant B', updatedAt: null)]
        : conversations.skip(offset).take(limit).toList();
  }
}

class _Data extends Fake implements SafeLaunchData {
  @override
  final _Repository repository = _Repository();
  final deleted = <String>[];
  bool failDelete = false;
  int exports = 0;
  @override
  Future<void> deleteConversation(String id) async {
    if (failDelete) throw StateError('test delete failed');
    deleted.add(id);
    repository.conversations.removeWhere((e) => e.id == id);
  }

  @override
  Future<void> export(BuildContext context) async {
    exports++;
  }
}

void main() {
  final l = lookupAppLocalizations(const Locale('en'));
  late _Data data;
  late List<String?> starts;
  late int opened;
  Future<void> show(WidgetTester tester) async {
    data = _Data();
    starts = [];
    opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SafeLaunchPage(
          access: () async {
            opened++;
            return data;
          },
          onStart: (id) async {
            starts.add(id);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'opens with zero data reads and starts only the requested assistant',
    (tester) async {
      await show(tester);
      expect(opened, 0);
      expect(starts, isEmpty);
      await tap(tester, l.safeLaunchNewChat);
      expect(starts, [null]);
      expect(opened, 0);
      await tap(tester, l.safeLaunchChooseAssistant);
      expect(data.repository.offsets, [0]);
      await tap(tester, 'Assistant B');
      expect(starts, [null, 'assistant-b']);
      expect(data.exports, 0);
    },
  );

  testWidgets(
    'chat and backup actions remain reachable with large text on a short screen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 420);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await show(tester);
      expect(opened, 0);
      await tester.ensureVisible(find.text(l.safeLaunchNewChat));
      await tester.pump();
      await tap(tester, l.safeLaunchNewChat);
      await tester.ensureVisible(find.text(l.safeLaunchExport));
      await tester.pump();
      await tap(tester, l.safeLaunchExport);
      expect(starts, [null]);
      expect(data.exports, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('paginates titles and requires confirmation before deleting', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, l.safeLaunchDeleteChat);
    await tap(tester, 'Conversation 0');
    await tap(tester, l.sideDrawerCancel);
    expect(data.deleted, isEmpty);
    await tap(tester, 'Conversation 0');
    await tap(tester, l.sideDrawerMenuDelete);
    expect(data.deleted, ['c0']);
    expect(find.text('Conversation 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(l.safeLaunchMore), 500);
    await tap(tester, l.safeLaunchMore);
    expect(data.repository.offsets, [0, 39]);
    await tester.scrollUntilVisible(find.text('Conversation 41'), 500);
    expect(find.text('Conversation 41'), findsOneWidget);
    expect(starts, isEmpty);
  });

  testWidgets(
    'retry after a failed deletion requests confirmation for the same chat',
    (tester) async {
      await show(tester);
      data.repository.conversations.removeRange(
        2,
        data.repository.conversations.length,
      );
      data.failDelete = true;
      await tap(tester, l.safeLaunchDeleteChat);
      await tap(tester, 'Conversation 1');
      await tap(tester, l.sideDrawerMenuDelete);
      expect(data.deleted, isEmpty);
      expect(find.text(l.backupProgressFailed), findsOneWidget);
      data.failDelete = false;
      await tap(tester, l.retry);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tap(tester, l.sideDrawerMenuDelete);
      expect(data.deleted, ['c1']);
    },
  );

  testWidgets(
    'back from assistant picker returns to recovery and export stays there',
    (tester) async {
      await show(tester);
      await tap(tester, l.safeLaunchChooseAssistant);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text(l.safeLaunchTitle), findsOneWidget);
      await tap(tester, l.safeLaunchExport);
      expect(data.exports, 1);
      expect(starts, isEmpty);
      expect(find.text(l.safeLaunchTitle), findsOneWidget);
    },
  );

  testWidgets(
    'encrypted export password dialog works without the main settings tree',
    (tester) async {
      String? password = 'waiting';
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  password = await backupPasswordForExport(
                    context,
                    settings: _PasswordSettings(),
                  );
                },
                child: Text(l.safeLaunchExport),
              ),
            ),
          ),
        ),
      );
      await tap(tester, l.safeLaunchExport);
      await tap(tester, l.backupRememberPasswordOnDevice);
      await tap(tester, l.backupPageCancel);
      expect(password, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'shortcut handshake buffers one cold launch and delivers warm taps',
    () async {
      const channel = MethodChannel('app.safe_launch');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'takeInitial');
        return true;
      });
      addTearDown(() {
        IosSafeLaunchShortcut.listen(null);
        channel.setMethodCallHandler(null);
        messenger.setMockMethodCallHandler(channel, null);
      });
      await IosSafeLaunchShortcut.install();
      expect(IosSafeLaunchShortcut.takePending(), isTrue);
      expect(IosSafeLaunchShortcut.takePending(), isFalse);
      var shown = 0;
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('show')),
        null,
      );
      IosSafeLaunchShortcut.listen(() => shown++);
      expect(shown, 1);
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('show')),
        null,
      );
      expect(shown, 2);
      expect(IosSafeLaunchShortcut.takePending(), isFalse);
    },
  );

  test(
    'database access does not enter chat and only one selection wins',
    () async {
      final startup = SafeLaunchStartup();
      final data = _Data();
      var requested = false;
      startup.requested.then((_) => requested = true);
      await Future<void>.delayed(Duration.zero);
      expect(requested, isFalse);
      final pending = startup.access();
      await startup.requested;
      expect(startup.enter.isCompleted, isFalse);
      startup.ready.complete(data);
      expect(await pending, same(data));
      final a = startup.start('assistant-b');
      final b = startup.start(null);
      expect((await startup.enter.future).assistantId, 'assistant-b');
      startup.opened.complete();
      await Future.wait([a, b]);
    },
  );
}
