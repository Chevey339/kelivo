import 'dart:math' as math;

import 'package:characters/characters.dart';

import '../font/math_font.dart';
import '../source/nfc.dart' show canonicalDecomposition;
import 'dingbats.dart';
import 'items.dart';

/// The measured size of a text run, in em of the run's own size.
final class ShapedText {
  /// Creates a result.
  const ShapedText({
    required this.width,
    required this.ascent,
    required this.descent,
    this.glyphs,
    this.complete = true,
  });

  /// Advance width.
  final double width;

  /// Height above the baseline.
  final double ascent;

  /// Depth below the baseline (positive).
  final double descent;

  /// What renderers without a text engine draw (relative to the run
  /// origin, size 1): glyphs, and for colour fonts fills and images; null
  /// when the host text engine will draw the run.
  final List<DisplayItem>? glyphs;

  /// False when some characters could not be shaped and [width] is an
  /// estimate.
  final bool complete;
}

/// Measures text runs (`\text{…}`, non-math characters).
///
/// The core cannot shape complex scripts (Arabic joining, Indic
/// conjuncts). Flutter supplies a shaper backed by its text engine; the
/// default [FallbackTextShaper] measures from the math font.
abstract interface class TextShaper {
  /// Measures [text] in [font] at size 1 (em).
  ShapedText shape(String text, TextFont font);
}

/// A pure-Dart shaper using the math font's own glyphs, one per grapheme.
///
/// Right for Latin and Greek text in the math font. A character the math
/// font lacks is taken from the bundled STIX Two Math (Cyrillic, IPA, more
/// accented Latin, superscript digits, vulgar fractions), a few symbols
/// neither font has are drawn (✔, ✘, ❌…), and an accented letter neither
/// font has is drawn as its base letter with the accent over it. Default-
/// ignorable characters (variation selectors, joiners, bidi controls, the
/// soft hyphen) take no room. What is still missing gets an estimated
/// width and marks the result incomplete (no glyphs: the renderer's own
/// text engine draws the run).
final class FallbackTextShaper implements TextShaper {
  /// Creates a shaper using [font].
  FallbackTextShaper(this.font);

  /// The font.
  final MathFont font;

  final Map<(String, TextFont), ShapedText> _cache = {};

  @override
  ShapedText shape(String text, TextFont textFont) =>
      _cache[(text, textFont)] ??= _shape(text, textFont);

  /// Whether [cp] can be drawn on its own (by a font or as a drawn
  /// symbol), or takes no room.
  bool canDraw(int cp) =>
      isDefaultIgnorable(cp) ||
      cp == 0x3000 ||
      _glyph(cp, cp).$2 != 0 ||
      isDrawnSymbol(cp) ||
      (cp >= 0x2160 && cp <= 0x217F) ||
      _decomposed(cp) != null;

  /// The font and glyph for [styled] (or, failing that, [cp]): the math
  /// font first, then STIX Two Math; glyph 0 when neither has it.
  (MathFont, int) _glyph(int styled, int cp) {
    var g = font.glyph(styled);
    if (g == 0 && styled != cp) g = font.glyph(cp);
    if (g == 0 && cp == 0xA0) g = font.glyph(0x20);
    if (g != 0) return (font, g);
    final stix = MathFont.stixTwo;
    if (identical(stix, font)) return (font, 0);
    g = stix.glyph(styled);
    if (g == 0 && styled != cp) g = stix.glyph(cp);
    return (stix, g);
  }

  /// [cp]'s canonical decomposition when its base letter can be drawn
  /// (the marks are placed over it), or null.
  List<int>? _decomposed(int cp) {
    if (cp < 0xC0) return null;
    final parts = canonicalDecomposition(cp);
    if (parts.length < 2 || _glyph(parts.first, parts.first).$2 == 0) {
      return null;
    }
    return parts;
  }

  ShapedText _shape(String text, TextFont textFont) {
    final glyphs = <DisplayItem>[];
    var x = 0.0;
    var ascent = 0.0, descent = 0.0;
    var complete = true;
    // Not `for (… in text.characters)`: dart2js (Dart < 3.14) crashes
    // inlining CharacterRange.moveNext into a for-in when any code in the
    // app keeps moveNext's optional `count` alive (dart-lang/sdk#51246).
    final clusters = text.characters.iterator;
    while (clusters.moveNext()) {
      final cluster = clusters.current;
      var runes = [
        for (final r in cluster.runes)
          if (!isDefaultIgnorable(r)) r,
      ];
      if (runes.isEmpty) continue;
      var first = runes.first;
      // An ideographic space is an em wide.
      if (first == 0x3000) {
        x += 1;
        continue;
      }
      var (f, g) = _glyph(_styled(first, textFont), first);
      if (g == 0) {
        final drawn = drawnSymbol(first);
        if (drawn != null) {
          glyphs.add(PathItem(drawn.commands, fill: true).translate(x, 0));
          x += drawn.advance;
          ascent = math.max(ascent, drawn.height);
          descent = math.max(descent, drawn.depth);
          continue;
        }
        // Roman numerals: the letters they decompose to.
        if (first >= 0x2160 && first <= 0x217F) {
          const numerals = [
            'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', //
            'XI', 'XII', 'L', 'C', 'D', 'M',
          ];
          final letters = numerals[(first - 0x2160) % 16];
          final s = _shape(
            first >= 0x2170 ? letters.toLowerCase() : letters,
            textFont,
          );
          for (final item in s.glyphs ?? const <DisplayItem>[]) {
            glyphs.add(item.translate(x, 0));
          }
          x += s.width;
          ascent = math.max(ascent, s.ascent);
          descent = math.max(descent, s.descent);
          continue;
        }
        // An accented letter no font has: its letter and accent.
        final parts = _decomposed(first);
        if (parts != null) {
          runes = [...parts, ...runes.skip(1)];
          first = runes.first;
          (f, g) = _glyph(_styled(first, textFont), first);
        }
      }
      if (g == 0) {
        complete = false;
        x += 0.5;
        ascent = ascent < 0.7 ? 0.7 : ascent;
        descent = descent < 0.2 ? 0.2 : descent;
        continue;
      }
      final m = f.metrics(g);
      glyphs.add(GlyphItem(f, g, x, 0, 1));
      // Combining marks in the cluster sit over the base's accent point,
      // raised by how much the base is taller than an x.
      var top = m.height;
      for (final mark in runes.skip(1)) {
        var (mf, mg) = (f, f.glyph(mark));
        if (mg == 0) (mf, mg) = _glyph(mark, mark);
        if (mg == 0) {
          complete = false;
          continue;
        }
        final mm = mf.metrics(mg);
        final below = mm.height <= 0.05;
        final raise = below ? 0.0 : math.max(0.0, top - mf.xHeight);
        // A double accent (the tie of \t{oo}) centres on the join with
        // the next letter.
        final attach = _isDoubleMark(mark) ? m.advance : m.topAccentAttachment;
        glyphs.add(
          GlyphItem(mf, mg, x + attach - mm.topAccentAttachment, -raise, 1),
        );
        if (!below) top = math.max(top, mm.height + raise);
        if (mm.depth > descent) descent = mm.depth;
      }
      x += m.advance;
      if (top > ascent) ascent = top;
      if (m.depth > descent) descent = m.depth;
    }
    // Runs the fonts cannot draw are left to the renderer's text engine
    // (glyphs == null); the size is an estimate.
    return ShapedText(
      width: x,
      ascent: ascent,
      descent: descent,
      glyphs: complete ? glyphs : null,
      complete: complete,
    );
  }

  /// Combining marks that span two letters (U+035C–U+0362, U+1DCD,
  /// U+1DFC).
  static bool _isDoubleMark(int cp) =>
      (cp >= 0x35C && cp <= 0x362) || cp == 0x1DCD || cp == 0x1DFC;

  /// Maps a code point to the math-alphanumeric form matching [f], so bold
  /// or sans text still looks right without a separate text font.
  static int _styled(int cp, TextFont f) {
    final isUpper = cp >= 0x41 && cp <= 0x5A;
    final isLower = cp >= 0x61 && cp <= 0x7A;
    final isDigit = cp >= 0x30 && cp <= 0x39;
    if (!isUpper && !isLower && !isDigit) return cp;
    int latin(int upperBase) =>
        isUpper ? upperBase + cp - 0x41 : upperBase + 26 + cp - 0x61;
    switch (f.family) {
      case TextFamily.mono:
        return isDigit ? 0x1D7F6 + cp - 0x30 : latin(0x1D670);
      case TextFamily.sans:
        if (isDigit) return (f.bold ? 0x1D7EC : 0x1D7E2) + cp - 0x30;
        if (f.bold && f.italic) return latin(0x1D63C);
        if (f.bold) return latin(0x1D5D4);
        if (f.italic) return latin(0x1D608);
        return latin(0x1D5A0);
      case TextFamily.roman:
        if (isDigit) return f.bold ? 0x1D7CE + cp - 0x30 : cp;
        if (f.bold && f.italic) return latin(0x1D468);
        if (f.bold) return latin(0x1D400);
        if (f.italic) {
          if (cp == 0x68) return 0x210E;
          return latin(0x1D434);
        }
        return cp;
    }
  }
}

/// Whether [text] reads right to left: its first strong character is
/// Hebrew, Arabic, Syriac, Thaana, N'Ko or another right-to-left script
/// (UAX #9 rule P2).
bool isRtlText(String text) {
  for (final r in text.runes) {
    if ((r >= 0x0590 && r <= 0x08FF) ||
        (r >= 0xFB1D && r <= 0xFDFF) ||
        (r >= 0xFE70 && r <= 0xFEFF) ||
        (r >= 0x10800 && r <= 0x10FFF) ||
        (r >= 0x1E800 && r <= 0x1EFFF)) {
      return true;
    }
    if ((r >= 0x41 && r <= 0x5A) ||
        (r >= 0x61 && r <= 0x7A) ||
        (r >= 0xC0 && r <= 0x24F) ||
        (r >= 0x370 && r <= 0x58F) ||
        (r >= 0x900 && r <= 0x1FFF) ||
        (r >= 0x3040 && r <= 0x9FFF) ||
        (r >= 0xAC00 && r <= 0xD7AF)) {
      return false;
    }
  }
  return false;
}

/// Whether [cp] is drawn as nothing: a default-ignorable code point
/// (variation selectors, zero-width space and joiners, bidi controls, the
/// invisible operators U+2061–U+2064, the byte order mark, tags), the
/// soft hyphen, or a line or paragraph separator.
bool isDefaultIgnorable(int cp) {
  if (cp < 0xAD) return false;
  return cp == 0xAD ||
      cp == 0x34F ||
      cp == 0x61C ||
      (cp >= 0x180B && cp <= 0x180F) ||
      (cp >= 0x200B && cp <= 0x200F) ||
      (cp >= 0x2028 && cp <= 0x202E) ||
      (cp >= 0x2060 && cp <= 0x206F) ||
      (cp >= 0xFE00 && cp <= 0xFE0F) ||
      cp == 0xFEFF ||
      (cp >= 0xE0000 && cp <= 0xE0FFF);
}
