import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/api_keys.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/provider/widgets/key_group_forms.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';

import '../../support/business_test_harness.dart';

void main() {
  for (final desktop in [false, true]) {
    testWidgets(
      'paste keys into a new group, edit price and disable it desktop=$desktop',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1024, 800)
            : const Size(360, 770);
        addTearDown(tester.view.reset);
        final settings = SettingsProvider(createBusinessTestPreferences());
        addTearDown(settings.dispose);
        await settings.loaded;
        const provider = 'relay';
        await settings.setProviderConfig(
          provider,
          ProviderConfig(
            id: provider,
            enabled: true,
            name: 'Relay',
            apiKey: '',
            baseUrl: 'https://relay.test/v1',
            multiKeyEnabled: true,
            apiKeys: [ApiKeyConfig.create('already-added')],
          ),
        );
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: settings,
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Builder(
                  builder: (ctx) {
                    final cfg = ctx.watch<SettingsProvider>().getProviderConfig(
                      provider,
                    );
                    return Column(
                      children: [
                        TextButton(
                          onPressed: () =>
                              editProviderKeys(ctx, provider, desktop: desktop),
                          child: const Text('Open'),
                        ),
                        for (final group in cfg.keyGroups)
                          KeyGroupHeader(
                            config: cfg,
                            group: group,
                            desktop: desktop,
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
        Future<void> tap(String label) async {
          final match = find.text(label).last;
          await tester.ensureVisible(match);
          await tester.pumpAndSettle();
          await tester.tap(match);
          await tester.pumpAndSettle();
        }

        final l = AppLocalizations.of(
          tester.element(find.byType(Scaffold).first),
        )!;
        await tap('Open');
        await tester.enterText(
          find.byType(EditableText).first,
          'already-added,alpha  beta\nalpha',
        );
        await tester.pumpAndSettle();
        await tap(l.keyGroupDefault);
        await tap(l.keyGroupNew);
        await tester.enterText(find.byType(EditableText).last, 'Economy');
        await tester.pumpAndSettle();
        await tap(l.multiKeyPageAdd);
        AppSnackBarManager().dismissAll();
        await tester.pumpAndSettle();
        final saved = settings.getProviderConfig(provider);
        final group = saved.keyGroups.single;
        expect(group.name, 'Economy');
        expect(saved.apiKeys!.map((k) => k.groupId), ['', group.id, group.id]);
        expect(saved.apiKeys!.map((k) => k.key), [
          'already-added',
          'alpha',
          'beta',
        ]);
        await tap('Economy');
        await tester.enterText(find.byType(EditableText).last, '0.65');
        await tester.tap(find.byType(IosSwitch));
        await tester.pumpAndSettle();
        expect(find.text(l.multiKeyPageDelete), findsNothing);
        await tap(l.multiKeyPageSave);
        final updated = settings
            .getProviderConfig(provider)
            .groupsById[group.id]!;
        expect(updated.priceRate, 0.65);
        expect(updated.enabled, isFalse);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(
        desktop ? TargetPlatform.macOS : TargetPlatform.iOS,
      ),
    );
  }
}
