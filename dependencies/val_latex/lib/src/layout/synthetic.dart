part of 'engine.dart';

// Symbols no common math font has, built from glyphs it does have (a
// turned or reflected letter, a letter in a circle) or drawn as paths,
// as the AMS fonts' designs are. Paths draw the same in every output.

/// A circle of [radius] em around (cx, cy), as four cubic arcs.
List<PathCommand> _circle(double cx, double cy, double radius) {
  const k = 0.5523; // control-point distance for a quarter circle
  final r = radius, d = k * radius;
  return [
    MoveTo(cx + r, cy),
    CubicTo(cx + r, cy + d, cx + d, cy + r, cx, cy + r),
    CubicTo(cx - d, cy + r, cx - r, cy + d, cx - r, cy),
    CubicTo(cx - r, cy - d, cx - d, cy - r, cx, cy - r),
    CubicTo(cx + d, cy - r, cx + r, cy - d, cx + r, cy),
    const ClosePath(),
  ];
}

/// A quarter ellipse from (x0, y0) to (x1, y1), leaving horizontally
/// when [horizontalFirst], else vertically.
CubicTo _quarter(
  double x0,
  double y0,
  double x1,
  double y1, {
  required bool horizontalFirst,
}) {
  const k = 0.5523;
  return horizontalFirst
      ? CubicTo(x0 + k * (x1 - x0), y0, x1, y1 + k * (y0 - y1), x1, y1)
      : CubicTo(x0, y0 + k * (y1 - y0), x1 + k * (x0 - x1), y1, x1, y1);
}

extension on _Engine {
  /// [cp] built from the math font, or null when it is not one of these.
  Box? _synthetic(int cp, SymbolNode node, LayoutContext ctx) => switch (cp) {
    0x2132 => _turned(0x46, ctx, node, rotate: false), // \Finv Ⅎ
    0x2141 => _turned(0x1D5A6, ctx, node, rotate: true), // \Game ⅁ (sans G)
    0x24C8 => _circledLetter(0x53, ctx, node), // \circledS Ⓢ
    0x2641 => _earth(ctx, node), // \Earth ♁
    0x244A => _doubleBackslash(ctx, node), // \bbslash ⑊
    0x1D15D => _wholeNote(ctx, node), // \fullnote 𝅝
    0x2721 => _starOfDavid(ctx, node), // \davidsstar ✡
    // No Unicode character (Supplementary Private Use Area-A).
    0xF0001 => _doubleCeilFloor(ctx, node, ceil: true, left: true),
    0xF0002 => _doubleCeilFloor(ctx, node, ceil: true, left: false),
    0xF0003 => _doubleCeilFloor(ctx, node, ceil: false, left: true),
    0xF0004 => _doubleCeilFloor(ctx, node, ceil: false, left: false),
    0x27CE => _circledWedge(ctx, node, vee: false, square: true), // ⟎
    0x27CF => _circledWedge(ctx, node, vee: true, square: true), // ⟏
    0x27CA => _barWithStroke(ctx, node), // ⟊
    0xF0005 => _circledWedge(ctx, node, vee: true),
    0xF0006 => _circledWedge(ctx, node, vee: false),
    0xF0007 => _junction(ctx, node, 0), // \Yleft: stem left
    0xF0008 => _junction(ctx, node, math.pi), // \Yright
    0xF0009 => _junction(ctx, node, -math.pi / 2), // \Ydown: arms up
    0xF000A => _steepArrow(ctx, node, 3 * math.pi / 8), // \nnearrow
    0xF000B => _steepArrow(ctx, node, 5 * math.pi / 8), // \nnwarrow
    0xF000C => _steepArrow(ctx, node, -3 * math.pi / 8), // \ssearrow
    0xF000D => _steepArrow(ctx, node, -5 * math.pi / 8), // \sswarrow
    0xF000E => _octagon(ctx, node),
    0xF000F => _wave(ctx, node, loops: false), // \photon
    0xF0010 => _wave(ctx, node, loops: true), // \gluon
    // stmaryrd (stmaryaj.mf, stmaryjg.mf).
    0xF0011 => _bagElement(ctx, node, reversed: false), // \inplus
    0xF0012 => _bagElement(ctx, node, reversed: true), // \niplus
    0xF0013 => _bagIntersection(ctx, node, big: false), // \nplus
    0xF0014 => _subbag(ctx, node, sup: false, equal: true), // \subsetpluseq
    0xF0015 => _subbag(ctx, node, sup: true, equal: true), // \supsetpluseq
    0xF0016 => _merge(ctx, node),
    0xF0017 => _moo(ctx, node),
    0xF0018 => _accumulate(ctx, node, apexHead: true, flip: false),
    0xF0019 => _accumulate(ctx, node, apexHead: false, flip: false),
    0xF001A => _accumulate(ctx, node, apexHead: false, flip: true),
    0xF001B => _accumulate(ctx, node, apexHead: true, flip: true),
    0xF001C => _leftRightArrowEq(ctx, node),
    0xF001D => _bagIntersection(ctx, node, big: true), // \bignplus
    0xF001E => _bigParallel(ctx, node),
    // wasysym (rsym.mf).
    0xF001F => _bell(ctx, node),
    0xF0020 => _halfCircle(ctx, node, left: true), // \Leftcircle
    0xF0021 => _halfCircle(ctx, node, left: false), // \Rightcircle
    0xF0022 => _hexastar(ctx, node, vertical: false), // \hexstar
    0xF0023 => _hexastar(ctx, node, vertical: true), // \varhexstar
    0xF0024 => _veryHighFrequency(ctx, node), // \VHF
    0xF0025 => _atariBox(ctx, node),
    0xF0026 => _pentastar(ctx, node), // \APLstar
    // fontmath.ltx's glyph pieces: the hooks of ↪ ↩ (cmmi) and the
    // quarter arcs braces are built of (cmex).
    0xF0029 => _bracePiece(ctx, node, right: false, up: false), // \braceld
    0xF002A => _bracePiece(ctx, node, right: true, up: false), // \bracerd
    0xF002B => _bracePiece(ctx, node, right: false, up: true), // \bracelu
    0xF002C => _bracePiece(ctx, node, right: true, up: true), // \braceru
    0xF002D => _hook(ctx, node, left: true), // \lhook
    0xF002E => _hook(ctx, node, left: false), // \rhook
    _ => _dingbat(cp, ctx, node),
  };

  /// Check marks, crosses and heavy arrows ([drawnSymbol]), or null.
  Box? _dingbat(int cp, LayoutContext ctx, SymbolNode node) {
    final d = drawnSymbol(cp);
    if (d == null) return null;
    final s = ctx.scale;
    return Box(d.advance * s, d.height * s, d.depth * s, [
      PathItem(
        [for (final c in d.commands) _scaleCommand(c, s)],
        fill: true,
        color: ctx.color,
        info: info(node),
      ),
    ]);
  }

  PathItem _stroked(List<PathCommand> path, LayoutContext ctx, SymbolNode n) =>
      PathItem(
        path,
        stroke: 1.2 * ctx.c('fractionRuleThickness'),
        color: ctx.color,
        info: info(n),
      );

  /// stmaryrd's ⌈⌈ ⌉⌉ ⌊⌊ ⌋⌋: a ceiling or floor with a second stem.
  Box _doubleCeilFloor(
    LayoutContext ctx,
    SymbolNode node, {
    required bool ceil,
    required bool left,
  }) {
    final s = ctx.scale;
    final top = -0.75 * s, bottom = 0.25 * s;
    final pad = 0.08 * s, gap = 0.12 * s, arm = 0.3 * s;
    final x1 = left ? pad : pad + arm;
    final x2 = left ? pad + gap : pad + arm - gap;
    final end = left ? pad + arm : pad;
    final y = ceil ? top : bottom;
    return Box(2 * pad + arm, 0.75 * s, 0.25 * s, [
      _stroked(
        [
          MoveTo(x1, top),
          LineTo(x1, bottom),
          MoveTo(x2, top),
          LineTo(x2, bottom),
          MoveTo(x1, y),
          LineTo(end, y),
        ],
        ctx,
        node,
      ),
    ]);
  }

  /// stmaryrd's ⊚-style ∨ and ∧ in a circle.
  /// (and ⟎ ⟏ in a square, [square]).
  Box _circledWedge(
    LayoutContext ctx,
    SymbolNode node, {
    required bool vee,
    bool square = false,
  }) {
    final s = ctx.scale;
    final r = 0.32 * s;
    final cx = r + 0.06 * s, cy = -ctx.c('axisHeight');
    final h = 0.62 * r, w = 0.55 * r;
    final tip = vee ? cy + h : cy - h, base = vee ? cy - h : cy + h;
    return Box(2 * cx, -cy + r, r + cy, [
      _stroked(
        [
          if (square) ...[
            MoveTo(cx - r, cy - r),
            LineTo(cx + r, cy - r),
            LineTo(cx + r, cy + r),
            LineTo(cx - r, cy + r),
            const ClosePath(),
          ] else
            ..._circle(cx, cy, r),
          MoveTo(cx - w, base),
          LineTo(cx, tip),
          LineTo(cx + w, base),
        ],
        ctx,
        node,
      ),
    ]);
  }

  /// ⟊: a vertical bar crossed by a short horizontal stroke on the axis.
  Box _barWithStroke(LayoutContext ctx, SymbolNode node) {
    final s = ctx.scale;
    final cy = -ctx.c('axisHeight');
    final w = 0.5 * s, half = 0.14 * s;
    return Box(w, 0.75 * s, 0.25 * s, [
      _stroked(
        [
          MoveTo(w / 2, -0.75 * s),
          LineTo(w / 2, 0.25 * s),
          MoveTo(w / 2 - half, cy),
          LineTo(w / 2 + half, cy),
        ],
        ctx,
        node,
      ),
    ]);
  }

  /// stmaryrd's Y junctions: three arms from the middle, the stem toward
  /// [stem] (radians, 0 = left… in y-down screen space).
  Box _junction(LayoutContext ctx, SymbolNode node, double stem) {
    final s = ctx.scale;
    final r = 0.32 * s;
    final cx = r + 0.06 * s, cy = -ctx.c('axisHeight');
    (double, double) arm(double a) =>
        (cx - r * math.cos(a), cy - r * math.sin(a));
    final (sx, sy) = arm(stem);
    final (ax, ay) = arm(stem + 2 * math.pi / 3);
    final (bx, by) = arm(stem - 2 * math.pi / 3);
    return Box(2 * cx, -cy + r, r + cy, [
      _stroked(
        [
          MoveTo(cx, cy),
          LineTo(sx, sy),
          MoveTo(cx, cy),
          LineTo(ax, ay),
          MoveTo(cx, cy),
          LineTo(bx, by),
        ],
        ctx,
        node,
      ),
    ]);
  }

  /// stmaryrd's steep arrows (↗ turned toward north-north-east…), at
  /// [angle] radians from the x axis, y up.
  Box _steepArrow(LayoutContext ctx, SymbolNode node, double angle) {
    final s = ctx.scale;
    final len = 0.9 * s, head = 0.18 * s;
    final dx = math.cos(angle), dy = -math.sin(angle);
    final w = (dx.abs() * len) + 0.2 * s;
    final cx = w / 2, cy = -ctx.c('axisHeight');
    final x0 = cx - dx * len / 2, y0 = cy - dy * len / 2;
    final x1 = cx + dx * len / 2, y1 = cy + dy * len / 2;
    (double, double) back(double turn) {
      final a = math.atan2(dy, dx) + math.pi + turn;
      return (x1 + head * math.cos(a), y1 + head * math.sin(a));
    }

    final (hx1, hy1) = back(0.45);
    final (hx2, hy2) = back(-0.45);
    final half = (dy.abs() * len) / 2;
    return Box(w, -cy + half, half + cy, [
      _stroked(
        [
          MoveTo(x0, y0),
          LineTo(x1, y1),
          MoveTo(hx1, hy1),
          LineTo(x1, y1),
          LineTo(hx2, hy2),
        ],
        ctx,
        node,
      ),
    ]);
  }

  /// wasysym's octagon.
  Box _octagon(LayoutContext ctx, SymbolNode node) {
    final s = ctx.scale;
    final r = 0.35 * s;
    final cx = r + 0.05 * s, cy = -ctx.c('axisHeight');
    return Box(2 * cx, -cy + r, r + cy, [
      _stroked(
        [
          for (var k = 0; k <= 8; k++)
            () {
              final a = math.pi / 8 + k * math.pi / 4;
              final x = cx + r * math.cos(a), y = cy + r * math.sin(a);
              return k == 0 ? MoveTo(x, y) as PathCommand : LineTo(x, y);
            }(),
        ],
        ctx,
        node,
      ),
    ]);
  }

  /// wasysym's \photon (a wavy line) and \gluon (a coiled one), the
  /// Feynman-diagram propagators.
  Box _wave(LayoutContext ctx, SymbolNode node, {required bool loops}) {
    final s = ctx.scale;
    final width = 1.2 * s, amp = 0.12 * s;
    final cy = -ctx.c('axisHeight');
    const steps = 4;
    final step = width / steps;
    final path = <PathCommand>[MoveTo(0, cy)];
    for (var k = 0; k < steps; k++) {
      final x = k * step;
      if (loops) {
        // A coil: a prolate cycloid, which loops back on itself once a
        // step (x = a t − b sin t with b > a).
        final a = step / (2 * math.pi), b = 2.2 * a;
        for (var i = 1; i <= 24; i++) {
          final t = 2 * math.pi * i / 24;
          path.add(
            LineTo(x + a * t - b * math.sin(t), cy - b * (1 - math.cos(t))),
          );
        }
      } else {
        final up = k.isEven ? -1 : 1;
        path.add(
          CubicTo(
            x + step / 3,
            cy + up * 1.3 * amp,
            x + 2 * step / 3,
            cy + up * 1.3 * amp,
            x + step,
            cy,
          ),
        );
      }
    }
    final top = loops ? 2 * 2.2 * step / (2 * math.pi) : amp;
    return Box(width, -cy + top, amp + cy, [_stroked(path, ctx, node)]);
  }

  /// ⑊: two backslashes side by side (stmaryrd's \bbslash).
  Box _doubleBackslash(LayoutContext ctx, SymbolNode node) {
    final s = ctx.scale;
    final stroke = 1.2 * ctx.c('fractionRuleThickness');
    final top = -0.75 * s, bottom = 0.25 * s;
    final slant = 0.4 * s, gap = 0.22 * s, pad = 0.08 * s;
    return Box(pad * 2 + slant + gap, 0.75 * s, 0.25 * s, [
      PathItem(
        [
          MoveTo(pad, top),
          LineTo(pad + slant, bottom),
          MoveTo(pad + gap, top),
          LineTo(pad + gap + slant, bottom),
        ],
        stroke: stroke,
        color: ctx.color,
        info: info(node),
      ),
    ]);
  }

  /// 𝅝: a whole note, an oval ring with its hole tilted.
  Box _wholeNote(LayoutContext ctx, SymbolNode node) {
    final s = ctx.scale;
    final rx = 0.26 * s, ry = 0.17 * s;
    final cx = rx + 0.05 * s, cy = -ry;
    List<PathCommand> ellipse(double a, double b, double angle) {
      final c = math.cos(angle), n = math.sin(angle);
      (double, double) at(double x, double y) =>
          (cx + x * c - y * n, cy + x * n + y * c);
      const k = 0.5523;
      final pts = [
        (a, 0.0), (a, k * b), (k * a, b), (0.0, b), //
        (-k * a, b), (-a, k * b), (-a, 0.0), (-a, -k * b), (-k * a, -b),
        (0.0, -b), (k * a, -b), (a, -k * b), (a, 0.0),
      ].map((p) => at(p.$1, p.$2)).toList();
      return [
        MoveTo(pts[0].$1, pts[0].$2),
        for (var i = 1; i < pts.length; i += 3)
          CubicTo(
            pts[i].$1,
            pts[i].$2,
            pts[i + 1].$1,
            pts[i + 1].$2,
            pts[i + 2].$1,
            pts[i + 2].$2,
          ),
        const ClosePath(),
      ];
    }

    // The outer oval, and the hole drawn the other way round (even-odd
    // and non-zero fills both leave it empty).
    final hole = ellipse(0.11 * s, 0.15 * s, -0.6);
    final reversed = <PathCommand>[
      MoveTo((hole[0] as MoveTo).x, (hole[0] as MoveTo).y),
    ];
    for (var i = hole.length - 2; i >= 1; i--) {
      final c = hole[i] as CubicTo;
      final (px, py) = i == 1
          ? ((hole[0] as MoveTo).x, (hole[0] as MoveTo).y)
          : ((hole[i - 1] as CubicTo).x, (hole[i - 1] as CubicTo).y);
      reversed.add(CubicTo(c.c2x, c.c2y, c.c1x, c.c1y, px, py));
    }
    reversed.add(const ClosePath());
    return Box(2 * rx + 0.1 * s, 2 * ry, 0, [
      PathItem(
        [...ellipse(rx, ry, 0), ...reversed],
        fill: true,
        color: ctx.color,
        info: info(node),
      ),
    ]);
  }

  /// ✡: two interlaced triangles.
  Box _starOfDavid(LayoutContext ctx, SymbolNode node) {
    final s = ctx.scale;
    final stroke = 1.2 * ctx.c('fractionRuleThickness');
    final r = 0.38 * s;
    final cx = r + 0.06 * s;
    final cy = -ctx.c('axisHeight');
    List<PathCommand> triangle(double start) => [
      for (var k = 0; k < 3; k++)
        () {
          final a = start + k * 2 * math.pi / 3;
          final x = cx + r * math.cos(a), y = cy + r * math.sin(a);
          return k == 0 ? MoveTo(x, y) as PathCommand : LineTo(x, y);
        }(),
      const ClosePath(),
    ];
    return Box(2 * cx, -cy + r, r + cy, [
      PathItem(
        [...triangle(-math.pi / 2), ...triangle(math.pi / 2)],
        stroke: stroke,
        color: ctx.color,
        info: info(node),
      ),
    ]);
  }

  /// The letter [cp] reflected top to bottom (Ⅎ) or turned through 180°
  /// (⅁), keeping its ink between the same heights.
  Box? _turned(
    int cp,
    LayoutContext ctx,
    SymbolNode node, {
    required bool rotate,
  }) {
    final g = font.glyph(cp);
    if (g == 0) return null;
    final m = font.metrics(g);
    final s = ctx.scale;
    final em = font.unitsPerEm;
    final top = m.height, bottom = -m.depth;
    // x: mirrored within the advance when turned; y: reflected about the
    // middle of the ink (top ↔ bottom), so y down = (ey - top - bottom) s.
    final transform = Affine(
      (rotate ? -s : s) / em,
      0,
      0,
      s / em,
      rotate ? m.advance * s : 0,
      -(top + bottom) * s,
    );
    return Box(m.advance * s, m.height * s, m.depth * s, [
      PathItem.glyph(
        GlyphSource(font, g, transform),
        color: ctx.color,
        info: info(node),
      ),
    ]);
  }

  /// The letter [cp] reflected left to right (Ↄ, ↄ).
  Box? _reflected(int cp, LayoutContext ctx, SymbolNode node) {
    final g = font.glyph(cp);
    if (g == 0) return null;
    final m = font.metrics(g);
    final s = ctx.scale;
    final em = font.unitsPerEm;
    final transform = Affine(-s / em, 0, 0, -s / em, m.advance * s, 0);
    return Box(m.advance * s, m.height * s, m.depth * s, [
      PathItem.glyph(
        GlyphSource(font, g, transform),
        color: ctx.color,
        info: info(node),
      ),
    ]);
  }

  /// The letter [cp], reduced, inside a circle (Ⓢ).
  Box? _circledLetter(int cp, LayoutContext ctx, SymbolNode node) {
    final g = font.glyph(cp);
    if (g == 0) return null;
    final m = font.metrics(g);
    final s = ctx.scale;
    final em = font.unitsPerEm;
    const letterScale = 0.7;
    final radius = 0.45 * s;
    final stroke = ctx.c('fractionRuleThickness');
    final width = 2 * radius + stroke + 0.1 * s;
    final cx = width / 2;
    // Centre the circle on the letter's middle at full size (cap height
    // / 2), so the symbol sits like a capital.
    final cy = -m.height / 2 * s;
    final lw = m.advance * letterScale;
    final lh = (m.height - m.depth) * letterScale;
    final k = letterScale * s / em;
    final letter = GlyphSource(
      font,
      g,
      Affine(k, 0, 0, -k, cx - lw / 2 * s, cy + lh / 2 * s),
    );
    return Box(width, -cy + radius + stroke / 2, radius + cy + stroke / 2, [
      PathItem(
        _circle(cx, cy, radius),
        stroke: stroke,
        color: ctx.color,
        info: info(node),
      ),
      PathItem.glyph(letter, color: ctx.color, info: info(node)),
    ]);
  }

  /// ♁: a circle with a cross standing on it.
  Box _earth(LayoutContext ctx, SymbolNode node) {
    final s = ctx.scale;
    final stroke = 1.5 * ctx.c('fractionRuleThickness');
    final radius = 0.2 * s;
    final width = 2 * radius + stroke + 0.1 * s;
    final cx = width / 2;
    final cy = -radius - stroke / 2; // circle on the baseline
    final top = cy - radius - 0.4 * s;
    final bar = cy - radius - 0.2 * s;
    return Box(width, -top + stroke / 2, 0, [
      PathItem(
        [
          ..._circle(cx, cy, radius),
          MoveTo(cx, cy - radius),
          LineTo(cx, top),
          MoveTo(cx - 0.14 * s, bar),
          LineTo(cx + 0.14 * s, bar),
        ],
        stroke: stroke,
        color: ctx.color,
        info: info(node),
      ),
    ]);
  }

  // ---------------------------------------------------------------------
  // stmaryrd and wasysym glyphs with no Unicode character, drawn after
  // their METAFONT programs. Coordinates there are y up; [_up] turns
  // them into item coordinates (y down).

  static List<PathCommand> _up(List<PathCommand> p) => [
    for (final c in p)
      switch (c) {
        MoveTo(:final x, :final y) => MoveTo(x, -y),
        LineTo(:final x, :final y) => LineTo(x, -y),
        QuadTo() => QuadTo(c.cx, -c.cy, c.x, -c.y),
        CubicTo() => CubicTo(c.c1x, -c.c1y, c.c2x, -c.c2y, c.x, -c.y),
        ClosePath() => c,
      },
  ];

  static List<PathCommand> _mirrored(List<PathCommand> p, double w) => [
    for (final c in p)
      switch (c) {
        MoveTo(:final x, :final y) => MoveTo(w - x, y),
        LineTo(:final x, :final y) => LineTo(w - x, y),
        QuadTo() => QuadTo(w - c.cx, c.cy, w - c.x, c.y),
        CubicTo() => CubicTo(w - c.c1x, c.c1y, w - c.c2x, c.c2y, w - c.x, c.y),
        ClosePath() => c,
      },
  ];

  /// A box of [width] around strokes [path] (y up), from their extent.
  Box _strokedBox(
    double width,
    List<PathCommand> path,
    LayoutContext ctx,
    SymbolNode node, {
    double? stroke,
  }) {
    final thickness = stroke ?? 1.2 * ctx.c('fractionRuleThickness');
    var top = 0.0, bottom = 0.0;
    for (final c in path) {
      final ys = switch (c) {
        MoveTo(:final y) || LineTo(:final y) => [y],
        QuadTo() => [c.cy, c.y],
        CubicTo() => [c.c1y, c.c2y, c.y],
        ClosePath() => const <double>[],
      };
      for (final y in ys) {
        top = math.max(top, y);
        bottom = math.min(bottom, y);
      }
    }
    return Box(
      width,
      top + thickness / 2,
      math.max(0, -bottom + thickness / 2),
      [
        PathItem(
          _up(path),
          stroke: thickness,
          color: ctx.color,
          info: info(node),
        ),
      ],
    );
  }

  /// The bag spread of stmaryrd: between 5/4 and 3/2 of the x-height.
  double _bagSpread(LayoutContext ctx) => 1.375 * 0.431 * ctx.scale;

  /// \inplus (\niplus reversed): ∈ with its bar crossed by a short stem.
  Box _bagElement(
    LayoutContext ctx,
    SymbolNode node, {
    required bool reversed,
  }) {
    final u = ctx.scale / 18, rt = 0.04 * ctx.scale;
    final axis = ctx.c('axisHeight'), spread = _bagSpread(ctx);
    final w = 12 * u, x2 = 1.5 * u, x1 = w - x2, x4 = 0.5 * w + u;
    final top = axis + spread / 2, bottom = axis - spread / 2;
    final xs = x1 + 0.47 * (x2 - x1);
    final path = <PathCommand>[
      MoveTo(x1, top),
      LineTo(x4, top),
      _quarter(x4, top, x2, axis, horizontalFirst: true),
      _quarter(x2, axis, x4, bottom, horizontalFirst: false),
      LineTo(x1, bottom),
      MoveTo(x2, axis),
      LineTo(x1, axis),
      MoveTo(xs, top - 3 * rt),
      LineTo(xs, bottom + 3 * rt),
    ];
    return _strokedBox(w, reversed ? _mirrored(path, w) : path, ctx, node);
  }

  /// stmaryrd's \subsetpluseq, \supsetpluseq: ⊂ (⊃) with a + inside, and
  /// the bar of ⊆ below ([equal]).
  Box _subbag(
    LayoutContext ctx,
    SymbolNode node, {
    required bool sup,
    required bool equal,
  }) {
    final u = ctx.scale / 18, rt = 0.04 * ctx.scale;
    final axis = ctx.c('axisHeight'), spread = _bagSpread(ctx);
    final eqSpread = 0.5 * 0.431 * ctx.scale;
    final w = 14 * u, x2 = 1.5 * u, x1 = w - x2, x4 = 0.5 * w;
    final top = axis + (spread + (equal ? eqSpread : 0)) / 2;
    final bottom = top - spread, middle = (top + bottom) / 2;
    final xp = x1 + 0.4 * (x2 - x1);
    final half = (spread - 6 * rt) / 2;
    final path = <PathCommand>[
      MoveTo(x1, top),
      LineTo(x4, top),
      _quarter(x4, top, x2, middle, horizontalFirst: true),
      _quarter(x2, middle, x4, bottom, horizontalFirst: false),
      LineTo(x1, bottom),
      MoveTo(xp, middle + half),
      LineTo(xp, middle - half),
      MoveTo(xp - half, middle),
      LineTo(xp + half, middle),
      if (equal) ...[
        MoveTo(x2, bottom - eqSpread),
        LineTo(x1, bottom - eqSpread),
      ],
    ];
    return _strokedBox(w, sup ? _mirrored(path, w) : path, ctx, node);
  }

  /// \nplus (and \bignplus): ∩ with a + inside.
  Box _bagIntersection(
    LayoutContext ctx,
    SymbolNode node, {
    required bool big,
  }) {
    final s = ctx.scale, u = s / 18, rt = 0.04 * s;
    final display = ctx.isDisplay;
    final w = big ? (display ? 20 : 15) * u : 12 * u;
    final h = big ? (display ? 1.4 : 1.0) * s : 0.8 * 0.694 * s;
    final stroke = big ? 0.065 * s : 1.2 * ctx.c('fractionRuleThickness');
    final x1 = u, x4 = w - u, xm = w / 2;
    final shoulder = 2 / 3 * h, y8 = 0.47 * h;
    final x8 = x1 + 2 * (big ? stroke : rt), x9 = w - x8;
    final half = (x9 - x8) / 2;
    final path = <PathCommand>[
      MoveTo(x1, 0),
      LineTo(x1, shoulder),
      _quarter(x1, shoulder, xm, h, horizontalFirst: false),
      _quarter(xm, h, x4, shoulder, horizontalFirst: true),
      LineTo(x4, 0),
      MoveTo(x8, y8),
      LineTo(x9, y8),
      MoveTo(xm, y8 - half),
      LineTo(xm, y8 + half),
    ];
    final box = _strokedBox(w, path, ctx, node, stroke: stroke);
    return big ? _centerOnAxis(box, ctx) : box;
  }

  /// \bigparallel: two tall stems.
  Box _bigParallel(LayoutContext ctx, SymbolNode node) {
    final s = ctx.scale, u = s / 18;
    final display = ctx.isDisplay;
    final w = (display ? 10 : 8) * u, h = (display ? 1.4 : 1.0) * s;
    return _centerOnAxis(
      _strokedBox(
        w,
        [MoveTo(u, 0), LineTo(u, h), MoveTo(w - u, 0), LineTo(w - u, h)],
        ctx,
        node,
        stroke: 0.065 * s,
      ),
      ctx,
    );
  }

  /// \merge: two interlocking carets.
  Box _merge(LayoutContext ctx, SymbolNode node) {
    final u = ctx.scale / 18, h = 0.694 * ctx.scale;
    final w = 16 * u, x1 = 1.1 * u, x6 = w - x1;
    final x3 = x1 + 0.65 * (x6 - x1), x2 = (x1 + x3) / 2, dx = x6 - x3;
    return _strokedBox(
      w,
      [
        MoveTo(x1, 0),
        LineTo(x2, h),
        LineTo(x3, 0),
        MoveTo(x1 + dx, 0),
        LineTo(x2 + dx, h),
        LineTo(x6, 0),
      ],
      ctx,
      node,
    );
  }

  /// \moo: the Chinese 木 (tree), a cross whose stem splits into legs.
  Box _moo(LayoutContext ctx, SymbolNode node) {
    final u = ctx.scale / 18, axis = ctx.c('axisHeight');
    final w = 14 * u, xm = w / 2, x5 = 2 * u, x6 = w - x5;
    final x7 = x5 + 0.4 * (xm - x5), x8 = w - x7, y5 = 0.3 * axis;
    return _strokedBox(
      w,
      [
        MoveTo(xm, 2 * axis),
        LineTo(xm, axis),
        CubicTo(xm, 0.45 * axis, x7 + 0.55 * (xm - x7), 0, x7, 0),
        CubicTo(x7 - 0.55 * (x7 - x5), 0, x5, 0.55 * y5, x5, y5),
        MoveTo(xm, axis),
        CubicTo(xm, 0.45 * axis, x8 - 0.55 * (x8 - xm), 0, x8, 0),
        CubicTo(x8 + 0.55 * (x6 - x8), 0, x6, 0.55 * y5, x6, y5),
        MoveTo(x5, axis),
        LineTo(x6, axis),
      ],
      ctx,
      node,
    );
  }

  /// The accumulate symbols: curly ⋏ with an arrowhead at its apex
  /// ([apexHead]) or at its feet; [flip] turns it into curly ⋎.
  Box _accumulate(
    LayoutContext ctx,
    SymbolNode node, {
    required bool apexHead,
    required bool flip,
  }) {
    final s = ctx.scale, u = s / 18;
    final h = 0.694 * s, d = 0.194 * s, w = 12 * u, xm = w / 2;
    final y4 = h - (0.431 * s + d);
    final c1 = (0.6 * xm, -d + 0.6 * (y4 + d));
    final c2y = y4 + 0.3 * (h - y4);
    final headLength = 0.2 * s;
    List<PathCommand> head(double tx, double ty, double dx, double dy) {
      final a = math.atan2(dy, dx) + math.pi;
      return [
        MoveTo(
          tx + headLength * math.cos(a + 0.6),
          ty + headLength * math.sin(a + 0.6),
        ),
        LineTo(tx, ty),
        LineTo(
          tx + headLength * math.cos(a - 0.6),
          ty + headLength * math.sin(a - 0.6),
        ),
      ];
    }

    var path = <PathCommand>[
      MoveTo(0, -d),
      CubicTo(c1.$1, c1.$2, xm, c2y, xm, h),
      MoveTo(w, -d),
      CubicTo(w - c1.$1, c1.$2, xm, c2y, xm, h),
      if (apexHead)
        ...head(xm, h, 0, 1)
      else ...[
        ...head(0, -d, -c1.$1, -d - c1.$2),
        ...head(w, -d, c1.$1, -d - c1.$2),
      ],
    ];
    if (flip) {
      // yscaled -1 shifted (0, h - d).
      path = [
        for (final c in path)
          switch (c) {
            MoveTo(:final x, :final y) => MoveTo(x, h - d - y),
            LineTo(:final x, :final y) => LineTo(x, h - d - y),
            CubicTo() => CubicTo(
              c.c1x,
              h - d - c.c1y,
              c.c2x,
              h - d - c.c2y,
              c.x,
              h - d - c.y,
            ),
            _ => c,
          },
      ];
    }
    return _strokedBox(w, path, ctx, node);
  }

  /// \leftrightarroweq: ↔ over a bar.
  Box _leftRightArrowEq(LayoutContext ctx, SymbolNode node) {
    final s = ctx.scale, u = s / 18, axis = ctx.c('axisHeight');
    final w = 14 * u, spread = 0.5 * 0.431 * s;
    final yt = axis + spread / 2, yb = axis - spread / 2;
    final back = 3 * u, rise = 0.24 * 0.694 * s;
    final l = 0.75 * u, r = w - 0.75 * u;
    return _strokedBox(
      w,
      [
        MoveTo(l, yt),
        LineTo(r, yt),
        MoveTo(r - back, yt + rise),
        LineTo(r, yt),
        LineTo(r - back, yt - rise),
        MoveTo(l + back, yt + rise),
        LineTo(l, yt),
        LineTo(l + back, yt - rise),
        MoveTo(u, yb),
        LineTo(w - u, yb),
      ],
      ctx,
      node,
    );
  }

  /// wasysym's \bell: a filled bell with its clapper.
  Box _bell(LayoutContext ctx, SymbolNode node) {
    final s = ctx.scale, u = s / 18, axis = ctx.c('axisHeight');
    final w = 1.7 * axis + u, h = 1.9 * axis, stem = 0.06 * s;
    final x11 = u, xm = w / 2, x17 = w - u;
    final y11 = 1.5 * u, y12 = y11 + stem;
    final x13 = x11 + (xm - x11) / 3, y13 = (y12 + h) / 2;
    final x15 = w - x13;
    final outline = <PathCommand>[
      MoveTo(x11, y11),
      LineTo(x11, y12),
      CubicTo(
        x11 + 0.8 * (x13 - x11),
        y12,
        x13,
        y13 - 0.5 * (y13 - y12),
        x13,
        y13,
      ),
      CubicTo(x13, y13 + 0.55 * (h - y13), xm - 0.6 * (xm - x13), h, xm, h),
      CubicTo(xm + 0.6 * (x15 - xm), h, x15, y13 + 0.55 * (h - y13), x15, y13),
      CubicTo(
        x15,
        y13 - 0.5 * (y13 - y12),
        x17 - 0.8 * (x17 - x15),
        y12,
        x17,
        y12,
      ),
      LineTo(x17, y11),
      const ClosePath(),
    ];
    return Box(w, h, 0, [
      PathItem(
        [..._up(outline), ..._circle(xm, -0.8 * u, 0.8 * u)],
        fill: true,
        color: ctx.color,
        info: info(node),
      ),
    ]);
  }

  /// wasysym's \Leftcircle / \Rightcircle: a half circle closed by its
  /// diameter.
  Box _halfCircle(LayoutContext ctx, SymbolNode node, {required bool left}) {
    final u = ctx.scale / 18, axis = ctx.c('axisHeight');
    final w = 14 * u, r = 6 * u, xm = w / 2;
    final side = left ? xm - r : xm + r;
    return _strokedBox(
      w,
      [
        MoveTo(xm, axis + r),
        LineTo(xm, axis - r),
        _quarter(xm, axis - r, side, axis, horizontalFirst: true),
        _quarter(side, axis, xm, axis + r, horizontalFirst: false),
      ],
      ctx,
      node,
      stroke: 0.8 * ctx.c('fractionRuleThickness'),
    );
  }

  /// wasysym's \hexstar (\varhexstar turned a quarter): three crossing
  /// strokes.
  Box _hexastar(LayoutContext ctx, SymbolNode node, {required bool vertical}) {
    final u = ctx.scale / 18, axis = ctx.c('axisHeight');
    final a = 2.3 * axis / math.sqrt(3);
    final w = (vertical ? 2.3 : 2.65) * axis + 2 * u, xm = w / 2;
    final path = <PathCommand>[
      for (var k = 0; k < 3; k++)
        ...() {
          final angle = (vertical ? math.pi / 2 : 0) + k * math.pi / 3;
          final dx = a * math.cos(angle), dy = a * math.sin(angle);
          return [MoveTo(xm - dx, axis - dy), LineTo(xm + dx, axis + dy)];
        }(),
    ];
    return _strokedBox(
      w,
      path,
      ctx,
      node,
      stroke: 0.8 * ctx.c('fractionRuleThickness'),
    );
  }

  /// wasysym's \VHF: three close waves.
  Box _veryHighFrequency(LayoutContext ctx, SymbolNode node) {
    final s = ctx.scale, u = s / 18, axis = ctx.c('axisHeight');
    final w = 14 * u, a = 0.45 * axis, b = axis + 0.04 * s;
    return _strokedBox(
      w,
      [
        for (final dy in [-b / 3, 0.0, b / 3])
          for (var i = 0; i <= 32; i++)
            () {
              final t = i / 32;
              final x = u + t * (w - 2 * u);
              final y = axis + dy + a * math.sin(2 * math.pi * t);
              return i == 0 ? MoveTo(x, y) as PathCommand : LineTo(x, y);
            }(),
      ],
      ctx,
      node,
    );
  }

  /// wasysym's \ataribox: a black box with a diamond cut through it.
  Box _atariBox(LayoutContext ctx, SymbolNode node) {
    final h = 0.694 * ctx.scale, w = 33 / 45 * h;
    final a = w / 2, b = h / 2, d = 0.075 * w;
    final l = math.sqrt(a * a + b * b);
    final ai = a - d * l / b, bi = b - d * l / a;
    final shapes = <PathCommand>[
      // The four corners outside the cut.
      for (final (cx, cy, sx, sy) in [
        (0.0, 0.0, 1.0, 1.0),
        (w, 0.0, -1.0, 1.0),
        (w, h, -1.0, -1.0),
        (0.0, h, 1.0, -1.0),
      ]) ...[
        MoveTo(cx, cy),
        LineTo(cx + sx * ai, cy),
        LineTo(cx, cy + sy * bi),
        const ClosePath(),
      ],
      // The diamond inside it.
      MoveTo(a - ai, b),
      LineTo(a, b - bi),
      LineTo(a + ai, b),
      LineTo(a, b + bi),
      const ClosePath(),
    ];
    return Box(w, h, 0, [
      PathItem(_up(shapes), fill: true, color: ctx.color, info: info(node)),
    ]);
  }

  /// wasysym's \APLstar: five spokes from a centre.
  Box _pentastar(LayoutContext ctx, SymbolNode node) {
    final u = ctx.scale / 18, axis = ctx.c('axisHeight');
    final w = 14 * u, h = axis + 6 * u, r = h / 2;
    return _strokedBox(
      w,
      [
        for (var k = 0; k < 5; k++) ...[
          MoveTo(w / 2, h / 2),
          LineTo(
            w / 2 + r * math.cos(math.pi / 2 + k * 2 * math.pi / 5),
            h / 2 + r * math.sin(math.pi / 2 + k * 2 * math.pi / 5),
          ),
        ],
      ],
      ctx,
      node,
      stroke: 0.8 * ctx.c('fractionRuleThickness'),
    );
  }

  /// A brace piece: a quarter arc between a horizontal stroke on the
  /// baseline and a vertical end, which points down (ld, rd: hanging
  /// below) or up (lu, ru: rising above); [right] puts the vertical end
  /// on the right.
  Box _bracePiece(
    LayoutContext ctx,
    SymbolNode node, {
    required bool right,
    required bool up,
  }) {
    final s = ctx.scale;
    final w = 0.45 * s, r = 0.2 * s, stroke = 0.08 * s;
    final dir = up ? 1.0 : -1.0;
    // Drawn with the vertical end on the left, then mirrored.
    final path = <PathCommand>[
      MoveTo(stroke / 2, dir * r),
      _quarter(stroke / 2, dir * r, stroke / 2 + r, 0, horizontalFirst: false),
      LineTo(w, 0),
    ];
    return _strokedBox(
      w,
      right ? _mirrored(path, w) : path,
      ctx,
      node,
      stroke: stroke,
    );
  }

  /// The hook of ↪ (\lhook, before an arrow) or ↩ (\rhook, after one):
  /// from the shaft at the axis round to a short stroke above it.
  Box _hook(LayoutContext ctx, SymbolNode node, {required bool left}) {
    final s = ctx.scale, axis = ctx.c('axisHeight');
    final r = 0.11 * s, w = 0.3 * s;
    final path = <PathCommand>[
      MoveTo(w, axis),
      LineTo(r, axis),
      _quarter(r, axis, 0, axis + r, horizontalFirst: true),
      _quarter(0, axis + r, r, axis + 2 * r, horizontalFirst: false),
      LineTo(0.6 * w, axis + 2 * r),
    ];
    return _strokedBox(w, left ? path : _mirrored(path, w), ctx, node);
  }
}

/// [c] scaled by [s] about the origin.
PathCommand _scaleCommand(PathCommand c, double s) => switch (c) {
  MoveTo(:final x, :final y) => MoveTo(x * s, y * s),
  LineTo(:final x, :final y) => LineTo(x * s, y * s),
  QuadTo() => QuadTo(c.cx * s, c.cy * s, c.x * s, c.y * s),
  CubicTo() => CubicTo(
    c.c1x * s,
    c.c1y * s,
    c.c2x * s,
    c.c2y * s,
    c.x * s,
    c.y * s,
  ),
  ClosePath() => c,
};
