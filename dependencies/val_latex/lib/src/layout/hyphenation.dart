part of 'engine.dart';

// Word hyphenation by Liang's algorithm with TeX's American English
// patterns (hyphenation_data.dart), as TeX hyphenates paragraphs: no
// break within the first two letters or the last three (\lefthyphenmin,
// \righthyphenmin).

/// Letters of a pattern → its inter-letter values.
final Map<String, List<int>> _patterns = () {
  final out = <String, List<int>>{};
  for (final p in _enUsPatterns.split(' ')) {
    if (p.isEmpty) continue;
    final letters = StringBuffer();
    final values = <int>[0];
    for (final c in p.split('')) {
      final d = int.tryParse(c);
      if (d != null) {
        values[values.length - 1] = d;
      } else {
        letters.write(c);
        values.add(0);
      }
    }
    out[letters.toString()] = values;
  }
  return out;
}();

final Map<String, List<int>> _exceptions = {
  for (final w in _enUsExceptions.split(' '))
    if (w.isNotEmpty) w.replaceAll('-', ''): _hyphensOf(w),
};

List<int> _hyphensOf(String hyphenated) {
  final out = <int>[];
  var n = 0;
  for (final c in hyphenated.split('')) {
    if (c == '-') {
      out.add(n);
    } else {
      n++;
    }
  }
  return out;
}

final int _longestPattern = _patterns.keys.fold(
  0,
  (m, k) => math.max(m, k.length),
);

/// Where [word] (ASCII letters) may be hyphenated: the number of letters
/// before each break, ascending.
List<int> hyphenationPoints(String word) {
  final lower = word.toLowerCase();
  if (lower.length < 5 || !RegExp(r'^[a-z]+$').hasMatch(lower)) return const [];
  final exception = _exceptions[lower];
  if (exception != null) return exception;
  final dotted = '.$lower.';
  final values = List<int>.filled(dotted.length + 1, 0);
  for (var i = 0; i < dotted.length; i++) {
    final end = math.min(dotted.length, i + _longestPattern);
    for (var j = i + 1; j <= end; j++) {
      final p = _patterns[dotted.substring(i, j)];
      if (p == null) continue;
      for (var k = 0; k < p.length; k++) {
        if (p[k] > values[i + k]) values[i + k] = p[k];
      }
    }
  }
  // values[i + 1] is the value between letters i - 1 and i of the word.
  return [
    for (var i = 2; i <= lower.length - 3; i++)
      if (values[i + 1].isOdd) i,
  ];
}
