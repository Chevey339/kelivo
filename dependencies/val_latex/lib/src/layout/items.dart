import '../ast/values.dart';
import '../font/math_font.dart';
import '../font/path.dart';
import '../source/span.dart';

/// Metadata every painted item carries back to the source.
final class ItemInfo {
  /// Creates metadata.
  const ItemInfo({
    this.span,
    String? nodeId,
    this.classes = const [],
    this.link,
    this.island,
  }) : _nodeId = nodeId;

  /// Metadata whose [nodeId] is computed by [nodeId] when first read:
  /// numbering every node of a formula costs more than laying it out, and
  /// most items are never asked for their id.
  ItemInfo.deferred({this.span, required String? Function() nodeId})
    : _nodeId = _DeferredId(nodeId),
      classes = const [],
      link = null,
      island = null;

  const ItemInfo._copy(
    this.span,
    this._nodeId,
    this.classes,
    this.link,
    this.island,
  );

  /// No metadata.
  static const none = ItemInfo();

  /// Source span of the node that produced the item.
  final SourceSpan? span;

  /// Stable id of that node (see `ParseResult.idOf`).
  String? get nodeId => switch (_nodeId) {
    final _DeferredId d => d.value,
    final id => id as String?,
  };

  /// A [String], a [_DeferredId] or null.
  final Object? _nodeId;

  /// `\htmlClass` / `\class` names in effect.
  final List<String> classes;

  /// `\href` target in effect.
  final String? link;

  /// Items sharing an island id keep their left-to-right order when a
  /// formula is mirrored for right-to-left math (numbers, Latin names).
  final int? island;

  /// A copy with more classes or a link.
  ItemInfo wrap({String? addClass, String? link}) => ItemInfo._copy(
    span,
    _nodeId,
    addClass == null ? classes : [...classes, addClass],
    link ?? this.link,
    island,
  );

  /// A copy in island [id].
  ItemInfo inIsland(int id) => ItemInfo._copy(span, _nodeId, classes, link, id);

  /// A copy for another [span] of the same node.
  ItemInfo withSpan(SourceSpan span) =>
      ItemInfo._copy(span, _nodeId, classes, link, island);
}

/// A node id computed once, when first asked for.
final class _DeferredId {
  _DeferredId(this._compute);

  String? Function()? _compute;
  String? _value;

  String? get value {
    final compute = _compute;
    if (compute != null) {
      _value = compute();
      _compute = null;
    }
    return _value;
  }
}

/// Something to paint. Coordinates are in em of the base font size, x to
/// the right, y down, origin on the formula's baseline at its left edge.
sealed class DisplayItem {
  const DisplayItem(this.color, this.info);

  /// Colour; null means the renderer's current colour.
  final LatexColor? color;

  /// Source metadata.
  final ItemInfo info;

  /// This item moved by ([dx], [dy]).
  DisplayItem translate(double dx, double dy);

  /// This item with [color] if it has none yet, and extra metadata.
  DisplayItem decorate({LatexColor? color, String? addClass, String? link});
}

/// A glyph of a math font, drawn from its outline.
final class GlyphItem extends DisplayItem {
  /// Creates a glyph.
  const GlyphItem(
    this.font,
    this.glyph,
    this.x,
    this.y,
    this.size, {
    this.mirrorable = false,
    this.flipped = false,
    LatexColor? color,
    ItemInfo info = ItemInfo.none,
  }) : super(color, info);

  /// The font.
  final MathFont font;

  /// Glyph id.
  final int glyph;

  /// Left of the glyph origin.
  final double x;

  /// Baseline.
  final double y;

  /// Scale: 1 = base font size.
  final double size;

  /// Whether the glyph has a direction (delimiters, radicals, ∑, arrows,
  /// `<`…) and is drawn mirrored in right-to-left math.
  final bool mirrorable;

  /// Draw mirrored left-to-right: the outline is reflected about the
  /// middle of the glyph's advance.
  final bool flipped;

  /// The outline in font units, y up. To paint: scale by
  /// `size / font.unitsPerEm`, flip y, and move to ([x], [y]); when
  /// [flipped], also reflect x within the advance
  /// (`x' = advance - x`).
  GlyphPath get outline => font.outline(glyph);

  /// The glyph's advance in em at [size].
  double get advance => font.metrics(glyph).advance * size;

  /// A copy with different mirroring.
  GlyphItem withFlip({required bool flipped, double? x}) => GlyphItem(
    font,
    glyph,
    x ?? this.x,
    y,
    size,
    mirrorable: mirrorable,
    flipped: flipped,
    color: color,
    info: info,
  );

  @override
  GlyphItem translate(double dx, double dy) => GlyphItem(
    font,
    glyph,
    x + dx,
    y + dy,
    size,
    mirrorable: mirrorable,
    flipped: flipped,
    color: color,
    info: info,
  );

  @override
  GlyphItem decorate({LatexColor? color, String? addClass, String? link}) =>
      GlyphItem(
        font,
        glyph,
        x,
        y,
        size,
        mirrorable: mirrorable,
        flipped: flipped,
        color: this.color ?? color,
        info: info.wrap(addClass: addClass, link: link),
      );
}

/// A filled rectangle (fraction bars, radical overbars, rules, table lines).
final class RectItem extends DisplayItem {
  /// Creates a rectangle.
  const RectItem(
    this.x,
    this.y,
    this.width,
    this.height, {
    LatexColor? color,
    ItemInfo info = ItemInfo.none,
  }) : super(color, info);

  /// Left.
  final double x;

  /// Top.
  final double y;

  /// Width.
  final double width;

  /// Height.
  final double height;

  @override
  RectItem translate(double dx, double dy) =>
      RectItem(x + dx, y + dy, width, height, color: color, info: info);

  @override
  RectItem decorate({LatexColor? color, String? addClass, String? link}) =>
      RectItem(
        x,
        y,
        width,
        height,
        color: this.color ?? color,
        info: info.wrap(addClass: addClass, link: link),
      );
}

/// A stroked straight line (strikes, dashed table rules).
final class LineItem extends DisplayItem {
  /// Creates a line.
  const LineItem(
    this.x1,
    this.y1,
    this.x2,
    this.y2,
    this.thickness, {
    this.dashed = false,
    LatexColor? color,
    ItemInfo info = ItemInfo.none,
  }) : super(color, info);

  /// Start x.
  final double x1;

  /// Start y.
  final double y1;

  /// End x.
  final double x2;

  /// End y.
  final double y2;

  /// Stroke width.
  final double thickness;

  /// Dashed.
  final bool dashed;

  @override
  LineItem translate(double dx, double dy) => LineItem(
    x1 + dx,
    y1 + dy,
    x2 + dx,
    y2 + dy,
    thickness,
    dashed: dashed,
    color: color,
    info: info,
  );

  @override
  LineItem decorate({LatexColor? color, String? addClass, String? link}) =>
      LineItem(
        x1,
        y1,
        x2,
        y2,
        thickness,
        dashed: dashed,
        color: this.color ?? color,
        info: info.wrap(addClass: addClass, link: link),
      );
}

/// A general path (circles, rounded boxes, angle marks), already in item
/// coordinates (em, y down).
final class PathItem extends DisplayItem {
  /// Creates a path.
  const PathItem(
    this.commands, {
    this.stroke,
    this.fill = false,
    this.source,
    LatexColor? color,
    ItemInfo info = ItemInfo.none,
  }) : super(color, info);

  /// A glyph's outline under [source]'s transform (a turned, reflected,
  /// scaled or stretched letter), filled; [source] is kept so a renderer
  /// that draws glyphs itself can draw the glyph rather than the path.
  PathItem.glyph(
    GlyphSource this.source, {
    LatexColor? color,
    ItemInfo info = ItemInfo.none,
  }) : commands = source.transform.path(
         source.font.outline(source.glyph).commands,
       ),
       stroke = null,
       fill = true,
       super(color, info);

  /// The glyph this path is the outline of, when it is exactly one filled
  /// glyph outline; null for anything drawn. Either may be drawn: they
  /// are the same shape.
  final GlyphSource? source;

  /// Commands, y down.
  final List<PathCommand> commands;

  /// Stroke width, or null for no stroke.
  final double? stroke;

  /// Whether the path is filled.
  final bool fill;

  @override
  PathItem translate(double dx, double dy) => PathItem(
    [for (final c in commands) _move(c, dx, dy)],
    stroke: stroke,
    fill: fill,
    source: source?.moved(dx, dy),
    color: color,
    info: info,
  );

  static PathCommand _move(PathCommand c, double dx, double dy) => switch (c) {
    MoveTo(:final x, :final y) => MoveTo(x + dx, y + dy),
    LineTo(:final x, :final y) => LineTo(x + dx, y + dy),
    QuadTo() => QuadTo(c.cx + dx, c.cy + dy, c.x + dx, c.y + dy),
    CubicTo() => CubicTo(
      c.c1x + dx,
      c.c1y + dy,
      c.c2x + dx,
      c.c2y + dy,
      c.x + dx,
      c.y + dy,
    ),
    ClosePath() => c,
  };

  @override
  PathItem decorate({LatexColor? color, String? addClass, String? link}) =>
      PathItem(
        commands,
        stroke: stroke,
        fill: fill,
        source: source,
        color: this.color ?? color,
        info: info.wrap(addClass: addClass, link: link),
      );
}

/// A glyph placed by an arbitrary affine map: [transform] takes its
/// outline from font units (y up) to the item's em space (y down).
final class GlyphSource {
  /// Creates a source.
  const GlyphSource(this.font, this.glyph, this.transform);

  /// The font.
  final MathFont font;

  /// Glyph id.
  final int glyph;

  /// Font units to em.
  final Affine transform;

  /// The same glyph moved by ([dx], [dy]) em.
  GlyphSource moved(double dx, double dy) =>
      GlyphSource(font, glyph, transform.moved(dx, dy));

  /// The same glyph with [outer] applied after its transform.
  GlyphSource mapped(Affine outer) =>
      GlyphSource(font, glyph, outer.times(transform));
}

/// Font request for a text run.
final class TextFont {
  /// Creates a text font request.
  const TextFont({
    this.family = TextFamily.roman,
    this.bold = false,
    this.italic = false,
    this.smallCaps = false,
    this.slanted = false,
  });

  /// Default roman text.
  static const roman = TextFont();

  /// Family.
  final TextFamily family;

  /// Bold weight.
  final bool bold;

  /// Italic or slanted.
  final bool italic;

  /// Small capitals.
  final bool smallCaps;

  /// Slanted (`\textsl`): the upright face sheared by [slant] — renderers
  /// apply the shear around the run's baseline.
  final bool slanted;

  /// The shear of [slanted] text: x moves by this much per unit of
  /// height (Computer Modern's slanted fonts lean about 9.5°).
  static const slant = 1 / 6;

  /// A copy with changes.
  TextFont copyWith({
    TextFamily? family,
    bool? bold,
    bool? italic,
    bool? smallCaps,
    bool? slanted,
  }) => TextFont(
    family: family ?? this.family,
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    smallCaps: smallCaps ?? this.smallCaps,
    slanted: slanted ?? this.slanted,
  );

  @override
  bool operator ==(Object other) =>
      other is TextFont &&
      other.family == family &&
      other.bold == bold &&
      other.italic == italic &&
      other.smallCaps == smallCaps &&
      other.slanted == slanted;

  @override
  int get hashCode => Object.hash(family, bold, italic, smallCaps, slanted);

  @override
  String toString() =>
      '${family.name}${bold ? '+bold' : ''}${italic ? '+italic' : ''}'
      '${smallCaps ? '+sc' : ''}${slanted ? '+slanted' : ''}';
}

/// Text font families.
enum TextFamily {
  /// Serif (`\textrm`).
  roman,

  /// Sans serif (`\textsf`).
  sans,

  /// Monospace (`\texttt`, `\verb`).
  mono,
}

/// A run of text, shaped by the renderer's text engine (or by the core's
/// fallback, which then also supplies [glyphs]).
final class TextItem extends DisplayItem {
  /// Creates a text run.
  const TextItem(
    this.text,
    this.font,
    this.x,
    this.y,
    this.size,
    this.width, {
    this.glyphs,
    this.rtl,
    this.reflected = false,
    LatexColor? color,
    ItemInfo info = ItemInfo.none,
  }) : super(color, info);

  /// Drawn mirrored left to right about the middle of its width
  /// (`\reflectbox`).
  final bool reflected;

  /// A copy mirrored or not, at [x] when given.
  TextItem withReflected(bool reflected, {double? x}) => TextItem(
    text,
    font,
    x ?? this.x,
    y,
    size,
    width,
    glyphs: glyphs,
    rtl: rtl,
    reflected: reflected,
    color: color,
    info: info,
  );

  /// Base direction of the run's paragraph: true right-to-left, false
  /// left-to-right, null from its first strong character
  /// ([LayoutOptions.textDirection]).
  final bool? rtl;

  /// The text.
  final String text;

  /// Requested font.
  final TextFont font;

  /// Left.
  final double x;

  /// Baseline.
  final double y;

  /// Scale: 1 = base font size.
  final double size;

  /// Measured width.
  final double width;

  /// What the pure-Dart shaper drew for the run, positioned relative to
  /// its origin: glyphs, and for colour fonts (emoji) [FillItem]s and
  /// [ImageItem]s; null when the host shaper measured the run.
  final List<DisplayItem>? glyphs;

  @override
  TextItem translate(double dx, double dy) => TextItem(
    text,
    font,
    x + dx,
    y + dy,
    size,
    width,
    glyphs: glyphs,
    rtl: rtl,
    reflected: reflected,
    color: color,
    info: info,
  );

  @override
  TextItem decorate({LatexColor? color, String? addClass, String? link}) =>
      TextItem(
        text,
        font,
        x,
        y,
        size,
        width,
        glyphs: glyphs,
        rtl: rtl,
        reflected: reflected,
        color: this.color ?? color,
        info: info.wrap(addClass: addClass, link: link),
      );
}

/// An image (`\includegraphics`).
final class ImageItem extends DisplayItem {
  /// Creates an image.
  const ImageItem(
    this.source,
    this.x,
    this.y,
    this.width,
    this.height, {
    this.alt,
    this.reflected = false,
    ItemInfo info = ItemInfo.none,
  }) : super(null, info);

  /// Drawn mirrored left to right (`\reflectbox`).
  final bool reflected;

  /// A copy mirrored or not, at [x] when given.
  ImageItem withReflected(bool reflected, {double? x}) => ImageItem(
    source,
    x ?? this.x,
    y,
    width,
    height,
    alt: alt,
    reflected: reflected,
    info: info,
  );

  /// URL.
  final String source;

  /// Left.
  final double x;

  /// Top.
  final double y;

  /// Width.
  final double width;

  /// Height.
  final double height;

  /// Alternative text.
  final String? alt;

  @override
  ImageItem translate(double dx, double dy) => ImageItem(
    source,
    x + dx,
    y + dy,
    width,
    height,
    alt: alt,
    reflected: reflected,
    info: info,
  );

  @override
  ImageItem decorate({LatexColor? color, String? addClass, String? link}) =>
      ImageItem(
        source,
        x,
        y,
        width,
        height,
        alt: alt,
        reflected: reflected,
        info: info.wrap(addClass: addClass, link: link),
      );
}

/// An affine map (x, y) → (a·x + c·y + e, b·x + d·y + f).
final class Affine {
  /// Creates a map.
  const Affine(this.a, this.b, this.c, this.d, this.e, this.f);

  /// The identity.
  static const identity = Affine(1, 0, 0, 1, 0, 0);

  /// Coefficients.
  final double a, b, c, d, e, f;

  /// The image of ([x], [y]).
  (double, double) apply(double x, double y) =>
      (a * x + c * y + e, b * x + d * y + f);

  /// This map after [inner]: `this(inner(p))`.
  Affine times(Affine inner) => Affine(
    a * inner.a + c * inner.b,
    b * inner.a + d * inner.b,
    a * inner.c + c * inner.d,
    b * inner.c + d * inner.d,
    a * inner.e + c * inner.f + e,
    b * inner.e + d * inner.f + f,
  );

  /// This map, then a move by ([dx], [dy]).
  Affine moved(double dx, double dy) => Affine(a, b, c, d, e + dx, f + dy);

  /// The path commands mapped.
  List<PathCommand> path(List<PathCommand> commands) => [
    for (final cmd in commands)
      switch (cmd) {
        MoveTo(:final x, :final y) => () {
          final (u, v) = apply(x, y);
          return MoveTo(u, v);
        }(),
        LineTo(:final x, :final y) => () {
          final (u, v) = apply(x, y);
          return LineTo(u, v);
        }(),
        QuadTo() => () {
          final (cx, cy) = apply(cmd.cx, cmd.cy);
          final (u, v) = apply(cmd.x, cmd.y);
          return QuadTo(cx, cy, u, v);
        }(),
        CubicTo() => () {
          final (ax, ay) = apply(cmd.c1x, cmd.c1y);
          final (bx, by) = apply(cmd.c2x, cmd.c2y);
          final (u, v) = apply(cmd.x, cmd.y);
          return CubicTo(ax, ay, bx, by, u, v);
        }(),
        ClosePath() => cmd,
      },
  ];

  @override
  bool operator ==(Object other) =>
      other is Affine &&
      other.a == a &&
      other.b == b &&
      other.c == c &&
      other.d == d &&
      other.e == e &&
      other.f == f;

  @override
  int get hashCode => Object.hash(a, b, c, d, e, f);
}

/// How a gradient continues past its ends.
enum GradientExtend {
  /// The end colours continue.
  pad,

  /// The gradient repeats.
  repeat,

  /// The gradient repeats, mirrored every other time.
  reflect,
}

/// One colour stop of a gradient; a null colour is the current colour.
typedef ColorStop = (double offset, LatexColor? color);

/// How a [FillItem] is painted.
sealed class Fill {
  const Fill();
}

/// One colour (null: the item's colour, or the current colour).
final class SolidFill extends Fill {
  /// Creates a solid fill.
  const SolidFill([this.color]);

  /// The colour.
  final LatexColor? color;
}

/// A linear gradient from ([x0], [y0]) to ([x1], [y1]) in gradient space,
/// which [transform] maps to item coordinates.
final class LinearFill extends Fill {
  /// Creates a linear gradient.
  const LinearFill(
    this.x0,
    this.y0,
    this.x1,
    this.y1,
    this.stops, {
    this.extend = GradientExtend.pad,
    this.transform = Affine.identity,
  });

  /// Start and end points.
  final double x0, y0, x1, y1;

  /// Stops, offsets from 0 (start) to 1 (end), ascending.
  final List<ColorStop> stops;

  /// Beyond the ends.
  final GradientExtend extend;

  /// Gradient space to item coordinates.
  final Affine transform;
}

/// A two-circle radial gradient in gradient space, which [transform] maps
/// to item coordinates.
final class RadialFill extends Fill {
  /// Creates a radial gradient.
  const RadialFill(
    this.x0,
    this.y0,
    this.r0,
    this.x1,
    this.y1,
    this.r1,
    this.stops, {
    this.extend = GradientExtend.pad,
    this.transform = Affine.identity,
  });

  /// Start circle.
  final double x0, y0, r0;

  /// End circle.
  final double x1, y1, r1;

  /// Stops, offsets from 0 (start circle) to 1 (end circle), ascending.
  final List<ColorStop> stops;

  /// Beyond the circles.
  final GradientExtend extend;

  /// Gradient space to item coordinates.
  final Affine transform;
}

/// A sweep (conic) gradient around ([cx], [cy]) in gradient space, from
/// [startAngle] to [endAngle] (radians, counter-clockwise from +x with
/// y up, as in fonts), which [transform] maps to item coordinates.
final class SweepFill extends Fill {
  /// Creates a sweep gradient.
  const SweepFill(
    this.cx,
    this.cy,
    this.startAngle,
    this.endAngle,
    this.stops, {
    this.extend = GradientExtend.pad,
    this.transform = Affine.identity,
  });

  /// Centre.
  final double cx, cy;

  /// Where the colour line starts and ends, in radians.
  final double startAngle, endAngle;

  /// Stops, offsets from 0 (start angle) to 1 (end angle), ascending.
  final List<ColorStop> stops;

  /// Beyond the ends.
  final GradientExtend extend;

  /// Gradient space to item coordinates.
  final Affine transform;
}

/// A filled path (y down, em), optionally clipped to [clip]: colour-font
/// glyphs (COLR) are made of these.
final class FillItem extends DisplayItem {
  /// Creates a fill.
  const FillItem(
    this.commands,
    this.fill, {
    this.clip,
    LatexColor? color,
    ItemInfo info = ItemInfo.none,
  }) : super(color, info);

  /// The area to fill.
  final List<PathCommand> commands;

  /// Its paint.
  final Fill fill;

  /// Only the part inside this path is painted.
  final List<PathCommand>? clip;

  /// A copy with every coordinate (paths and gradient) mapped by [m].
  FillItem mapped(Affine m) => FillItem(
    m.path(commands),
    switch (fill) {
      SolidFill() => fill,
      final LinearFill g => LinearFill(
        g.x0,
        g.y0,
        g.x1,
        g.y1,
        g.stops,
        extend: g.extend,
        transform: m.times(g.transform),
      ),
      final RadialFill g => RadialFill(
        g.x0,
        g.y0,
        g.r0,
        g.x1,
        g.y1,
        g.r1,
        g.stops,
        extend: g.extend,
        transform: m.times(g.transform),
      ),
      final SweepFill g => SweepFill(
        g.cx,
        g.cy,
        g.startAngle,
        g.endAngle,
        g.stops,
        extend: g.extend,
        transform: m.times(g.transform),
      ),
    },
    clip: clip == null ? null : m.path(clip!),
    color: color,
    info: info,
  );

  @override
  FillItem translate(double dx, double dy) =>
      mapped(Affine(1, 0, 0, 1, dx, dy));

  @override
  FillItem decorate({LatexColor? color, String? addClass, String? link}) =>
      FillItem(
        commands,
        fill,
        clip: clip,
        color: this.color ?? color,
        info: info.wrap(addClass: addClass, link: link),
      );
}

/// How a [CompositeItem]'s source combines with its backdrop: the
/// Porter-Duff operators and the blend modes of CSS compositing, in the
/// order of COLR v1's CompositeMode.
enum CompositeMode {
  /// Nothing.
  clear,

  /// The source only.
  src,

  /// The backdrop only.
  dest,

  /// The source over the backdrop.
  srcOver,

  /// The backdrop over the source.
  destOver,

  /// The source where the backdrop is.
  srcIn,

  /// The backdrop where the source is.
  destIn,

  /// The source where the backdrop is not.
  srcOut,

  /// The backdrop where the source is not.
  destOut,

  /// The source where the backdrop is, over the backdrop.
  srcAtop,

  /// The backdrop where the source is, over the source.
  destAtop,

  /// Each where the other is not.
  xor,

  /// The sum of both.
  plus,

  /// Blend modes (source over, its colour blended with the backdrop's).
  screen,

  /// See [screen].
  overlay,

  /// See [screen].
  darken,

  /// See [screen].
  lighten,

  /// See [screen].
  colorDodge,

  /// See [screen].
  colorBurn,

  /// See [screen].
  hardLight,

  /// See [screen].
  softLight,

  /// See [screen].
  difference,

  /// See [screen].
  exclusion,

  /// See [screen].
  multiply,

  /// The non-separable blend modes.
  hue,

  /// See [hue].
  saturation,

  /// See [hue].
  color,

  /// See [hue].
  luminosity,
}

/// Two groups of items composited: [source] onto [backdrop] by [mode],
/// the result over what is below (COLR v1 PaintComposite).
final class CompositeItem extends DisplayItem {
  /// Creates a composite.
  const CompositeItem(
    this.backdrop,
    this.source,
    this.mode, {
    LatexColor? color,
    ItemInfo info = ItemInfo.none,
  }) : super(color, info);

  /// What is composited onto.
  final List<DisplayItem> backdrop;

  /// What is composited.
  final List<DisplayItem> source;

  /// How.
  final CompositeMode mode;

  /// This composite with [f] applied to every item of both groups.
  CompositeItem map(DisplayItem Function(DisplayItem) f) => CompositeItem(
    [for (final i in backdrop) f(i)],
    [for (final i in source) f(i)],
    mode,
    color: color,
    info: info,
  );

  @override
  CompositeItem translate(double dx, double dy) =>
      map((i) => i.translate(dx, dy));

  @override
  CompositeItem decorate({LatexColor? color, String? addClass, String? link}) =>
      CompositeItem(
        [
          for (final i in backdrop)
            i.decorate(color: color, addClass: addClass, link: link),
        ],
        [
          for (final i in source)
            i.decorate(color: color, addClass: addClass, link: link),
        ],
        mode,
        color: this.color ?? color,
        info: info.wrap(addClass: addClass, link: link),
      );
}
