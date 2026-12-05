import 'reader.dart';

/// A design axis of a variable font (`fvar`): weight (`wght`), width
/// (`wdth`), optical size (`opsz`)…, in the font's own user units.
final class FontAxis {
  /// Creates an axis.
  const FontAxis(
    this.tag,
    this.minValue,
    this.defaultValue,
    this.maxValue, {
    this.name,
    this.hidden = false,
  });

  /// Four-character tag.
  final String tag;

  /// Smallest value.
  final double minValue;

  /// Value of the default instance.
  final double defaultValue;

  /// Largest value.
  final double maxValue;

  /// Name for people (from the `name` table), if any.
  final String? name;

  /// Whether the font asks for the axis to be hidden from users.
  final bool hidden;

  @override
  String toString() => 'FontAxis($tag, $minValue…$defaultValue…$maxValue)';
}

/// A named instance of a variable font (`fvar`): "Bold", "Condensed
/// Light"… and its axis values.
final class NamedInstance {
  /// Creates an instance.
  const NamedInstance(this.name, this.coordinates);

  /// Subfamily name (from the `name` table), if any.
  final String? name;

  /// Axis tag → value, for every axis.
  final Map<String, double> coordinates;

  @override
  String toString() => 'NamedInstance($name, $coordinates)';
}

/// `NO_VARIATION_INDEX`: a delta-set index that means no deltas.
const noVariationIndex = 0xFFFFFFFF;

/// The axes of a variable font (`fvar`) and its axis value maps (`avar`),
/// turning axis values into normalized coordinates.
final class FontVariationAxes {
  /// Reads `fvar` at [fvar] and, if present, `avar` at [avar]; [name]
  /// looks up `name` table entries.
  FontVariationAxes(
    this._r,
    int fvar, {
    int? avar,
    String? Function(int id)? name,
  }) {
    final axesAt = fvar + _r.u16(fvar + 4);
    final axisCount = _r.u16(fvar + 8);
    final axisSize = _r.u16(fvar + 10);
    final instanceCount = _r.u16(fvar + 12);
    final instanceSize = _r.u16(fvar + 14);
    axes = [
      for (var i = 0; i < axisCount; i++)
        () {
          final at = axesAt + i * axisSize;
          return FontAxis(
            _r.tag(at),
            _r.fixed(at + 4),
            _r.fixed(at + 8),
            _r.fixed(at + 12),
            hidden: _r.u16(at + 16) & 1 != 0,
            name: name?.call(_r.u16(at + 18)),
          );
        }(),
    ];
    final instancesAt = axesAt + axisCount * axisSize;
    instances = [
      for (var i = 0; i < instanceCount; i++)
        () {
          final at = instancesAt + i * instanceSize;
          return NamedInstance(name?.call(_r.u16(at)), {
            for (var k = 0; k < axisCount; k++)
              axes[k].tag: _r.fixed(at + 4 + k * 4),
          });
        }(),
    ];
    if (avar != null && _r.u16(avar + 6) == axisCount) {
      var at = avar + 8;
      for (var k = 0; k < axisCount; k++) {
        final n = _r.u16(at);
        _segments.add([
          for (var m = 0; m < n; m++)
            (_r.i16(at + 2 + m * 4), _r.i16(at + 4 + m * 4)),
        ]);
        at += 2 + n * 4;
      }
      // avar 2.0: a delta-set index map and an item variation store
      // after the segment maps.
      if (_r.u16(avar) == 2) {
        final map = _r.u32(at), store = _r.u32(at + 4);
        if (map != 0) _axisIndexMap = avar + map;
        if (store != 0) _avarStore = avar + store;
      }
    }
  }

  final FontReader _r;

  /// The axes, in font order.
  late final List<FontAxis> axes;

  /// The named instances.
  late final List<NamedInstance> instances;

  /// `avar` segment maps per axis, in F2DOT14 units (empty without `avar`).
  final List<List<(int, int)>> _segments = [];

  /// `avar` 2.0's delta-set index map and item variation store, if any.
  int? _axisIndexMap, _avarStore;

  /// Normalized coordinates (−1…1, in F2DOT14 steps) for axis [values]
  /// (tag → user value); missing axes take their defaults and values are
  /// clamped to the axis range. OpenType "Coordinate scales and
  /// normalization", with the `avar` maps rounded as HarfBuzz does.
  ///
  /// `avar` 2.0 then adds to every axis its delta from the `avar` item
  /// variation store (through its delta-set index map, else delta set
  /// (0, axis)), all evaluated at the segment-mapped coordinates, rounded
  /// half up to F2DOT14 (as fontTools) and clamped.
  List<double> normalize(Map<String, double> values) {
    final mapped = [
      for (var i = 0; i < axes.length; i++)
        _avar(i, _default(axes[i], values[axes[i].tag])).clamp(-16384, 16384),
    ];
    final at = _avarStore;
    if (at == null) return [for (final v in mapped) v / 16384];
    final store = ItemVariationStore(_r, at, [
      for (final v in mapped) v / 16384,
    ]);
    final map = _axisIndexMap;
    return [
      for (var i = 0; i < mapped.length; i++)
        () {
          final index = map == null ? i : deltaSetIndex(_r, map, i);
          final delta = (store.delta(index) + 0.5).floor();
          return (mapped[i] + delta).clamp(-16384, 16384) / 16384;
        }(),
    ];
  }

  /// The default normalization, in F2DOT14 units.
  static int _default(FontAxis a, double? value) {
    if (value == null) return 0;
    final v = value.clamp(a.minValue, a.maxValue);
    final n = v < a.defaultValue
        ? (a.defaultValue == a.minValue
              ? 0.0
              : -(a.defaultValue - v) / (a.defaultValue - a.minValue))
        : v > a.defaultValue
        ? (a.maxValue == a.defaultValue
              ? 0.0
              : (v - a.defaultValue) / (a.maxValue - a.defaultValue))
        : 0.0;
    return (n * 16384).round();
  }

  /// [value] through axis [i]'s `avar` segment map (`avar` 1.0).
  int _avar(int i, int value) {
    if (i >= _segments.length) return value;
    final map = _segments[i];
    if (map.isEmpty) return value;
    if (map.length == 1 || value <= map.first.$1) {
      return value - map.first.$1 + map.first.$2;
    }
    var k = 1;
    while (k < map.length - 1 && value > map[k].$1) {
      k++;
    }
    final (from1, to1) = map[k];
    if (value >= from1) return value - from1 + to1;
    final (from0, to0) = map[k - 1];
    if (from0 == from1) return to0;
    return (to0 + (to1 - to0) * (value - from0) / (from1 - from0)).round();
  }
}

/// The scalar of one axis of a variation region or tuple ([start], [peak],
/// [end]) at normalized coordinate [coord]: OpenType "Algorithm for
/// interpolation of instance values", with HarfBuzz's handling of
/// malformed regions (the axis is ignored).
double axisScalar(double start, double peak, double end, double coord) {
  if (peak == 0 || coord == peak) return 1;
  if (coord == 0) return 0;
  if (start > peak || peak > end) return 1;
  if (start < 0 && end > 0) return 1;
  if (coord <= start || end <= coord) return 0;
  return coord < peak
      ? (coord - start) / (peak - start)
      : (end - coord) / (end - peak);
}

/// An `ItemVariationStore` (OpenType "Item variation stores"), at one
/// instance's normalized [coords]: the deltas of `HVAR`, `MVAR`, `GDEF`
/// and `COLR`.
final class ItemVariationStore {
  /// Reads the store at [at].
  ItemVariationStore(this._r, this._at, this.coords);

  final FontReader _r;
  final int _at;

  /// Normalized coordinates of the instance.
  final List<double> coords;

  late final int _regions = _at + _r.u32(_at + 2);
  late final int _dataCount = _r.u16(_at + 6);
  final Map<int, double> _scalars = {};

  double _regionScalar(int region) => _scalars[region] ??= () {
    final axisCount = _r.u16(_regions);
    if (region >= _r.u16(_regions + 2)) return 0.0;
    var scalar = 1.0;
    for (var a = 0; a < axisCount; a++) {
      final rec = _regions + 4 + (region * axisCount + a) * 6;
      final coord = a < coords.length ? coords[a] : 0.0;
      scalar *= axisScalar(
        _r.i16(rec) / 16384,
        _r.i16(rec + 2) / 16384,
        _r.i16(rec + 4) / 16384,
        coord,
      );
      if (scalar == 0) break;
    }
    return scalar;
  }();

  /// Number of regions of item variation data [outer] (0 when there is
  /// no such data): the deltas per value of a CFF2 `blend`.
  int regionCount(int outer) {
    if (outer < 0 || outer >= _dataCount) return 0;
    return _r.u16(_at + _r.u32(_at + 8 + outer * 4) + 4);
  }

  final Map<int, List<double>> _dataScalars = {};

  /// The scalars of the regions of item variation data [outer], in its
  /// order: the weights of a CFF2 `blend`'s deltas.
  List<double> regionScalars(int outer) => _dataScalars[outer] ??= () {
    final count = regionCount(outer);
    if (coords.isEmpty) return List<double>.filled(count, 0);
    final data = _at + _r.u32(_at + 8 + outer * 4);
    return [
      for (var k = 0; k < count; k++) _regionScalar(_r.u16(data + 6 + k * 2)),
    ];
  }();

  /// The delta (unrounded, in the field's units) of delta-set index
  /// [index] (outer << 16 | inner); 0 for [noVariationIndex].
  double delta(int index) {
    if (index == noVariationIndex || coords.isEmpty) return 0;
    final outer = index >> 16, inner = index & 0xFFFF;
    if (outer >= _dataCount) return 0;
    final data = _at + _r.u32(_at + 8 + outer * 4);
    final itemCount = _r.u16(data);
    if (inner >= itemCount) return 0;
    final wordCount = _r.u16(data + 2);
    final long = wordCount & 0x8000 != 0;
    final words = wordCount & 0x7FFF;
    final regionCount = _r.u16(data + 4);
    final wordSize = long ? 4 : 2, smallSize = long ? 2 : 1;
    final rowSize = words * wordSize + (regionCount - words) * smallSize;
    var p = data + 6 + regionCount * 2 + inner * rowSize;
    var sum = 0.0;
    for (var k = 0; k < regionCount; k++) {
      final int d;
      if (k < words) {
        d = long ? _r.i32(p) : _r.i16(p);
        p += wordSize;
      } else {
        d = long ? _r.i16(p) : _r.i8(p);
        p += smallSize;
      }
      if (d == 0) continue;
      final s = _regionScalar(_r.u16(data + 6 + k * 2));
      if (s != 0) sum += s * d;
    }
    return sum;
  }
}

/// Entry [i] of the `DeltaSetIndexMap` at [at], as a delta-set index
/// (outer << 16 | inner); entries past the end repeat the last one.
int deltaSetIndex(FontReader r, int at, int i) {
  final format = r.u8(at);
  final entryFormat = r.u8(at + 1);
  final count = format == 0 ? r.u16(at + 2) : r.u32(at + 2);
  if (count == 0) return noVariationIndex;
  final size = ((entryFormat >> 4) & 3) + 1;
  final innerBits = (entryFormat & 0xF) + 1;
  final data = at + (format == 0 ? 4 : 6);
  final entry = r.uN(data + (i < count ? i : count - 1) * size, size);
  return ((entry >> innerBits) << 16) | (entry & ((1 << innerBits) - 1));
}

/// The feature table substitutions (feature index → offset of the
/// alternate feature table) of the first record of the FeatureVariations
/// table of the GSUB or GPOS at [table] whose conditions hold at
/// [coords] (none: every axis at its default); empty without one. Conditions
/// (OpenType 1.9.1): axis ranges (1), values (2, through [store], the
/// GDEF item variation store, holding when above zero), and (3), or (4)
/// and negations (5).
Map<int, int> featureVariationSubstitutions(
  FontReader r,
  int? table,
  List<double> coords, {
  ItemVariationStore? store,
}) {
  try {
    // Conditions can hold at the default instance too (axes at 0).
    if (table == null || r.u16(table + 2) < 1) return const {};
    final offset = r.u32(table + 10);
    if (offset == 0) return const {};
    final variations = table + offset;
    bool holds(int condition, int depth) {
      if (depth > 16) return false;
      switch (r.u16(condition)) {
        case 1:
          final axis = r.u16(condition + 2);
          final v = axis < coords.length ? coords[axis] : 0.0;
          return v >= r.i16(condition + 4) / 16384 &&
              v <= r.i16(condition + 6) / 16384;
        case 2:
          final value =
              r.i16(condition + 2) +
              (store?.delta(r.u32(condition + 4)) ?? 0).roundToDouble();
          return value > 0;
        case 3 || 4:
          final and = r.u16(condition) == 3;
          final n = r.u8(condition + 2);
          for (var k = 0; k < n; k++) {
            final sub = condition + r.u24(condition + 3 + k * 3);
            if (holds(sub, depth + 1) != and) return !and;
          }
          return and;
        case 5:
          return !holds(condition + r.u24(condition + 2), depth + 1);
      }
      return false;
    }

    final count = r.u32(variations + 4);
    for (var i = 0; i < count; i++) {
      final record = variations + 8 + i * 8;
      final set = r.u32(record);
      if (set != 0) {
        final at = variations + set;
        var all = true;
        for (var k = 0; k < r.u16(at) && all; k++) {
          all = holds(at + r.u32(at + 2 + k * 4), 0);
        }
        if (!all) continue;
      }
      final substitutions = r.u32(record + 4);
      if (substitutions == 0) return const {};
      final at = variations + substitutions;
      return {
        for (var k = 0; k < r.u16(at + 4); k++)
          r.u16(at + 6 + k * 6): at + r.u32(at + 8 + k * 6),
      };
    }
  } on Object {
    // Malformed: the default feature tables.
  }
  return const {};
}
