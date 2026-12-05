/// Line breaking opportunities (UAX #14), written from the rules in the
/// Unicode Standard Annex; the Line_Break property comes from
/// `linebreak_data.dart` (generated from the Unicode Character Database).
library;

import 'linebreak_data.dart';

/// A place where a line may (or must) break: before the code unit at
/// [offset].
final class LineBreakOpportunity {
  /// Creates an opportunity.
  const LineBreakOpportunity(this.offset, {this.mandatory = false});

  /// UTF-16 offset of the first character of the next line.
  final int offset;

  /// A hard break (line feed, paragraph separator…).
  final bool mandatory;

  @override
  String toString() => mandatory ? '$offset!' : '$offset';
}

/// The Line_Break class of [cp] (a name such as `AL`, `ID`, `SP`).
String lineBreakClass(int cp) {
  var lo = 0, hi = lineBreakRanges.length ~/ 2 - 1;
  while (lo < hi) {
    final mid = (lo + hi + 1) >> 1;
    if (lineBreakRanges[mid * 2] <= cp) {
      lo = mid;
    } else {
      hi = mid - 1;
    }
  }
  return lineBreakClassNames[lineBreakRanges[lo * 2 + 1]];
}

/// Break opportunities inside [text] (never at 0; the end of the text is
/// always a break and is not listed).
List<LineBreakOpportunity> lineBreaks(String text) {
  // Code points with their offsets and resolved classes (LB1).
  final cps = <int>[];
  final offsets = <int>[];
  for (var i = 0; i < text.length;) {
    final c = text.codeUnitAt(i);
    var cp = c;
    var len = 1;
    if (c >= 0xD800 && c <= 0xDBFF && i + 1 < text.length) {
      final d = text.codeUnitAt(i + 1);
      if (d >= 0xDC00 && d <= 0xDFFF) {
        cp = 0x10000 + ((c - 0xD800) << 10) + (d - 0xDC00);
        len = 2;
      }
    }
    cps.add(cp);
    offsets.add(i);
    i += len;
  }
  final n = cps.length;
  final cls = [
    for (final cp in cps)
      switch (lineBreakClass(cp)) {
        'AI' || 'SG' || 'XX' || 'SA' => 'AL',
        'CJ' => 'NS',
        final c => c,
      },
  ];

  // LB9 / LB10: combining marks and ZWJ take the class of their base.
  // `eff[i]` is the class used when char i is the left side of a pair.
  final eff = List<String>.of(cls);
  for (var i = 0; i < n; i++) {
    if (cls[i] == 'CM' || cls[i] == 'ZWJ') {
      if (i > 0 &&
          !_hard.contains(eff[i - 1]) &&
          eff[i - 1] != 'SP' &&
          eff[i - 1] != 'ZW') {
        eff[i] = eff[i - 1];
      } else {
        eff[i] = 'AL';
      }
    }
  }

  final out = <LineBreakOpportunity>[];
  for (var i = 1; i < n; i++) {
    final a = eff[i - 1];
    final bRaw = cls[i];
    // A combining mark attached to its base never starts a break (LB9).
    final attached =
        (bRaw == 'CM' || bRaw == 'ZWJ') &&
        !_hard.contains(a) &&
        a != 'SP' &&
        a != 'ZW';
    final b = attached ? a : eff[i];
    // Regional indicators just before this position (LB30a).
    var riRun = 0;
    for (var j = i - 1; j >= 0 && eff[j] == 'RI'; j--) {
      riRun++;
    }
    final r = attached ? _Rule.noBreak : _pair(eff, cls, i, a, b, riRun);
    if (r == _Rule.mandatory) {
      out.add(LineBreakOpportunity(offsets[i], mandatory: true));
    } else if (r == _Rule.allowed) {
      out.add(LineBreakOpportunity(offsets[i]));
    }
  }
  return out;
}

enum _Rule { mandatory, allowed, noBreak }

const _hard = {'BK', 'CR', 'LF', 'NL'};

/// The class of the last character before [i] that is not a space
/// (for the `X SP* ×` rules).
String? _beforeSpaces(List<String> eff, int i) {
  var j = i - 1;
  while (j >= 0 && eff[j] == 'SP') {
    j--;
  }
  return j >= 0 ? eff[j] : null;
}

_Rule _pair(
  List<String> eff,
  List<String> cls,
  int i,
  String a,
  String b,
  int riRun,
) {
  const no = _Rule.noBreak, yes = _Rule.allowed;
  // LB4, LB5: hard breaks.
  if (a == 'BK') return _Rule.mandatory;
  if (a == 'CR' && b == 'LF') return no;
  if (a == 'CR' || a == 'LF' || a == 'NL') return _Rule.mandatory;
  // LB6: no break before a hard break.
  if (_hard.contains(b)) return no;
  // LB7: no break before spaces or ZW.
  if (b == 'SP' || b == 'ZW') return no;
  // LB8: break after ZW (and following spaces).
  if (_beforeSpaces(eff, i) == 'ZW') return yes;
  // LB8a: no break after ZWJ.
  if (cls[i - 1] == 'ZWJ') return no;
  // LB11: word joiner.
  if (a == 'WJ' || b == 'WJ') return no;
  // LB12, LB12a: glue.
  if (a == 'GL') return no;
  if (b == 'GL' && a != 'SP' && a != 'BA' && a != 'HY') return no;
  // LB13: closing punctuation and friends.
  if (const {'CL', 'CP', 'EX', 'IS', 'SY'}.contains(b)) return no;
  final prior = _beforeSpaces(eff, i);
  // LB14: after an opening bracket, even across spaces.
  if (prior == 'OP') return no;
  // LB15: quote SP* × OP.
  if (prior == 'QU' && b == 'OP') return no;
  // LB16: (CL | CP) SP* × NS.
  if ((prior == 'CL' || prior == 'CP') && b == 'NS') return no;
  // LB17: B2 SP* × B2.
  if (prior == 'B2' && b == 'B2') return no;
  // LB18: break after spaces.
  if (a == 'SP') return yes;
  // LB19: quotation marks.
  if (a == 'QU' || b == 'QU') return no;
  // LB20: contingent breaks.
  if (a == 'CB' || b == 'CB') return yes;
  // LB21, LB21a, LB21b.
  if (const {'BA', 'HY', 'NS'}.contains(b) || a == 'BB') return no;
  if (i >= 2 && eff[i - 2] == 'HL' && (a == 'HY' || a == 'BA')) return no;
  if (a == 'SY' && b == 'HL') return no;
  // LB22: inseparable.
  if (b == 'IN') return no;
  const letters = {'AL', 'HL'};
  // LB23, LB23a.
  if (letters.contains(a) && b == 'NU' || a == 'NU' && letters.contains(b)) {
    return no;
  }
  const ideo = {'ID', 'EB', 'EM'};
  if (a == 'PR' && ideo.contains(b) || ideo.contains(a) && b == 'PO') {
    return no;
  }
  // LB24.
  if ((a == 'PR' || a == 'PO') && letters.contains(b) ||
      letters.contains(a) && (b == 'PR' || b == 'PO')) {
    return no;
  }
  // LB25: numbers (the pair form of the rule).
  const numeric = {
    ('CL', 'PO'), ('CP', 'PO'), ('CL', 'PR'), ('CP', 'PR'), ('NU', 'PO'), //
    ('NU', 'PR'), ('PO', 'OP'), ('PO', 'NU'), ('PR', 'OP'), ('PR', 'NU'),
    ('HY', 'NU'), ('IS', 'NU'), ('NU', 'NU'), ('SY', 'NU'),
  };
  if (numeric.contains((a, b))) return no;
  // LB26, LB27: Korean syllable blocks.
  if (a == 'JL' && const {'JL', 'JV', 'H2', 'H3'}.contains(b)) return no;
  if ((a == 'JV' || a == 'H2') && (b == 'JV' || b == 'JT')) return no;
  if ((a == 'JT' || a == 'H3') && b == 'JT') return no;
  const jamo = {'JL', 'JV', 'JT', 'H2', 'H3'};
  if (jamo.contains(a) && b == 'PO' || a == 'PR' && jamo.contains(b)) {
    return no;
  }
  // LB28, LB29.
  if (letters.contains(a) && letters.contains(b)) return no;
  if (a == 'IS' && letters.contains(b)) return no;
  // LB30: letters and numbers against brackets (not East Asian ones).
  if ((letters.contains(a) || a == 'NU') && b == 'OP') return no;
  if (a == 'CP' && (letters.contains(b) || b == 'NU')) return no;
  // LB30a: regional indicator pairs.
  if (a == 'RI' && b == 'RI' && riRun.isOdd) return no;
  // LB30b: emoji modifiers.
  if (a == 'EB' && b == 'EM') return no;
  // LB31.
  return yes;
}
