/// Chemistry notation (`\ce`, `\pu`), written from mhchem's documented
/// input syntax: formulas, charges, isotopes, oxidation states, bonds,
/// states of matter, hydrate dots, precipitate/gas marks, stoichiometric
/// coefficients and reaction arrows with conditions.
library;

/// Converts the argument of `\ce` to TeX.
///
/// `H2O` → `\mathrm{H}_{2}\mathrm{O}`, `SO4^2-` → `\mathrm{SO}_{4}^{2-}`,
/// `A ->[\Delta] B` → an extensible arrow with the condition above it.
/// Anything unrecognised is kept as it is, so partial input (while it is
/// still being typed) converts to what has arrived so far.
String ceToTex(String input) {
  final words = _words(_chunks(input));
  final out = <String>[];
  for (final w in words) {
    out.add(_word(w));
  }
  return out.where((s) => s.isNotEmpty).join(' ');
}

/// Converts the argument of `\pu` (a physical quantity) to TeX:
/// `123 kJ/mol` → `123\,\mathrm{kJ}/\mathrm{mol}`, `1.2e3 m/s` →
/// `1.2\cdot 10^{3}\,\mathrm{m}/\mathrm{s}`.
///
/// As mhchem documents: `e` and `*10^` give a centred dot, `E`, `x10^`
/// and `×10^` a cross; digits right after a unit are its power
/// (`mol-1`, `m2`); `//` sets the units as a fraction (`kJ//mol`).
String puToTex(String input) {
  final m = RegExp(
    r'^\s*([-+−]?\d+(?:[.,]\d+)?(?:\(\d+\))?)(?:\s*(e|E|\*\s*10\^|[x×]\s*10\^)\s*([-+−]?\d+))?',
  ).firstMatch(input);
  if (m == null) return _unitsOrFraction(input.trim());
  final b = StringBuffer(m[1]!.replaceAll(',', '{,}'));
  if (m[3] != null) {
    final dot = m[2] == 'e' || m[2]!.startsWith('*');
    b.write('${dot ? r'\cdot' : r'\times'} 10^{${m[3]}}');
  }
  final rest = input.substring(m.end).trim();
  if (rest.isNotEmpty) b.write('\\,${_unitsOrFraction(rest)}');
  return b.toString();
}

/// Units, or `num//den` as a fraction of units.
String _unitsOrFraction(String s) {
  final slash = s.indexOf('//');
  if (slash < 0) return _units(s);
  final num = _units(s.substring(0, slash).trim());
  final den = _units(s.substring(slash + 2).trim());
  return '\\frac{$num}{$den}';
}

/// Units: letters upright, `^n` powers and digits after a unit
/// (`mol-1`), `*` / `.` products, spaces thin.
String _units(String s) {
  final b = StringBuffer();
  final letters = StringBuffer();
  void flush() {
    if (letters.isEmpty) return;
    b.write('\\mathrm{$letters}');
    letters.clear();
  }

  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (RegExp(r'[A-Za-zµΩÅ°%]').hasMatch(c)) {
      letters.write(c == '%' ? r'\%' : c);
      // A power written straight after the unit: `mol-1`, `m2`.
      final power = RegExp(
        r'^[-+−]?\d+(?![\d.,])',
      ).firstMatch(s.substring(i + 1));
      if (power != null && c != '%') {
        flush();
        b.write('^{${power[0]}}');
        i += power[0]!.length;
      }
    } else if (c == '^') {
      flush();
      final m = RegExp(r'^\^\s*([-+−]?\d+)').firstMatch(s.substring(i));
      if (m != null) {
        b.write('^{${m[1]}}');
        i += m[0]!.length - 1;
      } else {
        b.write('^');
      }
    } else if (c == '*' || c == '.' || c == '·') {
      flush();
      b.write(r'\cdot ');
    } else if (c == ' ') {
      flush();
      if (b.isNotEmpty) b.write(r'\,');
    } else if (c == r'\') {
      flush();
      final m = RegExp(r'^\\[A-Za-z]+').firstMatch(s.substring(i));
      final cmd = m?[0] ?? r'\';
      b.write('\\mathrm{$cmd}');
      i += cmd.length - 1;
    } else {
      flush();
      b.write(c);
    }
  }
  flush();
  return b.toString();
}

// ---------------------------------------------------------------------------
// Chunks: characters, `$math$`, `{groups}`, `\commands` with their
// braced arguments, and spaces.

enum _Kind { char, space, math, brace, command }

final class _Chunk {
  const _Chunk(this.kind, this.text);
  final _Kind kind;
  final String text;

  bool isChar(String c) => kind == _Kind.char && text == c;

  @override
  String toString() => '$kind:$text';
}

List<_Chunk> _chunks(String s) {
  final out = <_Chunk>[];
  var i = 0;
  // Index just past the balanced group opening at [open], or the end.
  int balanced(int open) {
    var depth = 0;
    for (var j = open; j < s.length; j++) {
      if (s[j] == r'\' && j + 1 < s.length) {
        j++;
        continue;
      }
      if (s[j] == '{') depth++;
      if (s[j] == '}' && --depth == 0) return j + 1;
    }
    return s.length;
  }

  while (i < s.length) {
    final c = s[i];
    if (c == r'$') {
      final end = s.indexOf(r'$', i + 1);
      final stop = end < 0 ? s.length : end;
      out.add(_Chunk(_Kind.math, s.substring(i + 1, stop)));
      i = end < 0 ? s.length : end + 1;
    } else if (c == '{') {
      final end = balanced(i);
      final closed = end <= s.length && s[end - 1] == '}' && end - i >= 2;
      out.add(_Chunk(_Kind.brace, s.substring(i + 1, closed ? end - 1 : end)));
      i = end;
    } else if (c == r'\') {
      var j = i + 1;
      while (j < s.length && RegExp('[A-Za-z]').hasMatch(s[j])) {
        j++;
      }
      if (j == i + 1 && j < s.length) j++; // \, \{ …
      // Arguments that follow directly (\text{…}, \frac{a}{b}).
      while (j < s.length && s[j] == '{') {
        j = balanced(j);
      }
      out.add(_Chunk(_Kind.command, s.substring(i, j)));
      i = j;
    } else if (c == ' ' || c == '\t' || c == '\n') {
      while (i < s.length && ' \t\n'.contains(s[i])) {
        i++;
      }
      out.add(const _Chunk(_Kind.space, ' '));
    } else {
      // Keep surrogate pairs together.
      final unit = s.codeUnitAt(i);
      final len = unit >= 0xD800 && unit <= 0xDBFF && i + 1 < s.length ? 2 : 1;
      out.add(_Chunk(_Kind.char, s.substring(i, i + len)));
      i += len;
    }
  }
  return out;
}

/// Splits on spaces, except inside `[…]` (arrow conditions may contain
/// spaces).
List<List<_Chunk>> _words(List<_Chunk> chunks) {
  final words = <List<_Chunk>>[[]];
  var depth = 0;
  for (final c in chunks) {
    if (c.isChar('[')) depth++;
    if (c.isChar(']') && depth > 0) depth--;
    if (c.kind == _Kind.space && depth == 0) {
      if (words.last.isNotEmpty) words.add([]);
      continue;
    }
    words.last.add(c);
  }
  if (words.last.isEmpty) words.removeLast();
  return words;
}

// ---------------------------------------------------------------------------
// Words

const _arrows = {
  '<=>>': r'\xrightequilibrium',
  '<<=>': r'\xleftequilibrium',
  '<-->': r'\xrightleftarrows',
  '<=>': r'\xrightleftharpoons',
  '<->': r'\xleftrightarrow',
  '->': r'\xrightarrow',
  '<-': r'\xleftarrow',
};

/// The arrow starting at [i] in [w], or null.
String? _arrowAt(List<_Chunk> w, int i) {
  for (final a in _arrows.keys) {
    if (i + a.length > w.length) continue;
    var ok = true;
    for (var k = 0; k < a.length; k++) {
      if (!w[i + k].isChar(a[k])) {
        ok = false;
        break;
      }
    }
    if (ok) return a;
  }
  return null;
}

String _word(List<_Chunk> w) {
  final plain = w.every((c) => c.kind == _Kind.char)
      ? w.map((c) => c.text).join()
      : null;
  switch (plain) {
    case '+':
      return '+';
    case '-':
      return '-';
    case '=':
      return '=';
    // Precipitate and gas, alone or in parentheses.
    case 'v' || '(v)':
      return r'\downarrow';
    case '^' || '(^)':
      return r'\uparrow';
    case '...':
      return r'\ldots';
    case '&' || r'\\':
      return plain!;
  }
  return _Formula(w).convert();
}

final class _Formula {
  _Formula(this.w);

  final List<_Chunk> w;
  final _out = StringBuffer();
  final _run = StringBuffer();
  var _i = 0;

  /// Whether a script would attach to something.
  var _hasBase = false;

  /// Whether the last thing written is a superscript (a count that
  /// follows, as in `Fe^{III}2`, is set after it, not under it).
  var _afterSuperscript = false;

  void _flush() {
    if (_run.isEmpty) return;
    _out.write('\\mathrm{$_run}');
    _run.clear();
    _afterSuperscript = false;
  }

  void _emit(String s, {bool base = true}) {
    _flush();
    _out.write(s);
    _hasBase = base;
    _afterSuperscript = false;
  }

  _Chunk? _at(int i) => i < w.length ? w[i] : null;

  bool _isDigit(_Chunk? c) =>
      c != null && c.kind == _Kind.char && RegExp(r'^\d$').hasMatch(c.text);

  bool _isUpper(_Chunk? c) =>
      c != null && c.kind == _Kind.char && RegExp(r'^[A-Z]$').hasMatch(c.text);

  bool _isLower(_Chunk? c) =>
      c != null && c.kind == _Kind.char && RegExp(r'^[a-z]$').hasMatch(c.text);

  String convert() {
    _coefficient();
    while (_i < w.length) {
      _step();
    }
    _flush();
    return _out.toString();
  }

  /// A leading stoichiometric coefficient: `2`, `0.5`, `1/2`, `n/2`,
  /// `(n-1)`, `(1/2)`.
  void _coefficient() {
    if (_parenthesisedAmount() || _letterFraction()) {
      if (_i < w.length) _out.write(r'\,');
      return;
    }
    final digits = StringBuffer();
    var j = 0;
    while (_isDigit(_at(j)) ||
        ((_at(j)?.isChar('.') ?? false) && _isDigit(_at(j + 1))) ||
        ((_at(j)?.isChar('/') ?? false) &&
            digits.isNotEmpty &&
            _isDigit(_at(j + 1)))) {
      digits.write(w[j].text);
      j++;
    }
    if (digits.isEmpty) return;
    final text = digits.toString();
    final slash = text.indexOf('/');
    _emit(
      slash > 0
          ? '\\frac{${text.substring(0, slash)}}{${text.substring(slash + 1)}}'
          : text,
      base: false,
    );
    _i = j;
    // A coefficient before a formula is set slightly apart.
    if (_i < w.length) _out.write(r'\,');
  }

  /// The characters of [w] from [from] while they are plain characters.
  String _plainFrom(int from) {
    final b = StringBuffer();
    for (var j = from; j < w.length && w[j].kind == _Kind.char; j++) {
      b.write(w[j].text);
    }
    return b.toString();
  }

  /// An amount in parentheses before a formula, `(n-1)` or `(1/2)`: kept
  /// as written, letters upright and `-` a hyphen.
  bool _parenthesisedAmount() {
    final m = RegExp(r'^\(([0-9a-z+\-.,/]+)\)').firstMatch(_plainFrom(0));
    if (m == null) return false;
    final inner = m[1]!;
    if (_states.contains(inner) || !RegExp(r'[0-9]').hasMatch(inner)) {
      return false;
    }
    final b = StringBuffer('(');
    for (final c in inner.split('')) {
      b.write(switch (c) {
        '-' => r'\text{-}',
        _ when RegExp('[a-z]').hasMatch(c) => '\\mathrm{$c}',
        _ => c,
      });
    }
    b.write(')');
    _emit(b.toString(), base: false);
    _i = m[0]!.length;
    return true;
  }

  /// A fraction with a letter as amount: `n/2`, `1/x`.
  bool _letterFraction() {
    final m = RegExp(
      r'^([0-9]+|[a-z])/([0-9]+|[a-z])(?![a-z0-9])',
    ).firstMatch(_plainFrom(0));
    if (m == null || !RegExp('[a-z]').hasMatch(m[0]!)) return false;
    String part(String s) => RegExp('[a-z]').hasMatch(s) ? '\\mathrm{$s}' : s;
    _emit('\\frac{${part(m[1]!)}}{${part(m[2]!)}}', base: false);
    _i = m[0]!.length;
    return true;
  }

  void _step() {
    final c = w[_i];
    switch (c.kind) {
      case _Kind.math:
        _emit(c.text);
        _i++;
        return;
      case _Kind.command:
        final bond = RegExp(r'^\\bond\{(.*)\}$').firstMatch(c.text);
        if (bond != null || c.text == r'\bond') {
          _i++;
          final type = bond?[1] ?? '-';
          _emit(_bonds[type.trim()] ?? _bonds['-']!, base: false);
          return;
        }
        // mhchem reads the arguments of \frac as formulas.
        final frac = _fraction(c.text);
        if (frac != null) {
          _emit(frac);
          _i++;
          return;
        }
        _emit(c.text);
        _i++;
        return;
      case _Kind.brace:
        _emit(
          c.text.isEmpty
              ? '{}'
              : c.text.contains(' ')
              ? '\\text{${c.text}}'
              : '{${ceToTex(c.text)}}',
        );
        _i++;
        return;
      case _Kind.space:
        _i++;
        return;
      case _Kind.char:
        break;
    }
    final arrow = _arrowAt(w, _i);
    if (arrow != null) {
      _arrow(arrow);
      return;
    }
    final t = c.text;
    if (_isUpper(c)) {
      // An element: capital and following lower-case letters.
      _run.write(t);
      _i++;
      while (_isLower(_at(_i))) {
        _run.write(w[_i].text);
        _i++;
      }
      _hasBase = true;
      return;
    }
    if (_isLower(c)) {
      _run.write(t);
      _hasBase = true;
      _i++;
      return;
    }
    if (_isDigit(c)) {
      final digits = StringBuffer();
      while (_isDigit(_at(_i))) {
        digits.write(w[_i].text);
        _i++;
      }
      if (_hasBase) {
        _flush();
        // A count after a superscript follows it (`Fe^{III}2`).
        _out.write(_afterSuperscript ? '{}_{$digits}' : '_{$digits}');
        _afterSuperscript = false;
      } else {
        // After a hydrate dot: a coefficient.
        _emit(digits.toString(), base: false);
      }
      return;
    }
    switch (t) {
      case '(' || '[':
        _group(t == '(' ? ')' : ']');
      case '^' || '_':
        _script(t);
      case '+':
        _i++;
        _charge('+');
      case '-':
        _i++;
        final next = _at(_i);
        final bond =
            next != null &&
            (_isUpper(next) ||
                next.kind == _Kind.command ||
                next.kind == _Kind.math ||
                ((next.isChar('(') || next.isChar('[')) && !_stateAhead()));
        if (bond && _hasBase) {
          _emit('{-}', base: false);
        } else {
          _charge('-');
        }
      case '=':
        _i++;
        _emit('{=}', base: false);
      case '#':
        _i++;
        _emit(r'{\equiv}', base: false);
      case '~':
        _i++;
        _emit(r'{\sim}', base: false);
      case '*' || '·' || '.':
        _i++;
        _emit(r'\cdot ', base: false);
      case "'" when _hasBase:
        // Kröger–Vink's negative charges: primes on the formula.
        final primes = <String>[];
        while (_at(_i)?.isChar("'") ?? false) {
          primes.add(r'\prime');
          _i++;
        }
        _flush();
        _out.write('^{${primes.join(' ')}}');
        _afterSuperscript = true;
      default:
        _i++;
        _emit(t == '%' ? r'\%' : t, base: false);
    }
  }

  /// A `+` or `-` after a formula is a charge.
  void _charge(String sign) {
    if (!_hasBase) {
      _emit(sign, base: false);
      return;
    }
    _flush();
    _out.write('^{$sign}');
    _afterSuperscript = true;
  }

  /// Whether a state of matter such as `(aq)` starts at the current
  /// position.
  bool _stateAhead() {
    final open = _at(_i);
    if (open == null || !open.isChar('(')) return false;
    final b = StringBuffer();
    for (var j = _i + 1; j < w.length; j++) {
      if (w[j].isChar(')')) return _states.contains(b.toString());
      if (w[j].kind != _Kind.char) return false;
      b.write(w[j].text);
    }
    return false;
  }

  static const _states = {'s', 'l', 'g', 'aq', 'sln', 'cr', 'am', 'lc'};

  void _group(String close) {
    final open = w[_i].text;
    var depth = 0;
    var end = _i;
    for (; end < w.length; end++) {
      if (w[end].isChar(open)) depth++;
      if (w[end].isChar(close) && --depth == 0) break;
    }
    final inner = w.sublist(_i + 1, end.clamp(_i + 1, w.length));
    final closed = end < w.length;
    _i = closed ? end + 1 : w.length;
    final text = inner.every((c) => c.kind == _Kind.char)
        ? inner.map((c) => c.text).join()
        : null;
    if (open == '(' && _states.contains(text)) {
      _emit('(\\mathrm{$text})', base: false);
      return;
    }
    final l = open == '[' ? r'\lbrack ' : '(';
    final r = open == '[' ? r'\rbrack ' : ')';
    _emit('$l${_Formula(inner).convert()}${closed ? r : ''}');
  }

  void _script(String mark) {
    _i++;
    final next = _at(_i);
    String content;
    if (next == null) {
      content = '';
    } else if (next.kind == _Kind.brace) {
      content = next.text;
      _i++;
    } else if (next.kind == _Kind.math || next.kind == _Kind.command) {
      content = next.text;
      _i++;
    } else {
      // Digits then a sign (`2-`), a roman numeral, a sign, or one symbol.
      final b = StringBuffer();
      // A negative subscript, as in beta decay's `^0_-1e`.
      if (mark == '_' &&
          ((_at(_i)?.isChar('-') ?? false) ||
              (_at(_i)?.isChar('−') ?? false)) &&
          _isDigit(_at(_i + 1))) {
        b.write('-');
        _i++;
      }
      // Kröger–Vink's positive charges: `^.`, `^..`.
      while (mark == '^' && (_at(_i)?.isChar('.') ?? false)) {
        b.write('.');
        _i++;
      }
      while (_isDigit(_at(_i)) && !b.toString().startsWith('.')) {
        b.write(w[_i].text);
        _i++;
      }
      if (b.isEmpty) {
        while (_at(_i) != null &&
            _at(_i)!.kind == _Kind.char &&
            'IVX'.contains(_at(_i)!.text)) {
          b.write(w[_i].text);
          _i++;
        }
      }
      if (mark == '^') {
        while ((_at(_i)?.isChar('+') ?? false) ||
            (_at(_i)?.isChar('-') ?? false)) {
          b.write(w[_i].text);
          _i++;
        }
      }
      if (b.isEmpty && _at(_i) != null) {
        b.write(w[_i].text);
        _i++;
      }
      content = b.toString();
    }
    if (RegExp(r'^[IVX]+$').hasMatch(content)) {
      content = '\\mathrm{$content}';
    }
    if (mark == '^') {
      // Kröger–Vink notation: `x` neutral, dots positive, primes negative.
      if (content == 'x') {
        content = r'\times';
      } else if (RegExp(r'^\.+$').hasMatch(content)) {
        content = List.filled(content.length, r'\bullet').join(' ');
      }
    }
    if (!content.contains(r'$')) {
      content = content.replaceAll("'", r'\prime ');
    }
    // Math written in the script (`^{$-$}`) is math already.
    content = content.replaceAllMapped(RegExp(r'\$([^$]*)\$'), (m) => m[1]!);
    _flush();
    if (!_hasBase) _out.write('{}');
    _out.write('$mark{$content}');
    // An isotope's numbers come before the element they belong to.
    _hasBase = true;
    _afterSuperscript = mark == '^';
  }

  /// `\frac{…}{…}` with its arguments read as formulas, or null for any
  /// other command.
  static String? _fraction(String command) {
    if (!command.startsWith(r'\frac{')) return null;
    final args = <String>[];
    var depth = 0;
    var start = -1;
    for (var j = r'\frac'.length; j < command.length; j++) {
      final c = command[j];
      if (c == r'\' && j + 1 < command.length) {
        j++;
        continue;
      }
      if (c == '{' && depth++ == 0) start = j + 1;
      if (c == '}' && --depth == 0) args.add(command.substring(start, j));
    }
    if (args.length != 2) return null;
    return '\\frac{${ceToTex(args[0])}}{${ceToTex(args[1])}}';
  }

  void _arrow(String arrow) {
    _i += arrow.length;
    String? label() {
      if (!(_at(_i)?.isChar('[') ?? false)) return null;
      var depth = 0;
      var end = _i;
      for (; end < w.length; end++) {
        if (w[end].isChar('[')) depth++;
        if (w[end].isChar(']') && --depth == 0) break;
      }
      final inner = w.sublist(_i + 1, end.clamp(_i + 1, w.length));
      _i = end < w.length ? end + 1 : w.length;
      return _label(inner);
    }

    final above = label();
    final below = above == null ? null : label();
    final command = _arrows[arrow]!;
    _emit(
      '$command${below == null ? '' : '[$below]'}{${above ?? ''}}',
      base: false,
    );
  }

  /// An arrow condition: `$math$` stays math, other text is converted as a
  /// formula (so `H2O` gets its subscript).
  static String _label(List<_Chunk> chunks) {
    final text = StringBuffer();
    for (final c in chunks) {
      text.write(switch (c.kind) {
        _Kind.math => '\$${c.text}\$',
        _Kind.brace => '{${c.text}}',
        _ => c.text,
      });
    }
    return ceToTex(text.toString());
  }
}

/// mhchem's dashed half bond: three short strokes in the width of a minus.
const _halfBond =
    r'{\vphantom{-}\raisebox{0.13em}{$\mkern2mu\tiny\text{-}\mkern1mu'
    r'\text{-}\mkern1mu\text{-}\mkern2mu$}}';

/// `\bond{…}`'s types, drawn as mhchem.sty draws them (its
/// `\__mhchem_output_bond_…:`), with the plain bonds as glyphs.
final Map<String, String> _bonds = {
  '-': '{-}',
  '1': '{-}',
  '=': '{=}',
  '2': '{=}',
  '#': r'{\equiv}',
  '3': r'{\equiv}',
  '~': _halfBond,
  '~-':
      '{\\mathrlap{\\raisebox{.2ex}{\$$_halfBond\$}}\\raisebox{-.2ex}{\$-\$}}',
  '~--':
      '{\\mathrlap{\\raisebox{.4ex}{\$$_halfBond\$}}\\mathrlap{-}'
      '\\raisebox{-.4ex}{\$-\$}}',
  '~=':
      '{\\mathrlap{\\raisebox{.4ex}{\$$_halfBond\$}}\\mathrlap{-}'
      '\\raisebox{-.4ex}{\$-\$}}',
  '-~-':
      '{\\mathrlap{\\raisebox{.4ex}{\$-\$}}\\mathrlap{$_halfBond}'
      '\\raisebox{-.4ex}{\$-\$}}',
  '...': r'{{\cdot}{\cdot}{\cdot}}',
  '....': r'{{\cdot}{\cdot}{\cdot}{\cdot}}',
  '->': r'{\rightarrow}',
  '<-': r'{\leftarrow}',
};
