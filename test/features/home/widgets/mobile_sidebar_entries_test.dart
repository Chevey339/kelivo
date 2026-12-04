import 'package:Kelivo/core/models/sidebar_layout.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/user_provider.dart';
import 'package:Kelivo/features/home/widgets/sidebar_user_bar.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/features/home/widgets/mobile_sidebar_entries.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/sidebar_entry_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';

void main() {
  testWidgets('More follows entry visibility and the customization shortcut', (
    tester,
  ) async {
    late SettingsProvider settings;
    await tester.runAsync(() async {
      settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      await settings.setMobileSidebarEntries(const {
        SidebarEntry.history: SidebarVisibility.more,
        SidebarEntry.translate: SidebarVisibility.hidden,
      });
    });
    addTearDown(settings.dispose);
    final opened = <SidebarEntry>[];
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: Consumer<SettingsProvider>(
              builder: (_, settings, _) => MobileSidebarEntries(
                entries: settings.mobileSidebarEntries,
                onOpen: opened.add,
              ),
            ),
          ),
        ),
      ),
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(MobileSidebarEntries)),
    )!;
    expect(find.text(l10n.sidebarMore), findsOneWidget);
    expect(find.text(l10n.sideDrawerHistory), findsNothing);
    await tester.tap(find.text(l10n.sidebarMore));
    await tester.pumpAndSettle();
    expect(find.text(l10n.sidebarCustomize), findsOneWidget);
    expect(find.text(l10n.desktopNavTranslateTooltip), findsNothing);
    await tester.tap(find.text(l10n.sideDrawerHistory));
    expect(opened, [SidebarEntry.history]);

    await tester.runAsync(() async {
      await settings.setShowSidebarCustomizeInMore(false);
      await settings.setMobileSidebarEntries(const {
        SidebarEntry.history: SidebarVisibility.show,
        SidebarEntry.translate: SidebarVisibility.hidden,
      });
    });
    await tester.pumpAndSettle();
    expect(find.text(l10n.sidebarMore), findsNothing);
    expect(find.text(l10n.sidebarCustomize), findsNothing);
    expect(find.text(l10n.sideDrawerHistory), findsOneWidget);
    await tester.longPress(find.text(l10n.sideDrawerHistory));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Divider),
      ),
      findsNothing,
    );
    await tester.tap(find.text(SidebarVisibility.hidden.menuLabel(l10n)));
    await tester.pumpAndSettle();
    expect(
      settings.mobileSidebarEntries[SidebarEntry.history],
      SidebarVisibility.hidden,
    );
    expect(find.text(l10n.sideDrawerHistory), findsNothing);
  });
  testWidgets('a 240px icon bar keeps the nickname and actions reachable', (
    tester,
  ) async {
    final user = UserProvider(preferences: createBusinessTestPreferences());
    addTearDown(user.dispose);
    var editedAvatar = false;
    SidebarEntry? opened;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: user,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 240,
                child: SidebarUserBar(
                  name: 'Psyche',
                  embedded: false,
                  entries: const {
                    SidebarEntry.history: SidebarVisibility.more,
                    SidebarEntry.translate: SidebarVisibility.show,
                  },
                  onOpen: (entry) => opened = entry,
                  onEditAvatar: (_) => editedAvatar = true,
                  onEditName: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final bar = tester.getRect(find.byType(SidebarUserBar));
    expect(
      bar.contains(tester.getCenter(find.byIcon(Lucide.Settings))),
      isTrue,
    );
    expect(find.byIcon(Lucide.Ellipsis), findsOneWidget);
    await tester.tap(find.text('Psyche'));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.byType(BottomSheet)))!;
    expect(find.text(l10n.sideDrawerProfileTitle), findsOneWidget);
    await tester.tap(find.text(l10n.sideDrawerChangeAvatarHint));
    expect(editedAvatar, isTrue);
    await tester.tap(find.text(l10n.homePageDone));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(SidebarEntry.translate)));
    expect(opened, SidebarEntry.translate);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'the icon bar only offers More for configured or overflowing shortcuts',
    (tester) async {
      late UserProvider user;
      late SettingsProvider settings;
      await tester.runAsync(() async {
        final prefs = createBusinessTestPreferences();
        settings = SettingsProvider(prefs);
        user = UserProvider(preferences: prefs);
        await settings.loaded;
      });
      addTearDown(settings.dispose);
      addTearDown(user.dispose);
      final opened = <SidebarEntry>[];
      Future<void> pumpBar(double width) => tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: user),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: width,
                child: Consumer<SettingsProvider>(
                  builder: (_, settings, _) => SidebarUserBar(
                    name: 'Psyche',
                    embedded: false,
                    entries: settings.mobileSidebarEntries,
                    onOpen: opened.add,
                    onEditName: () {},
                    onEditAvatar: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await pumpBar(300);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SidebarUserBar)),
      )!;
      final more = find.bySemanticsLabel(l10n.sidebarMore);
      final sheet = find.byType(BottomSheet);
      Finder item(String label) =>
          find.descendant(of: sheet, matching: find.text(label));
      expect(more, findsNothing);
      await pumpBar(220);
      expect(
        find.byKey(const ValueKey(SidebarEntry.translate)).hitTestable(),
        findsOneWidget,
      );
      expect(more, findsNothing);

      await pumpBar(300);
      await tester.runAsync(
        () => settings.setMobileSidebarEntries({
          ...defaultMobileSidebarEntries,
          SidebarEntry.history: SidebarVisibility.more,
          SidebarEntry.translate: SidebarVisibility.hidden,
        }),
      );
      await tester.pump();
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(
        item(SidebarEntry.history.label(l10n)).hitTestable(),
        findsOneWidget,
      );
      for (final entry in [
        SidebarEntry.media,
        SidebarEntry.translate,
        SidebarEntry.search,
      ]) {
        expect(item(entry.label(l10n)), findsNothing);
      }
      expect(item(l10n.sidebarCustomize).hitTestable(), findsOneWidget);
      await tester.tap(item(l10n.commonClose));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);

      await tester.runAsync(() async {
        await settings.setMobileSidebarEntries(defaultMobileSidebarEntries);
        await settings.setShowSidebarCustomizeInMore(false);
      });
      await tester.pump();
      expect(more, findsNothing);
      await pumpBar(180);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(
        item(SidebarEntry.media.label(l10n)).hitTestable(),
        findsOneWidget,
      );
      expect(item(SidebarEntry.history.label(l10n)), findsNothing);
      expect(item(l10n.sidebarCustomize), findsNothing);
      await tester.tap(item(SidebarEntry.translate.label(l10n)));
      await tester.pumpAndSettle();
      expect(opened, [SidebarEntry.translate]);
      await pumpBar(300);
      expect(more, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
