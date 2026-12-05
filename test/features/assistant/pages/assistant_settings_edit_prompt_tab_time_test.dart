import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:re_editor/re_editor.dart';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import "../../../support/business_test_harness.dart";
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/reasoning_request.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/memory_provider.dart';
import 'package:Kelivo/core/providers/memory_provider_v2.dart';
import 'package:Kelivo/core/providers/quick_phrase_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/tts_provider.dart';
import 'package:Kelivo/core/providers/user_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/memory/memory_pipeline.dart';
import 'package:Kelivo/core/services/memory/memory_repository.dart';
import 'package:Kelivo/core/services/tts/tts_playback_models.dart';
import 'package:Kelivo/features/assistant/pages/assistant_settings_edit_page.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:Kelivo/features/assistant/widgets/system_prompt_editor.dart';

class _PromptPicker extends FilePicker {
  _PromptPicker(this.file);
  PlatformFile file;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    expect(withData, isFalse);
    return FilePickerResult([file]);
  }
}

class _FakeTtsProvider extends ChangeNotifier implements TtsProvider {
  @override
  TtsPlaybackState get playbackState => const TtsPlaybackState();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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

const _assistantId = 'assistant-prompt-time-test';

const _warningEn =
    'Using time variables in the system prompt makes the beginning of every request different';

const _formatExample = '<current_time>Sat 2026-08-08 14:30:05</current_time>';

Future<
  ({
    AssistantProvider assistantProvider,
    ChatService chatService,
    MemoryProviderV2 memoryV2,
    MemoryPipelineService pipeline,
  })
>
_createAssistantProvider(
  WidgetTester tester, {
  String systemPrompt = '',
  bool appendCurrentTimeToUserMessage = false,
}) async {
  final tempDir = await tester.runAsync(
    () => Directory.systemTemp.createTemp('kelivo_asst_edit_'),
  );
  final previousPathProvider = PathProviderPlatform.instance;
  PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir!.path);
  addTearDown(() async {
    PathProviderPlatform.instance = previousPathProvider;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  final harness = await createBusinessTestHarness(
    initial: {
      'assistants_v1': Assistant.encodeList([
        Assistant(
          id: _assistantId,
          name: 'Test Assistant',
          temperature: 0.6,
          systemPrompt: systemPrompt,
          appendCurrentTimeToUserMessage: appendCurrentTimeToUserMessage,
        ),
      ]),
    },
  );
  final chatRepository = ChatDatabaseRepository(harness.database);
  await chatRepository.ensureReady();
  final chatService = ChatService(existingRepository: chatRepository);

  final provider = AssistantProvider(
    preferences: harness.preferences,
    chatService: chatService,
  );
  for (var i = 0; i < 25; i++) {
    if (provider.getById(_assistantId) != null) break;
    await tester.pump(const Duration(milliseconds: 10));
  }
  final memoryV2 = MemoryProviderV2(
    repository: MemoryRepository(harness.preferences),
    chatRepository: chatRepository,
  );
  final settings = SettingsProvider(harness.preferences);
  final pipeline = MemoryPipelineService(
    chatService: chatService,
    repository: memoryV2.repository,
    chatRepository: chatRepository,
    settings: () => settings,
    assistants: () => provider,
    memoryV2: () => memoryV2,
    generateText:
        ({
          required config,
          required modelId,
          required prompt,
          String? conversationId,
          String? requestId,
          ReasoningRequest reasoning = ReasoningRequest.auto,
        }) async => '<user_memory>false</user_memory>',
  );
  return (
    assistantProvider: provider,
    chatService: chatService,
    memoryV2: memoryV2,
    pipeline: pipeline,
  );
}

Widget _buildHarness({
  required AssistantProvider assistantProvider,
  required ChatService chatService,
  required MemoryProviderV2 memoryV2,
  required MemoryPipelineService pipeline,
  required Widget child,
  Brightness brightness = Brightness.light,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) => SettingsProvider(assistantProvider.preferences),
      ),
      ChangeNotifierProvider.value(value: assistantProvider),
      ChangeNotifierProvider.value(value: chatService),
      ChangeNotifierProvider(
        create: (_) =>
            MemoryProvider(preferences: assistantProvider.preferences),
      ),
      ChangeNotifierProvider.value(value: memoryV2),
      Provider.value(value: pipeline),
      ChangeNotifierProvider(
        create: (_) =>
            QuickPhraseProvider(preferences: assistantProvider.preferences),
      ),
      ChangeNotifierProvider(
        create: (_) => UserProvider(preferences: assistantProvider.preferences),
      ),
      ChangeNotifierProvider<TtsProvider>(create: (_) => _FakeTtsProvider()),
    ],
    child: MaterialApp(
      theme: ThemeData(
        brightness: brightness,
        fontFamily: Platform.environment['KELIVO_TIME_SCREENSHOTS'] == null
            ? null
            : 'PromptTimePreview',
      ),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

void _setLargeSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openPromptsTab(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(find.text('Prompts'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Finder _systemPromptField() {
  return find.byWidgetPredicate(
    (widget) =>
        widget is TextField &&
        (widget.decoration?.hintText?.contains('system prompt') ?? false),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (Platform.environment['KELIVO_TIME_SCREENSHOTS'] == null) return;
    final bytes = await File(
      'test/fixtures/fonts/JetBrainsMono-Regular.ttf',
    ).readAsBytes();
    await (FontLoader(
      'PromptTimePreview',
    )..addFont(Future.value(bytes.buffer.asByteData()))).load();
    final icons = FontLoader('packages/lucide_icons_flutter/Lucide');
    icons.addFont(
      rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
    );
    await icons.load();
  });

  testWidgets(
    'imports a paged prompt, edits it inline and preserves expanded save and cancel',
    (tester) async {
      final source = '${'规则🙂 abc\r\n' * 2600}END';
      final picker = _PromptPicker(
        PlatformFile(
          name: 'prompt.md',
          size: 0,
          readStream: Stream.value(utf8.encode(source)),
        ),
      );
      FilePicker? previous;
      try {
        previous = FilePicker.platform;
      } catch (_) {}
      FilePicker.platform = picker;
      addTearDown(() {
        if (previous != null) FilePicker.platform = previous;
      });
      final bundle = await _createAssistantProvider(
        tester,
        systemPrompt: 'old',
      );
      final provider = bundle.assistantProvider;
      _setLargeSurface(tester);
      await tester.pumpWidget(
        _buildHarness(
          assistantProvider: provider,
          chatService: bundle.chatService,
          memoryV2: bundle.memoryV2,
          pipeline: bundle.pipeline,
          child: const AssistantSettingsEditPage(assistantId: _assistantId),
        ),
      );
      await _openPromptsTab(tester);
      await tester.pumpAndSettle();
      Future<void> finishTransition() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
      }

      expect(_systemPromptField(), findsOneWidget);
      await tester.ensureVisible(find.text('Import file'));
      await tester.tap(find.text('Import file'));
      await finishTransition();
      String prompt() => provider.getById(_assistantId)!.systemPrompt;
      CodeLineEditingController lines() => tester
          .widgetList<CodeEditor>(find.byType(CodeEditor))
          .last
          .controller!;
      expect(prompt() == source, isTrue);
      expect(_systemPromptField(), findsNothing);
      expect(lines().text, endsWith('END'));
      expect(lines().text.length, lessThan(source.length));

      // Insert via the normal variable chip at the end of the imported file.
      await tester.tap(find.text('{cur_date}').first);
      await tester.pump(const Duration(milliseconds: 400));
      await finishTransition();
      final inline = '$source{cur_date}';
      expect(prompt() == inline, isTrue);
      expect(find.textContaining(_warningEn), findsOneWidget);

      Future<void> expand() async {
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is IosIconButton && w.icon == Lucide.Maximize2,
          ),
        );
        await finishTransition();
      }

      void insertAtStart(String text) {
        final editor = lines();
        editor.selection = const CodeLineSelection.collapsed(
          index: 0,
          offset: 0,
        );
        editor.replaceSelection(text);
      }

      await expand();
      insertAtStart('discard ');
      await tester.tap(find.byTooltip('Clear').last);
      await tester.pump();
      Future<void> dragSheet() async {
        final sheet = tester.getRect(find.byType(BottomSheet));
        await tester.dragFrom(
          sheet.topCenter + const Offset(0, 4),
          Offset(0, sheet.height * 0.8),
        );
        await finishTransition();
      }

      if (find.byType(BottomSheet).evaluate().isNotEmpty) {
        await dragSheet();
      } else {
        await tester.tap(find.text('Close').last);
        await finishTransition();
      }
      expect(find.byType(BottomSheet), findsNothing);
      expect(prompt() == inline, isTrue);
      await expand();
      insertAtStart('saved ');
      final entered = Completer<void>(), release = Completer<void>();
      final held = provider.preferences.runExclusiveMutation(() async {
        entered.complete();
        await release.future;
      });
      await entered.future;
      await tester.tap(find.text('Save').last);
      await finishTransition();
      final expanded = find.byWidgetPredicate(
        (w) => w is SystemPromptEditor && w.expanded,
      );
      expect(tester.widget<SystemPromptEditor>(expanded).readOnly, isTrue);
      expect(prompt() == inline, isTrue);
      if (find.byType(BottomSheet).evaluate().isNotEmpty) {
        await dragSheet();
        expect(expanded, findsOneWidget);
      }
      release.complete();
      await held;
      await finishTransition();
      expect(expanded, findsNothing);
      expect(prompt() == 'saved $inline', isTrue);

      picker.file = PlatformFile(
        name: 'disguised.txt',
        size: 12,
        readStream: Stream.value(utf8.encode('%PDF-1.7\nPDF body')),
      );
      await tester.tap(find.text('Import file'));
      await finishTransition();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await finishTransition();
      expect(
        AppSnackBarManager().activeToasts.first.notification.message,
        contains('disguised.txt'),
      );
      expect(prompt() == 'saved $inline', isTrue);
      final saved = Assistant.decodeList(
        provider.preferences.getString('assistants_v1')!,
      ).single;
      expect(saved.systemPrompt == prompt(), isTrue);
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 350));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );

  testWidgets(
    'conversation prompt switches persist independently on the assistant',
    (tester) async {
      final bundle = await _createAssistantProvider(tester);
      _setLargeSurface(tester);
      await tester.pumpWidget(
        _buildHarness(
          assistantProvider: bundle.assistantProvider,
          chatService: bundle.chatService,
          memoryV2: bundle.memoryV2,
          pipeline: bundle.pipeline,
          child: const AssistantSettingsEditPage(assistantId: _assistantId),
        ),
      );
      await _openPromptsTab(tester);
      for (final title in [
        'Per-conversation system prompt',
        'Per-conversation instruction injections',
      ]) {
        final row = find
            .ancestor(of: find.text(title), matching: find.byType(Row))
            .first;
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(of: row, matching: find.byType(IosSwitch)),
        );
        await tester.pumpAndSettle();
      }
      final assistant = bundle.assistantProvider.getById(_assistantId)!;
      expect(assistant.allowConversationSystemPrompt, isTrue);
      expect(assistant.allowConversationPromptInjection, isTrue);
      final saved = Assistant.decodeList(
        bundle.assistantProvider.preferences.getString('assistants_v1')!,
      );
      expect(saved.single.allowConversationSystemPrompt, isTrue);
      expect(saved.single.allowConversationPromptInjection, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('time-variable warning appears for each cur_* token', (
    tester,
  ) async {
    for (final token in ['{cur_date}', '{cur_time}', '{cur_datetime}']) {
      final bundle = await _createAssistantProvider(
        tester,
        systemPrompt: 'Hello $token',
      );
      final assistantProvider = bundle.assistantProvider;
      _setLargeSurface(tester);
      await tester.pumpWidget(
        _buildHarness(
          assistantProvider: assistantProvider,
          chatService: bundle.chatService,
          memoryV2: bundle.memoryV2,
          pipeline: bundle.pipeline,
          child: const AssistantSettingsEditPage(assistantId: _assistantId),
        ),
      );
      await _openPromptsTab(tester);

      expect(find.textContaining(_warningEn), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });

  testWidgets('time-variable warning does not appear for timezone or none', (
    tester,
  ) async {
    for (final prompt in ['timezone is {timezone}', 'plain system prompt']) {
      final bundle = await _createAssistantProvider(
        tester,
        systemPrompt: prompt,
      );
      final assistantProvider = bundle.assistantProvider;
      _setLargeSurface(tester);
      await tester.pumpWidget(
        _buildHarness(
          assistantProvider: assistantProvider,
          chatService: bundle.chatService,
          memoryV2: bundle.memoryV2,
          pipeline: bundle.pipeline,
          child: const AssistantSettingsEditPage(assistantId: _assistantId),
        ),
      );
      await _openPromptsTab(tester);

      expect(find.textContaining(_warningEn), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });

  testWidgets(
    'time-variable warning updates live while editing system prompt',
    (tester) async {
      final bundle = await _createAssistantProvider(tester);
      final assistantProvider = bundle.assistantProvider;
      _setLargeSurface(tester);
      await tester.pumpWidget(
        _buildHarness(
          assistantProvider: assistantProvider,
          chatService: bundle.chatService,
          memoryV2: bundle.memoryV2,
          pipeline: bundle.pipeline,
          child: const AssistantSettingsEditPage(assistantId: _assistantId),
        ),
      );
      await _openPromptsTab(tester);

      expect(find.textContaining(_warningEn), findsNothing);

      await tester.enterText(_systemPromptField(), 'now is {cur_time}');
      await tester.pump();
      expect(find.textContaining(_warningEn), findsOneWidget);

      await tester.enterText(_systemPromptField(), 'stable {timezone}');
      await tester.pump();
      expect(find.textContaining(_warningEn), findsNothing);
    },
  );

  testWidgets('append current time switch persists on assistant', (
    tester,
  ) async {
    final bundle = await _createAssistantProvider(tester);
    final assistantProvider = bundle.assistantProvider;
    _setLargeSurface(tester);
    await tester.pumpWidget(
      _buildHarness(
        assistantProvider: assistantProvider,
        chatService: bundle.chatService,
        memoryV2: bundle.memoryV2,
        pipeline: bundle.pipeline,
        child: const AssistantSettingsEditPage(assistantId: _assistantId),
      ),
    );
    await _openPromptsTab(tester);

    expect(
      assistantProvider.getById(_assistantId)!.appendCurrentTimeToUserMessage,
      isFalse,
    );

    expect(find.text('Append current time'), findsOneWidget);
    expect(find.text('Use ISO 8601 format'), findsNothing);
    final appendRow = find.ancestor(
      of: find.text('Append current time'),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Padding &&
            widget.padding ==
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
    );
    final sw = tester.widget<IosSwitch>(
      find.descendant(of: appendRow, matching: find.byType(IosSwitch)),
    );
    expect(sw.value, isFalse);
    sw.onChanged!(true);
    await tester.pump();
    for (var i = 0; i < 40; i++) {
      if (assistantProvider
          .getById(_assistantId)!
          .appendCurrentTimeToUserMessage) {
        break;
      }
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(
      assistantProvider.getById(_assistantId)!.appendCurrentTimeToUserMessage,
      isTrue,
    );
  });

  for (final size in [const Size(390, 844), const Size(1100, 900)]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'ISO format persists and its card renders at $size in $brightness',
        (tester) async {
          final bundle = await _createAssistantProvider(
            tester,
            appendCurrentTimeToUserMessage: true,
          );
          final provider = bundle.assistantProvider;
          tester.view.physicalSize = const Size(1100, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final boundaryKey = GlobalKey();
          await tester.pumpWidget(
            _buildHarness(
              assistantProvider: provider,
              chatService: bundle.chatService,
              memoryV2: bundle.memoryV2,
              pipeline: bundle.pipeline,
              brightness: brightness,
              child: RepaintBoundary(
                key: boundaryKey,
                child: const AssistantSettingsEditPage(
                  assistantId: _assistantId,
                ),
              ),
            ),
          );
          await _openPromptsTab(tester);
          final toggle = find.byWidgetPredicate(
            (w) => w is IosSwitch && w.semanticLabel == 'Use ISO 8601 format',
          );
          await tester.ensureVisible(toggle);
          await tester.pumpAndSettle();
          expect(tester.widget<IosSwitch>(toggle).value, isFalse);
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(provider.getById(_assistantId)!.useIso8601TimeFormat, isTrue);
          final saved = Assistant.decodeList(
            provider.preferences.getString('assistants_v1')!,
          ).single;
          expect(saved.useIso8601TimeFormat, isTrue);
          expect(tester.takeException(), isNull);

          final info = find.byWidgetPredicate(
            (w) =>
                w is IosIconButton && w.semanticLabel == 'Appended time format',
          );
          await tester.ensureVisible(info);
          await tester.tap(info);
          await tester.pumpAndSettle();
          expect(
            find.textContaining('<current_time>2026-08-08T14:30:05'),
            findsOneWidget,
          );
          await tester.tap(find.text('Got it'));
          await tester.pumpAndSettle();

          await provider.updateAssistant(
            provider
                .getById(_assistantId)!
                .copyWith(appendCurrentTimeToUserMessage: false),
          );
          await tester.pumpAndSettle();
          expect(toggle, findsNothing);
          expect(provider.getById(_assistantId)!.useIso8601TimeFormat, isTrue);
          await provider.updateAssistant(
            provider
                .getById(_assistantId)!
                .copyWith(appendCurrentTimeToUserMessage: true),
          );
          await tester.pumpAndSettle();
          expect(tester.widget<IosSwitch>(toggle).value, isTrue);
          await tester.ensureVisible(toggle);
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(provider.getById(_assistantId)!.useIso8601TimeFormat, isFalse);

          // Isolate this card so unrelated settings do not affect narrow layout checks.
          final card = tester.widget<SectionCard>(
            find.ancestor(of: toggle, matching: find.byType(SectionCard)),
          );
          tester.view.physicalSize = size;
          await tester.pumpWidget(
            _buildHarness(
              assistantProvider: provider,
              chatService: bundle.chatService,
              memoryV2: bundle.memoryV2,
              pipeline: bundle.pipeline,
              brightness: brightness,
              child: RepaintBoundary(
                key: boundaryKey,
                child: Scaffold(
                  body: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: SingleChildScrollView(child: card),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final cardRect = tester.getRect(find.byType(SectionCard));
          final switchRect = tester.getRect(toggle);
          expect(cardRect.contains(switchRect.topLeft), isTrue);
          expect(cardRect.contains(switchRect.bottomRight), isTrue);
          final screenshotDir = Platform.environment['KELIVO_TIME_SCREENSHOTS'];
          if (screenshotDir != null) {
            await tester.runAsync(() async {
              final boundary =
                  boundaryKey.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final image = await boundary.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await Directory(screenshotDir).create(recursive: true);
              await File(
                '$screenshotDir/time-${size.width.toInt()}-${brightness.name}.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        },
      );
    }
  }

  testWidgets('append current time info dialog shows format example', (
    tester,
  ) async {
    final bundle = await _createAssistantProvider(tester);
    final assistantProvider = bundle.assistantProvider;
    _setLargeSurface(tester);
    await tester.pumpWidget(
      _buildHarness(
        assistantProvider: assistantProvider,
        chatService: bundle.chatService,
        memoryV2: bundle.memoryV2,
        pipeline: bundle.pipeline,
        child: const AssistantSettingsEditPage(assistantId: _assistantId),
      ),
    );
    await _openPromptsTab(tester);

    final infoButton = tester.widget<IosIconButton>(
      find.byWidgetPredicate(
        (widget) =>
            widget is IosIconButton &&
            widget.icon == Lucide.BadgeInfo &&
            widget.semanticLabel == 'Appended time format',
      ),
    );
    infoButton.onTap!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Appended time format'), findsWidgets);
    expect(find.textContaining(_formatExample), findsOneWidget);
  });
}
