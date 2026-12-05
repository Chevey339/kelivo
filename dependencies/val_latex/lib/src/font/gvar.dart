import 'reader.dart';
import 'variations.dart';

/// TrueType glyph variations (`gvar`) at one instance's normalized
/// [coords]: the point deltas that move a `glyf` outline, its composite
/// components and its phantom points (so advances vary too).
///
/// Follows OpenType "gvar — Glyph Variations Table" and "Tuple Variation
/// Store": shared and embedded peak tuples, intermediate regions, shared
/// and private packed point numbers, packed deltas, and inferred deltas
/// (IUP) for points a tuple leaves out.
final class GlyphVariations {
  /// Reads `gvar` at [_at].
  GlyphVariations(this._r, this._at, this.coords);

  final FontReader _r;
  final int _at;

  /// Normalized coordinates of the instance.
  final List<double> coords;

  late final int _axisCount = _r.u16(_at + 4);
  late final int _sharedTuples = _at + _r.u32(_at + 8);
  late final int _glyphCount = _r.u16(_at + 12);
  late final bool _longOffsets = _r.u16(_at + 14) & 1 != 0;
  late final int _data = _at + _r.u32(_at + 16);

  (int, int) _range(int gid) => _longOffsets
      ? (_r.u32(_at + 20 + gid * 4), _r.u32(_at + 24 + gid * 4))
      : (_r.u16(_at + 20 + gid * 2) * 2, _r.u16(_at + 22 + gid * 2) * 2);

  /// Moves glyph [gid]'s points [xs], [ys] in place: its outline points
  /// (or one per component of a composite), then its four phantom points.
  /// [ends] are the outline's contour end points; empty for a composite,
  /// whose components get no inferred deltas.
  void apply(int gid, List<double> xs, List<double> ys, List<int> ends) {
    if (gid >= _glyphCount) return;
    final (start, end) = _range(gid);
    if (end <= start) return;
    final base = _data + start;
    final header = _r.u16(base);
    final tupleCount = header & 0x0FFF;
    var data = base + _r.u16(base + 2);
    final n = xs.length;
    List<int>? shared;
    if (header & 0x8000 != 0) {
      (shared, data) = _points(data);
    }
    final origX = List.of(xs), origY = List.of(ys);
    var h = base + 4;
    for (var t = 0; t < tupleCount; t++) {
      final size = _r.u16(h);
      final index = _r.u16(h + 2);
      var p = h + 4;
      final int peak;
      if (index & 0x8000 != 0) {
        peak = p;
        p += _axisCount * 2;
      } else {
        peak = _sharedTuples + (index & 0x0FFF) * _axisCount * 2;
      }
      int? startAt, endAt;
      if (index & 0x4000 != 0) {
        startAt = p;
        endAt = p + _axisCount * 2;
        p += _axisCount * 4;
      }
      h = p;
      final scalar = _scalar(peak, startAt, endAt);
      final tupleData = data;
      data += size;
      if (scalar == 0) continue;
      var q = tupleData;
      var points = shared;
      if (index & 0x2000 != 0) {
        (points, q) = _points(q);
      }
      final count = points?.length ?? n;
      final List<int> dx, dy;
      (dx, q) = _deltas(q, count);
      (dy, q) = _deltas(q, count);
      if (points == null) {
        for (var i = 0; i < n && i < count; i++) {
          xs[i] += scalar * dx[i];
          ys[i] += scalar * dy[i];
        }
        continue;
      }
      final tx = List<double>.filled(n, 0), ty = List<double>.filled(n, 0);
      final touched = List<bool>.filled(n, false);
      for (var k = 0; k < count; k++) {
        final i = points[k];
        if (i >= n) continue;
        tx[i] += dx[k];
        ty[i] += dy[k];
        touched[i] = true;
      }
      if (ends.isNotEmpty) {
        _infer(tx, origX, touched, ends);
        _infer(ty, origY, touched, ends);
      }
      for (var i = 0; i < n; i++) {
        xs[i] += scalar * tx[i];
        ys[i] += scalar * ty[i];
      }
    }
  }

  /// The tuple's scalar at [coords]; without an intermediate region each
  /// axis runs from 0 to its peak.
  double _scalar(int peak, int? start, int? end) {
    var scalar = 1.0;
    for (var a = 0; a < _axisCount; a++) {
      final p = _r.i16(peak + a * 2) / 16384;
      final coord = a < coords.length ? coords[a] : 0.0;
      final s = start == null
          ? (p < 0 ? p : 0.0)
          : _r.i16(start + a * 2) / 16384;
      final e = end == null ? (p > 0 ? p : 0.0) : _r.i16(end + a * 2) / 16384;
      scalar *= axisScalar(s, p, e, coord);
      if (scalar == 0) return 0;
    }
    return scalar;
  }

  /// Packed point numbers at [at]: the points (null for "all points")
  /// and the offset after them.
  (List<int>?, int) _points(int at) {
    var p = at;
    var count = _r.u8(p++);
    if (count == 0) return (null, p);
    if (count & 0x80 != 0) count = ((count & 0x7F) << 8) | _r.u8(p++);
    final points = <int>[];
    var last = 0;
    while (points.length < count) {
      final control = _r.u8(p++);
      final words = control & 0x80 != 0;
      final run = (control & 0x7F) + 1;
      for (var k = 0; k < run && points.length < count; k++) {
        last += words ? _r.u16(p) : _r.u8(p);
        p += words ? 2 : 1;
        points.add(last);
      }
    }
    return (points, p);
  }

  /// [count] packed deltas at [at], and the offset after them.
  (List<int>, int) _deltas(int at, int count) {
    var p = at;
    final out = <int>[];
    while (out.length < count) {
      final control = _r.u8(p++);
      final run = (control & 0x3F) + 1;
      for (var k = 0; k < run && out.length < count; k++) {
        switch (control & 0xC0) {
          case 0x80: // DELTAS_ARE_ZERO
            out.add(0);
          case 0x40: // DELTAS_ARE_WORDS
            out.add(_r.i16(p));
            p += 2;
          case 0xC0: // DELTAS_ARE_LONGS
            out.add(_r.i32(p));
            p += 4;
          default:
            out.add(_r.i8(p++));
        }
      }
    }
    return (out, p);
  }

  /// Inferred deltas (IUP) along one axis: each contour's untouched points
  /// between two touched ones take the deltas interpolated (or, outside
  /// their span, copied) from them, by original coordinate [orig].
  static void _infer(
    List<double> delta,
    List<double> orig,
    List<bool> touched,
    List<int> ends,
  ) {
    var first = 0;
    for (final last in ends) {
      final ref = [
        for (var i = first; i <= last && i < delta.length; i++)
          if (touched[i]) i,
      ];
      if (ref.length == 1) {
        for (var i = first; i <= last; i++) {
          delta[i] = delta[ref.first];
        }
      } else if (ref.length > 1) {
        for (var r = 0; r < ref.length; r++) {
          final a = ref[r], b = ref[(r + 1) % ref.length];
          // The untouched points after a, up to b, round the contour.
          var i = a == last ? first : a + 1;
          while (i != b) {
            delta[i] = _between(orig[i], orig[a], orig[b], delta[a], delta[b]);
            i = i == last ? first : i + 1;
          }
        }
      }
      first = last + 1;
    }
  }

  static double _between(double x, double x1, double x2, double d1, double d2) {
    if (x1 == x2) return d1 == d2 ? d1 : 0;
    if (x1 > x2) {
      (x1, x2) = (x2, x1);
      (d1, d2) = (d2, d1);
    }
    if (x <= x1) return d1;
    if (x >= x2) return d2;
    return d1 + (x - x1) * (d2 - d1) / (x2 - x1);
  }
}
