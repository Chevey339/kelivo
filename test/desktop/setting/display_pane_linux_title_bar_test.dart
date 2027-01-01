import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/linux_window_service.dart';
import 'package:Kelivo/desktop/desktop_settings_page.dart';
import 'package:Kelivo/desktop/widgets/desktop_labeled_control.dart';
import 'package:Kelivo/desktop/widgets/desktop_select_dropdown.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'title bar dropdown is available only on Linux and applies all choices',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await settings.loaded;
      final titleStyles = <String>[];
      const channel = MethodChannel('window_manager');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'setTitleBarStyle');
        titleStyles.add(call.arguments['titleBarStyle'] as String);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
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

      final label = find.text('Title bar');
      if (defaultTargetPlatform != TargetPlatform.linux) {
        expect(label, findsNothing);
        expect(
          find.byType(DesktopSelectDropdown<LinuxTitleBarMode>),
          findsNothing,
        );
        expect(titleStyles, isEmpty);
        return;
      }
      expect(label, findsOneWidget);
      final row = find
          .ancestor(of: label, matching: find.byType(DesktopLabeledControl))
          .first;
      final dropdown = find.descendant(
        of: row,
        matching: find.byType(DesktopSelectDropdown<LinuxTitleBarMode>),
      );
      expect(dropdown, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.byType(IosSwitch)),
        findsNothing,
      );
      await tester.ensureVisible(dropdown);
      await tester.pumpAndSettle();
      expect(
        tester.widget<DesktopSelectDropdown<LinuxTitleBarMode>>(dropdown).value,
        LinuxTitleBarMode.system,
      );

      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('App-drawn').last);
      await tester.pumpAndSettle();
      expect(settings.linuxTitleBarMode, LinuxTitleBarMode.appDrawn);
      final local = await SharedPreferences.getInstance();
      expect(
        local.getString(LinuxWindowService.titleBarModeKey),
        LinuxTitleBarMode.appDrawn.name,
      );

      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hidden').last);
      await tester.pumpAndSettle();
      expect(settings.linuxTitleBarMode, LinuxTitleBarMode.hidden);
      expect(
        local.getString(LinuxWindowService.titleBarModeKey),
        LinuxTitleBarMode.hidden.name,
      );

      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('System').last);
      await tester.pumpAndSettle();
      expect(settings.linuxTitleBarMode, LinuxTitleBarMode.system);
      expect(
        local.getString(LinuxWindowService.titleBarModeKey),
        LinuxTitleBarMode.system.name,
      );
      expect(titleStyles, ['hidden', 'hidden', 'normal']);
    },
    variant: TargetPlatformVariant.all(),
  );
}
