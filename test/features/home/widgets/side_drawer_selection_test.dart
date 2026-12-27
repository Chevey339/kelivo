import 'dart:async';
import 'dart:io';

import "../../../support/business_test_harness.dart";
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/message_favorites_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/update_provider.dart';
import 'package:Kelivo/core/providers/backup_reminder_provider.dart';
import 'package:Kelivo/core/providers/tag_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/features/home/widgets/side_drawer.dart';
import 'package:Kelivo/features/home/widgets/sidebar_selection_bars.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';

class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationCachePath() async => '$path/cache';

  @override
  Future<String?> getTemporaryPath() async => '$path/tmp';
}

class _TestChatService extends ChatService {
  final List<String> timelineCalls = <String>[];
  int notifyCount = 0;
  List<Conversation>? _stubConversations;
  int? _stubRevision;
  bool? _stubInitialized;

  void poke() => notifyListeners();

  void seedConversationsForTest(List<Conversation> conversations) {
    _stubConversations = conversations;
    _stubRevision = (_stubRevision ?? super.conversationListRevision) + 1;
    notifyListeners();
  }

  void stageConversationsBeforeInitialization(
    List<Conversation> conversations,
  ) {
    _stubConversations = conversations;
    _stubRevision = (_stubRevision ?? super.conversationListRevision) + 1;
    _stubInitialized = false;
  }

  void completeInitializationForTest() {
    _stubInitialized = true;
    notifyListeners();
  }

  @override
  bool get initialized => _stubInitialized ?? super.initialized;

  @override
  int get conversationListRevision =>
      _stubRevision ?? super.conversationListRevision;

  @override
  List<Conversation> getAllConversations() {
    if (_stubConversations != null) {
      if (_stubInitialized == false) return const <Conversation>[];
      return List<Conversation>.of(_stubConversations!);
    }
    return super.getAllConversations();
  }

  @override
  void notifyListeners() {
    notifyCount++;
    super.notifyListeners();
  }

  @override
  Future<LoadedTimelinePage?> loadTimelinePage(
    String conversationId, {
    String? beforeRevisionId,
    String? afterRevisionId,
    String? aroundRevisionId,
    bool fromStart = false,
    int limit = 40,
  }) {
    timelineCalls.add(conversationId);
    return super.loadTimelinePage(
      conversationId,
      beforeRevisionId: beforeRevisionId,
      afterRevisionId: afterRevisionId,
      aroundRevisionId: aroundRevisionId,
      fromStart: fromStart,
      limit: limit,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  final services = <ChatService>[];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'kelivo_side_drawer_selection_test_',
    );
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
    SideDrawer.debugConversationListBuildCount = 0;
    SideDrawer.debugSidebarRowsComputeCount = 0;
    SideDrawer.debugRequestConversationListHostRebuild = null;
    SideDrawer.debugEnterSelectionMode = null;
    AppSnackBarManager().dismissAll();
  });

  tearDown(() async {
    AppSnackBarManager().dismissAll();
    for (final service in services) {
      await service.close();
    }
    services.clear();
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  _TestChatService createService() {
    final service = _TestChatService();
    services.add(service);
    return service;
  }

  Future<void> asDesktop(Future<void> Function() body) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      await body();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  }

  Future<void> pumpDrawer(
    WidgetTester tester,
    ChatService service, {
    Size viewport = const Size(1200, 900),
    bool desktopTopicsOnly = true,
    bool desktopAssistantsOnly = false,
    Locale locale = const Locale('en'),
    ValueNotifier<Locale>? localeListenable,
    bool showChatListDate = false,
    bool embedded = true,
    bool showBottomBar = false,
    MessageFavoritesProvider? favorites,
    FutureOr<void> Function({bool closeDrawer})? onNewConversation,
    FutureOr<void> Function(String id, {bool closeDrawer})?
    onSelectConversation,
  }) async {
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settingsPrefs = createBusinessTestPreferences();
    final assistantPrefs = createBusinessTestPreferences();
    final backupPrefs = createBusinessTestPreferences();
    final tagPrefs = createBusinessTestPreferences();
    final settings = SettingsProvider(settingsPrefs);
    Widget materialFor(Locale currentLocale) {
      return MaterialApp(
        locale: currentLocale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SideDrawer(
            userName: 'User',
            assistantName: 'Assistant',
            embedded: embedded,
            desktopTopicsOnly: desktopTopicsOnly,
            desktopAssistantsOnly: desktopAssistantsOnly,
            showBottomBar: showBottomBar,
            onSelectConversation: onSelectConversation,
            onNewConversation: onNewConversation,
          ),
        ),
      );
    }

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatService>.value(value: service),
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider(
            create: (_) => AssistantProvider(preferences: assistantPrefs),
          ),
          ChangeNotifierProvider(
            create: (_) => BackupReminderProvider(preferences: backupPrefs),
          ),
          ChangeNotifierProvider(
            create: (_) => TagProvider(preferences: tagPrefs),
          ),
          ChangeNotifierProvider(create: (_) => UpdateProvider()),
          if (favorites != null) ChangeNotifierProvider.value(value: favorites),
        ],
        child: localeListenable == null
            ? materialFor(locale)
            : ValueListenableBuilder<Locale>(
                valueListenable: localeListenable,
                builder: (_, currentLocale, __) => materialFor(currentLocale),
              ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    if (showChatListDate) {
      await tester.runAsync(() async {
        await settings.loaded;
        await settings.setShowChatListDate(true);
      });
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('mobile assistant expansion animates only the list height', (
    tester,
  ) async {
    final service = createService();
    await tester.runAsync(service.init);
    await pumpDrawer(
      tester,
      service,
      desktopTopicsOnly: false,
      viewport: const Size(360, 740),
    );
    final context = tester.element(find.byType(SideDrawer));
    final name =
        context.read<AssistantProvider>().currentAssistant?.name ?? 'Assistant';
    await tester.tap(find.text(name).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    final list = find.byKey(const ValueKey('assistants-inline'));
    final midway = tester.getRect(list);
    await tester.pumpAndSettle();
    final expanded = tester.getRect(list);
    expect(midway.width, expanded.width);
    expect(midway.left, expanded.left);
    expect(midway.height, lessThan(expanded.height));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets(
    'entering selection does not recompute sidebar rows or bump revision',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        late final String alphaId;
        await tester.runAsync(() async {
          await service.init();
          alphaId = (await service.createConversation(title: 'Alpha')).id;
          await service.createConversation(title: 'Beta');
        });
        await pumpDrawer(tester, service);
        expect(find.text('Alpha'), findsOneWidget);

        final computes = SideDrawer.debugSidebarRowsComputeCount;
        final revision = service.conversationListRevision;
        expect(SideDrawer.debugEnterSelectionMode, isNotNull);

        SideDrawer.debugEnterSelectionMode!(alphaId);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(SideDrawer.debugSidebarRowsComputeCount, computes);
        expect(service.conversationListRevision, revision);
        expect(find.byType(SidebarSelectionHeader), findsOneWidget);
      });
    },
  );

  testWidgets(
    'deleting topics that hold a starred reply says the star goes with them',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        late final String alphaId;
        late final MessageFavoritesProvider favorites;
        await tester.runAsync(() async {
          await service.init();
          alphaId = (await service.createConversation(title: 'Alpha')).id;
          await service.createConversation(title: 'Beta');
          final reply = await service.addMessage(
            conversationId: alphaId,
            role: 'assistant',
            content: 'worth keeping',
          );
          favorites = MessageFavoritesProvider(
            service.chatRepositoryOrNull!.favorites,
          );
          await favorites.add(reply.id);
          while (favorites.count == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        addTearDown(favorites.dispose);
        await pumpDrawer(tester, service, favorites: favorites);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(SideDrawer)),
        )!;

        SideDrawer.debugEnterSelectionMode!(alphaId);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text(l10n.sideDrawerSelectionSelectAll));
        await tester.pump();
        await tester.runAsync(() async {
          await tester.tap(find.text(l10n.sideDrawerSelectionDelete).first);
          // The confirmation counts saved favorites on the database worker.
          await favorites.countInConversations([alphaId]);
        });
        await tester.pumpAndSettle();
        expect(
          find.textContaining(l10n.messageFavoritesDeleteNotice(1)),
          findsOneWidget,
        );

        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.widgetWithText(
              TextButton,
              l10n.sideDrawerSelectionDelete,
            ),
          ),
        );
        await tester.pump();
        for (var i = 0; i < 40 && favorites.count > 0; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pump(const Duration(milliseconds: 400));
        AppSnackBarManager().dismissAll();
        await tester.pumpAndSettle();

        // The star left with its conversation, in the same transaction.
        expect(favorites.count, 0);
        expect(service.getConversation(alphaId), isNull);
      });
    },
  );

  Future<void> tapArchive(WidgetTester tester, _TestChatService service) async {
    final before = service.notifyCount;
    await tester.tap(find.text('Archive'));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 40 && service.notifyCount == before; i++) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
    }
    await tester.pumpAndSettle();
    AppSnackBarManager().dismissAll();
    await tester.pumpAndSettle();
    expect(service.notifyCount, before + 1);
  }

  testWidgets(
    'the chat menu archives the active chat and opens a new one',
    (tester) async {
      final service = createService();
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(title: 'Alpha');
      });
      var opened = 0;
      final desktop = defaultTargetPlatform == TargetPlatform.macOS;
      await pumpDrawer(
        tester,
        service,
        desktopTopicsOnly: desktop,
        viewport: desktop ? const Size(1200, 900) : const Size(360, 740),
        onNewConversation: ({closeDrawer = true}) {
          opened++;
        },
      );
      if (desktop) {
        await tester.tap(find.text('Alpha'), buttons: kSecondaryMouseButton);
      } else {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('haptic_feedback'),
          (_) async => null,
        );
        await tester.longPress(find.text('Alpha'));
      }
      await tester.pumpAndSettle();
      await tapArchive(tester, service);
      expect(opened, 1);
      expect(service.getArchivedConversations().single.title, 'Alpha');
      expect(find.text('Alpha'), findsNothing);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.macOS,
    }),
  );

  testWidgets(
    'multi-select archives chats once and leaves the active list intact',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        late final String alpha;
        await tester.runAsync(() async {
          await service.init();
          alpha = (await service.createConversation(title: 'Alpha')).id;
          await service.createConversation(title: 'Beta');
          await service.createConversation(title: 'Gamma');
        });
        await pumpDrawer(tester, service);
        SideDrawer.debugEnterSelectionMode!(alpha);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Beta'));
        await tester.pumpAndSettle();
        await tapArchive(tester, service);
        expect(
          service.getArchivedConversations().map((c) => c.title),
          unorderedEquals(['Alpha', 'Beta']),
        );
        expect(find.byType(SidebarSelectionHeader), findsNothing);
        expect(find.text('Alpha'), findsNothing);
        expect(find.text('Beta'), findsNothing);
        expect(find.text('Gamma'), findsOneWidget);
      });
    },
  );

  testWidgets(
    'multi-select delete removes conversations with one ChatService notify',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        late final String alphaId;
        await tester.runAsync(() async {
          await service.init();
          alphaId = (await service.createConversation(title: 'Alpha')).id;
          await service.createConversation(title: 'Beta');
          await service.createConversation(title: 'Gamma');
        });
        await pumpDrawer(tester, service);
        expect(find.text('Alpha'), findsOneWidget);
        expect(find.text('Beta'), findsOneWidget);
        expect(find.text('Gamma'), findsOneWidget);

        final l10n = AppLocalizations.of(
          tester.element(find.byType(SideDrawer)),
        )!;
        final notifyBaseline = service.notifyCount;

        SideDrawer.debugEnterSelectionMode!(alphaId);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text(l10n.sideDrawerSelectionTitle(1)), findsOneWidget);

        await tester.tap(find.text('Beta'));
        await tester.pump();
        expect(find.text(l10n.sideDrawerSelectionTitle(2)), findsOneWidget);

        await tester.tap(find.text(l10n.sideDrawerSelectionSelectAll));
        await tester.pump();
        expect(find.text(l10n.sideDrawerSelectionTitle(3)), findsOneWidget);
        expect(find.text(l10n.sideDrawerSelectionDeselectAll), findsOneWidget);

        final notifyBeforeDelete = service.notifyCount;
        expect(notifyBeforeDelete, notifyBaseline);

        // Start the asynchronous UI command outside the fake timer zone so
        // its SQLite and durable file operations can finish after confirmation.
        await tester.runAsync(
          () => tester.tap(find.text(l10n.sideDrawerSelectionDelete).first),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(l10n.sideDrawerSelectionDeleteConfirmTitle),
          findsOneWidget,
        );
        expect(find.byType(AlertDialog), findsOneWidget);

        final confirmButton = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(
            TextButton,
            l10n.sideDrawerSelectionDelete,
          ),
        );
        expect(confirmButton, findsOneWidget);
        await tester.tap(confirmButton);
        await tester.pump();
        // deleteConversations does sqlite + asset-maintenance dart:io; those
        // hops complete in the real async zone and need interleaved pumps.
        for (var i = 0; i < 40; i++) {
          if (service.notifyCount > notifyBeforeDelete) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pump(const Duration(milliseconds: 400));
        // The command's toast uses a real timer too. Finish its exit animation
        // before the next test resets the scheduler's clock.
        AppSnackBarManager().dismissAll();
        await tester.pumpAndSettle();

        expect(service.notifyCount, notifyBeforeDelete + 1);
        expect(service.getConversation(alphaId), isNull);
        expect(find.text('Alpha'), findsNothing);
        expect(find.text('Beta'), findsNothing);
        expect(find.text('Gamma'), findsNothing);
        expect(find.byType(SidebarSelectionHeader), findsNothing);
      });
    },
  );

  testWidgets(
    'external delete updates selection header count and disables empty actions',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        late final String alphaId;
        late final String betaId;
        await tester.runAsync(() async {
          await service.init();
          alphaId = (await service.createConversation(title: 'Alpha')).id;
          betaId = (await service.createConversation(title: 'Beta')).id;
        });
        await pumpDrawer(tester, service);

        final l10n = AppLocalizations.of(
          tester.element(find.byType(SideDrawer)),
        )!;

        SideDrawer.debugEnterSelectionMode!(alphaId);
        await tester.pump();
        await tester.tap(find.text('Beta'));
        await tester.pump();
        expect(find.text(l10n.sideDrawerSelectionTitle(2)), findsOneWidget);
        expect(
          tester
              .widget<SidebarSelectionActionBar>(
                find.byType(SidebarSelectionActionBar),
              )
              .selectedCount,
          2,
        );

        await tester.runAsync(() => service.deleteConversation(alphaId));
        for (var i = 0; i < 40; i++) {
          if (service.getConversation(alphaId) == null) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Alpha'), findsNothing);
        expect(find.text('Beta'), findsOneWidget);
        expect(find.text(l10n.sideDrawerSelectionTitle(1)), findsOneWidget);
        expect(find.text(l10n.sideDrawerSelectionTitle(2)), findsNothing);
        expect(
          tester
              .widget<SidebarSelectionActionBar>(
                find.byType(SidebarSelectionActionBar),
              )
              .selectedCount,
          1,
        );

        await tester.runAsync(() => service.deleteConversation(betaId));
        for (var i = 0; i < 40; i++) {
          if (service.getConversation(betaId) == null) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text(l10n.sideDrawerSelectionTitle(0)), findsOneWidget);
        expect(
          tester
              .widget<SidebarSelectionActionBar>(
                find.byType(SidebarSelectionActionBar),
              )
              .selectedCount,
          0,
        );
      });
    },
  );
}
