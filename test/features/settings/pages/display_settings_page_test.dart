import "../../../support/business_test_harness.dart";
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/settings/pages/display_settings_page.dart';
import 'package:Kelivo/shared/widgets/tip_icon.dart';
import 'package:Kelivo/shared/widgets/text_input_dialog.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_sliders/sliders.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(const {});
  });

  Future<SettingsProvider> openChatFontSize(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DisplaySettingsPage(),
        ),
      ),
    );
    final row = find.text('Chat Font Size');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    return settings;
  }

  testWidgets(
    'chat font size supports one-percent drags and button taps',
    (tester) async {
      final settings = await openChatFontSize(tester);
      final slider = find.byType(SfSlider);
      final track = tester.getRect(slider);
      final decrease = find.byTooltip('Decrease Chat Font Size');
      final increase = find.byTooltip('Increase Chat Font Size');
      Future<void> tap(Finder button) async {
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      // The first small drag from 100% should not have to clear a full
      // platform drag threshold before the slider responds.
      final drag = await tester.startGesture(track.center);
      await drag.moveBy(const Offset(-3, 0));
      await tester.pump();
      expect(settings.chatFontScale, 0.99);
      await drag.up();
      await tester.pumpAndSettle();
      expect(tester.getRect(slider), track);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('99%'),
        ),
        findsOneWidget,
      );
      await tap(increase);
      await tap(increase);
      expect(settings.chatFontScale, 1.01);
      await tap(decrease);
      expect(settings.chatFontScale, 1);

      await settings.setChatFontScale(0.51);
      await tester.pumpAndSettle();
      await tap(decrease);
      await tap(decrease);
      expect(settings.chatFontScale, 0.5);
      await settings.setChatFontScale(1.49);
      await tester.pumpAndSettle();
      await tap(increase);
      await tap(increase);
      expect(settings.chatFontScale, 1.5);
      await tap(decrease);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('149%'), findsOneWidget);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('mobile accepts precise sizes and can resume following chat', (
    tester,
  ) async {
    final settings = await openChatFontSize(tester);
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    Finder inSheet(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );
    Future<void> edit(String label, String text) async {
      await tester.tap(inSheet(label));
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(TextInputDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, text);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    await edit('100%', '93,75');
    expect(settings.chatFontScale, .9375);
    await tester.tap(find.byTooltip('Increase Chat Font Size'));
    await tester.pumpAndSettle();
    expect(inSheet('94.75%'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('94.75%'), findsOneWidget);

    final row = find.text('Code Font Size');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(settings.codeFontSize, isNull);
    await edit('12.32 px', '13.6');
    expect(settings.codeFontSize, 13.6);
    await tester.tap(find.byTooltip('Decrease Code Font Size'));
    await tester.pumpAndSettle();
    expect(settings.codeFontSize, 13.5);
    await tester.tap(inSheet('Follow chat size'));
    await tester.pumpAndSettle();
    expect(settings.codeFontSize, isNull);
    expect(settings.chatFontScale, .9475);
    expect(inSheet('12.32 px'), findsOneWidget);
  });

  testWidgets('vertical swipes across the font slider leave the size alone', (
    tester,
  ) async {
    final settings = await openChatFontSize(tester);
    final center = tester.getCenter(find.byType(SfSlider));
    final drag = await tester.startGesture(center + const Offset(-80, 0));
    await drag.moveBy(const Offset(-3, 12));
    await tester.pump(const Duration(milliseconds: 10));
    await drag.moveBy(const Offset(-3, 24));
    await drag.up();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(settings.chatFontScale, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('display_chat_font_scale_v1'), isNull);
  });

  testWidgets('a small vertical wobble still allows a horizontal font drag', (
    tester,
  ) async {
    final settings = await openChatFontSize(tester);
    final drag = await tester.startGesture(
      tester.getCenter(find.byType(SfSlider)),
    );
    await drag.moveBy(const Offset(0, 3));
    await tester.pump();
    await drag.moveBy(const Offset(-30, 0));
    await tester.pump();
    await drag.up();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(settings.chatFontScale, lessThan(1));
  });

  testWidgets('a font slider tap tolerates movement below the drag threshold', (
    tester,
  ) async {
    final settings = await openChatFontSize(tester);
    final center = tester.getCenter(find.byType(SfSlider));
    final tap = await tester.startGesture(center + const Offset(-80, 0));
    await tester.pump(const Duration(milliseconds: 30));
    await tap.moveBy(const Offset(0, 1));
    // Wait for the slider's tap-down callback before lifting the finger.
    await tester.pump(const Duration(milliseconds: 90));
    await tap.up();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(settings.chatFontScale, lessThan(1));
  });

  testWidgets('chat font size controls stay reachable when the sample wraps', (
    tester,
  ) async {
    final settings = await openChatFontSize(tester);
    tester.view.physicalSize = const Size(360, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await settings.setChatFontScale(1.28);
    await tester.pumpAndSettle();
    final increase = find.byTooltip('Increase Chat Font Size');
    final point = tester.getCenter(increase);
    for (var i = 0; i < 2; i++) {
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(tester.getCenter(increase), point);
      expect(
        tester.getRect(find.byType(SfSlider)).bottom,
        lessThanOrEqualTo(640),
      );
    }
    expect(settings.chatFontScale, 1.30);

    await settings.setChatFontScale(1);
    await tester.pumpAndSettle();
    final decrease = find.byTooltip('Decrease Chat Font Size');
    final minus = tester.getCenter(decrease);
    await tester.tapAt(minus);
    await tester.pumpAndSettle();
    expect(tester.getCenter(decrease), minus);
    await tester.tapAt(minus);
    await tester.pumpAndSettle();
    expect(settings.chatFontScale, 0.98);
  });

  testWidgets('input background opacity sheet shows light and dark controls', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DisplaySettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('82%'), findsOneWidget);
    expect(find.textContaining('Light 82% / Dark 74%'), findsNothing);

    final opacityRow = find.text('Input Box Background Opacity');
    await tester.scrollUntilVisible(opacityRow, 240);
    await tester.pumpAndSettle();

    await tester.tap(opacityRow);
    await tester.pumpAndSettle();

    expect(find.text('Light'), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.byType(SfSlider), findsNWidgets(2));
  });

  testWidgets('auto retry sits between message style and haptics', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DisplaySettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final autoRetry = find.text('Auto Retry');
    await tester.scrollUntilVisible(
      autoRetry,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(autoRetry, findsOneWidget);
    expect(find.text('Message Style'), findsOneWidget);
    expect(find.text('Haptics'), findsOneWidget);

    await tester.tap(autoRetry);
    await tester.pumpAndSettle();
    expect(find.text('Enable auto-retry'), findsOneWidget);
  });

  testWidgets(
    'chat item display page shows thinking and tool card switches with tips',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await settings.loaded;

      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ChatItemDisplaySettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final thinkingTitle = find.text('Show Thinking Cards');
      await tester.scrollUntilVisible(
        thinkingTitle,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(thinkingTitle, findsOneWidget);
      expect(find.text('Show Tool Cards'), findsOneWidget);
      expect(
        find.text('When off, thinking-process cards are hidden in chat.'),
        findsNothing,
      );
      expect(
        find.text('When off, tool-use cards are hidden in chat.'),
        findsNothing,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is TipIcon &&
              widget.message ==
                  'When off, thinking-process cards are hidden in chat.',
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is TipIcon &&
              widget.message == 'When off, tool-use cards are hidden in chat.',
        ),
        findsOneWidget,
      );
      expect(settings.showThinkingCards, isTrue);
      expect(settings.showToolCards, isTrue);

      await tester.tap(thinkingTitle);
      await tester.pumpAndSettle();
      expect(settings.showThinkingCards, isFalse);

      await tester.tap(find.text('Show Tool Cards'));
      await tester.pumpAndSettle();
      expect(settings.showToolCards, isFalse);
      final producedFiles = find.text('Show Files Below Replies');
      await tester.scrollUntilVisible(
        producedFiles,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(settings.showProducedFiles, isTrue);
      await tester.tap(producedFiles);
      await tester.pumpAndSettle();
      expect(settings.showProducedFiles, isFalse);
    },
  );

  testWidgets('behavior page shows long-paste threshold only when enabled', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BehaviorStartupSettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Show Thinking Cards'), findsNothing);
    expect(find.text('Show Tool Cards'), findsNothing);

    final keepCardsToggle = find.text(
      'Keep thinking and tool cards when editing assistant',
    );
    await tester.scrollUntilVisible(
      keepCardsToggle,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(keepCardsToggle, findsOneWidget);
    expect(settings.keepThinkingAndToolCardsWhenEditingAssistant, isFalse);

    await tester.tap(keepCardsToggle);
    await tester.pumpAndSettle();
    expect(settings.keepThinkingAndToolCardsWhenEditingAssistant, isTrue);

    final toggle = find.text('Paste long text as file');
    await tester.scrollUntilVisible(
      toggle,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(toggle, findsOneWidget);
    expect(find.text('Conversion threshold'), findsOneWidget);
    expect(find.text('5000'), findsOneWidget);

    await settings.setLongPasteAsFile(false);
    await tester.pumpAndSettle();
    expect(find.text('Conversion threshold'), findsNothing);
  });

  testWidgets('mobile threshold saves while typing and survives back', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BehaviorStartupSettingsPage(),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final thresholdLabel = find.text('Conversion threshold');
    await tester.scrollUntilVisible(
      thresholdLabel,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '8000');
    await tester.pump();
    expect(settings.longPasteAsFileThreshold, 8000);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(settings.longPasteAsFileThreshold, 8000);
  });

  testWidgets('behavior page turns the long-press topic preview off', (
    tester,
  ) async {
    final prefs = createBusinessTestPreferences();
    final settings = SettingsProvider(prefs);
    addTearDown(settings.dispose);
    await settings.loaded;
    expect(settings.previewTopicOnLongPress, isTrue);

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BehaviorStartupSettingsPage(),
        ),
      ),
    );
    final toggle = find.text('Show preview when long-pressing topic');
    await tester.scrollUntilVisible(
      toggle,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(settings.previewTopicOnLongPress, isFalse);

    final reloaded = SettingsProvider(prefs);
    addTearDown(reloaded.dispose);
    await reloaded.loaded;
    expect(reloaded.previewTopicOnLongPress, isFalse);
  });

  testWidgets(
    'mobile threshold keeps a typed value when the switch turns off',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await settings.loaded;

      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: BehaviorStartupSettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Conversion threshold'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '1200');
      await tester.pump();
      expect(settings.longPasteAsFileThreshold, 1200);

      await tester.tap(find.text('Paste long text as file'));
      await tester.pumpAndSettle();
      expect(find.text('Conversion threshold'), findsNothing);
      expect(settings.longPasteAsFile, isFalse);
      expect(settings.longPasteAsFileThreshold, 1200);
    },
  );

  testWidgets('model selector settings page toggles two-line and right rail', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DisplaySettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final modelSelectorRow = find.text('Model Selector');
    await tester.scrollUntilVisible(
      modelSelectorRow,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(modelSelectorRow);
    await tester.pumpAndSettle();

    expect(find.text('Two-Line Model Rows'), findsOneWidget);
    expect(find.text('Right-Side Provider Index'), findsOneWidget);
    expect(settings.mobileModelSelectorTwoLine, isFalse);
    expect(settings.mobileModelSelectorRightRail, isFalse);

    await tester.tap(find.text('Two-Line Model Rows'));
    await tester.pumpAndSettle();
    expect(settings.mobileModelSelectorTwoLine, isTrue);

    await tester.tap(find.text('Right-Side Provider Index'));
    await tester.pumpAndSettle();
    expect(settings.mobileModelSelectorRightRail, isTrue);
    expect(settings.mobileModelSelectorAutoExpand, isFalse);
    await tester.tap(find.text('Expand Groups on Tap'));
    await tester.pumpAndSettle();
    expect(settings.mobileModelSelectorAutoExpand, isTrue);
  });
}
