import 'dart:async';
import 'dart:ui' show PointerDeviceKind;
import 'package:provider/provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import '../../../support/business_test_harness.dart';
import 'dart:io';
import 'package:Kelivo/core/models/image_edit_document.dart';
import 'package:Kelivo/features/chat/pages/image_editor_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;

void main() {
  late Directory directory;
  late String path;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('kelivo-editor-widget-');
    final bitmap = image.Image(width: 800, height: 500);
    image.fill(bitmap, color: image.ColorRgb8(220, 230, 240));
    path = '${directory.path}/source.png';
    await File(path).writeAsBytes(image.encodePng(bitmap));
  });
  tearDown(() async => directory.delete(recursive: true));

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(393, 852),
    Locale? locale,
    Future<EditorImage?> Function(int)? onRetry,
    ValueChanged<int>? onRemove,
    List<EditorImage>? images,
    Future<void> Function(Map<int, ImageEditDocument>)? onSave,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = SettingsProvider(createBusinessTestPreferences());
    await settings.loaded;
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<bool>(
                    builder: (_) => ImageEditorPage(
                      images:
                          images ??
                          [EditorImage(id: 1, path: path, sourcePath: path)],
                      onSave: onSave ?? (_) async {},
                      onRetry: onRetry ?? (_) async => null,
                      onRemove: onRemove ?? (_) {},
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      });
      await tester.pump(const Duration(milliseconds: 30));
      if (find
              .byKey(const ValueKey('image-editor-stage'))
              .evaluate()
              .isNotEmpty ||
          find.text("Couldn't process image").evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pumpAndSettle();
  }

  testWidgets(
    'mobile crop, draw and restore are undoable; Done returns without sending',
    (tester) async {
      Map<int, ImageEditDocument>? saved;
      await open(tester, onSave: (docs) async => saved = docs);
      expect(tester.takeException(), isNull);
      expect(find.text('Revert').hitTestable(), findsNothing);
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-crop')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1:1'));
      await tester.pumpAndSettle();
      expect(find.text('Revert').hitTestable(), findsOneWidget);
      final cropCenter = tester.getCenter(
        find.byKey(const ValueKey('image-editor-stage')),
      );
      await tester.dragFrom(
        cropCenter - const Offset(110, 110),
        const Offset(20, 20),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-draw')));
      await tester.pumpAndSettle();
      final center = tester.getCenter(
        find.byKey(const ValueKey('image-editor-stage')),
      );
      await tester.dragFrom(
        center - const Offset(50, 0),
        const Offset(100, 30),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Revert'));
      await tester.pumpAndSettle();
      expect(find.text('Revert').hitTestable(), findsNothing);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Revert').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageEditorPage), findsNothing);
      expect(saved![1]!.crop, isNotNull);
      expect(saved![1]!.crop!.left, greaterThan(.1875));
      expect(saved![1]!.strokes, isNotEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'an extra mouse down cannot cancel a pen stroke or turn later drags into zoom',
    (tester) async {
      Map<int, ImageEditDocument>? saved;
      await open(
        tester,
        size: const Size(1280, 850),
        onSave: (docs) async => saved = docs,
      );
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-draw')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Arrow'));
      await tester.pumpAndSettle();
      final viewer = find.byType(InteractiveViewer);
      final zoom = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final center = tester.getCenter(viewer);
      final pen = await tester.startGesture(
        center - const Offset(120, 0),
        kind: PointerDeviceKind.stylus,
      );
      await pen.moveTo(center);
      await tester.pump();
      // A brief palm contact must not end the stroke or paint a dot.
      await tester.tapAt(center + const Offset(0, 80));
      await tester.pump();
      // Windows can report a second mouse down with no matching up.
      final extra = await tester.startGesture(
        center,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await pen.moveBy(const Offset(80, 0));
      await pen.up();
      await tester.pumpAndSettle();

      for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.stylus]) {
        final drag = await tester.startGesture(
          center + const Offset(40, 30),
          kind: kind,
        );
        await drag.moveBy(const Offset(40, 0));
        await tester.pump();
        await drag.moveBy(const Offset(40, 0));
        await drag.up();
        await tester.pumpAndSettle();
        expect(zoom.value.getMaxScaleOnAxis(), 1);
      }
      await extra.cancel();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      final strokes = saved![1]!.strokes;
      expect(strokes, hasLength(3));
      expect(strokes.map((s) => s.kind), everyElement(ImageStrokeKind.arrow));
      expect(strokes.first.points, hasLength(3));
      expect(strokes.first.points.last.dx, greaterThan(500));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'a fresh drag replaces a lost pointer and ignores its late cancel',
    (tester) async {
      Map<int, ImageEditDocument>? saved;
      await open(
        tester,
        size: const Size(1280, 850),
        onSave: (docs) async => saved = docs,
      );
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-draw')));
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.byType(InteractiveViewer));
      const mouse = PointerDeviceKind.mouse;
      const pen = PointerDeviceKind.stylus;
      for (final (first, second) in [
        (mouse, mouse),
        (pen, pen),
        (mouse, pen),
        (pen, mouse),
        (pen, PointerDeviceKind.touch),
      ]) {
        final lost = await tester.startGesture(
          center - const Offset(100, 0),
          kind: first,
        );
        await lost.moveBy(const Offset(30, 0));
        await tester.pump();
        final next = await tester.startGesture(center, kind: second);
        await tester.pump();
        await next.moveBy(const Offset(40, 0));
        await lost.cancel();
        await next.moveBy(const Offset(40, 0));
        await next.up();
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      final strokes = saved![1]!.strokes;
      expect(strokes, hasLength(5));
      for (final stroke in strokes) {
        expect(stroke.points.first.dx, closeTo(500, 1));
        expect(stroke.points, hasLength(3));
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  for (final (platform, lostPen) in [
    (TargetPlatform.android, false),
    (TargetPlatform.windows, false),
    (TargetPlatform.windows, true),
  ]) {
    testWidgets('two fingers zoom without leaving ink and drawing resumes'
        '${lostPen ? " after a missing pen up" : ""}', (tester) async {
      Map<int, ImageEditDocument>? saved;
      final windows = platform == TargetPlatform.windows;
      await open(
        tester,
        size: windows ? const Size(1280, 850) : const Size(393, 852),
        onSave: (docs) async => saved = docs,
      );
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-draw')));
      await tester.pumpAndSettle();
      final viewer = find.byType(InteractiveViewer);
      final zoom = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final center = tester.getCenter(viewer);
      if (lostPen) {
        await tester.startGesture(center, kind: PointerDeviceKind.stylus);
      }
      final left = await tester.startGesture(center - const Offset(30, 0));
      if (lostPen) {
        await tester.startGesture(center, kind: PointerDeviceKind.mouse);
        await tester.pump();
      } else {
        await left.moveBy(const Offset(-10, 0));
        await tester.pump();
        expect(find.text('Revert').hitTestable(), findsOneWidget);
      }
      final right = await tester.startGesture(center + const Offset(40, 0));
      await tester.pump();
      for (var i = 1; i <= 4; i++) {
        final time = Duration(milliseconds: 16 * i);
        await left.moveBy(const Offset(-12, 0), timeStamp: time);
        await right.moveBy(
          const Offset(12, 0),
          timeStamp: time + const Duration(milliseconds: 8),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await right.up();
      if (!lostPen) await left.moveBy(const Offset(10, 0));
      await left.up();
      await tester.pump();
      expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
      expect(find.text('Revert').hitTestable(), findsNothing);
      if (lostPen) {
        // Putting the pen back down must also stop any pinch inertia.
        final scale = zoom.value.getMaxScaleOnAxis();
        final pen = await tester.startGesture(
          center,
          kind: PointerDeviceKind.stylus,
        );
        await tester.pump(const Duration(milliseconds: 50));
        await pen.moveBy(const Offset(50, 0));
        expect(zoom.value.getMaxScaleOnAxis(), scale);
        await pen.up();
      } else {
        await tester.dragFrom(center, const Offset(50, 0));
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(saved![1]!.strokes, hasLength(1));
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets(
    'reopened edited image can revert with an initially empty undo history',
    (tester) async {
      Map<int, ImageEditDocument>? saved;
      await open(
        tester,
        images: [
          EditorImage(
            id: 1,
            path: path,
            sourcePath: path,
            document: const ImageEditDocument(quarterTurns: 1),
          ),
        ],
        onSave: (docs) async => saved = docs,
      );
      expect(find.text('Revert').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Revert'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(saved![1]!.isEmpty, isTrue);
    },
  );
  testWidgets(
    'cancel confirms only changed documents and keeps editing when requested',
    (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-crop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Rotate left'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      final keep = find.ancestor(
        of: find.text('Keep editing'),
        matching: find.byType(IosCardPress),
      );
      final keepRect = tester.getRect(keep);
      expect(keepRect.height, greaterThanOrEqualTo(48));
      await tester.tapAt(keepRect.centerRight - const Offset(12, 0));
      await tester.pumpAndSettle();
      expect(find.byType(ImageEditorPage), findsOneWidget);
      expect(find.text('Discard changes?'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageEditorPage), findsNothing);
    },
  );
  testWidgets('text is entered on the image and saved as an editable layer', (
    tester,
  ) async {
    Map<int, ImageEditDocument>? saved;
    await open(
      tester,
      size: const Size(1200, 800),
      onSave: (docs) async => saved = docs,
    );
    await tester.tap(find.byKey(const ValueKey('image-editor-tool-text')));
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('image-editor-stage'))),
    );
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'Look here');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(saved![1]!.texts.single.text, 'Look here');
  });
  testWidgets(
    'keyboard keeps mobile text visible without overflowing controls',
    (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-text')));
      await tester.pumpAndSettle();
      await tester.tapAt(
        tester.getCenter(find.byKey(const ValueKey('image-editor-stage'))),
      );
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.enterText(find.byType(EditableText), '文字说明');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.textInputAction, TextInputAction.done);
      final rect = tester.getRect(find.byType(EditableText));
      expect(rect.center.dy, lessThan(552));
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsNothing);
    },
  );
  testWidgets(
    'undo and redo cross image boundaries without losing either document',
    (tester) async {
      Map<int, ImageEditDocument>? saved;
      await open(
        tester,
        images: [
          EditorImage(id: 1, path: path, sourcePath: path),
          EditorImage(id: 2, path: path, sourcePath: path),
        ],
        onSave: (docs) async => saved = docs,
      );
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-crop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Rotate left'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-crop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('image-editor-thumbnail-1')));
      await tester.pump();
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () async => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-draw')));
      await tester.pumpAndSettle();
      await tester.dragFrom(
        tester.getCenter(find.byKey(const ValueKey('image-editor-stage'))),
        const Offset(60, 20),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Revert').hitTestable(), findsNothing);
      await tester.tap(find.byTooltip('Redo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(saved!.keys, [1]);
      expect(saved![1]!.quarterTurns, 3);
    },
  );

  testWidgets('tapping the letterbox does not start text or draw a mark', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('image-editor-tool-text')));
    await tester.pumpAndSettle();
    final stage = tester.getRect(
      find.byKey(const ValueKey('image-editor-stage')),
    );
    await tester.tapAt(stage.topCenter + const Offset(0, 16));
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    await tester.tap(find.byKey(const ValueKey('image-editor-tool-draw')));
    await tester.pumpAndSettle();
    await tester.dragFrom(
      stage.topCenter + const Offset(0, 16),
      const Offset(0, 48),
    );
    await tester.pumpAndSettle();
    expect(find.text('Revert').hitTestable(), findsNothing);
  });

  testWidgets('a locked crop can grow again from an edge midpoint', (
    tester,
  ) async {
    Map<int, ImageEditDocument>? saved;
    await open(tester, onSave: (docs) async => saved = docs);
    await tester.tap(find.byKey(const ValueKey('image-editor-tool-crop')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1:1'));
    await tester.pumpAndSettle();
    final stage = tester.getRect(
      find.byKey(const ValueKey('image-editor-stage')),
    );
    final photoWidth = stage.width - 24;
    final right = stage.center + Offset(photoWidth * 0.3125, 0);
    await tester.dragFrom(right, const Offset(-50, 0));
    await tester.pumpAndSettle();
    await tester.dragFrom(right - const Offset(50, 0), const Offset(35, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final crop = saved![1]!.crop!;
    expect(crop.width, closeTo(.625 - 15 / photoWidth, .01));
    expect(crop.left, closeTo(.1875, .01));
    expect(crop.height * 500, closeTo(crop.width * 800, 1));
  });

  testWidgets('the full crop border and its outside margin follow the finger', (
    tester,
  ) async {
    Map<int, ImageEditDocument>? saved;
    await open(tester, onSave: (docs) async => saved = docs);
    await tester.tap(find.byKey(const ValueKey('image-editor-tool-crop')));
    await tester.pumpAndSettle();
    final stage = tester.getRect(
      find.byKey(const ValueKey('image-editor-stage')),
    );
    final width = stage.width - 24, height = width * 500 / 800;
    final frame = Rect.fromCenter(
      center: stage.center,
      width: width,
      height: height,
    );
    await tester.dragFrom(
      frame.topCenter - const Offset(72, 15),
      const Offset(0, 40),
    );
    await tester.pumpAndSettle();
    expect(find.text('Revert').hitTestable(), findsOneWidget);
    await tester.dragFrom(
      frame.bottomRight + const Offset(8, 14),
      const Offset(-45, -33),
    );
    await tester.pumpAndSettle();
    // A drag starting far from the frame must not edit it when it crosses the edge.
    await tester.dragFrom(
      frame.topCenter - const Offset(0, 75),
      const Offset(0, 110),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final crop = saved![1]!.crop!;
    expect(crop.left, 0);
    expect(crop.top, closeTo(40 / height, .003));
    expect(crop.right, closeTo(1 - 45 / width, .003));
    expect(crop.bottom, closeTo(1 - 33 / height, .003));
  });

  for (final (language, width, scale) in [
    ('en', 360.0, 1.0),
    ('zh', 360.0, 1.0),
    ('zh', 320.0, 1.25),
  ]) {
    testWidgets('the full Done label fits at ${width}dp in $language', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = [Locale(language)];
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, size: Size(width, 800));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ImageEditorPage)),
      )!;
      final done = find.text(l10n.imageEditorDone).hitTestable();
      final undo = tester.getCenter(find.byTooltip(l10n.imageEditorUndo));
      final redo = tester.getCenter(find.byTooltip(l10n.imageEditorRedo));
      expect((undo.dx + redo.dx) / 2, closeTo(width / 2, 0.01));
      expect(
        tester.renderObject<RenderParagraph>(done).didExceedMaxLines,
        isFalse,
      );
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-crop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(l10n.imageEditorRotate));
      await tester.pumpAndSettle();
      expect(find.text(l10n.imageEditorRestore).hitTestable(), findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(done).didExceedMaxLines,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Cancel, Revert and Done fit beside the window controls on a narrow Mac',
    (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('zh')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await open(
        tester,
        size: const Size(375, 640),
        images: [
          EditorImage(
            id: 1,
            path: path,
            document: const ImageEditDocument(quarterTurns: 1),
          ),
        ],
      );
      for (final label in ['取消', '还原', '完成']) {
        final text = find.text(label);
        expect(
          tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
          isFalse,
          reason: label,
        );
        expect(text.hitTestable(), findsOneWidget, reason: label);
      }
      final cancel = find.ancestor(
        of: find.text('取消'),
        matching: find.byType(IosCardPress),
      );
      expect(tester.getRect(cancel).left, greaterThanOrEqualTo(84));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('Done keeps its button state and bounds when Revert appears', (
    tester,
  ) async {
    final saving = Completer<void>();
    var saves = 0;
    await open(
      tester,
      onSave: (_) {
        saves++;
        return saving.future;
      },
    );
    final done = find.ancestor(
      of: find.text('Done'),
      matching: find.byType(IosCardPress),
    );
    final state = tester.state(done);
    final bounds = tester.getRect(done);
    await tester.tap(find.byKey(const ValueKey('image-editor-tool-crop')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Rotate left'));
    await tester.pump();
    expect(tester.state(done), same(state));
    expect(tester.getRect(done), bounds);
    await tester.tap(find.text('Revert'));
    await tester.pumpAndSettle();
    expect(tester.state(done), same(state));
    expect(tester.getRect(done), bounds);
    await tester.tap(find.text('Done'));
    await tester.pump();
    expect(tester.state(done), same(state));
    expect(tester.getRect(done), bounds);
    expect(
      find.descendant(
        of: done,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    await tester.tapAt(bounds.center);
    await tester.pump();
    expect(saves, 1);
    saving.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ImageEditorPage), findsNothing);
  });

  testWidgets('rotated crop edges keep a screen-sized hit area while zoomed', (
    tester,
  ) async {
    Map<int, ImageEditDocument>? saved;
    await open(
      tester,
      images: [
        EditorImage(
          id: 1,
          path: path,
          document: const ImageEditDocument(quarterTurns: 1),
        ),
      ],
      onSave: (docs) async => saved = docs,
    );
    await tester.tap(find.byKey(const ValueKey('image-editor-tool-crop')));
    await tester.pumpAndSettle();
    final stage = tester.getRect(
      find.byKey(const ValueKey('image-editor-stage')),
    );
    final height = (stage.width - 24) * 800 / 500;
    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer),
    );
    viewer.transformationController!.value = Matrix4.identity()
      ..translateByDouble(
        -stage.width / 2,
        height * .8 - stage.height / 2,
        0,
        1,
      )
      ..scaleByDouble(2, 2, 1, 1);
    await tester.pump();
    // After the quarter turn, the visible top edge represents source left.
    final top = stage.center - Offset(0, height * .2);
    await tester.dragFrom(top + const Offset(48, -35), const Offset(0, 60));
    await tester.dragFrom(top + const Offset(48, -20), const Offset(0, 40));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final crop = saved![1]!.crop!;
    expect(crop.left, closeTo(40 / (height * 2), .003));
    expect(crop.right, 1);
    expect(crop.top, 0);
    expect(crop.bottom, 1);
  });

  testWidgets(
    'a mosaic drawn after flipping is stored over the chosen photo pixels',
    (tester) async {
      Map<int, ImageEditDocument>? saved;
      await open(
        tester,
        images: [
          EditorImage(
            id: 1,
            path: path,
            sourcePath: path,
            document: const ImageEditDocument(flipX: true),
          ),
        ],
        onSave: (docs) async => saved = docs,
      );
      await tester.tap(find.byKey(const ValueKey('image-editor-tool-mosaic')));
      await tester.pumpAndSettle();
      final stage = tester.getRect(
        find.byKey(const ValueKey('image-editor-stage')),
      );
      await tester.tapAt(stage.center - Offset((stage.width - 24) * .25, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(saved![1]!.mosaic.single.points.single.dx, closeTo(750, 1));
    },
  );

  testWidgets('undo in crop mode reloads an evicted image', (tester) async {
    await open(
      tester,
      images: [
        for (var id = 1; id <= 4; id++)
          EditorImage(id: id, path: path, sourcePath: path),
      ],
    );
    final crop = find.byKey(const ValueKey('image-editor-tool-crop'));
    await tester.tap(crop);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Rotate left'));
    await tester.pumpAndSettle();
    await tester.tap(crop);
    await tester.pumpAndSettle();
    for (var i = 1; i < 4; i++) {
      await tester.tap(find.byKey(ValueKey('image-editor-thumbnail-$i')));
      for (var frame = 0; frame < 40; frame++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump(const Duration(milliseconds: 16));
        if (find
            .byKey(const ValueKey('image-editor-stage'))
            .evaluate()
            .isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
    }
    await tester.tap(crop);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Undo'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    for (var i = 0; i < 40 && find.text('1:1').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump();
    }
    expect(find.text('1:1'), findsOneWidget);
    expect(find.text('Revert').hitTestable(), findsNothing);
  });
  for (final (name, locale, size) in [
    ('photo.heic', 'en', const Size(640, 320)),
    ('photo.heif', 'ru', const Size(640, 320)),
    ('photo.heic', 'en', const Size(393, 852)),
    ('photo.jpg', 'en', const Size(640, 320)),
  ]) {
    testWidgets('failed $name recovery actions work at $size ($locale)', (
      tester,
    ) async {
      final actions = <String>[];
      await open(
        tester,
        size: size,
        locale: Locale(locale),
        images: [EditorImage(id: 1, path: name, failed: true)],
        onRetry: (id) async {
          actions.add('retry $id');
          return null;
        },
        onRemove: (id) => actions.add('remove $id'),
      );
      expect(tester.takeException(), isNull);
      final l = AppLocalizations.of(
        tester.element(find.byType(ImageEditorPage)),
      )!;
      expect(
        find.text(l.imageEditorHeifHint),
        name.endsWith('.jpg') ? findsNothing : findsOneWidget,
      );
      for (final label in [l.imageEditorRetry, l.imageEditorRemove]) {
        final action = find.text(label);
        if (size.height == 320 && !name.endsWith('.jpg')) {
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
        }
        expect(action.hitTestable(), findsOneWidget);
        await tester.tap(action);
        await tester.pumpAndSettle();
      }
      expect(actions, ['retry 1', 'remove 1']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('failed input shows retry and remove with disabled tools', (
    tester,
  ) async {
    await open(tester, images: [EditorImage(id: 1, path: path, failed: true)]);
    expect(find.text("Couldn't process image"), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('image-editor-tool-crop')));
    await tester.pumpAndSettle();
    expect(find.text('1:1'), findsNothing);
  });
}
