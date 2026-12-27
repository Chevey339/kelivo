import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/settings/pages/display_settings_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';

void main() {
  testWidgets(
    'the terminal font picker offers both sources and resets only the terminal',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const haptics = MethodChannel('haptic_feedback');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(haptics, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(haptics, null));
      final (preferences, settings) = (await tester.runAsync(() async {
        final prefs = createBusinessTestPreferences();
        await prefs.setMany({
          'display_app_font_family_v1': 'App',
          'display_code_font_family_v1': 'Code',
          'display_terminal_font_local_path_v1':
              'test/fixtures/fonts/JetBrainsMono-Regular.ttf',
        });
        final settings = SettingsProvider(prefs);
        await settings.loaded;
        return (prefs, settings);
      }))!;
      addTearDown(settings.dispose);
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
      final row = find.text('Terminal Font');
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(find.text('Local file'), findsOneWidget);
      await tester.runAsync(() => tester.tap(row));
      await tester.pumpAndSettle();
      expect(find.text('Google Fonts'), findsOneWidget);
      expect(find.text('Choose Local File'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.text('Reset font settings'));
        await preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      expect(settings.terminalFontFamily, isNull);
      expect(find.text('Monospace'), findsOneWidget);
      expect(settings.appFontFamily, 'App');
      expect(settings.codeFontFamily, 'Code');
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}
