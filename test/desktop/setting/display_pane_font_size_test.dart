import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/desktop/desktop_settings_page.dart';
import 'package:Kelivo/desktop/widgets/desktop_labeled_control.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/business_test_harness.dart';

void main() {
  testWidgets('desktop keeps decimal chat and code sizes independent', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;

    Future<void> open() async {
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: settings,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: DesktopSettingsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder field(String label) => find.descendant(
      of: find
          .ancestor(
            of: find.text(label),
            matching: find.byType(DesktopLabeledControl),
          )
          .first,
      matching: find.byType(TextField),
    );
    final chat = field('Chat Font Size');
    final code = field('Code Font Size');
    String value(Finder field) =>
        tester.widget<TextField>(field).controller!.text;
    Future<void> submit(Finder field, String text) async {
      await tester.enterText(field, text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    await open();
    expect(value(chat), '100');
    expect(
      tester.widget<TextField>(code).decoration!.hintText,
      'Follow chat size',
    );
    await Scrollable.ensureVisible(tester.element(chat), alignment: .4);
    await tester.pumpAndSettle();
    await tester.enterText(chat, '93.75');
    await tester.pumpAndSettle();
    await tester.tap(code);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(code).focusNode!.hasFocus, isTrue);
    expect(settings.chatFontScale, .9375);
    expect(settings.codeFontSize, isNull);
    await submit(code, '13,60');
    expect(settings.codeFontSize, 13.6);
    expect(value(code), '13.6');
    await tester.pumpWidget(const SizedBox.shrink());
    await open();
    expect(value(chat), '93.75');
    expect(value(code), '13.6');
    await submit(chat, '93.7.5');
    expect(settings.chatFontScale, .9375);
    await submit(chat, '');
    expect(value(chat), '93.75');
    await submit(chat, '107.14');
    expect(settings.chatFontScale, closeTo(1.0714, .000001));
    expect(settings.codeFontSize, 13.6);
    await tester.ensureVisible(code);
    await tester.tap(find.byTooltip('Follow chat size'));
    await tester.pumpAndSettle();
    expect(settings.codeFontSize, isNull);
    expect(value(code), isEmpty);
    expect(value(chat), '107.14');
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
