import 'dart:typed_data';

import 'cff.dart';
import 'glyf.dart';
import 'gsub.dart';
import 'gvar.dart';
import 'ot_layout.dart';
import 'math_table.dart';
import 'path.dart';
import 'reader.dart';
import 'variations.dart';

/// An OpenType (or TrueType) font, parsed in pure Dart.
///
/// Reads the tables math layout needs: `head`, `hhea`, `maxp`, `hmtx`,
/// `cmap`, `OS/2`, `post`, `name`, `MATH`, and outlines from `CFF `,
/// `CFF2` or `glyf`. Tables are parsed lazily; outlines are cached per
/// glyph.
///
/// A variable font (`fvar`) is parsed at its default instance; [instance]
/// gives it at other axis values (through `avar` 1 or 2), with `gvar` or
/// blended `CFF2` outlines, `HVAR` (or phantom-point) advances, `MVAR`
/// metrics, the `MATH` table's device deltas and the layout tables'
/// device deltas and feature variations at those values.
final class OpenTypeFont {
  OpenTypeFont._(
    this.bytes,
    this._r,
    this._tables, [
    this._default,
    this.normalizedCoordinates = const [],
    this._values = const {},
  ]);

  /// Parses [bytes]; from a TrueType collection (`.ttc`), font [index].
  factory OpenTypeFont.parse(Uint8List bytes, {int index = 0}) {
    final r = FontReader(bytes);
    var start = 0;
    if (r.u32(0) == 0x74746366) {
      final count = r.u32(8);
      if (index < 0 || index >= count) {
        throw FontFormatException(
          'The collection has $count fonts; there is no font $index',
        );
      }
      start = r.u32(12 + index * 4);
    }
    final version = r.u32(start);
    if (version != 0x00010000 &&
        version != 0x4F54544F &&
        version != 0x74727565) {
      throw FontFormatException(
        'Not an OpenType font (0x${version.toRadixString(16)})',
      );
    }
    final n = r.u16(start + 4);
    final tables = <String, (int, int)>{};
    for (var i = 0; i < n; i++) {
      final rec = start + 12 + i * 16;
      tables[r.tag(rec)] = (r.u32(rec + 8), r.u32(rec + 12));
    }
    return OpenTypeFont._(bytes, r, tables);
  }

  /// The font file.
  final Uint8List bytes;

  final FontReader _r;
  final Map<String, (int, int)> _tables;

  /// Tags of the tables present.
  Iterable<String> get tableTags => _tables.keys;

  int _table(String tag) {
    final t = _tables[tag];
    if (t == null) throw FontFormatException("Missing '$tag' table");
    return t.$1;
  }

  bool _has(String tag) => _tables.containsKey(tag);

  // ---- fvar / avar ----------------------------------------------------------

  /// The default instance this one was made from; null for the default.
  final OpenTypeFont? _default;

  OpenTypeFont get _root => _default ?? this;

  late final FontVariationAxes? _axes = _default != null
      ? _default._axes
      : _has('fvar')
      ? FontVariationAxes(
          _r,
          _table('fvar'),
          avar: _tables['avar']?.$1,
          name: _name,
        )
      : null;

  /// The variation axes (`fvar`); empty when the font does not vary.
  List<FontAxis> get axes => _axes?.axes ?? const [];

  /// The named instances (`fvar`): "Bold", "Condensed"… and their axis
  /// values, for [instance].
  List<NamedInstance> get namedInstances => _axes?.instances ?? const [];

  /// Normalized coordinates of this instance, one per axis (−1…1); empty
  /// for the default instance.
  final List<double> normalizedCoordinates;

  final Map<String, double> _values;

  /// The axis values of this instance, tag → value, for every axis.
  Map<String, double> get variations => {
    for (final a in axes) a.tag: _values[a.tag] ?? a.defaultValue,
  };

  final Map<String, OpenTypeFont> _instances = {};

  /// This font at axis [values] (tag → value in the axis's own units, as
  /// in `{'wght': 700, 'wdth': 75}`), with its own outline and advance
  /// caches. Axes left out take their defaults; values are clamped to
  /// the axis range; tags the font has no axis for are ignored. Always
  /// made from the default instance, so values do not add up. Instances
  /// are cached, and one at the default coordinates is the default font
  /// itself (as is any instance of a font that does not vary).
  OpenTypeFont instance(Map<String, double> values) {
    final root = _root;
    final axes = root._axes;
    if (axes == null) return root;
    final coords = axes.normalize(values);
    if (coords.every((c) => c == 0)) return root;
    return root._instances[coords.join(
      ',',
    )] ??= OpenTypeFont._(bytes, _r, _tables, root, List.unmodifiable(coords), {
      for (final a in axes.axes)
        if (values[a.tag] case final v?)
          a.tag: v.clamp(a.minValue, a.maxValue).toDouble(),
    });
  }

  /// The item variation store at [at], at this instance's coordinates.
  ItemVariationStore _store(int at) =>
      ItemVariationStore(_r, at, normalizedCoordinates);

  // ---- MVAR -----------------------------------------------------------------

  late final Map<String, int> _mvar = () {
    final t = _tables['MVAR']?.$1;
    if (t == null || normalizedCoordinates.isEmpty) {
      return const <String, int>{};
    }
    final size = _r.u16(t + 6), count = _r.u16(t + 8);
    final storeOffset = _r.u16(t + 10);
    if (storeOffset == 0) return const <String, int>{};
    final store = _store(t + storeOffset);
    return {
      for (var i = 0; i < count; i++)
        _r.tag(t + 12 + i * size): store
            .delta(_r.u32(t + 12 + i * size + 4))
            .round(),
    };
  }();

  /// The `MVAR` delta of metric [tag] at this instance, font units.
  int _metricDelta(String tag) => _mvar[tag] ?? 0;

  // ---- head / hhea / maxp -----------------------------------------------

  /// Font units per em.
  late final int unitsPerEm = _r.u16(_table('head') + 18);

  late final int _indexToLocFormat = _r.i16(_table('head') + 50);

  /// Typographic ascender (`hhea`), font units.
  late final int ascender = _r.i16(_table('hhea') + 4) + _metricDelta('hasc');

  /// Typographic descender (`hhea`, negative), font units.
  late final int descender = _r.i16(_table('hhea') + 6) + _metricDelta('hdsc');

  late final int _numberOfHMetrics = _r.u16(_table('hhea') + 34);

  /// Number of glyphs.
  late final int glyphCount = _r.u16(_table('maxp') + 4);

  // ---- OS/2 / post --------------------------------------------------------

  /// x-height, font units (from `OS/2` version ≥ 2, else the height of `x`).
  late final int xHeight = switch (_os2(86)) {
    final v? => v + _metricDelta('xhgt'),
    null => _inkTop('x'),
  };

  /// Cap height, font units.
  late final int capHeight = switch (_os2(88)) {
    final v? => v + _metricDelta('cpht'),
    null => _inkTop('H'),
  };

  int? _os2(int field) {
    if (!_has('OS/2')) return null;
    final o = _table('OS/2');
    if (_r.u16(o) < 2) return null;
    final v = _r.i16(o + field);
    return v == 0 ? null : v;
  }

  int _inkTop(String char) {
    final g = glyphForCodePoint(char.codeUnitAt(0));
    return g == 0 ? 0 : outline(g).bounds.yMax.round();
  }

  /// Italic angle in degrees (negative leans right).
  late final double italicAngle = _has('post')
      ? _r.fixed(_table('post') + 4)
      : 0;

  /// The `OS/2` table's offset when it holds [size] bytes, else null.
  int? _os2Field(int field, int size) {
    final t = _tables['OS/2'];
    if (t == null || field + size > t.$2) return null;
    return t.$1 + field;
  }

  /// `OS/2` weight class (`usWeightClass`: 400 regular, 700 bold), or
  /// null without `OS/2`.
  late final int? weightClass = switch (_os2Field(4, 2)) {
    final o? => _r.u16(o),
    null => null,
  };

  /// `OS/2` embedding permissions (`fsType`), or null without `OS/2`:
  /// 0 installable; bit 1 (0x2) restricted (no embedding), bit 2 (0x4)
  /// preview and print, bit 3 (0x8) editable; bit 8 (0x100) no
  /// subsetting; bit 9 (0x200) bitmap embedding only.
  late final int? fsType = switch (_os2Field(8, 2)) {
    final o? => _r.u16(o),
    null => null,
  };

  /// `OS/2` font selection flags (`fsSelection`: italic, bold, regular,
  /// `USE_TYPO_METRICS`…), or null without `OS/2`.
  late final int? fsSelection = switch (_os2Field(62, 2)) {
    final o? => _r.u16(o),
    null => null,
  };

  /// Whether `OS/2` asks for its typographic metrics to set line
  /// spacing (`fsSelection` bit 7, `USE_TYPO_METRICS`); null without
  /// `OS/2`.
  bool? get useTypoMetrics => switch (fsSelection) {
    final f? => f & 0x80 != 0,
    null => null,
  };

  /// `OS/2` typographic ascender (`sTypoAscender`), font units; null
  /// without `OS/2`.
  late final int? typoAscender = switch (_os2Field(68, 2)) {
    final o? => _r.i16(o) + _metricDelta('hasc'),
    null => null,
  };

  /// `OS/2` typographic descender (`sTypoDescender`, negative), font
  /// units; null without `OS/2`.
  late final int? typoDescender = switch (_os2Field(70, 2)) {
    final o? => _r.i16(o) + _metricDelta('hdsc'),
    null => null,
  };

  /// `OS/2` typographic line gap (`sTypoLineGap`), font units; null
  /// without `OS/2`.
  late final int? typoLineGap = switch (_os2Field(72, 2)) {
    final o? => _r.i16(o) + _metricDelta('hlgp'),
    null => null,
  };

  /// `OS/2` clipping ascent (`usWinAscent`, positive), font units; null
  /// without `OS/2` (or one too short to have it).
  late final int? winAscent = switch (_os2Field(74, 2)) {
    final o? => _r.u16(o) + _metricDelta('hcla'),
    null => null,
  };

  /// `OS/2` clipping descent (`usWinDescent`, positive below the
  /// baseline), font units; null without `OS/2`.
  late final int? winDescent = switch (_os2Field(76, 2)) {
    final o? => _r.u16(o) + _metricDelta('hcld'),
    null => null,
  };

  /// `hhea` line gap, font units; null without `hhea`.
  late final int? lineGap = _has('hhea')
      ? _r.i16(_table('hhea') + 8) + _metricDelta('hlgp')
      : null;

  /// `post` underline position (top of the underline, negative below
  /// the baseline), font units; null without `post`.
  late final int? underlinePosition = _has('post')
      ? _r.i16(_table('post') + 8) + _metricDelta('undo')
      : null;

  /// `post` underline thickness, font units; null without `post`.
  late final int? underlineThickness = _has('post')
      ? _r.i16(_table('post') + 10) + _metricDelta('unds')
      : null;

  /// Whether `post` says the font is monospaced; null without `post`.
  late final bool? isFixedPitch = _has('post')
      ? _r.u32(_table('post') + 12) != 0
      : null;

  /// `head` style bits (`macStyle`: 0x1 bold, 0x2 italic…); null without
  /// `head`.
  late final int? macStyle = _has('head') ? _r.u16(_table('head') + 44) : null;

  /// The bounding box of all glyphs (`head`), font units; null without
  /// `head`.
  late final ({int xMin, int yMin, int xMax, int yMax})? bbox = _has('head')
      ? (
          xMin: _r.i16(_table('head') + 36),
          yMin: _r.i16(_table('head') + 38),
          xMax: _r.i16(_table('head') + 40),
          yMax: _r.i16(_table('head') + 42),
        )
      : null;

  // ---- kern -----------------------------------------------------------------

  /// The kerning between glyphs [left] and [right] from the `kern`
  /// table's horizontal format 0 subtables (fonts without GPOS kerning),
  /// font units; 0 when there is none.
  int kernPair(int left, int right) => _kernPairs[(left << 16) | right] ?? 0;

  late final Map<int, int> _kernPairs = () {
    final pairs = <int, int>{};
    final t = _tables['kern'];
    if (t == null) return pairs;
    try {
      final o = t.$1;
      // Version 0 (OpenType): u16 version, u16 count, then subtables of
      // u16 version, u16 length, u16 coverage. (Apple's version 1 is
      // read by the shaper.)
      if (_r.u16(o) != 0) return pairs;
      final count = _r.u16(o + 2);
      var at = o + 4;
      for (var i = 0; i < count; i++) {
        final length = _r.u16(at + 2);
        final coverage = _r.u16(at + 4);
        // Horizontal, not minimum, not cross-stream, format 0.
        if (coverage & 0x7 == 0x1 && coverage >> 8 == 0) {
          final n = _r.u16(at + 6);
          for (var k = 0; k < n; k++) {
            final rec = at + 14 + k * 6;
            final key = (_r.u16(rec) << 16) | _r.u16(rec + 2);
            pairs[key] = (pairs[key] ?? 0) + _r.i16(rec + 4);
          }
        }
        // A length that overflowed 16 bits (big format 0 tables): the
        // pairs say how long it is.
        at += coverage >> 8 == 0 && coverage & 1 == 1
            ? 14 + _r.u16(at + 6) * 6
            : length;
      }
    } on Object {
      // Malformed: the pairs read so far.
    }
    return pairs;
  }();

  // ---- name -----------------------------------------------------------------

  /// Family name (name id 1), if present.
  late final String? familyName = _name(1);

  /// Full name (name id 4), if present.
  late final String? fullName = _name(4);

  String? _name(int id) {
    if (!_has('name')) return null;
    final o = _table('name');
    final count = _r.u16(o + 2);
    final strings = o + _r.u16(o + 4);
    String? fallback;
    for (var i = 0; i < count; i++) {
      final rec = o + 6 + i * 12;
      final platform = _r.u16(rec);
      final nameId = _r.u16(rec + 6);
      if (nameId != id) continue;
      final length = _r.u16(rec + 8);
      final offset = strings + _r.u16(rec + 10);
      if (platform == 3 || platform == 0) {
        final units = [
          for (var k = 0; k + 1 < length; k += 2) _r.u16(offset + k),
        ];
        return String.fromCharCodes(units);
      }
      if (platform == 1) {
        fallback = String.fromCharCodes([
          for (var k = 0; k < length; k++) _r.u8(offset + k),
        ]);
      }
    }
    return fallback;
  }

  // ---- hmtx -----------------------------------------------------------------

  /// Advance width of [glyph], font units: at an instance, with its
  /// `HVAR` delta, or from its varied phantom points without `HVAR`.
  int advance(int glyph) {
    if (glyph < 0 || glyph >= glyphCount) return 0;
    final base = _hmtxAdvance(glyph);
    if (normalizedCoordinates.isEmpty) return base;
    return _advances[glyph] ??= _variedAdvance(glyph, base);
  }

  int _hmtxAdvance(int glyph) {
    final n = _numberOfHMetrics;
    return _r.u16(_table('hmtx') + (glyph < n ? glyph : n - 1) * 4);
  }

  int _leftSideBearing(int glyph) {
    final o = _table('hmtx');
    final n = _numberOfHMetrics;
    return glyph < n
        ? _r.i16(o + glyph * 4 + 2)
        : _r.i16(o + n * 4 + (glyph - n) * 2);
  }

  final Map<int, int> _advances = {};

  int _variedAdvance(int glyph, int base) {
    final hvar = _hvar;
    if (hvar != null) {
      // OpenType "HVAR": without an advance mapping, the glyph id is the
      // inner index of outer 0.
      final map = _r.u32(_table('HVAR') + 8);
      final index = map == 0
          ? glyph
          : deltaSetIndex(_r, _table('HVAR') + map, glyph);
      final varied = base + hvar.delta(index).round();
      return varied < 0 ? 0 : varied;
    }
    final phantom = _glyf?.advance(glyph)?.round() ?? base;
    return phantom < 0 ? 0 : phantom;
  }

  late final ItemVariationStore? _hvar = _has('HVAR')
      ? _store(_table('HVAR') + _r.u32(_table('HVAR') + 4))
      : null;

  // ---- cmap -----------------------------------------------------------------

  late final Map<int, int> _cmap = _default?._cmap ?? _parseCmap();

  /// The glyph for Unicode [codePoint], or 0 (`.notdef`).
  int glyphForCodePoint(int codePoint) => _cmap[codePoint] ?? 0;

  /// Whether the font maps [codePoint].
  bool hasCodePoint(int codePoint) => _cmap.containsKey(codePoint);

  /// All mapped code points.
  Iterable<int> get codePoints => _cmap.keys;

  Map<int, int> _parseCmap() {
    final o = _table('cmap');
    final n = _r.u16(o + 2);
    int? best;
    var bestRank = -1;
    for (var i = 0; i < n; i++) {
      final platform = _r.u16(o + 4 + i * 8);
      final encoding = _r.u16(o + 6 + i * 8);
      final offset = o + _r.u32(o + 8 + i * 8);
      final format = _r.u16(offset);
      final rank = switch ((platform, encoding, format)) {
        (3, 10, 12) => 4,
        (0, _, 12) => 3,
        (3, 1, 4) => 2,
        (0, _, 4) => 1,
        _ => -1,
      };
      if (rank > bestRank) {
        bestRank = rank;
        best = offset;
      }
    }
    if (best == null) return const {};
    return _r.u16(best) == 12 ? _cmap12(best) : _cmap4(best);
  }

  Map<int, int> _cmap4(int o) {
    final segX2 = _r.u16(o + 6);
    final ends = o + 14;
    final starts = ends + segX2 + 2;
    final deltas = starts + segX2;
    final rangeOffsets = deltas + segX2;
    final map = <int, int>{};
    for (var s = 0; s < segX2 ~/ 2; s++) {
      final end = _r.u16(ends + s * 2);
      final start = _r.u16(starts + s * 2);
      final delta = _r.i16(deltas + s * 2);
      final ro = _r.u16(rangeOffsets + s * 2);
      for (var c = start; c <= end && c != 0xFFFF; c++) {
        int g;
        if (ro == 0) {
          g = (c + delta) & 0xFFFF;
        } else {
          final addr = rangeOffsets + s * 2 + ro + (c - start) * 2;
          g = _r.u16(addr);
          if (g != 0) g = (g + delta) & 0xFFFF;
        }
        if (g != 0) map[c] = g;
      }
    }
    return map;
  }

  Map<int, int> _cmap12(int o) {
    final groups = _r.u32(o + 12);
    final map = <int, int>{};
    for (var i = 0; i < groups; i++) {
      final g = o + 16 + i * 12;
      final start = _r.u32(g);
      final end = _r.u32(g + 4);
      final glyph = _r.u32(g + 8);
      for (var c = start; c <= end; c++) {
        map[c] = glyph + (c - start);
      }
    }
    return map;
  }

  // ---- outlines --------------------------------------------------------------

  late final CffFont? _cff = _default != null
      ? _default._cff
      : _has('CFF ')
      ? CffFont(_r, _table('CFF '))
      : null;

  late final GlyfOutlines? _glyf = _has('glyf') && _has('loca')
      ? GlyfOutlines(
          _r,
          glyfOffset: _table('glyf'),
          locaOffset: _table('loca'),
          glyphCount: glyphCount,
          longOffsets: _indexToLocFormat == 1,
          variations: _has('gvar') && normalizedCoordinates.isNotEmpty
              ? GlyphVariations(_r, _table('gvar'), normalizedCoordinates)
              : null,
          metrics: (g) => (_hmtxAdvance(g), _leftSideBearing(g)),
        )
      : null;

  final Map<int, GlyphPath> _outlines = {};

  /// The outline of [glyph] in font units, y up. Cached.
  GlyphPath outline(int glyph) => _outlines[glyph] ??= _loadOutline(glyph);

  late final Cff2Font? _cff2 = _default != null
      ? _default._cff2
      : _has('CFF2')
      ? Cff2Font(_r, _table('CFF2'))
      : null;

  /// The `CFF2` variation store at this instance; null at the default.
  late final ItemVariationStore? _cff2Store = normalizedCoordinates.isEmpty
      ? null
      : _cff2?.variationStore(normalizedCoordinates);

  GlyphPath _loadOutline(int glyph) {
    final cff = _cff;
    if (cff != null) {
      return applyFontMatrix(
        cff.outline(glyph),
        cff.fontMatrix(glyph),
        unitsPerEm,
      );
    }
    final cff2 = _cff2;
    if (cff2 != null) {
      return applyFontMatrix(
        cff2.outline(glyph, _cff2Store),
        cff2.fontMatrix,
        unitsPerEm,
      );
    }
    final glyf = _glyf;
    if (glyf != null) return glyf.outline(glyph);
    // Bitmap-only fonts (CBDT, sbix emoji) have no outlines.
    return GlyphPath(const []);
  }

  /// The offset of table [tag] in [bytes], or null when absent.
  int? tableOffset(String tag) => _tables[tag]?.$1;

  /// The length in bytes of table [tag], or null when absent.
  int? tableLength(String tag) => _tables[tag]?.$2;

  /// A view of table [tag]'s bytes, or null when absent (or out of the
  /// file's bounds).
  Uint8List? tableBytes(String tag) {
    final t = _tables[tag];
    if (t == null || t.$1 + t.$2 > bytes.length) return null;
    return Uint8List.sublistView(bytes, t.$1, t.$1 + t.$2);
  }

  /// A reader over the font file (for tables read elsewhere).
  FontReader get reader => _r;

  // ---- MATH --------------------------------------------------------------------

  /// The `GSUB` table (script-size and mirrored forms), or null.
  late final GsubTable? gsub = () {
    if (!_has('GSUB')) return null;
    final substitutions = featureVariationSubstitutions(
      _r,
      _table('GSUB'),
      normalizedCoordinates,
      store: _gdefStore,
    );
    // An instance with no feature variations shares the default's table.
    if (_default != null && substitutions.isEmpty) return _default.gsub;
    return GsubTable.parse(_r, _table('GSUB'), substitutions: substitutions);
  }();

  /// The text layout tables (`GSUB`, `GPOS`, `GDEF`) for shaping text, at
  /// this instance.
  late final OtLayout layout = OtLayout(
    _r,
    gsub: _has('GSUB') ? _table('GSUB') : null,
    gpos: _has('GPOS') ? _table('GPOS') : null,
    gdef: _has('GDEF') ? _table('GDEF') : null,
    coords: normalizedCoordinates,
  );

  /// An empty `MATH` table over this font's data (see
  /// `MathTable.empty`).
  MathTable get emptyMath => MathTable.empty(_r);

  /// The `MATH` table, or null for fonts without one. At an instance its
  /// values add their VariationIndex deltas from the `GDEF` item
  /// variation store; it is the default's when `GDEF` has none.
  late final MathTable? math = !_has('MATH')
      ? null
      : _default != null && _gdefStore == null
      ? _default.math
      : MathTable.parse(_r, _table('MATH'), variations: _gdefStore);

  /// The `GDEF` item variation store (`GDEF` 1.3) at this instance; null
  /// at the default.
  late final ItemVariationStore? _gdefStore = () {
    final gdef = _tables['GDEF']?.$1;
    if (gdef == null || normalizedCoordinates.isEmpty) return null;
    if (_r.u16(gdef + 2) < 3) return null;
    final offset = _r.u32(gdef + 14);
    return offset == 0 ? null : _store(gdef + offset);
  }();
}
