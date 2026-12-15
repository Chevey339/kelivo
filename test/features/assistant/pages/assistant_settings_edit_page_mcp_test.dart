import 'package:Kelivo/features/media/widgets/creation_controls.dart';
import 'package:Kelivo/shared/widgets/ios_checkbox.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/plain_text_input.dart';
import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'dart:io';
import "../../../support/business_test_harness.dart";
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/models/reasoning_request.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/memory_provider.dart';
import 'package:Kelivo/core/providers/memory_provider_v2.dart';
import 'package:Kelivo/core/providers/quick_phrase_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/memory/memory_pipeline.dart';
import 'package:Kelivo/core/services/memory/memory_repository.dart';
import 'package:Kelivo/features/assistant/pages/assistant_settings_edit_page.dart';
import 'package:Kelivo/features/home/services/local_tools_service.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';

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

const _assistantId = 'assistant-mcp-test';

Future<
  ({
    AssistantProvider assistantProvider,
    ChatService chatService,
    MemoryProviderV2 memoryV2,
    MemoryPipelineService pipeline,
  })
>
_createAssistantProvider(WidgetTester tester) async {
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
      'assistants_v1': Assistant.encodeList(const [
        Assistant(id: _assistantId, name: 'Test Assistant', temperature: 0.6),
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
  Locale? locale,
  required AssistantProvider assistantProvider,
  required ChatService chatService,
  required MemoryProviderV2 memoryV2,
  required MemoryPipelineService pipeline,
  required Widget child,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) => SettingsProvider(assistantProvider.preferences),
      ),
      ChangeNotifierProvider.value(value: assistantProvider),
      ChangeNotifierProvider(
        create: (_) => McpProvider(preferences: assistantProvider.preferences),
      ),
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
    ],
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('assistant edit page shows MCP tab on mobile', (tester) async {
    final bundle = await _createAssistantProvider(tester);
    final assistantProvider = bundle.assistantProvider;

    await tester.pumpWidget(
      _buildHarness(
        assistantProvider: assistantProvider,
        chatService: bundle.chatService,
        memoryV2: bundle.memoryV2,
        pipeline: bundle.pipeline,
        child: const AssistantSettingsEditPage(assistantId: _assistantId),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('MCP'), findsOneWidget);
  });

  testWidgets('long assistant tab labels fit and scroll on a narrow phone', (
    tester,
  ) async {
    final bundle = await _createAssistantProvider(tester);
    await tester.pumpWidget(
      _buildHarness(
        assistantProvider: bundle.assistantProvider,
        chatService: bundle.chatService,
        memoryV2: bundle.memoryV2,
        pipeline: bundle.pipeline,
        child: const AssistantSettingsEditPage(assistantId: _assistantId),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('MCP'));
    await tester.pumpAndSettle();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpAndSettle();

    for (final label in ['Local Tools', 'Quick Phrase', 'Regex Replace']) {
      final tab = find.text(label);
      await tester.ensureVisible(tab);
      expect(
        tester.renderObject<RenderParagraph>(tab).didExceedMaxLines,
        isFalse,
        reason: label,
      );
    }
    await tester.tap(find.text('Regex Replace'));
    await tester.pumpAndSettle();
    expect(find.text('Add Regex Rule'), findsOneWidget);
  });

  testWidgets('assistant MCP customization switch defaults off and persists', (
    tester,
  ) async {
    final bundle = await _createAssistantProvider(tester);
    final assistants = bundle.assistantProvider;
    await tester.pumpWidget(
      _buildHarness(
        assistantProvider: assistants,
        chatService: bundle.chatService,
        memoryV2: bundle.memoryV2,
        pipeline: bundle.pipeline,
        child: const AssistantSettingsEditPage(assistantId: _assistantId),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('MCP'));
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(AssistantSettingsEditPage)),
    )!;
    expect(find.text(l10n.assistantConversationMcpTitle), findsOneWidget);
    expect(assistants.getById(_assistantId)!.allowConversationMcp, isFalse);
    await tester.tap(find.text(l10n.assistantConversationMcpTitle));
    await tester.runAsync(() async {
      for (var i = 0; i < 50; i++) {
        final saved = Assistant.decodeList(
          assistants.preferences.getString('assistants_v1') ?? '[]',
        );
        if (saved.single.allowConversationMcp) return;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    expect(assistants.getById(_assistantId)!.allowConversationMcp, isTrue);
    expect(
      Assistant.decodeList(
        assistants.preferences.getString('assistants_v1')!,
      ).single.allowConversationMcp,
      isTrue,
    );
    await tester.tap(find.text(l10n.assistantConversationMcpTitle));
    await tester.pumpAndSettle();
    expect(assistants.getById(_assistantId)!.allowConversationMcp, isFalse);
  });

  testWidgets(
    'image tool saves per-model defaults and resets them',
    (tester) async {
      final bundle = await _createAssistantProvider(tester);
      final assistants = bundle.assistantProvider;
      await tester.pumpWidget(
        _buildHarness(
          assistantProvider: assistants,
          chatService: bundle.chatService,
          memoryV2: bundle.memoryV2,
          pipeline: bundle.pipeline,
          child: const AssistantSettingsEditPage(assistantId: _assistantId),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(AssistantSettingsEditPage));
      final settings = context.read<SettingsProvider>();
      final l10n = AppLocalizations.of(context)!;
      const id = 'gemini-nano-banana-3';
      final google = ProviderConfig.defaultsFor(
        'Gemini',
      ).copyWith(enabled: true, apiKey: 'fixture', models: [id]);
      await settings.loaded;
      await settings.setProviderConfig(google.id, google);
      await settings.setCreationModel(CreationModelSlot.image, (
        providerKey: google.id,
        modelId: id,
      ));
      if (Theme.of(context).platform == TargetPlatform.android) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 780);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
      }
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Local Tools'));
      final gear = find.byTooltip(l10n.creationParameters);
      await tap(gear);
      expect(find.text(l10n.creationToolDefaultsHelp), findsOneWidget);
      expect(find.text(l10n.creationQuality), findsNothing);
      await tap(find.text('16:9'));
      await tap(find.text('4K'));
      await tap(find.text('JPEG'));
      await tap(find.text(l10n.defaultModelPageSave));
      final restored = Assistant.decodeList(
        assistants.preferences.getString('assistants_v1')!,
      ).single;
      expect(restored.imageToolDefaults, {
        '${google.id}::$id': {
          'aspect_ratio': '16:9',
          'size': '4K',
          'format': 'jpeg',
        },
      });

      await tap(gear);
      await tap(find.text(l10n.creationTransparentOption));
      expect(find.text('JPEG'), findsNothing);
      await tap(find.text(l10n.defaultModelPageSave));
      expect(
        assistants.getById(_assistantId)!.imageToolDefaults.values.single,
        isNot(contains('format')),
      );
      await tap(gear);
      await tap(find.text(l10n.defaultModelPageResetDefault));
      expect(find.text('JPEG'), findsOneWidget);
      await tap(find.text(l10n.defaultModelPageSave));
      expect(assistants.getById(_assistantId)!.imageToolDefaults, isEmpty);

      await tap(gear);
      await tap(find.text('2K'));
      // Changing the default model does not discard pending edits when the
      // new protocol has no generation controls.
      final relay = google.copyWith(
        id: 'relay',
        modelOverrides: {
          id: {
            'media': {'protocol': 'chatImage'},
          },
        },
      );
      await settings.setProviderConfig(relay.id, relay);
      await settings.setCreationModel(CreationModelSlot.image, (
        providerKey: relay.id,
        modelId: id,
      ));
      await tester.pumpAndSettle();
      expect(find.text(l10n.creationNoCommonOptions), findsOneWidget);
      await tap(find.text(l10n.defaultModelPageSave));
      expect(assistants.getById(_assistantId)!.imageToolDefaults, {
        '${google.id}::$id': {'size': '2K'},
      });
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );

  testWidgets('assistant local tools page uses clock icon for time info', (
    tester,
  ) async {
    final bundle = await _createAssistantProvider(tester);
    final assistantProvider = bundle.assistantProvider;

    await tester.pumpWidget(
      _buildHarness(
        assistantProvider: assistantProvider,
        chatService: bundle.chatService,
        memoryV2: bundle.memoryV2,
        pipeline: bundle.pipeline,
        child: const AssistantSettingsEditPage(assistantId: _assistantId),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Local Tools'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Time Info'), findsOneWidget);
    final timeInfoRow = find
        .ancestor(of: find.text('Time Info'), matching: find.byType(Row))
        .first;
    expect(
      find.descendant(
        of: timeInfoRow,
        matching: find.byWidgetPredicate(
          (widget) => widget is Icon && widget.icon == Lucide.clock,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: timeInfoRow,
        matching: find.byWidgetPredicate(
          (widget) => widget is Icon && widget.icon == Lucide.Calendar,
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('blocked location permission offers settings and can recover', (
    tester,
  ) async {
    const channel = MethodChannel('app.device_tools');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });
    var granted = false;
    var permanentlyDenied = false;
    var settingsOpened = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'hasLocationPermission':
          return granted;
        case 'requestLocationPermission':
          if (permanentlyDenied) {
            throw PlatformException(
              code: DeviceLocalTools.locationPermissionPermanentlyDenied,
            );
          }
          return false;
        case 'openAppSettings':
          settingsOpened = true;
          return null;
        default:
          fail('Unexpected device call: ${call.method}');
      }
    });
    final bundle = await _createAssistantProvider(tester);
    await tester.pumpWidget(
      _buildHarness(
        assistantProvider: bundle.assistantProvider,
        chatService: bundle.chatService,
        memoryV2: bundle.memoryV2,
        pipeline: bundle.pipeline,
        child: const AppSnackBarOverlay(
          child: AssistantSettingsEditPage(assistantId: _assistantId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Local Tools'));
    await tester.pumpAndSettle();
    final locationTitle = find.text('Current Location');
    await tester.ensureVisible(locationTitle);
    await tester.pumpAndSettle();
    final locationSwitch = find.descendant(
      of: find.ancestor(of: locationTitle, matching: find.byType(Row)).first,
      matching: find.byType(IosSwitch),
    );

    // Ordinary denial should not redirect or offer a permanent-denial action.
    await tester.tap(locationSwitch);
    await tester.pumpAndSettle();
    expect(find.text('Open Settings'), findsNothing);
    expect(tester.widget<IosSwitch>(locationSwitch).value, isFalse);

    permanentlyDenied = true;
    await tester.tap(locationSwitch);
    await tester.pumpAndSettle();
    expect(find.text('Open Settings'), findsOneWidget);
    expect(
      find.text(
        'Location permission is blocked. Allow location access in system settings, then turn this tool on again.',
      ),
      findsOneWidget,
    );
    expect(settingsOpened, isFalse);
    expect(tester.widget<IosSwitch>(locationSwitch).value, isFalse);
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    expect(settingsOpened, isTrue);

    granted = true;
    await tester.tap(locationSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<IosSwitch>(locationSwitch).value, isTrue);
    expect(
      bundle.assistantProvider.getById(_assistantId)!.localToolIds,
      contains(LocalToolNames.currentLocation),
    );
    // Drain the notification's dismissal timer before disposing its navigator.
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  for (final desktop in [false, true]) {
    testWidgets(
      'delegation settings persist the roster, limits, models and description: desktop=$desktop',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1200, 800)
            : const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final bundle = await _createAssistantProvider(tester);
        final assistants = bundle.assistantProvider;
        await tester.pumpWidget(
          _buildHarness(
            locale: desktop ? null : const Locale('zh'),
            assistantProvider: assistants,
            chatService: bundle.chatService,
            memoryV2: bundle.memoryV2,
            pipeline: bundle.pipeline,
            child: desktop
                ? Scaffold(
                    body: Builder(
                      builder: (context) => TextButton(
                        onPressed: () => showAssistantDesktopDialog(
                          context,
                          assistantId: _assistantId,
                        ),
                        child: const Text('open'),
                      ),
                    ),
                  )
                : const AssistantSettingsEditPage(assistantId: _assistantId),
          ),
        );
        await tester.pumpAndSettle();
        if (desktop) {
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
        }
        final l = AppLocalizations.of(
          tester.element(find.byType(Navigator).first),
        )!;
        final tab = find.text(l.subagentDelegation);
        await tester.ensureVisible(tab);
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(assistants.getById(_assistantId)!.delegationEnabled, isFalse);
        await tester.tap(find.text(l.subagentEnable));
        await tester.pumpAndSettle();
        expect(assistants.getById(_assistantId)!.delegationEnabled, isTrue);
        expect(find.text(l.subagentGeneral), findsOneWidget);
        final general = find.byWidgetPredicate(
          (w) => w is IosCheckbox && w.semanticLabel == l.subagentGeneral,
        );
        expect(tester.widget<IosCheckbox>(general).value, isTrue);
        await tester.tap(find.text(l.subagentGeneral));
        await tester.pumpAndSettle();
        expect(tester.widget<IosCheckbox>(general).value, isFalse);
        expect(find.text(l.subagentRosterEmpty), findsOneWidget);
        expect(assistants.getById(_assistantId)!.delegationEnabled, isTrue);
        await tester.tap(general);
        await tester.pumpAndSettle();
        expect(
          assistants.getById(_assistantId)!.generalSubagentEnabled,
          isTrue,
        );
        expect(find.text(l.subagentRosterEmpty), findsNothing);
        final inc = find.byTooltip(l.genuiIncrease(l.subagentConcurrency));
        await tester.ensureVisible(inc);
        await tester.tap(inc);
        await tester.pumpAndSettle();
        final settings = tester.element(inc).read<SettingsProvider>();
        expect(settings.subagentConcurrency, 4);
        final list = find
            .ancestor(of: inc, matching: find.byType(Scrollable))
            .first;
        final rounds = find.text(l.subagentRounds);
        await tester.scrollUntilVisible(rounds, 120, scrollable: list);
        await tester.tap(rounds);
        await tester.pumpAndSettle();
        final number = find.byType(EditableText).hitTestable().last;
        if (desktop) {
          final save = find.ancestor(
            of: find.text(
              MaterialLocalizations.of(tester.element(number)).saveButtonLabel,
            ),
            matching: find.byType(CreationAction),
          );
          await tester.enterText(number, '0');
          await tester.pump();
          expect(tester.widget<CreationAction>(save).onPressed, isNull);
        }
        await tester.enterText(number, '18');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(settings.subagentMaxRequests, 18);
        final choices = find.text(l.subagentModelChoices);
        await tester.scrollUntilVisible(choices, 100, scrollable: list);
        expect(find.text(l.subagentModelChoicesHelp), findsNothing);
        void expectInlineCount(int count) {
          final detail = find.text(l.subagentModelChoicesCount(count));
          expect(
            tester.getCenter(detail).dy,
            closeTo(tester.getCenter(choices).dy, 1),
          );
          expect(
            tester.getCenter(detail).dx,
            greaterThan(tester.getCenter(choices).dx),
          );
        }

        expectInlineCount(0);
        await settings.setProviderConfig(
          'models',
          ProviderConfig.defaultsFor('models').copyWith(
            enabled: true,
            models: ['quick', 'writer', 'slow', 'vectors', 'off'],
            disabledModels: {'off'},
            modelOverrides: const {
              'vectors': {'type': 'embedding'},
            },
          ),
        );
        await settings.togglePinModel('models', 'slow');
        await tester.pumpAndSettle();
        expect(find.text(l.subagentModelChoicesCount(0)), findsOneWidget);
        final picker = find.byKey(const ValueKey('model-selector-scroll'));
        Future<void> openModels() async {
          await tester.ensureVisible(choices);
          await tester.tap(choices);
          await tester.pumpAndSettle();
          expect(picker, findsOneWidget);
          expect(find.byTooltip(l.subagentModelChoicesHelp), findsOneWidget);
          expect(
            find.byType(BottomSheet),
            desktop ? findsNothing : findsOneWidget,
          );
        }

        Finder checkbox(String name) => find.descendant(
          of: picker,
          matching: find.byWidgetPredicate(
            (w) => w is IosCheckbox && w.semanticLabel == name,
          ),
        );
        Future<void> search(String query) async {
          final field = find.byWidgetPredicate(
            (w) =>
                w is PlainTextInput &&
                w.placeholder ==
                    (desktop
                        ? l.modelSelectSheetDesktopSearchHint
                        : l.modelSelectSheetSearchHint),
          );
          await tester.enterText(
            find.descendant(of: field, matching: find.byType(EditableText)),
            query,
          );
          await tester.pumpAndSettle();
        }

        await openModels();
        await search('models');
        expect(checkbox('vectors'), findsNothing);
        expect(checkbox('off'), findsNothing);
        expect(
          tester.widget<IosCheckbox>(checkbox('slow').first).value,
          isFalse,
        );
        await tester.tap(checkbox('quick'));
        await tester.pumpAndSettle();
        final selected = find.byKey(const ValueKey('model-filter-selected'));
        expect(
          find.descendant(of: selected, matching: find.text('1/12')),
          findsOneWidget,
        );
        expect(
          tester.getCenter(selected).dy,
          tester.getCenter(find.byKey(const ValueKey('model-filter-all'))).dy,
        );
        await search('writer');
        if (desktop) {
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        } else {
          await tester.tap(
            find.descendant(
              of: picker,
              matching: find.text('writer', findRichText: true),
            ),
          );
        }
        await tester.pumpAndSettle();
        expect(settings.subagentModels, isEmpty);
        expect(
          find.descendant(of: selected, matching: find.text('2/12')),
          findsOneWidget,
        );
        await tester.tap(selected);
        await tester.pumpAndSettle();
        for (final name in ['quick', 'writer']) {
          expect(tester.widget<IosCheckbox>(checkbox(name)).value, isTrue);
        }
        expect(checkbox('slow'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('model-filter-all')));
        await tester.pumpAndSettle();
        expect(checkbox('slow'), findsWidgets);
        final done = find.ancestor(
          of: find.text(l.homePageDone).last,
          matching: find.byType(CreationAction),
        );
        final target = tester.getRect(done);
        final fill = tester.getRect(
          find.descendant(of: done, matching: find.byType(AnimatedContainer)),
        );
        expect(target.height, greaterThanOrEqualTo(44));
        expect(fill.height, lessThanOrEqualTo(28));
        await tester.tapAt(target.topCenter + const Offset(0, 2));
        await tester.pumpAndSettle();
        expect(settings.subagentModels, [
          (providerKey: 'models', modelId: 'quick'),
          (providerKey: 'models', modelId: 'writer'),
        ]);
        expectInlineCount(2);
        await openModels();
        await tester.tap(find.text(l.modelSelectSheetClearSelection));
        await tester.pumpAndSettle();
        Navigator.of(tester.element(picker)).pop();
        await tester.pumpAndSettle();
        expect(settings.subagentModels, hasLength(2));
        await openModels();
        await tester.tap(find.text(l.modelSelectSheetClearSelection));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l.homePageDone).last);
        await tester.pumpAndSettle();
        expect(settings.subagentModels, isEmpty);
        expect(settings.pinnedModels, {'models::slow'});
        expect(find.text(l.subagentModelChoicesCount(0)), findsOneWidget);
        final eligible = find.text(l.subagentEligible);
        await tester.scrollUntilVisible(eligible, 120, scrollable: list);
        await tester.tap(eligible);
        await tester.pumpAndSettle();
        final input = find.byWidgetPredicate(
          (w) =>
              w is PlainTextInput && w.placeholder == l.subagentDescriptionHint,
        );
        await tester.scrollUntilVisible(input, 120, scrollable: list);
        await tester.enterText(
          find.descendant(of: input, matching: find.byType(EditableText)),
          '研🧑‍💻',
        );
        await tester.pumpAndSettle();
        expect(assistants.getById(_assistantId)!.subagentDescription, '研🧑‍💻');
        expect(find.text('2 / 300'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(
        desktop ? TargetPlatform.macOS : TargetPlatform.iOS,
      ),
    );
  }

  testWidgets('assistant desktop dialog shows MCP menu item', (tester) async {
    final bundle = await _createAssistantProvider(tester);
    final assistantProvider = bundle.assistantProvider;

    await tester.pumpWidget(
      _buildHarness(
        assistantProvider: assistantProvider,
        chatService: bundle.chatService,
        memoryV2: bundle.memoryV2,
        pipeline: bundle.pipeline,
        child: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => showAssistantDesktopDialog(
                  context,
                  assistantId: _assistantId,
                ),
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('MCP'), findsOneWidget);
  });
}
