import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/settings/pages/storage_space_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';

import '../../../support/storage_images_test_fixture.dart';

Future<void> _pumpUntil(
  WidgetTester tester,
  Finder finder, {
  bool present = true,
}) async {
  // The disk report runs in real time; give loaded parallel test hosts up to
  // five seconds while returning as soon as the requested UI is available.
  for (
    var attempt = 0;
    attempt < 500 && finder.evaluate().isNotEmpty != present;
    attempt++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(
    finder,
    present ? findsWidgets : findsNothing,
    reason: tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data)
        .whereType<String>()
        .join(' | '),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StorageImagesFixture fixture;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    fixture = await StorageImagesFixture.create();
    await fixture.file('fonts/Custom.ttf', List.filled(40, 1));
    await fixture.file(
      'asr_models/paraformer-zh-small-2024-03-09/model.int8.onnx',
      List.filled(80, 1),
    );
  });

  tearDown(() => fixture.dispose());

  Widget storagePage() => ChangeNotifierProvider(
    create: (_) => SettingsProvider(fixture.preferences),
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (_, child) => AppSnackBarOverlay(child: child!),
      home: const StorageSpacePage(),
    ),
  );

  testWidgets(
    'session cleanup reports retained folders and refreshes the list',
    (tester) async {
      tester.view.physicalSize = defaultTargetPlatform == TargetPlatform.android
          ? const Size(420, 1100)
          : const Size(1100, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final root = fixture.root;
      await tester.runAsync(() async {
        await fixture.file('sessions/gone/out.txt');
        await fixture.file('sessions/keep/out.txt');
        await Link(
          p.join(root.path, 'sessions/keep/link'),
        ).create(p.join(root.path, 'fonts'));
      });
      await tester.pumpWidget(storagePage());
      final labels = lookupAppLocalizations(const Locale('en'));
      final category = find.text(labels.storageSpaceCategorySessionFiles);
      await _pumpUntil(tester, category);
      await tester.ensureVisible(category.last);
      await tester.tap(category.last);
      await tester.pumpAndSettle();
      final removed = find.byKey(const ValueKey('storage-content-gone'));
      expect(removed, findsOneWidget);
      await tester.tap(find.text(labels.storageSessionFilesCleanOrphans));
      final clear = find.widgetWithText(
        TextButton,
        labels.storageSpaceClearButton,
      );
      await _pumpUntil(tester, clear);
      await tester.pumpAndSettle();
      await tester.tap(clear);
      await _pumpUntil(
        tester,
        find.text(labels.storageSpaceDeletedUploadsPartial(1, 1)),
      );
      await _pumpUntil(tester, removed, present: false);
      expect(
        find.byKey(const ValueKey('storage-content-keep')),
        findsOneWidget,
      );
      expect(File(p.join(root.path, 'fonts/Custom.ttf')).existsSync(), isTrue);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
    skip: Platform.isWindows,
  );

  testWidgets('other fonts and local models expose confirmed clear actions', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(storagePage());
      await _pumpUntil(tester, find.text('Other'));

      await tester.tap(find.text('Other').last);
      await _pumpUntil(tester, find.text('Fonts'));
      await _pumpUntil(tester, find.text('Local Models'));
      expect(find.text('Clear'), findsNWidgets(2));

      final fontsClear = find.ancestor(
        of: find.text('Clear').first,
        matching: find.byType(GestureDetector),
      );
      tester.widget<GestureDetector>(fontsClear).onTap?.call();
      await tester.pump();
      await _pumpUntil(tester, find.text('Clear Fonts?'));
      expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pump();
      expect(find.text('Clear Fonts?'), findsNothing);

      final modelsClear = find.ancestor(
        of: find.text('Clear').at(1),
        matching: find.byType(GestureDetector),
      );
      tester.widget<GestureDetector>(modelsClear).onTap?.call();
      await tester.pump();
      await _pumpUntil(tester, find.text('Clear Local Models?'));

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pump();
      expect(find.text('Clear Local Models?'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
