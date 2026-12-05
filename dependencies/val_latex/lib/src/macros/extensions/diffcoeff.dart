part of 'extensions.dart';

// diffcoeff (v5): derivatives `\diff`, `\diffp`, `\difs`, `\difc`…,
// differentials `\dl`, Jacobians `\jacob`, the variants of diffcoeff5.def
// (`\diff.D.{f}{x}`) and `\difdef` for new ones. The template keys are
// those of diffcoeff.sty, spacing included (the natural width of each
// glue; stretch and shrink are dropped).

/// The keys every family starts from (diffcoeff.sty's DIF template).
const Map<String, String> _difBase = {
  'style': 'frac',
  'slash-tok': '/',
  'slash-sep': '0 mu',
  'derivand-sep': '3 mu plus 1 mu minus 2 mu',
  'op-symbol': r'\mathrm{d}',
  'op-order-nudge': '0 mu',
  'op-sub-nudge': '0 mu',
  'var-sup-nudge': '1 mu',
  'multi-term-sep': '2 mu plus 1 mu minus 1 mu',
  'term-sep-adjust': '-1 mu',
  'dots': r'\cdots',
  'long-var-wrap': 'd(v)',
  'lvwrap-Ldelim': r'\mleft(',
  'lvwrap-Rdelim': r'\mright)',
  'lvwrap-sup-nudge': '-1 mu',
  'difcc-var-ord': '^{#1}',
  'outer-Ldelim': r'\left(',
  'outer-Rdelim': r'\right)',
  'elbowroom': '0 mu',
  'sub-nudge': '-5 mu',
  '*inner-wrap': 'false',
  '*inner-Ldelim': '(',
  '*inner-Rdelim': ')',
  '*outer-Ldelim': r'\bigl[',
  '*outer-Rdelim': r'\bigr]',
  '*sub-nudge': '0 mu',
};

/// Each family's changes to [_difBase] (diffcoeff.sty's child templates):
/// `f` fraction, `s` slash, `c` compact, `p` their partial forms, `j`
/// Jacobian, `l` differential.
const Map<String, Map<String, String>> _difFamilies = {
  'f': {},
  'fp': {'op-symbol': r'\partial', 'op-order-nudge': '1 mu'},
  's': _difSlash,
  'sp': {..._difSlash, 'op-symbol': r'\partial', 'op-order-nudge': '1 mu'},
  'c': _difCompact,
  'cp': {..._difCompact, 'op-symbol': r'\partial', 'op-order-nudge': '1 mu'},
  'j': {'op-symbol': r'\partial', 'outer-Ldelim': '', 'outer-Rdelim': ''},
  'l': {'style': 'dl', 'outer-Ldelim': r'\,', 'outer-Rdelim': ''},
};

const Map<String, String> _difSlash = {
  'style': '/',
  'derivand-sep': '2 mu plus 1 mu minus 2 mu',
  'dots': r'\ldots',
  'outer-Ldelim': '(',
  'outer-Rdelim': ')',
  'sub-nudge': '0 mu',
  '*inner-wrap': 'true',
};

const Map<String, String> _difCompact = {
  'style': '_',
  'derivand-sep': '1 mu plus 1 mu minus 1 mu',
  'multi-term-sep': '1 mu',
  'term-sep-adjust': '0 mu',
  'dots': r'\ldots',
  'outer-Ldelim': r'\bigl(',
  'outer-Rdelim': r'\bigr)',
  'sub-nudge': '-2 mu',
};

const _sfracKeys = {
  'style': 'sfrac',
  'slash-sep': '-2 mu, -1 mu',
  'derivand-sep': '0 mu',
  'multi-term-sep': '0 mu',
  'term-sep-adjust': '0 mu',
  'var-sup-nudge': '0 mu',
  'lvwrap-sup-nudge': '0 mu',
};

/// diffcoeff5.def's variants: the families each is defined for, and its
/// keys.
const Map<String, List<(String, Map<String, String>)>> _difVariants = {
  'D': [
    ('f,s', {'op-symbol': r'\mathrm{D}'}),
    ('c', {'op-symbol': r'\mathrm{D}', 'op-sub-nudge': '-2 mu'}),
  ],
  "d'": [
    (
      'f,s,c',
      {'op-symbol': 'd', 'op-order-nudge': '1 mu', '*slash-sep': '0 mu, -1 mu'},
    ),
  ],
  "D'": [
    (
      'f,s',
      {'op-symbol': 'D', 'op-order-nudge': '1 mu', '*slash-sep': '-1 mu'},
    ),
    ('c', {'op-symbol': 'D', 'op-sub-nudge': '-2 mu'}),
  ],
  'gd': [
    ('f,s', {'op-symbol': r'\delta'}),
  ],
  'gD': [
    ('f,s', {'op-symbol': r'\Delta'}),
  ],
  'n': [
    (
      'f,s',
      {
        'op-symbol': r'\nabla',
        'op-symbol-alt': r'\mathrm{d}',
        '*slash-sep': '-2mu, 0mu',
      },
    ),
  ],
  't': [
    (
      'f,fp',
      {
        'style': 'tfrac',
        'derivand-sep': '1 mu plus 1 mu minus 1 mu',
        'multi-term-sep': '0 mu',
        'term-sep-adjust': '0 mu',
        'lvwrap-sup-nudge': '0 mu',
        'outer-Ldelim': r'\bigl(',
        'outer-Rdelim': r'\bigr)',
        'elbowroom': '-2 mu',
        'sub-nudge': '-3 mu',
      },
    ),
  ],
  ']': [
    (
      'f,fp,s,sp',
      {
        'outer-Ldelim': r'\left[',
        'outer-Rdelim': r'\right]',
        'elbowroom': '1 mu',
        'sub-nudge': '0 mu',
      },
    ),
  ],
  '(dv)': [
    ('f,fp', {'long-var-wrap': '(dv)'}),
  ],
  'dv': [
    ('f,fp', {'long-var-wrap': 'dv'}),
  ],
  'dv_': [
    ('f,fp', {'long-var-wrap': 'dv', 'var-sup-nudge': '-1 mu'}),
  ],
  's': [
    ('s', {..._sfracKeys, '*slash-sep': '-1 mu, -1 mu'}),
    ('sp', _sfracKeys),
  ],
  'sd': [
    ('s', {..._sfracKeys, 'op-symbol': r'\delta'}),
  ],
  '0': [
    (
      's,sp',
      {
        'style': 'auto',
        'outer-Ldelim': r'\left[',
        'outer-Rdelim': r'\right]',
        'sub-nudge': '0 mu',
        '*inner-Ldelim': r'\mleft(',
        '*inner-Rdelim': r'\mright)',
        '*outer-Ldelim': r'\left[',
        '*outer-Rdelim': r'\right]',
      },
    ),
  ],
  '1': [
    (
      's,sp',
      {
        'style': 'big',
        'outer-Ldelim': r'\bigl(',
        'outer-Rdelim': r'\bigr)',
        'sub-nudge': '-2 mu',
        '*inner-wrap': 'true',
        '*inner-Ldelim': r'\bigl(',
        '*inner-Rdelim': r'\bigr)',
        '*outer-Ldelim': r'\bigl[',
        '*outer-Rdelim': r'\bigr]',
      },
    ),
  ],
  'cd': [
    ('s,sp', {'dots': r'\cdots'}),
  ],
  '|': [
    (
      'f,fp,s,sp',
      {
        'outer-Ldelim': r'\left.',
        'outer-Rdelim': r'\right|',
        'sub-nudge': '0 mu',
      },
    ),
  ],
  'bD': [
    ('c', {'op-symbol': r'\mathbf{D}', 'op-sub-nudge': '-2 mu'}),
  ],
  'dl': [
    (
      'c,cp',
      {'style': 'dl', 'multi-term-sep': '1 mu', 'term-sep-adjust': '-1 mu'},
    ),
  ],
  'd^': [
    (
      'c,cp',
      {'style': 'd^', 'multi-term-sep': '1 mu', 'term-sep-adjust': '-1 mu'},
    ),
  ],
  'cc': [
    (
      'cp',
      {
        'style': 'cc',
        'op-order-nudge': '1 mu',
        'multi-term-sep': '0 mu',
        'term-sep-adjust': '-1 mu',
        'var-sup-nudge': '0 mu',
      },
    ),
  ],
  'p': [
    ('l', {'op-symbol': r'\partial'}),
  ],
  'b': [
    ('l', {'op-symbol': r'\mathrm{d}\mathbf'}),
  ],
  'dn': [
    ('l', {'style': 'd^'}),
  ],
  '+': [
    (
      'l',
      {
        'multi-term-sep': '0 mu +',
        'term-sep-adjust': '0 mu',
        'outer-Ldelim': '',
      },
    ),
  ],
  '-': [
    (
      'l',
      {
        'multi-term-sep': '0 mu -',
        'term-sep-adjust': '0 mu',
        'outer-Ldelim': '',
      },
    ),
  ],
  '/': [
    ('j', {'style': '/'}),
  ],
  'bk': [
    (
      's',
      {
        'slash-tok': '',
        'op-symbol': '',
        'multi-term-sep': r'3mu\middle|\mskip3mu',
        'outer-Ldelim': r'\left\langle',
        'outer-Rdelim': r'\right\rangle',
      },
    ),
  ],
};

/// A `.variant.` after a diffcoeff command, or null.
String? _difVariant(MacroExpander e) {
  e.skipRawSpaces();
  if (!_nextIs(e, '.')) return null;
  e.popRaw();
  return _text(_until(e, '.', '.').tokens).trim();
}

/// The keys of [family] with [variant]: the base, the family's, a
/// `\difdef` of the family's defaults, then the variant's (a `\difdef` of
/// this parse first, else diffcoeff5.def's).
Map<String, String> _difKeys(MacroExpander e, String? variant, String family) {
  final defaults = e.macros['\\diffcoeff@$family@'];
  final defined = variant == null
      ? null
      : e.macros['\\diffcoeff@$family@$variant'];
  // Without a \difdef of this parse the keys are always the same.
  if (defaults is! TokenMacro && defined is! TokenMacro) {
    return _difBuiltinKeys['$family@${variant ?? ''}'] ??= Map.unmodifiable(
      _difKeysFrom(null, variant, null, family),
    );
  }
  return _difKeysFrom(defaults, variant, defined, family);
}

final Map<String, Map<String, String>> _difBuiltinKeys = {};

Map<String, String> _difKeysFrom(
  MacroDefinition? defaults,
  String? variant,
  MacroDefinition? defined,
  String family,
) {
  final keys = {..._difBase, ...?_difFamilies[family]};
  if (defaults is TokenMacro) keys.addAll(_difParseKeys(_text(defaults.body)));
  if (variant == null) return keys;
  if (defined is TokenMacro) {
    keys.addAll(_difParseKeys(_text(defined.body)));
  } else {
    for (final (families, variantKeys)
        in _difVariants[variant] ?? const <(String, Map<String, String>)>[]) {
      if (families.split(',').contains(family)) keys.addAll(variantKeys);
    }
  }
  return keys;
}

/// `key = value, …`; a braced value may hold commas.
Map<String, String> _difParseKeys(String text) {
  final pairs = <String>[];
  var depth = 0, start = 0;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == '{') depth++;
    if (c == '}') depth--;
    if (c == ',' && depth == 0) {
      pairs.add(text.substring(start, i));
      start = i + 1;
    }
  }
  pairs.add(text.substring(start));
  return {
    for (final pair in pairs)
      if (pair.contains('='))
        pair.substring(0, pair.indexOf('=')).trim(): () {
          var v = pair.substring(pair.indexOf('=') + 1).trim();
          if (v.startsWith('{') && v.endsWith('}')) {
            v = v.substring(1, v.length - 1);
          }
          return v;
        }(),
  };
}

/// `\mskip` for a glue key's value, its stretch and shrink dropped
/// (`3 mu plus 1 mu minus 2 mu` → `\mskip3mu`); empty for zero. Material
/// after the glue (`0 mu +`) is kept.
String _difSkip(String? value) {
  if (value == null) return '';
  final cached = _difSkips[value];
  if (cached != null) return cached;
  // Bounded: \difdef can bring any value.
  if (_difSkips.length >= 256) _difSkips.clear();
  return _difSkips[value] = _difSkipOf(value);
}

/// [_difSkip] by key value: the values are few, the regular expressions
/// slow.
final Map<String, String> _difSkips = {};

final _difStretch = RegExp(r'\s*(plus|minus)\s*-?[\d.]+\s*(mu|fil+)');
final _difMu = RegExp(r'(-?[\d.]+)\s*mu');
final _difGlue = RegExp(r'^(-?[\d.]+)mu');

String _difSkipOf(String value) {
  final v = value
      .replaceAll(_difStretch, '')
      .replaceAllMapped(_difMu, (m) => '${m[1]}mu')
      .trim();
  final glue = _difGlue.firstMatch(v);
  if (glue == null) return v;
  final rest = v.substring(glue.end);
  final zero = double.tryParse(glue[1]!) == 0;
  return '${zero ? '' : '\\mskip${glue[0]}'}$rest';
}

/// [a] then [b], with a space between when [a] ends in a control word
/// and [b] starts with a letter (`\partial f`, not `\partialf`).
String _difCat(String a, String b) =>
    _endsWithControlWord(a) && _startsWithLetter(b) ? '$a $b' : '$a$b';

final _difOneToken = RegExp(r'^(\\[a-zA-Z]+|\\.|[^\\{}])$');

/// Whether [tex] is one token or one group (diffcoeff's
/// `\tl_if_single`).
bool _difSingle(String tex) {
  final t = tex.trim();
  if (_difOneToken.hasMatch(t)) return true;
  if (t.startsWith('{') && t.endsWith('}')) {
    var depth = 0;
    for (var i = 0; i < t.length; i++) {
      if (t[i] == '{') depth++;
      if (t[i] == '}' && --depth == 0) return i == t.length - 1;
    }
  }
  return false;
}

/// `\difdef{families}{name}{keys}`: a variant, kept for this parse; an
/// empty name changes the families' defaults.
List<Token> _difdef(MacroExpander e, Token call) {
  final families = _text(e.readArgument().tokens);
  final name = _text(e.readArgument().tokens).trim();
  final keys = e.readArgument().tokens;
  for (final f in _splitCommas(families)) {
    final family = f.trim().isEmpty ? 'f' : f.trim();
    final previous = e.macros['\\diffcoeff@$family@$name'];
    // Editing an existing variant adds to its keys.
    e.macros.set(
      '\\diffcoeff@$family@$name',
      TokenMacro([
        if (previous is TokenMacro) ...[
          ...previous.body,
          ...Lexer(',').tokenize()..removeWhere((t) => t.isEof),
        ] else if (name.isNotEmpty)
          for (final (families, builtin)
              in _difVariants[name] ?? const <(String, Map<String, String>)>[])
            if (families.split(',').contains(family))
              ...Lexer(
                [
                  for (final MapEntry(:key, :value) in builtin.entries)
                    '$key={$value},',
                ].join(),
              ).tokenize().where((t) => !t.isEof),
        ...keys,
      ]),
    );
  }
  return const [];
}

/// diffcoeff's derivatives: `\diff.v.**[order]<…>{f}{x,y}[point]`, of
/// [family] `f`, `fp`, `s`, `sp`, `c` or `cp`.
FunctionMacro _diffcoeff(String family) => FunctionMacro((e, call) {
  final variant = _difVariant(e);
  final keys = _difKeys(e, variant, family);
  final group = family[0];
  // First star: the derivand after the fraction (always so in the
  // compact family); the second reverses the arguments.
  final append = _star(e) || group == 'c';
  final reverse = _star(e);
  String? key(String k) => append ? keys['*$k'] ?? keys[k] : keys[k];
  final op = keys['op-symbol']!;
  // The denominator's operator: op-symbol-alt, which the compact and
  // partial families ignore (diffcoeff.sty sets it to op-symbol there).
  final denominatorOp = family == 'f' || family == 's'
      ? keys['op-symbol-alt'] ?? op
      : op;
  final style = keys['style']!;
  final orderSpec = e.readOptionalArgument();
  if (_nextIs(e, '<')) {
    e.popRaw();
    _until(e, '<', '>');
  }
  var f = e.readArgument();
  if (f.incomplete) return _out(call, f.end, [r'\frac{', op, f]);
  var x = e.readArgument();
  if (reverse) (f, x) = (x, f);
  var end = x.end;
  MacroArgument? point;
  if (!x.incomplete) {
    point = e.readOptionalArgument();
    if (point != null) end = point.end;
  }
  final vars = [
    for (final v in _splitCommas(_text(x.tokens)))
      if (v.trim().isNotEmpty) v.trim(),
  ];
  final orders = orderSpec == null
      ? const <String>[]
      : _splitCommas(_text(orderSpec.tokens));
  // The order of each variable, and the total.
  final perVar = [
    for (final (i, _) in vars.indexed)
      i < orders.length && orders[i].trim().isNotEmpty
          ? orders[i].trim()
          : (vars.length == 1 && orders.length == 1 ? orders[0].trim() : '1'),
  ];
  final numeric = perVar.every((o) => int.tryParse(o) != null);
  final total = numeric
      ? '${perVar.fold(0, (s, o) => s + int.parse(o))}'
      : perVar.where((o) => o != '1').join('+');
  final opOrder = _difSkip(keys['op-order-nudge']);
  final varSup = _difSkip(keys['var-sup-nudge']);
  final termSep = _difSkip(keys['multi-term-sep']);
  final adjust = _difSkip(keys['term-sep-adjust']);
  final fn = _text(f.tokens);
  // The derivand, with its separation when it is long or appended.
  final derivand =
      '${append || !_difSingle(fn) ? _difSkip(key('derivand-sep')) : ''}$fn';

  String item(String v, String o) {
    final op = denominatorOp;
    if (o == '1') return '$op $v';
    if (_difSingle(v)) return '$op $v^{$varSup$o}';
    final sup = _difSkip(keys['lvwrap-sup-nudge']);
    return switch (keys['long-var-wrap']) {
      'dv' => '$op{}$v^{$sup$o}',
      '(dv)' => '($op $v)^{$sup$o}',
      _ =>
        '$op${keys['lvwrap-Ldelim']}$v${keys['lvwrap-Rdelim']}'
            '^{$sup$o}',
    };
  }

  final String core;
  if (group == 'c' && style == 'cc') {
    // cc: the variables coalesced into one subscript, each order by
    // difcc-var-ord; the total order on the operator.
    final sub = [
      for (final (i, v) in vars.indexed)
        perVar[i] == '1'
            ? v
            : '$v${keys['difcc-var-ord']!.replaceAll('#1', '$varSup${perVar[i]}')}',
    ].join(termSep);
    final order = total == '1' ? '' : '^{$opOrder$total}';
    core = _difCat(
      '${op}_{${_difSkip(keys['op-sub-nudge'])}{}$sub}$order',
      derivand,
    );
  } else if (group == 'c') {
    final vphantom = numeric ? '' : perVar.where((o) => o != '1').join();
    final terms = [
      for (final (i, v) in vars.indexed)
        switch (style) {
          // The order on the operator, the variables as written.
          'd^' || 'dl' => '$op^{$opOrder${perVar[i]}}_{$v}',
          _ =>
            '${op}_{${_difSkip(keys['op-sub-nudge'])}{}$v}'
                '${perVar[i] == '1' && vphantom.isEmpty ? '' : '^{$opOrder${vphantom.isEmpty ? '' : '\\vphantom{$vphantom}'}${perVar[i] == '1' ? '' : perVar[i]}}'}',
        },
    ];
    core = _difCat(terms.join(termSep), derivand);
  } else {
    final numerator = total == '1' ? op : '$op^{$opOrder$total}';
    final items = <String>[];
    for (final (i, v) in vars.indexed) {
      final last = i == vars.length - 1;
      final ordered = perVar[i] != '1';
      items.add(
        '${item(v, perVar[i])}'
        '${last ? '' : '${ordered ? adjust : ''}$termSep${ordered ? adjust : ''}'}',
      );
    }
    final denominator = items.join();
    var top = append ? numerator : _difCat(numerator, derivand);
    // *op-set-left: the operator at the left of the numerator (after
    // *italic-nudge), which is as wide as the denominator.
    if (append && keys['*op-set-left'] == 'true') {
      top =
          '\\mathrlap{${_difSkip(keys['*italic-nudge'])}$top}'
          '\\hphantom{$denominator}';
    }
    final after = append ? derivand : '';
    switch (style) {
      case 'frac' || 'tfrac' || 'dfrac':
        core = '\\$style{$top}{$denominator}$after';
      default:
        final sep = _splitCommas(key('slash-sep') ?? '');
        final left = _difSkip(sep.isEmpty ? null : sep.first);
        final right = _difSkip(sep.isEmpty ? null : sep.last);
        final slash = keys['slash-tok']!;
        final wrap = append && key('inner-wrap') == 'true';
        final (open, close) = wrap
            ? (keys['*inner-Ldelim']!, keys['*inner-Rdelim']!)
            : ('', '');
        final fraction = switch (style) {
          'sfrac' => '{}^{$top}$left$slash$right{}_{$denominator}',
          'auto' =>
            '\\left.$top\\vphantom{$denominator}$left'
                '\\middle$slash$right$denominator\\right.',
          'big' ||
          'Big' ||
          'bigg' ||
          'Bigg' => '$top$left\\$style$slash$right$denominator',
          _ => '$top$left$slash$right$denominator',
        };
        core = _difCat('$open$fraction$close', after);
    }
  }
  if (point == null) return _out(call, end, ['{$core}']);
  final inner = append && key('inner-wrap') == 'true';
  final l = inner ? keys['*outer-Ldelim']! : keys['outer-Ldelim']!;
  final r = inner ? keys['*outer-Rdelim']! : keys['outer-Rdelim']!;
  final elbow = _difSkip(keys['elbowroom']);
  final sub = _difSkip(inner ? keys['*sub-nudge'] : keys['sub-nudge']);
  return _out(call, end, [
    '{$l$elbow$core$elbow$r',
    if (_text(point.tokens).trim().isNotEmpty) ...['_{$sub', point, '}'],
    '}',
  ]);
});

/// `\dl.v.[order]{x,y}`: differentials, separated by the variant's
/// multi-term-sep, after its outer-Ldelim (a thin space).
final _dl = FunctionMacro((e, call) {
  final keys = _difKeys(e, _difVariant(e), 'l');
  final op = keys['op-symbol']!;
  final order = e.readOptionalArgument();
  final x = e.readArgument();
  final n = order == null ? null : _text(order.tokens).trim();
  final ordered = n != null && n != '1';
  final opOrder = _difSkip(keys['op-order-nudge']);
  final varSup = _difSkip(keys['var-sup-nudge']);
  final terms = [
    for (final v in _splitCommas(_text(x.tokens)))
      if (v.trim().isNotEmpty)
        keys['style'] == 'd^'
            ? '$op${ordered ? '^{$opOrder$n}' : ''} ${v.trim()}'
            : '$op ${v.trim()}${ordered ? '^{$varSup$n}' : ''}',
  ];
  final adjust = ordered ? _difSkip(keys['term-sep-adjust']) : '';
  final sep = '$adjust${_difSkip(keys['multi-term-sep'])}$adjust';
  final elbow = _difSkip(keys['elbowroom']);
  return _out(call, x.end, [
    '{${keys['outer-Ldelim']}$elbow${terms.join(sep)}$elbow'
        '${keys['outer-Rdelim']}}',
  ]);
});

/// `\jacob.v.{u,v}{x,y}`: ∂(u,v)/∂(x,y), as a fraction or slashed.
final _jacob = FunctionMacro((e, call) {
  final keys = _difKeys(e, _difVariant(e), 'j');
  final op = keys['op-symbol']!;
  final a = e.readArgument();
  final b = e.readArgument();
  final slash = keys['style'] == '/' || keys['style'] == 'sfrac';
  return _out(
    call,
    b.end,
    slash
        ? ['{$op(', a, ')/$op(', b, ')}']
        : ['\\frac{$op(', a, ')}{$op(', b, ')}'],
  );
});
