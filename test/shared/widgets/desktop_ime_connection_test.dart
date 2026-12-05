import 'package:Kelivo/shared/text_input/desktop_ime_connection.dart';
import 'package:Kelivo/shared/widgets/long_message_editor.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:re_editor/re_editor.dart';

void main() {
  const platforms = {TargetPlatform.windows, TargetPlatform.linux};
  testWidgets(
    'keyboard focus anchors single-line replacement at the selected start',
    (tester) async {
      final text = TextEditingController(text: 'select these words')
        ..selection = const TextSelection.collapsed(offset: 9);
      final focus = FocusNode();
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopImeConnection.wrap(
            Scaffold(
              body: TextField(controller: text, focusNode: focus),
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(text.selection.start, 0);
      expect(text.selection.end, text.text.length);
      final render = tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable;
      final rect = render.getLocalRectForCaret(const TextPosition(offset: 0));
      final atShow = tester.testTextInput.log.takeWhile(
        (call) => call.method != 'TextInput.show',
      );
      final marked = atShow
          .lastWhere((call) => call.method == 'TextInput.setMarkedTextRect')
          .arguments;
      expect(marked['x'], rect.left);
      await tester.pumpWidget(const SizedBox());
      text.dispose();
      focus.dispose();
    },
    variant: TargetPlatformVariant(platforms),
  );

  testWidgets(
    'restored offscreen insertion line is revealed before the IME opens',
    (tester) async {
      final editor = GlobalKey<LongMessageEditorState>();
      final draft = TextEditingController(text: 'a restored line\n' * 400);
      draft.selection = TextSelection.collapsed(offset: draft.text.length - 1);
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopImeConnection.wrap(
            Scaffold(
              body: SizedBox(
                width: 260,
                height: 140,
                child: LongMessageEditor(
                  key: editor,
                  controller: draft,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  decoration: const InputDecoration(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      editor.currentState!.requestFocus();
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      final calls = tester.testTextInput.log;
      final anchor = calls.indexWhere(
        (e) => e.method == 'TextInput.setMarkedTextRect',
      );
      final show = calls.indexWhere((e) => e.method == 'TextInput.show');
      expect(anchor, greaterThanOrEqualTo(0));
      expect(anchor, lessThan(show));
      expect(
        tester
            .widget<CodeEditor>(find.byType(CodeEditor))
            .scrollController!
            .verticalScroller
            .offset,
        greaterThan(0),
      );
      await tester.pumpWidget(const SizedBox());
      draft.dispose();
    },
    variant: TargetPlatformVariant(platforms),
  );

  testWidgets('a new empty field supplies a caret before showing the IME', (
    tester,
  ) async {
    final focus = FocusNode();
    await tester.pumpWidget(
      MaterialApp(
        home: DesktopImeConnection.wrap(
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.only(top: 120),
              child: TextField(focusNode: focus),
            ),
          ),
        ),
      ),
    );
    focus.requestFocus();
    await tester.pump();
    await tester.pump();
    final session = tester.testTextInput.log;
    final show = session.indexWhere((call) => call.method == 'TextInput.show');
    final anchor = session.indexWhere(
      (call) => call.method == 'TextInput.setMarkedTextRect',
    );
    expect(show, greaterThan(anchor));
    expect(anchor, greaterThanOrEqualTo(0));
    final rect = session[anchor].arguments as Map;
    expect(rect['height'], greaterThan(0));
    await tester.pumpWidget(const SizedBox());
    focus.dispose();
  }, variant: TargetPlatformVariant(platforms));

  testWidgets(
    'focus primes the native candidate position before the first key in either editor',
    (tester) async {
      const gtk = MethodChannel('kelivo/linux_ime_cursor');
      final gtkRects = <Rect?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(gtk, (
        call,
      ) async {
        final edges = call.arguments as List<double>?;
        gtkRects.add(
          edges == null
              ? null
              : Rect.fromLTRB(edges[0], edges[1], edges[2], edges[3]),
        );
        return null;
      });
      final plain = TextEditingController(text: 'first row\nsecond line');
      final draft = TextEditingController(text: 'abcdefghij\n' * 250);
      final shortFocus = FocusNode();
      final longFocus = FocusNode();
      final move = ValueNotifier(Offset.zero);
      await tester.pumpWidget(
        MaterialApp(
          home: DesktopImeConnection.wrap(
            Scaffold(
              body: Column(
                children: [
                  TextField(
                    controller: plain,
                    focusNode: shortFocus,
                    maxLines: 2,
                  ),
                  const SizedBox(height: 100),
                  ValueListenableBuilder<Offset>(
                    valueListenable: move,
                    builder: (_, offset, child) =>
                        Transform.translate(offset: offset, child: child),
                    child: SizedBox(
                      width: 245,
                      height: 180,
                      child: LongMessageEditor(
                        controller: draft,
                        focusNode: longFocus,
                        expands: true,
                        minLines: null,
                        maxLines: null,
                        decoration: const InputDecoration(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final log = tester.testTextInput.log;
      Rect nativeAnchor({bool atShow = false}) {
        final lastClient = log.lastIndexWhere(
          (e) => e.method == 'TextInput.setClient',
        );
        var stream = log.skip(lastClient);
        if (atShow) {
          expect(stream.any((e) => e.method == 'TextInput.show'), isTrue);
          stream = stream.takeWhile((e) => e.method != 'TextInput.show');
        }
        final matrix =
            stream
                    .lastWhere(
                      (e) =>
                          e.method == 'TextInput.setEditableSizeAndTransform',
                    )
                    .arguments['transform']
                as List;
        final args =
            stream
                    .lastWhere((e) => e.method == 'TextInput.setMarkedTextRect')
                    .arguments
                as Map;
        return MatrixUtils.transformRect(
          Matrix4.fromList(matrix.cast<double>()),
          Rect.fromLTWH(
            args['x'] as double,
            args['y'] as double,
            args['width'] as double,
            args['height'] as double,
          ),
        );
      }

      Rect expectedPlain() {
        final render = tester
            .state<EditableTextState>(find.byType(EditableText))
            .renderEditable;
        final value = plain.value;
        final composing = value.composing;
        final bounds =
            defaultTargetPlatform == TargetPlatform.windows &&
                composing.isValid &&
                !composing.isCollapsed
            ? render.getRectForComposingRange(composing)
            : null;
        return MatrixUtils.transformRect(
          render.getTransformTo(null),
          bounds ??
              render.getLocalRectForCaret(
                TextPosition(offset: value.selection.start),
              ),
        );
      }

      void checkGtk(Rect anchor) {
        if (defaultTargetPlatform == TargetPlatform.linux) {
          expect(gtkRects.last, anchor);
        } else {
          expect(gtkRects, isEmpty);
        }
      }

      plain.selection = const TextSelection.collapsed(offset: 14);
      shortFocus.requestFocus();
      await tester.pump();
      expect(nativeAnchor(atShow: true), expectedPlain());
      checkGtk(expectedPlain());

      tester.testTextInput.updateEditingValue(
        plain.value.copyWith(composing: const TextRange(start: 10, end: 14)),
      );
      await tester.pump();
      expect(nativeAnchor(), expectedPlain());
      checkGtk(expectedPlain());

      draft.selection = const TextSelection.collapsed(offset: 24);
      longFocus.requestFocus();
      await tester.pump();
      await tester.pump();
      final initialLong = nativeAnchor(atShow: true);
      expect(initialLong.top, greaterThan(expectedPlain().bottom + 80));
      checkGtk(initialLong);
      // The default desktop input connection still sends a line-sized editing window.
      expect(
        (tester.testTextInput.editingState!['text'] as String).length,
        lessThan(draft.text.length),
      );
      draft.selection = const TextSelection.collapsed(offset: 27);
      await tester.pump();
      final advanced = nativeAnchor();
      expect(advanced.left, greaterThan(initialLong.left));
      expect(advanced.top, closeTo(initialLong.top, 0.01));
      final scroll = tester
          .widget<CodeEditor>(find.byType(CodeEditor))
          .scrollController!
          .verticalScroller;
      scroll.jumpTo(12);
      move.value = const Offset(8, 30);
      await tester.pump();
      expect(nativeAnchor().top, closeTo(advanced.top + 18, 0.01));
      expect(nativeAnchor().left, closeTo(advanced.left + 8, 0.01));
      checkGtk(nativeAnchor());

      plain.selection = const TextSelection(baseOffset: 15, extentOffset: 10);
      shortFocus.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(nativeAnchor(atShow: true), expectedPlain());
      checkGtk(expectedPlain());
      final count = gtkRects.length;
      move.value = Offset.zero;
      await tester.pump();
      expect(gtkRects.length, count);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      if (defaultTargetPlatform == TargetPlatform.linux) {
        expect(gtkRects.last, isNull);
      }
      plain.dispose();
      draft.dispose();
      shortFocus.dispose();
      longFocus.dispose();
      move.dispose();
    },
    variant: TargetPlatformVariant(platforms),
  );
}
