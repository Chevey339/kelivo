import 'dart:math' as math;

import '../font/path.dart';

/// A symbol neither bundled font has, drawn as a filled outline: check
/// marks, crosses, a heavy exclamation mark and heavy arrows (the
/// Dingbats people type for ✔ / ✘ in exercises and tables), and the
/// arrows of Miscellaneous Symbols and Arrows (U+2B00–2BFF) the fonts
/// lack.
///
/// Lengths are em at size 1; [commands] are y down with the baseline at
/// 0. Filled contours are wound one way (the nonzero rule fills their
/// union) and holes the other, so the same shape serves math and the
/// pure-Dart text shaper.
final class DrawnSymbol {
  /// Creates a drawn symbol.
  const DrawnSymbol(this.advance, this.height, this.depth, this.commands);

  /// Advance width.
  final double advance;

  /// Height above the baseline.
  final double height;

  /// Depth below the baseline.
  final double depth;

  /// The outline, y down.
  final List<PathCommand> commands;
}

/// [cp] drawn, or null when it is not one of the drawn symbols.
DrawnSymbol? drawnSymbol(int cp) {
  if (!isDrawnSymbol(cp)) return null;
  return _drawn[cp] ??= _draw(cp);
}

/// Whether [cp] is one of the drawn symbols.
bool isDrawnSymbol(int cp) =>
    _drawnCodePoints.contains(cp) ||
    _drawnArrows.any((r) => cp >= r.$1 && cp <= r.$2);

const _drawnCodePoints = {
  0x2705, 0x2714, 0x2715, 0x2716, 0x2717, 0x2718, 0x274C, 0x274E, //
  0x2757, 0x2794, 0x279C, 0x2B95,
};

/// The arrows of U+2B00–2BFF neither bundled font has, as ranges.
const _drawnArrows = [
  (0x2B00, 0x2B03), (0x2B08, 0x2B0B), (0x2B0E, 0x2B11), (0x2B4D, 0x2B4F), //
  (0x2B5A, 0x2B73), (0x2B76, 0x2B94), (0x2B98, 0x2BB8), (0x2BEC, 0x2BEF),
];

final Map<int, DrawnSymbol> _drawn = {};

/// The math axis of Latin Modern, where arrows and crosses centre.
const double _axis = 0.25;

DrawnSymbol _draw(int cp) => switch (cp) {
  // ✔ heavy check mark.
  0x2714 => _shape(0.85, [
    _polyline([(0.08, 0.36), (0.32, 0.07), (0.78, 0.70)], 0.065),
  ]),
  // ✅ white heavy check mark: a check in a square.
  0x2705 => _shape(0.92, [
    ..._squareRing(0.06, -0.05, 0.86, 0.75, 0.05),
    _polyline([(0.20, 0.36), (0.39, 0.15), (0.72, 0.58)], 0.06),
  ]),
  // ✕ ✖ multiplication X, light and heavy; ❌ cross mark.
  0x2715 => _shape(0.8, _cross(0.4, _axis, 0.25, 0.032)),
  0x2716 => _shape(0.8, _cross(0.4, _axis, 0.27, 0.07)),
  0x274C => _shape(0.9, _cross(0.45, _axis, 0.33, 0.08)),
  // ✗ ✘ ballot X, light and heavy: a hand-drawn cross, one stroke longer.
  0x2717 => _shape(0.8, [
    _polyline([(0.10, 0.02), (0.70, 0.68)], 0.035),
    _polyline([(0.16, 0.62), (0.66, 0.06)], 0.035),
  ]),
  0x2718 => _shape(0.8, [
    _polyline([(0.10, 0.02), (0.70, 0.68)], 0.07),
    _polyline([(0.16, 0.62), (0.66, 0.06)], 0.07),
  ]),
  // ❎ negative squared cross mark: a cross in a square.
  0x274E => _shape(0.92, [
    ..._squareRing(0.06, -0.05, 0.86, 0.75, 0.05),
    ..._cross(0.46, 0.35, 0.2, 0.055),
  ]),
  // ❗ heavy exclamation mark: a tapered bar over a dot.
  0x2757 => _shape(0.5, [
    _polygon([(0.15, 0.72), (0.35, 0.72), (0.29, 0.22), (0.21, 0.22)]),
    _circle(0.25, 0.07, 0.075),
  ]),
  // ➔ heavy wide-headed rightwards arrow; ➜ heavy round-tipped; ⮕
  // rightwards black arrow.
  0x2794 => _shape(1.0, [_arrow(0.06, 0.94, 0.07, 0.24, 0.36)]),
  0x279C => _shape(1.0, [_arrow(0.06, 0.94, 0.09, 0.2, 0.3)]),
  0x2B95 => _shape(1.0, [_arrow(0.06, 0.94, 0.06, 0.2, 0.3)]),
  _ => _drawArrow(cp),
};

// Directions, in degrees anticlockwise from rightwards, in the orders
// Unicode lists them.
const _lurd = [180.0, 90.0, 0.0, 270.0];
const _nwNeSeSw = [135.0, 45.0, 315.0, 225.0];
const _neNwSeSw = [45.0, 135.0, 315.0, 225.0];

/// The eight bent and curved arrows of U+2BA0–2BB7, in their order: the
/// direction they start in and the one their tip points.
const _bends = [
  (270.0, 180.0), (270.0, 0.0), (90.0, 180.0), (90.0, 0.0), //
  (180.0, 90.0), (0.0, 90.0), (180.0, 270.0), (0.0, 270.0),
];

/// Light arrows (U+2B60…): half the stroke, half the head and its length.
const _light = (0.03, 0.12, 0.22);

/// Heavy arrows (black curved and ribbon arrows).
const _heavy = (0.07, 0.19, 0.27);

DrawnSymbol _drawArrow(int cp) => switch (cp) {
  // ⬀ ⬁ ⬂ ⬃ diagonal white arrows; ⬈ ⬉ ⬊ ⬋ black ones.
  >= 0x2B00 && <= 0x2B03 => _aimed(
    _neNwSeSw[cp - 0x2B00],
    (h) => _white(_arrow(-h, h, 0.09, 0.24, 0.34, 0), 0.035),
  ),
  >= 0x2B08 && <= 0x2B0B => _aimed(
    _neNwSeSw[cp - 0x2B08],
    (h) => [_arrow(-h, h, 0.065, 0.2, 0.3, 0)],
  ),
  // ⬎ ⬏ ⬐ ⬑ rightwards or leftwards, the tip turned down or up.
  0x2B0E => _bent(0, 270, 0.55, 0.45, _light),
  0x2B0F => _bent(0, 90, 0.55, 0.45, _light),
  0x2B10 => _bent(180, 270, 0.55, 0.45, _light),
  0x2B11 => _bent(180, 90, 0.55, 0.45, _light),
  // ⭍ downwards zigzag arrow.
  0x2B4D => _centred(
    _path([(0.12, 0.8), (0.32, 0.42), (0.1, 0.32), (0.3, -0.12)], _light),
  ),
  // ⭎ ⭏ short slanted north and backslanted south arrows.
  0x2B4E => _centred(_path([(0.0, 0.0), (0.18, 0.5)], _light)),
  0x2B4F => _centred(_path([(0.0, 0.5), (0.18, 0.0)], _light)),
  // ⭚ slanted north arrow with a hooked head: one barb straight, the
  // other curled.
  0x2B5A => _centred([
    _polyline([(0.0, -0.15), (0.26, 0.65)], _light.$1),
    _polyline([(0.26, 0.65), (0.08, 0.5)], _light.$1),
    _polyline([
      (0.26, 0.65),
      (0.37, 0.62),
      (0.44, 0.54),
      (0.45, 0.44),
    ], _light.$1),
  ]),
  // ⭛ backslanted south arrow with a hooked tail.
  0x2B5B => _centred([
    ..._path([(0.1, 0.65), (0.36, -0.15)], _light),
    _polyline([
      (0.115, 0.6),
      (0.1, 0.65),
      (0.05, 0.75),
      (-0.04, 0.8),
      (-0.14, 0.77),
    ], _light.$1),
  ]),
  // ⭜ ⭝ with a horizontal tail.
  0x2B5C => _centred(_path([(0.0, -0.15), (0.16, -0.15), (0.4, 0.65)], _light)),
  0x2B5D => _centred(_path([(0.0, 0.65), (0.16, 0.65), (0.4, -0.15)], _light)),
  // ⭞ ⭟ bent downwards then north east, long and short.
  0x2B5E => _centred(_path([(0.0, 0.65), (0.16, -0.12), (0.62, 0.45)], _light)),
  0x2B5F => _centred(_path([(0.0, 0.45), (0.1, 0.0), (0.42, 0.32)], _light)),
  // ⭠ ⭡ ⭢ ⭣ triangle-headed arrows; ⭤ ⭥ two-headed; ⭦ ⭧ ⭨ ⭩ diagonal.
  >= 0x2B60 && <= 0x2B63 => _aimed(_lurd[cp - 0x2B60], _plain),
  0x2B64 => _aimed(0, _twoWay),
  0x2B65 => _aimed(90, _twoWay),
  >= 0x2B66 && <= 0x2B69 => _aimed(_nwNeSeSw[cp - 0x2B66], _plain),
  // ⭪ ⭫ ⭬ ⭭ dashed.
  >= 0x2B6A && <= 0x2B6D => _aimed(_lurd[cp - 0x2B6A], _dashed),
  // ⭮ ⭯ clockwise and anticlockwise open circle arrows: a gap at the top.
  0x2B6E => _centred(_path(_arc(0, 0, 0.3, 65, -245), _light)),
  0x2B6F => _centred(_path(_arc(0, 0, 0.3, 115, 425), _light)),
  // ⭰ ⭱ ⭲ ⭳ to a bar; ⭶ ⭷ ⭸ ⭹ diagonal ones.
  >= 0x2B70 && <= 0x2B73 => _aimed(_lurd[cp - 0x2B70], _toBar),
  >= 0x2B76 && <= 0x2B79 => _aimed(_nwNeSeSw[cp - 0x2B76], _toBar),
  // ⭺ ⭻ ⭼ ⭽ with a double stroke across the shaft.
  >= 0x2B7A && <= 0x2B7D => _aimed(_lurd[cp - 0x2B7A], _doubleStroke),
  // ⭾ ⭿ horizontal and vertical tab keys.
  0x2B7E => _twin(0, 180, _toBar),
  0x2B7F => _twin(90, 270, _toBar),
  // ⮀ ⮁ ⮂ ⮃ an arrow over (or beside) its opposite; ⮄ ⮅ ⮆ ⮇ paired.
  0x2B80 => _twin(180, 0, _plain),
  0x2B81 => _twin(90, 270, _plain),
  0x2B82 => _twin(0, 180, _plain),
  0x2B83 => _twin(270, 90, _plain),
  >= 0x2B84 && <= 0x2B87 => _twin(
    _lurd[cp - 0x2B84],
    _lurd[cp - 0x2B84],
    _plain,
  ),
  // ⮈ ⮉ ⮊ ⮋ a white arrow cut out of a black disc.
  >= 0x2B88 && <= 0x2B8B => _centred([
    _circle(0, 0, 0.4),
    for (final c in _turn([
      _arrow(-0.27, 0.27, 0.065, 0.17, 0.2, 0),
    ], _lurd[cp - 0x2B88]))
      c.reversed.toList(),
  ]),
  // ⮌ ⮍ ⮎ ⮏ anticlockwise U-shaped arrows, bulging right, down, left, up.
  >= 0x2B8C && <= 0x2B8F => _centred(
    _turn(
      _path([
        (-0.25, -0.2),
        (0.0, -0.2),
        ..._arc(0, 0, 0.2, -80, 80),
        (0.0, 0.2),
        (-0.25, 0.2),
      ], _light),
      const [0.0, 270.0, 180.0, 90.0][cp - 0x2B8C],
    ),
  ),
  // ⮐ ⮑ return left and right (down, then across); ⮒ ⮓ newline left and
  // right (up, then across).
  0x2B90 => _bent(270, 180, 0.4, 0.55, _light),
  0x2B91 => _bent(270, 0, 0.4, 0.55, _light),
  0x2B92 => _bent(90, 180, 0.4, 0.55, _light),
  0x2B93 => _bent(90, 0, 0.4, 0.55, _light),
  // ⮔ four corner arrows circling anticlockwise.
  0x2B94 => _centred([
    for (final deg in const [0.0, 90.0, 180.0, 270.0])
      ..._turn(
        _path([(0.02, -0.3), (0.3, -0.3), (0.3, -0.02)], (0.03, 0.08, 0.14)),
        deg,
      ),
  ]),
  // ⮘ ⮙ ⮚ ⮛ three-D arrowheads (one colour here: a dart); ⮜ ⮝ ⮞ ⮟
  // black equilateral arrowheads.
  >= 0x2B98 && <= 0x2B9B => _aimed(
    _lurd[cp - 0x2B98],
    (_) => [
      _polygon([(0.3, 0.0), (-0.24, 0.3), (-0.1, 0.0), (-0.24, -0.3)]),
    ],
  ),
  >= 0x2B9C && <= 0x2B9F => _aimed(
    _lurd[cp - 0x2B9C],
    (_) => [
      _polygon([(0.3, 0.0), (-0.22, 0.3), (-0.22, -0.3)]),
    ],
  ),
  // ⮠ … ⮧ triangle-headed arrows with a long tip turned aside.
  >= 0x2BA0 && <= 0x2BA7 => _bent(
    _bends[cp - 0x2BA0].$1,
    _bends[cp - 0x2BA0].$2,
    0.32,
    0.6,
    _light,
  ),
  // ⮨ … ⮯ black curved arrows.
  >= 0x2BA8 && <= 0x2BAF => _curved(
    _bends[cp - 0x2BA8].$1,
    _bends[cp - 0x2BA8].$2,
  ),
  // ⮰ … ⮷ ribbon arrows (folded ribbons in the fonts that have them):
  // heavy, with a square corner.
  >= 0x2BB0 && <= 0x2BB7 => _bent(
    _bends[cp - 0x2BB0].$1,
    _bends[cp - 0x2BB0].$2,
    0.4,
    0.55,
    _heavy,
  ),
  // ⮸ upwards white arrow from a bar, with a horizontal bar.
  0x2BB8 => _aimed(
    90,
    (h) => [
      ..._white(_arrow(-h + 0.06, h, 0.08, 0.22, 0.3, 0), 0.035),
      _polygon([
        (-h, -0.22),
        (-h + 0.06, -0.22),
        (-h + 0.06, 0.22),
        (-h, 0.22),
      ]),
      _polygon([(-0.06, 0.08), (0.0, 0.08), (0.0, 0.2), (-0.06, 0.2)]),
      _polygon([(-0.06, -0.2), (0.0, -0.2), (0.0, -0.08), (-0.06, -0.08)]),
    ],
  ),
  // ⯬ ⯭ ⯮ ⯯ two-headed (one direction) with triangle heads.
  >= 0x2BEC && <= 0x2BEF => _aimed(
    _lurd[cp - 0x2BEC],
    (h) => [
      _arrow(-h, h, _light.$1, _light.$2, _light.$3, 0),
      _head(h - 0.16, _light.$2, _light.$3),
    ],
  ),
  _ => throw StateError('not drawn: $cp'),
};

/// A straight arrow along +x from -h to its tip at h.
List<List<(double, double)>> _plain(double h) => [
  _arrow(-h, h, _light.$1, _light.$2, _light.$3, 0),
];

/// A straight arrow with a head at each end.
List<List<(double, double)>> _twoWay(double h) {
  final (shaft, head, length) = _light;
  final n0 = -h + length, n1 = h - length;
  return [
    _polygon([
      (-h, 0),
      (n0, head),
      (n0, shaft),
      (n1, shaft),
      (n1, head),
      (h, 0),
      (n1, -head),
      (n1, -shaft),
      (n0, -shaft),
      (n0, -head),
    ]),
  ];
}

/// An arrow with a dashed shaft.
List<List<(double, double)>> _dashed(double h) {
  final (shaft, head, length) = _light;
  const gap = 0.07;
  final end = h - length + 0.02, dash = (end + h - 2 * gap) / 3;
  return [
    _head(h, head, length),
    for (var k = 0; k < 3; k++)
      _rect(-h + k * (dash + gap), -h + k * (dash + gap) + dash, shaft),
  ];
}

/// An arrow to a bar across its tip.
List<List<(double, double)>> _toBar(double h) {
  final (shaft, head, length) = _light;
  return [
    _arrow(-h, h - 2 * shaft, shaft, head, length, 0),
    _rect(h - 2 * shaft, h, head + 0.04),
  ];
}

/// An arrow with two strokes across its shaft.
List<List<(double, double)>> _doubleStroke(double h) {
  final (shaft, _, _) = _light;
  return [
    ..._plain(h),
    for (final x in const [-0.13, -0.01]) _rect(x - shaft, x + shaft, 0.1),
  ];
}

/// The arrow [build] makes, turned to point [deg] degrees and centred.
DrawnSymbol _aimed(
  double deg,
  List<List<(double, double)>> Function(double h) build,
) {
  final h = deg % 90 != 0 ? 0.42 : (deg % 180 == 0 ? 0.44 : 0.4);
  return _centred(_turn(build(h), deg));
}

/// Two arrows [build] makes, pointing [first] and [second]: one over the
/// other when they are horizontal, side by side when vertical.
DrawnSymbol _twin(
  double first,
  double second,
  List<List<(double, double)>> Function(double h) build,
) {
  final across = first % 180 == 0 ? (0.0, 0.17) : (-0.17, 0.0);
  final h = first % 180 == 0 ? 0.44 : 0.4;
  List<List<(double, double)>> one(double deg, double sign) =>
      _move(_turn(build(h), deg), sign * across.$1, sign * across.$2);
  return _centred([...one(first, 1), ...one(second, -1)]);
}

/// An arrow that sets off pointing [start] for [first] em, then turns to
/// point [tip] for [second] em, with square corners.
DrawnSymbol _bent(
  double start,
  double tip,
  double first,
  double second,
  (double, double, double) weight,
) {
  final (ux, uy) = _unit(start);
  final (vx, vy) = _unit(tip);
  final corner = (first * ux, first * uy);
  return _centred(
    _path([
      (0, 0),
      corner,
      (corner.$1 + second * vx, corner.$2 + second * vy),
    ], weight),
  );
}

/// A heavy arrow that sets off pointing [start] and curves round a
/// quarter circle to point [tip].
DrawnSymbol _curved(double start, double tip) {
  final (ux, uy) = _unit(start);
  final (vx, vy) = _unit(tip);
  const lead = 0.1, r = 0.32, tail = 0.3;
  // The quarter circle's centre lies to the side the arrow turns to.
  final cx = lead * ux + r * vx, cy = lead * uy + r * vy;
  return _centred(
    _path([
      (0, 0),
      for (var k = 0; k <= 12; k++)
        (
          cx +
              r *
                  (-vx * math.cos(k * math.pi / 24) +
                      ux * math.sin(k * math.pi / 24)),
          cy +
              r *
                  (-vy * math.cos(k * math.pi / 24) +
                      uy * math.sin(k * math.pi / 24)),
        ),
      (cx + r * ux + tail * vx, cy + r * uy + tail * vy),
    ], _heavy),
  );
}

/// A stroke along [points] ending in a triangular head at the last point;
/// [weight] is the stroke's half-width, the head's half-width and its
/// length.
List<List<(double, double)>> _path(
  List<(double, double)> points,
  (double, double, double) weight,
) {
  final (half, head, length) = weight;
  final (tx, ty) = points.last;
  // Walk back from the tip to the head's base.
  var rest = length;
  var k = points.length - 1;
  var base = points[k];
  while (k > 0) {
    final (ax, ay) = points[k - 1];
    final (bx, by) = points[k];
    final d = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
    if (d >= rest) {
      base = (bx + (ax - bx) * rest / d, by + (ay - by) * rest / d);
      break;
    }
    rest -= d;
    k--;
    base = points[k];
  }
  final dx = tx - base.$1, dy = ty - base.$2;
  final len = math.sqrt(dx * dx + dy * dy);
  final nx = -dy / len * head, ny = dx / len * head;
  // The stroke runs a little into the head so they join without a seam.
  final into = (base.$1 + dx * 0.3, base.$2 + dy * 0.3);
  return [
    _polyline([...points.sublist(0, k), base, into], half),
    _polygon([
      (tx, ty),
      (base.$1 + nx, base.$2 + ny),
      (base.$1 - nx, base.$2 - ny),
    ]),
  ];
}

/// Points on the circle round ([cx], [cy]) from [from] to [to] degrees
/// (anticlockwise when [to] is larger), about every 10°.
List<(double, double)> _arc(
  double cx,
  double cy,
  double r,
  double from,
  double to,
) {
  final n = ((to - from).abs() / 10).ceil();
  return [
    for (var k = 0; k <= n; k++)
      (
        cx + r * math.cos((from + (to - from) * k / n) * math.pi / 180),
        cy + r * math.sin((from + (to - from) * k / n) * math.pi / 180),
      ),
  ];
}

/// A white (outlined) shape: [outline] filled, with a hole [t] inside
/// its edge.
List<List<(double, double)>> _white(List<(double, double)> outline, double t) =>
    [_polygon(outline), _inset(outline, t).reversed.toList()];

/// The polygon [points] moved [d] inwards, its corners mitred; wound
/// clockwise.
List<(double, double)> _inset(List<(double, double)> points, double d) {
  final p = _polygon(points);
  final n = p.length;
  // Inwards is to the right of a clockwise edge (y up).
  (double, double) normal(int i) {
    final (x0, y0) = p[i % n];
    final (x1, y1) = p[(i + 1) % n];
    final len = math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
    return ((y1 - y0) / len, -(x1 - x0) / len);
  }

  return [
    for (var i = 0; i < n; i++)
      () {
        final (ax, ay) = normal(i + n - 1);
        final (bx, by) = normal(i);
        final mx = ax + bx, my = ay + by;
        final dot = mx * ax + my * ay;
        return (p[i].$1 + d * mx / dot, p[i].$2 + d * my / dot);
      }(),
  ];
}

/// A triangular head with its tip at ([tip], 0), pointing +x.
List<(double, double)> _head(double tip, double half, double length) =>
    _polygon([(tip, 0), (tip - length, half), (tip - length, -half)]);

/// A bar from [x0] to [x1], [half] either side of y = 0.
List<(double, double)> _rect(double x0, double x1, double half) =>
    _polygon([(x0, -half), (x1, -half), (x1, half), (x0, half)]);

/// The unit vector pointing [deg] degrees anticlockwise from +x.
(double, double) _unit(double deg) => (
  _round(math.cos(deg * math.pi / 180)),
  _round(math.sin(deg * math.pi / 180)),
);

/// [v] with the rounding noise of sines and cosines of right angles
/// removed.
double _round(double v) => (v * 1e9).roundToDouble() / 1e9;

/// [contours] turned [deg] degrees anticlockwise about the origin
/// (a turn keeps each contour's winding).
List<List<(double, double)>> _turn(
  List<List<(double, double)>> contours,
  double deg,
) {
  final (c, s) = _unit(deg);
  return [
    for (final contour in contours)
      [for (final (x, y) in contour) (x * c - y * s, x * s + y * c)],
  ];
}

/// [contours] moved by ([dx], [dy]).
List<List<(double, double)>> _move(
  List<List<(double, double)>> contours,
  double dx,
  double dy,
) => [
  for (final contour in contours)
    [for (final (x, y) in contour) (x + dx, y + dy)],
];

/// A symbol from [contours] drawn anywhere: moved to sit centred on the
/// axis, with [side] em of space either side.
DrawnSymbol _centred(
  List<List<(double, double)>> contours, {
  double side = 0.06,
}) {
  var x0 = double.infinity, x1 = -double.infinity;
  var y0 = double.infinity, y1 = -double.infinity;
  for (final c in contours) {
    for (final (x, y) in c) {
      x0 = math.min(x0, x);
      x1 = math.max(x1, x);
      y0 = math.min(y0, y);
      y1 = math.max(y1, y);
    }
  }
  return _shape(
    x1 - x0 + 2 * side,
    _move(contours, side - x0, _axis - (y0 + y1) / 2),
  );
}

/// A symbol [advance] wide from contours given y up; its height and
/// depth from their extent.
DrawnSymbol _shape(double advance, List<List<(double, double)>> contours) {
  var top = 0.0, bottom = 0.0;
  final commands = <PathCommand>[];
  for (final c in contours) {
    for (var i = 0; i < c.length; i++) {
      final (x, y) = c[i];
      top = math.max(top, y);
      bottom = math.min(bottom, y);
      commands.add(i == 0 ? MoveTo(x, -y) : LineTo(x, -y));
    }
    commands.add(const ClosePath());
  }
  return DrawnSymbol(advance, top, -bottom, List.unmodifiable(commands));
}

/// A closed polygon, wound clockwise (y up).
List<(double, double)> _polygon(List<(double, double)> points) {
  var area = 0.0;
  for (var i = 0; i < points.length; i++) {
    final (x0, y0) = points[i];
    final (x1, y1) = points[(i + 1) % points.length];
    area += x0 * y1 - x1 * y0;
  }
  return area > 0 ? points.reversed.toList() : points;
}

/// A stroke along [points], [half] its half-width, with mitred corners
/// and flat ends.
List<(double, double)> _polyline(List<(double, double)> points, double half) {
  (double, double) normal(int i) {
    final (x0, y0) = points[i];
    final (x1, y1) = points[i + 1];
    final len = math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
    return (-(y1 - y0) / len, (x1 - x0) / len);
  }

  List<(double, double)> side(double sign) {
    final out = <(double, double)>[];
    for (var i = 0; i < points.length; i++) {
      final (px, py) = points[i];
      if (i == 0 || i == points.length - 1) {
        final (nx, ny) = normal(i == 0 ? 0 : i - 1);
        out.add((px + sign * half * nx, py + sign * half * ny));
        continue;
      }
      // The mitre: along the bisector of the two normals.
      final (ax, ay) = normal(i - 1);
      final (bx, by) = normal(i);
      final mx = ax + bx, my = ay + by;
      final dot = mx * ax + my * ay;
      out.add((px + sign * half * mx / dot, py + sign * half * my / dot));
    }
    return out;
  }

  return _polygon([...side(1), ...side(-1).reversed]);
}

/// An X centred at ([cx], [cy]): two strokes [reach] from the centre
/// along the diagonals, [half] their half-width.
List<List<(double, double)>> _cross(
  double cx,
  double cy,
  double reach,
  double half,
) => [
  _polyline([(cx - reach, cy - reach), (cx + reach, cy + reach)], half),
  _polyline([(cx - reach, cy + reach), (cx + reach, cy - reach)], half),
];

/// A square outline: four bars [t] thick inside (x0, y0)–(x1, y1).
List<List<(double, double)>> _squareRing(
  double x0,
  double y0,
  double x1,
  double y1,
  double t,
) => [
  _polygon([(x0, y0), (x1, y0), (x1, y0 + t), (x0, y0 + t)]),
  _polygon([(x0, y1 - t), (x1, y1 - t), (x1, y1), (x0, y1)]),
  _polygon([(x0, y0), (x0 + t, y0), (x0 + t, y1), (x0, y1)]),
  _polygon([(x1 - t, y0), (x1, y0), (x1, y1), (x1 - t, y1)]),
];

/// A circle as a polygon: 24 sides, more for a large one.
List<(double, double)> _circle(double cx, double cy, double r) {
  final n = math.max(24, (r * 160).ceil());
  return _polygon([
    for (var k = 0; k < n; k++)
      (
        cx + r * math.cos(2 * k * math.pi / n),
        cy + r * math.sin(2 * k * math.pi / n),
      ),
  ]);
}

/// A rightwards arrow on the line [y] (the axis unless given) from [x0]
/// to the tip at [x1]: a shaft [shaft] half-thick, a head [head]
/// half-high and [length] long.
List<(double, double)> _arrow(
  double x0,
  double x1,
  double shaft,
  double head,
  double length, [
  double y = _axis,
]) {
  final neck = x1 - length;
  return _polygon([
    (x0, y + shaft),
    (neck, y + shaft),
    (neck, y + head),
    (x1, y),
    (neck, y - head),
    (neck, y - shaft),
    (x0, y - shaft),
  ]);
}
