import 'reader.dart';
import 'variations.dart';

/// The OpenType `MATH` table constants, in font units.
///
/// Names follow the OpenType specification. The two percentages are plain
/// numbers (e.g. 70 for 70%).
final class MathConstants {
  MathConstants._(this._values);

  final Map<String, int> _values;

  /// Names of the constants, in table order.
  static const names = [
    'scriptPercentScaleDown',
    'scriptScriptPercentScaleDown',
    'delimitedSubFormulaMinHeight',
    'displayOperatorMinHeight',
    'mathLeading',
    'axisHeight',
    'accentBaseHeight',
    'flattenedAccentBaseHeight',
    'subscriptShiftDown',
    'subscriptTopMax',
    'subscriptBaselineDropMin',
    'superscriptShiftUp',
    'superscriptShiftUpCramped',
    'superscriptBottomMin',
    'superscriptBaselineDropMax',
    'subSuperscriptGapMin',
    'superscriptBottomMaxWithSubscript',
    'spaceAfterScript',
    'upperLimitGapMin',
    'upperLimitBaselineRiseMin',
    'lowerLimitGapMin',
    'lowerLimitBaselineDropMin',
    'stackTopShiftUp',
    'stackTopDisplayStyleShiftUp',
    'stackBottomShiftDown',
    'stackBottomDisplayStyleShiftDown',
    'stackGapMin',
    'stackDisplayStyleGapMin',
    'stretchStackTopShiftUp',
    'stretchStackBottomShiftDown',
    'stretchStackGapAboveMin',
    'stretchStackGapBelowMin',
    'fractionNumeratorShiftUp',
    'fractionNumeratorDisplayStyleShiftUp',
    'fractionDenominatorShiftDown',
    'fractionDenominatorDisplayStyleShiftDown',
    'fractionNumeratorGapMin',
    'fractionNumDisplayStyleGapMin',
    'fractionRuleThickness',
    'fractionDenominatorGapMin',
    'fractionDenomDisplayStyleGapMin',
    'skewedFractionHorizontalGap',
    'skewedFractionVerticalGap',
    'overbarVerticalGap',
    'overbarRuleThickness',
    'overbarExtraAscender',
    'underbarVerticalGap',
    'underbarRuleThickness',
    'underbarExtraDescender',
    'radicalVerticalGap',
    'radicalDisplayStyleVerticalGap',
    'radicalRuleThickness',
    'radicalExtraAscender',
    'radicalKernBeforeDegree',
    'radicalKernAfterDegree',
    'radicalDegreeBottomRaisePercent',
  ];

  static MathConstants _parse(
    FontReader r,
    int o,
    int Function(int record, int parent) value,
  ) {
    final v = <String, int>{};
    v[names[0]] = r.i16(o);
    v[names[1]] = r.i16(o + 2);
    v[names[2]] = r.u16(o + 4);
    v[names[3]] = r.u16(o + 6);
    // 51 MathValueRecords of 4 bytes each.
    for (var i = 0; i < 51; i++) {
      v[names[4 + i]] = value(o + 8 + i * 4, o);
    }
    v[names[55]] = r.i16(o + 8 + 51 * 4);
    return MathConstants._(v);
  }

  /// Value of the constant [name] (see [names]).
  int operator [](String name) {
    final value = _values[name];
    if (value == null) {
      throw ArgumentError.value(name, 'name', 'no such constant');
    }
    return value;
  }

  /// All constants.
  Map<String, int> get all => Map.unmodifiable(_values);
}

/// One size variant of a glyph.
final class GlyphVariant {
  /// Creates a variant.
  const GlyphVariant(this.glyph, this.advance);

  /// Variant glyph id.
  final int glyph;

  /// Its full advance in the stretch direction, font units.
  final int advance;
}

/// A piece of an extensible glyph assembly.
final class GlyphPart {
  /// Creates a part.
  const GlyphPart(
    this.glyph,
    this.startConnector,
    this.endConnector,
    this.fullAdvance, {
    required this.isExtender,
  });

  /// Part glyph id.
  final int glyph;

  /// Length of the connector at the start (bottom/left).
  final int startConnector;

  /// Length of the connector at the end (top/right).
  final int endConnector;

  /// Full advance of the part.
  final int fullAdvance;

  /// Whether the part may be repeated.
  final bool isExtender;
}

/// How a glyph grows: ready-made larger variants, then an assembly.
final class GlyphConstruction {
  /// Creates a construction.
  const GlyphConstruction(this.variants, this.parts, this.italicsCorrection);

  /// Pre-built variants, smallest first (the first is the glyph itself).
  final List<GlyphVariant> variants;

  /// Assembly parts, bottom-to-top or left-to-right; empty if none.
  final List<GlyphPart> parts;

  /// Italics correction of the assembly.
  final int italicsCorrection;
}

/// Math kerning for one corner of a glyph: kern values between heights.
final class MathKern {
  /// Creates a kern table.
  const MathKern(this.heights, this.kerns);

  /// Correction heights, ascending (font units).
  final List<int> heights;

  /// Kern values; one more than [heights].
  final List<int> kerns;

  /// The kern to use at [height].
  int at(double height) {
    for (var i = 0; i < heights.length; i++) {
      if (height < heights[i]) return kerns[i];
    }
    return kerns.last;
  }
}

/// The four math kern corners of a glyph.
final class MathKernInfo {
  /// Creates kern info.
  const MathKernInfo({
    this.topRight,
    this.topLeft,
    this.bottomRight,
    this.bottomLeft,
  });

  /// Top-right corner (superscripts).
  final MathKern? topRight;

  /// Top-left corner (pre-superscripts).
  final MathKern? topLeft;

  /// Bottom-right corner (subscripts).
  final MathKern? bottomRight;

  /// Bottom-left corner (pre-subscripts).
  final MathKern? bottomLeft;
}

/// The parsed `MATH` table.
///
/// At an instance of a variable font ([MathTable.parse]'s `variations`,
/// the `GDEF` item variation store at the instance), every
/// MathValueRecord whose device table is a VariationIndex table (delta
/// format 0x8000) adds its delta, rounded: the constants, italics
/// corrections, top accent attachments, math kerning and assembly
/// italics corrections. Hinting device tables add nothing.
final class MathTable {
  MathTable._(this._r, this._glyphInfo, this._variants, this._variations);

  /// Parses the table at [offset]; at an instance, with its `GDEF`
  /// [variations].
  factory MathTable.parse(
    FontReader r,
    int offset, {
    ItemVariationStore? variations,
  }) {
    final glyphInfo = r.u16(offset + 6);
    final variants = r.u16(offset + 8);
    final table = MathTable._(
      r,
      glyphInfo == 0 ? null : offset + glyphInfo,
      variants == 0 ? null : offset + variants,
      variations,
    );
    table.constants = MathConstants._parse(
      r,
      offset + r.u16(offset + 4),
      table._value,
    );
    return table;
  }

  /// An empty table, for fonts used only for their glyphs (symbol
  /// fallbacks): no constants, italic corrections, variants or kerning.
  factory MathTable.empty(FontReader r) =>
      MathTable._(r, null, null, null)..constants = MathConstants._({});

  /// The constants.
  late final MathConstants constants;

  final FontReader _r;
  final int? _glyphInfo;
  final int? _variants;
  final ItemVariationStore? _variations;

  /// The MathValueRecord at [record] (its device table at an offset from
  /// [parent]), with its variation delta at the instance.
  int _value(int record, int parent) {
    final value = _r.i16(record);
    final store = _variations;
    if (store == null) return value;
    final device = _r.u16(record + 2);
    if (device == 0) return value;
    final at = parent + device;
    if (_r.u16(at + 4) != 0x8000) return value;
    return value + store.delta((_r.u16(at) << 16) | _r.u16(at + 2)).round();
  }

  late final Map<int, int> _italics = _valueTable(0);
  late final Map<int, int> _topAccents = _valueTable(2);
  late final Set<int> _extendedShapes = _extended();
  late final Map<int, int> _kernOffsets = _kernInfoOffsets();
  final Map<int, MathKernInfo> _kerns = {};

  late final int _minConnectorOverlap = _variants == null
      ? 0
      : _r.u16(_variants);
  late final Map<int, int> _vertical = _constructionOffsets(vertical: true);
  late final Map<int, int> _horizontal = _constructionOffsets(vertical: false);
  final Map<int, GlyphConstruction> _vConstructions = {};
  final Map<int, GlyphConstruction> _hConstructions = {};

  /// Minimum overlap between assembly parts, font units.
  int get minConnectorOverlap => _minConnectorOverlap;

  /// Italics correction of [glyph], or null.
  int? italicsCorrection(int glyph) => _italics[glyph];

  /// Top accent attachment x of [glyph], or null (use the centre).
  int? topAccentAttachment(int glyph) => _topAccents[glyph];

  /// Whether [glyph] is an extended shape (accents sit above its top).
  bool isExtendedShape(int glyph) => _extendedShapes.contains(glyph);

  /// Math kerning of [glyph], or null.
  MathKernInfo? kernInfo(int glyph) {
    final cached = _kerns[glyph];
    if (cached != null) return cached;
    final record = _kernOffsets[glyph];
    if (record == null) return null;
    MathKern? corner(int i) {
      final off = _r.u16(record + i * 2);
      if (off == 0) return null;
      return _mathKern(_kernInfoBase! + off);
    }

    return _kerns[glyph] = MathKernInfo(
      topRight: corner(0),
      topLeft: corner(1),
      bottomRight: corner(2),
      bottomLeft: corner(3),
    );
  }

  /// How [glyph] grows vertically, or null.
  GlyphConstruction? verticalConstruction(int glyph) {
    final off = _vertical[glyph];
    if (off == null) return null;
    return _vConstructions[glyph] ??= _construction(off);
  }

  /// How [glyph] grows horizontally, or null.
  GlyphConstruction? horizontalConstruction(int glyph) {
    final off = _horizontal[glyph];
    if (off == null) return null;
    return _hConstructions[glyph] ??= _construction(off);
  }

  // ---------------------------------------------------------------------

  Map<int, int> _valueTable(int which) {
    final gi = _glyphInfo;
    if (gi == null) return const {};
    final off = _r.u16(gi + which);
    if (off == 0) return const {};
    final base = gi + off;
    final coverage = _coverage(base + _r.u16(base));
    final count = _r.u16(base + 2);
    final out = <int, int>{};
    for (var i = 0; i < coverage.length && i < count; i++) {
      out[coverage[i]] = _value(base + 4 + i * 4, base);
    }
    return out;
  }

  Set<int> _extended() {
    final gi = _glyphInfo;
    if (gi == null) return const {};
    final off = _r.u16(gi + 4);
    if (off == 0) return const {};
    return _coverage(gi + off).toSet();
  }

  int? _kernInfoBase;

  Map<int, int> _kernInfoOffsets() {
    final gi = _glyphInfo;
    if (gi == null) return const {};
    final off = _r.u16(gi + 6);
    if (off == 0) return const {};
    final base = gi + off;
    _kernInfoBase = base;
    final coverage = _coverage(base + _r.u16(base));
    final count = _r.u16(base + 2);
    return {
      for (var i = 0; i < coverage.length && i < count; i++)
        coverage[i]: base + 4 + i * 8,
    };
  }

  MathKern _mathKern(int o) {
    final n = _r.u16(o);
    final heights = [for (var i = 0; i < n; i++) _value(o + 2 + i * 4, o)];
    final kerns = [
      for (var i = 0; i <= n; i++) _value(o + 2 + n * 4 + i * 4, o),
    ];
    return MathKern(heights, kerns);
  }

  Map<int, int> _constructionOffsets({required bool vertical}) {
    final v = _variants;
    if (v == null) return const {};
    final coverageOff = _r.u16(v + (vertical ? 2 : 4));
    final vCount = _r.u16(v + 6);
    final hCount = _r.u16(v + 8);
    if (coverageOff == 0) return const {};
    final coverage = _coverage(v + coverageOff);
    final first = vertical ? 0 : vCount;
    final count = vertical ? vCount : hCount;
    return {
      for (var i = 0; i < coverage.length && i < count; i++)
        coverage[i]: v + _r.u16(v + 10 + (first + i) * 2),
    };
  }

  GlyphConstruction _construction(int o) {
    final assemblyOff = _r.u16(o);
    final n = _r.u16(o + 2);
    final variants = [
      for (var i = 0; i < n; i++)
        GlyphVariant(_r.u16(o + 4 + i * 4), _r.u16(o + 6 + i * 4)),
    ];
    if (assemblyOff == 0) return GlyphConstruction(variants, const [], 0);
    final a = o + assemblyOff;
    final italics = _value(a, a);
    final partCount = _r.u16(a + 4);
    final parts = [
      for (var i = 0; i < partCount; i++)
        GlyphPart(
          _r.u16(a + 6 + i * 10),
          _r.u16(a + 8 + i * 10),
          _r.u16(a + 10 + i * 10),
          _r.u16(a + 12 + i * 10),
          isExtender: _r.u16(a + 14 + i * 10) & 1 != 0,
        ),
    ];
    return GlyphConstruction(variants, parts, italics);
  }

  /// Glyph ids of an OpenType Coverage table, in coverage-index order.
  List<int> _coverage(int o) => readCoverage(_r, o);
}

/// Reads an OpenType Coverage table: glyph ids in coverage-index order.
List<int> readCoverage(FontReader r, int o) {
  final format = r.u16(o);
  if (format == 1) {
    final n = r.u16(o + 2);
    return [for (var i = 0; i < n; i++) r.u16(o + 4 + i * 2)];
  }
  if (format == 2) {
    final n = r.u16(o + 2);
    final out = <int>[];
    for (var i = 0; i < n; i++) {
      final start = r.u16(o + 4 + i * 6);
      final end = r.u16(o + 6 + i * 6);
      final index = r.u16(o + 8 + i * 6);
      while (out.length < index) {
        out.add(-1);
      }
      for (var g = start; g <= end; g++) {
        out.add(g);
      }
    }
    return out;
  }
  throw FontFormatException('Unknown coverage format $format');
}
