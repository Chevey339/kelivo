import 'dart:async';

import "../../../support/business_test_harness.dart";
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/tts_provider.dart';
import 'package:Kelivo/core/services/tts/network_tts.dart';
import 'package:Kelivo/desktop/setting/tts_services_pane.dart';
import 'package:Kelivo/features/settings/pages/tts_services_page.dart';
import 'package:Kelivo/features/settings/widgets/voice_service_widgets.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const ttsChannel = MethodChannel('flutter_tts');
  const audioGlobalChannel = MethodChannel('xyz.luan/audioplayers.global');
  const audioChannel = MethodChannel('xyz.luan/audioplayers');
  final geminiModelField = find.byWidgetPredicate(
    (w) => w is TextField && w.controller?.text == 'gemini-3.8-flash-lite-tts',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(const {});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ttsChannel, (call) async {
          switch (call.method) {
            case 'getLanguages':
              return const <String>['en-US'];
            case 'getEngines':
              return const <String>['test-tts'];
            case 'isLanguageAvailable':
              return true;
            default:
              return null;
          }
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioGlobalChannel, (_) async => null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioChannel, (_) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ttsChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioGlobalChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioChannel, null);
  });

  testWidgets('mobile add network TTS opens a full page editor', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    final tts = TtsProvider(preferences: createBusinessTestPreferences());
    addTearDown(tts.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<TtsProvider>.value(value: tts),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: TtsServicesPage(),
        ),
      ),
    );

    final settingsActionY = tester.getCenter(find.byTooltip('TTS settings')).dy;
    final ttsAddY = tester.getCenter(find.byTooltip('Add')).dy;
    final asrAddY = tester
        .getCenter(find.byTooltip('Add speech recognition service'))
        .dy;
    expect(ttsAddY, greaterThan(settingsActionY + 20));
    expect(asrAddY, greaterThan(ttsAddY));

    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();

    expect(find.text('Add TTS Service'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('OpenAI Realtime'), findsWidgets);
    expect(find.text('OpenAI Compatible'), findsOneWidget);
    expect(find.text('Endpoint'), findsOneWidget);
    expect(find.text('Style / voice description'), findsOneWidget);
    expect(find.text('xAI'), findsOneWidget);

    await tester.tap(find.text('xAI'));
    await tester.pumpAndSettle();

    expect(find.text('Model'), findsNothing);
    expect(find.text('Language'), findsOneWidget);

    await tester.tap(find.text('Azure'));
    await tester.pumpAndSettle();

    expect(find.text('Model'), findsNothing);
    expect(find.text('Language'), findsOneWidget);
  });

  for (final desktop in [false, true]) {
    testWidgets(
      'TTS settings gate regeneration on cached playback (desktop=$desktop)',
      (tester) async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        final tts = TtsProvider(preferences: createBusinessTestPreferences());
        addTearDown(tts.dispose);
        await _pumpVoiceServices(
          tester,
          settings: settings,
          tts: tts,
          desktop: desktop,
        );
        await tester.tap(find.byTooltip('TTS settings'));
        await tester.pumpAndSettle();

        expect(find.text('TTS Settings'), findsOneWidget);
        expect(find.text('Auto-play Assistant Replies'), findsOneWidget);
        expect(find.text('Reuse Audio for Replay'), findsOneWidget);
        expect(find.text('Text Selection'), findsOneWidget);
        Finder toggle(String label) => find.byWidgetPredicate(
          (widget) => widget is IosSwitch && widget.semanticLabel == label,
        );
        final reuse = toggle('Reuse Audio for Replay');
        final regenerate = toggle('Show “Regenerate Speech”');
        expect(regenerate, findsNothing);
        await tester.tap(reuse);
        await tester.pumpAndSettle();
        expect(tester.widget<IosSwitch>(regenerate).value, isFalse);
        await tester.tap(regenerate);
        await tester.pumpAndSettle();
        expect(tts.showRegenerateSpeech, isTrue);
        await tester.tap(reuse);
        await tester.pumpAndSettle();
        expect(regenerate, findsNothing);
        expect(tts.showRegenerateSpeech, isFalse);
      },
    );
  }

  testWidgets('mobile TTS editor exposes provider advanced fields', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    final tts = TtsProvider(preferences: createBusinessTestPreferences());
    addTearDown(tts.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<TtsProvider>.value(value: tts),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: TtsServicesPage(),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Gemini'));
    await tester.pumpAndSettle();
    expect(geminiModelField, findsOneWidget);

    await tester.tap(find.text('MiniMax'));
    await tester.pumpAndSettle();
    expect(find.text('Auto match'), findsOneWidget);
    expect(find.text('Volume'), findsOneWidget);
    expect(find.text('Language boost'), findsOneWidget);
    expect(find.text('Generate subtitles'), findsNothing);
    expect(find.text('whisper'), findsNothing);
    expect(find.text('flac'), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);

    await tester.tap(find.text('Qwen Audio'));
    await tester.pumpAndSettle();
    expect(find.text('Workspace ID'), findsOneWidget);
    expect(find.text('Region'), findsOneWidget);
    expect(find.text('Audio format'), findsOneWidget);

    final regionField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.controller?.text == 'cn-beijing',
    );
    expect(regionField, findsOneWidget);
    expect(
      tester.getTopLeft(regionField).dy,
      greaterThan(tester.getBottomLeft(find.text('Region')).dy),
    );
    expect(
      tester.getTopLeft(regionField).dx,
      closeTo(tester.getTopLeft(find.text('Region')).dx, 1),
    );

    final audioFormatRow = find.byWidgetPredicate(
      (widget) =>
          widget is VoiceServiceMobileSelectRow<String> &&
          widget.label == 'Audio format',
    );
    final selectedMp3 = find.descendant(
      of: audioFormatRow,
      matching: find.text('mp3'),
    );
    expect(audioFormatRow, findsOneWidget);
    expect(selectedMp3, findsOneWidget);
    expect(
      tester.getRect(audioFormatRow).right - tester.getRect(selectedMp3).right,
      lessThan(44),
    );

    await tester.tap(find.text('StepFun'));
    await tester.pumpAndSettle();
    expect(find.text('Output format'), findsOneWidget);
    expect(find.text('Style / voice description'), findsOneWidget);
    expect(find.text('flac'), findsNothing);

    await tester.tap(find.text('Fish Audio'));
    await tester.pumpAndSettle();
    expect(find.text('Temperature'), findsOneWidget);
    expect(find.text('Top P'), findsOneWidget);
    expect(find.text('Latency'), findsOneWidget);

    await tester.tap(find.text('ElevenLabs'));
    await tester.pumpAndSettle();
    expect(find.text('Output format'), findsOneWidget);

    await tester.tap(find.text('MiMo'));
    await tester.pumpAndSettle();
    expect(find.text('Style / voice description'), findsOneWidget);
    expect(find.text('Streaming'), findsOneWidget);

    final mobileModelField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.controller?.text == 'mimo-v2.5-tts',
    );
    expect(mobileModelField, findsOneWidget);
    await tester.enterText(mobileModelField, 'mimo-future-tts');
    await tester.pump();
    final customModelField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.controller?.text == 'mimo-future-tts',
    );
    final customModelTextField = tester.widget<TextField>(customModelField);
    expect(customModelTextField.controller?.text, 'mimo-future-tts');
    await tester.enterText(customModelField, 'mimo-v2.5-tts-voiceclone');
    await tester.pump();
    await tester.dragUntilVisible(
      find.text('Choose reference audio'),
      find.byType(ListView),
      const Offset(0, -180),
    );
    expect(find.text('Reference audio (WAV/MP3 data URI)'), findsOneWidget);
    expect(find.text('Choose reference audio'), findsOneWidget);
  });

  testWidgets('desktop TTS editor exposes provider advanced fields', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = SettingsProvider(createBusinessTestPreferences());
    final tts = TtsProvider(preferences: createBusinessTestPreferences());
    addTearDown(tts.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<TtsProvider>.value(value: tts),
        ],
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: DesktopTtsServicesPane()),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Add TTS Service'), findsOneWidget);
    expect(find.byType(VoiceServiceSelectRow<NetworkTtsKind>), findsOneWidget);

    Future<void> selectProvider(String current, String next) async {
      await tester.tap(find.text(current).first);
      await tester.pumpAndSettle();
      final option = find.text(next).last;
      await tester.ensureVisible(option);
      await tester.tap(option);
      await tester.pumpAndSettle();
    }

    expect(find.text('Endpoint'), findsOneWidget);
    expect(find.text('Style / voice description'), findsOneWidget);
    await selectProvider('OpenAI Realtime', 'OpenAI Compatible');
    expect(find.text('API Base URL'), findsOneWidget);
    expect(find.text('Style / voice description'), findsNothing);

    await selectProvider('OpenAI Compatible', 'Gemini');
    expect(geminiModelField, findsOneWidget);

    await selectProvider('Gemini', 'Fish Audio');
    expect(find.text('Temperature'), findsOneWidget);
    expect(find.text('Top P'), findsOneWidget);
    expect(find.text('Latency'), findsOneWidget);

    await selectProvider('Fish Audio', 'MiniMax');
    expect(find.text('Auto match'), findsOneWidget);
    expect(find.text('Volume'), findsOneWidget);
    expect(find.text('Generate subtitles'), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);

    await selectProvider('MiniMax', 'Qwen Audio');
    expect(find.text('Workspace ID'), findsOneWidget);
    expect(find.text('Region'), findsOneWidget);
    expect(find.text('Audio format'), findsOneWidget);

    await selectProvider('Qwen Audio', 'StepFun');
    expect(find.text('Output format'), findsOneWidget);
    expect(find.text('Style / voice description'), findsOneWidget);

    await selectProvider('StepFun', 'MiMo');
    expect(find.text('Style / voice description'), findsOneWidget);
    expect(find.text('Streaming'), findsOneWidget);

    final desktopModelField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.controller?.text == 'mimo-v2.5-tts',
    );
    expect(desktopModelField, findsOneWidget);
    await tester.enterText(desktopModelField, 'mimo-future-tts');
    await tester.pump();
    expect(find.text('mimo-future-tts'), findsOneWidget);

    await selectProvider('MiMo', 'ElevenLabs');
    expect(find.text('Output format'), findsOneWidget);

    await selectProvider('ElevenLabs', 'Azure');
    expect(find.text('Model'), findsNothing);
    expect(find.text('Language'), findsOneWidget);
  });

  for (final desktop in [false, true]) {
    testWidgets(
      'Volcengine presets and custom voices on ${desktop ? 'desktop' : 'mobile'}',
      (tester) async {
        if (!desktop) {
          tester.view.physicalSize = const Size(430, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
        }
        final settings = SettingsProvider(createBusinessTestPreferences());
        final tts = TtsProvider(preferences: createBusinessTestPreferences());
        addTearDown(tts.dispose);
        await _pumpVoiceServices(
          tester,
          settings: settings,
          tts: tts,
          desktop: desktop,
        );
        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        Finder field(String value) => find.byWidgetPredicate(
          (w) => w is TextField && w.controller?.text == value,
        );
        final apiKey = find.byWidgetPredicate(
          (w) => w is TextField && w.obscureText,
        );
        await tap(find.byTooltip('Add'));
        await tester.enterText(apiKey, 'unrelated-key');
        if (desktop) await tap(find.text('OpenAI Realtime').first);
        await tap(find.text('Volcengine'));
        expect(tester.widget<TextField>(apiKey).controller?.text, isEmpty);
        expect(find.text('Doubao Speech API Key'), findsOneWidget);
        expect(find.text('X-Api-Key only'), findsOneWidget);
        expect(field(VolcengineTtsModel.v3.baseUrl), findsOneWidget);
        expect(find.text('Tuanzi'), findsOneWidget);
        await tester.enterText(apiKey, 'speech-key');
        await tap(find.text('Seed TTS 3.0'));
        await tap(find.text('Seed TTS 2.0'));
        expect(field(VolcengineTtsModel.v2.baseUrl), findsOneWidget);
        await tap(find.text('Vivi'));
        await tap(find.text('Yunzhou'));
        await tap(desktop ? find.text('Add').last : find.byTooltip('Add'));
        final saved = settings.selectedTtsService as VolcengineTtsOptions;
        expect(saved.model, VolcengineTtsModel.v2);
        expect(saved.voiceId, 'zh_male_m191_uranus_bigtts');
        await tap(_iconBeside('Volcengine', Lucide.Settings2));
        expect(find.text('Yunzhou'), findsOneWidget);
        expect(tester.widget<TextField>(apiKey).controller?.text, 'speech-key');
        const gateway = 'https://gateway.example/voice';
        await tester.enterText(field(saved.baseUrl), gateway);
        await tap(find.text('Seed TTS 2.0'));
        await tap(find.text('Seed TTS 3.0'));
        expect(field(gateway), findsOneWidget);
        await tap(find.text('Tuanzi'));
        await tap(find.text('Custom'));
        expect(find.text('Voice ID'), findsOneWidget);
        final save = desktop ? find.text('Save') : find.byTooltip('Save');
        await tap(save);
        expect(settings.ttsServices.single.toJson(), saved.toJson());
        expect(find.text('Voice ID'), findsOneWidget);
        expect(
          AppSnackBarManager().activeToasts.first.notification.message,
          'Enter a valid voice ID for the selected model.',
        );
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'my-voice');
        await tap(save);
        final edited = settings.selectedTtsService as VolcengineTtsOptions;
        expect(edited.id, saved.id);
        expect(edited.model, VolcengineTtsModel.v3);
        expect(edited.baseUrl, gateway);
        expect(edited.voiceId, 'my-voice');
        await tap(_iconBeside('Volcengine', Lucide.Settings2));
        expect(find.text('Custom'), findsOneWidget);
        expect(field('my-voice'), findsOneWidget);
        if (desktop) {
          await tap(
            find.descendant(
              of: find.byType(VoiceServiceSelectRow<NetworkTtsKind>),
              matching: find.text('Volcengine'),
            ),
          );
        }
        await tap(find.text('DeepSeek'));
        expect(tester.widget<TextField>(apiKey).controller?.text, isEmpty);
        expect(find.text('X-Api-Key only'), findsNothing);
      },
    );

    testWidgets(
      'adds and edits a DeepSeek voice on ${desktop ? 'desktop' : 'mobile'}',
      (tester) async {
        if (!desktop) {
          tester.view.physicalSize = const Size(430, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
        }
        final settings = SettingsProvider(createBusinessTestPreferences());
        final tts = TtsProvider(preferences: createBusinessTestPreferences());
        addTearDown(tts.dispose);
        await _pumpVoiceServices(
          tester,
          settings: settings,
          tts: tts,
          desktop: desktop,
        );
        await tester.tap(find.byTooltip('Add'));
        await tester.pumpAndSettle();
        if (desktop) {
          await tester.tap(find.text('OpenAI Realtime').first);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('DeepSeek'));
        await tester.pumpAndSettle();
        expect(find.text('Model'), findsNothing);
        expect(find.text('Language'), findsNothing);
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is TextField &&
                w.controller?.text == 'https://api.deepseek.com/v1',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Stella (female)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tide (male)'));
        await tester.pumpAndSettle();
        final keyField = find.byWidgetPredicate(
          (w) => w is TextField && w.obscureText,
        );
        await tester.enterText(keyField, 'test-key');
        await tester.tap(
          desktop ? find.text('Add').last : find.byTooltip('Add'),
        );
        await tester.pumpAndSettle();
        final saved = settings.selectedTtsService as DeepSeekTtsOptions;
        expect(saved.apiKey, 'test-key');
        expect(saved.voiceId, 'tide');
        expect(saved.baseUrl, 'https://api.deepseek.com/v1');

        await tester.tap(_iconBeside('DeepSeek', Lucide.Settings2));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(keyField).controller?.text, 'test-key');
        expect(find.text('Tide (male)'), findsOneWidget);
        await tester.tap(find.text('Tide (male)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Stella (female)'));
        await tester.pumpAndSettle();
        await tester.tap(desktop ? find.text('Save') : find.byTooltip('Save'));
        await tester.pumpAndSettle();
        final edited = settings.ttsServices.single as DeepSeekTtsOptions;
        expect(edited.id, saved.id);
        expect(edited.voiceId, 'stella');
      },
    );
  }

  for (final desktop in [false, true]) {
    testWidgets(
      'adds, validates, and edits an OpenAI Realtime voice on ${desktop ? 'desktop' : 'mobile'}',
      (tester) async {
        if (!desktop) {
          tester.view.physicalSize = const Size(430, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
        }
        final settings = SettingsProvider(createBusinessTestPreferences());
        final tts = TtsProvider(preferences: createBusinessTestPreferences());
        addTearDown(tts.dispose);
        await _pumpVoiceServices(
          tester,
          settings: settings,
          tts: tts,
          desktop: desktop,
        );
        await tester.tap(find.byTooltip('Add'));
        await tester.pumpAndSettle();

        final keyField = find.byWidgetPredicate(
          (w) => w is TextField && w.obscureText,
        );
        final endpointField = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              w.decoration?.hintText == 'wss://api.openai.com/v1/realtime',
        );
        final instructionField = find.byWidgetPredicate(
          (w) => w is TextField && w.maxLines == 3,
        );
        await tester.enterText(keyField, 'rt-key');
        await tester.enterText(
          endpointField,
          'https://api.openai.com/v1/realtime',
        );
        await tester.tap(
          desktop ? find.text('Add').last : find.byTooltip('Add'),
        );
        await tester.pumpAndSettle();
        expect(settings.ttsServices, isEmpty);
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();

        await tester.enterText(endpointField, 'wss://proxy.example/realtime');
        await tester.enterText(instructionField, 'Speak calmly');
        await tester.tap(
          desktop ? find.text('Add').last : find.byTooltip('Add'),
        );
        await tester.pumpAndSettle();

        final saved = settings.selectedTtsService as OpenAiRealtimeTtsOptions;
        expect(saved.name, 'OpenAI Realtime');
        expect(saved.apiKey, 'rt-key');
        expect(saved.websocketUrl, 'wss://proxy.example/realtime');
        expect(saved.model, 'gpt-realtime-2.1-mini');
        expect(saved.voice, 'alloy');
        expect(saved.instruction, 'Speak calmly');

        await tester.tap(_iconBeside('OpenAI Realtime', Lucide.Settings2));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(endpointField).controller?.text,
          'wss://proxy.example/realtime',
        );
        expect(
          tester.widget<TextField>(instructionField).controller?.text,
          'Speak calmly',
        );
        await tester.enterText(instructionField, 'Speak briskly');
        await tester.tap(desktop ? find.text('Save') : find.byTooltip('Save'));
        await tester.pumpAndSettle();

        final edited = settings.ttsServices.single as OpenAiRealtimeTtsOptions;
        expect(edited.id, saved.id);
        expect(edited.instruction, 'Speak briskly');
      },
    );
  }

  testWidgets('mobile reorders network TTS after a long press', (tester) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    await settings.loaded;
    await settings.setTtsServices([
      _tts('alpha', 'Alpha Voice'),
      _tts('beta', 'Beta Voice'),
    ]);
    final tts = TtsProvider(preferences: createBusinessTestPreferences());
    addTearDown(tts.dispose);
    await _pumpVoiceServices(
      tester,
      settings: settings,
      tts: tts,
      desktop: false,
    );

    final first = tester.getCenter(find.text('Alpha Voice'));
    final second = tester.getCenter(find.text('Beta Voice'));
    final quick = await tester.startGesture(first);
    await quick.moveBy(Offset(0, second.dy - first.dy + 24));
    await quick.up();
    await tester.pumpAndSettle();
    expect(settings.ttsServices.map((service) => service.id), [
      'alpha',
      'beta',
    ]);

    final drag = await tester.startGesture(
      tester.getCenter(find.text('Alpha Voice')),
    );
    await tester.pump(kLongPressTimeout);
    final distance = second.dy - first.dy + 40;
    for (double dy = 8; dy <= distance; dy += 8) {
      await drag.moveTo(first + Offset(0, dy));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await drag.up();
    await tester.pumpAndSettle();

    expect(settings.ttsServices.map((service) => service.id), [
      'beta',
      'alpha',
    ]);
    expect(
      tester.getTopLeft(find.text('System TTS')).dy,
      lessThan(tester.getTopLeft(find.text('Beta Voice')).dy),
    );
  });

  testWidgets('desktop reorders TTS by dragging a card', (tester) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    await settings.loaded;
    await settings.setTtsServices([
      _tts('alpha', 'Alpha Voice'),
      _tts('beta', 'Beta Voice'),
    ]);
    final tts = TtsProvider(preferences: createBusinessTestPreferences());
    addTearDown(tts.dispose);
    await _pumpVoiceServices(
      tester,
      settings: settings,
      tts: tts,
      desktop: true,
    );

    final first = tester.getCenter(find.text('Alpha Voice'));
    final second = tester.getCenter(find.text('Beta Voice'));
    final drag = await tester.startGesture(first);
    await tester.pump();
    final distance = second.dy - first.dy + 40;
    for (double dy = 8; dy <= distance; dy += 8) {
      await drag.moveTo(first + Offset(0, dy));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await drag.up();
    await tester.pumpAndSettle();

    expect(settings.ttsServices.map((service) => service.id), [
      'beta',
      'alpha',
    ]);
  });

  testWidgets('reordering keeps an in-flight TTS preview on the same service', (
    tester,
  ) async {
    for (final desktop in [false, true]) {
      final settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      await settings.setTtsServices([
        _tts('alpha', 'Alpha Voice'),
        _tts('beta', 'Beta Voice'),
        _tts('gamma', 'Gamma Voice'),
      ]);
      final tts = _HoldingTts(preferences: createBusinessTestPreferences());
      addTearDown(tts.dispose);
      if (!desktop) {
        tester.view.physicalSize = const Size(430, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
      }
      await _pumpVoiceServices(
        tester,
        settings: settings,
        tts: tts,
        desktop: desktop,
      );
      await tester.pump();

      await tester.tap(_iconBeside('Beta Voice', Lucide.Volume2));
      await tester.pump();
      expect(_iconBeside('Beta Voice', Lucide.Loader), findsOneWidget);

      final first = tester.getCenter(find.text('Alpha Voice'));
      final last = tester.getCenter(find.text('Gamma Voice'));
      final drag = await tester.startGesture(first);
      if (!desktop) await tester.pump(kLongPressTimeout);
      final distance = last.dy - first.dy + 48;
      for (double dy = 8; dy <= distance; dy += 8) {
        await drag.moveTo(first + Offset(0, dy));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await drag.up();
      await tester.pumpAndSettle();

      expect(settings.ttsServices.map((service) => service.id), [
        'beta',
        'gamma',
        'alpha',
      ]);
      expect(_iconBeside('Beta Voice', Lucide.Loader), findsOneWidget);
      expect(find.text('preview failed'), findsNothing);

      tts.pending['beta']!.complete('preview failed');
      await tester.pump();
      await tester.pump();

      expect(find.byIcon(Lucide.Loader), findsNothing);
      expect(find.text('preview failed'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('preview failed')).dy,
        greaterThan(tester.getTopLeft(find.text('Beta Voice')).dy),
      );
      expect(
        tester.getTopLeft(find.text('preview failed')).dy,
        lessThan(tester.getTopLeft(find.text('Gamma Voice')).dy),
      );
    }
  });
}

Finder _iconBeside(String name, IconData icon) {
  final row = find
      .ancestor(of: find.text(name), matching: find.byType(Row))
      .first;
  return find.descendant(of: row, matching: find.byIcon(icon));
}

class _HoldingTts extends TtsProvider {
  _HoldingTts({required super.preferences});

  final Map<String, Completer<String?>> pending =
      <String, Completer<String?>>{};

  @override
  Future<String?> testNetworkService(TtsServiceOptions service, String text) {
    final completer = Completer<String?>();
    pending[service.id] = completer;
    return completer.future;
  }
}

OpenAiTtsOptions _tts(String id, String name) {
  return OpenAiTtsOptions(
    id: id,
    enabled: true,
    name: name,
    apiKey: 'test-key',
    baseUrl: 'https://api.openai.com/v1',
    model: 'tts-1',
    voice: 'alloy',
  );
}

Future<void> _pumpVoiceServices(
  WidgetTester tester, {
  required SettingsProvider settings,
  required TtsProvider tts,
  required bool desktop,
}) {
  if (desktop) {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }
  return tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ChangeNotifierProvider<TtsProvider>.value(value: tts),
      ],
      child: MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: desktop
            ? const Scaffold(body: DesktopTtsServicesPane())
            : const TtsServicesPage(),
      ),
    ),
  );
}
