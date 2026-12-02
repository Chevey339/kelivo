import 'package:Kelivo/shared/widgets/interactive_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The drawer opens from the same edge as the menu button: right in RTL,
/// left in LTR.
void main() {
  Widget app(TextDirection dir, InteractiveDrawerController c) => MaterialApp(
    home: Directionality(
      textDirection: dir,
      child: InteractiveDrawer(
        controller: c,
        drawerWidth: 240,
        drawer: const ColoredBox(
          color: Colors.blue,
          child: SizedBox.expand(child: Text('Drawer')),
        ),
        child: const ColoredBox(
          color: Colors.white,
          child: SizedBox.expand(child: Center(child: Text('Body'))),
        ),
      ),
    ),
  );

  for (final dir in TextDirection.values) {
    final rtl = dir == TextDirection.rtl;

    testWidgets('opens from the ${rtl ? 'right' : 'left'} edge ($dir)', (
      tester,
    ) async {
      final c = InteractiveDrawerController();
      addTearDown(c.dispose);
      await tester.pumpWidget(app(dir, c));
      await c.open();
      await tester.pumpAndSettle();

      final screen = tester.getSize(find.byType(MaterialApp));
      final drawer = tester.getRect(find.text('Drawer'));
      if (rtl) {
        expect(drawer.right, moreOrLessEquals(screen.width));
      } else {
        expect(drawer.left, moreOrLessEquals(0));
      }
      // Body is pushed away from the drawer side.
      final body = tester.getCenter(find.text('Body'));
      expect(
        rtl ? body.dx < screen.width / 2 : body.dx > screen.width / 2,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('drag gesture direction is mirrored ($dir)', (tester) async {
      final c = InteractiveDrawerController();
      addTearDown(c.dispose);
      await tester.pumpWidget(app(dir, c));
      final size = tester.getSize(find.byType(MaterialApp));
      final y = size.height / 2;
      // Swipe from the drawer edge toward the screen center.
      final start = Offset(rtl ? size.width - 5 : 5, y);
      final delta = Offset(rtl ? -300 : 300, 0);
      await tester.dragFrom(start, delta);
      await tester.pumpAndSettle();
      expect(c.isOpen, isTrue);

      // Swiping the other way closes it.
      await tester.dragFrom(Offset(size.width / 2, y), -delta);
      await tester.pumpAndSettle();
      expect(c.isClosed, isTrue);
    });
  }
}
