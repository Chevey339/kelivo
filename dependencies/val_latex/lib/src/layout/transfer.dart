import '../ast/values.dart';
import '../font/math_font.dart';
import '../font/path.dart';
import '../source/span.dart';
import 'box.dart';
import 'engine.dart';
import 'items.dart';

/// A layout as plain lists and numbers (fonts by name), cheap to send
/// between isolates; [decodeLayout] rebuilds it with the receiver's fonts,
/// so painters keep their per-font glyph caches.
List<Object?> encodeLayout(MathLayout layout) => [
  _box(layout.box),
  [
    for (final n in layout.equationNumbers) [_box(n.box), n.baseline, n.left],
  ],
  layout.rtl,
  layout.lineCount,
  layout.breakPoints,
];

/// Rebuilds a layout from [encodeLayout]; [fonts] resolves font names (a
/// name not found falls back to the first font).
MathLayout decodeLayout(List<Object?> data, List<MathFont> fonts) {
  final byName = {for (final f in fonts) f.name: f};
  MathFont font(Object? name) => byName[name] ?? fonts.first;
  return MathLayout(
    _unbox(data[0]! as List<Object?>, font),
    equationNumbers: [
      for (final n in data[1]! as List<Object?>)
        EquationNumber(
          _unbox((n! as List<Object?>)[0]! as List<Object?>, font),
          (n as List<Object?>)[1]! as double,
          left: n[2]! as bool,
        ),
    ],
    rtl: data[2]! as bool,
    lineCount: data[3]! as int,
    breakPoints: (data[4]! as List<Object?>).cast<double>(),
  );
}

List<Object?> _box(Box b) => [
  b.width,
  b.height,
  b.depth,
  b.italic,
  b.skew,
  [for (final i in b.items) _item(i)],
];

Box _unbox(List<Object?> d, MathFont Function(Object?) font) => Box(
  d[0]! as double,
  d[1]! as double,
  d[2]! as double,
  [for (final i in d[5]! as List<Object?>) _unitem(i! as List<Object?>, font)],
  italic: d[3]! as double,
  skew: d[4]! as double,
);

List<Object?> _info(ItemInfo i) => [
  i.span?.start,
  i.span?.end,
  i.nodeId,
  i.classes,
  i.link,
  i.island,
];

ItemInfo _uninfo(List<Object?> d) => ItemInfo(
  span: d[0] == null ? null : SourceSpan(d[0]! as int, d[1]! as int),
  nodeId: d[2] as String?,
  classes: (d[3]! as List<Object?>).cast<String>(),
  link: d[4] as String?,
  island: d[5] as int?,
);

List<Object?> _commands(List<PathCommand> cs) => [
  for (final c in cs)
    switch (c) {
      MoveTo(:final x, :final y) => [0, x, y],
      LineTo(:final x, :final y) => [1, x, y],
      QuadTo() => [2, c.cx, c.cy, c.x, c.y],
      CubicTo() => [3, c.c1x, c.c1y, c.c2x, c.c2y, c.x, c.y],
      ClosePath() => const [4],
    },
];

List<PathCommand> _uncommands(List<Object?> d) => [
  for (final c in d.cast<List<Object?>>())
    switch (c[0]) {
      0 => MoveTo(c[1]! as double, c[2]! as double),
      1 => LineTo(c[1]! as double, c[2]! as double),
      2 => QuadTo(
        c[1]! as double,
        c[2]! as double,
        c[3]! as double,
        c[4]! as double,
      ),
      3 => CubicTo(
        c[1]! as double,
        c[2]! as double,
        c[3]! as double,
        c[4]! as double,
        c[5]! as double,
        c[6]! as double,
      ),
      _ => const ClosePath(),
    },
];

List<Object?> _glyph(GlyphItem g) => [
  0,
  g.font.name,
  g.glyph,
  g.x,
  g.y,
  g.size,
  g.mirrorable,
  g.flipped,
  g.color?.argb,
  _info(g.info),
];

GlyphItem _unglyph(List<Object?> d, MathFont Function(Object?) font) =>
    GlyphItem(
      font(d[1]),
      d[2]! as int,
      d[3]! as double,
      d[4]! as double,
      d[5]! as double,
      mirrorable: d[6]! as bool,
      flipped: d[7]! as bool,
      color: d[8] == null ? null : LatexColor(d[8]! as int),
      info: _uninfo(d[9]! as List<Object?>),
    );

List<Object?> _item(DisplayItem i) {
  final color = i.color?.argb;
  final info = _info(i.info);
  return switch (i) {
    GlyphItem() => _glyph(i),
    RectItem() => [1, i.x, i.y, i.width, i.height, color, info],
    LineItem() => [
      2,
      i.x1,
      i.y1,
      i.x2,
      i.y2,
      i.thickness,
      i.dashed,
      color,
      info,
    ],
    PathItem() => [
      3,
      _commands(i.commands),
      i.stroke,
      i.fill,
      color,
      info,
      switch (i.source) {
        null => null,
        final g => [g.font.name, g.glyph, _affine(g.transform)],
      },
    ],
    TextItem() => [
      4,
      i.text,
      i.font.family.index,
      i.font.bold,
      i.font.italic,
      i.font.smallCaps,
      i.font.slanted,
      i.x,
      i.y,
      i.size,
      i.width,
      i.glyphs == null ? null : [for (final g in i.glyphs!) _item(g)],
      i.rtl,
      color,
      info,
      i.reflected,
    ],
    ImageItem() => [
      5,
      i.source,
      i.x,
      i.y,
      i.width,
      i.height,
      i.alt,
      color,
      info,
      i.reflected,
    ],
    FillItem() => [
      6,
      _commands(i.commands),
      _fill(i.fill),
      i.clip == null ? null : _commands(i.clip!),
      color,
      info,
    ],
    CompositeItem() => [
      7,
      [for (final b in i.backdrop) _item(b)],
      [for (final s in i.source) _item(s)],
      i.mode.index,
      color,
      info,
    ],
  };
}

List<Object?> _affine(Affine m) => [m.a, m.b, m.c, m.d, m.e, m.f];

Affine _unaffine(List<Object?> d) => Affine(
  d[0]! as double,
  d[1]! as double,
  d[2]! as double,
  d[3]! as double,
  d[4]! as double,
  d[5]! as double,
);

List<Object?> _stops(List<ColorStop> stops) => [
  for (final (o, c) in stops) [o, c?.argb],
];

List<ColorStop> _unstops(List<Object?> d) => [
  for (final s in d.cast<List<Object?>>())
    (s[0]! as double, s[1] == null ? null : LatexColor(s[1]! as int)),
];

List<Object?> _fill(Fill f) => switch (f) {
  SolidFill(:final color) => [0, color?.argb],
  LinearFill() => [
    1,
    f.x0,
    f.y0,
    f.x1,
    f.y1,
    _stops(f.stops),
    f.extend.index,
    _affine(f.transform),
  ],
  SweepFill() => [
    3,
    f.cx,
    f.cy,
    f.startAngle,
    f.endAngle,
    _stops(f.stops),
    f.extend.index,
    _affine(f.transform),
  ],
  RadialFill() => [
    2,
    f.x0,
    f.y0,
    f.r0,
    f.x1,
    f.y1,
    f.r1,
    _stops(f.stops),
    f.extend.index,
    _affine(f.transform),
  ],
};

Fill _unfill(List<Object?> d) => switch (d[0]) {
  0 => SolidFill(d[1] == null ? null : LatexColor(d[1]! as int)),
  1 => LinearFill(
    d[1]! as double,
    d[2]! as double,
    d[3]! as double,
    d[4]! as double,
    _unstops(d[5]! as List<Object?>),
    extend: GradientExtend.values[d[6]! as int],
    transform: _unaffine(d[7]! as List<Object?>),
  ),
  3 => SweepFill(
    d[1]! as double,
    d[2]! as double,
    d[3]! as double,
    d[4]! as double,
    _unstops(d[5]! as List<Object?>),
    extend: GradientExtend.values[d[6]! as int],
    transform: _unaffine(d[7]! as List<Object?>),
  ),
  _ => RadialFill(
    d[1]! as double,
    d[2]! as double,
    d[3]! as double,
    d[4]! as double,
    d[5]! as double,
    d[6]! as double,
    _unstops(d[7]! as List<Object?>),
    extend: GradientExtend.values[d[8]! as int],
    transform: _unaffine(d[9]! as List<Object?>),
  ),
};

DisplayItem _unitem(List<Object?> d, MathFont Function(Object?) font) {
  LatexColor? color(int at) => d[at] == null ? null : LatexColor(d[at]! as int);
  ItemInfo info(int at) => _uninfo(d[at]! as List<Object?>);
  return switch (d[0]) {
    0 => _unglyph(d, font),
    1 => RectItem(
      d[1]! as double,
      d[2]! as double,
      d[3]! as double,
      d[4]! as double,
      color: color(5),
      info: info(6),
    ),
    2 => LineItem(
      d[1]! as double,
      d[2]! as double,
      d[3]! as double,
      d[4]! as double,
      d[5]! as double,
      dashed: d[6]! as bool,
      color: color(7),
      info: info(8),
    ),
    3 => PathItem(
      _uncommands(d[1]! as List<Object?>),
      stroke: d[2] as double?,
      fill: d[3]! as bool,
      source: switch (d[6] as List<Object?>?) {
        null => null,
        final g => GlyphSource(
          font(g[0]),
          g[1]! as int,
          _unaffine(g[2]! as List<Object?>),
        ),
      },
      color: color(4),
      info: info(5),
    ),
    4 => TextItem(
      d[1]! as String,
      TextFont(
        family: TextFamily.values[d[2]! as int],
        bold: d[3]! as bool,
        italic: d[4]! as bool,
        smallCaps: d[5]! as bool,
        slanted: d[6]! as bool,
      ),
      d[7]! as double,
      d[8]! as double,
      d[9]! as double,
      d[10]! as double,
      glyphs: d[11] == null
          ? null
          : [
              for (final g in d[11]! as List<Object?>)
                _unitem(g! as List<Object?>, font),
            ],
      rtl: d[12] as bool?,
      reflected: d[15]! as bool,
      color: color(13),
      info: info(14),
    ),
    6 => FillItem(
      _uncommands(d[1]! as List<Object?>),
      _unfill(d[2]! as List<Object?>),
      clip: d[3] == null ? null : _uncommands(d[3]! as List<Object?>),
      color: color(4),
      info: info(5),
    ),
    7 => CompositeItem(
      [
        for (final b in d[1]! as List<Object?>)
          _unitem(b! as List<Object?>, font),
      ],
      [
        for (final x in d[2]! as List<Object?>)
          _unitem(x! as List<Object?>, font),
      ],
      CompositeMode.values[d[3]! as int],
      color: color(4),
      info: info(5),
    ),
    _ => ImageItem(
      d[1]! as String,
      d[2]! as double,
      d[3]! as double,
      d[4]! as double,
      d[5]! as double,
      alt: d[6] as String?,
      reflected: d[9]! as bool,
      info: info(8),
    ),
  };
}
