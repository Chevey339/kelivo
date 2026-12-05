import 'dart:math' as math;

import '../font/math_font.dart';
import 'box.dart';
import 'items.dart';

/// Builds glyphs that grow to a size: ready-made variants first, then an
/// assembly of parts from the `MATH` table.
final class Stretcher {
  /// Creates a stretcher for [font].
  Stretcher(this.font);

  /// The font.
  final MathFont font;

  /// A glyph box for [glyph] at [scale], baseline at 0.
  Box glyphBox(
    int glyph,
    double scale, {
    ItemInfo info = ItemInfo.none,
    bool mirrorable = false,
  }) {
    final m = font.metrics(glyph);
    return Box(
      m.advance * scale,
      m.height * scale,
      m.depth * scale,
      [GlyphItem(font, glyph, 0, 0, scale, info: info, mirrorable: mirrorable)],
      italic: m.italicCorrection * scale,
      skew: (m.topAccentAttachment - m.advance / 2) * scale,
    );
  }

  /// [glyph] grown vertically to at least [target] total height (em at
  /// [scale] 1 is multiplied by [scale]). Returned on its natural baseline;
  /// callers centre it as needed.
  Box vertical(
    int glyph,
    double target,
    double scale, {
    ItemInfo info = ItemInfo.none,
  }) {
    final base = glyphBox(glyph, scale, info: info, mirrorable: true);
    if (base.totalHeight >= target) return base;
    final stretch = font.verticalStretch(glyph);
    if (stretch == null) return base;
    for (final (g, advance) in stretch.variants) {
      if (advance * scale >= target) {
        return glyphBox(g, scale, info: info, mirrorable: true);
      }
    }
    if (stretch.parts.isNotEmpty) {
      return _assemble(stretch, target, scale, vertical: true, info: info);
    }
    final (g, _) = stretch.variants.last;
    return glyphBox(g, scale, info: info, mirrorable: true);
  }

  /// [glyph] grown horizontally to at least [target] width.
  Box horizontal(
    int glyph,
    double target,
    double scale, {
    ItemInfo info = ItemInfo.none,
  }) {
    final base = glyphBox(glyph, scale, info: info, mirrorable: true);
    if (_inkWidth(base, glyph, scale) >= target) return base;
    final stretch = font.horizontalStretch(glyph);
    if (stretch == null) return base;
    for (final (g, advance) in stretch.variants) {
      if (advance * scale >= target) {
        return glyphBox(g, scale, info: info, mirrorable: true);
      }
    }
    if (stretch.parts.isNotEmpty) {
      return _assemble(stretch, target, scale, vertical: false, info: info);
    }
    final (g, _) = stretch.variants.last;
    return glyphBox(g, scale, info: info, mirrorable: true);
  }

  /// [glyph] grown horizontally to [target] width like [horizontal], and
  /// past its largest ready-made size, when it has no assembly, by
  /// scaling that size's outline horizontally (wide accents: `\widehat`
  /// over a long expression covers it, as KaTeX's does, where TeX stops at
  /// the font's largest hat).
  Box horizontalScaled(
    int glyph,
    double target,
    double scale, {
    ItemInfo info = ItemInfo.none,
  }) {
    final box = horizontal(glyph, target, scale, info: info);
    final stretch = font.horizontalStretch(glyph);
    if (stretch == null ||
        stretch.variants.isEmpty ||
        stretch.parts.isNotEmpty ||
        box.width >= target) {
      return box;
    }
    final (largest, advance) = stretch.variants.last;
    if (advance * scale >= target || advance <= 0) return box;
    final k = target / (advance * scale);
    final m = font.metrics(largest);
    final em = font.unitsPerEm;
    final s = scale;
    // Stretched horizontally by k, y up to y down.
    final transform = Affine(k * s / em, 0, 0, -s / em, 0, 0);
    return Box(advance * k * s, m.height * s, m.depth * s, [
      PathItem.glyph(GlyphSource(font, largest, transform), info: info),
    ]);
  }

  /// [glyph] made [target] wide: from its assembly when it has one (so
  /// braces fit their content exactly, as TeX's `\downbracefill` does),
  /// otherwise the ready-made variant nearest that width.
  Box horizontalFit(
    int glyph,
    double target,
    double scale, {
    ItemInfo info = ItemInfo.none,
  }) {
    final stretch = font.horizontalStretch(glyph);
    if (stretch == null || stretch.parts.isEmpty) {
      return horizontal(glyph, target, scale, info: info);
    }
    // The assembly cannot be shorter than its fixed parts.
    var shortest = 0.0;
    final overlap = font.minConnectorOverlap * scale;
    final fixed = stretch.parts.where((p) => !p.isExtender).toList();
    for (final p in fixed) {
      shortest += p.fullAdvance * scale;
    }
    shortest -= overlap * (fixed.length - 1);
    if (target >= shortest) {
      return _assemble(stretch, target, scale, vertical: false, info: info);
    }
    // Too short for the assembly: the ready-made size nearest the target.
    var best = glyph;
    var bestMiss = double.infinity;
    for (final (g, advance) in stretch.variants) {
      final miss = (advance * scale - target).abs();
      if (miss < bestMiss) {
        best = g;
        bestMiss = miss;
      }
    }
    return glyphBox(best, scale, info: info, mirrorable: true);
  }

  /// The largest ready-made horizontal variant not wider than [target]
  /// (for wide accents, which should not overshoot their base).
  Box horizontalAtMost(
    int glyph,
    double target,
    double scale, {
    ItemInfo info = ItemInfo.none,
  }) {
    final stretch = font.horizontalStretch(glyph);
    var best = glyph;
    if (stretch != null) {
      for (final (g, advance) in stretch.variants) {
        if (advance * scale <= target) best = g;
      }
    }
    return glyphBox(best, scale, info: info, mirrorable: true);
  }

  double _inkWidth(Box b, int glyph, double scale) {
    final m = font.metrics(glyph);
    return (m.right - m.left) * scale;
  }

  Box _assemble(
    StretchInfo s,
    double target,
    double scale, {
    required bool vertical,
    required ItemInfo info,
  }) {
    final overlap = font.minConnectorOverlap * scale;
    final parts = s.parts;
    // Find the fewest extender repeats that reach the target.
    List<StretchPart> expand(int repeats) => [
      for (final p in parts)
        if (p.isExtender)
          for (var i = 0; i < repeats; i++) p
        else
          p,
    ];
    double maxLength(List<StretchPart> ps) {
      var total = 0.0;
      for (final p in ps) {
        total += p.fullAdvance * scale;
      }
      return total - overlap * (ps.length - 1);
    }

    var repeats = 1;
    var list = expand(repeats);
    while (maxLength(list) < target && repeats < 500) {
      repeats++;
      list = expand(repeats);
    }
    if (!parts.any((p) => p.isExtender)) list = parts;

    // Share the extra length out as overlap, within each joint's limits.
    final joints = list.length - 1;
    var total = 0.0;
    for (final p in list) {
      total += p.fullAdvance * scale;
    }
    final extra = total - target;
    final overlaps = List<double>.filled(math.max(joints, 0), overlap);
    if (joints > 0 && extra > 0) {
      final want = math.max(extra / joints, overlap);
      for (var i = 0; i < joints; i++) {
        final limit =
            math.min(list[i].endConnector, list[i + 1].startConnector) * scale;
        overlaps[i] = math.max(overlap, math.min(want, limit));
      }
    }

    final items = <DisplayItem>[];
    var pos = 0.0;
    var crossMin = 0.0, crossMax = 0.0;
    var first = true;
    for (var i = 0; i < list.length; i++) {
      final p = list[i];
      final m = font.metrics(p.glyph);
      if (vertical) {
        // Bottom of the part's ink sits at `pos` (measured upwards).
        final baseline = -(pos + m.depth * scale);
        items.add(
          GlyphItem(
            font,
            p.glyph,
            0,
            baseline,
            scale,
            info: info,
            mirrorable: true,
          ),
        );
        final left = m.left * scale, right = m.right * scale;
        if (first) {
          crossMin = left;
          crossMax = right;
        } else {
          crossMin = math.min(crossMin, left);
          crossMax = math.max(crossMax, m.advance * scale);
        }
        crossMax = math.max(crossMax, m.advance * scale);
      } else {
        final x = pos - m.left * scale;
        items.add(
          GlyphItem(font, p.glyph, x, 0, scale, info: info, mirrorable: true),
        );
        final up = m.height * scale, down = m.depth * scale;
        crossMin = first ? down : math.max(crossMin, down);
        crossMax = first ? up : math.max(crossMax, up);
      }
      first = false;
      pos += p.fullAdvance * scale;
      if (i < joints) pos -= overlaps[i];
    }
    if (vertical) {
      return Box(crossMax, pos, 0, items, italic: s.italicsCorrection * scale);
    }
    return Box(pos, crossMax, crossMin, items);
  }
}
