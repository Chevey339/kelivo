import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/desktop/desktop_window_controller.dart';
import 'package:Kelivo/desktop/widgets/window_pin_button.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../test/support/business_test_harness.dart';

Future<void> waitForWindowVisibility(bool visible) async {
  // AppKit schedules orderOut on its main queue after the plugin replies.
  final timer = Stopwatch()..start();
  while (timer.elapsed < const Duration(seconds: 5)) {
    if (await windowManager.isVisible() == visible) return;
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
  expect(await windowManager.isVisible(), visible);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('pin survives hiding and restoring the native desktop window', (
    tester,
  ) async {
    await windowManager.ensureInitialized();
    await windowManager.show();
    await windowManager.focus();
    final original = await windowManager.isAlwaysOnTop();
    addTearDown(() => windowManager.setAlwaysOnTop(original));
    await windowManager.setAlwaysOnTop(false);

    final harness = await createBusinessTestHarness();
    final settings = SettingsProvider(harness.preferences);
    addTearDown(settings.dispose);
    await settings.loaded;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: Center(child: WindowPinButton())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final pin = find.byTooltip('Keep window on top');
    expect(pin, findsNothing);
    await settings.setDesktopShowWindowPinButton(true);
    await tester.pumpAndSettle();
    expect(await windowManager.isAlwaysOnTop(), isFalse);
    await tester.tap(pin);
    await tester.pumpAndSettle();
    expect(await windowManager.isAlwaysOnTop(), isTrue);

    await windowManager.hide();
    try {
      await waitForWindowVisibility(false);
    } finally {
      await windowManager.show();
      await windowManager.focus();
    }
    await waitForWindowVisibility(true);
    expect(await windowManager.isAlwaysOnTop(), isTrue);

    await tester.tap(find.byTooltip('Unpin window'));
    await tester.pumpAndSettle();
    expect(await windowManager.isAlwaysOnTop(), isFalse);
  }, skip: !DesktopWindowController.supportsWindowPin(defaultTargetPlatform));
}
