import 'nfc_data.dart';

/// Unicode Normalization Form C (UAX #15) with a map back to the input.
///
/// Returns the normalized string and break points `(normalized offset,
/// input offset)` from which on the two offsets differ by a new amount
/// (the format [SourceText] uses). Strings with no code unit at or above
/// U+0300 are already in NFC and come back unchanged, without work.
(String, List<(int, int)>) toNfc(String input) {
  if (!_mayChange(input)) return (input, const []);
  // Code points with the input offset each came from.
  final cps = <(int, int)>[];
  for (var i = 0; i < input.length;) {
    final c = input.codeUnitAt(i);
    var cp = c;
    var len = 1;
    if (c >= 0xD800 && c <= 0xDBFF && i + 1 < input.length) {
      final d = input.codeUnitAt(i + 1);
      if (d >= 0xDC00 && d <= 0xDFFF) {
        cp = 0x10000 + ((c - 0xD800) << 10) + (d - 0xDC00);
        len = 2;
      }
    }
    _decompose(cp, i, cps);
    i += len;
  }
  _reorder(cps);
  final composed = _compose(cps);

  final out = StringBuffer();
  final breaks = <(int, int)>[];
  var delta = 0;
  for (final (cp, origin) in composed) {
    final at = out.length;
    if (origin - at != delta) {
      delta = origin - at;
      breaks.add((at, origin));
    }
    out.writeCharCode(cp);
  }
  final text = out.toString();
  if (input.length - text.length != delta) {
    breaks.add((text.length, input.length));
  }
  return (text, breaks);
}

bool _mayChange(String s) {
  for (var i = 0; i < s.length; i++) {
    if (s.codeUnitAt(i) >= 0x300) return true;
  }
  return false;
}

final Map<int, int> _ccc = () {
  final m = <int, int>{};
  for (var i = 0; i < nfcCombiningClasses.length; i += 2) {
    m[nfcCombiningClasses[i]] = nfcCombiningClasses[i + 1];
  }
  return m;
}();

final Map<int, (int, int)> _decompositions = () {
  final m = <int, (int, int)>{};
  for (var i = 0; i < nfcDecompositions.length; i += 3) {
    m[nfcDecompositions[i]] = (
      nfcDecompositions[i + 1],
      nfcDecompositions[i + 2],
    );
  }
  return m;
}();

final Map<int, int> _compositions = () {
  final m = <int, int>{};
  for (var i = 0; i < nfcCompositions.length; i += 3) {
    m[_pair(nfcCompositions[i], nfcCompositions[i + 1])] =
        nfcCompositions[i + 2];
  }
  return m;
}();

int _pair(int a, int b) => a * 0x110000 + b;

int _cccOf(int cp) => _ccc[cp] ?? 0;

/// The canonical combining class of [cp] (0 for starters).
int combiningClass(int cp) => _cccOf(cp);

/// The full canonical decomposition of [cp] (itself when it has none).
List<int> canonicalDecomposition(int cp) {
  final out = <(int, int)>[];
  _decompose(cp, 0, out);
  return [for (final (c, _) in out) c];
}

/// One step of the canonical decomposition of [cp]: its first part and
/// its second (0 when it maps to a single character), or null when it has
/// none. Hangul syllables are not included.
(int, int)? canonicalDecompositionStep(int cp) => _decompositions[cp];

/// The primary composite of [a] + [b], or null (composition exclusions
/// have none).
int? canonicalComposition(int a, int b) => _composeOne(a, b);

// Hangul syllables are composed algorithmically.
const _sBase = 0xAC00, _lBase = 0x1100, _vBase = 0x1161, _tBase = 0x11A7;
const _lCount = 19, _vCount = 21, _tCount = 28;
const _nCount = _vCount * _tCount, _sCount = _lCount * _nCount;

void _decompose(int cp, int origin, List<(int, int)> out) {
  final s = cp - _sBase;
  if (s >= 0 && s < _sCount) {
    out
      ..add((_lBase + s ~/ _nCount, origin))
      ..add((_vBase + (s % _nCount) ~/ _tCount, origin));
    final t = s % _tCount;
    if (t != 0) out.add((_tBase + t, origin));
    return;
  }
  final d = _decompositions[cp];
  if (d == null) {
    out.add((cp, origin));
    return;
  }
  _decompose(d.$1, origin, out);
  if (d.$2 != 0) _decompose(d.$2, origin, out);
}

/// Canonical ordering: runs of non-starters sorted stably by class.
void _reorder(List<(int, int)> cps) {
  var i = 0;
  while (i < cps.length) {
    if (_cccOf(cps[i].$1) == 0) {
      i++;
      continue;
    }
    var j = i;
    while (j < cps.length && _cccOf(cps[j].$1) != 0) {
      j++;
    }
    if (j - i > 1) {
      final run = cps.sublist(i, j);
      // List.sort is not guaranteed stable; sort by (class, position).
      final indexed = [for (var k = 0; k < run.length; k++) (run[k], k)];
      indexed.sort((a, b) {
        final c = _cccOf(a.$1.$1).compareTo(_cccOf(b.$1.$1));
        return c != 0 ? c : a.$2.compareTo(b.$2);
      });
      for (var k = 0; k < indexed.length; k++) {
        cps[i + k] = indexed[k].$1;
      }
    }
    i = j;
  }
}

int? _composeOne(int a, int b) {
  // Hangul LV and LVT.
  final l = a - _lBase, v = b - _vBase;
  if (l >= 0 && l < _lCount && v >= 0 && v < _vCount) {
    return _sBase + (l * _vCount + v) * _tCount;
  }
  final s = a - _sBase, t = b - _tBase;
  if (s >= 0 && s < _sCount && s % _tCount == 0 && t > 0 && t < _tCount) {
    return a + t;
  }
  return _compositions[_pair(a, b)];
}

List<(int, int)> _compose(List<(int, int)> cps) {
  final out = <(int, int)>[];
  var starter = -1;
  // Class of the last character after the starter; -1 when none (the next
  // character is adjacent to the starter).
  var last = -1;
  for (final (cp, origin) in cps) {
    final cc = _cccOf(cp);
    if (starter >= 0 && (last == -1 || (last != 0 && last < cc))) {
      final composite = _composeOne(out[starter].$1, cp);
      if (composite != null) {
        final o = out[starter].$2 < origin ? out[starter].$2 : origin;
        out[starter] = (composite, o);
        continue;
      }
    }
    out.add((cp, origin));
    if (cc == 0) {
      starter = out.length - 1;
      last = -1;
    } else {
      last = cc;
    }
  }
  return out;
}
