import 'dart:async';
import 'dart:io';

import "../../../support/business_test_harness.dart";
import "../../../support/home_page_test_app.dart";
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/user_provider.dart';
import 'package:Kelivo/core/providers/message_favorites_provider.dart';
import 'package:Kelivo/features/favorites/pages/message_favorites_page.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/update_provider.dart';
import 'package:Kelivo/core/providers/backup_reminder_provider.dart';
import 'package:Kelivo/core/providers/tag_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/haptics.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/sidebar_layout.dart';
import 'package:Kelivo/features/chat/widgets/chat_message_widget.dart';
import 'package:Kelivo/features/home/widgets/side_drawer.dart';
import 'package:Kelivo/features/home/widgets/mobile_sidebar_entries.dart';
import 'package:Kelivo/features/home/widgets/mobile_sidebar_profile_sheet.dart';
import 'package:Kelivo/features/home/widgets/sidebar_user_bar.dart';
import 'package:Kelivo/features/search/controllers/conversation_search_controller.dart';
import 'package:Kelivo/features/search/pages/conversation_search_page.dart';
import 'package:Kelivo/features/search/widgets/conversation_search_list.dart';
import 'package:Kelivo/features/home/widgets/conversation_title_builder.dart';
import 'package:Kelivo/features/home/pages/home_mobile_layout.dart';
import 'package:Kelivo/shared/animations/status_animation.dart';
import 'package:Kelivo/shared/animations/widgets.dart';
import 'package:Kelivo/shared/widgets/action_sheet.dart';
import 'package:Kelivo/shared/widgets/interactive_drawer.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:Kelivo/shared/widgets/visible_route_theme.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  Future<void> timelineLoad = Future.value();
  int notifyCount = 0;
  List<Conversation>? _stubConversations;
  int? _stubRevision;
  bool? _stubInitialized;

  void poke() => notifyListeners();

  /// Seeds thousands of conversations without per-item persistence I/O.
  void seedConversationsForTest(List<Conversation> conversations) {
    _stubConversations = conversations;
    _stubRevision = (_stubRevision ?? super.conversationListRevision) + 1;
    notifyListeners();
  }

  /// Reproduces startup ordering: summaries and their revision are published
  /// before the service flips its public initialized flag.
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
    final load = super.loadTimelinePage(
      conversationId,
      beforeRevisionId: beforeRevisionId,
      afterRevisionId: afterRevisionId,
      aroundRevisionId: aroundRevisionId,
      fromStart: fromStart,
      limit: limit,
    );
    timelineLoad = load;
    return load;
  }
}

class _CopyChatService extends _TestChatService {
  final requests = <String, Completer<Conversation?>>{};

  @override
  Future<Conversation?> duplicateConversation(String id) {
    final request = Completer<Conversation?>();
    requests[id] = request;
    return request.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  final services = <ChatService>[];

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'kelivo_side_drawer_list_test_',
    );
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
    SideDrawer.debugConversationListBuildCount = 0;
    SideDrawer.debugSidebarRowsComputeCount = 0;
    SideDrawer.debugRequestConversationListHostRebuild = null;
  });

  tearDown(() async {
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

  // The drawer only enables topics-only mode and hover prefetch on desktop;
  // the platform override must be reset inside the test body because the
  // binding verifies foundation debug variables before package:test tearDowns.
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
    bool desktopTopicsOnly = true,
    bool desktopAssistantsOnly = false,
    bool useDesktopTabs = false,
    Locale locale = const Locale('en'),
    ValueNotifier<Locale>? localeListenable,
    ValueNotifier<Set<String>>? loadingConversationIds,
    bool showChatListDate = false,
    AssistantProvider? assistantProvider,
    TagProvider? tagProvider,
    InteractiveDrawerController? mobileDrawer,
    SettingsProvider? settingsProvider,
    MessageFavoritesProvider? favorites,
    FutureOr<void> Function(String id, {bool closeDrawer})?
    onSelectConversation,
    Future<void> Function(String, String, String?)? onOpenSearchResult,
  }) async {
    tester.view.physicalSize = mobileDrawer == null
        ? const Size(1200, 900)
        : const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settingsPrefs = createBusinessTestPreferences();
    final assistantPrefs = createBusinessTestPreferences();
    final backupPrefs = createBusinessTestPreferences();
    final tagPrefs = createBusinessTestPreferences();
    final settings = settingsProvider ?? SettingsProvider(settingsPrefs);
    final scaffoldKey = GlobalKey<ScaffoldState>();
    final closeTick = ValueNotifier(0);
    addTearDown(closeTick.dispose);
    Widget materialFor(Locale currentLocale, Set<String> loadingIds) {
      return MaterialApp(
        locale: currentLocale,
        builder: (_, child) => AppSnackBarOverlay(child: child!),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: mobileDrawer != null
            ? VisibleRouteTheme(
                child: HomeMobileScaffold(
                  scaffoldKey: scaffoldKey,
                  drawerController: mobileDrawer,
                  assistantPickerCloseTick: closeTick,
                  loadingConversationIds: loadingIds,
                  conversationId: service.currentConversationId,
                  providerName: null,
                  modelDisplay: null,
                  onToggleDrawer: mobileDrawer.toggle,
                  onDismissKeyboard: () {},
                  onSelectConversation: (id) => onSelectConversation?.call(id),
                  onNewConversation: () {},
                  onOpenMiniMap: () {},
                  onCreateNewConversation: () async {},
                  onToggleTemporaryConversation: () async {},
                  onSelectModel: () {},
                  canToggleTemporaryConversation: false,
                  temporaryConversationEnabled: false,
                  onOpenSearchResult: onOpenSearchResult ?? (_, _, _) async {},
                  body: const SizedBox.expand(),
                ),
              )
            : Scaffold(
                body: SideDrawer(
                  userName: 'User',
                  assistantName: 'Assistant',
                  embedded: true,
                  desktopTopicsOnly: desktopTopicsOnly,
                  desktopAssistantsOnly: desktopAssistantsOnly,
                  useDesktopTabs: useDesktopTabs,
                  loadingConversationIds: loadingIds,
                  showBottomBar: false,
                  onSelectConversation: onSelectConversation,
                  onOpenSearchResult: onOpenSearchResult,
                ),
              ),
      );
    }

    Widget withLoadingIds(Locale currentLocale) {
      return loadingConversationIds == null
          ? materialFor(currentLocale, const {})
          : ValueListenableBuilder<Set<String>>(
              valueListenable: loadingConversationIds,
              builder: (_, ids, __) => materialFor(currentLocale, ids),
            );
    }

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          if (mobileDrawer != null)
            ChangeNotifierProvider(
              create: (_) =>
                  UserProvider(preferences: createBusinessTestPreferences()),
            ),
          ChangeNotifierProvider<ChatService>.value(value: service),
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          if (assistantProvider != null)
            ChangeNotifierProvider<AssistantProvider>.value(
              value: assistantProvider,
            )
          else
            ChangeNotifierProvider(
              create: (_) => AssistantProvider(preferences: assistantPrefs),
            ),
          ChangeNotifierProvider(
            create: (_) => BackupReminderProvider(preferences: backupPrefs),
          ),
          if (tagProvider != null)
            ChangeNotifierProvider<TagProvider>.value(value: tagProvider)
          else
            ChangeNotifierProvider(
              create: (_) => TagProvider(preferences: tagPrefs),
            ),
          ChangeNotifierProvider(create: (_) => UpdateProvider()),
          if (favorites != null) ChangeNotifierProvider.value(value: favorites),
          ChangeNotifierProvider(
            create: (context) => ConversationSearchController(
              chatService: context.read<ChatService>(),
              assistantProvider: context.read<AssistantProvider>(),
              businessPreferences: createBusinessTestPreferences(),
            ),
          ),
        ],
        child: localeListenable == null
            ? withLoadingIds(locale)
            : ValueListenableBuilder<Locale>(
                valueListenable: localeListenable,
                builder: (_, currentLocale, __) =>
                    withLoadingIds(currentLocale),
              ),
      ),
    );
    // Let providers finish their async loads, then settle animations.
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

  Future<void> openChatMenu(
    WidgetTester tester,
    _TestChatService service,
    String title,
  ) async {
    final tile = find.descendant(
      of: find.byType(SideDrawer.debugChatTileType),
      matching: find.text(title),
    );
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      await tester.tap(tile, buttons: kSecondaryMouseButton);
    } else {
      await tester.longPress(tile);
    }
    // Closing the service would wait forever for a read left unfinished.
    await finishHomeIo(tester, service.timelineLoad);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'copy menu shows the result when duplication finishes',
    (tester) async {
      final service = _CopyChatService();
      services.add(service);
      await tester.runAsync(service.init);
      final source = Conversation(title: 'Original topic');
      service.seedConversationsForTest([source]);
      await pumpDrawer(tester, service);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SideDrawer)),
      )!;

      Future<void> checkCopy(
        void Function(Completer<Conversation?>) finish,
        String expected, {
        bool removeDrawer = false,
      }) async {
        final tile = find.text(source.title);
        await openChatMenu(tester, service, source.title);
        await tester.tap(find.text(l10n.sideDrawerMenuCopy));
        await tester.pumpAndSettle();
        expect(find.text(l10n.sideDrawerCopySucceeded), findsNothing);
        expect(find.text(l10n.sideDrawerCopyFailed), findsNothing);

        if (removeDrawer) {
          Navigator.of(tester.element(tile)).pushReplacement<void, void>(
            MaterialPageRoute(builder: (_) => const Scaffold()),
          );
          await tester.pumpAndSettle();
          expect(find.byType(SideDrawer), findsNothing);
        }
        finish(service.requests.remove(source.id)!);
        await tester.pumpAndSettle();
        expect(find.text(expected), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
      }

      await checkCopy(
        (request) => request.complete(Conversation(title: 'Copied topic')),
        l10n.sideDrawerCopySucceeded,
      );
      await checkCopy(
        (request) => request.complete(null),
        l10n.sideDrawerCopyFailed,
      );
      await checkCopy(
        (request) => request.completeError(StateError('copy failed')),
        l10n.sideDrawerCopyFailed,
        removeDrawer: true,
      );
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );

  testWidgets(
    'moving or deleting the open topic from its menu selects the next one',
    (tester) async {
      final service = createService();
      late AssistantProvider assistants;
      late String first;
      late String second;
      late Conversation moved;
      late Conversation deleted;
      late Conversation kept;
      await tester.runAsync(() async {
        await service.init();
        assistants = AssistantProvider(
          preferences: createBusinessTestPreferences(),
        );
        await assistants.loaded;
        first = await assistants.addAssistant(name: 'First');
        second = await assistants.addAssistant(name: 'Second');
        await assistants.setCurrentAssistant(first);
        kept = await service.createConversation(
          title: 'Kept topic',
          assistantId: first,
        );
        deleted = await service.createConversation(
          title: 'Deleted topic',
          assistantId: first,
        );
        moved = await service.createConversation(
          title: 'Moved topic',
          assistantId: first,
        );
      });
      addTearDown(assistants.dispose);
      final selected = <(String, bool)>[];
      await pumpDrawer(
        tester,
        service,
        assistantProvider: assistants,
        onSelectConversation: (id, {closeDrawer = true}) {
          selected.add((id, closeDrawer));
          service.setCurrentConversation(id);
        },
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SideDrawer)),
      )!;

      service.setCurrentConversation(moved.id);
      await tester.pump();
      await openChatMenu(tester, service, 'Moved topic');
      await tester.runAsync(
        () => tester.tap(find.text(l10n.sideDrawerMenuMoveTo)),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() => tester.tap(find.text('Second').last));
      await tester.pump();
      await pumpHomeUntil(tester, () => selected.isNotEmpty);
      expect(service.getConversation(moved.id)!.assistantId, second);
      expect(selected, [(deleted.id, true)]);
      expect(find.text('Moved topic'), findsNothing);

      await openChatMenu(tester, service, 'Deleted topic');
      await tester.runAsync(
        () => tester.tap(find.text(l10n.sideDrawerMenuDelete)),
      );
      await pumpHomeUntil(
        tester,
        () => find.byType(AlertDialog).evaluate().isNotEmpty,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(TextButton, l10n.sideDrawerMenuDelete),
        ),
      );
      await tester.pump();
      await pumpHomeUntil(
        tester,
        () => service.getConversation(deleted.id) == null,
      );
      await tester.pump(const Duration(milliseconds: 400));
      AppSnackBarManager().dismissAll();
      await tester.pumpAndSettle();
      expect(service.getConversation(kept.id), isNotNull);
      expect(find.text('Deleted topic'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );

  testWidgets(
    'long press previews the topic and tapping the preview opens it',
    (tester) async {
      final service = createService();
      late Conversation topic;
      late String messageId;
      await tester.runAsync(() async {
        await service.init();
        topic = await service.createConversation(title: 'Previewed topic');
        messageId = (await service.addMessage(
          conversationId: topic.id,
          role: 'user',
          content: 'What is in here?',
        )).id;
      });
      final drawer = InteractiveDrawerController();
      addTearDown(drawer.dispose);
      String? opened;
      await pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        onSelectConversation: (id, {closeDrawer = true}) => opened = id,
      );
      await drawer.open();
      await tester.pumpAndSettle();
      final message = find.byKey(
        ValueKey('user-message-text-bubble:$messageId'),
      );
      // Loading the settings turned haptics back on; tests have no plugin.
      Haptics.setEnabled(false);
      addTearDown(() => Haptics.setEnabled(true));
      expect(message, findsNothing);

      await tester.longPress(
        find.descendant(
          of: find.byType(SideDrawer.debugChatTileType),
          matching: find.text('Previewed topic'),
        ),
      );
      await pumpHomeUntil(tester, () => message.evaluate().isNotEmpty);
      expect(opened, isNull);
      await tester.tapAt(tester.getCenter(message));
      await tester.pumpAndSettle();
      expect(opened, topic.id);
      expect(message, findsNothing);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'long press shows only the menu when the preview is off',
    (tester) async {
      final service = createService();
      late SettingsProvider settings;
      await tester.runAsync(() async {
        await service.init();
        final topic = await service.createConversation(title: 'Plain topic');
        await service.addMessage(
          conversationId: topic.id,
          role: 'user',
          content: 'What is in here?',
        );
        settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        await settings.setPreviewTopicOnLongPress(false);
      });
      addTearDown(settings.dispose);
      final drawer = InteractiveDrawerController();
      addTearDown(drawer.dispose);
      await pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        settingsProvider: settings,
      );
      await drawer.open();
      await tester.pumpAndSettle();
      Haptics.setEnabled(false);
      addTearDown(() => Haptics.setEnabled(true));

      await openChatMenu(tester, service, 'Plain topic');
      expect(find.byType(ActionSheetBody), findsOneWidget);
      expect(find.byType(ChatMessageWidget), findsNothing);
      expect(service.timelineCalls, isEmpty);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  Finder assistantLoadingDots(String name) => find.descendant(
    of: find.ancestor(of: find.text(name), matching: find.byType(IosCardPress)),
    matching: find.byType(StatusAnimation),
  );

  for (final useTabs in [false, true]) {
    testWidgets(
      'desktop assistant indicators aggregate generation (tabs: $useTabs)',
      (tester) async {
        await asDesktop(() async {
          final service = createService();
          late AssistantProvider assistants;
          final loading = ValueNotifier(<String>{});
          addTearDown(loading.dispose);
          late String first;
          late String second;
          late Conversation firstTopic;
          late Conversation anotherFirstTopic;
          late Conversation secondTopic;
          await tester.runAsync(() async {
            await service.init();
            assistants = AssistantProvider(
              preferences: createBusinessTestPreferences(),
            );
            await assistants.loaded;
            first = await assistants.addAssistant(name: 'First');
            second = await assistants.addAssistant(name: 'Second');
            await assistants.setCurrentAssistant(first);
            firstTopic = await service.createConversation(assistantId: first);
            anotherFirstTopic = await service.createConversation(
              assistantId: first,
            );
            secondTopic = await service.createConversation(assistantId: second);
          });
          addTearDown(assistants.dispose);
          await pumpDrawer(
            tester,
            service,
            assistantProvider: assistants,
            loadingConversationIds: loading,
            desktopTopicsOnly: false,
            desktopAssistantsOnly: !useTabs,
            useDesktopTabs: useTabs,
          );
          expect(assistantLoadingDots('First'), findsNothing);
          expect(assistantLoadingDots('Second'), findsNothing);

          loading.value = {firstTopic.id, anotherFirstTopic.id, secondTopic.id};
          await tester.pump();
          expect(assistantLoadingDots('First'), findsOneWidget);
          expect(assistantLoadingDots('Second'), findsOneWidget);
          final rowComputes = SideDrawer.debugSidebarRowsComputeCount;
          final listBuilds = SideDrawer.debugConversationListBuildCount;
          service.poke();
          await tester.pump(const Duration(milliseconds: 100));
          expect(SideDrawer.debugSidebarRowsComputeCount, rowComputes);
          expect(SideDrawer.debugConversationListBuildCount, listBuilds);

          // Completing one conversation must leave the other one's assistant
          // indicator alive, including after switching the selected assistant.
          loading.value = {anotherFirstTopic.id, secondTopic.id};
          await tester.runAsync(() => assistants.setCurrentAssistant(second));
          await tester.pump();
          expect(assistantLoadingDots('First'), findsOneWidget);
          expect(assistantLoadingDots('Second'), findsOneWidget);

          loading.value = {secondTopic.id};
          await tester.pump();
          expect(assistantLoadingDots('First'), findsNothing);
          expect(assistantLoadingDots('Second'), findsOneWidget);

          // A stale ID must not light up the selected assistant.
          loading.value = {'missing-conversation'};
          await tester.pump();
          expect(assistantLoadingDots('First'), findsNothing);
          expect(assistantLoadingDots('Second'), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        });
      },
    );
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('mobile assistant indicators update on $platform', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        final service = createService();
        late AssistantProvider assistants;
        final loading = ValueNotifier(<String>{});
        addTearDown(loading.dispose);
        late String first;
        late String second;
        late Conversation firstTopic;
        late Conversation secondTopic;
        await tester.runAsync(() async {
          await service.init();
          assistants = AssistantProvider(
            preferences: createBusinessTestPreferences(),
          );
          await assistants.loaded;
          first = await assistants.addAssistant(name: 'First');
          second = await assistants.addAssistant(name: 'Second');
          await assistants.setCurrentAssistant(first);
          firstTopic = await service.createConversation(assistantId: first);
          secondTopic = await service.createConversation(assistantId: second);
        });
        addTearDown(assistants.dispose);
        final drawer = InteractiveDrawerController();
        addTearDown(drawer.dispose);
        await pumpDrawer(
          tester,
          service,
          assistantProvider: assistants,
          loadingConversationIds: loading,
          mobileDrawer: drawer,
        );
        await drawer.open();
        await tester.pumpAndSettle();
        expect(assistantLoadingDots('First'), findsNothing);
        loading.value = {firstTopic.id, secondTopic.id};
        await tester.pump();
        expect(assistantLoadingDots('First'), findsOneWidget);

        await tester.tap(find.text('First'));
        await tester.pumpAndSettle();
        // Current-assistant header and its expanded list row both show a dot.
        expect(assistantLoadingDots('First'), findsNWidgets(2));
        expect(assistantLoadingDots('Second'), findsOneWidget);
        await tester.runAsync(() => assistants.setCurrentAssistant(second));
        await tester.pumpAndSettle();
        expect(assistantLoadingDots('First'), findsOneWidget);
        expect(assistantLoadingDots('Second'), findsNWidgets(2));

        loading.value = {firstTopic.id};
        await tester.pump();
        expect(assistantLoadingDots('First'), findsOneWidget);
        expect(assistantLoadingDots('Second'), findsNothing);
        loading.value = {};
        await tester.pump();
        expect(assistantLoadingDots('First'), findsNothing);
        expect(assistantLoadingDots('Second'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  for (final below in [false, true]) {
    testWidgets(
      'folding assistant tags keeps their place and short lists fit ${below ? 'from below' : 'from above'}',
      (tester) async {
        final service = createService();
        late SettingsProvider settings;
        late AssistantProvider assistants;
        late TagProvider tags;
        final ids = <String>[];
        await tester.runAsync(() async {
          await service.init();
          settings = SettingsProvider(createBusinessTestPreferences());
          assistants = AssistantProvider(
            preferences: createBusinessTestPreferences(),
          );
          await settings.loaded;
          await assistants.loaded;
          await settings.setMobileSidebarLayout(
            (below ? SidebarPreset.assistantAtBottom : SidebarPreset.current)
                .layout
                .withStyle(SidebarStyle.icons),
          );
          for (var i = 0; i < 10; i++) {
            ids.add(await assistants.addAssistant(name: 'Assistant $i'));
          }
          await assistants.setCurrentAssistant(ids.first);
          tags = TagProvider(preferences: assistants.preferences);
          final tagsLoaded = Completer<void>();
          tags.addListener(tagsLoaded.complete);
          await tagsLoaded.future;
          tags.removeListener(tagsLoaded.complete);
          final three = await tags.createTag('Three');
          final two = await tags.createTag('Two');
          for (var i = 5; i < 10; i++) {
            await tags.assignAssistantToTag(ids[i], i < 8 ? three : two);
          }
        });
        addTearDown(settings.dispose);
        addTearDown(assistants.dispose);
        addTearDown(tags.dispose);
        service.seedConversationsForTest([
          for (var i = 0; i < 16; i++)
            Conversation(
              title: 'Topic $i',
              assistantId: ids.first,
              updatedAt: DateTime(2026, 1, 1).subtract(Duration(minutes: i)),
            ),
        ]);
        final drawer = InteractiveDrawerController();
        addTearDown(drawer.dispose);
        await pumpDrawer(
          tester,
          service,
          mobileDrawer: drawer,
          settingsProvider: settings,
          assistantProvider: assistants,
          tagProvider: tags,
        );
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(1206, 2622);
        tester.view.padding = const FakeViewPadding(top: 186, bottom: 102);
        addTearDown(tester.view.resetPadding);
        await drawer.open();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Assistant 0'));
        await tester.pumpAndSettle();
        final inline = find.byKey(const ValueKey('assistants-inline'));
        final position = Scrollable.of(tester.element(inline)).position;
        for (final (label, member) in [
          ('Three', 'Assistant 5'),
          ('Two', 'Assistant 8'),
        ]) {
          final header = find.text(label);
          await Scrollable.ensureVisible(
            tester.element(header),
            alignment: below ? 1 : .35,
          );
          await tester.pumpAndSettle();
          final before = tester.getCenter(header).dy;
          await tester.tap(header);
          await tester.pump();
          for (var frame = 0; frame < 4; frame++) {
            await tester.pump(const Duration(milliseconds: 65));
            expect(tester.getCenter(header).dy, closeTo(before, 1));
          }
          await tester.pumpAndSettle();
          expect(find.text(member), findsNothing);
          expect(tester.getCenter(header).dy, closeTo(before, 1));
          await tester.tap(header);
          await tester.pumpAndSettle();
          expect(find.text(member, skipOffstage: false), findsOneWidget);
        }
        service.seedConversationsForTest([
          Conversation(title: 'Only topic', assistantId: ids.first),
        ]);
        await tester.pumpAndSettle();
        final three = find.text('Three');
        await Scrollable.ensureVisible(tester.element(three));
        await tester.tap(three);
        await tester.pumpAndSettle();
        expect(find.text('Only topic').hitTestable(), findsOneWidget);
        expect(position.maxScrollExtent, closeTo(0, 1));
        if (below) {
          final last = find
              .descendant(of: inline, matching: find.byType(IosCardPress))
              .hitTestable()
              .last;
          final selector = find
              .ancestor(
                of: find.text('Assistant 0').hitTestable().last,
                matching: find.byType(IosCardPress),
              )
              .first;
          expect(
            tester.getRect(selector).top - tester.getRect(last).bottom,
            inInclusiveRange(0, 20),
          );
        }
        expect(tester.takeException(), isNull);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
    );

    testWidgets(
      'short assistant list ${below ? 'below' : 'above'} topics keeps the '
      'topic order and restores the history scroll position',
      (tester) async {
        final service = createService();
        late SettingsProvider settings;
        late AssistantProvider assistants;
        final drawer = InteractiveDrawerController();
        addTearDown(drawer.dispose);
        await tester.runAsync(() async {
          await service.init();
          settings = SettingsProvider(createBusinessTestPreferences());
          assistants = AssistantProvider(
            preferences: createBusinessTestPreferences(),
          );
          await settings.loaded;
          await assistants.loaded;
          await settings.setMobileSidebarLayout(
            below
                ? SidebarPreset.assistantAtBottom.layout.moveBlock(
                    SidebarBlock.search,
                    2,
                  )
                : SidebarPreset.allAtTop.layout,
          );
          final first = await assistants.addAssistant(name: 'Current');
          await assistants.addAssistant(name: 'Other');
          await assistants.setCurrentAssistant(first);
        });
        addTearDown(settings.dispose);
        addTearDown(assistants.dispose);
        service.seedConversationsForTest([
          for (var i = 0; i < 150; i++)
            Conversation(
              title: 'Topic $i',
              assistantId: assistants.currentAssistantId,
              updatedAt: DateTime(2026, 1, 1).subtract(Duration(minutes: i)),
            ),
          for (var i = 0; i < 150; i++)
            Conversation(
              title: 'Other history $i',
              assistantId: assistants.assistants
                  .firstWhere((a) => a.name == 'Other')
                  .id,
              updatedAt: DateTime(2026, 1, 1).subtract(Duration(minutes: i)),
            ),
        ]);
        await pumpDrawer(
          tester,
          service,
          mobileDrawer: drawer,
          settingsProvider: settings,
          assistantProvider: assistants,
        );
        await drawer.open();
        await tester.pumpAndSettle();
        final recent = find.text('Topic 0').hitTestable();
        expect(recent, findsOneWidget);
        final history = Scrollable.of(tester.element(recent)).position;
        final view = find.ancestor(
          of: recent,
          matching: find.byType(CustomScrollView),
        );
        expect(tester.widget<CustomScrollView>(view).semanticChildCount, 150);
        history.jumpTo(480);
        await tester.pumpAndSettle();
        final visibleTopic = find.text('Topic 14').hitTestable();
        expect(visibleTopic, findsOneWidget);
        final before = tester.getCenter(visibleTopic).dy;
        final selector = find.text('Current').hitTestable();
        await tester.tap(selector);
        await tester.pumpAndSettle();
        expect(find.text('Other').hitTestable(), findsOneWidget);
        final adjacent = find
            .text(below ? 'Topic 149' : 'Topic 0')
            .hitTestable();
        expect(adjacent, findsOneWidget);
        expect(Scrollable.of(tester.element(adjacent)).position, same(history));
        await tester.tap(below ? selector.last : selector.first);
        await tester.pumpAndSettle();
        expect(find.text('Other'), findsNothing);
        expect(tester.getCenter(visibleTopic).dy, closeTo(before, 1));
        final offset = history.pixels;
        service.seedConversationsForTest([
          Conversation(
            title: 'New topic',
            assistantId: assistants.currentAssistantId,
            updatedAt: DateTime(2026, 1, 2),
          ),
          ...service.getAllConversations(),
        ]);
        await tester.pump();
        expect(visibleTopic, findsOneWidget);
        final fades = find.ancestor(
          of: visibleTopic,
          matching: find.byType(FadeTransition),
        );
        expect(
          tester.widgetList<FadeTransition>(fades).map((f) => f.opacity.value),
          everyElement(1.0),
        );
        await tester.pumpAndSettle();
        expect(history.pixels, closeTo(offset, 1));

        final header = below ? selector.last : selector.first;
        await tester.tap(header);
        await tester.pumpAndSettle();
        await tester.tap(header);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tap(header);
        await tester.pumpAndSettle();
        await tester.tap(header);
        await tester.pumpAndSettle();
        expect(history.pixels, closeTo(offset, 1));

        // Collapsing an already-scrolled-away picker keeps the visible topic
        // under the finger, including when custom blocks return to the header.
        await tester.tap(header);
        await tester.pumpAndSettle();
        history.jumpTo(1800);
        await tester.pumpAndSettle();
        final reading = tester
            .widget<Text>(find.textContaining('Topic ').hitTestable().at(8))
            .data!;
        final topic = find.text(reading);
        final readingY = tester.getCenter(topic).dy;
        await tester.tap(header);
        await tester.pump();
        for (final ms in [60, 120, 200]) {
          await tester.pump(Duration(milliseconds: ms));
          expect(tester.getCenter(topic).dy, closeTo(readingY, 1));
        }
        await tester.pumpAndSettle();

        await tester.tap(header);
        await tester.pumpAndSettle();
        final other = find.text('Other').hitTestable();
        final otherY = tester.getCenter(other).dy;
        service.seedConversationsForTest([
          Conversation(
            title: 'Incoming topic',
            assistantId: assistants.currentAssistantId,
          ),
          ...service.getAllConversations(),
        ]);
        await tester.pumpAndSettle();
        expect(tester.getCenter(other).dy, closeTo(otherY, 1));
        await tester.runAsync(() => tester.tap(other));
        await tester.pumpAndSettle();
        await drawer.open();
        await tester.pumpAndSettle();
        expect(find.text('Other history 0').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    for (final topicCount in [1, 1000]) {
      testWidgets(
        'expanded assistants scroll into $topicCount topics '
        '${below ? 'below' : 'above'} conversations',
        (tester) async {
          final service = createService();
          String? selectedTopic;
          late SettingsProvider settings;
          late AssistantProvider assistants;
          final drawer = InteractiveDrawerController();
          addTearDown(drawer.dispose);
          await tester.runAsync(() async {
            await service.init();
            settings = SettingsProvider(createBusinessTestPreferences());
            await settings.loaded;
            await settings.setKeepSidebarOpenOnTopicTap(true);
            await settings.setMobileSidebarLayout(
              below
                  ? SidebarPreset.assistantAtBottom.layout
                  : SidebarPreset.navigation.layout.moveBlock(
                      SidebarBlock.user,
                      1,
                    ),
            );
            assistants = AssistantProvider(
              preferences: createBusinessTestPreferences(),
            );
            await assistants.loaded;
            final assistantCount = topicCount == 1 ? 12 : 26;
            for (var i = 1; i <= assistantCount; i++) {
              await assistants.addAssistant(name: 'Assistant $i');
            }
            await assistants.setCurrentAssistant(assistants.assistants[1].id);
            service.seedConversationsForTest([
              for (var i = 0; i < topicCount; i++)
                Conversation(
                  id: 'topic-$i',
                  title: 'Topic $i',
                  assistantId: assistants.currentAssistantId,
                  updatedAt: DateTime(
                    2026,
                    1,
                    1,
                  ).subtract(Duration(minutes: i)),
                ),
            ]);
          });
          addTearDown(settings.dispose);
          addTearDown(assistants.dispose);
          await pumpDrawer(
            tester,
            service,
            mobileDrawer: drawer,
            settingsProvider: settings,
            assistantProvider: assistants,
            onSelectConversation: (id, {closeDrawer = true}) =>
                selectedTopic = id,
          );
          if (topicCount == 1) {
            tester.view.physicalSize = const Size(400, 620);
          } else {
            // A fully revealed history can be a fraction of a logical pixel
            // short of the viewport height at this device scale.
            tester.view.devicePixelRatio = 2.625;
            tester.view.physicalSize = const Size(1050, 2435);
            tester.view.padding = const FakeViewPadding(top: 82, bottom: 40);
            addTearDown(tester.view.resetPadding);
          }
          await drawer.open();
          await tester.pumpAndSettle();
          final topic = find.text('Topic 0').hitTestable();
          expect(topic, findsOneWidget);
          await tester.tap(find.text(assistants.currentAssistant!.name));
          await tester.pumpAndSettle();
          expect(topic, findsNothing);

          final list = find.byKey(const ValueKey('assistants-inline'));
          final position = Scrollable.of(tester.element(list)).position;
          final rows = find
              .descendant(of: list, matching: find.byType(IosCardPress))
              .hitTestable();
          final target = below
              ? assistants.assistants.first
              : assistants.assistants.last;
          final targetRow = find.descendant(
            of: list,
            matching: find.text(target.name),
          );
          expect(targetRow.hitTestable(), findsNothing);
          await tester.dragUntilVisible(
            targetRow.hitTestable(),
            below ? rows.first : rows.last,
            Offset(0, below ? 180 : -180),
            maxIteration: 10,
          );
          await tester.pumpAndSettle();
          final edgeTopic = find.text('Topic ${below ? topicCount - 1 : 0}');
          await tester.dragUntilVisible(
            edgeTopic.hitTestable(),
            targetRow,
            Offset(0, below ? 90 : -90),
            maxIteration: 10,
          );
          await tester.pumpAndSettle();
          expect(
            Scrollable.of(tester.element(edgeTopic)).position,
            same(position),
          );
          if (topicCount == 1) {
            expect(targetRow.hitTestable(), findsOneWidget);
            await tester.runAsync(() => tester.tap(targetRow));
            await tester.pumpAndSettle();
            expect(assistants.currentAssistantId, target.id);
          } else {
            expect(
              find
                  .byType(SideDrawer.debugChatTileType, skipOffstage: false)
                  .evaluate()
                  .length,
              lessThan(45),
            );
            // Both rows must move together from the first update of a drag that
            // starts on an already visible topic, even with assistants on screen.
            await Scrollable.ensureVisible(
              tester.element(edgeTopic),
              alignment: .5,
            );
            await tester.pumpAndSettle();
            expect(targetRow.hitTestable(), findsOneWidget);
            final drag = await tester.startGesture(tester.getCenter(edgeTopic));
            await drag.moveBy(const Offset(0, -24));
            await tester.pump();
            final assistantY = tester.getCenter(targetRow).dy;
            final topicY = tester.getCenter(edgeTopic).dy;
            await drag.moveBy(const Offset(0, -40));
            await tester.pump();
            expect(
              tester.getCenter(targetRow).dy - assistantY,
              closeTo(-40, 1),
            );
            expect(tester.getCenter(edgeTopic).dy - topicY, closeTo(-40, 1));
            await drag.up();
            await tester.pumpAndSettle();
            await tester.fling(edgeTopic, Offset(0, below ? 90 : -90), 1500);
            final released = position.pixels;
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 32));
            expect(
              (position.pixels - released) * (below ? -1 : 1),
              greaterThan(5),
            );
            await tester.pumpAndSettle();
            final viewport = find.descendant(
              of: find.byType(SideDrawer),
              matching: find.byType(CustomScrollView),
            );
            final stopPoint = tester.getCenter(viewport);
            await tester.flingFrom(
              stopPoint,
              Offset(0, below ? 60 : -60),
              1350,
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 32));
            await tester.tapAt(stopPoint);
            final stopped = position.pixels;
            await tester.pumpAndSettle();
            expect(position.pixels, closeTo(stopped, 1));
            expect(selectedTopic, isNull);
            final row = find
                .byType(SideDrawer.debugChatTileType)
                .hitTestable()
                .first;
            final title = tester
                .widget<Text>(
                  find
                      .descendant(
                        of: row,
                        matching: find.textContaining('Topic '),
                      )
                      .first,
                )
                .data!;
            await tester.tap(row);
            await tester.pumpAndSettle();
            expect(selectedTopic, 'topic-${title.substring(6)}');
          }
          expect(tester.takeException(), isNull);
        },
        variant: const TargetPlatformVariant({
          TargetPlatform.android,
          TargetPlatform.iOS,
        }),
      );
    }
  }

  testWidgets('assistant indicators follow conversation ownership updates', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      late AssistantProvider assistants;
      final loading = ValueNotifier(<String>{});
      addTearDown(loading.dispose);
      late String first;
      late String second;
      late Conversation topic;
      late Conversation orphan;
      late Conversation unbound;
      await tester.runAsync(() async {
        await service.init();
        assistants = AssistantProvider(
          preferences: createBusinessTestPreferences(),
        );
        await assistants.loaded;
        first = await assistants.addAssistant(name: 'First');
        second = await assistants.addAssistant(name: 'Second');
        await assistants.setCurrentAssistant(first);
        topic = await service.createConversation(assistantId: first);
        orphan = await service.createConversation(assistantId: 'missing-owner');
        unbound = await service.createConversation();
      });
      addTearDown(assistants.dispose);
      loading.value = {topic.id};
      await pumpDrawer(
        tester,
        service,
        assistantProvider: assistants,
        loadingConversationIds: loading,
        desktopTopicsOnly: false,
        desktopAssistantsOnly: true,
      );
      expect(assistantLoadingDots('First'), findsOneWidget);
      expect(assistantLoadingDots('Second'), findsNothing);
      await tester.runAsync(
        () => service.moveConversationToAssistant(
          conversationId: topic.id,
          assistantId: second,
        ),
      );
      await tester.pump();
      expect(assistantLoadingDots('First'), findsNothing);
      expect(assistantLoadingDots('Second'), findsOneWidget);
      await tester.runAsync(() => service.deleteConversation(topic.id));
      await tester.pump();
      expect(assistantLoadingDots('Second'), findsNothing);

      // Orphaned conversations keep their recovery assistant across selection
      // changes, while unbound conversations follow the selected assistant.
      loading.value = {orphan.id};
      await tester.runAsync(() => assistants.setCurrentAssistant(second));
      await tester.pump();
      expect(assistantLoadingDots('First'), findsOneWidget);
      expect(assistantLoadingDots('Second'), findsNothing);
      loading.value = {unbound.id};
      await tester.pump();
      expect(assistantLoadingDots('First'), findsNothing);
      expect(assistantLoadingDots('Second'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets(
    'mobile topic taps close the drawer unless keep-open is enabled',
    (tester) async {
      final service = createService();
      late SettingsProvider settings;
      await tester.runAsync(() async {
        await service.init();
        settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
      });
      service.seedConversationsForTest([
        Conversation(id: 'one', title: 'Topic one'),
        Conversation(id: 'two', title: 'Topic two'),
      ]);
      final drawer = InteractiveDrawerController();
      String? selected;
      await pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        settingsProvider: settings,
        onSelectConversation: (id, {closeDrawer = true}) => selected = id,
      );
      for (final keepOpen in [false, true, false]) {
        await tester.runAsync(
          () => settings.setKeepSidebarOpenOnTopicTap(keepOpen),
        );
        await drawer.open();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Topic two'));
        await tester.pumpAndSettle();
        expect(selected, 'two');
        expect(drawer.isOpen, keepOpen);
        expect(drawer.isClosed, !keepOpen);
      }
      // Covering the page freezes its theme but must not act like a user
      // request to close the drawer or collapse the inline assistant list.
      await tester.runAsync(
        () => settings.setKeepAssistantListExpandedOnSidebarClose(true),
      );
      await drawer.open();
      await tester.pumpAndSettle();
      final sideDrawer = tester.widget<SideDrawer>(find.byType(SideDrawer));
      await tester.tap(find.text(sideDrawer.assistantName).first);
      await tester.pumpAndSettle();
      final inlineAssistants = find.byKey(const ValueKey('assistants-inline'));
      expect(inlineAssistants, findsOneWidget);
      final drawerState = tester.state(find.byType(InteractiveDrawer));
      final navigator = Navigator.of(tester.element(find.byType(SideDrawer)));
      navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(InteractiveDrawer)), same(drawerState));
      expect(drawer.isOpen, isTrue);
      expect(inlineAssistants, findsOneWidget);
      await tester.tap(find.text('Topic one'));
      await tester.pumpAndSettle();
      expect(selected, 'one');
      expect(drawer.isClosed, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      drawer.dispose();
    },
  );

  Finder drawerScrollable(WidgetTester tester) {
    // Prefer the onstage conversation ListView. PageTransitionSwitcher can
    // keep an offstage prior ListView; pick the one with the largest extent.
    final listViews = find.descendant(
      of: find.byType(SideDrawer),
      matching: find.byType(ListView),
    );
    final elements = listViews.evaluate().toList();
    expect(elements, isNotEmpty, reason: 'expected a conversation ListView');
    Element best = elements.first;
    var bestExtent = -1.0;
    for (final element in elements) {
      final scrollableFinder = find.descendant(
        of: find.byWidget(element.widget),
        matching: find.byType(Scrollable),
      );
      if (scrollableFinder.evaluate().isEmpty) continue;
      final extent = tester
          .state<ScrollableState>(scrollableFinder)
          .position
          .maxScrollExtent;
      if (extent >= bestExtent) {
        bestExtent = extent;
        best = element;
      }
    }
    return find
        .descendant(
          of: find.byWidget(best.widget),
          matching: find.byType(Scrollable),
        )
        .first;
  }

  testWidgets('orphaned topics remain visible after switching assistants', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      late AssistantProvider assistants;
      late String first;
      late String second;
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(
          title: 'Orphaned topic',
          assistantId: 'missing-assistant',
        );
        assistants = AssistantProvider(
          preferences: createBusinessTestPreferences(),
        );
        await assistants.loaded;
        first = await assistants.addAssistant(name: 'First');
        second = await assistants.addAssistant(name: 'Second');
        await assistants.setCurrentAssistant(first);
        await service.createConversation(
          title: 'First topic',
          assistantId: first,
        );
        await service.createConversation(
          title: 'Second topic',
          assistantId: second,
        );
      });
      await pumpDrawer(tester, service, assistantProvider: assistants);
      await tester.pumpAndSettle();
      expect(find.text('Orphaned topic'), findsOneWidget);
      expect(find.text('First topic'), findsOneWidget);
      expect(find.text('Second topic'), findsNothing);

      await tester.runAsync(() => assistants.setCurrentAssistant(second));
      await tester.pumpAndSettle();
      expect(find.text('Orphaned topic'), findsNothing);
      expect(find.text('First topic'), findsNothing);
      expect(find.text('Second topic'), findsOneWidget);
      await tester.runAsync(() => assistants.setCurrentAssistant(first));
      await tester.pumpAndSettle();
      expect(find.text('Orphaned topic'), findsOneWidget);
      expect(
        service
            .getAllConversations()
            .singleWhere((c) => c.title == 'Orphaned topic')
            .assistantId,
        'missing-assistant',
      );
      // Reordering must not move recovered history away from the selected
      // assistant, including after reopening the persisted assistant snapshot.
      await tester.runAsync(() => assistants.reorderAssistants(1, 0));
      await tester.pumpAndSettle();
      expect(assistants.currentAssistantId, first);
      expect(find.text('Orphaned topic'), findsOneWidget);
      expect(find.text('First topic'), findsOneWidget);
      final originalAssistants = assistants;
      await tester.runAsync(() async {
        assistants = AssistantProvider(
          preferences: originalAssistants.preferences,
        );
        await assistants.loaded;
      });
      await pumpDrawer(tester, service, assistantProvider: assistants);
      await tester.pumpAndSettle();
      expect(assistants.assistants.first.id, second);
      expect(assistants.currentAssistantId, first);
      expect(find.text('Orphaned topic'), findsOneWidget);
      await tester.runAsync(() => assistants.deleteAssistant(first));
      await tester.pumpAndSettle();
      expect(assistants.currentAssistantId, second);
      expect(find.text('Orphaned topic'), findsOneWidget);
      expect(find.text('Second topic'), findsOneWidget);
    });
  });

  testWidgets('the open chat header rebuilds only for its own title', (
    tester,
  ) async {
    final service = createService();
    late Conversation open;
    late Conversation other;
    await tester.runAsync(() async {
      other = await service.createConversation(title: 'Other chat');
      open = await service.createConversation(title: 'Open chat');
    });
    final drawer = InteractiveDrawerController();
    addTearDown(drawer.dispose);
    await pumpDrawer(tester, service, mobileDrawer: drawer);
    await tester.pumpAndSettle();

    final appBar = find.byType(AppBar);
    AnimatedTextSwap header() => tester.widget<AnimatedTextSwap>(
      find.descendant(of: appBar, matching: find.byType(AnimatedTextSwap)),
    );
    final initial = header();
    expect(initial.text, 'Open chat');

    // Appending replaces the service's cached Conversation for the same ID.
    await tester.runAsync(() async {
      await service.addMessage(
        conversationId: open.id,
        role: 'user',
        content: 'Hello',
      );
      await service.renameConversation(other.id, 'Another name');
    });
    await tester.pumpAndSettle();
    expect(header(), same(initial));

    final initialBar = tester.widget<AppBar>(appBar);
    await tester.runAsync(() => service.renameConversation(open.id, 'Renamed'));
    await tester.pumpAndSettle();
    expect(header().text, 'Renamed');
    expect(tester.widget<AppBar>(appBar), same(initialBar));

    await tester.runAsync(() => service.renameConversation(open.id, '   '));
    await tester.pumpAndSettle();
    expect(
      header().text,
      AppLocalizations.of(tester.element(appBar))!.titleForLocale,
    );
  });

  testWidgets('temporary and empty headers stop observing the previous chat', (
    tester,
  ) async {
    final service = createService();
    late Conversation open;
    late Conversation temporary;
    await tester.runAsync(() async {
      open = await service.createConversation(title: 'Open');
      temporary = await service.createDraftConversation(temporary: true);
    });

    var builds = 0;
    Future<void> showHeader(String? id) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<ChatService>.value(
          value: service,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ConversationTitleBuilder(
              conversationId: id,
              isTemporary: service.isTemporaryConversation(id),
              builder: (_, title) {
                builds++;
                return Text(title);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final id in [temporary.id, null]) {
      await showHeader(open.id);
      await showHeader(id);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ConversationTitleBuilder)),
      )!;
      expect(
        find.text(id == null ? l10n.titleForLocale : l10n.temporaryChatTitle),
        findsOneWidget,
      );
      final before = builds;
      await tester.runAsync(
        () => service.renameConversation(open.id, 'Renamed while showing $id'),
      );
      await tester.pumpAndSettle();
      expect(builds, before);
    }
  });

  testWidgets('list does not rebuild on unrelated ChatService notify', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(title: 'Alpha');
        await service.createConversation(title: 'Beta');
      });
      await pumpDrawer(tester, service);
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsOneWidget);

      final builds = SideDrawer.debugConversationListBuildCount;
      service.poke();
      await tester.pump();

      expect(SideDrawer.debugConversationListBuildCount, builds);
    });
  });

  testWidgets('list rebuilds when the conversation list revision changes', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(title: 'Alpha');
        await service.createConversation(title: 'Beta');
      });
      await pumpDrawer(tester, service);
      expect(find.text('Alpha'), findsOneWidget);

      final alpha = service.getAllConversations().firstWhere(
        (c) => c.title == 'Alpha',
      );
      final builds = SideDrawer.debugConversationListBuildCount;
      await tester.runAsync(
        () => service.renameConversation(alpha.id, 'Alpha2'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(SideDrawer.debugConversationListBuildCount, greaterThan(builds));
      expect(find.text('Alpha2'), findsOneWidget);
      expect(find.text('Alpha'), findsNothing);
    });
  });

  testWidgets(
    'topics appear when initialization completes after revision is published',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        service.stageConversationsBeforeInitialization([
          Conversation(title: 'Recovered topic'),
        ]);

        await pumpDrawer(tester, service);
        expect(find.text('Recovered topic'), findsNothing);
        final computesBeforeReady = SideDrawer.debugSidebarRowsComputeCount;

        service.completeInitializationForTest();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Recovered topic'), findsOneWidget);
        expect(
          SideDrawer.debugSidebarRowsComputeCount,
          greaterThan(computesBeforeReady),
        );
      });
    },
  );

  testWidgets('switching the selected conversation does not rebuild the list', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(title: 'Alpha');
        await service.createConversation(title: 'Beta');
      });
      await pumpDrawer(tester, service);

      final alpha = service.getAllConversations().firstWhere(
        (c) => c.title == 'Alpha',
      );
      expect(service.currentConversationId, isNot(alpha.id));
      final builds = SideDrawer.debugConversationListBuildCount;
      service.setCurrentConversation(alpha.id);
      await tester.pump();

      expect(service.currentConversationId, alpha.id);
      expect(SideDrawer.debugConversationListBuildCount, builds);
    });
  });

  testWidgets('desktop hover prefetches the tail window without notifying', (
    tester,
  ) async {
    await asDesktop(() async {
      var service = createService();
      late final String alphaId;
      await tester.runAsync(() async {
        await service.init();
        final alpha = await service.createConversation(title: 'Alpha');
        alphaId = alpha.id;
        for (var i = 0; i < 3; i++) {
          await service.addMessage(
            conversationId: alpha.id,
            role: i.isEven ? 'user' : 'assistant',
            content: 'message $i',
          );
        }
        // The most recently created conversation becomes the current one, so
        // Alpha is a non-current hover target.
        await service.createConversation(title: 'Beta');
        await service.close();
        service = createService();
        await service.init();
      });
      await pumpDrawer(tester, service);
      expect(service.isConversationFullyCached(alphaId), isFalse);

      final notifyBefore = service.notifyCount;
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      await gesture.moveTo(tester.getCenter(find.text('Alpha')));
      await tester.pump();

      expect(service.timelineCalls, contains(alphaId));
      expect(service.notifyCount, notifyBefore);

      // The cold index install and prefetch chain sequential database hops; each needs
      // a real-async window (isolate round trip) followed by a pump (fake-zone
      // continuation microtasks).
      for (var i = 0; i < 80; i++) {
        if (service.isConversationFullyCached(alphaId)) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      expect(
        service.isConversationFullyCached(alphaId),
        isTrue,
        reason:
            'count=${service.getMessageCount(alphaId)}, '
            'cached=${service.getMessages(alphaId).length}',
      );
      expect(service.notifyCount, notifyBefore);

      await gesture.removePointer();
    });
  });

  testWidgets(
    'sidebar rows recompute when memo key changes but not on host rebuild',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        await tester.runAsync(() async {
          await service.init();
          await service.createConversation(title: 'Alpha');
          await service.createConversation(title: 'Beta');
        });
        await pumpDrawer(tester, service);
        expect(find.text('Alpha'), findsOneWidget);

        final computes = SideDrawer.debugSidebarRowsComputeCount;
        expect(computes, greaterThan(0));

        // Host setState without changing
        // (revision, initialized, query, assistantId).
        final rebuild = SideDrawer.debugRequestConversationListHostRebuild;
        expect(rebuild, isNotNull);
        rebuild!();
        await tester.pump();
        expect(SideDrawer.debugSidebarRowsComputeCount, computes);

        final alpha = service.getAllConversations().firstWhere(
          (c) => c.title == 'Alpha',
        );
        await tester.runAsync(() => service.togglePinConversation(alpha.id));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(SideDrawer.debugSidebarRowsComputeCount, greaterThan(computes));
      });
    },
  );

  testWidgets('pin moves a conversation into the pinned section', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(title: 'Alpha');
        await service.createConversation(title: 'Beta');
      });
      await pumpDrawer(tester, service);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(SideDrawer)),
      )!;
      expect(find.text(l10n.sideDrawerPinnedLabel), findsNothing);

      final alpha = service.getAllConversations().firstWhere(
        (c) => c.title == 'Alpha',
      );
      await tester.runAsync(() => service.togglePinConversation(alpha.id));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(l10n.sideDrawerPinnedLabel), findsOneWidget);
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsOneWidget);
      expect(service.getConversation(alpha.id)!.isPinned, isTrue);

      await tester.runAsync(() => service.togglePinConversation(alpha.id));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text(l10n.sideDrawerPinnedLabel), findsNothing);
      expect(find.text('Alpha'), findsOneWidget);
      expect(service.getConversation(alpha.id)!.isPinned, isFalse);
    });
  });

  testWidgets(
    'virtualized conversation list builds only viewport-constrained tiles',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        await tester.runAsync(() => service.init());
        final now = DateTime.now();
        const total = 2000;
        service.seedConversationsForTest([
          for (var i = 0; i < total; i++)
            Conversation(
              id: 'c-$i',
              title: 'Chat $i',
              // Newer first in getAllConversations sort via updatedAt.
              // Seconds keep the bulk of rows in one local-day group.
              updatedAt: now.subtract(Duration(seconds: i)),
              createdAt: now.subtract(Duration(seconds: i)),
            ),
        ]);
        await pumpDrawer(tester, service);

        final tileCount = find
            .byType(SideDrawer.debugChatTileType)
            .evaluate()
            .length;
        expect(tileCount, greaterThan(0));
        expect(tileCount, lessThan(80));
        expect(tileCount, lessThan(total ~/ 4));

        // Top of the list is visible; far rows are not built yet.
        expect(find.text('Chat 0'), findsOneWidget);
        expect(find.text('Chat ${total - 1}'), findsNothing);
      });
    },
  );

  test('capped stagger delay plateaus for deep absolute indices', () {
    // Date-group step 16ms; pinned step 20ms; cap index 7 → 112ms / 140ms.
    expect(
      SideDrawer.debugSidebarTileStaggerDelay(
        indexInSection: 0,
        pinnedSection: false,
      ),
      Duration.zero,
    );
    expect(
      SideDrawer.debugSidebarTileStaggerDelay(
        indexInSection: 7,
        pinnedSection: false,
      ),
      const Duration(milliseconds: 112),
    );
    expect(
      SideDrawer.debugSidebarTileStaggerDelay(
        indexInSection: 1000,
        pinnedSection: false,
      ),
      const Duration(milliseconds: 112),
    );
    expect(
      SideDrawer.debugSidebarTileStaggerDelay(
        indexInSection: 1000,
        pinnedSection: true,
      ),
      const Duration(milliseconds: 140),
    );
    // Uncapped absolute index 1000 would be multi-second; cap stays ≤160ms.
    expect(
      SideDrawer.debugSidebarTileStaggerDelay(
        indexInSection: 1000,
        pinnedSection: true,
      ).inMilliseconds,
      lessThanOrEqualTo(160),
    );
  });

  testWidgets('scroll to end keeps last tile tappable with correct id', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() => service.init());
      final now = DateTime.now();
      const total = 2000;
      String? selectedId;
      service.seedConversationsForTest([
        for (var i = 0; i < total; i++)
          Conversation(
            id: 'c-$i',
            title: 'Chat $i',
            updatedAt: now.subtract(Duration(seconds: i)),
            createdAt: now.subtract(Duration(seconds: i)),
          ),
      ]);
      await pumpDrawer(
        tester,
        service,
        onSelectConversation: (id, {closeDrawer = true}) async {
          selectedId = id;
        },
      );

      expect(find.text('Chat 0'), findsOneWidget);
      // Tap near the top first to prove selection wiring, then scroll away.
      await tester.tap(find.text('Chat 0'));
      await tester.pump();
      expect(selectedId, 'c-0');

      final scrollable = drawerScrollable(tester);
      final position = tester.state<ScrollableState>(scrollable).position;
      expect(position.maxScrollExtent, greaterThan(0));
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Top item is gone; a far chat title remains in the built viewport.
      expect(find.text('Chat 0'), findsNothing);
      final farIndexes = find
          .byType(Text)
          .evaluate()
          .map((e) => (e.widget as Text).data)
          .whereType<String>()
          .map((t) => RegExp(r'^Chat (\d+)$').firstMatch(t))
          .whereType<RegExpMatch>()
          .map((m) => int.parse(m.group(1)!))
          .toList();
      expect(farIndexes, isNotEmpty);
      expect(
        farIndexes.reduce((a, b) => a > b ? a : b),
        greaterThan(total ~/ 2),
      );
      expect(find.byType(SideDrawer.debugChatTileType), findsWidgets);
    });
  });

  testWidgets(
    'locale switch relocalizes headers without recomputing rows or jumping scroll',
    (tester) async {
      await asDesktop(() async {
        final service = createService();
        await tester.runAsync(() => service.init());
        final now = DateTime.now();
        service.seedConversationsForTest([
          Conversation(
            id: 'pin-1',
            title: 'Pinned Chat',
            isPinned: true,
            updatedAt: now,
            createdAt: now,
          ),
          Conversation(
            id: 'today-1',
            title: 'Today Chat',
            updatedAt: now,
            createdAt: now,
          ),
          Conversation(
            id: 'today-2',
            title: 'Today Chat 2',
            updatedAt: now.subtract(const Duration(minutes: 1)),
            createdAt: now.subtract(const Duration(minutes: 1)),
          ),
        ]);
        final localeListenable = ValueNotifier<Locale>(const Locale('en'));
        addTearDown(localeListenable.dispose);
        // Pinned header is enough to prove locale is resolved at render time
        // (not memoized into row labels). Avoid showChatListDate prefs I/O.
        await pumpDrawer(tester, service, localeListenable: localeListenable);

        final en = await AppLocalizations.delegate.load(const Locale('en'));
        final zh = await AppLocalizations.delegate.load(const Locale('zh'));
        expect(find.text(en.sideDrawerPinnedLabel), findsOneWidget);
        expect(find.text('Pinned Chat'), findsOneWidget);
        expect(find.text('Today Chat'), findsOneWidget);

        final computesBefore = SideDrawer.debugSidebarRowsComputeCount;
        final offsetBefore = tester
            .state<ScrollableState>(drawerScrollable(tester))
            .position
            .pixels;
        final tileCountBefore = find
            .byType(SideDrawer.debugChatTileType)
            .evaluate()
            .length;

        localeListenable.value = const Locale('zh');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text(zh.sideDrawerPinnedLabel), findsOneWidget);
        expect(find.text(en.sideDrawerPinnedLabel), findsNothing);
        expect(SideDrawer.debugSidebarRowsComputeCount, computesBefore);
        expect(
          find.byType(SideDrawer.debugChatTileType).evaluate().length,
          tileCountBefore,
        );
        expect(find.text('Pinned Chat'), findsOneWidget);
        expect(find.text('Today Chat'), findsOneWidget);
        expect(find.text('Today Chat 2'), findsOneWidget);
        expect(
          tester
              .state<ScrollableState>(drawerScrollable(tester))
              .position
              .pixels,
          offsetBefore,
        );

        localeListenable.value = const Locale('en');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text(en.sideDrawerPinnedLabel), findsOneWidget);
        expect(find.text(zh.sideDrawerPinnedLabel), findsNothing);
        expect(SideDrawer.debugSidebarRowsComputeCount, computesBefore);
        expect(
          tester
              .state<ScrollableState>(drawerScrollable(tester))
              .position
              .pixels,
          offsetBefore,
        );
      });
    },
  );

  testWidgets('topicsOnly mode renders the conversation list without errors', (
    tester,
  ) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() async {
        await service.init();
        await service.createConversation(title: 'Topic A');
      });
      await pumpDrawer(tester, service, desktopTopicsOnly: true);
      expect(tester.takeException(), isNull);
      expect(find.text('Topic A'), findsOneWidget);
      expect(find.byType(SideDrawer), findsOneWidget);
    });
  });

  testWidgets('assistOnly mode renders without errors', (tester) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() => service.init());
      await pumpDrawer(
        tester,
        service,
        desktopTopicsOnly: false,
        desktopAssistantsOnly: true,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(SideDrawer), findsOneWidget);
      // Assistants path must not mount conversation tiles.
      expect(find.byType(SideDrawer.debugChatTileType), findsNothing);
    });
  });

  testWidgets('the navigation list omits an empty shortcuts section', (
    tester,
  ) async {
    final service = createService();
    late SettingsProvider settings;
    await tester.runAsync(() async {
      await service.init();
      settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      await settings.setMobileSidebarLayout(SidebarPreset.navigation.layout);
      await settings.setMobileSidebarEntries({
        for (final entry in defaultMobileSidebarEntries.keys)
          entry: SidebarVisibility.hidden,
      });
      await settings.setShowSidebarCustomizeInMore(false);
    });
    addTearDown(settings.dispose);
    final drawer = InteractiveDrawerController();
    addTearDown(drawer.dispose);
    await pumpDrawer(
      tester,
      service,
      mobileDrawer: drawer,
      settingsProvider: settings,
    );
    await drawer.open();
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.byType(SideDrawer)))!;
    expect(find.byType(MobileSidebarEntries), findsNothing);
    expect(
      find.text(l10n.conversationSearchHint).hitTestable(),
      findsOneWidget,
    );
    await tester.runAsync(() => settings.setShowSidebarCustomizeInMore(true));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.sidebarMore));
    await tester.pumpAndSettle();
    expect(find.text(l10n.sidebarCustomize).hitTestable(), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets(
    'mobile profile keeps the nickname and avatar in sync with the sidebar',
    (tester) async {
      final service = createService();
      await tester.runAsync(service.init);
      final drawer = InteractiveDrawerController();
      addTearDown(drawer.dispose);
      await pumpDrawer(tester, service, mobileDrawer: drawer);
      await drawer.open();
      await tester.pumpAndSettle();
      final bar = find.byType(SidebarUserBar);
      final context = tester.element(bar);
      final user = context.read<UserProvider>();
      final l10n = AppLocalizations.of(context)!;
      await tester.tap(
        find.descendant(of: bar, matching: find.byType(SidebarUserAvatar)),
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.sideDrawerProfileTitle), findsOneWidget);
      await tester.enterText(find.byType(TextField), '👩‍💻A');
      await tester.pump();
      expect(user.name, '👩‍💻A');
      expect(find.text('2/24'), findsOneWidget);

      await tester.tap(find.text(l10n.sideDrawerChangeAvatarHint));
      await tester.pumpAndSettle();
      for (final label in [
        l10n.sideDrawerChooseImage,
        l10n.sideDrawerChooseEmoji,
        l10n.sideDrawerEnterLink,
        l10n.sideDrawerImportFromQQ,
        l10n.sideDrawerReset,
      ]) {
        expect(find.text(label).hitTestable(), findsOneWidget);
      }
      await tester.tap(find.text(l10n.sideDrawerChooseEmoji));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextField)),
        '🍋',
      );
      await tester.pump();
      await tester.tap(
        find.descendant(of: dialog, matching: find.text(l10n.sideDrawerSave)),
      );
      await tester.pumpAndSettle();
      expect(user.avatarValue, '🍋');
      expect(find.text(l10n.sideDrawerProfileTitle), findsOneWidget);
      await tester.tap(find.text(l10n.homePageDone));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: bar, matching: find.text(user.name)),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        user.name,
      );
      // A responsive layout change can dispose the drawer behind this sheet.
      final profile = tester.element(find.text(l10n.sideDrawerProfileTitle));
      Navigator.of(profile).replaceRouteBelow<void>(
        anchorRoute: ModalRoute.of(profile)!,
        newRoute: MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      );
      await tester.pumpAndSettle();
      expect(context.mounted, isFalse);
      await tester.tap(find.text(l10n.sideDrawerChangeAvatarHint));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.sideDrawerReset));
      await tester.pumpAndSettle();
      expect(user.avatarValue, isNull);
      await tester.tap(find.text(l10n.homePageDone));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('the mobile sidebar capsule opens search and a chosen topic '
      'closes the drawer', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final service = createService();
      late Conversation topic;
      await tester.runAsync(() async {
        await service.init();
        topic = await service.createConversation(title: 'Quarterly budget');
      });
      final drawer = InteractiveDrawerController();
      addTearDown(drawer.dispose);
      final opened = <(String, String, String?)>[];
      await pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        onOpenSearchResult: (conversationId, messageId, surfaceKey) async =>
            opened.add((conversationId, messageId, surfaceKey)),
      );
      await drawer.open();
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SideDrawer)),
      )!;

      final hint = find.text(l10n.conversationSearchHint);
      AlignmentGeometry hintAlignment() => tester
          .widget<Align>(
            find.ancestor(of: hint, matching: find.byType(Align)).first,
          )
          .alignment;
      expect(hintAlignment(), AlignmentDirectional.centerStart);
      await tester.longPress(find.bySemanticsLabel(l10n.sideDrawerHistory));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.sidebarCustomize));
      await tester.pumpAndSettle();
      final toggle = find.text(l10n.sidebarCenterSearchContent);
      await tester.scrollUntilVisible(
        toggle,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(hintAlignment(), AlignmentDirectional.center);

      // The capsule is an entry, not a field that filters the list in place.
      expect(find.byType(EditableText), findsNothing);
      await tester.tap(hint);
      await tester.pumpAndSettle();
      expect(find.byType(ConversationSearchPage), findsOneWidget);

      await tester.enterText(find.byType(EditableText), 'budget');
      final search = tester
          .element(find.byType(ConversationSearchList))
          .read<ConversationSearchController>();
      // Each database answer arrives in real time and resumes on a pump.
      for (var i = 0; i < 100 && !search.settled; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(search.settled, isTrue);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(
        find.descendant(
          of: find.byType(ConversationSearchList),
          matching: find.textContaining('Quarterly', findRichText: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ConversationSearchPage), findsNothing);
      expect(opened, [(topic.id, '', null)]);
      expect(drawer.isOpen, isFalse);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('the star beside the sidebar search opens the favorites list', (
    tester,
  ) async {
    final service = createService();
    late final MessageFavoritesProvider favorites;
    await tester.runAsync(() async {
      await service.init();
      favorites = MessageFavoritesProvider(
        service.chatRepositoryOrNull!.favorites,
      );
    });
    addTearDown(favorites.dispose);
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final drawer = InteractiveDrawerController();
      addTearDown(drawer.dispose);
      await pumpDrawer(
        tester,
        service,
        mobileDrawer: drawer,
        favorites: favorites,
      );
      await drawer.open();
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SideDrawer)),
      )!;
      // History and favorites share the row with the search capsule.
      final history = find.bySemanticsLabel(l10n.sideDrawerHistory);
      final star = find.bySemanticsLabel(l10n.messageFavoritesTitle);
      final capsule = find.text(l10n.conversationSearchHint);
      expect(tester.getCenter(star).dy, tester.getCenter(history).dy);
      expect(tester.getCenter(star).dy, tester.getCenter(capsule).dy);
      expect(
        tester.getTopLeft(star).dx,
        greaterThan(tester.getCenter(history).dx),
      );

      await tester.tap(star);
      await settle();
      expect(find.byType(MessageFavoritesPage), findsOneWidget);
      expect(find.text(l10n.messageFavoritesEmptyTitle), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }

    await asDesktop(() async {
      await pumpDrawer(
        tester,
        service,
        desktopTopicsOnly: false,
        favorites: favorites,
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SideDrawer)),
      )!;
      expect(find.byTooltip(l10n.sideDrawerHistory), findsOneWidget);
      await tester.tap(find.byTooltip(l10n.messageFavoritesTitle));
      await settle();
      // Desktop gets a panel, never a page or a bottom sheet.
      expect(find.byType(MessageFavoritesPage), findsNothing);
      expect(find.text(l10n.messageFavoritesEmptyTitle), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text(l10n.messageFavoritesEmptyTitle), findsNothing);
    });
  });

  testWidgets('desktop search keeps its height when switching between the '
      'assistant filter and the topic search entry', (tester) async {
    await asDesktop(() async {
      final service = createService();
      await tester.runAsync(() => service.init());
      await pumpDrawer(
        tester,
        service,
        desktopTopicsOnly: false,
        useDesktopTabs: true,
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SideDrawer)),
      )!;
      final assistantFilter = find.byKey(
        const ValueKey('sidebar-assistant-filter'),
      );
      final topicEntry = find.byKey(const ValueKey('sidebar-search-entry'));
      final tabs = find.byKey(const ValueKey('desktopSidebarTabsSurface'));
      final assistantHeight = tester.getSize(assistantFilter).height;
      final tabTop = tester.getTopLeft(tabs).dy;

      await tester.tap(find.text(l10n.desktopSidebarTabTopics));
      await tester.pump();
      expect(tester.getTopLeft(tabs).dy, tabTop);
      await tester.pumpAndSettle();
      expect(tester.getSize(topicEntry).height, assistantHeight);
      expect(find.byType(TextField), findsNothing);

      await tester.tap(topicEntry);
      await tester.pumpAndSettle();
      final panelField = find.byType(EditableText);
      expect(panelField, findsOneWidget);
      expect(find.text(l10n.conversationSearchKeyOpen), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsNothing);

      await tester.tap(find.text(l10n.desktopSidebarTabAssistants));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(tabs).dy, tabTop);
      expect(topicEntry, findsNothing);
      expect(
        tester.widget<TextField>(assistantFilter).decoration?.hintText,
        l10n.sideDrawerSearchAssistantsHint,
      );
    });
  });
}
