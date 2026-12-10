import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/shared/widgets/collapsible_group_header.dart';
import 'package:Kelivo/shared/widgets/ios_settings_rows.dart';

Widget _host(TextDirection dir, Widget child) => MaterialApp(
  home: Directionality(
    textDirection: dir,
    child: Scaffold(body: child),
  ),
);

void main() {
  for (final dir in TextDirection.values) {
    final rtl = dir == TextDirection.rtl;

    testWidgets('back arrow and chevron follow $dir', (tester) async {
      late IconData back, forward;
      late double sign;
      await tester.pumpWidget(
        _host(
          dir,
          Builder(
            builder: (context) {
              back = Lucide.backArrow(context);
              forward = Lucide.forwardChevron(context);
              sign = Lucide.expandTurnSign(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(back, rtl ? Lucide.ArrowRight : Lucide.ArrowLeft);
      expect(forward, rtl ? Lucide.ChevronLeft : Lucide.ChevronRight);
      expect(sign, rtl ? -1 : 1);
    });

    testWidgets('settings row chevron points to the reading end ($dir)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(dir, IosNavRow(label: 'Row', onTap: () {})),
      );
      expect(
        find.byIcon(rtl ? Lucide.ChevronLeft : Lucide.ChevronRight),
        findsOneWidget,
      );
      expect(
        find.byIcon(rtl ? Lucide.ChevronRight : Lucide.ChevronLeft),
        findsNothing,
      );
    });

    testWidgets('collapsible group chevron turns down when open ($dir)', (
      tester,
    ) async {
      for (final collapsed in [true, false]) {
        await tester.pumpWidget(
          _host(
            dir,
            CollapsibleGroupHeader(
              title: 'G',
              count: '1',
              collapsed: collapsed,
              onToggle: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byIcon(rtl ? Lucide.ChevronLeft : Lucide.ChevronRight),
          findsOneWidget,
        );
        final turns = tester
            .widget<AnimatedRotation>(find.byType(AnimatedRotation))
            .turns;
        // A left chevron turned a quarter counter-clockwise points down,
        // just like a right chevron turned a quarter clockwise.
        expect(turns, collapsed ? 0 : (rtl ? -0.25 : 0.25));
      }
    });
  }
}
