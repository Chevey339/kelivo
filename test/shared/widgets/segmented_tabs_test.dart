import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/shared/widgets/segmented_tabs.dart';
import 'package:Kelivo/shared/widgets/sliding_segmented_tabs.dart'
    show SlidingSegmentedTabs;

void main() {
  testWidgets(
    'renders three tabs, reports tap index, and centers selected primary label',
    (tester) async {
      var index = 0;
      final changed = <int>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return SegmentedTabs(
                  tabs: const [
                    SegmentedTab(label: 'One'),
                    SegmentedTab(label: 'Two'),
                    SegmentedTab(label: 'Three'),
                  ],
                  index: index,
                  onChanged: (value) {
                    changed.add(value);
                    setState(() => index = value);
                  },
                );
              },
            ),
          ),
        ),
      );

      expect(find.text('One'), findsOneWidget);
      expect(find.text('Two'), findsOneWidget);
      expect(find.text('Three'), findsOneWidget);

      for (final label in ['One', 'Two', 'Three']) {
        expect(
          tester.widget<Text>(find.text(label)).textAlign,
          TextAlign.center,
        );
      }

      final cs = Theme.of(
        tester.element(find.byType(SegmentedTabs)),
      ).colorScheme;
      expect(tester.widget<Text>(find.text('One')).style?.color, cs.primary);

      await tester.tap(find.text('Two'));
      await tester.pump();

      expect(changed, [1]);
      expect(tester.widget<Text>(find.text('Two')).style?.color, cs.primary);
    },
  );

  testWidgets('screen readers can activate only enabled segments', (
    tester,
  ) async {
    final changed = <int>[];
    final second = find.semantics.byLabel('Two');
    for (final enabled in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SegmentedTabs(
              tabs: const [
                SegmentedTab(label: 'One'),
                SegmentedTab(label: 'Two'),
              ],
              index: 0,
              enabled: enabled,
              enableHaptics: false,
              onChanged: changed.add,
            ),
          ),
        ),
      );
      final data = second.evaluate().single.getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), enabled);
      expect(data.hasAction(SemanticsAction.longPress), isFalse);
      if (enabled) tester.semantics.tap(second);
    }
    expect(changed, [1]);
  });

  testWidgets('fitted tabs leave room for system bold text', (tester) async {
    // Use a bundled font whose bold glyphs are wider than its regular glyphs.
    const asset =
        'packages/flutter_math_fork/lib/katex_fonts/fonts/KaTeX_SansSerif';
    const family = 'SegmentedTabsTest';
    await tester.runAsync(
      () =>
          (FontLoader(family)
                ..addFont(rootBundle.load('$asset-Regular.ttf'))
                ..addFont(rootBundle.load('$asset-Bold.ttf')))
              .load(),
    );
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(boldText: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 146,
            child: SlidingSegmentedTabs(
              fitLabels: true,
              labelStyle: const TextStyle(
                fontFamily: family,
                fontWeight: FontWeight.normal,
              ),
              tabs: const [
                SegmentedTab(label: '30 Days'),
                SegmentedTab(label: 'This Month'),
              ],
              index: 0,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );

    for (final label in ['30 Days', 'This Month']) {
      expect(
        tester
            .renderObject<RenderParagraph>(find.text(label))
            .didExceedMaxLines,
        isFalse,
        reason: label,
      );
    }
  });
}
