import 'package:Kelivo/core/providers/user_provider.dart';
import 'package:Kelivo/features/home/widgets/mobile_sidebar_profile_sheet.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';

Future<UserProvider> _openProfile(
  WidgetTester tester, {
  String name = 'Alex',
}) async {
  late UserProvider user;
  await tester.runAsync(() async {
    final prefs = createBusinessTestPreferences();
    await prefs.setString('user_name', name);
    user = UserProvider(preferences: prefs);
  });
  addTearDown(user.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: user,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showMobileSidebarProfile(context, onEditAvatar: (_) {}),
              child: const Text('Open profile'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open profile'));
  await tester.pumpAndSettle();
  return user;
}

void main() {
  testWidgets('clearing the nickname restores the name from before editing', (
    tester,
  ) async {
    final user = await _openProfile(tester);
    final field = find.byType(TextField);
    for (final name in ['Ale', 'Al', 'A']) {
      await tester.enterText(field, name);
      expect(user.name, name);
    }
    await tester.enterText(field, '');
    final l10n = AppLocalizations.of(tester.element(field))!;
    await tester.tap(find.text(l10n.homePageDone));
    await tester.pumpAndSettle();
    expect(user.name, 'Alex');
    await tester.tap(find.text('Open profile'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, 'Alex');
  });

  testWidgets(
    'iOS nickname updates follow committed text and limit Done to 24 graphemes',
    (tester) async {
      final previous = 'a' * 26;
      final user = await _openProfile(tester, name: previous);
      final field = find.byType(TextField);
      final done = find.text(
        AppLocalizations.of(tester.element(field))!.homePageDone,
      );
      await tester.tap(done);
      await tester.pumpAndSettle();
      expect(user.name, previous);
      await tester.tap(find.text('Open profile'));
      await tester.pumpAndSettle();
      await tester.showKeyboard(field);

      Future<void> update(String text, {required bool composing}) async {
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
            composing: composing
                ? TextRange(start: 0, end: text.length)
                : TextRange.empty,
          ),
        );
        await tester.pump();
      }

      await update('小明', composing: true);
      expect(user.name, previous);
      await update('小明', composing: false);
      expect(user.name, '小明');
      final limit = '${'个' * 23}👩‍💻';
      await update('${limit}abc', composing: true);
      expect(user.name, '小明');
      await tester.tap(done);
      await tester.pumpAndSettle();
      expect(user.name, limit);
      expect(find.byType(BottomSheet), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('the nickname can be edited above a landscape keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(740, 320);
    addTearDown(tester.view.reset);
    final user = await _openProfile(tester);
    final field = find.byType(TextField);
    await tester.tap(field);
    tester.view.viewInsets = const FakeViewPadding(bottom: 216);
    await tester.pumpAndSettle();
    await tester.ensureVisible(field);
    expect(field.hitTestable(), findsOneWidget);
    await tester.enterText(field, 'Alex Li');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(user.name, 'Alex Li');
    expect(find.byType(BottomSheet), findsNothing);
  });
}
