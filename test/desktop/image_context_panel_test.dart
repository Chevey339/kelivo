import 'dart:convert';
import 'dart:io';
import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:Kelivo/core/models/image_context.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/instruction_injection_provider.dart';
import 'package:Kelivo/core/providers/world_book_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/api/request_image_context.dart';
import 'package:Kelivo/features/home/services/context_usage_service.dart';
import 'package:Kelivo/features/chat/pages/image_viewer_page.dart';
import 'package:Kelivo/features/chat/widgets/image_context_panel.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import 'package:Kelivo/utils/mcp_structured_image.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';
import '../support/business_test_harness.dart';

class _TemporaryChat extends ChatService {
  @override
  bool isTemporaryConversation(String? id) => true;
}

class _Usage extends ContextUsageService {
  _Usage({
    required this.chat,
    required this.images,
    required super.settings,
    required super.assistants,
    required super.instructions,
    required super.worldBooks,
  }) : super(chatService: chat);
  final ChatService chat;
  List<ChatContextImage> images;
  @override
  Future<RequestImageContext?> imageContextPreview(
    String conversationId,
  ) async => RequestImageContext(
    settings: await chat.imageContextSettings(conversationId),
    images: images,
  )..activeHandles.addAll(images.map((image) => image.handle));
  @override
  Future<void> refresh(
    String conversationId, {
    String? draftText,
    bool force = false,
  }) async {}
}

void main() {
  const pixels =
      'data:image/png;base64,'
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
      'hgGAWjR9awAAAABJRU5ErkJggg==';
  late Directory dir;
  late File file;
  late _TemporaryChat chat;
  late ChatContextImage image;
  late _Usage usage;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('image_panel_');
    addTearDown(() => dir.delete(recursive: true));
    file = await File(
      '${dir.path}/image.png',
    ).writeAsBytes(Uri.parse(pixels).data!.contentAsBytes());
    chat = _TemporaryChat();
    final settings = SettingsProvider(createBusinessTestPreferences());
    final assistants = AssistantProvider(
      preferences: createBusinessTestPreferences(),
    );
    final instructions = InstructionInjectionProvider(
      preferences: createBusinessTestPreferences(),
    );
    final worlds = WorldBookProvider(
      preferences: createBusinessTestPreferences(),
    );
    await settings.loaded;
    await assistants.loaded;
    image = ChatContextImage(
      identity: const ContextImageIdentity('user', 'part:1'),
      uri: file.path,
      source: ContextImageSource.user,
      label: 'diagram',
    );
    usage = _Usage(
      chat: chat,
      images: [image],
      settings: settings,
      assistants: assistants,
      instructions: instructions,
      worldBooks: worlds,
    );
    addTearDown(() {
      usage.dispose();
      chat.dispose();
      settings.dispose();
      assistants.dispose();
      instructions.dispose();
      worlds.dispose();
    });
  });
  Finder imageSwitch(String label) => find.byWidgetPredicate(
    (widget) => widget is IosSwitch && widget.semanticLabel == label,
  );

  Future<void> settlePanel(WidgetTester tester) async {
    await tester.pump();
    // Each local file stat may require another real I/O turn.
    for (var i = 0; i < 100; i++) {
      if (find.byType(CupertinoActivityIndicator).evaluate().isEmpty &&
          find.byType(LinearProgressIndicator).evaluate().isEmpty) {
        break;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> openPanel(
    WidgetTester tester, {
    ValueChanged<String>? onAttach,
  }) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatService>.value(value: chat),
          ChangeNotifierProvider<ContextUsageService>.value(value: usage),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    showImageContextPanel(context, 'chat', onAttach: onAttach),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await settlePanel(tester);
  }

  testWidgets('image panel keeps recall independent of management and pins', (
    tester,
  ) async {
    String? attached;
    await openPanel(tester, onAttach: (path) => attached = path);
    expect(find.text('diagram'), findsOneWidget);
    final recall = imageSwitch('Allow the model to recall images');
    final automatic = imageSwitch('Manage history images automatically');
    expect(tester.widget<IosSwitch>(recall).value, isFalse);
    expect(tester.widget<IosSwitch>(automatic).value, isFalse);
    await tester.tap(recall);
    await settlePanel(tester);
    expect((await chat.imageContextSettings('chat')).allowRecall, isTrue);
    expect(tester.widget<IosSwitch>(automatic).value, isFalse);
    await tester.tap(automatic);
    await settlePanel(tester);
    expect((await chat.imageContextSettings('chat')).automatic, isTrue);

    await tester.scrollUntilVisible(
      find.byTooltip('Pin image').hitTestable(),
      150,
      scrollable: find.descendant(
        of: find.byType(ImageContextPanel),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pin image'));
    await settlePanel(tester);
    expect((await chat.imageContextSettings('chat')).pinned, {image.key});
    expect((await chat.imageContextSettings('chat')).allowRecall, isTrue);
    expect(find.byTooltip('Unpin image'), findsOneWidget);
    await tester.ensureVisible(automatic);
    await tester.pumpAndSettle();
    await tester.tap(automatic);
    await settlePanel(tester);
    expect((await chat.imageContextSettings('chat')).automatic, isFalse);
    expect((await chat.imageContextSettings('chat')).allowRecall, isTrue);
    expect((await chat.imageContextSettings('chat')).pinned, {image.key});

    await tester.scrollUntilVisible(
      find.byTooltip('Add to composer again').hitTestable(),
      150,
      scrollable: find.descendant(
        of: find.byType(ImageContextPanel),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add to composer again'));
    await settlePanel(tester);
    expect(attached, file.path);

    await tester.tap(find.text('Open'));
    await settlePanel(tester);
    await tester.ensureVisible(recall);
    await tester.pumpAndSettle();
    await tester.tap(recall);
    await settlePanel(tester);
    expect((await chat.imageContextSettings('chat')).allowRecall, isFalse);
    expect((await chat.imageContextSettings('chat')).automatic, isFalse);
    expect((await chat.imageContextSettings('chat')).pinned, {image.key});
  });

  testWidgets('remote reservations are not displayed as measured sizes', (
    tester,
  ) async {
    usage.images = [
      ChatContextImage(
        identity: const ContextImageIdentity('remote', 'tool:1'),
        uri: 'https://example.test/private%2FPlan%20%231.png?token=secret',
        source: ContextImageSource.tool,
        label: 'remote',
      ),
    ];
    await openPanel(tester);
    expect(find.text('Plan #1.png'), findsOneWidget);
    expect(find.text('Size checked when sending'), findsOneWidget);
    expect(find.textContaining('5.00 MiB'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('workspace names identify snapshots without exposing paths', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 960));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    ToolCallPart view(String id, String path) => ToolCallPart(
      jsonEncode({
        'id': id,
        'name': 'view_image',
        'metadata': {
          'workspace': {'tool': 'view_image', 'status': 'ok', 'path': path},
          kMcpResultMetadataKey: mcpResultMetadata([file.path]),
        },
      }),
    );
    usage.images = RequestImageContext.collect([
      ChatMessage(
        role: 'assistant',
        conversationId: 'chat',
        parts: [
          view('one', r'C:\work\图表.png'),
          view(
            'two',
            'https://example.org/proxy/'
                'https%3A%2F%2Fcdn.test%2Fmy%20plot.png%3Ftoken%3Dsecret?size=large',
          ),
        ],
      ),
    ]);
    await openPanel(tester);
    expect(find.text('图表.png'), findsOneWidget);
    expect(find.text('my plot.png'), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
    expect(find.byTooltip('my plot.png'), findsOneWidget);
    final row = find.widgetWithText(SectionCard, 'my plot.png');
    final thumbnail = find.descendant(
      of: row,
      matching: find.byType(IosCardPress),
    );
    await tester.ensureVisible(thumbnail);
    await tester.pumpAndSettle();
    await tester.tap(thumbnail);
    await settlePanel(tester);
    final viewer = tester.widget<ImageViewerPage>(find.byType(ImageViewerPage));
    expect(viewer.images, [file.path]);
    expect(viewer.resolveLocalPath, SandboxPathResolver.resolveForIo);
  });

  testWidgets('previews one image at a time without changing the panel', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 920));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    usage.images = [
      image,
      ChatContextImage(
        identity: const ContextImageIdentity('assistant', 'tool:screenshot'),
        uri: pixels,
        source: ContextImageSource.tool,
        label: 'browser · 1',
      ),
      ChatContextImage(
        identity: const ContextImageIdentity('assistant', 'part:2'),
        uri: pixels,
        source: ContextImageSource.assistant,
        label: 'Generated image',
      ),
    ];
    await chat.updateImageContextSettings(
      'chat',
      (s) => s.exclude({image.key}, true),
    );
    await openPanel(
      tester,
      onAttach: (_) => fail('Preview reattached an image'),
    );
    for (final item in usage.images) {
      final row = find.byKey(ValueKey(item.key)).first;
      final thumbnail = find
          .descendant(of: row, matching: find.byType(IosCardPress))
          .hitTestable();
      await tester.scrollUntilVisible(
        thumbnail,
        150,
        scrollable: find.descendant(
          of: find.byType(ImageContextPanel),
          matching: find.byType(Scrollable),
        ),
      );
      if (item != image) {
        expect(
          find.descendant(of: row, matching: find.text('Image 1')),
          findsOneWidget,
        );
      }
      await tester.pumpAndSettle();
      final position = tester.getCenter(thumbnail);
      await tester.tap(thumbnail);
      await settlePanel(tester);
      final viewer = tester.widget<ImageViewerPage>(
        find.byType(ImageViewerPage),
      );
      expect(viewer.images, [item.uri]);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      Navigator.of(tester.element(find.byType(ImageViewerPage))).pop();
      await tester.pumpAndSettle();
      expect(tester.getCenter(thumbnail), position);
    }
    expect((await chat.imageContextSettings('chat')).excluded, {image.key});
    expect(tester.takeException(), isNull);
  });

  testWidgets('an image row excludes and restores only that image', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    usage.images = [
      ChatContextImage(
        identity: image.identity,
        uri: pixels,
        source: ContextImageSource.user,
        label: 'diagram',
      ),
      ChatContextImage(
        identity: const ContextImageIdentity('user', 'part:2'),
        uri: pixels,
        source: ContextImageSource.user,
        label: 'photo',
      ),
    ];
    await chat.updateImageContextSettings(
      'chat',
      (settings) => settings.pin(image.key, true),
    );
    await openPanel(tester, onAttach: (_) {});
    final diagramRow = find.widgetWithText(SectionCard, 'diagram');
    final photoRow = find.widgetWithText(SectionCard, 'photo');
    Finder inRow(Finder row, Finder item) =>
        find.descendant(of: row, matching: item);
    final exclude = find.byTooltip('Exclude from context');
    final restore = find.byTooltip('Remove exclusion');
    expect(find.text('2 of 2 images included'), findsOneWidget);
    final diagramExclude = inRow(diagramRow, exclude).hitTestable();
    await tester.scrollUntilVisible(
      diagramExclude,
      150,
      scrollable: find.descendant(
        of: find.byType(ImageContextPanel),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(diagramExclude);
    await settlePanel(tester);
    expect(find.text('1 of 2 images included'), findsOneWidget);
    expect(inRow(diagramRow, find.text('Excluded by you')), findsOneWidget);
    expect(inRow(photoRow, exclude), findsOneWidget);
    expect((await chat.imageContextSettings('chat')).excluded, {image.key});

    await tester.tap(inRow(diagramRow, restore));
    await settlePanel(tester);
    expect(find.text('2 of 2 images included'), findsOneWidget);
    expect(inRow(diagramRow, find.byTooltip('Unpin image')), findsOneWidget);
    expect((await chat.imageContextSettings('chat')).excluded, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a recalled row keeps the original exclusion when it is alone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    usage.images = [
      ChatContextImage(
        identity: const ContextImageIdentity('assistant', 'tool:recall'),
        uri: file.path,
        label: 'Recalled image',
        source: ContextImageSource.tool,
        sourceContextKey: image.key,
        workspaceSnapshot: true,
      ),
    ];
    await chat.updateImageContextSettings(
      'chat',
      (settings) => settings.exclude({image.key}, true),
    );
    await openPanel(tester, onAttach: (_) {});
    final originalExcluded = tester.widget<IosIconButton>(
      find.byWidgetPredicate(
        (widget) =>
            widget is IosIconButton &&
            widget.tooltip == 'Original image excluded',
      ),
    );
    expect(originalExcluded.enabled, isFalse);
    expect(find.byTooltip('Remove exclusion'), findsNothing);
    expect(find.byTooltip('Add to composer again'), findsOneWidget);
    expect((await chat.imageContextSettings('chat')).excluded, {image.key});
  });

  testWidgets('automatic management offers a count or the image budget', (
    tester,
  ) async {
    usage.images = [];
    await openPanel(tester);
    final automatic = imageSwitch('Manage history images automatically');
    final limit = find.text('History image limit');
    expect(limit, findsNothing);
    await tester.tap(automatic);
    await settlePanel(tester);
    expect(find.text('20'), findsOneWidget);
    await tester.tap(limit);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '7');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await settlePanel(tester);
    expect((await chat.imageContextSettings('chat')).historyImageLimit, 7);
    await tester.tap(limit);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use image budget only'));
    await settlePanel(tester);
    expect((await chat.imageContextSettings('chat')).historyImageLimit, 0);
    expect(find.text('Use image budget only'), findsOneWidget);
  });

  testWidgets('image panel allows recall control before the first image', (
    tester,
  ) async {
    usage.images = [];
    await openPanel(tester);
    expect(find.text('No images yet'), findsOneWidget);
    final recall = imageSwitch('Allow the model to recall images');
    final automatic = imageSwitch('Manage history images automatically');
    expect(tester.widget<IosSwitch>(recall).value, isFalse);
    await tester.tap(recall);
    await settlePanel(tester);
    expect((await chat.imageContextSettings('chat')).allowRecall, isTrue);
    expect(tester.widget<IosSwitch>(automatic).value, isFalse);
    expect(find.text('No images yet'), findsOneWidget);
    await tester.tap(automatic);
    await settlePanel(tester);
    expect((await chat.imageContextSettings('chat')).automatic, isTrue);
    expect(tester.widget<IosSwitch>(recall).value, isTrue);
  });
}
