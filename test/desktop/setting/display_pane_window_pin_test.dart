import 'package:Kelivo/core/database/business_settings_router.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/desktop/desktop_settings_page.dart';
import 'package:Kelivo/desktop/desktop_window_controller.dart';
import 'package:Kelivo/desktop/widgets/window_pin_button.dart';
import 'package:Kelivo/desktop/window_title_bar.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/business_test_harness.dart';

void main() {
  testWidgets('visibility is saved locally and independent of window pinning', (
    tester,
  ) async {
    final harness = await createBusinessTestHarness();
    final settings = SettingsProvider(harness.preferences);
    addTearDown(settings.dispose);
    expect(settings.desktopShowWindowPinButton, isFalse);
    await settings.loaded;
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final supported =
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS;
    var nativePin = false;
    final writes = <bool>[];
    const channel = MethodChannel('window_manager');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isMaximized':
          return false;
        case 'isAlwaysOnTop':
          return nativePin;
        case 'setAlwaysOnTop':
          nativePin = call.arguments['isAlwaysOnTop'] as bool;
          writes.add(nativePin);
          return null;
        default:
          throw UnsupportedError(call.method);
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Column(
              children: [
                if (defaultTargetPlatform == TargetPlatform.windows)
                  const WindowTitleBar()
                else
                  const WindowPinButton(),
                const Expanded(child: DesktopSettingsPage()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final label = find.text('Show window pin button');
    if (!supported) {
      expect(label, findsNothing);
      expect(find.byTooltip('Keep window on top'), findsNothing);
      expect(writes, isEmpty);
      return;
    }

    final toggle = find.descendant(
      of: find.ancestor(of: label, matching: find.byType(Row)).first,
      matching: find.byType(IosSwitch),
    );
    final pin = find.byTooltip('Keep window on top');
    final unpin = find.byTooltip('Unpin window');
    expect(tester.widget<IosSwitch>(toggle).value, isFalse);
    expect(pin, findsNothing);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<IosSwitch>(toggle).value, isTrue);
    expect(writes, isEmpty);
    await tester.tap(pin);
    await tester.pumpAndSettle();
    expect(unpin, findsOneWidget);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(unpin, findsNothing);
    expect(pin, findsNothing);
    expect(writes, [true]);
    final local = await SharedPreferences.getInstance();
    expect(
      local.getBool(BusinessKeyRegistry.desktopShowWindowPinButtonKey),
      isFalse,
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final reopened = SettingsProvider(harness.preferences);
    addTearDown(reopened.dispose);
    await reopened.loaded;
    expect(reopened.desktopShowWindowPinButton, isTrue);
    expect(writes, [true]);
    await tester.tap(unpin);
    await tester.pumpAndSettle();
    expect(writes, [true, false]);
    expect(pin, findsOneWidget);

    // Another app or the window manager can change the level while unfocused.
    nativePin = true;
    DesktopWindowController.instance.onWindowFocus();
    await tester.pumpAndSettle();
    expect(unpin, findsOneWidget);
    nativePin = false;
    DesktopWindowController.instance.onWindowFocus();
    await tester.pumpAndSettle();
    expect(pin, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: TargetPlatformVariant.all());
}
