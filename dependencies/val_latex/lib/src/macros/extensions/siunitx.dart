/// Numbers and units (`\num`, `\unit`, `\qty`, `\ang`, `\duration`,
/// complex numbers, ranges, lists and products), a subset of siunitx v3
/// transcribed from its sources (siunitx-number, -unit, -quantity,
/// -compound, -complex, -sexagesimal and the v2 emulation's units).
///
/// Every function takes [SiOptions]: the `key = value` settings of
/// `\sisetup` and of a command's `[…]`, and the units, prefixes,
/// qualifiers and powers declared with `\DeclareSIUnit` and friends.
library;

import 'dart:math' as math;

/// How `\per` is written.
enum PerMode {
  /// `m\,s^{-1}` (siunitx's default).
  power,

  /// `m/s`.
  symbol,

  /// `\frac{m}{s}`.
  fraction,
}

/// siunitx's settings (`\sisetup{…}`, a command's `[…]`) and declarations
/// (`\DeclareSIUnit`, `\DeclareSIPrefix`, `\DeclareSIQualifier`,
/// `\DeclareSIPower`).
///
/// Options this implementation does not use are accepted and ignored:
/// table layout (`table-*`), fonts and modes (`mode`, `number-mode`,
/// `unit-mode`, `reset-*`, `text-*`, `propagate-math-font`), line breaking
/// (`allow-*-breaks`), `evaluate-expression`/`expression`,
/// `prefix-mode` (prefixes are printed as given), `*-exponents` (each
/// number keeps its own exponent), `*-independent-prefix`,
/// `uncertainty-descriptors`, `input-*` other than `input-decimal-markers`,
/// `extract-mass-in-kilograms`, `forbid-literal-units`,
/// `per-symbol-script-correction`, `digit-group-*` other than the sizes,
/// `final-digit-group-min-size`, `sexagesimal-*`, `fill-duration-*`.
final class SiOptions {
  /// Creates options; the defaults are siunitx's.
  const SiOptions({this.perMode = PerMode.power})
    : _keys = const {},
      _units = const {},
      _unitOptions = const {},
      _prefixes = const {},
      _qualifiers = const {},
      _powers = const {};

  const SiOptions._(
    this.perMode,
    this._keys,
    this._units,
    this._unitOptions,
    this._prefixes,
    this._qualifiers,
    this._powers,
  );

  /// Reads `key = value` pairs (siunitx's names; unknown keys are kept and
  /// have no effect).
  factory SiOptions.parse(String? text) =>
      text == null ? const SiOptions() : const SiOptions().apply(text);

  /// How `\per` is written when no `per-mode` key says otherwise.
  final PerMode perMode;

  final Map<String, String> _keys;
  final Map<String, String> _units;
  final Map<String, String> _unitOptions;
  final Map<String, String> _prefixes;
  final Map<String, String> _qualifiers;

  /// Declared powers: positive for one placed before the unit (`\square`),
  /// stored as `pre:n` / `post:n`.
  final Map<String, String> _powers;

  /// These options with the `key = value` pairs of [text] set.
  SiOptions apply(String? text) {
    if (text == null || text.trim().isEmpty) return this;
    final keys = {..._keys};
    var per = perMode;
    for (final (rawKey, rawValue) in _keyValues(text)) {
      for (final (key, value) in _normalise(rawKey, rawValue ?? 'true')) {
        keys[key] = value;
        if (key == 'per-mode') {
          per = switch (value) {
            'symbol' ||
            'repeated-symbol' ||
            'symbol-or-fraction' => PerMode.symbol,
            'fraction' => PerMode.fraction,
            _ => PerMode.power,
          };
        }
      }
    }
    return SiOptions._(
      per,
      keys,
      _units,
      _unitOptions,
      _prefixes,
      _qualifiers,
      _powers,
    );
  }

  SiOptions _copy({
    Map<String, String>? units,
    Map<String, String>? unitOptions,
    Map<String, String>? prefixes,
    Map<String, String>? qualifiers,
    Map<String, String>? powers,
  }) => SiOptions._(
    perMode,
    _keys,
    units ?? _units,
    unitOptions ?? _unitOptions,
    prefixes ?? _prefixes,
    qualifiers ?? _qualifiers,
    powers ?? _powers,
  );

  /// `\DeclareSIUnit[options]{\name}{definition}`.
  SiOptions declareUnit(String name, String definition, [String? options]) =>
      _copy(
        units: {..._units, name.trim(): definition.trim()},
        unitOptions: {..._unitOptions}
          ..remove(name.trim())
          ..addAll({name.trim(): ?options}),
      );

  /// `\DeclareSIPrefix{\name}{symbol}{power}`.
  SiOptions declarePrefix(String name, String symbol) =>
      _copy(prefixes: {..._prefixes, name.trim(): symbol.trim()});

  /// `\DeclareSIQualifier{\name}{symbol}`.
  SiOptions declareQualifier(String name, String symbol) =>
      _copy(qualifiers: {..._qualifiers, name.trim(): symbol.trim()});

  /// `\DeclareSIPower{\before}{\after}{power}`.
  SiOptions declarePower(String before, String after, String power) => _copy(
    powers: {
      ..._powers,
      before.trim(): 'pre:${power.trim()}',
      after.trim(): 'post:${power.trim()}',
    },
  );

  /// The value of [key], or siunitx's default.
  String operator [](String key) => _keys[key] ?? _defaults[key] ?? '';

  bool _flag(String key) => this[key] == 'true';

  int _int(String key, int fallback) =>
      int.tryParse(this[key].trim()) ?? fallback;

  String get _perMode => _keys['per-mode'] ?? perMode.name;

  /// The options a unit argument that is a single declared unit carries
  /// (`\kWh`, `\degree`), then these.
  SiOptions _forUnit(String unit) {
    final name = unit.trim();
    final own = _unitOptions[name] ?? _builtinUnitOptions[name];
    if (own == null) return this;
    // The unit's options first, so the command's own still win.
    final explicit = _keys;
    final applied = apply(own);
    return SiOptions._(
      perMode,
      {...applied._keys, ...explicit},
      _units,
      _unitOptions,
      _prefixes,
      _qualifiers,
      _powers,
    );
  }
}

const _defaults = {
  // Numbers.
  'bracket-ambiguous-numbers': 'true',
  'bracket-negative-numbers': 'false',
  'drop-exponent': 'false',
  'drop-uncertainty': 'false',
  'drop-zero-decimal': 'false',
  'exponent-base': '10',
  'exponent-mode': 'input',
  'exponent-product': r'\times',
  'exponent-thresholds': '-3:3',
  'fixed-exponent': '0',
  'digit-group-size': '3',
  'group-digits': 'all',
  'group-minimum-digits': '5',
  'group-separator': r'\,',
  'input-decimal-markers': '.,',
  'minimum-decimal-digits': '0',
  'minimum-integer-digits': '0',
  'negative-color': '',
  'output-close-uncertainty': ')',
  'output-decimal-marker': '.',
  'output-exponent-marker': '',
  'output-open-uncertainty': '(',
  'parse-numbers': 'true',
  'print-exponent-implicit-plus': 'false',
  'print-implicit-plus': 'false',
  'print-mantissa-implicit-plus': 'false',
  'print-unity-mantissa': 'true',
  'print-zero-exponent': 'false',
  'print-zero-integer': 'true',
  'retain-explicit-decimal-marker': 'false',
  'retain-explicit-plus': 'false',
  'retain-negative-zero': 'false',
  'retain-zero-uncertainty': 'false',
  'round-direction': 'nearest',
  'round-half': 'up',
  'round-minimum': '0',
  'round-mode': 'none',
  'round-pad': 'true',
  'round-precision': '2',
  'round-zero-positive': 'true',
  'tight-spacing': 'false',
  'uncertainty-mode': 'compact',
  'uncertainty-separator': '',
  'zero-decimal-as-symbol': 'false',
  'zero-symbol': r'\mbox{---}',
  // Colours.
  'color': '',
  'number-color': '',
  'unit-color': '',
  // Quantities.
  'quantity-product': r'\,',
  'separate-uncertainty-units': 'bracket',
  // Units.
  'bracket-unit-denominator': 'true',
  'fraction-command': r'\frac',
  'inter-unit-product': r'\,',
  'parse-units': 'true',
  'per-symbol': '/',
  'power-half-as-sqrt': 'false',
  'qualifier-mode': 'subscript',
  'qualifier-phrase': '',
  'sticky-per': 'false',
  'unit-font-command': r'\mathrm',
  // Lists, ranges, products.
  'list-close-bracket': ')',
  'list-open-bracket': '(',
  'list-units': 'repeat',
  'product-close-bracket': ')',
  'product-mode': 'symbol',
  'product-open-bracket': '(',
  'product-symbol': r'\times',
  'product-units': 'repeat',
  'range-close-bracket': ')',
  'range-open-bracket': '(',
  'range-units': 'repeat',
  // Complex numbers.
  'complex-angle-unit': 'degrees',
  'complex-mode': 'input',
  'complex-root-position': 'after-number',
  'complex-symbol-angle': r'\angle',
  'input-complex-root': 'ij',
  'output-complex-root': r'\mathrm{i}',
  'print-complex-unity': 'false',
  // Angles and durations.
  'angle-mode': 'input',
  'angle-symbol-degree': r'\degree',
  'angle-symbol-minute': r'\arcminute',
  'angle-symbol-over-decimal': 'false',
  'angle-symbol-second': r'\arcsecond',
  'angle-separator': '',
  'fill-angle-degrees': 'false',
  'fill-angle-minutes': 'false',
  'fill-angle-seconds': 'false',
  'duration-unit-hour': r'\hour',
  'duration-unit-minute': r'\minute',
  'duration-unit-second': r'\second',
};

/// Separators siunitx typesets in text (`compound-separator-mode = text`):
/// a value set by the user is put in `\text{…}`; these are the defaults.
const _textDefaults = {
  'list-separator': r'\text{, }',
  'list-final-separator': r'\text{ and }',
  'list-pair-separator': r'\text{ and }',
  'range-phrase': r'\text{ to }',
  'product-phrase': r'\text{ by }',
  'duration-separator': r'\ ',
};

/// Options siunitx gives some of its units (siunitx-quantity, -abbreviation).
const _builtinUnitOptions = {
  r'\arcminute': 'quantity-product = {}',
  r'\arcsecond': 'quantity-product = {}',
  r'\degree': 'quantity-product = {}',
  r'\kWh': 'inter-unit-product = {}',
};

/// `key = value` pairs, split at commas outside braces; a value in one
/// pair of braces loses them. A key alone has a null value.
List<(String, String?)> _keyValues(String text) {
  final out = <(String, String?)>[];
  var depth = 0;
  var start = 0;
  void add(String part) {
    if (part.trim().isEmpty) return;
    var d = 0;
    var eq = -1;
    for (var i = 0; i < part.length; i++) {
      final c = part[i];
      if (c == '{') d++;
      if (c == '}') d--;
      if (c == '=' && d == 0) {
        eq = i;
        break;
      }
    }
    if (eq < 0) {
      out.add((part.trim(), null));
    } else {
      out.add((part.substring(0, eq).trim(), _unbrace(part.substring(eq + 1))));
    }
  }

  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == '{') depth++;
    if (c == '}') depth--;
    if (c == ',' && depth == 0) {
      add(text.substring(start, i));
      start = i + 1;
    }
  }
  add(text.substring(start));
  return out;
}

/// [s] trimmed, without one pair of braces around all of it.
String _unbrace(String s) {
  final t = s.trim();
  if (t.length >= 2 && t.startsWith('{') && t.endsWith('}')) {
    var depth = 0;
    for (var i = 0; i < t.length; i++) {
      if (t[i] == '{') depth++;
      if (t[i] == '}') depth--;
      if (depth == 0 && i < t.length - 1) return t;
    }
    // Keep spaces inside braces: `{ and }`.
    return t.substring(1, t.length - 1);
  }
  return t;
}

/// siunitx's own keys for the v2 names its emulation still accepts.
Iterable<(String, String)> _normalise(String key, String value) {
  bool on() => value.trim() != 'false';
  switch (key) {
    case 'separate-uncertainty':
      return [('uncertainty-mode', on() ? 'separate' : 'compact')];
    case 'number-unit-product' || 'number-unit-separator':
      return [('quantity-product', value)];
    case 'bracket-numbers':
      return [('bracket-ambiguous-numbers', value)];
    case 'retain-unity-mantissa':
      return [('print-unity-mantissa', value)];
    case 'retain-zero-exponent':
      return [('print-zero-exponent', value)];
    case 'add-integer-zero':
      return [('print-zero-integer', value)];
    case 'zero-decimal-to-integer':
      return [('drop-zero-decimal', value)];
    case 'omit-uncertainty':
      return [('drop-uncertainty', value)];
    case 'group-four-digits':
      return [('group-minimum-digits', on() ? '4' : '5')];
    case 'arc-separator':
      return [('angle-separator', value)];
    case 'multi-part-units':
      return [
        ('separate-uncertainty-units', value == 'brackets' ? 'bracket' : value),
      ];
    case 'explicit-sign':
      return [('retain-explicit-plus', value.isEmpty ? 'false' : 'true')];
    case 'scientific-notation':
      return [
        (
          'exponent-mode',
          switch (value) {
            'true' => 'scientific',
            'false' => 'input',
            final v => v,
          },
        ),
      ];
    case 'per-mode' || 'inline-per-mode' || 'display-per-mode':
      return [
        (
          'per-mode',
          switch (value) {
            'reciprocal' => 'power',
            'reciprocal-positive-first' => 'power-positive-first',
            final v => v,
          },
        ),
      ];
    case 'qualifier-mode':
      return switch (value) {
        'brackets' => [('qualifier-mode', 'bracket')],
        'text' => [('qualifier-mode', 'combine')],
        'space' => [('qualifier-mode', 'phrase'), ('qualifier-phrase', r'\ ')],
        _ => [('qualifier-mode', value)],
      };
    case 'list-units' || 'range-units' || 'product-units':
      return [(key, value == 'bracket' ? 'brackets' : value)];
    case 'group-digits':
      return [
        (
          key,
          switch (value) {
            'true' => 'all',
            'false' => 'none',
            final v => v,
          },
        ),
      ];
    case 'complex-root-position':
      return [(key, value == 'before-number' ? 'before-number' : value)];
    default:
      return [(key, value)];
  }
}

// ---------------------------------------------------------------------------
// Joining TeX

/// [a] then [b], with a space when [a] ends with a control word and [b]
/// starts with a letter or digit.
String _cat(String a, String b) {
  if (a.isEmpty || b.isEmpty) return a + b;
  final c = b.codeUnitAt(0);
  final letter =
      (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      (c >= 0x30 && c <= 0x39);
  if (letter && RegExp(r'\\[A-Za-z]+$').hasMatch(a)) return '$a $b';
  return a + b;
}

/// A separator siunitx prints in text: the default, or the user's value
/// in `\text{…}`.
String _textSetting(SiOptions o, String key) {
  final v = o._keys[key];
  if (v == null) return _textDefaults[key]!;
  if (v.isEmpty) return '';
  return '\\text{$v}';
}

/// [o]'s [key] for a symbol `,` printed as an ordinary character.
String _ordComma(String s) => s == ',' ? r'\mathord{,}' : s;

String _colored(String color, String tex) =>
    color.isEmpty ? tex : '\\textcolor{$color}{$tex}';

// ---------------------------------------------------------------------------
// Numbers

/// A parsed number (siunitx's parsed form).
final class _Number {
  String comparator = '';
  String sign = '';

  /// Integer digits; null when the input has no mantissa (`e3`).
  String? integer;

  /// Decimal digits; null without a decimal marker.
  String? decimal;

  /// Uncertainty digits, aligned with the last digit of the value.
  String uncertainty = '';
  String exponentSign = '';
  String? exponent;

  _Number copy() => _Number()
    ..comparator = comparator
    ..sign = sign
    ..integer = integer
    ..decimal = decimal
    ..uncertainty = uncertainty
    ..exponentSign = exponentSign
    ..exponent = exponent;

  bool get isZero =>
      '${integer ?? ''}${decimal ?? ''}'.replaceAll('0', '').isEmpty &&
      integer != null;
}

const _comparators = [
  r'\approx', r'\geq', r'\ge', r'\gg', r'\leq', r'\le', r'\ll', r'\sim', //
  '<', '=', '>',
];

/// Input in siunitx's normal form: ignored characters gone, symbol pairs
/// replaced (`+-` is `\pm`, `<=` is `\leq`).
String _normaliseNumber(String input) => input
    .replaceAll(RegExp(r'\\[,;:! ]|~|\s'), '')
    .replaceAll('−', '-')
    .replaceAll('+-', r'\pm')
    .replaceAll('±', r'\pm')
    .replaceAll('-+', r'\mp')
    .replaceAll('∓', r'\mp')
    .replaceAll('<=', r'\leq')
    .replaceAll('≤', r'\leq')
    .replaceAll('>=', r'\geq')
    .replaceAll('≥', r'\geq')
    .replaceAll('<<', r'\ll')
    .replaceAll('>>', r'\gg')
    .replaceAll('≈', r'\approx');

/// [input] parsed, or null when it is not a number siunitx reads.
_Number? _parseNumber(String input, SiOptions o) {
  var s = _normaliseNumber(input);
  if (s.isEmpty) return null;
  final n = _Number();
  for (final c in _comparators) {
    if (s.startsWith(c) && !(c.startsWith(r'\') && _letterAt(s, c.length))) {
      n.comparator = c;
      s = s.substring(c.length);
      break;
    }
  }
  final markers = o['input-decimal-markers'];
  var i = 0;
  String? signAt() {
    for (final sign in const [r'\pm', r'\mp', '+', '-']) {
      if (s.startsWith(sign, i) &&
          !(sign.startsWith(r'\') && _letterAt(s, i + sign.length))) {
        i += sign.length;
        return sign;
      }
    }
    return null;
  }

  String digits() {
    final start = i;
    while (i < s.length && _isDigit(s.codeUnitAt(i))) {
      i++;
    }
    return s.substring(start, i);
  }

  // A real number: integer, decimal marker, decimals.
  (String, String?)? real() {
    final int = digits();
    String? dec;
    if (i < s.length && markers.contains(s[i]) && s[i] != ' ') {
      i++;
      dec = digits();
    }
    if (int.isEmpty && (dec == null || dec.isEmpty)) return null;
    return (int, dec);
  }

  n.sign = signAt() ?? '';
  final start = i;
  final mantissa = real();
  if (mantissa == null) {
    i = start;
    n.integer = null;
  } else {
    n.integer = mantissa.$1.isEmpty ? '0' : mantissa.$1;
    n.decimal = mantissa.$2;
  }
  // Uncertainty: `(12)`, `(1.2)` or `\pm 0.12`.
  (String, String?)? uncertainty;
  if (n.integer != null && i < s.length && s[i] == '(') {
    i++;
    uncertainty = real();
    if (uncertainty == null || i >= s.length || s[i] != ')') return null;
    i++;
    // Brackets give digits of the last places, unless a marker says more.
    if (uncertainty.$2 == null) {
      final d = n.decimal?.length ?? 0;
      final u = uncertainty.$1;
      uncertainty = u.length > d
          ? (
              u.substring(0, u.length - d),
              d == 0 ? null : u.substring(u.length - d),
            )
          : ('0', d == 0 ? null : u.padLeft(d, '0'));
    }
  } else if (n.integer != null && s.startsWith(r'\pm', i)) {
    i += 3;
    uncertainty = real();
    if (uncertainty == null) return null;
  }
  if (uncertainty != null) {
    final d = n.decimal?.length ?? 0;
    final ud = uncertainty.$2?.length ?? 0;
    var u = uncertainty.$1 + (uncertainty.$2 ?? '');
    if (ud > d) {
      n.decimal = (n.decimal ?? '') + '0' * (ud - d);
    } else if (ud < d) {
      u += '0' * (d - ud);
    }
    u = u.replaceFirst(RegExp('^0+'), '');
    n.uncertainty = u.isEmpty ? '0' : u;
  }
  // Exponent.
  if (i < s.length && 'dDeE'.contains(s[i])) {
    i++;
    final sign = signAt();
    if (sign != null && sign != '+' && sign != '-') return null;
    n.exponentSign = sign ?? '';
    final e = digits();
    if (e.isEmpty) return null;
    n.exponent = e;
  }
  if (i != s.length) return null;
  if (n.integer == null && n.exponent == null) return null;
  if (!o._flag('retain-explicit-plus') && n.sign == '+') n.sign = '';
  if (n.exponentSign == '+' && !o._flag('retain-explicit-plus')) {
    n.exponentSign = '';
  }
  // Integer without leading zeros.
  if (n.integer != null) {
    n.integer = n.integer!.replaceFirst(RegExp('^0+(?=.)'), '');
  }
  if (n.exponent != null) {
    n.exponent = n.exponent!.replaceFirst(RegExp('^0+(?=.)'), '');
  }
  if (n.uncertainty == '0' && !o._flag('retain-zero-uncertainty')) {
    n.uncertainty = '';
  }
  if (n.decimal == '' && !o._flag('retain-explicit-decimal-marker')) {
    n.decimal = null;
  }
  // Negative zero.
  if (n.sign == '-' && n.isZero && !o._flag('retain-negative-zero')) {
    n.sign = '';
  }
  return n;
}

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

bool _letterAt(String s, int i) {
  if (i >= s.length) return false;
  final c = s.codeUnitAt(i);
  return (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
}

// ---- Processing: exponents, rounding, digits ------------------------------

int _exponentOf(_Number n) =>
    n.exponent == null ? 0 : int.parse('${n.exponentSign}${n.exponent}');

void _setExponent(_Number n, int e) {
  n.exponentSign = e < 0 ? '-' : '';
  n.exponent = '${e.abs()}';
}

/// Moves the decimal marker [k] places right (left when negative),
/// padding with zeros.
void _shift(_Number n, int k) {
  var int = n.integer ?? '1';
  var dec = n.decimal ?? '';
  if (k > 0) {
    if (dec.length < k) {
      // Padding digits extend the uncertainty too.
      n.uncertainty = n.uncertainty.isEmpty
          ? ''
          : n.uncertainty + '0' * (k - dec.length);
      dec = dec.padRight(k, '0');
    }
    int += dec.substring(0, k);
    dec = dec.substring(k);
  } else if (k < 0) {
    final m = -k;
    int = int.padLeft(m + 1, '0');
    dec = int.substring(int.length - m) + dec;
    int = int.substring(0, int.length - m);
  }
  n.integer = int.replaceFirst(RegExp('^0+(?=.)'), '');
  n.decimal = dec.isEmpty ? null : dec;
}

void _applyExponentMode(_Number n, SiOptions o) {
  final mode = o['exponent-mode'];
  if (mode == 'input' || n.integer == null || n.isZero) return;
  final e = _exponentOf(n);
  // The scientific exponent: one non-zero digit before the marker.
  final digits = '${n.integer}${n.decimal ?? ''}';
  final first = digits.indexOf(RegExp('[1-9]'));
  final scientific = e + n.integer!.length - first - 1;
  int target;
  switch (mode) {
    case 'fixed':
      target = o._int('fixed-exponent', 0);
    case 'scientific':
      target = scientific;
    case 'engineering':
      target = (scientific / 3).floor() * 3;
    case 'threshold':
      final t = o['exponent-thresholds'].split(':');
      final lo = int.tryParse(t.first.trim()) ?? -3;
      final hi = int.tryParse(t.last.trim()) ?? 3;
      target = scientific > lo && scientific < hi ? 0 : scientific;
    default:
      return;
  }
  _shift(n, e - target);
  _setExponent(n, target);
  if (mode == 'threshold' && target == 0 && n.exponent != null) {
    n.exponent = null;
    n.exponentSign = '';
  }
}

/// Rounds the digit string [d] to its first [keep] digits; the result may
/// gain a digit (`99` → `100`).
String _roundDigits(String d, int keep, SiOptions o, {required bool negative}) {
  if (keep >= d.length) return d;
  if (keep < 0) return '';
  final head = d.substring(0, keep);
  final rest = d.substring(keep);
  bool up;
  switch (o['round-direction']) {
    case 'down':
      up = false;
    case 'up':
      up = rest.contains(RegExp('[1-9]'));
    default:
      final first = rest.codeUnitAt(0) - 0x30;
      if (first > 5) {
        up = true;
      } else if (first < 5) {
        up = false;
      } else if (rest.substring(1).contains(RegExp('[1-9]'))) {
        up = true;
      } else if (o['round-half'] == 'even') {
        up = head.isNotEmpty && (head.codeUnitAt(head.length - 1) - 0x30).isOdd;
      } else {
        up = true;
      }
  }
  if (!up) return head.isEmpty ? '0' : head;
  // Add one at the last place.
  final chars = head.split('');
  var k = chars.length - 1;
  while (k >= 0) {
    if (chars[k] == '9') {
      chars[k] = '0';
      k--;
    } else {
      chars[k] = String.fromCharCode(chars[k].codeUnitAt(0) + 1);
      break;
    }
  }
  return k < 0 ? '1${chars.join()}' : chars.join();
}

/// Rounds [n] to [places] decimal places (negative: tens, hundreds…).
void _roundToPlaces(_Number n, int places, SiOptions o, {bool pad = true}) {
  final int = n.integer!;
  final dec = n.decimal ?? '';
  if (places >= dec.length) {
    if (pad && o._flag('round-pad') && places > dec.length) {
      final extra = places - dec.length;
      n.decimal = dec + '0' * extra;
      if (n.uncertainty.isNotEmpty) n.uncertainty += '0' * extra;
    }
    return;
  }
  final all = int + dec;
  final keep = int.length + places;
  final drop = all.length - keep;
  var rounded = _roundDigits(all, keep, o, negative: n.sign == '-');
  final grew = rounded.length - keep;
  if (places >= 0) {
    final intLen = int.length + grew;
    n.integer = rounded
        .substring(0, intLen)
        .replaceFirst(RegExp('^0+(?=.)'), '');
    final d = rounded.substring(intLen);
    n.decimal = places == 0 ? null : d;
  } else {
    if (rounded.isEmpty) rounded = '0';
    n.integer = (rounded + '0' * (-places)).replaceFirst(
      RegExp('^0+(?=.)'),
      '',
    );
    n.decimal = null;
  }
  if (n.uncertainty.isNotEmpty) {
    final u = n.uncertainty;
    final keepU = u.length - drop;
    var r = keepU <= 0
        ? (keepU == 0 ? _roundDigits(u, 0, o, negative: false) : '0')
        : _roundDigits(u, keepU, o, negative: false);
    if (keepU == 0 && r.isEmpty) r = '0';
    if (places < 0) r += '0' * (-places);
    r = r.replaceFirst(RegExp('^0+(?=.)'), '');
    n.uncertainty = r;
  }
}

void _round(_Number n, SiOptions o) {
  final mode = o['round-mode'];
  if (mode == 'none' || n.integer == null) return;
  final precision = o._int('round-precision', 2);
  final before = n.copy();
  switch (mode) {
    case 'places':
      _roundToPlaces(n, precision, o);
    case 'figures':
      if (n.isZero) {
        _roundToPlaces(n, precision - 1, o);
        break;
      }
      final digits = '${n.integer}${n.decimal ?? ''}';
      final first = digits.indexOf(RegExp('[1-9]'));
      final places = first + precision - n.integer!.length;
      _roundToPlaces(n, places, o);
      // Rounding up may add a figure (9.96 → 10.0).
      final after = '${n.integer}${n.decimal ?? ''}';
      final f = after.indexOf(RegExp('[1-9]'));
      if (f >= 0 &&
          after.length - f > math.max(precision, 1) &&
          (n.decimal?.isNotEmpty ?? false) &&
          places > 0) {
        n.decimal = n.decimal!.substring(0, n.decimal!.length - 1);
        if (n.decimal!.isEmpty) n.decimal = null;
      }
    case 'uncertainty':
      if (n.uncertainty.isEmpty) return;
      final u = n.uncertainty;
      final first = u.indexOf(RegExp('[1-9]'));
      if (first < 0) return;
      // Places of the uncertainty's last kept digit.
      final dec = n.decimal?.length ?? 0;
      final drop = u.length - first - precision;
      _roundToPlaces(n, dec - drop, o);
    default:
      return;
  }
  // round-minimum: a value rounded to zero is shown as `< minimum`.
  if (n.isZero && !before.isZero) {
    final min = _parseNumber(o['round-minimum'], const SiOptions());
    if (min != null && !min.isZero) {
      n
        ..comparator = before.sign == '-' ? '>' : '<'
        ..integer = min.integer
        ..decimal = min.decimal
        ..uncertainty = '';
      return;
    }
  }
  if (n.isZero && n.sign == '-' && o._flag('round-zero-positive')) {
    n.sign = '';
  }
}

_Number _process(_Number input, SiOptions o) {
  final n = input.copy();
  if (o._flag('drop-uncertainty')) n.uncertainty = '';
  if (!n.isZero) _applyExponentMode(n, o);
  _round(n, o);
  if (o._flag('drop-exponent')) {
    n.exponent = null;
    n.exponentSign = '';
  }
  if (o._flag('drop-zero-decimal') &&
      n.decimal != null &&
      n.decimal!.replaceAll('0', '').isEmpty &&
      n.uncertainty.isEmpty) {
    n.decimal = null;
  }
  if (n.integer != null) {
    final minInt = o._int('minimum-integer-digits', 0);
    if (n.integer!.length < minInt) n.integer = n.integer!.padLeft(minInt, '0');
    final minDec = o._int('minimum-decimal-digits', 0);
    if ((n.decimal?.length ?? 0) < minDec) {
      final extra = minDec - (n.decimal?.length ?? 0);
      n.decimal = (n.decimal ?? '').padRight(minDec, '0');
      if (n.uncertainty.isNotEmpty) n.uncertainty += '0' * extra;
    }
  }
  return n;
}

// ---- Output ------------------------------------------------------------------

String _groupInteger(String digits, SiOptions o) {
  final g = o['group-digits'];
  if (!(g == 'all' || g == 'integer')) return digits;
  if (digits.length < o._int('group-minimum-digits', 5)) return digits;
  final size = math.max(1, o._int('digit-group-size', 3));
  final first = math.max(1, o._int('digit-group-first-size', size));
  final other = math.max(1, o._int('digit-group-other-size', size));
  final sep = _ordComma(o['group-separator']);
  final groups = <String>[];
  var end = digits.length;
  var n = first;
  while (end > 0) {
    final start = math.max(0, end - n);
    groups.insert(0, digits.substring(start, end));
    end = start;
    n = other;
  }
  return groups.join(sep);
}

String _groupDecimal(String digits, SiOptions o) {
  final g = o['group-digits'];
  if (!(g == 'all' || g == 'decimal')) return digits;
  if (digits.length < o._int('group-minimum-digits', 5)) return digits;
  final size = math.max(1, o._int('digit-group-size', 3));
  final sep = _ordComma(o['group-separator']);
  final groups = <String>[];
  for (var i = 0; i < digits.length; i += size) {
    groups.add(digits.substring(i, math.min(digits.length, i + size)));
  }
  return groups.join(sep);
}

String _decimalPart(String digits, SiOptions o) {
  final marker = _ordComma(o['output-decimal-marker']);
  if (o._flag('zero-decimal-as-symbol') &&
      digits.isNotEmpty &&
      digits.replaceAll('0', '').isEmpty) {
    return marker + o['zero-symbol'];
  }
  return marker + _groupDecimal(digits, o);
}

/// The uncertainty digits [u] written out against [decimals] places.
String _augment(String u, int decimals, SiOptions o) {
  if (decimals == 0) return _groupInteger(u, o);
  if (u.length > decimals) {
    return _groupInteger(u.substring(0, u.length - decimals), o) +
        _decimalPart(u.substring(u.length - decimals), o);
  }
  return '0${_decimalPart(u.padLeft(decimals, '0'), o)}';
}

String _ord(String s, bool tight) => tight ? '\\mathord{$s}' : s;

/// The parts of a formatted number: before the exponent and the exponent.
(String, String) _formatParts(_Number n, SiOptions o, {bool quantity = false}) {
  final tight = o._flag('tight-spacing');
  final b = StringBuffer();
  if (n.comparator.isNotEmpty) b.write('\\mathord{${n.comparator}}');
  var sign = n.sign;
  if (sign.isEmpty &&
      (o._flag('print-implicit-plus') ||
          o._flag('print-mantissa-implicit-plus'))) {
    sign = '+';
  }
  final bracketNegative = sign == '-' && o._flag('bracket-negative-numbers');
  final hasExponent =
      n.exponent != null &&
      (n.exponent != '0' || o._flag('print-zero-exponent'));
  final unityMantissa =
      n.integer == '1' && n.decimal == null && n.uncertainty.isEmpty;
  final mantissaShown =
      n.integer != null &&
      !(hasExponent && unityMantissa && !o._flag('print-unity-mantissa'));
  final m = StringBuffer();
  if (mantissaShown) {
    final dec = n.decimal;
    if (!(n.integer == '0' && dec != null && !o._flag('print-zero-integer'))) {
      m.write(_groupInteger(n.integer!, o));
    }
    if (dec != null) m.write(_decimalPart(dec, o));
    if (n.uncertainty.isNotEmpty) {
      final places = dec?.length ?? 0;
      final mode = o['uncertainty-mode'];
      if (mode == 'separate') {
        m.write('${_ord(r'\pm', tight)} ${_augment(n.uncertainty, places, o)}');
      } else {
        final full =
            mode == 'full' ||
            (mode == 'compact-marker' &&
                n.uncertainty.length > places &&
                places > 0);
        m
          ..write(o['uncertainty-separator'])
          ..write(o['output-open-uncertainty'])
          ..write(full ? _augment(n.uncertainty, places, o) : n.uncertainty)
          ..write(o['output-close-uncertainty']);
      }
    }
  }
  var body = m.toString();
  if (!bracketNegative && sign.isNotEmpty && mantissaShown) {
    final s = n.comparator.isNotEmpty ? '\\mathord{$sign}' : sign;
    body = _cat(s, body);
  }
  // A separate uncertainty with an exponent is ambiguous without brackets.
  if (!quantity &&
      hasExponent &&
      n.uncertainty.isNotEmpty &&
      o['uncertainty-mode'] == 'separate' &&
      o._flag('bracket-ambiguous-numbers')) {
    body = '($body)';
  }
  final e = StringBuffer();
  if (hasExponent) {
    var expSign = n.exponentSign;
    if (expSign.isEmpty && o._flag('print-exponent-implicit-plus')) {
      expSign = '+';
    }
    final digits = _groupInteger(n.exponent!, o);
    final marker = o['output-exponent-marker'];
    if (marker.isNotEmpty) {
      e.write(marker);
      e.write(expSign.isEmpty ? digits : '\\mathord{$expSign}$digits');
    } else {
      final product = mantissaShown ? _ord(o['exponent-product'], tight) : '';
      e.write(_cat(product, '${o['exponent-base']}^{$expSign$digits}'));
    }
  } else if (!mantissaShown && n.integer == null) {
    // `e0` with the zero exponent not printed.
    e.write('1');
  }
  var mantissa = b.toString() + body;
  if (bracketNegative) {
    return ('$b($body', '$e)');
  }
  if (!mantissaShown && sign.isNotEmpty) mantissa = '$mantissa$sign';
  return (mantissa, e.toString().trimLeft());
}

String _formatNumber(_Number n, SiOptions o, {bool quantity = false}) {
  final (m, e) = _formatParts(n, o, quantity: quantity);
  var out = m.isEmpty ? e : _cat(m, e);
  final color = n.sign == '-' && o['negative-color'].isNotEmpty
      ? o['negative-color']
      : o['number-color'].isNotEmpty
      ? o['number-color']
      : o['color'];
  out = _colored(color, out);
  return out;
}

/// A number: siunitx's `\num`. Digit groups of three with thin spaces
/// (from five digits), exponents as `\times 10^{n}`, uncertainties in
/// brackets after the value (`1.23(4)`), as the options say.
String numToTex(String input, {SiOptions options = const SiOptions()}) {
  if (input.trim().isEmpty) return '';
  if (options['parse-numbers'] == 'false') return input;
  final n = _parseNumber(input, options);
  if (n == null) return input;
  return _formatNumber(_process(n, options), options);
}

// ---------------------------------------------------------------------------
// Units

const _prefixes = {
  r'\quecto': 'q', r'\ronto': 'r', r'\yocto': 'y', r'\zepto': 'z', //
  r'\atto': 'a', r'\femto': 'f', r'\pico': 'p', r'\nano': 'n',
  r'\micro': 'µ', r'\milli': 'm', r'\centi': 'c', r'\deci': 'd',
  r'\deca': 'da', r'\deka': 'da', r'\hecto': 'h', r'\kilo': 'k',
  r'\mega': 'M', r'\giga': 'G', r'\tera': 'T', r'\peta': 'P', r'\exa': 'E',
  r'\zetta': 'Z', r'\yotta': 'Y', r'\ronna': 'R', r'\quetta': 'Q',
  // Binary prefixes.
  r'\kibi': 'Ki', r'\mebi': 'Mi', r'\gibi': 'Gi', r'\tebi': 'Ti',
  r'\pebi': 'Pi', r'\exbi': 'Ei', r'\zebi': 'Zi', r'\yobi': 'Yi',
};

/// siunitx's unit abbreviations (`\kg`, `\kHz`, `\mmol`…), each the
/// units it is declared as in siunitx-abbreviation, and the units
/// declared as other units (`\kilogram`, `\decibel`, `\celsius`).
const _compoundUnits = {
  r'\kilogram': r'\kilo\gram',
  r'\meter': r'\metre',
  r'\liter': r'\litre',
  r'\decibel': r'\deci\bel',
  r'\celsius': r'\degreeCelsius',
  r'\A': r'\ampere',
  r'\pA': r'\pico\ampere',
  r'\nA': r'\nano\ampere',
  r'\uA': r'\micro\ampere',
  r'\mA': r'\milli\ampere',
  r'\kA': r'\kilo\ampere',
  r'\Hz': r'\hertz',
  r'\mHz': r'\milli\hertz',
  r'\kHz': r'\kilo\hertz',
  r'\MHz': r'\mega\hertz',
  r'\GHz': r'\giga\hertz',
  r'\THz': r'\tera\hertz',
  r'\mol': r'\mole',
  r'\fmol': r'\femto\mole',
  r'\pmol': r'\pico\mole',
  r'\nmol': r'\nano\mole',
  r'\umol': r'\micro\mole',
  r'\mmol': r'\milli\mole',
  r'\kmol': r'\kilo\mole',
  r'\V': r'\volt',
  r'\pV': r'\pico\volt',
  r'\nV': r'\nano\volt',
  r'\uV': r'\micro\volt',
  r'\mV': r'\milli\volt',
  r'\kV': r'\kilo\volt',
  r'\hl': r'\hecto\litre',
  r'\l': r'\litre',
  r'\ml': r'\milli\litre',
  r'\ul': r'\micro\litre',
  r'\hL': r'\hecto\liter',
  r'\L': r'\liter',
  r'\mL': r'\milli\liter',
  r'\uL': r'\micro\liter',
  r'\fg': r'\femto\gram',
  r'\pg': r'\pico\gram',
  r'\ng': r'\nano\gram',
  r'\ug': r'\micro\gram',
  r'\mg': r'\milli\gram',
  r'\g': r'\gram',
  r'\kg': r'\kilo\gram',
  r'\W': r'\watt',
  r'\nW': r'\nano\watt',
  r'\uW': r'\micro\watt',
  r'\mW': r'\milli\watt',
  r'\kW': r'\kilo\watt',
  r'\MW': r'\mega\watt',
  r'\GW': r'\giga\watt',
  r'\J': r'\joule',
  r'\uJ': r'\micro\joule',
  r'\mJ': r'\milli\joule',
  r'\kJ': r'\kilo\joule',
  r'\eV': r'\electronvolt',
  r'\meV': r'\milli\electronvolt',
  r'\keV': r'\kilo\electronvolt',
  r'\MeV': r'\mega\electronvolt',
  r'\GeV': r'\giga\electronvolt',
  r'\TeV': r'\tera\electronvolt',
  // Declared with `inter-unit-product =` (see _builtinUnitOptions).
  r'\kWh': r'\kilo\watt\hour',
  r'\pm': r'\pico\metre',
  r'\m': r'\metre',
  r'\nm': r'\nano\metre',
  r'\um': r'\micro\metre',
  r'\mm': r'\milli\metre',
  r'\cm': r'\centi\metre',
  r'\dm': r'\deci\metre',
  r'\km': r'\kilo\metre',
  r'\K': r'\kelvin',
  r'\dB': r'\deci\bel',
  r'\F': r'\farad',
  r'\fF': r'\femto\farad',
  r'\pF': r'\pico\farad',
  r'\nF': r'\nano\farad',
  r'\uF': r'\micro\farad',
  r'\mF': r'\milli\farad',
  r'\H': r'\henry',
  r'\fH': r'\femto\henry',
  r'\pH': r'\pico\henry',
  r'\nH': r'\nano\henry',
  r'\uH': r'\micro\henry',
  r'\mH': r'\milli\henry',
  r'\C': r'\coulomb',
  r'\nC': r'\nano\coulomb',
  r'\uC': r'\micro\coulomb',
  r'\mC': r'\milli\coulomb',
  r'\T': r'\tesla',
  r'\uT': r'\micro\tesla',
  r'\mT': r'\milli\tesla',
  r'\N': r'\newton',
  r'\mN': r'\milli\newton',
  r'\kN': r'\kilo\newton',
  r'\MN': r'\mega\newton',
  r'\Pa': r'\pascal',
  r'\kPa': r'\kilo\pascal',
  r'\MPa': r'\mega\pascal',
  r'\GPa': r'\giga\pascal',
  r'\mohm': r'\milli\ohm',
  r'\kohm': r'\kilo\ohm',
  r'\Mohm': r'\mega\ohm',
  r'\s': r'\second',
  r'\as': r'\atto\second',
  r'\fs': r'\femto\second',
  r'\ps': r'\pico\second',
  r'\ns': r'\nano\second',
  r'\us': r'\micro\second',
  r'\ms': r'\milli\second',
};

/// Units and their symbols (siunitx-unit, siunitx-binary, and the
/// non-SI units siunitx keeps for version 2 documents).
const _units = {
  // Base units.
  r'\metre': 'm', r'\second': 's', r'\gram': 'g', r'\ampere': 'A', //
  r'\kelvin': 'K', r'\mole': 'mol', r'\candela': 'cd',
  // Derived units with names.
  r'\becquerel': 'Bq', r'\degreeCelsius': '°C', r'\coulomb': 'C',
  r'\farad': 'F', r'\gray': 'Gy', r'\hertz': 'Hz', r'\henry': 'H',
  r'\joule': 'J', r'\katal': 'kat', r'\lumen': 'lm', r'\lux': 'lx',
  r'\newton': 'N', r'\ohm': 'Ω', r'\pascal': 'Pa', r'\radian': 'rad',
  r'\siemens': 'S', r'\sievert': 'Sv', r'\steradian': 'sr',
  r'\tesla': 'T', r'\volt': 'V', r'\watt': 'W', r'\weber': 'Wb',
  // Accepted for use with the SI.
  r'\astronomicalunit': 'au', r'\bel': 'B', r'\dalton': 'Da',
  r'\day': 'd', r'\electronvolt': 'eV', r'\hectare': 'ha', r'\hour': 'h',
  r'\litre': 'L', r'\minute': 'min', r'\neper': 'Np', r'\tonne': 't',
  r'\arcminute': '′', r'\arcsecond': '″', r'\degree': '°',
  r'\percent': r'\%',
  // siunitx-binary.
  r'\bit': 'bit', r'\byte': 'B',
  // Non-SI units siunitx still declares (siunitx-emulation).
  r'\atomicmassunit': 'u', r'\bar': 'bar', r'\barn': 'b',
  r'\bohr': r'\text{$a$}_{0}', r'\clight': r'\text{$c$}_{0}',
  r'\electronmass': r'\text{$m$}_{\mathrm{e}}',
  r'\elementarycharge': r'\text{$e$}',
  r'\hartree': r'\text{$E$}_{\mathrm{h}}', r'\knot': 'kn',
  r'\mmHg': 'mmHg', r'\nauticalmile': 'M', r'\planckbar': r'\text{$\hbar$}',
  r'\angstrom': 'Å',
  // Not siunitx's, kept for documents that use them.
  r'\molar': 'M', r'\calorie': 'cal', r'\atm': 'atm',
};

/// Units that follow the number without a space.
const _unspaced = {'°', '′', '″'};

final class _Unit {
  _Unit(this.symbol);

  /// The prefix and symbol, as TeX in the unit font.
  String symbol;
  num power = 1;
  String? qualifier;
  String? highlight;
  bool cancel = false;
}

/// A unit argument's tokens: control sequences, braced groups and single
/// characters (spaces dropped).
List<String> _unitTokens(String s) {
  final out = <String>[];
  var i = 0;
  while (i < s.length) {
    final c = s[i];
    if (c == r'\') {
      var j = i + 1;
      while (j < s.length && _letterAt(s, j)) {
        j++;
      }
      if (j == i + 1 && j < s.length) j++;
      out.add(s.substring(i, j));
      i = j;
    } else if (c == '{') {
      var depth = 0;
      var j = i;
      for (; j < s.length; j++) {
        if (s[j] == '{') depth++;
        if (s[j] == '}') depth--;
        if (depth == 0) break;
      }
      out.add(s.substring(i, math.min(j + 1, s.length)));
      i = j + 1;
    } else {
      if (c.trim().isNotEmpty) out.add(c);
      i++;
    }
  }
  return out;
}

/// The unit macros of [s] replaced by their definitions, when those are
/// themselves unit macros (`\kg` → `\kilo\gram`); null when [s] contains
/// anything else (a literal unit).
List<String>? _expandUnitMacros(String s, SiOptions o, [int depth = 0]) {
  final out = <String>[];
  final tokens = _unitTokens(s);
  for (var k = 0; k < tokens.length; k++) {
    final t = tokens[k];
    if (!t.startsWith(r'\')) return null;
    final user = o._units[t];
    if (user != null) {
      if (depth < 8) {
        final inner = _expandUnitMacros(user, o, depth + 1);
        if (inner != null) {
          out.addAll(inner);
          continue;
        }
      }
      out.add(t);
      continue;
    }
    final compound = _compoundUnits[t];
    if (compound != null) {
      out.addAll(_expandUnitMacros(compound, o, depth + 1)!);
      continue;
    }
    if (_units.containsKey(t) ||
        _prefixes.containsKey(t) ||
        o._prefixes.containsKey(t) ||
        o._qualifiers.containsKey(t) ||
        o._powers.containsKey(t) ||
        const {
          r'\per',
          r'\square',
          r'\cubic',
          r'\squared',
          r'\cubed',
        }.contains(t) ||
        t == r'\cancel') {
      out.add(t);
      continue;
    }
    if (const {r'\tothe', r'\raiseto', r'\of', r'\highlight'}.contains(t)) {
      if (k + 1 >= tokens.length) return null;
      out
        ..add(t)
        ..add(tokens[++k]);
      continue;
    }
    return null;
  }
  return out;
}

String _arg(String group) =>
    group.startsWith('{') && group.endsWith('}') && group.length >= 2
    ? group.substring(1, group.length - 1).trim()
    : group.trim();

/// [p] printed: `2`, `-1`, `0.5`.
String _power(num p) {
  if (p == p.roundToDouble()) return '${p.toInt()}';
  return '$p';
}

/// Units: siunitx unit macros (`\kilo\metre\per\second\squared`) or
/// literal text (`km/s`, `kg.m/s^2`).
String unitToTex(String input, {SiOptions options = const SiOptions()}) =>
    _unitToTex(input, options._forUnit(input), 1);

String _unitToTex(String input, SiOptions o, num powerFactor) {
  final s = input.trim();
  if (s.isEmpty) return '';
  final String out;
  if (o['parse-units'] == 'false') {
    out = s;
  } else {
    final tokens = _expandUnitMacros(s, o);
    out = tokens == null
        ? _literal(s, o)
        : _formatUnits(_parseUnits(tokens, o, powerFactor), o);
  }
  final color = o['unit-color'].isNotEmpty ? o['unit-color'] : o['color'];
  return _colored(color, out);
}

List<_Unit> _parseUnits(List<String> tokens, SiOptions o, num factor) {
  final units = <_Unit>[];
  final font = o['unit-font-command'];
  var prefix = '';
  num? powerBefore;
  var per = false;
  var sticky = false;
  String? highlight;
  var cancel = false;
  String symbol(String raw) {
    final text = prefix + raw;
    // Units given as TeX (`\%`, `\text{$a$}_0`) keep their own font.
    if (raw.startsWith(r'\')) {
      return prefix.isEmpty ? raw : '$font{$prefix}$raw';
    }
    return '$font{$text}';
  }

  void addUnit(String raw) {
    final u = _Unit(symbol(raw))
      ..power = powerBefore ?? 1
      ..highlight = highlight
      ..cancel = cancel;
    if (per || sticky) u.power = -u.power;
    units.add(u);
    prefix = '';
    powerBefore = null;
    per = false;
    highlight = null;
    cancel = false;
  }

  for (var k = 0; k < tokens.length; k++) {
    final t = tokens[k];
    final userPrefix = o._prefixes[t];
    final power = o._powers[t];
    if (userPrefix != null || _prefixes.containsKey(t)) {
      prefix += userPrefix ?? _prefixes[t]!;
    } else if (o._units.containsKey(t)) {
      addUnit(o._units[t]!);
    } else if (_units.containsKey(t)) {
      addUnit(_units[t]!);
    } else if (o._qualifiers.containsKey(t)) {
      if (units.isNotEmpty) units.last.qualifier = o._qualifiers[t];
    } else if (power != null) {
      final n = num.tryParse(power.substring(power.indexOf(':') + 1)) ?? 1;
      if (power.startsWith('pre:')) {
        powerBefore = n;
      } else if (units.isNotEmpty) {
        units.last.power = units.last.power.sign * n;
      }
    } else {
      switch (t) {
        case r'\per':
          if (o._flag('sticky-per')) {
            sticky = true;
          } else {
            per = true;
          }
        case r'\square':
          powerBefore = 2;
        case r'\cubic':
          powerBefore = 3;
        case r'\raiseto':
          powerBefore = num.tryParse(_arg(tokens[++k])) ?? 1;
        case r'\squared' || r'\cubed' || r'\tothe':
          final p = t == r'\squared'
              ? 2
              : t == r'\cubed'
              ? 3
              : num.tryParse(_arg(tokens[++k])) ?? 1;
          if (units.isNotEmpty) {
            final u = units.last;
            u.power = u.power < 0 ? -p : p;
          }
        case r'\of':
          final q = _arg(tokens[++k]);
          if (units.isNotEmpty) units.last.qualifier = q;
        case r'\highlight':
          highlight = _arg(tokens[++k]);
        case r'\cancel':
          cancel = true;
      }
    }
  }
  // A prefix with no unit is printed alone.
  if (prefix.isNotEmpty) units.add(_Unit('$font{$prefix}'));
  if (factor != 1) {
    for (final u in units) {
      u.power *= factor;
    }
  }
  return units;
}

String _oneUnit(_Unit u, SiOptions o, {bool positive = false}) {
  final font = o['unit-font-command'];
  final p = positive ? u.power.abs() : u.power;
  var base = u.symbol;
  var bracket = false;
  final q = u.qualifier;
  if (q != null) {
    switch (o['qualifier-mode']) {
      case 'bracket':
        base = '$base($font{$q})';
      case 'combine':
        base = '$base$font{$q}';
      case 'phrase':
        base = '$base${o['qualifier-phrase']}$font{$q}';
        bracket = p != 1;
      default:
        base = '${base}_{$font{$q}}';
    }
  }
  String out;
  if (p == 1) {
    out = base;
  } else if (p.abs() == 0.5 && o._flag('power-half-as-sqrt')) {
    out = p > 0 ? '\\sqrt{$base}' : '\\sqrt{$base}^{-1}';
  } else {
    out = bracket ? '($base)^{${_power(p)}}' : '$base^{${_power(p)}}';
  }
  if (u.cancel) out = '\\cancel{$out}';
  if (u.highlight != null) out = '\\textcolor{${u.highlight}}{$out}';
  return out;
}

String _formatUnits(List<_Unit> units, SiOptions o) {
  final sep = o['inter-unit-product'];
  String join(Iterable<String> parts) {
    final b = StringBuffer();
    for (final p in parts) {
      if (b.isNotEmpty) b.write(sep);
      // `\mathrm{k}` `\mathrm{W}` with an empty product: one unit, kWh.
      b.write(p);
    }
    var out = b.toString();
    if (sep.isEmpty) {
      final font = RegExp.escape(o['unit-font-command']);
      out = out.replaceAll(RegExp('\\}$font\\{'), '');
    }
    return out;
  }

  final top = units.where((u) => u.power > 0).toList();
  final bottom = units.where((u) => u.power < 0).toList();
  final mode = o._perMode;
  if (bottom.isEmpty) return join(units.map((u) => _oneUnit(u, o)));
  switch (mode) {
    case 'power-positive-first':
      return join([...top, ...bottom].map((u) => _oneUnit(u, o)));
    case 'fraction':
      final num = top.isEmpty ? '1' : join(top.map((u) => _oneUnit(u, o)));
      final den = join(bottom.map((u) => _oneUnit(u, o, positive: true)));
      return '${o['fraction-command']}{$num}{$den}';
    case 'symbol' || 'symbol-or-fraction':
      final num = top.isEmpty ? '1' : join(top.map((u) => _oneUnit(u, o)));
      var den = join(bottom.map((u) => _oneUnit(u, o, positive: true)));
      if (bottom.length > 1 && o._flag('bracket-unit-denominator')) {
        den = '($den)';
      }
      return '$num${o['per-symbol']}$den';
    case 'repeated-symbol':
      final num = top.isEmpty ? '1' : join(top.map((u) => _oneUnit(u, o)));
      return num +
          bottom
              .map((u) => o['per-symbol'] + _oneUnit(u, o, positive: true))
              .join();
    default:
      return join(units.map((u) => _oneUnit(u, o)));
  }
}

/// A literal unit (`km/s`, `kg.m/s^2`): letters in the unit font, `.` and
/// `~` as the product, `^` powers; unit macros print their symbols.
String _literal(String s, SiOptions o) {
  final font = o['unit-font-command'];
  final b = StringBuffer();
  final letters = StringBuffer();
  void flush() {
    if (letters.isEmpty) return;
    b.write('$font{$letters}');
    letters.clear();
  }

  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (RegExp(r'[A-Za-zµΩÅ°]').hasMatch(c)) {
      letters.write(c);
    } else if (c == '^') {
      flush();
      final m = RegExp(
        r'^\^\s*(\{[^}]*\}|[-+−]?\d+)',
      ).firstMatch(s.substring(i));
      if (m != null) {
        final p = m[1]!;
        b.write(p.startsWith('{') ? '^$p' : '^{$p}');
        i += m[0]!.length - 1;
      }
    } else if (c == '.' || c == '~' || c == ' ') {
      flush();
      if (b.isNotEmpty && !b.toString().endsWith(o['inter-unit-product'])) {
        b.write(o['inter-unit-product']);
      }
    } else if (c == r'\') {
      flush();
      // A lone backslash at the end (input cut off) writes nothing.
      final m = RegExp(r'^\\[A-Za-z]+|^\\.').firstMatch(s.substring(i));
      if (m == null) continue;
      final name = m[0]!;
      i += name.length - 1;
      // A unit macro in literal input prints its symbol.
      final expanded = _expandUnitMacros(name, o);
      if (expanded != null && name != r'\per') {
        b.write(_formatUnits(_parseUnits(expanded, o, 1), o));
        continue;
      }
      b.write(name);
      // The command's arguments, as given.
      var j = i + 1;
      while (j < s.length && (s[j] == '{' || s[j] == '[')) {
        final close = s[j] == '{' ? '}' : ']';
        final open = s[j];
        var depth = 0;
        var k = j;
        for (; k < s.length; k++) {
          if (s[k] == open) depth++;
          if (s[k] == close) depth--;
          if (depth == 0) break;
        }
        b.write(s.substring(j, math.min(k + 1, s.length)));
        j = k + 1;
      }
      i = j - 1;
    } else {
      flush();
      b.write(c);
    }
  }
  flush();
  return b.toString();
}

// ---------------------------------------------------------------------------
// Quantities

/// The number and unit of a quantity, joined by `quantity-product`.
String _quantityParts(String n, String unitInput, String u, SiOptions o) {
  if (u.isEmpty) return n;
  if (n.isEmpty) return u;
  final symbol = _units[unitInput.trim()];
  final tight = symbol != null && _unspaced.contains(symbol);
  final product = tight && !o._keys.containsKey('quantity-product')
      ? ''
      : o['quantity-product'];
  return _cat(_cat(n, product), u);
}

/// A number with a unit (`\qty`, `\SI`).
String quantityToTex(
  String number,
  String unit, {
  SiOptions options = const SiOptions(),
}) {
  final o = options._forUnit(unit);
  final u = _unitToTex(unit, o, 1);
  if (number.trim().isEmpty) return u;
  final parsed = o['parse-numbers'] == 'false' ? null : _parseNumber(number, o);
  if (parsed == null) return _quantityParts(number, unit, u, o);
  final n = _process(parsed, o);
  // A separate uncertainty: brackets around the number, or the unit after
  // each part.
  if (n.uncertainty.isNotEmpty && o['uncertainty-mode'] == 'separate') {
    switch (o['separate-uncertainty-units']) {
      case 'repeat':
        final value = n.copy()..uncertainty = '';
        final (m, e) = _formatParts(value, o, quantity: true);
        final places = n.decimal?.length ?? 0;
        final un = _augment(n.uncertainty, places, o);
        return '${_quantityParts(_cat(m, e), unit, u, o)}\\pm '
            '${_quantityParts(_cat(un, e), unit, u, o)}';
      case 'single':
        return _quantityParts(_formatNumber(n, o, quantity: true), unit, u, o);
      default:
        final (m, e) = _formatParts(n, o, quantity: true);
        return _quantityParts(_cat('($m)', e), unit, u, o);
    }
  }
  return _quantityParts(_formatNumber(n, o, quantity: true), unit, u, o);
}

// ---------------------------------------------------------------------------
// Angles and durations

String _symbolFor(String setting) {
  final unit = _units[setting.trim()];
  if (unit != null) return '\\text{$unit}';
  return setting;
}

/// `\ang{12;30;15}` → `12°30′15″`; `\ang{12.5}` → `12.5°`.
String angleToTex(String input, {SiOptions options = const SiOptions()}) {
  final o = options;
  var parts = input.split(';').map((p) => p.trim()).toList();
  if (parts.length > 3) parts = parts.sublist(0, 3);
  final mode = o['angle-mode'];
  if (mode == 'decimal' && parts.length > 1) {
    final d = double.tryParse(parts[0].isEmpty ? '0' : parts[0]) ?? 0;
    final m = parts.length > 1 ? double.tryParse(parts[1]) ?? 0 : 0;
    final s = parts.length > 2 ? double.tryParse(parts[2]) ?? 0 : 0;
    final sign = parts[0].startsWith('-') ? -1 : 1;
    parts = [_double(d + sign * (m / 60 + s / 3600))];
  } else if (mode == 'arc' && parts.length == 1 && parts[0].isNotEmpty) {
    final v = double.tryParse(parts[0].replaceAll(',', '.'));
    if (v != null) {
      final a = v.abs();
      var d = a.floor();
      var m = ((a - d) * 60).floor();
      var s = (a - d - m / 60) * 3600;
      s = double.parse(s.toStringAsFixed(6));
      if (s >= 60) {
        s -= 60;
        m++;
      }
      if (m >= 60) {
        m -= 60;
        d++;
      }
      parts = [
        '${v < 0 ? '-' : ''}$d',
        if (m != 0 || s != 0) '$m' else '',
        if (s != 0) _double(s) else '',
      ];
    }
  }
  final symbols = [
    _symbolFor(o['angle-symbol-degree']),
    _symbolFor(o['angle-symbol-minute']),
    _symbolFor(o['angle-symbol-second']),
  ];
  final fill = [
    o._flag('fill-angle-degrees'),
    o._flag('fill-angle-minutes'),
    o._flag('fill-angle-seconds'),
  ];
  final last = parts.lastIndexWhere((p) => p.isNotEmpty);
  final out = <String>[];
  for (var i = 0; i < parts.length; i++) {
    var p = parts[i];
    if (p.isEmpty) {
      final later = i < last;
      final earlier = parts.sublist(0, i).any((q) => q.isNotEmpty);
      if (!(fill[i] && (later || earlier))) continue;
      p = '0';
    }
    out.add(_withSymbolOverDecimal(p, symbols[i], o));
  }
  final sep = o['angle-separator'];
  return out.join(sep);
}

/// A number and its angle symbol; the symbol over the decimal marker with
/// `angle-symbol-over-decimal`.
String _withSymbolOverDecimal(String number, String symbol, SiOptions o) {
  final formatted = numToTex(number, options: o);
  if (!o._flag('angle-symbol-over-decimal')) return '$formatted$symbol';
  final marker = _ordComma(o['output-decimal-marker']);
  final k = formatted.indexOf(marker);
  if (k < 0) return '$formatted$symbol';
  return '${formatted.substring(0, k)}\\mathrlap{$marker}$symbol'
      '${formatted.substring(k + marker.length)}';
}

String _double(double v) {
  var s = v.toStringAsPrecision(12);
  if (s.contains('.') && !s.contains('e')) {
    s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

/// `\duration{1;2;3}` → `1 h 2 min 3 s`.
String durationToTex(String input, {SiOptions options = const SiOptions()}) {
  final o = options;
  final parts = input.split(';').map((p) => p.trim()).toList();
  final units = [
    o['duration-unit-hour'],
    o['duration-unit-minute'],
    o['duration-unit-second'],
  ];
  final out = <String>[];
  for (var i = 0; i < parts.length && i < 3; i++) {
    if (parts[i].isEmpty) continue;
    out.add(quantityToTex(parts[i], units[i], options: o));
  }
  return out.join(_textSetting(o, 'duration-separator'));
}

// ---------------------------------------------------------------------------
// Complex numbers

/// `\complexnum{1+2i}`, `\complexnum{1:30}` (polar).
String complexToTex(String input, {SiOptions options = const SiOptions()}) {
  final c = _parseComplex(input, options);
  if (c == null) return numToTex(input, options: options);
  return _formatComplex(c, options).$1;
}

/// A complex quantity: brackets around both parts before the unit.
String complexQuantityToTex(
  String number,
  String unit, {
  SiOptions options = const SiOptions(),
}) {
  final o = options._forUnit(unit);
  final u = _unitToTex(unit, o, 1);
  final c = _parseComplex(number, o);
  if (c == null) return quantityToTex(number, unit, options: options);
  final (tex, both) = _formatComplex(c, o);
  return _quantityParts(both ? '($tex)' : tex, unit, u, o);
}

/// A complex number: (real, imaginary) or, polar, (magnitude, angle).
final class _Complex {
  _Complex(this.a, this.b, {required this.polar});
  final String? a;
  final String? b;
  final bool polar;
}

_Complex? _parseComplex(String input, SiOptions o) {
  final s = _normaliseNumber(input);
  if (s.isEmpty) return null;
  final colon = s.indexOf(':');
  if (colon >= 0) {
    return _Complex(s.substring(0, colon), s.substring(colon + 1), polar: true);
  }
  final roots = o['input-complex-root'];
  // Split into terms at signs that do not follow an exponent marker.
  final terms = <String>[];
  var start = 0;
  for (var i = 1; i < s.length; i++) {
    if ((s[i] == '+' || s[i] == '-') && !'dDeE'.contains(s[i - 1])) {
      terms.add(s.substring(start, i));
      start = i;
    }
  }
  terms.add(s.substring(start));
  String? real;
  String? imaginary;
  for (final t in terms) {
    final r = t.split('').indexWhere((ch) => roots.contains(ch));
    if (r < 0) {
      if (real != null) return null;
      real = t;
    } else {
      if (imaginary != null) return null;
      var v = t.substring(0, r) + t.substring(r + 1);
      if (v.isEmpty || v == '+' || v == '-') v = '${v}1';
      imaginary = v;
    }
  }
  if (imaginary == null) return null;
  return _Complex(real, imaginary, polar: false);
}

/// The TeX of [c], and whether it has two parts.
(String, bool) _formatComplex(_Complex c, SiOptions o) {
  final degrees = o['complex-angle-unit'] != 'radians';
  var mode = o['complex-mode'];
  if (mode == 'input') mode = c.polar ? 'polar' : 'cartesian';
  if (mode == 'polar') {
    String magnitude, angle;
    if (c.polar) {
      magnitude = c.a!;
      angle = c.b!;
    } else {
      final x = double.tryParse(c.a ?? '0') ?? 0;
      final y = double.tryParse(c.b!) ?? 0;
      magnitude = _double(math.sqrt(x * x + y * y));
      final t = math.atan2(y, x);
      angle = _double(degrees ? t * 180 / math.pi : t);
    }
    final symbol = degrees ? r'\text{°}' : '';
    return (
      '${numToTex(magnitude, options: o)}${o['complex-symbol-angle']}'
          '${numToTex(angle, options: o)}$symbol',
      true,
    );
  }
  String? real = c.a;
  String imaginary = c.b!;
  if (c.polar) {
    final r = double.tryParse(c.a!) ?? 0;
    var t = double.tryParse(c.b!) ?? 0;
    if (degrees) t = t * math.pi / 180;
    real = _double(r * math.cos(t));
    imaginary = _double(r * math.sin(t));
  }
  final root = o['output-complex-root'];
  String imag(String v) {
    var sign = '';
    var digits = v;
    if (digits.startsWith('-') || digits.startsWith('+')) {
      sign = digits[0];
      digits = digits.substring(1);
    }
    final unity =
        (num.tryParse(digits) ?? 0) == 1 && !o._flag('print-complex-unity');
    final n = unity ? '' : numToTex(digits, options: o);
    final tex = o['complex-root-position'] == 'before-number'
        ? _cat(root, n)
        : _cat(n, root);
    return sign + tex;
  }

  final hasReal =
      real != null && real.isNotEmpty && (double.tryParse(real) ?? 1) != 0;
  if (!hasReal) return (imag(imaginary), false);
  final i = imag(imaginary);
  final (sign, rest) = i.startsWith('-')
      ? ('-', i.substring(1))
      : i.startsWith('+')
      ? ('+', i.substring(1))
      : ('+', i);
  return ('${numToTex(real, options: o)}$sign$rest', true);
}

// ---------------------------------------------------------------------------
// Ranges, lists and products

String _withUnits(
  List<String> numbers,
  String? unit,
  SiOptions o,
  String mode,
  String Function(List<String>) join, {
  String open = '(',
  String close = ')',
}) {
  if (unit == null || unit.trim().isEmpty) {
    return join([for (final n in numbers) numToTex(n, options: o)]);
  }
  final u = _unitToTex(unit, o._forUnit(unit), 1);
  switch (mode) {
    case 'brackets':
      return _quantityParts(
        '$open${join([for (final n in numbers) numToTex(n, options: o)])}'
        '$close',
        unit,
        u,
        o._forUnit(unit),
      );
    case 'single':
      return _quantityParts(
        join([for (final n in numbers) numToTex(n, options: o)]),
        unit,
        u,
        o._forUnit(unit),
      );
    default:
      return join([
        for (final n in numbers) quantityToTex(n, unit, options: o),
      ]);
  }
}

/// A range: `1 to 10` (siunitx's default phrase).
String rangeToTex(String a, String b, {String? unit, SiOptions? options}) {
  final o = options ?? const SiOptions();
  return _withUnits(
    [a, b],
    unit,
    o,
    o['range-units'],
    (p) => p.join(_textSetting(o, 'range-phrase')),
    open: o['range-open-bracket'],
    close: o['range-close-bracket'],
  );
}

/// A list: `1, 2 and 3`.
String listToTex(String items, {String? unit, SiOptions? options}) {
  final o = options ?? const SiOptions();
  final parts = items
      .split(';')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  return _withUnits(
    parts,
    unit,
    o,
    o['list-units'],
    (p) {
      if (p.length < 2) return p.join();
      if (p.length == 2) {
        return p.join(_textSetting(o, 'list-pair-separator'));
      }
      return '${p.sublist(0, p.length - 1).join(_textSetting(o, 'list-separator'))}'
          '${_textSetting(o, 'list-final-separator')}${p.last}';
    },
    open: o['list-open-bracket'],
    close: o['list-close-bracket'],
  );
}

/// A product: `\numproduct{1 x 2 x 3}`, `\qtyproduct{1 x 2}{\metre}`.
String productToTex(String items, {String? unit, SiOptions? options}) {
  final o = options ?? const SiOptions();
  final parts = items
      .split('x')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final sep = o['product-mode'] == 'phrase'
      ? _textSetting(o, 'product-phrase')
      : o['product-symbol'];
  String join(List<String> p) => p.join(sep);
  final mode = o['product-units'];
  if (unit != null &&
      unit.trim().isNotEmpty &&
      (mode == 'power' ||
          mode == 'brackets-power' ||
          mode == 'bracket-power')) {
    final uo = o._forUnit(unit);
    final u = _unitToTex(unit, uo, parts.length);
    final numbers = join([for (final n in parts) numToTex(n, options: o)]);
    return _quantityParts(
      mode == 'power'
          ? numbers
          : '${o['product-open-bracket']}$numbers${o['product-close-bracket']}',
      unit,
      u,
      uo,
    );
  }
  return _withUnits(
    parts,
    unit,
    o,
    mode,
    join,
    open: o['product-open-bracket'],
    close: o['product-close-bracket'],
  );
}
