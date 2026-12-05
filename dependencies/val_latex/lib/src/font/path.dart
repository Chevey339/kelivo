import 'dart:math' as math;

/// A command of a glyph outline. Coordinates are in font units, y up.
sealed class PathCommand {
  const PathCommand();
}

/// Starts a new contour.
final class MoveTo extends PathCommand {
  /// Creates a move.
  const MoveTo(this.x, this.y);

  /// Target x.
  final double x;

  /// Target y.
  final double y;

  @override
  String toString() => 'M$x,$y';
}

/// Straight line.
final class LineTo extends PathCommand {
  /// Creates a line.
  const LineTo(this.x, this.y);

  /// Target x.
  final double x;

  /// Target y.
  final double y;

  @override
  String toString() => 'L$x,$y';
}

/// Quadratic Bézier (TrueType outlines).
final class QuadTo extends PathCommand {
  /// Creates a quadratic curve.
  const QuadTo(this.cx, this.cy, this.x, this.y);

  /// Control point x.
  final double cx;

  /// Control point y.
  final double cy;

  /// Target x.
  final double x;

  /// Target y.
  final double y;

  @override
  String toString() => 'Q$cx,$cy $x,$y';
}

/// Cubic Bézier (CFF outlines).
final class CubicTo extends PathCommand {
  /// Creates a cubic curve.
  const CubicTo(this.c1x, this.c1y, this.c2x, this.c2y, this.x, this.y);

  /// First control point x.
  final double c1x;

  /// First control point y.
  final double c1y;

  /// Second control point x.
  final double c2x;

  /// Second control point y.
  final double c2y;

  /// Target x.
  final double x;

  /// Target y.
  final double y;

  @override
  String toString() => 'C$c1x,$c1y $c2x,$c2y $x,$y';
}

/// Closes the current contour.
final class ClosePath extends PathCommand {
  /// Creates a close.
  const ClosePath();

  @override
  String toString() => 'Z';
}

/// An axis-aligned rectangle in font units, y up.
final class GlyphBounds {
  /// Creates bounds.
  const GlyphBounds(this.xMin, this.yMin, this.xMax, this.yMax);

  /// Empty bounds at the origin (space glyphs).
  static const empty = GlyphBounds(0, 0, 0, 0);

  /// Left edge.
  final double xMin;

  /// Bottom edge (negative below the baseline).
  final double yMin;

  /// Right edge.
  final double xMax;

  /// Top edge.
  final double yMax;

  @override
  String toString() => 'GlyphBounds($xMin, $yMin, $xMax, $yMax)';
}

/// A glyph outline.
final class GlyphPath {
  /// Creates a path from [commands].
  GlyphPath(this.commands);

  /// The commands, in order.
  final List<PathCommand> commands;

  GlyphBounds? _bounds;

  /// Tight bounds of the ink, including curve extrema.
  GlyphBounds get bounds => _bounds ??= _computeBounds();

  /// Whether there is no ink.
  bool get isEmpty => commands.isEmpty;

  GlyphBounds _computeBounds() {
    var xMin = double.infinity, yMin = double.infinity;
    var xMax = double.negativeInfinity, yMax = double.negativeInfinity;
    void add(double x, double y) {
      if (x < xMin) xMin = x;
      if (x > xMax) xMax = x;
      if (y < yMin) yMin = y;
      if (y > yMax) yMax = y;
    }

    var cx = 0.0, cy = 0.0;
    for (final c in commands) {
      switch (c) {
        case MoveTo(:final x, :final y):
          add(x, y);
          cx = x;
          cy = y;
        case LineTo(:final x, :final y):
          add(x, y);
          cx = x;
          cy = y;
        case QuadTo():
          add(c.x, c.y);
          for (final t in _quadExtrema(cx, c.cx, c.x)) {
            add(_quad(cx, c.cx, c.x, t), _quad(cy, c.cy, c.y, t));
          }
          for (final t in _quadExtrema(cy, c.cy, c.y)) {
            add(_quad(cx, c.cx, c.x, t), _quad(cy, c.cy, c.y, t));
          }
          cx = c.x;
          cy = c.y;
        case CubicTo():
          add(c.x, c.y);
          for (final t in [
            ..._cubicExtrema(cx, c.c1x, c.c2x, c.x),
            ..._cubicExtrema(cy, c.c1y, c.c2y, c.y),
          ]) {
            add(
              _cubic(cx, c.c1x, c.c2x, c.x, t),
              _cubic(cy, c.c1y, c.c2y, c.y, t),
            );
          }
          cx = c.x;
          cy = c.y;
        case ClosePath():
          break;
      }
    }
    if (xMin == double.infinity) return GlyphBounds.empty;
    return GlyphBounds(xMin, yMin, xMax, yMax);
  }

  static double _quad(double a, double b, double c, double t) {
    final mt = 1 - t;
    return mt * mt * a + 2 * mt * t * b + t * t * c;
  }

  static List<double> _quadExtrema(double a, double b, double c) {
    final d = a - 2 * b + c;
    if (d == 0) return const [];
    final t = (a - b) / d;
    return t > 0 && t < 1 ? [t] : const [];
  }

  static double _cubic(double a, double b, double c, double d, double t) {
    final mt = 1 - t;
    return mt * mt * mt * a +
        3 * mt * mt * t * b +
        3 * mt * t * t * c +
        t * t * t * d;
  }

  static List<double> _cubicExtrema(
    double p0,
    double p1,
    double p2,
    double p3,
  ) {
    // Derivative: 3[(p1-p0)(1-t)^2 + 2(p2-p1)(1-t)t + (p3-p2)t^2]
    final a = -p0 + 3 * p1 - 3 * p2 + p3;
    final b = 2 * (p0 - 2 * p1 + p2);
    final c = p1 - p0;
    final out = <double>[];
    if (a.abs() < 1e-12) {
      if (b.abs() > 1e-12) {
        final t = -c / b;
        if (t > 0 && t < 1) out.add(t);
      }
      return out;
    }
    final disc = b * b - 4 * a * c;
    if (disc < 0) return out;
    final s = math.sqrt(disc);
    for (final t in [(-b + s) / (2 * a), (-b - s) / (2 * a)]) {
      if (t > 0 && t < 1) out.add(t);
    }
    return out;
  }

  /// This outline reflected left-to-right within an advance of [width]
  /// font units (`x' = width - x`).
  GlyphPath mirrored(double width) => GlyphPath([
    for (final c in commands)
      switch (c) {
        MoveTo(:final x, :final y) => MoveTo(width - x, y),
        LineTo(:final x, :final y) => LineTo(width - x, y),
        QuadTo() => QuadTo(width - c.cx, c.cy, width - c.x, c.y),
        CubicTo() => CubicTo(
          width - c.c1x,
          c.c1y,
          width - c.c2x,
          c.c2y,
          width - c.x,
          c.y,
        ),
        ClosePath() => c,
      },
  ]);

  /// SVG path data (y flipped to screen coordinates, scaled by [scale]).
  String toSvgPathData({double scale = 1, double dx = 0, double dy = 0}) {
    String n(double v) {
      final r = (v * 100).roundToDouble() / 100;
      return r == r.roundToDouble() ? r.toInt().toString() : r.toString();
    }

    String x(double v) => n(dx + v * scale);
    String y(double v) => n(dy - v * scale);
    final b = StringBuffer();
    for (final c in commands) {
      switch (c) {
        case MoveTo():
          b.write('M${x(c.x)} ${y(c.y)}');
        case LineTo():
          b.write('L${x(c.x)} ${y(c.y)}');
        case QuadTo():
          b.write('Q${x(c.cx)} ${y(c.cy)} ${x(c.x)} ${y(c.y)}');
        case CubicTo():
          b.write(
            'C${x(c.c1x)} ${y(c.c1y)} ${x(c.c2x)} ${y(c.c2y)} '
            '${x(c.x)} ${y(c.y)}',
          );
        case ClosePath():
          b.write('Z');
      }
    }
    return b.toString();
  }
}
