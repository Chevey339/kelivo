import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import '../../../support/android_selection_menu_mock.dart';
import '../../../support/business_test_harness.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/workspace_binding.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/tts_provider.dart';
import 'package:Kelivo/core/providers/user_provider.dart';
import 'package:Kelivo/core/services/workspace/tool_run_registry.dart';
import 'package:Kelivo/core/services/workspace/workspace_tool_metadata.dart';
import 'package:Kelivo/features/chat/controllers/quote_editing_controller.dart';
import 'package:Kelivo/features/chat/widgets/chat_message_widget.dart';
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
  ToolApprovalService? approval,
  ChatService? chat,
  ChatMessage? message,
  QuoteInteractionController? quotes,
}) {
  final chatMessage = ChatMessageWidget(
    showModelIcon: false,
    showToolCards: true,
    message: message ?? _message(),
    toolParts: toolParts,
  );
  return MultiProvider(
    providers: [
      if (chat != null) ChangeNotifierProvider<ChatService>.value(value: chat),
      ChangeNotifierProvider(
        create: (_) => SettingsProvider(createBusinessTestPreferences()),
      ),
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
        body: quotes == null
            ? chatMessage
            : QuoteInteractionScope(controller: quotes, child: chatMessage),
      ),
    ),
  );
}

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

  testWidgets(
    'each workspace tool renders its title and icon in the timeline',
    (tester) async {
      const cases = <(String, IconData, String)>[
        ('shell', Lucide.Terminal, 'Run command'),
        ('read_file', Lucide.FileText, 'Read file'),
        ('view_image', Lucide.Image, 'View image'),
        ('write_file', Lucide.FilePlus, 'Write file'),
        ('edit_file', Lucide.FilePen, 'Edit file'),
        ('list_dir', Lucide.FolderOpen, 'List directory'),
        ('glob', Lucide.FileSearch, 'Glob'),
        ('grep', Lucide.TextSearch, 'Grep'),
      ];
      for (final (tool, icon, title) in cases) {
        await tester.pumpWidget(
          _harness(
            toolParts: [
              _uiPart(
                tool: tool,
                arguments: {
                  'command': 'ls',
                  'path': 'src/app.dart',
                  'pattern': '*.dart',
                  'content': 'a\nb\n',
                },
                meta: WorkspaceToolMetadata(
                  tool: tool,
                  status: 'ok',
                  path: 'src/app.dart',
                  command: 'ls',
                  added: 1,
                  removed: 1,
                  count: 2,
                ),
              ),
            ],
          ),
        );
        await tester.pump();
        expect(_timelineIconColumn, findsOneWidget);
        expect(find.text(title), findsOneWidget);
        expect(find.byIcon(icon), findsWidgets);
        expect(find.byIcon(Lucide.ChevronRight), findsOneWidget);
      }
    },
  );

  testWidgets('hiding produced files leaves the tool file chip available', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'write_file',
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
    expect(find.byKey(ProducedFilesRow.rowKey), findsOneWidget);
    expect(find.text('result.txt'), findsNWidgets(2));
    final settings = tester
        .element(find.byType(ChatMessageWidget))
        .read<SettingsProvider>();
    await settings.setShowProducedFiles(false);
    await tester.pump();
    expect(find.byKey(ProducedFilesRow.rowKey), findsNothing);
    expect(find.text('result.txt'), findsOneWidget);
    expect(find.text('Write file'), findsOneWidget);
    await settings.setShowProducedFiles(true);
    await tester.pump();
    expect(find.byKey(ProducedFilesRow.rowKey), findsOneWidget);
  });

  testWidgets('status for running / exit 0 / exit 1', (tester) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          const ToolUIPart(
            id: 'run-1',
            toolName: 'shell',
            arguments: {'command': 'sleep 1'},
            loading: true,
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.byType(LoadingIndicator), findsOneWidget);
    expect(find.byKey(WorkspaceStatusBadge.runningKey), findsOneWidget);
    expect(find.text('Running'), findsNothing);

    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'ok',
              command: 'ls -la',
              exitCode: 0,
              durationMs: 1200,
            ),
          ),
        ],
      ),
    );
    await tester.pump();

    expect(find.text('ls -la'), findsOneWidget);
    expect(find.byKey(WorkspaceStatusBadge.exitZeroKey), findsOneWidget);
    expect(find.textContaining('exit 0'), findsOneWidget);
    expect(find.textContaining('1.2s'), findsOneWidget);
    final exitZero = tester.widget<Text>(
      find.byKey(WorkspaceStatusBadge.exitZeroKey),
    );
    expect(exitZero.style?.color, isNotNull);

    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'error',
              command: 'false',
              exitCode: 1,
            ),
          ),
        ],
      ),
    );
    await tester.pump();

    expect(find.byKey(WorkspaceStatusBadge.exitErrorKey), findsOneWidget);
    expect(find.textContaining('exit 1'), findsOneWidget);
    final errorStatus = tester.widget<Text>(
      find.byKey(WorkspaceStatusBadge.exitErrorKey),
    );
    final errorContext = tester.element(
      find.byKey(WorkspaceStatusBadge.exitErrorKey),
    );
    expect(errorStatus.style?.color, Theme.of(errorContext).colorScheme.error);
  });

  testWidgets('status for cancelled / timeout', (tester) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'cancelled',
              command: 'sleep 99',
              cancelled: true,
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.byKey(WorkspaceStatusBadge.cancelledKey), findsOneWidget);
    expect(find.textContaining('cancelled'), findsOneWidget);

    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'timeout',
              command: 'sleep 99',
              timedOut: true,
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.byKey(WorkspaceStatusBadge.timeoutKey), findsOneWidget);
    expect(find.textContaining('timeout'), findsOneWidget);
  });

  testWidgets('shell timeout and denied badges', (tester) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'timeout',
              command: 'sleep 99',
              timedOut: true,
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.byKey(WorkspaceStatusBadge.timeoutKey), findsOneWidget);
    expect(find.textContaining('timeout'), findsOneWidget);

    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'denied',
              command: 'rm -rf /',
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.byKey(WorkspaceStatusBadge.deniedKey), findsOneWidget);
    expect(find.text('Denied'), findsOneWidget);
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
    await tester.tap(find.byKey(WorkspaceToolCardBody.installButtonKey));
    await tester.pump();
    expect(opened, 1);
  });

  testWidgets('edit_file shows path and +N −N without an inline diff', (
    tester,
  ) async {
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
              strategy: 'line_trimmed',
              diff: '--- a/src/app.dart\n+++ b/src/app.dart\n+ok\n-old\n',
            ),
          ),
        ],
      ),
    );
    await tester.pump();

    expect(find.textContaining('src/app.dart'), findsWidgets);
    expect(find.textContaining('+4'), findsWidgets);
    expect(find.textContaining('−2'), findsWidgets);
    expect(find.text('Expand'), findsNothing);
    expect(find.textContaining('--- a/src/app.dart'), findsNothing);
  });

  testWidgets('write_file / read_file chips; list_dir is path and count', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'write_file',
            arguments: const {
              'path': 'notes/hello.txt',
              'content': 'a\nb\nc\n',
            },
            meta: const WorkspaceToolMetadata(
              tool: 'write_file',
              status: 'ok',
              path: 'notes/hello.txt',
              created: true,
              bytes: 12,
            ),
          ),
          _uiPart(
            id: 'tc-2',
            tool: 'read_file',
            extraMetadata: const {'mcpResult': <String, dynamic>{}},
            meta: const WorkspaceToolMetadata(
              tool: 'read_file',
              status: 'ok',
              path: 'plot.png',
            ),
          ),
          _uiPart(
            id: 'tc-3',
            tool: 'list_dir',
            arguments: const {'path': 'src'},
            content: 'empty.md\nattachments/\noutputs/\n',
            meta: const WorkspaceToolMetadata(
              tool: 'list_dir',
              status: 'ok',
              path: 'src',
              count: 8,
              truncated: true,
              files: [
                WorkspaceToolFile(
                  path: 'src/empty.md',
                  link: 'kelivo://workspace/src/empty.md',
                ),
                WorkspaceToolFile(
                  path: 'src/attachments',
                  link: 'kelivo://workspace/src/attachments',
                  isDirectory: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    await tester.pump();

    expect(find.text('hello.txt'), findsWidgets);
    expect(find.text('plot.png'), findsWidgets);
    expect(find.textContaining('src'), findsWidgets);
    expect(find.textContaining('3 lines'), findsOneWidget);
    expect(find.textContaining('8 items'), findsOneWidget);
    expect(find.text('empty.md'), findsOneWidget);
    expect(find.text('attachments'), findsOneWidget);
    expect(find.text('outputs'), findsNothing);
  });

  testWidgets('live tail updates from an injected ToolRun', (tester) async {
    final registry = ToolRunRegistry();
    final run = registry.start(
      'live-1',
      'shell',
      command: 'echo hi',
      conversationId: 'c1',
    );
    await tester.pumpWidget(
      _harness(
        registry: registry,
        toolParts: [
          const ToolUIPart(
            id: 'live-1',
            toolName: 'shell',
            arguments: {'command': 'echo hi'},
            loading: true,
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.byType(LoadingIndicator), findsOneWidget);
    expect(find.byKey(WorkspaceStatusBadge.runningKey), findsOneWidget);

    run.appendStdout(utf8.encode('alpha\nbeta\ngamma\n'));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.textContaining('gamma'), findsOneWidget);
    expect(find.textContaining('beta'), findsOneWidget);
  });

  testWidgets('pending workspace approval uses header buttons and allow-all', (
    tester,
  ) async {
    final approval = ToolApprovalService();
    unawaited(
      approval.requestApproval(
        toolCallId: 'pending-1',
        toolName: 'shell',
        arguments: const {'command': 'ls'},
        conversationId: 'c1',
      ),
    );
    await tester.pumpWidget(
      _harness(
        approval: approval,
        toolParts: [
          const ToolUIPart(
            id: 'pending-1',
            toolName: 'shell',
            arguments: {'command': 'ls'},
            loading: true,
          ),
        ],
      ),
    );
    await tester.pump();

    expect(find.byKey(WorkspaceStatusBadge.approvalKey), findsOneWidget);
    expect(find.bySemanticsLabel('Deny'), findsOneWidget);
    expect(find.bySemanticsLabel('Allow'), findsOneWidget);
    expect(find.text('Switch to full access'), findsOneWidget);
    expect(find.text('ls'), findsWidgets);
    expect(find.byIcon(Lucide.Terminal), findsWidgets);
  });

  testWidgets('card allow-all saves grant and releases all pending shells', (
    tester,
  ) async {
    final chat = _FakeChatService();
    addTearDown(chat.dispose);
    final approval = ToolApprovalService();
    final pending = [
      for (final id in ['pending-1', 'pending-2'])
        approval.requestApproval(
          toolCallId: id,
          toolName: 'shell',
          arguments: const {'command': 'ls'},
          conversationId: 'c1',
          workspaceId: 'ws1',
        ),
    ];
    await tester.pumpWidget(
      _harness(
        chat: chat,
        approval: approval,
        toolParts: [
          const ToolUIPart(
            id: 'pending-1',
            toolName: 'shell',
            arguments: {'command': 'ls'},
            loading: true,
          ),
        ],
      ),
    );
    await tester.tap(find.byKey(WorkspaceToolCardBody.fullAccessKey));
    await tester.pump();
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

  testWidgets('long pressing deny offers an optional denial reason', (
    tester,
  ) async {
    final approval = ToolApprovalService();
    final pending = approval.requestApproval(
      toolCallId: 'pending-deny',
      toolName: 'shell',
      arguments: const {'command': 'ls'},
      conversationId: 'c1',
    );
    await tester.pumpWidget(
      _harness(
        approval: approval,
        toolParts: [
          const ToolUIPart(
            id: 'pending-deny',
            toolName: 'shell',
            arguments: {'command': 'ls'},
            loading: true,
          ),
        ],
      ),
    );
    await tester.pump();

    await tester.longPress(find.bySemanticsLabel('Deny'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(IosFormTextField), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(approval.isPending('pending-deny', conversationId: 'c1'), isTrue);
    await tester.enterText(
      find.byType(EditableText),
      'Use the project directory',
    );
    await tester.tap(find.text('Deny').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final result = await pending;
    expect(result.approved, isFalse);
    expect(result.denyReason, 'Use the project directory');
  });

  for (final tool in ['shell', 'lookup']) {
    testWidgets(
      'pending $tool details show the complete request before approval',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const command =
            'echo first\necho second\necho third\necho review-the-last-command';
        final arguments = tool == 'shell'
            ? <String, dynamic>{'command': command}
            : <String, dynamic>{
                'first': 'a' * 60,
                'second': 'b' * 60,
                'third': 'review-the-hidden-parameter',
              };
        final approval = ToolApprovalService();
        final pending = approval.requestApproval(
          toolCallId: 'pending-detail',
          toolName: tool,
          arguments: arguments,
          conversationId: 'c1',
        );
        await tester.pumpWidget(
          _harness(
            approval: approval,
            toolParts: [
              _uiPart(
                id: 'pending-detail',
                tool: tool,
                arguments: arguments,
                loading: true,
              ),
            ],
          ),
        );
        await tester.pump();
        await tester.tap(find.byIcon(Lucide.ChevronRight).last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(IosFormTextField), findsNothing);
        final detail = tool == 'shell'
            ? find.byType(WorkspaceToolDetailBody)
            : find.byKey(const ValueKey('tool_detail_desktop_dialog'));
        expect(detail, findsOneWidget);
        expect(
          find.descendant(
            of: detail,
            matching: find.text(
              tool == 'shell'
                  ? command
                  : const JsonEncoder.withIndent('  ').convert(arguments),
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
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );
  }

  testWidgets('assistant shell tool sits in the timeline card', (tester) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            arguments: const {'command': 'uname'},
            content: 'Darwin',
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'ok',
              command: 'uname',
              exitCode: 0,
              durationMs: 8,
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(_timelineIconColumn, findsOneWidget);
    expect(find.byType(WorkspaceToolCardBody), findsOneWidget);
    expect(find.text('Tool Call: shell'), findsNothing);
    expect(find.text('uname'), findsWidgets);
  });

  testWidgets('shell tool uses the timeline while running and when completed', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        toolParts: [
          const ToolUIPart(
            id: 'tc-run',
            toolName: 'shell',
            arguments: {'command': 'ls -la'},
            loading: true,
          ),
        ],
      ),
    );
    await tester.pump();
    expect(_timelineIconColumn, findsOneWidget);
    expect(find.text('Tool Call: shell'), findsNothing);
    expect(find.text('ls -la'), findsWidgets);

    await tester.pumpWidget(
      _harness(
        toolParts: [
          _uiPart(
            tool: 'shell',
            arguments: const {'command': 'uname'},
            content: 'Darwin',
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'ok',
              command: 'uname',
              exitCode: 0,
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(_timelineIconColumn, findsOneWidget);
    expect(find.text('Tool Call: shell'), findsNothing);
    expect(find.text('uname'), findsWidgets);
  });

  testWidgets('tapping a timeline shell step opens tool detail', (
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
            arguments: const {'command': 'uname'},
            meta: const WorkspaceToolMetadata(
              tool: 'shell',
              status: 'ok',
              command: 'uname',
              exitCode: 0,
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Run command'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(CustomBottomSheet.panelKey), findsOneWidget);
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
        ('list_dir', 'List directory'),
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
