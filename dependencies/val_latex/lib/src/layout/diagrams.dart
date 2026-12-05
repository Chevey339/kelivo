part of 'engine.dart';

// tikz-cd diagrams and bussproofs proof trees. Lengths follow the
// packages: tikz-cd's cells have an inner sep of 1ex by 0.85ex, labels
// 0.5ex and are in script style; bussproofs puts .2in between premises
// and lets its lines overhang by 4pt.

/// A point, y down.
typedef _Pt = (double, double);

_Pt _add(_Pt a, _Pt b) => (a.$1 + b.$1, a.$2 + b.$2);
_Pt _sub(_Pt a, _Pt b) => (a.$1 - b.$1, a.$2 - b.$2);
_Pt _mul(_Pt a, double k) => (a.$1 * k, a.$2 * k);
double _len(_Pt a) => math.sqrt(a.$1 * a.$1 + a.$2 * a.$2);
_Pt _unit(_Pt a) {
  final l = _len(a);
  return l == 0 ? (1, 0) : (a.$1 / l, a.$2 / l);
}

/// The left normal of a direction, y down (TikZ's `auto` side).
_Pt _left(_Pt d) => (d.$2, -d.$1);

/// A rectangle: left, top, right, bottom.
typedef _Rect = (double, double, double, double);

/// A cubic Bézier.
final class _Curve {
  const _Curve(this.p0, this.p1, this.p2, this.p3);
  final _Pt p0, p1, p2, p3;

  _Pt at(double t) {
    final u = 1 - t;
    final a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t;
    return (
      a * p0.$1 + b * p1.$1 + c * p2.$1 + d * p3.$1,
      a * p0.$2 + b * p1.$2 + c * p2.$2 + d * p3.$2,
    );
  }

  _Pt tangent(double t) {
    final u = 1 - t;
    final d = _add(
      _add(_mul(_sub(p1, p0), 3 * u * u), _mul(_sub(p2, p1), 6 * u * t)),
      _mul(_sub(p3, p2), 3 * t * t),
    );
    return _len(d) < 1e-9 ? _unit(_sub(p3, p0)) : _unit(d);
  }

  bool get straight =>
      _len(_sub(p1, _add(p0, _mul(_sub(p3, p0), 1 / 3)))) < 1e-9;

  /// Points along the curve (two for a straight line).
  List<_Pt> flatten() {
    if (straight) return [p0, p3];
    const n = 40;
    return [for (var i = 0; i <= n; i++) at(i / n)];
  }

  /// This curve moved by [d].
  _Curve shifted(_Pt d) =>
      _Curve(_add(p0, d), _add(p1, d), _add(p2, d), _add(p3, d));
}

/// Where the ray from [c] in direction [d] leaves rectangle [r] (which
/// contains [c]).
_Pt _border(_Pt c, _Pt d, _Rect r) {
  var t = double.infinity;
  if (d.$1 > 1e-9) t = math.min(t, (r.$3 - c.$1) / d.$1);
  if (d.$1 < -1e-9) t = math.min(t, (r.$1 - c.$1) / d.$1);
  if (d.$2 > 1e-9) t = math.min(t, (r.$4 - c.$2) / d.$2);
  if (d.$2 < -1e-9) t = math.min(t, (r.$2 - c.$2) / d.$2);
  if (!t.isFinite || t < 0) t = 0;
  return _add(c, _mul(d, t));
}

/// Pieces of a polyline [points] left after removing the stretches inside
/// [cuts] (rectangles) and within [discs] (centre, radius).
List<List<_Pt>> _cutPolyline(
  List<_Pt> points,
  List<_Rect> cuts,
  List<(_Pt, double)> discs,
) {
  if (cuts.isEmpty && discs.isEmpty) return [points];
  bool removed(_Pt p) {
    for (final r in cuts) {
      if (p.$1 > r.$1 && p.$1 < r.$3 && p.$2 > r.$2 && p.$2 < r.$4) {
        return true;
      }
    }
    for (final (c, radius) in discs) {
      if (_len(_sub(p, c)) < radius) return true;
    }
    return false;
  }

  // Sample finely so the cuts land close to the edges.
  final out = <List<_Pt>>[];
  var run = <_Pt>[];
  for (var i = 0; i + 1 < points.length; i++) {
    final a = points[i], b = points[i + 1];
    final steps = math.max(1, (_len(_sub(b, a)) / 0.01).ceil());
    for (var k = (i == 0 ? 0 : 1); k <= steps; k++) {
      final p = _add(a, _mul(_sub(b, a), k / steps));
      if (removed(p)) {
        if (run.length > 1) out.add(run);
        run = [];
      } else {
        run.add(p);
      }
    }
  }
  if (run.length > 1) out.add(run);
  // Drop the in-between samples of straight runs.
  return [
    for (final r in out) points.length == 2 ? [r.first, r.last] : _thin(r),
  ];
}

List<_Pt> _thin(List<_Pt> run) {
  if (run.length < 4) return run;
  final step = math.max(1, run.length ~/ 40);
  return [
    for (var i = 0; i < run.length; i += step) run[i],
    if ((run.length - 1) % step != 0) run.last,
  ];
}

/// The first point where polylines [a] and [b] cross, with the sine of
/// the angle between them.
List<(_Pt, double)> _crossings(List<_Pt> a, List<_Pt> b) {
  final out = <(_Pt, double)>[];
  for (var i = 0; i + 1 < a.length; i++) {
    final p = a[i], r = _sub(a[i + 1], p);
    for (var j = 0; j + 1 < b.length; j++) {
      final q = b[j], s = _sub(b[j + 1], q);
      final denom = r.$1 * s.$2 - r.$2 * s.$1;
      if (denom.abs() < 1e-12) continue;
      final qp = _sub(q, p);
      final t = (qp.$1 * s.$2 - qp.$2 * s.$1) / denom;
      final u = (qp.$1 * r.$2 - qp.$2 * r.$1) / denom;
      if (t < 0 || t > 1 || u < 0 || u > 1) continue;
      final sine = denom.abs() / (_len(r) * _len(s));
      out.add((_add(p, _mul(r, t)), sine));
    }
  }
  return out;
}

/// The path commands of a dashed or dotted polyline.
List<PathCommand> _dashed(List<_Pt> pts, double on, double off) {
  final out = <PathCommand>[];
  var drawing = true;
  var left = on;
  for (var i = 0; i + 1 < pts.length; i++) {
    var a = pts[i];
    final b = pts[i + 1];
    var seg = _len(_sub(b, a));
    final d = _unit(_sub(b, a));
    if (drawing && (i == 0 || out.isEmpty)) out.add(MoveTo(a.$1, a.$2));
    while (seg > 0) {
      final take = math.min(seg, left);
      final p = _add(a, _mul(d, take));
      if (drawing) {
        if (out.isEmpty || out.last is! MoveTo && out.last is! LineTo) {
          out.add(MoveTo(a.$1, a.$2));
        }
        out.add(LineTo(p.$1, p.$2));
      }
      seg -= take;
      left -= take;
      a = p;
      if (left <= 1e-9) {
        drawing = !drawing;
        left = drawing ? on : off;
        if (drawing) out.add(MoveTo(a.$1, a.$2));
      }
    }
  }
  // A trailing move draws nothing.
  while (out.isNotEmpty && out.last is MoveTo) {
    out.removeLast();
  }
  return out;
}

List<PathCommand> _polyline(List<_Pt> pts) => [
  MoveTo(pts.first.$1, pts.first.$2),
  for (final p in pts.skip(1)) LineTo(p.$1, p.$2),
];

/// One laid-out arrow, before crossings are cut out of earlier ones.
final class _ArrowShape {
  _ArrowShape(this.arrow, this.shafts, this.tips, this.cuts);
  final DiagramArrow arrow;

  /// Its lines (two for a double arrow), as polylines.
  final List<List<_Pt>> shafts;

  /// Its tips, ready to stroke.
  final List<List<PathCommand>> tips;

  /// Rectangles its description labels cover.
  final List<_Rect> cuts;

  /// Discs later `crossing over` arrows clear.
  final List<(_Pt, double)> discs = [];
}

/// A placed proof formula or line, for building and flipping a tree.
sealed class _ProofPart {
  const _ProofPart();
}

final class _ProofBox extends _ProofPart {
  const _ProofBox(this.box, this.x, this.baseline);
  final Box box;
  final double x, baseline;
}

final class _ProofRule extends _ProofPart {
  const _ProofRule(this.x1, this.x2, this.y, this.style, this.thickness);
  final double x1, x2, y;
  final DiagramLine style;
  final double thickness;
}

/// A laid-out subtree: its parts (baseline of its conclusion at 0), its
/// horizontal extent, and where its conclusion is.
final class _ProofTree {
  _ProofTree(this.parts, this.left, this.right, this.top, this.depth);
  final List<_ProofPart> parts;
  double left, right, top, depth;

  /// The conclusion's left and right, and the x premises and conclusions
  /// line up on (its centre, or its `\fCenter`).
  double concLeft = 0, concRight = 0, anchor = 0;

  /// The conclusion's formula.
  _ProofBox? conclusion;

  /// The conclusion's height (premises hang from it with `\rootAtTop`).
  double formulaHeight = 0;

  void shift(double dx) {
    for (var i = 0; i < parts.length; i++) {
      parts[i] = switch (parts[i]) {
        _ProofBox(:final box, :final x, :final baseline) => _ProofBox(
          box,
          x + dx,
          baseline,
        ),
        _ProofRule(
          :final x1,
          :final x2,
          :final y,
          :final style,
          :final thickness,
        ) =>
          _ProofRule(x1 + dx, x2 + dx, y, style, thickness),
      };
    }
    left += dx;
    right += dx;
    concLeft += dx;
    concRight += dx;
    anchor += dx;
  }
}

extension on _Engine {
  // -------------------------------------------------------------------------
  // tikzcd

  Box _diagram(DiagramNode n, LayoutContext outer) {
    final ctx = outer.copyWith(style: MathStyle.text, cramped: false);
    final s = ctx.scale;
    final ex = font.xHeight * s;
    final xsep = 1.0 * ex, ysep = 0.85 * ex;
    final axis = ctx.c('axisHeight');
    final thickness = _thick(ctx.c('fractionRuleThickness'));
    final rowSep = n.rowSep == null ? 1.8 * s : ctx.length(n.rowSep!);
    final columnSep = n.columnSep == null ? 2.4 * s : ctx.length(n.columnSep!);
    final rows = n.rows.length;
    final columns = n.columnCount;
    if (rows == 0 || columns == 0) return const Box.empty();

    // Cells, centred in their columns, on their rows' baselines.
    final boxes = [
      for (final r in n.rows)
        [
          for (var c = 0; c < columns; c++)
            c < r.length ? nodeBox(r[c], ctx) : const Box.empty(),
        ],
    ];
    final halfWidth = List<double>.filled(columns, xsep);
    for (final line in boxes) {
      for (var c = 0; c < columns; c++) {
        halfWidth[c] = math.max(halfWidth[c], line[c].width / 2 + xsep);
      }
    }
    final top = [
      for (final line in boxes)
        line.fold(ysep, (m, b) => math.max(m, b.height + ysep)),
    ];
    final bottom = [
      for (final line in boxes)
        line.fold(ysep, (m, b) => math.max(m, b.depth + ysep)),
    ];
    final colX = <double>[];
    for (var c = 0; c < columns; c++) {
      colX.add(
        c == 0
            ? halfWidth[0]
            : colX[c - 1] +
                  (n.columnSepBetweenOrigins
                      ? columnSep
                      : halfWidth[c - 1] + columnSep + halfWidth[c]),
      );
    }
    final rowY = <double>[];
    for (var r = 0; r < rows; r++) {
      rowY.add(
        r == 0
            ? top[0]
            : rowY[r - 1] +
                  (n.rowSepBetweenOrigins
                      ? rowSep
                      : bottom[r - 1] + rowSep + top[r]),
      );
    }

    // Each node's rectangle and centre (on the math axis).
    _Rect rect(int r, int c) {
      final b = boxes[r][c];
      return (
        colX[c] - b.width / 2 - xsep,
        rowY[r] - b.height - ysep,
        colX[c] + b.width / 2 + xsep,
        rowY[r] + b.depth + ysep,
      );
    }

    _Pt centre(int r, int c) => (colX[c], rowY[r] - axis);

    var minX = 0.0, maxX = colX.last + halfWidth.last;
    var minY = 0.0, maxY = rowY.last + bottom.last;
    void grow(_Pt p, [double pad = 0]) {
      minX = math.min(minX, p.$1 - pad);
      maxX = math.max(maxX, p.$1 + pad);
      minY = math.min(minY, p.$2 - pad);
      maxY = math.max(maxY, p.$2 + pad);
    }

    final items = <DisplayItem>[];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < columns; c++) {
        final b = boxes[r][c];
        if (b.items.isEmpty) continue;
        items.addAll(b.itemsAt(colX[c] - b.width / 2, rowY[r]));
      }
    }

    bool inside(int r, int c) => r >= 0 && r < rows && c >= 0 && c < columns;
    final shapes = <_ArrowShape>[];
    final labelItems = <DisplayItem>[];
    final labelSep = 0.5 * ex;
    for (final a in n.arrows) {
      if (!inside(a.fromRow, a.fromColumn) || !inside(a.toRow, a.toColumn)) {
        continue;
      }
      if (a.fromRow == a.toRow && a.fromColumn == a.toColumn) continue;
      final from = rect(a.fromRow, a.fromColumn);
      final to = rect(a.toRow, a.toColumn);
      var start = centre(a.fromRow, a.fromColumn);
      var end = centre(a.toRow, a.toColumn);
      final dir = _unit(_sub(end, start));
      final normal = _left(dir);
      if (a.shift != null) {
        final offset = _mul(normal, ctx.length(a.shift!));
        start = _add(start, offset);
        end = _add(end, offset);
      }
      final bend = a.bend * math.pi / 180;
      final out = _add(_mul(dir, math.cos(bend)), _mul(normal, math.sin(bend)));
      final back = _add(
        _mul(dir, -math.cos(bend)),
        _mul(normal, math.sin(bend)),
      );
      final p0 = _border(start, out, from);
      final p3 = _border(end, back, to);
      final _Curve curve;
      if (a.bend == 0) {
        curve = _Curve(
          p0,
          _add(p0, _mul(_sub(p3, p0), 1 / 3)),
          _add(p0, _mul(_sub(p3, p0), 2 / 3)),
          p3,
        );
      } else {
        final reach = 0.3915 * _len(_sub(p3, p0));
        curve = _Curve(
          p0,
          _add(p0, _mul(out, reach)),
          _add(p3, _mul(back, reach)),
          p3,
        );
      }

      // Labels.
      final cuts = <_Rect>[];
      for (final l in a.labels) {
        // Labels are in script style; tikz-cd's `phantom` and `marking`
        // reset the font, so theirs are not.
        final lctx = l.placement == DiagramLabelPlacement.center
            ? ctx
            : ctx.sup;
        final b = nodeBox(
          l.body,
          lctx,
        ).decorate(color: l.color ?? a.color ?? ctx.color);
        final t = l.position;
        final p = curve.at(t);
        final tangent = curve.tangent(t);
        var side = _left(tangent);
        if (l.swap) side = _mul(side, -1);
        final hw = b.width / 2 + labelSep;
        final hh = (b.height + b.depth) / 2 + labelSep;
        double sign(double v) => v.abs() < 0.05 ? 0 : v.sign;
        final _Pt c = switch (l.placement) {
          DiagramLabelPlacement.auto => (
            p.$1 + sign(side.$1) * hw,
            p.$2 + sign(side.$2) * hh,
          ),
          DiagramLabelPlacement.above => (p.$1, p.$2 - hh),
          DiagramLabelPlacement.below => (p.$1, p.$2 + hh),
          DiagramLabelPlacement.left => (p.$1 - hw, p.$2),
          DiagramLabelPlacement.right => (p.$1 + hw, p.$2),
          DiagramLabelPlacement.description ||
          DiagramLabelPlacement.center => p,
        };
        if (l.placement == DiagramLabelPlacement.description) {
          cuts.add((c.$1 - hw, c.$2 - hh, c.$1 + hw, c.$2 + hh));
        }
        final x = c.$1 - b.width / 2;
        final baseline = c.$2 + (b.height - b.depth) / 2;
        labelItems.addAll(b.itemsAt(x, baseline));
        grow((x, baseline - b.height));
        grow((x + b.width, baseline + b.depth));
      }
      if (!a.drawn) continue;

      // The line, shortened where tips need room.
      final double headLength = a.doubleLine ? 0.3 * s : 0.25 * s;
      final double headWidth = a.doubleLine ? 0.3 * s : 0.19 * s;
      // tikz-cd's `double equal sign distance`: the lines of `=`.
      final equals = font.glyph(0x3D);
      final equalsHeight = equals == 0
          ? 0.367 * s
          : font.metrics(equals).height * s;
      final gap =
          math.max(2 * (equalsHeight - axis - thickness), thickness) / 2 +
          thickness / 2;
      final pts = curve.flatten();
      final shafts = <List<_Pt>>[];
      final startCut = _tipCut(
        a.tail,
        a.doubleLine,
        headLength,
        headWidth,
        gap,
        thickness,
        start: true,
      );
      final endCut = _tipCut(
        a.head,
        a.doubleLine,
        headLength,
        headWidth,
        gap,
        thickness,
        start: false,
      );
      final trimmed = _trimPolyline(pts, startCut, endCut);
      if (trimmed.length >= 2) {
        if (a.doubleLine) {
          for (final k in const [1.0, -1.0]) {
            shafts.add(_offsetPolyline(trimmed, gap * k));
          }
        } else {
          shafts.add(trimmed);
        }
      }
      final tips = <List<PathCommand>>[
        ..._tip(
          a.head,
          curve.p3,
          _mul(curve.tangent(1), 1),
          headLength,
          headWidth,
          gap,
          a.doubleLine,
        ),
        ..._tip(
          a.tail,
          curve.p0,
          _mul(curve.tangent(0), -1),
          headLength,
          headWidth,
          gap,
          a.doubleLine,
          tail: true,
        ),
      ];
      for (final p in pts) {
        grow(p, headWidth);
      }
      final shape = _ArrowShape(a, shafts, tips, cuts);
      if (a.crossingOver) {
        // Arrows drawn before this one are broken where it crosses them.
        final clearance = 0.75 * ex + thickness;
        for (final earlier in shapes) {
          for (final shaft in earlier.shafts) {
            for (final (p, sine) in _crossings(shaft, pts)) {
              earlier.discs.add((p, clearance / math.max(sine, 0.3)));
            }
          }
        }
      }
      shapes.add(shape);
    }

    for (final shape in shapes) {
      final a = shape.arrow;
      final i = ItemInfo.deferred(span: a.span, nodeId: () => info(n).nodeId);
      final color = a.color ?? ctx.color;
      for (final shaft in shape.shafts) {
        for (final piece in _cutPolyline(shaft, shape.cuts, shape.discs)) {
          final commands = switch (a.line) {
            DiagramLine.solid => _polyline(piece),
            // tikz-cd: on 7 off 4 line widths; TikZ's dotted: on a
            // line width off 2pt.
            DiagramLine.dashed => _dashed(piece, 7 * thickness, 4 * thickness),
            DiagramLine.dotted => _dashed(piece, thickness, 0.2 * s),
          };
          if (commands.isEmpty) continue;
          items.add(
            PathItem(commands, stroke: thickness, color: color, info: i),
          );
        }
      }
      for (final tip in shape.tips) {
        items.add(PathItem(tip, stroke: thickness, color: color, info: i));
      }
    }
    items.addAll(labelItems);

    // tikz-cd sets the picture's baseline at its origin, where the
    // matrix is centred; a one-row diagram sits on the row's baseline.
    final origin = rows == 1 ? rowY[0] : (rowY.last + bottom.last) / 2;
    return Box(maxX - minX, origin - minY, maxY - origin, [
      for (final it in items) it.translate(-minX, -origin),
    ]).decorate(color: ctx.color);
  }

  /// How far the line stops short of a tip at its start or end.
  static double _tipCut(
    DiagramTip tip,
    bool doubleLine,
    double length,
    double width,
    double gap,
    double thickness, {
    required bool start,
  }) {
    // Where the barbs (which leave the point at about atan(0.6 w / l))
    // are a line's half-distance from the middle.
    final spread = 0.6 * width / length;
    return switch (tip) {
      DiagramTip.arrow || DiagramTip.harpoon || DiagramTip.harpoonOpposite =>
        doubleLine ? (gap + thickness) / spread : thickness,
      DiagramTip.twoHeads =>
        doubleLine ? (gap + thickness) / spread : thickness,
      DiagramTip.tail => 0,
      DiagramTip.none ||
      DiagramTip.bar ||
      DiagramTip.hook ||
      DiagramTip.hookOpposite => 0,
    };
  }

  /// [pts] with [fromStart] cut off its start and [fromEnd] off its end.
  static List<_Pt> _trimPolyline(
    List<_Pt> pts,
    double fromStart,
    double fromEnd,
  ) {
    var total = 0.0;
    for (var i = 0; i + 1 < pts.length; i++) {
      total += _len(_sub(pts[i + 1], pts[i]));
    }
    if (fromStart + fromEnd >= total) return const [];
    _Pt at(double d) {
      var acc = 0.0;
      for (var i = 0; i + 1 < pts.length; i++) {
        final seg = _len(_sub(pts[i + 1], pts[i]));
        if (acc + seg >= d) {
          return _add(
            pts[i],
            _mul(_sub(pts[i + 1], pts[i]), seg == 0 ? 0 : (d - acc) / seg),
          );
        }
        acc += seg;
      }
      return pts.last;
    }

    final a = fromStart, b = total - fromEnd;
    final out = <_Pt>[at(a)];
    var acc = 0.0;
    for (var i = 1; i < pts.length - 1; i++) {
      acc += _len(_sub(pts[i], pts[i - 1]));
      if (acc > a && acc < b) out.add(pts[i]);
    }
    out.add(at(b));
    return out;
  }

  /// [pts] moved sideways by [d] (to the left of the direction of travel).
  static List<_Pt> _offsetPolyline(List<_Pt> pts, double d) => [
    for (var i = 0; i < pts.length; i++)
      _add(
        pts[i],
        _mul(
          _left(
            _unit(
              _sub(
                pts[math.min(i + 1, pts.length - 1)],
                pts[math.max(i - 1, 0)],
              ),
            ),
          ),
          d,
        ),
      ),
  ];

  /// The strokes of [tip] at [point], pointing along [dir] (outwards from
  /// the line for an arrowhead).
  static List<List<PathCommand>> _tip(
    DiagramTip tip,
    _Pt point,
    _Pt dir,
    double length,
    double width,
    double gap,
    bool doubleLine, {
    bool tail = false,
  }) {
    // Local frame: u along [dir], v its left.
    final v = _left(dir);
    _Pt local(double x, double y) =>
        _add(point, _add(_mul(dir, x), _mul(v, y)));
    List<PathCommand> head(double at, {bool upper = true, bool lower = true}) {
      final tipPt = local(at, 0);
      final out = <PathCommand>[];
      if (upper) {
        final b = local(at - length, width);
        final c = local(at - 0.5 * length, 0.3 * width);
        out
          ..add(MoveTo(b.$1, b.$2))
          ..add(QuadTo(c.$1, c.$2, tipPt.$1, tipPt.$2));
      } else {
        out.add(MoveTo(tipPt.$1, tipPt.$2));
      }
      if (lower) {
        final b = local(at - length, -width);
        final c = local(at - 0.5 * length, -0.3 * width);
        out.add(QuadTo(c.$1, c.$2, b.$1, b.$2));
      }
      return out;
    }

    // On the start of an arrow `dir` points backwards: the left side of
    // the arrow is the right side of the frame.
    final side = tail ? -1.0 : 1.0;
    switch (tip) {
      case DiagramTip.none:
        return const [];
      case DiagramTip.arrow:
        return [head(0)];
      case DiagramTip.twoHeads:
        return [head(0), head(-0.55 * length)];
      case DiagramTip.harpoon:
        return [head(0, lower: side < 0, upper: side > 0)];
      case DiagramTip.harpoonOpposite:
        return [head(0, lower: side > 0, upper: side < 0)];
      case DiagramTip.tail:
        // `>` at the start: barbs at the end of the line, point inwards.
        final inward = _mul(dir, -1);
        final w = _left(inward);
        _Pt at(double x, double y) =>
            _add(point, _add(_mul(inward, x), _mul(w, y)));
        final tipPt = at(length, 0);
        final b1 = at(0, width), b2 = at(0, -width);
        final c1 = at(0.5 * length, 0.3 * width);
        final c2 = at(0.5 * length, -0.3 * width);
        return [
          [
            MoveTo(b1.$1, b1.$2),
            QuadTo(c1.$1, c1.$2, tipPt.$1, tipPt.$2),
            QuadTo(c2.$1, c2.$2, b2.$1, b2.$2),
          ],
        ];
      case DiagramTip.bar:
        final half = doubleLine ? width : 0.8 * width;
        final a = local(0, half), b = local(0, -half);
        return [
          [MoveTo(a.$1, a.$2), LineTo(b.$1, b.$2)],
        ];
      case DiagramTip.hook || DiagramTip.hookOpposite:
        // A half circle on the arrow's left (right for hook'), opening
        // towards the arrow.
        final r = 0.5 * width;
        final y = (tip == DiagramTip.hook ? 1.0 : -1.0) * side;
        const k = 0.5523;
        final p0 = local(0, 0);
        final p1 = local(r * k, 0);
        final p2 = local(r, y * r * (1 - k));
        final p3 = local(r, y * r);
        final p4 = local(r, y * r * (1 + k));
        final p5 = local(r * k, y * 2 * r);
        final p6 = local(0, y * 2 * r);
        return [
          [
            MoveTo(p0.$1, p0.$2),
            CubicTo(p1.$1, p1.$2, p2.$1, p2.$2, p3.$1, p3.$2),
            CubicTo(p4.$1, p4.$2, p5.$1, p5.$2, p6.$1, p6.$2),
          ],
        ];
    }
  }

  // -------------------------------------------------------------------------
  // prooftree

  Box _proofTree(ProofTreeNode n, LayoutContext outer) {
    final ctx = outer.copyWith(style: MathStyle.text, cramped: false);
    final s = ctx.scale;
    if (n.roots.isEmpty) return const Box.empty();
    final trees = [
      for (final r in n.roots) _proofStep(r, ctx, down: n.rootAtTop),
    ];
    // Several unfinished trees (an ill-formed proof): side by side.
    final hypSep = 1.4454 * s;
    var x = 0.0;
    for (final t in trees) {
      t.shift(x - t.left);
      x = t.right + hypSep;
    }
    final parts = [for (final t in trees) ...t.parts];
    final root = trees.last;
    var minX = trees.first.left, maxX = root.right;
    var minY = 0.0, maxY = 0.0;
    final items = <DisplayItem>[];
    final i = info(n);
    for (final p in parts) {
      switch (p) {
        case _ProofBox(:final box, :final x, :final baseline):
          final y = baseline;
          minY = math.min(minY, y - box.height);
          maxY = math.max(maxY, y + box.depth);
          minX = math.min(minX, x);
          maxX = math.max(maxX, x + box.width);
          items.addAll(box.itemsAt(x, y));
        case _ProofRule(
          :final x1,
          :final x2,
          :final y,
          :final style,
          :final thickness,
        ):
          final top = y;
          minY = math.min(minY, top);
          maxY = math.max(maxY, top + thickness);
          minX = math.min(minX, x1);
          maxX = math.max(maxX, x2);
          switch (style) {
            case DiagramLine.solid:
              items.add(
                RectItem(
                  x1,
                  top,
                  x2 - x1,
                  thickness,
                  color: ctx.color,
                  info: i,
                ),
              );
            case DiagramLine.dashed || DiagramLine.dotted:
              // bussproofs' fillers: 1.4mm dashes centred in 2.8mm, dots
              // centred in 4pt.
              final dashed = style == DiagramLine.dashed;
              final period = dashed ? 0.7966 * s : 0.4 * s;
              final on = dashed ? 0.3983 * s : 0.08 * s;
              final stroke = dashed ? thickness : 0.08 * s;
              final mid = dashed
                  ? top + thickness / 2
                  : top + thickness - stroke / 2;
              final pts = <_Pt>[(x1 + (period - on) / 2, mid), (x2, mid)];
              final commands = _dashed(pts, on, period - on);
              if (commands.isNotEmpty) {
                items.add(
                  PathItem(commands, stroke: stroke, color: ctx.color, info: i),
                );
              }
          }
      }
    }
    // The baseline is the final conclusion's.
    return Box(maxX - minX, -minY, maxY, [
      for (final it in items) it.translate(-minX, 0),
    ]).decorate(color: ctx.color);
  }

  /// One inference and the subtree above it, as bussproofs builds it:
  /// formulas padded by `\ScoreOverhang` (4pt) each side, premises
  /// `\defaultHypSeparation` (.2in) apart, 2pt (`\extraVskip`) above and
  /// below the line, labels `\labelSpacing` (3pt) from it.
  ///
  /// [down]: `\rootAtTop`, the premises below the line, hanging from
  /// their tops.
  _ProofTree _proofStep(
    ProofStep step,
    LayoutContext ctx, {
    bool down = false,
  }) {
    final s = ctx.scale;
    final overhang = 0.4 * s;
    final before = step.beforeCenter == null
        ? null
        : nodeBox(step.beforeCenter!, ctx);
    final after = nodeBox(step.conclusion, ctx);
    final formula = before == null ? after : Box.hbox([before, after]);
    final anchorIn = before == null ? formula.width / 2 : before.width;

    if (step.premises.isEmpty) {
      final box = _ProofBox(formula, 0, 0);
      return _ProofTree(
          [box],
          -overhang,
          formula.width + overhang,
          formula.height,
          formula.depth,
        )
        ..conclusion = box
        ..formulaHeight = formula.height
        ..concLeft = -overhang
        ..concRight = formula.width + overhang
        ..anchor = anchorIn;
    }

    // Premises side by side, on one baseline.
    final hypSep = 1.4454 * s;
    final premises = [
      for (final p in step.premises) _proofStep(p, ctx, down: down),
    ];
    var x = 0.0;
    for (final p in premises) {
      p.shift(x - p.left);
      x = p.right + hypSep;
    }
    final spanLeft = premises.first.concLeft;
    final spanRight = premises.last.concRight;
    // One premise: its centre (or \fCenter) over the conclusion's; more:
    // the conclusion centred under them.
    final concX = premises.length == 1
        ? premises.single.anchor - anchorIn
        : (spanLeft + spanRight) / 2 - formula.width / 2;

    final thickness = _thick(0.04 * s);
    final lineLeft = math.min(spanLeft, concX - overhang);
    final lineRight = math.max(spanRight, concX + formula.width + overhang);
    final premiseDepth = premises.fold(0.0, (m, p) => math.max(m, p.depth));
    final skip = 0.2 * s;
    final lineTop = premiseDepth + skip;
    final ruleHeight = switch (step.rule) {
      ProofRule.single => thickness,
      // The second line 2pt above the first.
      ProofRule.double => thickness + 0.2 * s,
      // No line, and 1pt of space.
      ProofRule.none => 0.1 * s,
    };
    // Where the premises' baseline is, below the conclusion's.
    final double conclusionBaseline;
    final double y;
    if (down) {
      final premiseHeight = premises.fold(
        0.0,
        (m, p) => math.max(m, p.formulaHeight),
      );
      y = formula.depth + skip;
      conclusionBaseline = -(y + ruleHeight + skip + premiseHeight);
    } else {
      conclusionBaseline = lineTop + ruleHeight + skip + formula.height;
      y = lineTop - conclusionBaseline;
    }

    // Everything so far is relative to the premises' baseline; the
    // subtree's baseline is its conclusion's.
    final conclusion = _ProofBox(formula, concX, 0);
    final parts = <_ProofPart>[
      for (final p in premises)
        for (final part in p.parts)
          switch (part) {
            _ProofBox(:final box, :final x, :final baseline) => _ProofBox(
              box,
              x,
              baseline - conclusionBaseline,
            ),
            _ProofRule(
              :final x1,
              :final x2,
              :final y,
              :final style,
              :final thickness,
            ) =>
              _ProofRule(x1, x2, y - conclusionBaseline, style, thickness),
          },
      conclusion,
    ];
    switch (step.rule) {
      case ProofRule.single:
        parts.add(
          _ProofRule(lineLeft, lineRight, y, step.ruleStyle, thickness),
        );
      case ProofRule.double:
        parts
          ..add(_ProofRule(lineLeft, lineRight, y, step.ruleStyle, thickness))
          ..add(
            _ProofRule(
              lineLeft,
              lineRight,
              y + 0.2 * s,
              step.ruleStyle,
              thickness,
            ),
          );
      case ProofRule.none:
        break;
    }
    var left = math.min(premises.first.left, lineLeft);
    var right = math.max(premises.last.right, lineRight);
    // Labels: beside the line, centred on it.
    final lineMid = y + ruleHeight / 2;
    final labelSpace = 0.3 * s;
    if (step.rightLabel != null) {
      final b = nodeBox(step.rightLabel!, ctx);
      final bx = lineRight + labelSpace;
      parts.add(_ProofBox(b, bx, lineMid + (b.height - b.depth) / 2));
      right = math.max(right, bx + b.width);
    }
    if (step.leftLabel != null) {
      final b = nodeBox(step.leftLabel!, ctx);
      final bx = lineLeft - labelSpace - b.width;
      parts.add(_ProofBox(b, bx, lineMid + (b.height - b.depth) / 2));
      left = math.min(left, bx);
    }
    final top = premises.fold(
      conclusionBaseline,
      (m, p) => math.max(m, p.top + conclusionBaseline),
    );
    return _ProofTree(parts, left, right, top, formula.depth)
      ..conclusion = conclusion
      ..formulaHeight = formula.height
      ..concLeft = concX - overhang
      ..concRight = concX + formula.width + overhang
      ..anchor = concX + anchorIn;
  }
}
