import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Kelivo/core/models/message_part.dart';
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

  final labels = lookupAppLocalizations(const Locale('en'));
  final orphan = find.byKey(const ValueKey('storage-content-gone'));

  Future<void> confirmSessionCleanup(WidgetTester tester) async {
    tester.view.physicalSize = defaultTargetPlatform == TargetPlatform.android
        ? const Size(420, 1100)
        : const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(storagePage());
    final category = find.text(labels.storageSpaceCategorySessionFiles);
    await _pumpUntil(tester, category);
    await tester.ensureVisible(category.last);
    await tester.tap(category.last);
    await tester.pumpAndSettle();
    expect(orphan, findsOneWidget);
    await tester.tap(find.text(labels.storageSessionFilesCleanOrphans));
    final clear = find.widgetWithText(
      TextButton,
      labels.storageSpaceClearButton,
    );
    await _pumpUntil(tester, clear);
    await tester.pumpAndSettle();
    await tester.tap(clear);
  }

  testWidgets(
    'session cleanup removes an orphan with a link and keeps the referenced target',
    (tester) async {
      await tester.runAsync(() async {
        final file = await fixture.file('sessions/gone/out.txt');
        final kept = await fixture.file('sessions/keep/out.txt');
        await fixture.message([FilePart(uri: kept.path, name: 'out.txt')]);
        await Link(p.join(file.parent.path, 'link')).create(kept.parent.path);
      });
      await confirmSessionCleanup(tester);
      await _pumpUntil(
        tester,
        find.text(
          labels.storageSpaceClearDone(labels.storageSpaceCategorySessionFiles),
        ),
      );
      await _pumpUntil(tester, orphan, present: false);
      expect(
        find.byKey(const ValueKey('storage-content-keep')),
        findsOneWidget,
      );
      expect(
        File(p.join(fixture.root.path, 'sessions/keep/out.txt')).existsSync(),
        isTrue,
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
    skip: Platform.isWindows,
  );

  testWidgets(
    'session cleanup reports a directory it cannot remove',
    (tester) async {
      final sessions = p.join(fixture.root.path, 'sessions');
      await tester.runAsync(() => fixture.file('sessions/gone/out.txt'));
      // Cleanup can repair an orphan's own permissions, but not its parent.
      addTearDown(() => Process.run('chmod', ['700', sessions]));
      expect(Process.runSync('chmod', ['500', sessions]).exitCode, 0);
      await confirmSessionCleanup(tester);
      await _pumpUntil(
        tester,
        find.text(labels.storageSpaceDeletedUploadsPartial(0, 1)),
      );
      expect(Directory(p.join(sessions, 'gone')).existsSync(), isTrue);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    },
    skip:
        Platform.isWindows ||
        Process.runSync('id', ['-u']).stdout.toString().trim() == '0',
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
