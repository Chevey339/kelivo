// TeX's programming layer: registers (count, dimen, skip, muskip, toks),
// LaTeX lengths and counters, number and dimension scanning, conditionals,
// \csname, \the, \number and friends.
//
// Written from The TeXbook (chapters 20 and 24, "Definitions" and "Summary
// of vertical mode"), the e-TeX manual (\numexpr, \dimexpr, \unless,
// \ifdefined, \ifcsname, \detokenize, \unexpanded) and the LaTeX kernel's
// documented behaviour (ltcounts.dtx, ltlength.dtx); \loop, \newif and
// \mathpalette are transcribed from plain.tex.
//
// Everything here runs at expansion time, as `\def` does in this package:
// assignments happen when the expander reaches them, which for a formula
// is the order TeX's stomach would see them in.

import 'dart:math' as math;

import '../ast/values.dart';
import '../diagnostics.dart';
import '../lexer/lexer.dart';
import '../lexer/token.dart';
import '../source/span.dart';
import 'expander.dart';
import 'macro.dart';

// ---------------------------------------------------------------------------
// Values

/// A length kept as a sum of units, so font-relative parts (`em`, `ex`,
/// `mu`) and a box's own dimensions (`\height` in `\raisebox`) survive
/// arithmetic until layout.
final class TexLength {
  /// Creates a length.
  const TexLength({
    this.pt = 0,
    this.em = 0,
    this.ex = 0,
    this.mu = 0,
    this.height = 0,
    this.depth = 0,
    this.width = 0,
    this.written,
  });

  /// Zero.
  static const zero = TexLength();

  /// [value] in [unit].
  factory TexLength.of(double value, LengthUnit unit) {
    final written = Dimension(value, unit);
    return switch (unit) {
      LengthUnit.em => TexLength(em: value, written: written),
      LengthUnit.ex => TexLength(ex: value, written: written),
      LengthUnit.mu => TexLength(mu: value, written: written),
      _ => TexLength(pt: value * unit.points, written: written),
    };
  }

  /// The length as written (`3cm`), while it is one length in one unit:
  /// [toDimension] gives it back unchanged.
  final Dimension? written;

  /// [d] as a length.
  factory TexLength.fromDimension(Dimension d) => TexLength.of(d.value, d.unit);

  /// Parts in points, em, ex and mu.
  final double pt, em, ex, mu;

  /// Multiples of the box's height, depth and width (only in the
  /// arguments of `\raisebox`, `\makebox` and the like).
  final double height, depth, width;

  /// The sum.
  TexLength operator +(TexLength o) => o.isZero
      ? this
      : isZero
      ? o
      : TexLength(
          pt: pt + o.pt,
          em: em + o.em,
          ex: ex + o.ex,
          mu: mu + o.mu,
          height: height + o.height,
          depth: depth + o.depth,
          width: width + o.width,
        );

  /// The negation.
  TexLength operator -() => scale(-1);

  /// The length times [f].
  TexLength scale(double f) => TexLength(
    written: written == null
        ? null
        : Dimension(written!.value * f, written!.unit),
    pt: pt * f,
    em: em * f,
    ex: ex * f,
    mu: mu * f,
    height: height * f,
    depth: depth * f,
    width: width * f,
  );

  /// In points, font-relative parts at TeX's 10 pt (1 em = 10 pt, 1 ex =
  /// 4.30554 pt, 18 mu = 1 em); box parts count as zero.
  double get points => pt + em * 10 + ex * 4.30554 + mu * 10 / 18;

  /// Whether it refers to a box's dimensions.
  bool get boxRelative => height != 0 || depth != 0 || width != 0;

  /// Whether it is zero.
  bool get isZero => points == 0 && !boxRelative;

  /// As a [Dimension]: in its own unit when it has only one, otherwise in
  /// em (or pt when it has no font-relative part).
  Dimension toDimension() {
    if (written != null) return written!;
    final parts = [pt != 0, em != 0, ex != 0, mu != 0].where((b) => b).length;
    if (parts == 0) return Dimension.zero;
    if (parts == 1) {
      if (em != 0) return Dimension(_round(em), LengthUnit.em);
      if (ex != 0) return Dimension(_round(ex), LengthUnit.ex);
      if (mu != 0) return Dimension(_round(mu), LengthUnit.mu);
      return Dimension(_round(pt), LengthUnit.pt);
    }
    return Dimension(_round(points / 10), LengthUnit.em);
  }

  static double _round(double v) => (v * 1e5).roundToDouble() / 1e5;

  /// TeX's `\the` of a dimension: points (or mu) with at least one
  /// decimal.
  String toTex({bool mu = false}) =>
      mu ? '${_texNumber(this.mu)}mu' : '${_texNumber(points)}pt';

  @override
  bool operator ==(Object other) =>
      other is TexLength &&
      other.pt == pt &&
      other.em == em &&
      other.ex == ex &&
      other.mu == mu &&
      other.height == height &&
      other.depth == depth &&
      other.width == width;

  @override
  int get hashCode => Object.hash(pt, em, ex, mu, height, depth, width);

  @override
  String toString() => toTex();
}

/// TeX prints scaled numbers with up to five decimals and at least one.
String _texNumber(double v) {
  var s = v.toStringAsFixed(5);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = '${s}0';
  }
  if (s == '-0.0') s = '0.0';
  return s;
}

/// Glue: a natural length that may stretch and shrink, finitely or with
/// order fil (1), fill (2) or filll (3).
final class TexGlue {
  /// Creates glue.
  const TexGlue(
    this.base, {
    this.stretch = 0,
    this.stretchOrder = 0,
    this.shrink = 0,
    this.shrinkOrder = 0,
  });

  /// Zero glue.
  static const zero = TexGlue(TexLength.zero);

  /// The natural length.
  final TexLength base;

  /// Stretch (in points, or mu for math glue, when [stretchOrder] is 0).
  final double stretch;

  /// 0 finite, 1 fil, 2 fill, 3 filll.
  final int stretchOrder;

  /// Shrink, as [stretch].
  final double shrink;

  /// As [stretchOrder].
  final int shrinkOrder;

  /// Whether it stretches infinitely.
  bool get isFill => stretchOrder > 0 && stretch != 0;

  /// Sum (stretch and shrink of the higher order win, as in TeX).
  TexGlue operator +(TexGlue o) {
    (double, int) add(double a, int ao, double b, int bo) =>
        ao == bo ? (a + b, ao) : (ao > bo ? (a, ao) : (b, bo));
    final (st, so) = add(stretch, stretchOrder, o.stretch, o.stretchOrder);
    final (sh, ho) = add(shrink, shrinkOrder, o.shrink, o.shrinkOrder);
    return TexGlue(
      base + o.base,
      stretch: st,
      stretchOrder: so,
      shrink: sh,
      shrinkOrder: ho,
    );
  }

  /// Scaled by [f].
  TexGlue scale(double f) => TexGlue(
    base.scale(f),
    stretch: stretch * f,
    stretchOrder: stretchOrder,
    shrink: shrink * f,
    shrinkOrder: shrinkOrder,
  );

  /// TeX's `\the` of glue.
  String toTex({bool mu = false}) {
    final unit = mu ? 'mu' : 'pt';
    String part(double v, int order) =>
        '${_texNumber(v)}${order == 0 ? unit : 'fi${'l' * order}'}';
    final b = StringBuffer(mu ? '${_texNumber(base.mu)}mu' : base.toTex());
    if (stretch != 0) b.write(' plus ${part(stretch, stretchOrder)}');
    if (shrink != 0) b.write(' minus ${part(shrink, shrinkOrder)}');
    return b.toString();
  }

  @override
  bool operator ==(Object other) =>
      other is TexGlue &&
      other.base == base &&
      other.stretch == stretch &&
      other.stretchOrder == stretchOrder &&
      other.shrink == shrink &&
      other.shrinkOrder == shrinkOrder;

  @override
  int get hashCode =>
      Object.hash(base, stretch, stretchOrder, shrink, shrinkOrder);
}

// ---------------------------------------------------------------------------
// Registers

/// What a register holds.
enum RegisterKind {
  /// An integer (`\count`, LaTeX counters).
  count,

  /// A length (`\dimen`).
  dimen,

  /// Glue (`\skip`, LaTeX lengths).
  skip,

  /// Math glue (`\muskip`).
  muskip,

  /// A token list (`\toks`).
  toks,

  /// A character made with `\chardef`: typesets it, reads as its code.
  chardef,

  /// A math character made with `\mathchardef`.
  mathchardef,
}

/// A control sequence that names a register (or a `\chardef` constant).
final class RegisterRef {
  /// Creates a reference.
  const RegisterRef(this.kind, this.key, [this.initial]);

  /// What it holds.
  final RegisterKind kind;

  /// Where its value is kept.
  final String key;

  /// Its value before any assignment (the code for a `\chardef`).
  final Object? initial;
}

const _pt = RegisterKind.dimen;

TexLength _ptLen(double v) => TexLength(pt: v);

/// Registers TeX and LaTeX predefine, with their values in the standard
/// 10 pt article class.
final Map<String, RegisterRef> builtinRegisters = {
  for (final (name, value) in [
    (r'\arraycolsep', 5.0),
    (r'\tabcolsep', 6.0),
    (r'\arrayrulewidth', 0.4),
    (r'\doublerulesep', 2.0),
    (r'\jot', 3.0),
    (r'\fboxsep', 3.0),
    (r'\shadowsize', 4.0),
    (r'\fboxrule', 0.4),
    (r'\textwidth', 345.0),
    (r'\linewidth', 345.0),
    (r'\columnwidth', 345.0),
    (r'\hsize', 345.0),
    (r'\textheight', 550.0),
    (r'\vsize', 550.0),
    (r'\parindent', 15.0),
    (r'\nulldelimiterspace', 1.2),
    (r'\scriptspace', 0.5),
    (r'\mathsurround', 0.0),
    (r'\delimitershortfall', 5.0),
    (r'\maxdimen', 16383.99998),
    (r'\z@', 0.0),
    (r'\p@', 1.0),
    (r'\unitlength', 1.0),
    (r'\paperwidth', 614.295),
    (r'\paperheight', 794.96999),
  ])
    name: RegisterRef(_pt, name.substring(1), _ptLen(value)),
  for (final (name, glue) in [
    (r'\parskip', const TexGlue(TexLength(), stretch: 1)),
    (r'\baselineskip', const TexGlue(TexLength(pt: 12))),
    (r'\lineskip', const TexGlue(TexLength(pt: 1))),
    (
      r'\smallskipamount',
      const TexGlue(TexLength(pt: 3), stretch: 1, shrink: 1),
    ),
    (r'\medskipamount', const TexGlue(TexLength(pt: 6), stretch: 2, shrink: 2)),
    (
      r'\bigskipamount',
      const TexGlue(TexLength(pt: 12), stretch: 4, shrink: 4),
    ),
    (r'\fill', const TexGlue(TexLength(), stretch: 1, stretchOrder: 2)),
    (r'\z@skip', TexGlue.zero),
  ])
    name: RegisterRef(RegisterKind.skip, name.substring(1), glue),
  for (final (name, glue) in [
    (r'\thinmuskip', const TexGlue(TexLength(mu: 3))),
    (r'\medmuskip', const TexGlue(TexLength(mu: 4), stretch: 2, shrink: 4)),
    (r'\thickmuskip', const TexGlue(TexLength(mu: 5), stretch: 5)),
  ])
    name: RegisterRef(RegisterKind.muskip, name.substring(1), glue),
  for (final (name, value) in [
    (r'\fam', -1),
    (r'\@ne', 1),
    (r'\tw@', 2),
    (r'\thr@@', 3),
    (r'\sixt@@n', 16),
    (r'\@m', 1000),
    (r'\@M', 10000),
    (r'\@MM', 20000),
    (r'\m@ne', -1),
    (r'\tolerance', 200),
    (r'\pretolerance', 100),
    (r'\binoppenalty', 700),
    (r'\relpenalty', 500),
    (r'\year', 2026),
    (r'\month', 1),
    (r'\day', 1),
    for (final c in _builtinCounters.keys) ('\\c@$c', c == 'page' ? 1 : 0),
  ])
    name: RegisterRef(RegisterKind.count, name.substring(1), value),
};

/// LaTeX's predefined counters and what each resets.
const Map<String, List<String>> _builtinCounters = {
  'equation': [],
  'part': [],
  'chapter': [],
  'section': ['subsection'],
  'subsection': ['subsubsection'],
  'subsubsection': ['paragraph'],
  'paragraph': ['subparagraph'],
  'subparagraph': [],
  'page': [],
  'figure': [],
  'table': [],
  'footnote': [],
  'mpfootnote': [],
  'enumi': ['enumii'],
  'enumii': ['enumiii'],
  'enumiii': ['enumiv'],
  'enumiv': [],
};

/// The register [name] names in [m], or null.
RegisterRef? registerOf(MacroTable m, String name) {
  if (m.hasState) {
    final bound = m.state('b$name');
    if (bound is RegisterRef) return bound;
  }
  return builtinRegisters[name];
}

/// The value of register [r]: an `int`, a [TexLength], a [TexGlue] or a
/// token list.
Object registerValue(MacroTable m, RegisterRef r) {
  final v = m.hasState ? m.state('v${r.key}') : null;
  if (v != null) return v;
  final initial = r.initial;
  if (initial != null) return initial;
  return switch (r.kind) {
    RegisterKind.count || RegisterKind.chardef || RegisterKind.mathchardef => 0,
    RegisterKind.dimen => TexLength.zero,
    RegisterKind.skip || RegisterKind.muskip => TexGlue.zero,
    RegisterKind.toks => const <Token>[],
  };
}

/// Whether register [r] was ever assigned.
bool registerChanged(MacroTable m, RegisterRef r) =>
    m.hasState && m.state('v${r.key}') != null;

/// Sets register [r] to [value].
void setRegister(
  MacroTable m,
  RegisterRef r,
  Object value, {
  bool global = false,
}) {
  m.setState('v${r.key}', value, global: global);
  // The equation counter set by hand: rows are numbered from it.
  if (r.key == 'c@equation') m.setState('eqUser', true, global: true);
}

/// Binds the control sequence [name] to register [r].
void bindRegister(MacroTable m, String name, RegisterRef r) {
  m.setState('b$name', r, global: true);
  // A register is not a macro.
  m.set(name, null, global: true);
}

/// A register as an integer (lengths in scaled points), as TeX coerces.
int _asInt(Object v) => switch (v) {
  final int i => i,
  final TexLength l => (l.points * 65536).round(),
  final TexGlue g => (g.base.points * 65536).round(),
  _ => 0,
};

TexLength _asLength(Object v) => switch (v) {
  final int i => TexLength(pt: i / 65536),
  final TexLength l => l,
  final TexGlue g => g.base,
  _ => TexLength.zero,
};

TexGlue _asGlue(Object v) => switch (v) {
  final TexGlue g => g,
  final TexLength l => TexGlue(l),
  final int i => TexGlue(TexLength(pt: i / 65536)),
  _ => TexGlue.zero,
};

// ---------------------------------------------------------------------------
// Scanning

/// Marks the end of a braced argument pushed back for scanning.
Token scanEnd(SourceSpan at) =>
    Token(TokenKind.controlWord, r'\@endscan', at, noexpand: true);

/// Whether [t] is [scanEnd]'s token.
bool isScanEnd(Token t) => t.isControl && t.text == r'\@endscan';

bool _isChar(Token t, String c) => t.kind == TokenKind.character && t.text == c;

/// Reads numbers, dimensions and glue from an expander's tokens, as
/// TeX's `scan_int`, `scan_dimen` and `scan_glue` do: macros expand,
/// registers and `\numexpr`-style expressions are read as values.
final class TexScanner {
  /// Creates a scanner over [e]. Problems go to [onError] when given,
  /// else to the expander's diagnostics.
  TexScanner(this.e, {this.boxDimensions = false, this.onError});

  /// Receives problems instead of the expander's diagnostics.
  final void Function(String code, String message, SourceSpan span)? onError;

  /// The expander.
  final MacroExpander e;

  /// Whether `\height`, `\depth`, `\width` and `\totalheight` may appear
  /// (in `\raisebox`, `\makebox`).
  final bool boxDimensions;

  /// Set when the end of input was reached while scanning.
  bool hitEnd = false;

  Token _peek() {
    final t = e.peek();
    if (t.isEof) hitEnd = true;
    return t;
  }

  void _skipSpaces() {
    while (_peek().kind == TokenKind.space) {
      e.pop();
    }
  }

  /// Set when something expected (a number, a unit) was cut off by the end
  /// of input.
  bool incomplete = false;

  bool _cutKeyword = false;

  void _report(String code, String message, SourceSpan span) {
    // Cut off by the end of input: not an error yet.
    final next = e.peekRaw();
    if (_cutKeyword || next.isEof || (next.isControl && e.isAtEnd(next))) {
      incomplete = true;
      return;
    }
    final handler = onError;
    if (handler != null) {
      handler(code, message, span);
    } else {
      e.report(Diagnostic(code: code, message: message, span: span));
    }
  }

  /// Matches [keyword] (letters, any case), after spaces. Returns false and
  /// leaves the tokens when it is not there.
  bool keyword(String keyword) {
    _skipSpaces();
    final taken = <Token>[];
    for (var i = 0; i < keyword.length; i++) {
      final t = _peek();
      // `2e` at the end of input may become `2em`.
      if (t.isEof && i > 0) _cutKeyword = true;
      if (t.kind == TokenKind.character &&
          !t.noexpand &&
          t.text.toLowerCase() == keyword[i]) {
        taken.add(e.pop());
        continue;
      }
      for (var k = taken.length - 1; k >= 0; k--) {
        e.push(taken[k]);
      }
      return false;
    }
    return true;
  }

  /// `[+-]*`: the sign, with spaces skipped.
  int _sign() {
    var sign = 1;
    while (true) {
      _skipSpaces();
      final t = _peek();
      if (_isChar(t, '+')) {
        e.pop();
      } else if (_isChar(t, '-')) {
        e.pop();
        sign = -sign;
      } else {
        return sign;
      }
    }
  }

  void _optionalSpace() {
    if (_peek().kind == TokenKind.space) e.pop();
  }

  /// An internal quantity at [t] (not yet consumed): a register, an
  /// expression or a `\chardef` constant; null when [t] is none.
  Object? _internal(Token t, {required bool mu}) {
    if (!t.isControl) return null;
    final name = t.text;
    switch (name) {
      case r'\count' || r'\dimen' || r'\skip' || r'\muskip' || r'\toks':
        e.pop();
        final n = scanInt() ?? 0;
        return registerValue(e.macros, numberedRegister(name, n));
      case r'\numexpr':
        e.pop();
        return _expression(_ExprKind.number);
      case r'\dimexpr':
        e.pop();
        return _expression(_ExprKind.dimen);
      case r'\glueexpr':
        e.pop();
        return _expression(_ExprKind.glue);
      case r'\muexpr':
        e.pop();
        return _expression(_ExprKind.mu);
      case r'\height' || r'\depth' || r'\width' || r'\totalheight'
          when boxDimensions:
        e.pop();
        return switch (name) {
          r'\height' => const TexLength(height: 1),
          r'\depth' => const TexLength(depth: 1),
          r'\width' => const TexLength(width: 1),
          _ => const TexLength(height: 1, depth: 1),
        };
    }
    final r = registerOf(e.macros, name);
    if (r == null) return null;
    e.pop();
    return registerValue(e.macros, r);
  }

  /// An integer; null (nothing read) when there is none.
  int? scanInt() {
    final sign = _sign();
    final t = _peek();
    if (t.kind == TokenKind.character && !t.noexpand) {
      int? radix;
      switch (t.text) {
        case "'":
          radix = 8;
        case '"':
          radix = 16;
        case '`':
          e.pop();
          final c = e.popRaw();
          if (c.isEof) {
            hitEnd = true;
            return null;
          }
          final text = c.isControl ? c.text.substring(1) : c.text;
          _optionalSpace();
          return sign * (text.isEmpty ? 92 : text.runes.first);
      }
      if (radix != null) e.pop();
      final digits = StringBuffer();
      while (true) {
        final d = _peek();
        if (d.kind == TokenKind.character &&
            !d.noexpand &&
            d.text.length == 1 &&
            _isDigit(d.text.codeUnitAt(0), radix ?? 10)) {
          digits.write(e.pop().text);
        } else {
          break;
        }
      }
      if (digits.isEmpty) {
        _report('missingNumber', 'Missing number, treated as zero', t.span);
        return null;
      }
      _optionalSpace();
      final v = int.tryParse(digits.toString(), radix: radix ?? 10) ?? 0;
      return sign * math.min(v, 0x7FFFFFFF);
    }
    final q = _internal(t, mu: false);
    if (q != null) return sign * _asInt(q);
    _report('missingNumber', 'Missing number, treated as zero', t.span);
    return null;
  }

  static bool _isDigit(int c, int radix) {
    if (c >= 0x30 && c <= 0x39) return c - 0x30 < radix;
    // TeX's hexadecimal digits are capitals.
    return radix == 16 && c >= 0x41 && c <= 0x46;
  }

  /// A decimal number (digits with `.` or `,`), or null.
  double? _decimal() {
    final b = StringBuffer();
    while (true) {
      final d = _peek();
      if (d.kind != TokenKind.character || d.noexpand || d.text.length != 1) {
        break;
      }
      final c = d.text.codeUnitAt(0);
      if (c >= 0x30 && c <= 0x39) {
        b.write(e.pop().text);
      } else if ((c == 0x2E || c == 0x2C) && !b.toString().contains('.')) {
        e.pop();
        b.write('.');
      } else {
        break;
      }
    }
    if (b.isEmpty) return null;
    final s = b.toString();
    return double.tryParse(s == '.' ? '0' : (s.endsWith('.') ? '${s}0' : s));
  }

  /// A dimension; [mu] for math units. Null (nothing read) when no number
  /// is there.
  TexLength? scanDimen({bool mu = false}) {
    final sign = _sign();
    final t = _peek();
    // A register or expression on its own.
    final q = _internal(t, mu: mu);
    if (q != null) {
      if (q is int) return _unit(sign * q.toDouble(), mu: mu, at: t);
      return _asLength(q).scale(sign.toDouble());
    }
    double? factor;
    if (t.kind == TokenKind.character &&
        (t.text == "'" || t.text == '"' || t.text == '`')) {
      factor = scanInt()?.toDouble();
    } else {
      factor = _decimal();
    }
    if (factor == null) {
      _report('missingNumber', 'Missing number, treated as zero', t.span);
      return null;
    }
    return _unit(sign * factor, mu: mu, at: t);
  }

  static const _units = [
    'pt', 'pc', 'in', 'bp', 'cm', 'mm', 'dd', 'cc', 'nd', 'nc', 'sp', //
    'em', 'ex', 'px',
  ];

  TexLength _unit(double factor, {required bool mu, required Token at}) {
    _skipSpaces();
    final t = _peek();
    final q = _internal(t, mu: mu);
    if (q != null) return _asLength(q).scale(factor);
    if (mu) {
      if (keyword('mu')) {
        _optionalSpace();
        return TexLength(mu: factor);
      }
    } else {
      keyword('true');
      for (final u in _units) {
        if (keyword(u)) {
          _optionalSpace();
          return TexLength.of(factor, LengthUnit.parse(u)!);
        }
      }
      // mu where a length is wanted: kept (the caller may complain).
      if (keyword('mu')) {
        _optionalSpace();
        return TexLength(mu: factor);
      }
    }
    _report(
      'invalidSize',
      'Illegal unit of measure (${mu ? 'mu' : 'pt'} inserted)',
      _peek().isEof ? at.span : _peek().span,
    );
    return mu ? TexLength(mu: factor) : TexLength(pt: factor);
  }

  /// Glue (`3pt plus 1fil minus 1pt`); [mu] for math glue.
  TexGlue? scanGlue({bool mu = false}) {
    final sign = _sign();
    final t = _peek();
    final q = _internal(t, mu: mu);
    if (q is TexGlue) return q.scale(sign.toDouble());
    TexLength? base;
    if (q != null) {
      base = q is int
          ? _unit(sign * q.toDouble(), mu: mu, at: t)
          : _asLength(q).scale(sign.toDouble());
    } else {
      final double? factor;
      if (t.kind == TokenKind.character &&
          (t.text == "'" || t.text == '"' || t.text == '`')) {
        factor = scanInt()?.toDouble();
      } else {
        factor = _decimal();
      }
      if (factor == null) {
        _report('missingNumber', 'Missing number, treated as zero', t.span);
        return null;
      }
      base = _unit(sign * factor, mu: mu, at: t);
    }
    var stretch = 0.0, shrink = 0.0;
    var stretchOrder = 0, shrinkOrder = 0;
    if (keyword('plus')) (stretch, stretchOrder) = _stretch(mu: mu);
    if (keyword('minus')) (shrink, shrinkOrder) = _stretch(mu: mu);
    return TexGlue(
      base,
      stretch: stretch,
      stretchOrder: stretchOrder,
      shrink: shrink,
      shrinkOrder: shrinkOrder,
    );
  }

  /// A stretch or shrink amount: a dimension or `fil`, `fill`, `filll`.
  (double, int) _stretch({required bool mu}) {
    final sign = _sign();
    final t = _peek();
    final q = _internal(t, mu: mu);
    double factor;
    if (q != null) {
      if (q is! int) {
        final l = _asLength(q).scale(sign.toDouble());
        return (mu ? l.mu : l.points, 0);
      }
      factor = q.toDouble();
    } else {
      factor = _decimal() ?? 1;
    }
    factor *= sign;
    if (keyword('fil')) {
      var order = 1;
      while (order < 3 && keyword('l')) {
        order++;
      }
      _optionalSpace();
      return (factor, order);
    }
    final l = _unit(factor, mu: mu, at: t);
    return (mu ? l.mu : l.points, 0);
  }

  // e-TeX expressions: `\numexpr 1+2*(3-4)/5\relax`.
  Object _expression(_ExprKind kind) {
    final v = _exprSum(kind);
    _skipSpaces();
    final t = _peek();
    if (t.isControl && t.text == r'\relax') e.pop();
    return v;
  }

  Object _exprSum(_ExprKind kind) {
    var v = _exprTerm(kind);
    while (true) {
      _skipSpaces();
      final t = _peek();
      if (_isChar(t, '+') || _isChar(t, '-')) {
        e.pop();
        final w = _exprTerm(kind);
        v = _add(v, w, t.text == '-' ? -1 : 1);
      } else {
        return v;
      }
    }
  }

  Object _exprTerm(_ExprKind kind) {
    var v = _exprFactor(kind);
    while (true) {
      _skipSpaces();
      final t = _peek();
      if (_isChar(t, '*') || _isChar(t, '/')) {
        e.pop();
        final f = _exprFactor(_ExprKind.number) as int;
        if (t.text == '*') {
          v = _mul(v, f.toDouble());
        } else if (f == 0) {
          _report('arithmeticOverflow', 'Arithmetic overflow', t.span);
        } else if (v is int) {
          // e-TeX rounds the quotient.
          v = (v / f).round();
        } else {
          v = _mul(v, 1 / f);
        }
      } else {
        return v;
      }
    }
  }

  Object _exprFactor(_ExprKind kind) {
    _skipSpaces();
    final t = _peek();
    if (_isChar(t, '(')) {
      e.pop();
      final v = _exprSum(kind);
      _skipSpaces();
      if (_isChar(_peek(), ')')) e.pop();
      return v;
    }
    if (_isChar(t, '-')) {
      e.pop();
      return _mul(_exprFactor(kind), -1);
    }
    return switch (kind) {
      _ExprKind.number => scanInt() ?? 0,
      _ExprKind.dimen => scanDimen() ?? TexLength.zero,
      _ExprKind.glue => scanGlue() ?? TexGlue.zero,
      _ExprKind.mu => scanGlue(mu: true) ?? TexGlue.zero,
    };
  }

  static Object _add(Object a, Object b, int sign) => switch ((a, b)) {
    (final int x, final int y) => x + sign * y,
    (final TexGlue x, _) => x + _asGlue(b).scale(sign.toDouble()),
    (_, final TexGlue y) => _asGlue(a) + y.scale(sign.toDouble()),
    _ => _asLength(a) + _asLength(b).scale(sign.toDouble()),
  };

  static Object _mul(Object a, double f) => switch (a) {
    final int x => (x * f).round(),
    final TexGlue g => g.scale(f),
    _ => _asLength(a).scale(f),
  };

  /// The register a designator names: `\count3`, `\dimen0` or a register's
  /// name. Null (with the token left) when [t] is not one.
  RegisterRef? register(Token t) {
    if (!t.isControl) return null;
    switch (t.text) {
      case r'\count' || r'\dimen' || r'\skip' || r'\muskip' || r'\toks':
        e.pop();
        return numberedRegister(t.text, scanInt() ?? 0);
    }
    final r = registerOf(e.macros, t.text);
    if (r != null) e.pop();
    return r;
  }

  /// A value for register [r] (after an optional `=`).
  Object? value(RegisterRef r) {
    _skipSpaces();
    if (_isChar(_peek(), '=')) {
      e.pop();
      _skipSpaces();
    }
    switch (r.kind) {
      case RegisterKind.count || RegisterKind.chardef:
      case RegisterKind.mathchardef:
        return scanInt();
      case RegisterKind.dimen:
        return scanDimen();
      case RegisterKind.skip:
        return scanGlue();
      case RegisterKind.muskip:
        return scanGlue(mu: true);
      case RegisterKind.toks:
        final t = _peek();
        if (t.isControl) {
          final other = register(t);
          if (other != null) return registerValue(e.macros, other);
        }
        final arg = e.readArgument();
        return arg.tokens;
    }
  }
}

enum _ExprKind { number, dimen, glue, mu }

/// `\count3` and the like.
RegisterRef numberedRegister(String command, int n) {
  final kind = switch (command) {
    r'\count' => RegisterKind.count,
    r'\dimen' => RegisterKind.dimen,
    r'\skip' => RegisterKind.skip,
    r'\muskip' => RegisterKind.muskip,
    _ => RegisterKind.toks,
  };
  return RegisterRef(kind, '${command.substring(1)}$n');
}

/// Reads `[=] value` for register [r] and assigns it; the parser calls this
/// when it meets a register (`\arraycolsep=2pt`), `\global` when it
/// precedes one.
void assignRegister(MacroExpander e, RegisterRef r, {bool global = false}) {
  if (r.kind == RegisterKind.chardef || r.kind == RegisterKind.mathchardef) {
    return;
  }
  final v = TexScanner(e).value(r);
  if (v != null) setRegister(e.macros, r, v, global: global);
  afterAssignment(e);
}

// ---------------------------------------------------------------------------
// Helpers

List<Token> _lex(String s, SourceSpan at) => [
  for (final t in Lexer(s).tokenize()) t.withSpan(at),
];

/// [s] as character tokens (TeX's catcode 12; spaces stay spaces).
List<Token> stringTokens(String s, SourceSpan at) => [
  for (final c in s.runes)
    c == 0x20
        ? Token(TokenKind.space, ' ', at)
        : Token(
            TokenKind.character,
            String.fromCharCode(c),
            at,
            // Special characters are just characters here.
            noexpand: const {
              0x7B, 0x7D, 0x24, 0x26, 0x23, 0x5E, 0x5F, 0x7E, 0x25, 0x5C, //
            }.contains(c),
          ),
];

String _tokensText(List<Token> tokens) {
  final b = StringBuffer();
  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    b.write(t.kind == TokenKind.space ? ' ' : t.text);
    if (t.kind == TokenKind.controlWord) b.write(' ');
  }
  return b.toString();
}

/// Reads a control-sequence argument: `\x` or `{\x}`.
Token? _csArgument(MacroExpander e) => e.readMacroName();

/// A braced (or single-token) argument's text, trimmed.
String _textArgument(MacroExpander e) =>
    e.readArgument().tokens.map((t) => t.text).join().trim();

/// Evaluates [tokens] with [scan] (pushed back, ended by a marker): what
/// `\setlength{\x}{2\jot}` does with its second argument.
T? scanTokens<T>(
  MacroExpander e,
  List<Token> tokens,
  SourceSpan at,
  T? Function(TexScanner s) scan, {
  bool boxDimensions = false,
}) {
  e.pushAll([...tokens, scanEnd(at)]);
  final s = TexScanner(e, boxDimensions: boxDimensions);
  final v = scan(s);
  // Whatever the scan left before the marker is not part of the value.
  var junk = false;
  while (true) {
    final t = e.popRaw();
    if (t.isEof || isScanEnd(t)) break;
    if (t.kind != TokenKind.space) junk = true;
  }
  if (junk) {
    e.report(
      Diagnostic(
        code: 'invalidSize',
        message: "Invalid value '${_tokensText(tokens).trim()}'",
        span: at,
      ),
    );
  }
  return v;
}

final Expando<List<Token>> _afterAssignment = Expando();

/// Inserts the token saved by `\afterassignment`, if any.
void afterAssignment(MacroExpander e) {
  final pending = _afterAssignment[e];
  if (pending == null || pending.isEmpty) return;
  _afterAssignment[e] = null;
  e.pushAll(pending);
}

// ---------------------------------------------------------------------------
// Conditionals

/// The open conditionals of an expander (how many), for `\else`, `\or`
/// and `\fi` with none open.
final Expando<List<bool>> _openConditionals = Expando();

List<bool> _open(MacroExpander e) => _openConditionals[e] ??= [];

/// Every conditional's definition, so skipped text can nest them (a
/// `\newif` conditional is `\let` to one of these).
final Set<MacroDefinition> _conditionals = Set.identity();

FunctionMacro _conditional(bool Function(MacroExpander e, Token call) test) {
  final m = FunctionMacro((e, call) => _branch(e, test(e, call)));
  _conditionals.add(m);
  _tests[m] = test;
  return m;
}

final Map<MacroDefinition, bool Function(MacroExpander, Token)> _tests =
    Map.identity();

List<Token> _branch(MacroExpander e, bool value) {
  if (value) {
    _open(e).add(true);
    return const [];
  }
  final end = _skip(e, stopAtElse: true);
  if (end == _End.elseBranch) _open(e).add(true);
  return const [];
}

enum _End { fi, elseBranch, or, eof }

/// Skips raw tokens to the matching `\fi` (or `\else` / `\or` at this
/// level when asked), nesting inner conditionals.
_End _skip(MacroExpander e, {bool stopAtElse = false, bool stopAtOr = false}) {
  var depth = 0;
  while (true) {
    final t = e.popRaw();
    if (t.isEof) return _End.eof;
    if (!t.isControl || t.noexpand) continue;
    final def = e.macros[t.text];
    if (def == null) continue;
    if (_conditionals.contains(def) || identical(def, _ifcase)) {
      depth++;
    } else if (identical(def, _fi)) {
      if (depth == 0) return _End.fi;
      depth--;
    } else if (depth == 0 && stopAtElse && identical(def, _else)) {
      return _End.elseBranch;
    } else if (depth == 0 && stopAtOr && identical(def, _or)) {
      return _End.or;
    }
  }
}

/// `\fi`: ends a conditional.
final FunctionMacro _fi = FunctionMacro((e, call) {
  final open = _open(e);
  if (open.isEmpty) {
    e.report(
      Diagnostic(
        code: 'extraFi',
        message: 'Extra ${call.text}',
        span: call.span,
        severity: Severity.warning,
      ),
    );
  } else {
    open.removeLast();
  }
  return const [];
});

List<Token> _endBranch(MacroExpander e, Token call) {
  final open = _open(e);
  if (open.isEmpty) {
    e.report(
      Diagnostic(
        code: 'extraElse',
        message: 'Extra ${call.text}',
        span: call.span,
        severity: Severity.warning,
      ),
    );
    return const [];
  }
  open.removeLast();
  _skip(e);
  return const [];
}

/// `\else` reached: the true branch is done; skip to `\fi`. (Not const:
/// `\else` and `\or` must be distinct objects.)
// ignore: prefer_const_constructors
final FunctionMacro _else = FunctionMacro(_endBranch);

/// `\or` reached: the chosen case is done; skip to `\fi`.
// ignore: prefer_const_constructors
final FunctionMacro _or = FunctionMacro(_endBranch);

final FunctionMacro _ifcase = FunctionMacro((e, call) {
  final n = TexScanner(e).scanInt() ?? 0;
  // Case n: after the n-th \or; none for a negative n (the \else).
  var k = n < 0 ? -1 : n;
  while (k != 0) {
    final end = _skip(e, stopAtElse: true, stopAtOr: true);
    if (end == _End.or) {
      if (k > 0) k--;
      continue;
    }
    if (end == _End.elseBranch) _open(e).add(true);
    return const [];
  }
  _open(e).add(true);
  return const [];
});

/// What [t] means, for `\ifx`.
Object? _meaning(MacroExpander e, Token t) {
  if (t.isControl || _isChar(t, '~')) {
    if (t.noexpand) return ('noexpand', t.text);
    final def = e.macros[t.text];
    if (def != null) {
      final char = _letChars[def];
      if (char != null) return ('char', char.kind, char.text);
      if (def is LetMacro) return ('let', def.token.kind, def.token.text);
      return def;
    }
    final r = registerOf(e.macros, t.text);
    if (r != null) return ('register', r.key);
    // An unexpandable command: means itself; undefined ones are equal.
    return e.isDefined(t.text) ? ('cs', t.text) : null;
  }
  return ('char', t.kind, t.text);
}

bool _sameMeaning(Object? a, Object? b) {
  if (identical(a, b) || a == b) return true;
  if (a is TokenMacro && b is TokenMacro) {
    if (a.numArgs != b.numArgs) return false;
    if ((a.optionalDefault == null) != (b.optionalDefault == null)) {
      return false;
    }
    final x = a.body, y = b.body;
    if (x.length != y.length) return false;
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) return false;
    }
    return true;
  }
  return false;
}

/// Macros made by `\let\x=c` with a character c: the character.
final Expando<Token> _letChars = Expando();

/// A `\let` to character [target]: a macro giving the character itself
/// (an implicit `{` still opens a group here).
MacroDefinition letCharacter(Token target) {
  final m = TokenMacro([target]);
  _letChars[m] = target;
  return m;
}

int _category(Token t) {
  if (t.isControl) return 16;
  if (t.kind == TokenKind.space) return 10;
  if (t.noexpand) return 12;
  return switch (t.text) {
    '{' => 1,
    '}' => 2,
    r'$' => 3,
    '&' => 4,
    '#' => 6,
    '^' => 7,
    '_' => 8,
    '~' => 13,
    _ =>
      t.text.length == 1 &&
              ((t.text.codeUnitAt(0) | 0x20) >= 0x61 &&
                  (t.text.codeUnitAt(0) | 0x20) <= 0x7A)
          ? 11
          : 12,
  };
}

/// Whether [name] has any meaning.
bool _defined(MacroExpander e, String name) =>
    e.macros[name] != null ||
    e.isDefined(name) ||
    registerOf(e.macros, name) != null;

/// Reads `…\endcsname` (expanding) and returns the name it spells.
String? _csnameText(MacroExpander e, Token call) {
  final b = StringBuffer(r'\');
  while (true) {
    final raw = e.peekRaw();
    if (raw.isEof) return null;
    if (raw.isControl && raw.text == r'\endcsname') {
      e.popRaw();
      return b.toString();
    }
    if (e.isExpandable(raw)) {
      e.expandOnce();
      continue;
    }
    final t = e.popRaw();
    // `\endcs` still being typed.
    if (t.kind == TokenKind.controlWord && e.isAtEnd(t)) return null;
    if (t.isControl) {
      e.report(
        Diagnostic(
          code: 'missingEndcsname',
          message: r'Missing \endcsname inserted',
          span: t.span,
        ),
      );
      e.push(t);
      return b.toString();
    }
    b.write(t.kind == TokenKind.space ? ' ' : t.text);
  }
}

final FunctionMacro _iffalse = _conditional((e, call) => false);
final FunctionMacro _iftrue = _conditional((e, call) => true);

/// The conditionals and the rest of TeX's programming primitives, as
/// macros.
final Map<String, MacroDefinition> texMacros = {
  r'\fi': _fi,
  r'\else': _else,
  r'\or': _or,
  r'\ifcase': _ifcase,
  r'\iftrue': _iftrue,
  r'\iffalse': _iffalse,
  r'\ifnum': _conditional((e, call) {
    final s = TexScanner(e);
    final a = s.scanInt() ?? 0;
    final rel = _relation(e, call);
    final b = s.scanInt() ?? 0;
    return switch (rel) {
      '<' => a < b,
      '>' => a > b,
      _ => a == b,
    };
  }),
  r'\ifdim': _conditional((e, call) {
    final s = TexScanner(e);
    final a = (s.scanDimen() ?? TexLength.zero).points;
    final rel = _relation(e, call);
    final b = (s.scanDimen() ?? TexLength.zero).points;
    const eps = 1 / 65536;
    return switch (rel) {
      '<' => a < b - eps,
      '>' => a > b + eps,
      _ => (a - b).abs() < eps,
    };
  }),
  r'\ifodd': _conditional((e, call) => (TexScanner(e).scanInt() ?? 0).isOdd),
  r'\ifmmode': _conditional((e, call) => e.mode == Mode.math),
  r'\ifhmode': _conditional((e, call) => e.mode == Mode.text),
  r'\ifvmode': _conditional((e, call) => false),
  r'\ifinner': _conditional((e, call) => false),
  r'\ifvoid': _conditional((e, call) {
    TexScanner(e).scanInt();
    return true;
  }),
  r'\ifx': _conditional((e, call) {
    final a = e.popRaw();
    final b = e.popRaw();
    return _sameMeaning(_meaning(e, a), _meaning(e, b));
  }),
  r'\if': _conditional((e, call) {
    final a = e.pop(), b = e.pop();
    if (a.isControl && b.isControl) return true;
    if (a.isControl || b.isControl) return false;
    return a.text == b.text;
  }),
  r'\ifcat': _conditional((e, call) {
    final a = e.pop(), b = e.pop();
    return _category(a) == _category(b);
  }),
  r'\ifdefined': _conditional((e, call) {
    final t = e.popRaw();
    if (t.isEof) return false;
    if (!t.isControl && !_isChar(t, '~')) return true;
    return _defined(e, t.text);
  }),
  r'\ifcsname': _conditional((e, call) {
    final name = _csnameText(e, call);
    return name != null && _defined(e, name);
  }),
  r'\unless': FunctionMacro((e, call) {
    final t = e.popRaw();
    final def = t.isControl ? e.macros[t.text] : null;
    final test = def == null ? null : _tests[def];
    if (test == null) {
      e.report(
        Diagnostic(
          code: 'invalidUnless',
          message: r'\unless must be followed by a conditional',
          span: t.span,
        ),
      );
      if (!t.isEof) e.push(t);
      return const [];
    }
    return _branch(e, !test(e, t));
  }),
  r'\newif': FunctionMacro((e, call) {
    final name = e.popRaw();
    if (!name.isControl || !name.text.startsWith(r'\if')) {
      e.report(
        Diagnostic(
          code: 'invalidDefinition',
          message: r'\newif needs a name starting with \if',
          span: name.span,
        ),
      );
      return const [];
    }
    final base = name.text.substring(3);
    e.macros.set(name.text, _iffalse, global: true);
    final at = call.span;
    e.macros.set(
      '\\${base}true',
      TokenMacro(_lex('\\let${name.text}\\iftrue', at)),
      global: true,
    );
    e.macros.set(
      '\\${base}false',
      TokenMacro(_lex('\\let${name.text}\\iffalse', at)),
      global: true,
    );
    return const [];
  }),

  // ---- Names and strings -------------------------------------------------
  r'\csname': FunctionMacro((e, call) {
    final name = _csnameText(e, call);
    if (name == null) return const [];
    // An undefined name made this way means \relax (TeX rule).
    if (!_defined(e, name)) {
      e.macros.set(
        name,
        LetMacro(Token(TokenKind.controlWord, r'\relax', call.span)),
      );
    }
    return [Token(TokenKind.controlWord, name, call.span)];
  }),
  r'\endcsname': FunctionMacro((e, call) {
    e.report(
      Diagnostic(
        code: 'extraEndcsname',
        message: r'Extra \endcsname',
        span: call.span,
      ),
    );
    return const [];
  }),
  r'\string': FunctionMacro((e, call) {
    final t = e.popRaw();
    if (t.isEof) return const [];
    return stringTokens(t.kind == TokenKind.space ? ' ' : t.text, t.span);
  }),
  r'\detokenize': FunctionMacro((e, call) {
    final arg = e.readArgument();
    return stringTokens(_tokensText(arg.tokens), call.span);
  }),
  r'\unexpanded': FunctionMacro((e, call) {
    final arg = e.readArgument();
    if (!inExpandedDefinition) return arg.tokens;
    return [for (final t in arg.tokens) e.isExpandable(t) ? t.asNoexpand() : t];
  }),
  r'\number': FunctionMacro((e, call) {
    final n = TexScanner(e).scanInt() ?? 0;
    return stringTokens('$n', call.span);
  }),
  r'\romannumeral': FunctionMacro((e, call) {
    final n = TexScanner(e).scanInt() ?? 0;
    return stringTokens(romanNumeral(n), call.span);
  }),
  r'\the': const FunctionMacro(_the),
  r'\showthe': FunctionMacro((e, call) {
    _the(e, call);
    return const [];
  }),
  r'\uppercase': FunctionMacro(
    (e, call) => _changeCase(e.readArgument().tokens, upper: true),
  ),
  r'\lowercase': FunctionMacro(
    (e, call) => _changeCase(e.readArgument().tokens, upper: false),
  ),
  r'\MakeUppercase': FunctionMacro(
    (e, call) => _changeCase(e.readArgument().tokens, upper: true),
  ),
  r'\MakeLowercase': FunctionMacro(
    (e, call) => _changeCase(e.readArgument().tokens, upper: false),
  ),

  // ---- Prefixes and assignments that do nothing here ---------------------
  r'\long': TokenMacro(const []),
  r'\outer': TokenMacro(const []),
  r'\protected': TokenMacro(const []),
  r'\afterassignment': FunctionMacro((e, call) {
    final t = e.popRaw();
    if (!t.isEof) _afterAssignment[e] = [t];
    return const [];
  }),
  // Inserting after the group ends is not supported: dropped.
  r'\aftergroup': FunctionMacro((e, call) {
    e.popRaw();
    return const [];
  }),
  r'\ignorespaces': FunctionMacro((e, call) {
    e.skipSpaces();
    return const [];
  }),
  // Category and other codes: the lexer's categories are fixed; the
  // assignment is read and has no effect.
  for (final name in const [
    r'\catcode', r'\mathcode', r'\lccode', r'\uccode', r'\sfcode', //
    r'\delcode',
  ])
    name: FunctionMacro((e, call) {
      final s = TexScanner(e);
      s.scanInt();
      s.value(const RegisterRef(RegisterKind.count, ''));
      return const [];
    }),

  // ---- Registers -----------------------------------------------------------
  for (final (name, kind) in const [
    (r'\newcount', RegisterKind.count),
    (r'\newdimen', RegisterKind.dimen),
    (r'\newskip', RegisterKind.skip),
    (r'\newmuskip', RegisterKind.muskip),
    (r'\newtoks', RegisterKind.toks),
    (r'\newlength', RegisterKind.skip),
  ])
    name: FunctionMacro((e, call) {
      final cs = _csArgument(e);
      if (cs == null) return const [];
      if (name == r'\newlength' && registerOf(e.macros, cs.text) != null) {
        e.report(
          Diagnostic(
            code: 'redefinition',
            message: '${cs.text} is already defined',
            span: cs.span,
            severity: Severity.warning,
          ),
        );
      }
      bindRegister(e.macros, cs.text, RegisterRef(kind, cs.text));
      return const [];
    }),
  for (final (name, kind) in const [
    (r'\countdef', RegisterKind.count),
    (r'\dimendef', RegisterKind.dimen),
    (r'\skipdef', RegisterKind.skip),
    (r'\muskipdef', RegisterKind.muskip),
    (r'\toksdef', RegisterKind.toks),
    (r'\chardef', RegisterKind.chardef),
    (r'\mathchardef', RegisterKind.mathchardef),
  ])
    name: FunctionMacro((e, call) {
      final cs = e.popRaw();
      if (!cs.isControl) return const [];
      final s = TexScanner(e);
      s._skipSpaces();
      if (_isChar(s._peek(), '=')) e.pop();
      final n = s.scanInt() ?? 0;
      final RegisterRef r;
      if (kind == RegisterKind.chardef || kind == RegisterKind.mathchardef) {
        r = RegisterRef(kind, 'const${cs.text}', n);
      } else {
        r = numberedRegister(switch (kind) {
          RegisterKind.count => r'\count',
          RegisterKind.dimen => r'\dimen',
          RegisterKind.skip => r'\skip',
          RegisterKind.muskip => r'\muskip',
          _ => r'\toks',
        }, n);
      }
      bindRegister(e.macros, cs.text, r);
      afterAssignment(e);
      return const [];
    }),
  for (final op in const [r'\advance', r'\multiply', r'\divide'])
    op: FunctionMacro((e, call) => _arithmetic(e, call, global: false)),
  r'\setlength': FunctionMacro((e, call) => _setLength(e, call, add: false)),
  r'\addtolength': FunctionMacro((e, call) => _setLength(e, call, add: true)),
  for (final which in const [
    r'\settowidth', r'\settoheight', r'\settodepth', r'\settototalheight', //
  ])
    which: FunctionMacro((e, call) {
      final cs = _csArgument(e);
      final text = e.readArgument().tokens;
      final r = cs == null ? null : registerOf(e.macros, cs.text);
      if (r == null || e.hitEndOfInput) return const [];
      final v = _estimate(text, which);
      setRegister(e.macros, r, r.kind == RegisterKind.skip ? TexGlue(v) : v);
      return const [];
    }),
  // LaTeX's \stretch{n}: n fill.
  r'\stretch': TokenMacro.parse(r'0pt plus #1fill', numArgs: 1),
  r'\@plus': TokenMacro.parse('plus'),
  r'\@minus': TokenMacro.parse('minus'),

  // ---- Counters --------------------------------------------------------------
  r'\newcounter': FunctionMacro((e, call) {
    final name = _textArgument(e);
    final within = e.readOptionalArgument();
    if (name.isEmpty) return const [];
    final cs = '\\c@$name';
    if (registerOf(e.macros, cs) != null) {
      e.report(
        Diagnostic(
          code: 'redefinition',
          message: "Counter '$name' already defined",
          span: call.span,
          severity: Severity.warning,
        ),
      );
    }
    bindRegister(e.macros, cs, RegisterRef(RegisterKind.count, 'c@$name'));
    e.macros.set(
      '\\the$name',
      TokenMacro(_lex('\\arabic{$name}', call.span)),
      global: true,
    );
    if (within != null) {
      _addReset(e.macros, within.tokens.map((t) => t.text).join().trim(), name);
    }
    return const [];
  }),
  r'\setcounter': FunctionMacro((e, call) => _counter(e, call, _Set.set)),
  r'\addtocounter': FunctionMacro((e, call) => _counter(e, call, _Set.add)),
  r'\stepcounter': FunctionMacro((e, call) => _counter(e, call, _Set.step)),
  r'\refstepcounter': FunctionMacro((e, call) => _counter(e, call, _Set.step)),
  r'\value': FunctionMacro((e, call) {
    final name = _textArgument(e);
    final cs = '\\c@$name';
    if (e.hitEndOfInput) return const [];
    if (registerOf(e.macros, cs) == null) {
      _noCounter(e, call, name);
      return stringTokens('0', call.span);
    }
    return [Token(TokenKind.controlWord, cs, call.span)];
  }),
  for (final style in const [
    'arabic', 'roman', 'Roman', 'alph', 'Alph', 'fnsymbol', //
  ])
    '\\$style': FunctionMacro((e, call) {
      final name = _textArgument(e);
      final r = registerOf(e.macros, '\\c@$name');
      if (e.hitEndOfInput) return const [];
      if (r == null) {
        _noCounter(e, call, name);
        return const [];
      }
      final n = _asInt(registerValue(e.macros, r));
      return formatCounter(n, style, call.span, inMath: e.mode == Mode.math);
    }),
  r'\numberwithin': FunctionMacro((e, call) {
    final format = e.readOptionalArgument();
    final name = _textArgument(e);
    final within = _textArgument(e);
    if (e.hitEndOfInput) return const [];
    final style = format == null
        ? r'\arabic'
        : format.tokens.map((t) => t.text).join().trim();
    _addReset(e.macros, within, name);
    e.macros.set(
      '\\the$name',
      TokenMacro(_lex('\\the$within.$style{$name}', call.span)),
      global: true,
    );
    if (name == 'equation') e.macros.setState('eqUser', true, global: true);
    return const [];
  }),
  // The counters' representations.
  r'\theequation': TokenMacro.parse(r'\arabic{equation}'),
  r'\thepage': TokenMacro.parse(r'\arabic{page}'),
  r'\thepart': TokenMacro.parse(r'\Roman{part}'),
  r'\thechapter': TokenMacro.parse(r'\arabic{chapter}'),
  r'\thesection': TokenMacro.parse(r'\arabic{section}'),
  r'\thesubsection': TokenMacro.parse(r'\thesection.\arabic{subsection}'),
  r'\thesubsubsection': TokenMacro.parse(
    r'\thesubsection.\arabic{subsubsection}',
  ),
  r'\theparagraph': TokenMacro.parse(r'\thesubsubsection.\arabic{paragraph}'),
  r'\thesubparagraph': TokenMacro.parse(r'\theparagraph.\arabic{subparagraph}'),
  r'\thefigure': TokenMacro.parse(r'\arabic{figure}'),
  r'\thetable': TokenMacro.parse(r'\arabic{table}'),
  r'\thefootnote': TokenMacro.parse(r'\arabic{footnote}'),
  r'\thempfootnote': TokenMacro.parse(r'\alph{mpfootnote}'),
  r'\theenumi': TokenMacro.parse(r'\arabic{enumi}'),
  r'\theenumii': TokenMacro.parse(r'\alph{enumii}'),
  r'\theenumiii': TokenMacro.parse(r'\roman{enumiii}'),
  r'\theenumiv': TokenMacro.parse(r'\Alph{enumiv}'),

  // ---- plain.tex -------------------------------------------------------------
  r'\loop': TokenMacro.parse(
    r'\def\body{#1}\iterate',
    numArgs: 1,
    delimiters: [
      [],
      const [Token(TokenKind.controlWord, r'\repeat', SourceSpan.empty(0))],
    ],
  ),
  r'\iterate': TokenMacro.parse(
    r'\body \let\next\iterate \else\let\next\relax\fi \next',
  ),
  r'\repeat': _fi,
  r'\mathpalette': TokenMacro.parse(
    r'\mathchoice{#1\displaystyle{#2}}{#1\textstyle{#2}}'
    r'{#1\scriptstyle{#2}}{#1\scriptscriptstyle{#2}}',
  ),
};

/// Whether the next token is the end of input, or a control word at the
/// very end that is not a register (it may still grow into one).
bool _cutOff(MacroExpander e) {
  final raw = e.peekRaw();
  if (raw.isEof) return true;
  return raw.kind == TokenKind.controlWord &&
      e.isAtEnd(raw) &&
      registerOf(e.macros, raw.text) == null &&
      !const {
        r'\count', r'\dimen', r'\skip', r'\muskip', r'\toks', //
        r'\numexpr', r'\dimexpr', r'\glueexpr', r'\muexpr',
      }.contains(raw.text);
}

/// Whether `\edef`'s body is being expanded (`\unexpanded` keeps its
/// tokens from expanding then). Set by the definition code.
bool inExpandedDefinition = false;

String _relation(MacroExpander e, Token call) {
  e.skipSpaces();
  final t = e.peek();
  if (t.kind == TokenKind.character && const {'<', '=', '>'}.contains(t.text)) {
    e.pop();
    return t.text;
  }
  if (t.isEof) return '=';
  e.report(
    Diagnostic(
      code: 'missingRelation',
      message: 'Missing = inserted for ${call.text}',
      span: t.span,
    ),
  );
  return '=';
}

List<Token> _the(MacroExpander e, Token call) {
  // At the end of input: perhaps \theta still being typed.
  if (_cutOff(e)) return const [];
  final t = e.peek();
  final s = TexScanner(e);
  final r = s.register(t);
  final Object? v;
  RegisterKind? kind = r?.kind;
  if (r != null) {
    v = registerValue(e.macros, r);
  } else {
    v = s._internal(t, mu: false);
    kind = switch (v) {
      int() => RegisterKind.count,
      TexLength() => RegisterKind.dimen,
      TexGlue() => RegisterKind.skip,
      _ => null,
    };
  }
  if (v == null) {
    e.report(
      Diagnostic(
        code: 'invalidThe',
        message: "You can't use ${t.isEof ? 'the end' : t.text} after \\the",
        span: t.span,
      ),
    );
    return const [];
  }
  if (v is List<Token>) return v;
  final text = switch (kind) {
    RegisterKind.dimen => _asLength(v).toTex(),
    RegisterKind.skip => _asGlue(v).toTex(),
    RegisterKind.muskip => _asGlue(v).toTex(mu: true),
    _ => '${_asInt(v)}',
  };
  return stringTokens(text, call.span);
}

List<Token> _changeCase(List<Token> tokens, {required bool upper}) => [
  for (final t in tokens)
    t.kind == TokenKind.character && !t.noexpand
        ? Token(
            t.kind,
            upper ? t.text.toUpperCase() : t.text.toLowerCase(),
            t.span,
          )
        : t,
];

/// Whether a register value is past TeX's limits: an integer past
/// 2³¹−1 either way, or a length (a glue's natural length) of
/// `\maxdimen` (16383.99999pt) or more.
bool _overflows(Object v) => switch (v) {
  final int i => i.abs() > 0x7FFFFFFF,
  final TexLength l => l.points.abs() >= 16384,
  final TexGlue g => g.base.points.abs() >= 16384,
  _ => false,
};

/// `\advance`, `\multiply`, `\divide`.
List<Token> _arithmetic(MacroExpander e, Token call, {required bool global}) {
  final s = TexScanner(e);
  e.skipRawSpaces();
  // At the end of input (perhaps \divideontimes still being typed).
  if (_cutOff(e)) return const [];
  e.skipSpaces();
  final t = e.peek();
  final r = s.register(t);
  if (r == null) {
    e.report(
      Diagnostic(
        code: 'invalidRegister',
        message: "You can't use ${t.text} after ${call.text}",
        span: t.span,
      ),
    );
    return const [];
  }
  s.keyword('by');
  final old = registerValue(e.macros, r);
  Object? result;
  if (call.text == r'\advance') {
    final add = switch (r.kind) {
      RegisterKind.dimen => s.scanDimen(),
      RegisterKind.skip => s.scanGlue(),
      RegisterKind.muskip => s.scanGlue(mu: true),
      _ => s.scanInt(),
    };
    if (add != null) result = TexScanner._add(old, add, 1);
  } else {
    final n = s.scanInt();
    if (n != null) {
      if (call.text == r'\multiply') {
        result = TexScanner._mul(old, n.toDouble());
      } else if (n == 0) {
        e.report(
          Diagnostic(
            code: 'arithmeticOverflow',
            message: 'Arithmetic overflow',
            span: call.span,
          ),
        );
      } else {
        // TeX truncates towards zero.
        result = old is int ? old ~/ n : TexScanner._mul(old, 1 / n);
      }
    }
  }
  if (result != null && _overflows(result)) {
    // TeX leaves the register as it was.
    e.report(
      Diagnostic(
        code: 'arithmeticOverflow',
        message: 'Arithmetic overflow',
        span: call.span,
      ),
    );
    result = null;
  }
  if (result != null) {
    if (r.kind == RegisterKind.skip || r.kind == RegisterKind.muskip) {
      result = _asGlue(result);
    } else if (r.kind == RegisterKind.dimen) {
      result = _asLength(result);
    }
    setRegister(e.macros, r, result, global: global);
  }
  afterAssignment(e);
  return const [];
}

/// The `\global` forms of the register commands, for `\global\advance`.
List<Token> globalRegisterCommand(MacroExpander e, Token next) {
  switch (next.text) {
    case r'\advance' || r'\multiply' || r'\divide':
      return _arithmetic(e, next, global: true);
  }
  final s = TexScanner(e);
  e.push(next);
  final r = s.register(next);
  if (r == null) {
    e.popRaw();
    return const [];
  }
  assignRegister(e, r, global: true);
  return const [];
}

/// Whether [name] is a command `\global` may precede besides definitions.
bool isRegisterCommand(MacroTable m, String name) =>
    const {
      r'\advance', r'\multiply', r'\divide', r'\count', r'\dimen', //
      r'\skip', r'\muskip', r'\toks',
    }.contains(name) ||
    registerOf(m, name) != null;

List<Token> _setLength(MacroExpander e, Token call, {required bool add}) {
  final cs = _csArgument(e);
  final value = e.readArgument();
  if (cs == null || e.hitEndOfInput) return const [];
  final r = registerOf(e.macros, cs.text);
  if (r == null) {
    e.report(
      Diagnostic(
        code: 'undefinedLength',
        message: '${cs.text} is not a length; define it with \\newlength',
        span: cs.span,
      ),
    );
    return const [];
  }
  final at = SourceSpan(call.span.start, math.max(call.span.end, value.end));
  final Object? v = scanTokens(e, value.tokens, at, (s) {
    return switch (r.kind) {
      RegisterKind.skip => s.scanGlue(),
      RegisterKind.muskip => s.scanGlue(mu: true),
      RegisterKind.dimen => s.scanDimen(),
      _ => s.scanInt(),
    };
  });
  if (v == null) return const [];
  setRegister(
    e.macros,
    r,
    add ? TexScanner._add(registerValue(e.macros, r), v, 1) : v,
  );
  afterAssignment(e);
  return const [];
}

/// A rough size of typeset [tokens] for `\settowidth` and its kin: about
/// half an em per character.
TexLength _estimate(List<Token> tokens, String which) {
  var chars = 0;
  for (final t in tokens) {
    if (t.kind == TokenKind.character &&
        !const {'{', '}', '^', '_', r'$'}.contains(t.text)) {
      chars++;
    } else if (t.kind == TokenKind.space) {
      chars++;
    }
  }
  return switch (which) {
    r'\settowidth' => TexLength(em: 0.5 * chars),
    r'\settoheight' => const TexLength(em: 0.7),
    r'\settodepth' => const TexLength(em: 0.2),
    _ => const TexLength(em: 0.9),
  };
}

enum _Set { set, add, step }

void _noCounter(MacroExpander e, Token call, String name) => e.report(
  Diagnostic(
    code: 'undefinedCounter',
    message: "No counter '$name' defined",
    span: call.span,
  ),
);

List<Token> _counter(MacroExpander e, Token call, _Set op) {
  final name = _textArgument(e);
  final arg = op == _Set.step ? null : e.readArgument();
  if (e.hitEndOfInput) return const [];
  final r = registerOf(e.macros, '\\c@$name');
  if (r == null) {
    if (name.isNotEmpty) _noCounter(e, call, name);
    return const [];
  }
  final old = _asInt(registerValue(e.macros, r));
  int value;
  if (op == _Set.step) {
    value = old + 1;
  } else {
    final n = scanTokens(e, arg!.tokens, call.span, (s) => s.scanInt()) ?? 0;
    value = op == _Set.set ? n : old + n;
  }
  // LaTeX's counter commands are global.
  setRegister(e.macros, r, value, global: true);
  if (op == _Set.step) _resetWithin(e.macros, name, 0);
  return const [];
}

void _addReset(MacroTable m, String within, String counter) {
  final key = 'cl:$within';
  final list = [
    ...(m.state(key) as List<String>? ?? _builtinCounters[within] ?? const []),
  ];
  if (!list.contains(counter)) list.add(counter);
  m.setState(key, list, global: true);
}

void _resetWithin(MacroTable m, String counter, int depth) {
  if (depth > 16) return;
  final list =
      (m.hasState ? m.state('cl:$counter') as List<String>? : null) ??
      _builtinCounters[counter] ??
      const [];
  for (final c in list) {
    final r = registerOf(m, '\\c@$c');
    if (r == null) continue;
    setRegister(m, r, 0, global: true);
    _resetWithin(m, c, depth + 1);
  }
}

/// [n] as LaTeX's `\arabic`, `\roman`, `\Roman`, `\alph`, `\Alph` or
/// `\fnsymbol` writes it.
List<Token> formatCounter(
  int n,
  String style,
  SourceSpan at, {
  bool inMath = false,
}) {
  switch (style) {
    case 'roman':
      return stringTokens(romanNumeral(n), at);
    case 'Roman':
      return stringTokens(romanNumeral(n).toUpperCase(), at);
    case 'alph' || 'Alph':
      final s = n >= 1 && n <= 26 ? String.fromCharCode(0x60 + n) : '';
      return stringTokens(style == 'Alph' ? s.toUpperCase() : s, at);
    case 'fnsymbol':
      const symbols = [
        ('*', r'\ast'),
        ('†', r'\dagger'),
        ('‡', r'\ddagger'),
        ('§', r'\S'),
        ('¶', r'\P'),
        ('‖', r'\|'),
        ('**', r'\ast\ast'),
        ('††', r'\dagger\dagger'),
        ('‡‡', r'\ddagger\ddagger'),
      ];
      if (n < 1 || n > symbols.length) return const [];
      final (text, command) = symbols[n - 1];
      return inMath ? _lex(command, at) : stringTokens(text, at);
  }
  return stringTokens('$n', at);
}

/// Lower-case roman numerals; empty for zero and below, as TeX.
String romanNumeral(int n) {
  if (n <= 0) return '';
  const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
  const digits = [
    'm', 'cm', 'd', 'cd', 'c', 'xc', 'l', 'xl', 'x', 'ix', 'v', 'iv', 'i', //
  ];
  final b = StringBuffer();
  var k = math.min(n, 100000);
  for (var i = 0; i < values.length; i++) {
    while (k >= values[i]) {
      b.write(digits[i]);
      k -= values[i];
    }
  }
  return b.toString();
}
