import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/markdown/markdown_with_code_highlight.dart';
import 'package:Kelivo/shared/widgets/export_capture_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markstream/markstream.dart';
import 'package:provider/provider.dart';
import 'package:val_latex_flutter/val_latex_flutter.dart' as latex;

import '../../support/business_test_harness.dart';

const _table = r'''\fcolorbox{#304060}{#182438}{\begin{tabular}{ll}
\rowcolor{#285448}\multicolumn{2}{c}{\textcolor{white}{⚠️ 选择势力}}\\
\cellcolor{#ef9999}🏚️ 要塞 & 霍峥 · 雷S\\
\multirow{2}{*}{方舟号} & 水A\\
 & $\sim$\\
\end{tabular}}''';

Iterable<latex.RenderMath> _native(WidgetTester tester) =>
    tester.allRenderObjects.whereType<latex.RenderMath>().toSet();

Widget _host(
  SettingsProvider settings,
  String source, {
  bool streaming = false,
  double fontSize = 16,
  MarkstreamSelectionController? selection,
}) {
  Widget child = MarkdownWithCodeHighlight(
    text: source,
    streaming: streaming,
    baseStyle: TextStyle(fontSize: fontSize),
  );
  if (selection != null) {
    child = MarkstreamSelectionScope(
      controller: selection,
      child: SelectionArea(child: child),
    );
  }
  return ChangeNotifierProvider<SettingsProvider>.value(
    value: settings,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

void main() {
  for (final font in ChatMathFont.values) {
    testWidgets(
      'colored text tables render and copy from math blocks and fences ($font)',
      (tester) async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        addTearDown(settings.dispose);
        await settings.setChatMathFont(font);
        final selection = MarkstreamSelectionController();
        addTearDown(selection.dispose);
        const source =
            'Before\n\n\\[\n$_table\n\\]\n\n```math\n$_table\n```\n\nAfter';
        await tester.pumpWidget(_host(settings, source, selection: selection));
        await tester.pumpAndSettle();
        final renders = _native(tester);
        expect(renders, hasLength(2));
        expect(find.byType(MarkstreamCodeBlock), findsNothing);
        expect(
          renders.map((r) => r.result!.source.original),
          unorderedEquals([_table, '$_table\n']),
        );
        for (final render in renders) {
          final fills = render.mathLayout.items.whereType<latex.RectItem>().map(
            (r) => r.color?.argb,
          );
          expect(fills, containsAll([0xff182438, 0xff285448, 0xffef9999]));
          final labels = render.mathLayout.items
              .whereType<latex.TextItem>()
              .map((t) => t.text)
              .join();
          expect(labels, contains('🏚️ 要塞'));
          expect(labels, contains('霍峥 · 雷S'));
          final glyphs = render.mathLayout.items.whereType<latex.GlyphItem>();
          expect(glyphs, isNotEmpty);
          expect(
            glyphs.map((g) => g.font),
            everyElement(
              same(
                font == ChatMathFont.standard
                    ? latex.MathFont.latinModern
                    : latex.MathFont.stixTwo,
              ),
            ),
          );
        }
        tester
            .state<SelectableRegionState>(find.byType(SelectableRegion))
            .selectAll(SelectionChangedCause.keyboard);
        await tester.pumpAndSettle();
        expect(selection.selectedMarkdown, source);
      },
    );
  }

  testWidgets(
    'extended formulas wait for closure and retain their typesetting across rebuilds',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      addTearDown(settings.dispose);
      const start = '\\[\n$_table';
      for (final prefix in [start.substring(0, start.indexOf('要塞')), start]) {
        await tester.pumpWidget(_host(settings, prefix, streaming: true));
        await tester.pumpAndSettle();
        expect(_native(tester), isEmpty);
      }
      const closed = '$start\n\\]';
      await tester.pumpWidget(_host(settings, closed, streaming: true));
      await tester.pumpAndSettle();
      final first = _native(tester).single;
      final parsed = first.result;
      final layout = first.mathLayout;
      await tester.pumpWidget(
        _host(settings, '$closed\n\nmore text', fontSize: 18),
      );
      await tester.pumpAndSettle();
      final next = _native(tester).single;
      expect(next.result, same(parsed));
      expect(next.mathLayout, same(layout));
      await settings.setChatMathFont(ChatMathFont.stixTwo);
      await tester.pumpAndSettle();
      expect(_native(tester).single.result, same(parsed));
      expect(_native(tester).single.mathLayout, isNot(same(layout)));

      const inline = r'Before \(\textcolor{blue!35!white}{x}';
      await tester.pumpWidget(_host(settings, inline, streaming: true));
      await tester.pumpAndSettle();
      expect(_native(tester), isEmpty);
      await tester.pumpWidget(_host(settings, inline + r'\)', streaming: true));
      await tester.pumpAndSettle();
      expect(
        _native(tester).single.mathLayout.items.map((item) => item.color?.argb),
        contains(0xffa6a6ff),
      );
    },
  );

  testWidgets(
    'colored paragraph boxes wrap CJK and decorations paint through the chat entry',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      addTearDown(settings.dispose);
      const source =
          r'''A \(\fcolorbox{black}{white}{\parbox{4em}{靠岸以后在灯塔下等我。}}\)

\[
\bbox[6pt,#eaf5ff,border:2pt solid navy]{\text{夜航}}
\]

~~~math
\shadowbox{雾港}\quad\doublebox{邮局}
~~~''';
      await tester.pumpWidget(_host(settings, source));
      await tester.pumpAndSettle();
      final renders = _native(tester);
      expect(renders, hasLength(3));
      final paragraph = renders.singleWhere(
        (r) => r.result!.source.original.contains(r'\parbox'),
      );
      expect(
        paragraph.mathLayout.items
            .whereType<latex.TextItem>()
            .map((i) => i.y)
            .toSet()
            .length,
        greaterThan(1),
      );
      final box = renders.singleWhere(
        (r) => r.result!.source.original.contains(r'\bbox'),
      );
      final border = box.mathLayout.items.whereType<latex.RectItem>().where(
        (r) => r.color?.argb == 0xff000080,
      );
      expect(border, hasLength(4));
      expect(border.first.height, closeTo(0.2, 1e-8));
      final decoration = renders.singleWhere(
        (r) => r.result!.source.original.contains(r'\shadowbox'),
      );
      expect(
        decoration.mathLayout.items.whereType<latex.RectItem>(),
        hasLength(14),
      );
    },
  );

  testWidgets(
    'large table workers discard replaced sources and export is ready in its first frame',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      addTearDown(settings.dispose);
      final rows = List.filled(
        120,
        r'\textcolor{#ff6b6b}{港口} & \textbf{Ready}\\',
      ).join('\n');
      final first = '\\begin{tabular}{ll}\n$rows\n\\end{tabular}';
      final second = first.replaceFirst('Ready', 'Revised');
      Future<void> show(String tex, {bool exporting = false}) =>
          tester.pumpWidget(
            ExportCaptureScope(
              enabled: exporting,
              child: _host(settings, '\\[\n$tex\n\\]'),
            ),
          );
      await show(first);
      await show(second);
      for (var i = 0; i < 200 && _native(tester).isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(_native(tester).single.result!.source.original, second);
      await show(first, exporting: true);
      expect(_native(tester).single.result!.source.original, first);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'wide math blocks scroll in chat and fit completely in image exports',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      addTearDown(settings.dispose);
      const tex =
          r'\begin{tabular}{llllll}\rowcolor{yellow}'
          r'Column One Long & Column Two Long & Column Three Long &'
          r'Column Four Long & Column Five Long & Column Six Long\end{tabular}';
      for (final source in ['\\[\n$tex\n\\]', '~~~math\n$tex\n~~~']) {
        for (final exporting in [false, true]) {
          await tester.pumpWidget(
            ExportCaptureScope(
              enabled: exporting,
              child: _host(settings, source),
            ),
          );
          await tester.pumpAndSettle();
          final block = find.byType(MarkstreamMathBlock);
          final viewport = find.descendant(
            of: block,
            matching: find.byType(Scrollable),
          );
          final math = _native(tester).single;
          final bounds = tester.getRect(block);
          expect(math.size.width, greaterThan(bounds.width));
          if (exporting) {
            expect(viewport, findsNothing);
            final last = math.mathLayout.items.whereType<latex.TextItem>().last;
            expect(last.text, contains('Column Six'));
            final right = math
                .localToGlobal(Offset((last.x + last.width) * math.fontSize, 0))
                .dx;
            expect(right, inInclusiveRange(bounds.left, bounds.right));
          } else {
            expect(
              tester.state<ScrollableState>(viewport).position.maxScrollExtent,
              greaterThan(0),
            );
          }
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'standard formulas, disabled math and unsupported fences keep their presentation',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      addTearDown(settings.dispose);
      const source = r'''Inline \(x^2\).

~~~latex
\begin{tabular}{c}A\end{tabular}
~~~

~~~math
\notARealMacro{x}
~~~

~~~math
\htmlStyle{color:red}{x}
~~~''';
      await tester.pumpWidget(_host(settings, source));
      await tester.pumpAndSettle();
      expect(find.byType(Math), findsOneWidget);
      expect(find.byType(MarkstreamCodeBlock), findsNWidgets(3));
      expect(_native(tester), isEmpty);
      await settings.setEnableMathRendering(false);
      await tester.pumpWidget(
        _host(settings, '\\[\n$_table\n\\]\n\n~~~math\n$_table\n~~~'),
      );
      await tester.pumpAndSettle();
      expect(_native(tester), isEmpty);
      expect(find.byType(MarkstreamCodeBlock), findsOneWidget);
    },
  );
}
