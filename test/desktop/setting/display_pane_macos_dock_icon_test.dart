import 'package:Kelivo/core/database/business_settings_router.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/desktop/desktop_settings_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/business_test_harness.dart';

void main() {
  testWidgets('Dock icon appearance is an opt-in local macOS setting', (
    tester,
  ) async {
    final prefs = createBusinessTestPreferences();
    final settings = SettingsProvider(prefs);
    addTearDown(settings.dispose);
    await settings.loaded;
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: DesktopSettingsPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final label = find.text('Match Dock icon to system appearance');
    if (defaultTargetPlatform != TargetPlatform.macOS) {
      expect(label, findsNothing);
      return;
    }
    final toggle = find.descendant(
      of: find.ancestor(of: label, matching: find.byType(Row)).first,
      matching: find.byType(IosSwitch),
    );
    expect(tester.widget<IosSwitch>(toggle).value, isFalse);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<IosSwitch>(toggle).value, isTrue);
    final reopened = SettingsProvider(prefs);
    addTearDown(reopened.dispose);
    await reopened.loaded;
    expect(reopened.macosDockIconFollowsAppearance, isTrue);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<IosSwitch>(toggle).value, isFalse);
    final local = await SharedPreferences.getInstance();
    expect(
      local.getBool(BusinessKeyRegistry.macosDockIconFollowsAppearanceKey),
      isFalse,
    );
  }, variant: TargetPlatformVariant.desktop());
}
