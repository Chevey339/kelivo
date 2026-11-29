import 'package:Kelivo/desktop/hotkeys/hotkey_event_bus.dart';
import 'package:Kelivo/desktop/desktop_settings_page.dart';
import 'package:Kelivo/desktop/desktop_translate_page.dart';
import 'package:Kelivo/features/side_panel/widgets/desktop_side_panel.dart';
import 'dart:io';
import 'package:Kelivo/core/services/workspace/workspace_runtime.dart';
import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/providers/workspace_provider.dart';
import 'package:Kelivo/desktop/desktop_home_page.dart';
import 'package:Kelivo/desktop/hotkeys/chat_action_bus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/providers/asr_provider.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/backup_reminder_provider.dart';
import 'package:Kelivo/core/providers/instruction_injection_provider.dart';
import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'package:Kelivo/core/providers/quick_phrase_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/tag_provider.dart';
import 'package:Kelivo/core/providers/update_provider.dart';
import 'package:Kelivo/core/providers/user_provider.dart';
import 'package:Kelivo/core/providers/world_book_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/home/pages/home_desktop_layout.dart';
import 'package:Kelivo/features/home/pages/home_page.dart';
import 'package:Kelivo/features/home/widgets/chat_input_bar.dart';
import 'package:Kelivo/features/home/widgets/chat_selection_app_bar.dart';
import 'package:Kelivo/features/home/widgets/message_list_view.dart';
import 'package:Kelivo/features/home/widgets/side_drawer.dart';
import 'package:Kelivo/features/search/controllers/conversation_search_controller.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/interactive_drawer.dart';
import 'package:flutter/cupertino.dart' show CupertinoTextField;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';

class _CancelSavePicker extends FilePicker {
  final extensions = <String>[];

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    extensions.add(allowedExtensions!.single);
    return null;
  }
}

Future<void> _pumpUntil(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 200 && !ready(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(ready(), isTrue);
  await tester.pumpAndSettle();
}

class _Paths extends PathProviderPlatform {
  _Paths(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
  @override
  Future<String?> getApplicationSupportPath() async => root;
  @override
  Future<String?> getApplicationCachePath() async => '$root/cache';
  @override
  Future<String?> getTemporaryPath() async => '$root/tmp';
}

Future<void> _finishIo(WidgetTester tester, Future<void> operation) async {
  var done = false;
  Object? error;
  operation.then<void>(
    (_) => done = true,
    onError: (Object value) {
      error = value;
      done = true;
    },
  );
  for (var i = 0; i < 500 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  expect(done, isTrue, reason: 'draft I/O did not finish');
  if (error != null) throw error!;
}

void main() {
  for (final size in [
    const Size(360, 640),
    const Size(390, 844),
    const Size(800, 1100),
  ]) {
    testWidgets(
      'selection survives cancelled exports and deletion at $size, then exits on back',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final picker = _CancelSavePicker();
        FilePicker.platform = picker;
        final platformCalls = <MethodCall>[];
        final windowCalls = <String>[];
        const windowChannel = MethodChannel('window_manager');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          windowChannel,
          (call) async {
            windowCalls.add(call.method);
            if (call.method == 'isMaximized') return false;
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            windowChannel,
            null,
          ),
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => platformCalls.add(call),
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        late BusinessTestHarness harness;
        late Directory root;
        late SettingsProvider settings;
        late AssistantProvider assistants;
        late ChatService chat;
        final oldPaths = PathProviderPlatform.instance;
        await tester.runAsync(() async {
          root = await Directory.systemTemp.createTemp('home-selection-back-');
          PathProviderPlatform.instance = _Paths(root.path);
          harness = await BusinessTestHarness.create();
          settings = SettingsProvider(harness.preferences);
          assistants = AssistantProvider(preferences: harness.preferences);
          await Future.wait([settings.loaded, assistants.loaded]);
          await settings.setNewChatOnLaunch(false);
          chat = ChatService(
            existingRepository: ChatDatabaseRepository(harness.database),
          );
          final conversation = await chat.createConversation(
            title: 'Selection test',
            assistantId: assistants.currentAssistantId,
          );
          await chat.addMessage(
            conversationId: conversation.id,
            role: 'user',
            content: 'Select this message',
          );
        });
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          // Composer disposal starts work in the fake-clock zone. Advance it
          // alongside real file/DB I/O until ChatService has flushed the draft.
          await _finishIo(tester, chat.close());
          settings.dispose();
          assistants.dispose();
          await tester.runAsync(() async {
            await harness.close();
            await root.delete(recursive: true);
          });
          PathProviderPlatform.instance = oldPaths;
        });

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: settings),
              ChangeNotifierProvider.value(value: assistants),
              ChangeNotifierProvider.value(value: chat),
              ChangeNotifierProvider(create: (_) => WorkspaceRuntimeProvider()),
              ChangeNotifierProvider(
                create: (_) => WorkspaceProvider(
                  store: ExtensionEntityStore(harness.database),
                ),
              ),
              ChangeNotifierProvider(create: (_) => AsrProvider()),
              ChangeNotifierProvider(
                create: (_) => UserProvider(preferences: harness.preferences),
              ),
              ChangeNotifierProvider(
                create: (_) => BackupReminderProvider(
                  preferences: harness.preferences,
                  autoLoad: false,
                ),
              ),
              ChangeNotifierProvider(
                create: (_) => TagProvider(preferences: harness.preferences),
              ),
              ChangeNotifierProvider(create: (_) => UpdateProvider()),
              ChangeNotifierProvider(
                create: (_) => McpProvider(preferences: harness.preferences),
              ),
              ChangeNotifierProvider(
                create: (_) => ConversationSearchController(
                  chatService: chat,
                  assistantProvider: assistants,
                  businessPreferences: harness.preferences,
                ),
              ),
              ChangeNotifierProvider(
                create: (_) =>
                    QuickPhraseProvider(preferences: harness.preferences),
              ),
              ChangeNotifierProvider(
                create: (_) => InstructionInjectionProvider(
                  preferences: harness.preferences,
                ),
              ),
              ChangeNotifierProvider(
                create: (_) =>
                    WorldBookProvider(preferences: harness.preferences),
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: defaultTargetPlatform == TargetPlatform.android
                  ? const HomePage()
                  : const DesktopHomePage(),
            ),
          ),
        );
        for (var i = 0; i < 50; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 50));
          final list = tester.widget<MessageListView>(
            find.byType(MessageListView),
          );
          if (list.messages.isNotEmpty && !list.isLoadingWindow) break;
        }
        await tester.pumpAndSettle();
        expect(
          find.byType(DesktopSettingsPage, skipOffstage: false),
          findsNothing,
        );
        expect(
          find.byType(DesktopTranslatePage, skipOffstage: false),
          findsNothing,
        );
        final list = tester.widget<MessageListView>(
          find.byType(MessageListView),
        );
        expect(list.messages, hasLength(1));
        list.onSelectMessages!(0, list.messages);
        await tester.pumpAndSettle();
        expect(find.byType(ChatSelectionAppBar), findsOneWidget);

        Set<String> selectedIds() => Set.of(
          tester
              .widget<MessageListView>(find.byType(MessageListView))
              .selectedItems,
        );
        final selected = selectedIds();
        expect(selected, {list.messages.single.id});
        expect(find.text('Share'), findsOneWidget);
        expect(find.text('Delete'), findsOneWidget);

        Future<void> openExport() async {
          await tester.tap(find.text('Share'));
          await _pumpUntil(
            tester,
            () => find.text('Export Format').evaluate().isNotEmpty,
          );
        }

        await openExport();
        if (defaultTargetPlatform != TargetPlatform.android) {
          expect(find.byType(Dialog), findsOneWidget);
          expect(find.byType(BottomSheet), findsNothing);
        } else {
          expect(find.byType(BottomSheet), findsOneWidget);
        }
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(selectedIds(), selected);
        expect(find.byType(ChatSelectionAppBar), findsOneWidget);

        for (final format in ['Markdown', 'Plain Text']) {
          await openExport();
          final priorSaves = picker.extensions.length;
          await tester.tap(find.text(format));
          await _pumpUntil(tester, () => picker.extensions.length > priorSaves);
          expect(selectedIds(), selected);
          expect(find.byType(ChatSelectionAppBar), findsOneWidget);
        }
        expect(picker.extensions, ['md', 'txt']);
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
        expect(selectedIds(), selected);
        expect(find.byType(ChatSelectionAppBar), findsOneWidget);
        expect(tester.takeException(), isNull);

        final pageState = tester.state(find.byType(HomePage));
        if (defaultTargetPlatform == TargetPlatform.android) {
          final drawer = tester
              .widget<InteractiveDrawer>(find.byType(InteractiveDrawer))
              .controller!;
          await drawer.open();
          await tester.pumpAndSettle();
          final l10n = AppLocalizations.of(
            tester.element(find.byType(HomePage)),
          )!;
          await tester.tap(find.text(l10n.conversationSearchHint));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          final keyboard = tester.testTextInput;
          expect(keyboard.isVisible, isTrue);
          final afterOpen = keyboard.log.length;
          await tester.pumpAndSettle();
          final field = tester.widget<EditableText>(find.byType(EditableText));
          expect(field.focusNode.hasPrimaryFocus, isTrue);
          expect(keyboard.isVisible, isTrue);
          expect(
            keyboard.log.skip(afterOpen).map((call) => call.method),
            isNot(contains('TextInput.hide')),
          );
          await tester.tap(find.text(l10n.conversationSearchCancel));
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(drawer.isClosed, isTrue);
          expect(find.byType(ChatSelectionAppBar), findsOneWidget);
          await drawer.open();
          await tester.pumpAndSettle();
          tester.view.physicalSize = const Size(1100, 800);
          await tester.pumpAndSettle();
          expect(drawer.isOpen, isTrue);
        } else {
          expect(find.byType(HomeDesktopScaffold), findsOneWidget);
          final panelState = tester.state(find.byType(DesktopSidePanel));
          final l10n = AppLocalizations.of(
            tester.element(find.byType(HomePage)),
          )!;
          await tester.dragFrom(
            Offset(
              defaultTargetPlatform == TargetPlatform.windows ? 170 : 300,
              20,
            ),
            const Offset(30, 0),
          );
          await tester.pumpAndSettle();
          expect(windowCalls, contains('startDragging'));
          HotkeyEventBus.instance.fire(HotkeyAction.openSettings);
          await tester.pumpAndSettle();
          expect(find.byType(DesktopSettingsPage), findsOneWidget);
          final settingsState = tester.state(find.byType(DesktopSettingsPage));
          final chat = find.byType(HomePage, skipOffstage: false);
          expect(TickerMode.valuesOf(tester.element(chat)).enabled, isFalse);
          await tester.tap(
            find.byKey(const ValueKey('desktop-navigation-menu')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip(l10n.desktopNavChatTooltip));
          await tester.pumpAndSettle();
          expect(
            tester.state(find.byType(DesktopSettingsPage, skipOffstage: false)),
            same(settingsState),
          );
          expect(TickerMode.valuesOf(tester.element(chat)).enabled, isTrue);
          ChatActionBus.instance.fire(ChatAction.toggleLeftPanelTopics);
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<HomeDesktopScaffold>(find.byType(HomeDesktopScaffold))
                .tabletSidebarOpen,
            isTrue,
          );
          for (final width in [1100.0, 360.0]) {
            tester.view.physicalSize = Size(width, 640);
            await tester.pumpAndSettle();
            if (width == 1100 &&
                !tester
                    .widget<HomeDesktopScaffold>(
                      find.byType(HomeDesktopScaffold),
                    )
                    .tabletSidebarOpen) {
              ChatActionBus.instance.fire(ChatAction.toggleLeftPanelTopics);
              await tester.pumpAndSettle();
            }
            expect(
              tester.state(find.byType(DesktopSidePanel)),
              same(panelState),
            );
            expect(tester.state(find.byType(HomePage)), same(pageState));
            expect(tester.takeException(), isNull);
          }
        }
        expect(find.byType(HomeDesktopScaffold), findsOneWidget);
        expect(find.byType(InteractiveDrawer), findsNothing);
        if (defaultTargetPlatform != TargetPlatform.android) {
          tester
              .widget<ChatSelectionAppBar>(find.byType(ChatSelectionAppBar))
              .onClose();
          await tester.pumpAndSettle();
          final l10n = AppLocalizations.of(
            tester.element(find.byType(HomePage)),
          )!;
          final wideSidebarPreference = settings.desktopSidebarOpen;
          await tester.tap(
            find.byKey(const ValueKey('desktop-navigation-menu')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip(l10n.desktopNavGlobalSearchTooltip));
          await tester.pumpAndSettle();
          HomeDesktopScaffold scaffold() => tester.widget<HomeDesktopScaffold>(
            find.byType(HomeDesktopScaffold),
          );
          BuildContext sidebarContext() => tester.element(
            find.descendant(
              of: find.byKey(const ValueKey('desktop-chat-sidebar')),
              matching: find.byType(SideDrawer),
            ),
          );
          // Search opens as a panel over the chat and leaves the sidebar be.
          final searchField = find.byWidgetPredicate(
            (widget) =>
                widget is CupertinoTextField &&
                widget.placeholder == l10n.conversationSearchHint,
          );
          expect(searchField, findsOneWidget);
          await tester.enterText(searchField, 'retained search');
          final search = tester
              .element(searchField)
              .read<ConversationSearchController>();
          for (var i = 0; i < 100 && !search.settled; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await tester.pump(const Duration(milliseconds: 50));
          }
          expect(search.settled, isTrue);
          for (final width in [1100.0, 360.0]) {
            tester.view.physicalSize = Size(width, 640);
            await tester.pumpAndSettle();
            expect(
              tester.widget<CupertinoTextField>(searchField).controller!.text,
              'retained search',
            );
            expect(tester.takeException(), isNull);
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(searchField, findsNothing);
          expect(search.hasQuery, isFalse);
          expect(settings.desktopSidebarOpen, wideSidebarPreference);
          await tester.tap(
            find.byKey(const ValueKey('desktop-navigation-menu')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip(l10n.desktopNavChatTooltip));
          await tester.pumpAndSettle();
          if (scaffold().tabletSidebarOpen) scaffold().onToggleSidebar();
          await tester.pumpAndSettle();
          expect(TickerMode.valuesOf(sidebarContext()).enabled, isFalse);
          final field = find
              .descendant(
                of: find.byType(ChatInputBar),
                matching: find.byType(TextField),
              )
              .first;
          await tester.enterText(field, 'Retained compact draft');
          for (final width in [1100.0, 360.0]) {
            tester.view.physicalSize = Size(width, 640);
            await tester.pumpAndSettle();
            expect(
              tester.widget<TextField>(field).controller!.text,
              'Retained compact draft',
            );
            expect(tester.takeException(), isNull);
          }
          final menu = find.byKey(const ValueKey('desktop-navigation-menu'));
          await tester.tap(menu);
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip(l10n.desktopNavTranslateTooltip));
          await tester.pumpAndSettle();
          expect(find.byType(DesktopTranslatePage), findsOneWidget);
          expect(find.byType(HomePage), findsNothing);
          await tester.tap(menu);
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip(l10n.desktopNavChatTooltip));
          await tester.pumpAndSettle();
          expect(tester.state(find.byType(HomePage)), same(pageState));
          expect(
            tester.widget<TextField>(field).controller!.text,
            'Retained compact draft',
          );
          return;
        }

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(ChatSelectionAppBar), findsNothing);
        expect(find.byType(ChatInputBar), findsOneWidget);
        expect(
          tester
              .widget<MessageListView>(find.byType(MessageListView))
              .selecting,
          isFalse,
        );
        expect(
          platformCalls.where((c) => c.method == 'SystemNavigator.pop'),
          isEmpty,
        );
        await tester.binding.handlePopRoute();
        expect(
          platformCalls.where((c) => c.method == 'SystemNavigator.pop'),
          hasLength(1),
        );
      },
      variant: TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.macOS,
        TargetPlatform.windows,
      }),
    );
  }
}
