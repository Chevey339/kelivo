import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/desktop/desktop_settings_page.dart';
import 'package:Kelivo/features/settings/pages/display_settings_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_text_button.dart';
import 'package:Kelivo/shared/widgets/text_input_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';

void main() {
  for (final desktop in [false, true]) {
    testWidgets(
      'saves the text attachment limit in ${desktop ? 'desktop' : 'mobile'} settings',
      (tester) async {
        final prefs = createBusinessTestPreferences();
        final settings = SettingsProvider(prefs);
        addTearDown(settings.dispose);
        await settings.loaded;
        tester.view.physicalSize = Size(desktop ? 1400 : 400, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: settings,
            child: MaterialApp(
              locale: const Locale('en'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: desktop
                  ? const Scaffold(body: DesktopSettingsPage())
                  : const BehaviorStartupSettingsPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final label = find.text('Text attachment read limit (MiB)');
        final scroll = desktop
            ? find
                  .descendant(
                    of: find.byType(SingleChildScrollView),
                    matching: find.byType(Scrollable),
                  )
                  .first
            : find.byType(Scrollable).first;
        await tester.scrollUntilVisible(label, 400, scrollable: scroll);
        await tester.pumpAndSettle();
        await tester.tap(label);
        await tester.pumpAndSettle();
        final field = find.descendant(
          of: find.byType(TextInputDialog),
          matching: find.byType(TextField),
        );
        final ok = find.widgetWithText(IosTextButton, 'OK');
        expect(tester.widget<TextField>(field).controller!.text, '32');
        await tester.enterText(field, '0');
        await tester.pump();
        expect(tester.widget<IosTextButton>(ok).onPressed, isNull);
        await tester.enterText(field, '64');
        await tester.pump();
        await tester.tap(ok);
        await tester.pumpAndSettle();
        expect(settings.textAttachmentLimitMiB, 64);
        final reopened = SettingsProvider(prefs);
        addTearDown(reopened.dispose);
        await reopened.loaded;
        expect(reopened.textAttachmentLimitMiB, 64);
      },
    );
  }
}
