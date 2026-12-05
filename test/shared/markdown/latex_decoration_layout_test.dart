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
