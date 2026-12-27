import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/api_keys.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/desktop/widgets/desktop_select_dropdown.dart';
import 'package:Kelivo/features/provider/pages/multi_key_manager_page.dart';
import 'package:Kelivo/features/provider/widgets/key_group_forms.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';

import '../../support/business_test_harness.dart';

const provider = 'relay';

Future<(SettingsProvider, AppLocalizations)> _mount(
  WidgetTester tester, {
  required bool desktop,
  required List<ApiKeyConfig> keys,
  List<ApiKeyGroup> groups = const [],
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = desktop
      ? const Size(1024, 800)
      : const Size(340, 770);
  addTearDown(tester.view.reset);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('haptic_feedback'),
    (_) async => null,
  );
  final settings = SettingsProvider(createBusinessTestPreferences());
  addTearDown(settings.dispose);
  await settings.loaded;
  await settings.setProviderConfig(
    provider,
    ProviderConfig(
      id: provider,
      enabled: true,
      name: 'Relay',
      apiKey: '',
      baseUrl: 'https://relay.test/v1',
      multiKeyEnabled: true,
      keyGroups: groups,
      apiKeys: keys,
    ),
  );
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: settings,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MultiKeyManagerPage(
          providerKey: provider,
          providerDisplayName: 'Relay',
          desktop: desktop,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final l = AppLocalizations.of(
    tester.element(find.byType(MultiKeyManagerPage)),
  )!;
  return (settings, l);
}

Future<void> _tap(WidgetTester tester, Finder match) async {
  await tester.ensureVisible(match);
  await tester.pumpAndSettle();
  await tester.tap(match);
  await tester.pumpAndSettle();
}

void main() {
  for (final desktop in [false, true]) {
    final platform = TargetPlatformVariant.only(
      desktop ? TargetPlatform.macOS : TargetPlatform.iOS,
    );

    testWidgets(
      'paste keys into a new group, edit price and disable it desktop=$desktop',
      (tester) async {
        final (settings, l) = await _mount(
          tester,
          desktop: desktop,
          keys: [ApiKeyConfig.create('already-added')],
        );
        expect(find.byType(KeyGroupHeader), findsNothing);
        await _tap(
          tester,
          desktop
              ? find.text(l.multiKeyPageAdd)
              : find.byTooltip(l.multiKeyPageAdd),
        );
        if (!desktop) {
          expect(find.text(l.keyGroupNew), findsOneWidget);
          expect(
            tester.getTopLeft(find.text(l.keyGroupTitle)).dx,
            tester.getTopLeft(find.text(l.multiKeyPageKey)).dx,
          );
        }
        await tester.enterText(
          find.byType(EditableText).first,
          'already-added,alpha  beta\nalpha',
        );
        await tester.pumpAndSettle();
        if (desktop) await _tap(tester, find.text(l.keyGroupDefault));
        await _tap(tester, find.text(l.keyGroupNew));
        await tester.enterText(find.byType(EditableText).last, 'Economy');
        await tester.pumpAndSettle();
        await _tap(tester, find.text(l.multiKeyPageAdd).last);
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
        await _tap(tester, find.text('Economy'));
        await tester.enterText(find.byType(EditableText).last, '0.65');
        await tester.tap(find.byType(IosSwitch).last);
        await tester.pumpAndSettle();
        expect(find.text(l.multiKeyPageDelete), findsNothing);
        await _tap(tester, find.text(l.multiKeyPageSave));
        final updated = settings
            .getProviderConfig(provider)
            .groupsById[group.id]!;
        expect(updated.priceRate, 0.65);
        expect(updated.enabled, isFalse);
        expect(tester.takeException(), isNull);
      },
      variant: platform,
    );

    testWidgets(
      'strategy and per-key actions work with an empty default group desktop=$desktop',
      (tester) async {
        const group = ApiKeyGroup(id: 'other', name: 'Economy');
        final (settings, l) = await _mount(
          tester,
          desktop: desktop,
          groups: [group],
          keys: [ApiKeyConfig.create('short', groupId: group.id)],
        );
        ProviderConfig current() => settings.getProviderConfig(provider);
        expect(find.text(l.multiKeyPageNoKeys), findsNothing);
        expect(find.text(l.keyGroupSummary(0, 0)), findsOneWidget);
        expect(find.text('short'), findsNothing);
        final card = find.ancestor(
          of: find.text(group.name),
          matching: find.byType(SliverSectionCard),
        );
        expect(
          find.descendant(of: card, matching: find.text('••••')),
          findsOneWidget,
        );
        final trigger = desktop
            ? find.byType(DesktopSelectDropdown<LoadBalanceStrategy>)
            : find.text(l.multiKeyPageStrategyTitle);
        await _tap(tester, trigger);
        await _tap(tester, find.text(l.multiKeyPageStrategyRandom));
        expect(current().keyManagement?.strategy, LoadBalanceStrategy.random);
        expect(find.text(l.multiKeyPageStrategyRandom), findsOneWidget);
        await _tap(tester, find.byType(IosSwitch));
        expect(current().apiKeys!.single.isEnabled, isFalse);
        await _tap(tester, find.byTooltip(l.multiKeyPageEdit));
        if (desktop) await _tap(tester, find.text(group.name).last);
        await _tap(tester, find.text(l.keyGroupDefault).last);
        await _tap(tester, find.text(l.multiKeyPageSave));
        expect(current().apiKeys!.single.groupId, '');
        expect(
          find.descendant(of: card, matching: find.byType(IosSwitch)),
          findsNothing,
        );
        await _tap(tester, find.byTooltip(l.multiKeyPageDelete));
        expect(current().apiKeys, isEmpty);
        AppSnackBarManager().dismissAll();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
      variant: platform,
    );

    testWidgets(
      'large groups only build visible and cached rows desktop=$desktop',
      (tester) async {
        const group = ApiKeyGroup(id: 'g', name: 'Shared');
        await _mount(
          tester,
          desktop: desktop,
          groups: [group],
          keys: [
            for (int i = 0; i < 150; i++)
              ApiKeyConfig.create(
                'secret-$i',
                name: 'Key $i',
                groupId: group.id,
              ),
          ],
        );
        final rows = find.byType(IosSwitch, skipOffstage: false);
        expect(rows.evaluate().length, lessThan(50));
        await tester.scrollUntilVisible(find.text('Key 149'), 550);
        await tester.pumpAndSettle();
        expect(find.text('Key 149').hitTestable(), findsOneWidget);
        expect(rows.evaluate().length, lessThan(50));
      },
      variant: platform,
    );
  }

  testWidgets('undo still restores a key after leaving the manager', (
    tester,
  ) async {
    final key = ApiKeyConfig.create('test');
    final (settings, l) = await _mount(tester, desktop: false, keys: [key]);
    await _tap(tester, find.byTooltip(l.multiKeyPageDelete));
    final toasts = AppSnackBarManager();
    final undo = toasts.activeToasts.single.notification.onAction!;
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const Scaffold()),
        );
    await tester.pumpAndSettle();
    expect(find.byType(MultiKeyManagerPage), findsNothing);
    undo();
    await tester.pumpAndSettle();
    toasts.dismissAll();
    await tester.pumpAndSettle();
    expect(settings.getProviderConfig(provider).apiKeys!.single.id, key.id);
  });

  testWidgets('bulk removal only deletes confirmed keys still in error', (
    tester,
  ) async {
    final recovered = ApiKeyConfig.create(
      'a',
    ).copyWith(status: ApiKeyStatus.error);
    final failed = ApiKeyConfig.create(
      'b',
    ).copyWith(status: ApiKeyStatus.error);
    final (settings, l) = await _mount(
      tester,
      desktop: true,
      keys: [recovered, failed],
    );
    await _tap(tester, find.byTooltip(l.multiKeyPageDeleteErrorsTooltip));
    final added = ApiKeyConfig.create('c').copyWith(status: ApiKeyStatus.error);
    await settings.setProviderConfig(
      provider,
      settings
          .getProviderConfig(provider)
          .copyWith(
            name: 'Renamed',
            apiKeys: [
              recovered.copyWith(status: ApiKeyStatus.active),
              failed,
              added,
            ],
          ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text(l.multiKeyPageDelete));
    final latest = settings.getProviderConfig(provider);
    final toasts = AppSnackBarManager();
    final message = toasts.activeToasts.single.notification.message;
    toasts.dismissAll();
    await tester.pumpAndSettle();
    expect(latest.name, 'Renamed');
    expect(latest.apiKeys!.map((k) => k.id), [recovered.id, added.id]);
    expect(message, l.multiKeyPageDeletedErrorsSnackbar(1));
  });
}
