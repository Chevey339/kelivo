import 'dart:math' as math;

import '../../ast/values.dart';
import '../../diagnostics.dart';
import '../../lexer/lexer.dart';
import '../../lexer/token.dart';
import '../../options.dart';
import '../../source/span.dart';
import '../expander.dart';
import '../macro.dart';
import '../../parser/parser.dart' show parseDimension;
import '../../symbols/colors.dart';
import '../../symbols/accents.dart' show extensibleArrowChars;
import '../../symbols/symbols.dart' show mathSymbols, unicodeMathUpright;
import 'mhchem.dart';
import 'siunitx.dart';

part 'derivative.dart';
part 'diffcoeff.dart';
part 'more_packages.dart';
part 'packages.dart';
part 'physics.dart';

/// The macros [extensions] add, cached per set.
Map<String, MacroDefinition> extensionMacros(
  Set<LatexExtension> extensions, {
  PhysicsOptions physics = const PhysicsOptions(),
}) {
  final key =
      '${LatexExtension.values.where(extensions.contains).map((e) => e.name).join(',')}'
      ';${physics.trig},${physics.italicDiff},${physics.arrowDel}';
  return _cache[key] ??= fixedMacros({
    if (extensions.contains(LatexExtension.mhchem)) ..._mhchem,
    if (extensions.contains(LatexExtension.siunitx)) ..._siunitx,
    // Physics last: its \qty wins over siunitx's, as in LaTeX when the
    // physics package is loaded after siunitx.
    if (extensions.contains(LatexExtension.physics)) ..._physicsFor(physics),
  });
}

final Map<String, Map<String, MacroDefinition>> _cache = {};

/// Commands of common packages that documents use without thinking of the
/// package: physics' `\abs`, `\norm`, `\dv`…, xfrac/nicefrac, esvect,
/// gensymb, bbm/dsfont, mismath and other operator packages. Every entry
/// is a command a TeX Live package defines, with that package's meaning
/// (checked against texmf-dist, 2026-10-02). They apply only where nothing else gives the name a meaning
/// ([MacroTable.fallbacks]):
/// enabling [LatexExtension.physics] replaces them with the full package,
/// and a user's `\newcommand` wins without a warning.
final Map<String, MacroDefinition> fallbackMacros = {
  ..._packageMacros,
  // physics, except what clashes with LaTeX (\div, \Re, \Im), with
  // siunitx (\qty) or with braket (\bra, \ket, \braket).
  for (final MapEntry(:key, :value) in _physics.entries)
    if (!_physicsClashes.contains(key)) key: value,
  // commath's sized \abs, \norm, \eval and the derivative package's
  // commands, over physics' (each falls back to physics' syntax).
  ..._overPhysicsFallbacks,
  ..._derivativeMacros,
  // Operator names, as the packages that define them typeset them.
  for (final (name, text) in const [
    // mismath
    ('sgn', 'sgn'), ('lcm', 'lcm'), ('Var', 'Var'), ('Cov', 'Cov'),
    ('adj', 'adj'), ('Aut', 'Aut'), ('End', 'End'), ('id', 'id'),
    ('im', 'im'),
    ('arsinh', 'arsinh'), ('arcosh', 'arcosh'), ('artanh', 'artanh'),
    // nchairx, cora-macs
    ('sign', 'sign'),
    // statex, econometrics, nchairx…
    ('diag', 'diag'), ('supp', 'supp'), ('Hom', 'Hom'),
    // \DeclareMathOperator{\Span}{span} (mathsemantics, nchairx)
    ('Span', 'span'),
    // math-operator, physics-patch, nwejm
    ('arcsinh', 'arcsinh'), ('arccosh', 'arccosh'), ('arctanh', 'arctanh'),
    // randexam: \DeclareMathOperator{\Corr}{\rho}
    ('Corr', r'\rho'),
  ])
    '\\$name': TokenMacro.parse('\\operatorname{$text}'),
  // mismath: expectation (its default single-letter macros) and the floor
  // of its argument.
  r'\E': TokenMacro.parse(r'\operatorname{E}'),
  r'\floor': TokenMacro.parse(r'{\left\lfloor #1\right\rfloor}', numArgs: 1),
  // beilstein, lwarp's siunitx support.
  r'\percent': TokenMacro.parse(r'\%'),
  // xfrac, nicefrac: a slanted fraction, numerator up, denominator down.
  // xfrac's \sfrac[instance]{num}[separator]{denominator}: the instance
  // (a template choice) changes nothing here.
  r'\sfrac': _xparse(
    'o m o m',
    (a) => [
      r'\mathord{{}^{',
      a[1],
      r'}\mkern-2mu',
      if (a.has(2)) ...['{', a[2], '}'] else '/',
      r'\mkern-1mu{}_{',
      a[3],
      '}}',
    ],
  ),
  // nicefrac's \nicefrac[font command]{num}{denominator}: the font
  // command applies to both.
  r'\nicefrac': _xparse('o m m', (a) {
    final font = a.arg(0);
    List<Object> part(MacroArgument m) =>
        font == null ? [m] : [font, '{', m, '}'];
    return [
      r'\mathord{{}^{',
      ...part(a[1]),
      r'}\mkern-2mu/\mkern-1mu{}_{',
      ...part(a[2]),
      '}}',
    ];
  }),
  // esvect, yhmath, arcs: vector arrows and arcs over letters. esvect's
  // \vv*{e}{r}: the arrow over e only, r its subscript.
  r'\vv': FunctionMacro((e, call) {
    final star = _star(e);
    final a = e.readArgument();
    if (!star || a.incomplete) {
      return _out(call, a.end, [r'\overrightarrow{', a, '}']);
    }
    final b = e.readArgument();
    return _out(call, b.end, [
      r'\overrightarrow{',
      a,
      r'}_{\mkern-1mu ',
      b,
      '}',
    ]);
  }),
  r'\wideparen': TokenMacro.parse(r'\overparen{#1}', numArgs: 1),
  r'\overarc': TokenMacro.parse(r'\overparen{#1}', numArgs: 1),
  // gensymb.
  r'\celsius': TokenMacro.parse(r'\degree\mathrm{C}'),
  r'\perthousand': TokenMacro.parse(r'\text{‰}'),
  r'\micro': TokenMacro.parse(r'\mathrm{\mu}'),
  r'\ohm': TokenMacro.parse(r'\Omega'),
  // amsthm's end-of-proof mark.
  r'\qed': TokenMacro.parse(r'\quad\square'),
  r'\qedsymbol': TokenMacro.parse(r'\square'),
  // unicode-math's upright letters, and upgreek's.
  for (final MapEntry(:key, :value) in unicodeMathUpright.entries)
    key: TokenMacro.parse('\\mathrm{$value}'),
  for (final g in const [
    'alpha', 'beta', 'gamma', 'delta', 'epsilon', 'varepsilon', 'zeta', //
    'eta', 'theta', 'vartheta', 'iota', 'kappa', 'lambda', 'mu', 'nu', 'xi',
    'pi', 'varpi', 'rho', 'varrho', 'sigma', 'varsigma', 'tau', 'upsilon',
    'phi', 'varphi', 'chi', 'psi', 'omega',
  ])
    '\\up$g': TokenMacro.parse('\\mathrm{\\$g}'),
  for (final g in const [
    'Gamma', 'Delta', 'Theta', 'Lambda', 'Xi', 'Pi', 'Sigma', 'Upsilon', //
    'Phi', 'Psi', 'Omega',
  ])
    '\\Up${g.substring(0, 1).toLowerCase()}${g.substring(1)}': TokenMacro.parse(
      '\\mathrm{\\$g}',
    ),
  // bbm, dsfont: blackboard bold, including the indicator 𝟙.
  r'\mathbbm': TokenMacro.parse(r'\mathbb{#1}', numArgs: 1),
  r'\mathds': TokenMacro.parse(r'\mathbb{#1}', numArgs: 1),
  // bbm's sans-serif and typewriter blackboard letters: Unicode has one
  // double-struck alphabet.
  r'\mathbbmss': TokenMacro.parse(r'\mathbb{#1}', numArgs: 1),
  r'\mathbbmtt': TokenMacro.parse(r'\mathbb{#1}', numArgs: 1),
  // bm: \bmdefine\bA{A} and \DeclareBoldMathCommand[version]\bA{A} make
  // \bA mean \bm{A}.
  r'\bmdefine': _boldMathCommand(version: false),
  r'\DeclareBoldMathCommand': _boldMathCommand(version: true),
};

/// bm's `\bmdefine{\name}{math}` and `\DeclareBoldMathCommand`.
FunctionMacro _boldMathCommand({required bool version}) =>
    FunctionMacro((e, call) {
      if (version) e.readOptionalArgument();
      final name = e.readArgument();
      final body = e.readArgument();
      final control = name.tokens.where((t) => t.isControl).firstOrNull;
      if (control == null || body.incomplete) return const [];
      e.macros.set(
        control.text,
        TokenMacro([
          ..._lexed(r'\bm{').where((t) => !t.isEof),
          ...body.tokens,
          ..._lexed('}').where((t) => !t.isEof),
        ]),
      );
      return const [];
    });

/// The colour `\definecolor` (or `\colorlet`, `\providecolor`) gave
/// [name] in [macros], or null. Kept as xcolor keeps it, in the macro
/// `\color@name` (which cannot be typed: `@` is not a letter), so it is
/// local to the group it was defined in.
LatexColor? definedColor(MacroTable macros, String name) {
  final m = macros['\\color@${name.trim()}'];
  if (m is! TokenMacro) return null;
  return parseColor(m.body.map((t) => t.text).join());
}

/// `\definecolor[type]{name}{model}{spec}`, `\providecolor` (only when
/// [name] is new) and `\colorlet[type]{name}[model]{colour}`.
FunctionMacro _defineColor({bool provide = false, bool let = false}) =>
    FunctionMacro((e, call) {
      e.readOptionalArgument();
      final nameArg = e.readArgument();
      final name = _text(nameArg.tokens).trim();
      // \colorlet's optional model converts the colour; nothing to do.
      if (let) e.readOptionalArgument();
      final model = let ? '' : _text(e.readArgument().tokens).trim();
      final specArg = e.readArgument();
      if (specArg.incomplete || name.isEmpty) return const [];
      final spec = _text(specArg.tokens).trim();
      LatexColor? defined(String n) => definedColor(e.macros, n);
      final color = model.isEmpty
          ? parseColor(spec, defined: defined)
          : parseModelColor(model, spec, defined: defined);
      final span = SourceSpan(call.span.start, specArg.end);
      if (color == null) {
        e.report(
          Diagnostic(
            code: 'invalidColor',
            message: "Invalid colour '$spec'",
            span: span,
          ),
        );
        return const [];
      }
      final key = '\\color@$name';
      if (provide &&
          (e.macros[key] != null ||
              parseColor(name, defined: defined) != null)) {
        return const [];
      }
      // As `rrggbbaa` hex: a `#` would be a macro parameter.
      final hex = ((color.argb & 0xFFFFFF) << 8 | color.alpha)
          .toRadixString(16)
          .padLeft(8, '0');
      e.macros.set(key, TokenMacro.parse(hex));
      return const [];
    });

const _physicsClashes = {
  r'\div',
  r'\Re',
  r'\Im',
  r'\qty',
  r'\bra',
  r'\ket',
  r'\braket',
};

/// The commands [extension] defines.
Iterable<String> extensionCommands(LatexExtension extension) =>
    switch (extension) {
      LatexExtension.mhchem => _mhchem.keys,
      LatexExtension.siunitx => _siunitx.keys,
      LatexExtension.physics => _physics.keys,
    };

/// Every command any extension defines (for recognising half-typed ones).
Iterable<String> get allExtensionCommands => [
  ..._mhchem.keys,
  ..._siunitx.keys,
  ..._physics.keys,
];

// ---------------------------------------------------------------------------
// Helpers

/// Whether [s] starts with an ASCII letter.
bool _startsWithLetter(String s) {
  if (s.isEmpty) return false;
  final c = s.codeUnitAt(0);
  return (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
}

/// Whether [s] ends with a control word (`\partial`).
bool _endsWithControlWord(String s) {
  var i = s.length;
  while (i > 0) {
    final c = s.codeUnitAt(i - 1);
    if (!((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A))) break;
    i--;
  }
  return i < s.length && i > 0 && s.codeUnitAt(i - 1) == 0x5C;
}

/// The tokens of [tex], lexed once: macros output the same few strings
/// over and over. Bounded, since some strings are built from arguments.
List<Token> _lexed(String tex) {
  final cached = _lexCache[tex];
  if (cached != null) return cached;
  if (_lexCache.length >= 2048) _lexCache.clear();
  return _lexCache[tex] = List.unmodifiable(Lexer(tex).tokenize());
}

final Map<String, List<Token>> _lexCache = {};

/// The source text of [tokens], as typed.
String _text(List<Token> tokens) {
  final b = StringBuffer();
  for (var i = 0; i < tokens.length; i++) {
    final t = tokens[i];
    b.write(t.text);
    if (t.kind == TokenKind.controlWord &&
        i + 1 < tokens.length &&
        tokens[i + 1].kind == TokenKind.character &&
        _startsWithLetter(tokens[i + 1].text)) {
      b.write(' ');
    }
  }
  return b.toString();
}

/// Output built from TeX strings (lexed, and attributed to the whole
/// command from [call] to [end]) and arguments (their tokens kept, so
/// their source positions survive for selection and hit testing).
///
/// Output stops right after an argument cut off by the end of input, as
/// for token macros: what would follow (closing delimiters, `\right`)
/// belongs to input that has not arrived.
List<Token> _out(Token call, int end, List<Object> pieces) {
  final span = SourceSpan(call.span.start, math.max(end, call.span.end));
  final out = <Token>[];
  for (final p in pieces) {
    if (p is String) {
      for (final t in _lexed(p)) {
        out.add(t.withSpan(span));
      }
    } else if (p is MacroArgument) {
      out.addAll(p.tokens);
      if (p.incomplete) break;
    } else {
      out.addAll(p as List<Token>);
    }
  }
  return out;
}

/// A function macro converting its arguments' text to TeX, in a group.
///
/// With [group] false, [convert] makes its own groups (ending with one),
/// so that alignment tabs between them stay outside any group.
FunctionMacro _converter(
  int arguments,
  String Function(String? options, List<String> args) convert, {
  bool options = true,
  bool skipOptional = false,
  bool group = true,
}) => FunctionMacro((e, call) {
  final o = options ? e.readOptionalArgument() : null;
  final args = <String>[];
  var end = o?.end ?? call.span.end;
  var cutOff = false;
  for (var i = 0; i < arguments; i++) {
    // `\SI{1}[\$]{…}`: siunitx 2's pre-unit, not supported and dropped.
    if (skipOptional && i == 1) {
      final pre = e.readOptionalArgument();
      if (pre != null) end = pre.end;
    }
    final a = e.readArgument();
    var text = _text(a.tokens);
    // Input still arriving: a half-typed command at the end (`\ce{A ->[\D`)
    // is left out rather than reported as undefined.
    if (a.incomplete) text = text.replaceFirst(RegExp(r'\\[A-Za-z]*$'), '');
    args.add(text);
    end = a.end;
    if (a.incomplete) {
      cutOff = true;
      break;
    }
  }
  while (args.length < arguments) {
    args.add('');
  }
  if (o?.incomplete ?? false) return _out(call, end, const ['{']);
  final tex = convert(o == null ? null : _text(o.tokens), args);
  // Cut off: leave the group open, so a trailing `^` or `\frac{` waits for
  // input instead of meeting a closing brace.
  if (!group && tex.endsWith('}')) {
    return _out(call, end, [cutOff ? tex.substring(0, tex.length - 1) : tex]);
  }
  return _out(call, end, [cutOff ? '{$tex' : '{$tex}']);
});

bool _star(MacroExpander e) {
  final t = e.peekRaw();
  if (t.kind == TokenKind.character && t.text == '*') {
    e.popRaw();
    return true;
  }
  return false;
}

bool _nextIs(MacroExpander e, String c) {
  e.skipRawSpaces();
  final t = e.peekRaw();
  return t.kind == TokenKind.character && t.text == c;
}

/// Tokens up to the [close] matching an [open] already read, balanced on
/// braces and on [open]/[close] (when they differ).
MacroArgument _until(MacroExpander e, String open, String close) {
  final tokens = <Token>[];
  var depth = 0;
  var braces = 0;
  while (true) {
    final t = e.popRaw();
    if (t.isEof) return MacroArgument(tokens, t.span.end, incomplete: true);
    if (t.kind == TokenKind.character) {
      if (t.text == '{') braces++;
      if (t.text == '}') braces--;
      if (braces == 0) {
        if (t.text == close && depth == 0) {
          return MacroArgument(tokens, t.span.end);
        }
        if (open != close && t.text == open) depth++;
        if (open != close && t.text == close) depth--;
      }
    }
    tokens.add(t);
  }
}

// ---------------------------------------------------------------------------
// mhchem

final Map<String, MacroDefinition> _mhchem = {
  r'\ce': _converter(1, (_, a) => _cee(a[0]), options: false, group: false),
  r'\pu': _converter(1, (_, a) => puToTex(a[0]), options: false),
  // mhchem.sty's compatibility commands (version < 4): \cee is \ce, \cf
  // a formula (its optional argument is a charge-placement hint).
  r'\cee': _converter(1, (_, a) => _cee(a[0]), options: false, group: false),
  r'\cf': _converter(1, (_, a) => _cee(a[0]), group: false),
  r'\cesplit': _converter(
    2,
    (_, a) => _cesplit(a[0], a[1]),
    options: false,
    group: false,
  ),
  r'\mhchemoptions': _ignore('m'),
  // The arrows MathJax's and KaTeX's mhchem define for its output,
  // used on their own: equilibria of equal and unequal arrows, ⇄, and
  // the dashed half bond.
  r'\longrightleftharpoons': TokenMacro.parse(
    r'\mathrel{\xrightleftharpoons{}}',
  ),
  r'\longRightleftharpoons': TokenMacro.parse(
    r'\mathrel{\xrightequilibrium{}}',
  ),
  r'\longLeftrightharpoons': TokenMacro.parse(r'\mathrel{\xleftequilibrium{}}'),
  r'\longleftrightarrows': TokenMacro.parse(r'\mathrel{\xrightleftarrows{}}'),
  r'\xRightleftharpoons': TokenMacro.parse(r'\xrightequilibrium'),
  r'\xLeftrightharpoons': TokenMacro.parse(r'\xleftequilibrium'),
  r'\tripledash': TokenMacro.parse(ceToTex(r'\bond{~}')),
};

/// `\ce`: as mhchem.sty's `\mhchem@cee`, the formula split at alignment
/// tabs and `\\[…]` line breaks outside groups, each piece converted in a
/// group of its own, so `\ce{A &-> B}` works in an alignment.
String _cee(String formula) {
  final out = StringBuffer();
  var start = 0;
  var depth = 0;
  var math = false;
  for (var i = 0; i < formula.length; i++) {
    final c = formula[i];
    if (c == r'\' && i + 1 < formula.length && formula[i + 1] != r'\') {
      i++;
      continue;
    }
    if (c == r'$') math = !math;
    if (c == '{') depth++;
    if (c == '}' && depth > 0) depth--;
    if (depth > 0 || math) continue;
    var stop = -1;
    if (c == '&') {
      stop = i + 1;
    } else if (c == r'\' && formula.startsWith(r'\\', i)) {
      stop = i + 2;
      final m = RegExp(r'^\[[^\]]*\]').firstMatch(formula.substring(stop));
      if (m != null) stop += m[0]!.length;
    }
    if (stop < 0) continue;
    out
      ..write('{${ceToTex(formula.substring(start, i))}}')
      ..write(formula.substring(i, stop));
    start = stop;
    i = stop - 1;
  }
  out.write('{${ceToTex(formula.substring(start))}}');
  return out.toString();
}

/// mhchem's `\cesplit{{key}{value}…}{formula}`: the formula converted in
/// pieces, split where a key occurs, with the key's value between them
/// (`\cesplit{{&}{&}}{A &-> B}` puts the alignment tab outside the
/// chemistry). mhchem's keys are l3regex patterns; here they match as
/// written, with a backslash before a non-letter dropped (`\&`).
String _cesplit(String pairs, String formula) {
  final groups = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < pairs.length; i++) {
    final c = pairs[i];
    if (c == r'\' && i + 1 < pairs.length) {
      i++;
      continue;
    }
    if (c == '{' && depth++ == 0) start = i + 1;
    if (c == '}' && depth > 0 && --depth == 0) {
      groups.add(pairs.substring(start, i));
    }
  }
  final splits = <(String, String)>[
    for (var i = 0; i + 1 < groups.length; i += 2)
      (
        groups[i].trim().replaceAllMapped(
          RegExp(r'\\([^A-Za-z])'),
          (m) => m[1]!,
        ),
        groups[i + 1],
      ),
  ];
  final out = StringBuffer();
  var piece = StringBuffer();
  for (var i = 0; i < formula.length;) {
    final hit = splits.where(
      (s) => s.$1.isNotEmpty && formula.startsWith(s.$1, i),
    );
    if (hit.isEmpty) {
      piece.write(formula[i]);
      i++;
      continue;
    }
    out
      ..write('{${ceToTex(piece.toString())}}')
      ..write(hit.first.$2);
    piece = StringBuffer();
    i += hit.first.$1.length;
  }
  out.write('{${ceToTex(piece.toString())}}');
  return out.toString();
}

// ---------------------------------------------------------------------------
// siunitx

/// The name under which a formula's siunitx settings (`\sisetup`,
/// `\DeclareSIUnit`…) live in its macro table: they follow TeX's groups
/// and end with the formula, as definitions do. It cannot be typed.
// U+0001, not U+0000: MacroTable marks its own scoped state with U+0000.
const _siStateName = '\u0001siunitx settings';

final Expando<SiOptions> _siStates = Expando();

/// The siunitx settings in effect where [e] is.
SiOptions _siOptions(MacroExpander e) {
  final d = e.macros[_siStateName];
  return (d == null ? null : _siStates[d]) ?? const SiOptions();
}

void _setSiOptions(MacroExpander e, SiOptions o) {
  final d = FunctionMacro((_, _) => const []);
  _siStates[d] = o;
  e.macros.set(_siStateName, d);
}

/// A siunitx command: `[options]` and [arguments] mandatory arguments
/// (with `\SI`'s pre-unit `[…]` after the first when [preUnit]),
/// converted by [convert] with the settings in effect and the options.
FunctionMacro _si(
  int arguments,
  String Function(SiOptions o, List<String> args, String? pre) convert, {
  bool preUnit = false,
}) => FunctionMacro((e, call) {
  final o = e.readOptionalArgument();
  final args = <String>[];
  var end = o?.end ?? call.span.end;
  var cutOff = false;
  String? pre;
  if (o?.incomplete ?? false) return _out(call, end, const ['{']);
  for (var i = 0; i < arguments; i++) {
    if (preUnit && i == 1) {
      final p = e.readOptionalArgument();
      if (p != null) {
        end = p.end;
        if (p.incomplete) return _out(call, end, const ['{']);
        pre = _text(p.tokens);
      }
    }
    final a = e.readArgument();
    var text = _text(a.tokens);
    // Input still arriving: a half-typed command at the end is left out.
    if (a.incomplete) text = text.replaceFirst(RegExp(r'\\[A-Za-z]*$'), '');
    args.add(text);
    end = a.end;
    if (a.incomplete) {
      cutOff = true;
      break;
    }
  }
  while (args.length < arguments) {
    args.add('');
  }
  final options = _siOptions(e).apply(o == null ? null : _text(o.tokens));
  final tex = convert(options, args, pre);
  // Cut off: leave the group open, so what follows waits for input.
  return _out(call, end, [cutOff ? '{$tex' : '{$tex}']);
});

/// A declaration (`\sisetup`, `\DeclareSIUnit`…): reads its arguments
/// and changes the settings; prints nothing.
FunctionMacro _siDeclare(
  int arguments,
  SiOptions Function(SiOptions o, List<String> args, String? option) change, {
  bool option = false,
}) => FunctionMacro((e, call) {
  final o = option ? e.readOptionalArgument() : null;
  if (o?.incomplete ?? false) return const [];
  final args = <String>[];
  for (var i = 0; i < arguments; i++) {
    final a = e.readArgument();
    if (a.incomplete) return const [];
    args.add(_text(a.tokens).trim());
  }
  _setSiOptions(
    e,
    change(_siOptions(e), args, o == null ? null : _text(o.tokens)),
  );
  return const [];
});

/// siunitx options given by name alone: `[separate-uncertainty]`.
final _siKeysAlone = RegExp(
  r'^\s*[a-z]{2,}(-[a-z]{2,})+\s*(,\s*[a-z]{2,}(-[a-z]{2,})+\s*)*$',
);

final _siQuantity = _si(2, (o, a, _) => quantityToTex(a[0], a[1], options: o));

/// siunitx's `\qty{number}{unit}`; physics' `\qty(…)`, `\qty[…]`,
/// `\qty|…|` and `\qty\big(…)` where siunitx's cannot be meant (its
/// optional argument holds `key = value` options or option names, and is
/// followed by the number in braces).
final _qty = FunctionMacro((e, call) {
  e.skipRawSpaces();
  final t = e.peekRaw();
  if (t.kind == TokenKind.character && (t.text == '(' || t.text == '|')) {
    return _quantity.expand(e, call);
  }
  if (t.isControl &&
      const {r'\big', r'\Big', r'\bigg', r'\Bigg'}.contains(t.text)) {
    return _quantity.expand(e, call);
  }
  if (t.kind == TokenKind.character && t.text == '[') {
    final open = e.popRaw();
    final inner = <Token>[];
    var braces = 0;
    var brackets = 0;
    Token? close;
    while (true) {
      final c = e.peekRaw();
      if (c.isEof) break;
      e.popRaw();
      if (c.kind == TokenKind.character) {
        if (c.text == '{') braces++;
        if (c.text == '}') braces--;
        if (braces == 0 && c.text == '[') brackets++;
        if (braces == 0 && c.text == ']') {
          if (brackets == 0) {
            close = c;
            break;
          }
          brackets--;
        }
      }
      inner.add(c);
    }
    if (close == null) {
      // Cut off: siunitx's reading waits for the rest.
      e.pushAll([open, ...inner]);
      return _siQuantity.expand(e, call);
    }
    e.skipRawSpaces();
    final next = e.peekRaw();
    final text = _text(inner);
    final siunitx =
        next.kind == TokenKind.character &&
        next.text == '{' &&
        (text.contains('=') ||
            text.trim().isEmpty ||
            _siKeysAlone.hasMatch(text));
    e.pushAll([open, ...inner, close]);
    return siunitx ? _siQuantity.expand(e, call) : _quantity.expand(e, call);
  }
  return _siQuantity.expand(e, call);
});

final Map<String, MacroDefinition> _siunitx = {
  r'\num': _si(1, (o, a, _) => numToTex(a[0], options: o)),
  r'\tablenum': _si(1, (o, a, _) => numToTex(a[0], options: o)),
  r'\si': _si(1, (o, a, _) => unitToTex(a[0], options: o)),
  r'\unit': _si(1, (o, a, _) => unitToTex(a[0], options: o)),
  r'\SI': _si(2, (o, a, pre) {
    final q = quantityToTex(a[0], a[1], options: o);
    if (pre == null || pre.trim().isEmpty) return q;
    return '${unitToTex(pre, options: o)}$q';
  }, preUnit: true),
  r'\qty': _qty,
  r'\ang': _si(1, (o, a, _) => angleToTex(a[0], options: o)),
  r'\duration': _si(1, (o, a, _) => durationToTex(a[0], options: o)),
  r'\numrange': _si(2, (o, a, _) => rangeToTex(a[0], a[1], options: o)),
  r'\SIrange': _si(
    3,
    (o, a, _) => rangeToTex(a[0], a[1], unit: a[2], options: o),
  ),
  r'\qtyrange': _si(
    3,
    (o, a, _) => rangeToTex(a[0], a[1], unit: a[2], options: o),
  ),
  r'\numlist': _si(1, (o, a, _) => listToTex(a[0], options: o)),
  r'\SIlist': _si(2, (o, a, _) => listToTex(a[0], unit: a[1], options: o)),
  r'\qtylist': _si(2, (o, a, _) => listToTex(a[0], unit: a[1], options: o)),
  r'\numproduct': _si(1, (o, a, _) => productToTex(a[0], options: o)),
  r'\qtyproduct': _si(
    2,
    (o, a, _) => productToTex(a[0], unit: a[1], options: o),
  ),
  r'\complexnum': _si(1, (o, a, _) => complexToTex(a[0], options: o)),
  r'\complexqty': _si(
    2,
    (o, a, _) => complexQuantityToTex(a[0], a[1], options: o),
  ),
  r'\sisetup': _siDeclare(1, (o, a, _) => o.apply(a[0])),
  r'\DeclareSIUnit': _siDeclare(
    2,
    (o, a, opt) => o.declareUnit(a[0], a[1], opt),
    option: true,
  ),
  r'\DeclareSIPrefix': _siDeclare(3, (o, a, _) => o.declarePrefix(a[0], a[1])),
  r'\DeclareSIQualifier': _siDeclare(
    2,
    (o, a, _) => o.declareQualifier(a[0], a[1]),
  ),
  r'\DeclareSIPower': _siDeclare(
    3,
    (o, a, _) => o.declarePower(a[0], a[1], a[2]),
  ),
  // siunitx 2's commands, which siunitx 3 still accepts.
  r'\DeclareBinaryPrefix': _siDeclare(
    3,
    (o, a, _) => o.declarePrefix(a[0], a[1]),
  ),
  r'\DeclareSIPrePower': _siDeclare(
    2,
    (o, a, _) => o.declarePower(a[0], '', a[1]),
  ),
  r'\DeclareSIPostPower': _siDeclare(
    2,
    (o, a, _) => o.declarePower('', a[0], a[1]),
  ),
};
