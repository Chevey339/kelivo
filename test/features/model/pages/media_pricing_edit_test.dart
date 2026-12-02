import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/desktop/model_spec_edit_dialog.dart';
import 'package:Kelivo/features/model/pages/model_spec_edit_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';

void main() {
  for (final (kind, unit, label) in [
    ('image', 'request', 'Per request'),
    ('video', 'second', 'Per second of video'),
  ]) {
    testWidgets(
      '$kind pricing can be overridden and reset from the model editor',
      (tester) async {
        final desktop = defaultTargetPlatform == TargetPlatform.macOS;
        final harness = await createBusinessTestHarness(initial: {});
        final settings = SettingsProvider(harness.preferences);
        await settings.loaded;
        const id = 'draw-model';
        await settings.setProviderConfig(
          'relay',
          ProviderConfig(
            id: 'relay',
            name: 'relay',
            enabled: true,
            baseUrl: 'https://example.test/v1',
            apiKey: 'fixture',
            models: const [id],
            modelOverrides: {
              id: {'type': kind},
            },
          ),
        );
        tester.view.physicalSize = desktop
            ? const Size(1100, 1300)
            : const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ChangeNotifierProvider<SettingsProvider>.value(
            value: settings,
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => desktop
                      ? showDesktopModelSpecEditDialog(
                          context,
                          providerKey: 'relay',
                          modelKey: id,
                          openPricing: true,
                        )
                      : showModelSpecEditPage(
                          context,
                          providerKey: 'relay',
                          modelKey: id,
                          openPricing: true,
                        ),
                  child: const Text('Edit model'),
                ),
              ),
            ),
          ),
        );
        Future<void> select(String label) async {
          await tester.tap(find.text('Edit model'));
          await tester.pumpAndSettle();
          final field = find.byKey(const ValueKey('media-pricing-unit'));
          await tester.ensureVisible(field);
          await tester.tap(desktop ? field : find.text('Billing unit'));
          await tester.pumpAndSettle();
          await tester.tap(find.text(label).last);
          await tester.pumpAndSettle();
        }

        Future<void> save() async {
          await tester.tap(
            find.byKey(
              ValueKey(desktop ? 'model-spec-confirm' : 'model-spec-save'),
            ),
          );
          await tester.pumpAndSettle();
        }

        await select(label);
        final rate = find.descendant(
          of: find.byKey(const ValueKey('media-pricing-rate')),
          matching: find.byType(TextField),
        );
        await tester.enterText(rate, '0.35');
        await save();
        expect(
          settings
              .getProviderConfig('relay')
              .modelOverrides[id]['mediaPricing'],
          {
            'output': {'unit': unit, 'price': 0.35},
            'currency': 'USD',
          },
        );
        await select('Catalog reference price');
        await save();
        expect(
          settings.getProviderConfig('relay').modelOverrides[id],
          isNot(contains('mediaPricing')),
        );
      },
      variant: TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.macOS,
      }),
    );
  }
}
