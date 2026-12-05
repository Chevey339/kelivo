import 'dart:math' as math;

import 'reader.dart';
import 'variations.dart';

/// When a shaper sets marks' advances to zero (HarfBuzz's
/// zero-width-marks modes): before positioning, after it, or never.
enum MarkWidths {
  /// Before positioning (Myanmar).
  early,

  /// After positioning (the default; Arabic, Hebrew, Thai).
  late,

  /// Never: marks keep the font's advances (Indic, Khmer).
  none,
}

/// One glyph being shaped: its id, the character it came from, which
/// masked features apply to it, and (after positioning) its offsets.
final class ShapeGlyph {
  /// Creates a glyph for character [cluster].
  ShapeGlyph(this.id, this.cluster, [Set<String>? mask, int? char])
    : mask = mask ?? <String>{},
      unicodeMark = char != null && _isUnicodeMark(char),
      firstCluster = cluster,
      lastCluster = cluster;

  /// The first and last characters this glyph stands for: a ligature's
  /// span over its components ([cluster] stays its first component's).
  int firstCluster, lastCluster;

  /// Whether [char] is a nonspacing mark that is not default-ignorable:
  /// what HarfBuzz takes for a mark in a font without GDEF glyph classes.
  static bool _isUnicodeMark(int char) =>
      char != 0x34F &&
      !(char >= 0xFE00 && char <= 0xFE0F) &&
      !(char >= 0xE0100 && char <= 0xE01EF) &&
      _nonspacingMark.hasMatch(String.fromCharCode(char));

  static final _nonspacingMark = RegExp(r'^\p{Mn}$', unicode: true);

  /// Made from a nonspacing mark (see [_isUnicodeMark]): its glyph class
  /// when the font's GDEF has none.
  bool unicodeMark;

  /// Glyph id.
  int id;

  /// Index of the first character this glyph came from.
  int cluster;

  /// Masked features (see [OtLayout.substitute]) enabled for this glyph.
  Set<String> mask;

  /// Horizontal advance, font units (set by [OtLayout.position]).
  int advance = 0;

  /// Placement offsets, font units, y up. An attached mark's [dx] is
  /// from its base's origin; its [dy] is from the baseline, fixed when it
  /// attached (as HarfBuzz keeps it).
  int dx = 0, dy = 0;

  /// The glyph this mark is attached to (its index), or -1.
  int attachedTo = -1;

  /// The glyph this one is cursively joined to and takes its vertical
  /// position from (GPOS cursive attachment), or -1.
  int cursiveParent = -1;

  /// For glyphs made by a ligature: an id shared by the ligature and the
  /// marks between its components, and the component a mark belongs to.
  int ligatureId = 0, component = 0;

  /// Number of components, for ligature glyphs.
  int components = 1;

  /// Made by a ligature substitution / one of several glyphs a multiple
  /// substitution made (Indic final reordering asks).
  bool ligated = false, multiplied = false;

  /// Changed by any substitution.
  bool substituted = false;

  /// A default-ignorable character (variation selector) that lookups
  /// match past, as HarfBuzz does.
  bool ignorable = false;

  /// A zero width joiner / non-joiner, for shapers that follow HarfBuzz in
  /// matching past unsubstituted ones unless a lookup asks for them:
  /// context matching skips both; input matching skips a non-joiner only
  /// when positioning, and a joiner unless its feature handles joiners
  /// itself (see [OtLayout.substitute]; when positioning, `mark` and
  /// `mkmk`).
  bool zwj = false, zwnj = false;

  /// The syllable this glyph belongs to (lookups applied per syllable do
  /// not match across syllables), and a shaper's own category and
  /// position for it.
  int syllable = 0, category = 0, position = 0;

  /// A copy carrying everything but the glyph id.
  ShapeGlyph copyWith(int id) => ShapeGlyph(id, cluster, {...mask})
    ..firstCluster = firstCluster
    ..lastCluster = lastCluster
    ..unicodeMark = unicodeMark
    ..syllable = syllable
    ..category = category
    ..position = position
    ..ligatureId = ligatureId
    ..component = component;

  @override
  String toString() => 'g$id@$cluster';
}

/// The OpenType layout tables (`GSUB`, `GPOS`, `GDEF`): enough of them to
/// shape Arabic, Hebrew, Indic, CJK and Latin text — single, multiple,
/// alternate, ligature and (chained) contextual substitutions; single and
/// pair adjustments, mark attachment and contextual positioning.
///
/// At an instance of a variable font ([coords]), feature variations pick
/// the feature tables, and value records and anchors add their `GDEF`
/// variation deltas, as HarfBuzz applies them.
final class OtLayout {
  /// Reads the tables at the given offsets (null when absent), at the
  /// normalized variation [coords] (empty for the default instance).
  OtLayout(this._r, {int? gsub, int? gpos, int? gdef, this.coords = const []})
    : _gsub = gsub,
      _gpos = gpos,
      _gdef = gdef;

  final FontReader _r;
  final int? _gsub, _gpos, _gdef;

  /// Normalized variation coordinates (empty for the default instance).
  final List<double> coords;

  /// The OpenType language system tag (`'BEN '`, `'TRK '`…) whose
  /// features [lookups] reads where the script has it; null (or one the
  /// script lacks) for the script's default.
  String? language;

  // ---- GDEF ---------------------------------------------------------------

  late final int? _glyphClassDef = _gdef == null || _r.u16(_gdef + 4) == 0
      ? null
      : _gdef + _r.u16(_gdef + 4);
  late final int? _markAttachClassDef = _gdef == null || _r.u16(_gdef + 10) == 0
      ? null
      : _gdef + _r.u16(_gdef + 10);
  late final int? _markGlyphSets =
      _gdef == null || _r.u16(_gdef + 2) < 2 || _r.u16(_gdef + 12) == 0
      ? null
      : _gdef + _r.u16(_gdef + 12);

  final Map<int, int> _classes = {};

  /// GDEF glyph class: 1 base, 2 ligature, 3 mark, 4 component (0 when
  /// unknown).
  int glyphClass(int g) =>
      _classes[g] ??= _glyphClassDef == null ? 0 : _classOf(_glyphClassDef, g);

  /// Whether [g] is a mark.
  bool isMark(int g) => glyphClass(g) == 3;

  /// The glyph class of [g] as lookups see it: GDEF's, or, in a font
  /// without glyph classes, the one HarfBuzz synthesizes (a ligature
  /// substitution's result is a ligature, a nonspacing mark's glyph a
  /// mark, anything else a base).
  int _classOfGlyph(ShapeGlyph g) => _glyphClassDef != null
      ? glyphClass(g.id)
      : g.ligated
      ? 2
      : g.unicodeMark
      ? 3
      : 1;

  bool _isMarkGlyph(ShapeGlyph g) => _classOfGlyph(g) == 3;

  int _markAttachClass(int g) =>
      _markAttachClassDef == null ? 0 : _classOf(_markAttachClassDef, g);

  /// The `GDEF` item variation store (`GDEF` 1.3), when the instance
  /// varies.
  late final ItemVariationStore? _store = () {
    final gdef = _gdef;
    if (gdef == null || coords.isEmpty || _r.u16(gdef + 2) < 3) return null;
    final offset = _r.u32(gdef + 14);
    return offset == 0 ? null : ItemVariationStore(_r, gdef + offset, coords);
  }();

  /// The delta of the Device or VariationIndex table at [at], font
  /// units: VariationIndex tables (delta format 0x8000) give their
  /// `GDEF` delta, rounded; hinting device tables give none (as in
  /// HarfBuzz without a ppem).
  int _deviceDelta(int at) {
    final store = _store;
    if (store == null || _r.u16(at + 4) != 0x8000) return 0;
    return store.delta((_r.u16(at) << 16) | _r.u16(at + 2)).round();
  }

  bool _inMarkSet(int set, int g) {
    final sets = _markGlyphSets;
    if (sets == null || set >= _r.u16(sets + 2)) return false;
    return _coverageIndex(sets + _r.u32(sets + 4 + set * 4), g) >= 0;
  }

  // ---- Common tables --------------------------------------------------------

  /// Index of [g] in the coverage table at [at], or -1.
  int _coverageIndex(int at, int g) {
    final format = _r.u16(at);
    final n = _r.u16(at + 2);
    if (format == 1) {
      var lo = 0, hi = n - 1;
      while (lo <= hi) {
        final mid = (lo + hi) >> 1;
        final v = _r.u16(at + 4 + mid * 2);
        if (v == g) return mid;
        if (v < g) {
          lo = mid + 1;
        } else {
          hi = mid - 1;
        }
      }
      return -1;
    }
    if (format == 2) {
      var lo = 0, hi = n - 1;
      while (lo <= hi) {
        final mid = (lo + hi) >> 1;
        final rec = at + 4 + mid * 6;
        final start = _r.u16(rec), end = _r.u16(rec + 2);
        if (g < start) {
          hi = mid - 1;
        } else if (g > end) {
          lo = mid + 1;
        } else {
          return _r.u16(rec + 4) + g - start;
        }
      }
    }
    return -1;
  }

  /// The class of [g] in the class definition at [at] (0 when absent).
  int _classOf(int at, int g) {
    final format = _r.u16(at);
    if (format == 1) {
      final start = _r.u16(at + 2), n = _r.u16(at + 4);
      if (g < start || g >= start + n) return 0;
      return _r.u16(at + 6 + (g - start) * 2);
    }
    if (format == 2) {
      final n = _r.u16(at + 2);
      var lo = 0, hi = n - 1;
      while (lo <= hi) {
        final mid = (lo + hi) >> 1;
        final rec = at + 4 + mid * 6;
        final start = _r.u16(rec), end = _r.u16(rec + 2);
        if (g < start) {
          hi = mid - 1;
        } else if (g > end) {
          lo = mid + 1;
        } else {
          return _r.u16(rec + 4);
        }
      }
    }
    return 0;
  }

  // ---- Features -------------------------------------------------------------

  late final Map<int, int> _gsubVariations = featureVariationSubstitutions(
    _r,
    _gsub,
    coords,
    store: _store,
  );
  late final Map<int, int> _gposVariations = featureVariationSubstitutions(
    _r,
    _gpos,
    coords,
    store: _store,
  );

  /// The lookups (index, feature tag) of [features] for [scripts] (the
  /// first present wins, then `DFLT`, then the first script), in lookup
  /// order.
  List<(int, String)> lookups(
    bool positioning,
    List<String> scripts,
    Iterable<String> features,
  ) {
    final table = positioning ? _gpos : _gsub;
    if (table == null) return const [];
    final variations = positioning ? _gposVariations : _gsubVariations;
    try {
      final scriptList = table + _r.u16(table + 4);
      final featureList = table + _r.u16(table + 6);
      int? langSys;
      final count = _r.u16(scriptList);
      int? first;
      for (final want in [...scripts, 'DFLT']) {
        for (var i = 0; i < count; i++) {
          final rec = scriptList + 2 + i * 6;
          final script = scriptList + _r.u16(rec + 4);
          first ??= script;
          if (_r.tag(rec) == want) {
            final def = _r.u16(script);
            if (def != 0) langSys = script + def;
            final lang = language;
            if (lang != null) {
              for (var k = 0; k < _r.u16(script + 2); k++) {
                final langRec = script + 4 + k * 6;
                if (_r.tag(langRec) == lang) {
                  langSys = script + _r.u16(langRec + 4);
                  break;
                }
              }
            }
            break;
          }
        }
        if (langSys != null) break;
      }
      if (langSys == null && first != null && _r.u16(first) != 0) {
        langSys = first + _r.u16(first);
      }
      if (langSys == null) return const [];
      final wanted = features.toSet();
      final out = <int, String>{};
      // Indices past the feature / lookup lists (a damaged font) are
      // skipped, as HarfBuzz does.
      final featureCount = _r.u16(featureList);
      final lookupCount = _lookupCount(positioning);
      void addFeature(int index) {
        if (index >= featureCount) return;
        final rec = featureList + 2 + index * 6;
        final tag = _r.tag(rec);
        if (!wanted.contains(tag)) return;
        final feature = variations[index] ?? featureList + _r.u16(rec + 4);
        final n = _r.u16(feature + 2);
        for (var k = 0; k < n; k++) {
          final lookup = _r.u16(feature + 4 + k * 2);
          if (lookup < lookupCount) out.putIfAbsent(lookup, () => tag);
        }
      }

      final required = _r.u16(langSys + 2);
      if (required != 0xFFFF) addFeature(required);
      final n = _r.u16(langSys + 4);
      for (var i = 0; i < n; i++) {
        addFeature(_r.u16(langSys + 6 + i * 2));
      }
      final sorted = out.keys.toList()..sort();
      return [for (final i in sorted) (i, out[i]!)];
    } on Object {
      return const [];
    }
  }

  /// The `GSUB` script HarfBuzz selects for [scripts]: the first of them
  /// the table has, else `DFLT`, `dflt` or `latn`; null when it has none
  /// of these (or no `GSUB`). Shapers fall back to generic shaping for
  /// fonts made for `DFLT` or `latn` only.
  String? gsubScript(List<String> scripts) {
    final table = _gsub;
    if (table == null) return null;
    try {
      final scriptList = table + _r.u16(table + 4);
      final tags = {
        for (var i = 0; i < _r.u16(scriptList); i++)
          _r.tag(scriptList + 2 + i * 6),
      };
      for (final want in [...scripts, 'DFLT', 'dflt', 'latn']) {
        if (tags.contains(want)) return want;
      }
    } on Object {
      // Malformed: no script.
    }
    return null;
  }

  /// The number of lookups in the GSUB / GPOS lookup list.
  int _lookupCount(bool positioning) {
    final table = positioning ? _gpos! : _gsub!;
    return _r.u16(table + _r.u16(table + 8));
  }

  int _lookup(bool positioning, int index) {
    final table = positioning ? _gpos! : _gsub!;
    final list = table + _r.u16(table + 8);
    return list + _r.u16(list + 2 + index * 2);
  }

  // ---- Skipping ---------------------------------------------------------------

  /// Whether lookup flag [flag] (with mark filtering [set]) skips [g].
  bool _ignored(int flag, int set, ShapeGlyph glyph) {
    final g = glyph.id;
    final cls = _classOfGlyph(glyph);
    if (flag & 0x2 != 0 && cls == 1) return true;
    if (flag & 0x4 != 0 && cls == 2) return true;
    if (cls == 3) {
      if (flag & 0x8 != 0) return true;
      if (flag & 0x10 != 0) return !_inMarkSet(set, g);
      final type = flag >> 8;
      if (type != 0 && _markAttachClass(g) != type) return true;
    }
    return false;
  }

  /// Whether lookups stop at syllable boundaries (Indic shaping).
  var _perSyllable = false;

  /// Whether the lookups being applied position glyphs, and whether their
  /// feature lets input matching skip a ZWJ.
  var _positioning = false, _autoZwj = true;

  /// The masked feature being applied, if any: every glyph a lookup
  /// matches as input (not context) must have it, as in HarfBuzz.
  String? _maskTag;

  bool _hasMask(ShapeGlyph g) => _maskTag == null || g.mask.contains(_maskTag);

  /// Whether [g] is a joiner matching may skip ([ShapeGlyph.zwj]):
  /// HarfBuzz skips it unless it is the glyph wanted.
  bool _joinerSkippable(ShapeGlyph g, bool context) =>
      !g.substituted &&
      ((g.zwnj && (_positioning || context)) ||
          (g.zwj && (context || _autoZwj)));

  /// The next glyph after [i] that lookup flag [flag] does not skip, or
  /// [b.length]. A joiner is skipped unless [match] wants it; [context]
  /// says whether this is backtrack or lookahead.
  int _next(
    List<ShapeGlyph> b,
    int i,
    int flag,
    int set, {
    bool Function(int glyph)? match,
    bool context = false,
  }) {
    var j = i + 1;
    while (j < b.length &&
        (b[j].ignorable ||
            _ignored(flag, set, b[j]) ||
            (_joinerSkippable(b[j], context) &&
                !(match?.call(b[j].id) ?? false)))) {
      j++;
    }
    if (_perSyllable && j < b.length && b[j].syllable != b[i].syllable) {
      return b.length;
    }
    return j;
  }

  /// Like [_next], backwards; -1 when there is none.
  int _previous(
    List<ShapeGlyph> b,
    int i,
    int flag,
    int set, {
    bool Function(int glyph)? match,
    bool context = false,
  }) {
    var j = i - 1;
    while (j >= 0 &&
        (b[j].ignorable ||
            _ignored(flag, set, b[j]) ||
            (_joinerSkippable(b[j], context) &&
                !(match?.call(b[j].id) ?? false)))) {
      j--;
    }
    if (_perSyllable && j >= 0 && b[j].syllable != b[i].syllable) return -1;
    return j;
  }

  /// Whether a lookup of [feature] would substitute exactly [glyphs]
  /// (HarfBuzz's would_substitute: no context, the whole sequence).
  bool wouldSubstitute(List<int> glyphs, List<String> scripts, String feature) {
    for (final (index, _) in lookups(false, scripts, [feature])) {
      try {
        final lookup = _lookup(false, index);
        final type = _r.u16(lookup);
        final n = _r.u16(lookup + 4);
        for (var k = 0; k < n; k++) {
          if (_wouldApply(type, lookup + _r.u16(lookup + 6 + k * 2), glyphs)) {
            return true;
          }
        }
      } on Object {
        // Malformed: does not apply.
      }
    }
    return false;
  }

  bool _wouldApply(int type, int at, List<int> g) {
    switch (type) {
      case 1 || 2 || 3:
        return g.length == 1 && _coverageIndex(at + _r.u16(at + 2), g[0]) >= 0;
      case 4:
        final c = _coverageIndex(at + _r.u16(at + 2), g[0]);
        if (c < 0) return false;
        final ligSet = at + _r.u16(at + 6 + c * 2);
        for (var k = 0; k < _r.u16(ligSet); k++) {
          final lig = ligSet + _r.u16(ligSet + 2 + k * 2);
          final comps = _r.u16(lig + 2);
          if (comps != g.length) continue;
          var ok = true;
          for (var m = 1; m < comps && ok; m++) {
            ok = _r.u16(lig + 4 + (m - 1) * 2) == g[m];
          }
          if (ok) return true;
        }
        return false;
      case 5 || 6:
        // Contextual: the input sequence alone (no backtrack/lookahead).
        final format = _r.u16(at);
        if (format == 3) {
          if (type == 5) {
            if (_r.u16(at + 2) != g.length) return false;
            for (var m = 0; m < g.length; m++) {
              if (_coverageIndex(at + _r.u16(at + 6 + m * 2), g[m]) < 0) {
                return false;
              }
            }
            return true;
          }
          var p = at + 2;
          if (_r.u16(p) != 0) return false; // backtrack
          p += 2;
          if (_r.u16(p) != g.length) return false;
          final input = p + 2;
          if (_r.u16(input + g.length * 2) != 0) return false; // lookahead
          for (var m = 0; m < g.length; m++) {
            if (_coverageIndex(at + _r.u16(input + m * 2), g[m]) < 0) {
              return false;
            }
          }
          return true;
        }
        // Formats 1 (glyphs) and 2 (classes): a rule whose input is
        // exactly [g], with no backtrack or lookahead.
        final cov = _coverageIndex(at + _r.u16(at + 2), g[0]);
        if (cov < 0) return false;
        final chain = type == 6;
        final inDef = format == 2 ? at + _r.u16(at + (chain ? 6 : 4)) : 0;
        final setIndex = format == 1 ? cov : _classOf(inDef, g[0]);
        final countAt = at + (format == 1 ? 4 : (chain ? 10 : 6));
        if (setIndex >= _r.u16(countAt)) return false;
        final setOffset = _r.u16(countAt + 2 + setIndex * 2);
        if (setOffset == 0) return false;
        final ruleSet = at + setOffset;
        bool same(int want, int glyph) =>
            format == 1 ? glyph == want : _classOf(inDef, glyph) == want;
        for (var k = 0; k < _r.u16(ruleSet); k++) {
          var p = ruleSet + _r.u16(ruleSet + 2 + k * 2);
          if (chain) {
            if (_r.u16(p) != 0) continue; // backtrack
            p += 2;
          }
          final inCount = _r.u16(p);
          if (inCount != g.length) continue;
          final input = p + (chain ? 2 : 4);
          if (chain && _r.u16(input + (inCount - 1) * 2) != 0) continue;
          var ok = true;
          for (var m = 1; m < inCount && ok; m++) {
            ok = same(_r.u16(input + (m - 1) * 2), g[m]);
          }
          if (ok) return true;
        }
        return false;
      case 7:
        final inner = _r.u16(at + 2);
        if (inner == 7) return false;
        return _wouldApply(inner, at + _r.u32(at + 4), g);
    }
    return false;
  }

  // ---- Substitution ---------------------------------------------------------------

  final Expando<bool> _rvrnApplied = Expando();

  // ---- Work limits ------------------------------------------------------------------
  //
  // As HarfBuzz (HB_BUFFER_MAX_OPS / _LEN, HB_MAX_NESTING_LEVEL), a
  // buffer's lookups get a bounded amount of work, so a malformed or
  // hostile font (lookup cycles, recursive contextual lookups, multiple
  // substitutions that keep growing the buffer) cannot hang shaping.

  /// The work budget of each buffer, set from its length when first shaped
  /// (across all its [substitute] / [position] calls).
  final Expando<_Budget> _budgets = Expando();

  /// The budget of the buffer being shaped.
  _Budget _budget = _Budget(0);

  /// Contextual lookups nested in the one applying.
  var _nesting = 0;

  /// The deepest nesting of contextual lookups (HarfBuzz's
  /// HB_MAX_NESTING_LEVEL).
  static const maxNesting = 64;

  /// Starts the work on [buffer], under its budget.
  void _begin(List<ShapeGlyph> buffer) {
    _budget = _budgets[buffer] ??= _Budget(buffer.length);
    _nesting = 0;
  }

  /// Counts one operation; false once the budget is spent.
  bool _op() => ++_budget.ops <= _budget.maxOps;

  /// Applies the GSUB lookups of [features] (see [lookups]) to [buffer].
  /// A feature in [masked] applies only to glyphs whose mask holds it; one
  /// in [manualJoiners] matches ZWJs ([ShapeGlyph.zwj]) like any glyph
  /// (HarfBuzz's F_MANUAL_ZWJ). With [perSyllable], lookups stop at
  /// syllable boundaries, except those of the features in [global] (the
  /// common features HarfBuzz applies alongside a script's own).
  ///
  /// The first call for a buffer applies the required variation
  /// alternates (`rvrn`) before them, as HarfBuzz does for every script.
  void substitute(
    List<ShapeGlyph> buffer,
    List<String> scripts,
    List<String> features, {
    Set<String> masked = const {},
    bool perSyllable = false,
    Set<String> manualJoiners = const {},
    Set<String> global = const {},
  }) {
    _positioning = false;
    _begin(buffer);
    final first = _rvrnApplied[buffer] == null;
    _rvrnApplied[buffer] = true;
    for (final (index, tag) in [
      if (first) ...lookups(false, scripts, const ['rvrn']),
      ...lookups(false, scripts, features),
    ]) {
      _autoZwj = !manualJoiners.contains(tag);
      _perSyllable = perSyllable && !global.contains(tag);
      try {
        _applyLookup(false, index, buffer, tag: tag, masked: masked);
      } on Object {
        // A malformed lookup is skipped.
      }
    }
  }

  /// Applies the GPOS lookups of [features] to [buffer], after setting
  /// each glyph's [ShapeGlyph.advance] from [advanceOf].
  void position(
    List<ShapeGlyph> buffer,
    List<String> scripts,
    List<String> features,
    int Function(int glyph) advanceOf, {
    bool rtl = false,
    MarkWidths markWidths = MarkWidths.late,
  }) {
    _rtl = rtl;
    // Positioning (kerning, marks) is not limited to a syllable.
    _perSyllable = false;
    _positioning = true;
    _begin(buffer);
    for (final g in buffer) {
      g
        ..advance = markWidths == MarkWidths.early && _isMarkGlyph(g)
            ? 0
            : advanceOf(g.id)
        ..dx = 0
        ..dy = 0
        ..attachedTo = -1
        ..cursiveParent = -1;
    }
    for (final (index, tag) in lookups(true, scripts, features)) {
      // HarfBuzz's F_MANUAL_JOINERS features.
      _autoZwj = tag != 'mark' && tag != 'mkmk';
      try {
        _applyLookup(true, index, buffer, tag: tag, masked: const {});
      } on Object {
        // A malformed lookup is skipped.
      }
    }
    // Cursive chains: each glyph's vertical offset adds its parent's
    // (resolved parents first), so a joined word steps along its anchors.
    final resolved = List<bool>.filled(buffer.length, false);
    void resolve(int i, int depth) {
      if (resolved[i]) return;
      resolved[i] = true;
      final p = buffer[i].cursiveParent;
      if (p < 0 || p >= buffer.length || depth > buffer.length) return;
      resolve(p, depth + 1);
      buffer[i].dy += buffer[p].dy;
    }

    for (var i = 0; i < buffer.length; i++) {
      resolve(i, 0);
    }
    if (markWidths == MarkWidths.late) {
      for (final g in buffer) {
        if (_isMarkGlyph(g)) g.advance = 0;
      }
    }
  }

  var _rtl = false;

  /// Cursive attachment (GPOS 3), as HarfBuzz applies it: the previous
  /// glyph's exit anchor meets this one's entry anchor.
  int? _cursive(int at, List<ShapeGlyph> b, int j, int flag, int set) {
    final cov = at + _r.u16(at + 2);
    final cj = _coverageIndex(cov, b[j].id);
    if (cj < 0) return null;
    final entryOffset = _r.u16(at + 6 + cj * 4);
    if (entryOffset == 0) return null;
    final i = _previous(b, j, flag, set);
    if (i < 0) return null;
    final ci = _coverageIndex(cov, b[i].id);
    if (ci < 0) return null;
    final exitOffset = _r.u16(at + 6 + ci * 4 + 2);
    if (exitOffset == 0) return null;
    final (exitX, exitY) = _anchor(at + exitOffset);
    final (entryX, entryY) = _anchor(at + entryOffset);
    final gi = b[i], gj = b[j];
    if (_rtl) {
      final d = exitX + gi.dx;
      gi
        ..advance -= d
        ..dx -= d;
      gj.advance = entryX + gj.dx;
    } else {
      gi.advance = exitX + gi.dx;
      final d = entryX + gj.dx;
      gj
        ..advance -= d
        ..dx -= d;
    }
    // The child takes its vertical position from the parent: with the
    // RightToLeft flag the earlier glyph hangs from the later one.
    var child = i, parent = j;
    var dy = entryY - exitY;
    if (flag & 0x1 == 0) {
      (child, parent) = (j, i);
      dy = -dy;
    }
    // A child already hanging from another glyph brings that chain along,
    // reversed (HarfBuzz's reverse_cursive_minor_offset).
    _reverseCursive(b, child, parent, 0);
    b[child]
      ..cursiveParent = parent
      ..dy = dy;
    // A parent that hung from its new child lets go.
    if (b[parent].cursiveParent == child) {
      b[parent]
        ..cursiveParent = -1
        ..dy = 0;
    }
    return j + 1;
  }

  void _reverseCursive(List<ShapeGlyph> b, int i, int newParent, int depth) {
    final j = b[i].cursiveParent;
    if (j < 0 || depth > b.length) return;
    b[i].cursiveParent = -1;
    if (j == newParent) return;
    _reverseCursive(b, j, newParent, depth + 1);
    b[j]
      ..dy = -b[i].dy
      ..cursiveParent = i;
  }

  void _applyLookup(
    bool pos,
    int index,
    List<ShapeGlyph> b, {
    String? tag,
    Set<String> masked = const {},
  }) {
    final lookup = _lookup(pos, index);
    final type = _r.u16(lookup);
    final flag = _r.u16(lookup + 2);
    final n = _r.u16(lookup + 4);
    final set = flag & 0x10 != 0 ? _r.u16(lookup + 6 + n * 2) : 0;
    final subtables = [
      for (var k = 0; k < n; k++) lookup + _r.u16(lookup + 6 + k * 2),
    ];
    _maskTag = tag != null && masked.contains(tag) ? tag : null;
    // Reverse chaining substitutions run from the end, one glyph at a
    // time.
    if (!pos &&
        (type == 8 || (type == 7 && n > 0 && _r.u16(subtables[0] + 2) == 8))) {
      for (var i = b.length - 1; i >= 0; i--) {
        if (!_op()) return;
        if (_ignored(flag, set, b[i]) || !_hasMask(b[i])) continue;
        for (final st in subtables) {
          if (_sub(type, st, b, i, flag, set) != null) break;
        }
      }
      return;
    }
    var i = 0;
    while (i < b.length) {
      if (!_op()) return;
      final g = b[i];
      if (_ignored(flag, set, g) || !_hasMask(g)) {
        i++;
        continue;
      }
      var applied = false;
      final length = b.length;
      for (final st in subtables) {
        final r = pos
            ? _pos(type, st, b, i, flag, set)
            : _sub(type, st, b, i, flag, set);
        if (r != null) {
          // Always move on unless a glyph went (a malformed font can mix
          // in a reverse substitution, which stays where it applied).
          i = r > i || b.length < length ? r : i + 1;
          applied = true;
          break;
        }
      }
      if (!applied) i++;
    }
  }

  /// Applies lookup [index] once at position [i] (from a contextual
  /// lookup). Returns whether it applied. As in HarfBuzz, the glyph there
  /// is not tested against the lookup's flags.
  bool _applyAt(bool pos, int index, List<ShapeGlyph> b, int i) {
    if (index >= _lookupCount(pos)) return false;
    final lookup = _lookup(pos, index);
    final type = _r.u16(lookup);
    final flag = _r.u16(lookup + 2);
    final n = _r.u16(lookup + 4);
    final set = flag & 0x10 != 0 ? _r.u16(lookup + 6 + n * 2) : 0;
    if (i >= b.length || !_op()) return false;
    for (var k = 0; k < n; k++) {
      final st = lookup + _r.u16(lookup + 6 + k * 2);
      final r = pos
          ? _pos(type, st, b, i, flag, set)
          : _sub(type, st, b, i, flag, set);
      if (r != null) return true;
    }
    return false;
  }

  /// One GSUB subtable at [i]; the next position, or null if it did not
  /// apply.
  int? _sub(int type, int at, List<ShapeGlyph> b, int i, int flag, int set) {
    final g = b[i];
    switch (type) {
      case 1:
        final c = _coverageIndex(at + _r.u16(at + 2), g.id);
        if (c < 0) return null;
        g
          ..id = _r.u16(at) == 1
              ? (g.id + _r.i16(at + 4)) & 0xFFFF
              : _r.u16(at + 6 + c * 2)
          ..substituted = true;
        return i + 1;
      case 2:
        final c = _coverageIndex(at + _r.u16(at + 2), g.id);
        if (c < 0) return null;
        final seq = at + _r.u16(at + 6 + c * 2);
        final n = _r.u16(seq);
        if (n == 0) {
          // The glyph's characters go to its neighbour (the one before,
          // else after), as HarfBuzz merges a deleted glyph's cluster.
          final to = i > 0 ? i - 1 : i + 1;
          if (to < b.length) {
            b[to]
              ..firstCluster = math.min(b[to].firstCluster, g.firstCluster)
              ..lastCluster = math.max(b[to].lastCluster, g.lastCluster);
          }
          b.removeAt(i);
          return i;
        }
        // The buffer may not outgrow its budget (HarfBuzz's max_len).
        if (b.length + n - 1 > _budget.maxLen) return null;
        g
          ..id = _r.u16(seq + 2)
          ..substituted = true;
        if (n > 1) g.multiplied = true;
        for (var k = 1; k < n; k++) {
          final copy = g.copyWith(_r.u16(seq + 2 + k * 2))
            ..multiplied = true
            ..substituted = true;
          // Each output glyph is numbered as a component, as HarfBuzz does,
          // unless it belongs to a ligature already (USE moves only the
          // first component of a split pre-base vowel).
          if (g.ligatureId == 0) copy.component = k;
          b.insert(i + k, copy);
        }
        return i + n;
      case 3:
        final c = _coverageIndex(at + _r.u16(at + 2), g.id);
        if (c < 0) return null;
        final alt = at + _r.u16(at + 6 + c * 2);
        if (_r.u16(alt) == 0) return null;
        g
          ..id = _r.u16(alt + 2)
          ..substituted = true;
        return i + 1;
      case 4:
        return _ligature(at, b, i, flag, set);
      case 5:
        return _context(false, at, b, i, flag, set);
      case 6:
        return _chainContext(false, at, b, i, flag, set);
      case 7:
        // An extension may not wrap another extension.
        final inner = _r.u16(at + 2);
        if (inner == 7) return null;
        return _sub(inner, at + _r.u32(at + 4), b, i, flag, set);
      case 8:
        return _reverseChain(at, b, i, flag, set);
    }
    return null;
  }

  var _nextLigatureId = 1;

  int? _ligature(int at, List<ShapeGlyph> b, int i, int flag, int set) {
    final c = _coverageIndex(at + _r.u16(at + 2), b[i].id);
    if (c < 0) return null;
    final ligSet = at + _r.u16(at + 6 + c * 2);
    final count = _r.u16(ligSet);
    for (var k = 0; k < count; k++) {
      final lig = ligSet + _r.u16(ligSet + 2 + k * 2);
      final comps = _r.u16(lig + 2);
      final positions = _matchInput(
        b,
        i,
        comps,
        (m, g) => g == _r.u16(lig + 4 + (m - 1) * 2),
        flag,
        set,
      );
      if (positions == null) continue;
      // As HarfBuzz: a base with marks, or marks alone, make no ligature
      // for marks to sit on; a mark ligature keeps its first mark's place.
      final restMarks = positions.skip(1).every((p) => _isMarkGlyph(b[p]));
      final markLigature = restMarks && _isMarkGlyph(b[i]);
      final realLigature = !restMarks || _classOfGlyph(b[i]) != 1;
      for (final p in positions.skip(1)) {
        b[i]
          ..firstCluster = math.min(b[i].firstCluster, b[p].firstCluster)
          ..lastCluster = math.max(b[i].lastCluster, b[p].lastCluster);
      }
      final first = b[i]
        ..id = _r.u16(lig)
        ..ligated = true
        ..multiplied = false
        ..substituted = true;
      if (!markLigature) {
        final id = _nextLigatureId++;
        first
          ..ligatureId = id
          ..components = comps
          ..component = 0;
        // Marks between the components join the ligature, each on the
        // component it followed (1-based; the ligature itself is 0).
        var component = 1;
        for (var p = i + 1; realLigature && p <= positions.last; p++) {
          if (positions.contains(p)) {
            component++;
            continue;
          }
          b[p]
            ..ligatureId = id
            ..component = component;
        }
      }
      for (final p in positions.skip(1).toList().reversed) {
        b.removeAt(p);
      }
      return i + 1;
    }
    return null;
  }

  /// A reverse chaining single substitution (GSUB 8) at [i].
  int? _reverseChain(int at, List<ShapeGlyph> b, int i, int flag, int set) {
    final c = _coverageIndex(at + _r.u16(at + 2), b[i].id);
    if (c < 0) return null;
    final backCount = _r.u16(at + 4);
    final ahead = at + 6 + backCount * 2;
    final aheadCount = _r.u16(ahead);
    final substitutes = ahead + 2 + aheadCount * 2;
    bool cov(int base, int m, int glyph) =>
        _coverageIndex(at + _r.u16(base + m * 2), glyph) >= 0;
    if (!_matchBacktrack(
          b,
          i,
          backCount,
          (m, g) => cov(at + 6, m, g),
          flag,
          set,
        ) ||
        !_matchLookahead(
          b,
          i,
          aheadCount,
          (m, g) => cov(ahead + 2, m, g),
          flag,
          set,
        )) {
      return null;
    }
    b[i]
      ..id = _r.u16(substitutes + 2 + c * 2)
      ..substituted = true;
    return i;
  }

  // ---- Contextual lookups ---------------------------------------------------------

  /// Matches [count] input glyphs from [i] (the first already matched)
  /// with [test] for positions 1…count-1. Returns their positions or null.
  List<int>? _matchInput(
    List<ShapeGlyph> b,
    int i,
    int count,
    bool Function(int k, int glyph) test,
    int flag,
    int set,
  ) {
    final positions = [i];
    var j = i;
    // HarfBuzz's rule for glyphs already in a ligature (marks between its
    // components): all on the first one's ligature component, unless this
    // lookup skips that ligature, or none on another ligature's.
    final firstId = b[i].ligatureId, firstComponent = b[i].component;
    bool ligatureSkipped() {
      for (var k = i - 1; k >= 0 && b[k].ligatureId == firstId; k--) {
        if (b[k].component == 0) return _ignored(flag, set, b[k]);
      }
      return false;
    }

    for (var k = 1; k < count; k++) {
      j = _next(b, j, flag, set, match: (g) => test(k, g));
      if (j >= b.length || !test(k, b[j].id) || !_hasMask(b[j])) return null;
      final id = b[j].ligatureId, component = b[j].component;
      if (firstId != 0 && firstComponent != 0
          ? (id != firstId || component != firstComponent) && !ligatureSkipped()
          : id != 0 && component != 0 && id != firstId) {
        return null;
      }
      positions.add(j);
    }
    return positions;
  }

  bool _matchBacktrack(
    List<ShapeGlyph> b,
    int i,
    int count,
    bool Function(int k, int glyph) test,
    int flag,
    int set,
  ) {
    var j = i;
    for (var k = 0; k < count; k++) {
      j = _previous(b, j, flag, set, match: (g) => test(k, g), context: true);
      if (j < 0 || !test(k, b[j].id)) return false;
    }
    return true;
  }

  bool _matchLookahead(
    List<ShapeGlyph> b,
    int last,
    int count,
    bool Function(int k, int glyph) test,
    int flag,
    int set,
  ) {
    var j = last;
    for (var k = 0; k < count; k++) {
      j = _next(b, j, flag, set, match: (g) => test(k, g), context: true);
      if (j >= b.length || !test(k, b[j].id)) return false;
    }
    return true;
  }

  /// Runs the nested lookups at [records] (count [n]) over the matched
  /// [positions]; returns where matching goes on. As HarfBuzz's
  /// apply_lookup: when a nested lookup adds n glyphs they are taken to
  /// follow the position it ran at, and become matched positions that
  /// later records count; when it removes n, the n positions after it go.
  int _applyRecords(
    bool pos,
    List<ShapeGlyph> b,
    List<int> matched,
    int records,
    int n,
  ) {
    final positions = List.of(matched);
    var end = positions.last + 1;
    for (var k = 0; k < n; k++) {
      final idx = _r.u16(records + k * 4);
      final lookupIndex = _r.u16(records + k * 4 + 2);
      if (idx >= positions.length || positions[idx] >= b.length) continue;
      final before = b.length;
      if (_nesting >= maxNesting) break;
      _nesting++;
      final bool applied;
      try {
        applied = _applyAt(pos, lookupIndex, b, positions[idx]);
      } finally {
        _nesting--;
      }
      if (!applied) continue;
      var delta = b.length - before;
      if (delta == 0) continue;
      end += delta;
      if (end < positions[idx]) {
        delta += positions[idx] - end;
        end = positions[idx];
      }
      var next = idx + 1;
      if (delta > 0) {
        positions.insertAll(next, List.filled(delta, 0));
        next += delta;
        for (var j = idx + 1; j < next; j++) {
          positions[j] = positions[j - 1] + 1;
        }
      } else {
        delta = math.max(delta, next - positions.length);
        positions.removeRange(next, next - delta);
      }
      for (var j = next; j < positions.length; j++) {
        positions[j] += delta;
      }
    }
    return end;
  }

  int? _context(
    bool pos,
    int at,
    List<ShapeGlyph> b,
    int i,
    int flag,
    int set,
  ) {
    final format = _r.u16(at);
    final g = b[i].id;
    if (format == 1 || format == 2) {
      final cov = _coverageIndex(at + _r.u16(at + 2), g);
      if (cov < 0) return null;
      final classDef = format == 2 ? at + _r.u16(at + 4) : 0;
      final setIndex = format == 1 ? cov : _classOf(classDef, g);
      final setCount = _r.u16(at + (format == 1 ? 4 : 6));
      if (setIndex >= setCount) return null;
      final setOffset = _r.u16(at + (format == 1 ? 6 : 8) + setIndex * 2);
      if (setOffset == 0) return null;
      final ruleSet = at + setOffset;
      final rules = _r.u16(ruleSet);
      for (var k = 0; k < rules; k++) {
        final rule = ruleSet + _r.u16(ruleSet + 2 + k * 2);
        final glyphs = _r.u16(rule);
        final records = _r.u16(rule + 2);
        bool test(int m, int glyph) {
          final want = _r.u16(rule + 4 + (m - 1) * 2);
          return format == 1
              ? glyph == want
              : _classOf(classDef, glyph) == want;
        }

        final positions = _matchInput(b, i, glyphs, test, flag, set);
        if (positions == null) continue;
        return _applyRecords(
          pos,
          b,
          positions,
          rule + 4 + (glyphs - 1) * 2,
          records,
        );
      }
      return null;
    }
    if (format == 3) {
      final glyphs = _r.u16(at + 2);
      final records = _r.u16(at + 4);
      bool test(int m, int glyph) =>
          _coverageIndex(at + _r.u16(at + 6 + m * 2), glyph) >= 0;
      if (!test(0, g)) return null;
      final positions = _matchInput(b, i, glyphs, test, flag, set);
      if (positions == null) return null;
      return _applyRecords(pos, b, positions, at + 6 + glyphs * 2, records);
    }
    return null;
  }

  int? _chainContext(
    bool pos,
    int at,
    List<ShapeGlyph> b,
    int i,
    int flag,
    int set,
  ) {
    final format = _r.u16(at);
    final g = b[i].id;
    if (format == 1 || format == 2) {
      final cov = _coverageIndex(at + _r.u16(at + 2), g);
      if (cov < 0) return null;
      final backDef = format == 2 ? at + _r.u16(at + 4) : 0;
      final inDef = format == 2 ? at + _r.u16(at + 6) : 0;
      final aheadDef = format == 2 ? at + _r.u16(at + 8) : 0;
      final setIndex = format == 1 ? cov : _classOf(inDef, g);
      final countAt = at + (format == 1 ? 4 : 10);
      if (setIndex >= _r.u16(countAt)) return null;
      final setOffset = _r.u16(countAt + 2 + setIndex * 2);
      if (setOffset == 0) return null;
      final ruleSet = at + setOffset;
      final rules = _r.u16(ruleSet);
      for (var k = 0; k < rules; k++) {
        var p = ruleSet + _r.u16(ruleSet + 2 + k * 2);
        final backCount = _r.u16(p);
        final back = p + 2;
        p = back + backCount * 2;
        final inCount = _r.u16(p);
        final input = p + 2;
        p = input + (inCount - 1) * 2;
        final aheadCount = _r.u16(p);
        final ahead = p + 2;
        p = ahead + aheadCount * 2;
        final records = _r.u16(p);
        bool match(int def, int base, int m, int glyph) {
          final want = _r.u16(base + m * 2);
          return format == 1 ? glyph == want : _classOf(def, glyph) == want;
        }

        if (!_matchBacktrack(
          b,
          i,
          backCount,
          (m, x) => match(backDef, back, m, x),
          flag,
          set,
        )) {
          continue;
        }
        final positions = _matchInput(
          b,
          i,
          inCount,
          (m, x) => match(inDef, input, m - 1, x),
          flag,
          set,
        );
        if (positions == null) continue;
        if (!_matchLookahead(
          b,
          positions.last,
          aheadCount,
          (m, x) => match(aheadDef, ahead, m, x),
          flag,
          set,
        )) {
          continue;
        }
        return _applyRecords(pos, b, positions, p + 2, records);
      }
      return null;
    }
    if (format == 3) {
      var p = at + 2;
      final backCount = _r.u16(p);
      final back = p + 2;
      p = back + backCount * 2;
      final inCount = _r.u16(p);
      final input = p + 2;
      p = input + inCount * 2;
      final aheadCount = _r.u16(p);
      final ahead = p + 2;
      p = ahead + aheadCount * 2;
      final records = _r.u16(p);
      bool cov(int base, int m, int glyph) =>
          _coverageIndex(at + _r.u16(base + m * 2), glyph) >= 0;
      if (inCount == 0 || !cov(input, 0, g)) return null;
      if (!_matchBacktrack(
        b,
        i,
        backCount,
        (m, x) => cov(back, m, x),
        flag,
        set,
      )) {
        return null;
      }
      final positions = _matchInput(
        b,
        i,
        inCount,
        (m, x) => cov(input, m, x),
        flag,
        set,
      );
      if (positions == null) return null;
      if (!_matchLookahead(
        b,
        positions.last,
        aheadCount,
        (m, x) => cov(ahead, m, x),
        flag,
        set,
      )) {
        return null;
      }
      return _applyRecords(pos, b, positions, p + 2, records);
    }
    return null;
  }

  // ---- Positioning ------------------------------------------------------------------

  /// Reads a value record of [format] at [at]: (dx, dy, advance), and its
  /// size in bytes. Its device tables are at offsets from [parent] (the
  /// subtable, or the PairSet of a PairPos format 1).
  (int, int, int, int) _value(int format, int at, int parent) {
    var p = at;
    int field(int bit) {
      if (format & bit == 0) return 0;
      final v = _r.i16(p);
      p += 2;
      return v;
    }

    int device(int bit) {
      if (format & bit == 0) return 0;
      final offset = _r.u16(p);
      p += 2;
      return offset == 0 || _store == null ? 0 : _deviceDelta(parent + offset);
    }

    var x = field(0x1), y = field(0x2), adv = field(0x4);
    field(0x8); // y advance
    x += device(0x10);
    y += device(0x20);
    adv += device(0x40);
    if (format & 0x80 != 0) p += 2; // y advance device
    return (x, y, adv, p - at);
  }

  static int _valueSize(int format) {
    var n = 0;
    for (var bit = 1; bit <= 0x80; bit <<= 1) {
      if (format & bit != 0) n += 2;
    }
    return n;
  }

  void _adjust(ShapeGlyph g, (int, int, int, int) v) {
    g
      ..dx += v.$1
      ..dy += v.$2
      ..advance += v.$3;
  }

  /// An anchor's point; a format 3 anchor adds its device deltas.
  (int, int) _anchor(int at) {
    var x = _r.i16(at + 2), y = _r.i16(at + 4);
    if (_store != null && _r.u16(at) == 3) {
      final dx = _r.u16(at + 6), dy = _r.u16(at + 8);
      if (dx != 0) x += _deviceDelta(at + dx);
      if (dy != 0) y += _deviceDelta(at + dy);
    }
    return (x, y);
  }

  int? _pos(int type, int at, List<ShapeGlyph> b, int i, int flag, int set) {
    final g = b[i];
    switch (type) {
      case 1:
        final c = _coverageIndex(at + _r.u16(at + 2), g.id);
        if (c < 0) return null;
        final format = _r.u16(at + 4);
        final record = _r.u16(at) == 1
            ? at + 6
            : at + 8 + c * _valueSize(format);
        _adjust(g, _value(format, record, at));
        return i + 1;
      case 2:
        final j = _next(b, i, flag, set);
        if (j >= b.length) return null;
        final c = _coverageIndex(at + _r.u16(at + 2), g.id);
        if (c < 0) return null;
        final f1 = _r.u16(at + 4), f2 = _r.u16(at + 6);
        final s1 = _valueSize(f1), s2 = _valueSize(f2);
        if (_r.u16(at) == 1) {
          final pairSet = at + _r.u16(at + 10 + c * 2);
          final n = _r.u16(pairSet);
          final rec = 2 + s1 + s2;
          var lo = 0, hi = n - 1;
          while (lo <= hi) {
            final mid = (lo + hi) >> 1;
            final p = pairSet + 2 + mid * rec;
            final second = _r.u16(p);
            if (second == b[j].id) {
              _adjust(g, _value(f1, p + 2, pairSet));
              _adjust(b[j], _value(f2, p + 2 + s1, pairSet));
              return f2 == 0 ? j : j + 1;
            }
            if (second < b[j].id) {
              lo = mid + 1;
            } else {
              hi = mid - 1;
            }
          }
          return null;
        }
        final c1 = _classOf(at + _r.u16(at + 8), g.id);
        final c2 = _classOf(at + _r.u16(at + 10), b[j].id);
        final n1 = _r.u16(at + 12), n2 = _r.u16(at + 14);
        if (c1 >= n1 || c2 >= n2) return null;
        final p = at + 16 + (c1 * n2 + c2) * (s1 + s2);
        _adjust(g, _value(f1, p, at));
        _adjust(b[j], _value(f2, p + s1, at));
        return f2 == 0 ? j : j + 1;
      case 3:
        return _cursive(at, b, i, flag, set);
      case 4 || 5 || 6:
        return _markAttach(type, at, b, i, flag, set);
      case 7:
        return _context(true, at, b, i, flag, set);
      case 8:
        return _chainContext(true, at, b, i, flag, set);
      case 9:
        final inner = _r.u16(at + 2);
        if (inner == 9) return null;
        return _pos(inner, at + _r.u32(at + 4), b, i, flag, set);
    }
    return null;
  }

  /// Mark-to-base (4), mark-to-ligature (5) and mark-to-mark (6).
  int? _markAttach(
    int type,
    int at,
    List<ShapeGlyph> b,
    int i,
    int flag,
    int set,
  ) {
    final mark = b[i];
    final mi = _coverageIndex(at + _r.u16(at + 2), mark.id);
    if (mi < 0) return null;
    // The glyph the mark attaches to: the previous non-mark (base,
    // ligature), or the previous mark (mark-to-mark).
    var j = i - 1;
    if (type == 6) {
      while (j >= 0 &&
          (_ignored(flag, set, b[j]) || _joinerSkippable(b[j], false))) {
        j--;
      }
      if (j < 0 || !_isMarkGlyph(b[j])) return null;
      // HarfBuzz's rule: marks of the same base, or of the same ligature
      // component, or where one of the two marks is itself a ligature.
      final id1 = mark.ligatureId, id2 = b[j].ligatureId;
      final c1 = mark.component, c2 = b[j].component;
      final same = id1 == id2
          ? (id1 == 0 || c1 == c2)
          : ((id1 > 0 && c1 == 0) || (id2 > 0 && c2 == 0));
      if (!same) return null;
    } else {
      // Marks and joiners are passed; so is a later part of what one
      // glyph became by multiple substitution, unless the lookup covers
      // it (HarfBuzz's accept for MarkBasePos and MarkLigPos).
      bool later(int k) =>
          b[k].multiplied &&
          b[k].component != 0 &&
          (type == 5 ||
              (k > 0 &&
                  !_isMarkGlyph(b[k - 1]) &&
                  b[k - 1].multiplied &&
                  b[k].ligatureId == b[k - 1].ligatureId &&
                  b[k].component == b[k - 1].component + 1)) &&
          _coverageIndex(at + _r.u16(at + 4), b[k].id) < 0;
      while (j >= 0 &&
          (_isMarkGlyph(b[j]) || _joinerSkippable(b[j], false) || later(j))) {
        j--;
      }
      if (j < 0) return null;
    }
    final base = b[j];
    final bi = _coverageIndex(at + _r.u16(at + 4), base.id);
    if (bi < 0) return null;
    final classCount = _r.u16(at + 6);
    final markArray = at + _r.u16(at + 8);
    final baseArray = at + _r.u16(at + 10);
    final markRecord = markArray + 2 + mi * 4;
    final cls = _r.u16(markRecord);
    if (cls >= classCount) return null;
    final markAnchor = _anchor(markArray + _r.u16(markRecord + 2));
    int anchorOffset;
    int anchorBase;
    if (type == 5) {
      final attach = baseArray + _r.u16(baseArray + 2 + bi * 2);
      final comps = _r.u16(attach);
      if (comps == 0) return null;
      final k =
          mark.ligatureId != 0 &&
              mark.ligatureId == base.ligatureId &&
              mark.component > 0
          ? math.min(comps, mark.component) - 1
          : comps - 1;
      anchorBase = attach;
      anchorOffset = _r.u16(attach + 2 + (k * classCount + cls) * 2);
    } else {
      anchorBase = baseArray;
      anchorOffset = _r.u16(baseArray + 2 + (bi * classCount + cls) * 2);
    }
    if (anchorOffset == 0) return null;
    final baseAnchor = _anchor(anchorBase + anchorOffset);
    // The base's height now, through the cursive chain it hangs from
    // (HarfBuzz's resolve_cross_offset): later moves of the base do not
    // move the mark up or down, only along.
    var height = base.dy;
    for (var k = j, n = 0; b[k].cursiveParent >= 0 && n < b.length; n++) {
      k = b[k].cursiveParent;
      height += b[k].dy;
    }
    mark
      ..attachedTo = j
      ..dx = baseAnchor.$1 - markAnchor.$1
      ..dy = baseAnchor.$2 - markAnchor.$2 + height;
    return i + 1;
  }
}

/// The work allowed on one buffer: its length, 64 times its starting
/// length (at least 16384, as HarfBuzz's max_len), and operations (a
/// lookup visiting a position, a nested lookup applying), 2048 per glyph
/// (at least 2^18): far more than any real font's lookups need, but a
/// bound on what a damaged one can make shaping do.
final class _Budget {
  _Budget(int length)
    : maxOps = math.max(length * 2048, 1 << 18),
      maxLen = math.max(length * 64, 16384);

  final int maxOps, maxLen;
  int ops = 0;
}
