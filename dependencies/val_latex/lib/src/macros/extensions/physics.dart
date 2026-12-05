part of 'extensions.dart';

// The physics package (v1.3), transcribed from physics.sty: each command
// reads its arguments as the package's xparse signature says and expands
// to the package's own body. Its options ([PhysicsOptions]) choose an
// upright or italic `\diffd`, a bold or arrowed `\vnabla`, and whether
// trigonometric functions take automatic brackets (`trig`).

// ---------------------------------------------------------------------------
// xparse-style argument reading

/// The arguments an [_xparse] command read: a flag for `s` and `t`, an
/// argument or null for the others.
final class _Args {
  _Args(this._values);
  final List<Object?> _values;

  /// Whether flag [i] (`s`, `t`) was given.
  bool flag(int i) => _values[i] == true;

  /// Argument [i], or null when the optional argument was absent.
  MacroArgument? arg(int i) {
    final v = _values[i];
    return v is MacroArgument ? v : null;
  }

  /// Whether argument [i] was given.
  bool has(int i) => _values[i] is MacroArgument;

  /// Argument [i], which must be present.
  MacroArgument operator [](int i) => _values[i]! as MacroArgument;
}

/// One item of an xparse signature: `s`, `t\big`, `m`, `g`, `o`,
/// `O{default}`, `d()` (any two delimiter characters).
List<String> _signature(String spec) {
  final items = <String>[];
  var i = 0;
  while (i < spec.length) {
    final c = spec[i];
    if (c == ' ') {
      i++;
    } else if (c == 't') {
      final m = RegExp(r'\\[A-Za-z]+').matchAsPrefix(spec, i + 1)!;
      items.add('t${m[0]}');
      i = m.end;
    } else if (c == 'd') {
      items.add(spec.substring(i, i + 3));
      i += 3;
    } else if (c == 'O') {
      final close = spec.indexOf('}', i);
      items.add(spec.substring(i, close + 1));
      i = close + 1;
    } else {
      items.add(c);
      i++;
    }
  }
  return items;
}

/// A command with xparse signature [spec] whose expansion [body] builds
/// from the arguments read (TeX strings and arguments, as for [_out]).
FunctionMacro _xparse(String spec, List<Object> Function(_Args a) body) {
  final items = _signature(spec);
  return FunctionMacro((e, call) {
    final values = <Object?>[];
    var end = call.span.end;
    var cut = false;
    for (final item in items) {
      if (cut) {
        // Input ended inside an earlier argument: required arguments are
        // empty and cut off too, so the output stops where input does.
        values.add(
          item == 'm' ? MacroArgument(const [], end, incomplete: true) : null,
        );
        continue;
      }
      switch (item[0]) {
        case 's':
          e.skipRawSpaces();
          values.add(_star(e));
        case 't':
          e.skipRawSpaces();
          final t = e.peekRaw();
          final match = t.isControl && t.text == item.substring(1);
          if (match) {
            e.popRaw();
            end = t.span.end;
          }
          values.add(match);
        case 'm':
          final a = e.readArgument();
          values.add(a);
          end = a.end;
          cut = a.incomplete;
        case 'g':
          if (_nextIs(e, '{')) {
            final a = e.readArgument();
            values.add(a);
            end = a.end;
            cut = a.incomplete;
          } else {
            values.add(null);
          }
        case 'o' || 'O':
          final a = e.readOptionalArgument();
          if (a == null && item[0] == 'O') {
            final d = item.substring(2, item.length - 1);
            values.add(
              MacroArgument([
                for (final t in Lexer(d).tokenize())
                  if (!t.isEof) t,
              ], end),
            );
          } else {
            values.add(a);
            if (a != null) {
              end = a.end;
              cut = a.incomplete;
            }
          }
        case 'd':
          if (_nextIs(e, item[1])) {
            e.popRaw();
            final a = _until(e, item[1], item[2]);
            values.add(a);
            end = a.end;
            cut = a.incomplete;
          } else {
            values.add(null);
          }
      }
    }
    return _out(call, end, body(_Args(values)));
  });
}

/// An argument wrapped in braces, or nothing.
List<Object> _grp(MacroArgument? a, [String l = '{', String r = '}']) =>
    a == null ? const [] : [l, a, r];

// ---------------------------------------------------------------------------
// Building blocks of the package

/// `\braces`: [body] in [l] and [r], automatic (`\left…\right`), fixed
/// size (`\big`…) or, starred, sized to the line (`\smash`ed body).
List<Object> _braces(
  bool star,
  String? big,
  String l,
  String r,
  List<Object> body,
) {
  if (star) {
    return ['\\left$l\\smash{', ...body, '}\\right$r\\vphantom{', ...body, '}'];
  }
  if (big != null) {
    return ['${big}l$l{', ...body, '}${big}r$r'];
  }
  return ['\\left$l{', ...body, '}\\right$r'];
}

/// `\fbraces`: [fn] followed by its argument in [l] and [r]; the
/// brackets keep the function's spacing (`\argopen`…`\argclose`).
List<Object> _fbraces(
  bool star,
  String? big,
  String l,
  String r,
  String fn,
  List<Object> body,
) {
  if (star) {
    return [
      fn,
      '\\mathopen{}\\mathclose{\\left$l\\smash{',
      ...body,
      '}\\right$r}\\vphantom{',
      ...body,
      '}',
    ];
  }
  if (big != null) {
    return [fn, '\\mathopen{}\\mathclose{${big}l$l{', ...body, '}}${big}r$r'];
  }
  return [fn, '\\mathopen{}\\mathclose{\\left$l{', ...body, '}\\right$r}'];
}

/// `\argopen(`…`\argclose)` around [body].
List<Object> _argParens(List<Object> body) => [
  r'\mathopen{}\mathclose{\left(',
  ...body,
  r'\right)}',
];

/// The size the `t\big t\Big t\bigg t\Bigg` flags at [from] ask for.
String? _big(_Args a, int from) {
  for (final (i, s) in const [r'\big', r'\Big', r'\bigg', r'\Bigg'].indexed) {
    if (a.flag(from + i)) return s;
  }
  return null;
}

const _sizes = r't\big t\Big t\bigg t\Bigg';

/// A `\braces` command: `s t\big… m`, one argument in [l] and [r].
FunctionMacro _bracesCommand(String l, String r) =>
    _xparse('s $_sizes m', (a) => _braces(a.flag(0), _big(a, 1), l, r, [a[5]]));

/// A bracket of two arguments (`\comm{A}{B}` → [A,B]).
FunctionMacro _pairCommand(String l, String r) => _xparse(
  's $_sizes m m',
  (a) => _braces(a.flag(0), _big(a, 1), l, r, [a[5], ',', a[6]]),
);

/// `\trigbraces`: `\sin(x)` sizes its parentheses, `\sin[2](x)` is
/// sin²(x), `\sin[2]x` keeps the brackets.
FunctionMacro _trig(String op) => _xparse(
  'o d()',
  (a) => a.has(1)
      ? [
          op,
          if (a.has(0)) ...['^{', a[0], '}'],
          ..._argParens([a[1]]),
        ]
      : [op, ..._grp(a.arg(0), '[', ']')],
);

/// `\opbraces`: `\det{A}`, `\det[A]`, `\det(A)` size their brackets.
FunctionMacro _opbraces(String op) => _xparse(
  'g o d()',
  (a) => a.has(0)
      ? [
          ..._fbraces(false, null, r'\lbrace', r'\rbrace', op, [a[0]]),
          ..._grp(a.arg(1), '[', ']'),
          ..._grp(a.arg(2), '(', ')'),
        ]
      : a.has(1)
      ? [
          ..._fbraces(false, null, r'\lbrack', r'\rbrack', op, [a[1]]),
          ..._grp(a.arg(2), '(', ')'),
        ]
      : a.has(2)
      ? _fbraces(false, null, r'\lparen', r'\rparen', op, [a[2]])
      : [op],
);

/// `\quantity` / `\qty`: `\qty(x)`, `\qty[x]`, `\qty{x}`, `\qty|x|`.
final _quantity = _xparse('$_sizes g o d() d||', (a) {
  final big = _big(a, 0);
  if (a.has(4)) {
    return [
      ..._braces(false, big, r'\lbrace', r'\rbrace', [a[4]]),
      ..._grp(a.arg(5), '[', ']'),
      ..._grp(a.arg(6), '(', ')'),
      ..._grp(a.arg(7), '|', '|'),
    ];
  }
  if (a.has(5)) {
    return [
      ..._braces(false, big, r'\lbrack', r'\rbrack', [a[5]]),
      ..._grp(a.arg(6), '(', ')'),
      ..._grp(a.arg(7), '|', '|'),
    ];
  }
  if (a.has(6)) {
    return [
      ..._braces(false, big, '(', ')', [a[6]]),
      ..._grp(a.arg(7), '|', '|'),
    ];
  }
  if (a.has(7)) return _braces(false, big, r'\lvert', r'\rvert', [a[7]]);
  return ['()'];
});

/// `\matrixquantity` / `\mqty` and the small form.
FunctionMacro _matrixQuantity({required bool small}) {
  final env = small ? 'smallmatrix' : 'matrix';
  final p = small ? r'\spmqty' : r'\pmqty';
  final pp = small ? r'\sPmqty' : r'\Pmqty';
  final b = small ? r'\sbmqty' : r'\bmqty';
  final v = small ? r'\svmqty' : r'\vmqty';
  return _xparse('s g o d() d||', (a) {
    List<Object> rest(int from) => [
      if (from <= 2) ..._grp(a.arg(2), '[', ']'),
      if (from <= 3) ..._grp(a.arg(3), '(', ')'),
      ..._grp(a.arg(4), '|', '|'),
    ];
    final List<Object> inner;
    if (a.has(1)) {
      inner = ['\\begin{$env}', a[1], '\\end{$env}', ...rest(2)];
    } else if (a.has(2)) {
      inner = [b, '{', a[2], '}', ...rest(3)];
    } else if (a.has(3)) {
      inner = [a.flag(0) ? pp : p, '{', a[3], '}', ...rest(4)];
    } else if (a.has(4)) {
      inner = [v, '{', a[4], '}'];
    } else {
      inner = ['()'];
    }
    return [r'\mathord{', ...inner, '}'];
  });
}

/// `\derivative` and its kin: `s o m g d()`, [d] the differential.
FunctionMacro _derivative(String d) => _xparse('s o m g d()', (a) {
  final frac = a.flag(0) ? r'\flatfrac' : r'\frac';
  final n = a.arg(1);
  List<Object> order() => n == null ? const [] : ['^{', n, '}'];
  if (a.has(3)) {
    return [frac, '{', d, ...order(), a[2], '}{', d, a[3], ...order(), '}'];
  }
  return [
    frac,
    '{',
    d,
    ...order(),
    '}{',
    d,
    a[2],
    ...order(),
    '}',
    if (a.has(4)) ..._argParens([a[4]]),
  ];
});

/// `\partialderivative` / `\pdv`: `s o m g g d()`.
final _partial = _xparse('s o m g g d()', (a) {
  final frac = a.flag(0) ? r'\flatfrac' : r'\frac';
  const d = r'\partial ';
  final n = a.arg(1);
  List<Object> order() => n == null ? const [] : ['^{', n, '}'];
  if (a.has(3)) {
    if (a.has(4)) {
      return [frac, '{', d, '^2', a[2], '}{', d, a[3], d, a[4], '}'];
    }
    return [frac, '{', d, ...order(), a[2], '}{', d, a[3], ...order(), '}'];
  }
  return [
    frac,
    '{',
    d,
    ...order(),
    '}{',
    d,
    a[2],
    ...order(),
    '}',
    if (a.has(5)) ..._argParens([a[5]]),
  ];
});

/// `\differential` / `\variation`: `o g d()`.
FunctionMacro _differential(String d) => _xparse('o g d()', (a) {
  final head = [
    d,
    if (a.has(0)) ...['^{', a[0], '}'],
  ];
  if (a.has(1)) {
    return [r'\mathinner{', ...head, a[1], '}', ..._grp(a.arg(2), '(', ')')];
  }
  if (a.has(2)) {
    return [
      r'\mathinner{',
      ...head,
      ..._argParens([a[2]]),
      '}',
    ];
  }
  return ['{', ...head, '}'];
});

/// `\gradient`-style operators: `g o d()` after [op].
FunctionMacro _vectorOperator(String op, {bool fbraces = true}) =>
    _xparse('g o d()', (a) {
      if (a.has(0)) {
        return [
          op,
          a[0],
          ..._grp(a.arg(1), '[', ']'),
          ..._grp(a.arg(2), '(', ')'),
        ];
      }
      if (a.has(1)) {
        return [
          if (fbraces)
            ..._fbraces(false, null, r'\lbrack', r'\rbrack', op, [a[1]])
          else ...[
            op,
            r'\left[',
            a[1],
            r'\right]',
          ],
          ..._grp(a.arg(2), '(', ')'),
        ];
      }
      if (a.has(2)) {
        return fbraces
            ? _fbraces(false, null, r'\lparen', r'\rparen', op, [a[2]])
            : [op, r'\left(', a[2], r'\right)'];
      }
      return [op];
    });

/// The bra-ket pieces: `\left⟨`…, or with [star] sized to the line.
List<Object> _bk(
  bool star,
  String l,
  List<List<Object>> parts,
  List<String> middles,
  String r,
) {
  final out = <Object>[];
  if (star) {
    out.add(r'\vphantom{');
    for (final p in parts) {
      out.addAll(p);
    }
    out.add('}');
  }
  out.add('\\left$l');
  for (var i = 0; i < parts.length; i++) {
    if (i > 0) out.add('\\middle${middles[i - 1]}');
    out.addAll(star ? [r'\smash{', ...parts[i], '}'] : ['{', ...parts[i], '}']);
  }
  out.add('\\right$r');
  return out;
}

/// `\expectationvalue`: `s s m g`.
final _expval = _xparse('s s m g', (a) {
  final op = a[2];
  if (!a.has(3)) {
    return _bk(
      a.flag(0),
      r'\langle',
      [
        [op],
      ],
      const [],
      r'\rangle',
    );
  }
  final s = a[3];
  if (a.flag(0) && a.flag(1)) {
    return _bk(
      false,
      r'\langle',
      [
        [s],
        [op],
        [s],
      ],
      [r'\vert', r'\vert'],
      r'\rangle',
    );
  }
  if (a.flag(0)) {
    return _bk(
      true,
      r'\langle',
      [
        [s],
        [op],
        [s],
      ],
      [r'\vert', r'\vert'],
      r'\rangle',
    );
  }
  return [
    r'\vphantom{',
    op,
    r'}\left\langle{',
    s,
    r'}\middle\vert\smash{',
    op,
    r'}\middle\vert{',
    s,
    r'}\right\rangle',
  ];
});

/// `\matrixelement`: `s s m m m`.
final _matrixElement = _xparse('s s m m m', (a) {
  final (l, op, r) = (a[2], a[3], a[4]);
  if (a.flag(0)) {
    return _bk(
      !a.flag(1),
      r'\langle',
      [
        [l],
        [op],
        [r],
      ],
      [r'\vert', r'\vert'],
      r'\rangle',
    );
  }
  return [
    r'\vphantom{',
    op,
    r'}\left\langle{',
    l,
    r'}\middle\vert\smash{',
    op,
    r'}\middle\vert{',
    r,
    r'}\right\rangle',
  ];
});

/// `\innerproduct`: `s m g`.
final _innerProduct = _xparse(
  's m g',
  (a) => _bk(
    a.flag(0),
    r'\langle',
    [
      [a[1]],
      [a.arg(2) ?? a[1]],
    ],
    const [r'\vert'],
    r'\rangle',
  ),
);

/// `\outerproduct` / `\dyad`: `s m g`.
final _outerProduct = _xparse(
  's m g',
  (a) => _bk(
    a.flag(0),
    r'\lvert',
    [
      [a[1]],
      [a.arg(2) ?? a[1]],
    ],
    const [r'\rangle\!\middle\langle'],
    r'\rvert',
  ),
);

/// `\bra`: `s m t\ket s g`; `\bra{a}\ket{b}` contracts to ⟨a|b⟩.
final _bra = _xparse(r's m t\ket s g', (a) {
  if (a.flag(2)) {
    final ket = a.arg(4);
    final noResize = a.flag(0) || (a.flag(3) && ket != null);
    return [
      ..._bk(
        noResize,
        r'\langle',
        [
          [a[1]],
          if (ket != null) [ket] else <Object>[],
        ],
        const [r'\vert'],
        r'\rangle',
      ),
      if (ket == null && a.flag(3)) '*',
    ];
  }
  return [
    ..._bk(
      a.flag(0),
      r'\langle',
      [
        [a[1]],
      ],
      const [],
      r'\rvert',
    ),
    if (a.flag(3)) '*',
    ...?(a.has(4) ? [a[4]] : null),
  ];
});

final _ket = _xparse(
  's m',
  (a) => _bk(
    a.flag(0),
    r'\lvert',
    [
      [a[1]],
    ],
    const [],
    r'\rangle',
  ),
);

/// The entries of a [rows]×[cols] matrix, as TeX.
String _grid(int rows, int cols, String Function(int r, int c) entry) => [
  for (var r = 1; r <= rows; r++)
    [for (var c = 1; c <= cols; c++) entry(r, c)].join('&'),
].join(r'\\');

int _count(MacroArgument a) => int.tryParse(_text(a.tokens).trim()) ?? 1;

/// Generated matrices larger than this are cut (`\imat{100000}` would
/// be ten billion cells), as [ParseOptions.maxNodes] bounds other work.
const _maxMatrix = 256;

int _dim(MacroArgument a) => _count(a).clamp(1, _maxMatrix);

/// `\diagonalmatrix` / `\antidiagonalmatrix`: `O{} m`, the entries split
/// at commas, each set as `\mqty{…}`.
FunctionMacro _diagonal({required bool anti}) => _xparse('O{} m', (a) {
  final fill = _text(a[0].tokens);
  final entries = _splitCommas(_text(a[1].tokens));
  // As many as written: the source bounds it.
  final n = entries.length;
  if (n == 1) return [entries.single];
  return [
    _grid(n, n, (r, c) {
      final onDiagonal = anti ? r + c == n + 1 : r == c;
      return onDiagonal ? '\\mqty{${entries[r - 1]}}' : fill;
    }),
  ];
});

/// [s] split at top-level commas.
List<String> _splitCommas(String s) {
  final out = <String>[];
  var depth = 0;
  var start = 0;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == '{') depth++;
    if (c == '}') depth--;
    if (c == ',' && depth == 0) {
      out.add(s.substring(start, i).trim());
      start = i + 1;
    }
  }
  out.add(s.substring(start).trim());
  return out;
}

const _pauli = {
  '0': r'1&0\\0&1',
  '1': r'0&1\\1&0',
  'x': r'0&1\\1&0',
  '2': r'0&-i\\i&0',
  'y': r'0&-i\\i&0',
  '3': r'1&0\\0&-1',
  'z': r'1&0\\0&-1',
};

/// `\qif` and the other spaced words: `s`, `\quad` dropped when starred.
FunctionMacro _qword(String word) =>
    _xparse('s', (a) => [if (!a.flag(0)) r'\quad', '\\text{$word}\\quad']);

MacroDefinition _op(String name) => TokenMacro.parse('\\operatorname{$name}');

/// The physics package at its defaults (`trig`, `uprightdiff`, `bolddel`).
final Map<String, MacroDefinition> _physics = _physicsWith(
  const PhysicsOptions(),
);

final Map<PhysicsOptions, Map<String, MacroDefinition>> _physicsCache = {};

/// The physics package with [o]'s options.
Map<String, MacroDefinition> _physicsFor(PhysicsOptions o) =>
    _physicsCache[o] ??= _physicsWith(o);

Map<String, MacroDefinition> _physicsWith(PhysicsOptions o) {
  final diffd = o.italicDiff ? 'd' : r'\mathrm{d}';
  final vnabla = o.arrowDel
      ? r'\vec{\boldsymbol{\nabla}}'
      : r'\boldsymbol{\nabla}';
  return _physicsCommands(diffd, vnabla, trig: o.trig);
}

Map<String, MacroDefinition> _physicsCommands(
  String diffd,
  String vnabla, {
  required bool trig,
}) => {
  // ---- Automatic bracing ------------------------------------------------
  r'\varE': TokenMacro.parse(r'\mathcal{E}'),
  r'\ordersymbol': TokenMacro.parse(r'\mathcal{O}'),
  r'\quantity': _quantity,
  r'\qty': _quantity,
  r'\pqty': _bracesCommand('(', ')'),
  r'\bqty': _bracesCommand(r'\lbrack', r'\rbrack'),
  r'\Bqty': _bracesCommand(r'\lbrace', r'\rbrace'),
  r'\vqty': _bracesCommand(r'\lvert', r'\rvert'),
  r'\absolutevalue': _bracesCommand(r'\lvert', r'\rvert'),
  r'\abs': _bracesCommand(r'\lvert', r'\rvert'),
  r'\norm': _bracesCommand(r'\lVert', r'\rVert'),
  r'\order': _xparse(
    's $_sizes m',
    (a) => _fbraces(a.flag(0), _big(a, 1), '(', ')', r'\mathcal{O}', [a[5]]),
  ),
  r'\braces': _xparse(
    's $_sizes m m m',
    (a) => _braces(
      a.flag(0),
      _big(a, 1),
      _text(a[5].tokens),
      _text(a[6].tokens),
      [a[7]],
    ),
  ),
  r'\evaluated': _xparse('s g d[| d(|', _evaluated),
  r'\eval': _xparse('s g d[| d(|', _evaluated),
  r'\poissonbracket': _pairCommand(r'\lbrace', r'\rbrace'),
  r'\pb': _pairCommand(r'\lbrace', r'\rbrace'),
  r'\commutator': _pairCommand(r'\lbrack', r'\rbrack'),
  r'\comm': _pairCommand(r'\lbrack', r'\rbrack'),
  r'\anticommutator': _pairCommand(r'\lbrace', r'\rbrace'),
  r'\acommutator': _pairCommand(r'\lbrace', r'\rbrace'),
  r'\acomm': _pairCommand(r'\lbrace', r'\rbrace'),

  // ---- Vector notation ----------------------------------------------------
  for (final n in const [r'\vectorbold', r'\vb'])
    n: _xparse(
      's m',
      (a) => [a.flag(0) ? r'\boldsymbol{' : r'\mathbf{', a[1], '}'],
    ),
  for (final n in const [r'\vectorarrow', r'\va'])
    n: _xparse(
      's m',
      (a) => [a.flag(0) ? r'\vec{\boldsymbol{' : r'\vec{\mathbf{', a[1], '}}'],
    ),
  for (final n in const [r'\vectorunit', r'\vu'])
    n: _xparse(
      's m',
      (a) => [a.flag(0) ? r'\boldsymbol{\hat{' : r'\mathbf{\hat{', a[1], '}}'],
    ),
  r'\vnabla': TokenMacro.parse(vnabla),
  r'\dotproduct': TokenMacro.parse(r'\mathbin{\boldsymbol{\cdot}}'),
  r'\vdot': TokenMacro.parse(r'\mathbin{\boldsymbol{\cdot}}'),
  r'\crossproduct': TokenMacro.parse(r'\mathbin{\boldsymbol{\times}}'),
  r'\cross': TokenMacro.parse(r'\mathbin{\boldsymbol{\times}}'),
  r'\cp': TokenMacro.parse(r'\mathbin{\boldsymbol{\times}}'),
  r'\gradient': _vectorOperator(vnabla),
  r'\grad': _vectorOperator(vnabla),
  r'\divergence': _vectorOperator('$vnabla\\vdot', fbraces: false),
  // \div: the package's own name for the divergence; the division sign
  // is \divisionsymbol.
  r'\div': _vectorOperator('$vnabla\\vdot', fbraces: false),
  r'\divisionsymbol': TokenMacro.parse(r'\mathbin{÷}'),
  r'\curl': _vectorOperator('$vnabla\\cross', fbraces: false),
  r'\laplacian': _vectorOperator(r'\nabla^2'),

  // ---- Operators ------------------------------------------------------------
  r'\trace': _op('tr'),
  r'\Trace': _op('Tr'),
  r'\rank': _op('rank'),
  r'\erf': _op('erf'),
  r'\Residue': _op('Res'),
  r'\principalvalue': _xparse(
    'g',
    (a) => [
      r'\mathcal{P}',
      if (a.has(0)) ...[r'\mathord{', a[0], '}'],
    ],
  ),
  r'\pv': _xparse(
    'g',
    (a) => [
      r'\mathcal{P}',
      if (a.has(0)) ...[r'\mathord{', a[0], '}'],
    ],
  ),
  r'\PV': _xparse(
    'g',
    (a) => [
      r'\mathrm{P.V.}',
      if (a.has(0)) ...[r'\mathord{', a[0], '}'],
    ],
  ),
  r'\real': TokenMacro.parse(r'\mathord{ℜ}'),
  r'\imaginary': TokenMacro.parse(r'\mathord{ℑ}'),
  r'\Re': _xparse(
    'g',
    (a) => a.has(0)
        ? _fbraces(false, null, r'\lbrace', r'\rbrace', r'\operatorname{Re}', [
            a[0],
          ])
        : [r'\operatorname{Re}'],
  ),
  r'\Im': _xparse(
    'g',
    (a) => a.has(0)
        ? _fbraces(false, null, r'\lbrace', r'\rbrace', r'\operatorname{Im}', [
            a[0],
          ])
        : [r'\operatorname{Im}'],
  ),
  r'\opbraces': FunctionMacro((e, call) {
    final op = e.readArgument();
    return _opbracesWith(op).expand(e, call);
  }),
  r'\trigbraces': FunctionMacro((e, call) {
    final op = e.readArgument();
    return _trig(_text(op.tokens)).expand(e, call);
  }),
  // The functions as LaTeX has them (\let\sine\sin…).
  for (final (name, op) in const [
    ('sine', 'sin'), ('cosine', 'cos'), ('tangent', 'tan'), //
    ('cosecant', 'csc'), ('secant', 'sec'), ('cotangent', 'cot'),
    ('arcsine', 'arcsin'), ('arccosine', 'arccos'), ('arctangent', 'arctan'),
    ('arccosecant', 'arccsc'), ('arcsecant', 'arcsec'),
    ('arccotangent', 'arccot'), ('asine', 'asin'), ('acosine', 'acos'),
    ('atangent', 'atan'), ('acosecant', 'acsc'), ('asecant', 'asec'),
    ('acotangent', 'acot'), ('hypsine', 'sinh'), ('hypcosine', 'cosh'),
    ('hyptangent', 'tanh'), ('hypcosecant', 'csch'), ('hypsecant', 'sech'),
    ('hypcotangent', 'coth'), ('exponential', 'exp'), ('logarithm', 'log'),
    ('naturallogarithm', 'ln'),
  ])
    '\\$name': _op(op),
  r'\determinant': TokenMacro.parse(r'\operatorname*{det}'),
  r'\Probability': TokenMacro.parse(r'\operatorname*{Pr}'),
  // With brackets that size to their argument (the `trig` option).
  if (trig)
    for (final f in const [
      'sin', 'cos', 'tan', 'csc', 'sec', 'cot', 'arcsin', 'arccos', //
      'arctan', 'arccsc', 'arcsec', 'arccot', 'asin', 'acos', 'atan', 'acsc',
      'asec', 'acot', 'sinh', 'cosh', 'tanh', 'csch', 'sech', 'coth', 'log',
      'ln',
    ])
      '\\$f': _trig('\\operatorname{$f}'),
  r'\exp': _opbracesWith(null, r'\operatorname{exp}'),
  r'\det': _opbracesWith(null, r'\operatorname*{det}'),
  r'\Pr': _opbracesWith(null, r'\operatorname*{Pr}'),
  r'\tr': _opbracesWith(null, r'\operatorname{tr}'),
  r'\Tr': _opbracesWith(null, r'\operatorname{Tr}'),
  r'\Res': _opbracesWith(null, r'\operatorname{Res}'),

  // ---- Quick quad text ------------------------------------------------------
  r'\qqtext': _xparse(
    's m',
    (a) => [if (!a.flag(0)) r'\quad', r'\text{', a[1], r'}\quad'],
  ),
  r'\qq': _xparse(
    's m',
    (a) => [if (!a.flag(0)) r'\quad', r'\text{', a[1], r'}\quad'],
  ),
  r'\qcomma': TokenMacro.parse(r',\quad'),
  r'\qc': TokenMacro.parse(r',\quad'),
  for (final w in const [
    'if', 'then', 'else', 'otherwise', 'unless', 'given', 'using', //
    'assume', 'since', 'let', 'for', 'all', 'even', 'odd', 'integer', 'and',
    'or', 'as', 'in',
  ])
    '\\q$w': _qword(w),
  r'\qcc': _qword('c.c.'),

  // ---- Derivatives ----------------------------------------------------------
  r'\diffd': TokenMacro.parse(diffd),
  r'\differential': _differential(diffd),
  r'\dd': _differential(diffd),
  r'\derivative': _derivative(diffd),
  r'\dv': _derivative(diffd),
  r'\partialderivative': _partial,
  r'\pderivative': _partial,
  r'\pdv': _partial,
  r'\variation': _differential(r'\delta'),
  r'\var': _differential(r'\delta'),
  r'\functionalderivative': _derivative(r'\delta'),
  r'\fderivative': _derivative(r'\delta'),
  r'\fdv': _derivative(r'\delta'),
  r'\flatfrac': TokenMacro.parse(r'\left.#1\middle/#2\right.', numArgs: 2),

  // ---- Dirac bra-ket notation -----------------------------------------------
  r'\bra': _bra,
  r'\ket': _ket,
  r'\innerproduct': _innerProduct,
  r'\braket': _innerProduct,
  r'\ip': _innerProduct,
  r'\outerproduct': _outerProduct,
  r'\dyad': _outerProduct,
  r'\op': _outerProduct,
  r'\ketbra': _outerProduct,
  r'\expectationvalue': _expval,
  r'\expval': _expval,
  r'\ev': _expval,
  r'\vev': _xparse('m', (a) => [r'\expval{', a[0], '}{0}']),
  r'\matrixelement': _matrixElement,
  r'\matrixel': _matrixElement,
  r'\mel': _matrixElement,

  // ---- Matrix macros ----------------------------------------------------------
  r'\matrixquantity': _matrixQuantity(small: false),
  r'\mqty': _matrixQuantity(small: false),
  r'\smallmatrixquantity': _matrixQuantity(small: true),
  r'\smqty': _matrixQuantity(small: true),
  r'\pmqty': TokenMacro.parse(r'\begin{pmatrix}#1\end{pmatrix}', numArgs: 1),
  r'\Pmqty': TokenMacro.parse(
    r'\left\lgroup\begin{matrix}#1\end{matrix}\right\rgroup',
    numArgs: 1,
  ),
  r'\bmqty': TokenMacro.parse(r'\begin{bmatrix}#1\end{bmatrix}', numArgs: 1),
  r'\vmqty': TokenMacro.parse(r'\begin{vmatrix}#1\end{vmatrix}', numArgs: 1),
  r'\matrixdeterminant': TokenMacro.parse(r'\vmqty{#1}', numArgs: 1),
  r'\mdet': TokenMacro.parse(r'\vmqty{#1}', numArgs: 1),
  r'\spmqty': TokenMacro.parse(
    r'\pqty{\begin{smallmatrix}#1\end{smallmatrix}}',
    numArgs: 1,
  ),
  r'\sPmqty': TokenMacro.parse(
    r'\left\lgroup\begin{smallmatrix}#1\end{smallmatrix}\right\rgroup',
    numArgs: 1,
  ),
  r'\sbmqty': TokenMacro.parse(
    r'\bqty{\begin{smallmatrix}#1\end{smallmatrix}}',
    numArgs: 1,
  ),
  r'\svmqty': TokenMacro.parse(
    r'\vqty{\begin{smallmatrix}#1\end{smallmatrix}}',
    numArgs: 1,
  ),
  r'\smallmatrixdeterminant': TokenMacro.parse(r'\svmqty{#1}', numArgs: 1),
  r'\smdet': TokenMacro.parse(r'\svmqty{#1}', numArgs: 1),
  for (final n in const [r'\identitymatrix', r'\imat'])
    n: _xparse('m', (a) {
      final k = _dim(a[0]);
      return [_grid(k, k, (r, c) => r == c ? '1' : '0')];
    }),
  for (final n in const [r'\xmatrix', r'\xmat'])
    n: _xparse('s m m m', (a) {
      final rows = _dim(a[2]);
      final cols = _dim(a[3]);
      final x = _text(a[1].tokens);
      return [
        _grid(rows, cols, (r, c) {
          if (!a.flag(0)) return x;
          final sub = '${rows > 1 ? r : ''}${cols > 1 ? c : ''}';
          return '${x}_{$sub}';
        }),
      ];
    }),
  for (final n in const [r'\zeromatrix', r'\zmat'])
    n: _xparse('m g', (a) {
      final rows = _dim(a[0]);
      final cols = a.has(1) ? _dim(a[1]) : rows;
      return [_grid(rows, cols, (_, _) => '0')];
    }),
  r'\paulixmatrix': TokenMacro.parse(_pauli['x']!),
  r'\pauliymatrix': TokenMacro.parse(_pauli['y']!),
  r'\paulizmatrix': TokenMacro.parse(_pauli['z']!),
  for (final n in const [r'\paulimatrix', r'\pmat'])
    n: _xparse('m', (a) => [_pauli[_text(a[0].tokens).trim()] ?? '']),
  r'\diagonalmatrix': _diagonal(anti: false),
  r'\dmat': _diagonal(anti: false),
  r'\antidiagonalmatrix': _diagonal(anti: true),
  r'\admat': _diagonal(anti: true),

  // The package's demonstration.
  r'\homework': TokenMacro.parse(
    r'\div{\vb{E}}=\frac{\rho}{\epsilon_0} \qc \div{\vb{B}}=0 \qc'
    r' \curl{\vb{E}}=-\pdv{\vb{B}}{t}\qc'
    r' \curl{\vb{B}}=\mu_0\vb{J}+\frac{1}{c^2}\pdv{\vb{E}}{t}\qc'
    r' H\ket{\Psi}=i\hbar\pdv{}{t}\ket{\Psi}, \qq{all else follows.}',
  ),
};

/// `\evaluated`: `s g d[| d(|`, a vertical bar after the expression.
List<Object> _evaluated(_Args a) {
  final star = a.flag(0);
  List<Object> bar(String l, MacroArgument x) => [
    if (star) ...[r'\vphantom{', x, '}'],
    '\\left$l',
    if (star) ...[r'\smash{', x, '}'] else x,
    r'\vphantom{\int}\right\rvert',
  ];
  if (a.has(1)) {
    return [
      ...bar('.', a[1]),
      ..._grp(a.arg(2), '[', '|'),
      ..._grp(a.arg(3), '(', '|'),
    ];
  }
  if (a.has(2)) return [...bar('[', a[2]), ..._grp(a.arg(3), '(', '|')];
  if (a.has(3)) return bar('(', a[3]);
  return [r'\mathopen{}\mathclose{\left.\vphantom{\int}\right\rvert}'];
}

/// `\opbraces` for operator [op] (an argument, or TeX in [tex]).
FunctionMacro _opbracesWith(MacroArgument? op, [String? tex]) =>
    _opbraces(tex ?? _text(op!.tokens));
