import 'dart:typed_data';

import 'data/latin_modern_math_data.dart';
import 'data/stix_two_math_data.dart';
import 'math_table.dart';
import 'opentype.dart';
import 'path.dart';
import 'reader.dart';
import 'variations.dart';

/// Size information for one glyph, in em.
final class GlyphMetrics {
  /// Creates metrics.
  const GlyphMetrics({
    required this.glyph,
    required this.advance,
    required this.height,
    required this.depth,
    required this.left,
    required this.right,
    required this.italicCorrection,
    required this.topAccentAttachment,
  });

  /// Glyph id.
  final int glyph;

  /// Advance width.
  final double advance;

  /// Ink extent above the baseline (≥ 0 unless the ink is below it).
  final double height;

  /// Ink extent below the baseline, positive downwards.
  final double depth;

  /// Left edge of the ink (left side bearing).
  final double left;

  /// Right edge of the ink.
  final double right;

  /// Italic correction (0 when the font gives none).
  final double italicCorrection;

  /// Horizontal position for a top accent (the centre when the font gives
  /// none).
  final double topAccentAttachment;
}

/// A size variant or assembly part in em.
final class StretchPart {
  /// Creates a part.
  const StretchPart(
    this.glyph,
    this.startConnector,
    this.endConnector,
    this.fullAdvance, {
    required this.isExtender,
  });

  /// Glyph id.
  final int glyph;

  /// Start connector length.
  final double startConnector;

  /// End connector length.
  final double endConnector;

  /// Full advance.
  final double fullAdvance;

  /// Repeatable.
  final bool isExtender;
}

/// How a glyph stretches, in em.
final class StretchInfo {
  /// Creates stretch info.
  const StretchInfo(this.variants, this.parts, this.italicsCorrection);

  /// Ready-made variants: (glyph, advance in the stretch direction).
  final List<(int, double)> variants;

  /// Assembly parts (bottom→top / left→right); empty if none.
  final List<StretchPart> parts;

  /// Italics correction of the assembly.
  final double italicsCorrection;
}

/// A math font: an OpenType font with a `MATH` table, measured in em.
///
/// This is what layout reads. Every length it returns is in em (font
/// units ÷ units per em), so callers multiply by the font size.
///
/// A variable font is used at its default instance unless axis values
/// are given (`variations`, [instance]): then outlines, advances and
/// text shaping follow them, and so do the `MATH` table's constants,
/// italics corrections, top accent attachments and math kerning where
/// the font gives them variation deltas.
final class MathFont {
  /// Wraps a parsed [font]. Throws if it has no `MATH` table.
  MathFont(this.font) : _math = font.math ?? _noMath(font), _default = null {
    _em = font.unitsPerEm.toDouble();
  }

  /// Parses a font file; a variable font at axis [variations] (tag →
  /// value, as in `{'wght': 700}`; see [instance]).
  factory MathFont.fromBytes(
    Uint8List bytes, {
    Map<String, double> variations = const {},
  }) {
    final font = MathFont(OpenTypeFont.parse(bytes));
    return variations.isEmpty ? font : font.instance(variations);
  }

  static MathTable _noMath(OpenTypeFont font) => throw FontFormatException(
    "'${font.familyName}' has no MATH table; it cannot be used as a math font",
  );

  /// A font used only for its glyphs, as a symbol fallback after the math
  /// font ([layoutFormula]'s `fallbackFonts`); it needs no `MATH` table
  /// (Noto Sans Symbols, a system symbol font…).
  ///
  /// From a font collection (`.ttc`), font [index]; a variable font at
  /// axis [variations] (see [instance]), as in
  /// `MathFont.symbols(bytes, variations: {'wght': 700, 'wdth': 75})`.
  factory MathFont.symbols(
    Uint8List bytes, {
    int index = 0,
    Map<String, double> variations = const {},
  }) {
    final font = OpenTypeFont.parse(bytes, index: index);
    final symbols = MathFont._withTable(font, font.math ?? font.emptyMath);
    return variations.isEmpty ? symbols : symbols.instance(variations);
  }

  /// Wraps a parsed [font] used only for its glyphs, like
  /// [MathFont.symbols] but without parsing the file again.
  factory MathFont.symbolsOf(OpenTypeFont font) =>
      MathFont._withTable(font, font.math ?? font.emptyMath);

  MathFont._withTable(this.font, this._math, [this._default]) {
    _em = font.unitsPerEm.toDouble();
  }

  /// The font this instance was made from; null for the default.
  final MathFont? _default;

  final Map<OpenTypeFont, MathFont> _instances = {};

  /// This font at variation axis [values] (tag → value in the axis's own
  /// units, as in `{'wght': 700}`), with its own glyph and metric caches;
  /// see [OpenTypeFont.instance]. Axes left out take their defaults, so
  /// values do not add up across calls. The same values give the same
  /// object, and the default values (or a font that does not vary) give
  /// the default font.
  MathFont instance(Map<String, double> values) {
    final root = _default ?? this;
    final varied = root.font.instance(values);
    if (identical(varied, root.font)) return root;
    return root._instances[varied] ??= MathFont._withTable(
      varied,
      // The font's own MATH table varies with it; a symbol font's empty
      // one does not.
      identical(root._math, root.font.math) ? varied.math! : root._math,
      root,
    );
  }

  /// The variation axes (`fvar`); empty when the font does not vary.
  List<FontAxis> get axes => font.axes;

  /// The axis values this font is at, tag → value, for every axis.
  Map<String, double> get variations => font.variations;

  /// Latin Modern Math, bundled with val_latex (GUST Font License).
  static MathFont get latinModern =>
      _latinModern ??= MathFont.fromBytes(latinModernMathBytes);
  static MathFont? _latinModern;

  /// STIX Two Math, bundled with val_latex (SIL Open Font License) as the
  /// fallback for symbols Latin Modern Math lacks; decoded the first time
  /// one is needed.
  static MathFont get stixTwo =>
      _stixTwo ??= MathFont.fromBytes(stixTwoMathBytes);
  static MathFont? _stixTwo;

  /// The underlying font.
  final OpenTypeFont font;

  final MathTable _math;
  late final double _em;
  final Map<int, GlyphMetrics> _metrics = {};

  /// Family name.
  String get name => font.familyName ?? 'unknown';

  /// Units per em.
  double get unitsPerEm => _em;

  /// Converts font units to em.
  double em(num fontUnits) => fontUnits / _em;

  /// A `MATH` constant in em. Percent constants
  /// (`scriptPercentScaleDown`, `scriptScriptPercentScaleDown`,
  /// `radicalDegreeBottomRaisePercent`) are returned as fractions (0.7).
  double constant(String name) {
    final v = _math.constants[name];
    if (name.endsWith('Percent') || name.endsWith('PercentScaleDown')) {
      return v / 100;
    }
    return em(v);
  }

  /// All constants as returned by [constant].
  Map<String, double> get constants => {
    for (final n in MathConstants.names) n: constant(n),
  };

  /// x-height in em.
  late final double xHeight = em(font.xHeight);

  /// Minimum connector overlap for assemblies, in em.
  late final double minConnectorOverlap = em(_math.minConnectorOverlap);

  /// The glyph for [codePoint], or 0 when the font has none.
  int glyph(int codePoint) => font.glyphForCodePoint(codePoint);

  /// [glyph]'s script-size form (`ssty`) for script [level] 1 (script) or
  /// 2 (scriptscript), or [glyph] when the font has none.
  int scriptVariant(int glyph, int level) {
    final alternates = font.gsub?.feature('ssty')[glyph];
    if (alternates == null || alternates.isEmpty || level < 1) return glyph;
    return alternates[(level - 1).clamp(0, alternates.length - 1)];
  }

  /// [glyph]'s right-to-left mirrored form (`rtlm`), or null.
  int? mirroredVariant(int glyph) {
    final alternates = font.gsub?.feature('rtlm')[glyph];
    return alternates == null || alternates.isEmpty ? null : alternates.first;
  }

  /// Whether the font maps [codePoint].
  bool has(int codePoint) => font.hasCodePoint(codePoint);

  /// Metrics of [glyph].
  GlyphMetrics metrics(int glyph) => _metrics[glyph] ??= _measure(glyph);

  GlyphMetrics _measure(int glyph) {
    final bounds = font.outline(glyph).bounds;
    final advance = em(font.advance(glyph));
    final italic = _math.italicsCorrection(glyph);
    final accent = _math.topAccentAttachment(glyph);
    return GlyphMetrics(
      glyph: glyph,
      advance: advance,
      height: em(bounds.yMax),
      depth: em(-bounds.yMin),
      left: em(bounds.xMin),
      right: em(bounds.xMax),
      italicCorrection: italic == null ? 0 : em(italic),
      topAccentAttachment: accent == null
          ? (bounds.xMax > bounds.xMin
                ? em(bounds.xMin + bounds.xMax) / 2
                : advance / 2)
          : em(accent),
    );
  }

  /// Whether [glyph] is an extended shape.
  bool isExtendedShape(int glyph) => _math.isExtendedShape(glyph);

  /// Math kerning for [glyph] (font units inside), or null.
  MathKernInfo? kern(int glyph) => _math.kernInfo(glyph);

  /// The kern for a script at [heightEm] on [corner] of [glyph], in em.
  double kernAt(int glyph, MathKernCorner corner, double heightEm) {
    final info = _math.kernInfo(glyph);
    if (info == null) return 0;
    final k = switch (corner) {
      MathKernCorner.topRight => info.topRight,
      MathKernCorner.topLeft => info.topLeft,
      MathKernCorner.bottomRight => info.bottomRight,
      MathKernCorner.bottomLeft => info.bottomLeft,
    };
    return k == null ? 0 : em(k.at(heightEm * _em));
  }

  /// How [glyph] grows vertically, or null.
  StretchInfo? verticalStretch(int glyph) =>
      _stretch(_math.verticalConstruction(glyph));

  /// How [glyph] grows horizontally, or null.
  StretchInfo? horizontalStretch(int glyph) =>
      _stretch(_math.horizontalConstruction(glyph));

  StretchInfo? _stretch(GlyphConstruction? c) {
    if (c == null) return null;
    return StretchInfo(
      [for (final v in c.variants) (v.glyph, em(v.advance))],
      [
        for (final p in c.parts)
          StretchPart(
            p.glyph,
            em(p.startConnector),
            em(p.endConnector),
            em(p.fullAdvance),
            isExtender: p.isExtender,
          ),
      ],
      em(c.italicsCorrection),
    );
  }

  /// The outline of [glyph], in font units, y up.
  GlyphPath outline(int glyph) => font.outline(glyph);
}

/// A corner of a glyph for math kerning.
enum MathKernCorner {
  /// Superscripts.
  topRight,

  /// Pre-superscripts.
  topLeft,

  /// Subscripts.
  bottomRight,

  /// Pre-subscripts.
  bottomLeft,
}
