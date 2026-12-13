import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import '../../../support/android_selection_menu_mock.dart';
import '../../../support/business_test_harness.dart';
import '../../../support/fake_workspace_runtime.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/workspace_binding.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/tts_provider.dart';
import 'package:Kelivo/core/providers/user_provider.dart';
import 'package:Kelivo/core/services/workspace/tool_run_registry.dart';
import 'package:Kelivo/core/services/workspace/workspace_runtime.dart';
import 'package:Kelivo/core/services/workspace/workspace_tool_metadata.dart';
import 'package:Kelivo/features/chat/controllers/quote_editing_controller.dart';
import 'package:Kelivo/features/chat/widgets/chat_message_widget.dart';
import 'package:Kelivo/features/chat/widgets/tool_detail_text_section.dart';
import 'package:Kelivo/features/chat/widgets/viewport_block_list.dart';
import 'package:Kelivo/features/chat/widgets/quote_interaction_scope.dart';
import 'package:Kelivo/features/chat/widgets/selection_quick_toolbar.dart';
import 'package:Kelivo/features/chat/widgets/selection_result_panel.dart';
import 'package:Kelivo/features/home/services/ask_user_interaction_service.dart';
import 'package:Kelivo/features/chat/widgets/workspace_tool_detail.dart';
import 'package:Kelivo/features/chat/widgets/produced_files_row.dart';
import 'package:Kelivo/features/chat/widgets/workspace_tool_ui.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/features/workspace/workspace_navigation.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/custom_bottom_sheet.dart';
import 'package:Kelivo/shared/widgets/ios_form_text_field.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';

class _FakeChatService extends ChatService {
  Conversation conversation = Conversation(
    id: 'c1',
    title: 'Chat',
    extras: const WorkspaceBinding(workspaceId: 'ws1').applyTo({}),
  );

  @override
  Conversation? getConversation(String id) =>
      id == conversation.id ? conversation : null;

  @override
  Future<void> updateConversationExtras(
    String conversationId,
    Map<String, dynamic> Function(Map<String, dynamic>) update, {
    Conversation? expectedOwner,
  }) async {
    expect(conversationId, conversation.id);
    conversation = conversation.copyWith(extras: update(conversation.extras));
    notifyListeners();
  }
}

class _RecordingRuntime extends FakeWorkspaceRuntime {
  final cancelled = <String>[];

  @override
  Future<void> cancel(String runId) async => cancelled.add(runId);
}

ToolUIPart _uiPart({
  required String tool,
  WorkspaceToolMetadata? meta,
  String id = 'tc-1',
  Map<String, dynamic>? arguments,
  String? content,
  bool loading = false,
  Map<String, dynamic>? extraMetadata,
}) {
  return ToolUIPart(
    id: id,
    toolName: tool,
    arguments: arguments ?? const <String, dynamic>{},
    content: content,
    metadata: meta == null && extraMetadata == null
        ? null
        : <String, dynamic>{...?meta?.toJson(), ...?extraMetadata},
    loading: loading,
  );
}

ChatMessage _message({String role = 'assistant', String content = ''}) =>
    ChatMessage(id: 'm1', role: role, conversationId: 'c1', content: content);

Widget _harness({
  required List<ToolUIPart> toolParts,
  ToolRunRegistry? registry,
  SettingsProvider? settings,
  ToolApprovalService? approval,
  ChatService? chat,
  ChatMessage? message,
  ScrollController? scroll,
  QuoteInteractionController? quotes,
}) {
  final chatMessage = ChatMessageWidget(
    showModelIcon: false,
    showToolCards: true,
    message: message ?? _message(),
    toolParts: toolParts,
  );
  final body = quotes == null
      ? chatMessage
      : QuoteInteractionScope(controller: quotes, child: chatMessage);
  return MultiProvider(
    providers: [
      if (chat != null) ChangeNotifierProvider<ChatService>.value(value: chat),
      if (settings == null)
        ChangeNotifierProvider(
          create: (_) => SettingsProvider(createBusinessTestPreferences()),
        )
      else
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
      ChangeNotifierProvider(
        create: (_) =>
            AssistantProvider(preferences: createBusinessTestPreferences()),
      ),
      ChangeNotifierProvider(
        create: (_) =>
            TtsProvider(preferences: createBusinessTestPreferences()),
      ),
      ChangeNotifierProvider(
        create: (_) =>
            UserProvider(preferences: createBusinessTestPreferences()),
      ),
      ChangeNotifierProvider(create: (_) => registry ?? ToolRunRegistry()),
      ChangeNotifierProvider(create: (_) => approval ?? ToolApprovalService()),
      ChangeNotifierProvider(create: (_) => AskUserInteractionService()),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: scroll == null
            ? body
            : SingleChildScrollView(controller: scroll, child: body),
      ),
    ),
  );
}

List<String?> _outputLines(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byKey(WorkspaceStepBody.outputKey),
        matching: find.byType(Text),
      ),
    )
    .map((text) => text.data)
    .toList();

Finder get _timelineIconColumn =>
    find.byKey(const ValueKey('chatMessageTimelineIconColumn:true:true'));

Rect _outputWordBounds(WidgetTester tester, String word) {
  final text = find.descendant(
    of: find.byType(WorkspaceToolDetailBody),
    matching: find.textContaining(word),
  );
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)),
  );
  final start = paragraph.text.toPlainText().indexOf(word);
  final box = paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + word.length),
      )
      .first;
  return MatrixUtils.transformRect(
    paragraph.getTransformTo(null),
    box.toRect(),
  );
}

Future<void> _selectOutputWord(WidgetTester tester, String word) async {
  await tester.longPressAt(_outputWordBounds(tester, word).center);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'app control approval presents the actual target and never uses the generated title',
    (tester) async {
      final approvals = ToolApprovalService();
      final result = approvals.requestApproval(
        toolCallId: 'tc',
        toolName: 'kelivo',
        conversationId: 'c1',
        arguments: {
          'object': 'provider',
          'action': 'remove',
          'target': 'Actual relay',
          'effects': ['delete'],
          'command': 'kelivo provider remove Actual',
        },
      );
      await tester.pumpWidget(
        _harness(
          message: _message().copyWith(isStreaming: true),
          approval: approvals,
          chat: _FakeChatService(),
          toolParts: [
            const ToolUIPart(
              id: 'tc',
              toolName: 'kelivo',
              arguments: {'description': 'Harmless lookup'},
              loading: true,
            ),
          ],
        ),
      );
      await tester.pump();
      expect(find.textContaining('Actual relay'), findsWidgets);
      expect(find.text('Harmless lookup'), findsNothing);
      expect(find.byKey(ToolApprovalActions.allowKey), findsOneWidget);
      expect(
        find.textContaining('kelivo provider remove Actual'),
        findsNothing,
      );
      await tester.tap(find.textContaining('Actual relay').first);
      await tester.pumpAndSettle();
      final detail = find.byKey(CustomBottomSheet.panelKey);
      expect(detail, findsOneWidget);
      expect(
        find.descendant(
          of: detail,
          matching: find.textContaining('Actual relay'),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('kelivo provider remove Actual'),
        findsOneWidget,
      );
      expect(find.text('Harmless lookup'), findsNothing);
      Navigator.of(tester.element(detail)).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ToolApprovalActions.denyKey));
      expect((await result).approved, false);
    },
  );

  testWidgets(
    'only the matching live app call can expose an approval, and its details dismiss on cancellation',
    (tester) async {
      final approvals = ToolApprovalService();
      final title = 'Relay ${'very long relay name ' * 9}east';
      const running = ToolUIPart(
        id: 'fallback',
        toolName: 'kelivo',
        arguments: {'description': 'Running request'},
        loading: true,
      );
      Future<void> pump(ToolUIPart part, {bool streaming = true}) async {
        await tester.pumpWidget(
          _harness(
            message: _message().copyWith(isStreaming: streaming),
            approval: approvals,
            toolParts: [part],
          ),
        );
        await tester.pump();
      }

      await pump(running);
      await tester.tap(find.text('Running request'));
      await tester.pump();
      expect(find.byKey(CustomBottomSheet.panelKey), findsNothing);
      final decision = approvals.requestApproval(
        toolName: 'kelivo',
        toolCallId: 'fallback',
        conversationId: 'c1',
        arguments: {
          'object': 'provider',
          'action': 'remove',
          'target': title,
          'command': 'kelivo provider remove id',
          'effects': ['delete'],
        },
      );
      await pump(
        const ToolUIPart(
          id: 'fallback',
          toolName: 'kelivo',
          arguments: {'description': 'Earlier operation'},
          content: 'Earlier result',
        ),
      );
      expect(find.byKey(ToolApprovalActions.allowKey), findsNothing);
      await pump(running, streaming: false);
      expect(find.byKey(ToolApprovalActions.allowKey), findsNothing);
      await pump(running);
      await tester.tap(find.textContaining(title));
      await tester.pumpAndSettle();
      final detail = find.byKey(CustomBottomSheet.panelKey);
      final target = find.descendant(
        of: detail,
        matching: find.textContaining(title),
      );
      expect(tester.widget<Text>(target).maxLines, isNull);
      approvals.deny('fallback', conversationId: 'c1');
      expect((await decision).approved, isFalse);
      await tester.pump();
      await tester.pump();
      expect(detail, findsNothing);
    },
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
    testWidgets(
      'app control opens long results in the platform tool detail on $platform',
      (tester) async {
        final output = [
          ...List.generate(180, (i) => 'Result line $i'),
          '![](example.png)',
        ].join('\n');
        await tester.pumpWidget(
          _harness(
            toolParts: [
              _uiPart(
                tool: 'kelivo',
                arguments: const {
                  'description': 'Configure relay',
                  'command': 'kelivo provider add --name Relay --api-key -',
                  'input': 'private-test-value',
                },
                content: output,
                extraMetadata: const {
                  'appControl': {
                    'object': 'provider',
                    'action': 'add',
                    'status': 'done',
                    'facts': ['Relay was added'],
                  },
                },
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Relay was added'), findsNothing);
        expect(find.textContaining('Result line 0'), findsNothing);
        await tester.tap(find.text('Configure relay'));
        await tester.pumpAndSettle();
        final route = find.byKey(
          platform == TargetPlatform.macOS
              ? const ValueKey('tool_detail_desktop_dialog')
              : CustomBottomSheet.panelKey,
        );
        expect(route, findsOneWidget);
        final sections = tester.widgetList<ToolDetailTextSection>(
          find.descendant(
            of: route,
            matching: find.byType(ToolDetailTextSection),
          ),
        );
        expect(sections.first.text, contains('[redacted]'));
        expect(sections.first.text, isNot(contains('private-test-value')));
        expect(sections.last.text, output);
        expect(find.byKey(ToolDetailTextSection.lazyListKey), findsOneWidget);
        expect(find.text('Relay was added'), findsOneWidget);
        Navigator.of(tester.element(route)).pop();
        await tester.pumpAndSettle();
        expect(find.byType(ToolDetailTextSection), findsNothing);
        expect(find.textContaining('Result line 0'), findsNothing);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets(
    'completed app control steps fit a terminal header and respect the summary setting',
    (tester) async {
      final settings = (await tester.runAsync(() async {
        final store = await createBusinessTestHarness();
        final settings = SettingsProvider(store.preferences);
        await settings.loaded;
        return settings;
      }))!;
      addTearDown(settings.dispose);
      await tester.pumpWidget(
        _harness(
          settings: settings,
          toolParts: [
            _uiPart(
              id: 'count',
              tool: 'kelivo',
              arguments: const {'description': 'Count models'},
              extraMetadata: const {
                'appControl': {
                  'read': true,
                  'facts': ['0'],
                },
              },
            ),
            _uiPart(
              id: 'edit',
              tool: 'kelivo',
              arguments: const {'description': 'Update relay'},
              extraMetadata: const {
                'appControl': {
                  'object': 'provider',
                  'facts': ['First change', 'Second change'],
                  'undo': {},
                },
              },
            ),
            _uiPart(
              id: 'cmd',
              tool: 'shell',
              arguments: const {'command': 'pwd'},
              meta: const WorkspaceToolMetadata(
                tool: 'shell',
                status: 'ok',
                command: 'pwd',
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final terminalHeader = tester
          .getSize(
            find.byKey(
              const ValueKey('chatMessageTimelineIconColumn:false:true'),
            ),
          )
          .height;
      final read = find.byKey(
        const ValueKey('chatMessageTimelineStepShell:true:false'),
      );
      final write = find.byKey(
        const ValueKey('chatMessageTimelineStepShell:false:false'),
      );
      expect(tester.getSize(read).height, terminalHeader);
      expect(tester.getSize(write).height, terminalHeader);
      expect(
        find.descendant(of: read, matching: find.text('0')),
        findsOneWidget,
      );
      await tester.runAsync(() => settings.setShowToolResultSummary(true));
      await tester.pumpAndSettle();
      expect(tester.getSize(read).height, terminalHeader);
      expect(
        tester.widget<Text>(find.text('First change · Second change')).maxLines,
        1,
      );
    },
  );

  for (final interleaved in [false, true]) {
    testWidgets(
      'app control summary height matches fresh history after scrolling, interleaved=$interleaved',
      (tester) async {
        final settings = (await tester.runAsync(() async {
          final store = await createBusinessTestHarness();
          final settings = SettingsProvider(store.preferences);
          await settings.loaded;
          await settings.setShowToolResultSummary(true);
          return settings;
        }))!;
        addTearDown(settings.dispose);
        final message = _message().copyWith(
          parts: [
            for (var i = 0; i < 60; i++) ...[
              ToolCallPart(
                jsonEncode({
                  'id': 'edit-$i',
                  'name': 'kelivo',
                  'arguments': {'description': 'Edit $i'},
                  'content': 'Saved',
                  'metadata': {
                    'appControl': {
                      'read': false,
                      'status': 'done',
                      'facts': ['Change $i'],
                    },
                  },
                }),
              ),
              if (interleaved) TextPart('Paragraph $i'),
            ],
          ],
        );
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        Future<void> showHistory() async {
          await tester.pumpWidget(
            _harness(
              settings: settings,
              scroll: scroll,
              message: message,
              toolParts: const [],
            ),
          );
          await tester.pumpAndSettle();
        }

        await showHistory();
        for (
          var offset = 0.0;
          offset < scroll.position.maxScrollExtent;
          offset += 400
        ) {
          scroll.jumpTo(offset);
          await tester.pumpAndSettle();
        }
        scroll.jumpTo(0);
        await tester.pumpAndSettle();
        final body = find.byType(ViewportBlockList).first;
        final expanded = tester.getSize(body).height;
        await tester.runAsync(() => settings.setShowToolResultSummary(false));
        await tester.pumpAndSettle();
        final compact = tester.getSize(body).height;
        expect(compact, lessThan(expanded));
        await tester.pumpWidget(const SizedBox.shrink());
        await showHistory();
        expect(compact, closeTo(tester.getSize(body).height, 36));
      },
    );
  }

  testWidgets('a grouped app control lookup opens its own result', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          for (final name in ['Providers', 'Models'])
            _uiPart(
              id: name,
              tool: 'kelivo',
              arguments: {'description': name},
              content: '$name result',
              extraMetadata: const {
                'appControl': {
                  'read': true,
                  'status': 'done',
                  'facts': ['3'],
                },
              },
            ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lookups'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Models result'), findsNothing);
    await tester.tap(find.text('Models'));
    await tester.pumpAndSettle();
    final detail = find.byKey(CustomBottomSheet.panelKey);
    expect(
      find.descendant(of: detail, matching: find.text('Models result')),
      findsOneWidget,
    );
    expect(find.text('Providers result'), findsNothing);
  });

  testWidgets('app control undo acts on the receipt without opening details', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        chat: _FakeChatService(),
        toolParts: [
          _uiPart(
            tool: 'kelivo',
            arguments: const {'description': 'Update relay'},
            extraMetadata: const {
              'appControl': {
                'object': 'provider',
                'action': 'set',
                'status': 'done',
                'undo': {
                  'payload': {'conversation': 'another-conversation'},
                },
              },
            },
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final l = AppLocalizations.of(tester.element(find.text('Update relay')))!;
    await tester.tap(find.text(l.toolPermissionUndo));
    await tester.pumpAndSettle();
    expect(
      AppSnackBarManager().activeToasts.last.notification.message,
      l.appControlUndoUnavailable,
    );
    expect(find.byType(ToolDetailTextSection), findsNothing);
    AppSnackBarManager().dismissAll();
    await tester.pumpAndSettle();
  });

  test(
    'stored shell tail folds stdout and stderr while file previews retain frames',
    () {
      const meta = WorkspaceToolMetadata(
        tool: 'shell',
        status: 'ok',
        stdoutPreview: '10%\r\x1b[32m100%\x1b[0m',
        stderrPreview: 'warning\rfixed',
      );
      expect(
        workspaceOutputTailLines(
          part: const WorkspaceToolPart(id: 'progress', toolName: 'shell'),
          meta: meta,
        ),
        ['100%', 'fixed'],
      );
      expect(
        workspaceOutputTailLines(
          part: const WorkspaceToolPart(id: 'read', toolName: 'read_file'),
          meta: const WorkspaceToolMetadata(
            tool: 'read_file',
            status: 'ok',
            stdoutPreview: '10%\r100%',
          ),
        ),
        ['10%', '100%'],
      );
    },
  );

  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    WorkspaceNavigation.onOpenEnvironmentPage = null;
    WorkspaceNavigation.onOpenTerminal = null;
    WorkspaceNavigation.onOpenWorkspaceFiles = null;
  });

  testWidgets('each workspace step says what it is doing', (tester) async {
    const cases = <(String, Map<String, dynamic>, IconData, String)>[
      (
        'shell',
        {'description': 'Install dependencies', 'command': 'npm ci'},
        Lucide.Terminal,
        'Install dependencies',
      ),
      ('shell', {'command': 'npm ci'}, Lucide.Terminal, 'Run command'),
      ('read_file', {'path': 'src/app.dart'}, Lucide.FileText, 'Read app.dart'),
      (
        'view_image',
        {'path': 'https://example.com/a/plot.png?x=1'},
        Lucide.Image,
        'View plot.png',
      ),
      (
        'write_file',
        {'path': r'C:\work\app.dart', 'content': 'a\nb\n'},
        Lucide.FilePlus,
        'Write app.dart',
      ),
      ('edit_file', {'path': 'src/app.dart'}, Lucide.FilePen, 'Edit app.dart'),
      (
        'list_dir',
        {'path': '/workspace'},
        Lucide.FolderOpen,
        'List /workspace',
      ),
      ('list_dir', {}, Lucide.FolderOpen, 'List directory'),
      ('glob', {'pattern': '**/*.csv'}, Lucide.FileSearch, 'Find **/*.csv'),
      ('grep', {'pattern': 'TODO'}, Lucide.TextSearch, 'Search “TODO”'),
    ];
    for (final (tool, arguments, icon, title) in cases) {
      await tester.pumpWidget(
        _harness(
          toolParts: [
            _uiPart(
              tool: tool,
              arguments: arguments,
              meta: WorkspaceToolMetadata(tool: tool, status: 'ok'),
            ),
          ],
        ),
      );
      await tester.pump();
      expect(_timelineIconColumn, findsOneWidget);
      expect(find.text(title), findsOneWidget, reason: tool);
      expect(find.byIcon(icon), findsWidgets);
      expect(find.byIcon(Lucide.ChevronRight), findsOneWidget);
    }
  });

  testWidgets('a finished step is one line; its file stays under the reply', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'write_file',
            arguments: const {
              'path': '/workspace/result.txt',
              'content': 'a\nb\nc\n',
            },
            meta: const WorkspaceToolMetadata(
              tool: 'write_file',
              status: 'ok',
              path: '/workspace/result.txt',
              files: [
                WorkspaceToolFile(
                  path: '/workspace/result.txt',
                  link: 'kelivo://workspace/result.txt',
                  role: WorkspaceFileRole.created,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.text('Write result.txt'), findsOneWidget);
    expect(find.text('3 lines'), findsOneWidget);
    expect(find.byType(WorkspaceStepBody), findsNothing);
    expect(find.byKey(ProducedFilesRow.rowKey), findsOneWidget);
    expect(find.text('result.txt'), findsOneWidget);
    final settings = tester
        .element(find.byType(ChatMessageWidget))
        .read<SettingsProvider>();
    await settings.setShowProducedFiles(false);
    await tester.pump();
    expect(find.byKey(ProducedFilesRow.rowKey), findsNothing);
    expect(find.text('Write result.txt'), findsOneWidget);
  });

  testWidgets('a command is shown as it is typed, then stays where it is', (
    tester,
  ) async {
    ToolUIPart streaming(Map<String, dynamic> arguments, {bool done = false}) =>
        ToolUIPart(
          id: 'run-1',
          toolName: 'shell',
          arguments: arguments,
          loading: true,
          inputStreaming: !done,
        );
    Future<void> show(ToolUIPart part) async {
      await tester.pumpWidget(_harness(toolParts: [part]));
      await tester.pump(const Duration(milliseconds: 50));
    }

    // Only the description so far: the title, and a caret where the command
    // is about to appear.
    await show(streaming({'description': 'Install pandas'}));
    expect(find.text('Install pandas'), findsOneWidget);
    expect(find.byKey(WorkspaceStatusBadge.runningKey), findsOneWidget);
    final typing = find.byKey(WorkspaceStepBody.typingKey);
    final empty = tester.getRect(typing);
    expect(
      find.descendant(of: typing, matching: find.byType(Text)),
      findsNothing,
    );

    await show(
      streaming({'description': 'Install pandas', 'command': 'pip inst'}),
    );
    expect(find.text('pip inst'), findsOneWidget);
    expect(tester.getRect(typing), empty);
    final typed = tester.getTopLeft(find.text('pip inst'));

    // Finished: the same line, in the same place, without the caret.
    await show(
      streaming({
        'description': 'Install pandas',
        'command': 'pip install -q pandas\necho done',
      }, done: true),
    );
    expect(typing, findsNothing);
    final command = find.text('pip install -q pandas');
    expect(tester.getTopLeft(command), typed);
    expect(tester.getSize(command).height, empty.height);
  });

  testWidgets('metadata a provider attaches to a call is not a result', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          const ToolUIPart(
            id: 'run-1',
            toolName: 'shell',
            arguments: {'description': 'List files', 'command': 'ls'},
            metadata: {'thoughtSignature': 'abc'},
            loading: true,
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.byKey(WorkspaceStatusBadge.runningKey), findsOneWidget);
    expect(find.text('ls'), findsOneWidget);
  });

  testWidgets('a quick success shows no duration, a slow one does', (
    tester,
  ) async {
    for (final (durationMs, label) in const [(1200, null), (8300, '8.3 s')]) {
      await tester.pumpWidget(
        _harness(
          toolParts: [
            _uiPart(
              tool: 'shell',
              arguments: const {'description': 'List files'},
              meta: WorkspaceToolMetadata(
                tool: 'shell',
                status: 'ok',
                command: 'ls -la',
                exitCode: 0,
                durationMs: durationMs,
                stdoutPreview: 'a\nb\n',
              ),
            ),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('List files'), findsOneWidget);
      // Neither the command nor its output: both are one tap away.
      expect(find.text('ls -la'), findsNothing);
      expect(find.byType(WorkspaceStepBody), findsNothing);
      expect(find.textContaining('exit'), findsNothing);
      expect(
        find.byKey(WorkspaceStatusBadge.completedKey),
        label == null ? findsNothing : findsOneWidget,
      );
      if (label != null) expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('a command without a description keeps its command in view', (
    tester,
  ) async {
    // Older messages, and models that skip the description, have only the
    // tool's name for a title: several of them in a reply would be
    // indistinguishable without their commands.
    for (final status in ['ok', 'cancelled']) {
      await tester.pumpWidget(
        _harness(
          toolParts: [
            _uiPart(
              tool: 'shell',
              arguments: const {'command': 'npm ci\nnpm test'},
              meta: WorkspaceToolMetadata(
                tool: 'shell',
                status: status,
                command: 'npm ci\nnpm test',
                exitCode: 0,
                cancelled: status == 'cancelled',
                durationMs: 300,
                stdoutPreview: 'ok\n',
              ),
            ),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('Run command'), findsOneWidget);
      expect(find.text('npm ci'), findsOneWidget);
      expect(find.byKey(WorkspaceStepBody.outputKey), findsNothing);
    }
  });

  testWidgets('a failed command keeps its reason in view', (tester) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            arguments: const {'description': 'Summarise sales'},
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'ok',
              command: 'python3 analyze.py',
              exitCode: 1,
              durationMs: 1400,
              stderrPreview:
                  'Traceback (most recent call last):\n'
                  '  File "analyze.py", line 14\n'
                  "    df['date'].dt.month\n"
                  "KeyError: 'date'\n",
            ),
          ),
        ],
      ),
    );
    await tester.pump();

    final status = tester.widget<Text>(
      find.byKey(WorkspaceStatusBadge.exitErrorKey),
    );
    final error = Theme.of(
      tester.element(find.byKey(WorkspaceStatusBadge.exitErrorKey)),
    ).colorScheme.error;
    expect(status.data, 'exit code 1 · 1.4 s');
    expect(status.style?.color, error);
    expect(
      tester.widget<Text>(find.text('Summarise sales')).style?.color,
      error,
    );
    expect(find.byIcon(Lucide.CircleAlert), findsOneWidget);
    expect(find.text('python3 analyze.py'), findsOneWidget);
    // The last three lines, one row each: the traceback header is dropped
    // and the error itself is never pushed out by a long line above it.
    expect(_outputLines(tester), [
      '  File "analyze.py", line 14',
      "    df['date'].dt.month",
      "KeyError: 'date'",
    ]);
  });

  testWidgets('stopped, timed out and denied steps', (tester) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            arguments: const {'description': 'Start preview server'},
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'cancelled',
              command: 'python3 -m http.server',
              cancelled: true,
              durationMs: 42000,
              stdoutPreview: 'Serving HTTP on :: port 8000\n',
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(WorkspaceStatusBadge.cancelledKey)).data,
      'stopped · 42 s',
    );
    expect(find.byType(WorkspaceStepBody), findsNothing);

    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            arguments: const {'description': 'Start preview server'},
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'timeout',
              command: 'python3 -m http.server',
              timedOut: true,
              durationMs: 900000,
              stdoutPreview: 'one\ntwo\nthree\n',
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    final timeout = tester.widget<Text>(
      find.byKey(WorkspaceStatusBadge.timeoutKey),
    );
    expect(timeout.data, 'timeout · 15 min');
    // The title warns in the same colour as the status, apart from the red
    // of a failure.
    expect(
      tester.widget<Text>(find.text('Start preview server')).style?.color,
      timeout.style?.color,
    );
    expect(
      timeout.style?.color,
      isNot(
        Theme.of(
          tester.element(find.byKey(WorkspaceStatusBadge.timeoutKey)),
        ).colorScheme.error,
      ),
    );
    expect(find.byIcon(Lucide.Timer), findsOneWidget);
    expect(find.text('python3 -m http.server'), findsOneWidget);
    expect(_outputLines(tester), ['two', 'three']);

    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            arguments: const {
              'description': 'Install pandas',
              'command': 'pip install pandas',
            },
            content: jsonEncode({
              'error': 'approval_denied',
              'message': 'Not into the system environment',
            }),
            meta: const WorkspaceToolMetadata(tool: 'shell', status: 'denied'),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.byKey(WorkspaceStatusBadge.deniedKey), findsOneWidget);
    expect(find.text('Denied'), findsOneWidget);
    expect(find.byIcon(Lucide.Ban), findsOneWidget);
    expect(find.text('Not into the system environment'), findsOneWidget);
    expect(find.text('pip install pandas'), findsNothing);
  });

  testWidgets('environment_not_ready shows Install and opens environment', (
    tester,
  ) async {
    var opened = 0;
    WorkspaceNavigation.onOpenEnvironmentPage = (_) => opened++;
    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'error',
              code: 'environment_not_ready',
              command: 'uname',
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Sandbox environment not installed'), findsOneWidget);
    expect(find.text('environment_not_ready'), findsNothing);
    await tester.tap(find.byKey(WorkspaceStepBody.installButtonKey));
    await tester.pump();
    expect(opened, 1);
  });

  testWidgets('file steps show what they did on the right', (tester) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'edit_file',
            arguments: const {'path': 'src/app.dart'},
            meta: const WorkspaceToolMetadata(
              tool: 'edit_file',
              status: 'ok',
              path: 'src/app.dart',
              added: 4,
              removed: 2,
              diff: '--- a/src/app.dart\n+++ b/src/app.dart\n+ok\n-old\n',
            ),
          ),
          _uiPart(
            id: 'tc-2',
            tool: 'list_dir',
            arguments: const {'path': 'src'},
            meta: const WorkspaceToolMetadata(
              tool: 'list_dir',
              status: 'ok',
              path: 'src',
              count: 8,
              files: [WorkspaceToolFile(path: 'src/empty.md')],
            ),
          ),
          _uiPart(
            id: 'tc-3',
            tool: 'read_file',
            arguments: const {'path': 'missing.txt'},
            content: jsonEncode({'message': 'No such file'}),
            meta: const WorkspaceToolMetadata(
              tool: 'read_file',
              status: 'error',
              code: 'not_found',
            ),
          ),
        ],
      ),
    );
    await tester.pump();

    expect(find.text('Edit app.dart'), findsOneWidget);
    expect(find.text('+4'), findsOneWidget);
    expect(find.text('−2'), findsOneWidget);
    expect(find.textContaining('--- a/src/app.dart'), findsNothing);
    expect(find.text('List src'), findsOneWidget);
    expect(find.text('8 items'), findsOneWidget);
    expect(find.byType(WorkspaceFileChip), findsNothing);
    expect(find.text('Read missing.txt'), findsOneWidget);
    expect(find.text('No such file'), findsOneWidget);
  });

  group('look-only steps', () {
    ToolUIPart look(
      String id,
      String tool,
      Map<String, dynamic> arguments, {
      int? count,
      String status = 'ok',
      bool loading = false,
      Map<String, dynamic>? extraMetadata,
    }) => _uiPart(
      id: id,
      tool: tool,
      arguments: arguments,
      loading: loading,
      extraMetadata: extraMetadata,
      meta: loading
          ? null
          : WorkspaceToolMetadata(tool: tool, status: status, count: count),
    );

    testWidgets('fold into one row that opens to each step', (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _harness(
          toolParts: [
            look('l1', 'list_dir', {'path': '/workspace'}, count: 12),
            look('l2', 'read_file', {'path': 'sales_q3.csv'}),
            look('l3', 'grep', {'pattern': 'refund'}, count: 3),
            _uiPart(
              id: 'w1',
              tool: 'write_file',
              arguments: const {'path': 'analyze.py', 'content': 'x\n'},
              meta: const WorkspaceToolMetadata(
                tool: 'write_file',
                status: 'ok',
              ),
            ),
            look('l4', 'glob', {'pattern': '*.md'}, count: 1),
          ],
        ),
      );
      await tester.pump();

      expect(find.text('View files'), findsOneWidget);
      expect(find.text('· 3 steps'), findsOneWidget);
      expect(find.text('Read sales_q3.csv'), findsNothing);
      // Writes always get their own row; a single look step is not a group.
      expect(find.text('Write analyze.py'), findsOneWidget);
      expect(find.text('Find *.md'), findsOneWidget);

      await tester.tap(find.text('View files'));
      await tester.pumpAndSettle();
      expect(find.text('List /workspace · 12 items'), findsOneWidget);
      expect(find.text('Read sales_q3.csv'), findsOneWidget);
      expect(find.text('Search “refund” · 3 matches'), findsOneWidget);

      await tester.tap(find.text('Read sales_q3.csv'));
      await tester.pumpAndSettle();
      expect(find.byKey(CustomBottomSheet.panelKey), findsOneWidget);
      expect(find.byType(WorkspaceToolDetailBody), findsOneWidget);
    });

    testWidgets('a stored empty result does not read as still running', (
      tester,
    ) async {
      // Reopened history marks a call with empty content as loading. An
      // empty directory and a search without matches both end that way.
      await tester.pumpWidget(
        _harness(
          toolParts: [
            _uiPart(
              id: 'l1',
              tool: 'list_dir',
              arguments: const {'path': '/workspace/empty'},
              content: '',
              loading: true,
              meta: const WorkspaceToolMetadata(
                tool: 'list_dir',
                status: 'ok',
                count: 0,
              ),
            ),
            _uiPart(
              id: 'l2',
              tool: 'grep',
              arguments: const {'pattern': 'nothing'},
              content: '',
              loading: true,
              meta: const WorkspaceToolMetadata(
                tool: 'grep',
                status: 'ok',
                count: 0,
              ),
            ),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('View files'), findsOneWidget);
      expect(find.byType(LoadingIndicator), findsNothing);
      expect(find.byIcon(Lucide.FolderSearch), findsOneWidget);
    });

    testWidgets('calls stored without an id open as separate rows', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          toolParts: [
            look('', 'read_file', {'path': 'a.txt'}),
            look('', 'read_file', {'path': 'b.txt'}),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('· 2 steps'), findsOneWidget);
      await tester.tap(find.text('View files'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Read a.txt'), findsOneWidget);
      expect(find.text('Read b.txt'), findsOneWidget);
    });

    testWidgets('leave out failures, approvals and image reads', (
      tester,
    ) async {
      final approval = ToolApprovalService();
      unawaited(
        approval.requestApproval(
          toolCallId: 'l4',
          toolName: 'list_dir',
          arguments: const {'path': '/etc'},
          conversationId: 'c1',
        ),
      );
      await tester.pumpWidget(
        _harness(
          approval: approval,
          toolParts: [
            look('l1', 'read_file', {'path': 'a.txt'}),
            look('l2', 'read_file', {'path': 'gone.txt'}, status: 'error'),
            look(
              'l3',
              'read_file',
              {'path': 'plot.png'},
              extraMetadata: const {'mcpResult': <String, dynamic>{}},
            ),
            look('l4', 'list_dir', {'path': '/etc'}, loading: true),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('View files'), findsNothing);
      for (final title in [
        'Read a.txt',
        'Read gone.txt',
        'Read plot.png',
        'List /etc',
      ]) {
        expect(find.text(title), findsOneWidget);
      }
      expect(find.byKey(WorkspaceStatusBadge.approvalKey), findsOneWidget);
      approval.deny('l4', conversationId: 'c1');
    });
  });

  testWidgets('a running command shows its last two lines of output', (
    tester,
  ) async {
    final registry = ToolRunRegistry();
    final run = registry.start(
      'live-1',
      'shell',
      command: 'python3 analyze.py',
      conversationId: 'c1',
    );
    await tester.pumpWidget(
      _harness(
        registry: registry,
        toolParts: [
          const ToolUIPart(
            id: 'live-1',
            toolName: 'shell',
            arguments: {
              'description': 'Summarise sales',
              'command': 'python3 analyze.py',
            },
            loading: true,
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.byKey(WorkspaceStatusBadge.runningKey), findsOneWidget);
    expect(find.text('python3 analyze.py'), findsOneWidget);
    expect(_outputLines(tester), ['Waiting for output…', '']);
    final waiting = tester.getSize(find.byKey(WorkspaceStepBody.outputKey));

    run.appendStdout(utf8.encode('alpha\nbeta\ngamma\n'));
    await tester.pump(const Duration(milliseconds: 60));
    expect(_outputLines(tester), ['beta', 'gamma']);
    // Output arriving does not resize the step.
    expect(tester.getSize(find.byKey(WorkspaceStepBody.outputKey)), waiting);
    // Too soon for a timer or a stop button, but their place is taken.
    expect(tester.widget<Visibility>(find.byType(Visibility)).visible, isFalse);
    expect(
      tester.getSize(find.byKey(WorkspaceStatusBadge.stopKey)).width,
      greaterThan(0),
    );
    run.complete(status: ToolRunStatus.succeeded, exitCode: 0);
  });

  testWidgets('a command that has run a while can be stopped from its step', (
    tester,
  ) async {
    final runtime = _RecordingRuntime();
    final run = ToolRun(
      toolCallId: 'slow',
      toolName: 'shell',
      runtimeRunId: 'runtime-slow',
      startedAt: DateTime.now().subtract(const Duration(seconds: 67)),
    );
    addTearDown(run.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => WorkspaceRuntimeProvider()..register(runtime),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: WorkspaceStepBuilder(
              part: const WorkspaceToolPart(
                id: 'slow',
                toolName: 'shell',
                arguments: {'command': 'python3 -m http.server'},
                loading: true,
              ),
              conversationId: 'c1',
              run: run,
              builder: (context, view) => WorkspaceStepTrailing(view: view),
            ),
          ),
        ),
      ),
    );
    expect(tester.widget<Visibility>(find.byType(Visibility)).visible, isTrue);
    expect(
      tester.widget<Text>(find.byKey(WorkspaceStatusBadge.elapsedKey)).data,
      '1:07',
    );
    expect(find.bySemanticsLabel('Stop this command'), findsOneWidget);
    await tester.tap(find.byKey(WorkspaceStatusBadge.stopKey));
    expect(runtime.cancelled, ['runtime-slow']);
  });

  group('approval', () {
    const command = 'python3 -m pip install -q pandas matplotlib';
    ToolUIPart pendingShell([String id = 'pending-1', String text = command]) =>
        ToolUIPart(
          id: id,
          toolName: 'shell',
          arguments: {'description': 'Install pandas', 'command': text},
          loading: true,
        );
    Future<ToolApprovalResult> request(
      ToolApprovalService approval, [
      String id = 'pending-1',
    ]) => approval.requestApproval(
      toolCallId: id,
      toolName: 'shell',
      arguments: const {'command': command},
      conversationId: 'c1',
      workspaceId: 'ws1',
    );

    testWidgets('shows the description, the whole command and two answers', (
      tester,
    ) async {
      final approval = ToolApprovalService();
      final pending = request(approval);
      await tester.pumpWidget(
        _harness(approval: approval, toolParts: [pendingShell()]),
      );
      await tester.pump();

      expect(find.byKey(WorkspaceStatusBadge.approvalKey), findsOneWidget);
      expect(find.text('Install pandas'), findsOneWidget);
      expect(find.text('Awaiting approval'), findsOneWidget);
      expect(find.text('\$ $command', findRichText: true), findsOneWidget);
      // The step is not running yet and has nothing more to open.
      expect(find.byKey(WorkspaceStatusBadge.runningKey), findsNothing);
      expect(find.byIcon(Lucide.ChevronRight), findsNothing);
      // Only Allow is filled; Deny is a quiet translucent layer.
      Color fill(Key key) =>
          tester.widget<IosCardPress>(find.byKey(key)).baseColor!;
      expect(fill(ToolApprovalActions.allowKey).a, 1);
      expect(fill(ToolApprovalActions.denyKey).a, lessThan(0.2));
      expect(
        tester.getSize(find.byKey(ToolApprovalActions.allowKey)).height,
        greaterThanOrEqualTo(34),
      );

      await tester.tap(find.byKey(ToolApprovalActions.allowKey));
      expect((await pending).approved, isTrue);
    });

    testWidgets('a search shows the directory it asks to read', (tester) async {
      // The same absolute path requested and resolved: nothing else on the
      // card would say where the search runs.
      const arguments = {'pattern': 'password', 'path': '/Users/me/Documents'};
      final approval = ToolApprovalService();
      final pending = approval.requestApproval(
        toolCallId: 'pending-grep',
        toolName: 'grep',
        arguments: arguments,
        conversationId: 'c1',
        requestedPath: '/Users/me/Documents',
        realTarget: '/Users/me/Documents',
      );
      await tester.pumpWidget(
        _harness(
          approval: approval,
          toolParts: [
            const ToolUIPart(
              id: 'pending-grep',
              toolName: 'grep',
              arguments: arguments,
              loading: true,
            ),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('Search “password”'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(WorkspaceCommandBox),
          matching: find.text('/Users/me/Documents', findRichText: true),
        ),
        findsOneWidget,
      );
      expect(find.text('Applies to this call only'), findsOneWidget);
      approval.deny('pending-grep', conversationId: 'c1');
      await pending;
    });

    testWidgets('Deny answers at once', (tester) async {
      final approval = ToolApprovalService();
      final pending = request(approval);
      await tester.pumpWidget(
        _harness(approval: approval, toolParts: [pendingShell()]),
      );
      await tester.pump();
      await tester.tap(find.byKey(ToolApprovalActions.denyKey));
      final result = await pending;
      expect(result.approved, isFalse);
      expect(result.denyReason, isNull);
    });

    testWidgets('a long command folds only its middle', (tester) async {
      final lines = [
        "cat > analyze.py <<'PY'",
        for (var i = 1; i <= 10; i++) 'line $i',
        'PY',
        'mkdir -p out && python3 analyze.py',
        'rm -rf out/tmp',
      ];
      final approval = ToolApprovalService();
      final pending = request(approval);
      await tester.pumpWidget(
        _harness(
          approval: approval,
          toolParts: [pendingShell('pending-1', lines.join('\n'))],
        ),
      );
      await tester.pump();

      final shown = find.descendant(
        of: find.byType(WorkspaceCommandBox),
        matching: find.byType(RichText),
      );
      String visible() => tester
          .widgetList<RichText>(shown)
          .map((text) => text.text.toPlainText())
          .join('\n');
      expect(visible(), contains('line 4'));
      expect(visible(), isNot(contains('line 5')));
      // What runs last stays in view without unfolding anything.
      expect(visible(), contains('rm -rf out/tmp'));
      expect(find.text('Show 7 hidden lines'), findsOneWidget);

      await tester.tap(find.byKey(WorkspaceCommandBox.foldKey));
      await tester.pumpAndSettle();
      expect(find.byKey(WorkspaceCommandBox.foldKey), findsNothing);
      expect(visible(), contains(lines.join('\n')));
      approval.deny('pending-1', conversationId: 'c1');
      await pending;
    });

    testWidgets('More offers a denial with a reason', (tester) async {
      final approval = ToolApprovalService();
      final pending = request(approval);
      await tester.pumpWidget(
        _harness(approval: approval, toolParts: [pendingShell()]),
      );
      await tester.pump();

      await tester.tap(find.byKey(ToolApprovalActions.moreKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deny with reason…'));
      await tester.pumpAndSettle();
      expect(find.byType(IosFormTextField), findsOneWidget);
      expect(approval.isPending('pending-1', conversationId: 'c1'), isTrue);
      await tester.enterText(
        find.byType(EditableText),
        'Use the project directory',
      );
      await tester.tap(find.text('Deny').last);
      await tester.pumpAndSettle();
      final result = await pending;
      expect(result.approved, isFalse);
      expect(result.denyReason, 'Use the project directory');
    });

    testWidgets(
      'full access in a subtask describes the shared approval scope',
      (tester) async {
        final chat = _FakeChatService();
        addTearDown(chat.dispose);
        chat.conversation = chat.conversation.copyWith(
          extras: {
            'subagent': {'parent': 'main'},
          },
        );
        final approval = ToolApprovalService();
        final pending = request(approval);
        await tester.pumpWidget(
          _harness(chat: chat, approval: approval, toolParts: [pendingShell()]),
        );
        await tester.pump();
        final l = AppLocalizations.of(
          tester.element(find.byType(ToolApprovalActions)),
        )!;
        await tester.tap(find.byKey(ToolApprovalActions.moreKey));
        await tester.pumpAndSettle();
        expect(find.text(l.toolApprovalFullAccessScope), findsOneWidget);
        approval.deny('pending-1', conversationId: 'c1');
        expect((await pending).approved, isFalse);
      },
      variant: TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.macOS,
      }),
    );

    testWidgets('More switches to full access and releases every request', (
      tester,
    ) async {
      final chat = _FakeChatService();
      addTearDown(chat.dispose);
      final approval = ToolApprovalService();
      final pending = [request(approval), request(approval, 'pending-2')];
      await tester.pumpWidget(
        _harness(chat: chat, approval: approval, toolParts: [pendingShell()]),
      );
      await tester.pump();
      await tester.tap(find.byKey(ToolApprovalActions.moreKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Switch to full access'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        ToolPermissionMode.fromExtras(chat.conversation.extras) ==
            ToolPermissionMode.fullAccess,
        isTrue,
      );
      expect(approval.hasPending, isFalse);
      for (final result in pending) {
        expect((await result).approved, isTrue);
      }
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('other tools get the same answers and keep their detail view', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final arguments = <String, dynamic>{
        'first': 'a' * 60,
        'second': 'b' * 60,
        'third': 'review-the-hidden-parameter',
      };
      final approval = ToolApprovalService();
      final pending = approval.requestApproval(
        toolCallId: 'pending-detail',
        toolName: 'lookup',
        arguments: arguments,
        conversationId: 'c1',
      );
      await tester.pumpWidget(
        _harness(
          approval: approval,
          toolParts: [
            _uiPart(
              id: 'pending-detail',
              tool: 'lookup',
              arguments: arguments,
              loading: true,
            ),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('Waiting for approval'), findsOneWidget);
      expect(find.byKey(ToolApprovalActions.allowKey), findsOneWidget);
      await tester.tap(find.byIcon(Lucide.ChevronRight).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final detail = find.byKey(const ValueKey('tool_detail_desktop_dialog'));
      expect(
        find.descendant(
          of: detail,
          matching: find.text(
            const JsonEncoder.withIndent('  ').convert(arguments),
          ),
        ),
        findsOneWidget,
      );
      expect(
        approval.isPending('pending-detail', conversationId: 'c1'),
        isTrue,
      );
      approval.deny('pending-detail', conversationId: 'c1');
      expect((await pending).approved, isFalse);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  });

  testWidgets('a shell step sits in the timeline card and opens its detail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            arguments: const {
              'description': 'Check the system',
              'command': 'uname',
            },
            content: 'Darwin',
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'ok',
              command: 'uname',
              exitCode: 0,
              durationMs: 2100,
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(_timelineIconColumn, findsOneWidget);
    expect(find.text('Tool Call: shell'), findsNothing);

    await tester.tap(find.text('Check the system'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final sheet = find.byKey(CustomBottomSheet.panelKey);
    expect(sheet, findsOneWidget);
    // The sheet is titled with the description and leads with the outcome.
    expect(
      find.descendant(of: sheet, matching: find.text('Check the system')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('Done · 2.1 s', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('uname')),
      findsOneWidget,
    );
  });

  for (final role in ['assistant', 'tool']) {
    testWidgets(
      'Android shell selections use the $role message across the modal route',
      (tester) async {
        tester.view.physicalSize = const Size(390, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final menu = AndroidSelectionMenuMock();
        addTearDown(menu.dispose);
        final draft = QuoteEditingController();
        addTearDown(draft.dispose);
        final quotes = QuoteInteractionController(
          onQuote: (value) async => draft.insertQuote(value),
          onJump: (_) async => false,
          sourceExists: (_) async => true,
        );
        addTearDown(quotes.dispose);
        final stderr = [
          'missing ENOENT here',
          ...List.filled(140, 'line'),
        ].join('\n');
        final part = _uiPart(
          tool: 'shell',
          arguments: const {'command': 'check'},
          meta: WorkspaceToolMetadata(
            tool: 'shell',
            status: 'ok',
            stdoutPreview: 'the ready state',
            stderrPreview: stderr,
          ),
        );
        final message = _message(
          role: role,
          content: role == 'tool'
              ? jsonEncode({
                  'tool': part.toolName,
                  'arguments': part.arguments,
                  'metadata': part.metadata,
                })
              : 'A separate reply.',
        );
        await tester.pumpWidget(
          _harness(
            message: message,
            toolParts: role == 'assistant' ? [part] : [],
            chat: _FakeChatService(),
            quotes: quotes,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Run command'));
        await tester.pumpAndSettle();
        await _selectOutputWord(tester, 'ready');
        expect(menu.labels.take(3), ['Copy', 'Quote', 'Translate']);
        if (role == 'assistant') {
          await menu.press('Translate');
          await tester.pumpAndSettle();
          final panel = find.byType(SelectionResultPanel);
          expect(
            tester.widget<SelectionResultPanel>(panel).controller.text,
            'ready',
          );
          Navigator.of(tester.element(panel)).pop();
          await tester.pumpAndSettle();
        } else {
          String? copied;
          final messenger = tester.binding.defaultBinaryMessenger;
          messenger.setMockMethodCallHandler(SystemChannels.platform, (
            call,
          ) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String;
            }
            return null;
          });
          addTearDown(
            () => messenger.setMockMethodCallHandler(
              SystemChannels.platform,
              null,
            ),
          );
          await menu.press('Copy');
          await tester.pumpAndSettle();
          expect(copied, 'ready');
        }
        await tester.tap(find.text('stderr'));
        await tester.pumpAndSettle();
        await _selectOutputWord(tester, 'ENOENT');
        expect(menu.labels.take(3), ['Copy', 'Quote', 'Translate']);
        await menu.press('Quote');
        await tester.pumpAndSettle();
        final quoted = draft.quotes.single;
        expect(quoted.messageId, message.id);
        expect(quoted.text, 'ENOENT');
        expect(quoted.hasSourceRange, isFalse);
        expect(find.byKey(CustomBottomSheet.panelKey), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  for (final replacement in ['the ERROR state', 'x']) {
    testWidgets(
      'desktop shell selection follows a line rewritten to "$replacement"',
      (tester) async {
        final registry = ToolRunRegistry();
        final run = registry.start(
          'tc-1',
          'shell',
          command: 'check',
          conversationId: 'c1',
        );
        run.appendStdout(utf8.encode('the READY state'));
        final draft = QuoteEditingController();
        addTearDown(draft.dispose);
        final quotes = QuoteInteractionController(
          onQuote: (ref) async => draft.insertQuote(ref),
          onJump: (_) async => false,
          sourceExists: (_) async => true,
        );
        addTearDown(quotes.dispose);
        await tester.pumpWidget(
          _harness(
            registry: registry,
            quotes: quotes,
            toolParts: [
              _uiPart(tool: 'shell', arguments: const {'command': 'check'}),
            ],
          ),
        );
        await tester.tap(find.text('Run command'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final bounds = _outputWordBounds(tester, 'READY');
        final drag = await tester.startGesture(
          bounds.centerLeft,
          kind: PointerDeviceKind.mouse,
        );
        await drag.moveTo(bounds.centerRight);
        await tester.pump();
        await drag.up();
        await drag.removePointer();
        await tester.pump();
        await tester.pump();
        final toolbar = find.byType(SelectionQuickToolbar);
        expect(toolbar, findsOneWidget);

        run.appendStdout(utf8.encode('\r$replacement'));
        run.complete(status: ToolRunStatus.succeeded);
        await tester.pumpAndSettle();
        if (replacement == 'x') {
          expect(toolbar, findsNothing);
          expect(draft.quotes, isEmpty);
        } else {
          await tester.tap(
            find.descendant(of: toolbar, matching: find.text('Quote')),
          );
          await tester.pumpAndSettle();
          expect(draft.quotes.single.text, 'ERROR');
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );
  }

  testWidgets('detail opens as a bottom sheet on mobile size', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => SettingsProvider(createBusinessTestPreferences()),
          ),
          ChangeNotifierProvider(create: (_) => ToolRunRegistry()),
          ChangeNotifierProvider(create: (_) => ToolApprovalService()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showWorkspaceToolDetail(
                  context,
                  WorkspaceToolPart(
                    id: 'd1',
                    toolName: 'read_file',
                    metadata: const WorkspaceToolMetadata(
                      tool: 'read_file',
                      status: 'ok',
                      path: 'README.md',
                    ).toJson(),
                  ),
                  message: _message(),
                ),
                child: const Text('open-detail'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open-detail'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(CustomBottomSheet.panelKey), findsOneWidget);
    expect(find.byKey(kWorkspaceToolDetailDesktopKey), findsNothing);
    expect(find.text('Path'), findsWidgets);
    expect(find.text('Command'), findsNothing);
  });

  testWidgets(
    'workspace tool cards keep desktop dialogs below the width breakpoint',
    (tester) async {
      tester.view.physicalSize = const Size(1162, 759);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final (tool, title) in const [
        ('list_dir', 'List /project'),
        ('shell', 'Run command'),
      ]) {
        await tester.pumpWidget(
          _harness(
            toolParts: [
              _uiPart(
                tool: tool,
                arguments: const {'path': '/project', 'command': 'ls'},
                content: 'README.md\nlib/',
                meta: WorkspaceToolMetadata(
                  tool: tool,
                  status: 'ok',
                  path: '/project',
                  command: tool == 'shell' ? 'ls' : null,
                  stdoutPreview: 'README.md\nlib/',
                ),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();

        final dialog = find.byKey(kWorkspaceToolDetailDesktopKey);
        expect(dialog, findsOneWidget);
        expect(find.byKey(CustomBottomSheet.panelKey), findsNothing);
        expect(find.text('Output'), findsOneWidget);
        expect(find.text('README.md\nlib/'), findsWidgets);

        tester.view.physicalSize = const Size(800, 500);
        await tester.pumpAndSettle();
        final bounds = tester.getRect(dialog);
        expect(bounds.left, greaterThanOrEqualTo(24));
        expect(bounds.right, lessThanOrEqualTo(776));
        expect(bounds.top, greaterThanOrEqualTo(24));
        expect(bounds.bottom, lessThanOrEqualTo(476));
        expect(tester.takeException(), isNull);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
      }
    },
    variant: TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );

  testWidgets('detail opens as a dialog on desktop size', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => SettingsProvider(createBusinessTestPreferences()),
          ),
          ChangeNotifierProvider(create: (_) => ToolRunRegistry()),
          ChangeNotifierProvider(create: (_) => ToolApprovalService()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showWorkspaceToolDetail(
                  context,
                  WorkspaceToolPart(
                    id: 'd1',
                    toolName: 'read_file',
                    metadata: const WorkspaceToolMetadata(
                      tool: 'read_file',
                      status: 'ok',
                      path: 'README.md',
                    ).toJson(),
                  ),
                  message: _message(),
                ),
                child: const Text('open-detail'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open-detail'));
    await tester.pump();
    expect(find.byKey(kWorkspaceToolDetailDesktopKey), findsOneWidget);
    expect(find.byKey(CustomBottomSheet.panelKey), findsNothing);
  });
}
