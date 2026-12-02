import 'package:Kelivo/desktop/sidebar_resize_handle.dart';
import 'package:Kelivo/desktop/widgets/desktop_adaptive_panes.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(TextDirection direction, Widget child) => MaterialApp(
  home: Directionality(
    textDirection: direction,
    child: Scaffold(body: child),
  ),
);

void main() {
  for (final direction in TextDirection.values) {
    final rtl = direction == TextDirection.rtl;

    testWidgets('list pane sits on the start edge ($direction)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          direction,
          DesktopAdaptivePanes(
            sidebar: const SizedBox.expand(key: ValueKey('list')),
            detail: const SizedBox.expand(key: ValueKey('detail')),
            showDetail: true,
            onBack: () {},
            backLabel: 'Back',
          ),
        ),
      );
      final list = tester.getRect(find.byKey(const ValueKey('list')));
      final detail = tester.getRect(find.byKey(const ValueKey('detail')));
      expect(list.width, 250);
      expect(detail.width, 750);
      if (rtl) {
        expect(list.right, 1000);
        expect(detail.left, 0);
      } else {
        expect(list.left, 0);
        expect(detail.right, 1000);
      }
    });

    testWidgets('compact back button points to the start edge ($direction)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(500, 600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          direction,
          DesktopAdaptivePanes(
            sidebar: const SizedBox.expand(),
            detail: const SizedBox.expand(),
            showDetail: true,
            onBack: () {},
            backLabel: 'Back',
          ),
        ),
      );
      final back = find.byKey(const ValueKey('desktop-pane-back'));
      expect(back, findsOneWidget);
      expect(
        find.descendant(
          of: back,
          matching: find.byIcon(rtl ? Lucide.ChevronRight : Lucide.ChevronLeft),
        ),
        findsOneWidget,
      );
    });

    testWidgets('resize drag toward the content widens the start pane '
        '($direction)', (tester) async {
      var total = 0.0;
      await tester.pumpWidget(
        _app(
          direction,
          Center(
            child: SizedBox(
              width: 20,
              height: 200,
              child: SidebarResizeHandle(
                visible: true,
                onDrag: (delta) => total += delta,
              ),
            ),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(SidebarResizeHandle)),
        kind: PointerDeviceKind.mouse,
        buttons: kPrimaryButton,
      );
      // Toward the content: right in LTR, left in RTL.
      await gesture.moveBy(Offset(rtl ? -30 : 30, 0));
      await gesture.up();
      await tester.pump();
      expect(total, 30);
    });
  }
}
