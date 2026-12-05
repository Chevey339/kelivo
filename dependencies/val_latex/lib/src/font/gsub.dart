import 'reader.dart';

/// The parts of an OpenType `GSUB` table math layout needs: single and
/// alternate substitutions of a feature, looked up by tag (`ssty` for
/// script-size glyphs, `rtlm` for right-to-left mirrored forms), whatever
/// the script and language.
final class GsubTable {
  GsubTable._(this._r, this._offset, this._substitutions);

  /// Reads the table at [offset]; [substitutions] are the feature tables
  /// a variable font's instance uses instead (FeatureVariations).
  factory GsubTable.parse(
    FontReader r,
    int offset, {
    Map<int, int> substitutions = const {},
  }) => GsubTable._(r, offset, substitutions);

  final FontReader _r;
  final int _offset;
  final Map<int, int> _substitutions;
  final Map<String, Map<int, List<int>>> _features = {};

  /// Glyph substitutions of feature [tag]: glyph → alternates (one entry
  /// for single substitutions; alternates in order for alternate ones).
  Map<int, List<int>> feature(String tag) => _features[tag] ??= _read(tag);

  Map<int, List<int>> _read(String tag) {
    final out = <int, List<int>>{};
    try {
      final features = _offset + _r.u16(_offset + 6);
      final lookups = _offset + _r.u16(_offset + 8);
      final lookupIndexes = <int>{};
      final count = _r.u16(features);
      for (var i = 0; i < count; i++) {
        final record = features + 2 + i * 6;
        final t = String.fromCharCodes([
          for (var k = 0; k < 4; k++) _r.u8(record + k),
        ]);
        if (t != tag) continue;
        final feature = _substitutions[i] ?? features + _r.u16(record + 4);
        final n = _r.u16(feature + 2);
        for (var k = 0; k < n; k++) {
          lookupIndexes.add(_r.u16(feature + 4 + k * 2));
        }
      }
      for (final index in lookupIndexes) {
        final lookup = lookups + _r.u16(lookups + 2 + index * 2);
        final type = _r.u16(lookup);
        final subtables = _r.u16(lookup + 4);
        for (var k = 0; k < subtables; k++) {
          _subtable(type, lookup + _r.u16(lookup + 6 + k * 2), out);
        }
      }
    } on Object {
      // A malformed table contributes what was read before the problem.
    }
    return out;
  }

  void _subtable(int type, int at, Map<int, List<int>> out) {
    if (type == 7) {
      // Extension: the real type and a 32-bit offset.
      _subtable(_r.u16(at + 2), at + _r.u32(at + 4), out);
      return;
    }
    if (type == 1) {
      final format = _r.u16(at);
      final covered = _coverage(at + _r.u16(at + 2));
      if (format == 1) {
        final delta = _r.i16(at + 4);
        for (final g in covered) {
          out.putIfAbsent(g, () => [(g + delta) & 0xFFFF]);
        }
      } else if (format == 2) {
        for (var i = 0; i < covered.length; i++) {
          out.putIfAbsent(covered[i], () => [_r.u16(at + 6 + i * 2)]);
        }
      }
    } else if (type == 3) {
      final covered = _coverage(at + _r.u16(at + 2));
      for (var i = 0; i < covered.length; i++) {
        final set = at + _r.u16(at + 6 + i * 2);
        final n = _r.u16(set);
        out.putIfAbsent(
          covered[i],
          () => [for (var k = 0; k < n; k++) _r.u16(set + 2 + k * 2)],
        );
      }
    }
  }

  /// Glyphs of a coverage table, in coverage-index order.
  List<int> _coverage(int at) {
    final format = _r.u16(at);
    if (format == 1) {
      final n = _r.u16(at + 2);
      return [for (var i = 0; i < n; i++) _r.u16(at + 4 + i * 2)];
    }
    final out = <int>[];
    final n = _r.u16(at + 2);
    for (var i = 0; i < n; i++) {
      final r = at + 4 + i * 6;
      final start = _r.u16(r), end = _r.u16(r + 2);
      for (var g = start; g <= end; g++) {
        out.add(g);
      }
    }
    return out;
  }
}
