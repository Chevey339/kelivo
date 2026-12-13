import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'dart:async';
import 'dart:io';

import 'package:Kelivo/desktop/workspace_dialog.dart';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/workspace_binding.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/environment_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/workspace_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/sandbox/environment_manager.dart';
import 'package:Kelivo/core/services/workspace/workspace_runtime.dart';
import 'package:Kelivo/core/services/workspace/workspace_binding_actions.dart';
import 'package:Kelivo/features/chat/widgets/tools_sheet_row.dart';
import 'package:Kelivo/features/chat/widgets/tool_permission_widgets.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/features/workspace/pages/workspace_files_page.dart';
import 'package:Kelivo/features/workspace/widgets/files/file_browser.dart';
import 'package:Kelivo/features/workspace/widgets/workspace_picker.dart';
import 'package:Kelivo/features/workspace/widgets/workspace_section.dart';
import 'package:Kelivo/features/workspace/widgets/workspace_default_notice.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/custom_bottom_sheet.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';

import '../../support/business_test_harness.dart';
import '../../support/file_browser_test_helpers.dart';

class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationCachePath() async => p.join(path, 'cache');

  @override
  Future<String?> getTemporaryPath() async => p.join(path, 'tmp');
}

class _FakeChatService extends ChatService {
  _FakeChatService(this.conversation);

  Conversation? conversation;
  bool failSave = false;
  Completer<void>? saveBarrier;
  final Map<String, Conversation> _conversations = <String, Conversation>{};

  @override
  List<Conversation> subtasksFor(
    String parentId, {
    String? messageId,
    String? callId,
  }) => _conversations.values
      .where((c) => c.extras['subagent']?['parent'] == parentId)
      .toList();

  void setConversation(Conversation? next) {
    conversation = next;
    if (next != null) {
      _conversations[next.id] = next;
    }
  }

  @override
  String? get currentConversationId => conversation?.id;

  @override
  Conversation? getConversation(String id) {
    return _conversations[id] ?? (conversation?.id == id ? conversation : null);
  }

  @override
  Future<void> updateConversationExtras(
    String conversationId,
    Map<String, dynamic> Function(Map<String, dynamic> current) update, {
    Conversation? expectedOwner,
  }) async {
    await saveBarrier?.future;
    if (failSave) throw StateError('disk full');
    final current = getConversation(conversationId);
    if (current == null) return;
    final next = current.copyWith(
      extras: update(Map<String, dynamic>.from(current.extras)),
    );
    _conversations[conversationId] = next;
    if (conversation?.id == conversationId) {
      conversation = next;
    }
    notifyListeners();
  }

  @override
  Future<Conversation> createDraftConversation({
    String? title,
    String? assistantId,
    bool temporary = false,
    bool reuseNewEntry = false,
  }) async {
    final draft = Conversation(
      title: title ?? 'New Chat',
      assistantId: assistantId,
    );
    setConversation(draft);
    notifyListeners();
    return draft;
  }
}

class _ConversationSwitchHarness extends StatefulWidget {
  const _ConversationSwitchHarness({
    required this.chat,
    required this.firstId,
    required this.secondId,
  });

  final _FakeChatService chat;
  final String firstId;
  final String secondId;

  @override
  State<_ConversationSwitchHarness> createState() =>
      _ConversationSwitchHarnessState();
}

class _ConversationSwitchHarnessState
    extends State<_ConversationSwitchHarness> {
  late String _conversationId;

  @override
  void initState() {
    super.initState();
    _conversationId = widget.firstId;
  }

  void _switchConversation() {
    setState(() => _conversationId = widget.secondId);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        WorkspaceSection(conversationId: _conversationId),
        TextButton(onPressed: _switchConversation, child: const Text('switch')),
      ],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late PathProviderPlatform previousPathProvider;
  late AppDatabase database;
  late WorkspaceProvider workspaces;
  late EnvironmentProvider environment;
  late SettingsProvider settings;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('kelivo_workspace_section_');
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1;').getSingle();
    workspaces = WorkspaceProvider(store: ExtensionEntityStore(database));
    await workspaces.loaded;
    settings = SettingsProvider(createBusinessTestPreferences());
    environment = EnvironmentProvider(
      preferences: createBusinessTestPreferences(),
    );
    await environment.loaded;
  });

  tearDown(() async {
    PathProviderPlatform.instance = previousPathProvider;
    await database.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  Future<AppLocalizations> pumpSection(
    WidgetTester tester, {
    required _FakeChatService chat,
    AssistantProvider? assistants,
    ToolApprovalService? approvals,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<WorkspaceProvider>.value(value: workspaces),
          ChangeNotifierProvider<ChatService>.value(value: chat),
          if (approvals != null)
            ChangeNotifierProvider<ToolApprovalService>.value(value: approvals),
          ChangeNotifierProvider<WorkspaceRuntimeProvider>(
            create: (_) => WorkspaceRuntimeProvider(),
          ),
          ChangeNotifierProvider<EnvironmentProvider>.value(value: environment),
          if (assistants != null)
            ChangeNotifierProvider<AssistantProvider>.value(value: assistants)
          else
            ChangeNotifierProvider(
              create: (_) => AssistantProvider(
                preferences: createBusinessTestPreferences(),
              ),
            ),
          Provider<EnvironmentManager?>.value(value: null),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AppSnackBarOverlay(
            child: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    WorkspaceSection(conversationId: chat.conversation?.id),
                    const SizedBox(height: 8),
                    ToolsSheetRow(
                      icon: Lucide.Layers,
                      label: 'Instruction injection',
                      trailing: const Icon(Lucide.ChevronRight, size: 18),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
  }

  /// An assistant named 'Coder', optionally defaulting to [defaultWorkspaceId].
  ///
  /// The provider is built inside [WidgetTester.runAsync]; loading it from the
  /// fake-async zone never completes.
  Future<(AssistantProvider, String)> createAssistant(
    WidgetTester tester, {
    String? defaultWorkspaceId,
  }) async {
    final created = await tester.runAsync(() async {
      final assistants = AssistantProvider(
        preferences: createBusinessTestPreferences(),
      );
      await assistants.loaded;
      final id = await assistants.addAssistant(name: 'Coder');
      if (defaultWorkspaceId != null) {
        await assistants.updateAssistant(
          assistants
              .getById(id)!
              .copyWith(defaultWorkspaceId: defaultWorkspaceId),
        );
      }
      return (assistants, id);
    });
    if (created == null) fail('assistant create failed');
    return created;
  }

  testWidgets('desktop workspace menu exposes environment without a sandbox', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      await pumpSection(tester, chat: _FakeChatService(null));
      expect(find.byKey(WorkspaceSection.environmentKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('desktop workspace launcher can create and bind a workspace', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final chat = _FakeChatService(Conversation(title: 'Desktop chat'));
    final anchor = GlobalKey();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider(
            create: (_) =>
                AssistantProvider(preferences: createBusinessTestPreferences()),
          ),
          ChangeNotifierProvider<WorkspaceProvider>.value(value: workspaces),
          ChangeNotifierProvider<ChatService>.value(value: chat),
          ChangeNotifierProvider(create: (_) => WorkspaceRuntimeProvider()),
          ChangeNotifierProvider<EnvironmentProvider>.value(value: environment),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: TextButton(
                  key: anchor,
                  onPressed: () => showDesktopWorkspaceDialog(
                    context,
                    conversationListenable: chat,
                    conversationId: () => chat.conversation?.id,
                  ),
                  child: const Text('workspace-launcher'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('workspace-launcher'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(WorkspaceSection.bindKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(WorkspaceSection.createKey));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Desktop project');
    await tester.pump();
    await tester.tap(find.text('Create').last);
    for (var i = 0; i < 80 && workspaces.workspaces.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(workspaces.workspaces.single.name, 'Desktop project');
    expect(
      WorkspaceBinding.fromExtras(chat.conversation!.extras).workspaceId,
      workspaces.workspaces.single.id,
    );
    expect(tester.takeException(), isNull);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('not-bound shows Bind row', (tester) async {
    final chat = _FakeChatService(Conversation(title: 'Chat'));
    final l10n = await pumpSection(tester, chat: chat);
    expect(find.byKey(WorkspaceSection.bindKey), findsOneWidget);
    expect(find.text(l10n.workspaceEntryBind), findsOneWidget);
    expect(find.byKey(WorkspaceSection.changeKey), findsNothing);
  });

  testWidgets('bound shows name plus Change and Unbind', (tester) async {
    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Alpha'),
    );
    if (workspace == null) fail('workspace create failed');
    final chat = _FakeChatService(
      Conversation(
        title: 'Chat',
        extras: WorkspaceBinding(
          workspaceId: workspace.id,
          cwd: 'src',
        ).applyTo({}),
      ),
    );
    final l10n = await pumpSection(tester, chat: chat);
    expect(find.byKey(WorkspaceSection.nameKey), findsOneWidget);
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.byKey(WorkspaceSection.filesKey), findsOneWidget);
    expect(find.byKey(WorkspaceSection.changeKey), findsOneWidget);
    expect(find.byKey(WorkspaceSection.unbindKey), findsOneWidget);
    expect(find.text(l10n.workspaceEntryChange), findsNothing);
    expect(find.text(l10n.workspaceEntryUnbind), findsNothing);
    expect(find.text(l10n.toolPermissionTitle), findsOneWidget);
    expect(find.text(l10n.toolPermissionRequestApprovalDesc), findsOneWidget);
    // Files rides on the name row as an icon button, and session skills live
    // in the ＋ sheet now.
    expect(find.text(l10n.workspaceEntryFiles), findsNothing);
    expect(find.text(l10n.workspaceEntrySessionSkills), findsNothing);
  });

  testWidgets('long-pressing the bound workspace opens its files page', (
    tester,
  ) async {
    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Alpha'),
    );
    if (workspace == null) fail('workspace create failed');
    final chat = _FakeChatService(
      Conversation(
        title: 'Chat',
        extras: WorkspaceBinding(workspaceId: workspace.id).applyTo({}),
      ),
    );
    await pumpSection(tester, chat: chat);
    await tester.longPress(find.byKey(WorkspaceSection.nameKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(WorkspaceFilesPage), findsOneWidget);
  });

  testWidgets('toolsUsed still opens the menu and confirms before unbind', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Used'),
    );
    if (workspace == null) fail('workspace create failed');
    final chat = _FakeChatService(
      Conversation(
        title: 'Chat',
        extras: WorkspaceBinding(
          workspaceId: workspace.id,
          toolsUsed: true,
        ).applyTo({}),
      ),
    );
    final l10n = await pumpSection(tester, chat: chat);
    await tester.ensureVisible(find.byKey(WorkspaceSection.nameKey));
    await tester.tap(find.byKey(WorkspaceSection.nameKey));
    await tester.pumpAndSettle();
    expect(find.text(l10n.workspaceEntryChange), findsOneWidget);
    expect(find.text(l10n.workspaceEntryUnbind), findsOneWidget);

    await tester.tap(find.text(l10n.workspaceEntryUnbind));
    await tester.pumpAndSettle();
    expect(find.text(l10n.workspaceEntryUnbindConfirmTitle), findsOneWidget);
    expect(find.text(l10n.workspaceEntryChangeConfirmBody), findsOneWidget);

    await tester.tap(find.text(l10n.workspaceFilesCancel));
    await tester.pumpAndSettle();
    expect(
      WorkspaceBinding.fromExtras(chat.conversation!.extras).isBound,
      isTrue,
    );

    await tester.tap(find.byKey(WorkspaceSection.nameKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.workspaceEntryUnbind));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('workspace-confirm-accept')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      WorkspaceBinding.fromExtras(chat.conversation!.extras).isBound,
      isFalse,
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'permission selector warns before granting the parent and subtasks full access',
    (tester) async {
      final workspace = await tester.runAsync(
        () => workspaces.create(name: 'Tools'),
      );
      if (workspace == null) fail('workspace create failed');
      final chat = _FakeChatService(
        Conversation(
          title: 'Chat',
          extras: WorkspaceBinding(workspaceId: workspace.id).applyTo({}),
        ),
      );
      final approvals = ToolApprovalService();
      addTearDown(approvals.dispose);
      final parent = chat.conversation!;
      final child = Conversation(
        title: 'Subtask',
        extras: WorkspaceBinding(workspaceId: workspace.id).applyTo({
          'subagent': {
            'parent': parent.id,
            'parentAssistant': parent.assistantId,
          },
        }),
      );
      chat.setConversation(child);
      chat.setConversation(parent);
      final pending = [
        for (final (callId, id) in [
          ('first', parent.id),
          ('second', parent.id),
          ('third', child.id),
        ])
          approvals.requestApproval(
            toolCallId: callId,
            toolName: 'shell',
            arguments: const {'command': 'ls'},
            conversationId: id,
            workspaceId: workspace.id,
          ),
      ];
      await pumpSection(tester, chat: chat, approvals: approvals);
      expect(
        ToolPermissionMode.fromExtras(chat.conversation!.extras) ==
            ToolPermissionMode.fullAccess,
        isFalse,
      );
      await tester.ensureVisible(find.byKey(WorkspaceSection.permissionKey));
      await tester.tap(find.byKey(WorkspaceSection.permissionKey));
      await tester.pumpAndSettle();
      final l = AppLocalizations.of(tester.element(find.text('Full access')))!;
      expect(find.text(l.toolApprovalFullAccessScope), findsOneWidget);
      await tester.tap(find.text('Full access'));
      await tester.pumpAndSettle();
      expect(
        ToolPermissionMode.fromExtras(chat.conversation!.extras) ==
            ToolPermissionMode.fullAccess,
        isTrue,
      );
      expect(approvals.hasPending, isFalse);
      for (final request in pending) {
        expect((await request).approved, isTrue);
      }
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(
        ToolPermissionMode.fromExtras(chat.conversation!.extras),
        ToolPermissionMode.requestApproval,
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 400));
    },
  );

  for (final reset in [false, true]) {
    testWidgets('permission undo survives closing its dialog (reset: $reset)', (
      tester,
    ) async {
      final chat = _FakeChatService(Conversation(title: 'Chat'));
      final approvals = ToolApprovalService();
      addTearDown(chat.dispose);
      addTearDown(approvals.dispose);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ChatService>.value(value: chat),
            ChangeNotifierProvider.value(value: approvals),
          ],
          child: MaterialApp(
            navigatorKey: nav,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AppSnackBarOverlay(
              child: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    child: const Text('open'),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        content: TextButton(
                          child: const Text('change'),
                          onPressed: () async {
                            if (reset) {
                              showToolPermissionReset(
                                dialogContext,
                                chat.conversation!.id,
                              );
                            } else {
                              await setToolPermissionFromUi(
                                dialogContext,
                                chat.conversation!.id,
                                ToolPermissionMode.fullAccess,
                              );
                            }
                            nav.currentState!.pop();
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('change'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(
        ToolPermissionMode.fromExtras(chat.conversation!.extras),
        reset
            ? ToolPermissionMode.fullAccess
            : ToolPermissionMode.requestApproval,
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('a superseded enable does not show an enabled notification', (
    tester,
  ) async {
    final chat = _FakeChatService(Conversation(title: 'Chat'))
      ..saveBarrier = Completer<void>();
    final approvals = ToolApprovalService();
    addTearDown(chat.dispose);
    addTearDown(approvals.dispose);
    await pumpSection(tester, chat: chat, approvals: approvals);
    final context = tester.element(find.byType(WorkspaceSection));
    final enabled = setToolPermissionFromUi(
      context,
      chat.conversation!.id,
      ToolPermissionMode.fullAccess,
    );
    final revoked = setToolPermissionFromUi(
      context,
      chat.conversation!.id,
      ToolPermissionMode.requestApproval,
    );
    await tester.pump();
    chat.saveBarrier!.complete();
    await tester.pumpAndSettle();
    expect(await enabled, isTrue);
    expect(await revoked, isTrue);
    expect(
      ToolPermissionMode.fromExtras(chat.conversation!.extras),
      ToolPermissionMode.requestApproval,
    );
    expect(find.text('Full access enabled for this chat'), findsNothing);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('permission save failure leaves pending calls waiting', (
    tester,
  ) async {
    final chat = _FakeChatService(Conversation(title: 'Chat'))..failSave = true;
    final approvals = ToolApprovalService();
    addTearDown(chat.dispose);
    addTearDown(approvals.dispose);
    final pending = approvals.requestApproval(
      toolCallId: 'tool',
      toolName: 'mcp',
      arguments: {},
      conversationId: chat.conversation!.id,
    );
    await pumpSection(tester, chat: chat, approvals: approvals);
    await tester.tap(find.byKey(WorkspaceSection.permissionKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Full access'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t save. Permission unchanged.'), findsOneWidget);
    expect(
      ToolPermissionMode.fromExtras(chat.conversation!.extras),
      ToolPermissionMode.requestApproval,
    );
    expect(approvals.hasPending, isTrue);
    approvals.cancelAll();
    expect((await pending).approved, isFalse);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('wide $platform keeps sandbox wording with enlarged text', (
      tester,
    ) async {
      final chat = _FakeChatService(
        Conversation(
          title: 'Chat',
          extras: ToolPermissionMode.fullAccess.applyTo({}),
        ),
      );
      addTearDown(chat.dispose);
      final l10n = await pumpSection(tester, chat: chat, textScale: 1.6);
      tester.view.physicalSize = const Size(1200, 800);
      await tester.pumpAndSettle();
      expect(
        find.text(l10n.toolPermissionFullAccessDescMobile),
        findsOneWidget,
      );
      expect(find.text(l10n.toolPermissionFullAccessDesc), findsNothing);
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('cwd folder picker sets a relative path', (tester) async {
    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Files'),
    );
    if (workspace == null) fail('workspace create failed');
    await tester.runAsync(() async {
      final root = await workspaces.hostRootFor(workspace);
      Directory(p.join(root, 'src')).createSync(recursive: true);
    });
    final chat = _FakeChatService(
      Conversation(
        title: 'Chat',
        extras: WorkspaceBinding(workspaceId: workspace.id).applyTo({}),
      ),
    );
    await pumpSection(tester, chat: chat);
    await tester.ensureVisible(find.byKey(WorkspaceSection.cwdKey));
    await tester.tap(find.byKey(WorkspaceSection.cwdKey));
    // Wait for the actual filesystem-backed picker, not a single event-loop turn.
    for (
      var i = 0;
      i < 80 && find.byType(FileBrowser).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 350));

    final browser = find.byType(FileBrowser);
    expect(browser, findsOneWidget);
    await waitForFileBrowserOperation(
      tester,
      tester.state<FileBrowserState>(browser).refreshEntries(),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    final srcItem = find.byKey(FileBrowser.itemKey('src'));
    await tester.ensureVisible(srcItem);
    await tester.pump();
    await tester.tap(srcItem);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await waitForFileBrowserOperation(
      tester,
      tester.state<FileBrowserState>(find.byType(FileBrowser)).refreshEntries(),
    );
    await tester.pump();

    await tester.ensureVisible(find.byKey(FileBrowser.pickDirectoryKey));
    await tester.tap(find.byKey(FileBrowser.pickDirectoryKey));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(WorkspaceBinding.fromExtras(chat.conversation!.extras).cwd, 'src');
  });

  testWidgets('workspace rows match tools-sheet row type and height', (
    tester,
  ) async {
    final chat = _FakeChatService(Conversation(title: 'Chat'));
    await pumpSection(tester, chat: chat);

    final bind = find.byKey(WorkspaceSection.bindKey);
    final injection = find.byWidgetPredicate(
      (widget) =>
          widget is ToolsSheetRow && widget.label == 'Instruction injection',
    );
    expect(tester.widget(bind), isA<ToolsSheetRow>());
    expect(tester.widget(injection), isA<ToolsSheetRow>());
    expect(tester.getSize(bind).height, 48);
    expect(tester.getSize(injection).height, 48);
    expect(
      find.descendant(
        of: find.byType(WorkspaceSection),
        matching: find.byWidgetPredicate(_isTiledIconWell),
      ),
      findsNothing,
    );
  });

  testWidgets('tapping the bound row offers change and destructive unbind', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Menu'),
    );
    if (workspace == null) fail('workspace create failed');
    final chat = _FakeChatService(
      Conversation(
        title: 'Chat',
        extras: WorkspaceBinding(workspaceId: workspace.id).applyTo({}),
      ),
    );
    final l10n = await pumpSection(tester, chat: chat);

    await tester.tap(find.byKey(WorkspaceSection.nameKey));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Menu'),
      ),
      findsOneWidget,
    );
    expect(find.text(l10n.workspaceEntrySetAssistantDefault), findsNothing);
    expect(find.text(l10n.workspaceEntryChange), findsOneWidget);
    final unbind = tester.widget<Text>(find.text(l10n.workspaceEntryUnbind));
    expect(
      unbind.style?.color,
      Theme.of(
        tester.element(find.text(l10n.workspaceEntryUnbind)),
      ).colorScheme.error,
    );
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('menu sets the bound workspace as the assistant default', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    // Saving the assistant needs real async turns, which would also deliver
    // the menu's haptic calls to a plugin tests don't have.
    const haptics = MethodChannel('haptic_feedback');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(haptics, (_) async => true);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(haptics, null),
    );

    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Desk'),
    );
    if (workspace == null) fail('workspace create failed');
    final (assistants, assistantId) = await createAssistant(tester);
    final chat = _FakeChatService(
      Conversation(
        title: 'Chat',
        assistantId: assistantId,
        extras: WorkspaceBinding(workspaceId: workspace.id).applyTo({}),
      ),
    );
    final l10n = await pumpSection(tester, chat: chat, assistants: assistants);

    await tester.tap(find.byKey(WorkspaceSection.nameKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.workspaceEntrySetAssistantDefault));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(assistants.getById(assistantId)!.defaultWorkspaceId, workspace.id);
    expect(
      find.text(l10n.workspaceBindingSetAssistantDefault('Coder')),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(WorkspaceSection.nameKey));
    await tester.pumpAndSettle();
    expect(find.text(l10n.workspaceEntrySetAssistantDefault), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('unbind clears only the conversation binding', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Desk'),
    );
    if (workspace == null) fail('workspace create failed');
    final (assistants, assistantId) = await createAssistant(
      tester,
      defaultWorkspaceId: workspace.id,
    );
    final chat = _FakeChatService(
      Conversation(
        title: 'Chat',
        assistantId: assistantId,
        extras: WorkspaceBinding(workspaceId: workspace.id).applyTo({}),
      ),
    );
    final l10n = await pumpSection(tester, chat: chat, assistants: assistants);

    await tester.tap(find.byKey(WorkspaceSection.nameKey));
    await tester.pumpAndSettle();
    expect(find.text(l10n.workspaceEntrySetAssistantDefault), findsNothing);
    await tester.tap(find.text(l10n.workspaceEntryUnbind));
    await tester.pumpAndSettle();

    expect(
      WorkspaceBinding.fromExtras(chat.conversation!.extras).isBound,
      isFalse,
    );
    expect(assistants.getById(assistantId)!.defaultWorkspaceId, workspace.id);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('first binding can undo the default without unbinding the chat', (
    tester,
  ) async {
    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Desk'),
    );
    if (workspace == null) fail('workspace create failed');
    final (assistants, assistantId) = await createAssistant(tester);
    final chat = _FakeChatService(
      Conversation(title: 'Chat', assistantId: assistantId),
    );
    final l10n = await pumpSection(tester, chat: chat, assistants: assistants);

    await tester.tap(find.byKey(WorkspaceSection.bindKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(WorkspaceSection.pickKey(workspace.id)));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      if (find
          .text(l10n.workspaceBindingRememberedDefault('Coder'))
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();
    expect(assistants.getById(assistantId)!.defaultWorkspaceId, workspace.id);
    expect(
      find.text(l10n.workspaceBindingRememberedDefault('Coder')),
      findsOneWidget,
    );
    await tester.tap(find.text(l10n.workspaceBindingUndoDefault));
    await tester.pumpAndSettle();
    expect(assistants.getById(assistantId)!.defaultWorkspaceId, isNull);
    expect(
      WorkspaceBinding.fromExtras(chat.conversation!.extras).workspaceId,
      workspace.id,
    );
    expect(
      await tester.runAsync(
        () => bindConversationWorkspace(
          chat,
          assistants: assistants,
          conversationId: chat.conversation!.id,
          workspace: workspace,
        ),
      ),
      isNull,
    );
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
  });

  testWidgets('old assistant suggestion sets the default only when tapped', (
    tester,
  ) async {
    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Desk'),
    );
    if (workspace == null) fail('workspace create failed');
    final (assistants, assistantId) = await createAssistant(tester);
    await tester.runAsync(
      () => assistants.updateAssistant(
        assistants
            .getById(assistantId)!
            .copyWith(defaultWorkspaceSetup: DefaultWorkspaceSetup.suggest),
      ),
    );
    final chat = _FakeChatService(
      Conversation(title: 'Chat', assistantId: assistantId),
    );
    final l10n = await pumpSection(tester, chat: chat, assistants: assistants);
    final notice = await tester.runAsync(
      () => bindConversationWorkspace(
        chat,
        assistants: assistants,
        conversationId: chat.conversation!.id,
        workspace: workspace,
      ),
    );
    showWorkspaceDefaultNotice(
      tester.element(find.byType(Scaffold)),
      notice: notice,
      workspaceId: workspace.id,
    );
    await tester.pumpAndSettle();
    expect(assistants.getById(assistantId)!.defaultWorkspaceId, isNull);
    expect(
      find.text(l10n.workspaceBindingSuggestDefault('Coder')),
      findsOneWidget,
    );
    await tester.tap(find.text(l10n.workspaceBindingUseAsDefault));
    await tester.pumpAndSettle();
    expect(assistants.getById(assistantId)!.defaultWorkspaceId, workspace.id);
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
  });

  for (final setup in [
    DefaultWorkspaceSetup.automatic,
    DefaultWorkspaceSetup.suggest,
  ]) {
    for (final changeBeforeNotice in [false, true]) {
      testWidgets(
        '$setup toast survives search changes ${changeBeforeNotice ? 'before' : 'after'} display',
        (tester) async {
          final workspace = await tester.runAsync(
            () => workspaces.create(name: 'Desk'),
          );
          if (workspace == null) fail('workspace create failed');
          final (assistants, assistantId) = await createAssistant(tester);
          await tester.runAsync(() async {
            await assistants.setCurrentAssistant(assistantId);
            await assistants.updateAssistant(
              assistants
                  .getById(assistantId)!
                  .copyWith(defaultWorkspaceSetup: setup),
            );
          });
          final chat = _FakeChatService(
            Conversation(title: 'Chat', assistantId: assistantId),
          );
          final l10n = await pumpSection(
            tester,
            chat: chat,
            assistants: assistants,
          );
          final notice = await tester.runAsync(
            () => bindConversationWorkspace(
              chat,
              assistants: assistants,
              conversationId: chat.conversation!.id,
              workspace: workspace,
            ),
          );
          if (changeBeforeNotice) {
            await tester.runAsync(
              () => assistants.setSearchEnabledForCurrentAssistant(true),
            );
          }
          showWorkspaceDefaultNotice(
            tester.element(find.byType(Scaffold)),
            notice: notice,
            workspaceId: workspace.id,
          );
          await tester.pumpAndSettle();
          if (!changeBeforeNotice) {
            await tester.runAsync(
              () => assistants.setSearchEnabledForCurrentAssistant(true),
            );
          }
          final remembered = setup == DefaultWorkspaceSetup.automatic;
          final action = find.text(
            remembered
                ? l10n.workspaceBindingUndoDefault
                : l10n.workspaceBindingUseAsDefault,
          );
          final actionVisible = action.evaluate().isNotEmpty;
          if (actionVisible) {
            await tester.tap(action);
            await tester.pumpAndSettle();
          }
          await tester.pump(const Duration(seconds: 9));
          await tester.pumpAndSettle();

          expect(actionVisible, isTrue);
          final current = assistants.getById(assistantId)!;
          expect(current.defaultWorkspaceId, remembered ? null : workspace.id);
          expect(current.searchEnabled, isTrue);
          expect(
            WorkspaceBinding.fromExtras(chat.conversation!.extras).workspaceId,
            workspace.id,
          );
        },
      );
    }

    testWidgets('stale $setup toast cannot overwrite an explicit choice', (
      tester,
    ) async {
      final workspace = await tester.runAsync(
        () => workspaces.create(name: 'Desk'),
      );
      if (workspace == null) fail('workspace create failed');
      final (assistants, assistantId) = await createAssistant(tester);
      await tester.runAsync(
        () => assistants.updateAssistant(
          assistants
              .getById(assistantId)!
              .copyWith(defaultWorkspaceSetup: setup),
        ),
      );
      final chat = _FakeChatService(
        Conversation(title: 'Chat', assistantId: assistantId),
      );
      final l10n = await pumpSection(
        tester,
        chat: chat,
        assistants: assistants,
      );
      final notice = await tester.runAsync(
        () => bindConversationWorkspace(
          chat,
          assistants: assistants,
          conversationId: chat.conversation!.id,
          workspace: workspace,
        ),
      );
      showWorkspaceDefaultNotice(
        tester.element(find.byType(Scaffold)),
        notice: notice,
        workspaceId: workspace.id,
      );
      await tester.pumpAndSettle();
      final remembered = setup == DefaultWorkspaceSetup.automatic;
      await tester.runAsync(
        () => assistants.updateAssistant(
          assistants
              .getById(assistantId)!
              .copyWith(
                defaultWorkspaceId: remembered ? workspace.id : null,
                clearDefaultWorkspaceId: !remembered,
              ),
        ),
      );
      await tester.tap(
        find.text(
          remembered
              ? l10n.workspaceBindingUndoDefault
              : l10n.workspaceBindingUseAsDefault,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        assistants.getById(assistantId)!.defaultWorkspaceId,
        remembered ? workspace.id : null,
      );
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('follows conversation id changes after local draft was created', (
    tester,
  ) async {
    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Inherited'),
    );
    if (workspace == null) fail('workspace create failed');

    final first = Conversation(title: 'First');
    final second = Conversation(
      title: 'Second',
      extras: WorkspaceBinding(
        workspaceId: workspace.id,
        cwd: 'src',
      ).applyTo({}),
    );
    final chat = _FakeChatService(first)
      ..setConversation(first)
      ..setConversation(second);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<WorkspaceProvider>.value(value: workspaces),
          ChangeNotifierProvider<ChatService>.value(value: chat),
          ChangeNotifierProvider<WorkspaceRuntimeProvider>(
            create: (_) => WorkspaceRuntimeProvider(),
          ),
          ChangeNotifierProvider<EnvironmentProvider>.value(value: environment),
          ChangeNotifierProvider(
            create: (_) =>
                AssistantProvider(preferences: createBusinessTestPreferences()),
          ),
          Provider<EnvironmentManager?>.value(value: null),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AppSnackBarOverlay(
            child: Scaffold(
              body: _ConversationSwitchHarness(
                chat: chat,
                firstId: first.id,
                secondId: second.id,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(WorkspaceSection.bindKey), findsOneWidget);
    expect(find.text('Inherited'), findsNothing);

    await tester.tap(find.text('switch'));
    await tester.pump();

    expect(find.byKey(WorkspaceSection.bindKey), findsNothing);
    expect(find.text('Inherited'), findsOneWidget);
  });

  testWidgets(
    'closing files opened from a more sheet does not leave a blocking barrier',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      final workspace = await tester.runAsync(
        () => workspaces.create(name: 'Files'),
      );
      if (workspace == null) fail('workspace create failed');
      final chat = _FakeChatService(
        Conversation(
          title: 'Chat',
          extras: WorkspaceBinding(workspaceId: workspace.id).applyTo({}),
        ),
      );
      var homeTaps = 0;
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ChangeNotifierProvider<WorkspaceProvider>.value(value: workspaces),
            ChangeNotifierProvider<ChatService>.value(value: chat),
            ChangeNotifierProvider<WorkspaceRuntimeProvider>(
              create: (_) => WorkspaceRuntimeProvider(),
            ),
            ChangeNotifierProvider<EnvironmentProvider>.value(
              value: environment,
            ),
            ChangeNotifierProvider(
              create: (_) => AssistantProvider(
                preferences: createBusinessTestPreferences(),
              ),
            ),
            Provider<EnvironmentManager?>.value(value: null),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) {
                return Scaffold(
                  body: Column(
                    children: [
                      TextButton(
                        onPressed: () => homeTaps++,
                        child: const Text('home-tap'),
                      ),
                      TextButton(
                        onPressed: () {
                          showModalBottomSheet<void>(
                            context: context,
                            builder: (ctx) => WorkspaceSection(
                              conversationId: chat.conversation!.id,
                              onClose: () => Navigator.of(ctx).maybePop(),
                            ),
                          );
                        },
                        child: const Text('open-more'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('open-more'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(WorkspaceSection.filesKey));
      // The files panel shows a loading spinner, so pumpAndSettle never ends.
      // Wait until the close control has finished the enter animation and is
      // actually on-screen; the widget is in the tree from the first frame
      // while the panel is still translated below the viewport.
      final viewSize = tester.view.physicalSize / tester.view.devicePixelRatio;
      var closeOnScreen = false;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        final close = find.byKey(CustomBottomSheet.closeButtonKey);
        if (close.evaluate().isEmpty) continue;
        final center = tester.getCenter(close);
        if (center.dy >= 0 && center.dy < viewSize.height) {
          closeOnScreen = true;
          break;
        }
      }
      expect(closeOnScreen, isTrue);

      await tester.tap(find.byKey(CustomBottomSheet.closeButtonKey));
      await tester.pump();
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byKey(CustomBottomSheet.closeButtonKey).evaluate().isEmpty) {
          break;
        }
      }
      expect(find.byKey(CustomBottomSheet.closeButtonKey), findsNothing);

      await tester.tap(find.text('home-tap'));
      await tester.pump();
      expect(homeTaps, 1);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('picker returns the chosen workspace id', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final workspace = await tester.runAsync(
      () => workspaces.create(name: 'Picked'),
    );
    if (workspace == null) fail('workspace create failed');
    final chat = _FakeChatService(Conversation(title: 'Chat'));
    await pumpSection(tester, chat: chat);
    final hostContext = tester.element(find.byType(Scaffold));

    final future = pickWorkspaceForConversation(hostContext);
    await tester.pumpAndSettle();
    expect(find.byKey(WorkspaceSection.pickKey(workspace.id)), findsOneWidget);
    await tester.tap(find.byKey(WorkspaceSection.pickKey(workspace.id)));
    await tester.pumpAndSettle();
    expect((await future)?.id, workspace.id);
    debugDefaultTargetPlatformOverride = null;
  });
}

bool _isTiledIconWell(Widget widget) {
  if (widget is! Container) return false;
  final decoration = widget.decoration;
  if (decoration is! BoxDecoration || decoration.color == null) return false;
  final constraints = widget.constraints;
  return constraints != null &&
      constraints.maxWidth == 36 &&
      constraints.maxHeight == 36;
}
