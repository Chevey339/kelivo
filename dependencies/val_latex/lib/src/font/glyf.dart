import 'gvar.dart';
import 'path.dart';
import 'reader.dart';

/// TrueType outlines from the `glyf` and `loca` tables, moved by glyph
/// variations (`gvar`) when an instance of a variable font asks.
final class GlyfOutlines {
  /// Creates a reader. [longOffsets] is `head.indexToLocFormat == 1`.
  /// With [variations], [metrics] gives a glyph's `hmtx` advance and left
  /// side bearing (for its phantom points).
  GlyfOutlines(
    this._r, {
    required this.glyfOffset,
    required this.locaOffset,
    required this.glyphCount,
    required this.longOffsets,
    this.variations,
    this.metrics,
  });

  final FontReader _r;

  /// Start of `glyf`.
  final int glyfOffset;

  /// Start of `loca`.
  final int locaOffset;

  /// Number of glyphs (from `maxp`).
  final int glyphCount;

  /// Whether `loca` uses 32-bit offsets.
  final bool longOffsets;

  /// The instance's glyph variations, or null for the default outlines.
  final GlyphVariations? variations;

  /// A glyph's advance and left side bearing, font units.
  final (int, int) Function(int gid)? metrics;

  (int, int) _range(int gid) {
    if (longOffsets) {
      return (_r.u32(locaOffset + gid * 4), _r.u32(locaOffset + gid * 4 + 4));
    }
    return (
      _r.u16(locaOffset + gid * 2) * 2,
      _r.u16(locaOffset + gid * 2 + 2) * 2,
    );
  }

  /// The outline of [gid].
  GlyphPath outline(int gid) {
    final commands = <PathCommand>[];
    _visits = 0;
    _path.clear();
    _append(gid, commands, _Transform.identity, 0);
    return GlyphPath(commands);
  }

  /// Glyphs drawn for the outline being built, components included.
  int _visits = 0;

  /// The composite glyphs the outline being built is inside.
  final List<int> _path = [];

  /// The most glyphs one outline may draw: composites up to 8 deep with
  /// many components each would otherwise let a damaged font build an
  /// exponentially large outline (HarfBuzz bounds composite operations
  /// likewise).
  static const maxComponents = 1 << 12;

  /// The advance of [gid] at the instance, from its varied phantom points
  /// (for fonts without `HVAR`), or null without variations.
  double? advance(int gid) {
    if (variations == null || gid < 0 || gid >= glyphCount) return null;
    final (start, end) = _range(gid);
    final base = end <= start ? null : glyfOffset + start;
    final List<double> xs, ys;
    if (base == null) {
      (xs, ys) = _withPhantoms(gid, null, const [], const []);
      variations!.apply(gid, xs, ys, const []);
    } else if (_r.i16(base) >= 0) {
      (xs, ys, _, _) = _simplePoints(gid, base, _r.i16(base));
    } else {
      final components = _components(base);
      (xs, ys) = _withPhantoms(
        gid,
        base,
        [for (final c in components) c.dx],
        [for (final c in components) c.dy],
      );
      variations!.apply(gid, xs, ys, const []);
    }
    final n = xs.length;
    return xs[n - 3] - xs[n - 4];
  }

  /// [xs], [ys] followed by [gid]'s four phantom points (OpenType "gvar":
  /// left and right side bearing points, then top and bottom).
  (List<double>, List<double>) _withPhantoms(
    int gid,
    int? base,
    List<double> xs,
    List<double> ys,
  ) {
    final (advance, lsb) = metrics?.call(gid) ?? (0, 0);
    final xMin = base == null ? 0 : _r.i16(base + 2);
    final left = (xMin - lsb).toDouble();
    return ([...xs, left, left + advance, 0, 0], [...ys, 0, 0, 0, 0]);
  }

  void _append(int gid, List<PathCommand> out, _Transform m, int depth) {
    if (gid < 0 || gid >= glyphCount || depth > 8) return;
    // A composite that contains itself is drawn once.
    if (_path.contains(gid) || ++_visits > maxComponents) return;
    final (start, end) = _range(gid);
    if (end <= start) return; // empty glyph
    final base = glyfOffset + start;
    final contours = _r.i16(base);
    if (contours >= 0) {
      _simple(gid, base, contours, out, m);
    } else {
      _composite(gid, base, out, m, depth);
    }
  }

  /// A simple glyph's points (after variation, with its phantom points
  /// when varied), on-curve flags and contour ends.
  (List<double>, List<double>, List<int>, List<int>) _simplePoints(
    int gid,
    int base,
    int contours,
  ) {
    final endPts = [
      for (var i = 0; i < contours; i++) _r.u16(base + 10 + i * 2),
    ];
    final nPoints = endPts.isEmpty ? 0 : endPts.last + 1;
    final instrLen = _r.u16(base + 10 + contours * 2);
    var p = base + 12 + contours * 2 + instrLen;
    final flags = <int>[];
    while (flags.length < nPoints) {
      final f = _r.u8(p++);
      flags.add(f);
      if (f & 8 != 0) {
        final repeat = _r.u8(p++);
        for (var k = 0; k < repeat; k++) {
          flags.add(f);
        }
      }
    }
    var xs = List<double>.filled(nPoints, 0);
    var ys = List<double>.filled(nPoints, 0);
    var v = 0;
    for (var i = 0; i < nPoints; i++) {
      final f = flags[i];
      if (f & 2 != 0) {
        final d = _r.u8(p++);
        v += f & 16 != 0 ? d : -d;
      } else if (f & 16 == 0) {
        v += _r.i16(p);
        p += 2;
      }
      xs[i] = v.toDouble();
    }
    v = 0;
    for (var i = 0; i < nPoints; i++) {
      final f = flags[i];
      if (f & 4 != 0) {
        final d = _r.u8(p++);
        v += f & 32 != 0 ? d : -d;
      } else if (f & 32 == 0) {
        v += _r.i16(p);
        p += 2;
      }
      ys[i] = v.toDouble();
    }
    final gvar = variations;
    if (gvar != null) {
      (xs, ys) = _withPhantoms(gid, base, xs, ys);
      gvar.apply(gid, xs, ys, endPts);
    }
    return (xs, ys, flags, endPts);
  }

  void _simple(
    int gid,
    int base,
    int contours,
    List<PathCommand> out,
    _Transform m,
  ) {
    final (xs, ys, flags, endPts) = _simplePoints(gid, base, contours);
    var first = 0;
    for (final last in endPts) {
      _contour(first, last, xs, ys, flags, out, m);
      first = last + 1;
    }
  }

  void _contour(
    int first,
    int last,
    List<double> xs,
    List<double> ys,
    List<int> flags,
    List<PathCommand> out,
    _Transform m,
  ) {
    final n = last - first + 1;
    if (n <= 0) return;
    bool on(int i) => flags[first + (i % n)] & 1 != 0;
    (double, double) pt(int i) =>
        m.apply(xs[first + (i % n)], ys[first + (i % n)]);

    // Start at an on-curve point, or the midpoint of two off-curve points.
    var startIndex = 0;
    while (startIndex < n && !on(startIndex)) {
      startIndex++;
    }
    double sx, sy;
    if (startIndex == n) {
      final (ax, ay) = pt(0);
      final (bx, by) = pt(1);
      sx = (ax + bx) / 2;
      sy = (ay + by) / 2;
      startIndex = 0;
    } else {
      (sx, sy) = pt(startIndex);
    }
    out.add(MoveTo(sx, sy));
    double? cx, cy;
    for (var k = 1; k <= n; k++) {
      final i = startIndex + k;
      final (px, py) = pt(i);
      if (on(i)) {
        if (cx != null) {
          out.add(QuadTo(cx, cy!, px, py));
          cx = null;
        } else {
          out.add(LineTo(px, py));
        }
      } else {
        if (cx != null) {
          final mx = (cx + px) / 2, my = (cy! + py) / 2;
          out.add(QuadTo(cx, cy, mx, my));
        }
        cx = px;
        cy = py;
      }
    }
    if (cx != null) out.add(QuadTo(cx, cy!, sx, sy));
    out.add(const ClosePath());
  }

  /// A composite glyph's components, in order.
  List<_Component> _components(int base) {
    final out = <_Component>[];
    var p = base + 10;
    while (true) {
      final flags = _r.u16(p);
      final glyph = _r.u16(p + 2);
      p += 4;
      double dx, dy;
      if (flags & 1 != 0) {
        dx = _r.i16(p).toDouble();
        dy = _r.i16(p + 2).toDouble();
        p += 4;
      } else {
        dx = _r.i8(p).toDouble();
        dy = _r.i8(p + 1).toDouble();
        p += 2;
      }
      var a = 1.0, b = 0.0, c = 0.0, d = 1.0;
      double f2dot14(int o) => _r.i16(o) / 16384;
      if (flags & 8 != 0) {
        a = d = f2dot14(p);
        p += 2;
      } else if (flags & 0x40 != 0) {
        a = f2dot14(p);
        d = f2dot14(p + 2);
        p += 4;
      } else if (flags & 0x80 != 0) {
        a = f2dot14(p);
        b = f2dot14(p + 2);
        c = f2dot14(p + 4);
        d = f2dot14(p + 6);
        p += 8;
      }
      // Point-matching (ARGS_ARE_XY_VALUES unset) is rare; treat as offset 0.
      if (flags & 2 == 0) {
        dx = 0;
        dy = 0;
      }
      out.add(
        _Component(
          glyph,
          _Transform(a, b, c, d, dx, dy),
          byOffset: flags & 2 != 0,
        ),
      );
      if (flags & 0x20 == 0) break;
    }
    return out;
  }

  void _composite(
    int gid,
    int base,
    List<PathCommand> out,
    _Transform m,
    int depth,
  ) {
    final components = _components(base);
    final gvar = variations;
    if (gvar != null) {
      // Each component's offset is one point of the glyph's variations.
      final (xs, ys) = _withPhantoms(
        gid,
        base,
        [for (final c in components) c.dx],
        [for (final c in components) c.dy],
      );
      gvar.apply(gid, xs, ys, const []);
      for (var i = 0; i < components.length; i++) {
        final c = components[i], t = c.transform;
        if (!c.byOffset) continue;
        components[i] = _Component(
          c.glyph,
          _Transform(t.a, t.b, t.c, t.d, xs[i], ys[i]),
          byOffset: true,
        );
      }
    }
    _path.add(gid);
    try {
      for (final c in components) {
        _append(c.glyph, out, m.then(c.transform), depth + 1);
      }
    } finally {
      _path.removeLast();
    }
  }
}

final class _Component {
  const _Component(this.glyph, this.transform, {required this.byOffset});

  final int glyph;
  final _Transform transform;

  /// Placed by its offset (ARGS_ARE_XY_VALUES), not by matching points.
  final bool byOffset;

  double get dx => transform.e;
  double get dy => transform.f;
}

final class _Transform {
  const _Transform(this.a, this.b, this.c, this.d, this.e, this.f);

  static const identity = _Transform(1, 0, 0, 1, 0, 0);

  final double a, b, c, d, e, f;

  (double, double) apply(double x, double y) =>
      (a * x + c * y + e, b * x + d * y + f);

  /// This transform applied after [inner].
  _Transform then(_Transform inner) => _Transform(
    a * inner.a + c * inner.b,
    b * inner.a + d * inner.b,
    a * inner.c + c * inner.d,
    b * inner.c + d * inner.d,
    a * inner.e + c * inner.f + e,
    b * inner.e + d * inner.f + f,
  );
}
