import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/desktop/desktop_settings_page.dart';
import 'package:Kelivo/features/settings/pages/display_settings_page.dart';
import 'package:Kelivo/features/settings/search/settings_search_index.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/l10n/app_localizations_en.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('thinking translation is opt-in, copied and persisted', () async {
    final harness = await createBusinessTestHarness(initial: {});
    final settings = SettingsProvider(harness.preferences);
    addTearDown(settings.dispose);
    await settings.loaded;
    expect(settings.showThinkingTranslation, isFalse);
    await settings.setShowThinkingTranslation(true);
    final copied = settings.copyWith();
    addTearDown(copied.dispose);
    expect(copied.showThinkingTranslation, isTrue);
    final reloaded = SettingsProvider(harness.preferences);
    addTearDown(reloaded.dispose);
    await reloaded.loaded;
    expect(reloaded.showThinkingTranslation, isTrue);
  });

  for (final desktop in [false, true]) {
    testWidgets(
      'thinking translation follows card visibility (desktop: $desktop)',
      (tester) async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        addTearDown(settings.dispose);
        await settings.loaded;
        final l = AppLocalizationsEn();
        final index = SettingsSearchIndex(
          l,
          platform: desktop ? TargetPlatform.macOS : TargetPlatform.iOS,
        );
        expect(
          index.search('思考翻译').first.destination,
          SettingsSearchDestination.chatDisplay,
        );
        tester.view.physicalSize = desktop
            ? const Size(1200, 840)
            : const Size(390, 840);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: settings,
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: desktop
                  ? const Scaffold(body: DesktopSettingsPage())
                  : const ChatItemDisplaySettingsPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final label = find.text(l.displaySettingsShowThinkingTranslation);
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        final toggle = find.descendant(
          of: find
              .ancestor(
                of: label,
                matching: find.byWidgetPredicate(
                  (w) => w is Row && w.children.any((c) => c is IosSwitch),
                ),
              )
              .first,
          matching: find.byType(IosSwitch),
        );
        expect(tester.widget<IosSwitch>(toggle).value, isFalse);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(settings.showThinkingTranslation, isTrue);
        await settings.setShowThinkingCards(false);
        await tester.pumpAndSettle();
        expect(tester.widget<IosSwitch>(toggle).onChanged, isNull);
        await settings.setShowThinkingCards(true);
        await tester.pumpAndSettle();
        expect(tester.widget<IosSwitch>(toggle).value, isTrue);
        await tester.tap(desktop ? toggle : label);
        await tester.pumpAndSettle();
        expect(settings.showThinkingTranslation, isFalse);
      },
    );
  }
}
