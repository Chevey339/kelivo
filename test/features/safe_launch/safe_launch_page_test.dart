import 'dart:async';

import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/backup/widgets/backup_progress_dialog.dart';
import 'package:Kelivo/features/backup/backup_task_runner.dart';
import '../../support/business_test_harness.dart';
import 'package:Kelivo/features/backup/widgets/backup_encryption_tile.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/features/safe_launch/safe_launch.dart';
import 'package:Kelivo/features/safe_launch/safe_launch_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/immersive_mode.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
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
  late BusinessPreferences preferences;
  @override
  final _Repository repository = _Repository();
  final deleted = <String>[];
  bool failDelete = false;
  int exports = 0;
  void Function(BuildContext)? onExport;
  @override
  Future<void> deleteConversation(String id) async {
    if (failDelete) throw StateError('test delete failed');
    deleted.add(id);
    repository.conversations.removeWhere((e) => e.id == id);
  }

  @override
  Future<void> export(BuildContext context) async {
    exports++;
    onExport?.call(context);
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
    'recovery yields the Android navigation bar to the app when the keyboard opens',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: const SystemUiOverlayStyle(
              systemNavigationBarColor: Colors.transparent,
            ),
            child: child!,
          ),
          home: SafeLaunchPage(
            access: () async => _Data(),
            onStart: (_) async {},
          ),
        ),
      );
      expect(SystemChrome.latestStyle?.systemNavigationBarColor, Colors.black);

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();
      expect(
        SystemChrome.latestStyle?.systemNavigationBarColor,
        Colors.transparent,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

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

  testWidgets('the cold recovery shell displays backup password warnings', (
    tester,
  ) async {
    final startup = SafeLaunchStartup();
    final data = _Data()
      ..onExport = (context) =>
          showAppSnackBar(context, message: l.backupManualPasswordNotSaved);
    var started = false;
    startup.admit(data, (_) async {
      started = true;
    });
    await tester.pumpWidget(SafeLaunchApp(startup: startup));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.safeLaunchExport));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 35));
    expect(find.text(l.backupManualPasswordNotSaved), findsOneWidget);
    expect(started, isFalse);
    // A successful handoff replaces the entire cold app (including its navigator).
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('New chat'))),
    );
    expect(AppSnackBarManager().activeToasts, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'a background dialog can finish without dismissing recovery or its confirmation',
    (tester) async {
      data = _Data();
      late BuildContext home;
      late BuildContext oldDialog;
      final starts = <String?>[];
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, child) => SafeLaunchHost(child: child!),
          home: Builder(
            builder: (context) {
              home = context;
              return const Scaffold(body: Text('Home'));
            },
          ),
        ),
      );
      final completed = showDialog<bool>(
        context: home,
        builder: (context) {
          oldDialog = context;
          return const AlertDialog(content: Text('Previous operation'));
        },
      );
      await tester.pumpAndSettle();
      final menu = SafeLaunchHost.show(
        home,
        access: () async => data,
        onStart: (id) async => starts.add(id),
      );
      await tester.pumpAndSettle();
      await tap(tester, l.safeLaunchDeleteChat);
      await tap(tester, 'Conversation 0');
      Navigator.of(oldDialog).pop(true);
      await tester.pumpAndSettle();
      expect(await completed, isTrue);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tap(tester, l.sideDrawerCancel);
      expect(data.deleted, isEmpty);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tap(tester, l.safeLaunchNewChat);
      await menu;
      expect(starts, [null]);
      expect(find.text('Home'), findsOneWidget);
    },
  );

  testWidgets(
    'a failed cold chat can export or retry the originally selected assistant',
    (tester) async {
      data = _Data();
      late BuildContext home;
      final starts = <String?>[];
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (_, child) => SafeLaunchHost(child: child!),
          home: Builder(
            builder: (context) {
              home = context;
              return const Scaffold();
            },
          ),
        ),
      );
      final startup = SafeLaunchStartup();
      final admitted = Completer<SafeChatStart>();
      startup.admit(data, (request) async {
        admitted.complete(request);
      });
      final starting = startup.start('assistant-b');
      final failure = expectLater(starting, throwsStateError);
      final request = await admitted.future;
      final write = Completer<void>();
      request.trackInitialization(write.future);
      await tester.pump();
      write.completeError(StateError('write failed'));
      await failure;
      final menu = SafeLaunchHost.show(
        home,
        access: () async => data,
        onStart: (id) async {
          starts.add(id);
          if (starts.length == 1) throw StateError('still full');
        },
        failedStart: request,
      );
      await tester.pumpAndSettle();
      expect(find.text(l.backupProgressFailed), findsOneWidget);
      await tap(tester, l.retry);
      expect(starts, ['assistant-b']);
      await tap(tester, l.safeLaunchExport);
      expect(data.exports, 1);
      await tap(tester, l.safeLaunchChooseAssistant);
      await tap(tester, 'Assistant B');
      await menu;
      expect(starts, ['assistant-b', 'assistant-b']);
    },
  );

  testWidgets(
    'a failed pre-home startup stays in the admitted menu and the next attempt reinitializes',
    (tester) async {
      final startup = SafeLaunchStartup();
      final db = (await tester.runAsync(createBusinessTestHarness))!;
      final data = _Data()..preferences = db.preferences;
      final attempts = <String?>[];
      startup.admit(data, (request) async {
        attempts.add(request.assistantId);
        if (attempts.length == 1) {
          throw StateError('media initialization write failed');
        }
        request.trackInitialization(Future<void>.value());
      });
      await tester.pumpWidget(SafeLaunchApp(startup: startup));
      await tester.pumpAndSettle();
      await tap(tester, l.safeLaunchChooseAssistant);
      await tap(tester, 'Assistant B');
      expect(find.text(l.backupProgressFailed), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tap(tester, l.safeLaunchExport);
      expect(data.exports, 1);
      await tap(tester, l.safeLaunchChooseAssistant);
      await tap(tester, 'Assistant B');
      expect(attempts, ['assistant-b', 'assistant-b']);
      expect(find.text(l.backupProgressFailed), findsNothing);
    },
  );

  testWidgets(
    'new chat waits for a foreground backup without closing it or starting a second export',
    (tester) async {
      final data = _Data();
      late BuildContext home;
      final task = Completer<void>();
      late BackupTaskHandle handle;
      var started = false;
      var secondExportPrepared = false;
      data.onExport = (context) => unawaited(
        exportLocalBackup(
          context,
          prepare: (_) async {
            secondExportPrepared = true;
            throw StateError('second export should stay idle');
          },
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (_, child) =>
              AppSnackBarOverlay(child: SafeLaunchHost(child: child!)),
          home: Builder(
            builder: (context) {
              home = context;
              return const Scaffold(body: Text('Home'));
            },
          ),
        ),
      );
      final running = showBackupProgressDialog<void>(
        home,
        title: 'Foreground backup',
        task: (current) async {
          handle = current;
          await task.future;
        },
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final menu = SafeLaunchHost.show(
        home,
        access: () async => data,
        onStart: (_) async {
          started = true;
        },
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text(l.safeLaunchExport));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(secondExportPrepared, isFalse);
      expect(find.text(l.localSnapshotBusyMessage), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text(l.safeLaunchNewChat));
      await tester.pump();
      expect(find.text('Foreground backup'), findsOneWidget);
      expect(started, isFalse);
      expect(handle.cancelToken.isCancelled, isFalse);
      task.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      final result = await running;
      expect(result.cancelled, isFalse);
      expect(result.error, isNull);
      await menu;
      expect(started, isTrue);
      expect(find.text('Home'), findsOneWidget);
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
        SafeLaunchShortcut.listen(null);
        channel.setMethodCallHandler(null);
        messenger.setMockMethodCallHandler(channel, null);
      });
      await SafeLaunchShortcut.install();
      expect(SafeLaunchShortcut.takePending(), isTrue);
      expect(SafeLaunchShortcut.takePending(), isFalse);
      var shown = 0;
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('show')),
        null,
      );
      SafeLaunchShortcut.listen(() => shown++);
      expect(shown, 1);
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('show')),
        null,
      );
      expect(shown, 2);
      expect(SafeLaunchShortcut.takePending(), isFalse);
    },
  );

  testWidgets('Android back follows the visible recovery menu and dialog', (
    tester,
  ) async {
    const channel = MethodChannel('app.safe_launch');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'takeInitial' ? false : null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      channel.setMethodCallHandler(null);
    });
    Future<void> back() async {
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('back')),
        null,
      );
      await tester.pumpAndSettle();
    }

    await SafeLaunchShortcut.install();
    data = _Data();
    late BuildContext home;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (_, child) => SafeLaunchHost(child: child!),
        home: Builder(
          builder: (context) {
            home = context;
            return const Scaffold(body: Text('Home'));
          },
        ),
      ),
    );
    var underlyingClosed = false;
    unawaited(
      showDialog<void>(
        context: home,
        builder: (_) => const AlertDialog(content: Text('Underlying dialog')),
      ).then((_) => underlyingClosed = true),
    );
    await tester.pumpAndSettle();
    final menu = SafeLaunchHost.show(
      home,
      access: () async => data,
      onStart: (_) async {},
    );
    await tester.pumpAndSettle();
    await tap(tester, l.safeLaunchDeleteChat);
    await tap(tester, 'Conversation 0');
    await back();
    expect(data.deleted, isEmpty);
    expect(find.text('Conversation 0'), findsOneWidget);
    await back();
    expect(find.text(l.safeLaunchNewChat), findsOneWidget);
    await back();
    expect(calls.last.method, 'background');
    expect(underlyingClosed, isFalse);
    await tap(tester, l.safeLaunchNewChat);
    await menu;
    expect(
      calls.where((c) => c.method == 'setRecoveryBack').map((c) => c.arguments),
      [true, false],
    );
    expect(underlyingClosed, isTrue);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a hidden viewer yields system bars to recovery', (tester) async {
    const channel = MethodChannel('app.system_bars');
    final messenger = tester.binding.defaultBinaryMessenger;
    final hidden = <bool>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      hidden.add(call.arguments as bool);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (_, child) => SafeLaunchHost(child: child!),
        home: const ImmersiveMode(child: Scaffold()),
      ),
    );
    await tester.pumpAndSettle();
    final menu = SafeLaunchHost.show(
      tester.element(find.byType(ImmersiveMode)),
      access: () async => _Data(),
      onStart: (_) async {},
    );
    await tester.pumpAndSettle();
    expect(hidden, [true, false]);
    await tap(tester, l.safeLaunchNewChat);
    await menu;
    expect(hidden, [true, false, true]);
  });

  testWidgets(
    'warm recovery preserves the Android home navigator Back policy',
    (tester) async {
      final policy = <bool>[];
      late BuildContext home;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          onNavigationNotification: (notification) {
            policy.add(notification.canHandlePop);
            return true;
          },
          builder: (_, child) => SafeLaunchHost(child: child!),
          home: Builder(
            builder: (context) {
              home = context;
              return const Scaffold();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(policy, contains(false));
      final menu = SafeLaunchHost.show(
        home,
        access: () async => _Data(),
        onStart: (_) async {},
      );
      await tester.pumpAndSettle();
      await tap(tester, l.safeLaunchDeleteChat);
      await tap(tester, 'Conversation 0');
      await tap(tester, l.sideDrawerCancel);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tap(tester, l.safeLaunchNewChat);
      await menu;
      expect(policy, isNot(contains(true)));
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
      final admitted = Completer<SafeChatStart>();
      startup.admit(data, (request) async {
        admitted.complete(request);
      });
      expect(await pending, same(data));
      final a = startup.start('assistant-b');
      final b = startup.start(null);
      final requestedChat = await admitted.future;
      expect(requestedChat.assistantId, 'assistant-b');
      var completed = false;
      a.then((_) => completed = true);
      await Future<void>.delayed(Duration.zero);
      expect(completed, isFalse);
      requestedChat.trackInitialization(Future<void>.value());
      await Future.wait([a, b]);
    },
  );
}
