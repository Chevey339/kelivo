import 'package:Kelivo/shared/text_input/android_flutter_input.dart';
import 'package:Kelivo/shared/text_input/message_editing_controller.dart';
import 'package:Kelivo/shared/widgets/long_message_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:re_editor/re_editor.dart';

import '../../support/native_message_input_harness.dart';

void main() {
  for (final long in [false, true]) {
    testWidgets(
      'Android IME tracks the painted caret in a ${long ? 'long' : 'short'} message',
      (tester) async {
        const anchors = MethodChannel('kelivo/cursor_anchor');
        final messenger = tester.binding.defaultBinaryMessenger;
        final native = NativeMessageInputHarness(tester);
        final updates = <Map>[];
        var rejectNext = false;
        Object? shortSession;
        messenger.setMockMethodCallHandler(
          AndroidFlutterInputConnection.channel,
          (call) async {
            if (call.method == 'show') {
              shortSession = (call.arguments as Map)['session'];
              expect(call.arguments['clipboard'], false);
              return true;
            }
            return null;
          },
        );
        messenger.setMockMethodCallHandler(anchors, (call) async {
          updates.add(call.arguments as Map);
          if (rejectNext) {
            rejectNext = false;
            return false;
          }
          return true;
        });
        final text = MessageEditingController(
          text: long ? 'abcdefghij\n' * 210 : 'abc\ndef',
          nativeInputEnabled: true,
        )..selection = const TextSelection.collapsed(offset: 0);
        final translation = ValueNotifier(Offset.zero);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder<Offset>(
                valueListenable: translation,
                builder: (_, offset, child) =>
                    Transform.translate(offset: offset, child: child),
                child: SizedBox(
                  height: 180,
                  width: 250,
                  child: LongMessageEditor(
                    controller: text,
                    autofocus: true,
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
        await tester.pump();
        final session = long ? native.session : shortSession;
        expect(session, isNotNull);
        expect(updates, isEmpty);

        Future<void> request(int id, int mode) async {
          await messenger.handlePlatformMessage(
            anchors.name,
            anchors.codec.encodeMethodCall(
              MethodCall('request', {
                'session': session,
                'request': id,
                'mode': mode,
              }),
            ),
            (_) {},
          );
          await tester.pump();
        }

        List<num> marker() => (updates.last['marker'] as List).cast<num>();

        rejectNext = true;
        await request(1, 1);
        expect(updates.single['request'], 1);
        final first = marker();
        await tester.pump();
        expect(updates, hasLength(2));
        expect(marker(), first);
        expect(first[2], greaterThan(first[1]));
        expect(first[3].toInt() & 1, 1);
        text.selection = TextSelection.collapsed(offset: long ? 23 : 2);
        await tester.pump();
        await tester.pump();
        expect(updates, hasLength(2));

        await request(2, 3);
        final moved = marker();
        expect(moved[0], greaterThan(first[0]));
        if (long) {
          expect(moved[1], greaterThan(first[1]));
          final scroll = tester
              .widget<CodeEditor>(find.byType(CodeEditor))
              .scrollController!
              .verticalScroller;
          scroll.jumpTo(12);
          await tester.pump();
          expect(marker()[1], closeTo(moved[1] - 12, 0.01));
        }
        const start = 1;
        final end = long ? 23 : 5;
        text.selection = const TextSelection.collapsed(offset: start);
        await tester.pump();
        await tester.pump();
        final insertionPoint = marker();
        for (final range in [
          TextSelection(baseOffset: start, extentOffset: end),
          TextSelection(baseOffset: end, extentOffset: start),
        ]) {
          text.selection = range;
          await tester.pump();
          await tester.pump();
          expect(marker(), insertionPoint);
        }
        final before = marker();
        translation.value = const Offset(15, 33);
        await tester.pump();
        expect(marker()[0], closeTo(before[0] + 15, 0.01));
        expect(marker()[1], closeTo(before[1] + 33, 0.01));
        await request(3, 0);
        final count = updates.length;
        translation.value = Offset.zero;
        await tester.pump();
        expect(updates, hasLength(count));

        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await text.disposeAfterInput();
        translation.dispose();
        native.dispose();
        messenger.setMockMethodCallHandler(anchors, null);
        messenger.setMockMethodCallHandler(
          AndroidFlutterInputConnection.channel,
          null,
        );
      },
    );
  }
}
