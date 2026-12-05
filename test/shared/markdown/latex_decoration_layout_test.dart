import 'package:flutter_test/flutter_test.dart';
import 'package:val_latex_flutter/val_latex_flutter.dart';

ParseResult _parse(String tex) {
  final result = parseLatex(
    tex,
    options: const ParseOptions(displayMode: true, streaming: false),
  );
  expect(result.errors, isEmpty, reason: tex);
  return result;
}

MathLayout _layout(String tex) => layoutFormula(_parse(tex));

void main() {
  for (final env in ['array', 'tabular']) {
    test('$env keeps fills behind merged and multirow cells', () {
      final input =
          '\\begin{$env}{cl}\n'
          r'''\rowcolor{yellow}\multicolumn{2}{c}{\text{Heading}}\\
\cellcolor{cyan}\multirow{2}{*}{S} & \text{narrow}\\
\rowcolor{pink} & \text{wider column}\\
'''
          '\\end{$env}';
      final result = _parse(input);
      final layout = layoutFormula(result);
      final fills = layout.items.whereType<RectItem>().toList();
      final yellow = fills.singleWhere((i) => i.color?.argb == 0xffffff00);
      final cyan = fills.singleWhere((i) => i.color?.argb == 0xff00ffff);
      final pink = fills.singleWhere((i) => i.color?.argb == 0xffffc0cb);
      expect(yellow.width, closeTo(layout.box.width, 1e-8));
      expect(pink.width, closeTo(layout.box.width, 1e-8));
      expect(cyan.width, lessThan(yellow.width));
      expect(cyan.y, greaterThan(yellow.y));
      final firstInk = layout.items.indexWhere(
        (i) => i is GlyphItem || i is TextItem,
      );
      expect(firstInk, greaterThan(layout.items.indexOf(pink)));
      final roundTrip = _layout(toLatex(result));
      expect(roundTrip.box.width, closeTo(layout.box.width, 1e-8));
      expect(
        roundTrip.items.whereType<RectItem>().map((i) => i.color?.argb),
        containsAll([0xffffff00, 0xff00ffff, 0xffffc0cb]),
      );
    });

    test('$env validates colored column spans against table width', () {
      final result = parseLatex(
        '\\begin{$env}{ll}'
        r'\rowcolor{red}\multicolumn{9999}{c}{x}'
        '\\end{$env}',
      );
      expect(result.errors.map((e) => e.code), contains('multicolumnTooWide'));
    });
  }

  test('the next cell after a merged heading gets its own column style', () {
    final layout = _layout(
      r'\begin{tabular}{ll>{\color{red}}l}'
      r'\rowcolor{yellow}\multicolumn{2}{c}{Heading}&Tail\end{tabular}',
    );
    final tail = layout.items.whereType<TextItem>().singleWhere(
      (t) => t.text == 'Tail',
    );
    expect(tail.color?.argb, 0xffff0000);
  });

  test('column styles apply to ordinary cells and yield to spanning cells', () {
    final result = _parse(
      r'\begin{tabular}{>{\bfseries\color{blue}}l<{!}l}'
      r'\rowcolor{yellow}\multicolumn{2}{c}{Title}\\'
      r'\rowcolor{cyan} West & Pier\end{tabular}',
    );
    final table = result.root.nodes.single as ArrayNode;
    final heading = (table.rows.first.cells.single as RowNode).nodes.single;
    expect(
      heading,
      isA<MultiColumnNode>().having((n) => n.count, 'columns', 2),
    );
    final layout = layoutFormula(result);
    final fills = layout.items.whereType<RectItem>();
    for (final color in [0xffffff00, 0xff00ffff]) {
      expect(
        fills.singleWhere((r) => r.color?.argb == color).width,
        closeTo(layout.box.width, 1e-8),
      );
    }
    final labels = layout.items.whereType<TextItem>();
    final title = labels.singleWhere((t) => t.text == 'Title');
    expect(title.font.bold, isFalse);
    expect(title.color, isNull);
    final west = labels.singleWhere((t) => t.text.contains('West'));
    expect(west.text, endsWith('!'));
    expect(west.font.bold, isTrue);
    expect(west.color?.argb, 0xff0000ff);
  });

  test('cell and row colors override column defaults on their own row', () {
    final result = _parse(
      r'\begin{tabular}{>{\bfseries\columncolor{yellow}}ll}'
      r'\rowcolor{green}A & B\\'
      r'\rowcolor{green}{\cellcolor{red}C} & D\\'
      r'E & F\end{tabular}',
    );
    for (final layout in [layoutFormula(result), _layout(toLatex(result))]) {
      final fills = layout.items.whereType<RectItem>().toList();
      final green = fills.where((r) => r.color?.argb == 0xff008000).toList();
      final red = fills.singleWhere((r) => r.color?.argb == 0xffff0000);
      final yellow = fills.singleWhere((r) => r.color?.argb == 0xffffff00);
      expect(green, hasLength(2));
      expect(green.first.width, closeTo(layout.box.width, 1e-8));
      expect(red.y, green.last.y);
      expect(yellow.y, greaterThan(red.y));
    }
  });

  test(
    'text column lookahead preserves inline math in first and later cells',
    () {
      for (final columns in [r'p{6em}l', r'l>{\bfseries}l', 'll']) {
        final layout = _layout(
          '\\begin{tabular}{$columns}'
          r'\ensuremath{x^2}&\ensuremath{x^2}\end{tabular}',
        );
        expect(
          layout.items.whereType<GlyphItem>(),
          hasLength(4),
          reason: columns,
        );
      }
    },
  );

  test(
    'a spanning row color overrides its own cell only and yields to cellcolor',
    () {
      final source = _parse(
        r'\begin{tabular}{lll}'
        r'\rowcolor{yellow}A&\multicolumn{2}{>{\rowcolor{red}}c}{B}\\'
        r'C&\multicolumn{2}{>{\rowcolor{red}}c}{\cellcolor{cyan}D}'
        r'\end{tabular}',
      );
      for (final layout in [layoutFormula(source), _layout(toLatex(source))]) {
        final fills = layout.items.whereType<RectItem>();
        final row = fills.singleWhere((r) => r.color?.argb == 0xffffff00);
        final span = fills.singleWhere((r) => r.color?.argb == 0xffff0000);
        final cell = fills.singleWhere((r) => r.color?.argb == 0xff00ffff);
        expect(row.width, closeTo(layout.box.width, 1e-8));
        expect(span.x, greaterThan(row.x));
        expect(span.width, closeTo(cell.width, 1e-8));
        expect(span.y, row.y);
        expect(cell.y, greaterThan(span.y));
      }
    },
  );

  for (final merged in [false, true]) {
    test(
      'a styled multirow respects its width and baselines (merged: $merged)',
      () {
        const style = r'>{\bfseries\color{blue}}';
        String source(String width, String label) {
          final tag = '\\multirow{2}{$width}{$label}';
          return merged
              ? '\\begin{tabular}{lll}\\multicolumn{2}{${style}c}{$tag}&A\\\\&&B\\end{tabular}'
              : '\\begin{tabular}{${style}ll}\\cellcolor{yellow}$tag &A\\\\&B\\end{tabular}';
        }

        final result = _parse(source('*', 'Tag'));
        for (final layout in [
          layoutFormula(result),
          _layout(toLatex(result)),
        ]) {
          final labels = layout.items.whereType<TextItem>();
          final tag = labels.singleWhere((t) => t.text == 'Tag');
          expect(tag.font.bold, isTrue);
          expect(tag.color?.argb, 0xff0000ff);
          expect(
            tag.y,
            greaterThan(labels.singleWhere((t) => t.text == 'A').y),
          );
          expect(tag.y, lessThan(labels.singleWhere((t) => t.text == 'B').y));
        }
        final labels = _layout(
          source('3em', 'West Gate'),
        ).items.whereType<TextItem>();
        final west = labels.singleWhere((t) => t.text == 'West');
        final gate = labels.singleWhere((t) => t.text == 'Gate');
        final neighbor = labels.singleWhere((t) => t.text == 'A');
        expect(west.y, lessThan(gate.y));
        for (final word in [west, gate]) {
          expect(word.x + word.width, lessThanOrEqualTo(neighbor.x));
          expect(word.font.bold, isTrue);
          expect(word.color?.argb, 0xff0000ff);
        }
      },
    );
  }

  test('a merged paragraph uses its own fill, text mode, width and suffix', () {
    final layout = _layout(
      r'\begin{array}{>{\columncolor{red}}ll}'
      r'\multicolumn{2}{>{\bfseries\color{blue}\columncolor{yellow}}p{3em}<{!}}'
      r'{A simple sentence wraps}\\ x & y\end{array}',
    );
    final yellow = layout.items.whereType<RectItem>().singleWhere(
      (r) => r.color?.argb == 0xffffff00,
    );
    expect(yellow.width, closeTo(layout.box.width, 1e-8));
    final lines = layout.items.whereType<TextItem>();
    expect(lines.map((t) => t.y).toSet().length, greaterThan(1));
    expect(lines.map((t) => t.text).join(), endsWith('!'));
    expect(lines.map((t) => t.font.bold), everyElement(isTrue));
    expect(lines.map((t) => t.color?.argb), everyElement(0xff0000ff));
  });

  test(
    'bbox padding and solid border dimensions survive layout and serialization',
    () {
      const content = r'{\text{Hello}}';
      final small = _layout(r'\bbox[2pt]' + content);
      final large = _layout(r'\bbox[8pt]' + content);
      expect(large.box.width - small.box.width, closeTo(1.2, 1e-8));
      expect(large.box.height - small.box.height, closeTo(.6, 1e-8));
      final result = _parse(
        r'\bbox[5pt,#fff0d3,border: 2pt solid navy]' + content,
      );
      final layout = layoutFormula(result);
      final border = layout.items.whereType<RectItem>().where(
        (i) => i.color?.argb == 0xff000080,
      );
      expect(border, hasLength(4));
      expect(border.first.height, closeTo(.2, 1e-8));
      expect(
        _layout(toLatex(result)).box.width,
        closeTo(layout.box.width, 1e-8),
      );
      expect(parseLatex(r'\bbox[border-radius:10px]{x}').hasErrors, isTrue);
    },
  );

  test('shadow and double frames reserve space in their layout boxes', () {
    final plain = _layout(r'\fbox{night}');
    final shadow = _layout(r'\shadowbox{night}');
    expect(shadow.box.width - plain.box.width, closeTo(.4, 1e-8));
    expect(shadow.box.depth - plain.box.depth, closeTo(.4, 1e-8));
    expect(shadow.items.whereType<RectItem>(), hasLength(6));
    final wider = _layout(r'\setlength{\shadowsize}{8pt}\shadowbox{night}');
    expect(wider.box.width - shadow.box.width, closeTo(.4, 1e-8));
    final doubleBox = _layout(r'\doublebox{night}');
    expect(doubleBox.items.whereType<RectItem>(), hasLength(8));
    expect(doubleBox.box.width, greaterThan(plain.box.width));
    for (final box in [shadow, doubleBox]) {
      for (final r in box.items.whereType<RectItem>()) {
        expect(r.x, greaterThanOrEqualTo(-1e-8));
        expect(r.y, greaterThanOrEqualTo(-box.box.height - 1e-8));
        expect(r.x + r.width, lessThanOrEqualTo(box.box.width + 1e-8));
        expect(r.y + r.height, lessThanOrEqualTo(box.box.depth + 1e-8));
      }
    }
  });
}
