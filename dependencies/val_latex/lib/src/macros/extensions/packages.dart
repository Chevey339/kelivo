part of 'extensions.dart';

// Commands of LaTeX packages other than the extensions, transcribed from
// their sources in TeX Live (amsmath, amsxtra, mathtools, esint, tensor,
// slashed, centernot, extarrows, upgreek, bm, amsthm, fontmath.ltx). They
// are fallbacks: a definition of the same name wins.

/// A command that reads its arguments and drops them (layout hints with
/// nothing to show here: `\displaybreak[3]`, `\raisetag{6pt}`).
FunctionMacro _ignore(String spec) => _xparse(spec, (_) => const []);

/// mathtools: `\cramped[style]{…}` and the cramped laps.
FunctionMacro _cramped(String wrap) => _xparse(
  'o m',
  (a) => ['$wrap{\\cramped', ..._grp(a.arg(0), '[', ']'), '{', a[1], '}}'],
);

/// tensor's index list `^a_b^c`, each index staggered after the last.
List<Object> _staggered(List<Token> tokens) {
  final out = <Object>[];
  var i = 0;
  while (i < tokens.length) {
    final t = tokens[i];
    if (t.kind == TokenKind.character && (t.text == '^' || t.text == '_')) {
      // The index: a braced group or one token.
      final start = i + 1;
      var end = start;
      if (end < tokens.length &&
          tokens[end].kind == TokenKind.character &&
          tokens[end].text == '{') {
        var depth = 0;
        for (; end < tokens.length; end++) {
          final c = tokens[end];
          if (c.kind == TokenKind.character && c.text == '{') depth++;
          if (c.kind == TokenKind.character && c.text == '}') depth--;
          if (depth == 0) break;
        }
        end++;
      } else {
        end = start + 1;
      }
      out.addAll([
        '{}${t.text}{',
        tokens.sublist(start, end.clamp(start, tokens.length)),
        '}',
      ]);
      i = end;
    } else {
      if (t.kind != TokenKind.space) out.add([t]);
      i++;
    }
  }
  return out;
}

/// `\eqno` / `\leqno`: the rest of the row is its equation number.
List<Token> _eqno(MacroExpander e, Token call) {
  final tokens = <Token>[];
  var depth = 0;
  while (true) {
    final t = e.peekRaw();
    if (t.isEof) break;
    if (t.kind == TokenKind.character) {
      if (t.text == '{') depth++;
      if (t.text == '}') {
        if (depth == 0) break;
        depth--;
      }
      if (t.text == '&' && depth == 0) break;
    }
    if (depth == 0 &&
        t.isControl &&
        const {r'\\', r'\cr', r'\end'}.contains(t.text)) {
      break;
    }
    tokens.add(e.popRaw());
  }
  final end = tokens.isEmpty ? call.span.end : tokens.last.span.end;
  return _out(call, end, [r'\tag*{$', tokens, r'$}']);
}

/// commath's derivatives: `\od[n]{f}{x}`, in [style] when given.
FunctionMacro _commathDerivative(String op, [String style = '']) =>
    _xparse('o m m', (a) {
      final n = a.arg(0);
      return [
        if (style.isNotEmpty) '{$style',
        r'\frac{',
        op,
        if (n != null) ...['^{', n, '}'],
        a[1],
        '}{',
        op,
        a[2],
        if (n != null) ...['^{', n, '}'],
        '}',
        if (style.isNotEmpty) '}',
      ];
    });

/// commath's size argument `[n]` ([fallback] when absent or not a
/// size): `\big`… for 1–4, '' for -1 (automatic), null for 0 (none).
String? _commathSize(MacroArgument? n, int fallback) {
  var v = n == null ? fallback : int.tryParse(_text(n.tokens).trim());
  if (v == null || v < -1 || v > 4) v = fallback;
  return switch (v) {
    1 => r'\big',
    2 => r'\Big',
    3 => r'\bigg',
    4 => r'\Bigg',
    0 => null,
    _ => '',
  };
}

/// commath's `\del[n]{…}` and kin: [l] and [r] around the argument, in
/// the size `[n]` asks for, as an inner atom. [bang]: `\!` before sized
/// delimiters (`\envert`, `\enVert`).
FunctionMacro _commathSized(String l, String r, {bool bang = false}) =>
    _xparse('o m', (a) {
      final big = _commathSize(a.arg(0), -1);
      if (big == null) return [r'\mathinner{', l, '{', a[1], '}', r, '}'];
      final (open, close) = big.isEmpty
          ? (r'\left', r'\right')
          : ('${big}l', '${big}r');
      return [r'\mathinner{', if (bang) r'\!', '$open$l{', a[1], '}$close$r}'];
    });

/// commath's `\eval[n]{…}`: the argument and a bar, `\Biggr` by default.
final _commathEval = _xparse('o m', (a) {
  // -1, the default, is \Biggr here.
  final size = _commathSize(a.arg(0), -1);
  final big = size == '' ? r'\Bigg' : size;
  return [r'\mathinner{{', a[1], '}', big == null ? '' : '${big}r', r'\rvert}'];
});

/// commath's `\md{f}{n}{x}{i}{y}{j}`.
FunctionMacro _commathMixed(String frac, {bool inner = false}) =>
    _xparse('m m m m m m', (a) {
      List<Object> sup(MacroArgument x) =>
          x.tokens.isEmpty ? const [] : ['^{', x, '}'];
      return [
        if (inner) r'\mathinner{',
        '$frac{\\partial',
        ...sup(a[1]),
        ' ',
        a[0],
        r'}{\partial ',
        a[2],
        ...sup(a[3]),
        r'\partial ',
        a[4],
        ...sup(a[5]),
        '}',
        if (inner) '}',
      ];
    });

/// commath's `\abs`, `\norm` and `\eval` take a size, `[n]`; physics'
/// commands of the same names (the fallbacks without the package) do not.
/// With `[`, commath's meaning; otherwise physics'.
FunctionMacro _commathOrPhysics(String name, FunctionMacro commath) =>
    FunctionMacro((e, call) {
      if (_nextIs(e, '[') && _bracketCloses(e)) {
        return commath.expand(e, call);
      }
      return (_physics[name]! as FunctionMacro).expand(e, call);
    });

/// Whether the `[` next closes with `]` before any `|` (commath's
/// `\eval[2]{…}`, not physics' `\eval[x|_0^1`). Reads ahead and puts
/// back what it read.
bool _bracketCloses(MacroExpander e) {
  final read = <Token>[];
  var closes = false;
  var depth = 0;
  while (true) {
    final t = e.popRaw();
    if (t.isEof) break;
    read.add(t);
    if (t.kind != TokenKind.character || read.length == 1) continue;
    if (t.text == '{') depth++;
    if (t.text == '}') depth--;
    if (depth == 0 && t.text == '|') break;
    if (depth == 0 && t.text == ']') {
      closes = true;
      break;
    }
  }
  e.pushAll(read);
  return closes;
}

/// Commands that override physics' fallbacks of the same name.
final Map<String, MacroDefinition> _overPhysicsFallbacks = {
  r'\abs': _commathOrPhysics(
    r'\abs',
    _commathSized(r'\lvert', r'\rvert', bang: true),
  ),
  r'\norm': _commathOrPhysics(
    r'\norm',
    _commathSized(r'\lVert', r'\rVert', bang: true),
  ),
  r'\eval': _commathOrPhysics(r'\eval', _commathEval),
};

final Map<String, MacroDefinition> _packageMacros = {
  // ---- LaTeX kernel (fontmath.ltx, latex.ltx) --------------------------
  r'\relbar': TokenMacro.parse(r'\mathrel{\smash-}'),
  r'\Relbar': TokenMacro.parse(r'\mathrel{=}'),
  r'\joinrel': TokenMacro.parse(r'\mathrel{\mkern-3mu}'),
  r'\sqrtsign': TokenMacro.parse(r'\sqrt'),

  // ---- amsmath ------------------------------------------------------------
  // Capital accents: the same accents, for nesting (\Hat{\Hat{x}}).
  for (final (cap, accent) in const [
    ('Acute', 'acute'), ('Bar', 'bar'), ('Breve', 'breve'), //
    ('Check', 'check'), ('Ddot', 'ddot'), ('Dot', 'dot'),
    ('Grave', 'grave'), ('Hat', 'hat'), ('Tilde', 'tilde'), ('Vec', 'vec'),
  ])
    '\\$cap': TokenMacro.parse('\\$accent{#1}', numArgs: 1),
  r'\AmS': TokenMacro.parse(
    r'{\mathcal{A}\mkern-3mu\raisebox{-.5ex}{$\mathcal{M}$}\mkern-2.25mu'
    r'\mathcal{S}}',
  ),
  // bigstrut: the array strut (0.84 em high, 0.36 em deep) taller by
  // \bigstrutjot (2 pt) above, below ([t], [b]) or both.
  r'\bigstrut': _xparse('o', (a) {
    final which = a.has(0) ? _text(a[0].tokens).trim() : '';
    final height = 0.84 + (which == 'b' ? 0 : 0.2);
    final depth = 0.36 + (which == 't' ? 0 : 0.2);
    return [
      '\\rule[-${depth.toStringAsFixed(2)}em]{0pt}'
          '{${(height + depth).toStringAsFixed(2)}em}',
    ];
  }),
  r'\idotsint': TokenMacro.parse(r'\int\mkern-6mu\cdots\mkern-6mu\int'),
  r'\mspace': TokenMacro.parse(r'\mskip#1', numArgs: 1),
  r'\overunderset': TokenMacro.parse(
    r'\overset{#1}{\underset{#2}{#3}}',
    numArgs: 3,
  ),
  r'\thetag': TokenMacro.parse(r'(\text{#1})', numArgs: 1),
  r'\raisetag': _ignore('m'),
  r'\displaybreak': _ignore('o'),
  r'\allowdisplaybreaks': _ignore('o'),
  r'\nobreakdash': TokenMacro.parse(''),
  r'\shoveleft': TokenMacro.parse('#1', numArgs: 1),
  r'\shoveright': TokenMacro.parse('#1', numArgs: 1),
  r'\eqno': const FunctionMacro(_eqno),
  r'\leqno': const FunctionMacro(_eqno),

  // ---- amsxtra: accents as superscripts ------------------------------------
  r'\sphat': TokenMacro.parse(r'^{\hat{}}'),
  r'\spcheck': TokenMacro.parse(r'^{\vee}'),
  r'\sptilde': TokenMacro.parse(r'^{\sim}'),
  r'\spdot': TokenMacro.parse(r'^{\text{.}}'),
  r'\spddot': TokenMacro.parse(r'^{\text{..}}'),
  r'\spdddot': TokenMacro.parse(r'^{\text{...}}'),
  r'\spbreve': TokenMacro.parse(r'^{\breve{}}'),

  // ---- mathtools --------------------------------------------------------------
  r'\ordinarycolon': TokenMacro.parse(r'\mathord{:}'),
  r'\colondash': TokenMacro.parse(
    r'\vcentcolon\mathrel{\mkern-1.2mu}\mathrel{-}',
  ),
  r'\Colondash': TokenMacro.parse(
    r'\dblcolon\mathrel{\mkern-1.2mu}\mathrel{-}',
  ),
  r'\dashcolon': TokenMacro.parse(
    r'\mathrel{-}\mathrel{\mkern-1.2mu}\vcentcolon',
  ),
  r'\Dashcolon': TokenMacro.parse(
    r'\mathrel{-}\mathrel{\mkern-1.2mu}\dblcolon',
  ),
  r'\Approxcolon': TokenMacro.parse(r'\approx\mathrel{\mkern-1.2mu}\dblcolon'),
  r'\Simcolon': TokenMacro.parse(r'\sim\mathrel{\mkern-1.2mu}\dblcolon'),
  r'\ArrowBetweenLines': _xparse(
    's o',
    (a) => [if (a.has(1)) a[1] else r'\Updownarrow'],
  ),
  // mathtools: a box around both sides of an alignment. The left cell
  // draws the whole box (zero width) and takes the width of its left
  // part; the right cell keeps the right part's width. \boxed's frame is
  // 0.34 em (\fboxsep 3pt and the rule).
  r'\Aboxed': _xparse('m', (a) {
    final tokens = a[0].tokens;
    var depth = 0;
    var split = -1;
    for (var k = 0; k < tokens.length; k++) {
      final t = tokens[k];
      if (t.kind == TokenKind.character && t.text == '{') depth++;
      if (t.kind == TokenKind.character && t.text == '}') depth--;
      if (depth == 0 && t.kind == TokenKind.character && t.text == '&') {
        split = k;
        break;
      }
    }
    if (split < 0) return [r'\boxed{', tokens, '}'];
    final left = tokens.sublist(0, split);
    final right = tokens.sublist(split + 1);
    return [
      r'\mathrlap{\boxed{',
      left,
      right,
      r'}}\hphantom{\boxed{',
      left,
      r'}}\mkern-6.12mu&\hphantom{{}',
      right,
      r'}\mkern6.12mu',
    ];
  }),
  r'\adjustlimits': TokenMacro.parse(''),
  r'\crampedclap': _cramped(r'\mathclap'),
  r'\crampedllap': _cramped(r'\mathllap'),
  r'\crampedrlap': _cramped(r'\mathrlap'),
  r'\crampedsubstack': TokenMacro.parse(r'\substack{#1}', numArgs: 1),
  r'\mathmbox': TokenMacro.parse('#1', numArgs: 1),
  r'\splitfrac': TokenMacro.parse(
    r'\genfrac{}{}{0pt}{1}{\textstyle #1\quad}{\textstyle\quad #2}',
    numArgs: 2,
  ),
  r'\splitdfrac': TokenMacro.parse(
    r'\genfrac{}{}{0pt}{0}{#1\quad}{\quad #2}',
    numArgs: 2,
  ),
  r'\xLongleftarrow': TokenMacro.parse(r'\xLeftarrow'),
  r'\xLongrightarrow': TokenMacro.parse(r'\xRightarrow'),
  r'\xlongleftarrow': TokenMacro.parse(r'\xleftarrow'),
  r'\xlongrightarrow': TokenMacro.parse(r'\xrightarrow'),
  r'\xLongleftrightarrow': TokenMacro.parse(r'\xLeftrightarrow'),
  r'\xlongleftrightarrow': TokenMacro.parse(r'\xleftrightarrow'),
  r'\vdotswithin': TokenMacro.parse(r'\vdots', numArgs: 1),
  r'\shortvdotswithin': TokenMacro.parse(r'\vdots', numArgs: 1),
  r'\xmathstrut': _xparse('o m', (_) => const [r'\mathstrut']),
  r'\refeq': TokenMacro.parse(r'\ref{#1}', numArgs: 1),
  r'\noeqref': _ignore('m'),
  r'\mathtoolsset': _ignore('m'),
  r'\SwapAboveDisplaySkip': TokenMacro.parse(''),
  // mathtools' own definition: the line starts n em left of the others.
  r'\MoveEqLeft': _xparse('o', (a) {
    final n = a.has(0) ? _text(a[0].tokens).trim() : '2';
    return ['\\kern${n}em&\\kern-${n}em'];
  }),
  // A box of the given width, its content left, right or centred in it.
  r'\mathmakebox': _xparse('o o m', (a) {
    final width = a.has(0) ? parseDimension(_text(a[0].tokens).trim()) : null;
    if (width == null) return [a[2]];
    final pos = a.has(1) ? _text(a[1].tokens).trim() : 'c';
    final half = '${width.value / 2}${width.unit.name}';
    return switch (pos) {
      'l' => [r'\mathrlap{', a[2], '}\\hspace{$width}'],
      'r' => ['\\hspace{$width}\\mathllap{', a[2], '}'],
      _ => ['\\hspace{$half}\\mathclap{', a[2], '}\\hspace{$half}'],
    };
  }),

  // ---- esint ---------------------------------------------------------------------
  r'\dotsint': TokenMacro.parse(r'\int\mkern-6mu\cdots\mkern-6mu\int'),

  // ---- tensor --------------------------------------------------------------------
  r'\indices': _xparse('s m', (a) {
    if (a.flag(0)) return [a[1]];
    return _staggered(a[1].tokens);
  }),
  r'\tensor': _xparse('s o m m', (a) {
    if (a.flag(0)) {
      return [
        if (a.has(1)) ...['{}', a[1]],
        a[2],
        a[3],
      ];
    }
    return [
      if (a.has(1)) ..._staggered(a[1].tokens),
      '{',
      a[2],
      '}',
      ..._staggered(a[3].tokens),
    ];
  }),
  r'\nuclide': _xparse(
    'o o m',
    (a) => [
      r'\prescript{',
      ...?(a.has(0) ? [a[0]] : null),
      '}{',
      ...?(a.has(1) ? [a[1]] : null),
      r'}{\mathrm{',
      a[2],
      '}}',
    ],
  ),

  // ---- ragged2e: alignment inside a cell, set by the column here ---------
  r'\RaggedRight': TokenMacro.parse(''),
  r'\RaggedLeft': TokenMacro.parse(''),
  r'\Centering': TokenMacro.parse(''),

  // ---- bm --------------------------------------------------------------------
  r'\hm': TokenMacro.parse(r'\bm{#1}', numArgs: 1),

  // ---- accents ------------------------------------------------------------------
  r'\accentset': TokenMacro.parse(r'\overset{#1}{#2}', numArgs: 2),
  r'\underaccent': TokenMacro.parse(r'\underset{#1{}}{#2}', numArgs: 2),
  r'\undertilde': TokenMacro.parse(r'\utilde{#1}', numArgs: 1),
  r'\ring': TokenMacro.parse(r'\mathring{#1}', numArgs: 1),
  // yhmath: a ring over a horizontal parenthesis, in display size
  // (`\overset{\smash{\lower1.333ex\hbox{$\displaystyle\ring{}$}}}…`);
  // lowered 1.6ex here, where \mathring{} sits higher than \ring{}.
  r'\widering': TokenMacro.parse(
    r'\overset{\displaystyle\smash{\raisebox{-1.6ex}{$\mathring{}$}}}'
    r'{\wideparen{#1}}',
    numArgs: 1,
  ),

  // ---- nccmath: medium size, 80% of the text in display style ---------------
  r'\medmath': TokenMacro.parse(
    r'\mathord{\raise{0.05em}{\footnotesize\displaystyle #1}}',
    numArgs: 1,
  ),
  r'\medop': TokenMacro.parse(
    r'\mathop{\medmath{#1}}\displaylimits',
    numArgs: 1,
  ),
  r'\medint': TokenMacro.parse(r'\mathop{\medmath{\int}}\nolimits'),
  r'\mfrac': TokenMacro.parse(r'\medmath{\frac{#1}{#2}}', numArgs: 2),
  r'\mbinom': TokenMacro.parse(
    r'\Bigl(\medmath{\genfrac{}{}{0pt}{}{#1}{#2}}\Bigr)',
    numArgs: 2,
  ),
  r'\underrel': TokenMacro.parse(r'\mathrel{\underset{#2}{#1}}', numArgs: 2),
  r'\eqalign': TokenMacro.parse(r'\begin{aligned}#1\end{aligned}', numArgs: 1),
  r'\useshortskip': TokenMacro.parse(''),

  // ---- commath ------------------------------------------------------------------
  r'\dif': TokenMacro.parse(r'\mathop{}\!\mathrm{d}'),
  r'\Dif': TokenMacro.parse(r'\mathop{}\!\mathrm{D}'),
  r'\od': _commathDerivative(r'\mathrm{d}'),
  r'\pd': _commathDerivative(r'\partial '),
  r'\dod': _commathDerivative(r'\mathrm{d}', r'\displaystyle'),
  r'\dpd': _commathDerivative(r'\partial ', r'\displaystyle'),
  r'\tod': _commathDerivative(r'\mathrm{d}', r'\textstyle'),
  r'\tpd': _commathDerivative(r'\partial ', r'\textstyle'),
  // Delimiters sized by `[n]`: -1 (the default) \left…\right, 0 none,
  // 1–4 \big…\Bigg.
  r'\del': _commathSized('(', ')'),
  r'\sbr': _commathSized('[', ']'),
  r'\cbr': _commathSized(r'\{', r'\}'),
  r'\envert': _commathSized(r'\lvert', r'\rvert', bang: true),
  r'\enVert': _commathSized(r'\lVert', r'\rVert', bang: true),
  r'\intoo': _commathSized('(', ')'),
  r'\intcc': _commathSized('[', ']'),
  r'\intco': _commathSized('[', ')'),
  r'\intoc': _commathSized('(', ']'),
  r'\sVert': _xparse('O{0}', (a) {
    final big = _commathSize(a[0], 0);
    return [
      r'\mathinner{',
      if (big != null && big.isNotEmpty) '${big}r',
      r'\rvert}',
    ];
  }),
  // \md{f}{n}{x}{i}{y}{j}: the mixed partial ∂ⁿf/∂xⁱ∂yʲ.
  r'\md': _commathMixed(r'\frac'),
  r'\tmd': _commathMixed(r'\tfrac', inner: true),
  r'\dmd': _commathMixed(r'\dfrac', inner: true),
  // References, as commath words them.
  for (final (name, word) in const [
    ('thmref', 'Theorem~'), ('exref', 'Example~'), //
    ('defnref', 'Definition~'), ('secref', r'\S'), ('lemref', 'Lemma~'),
    ('propref', 'Proposition~'), ('remref', 'Remark~'), ('figref', 'Figure~'),
    ('colref', 'Corollary~'), ('appref', 'Appendix~'),
    ('assref', 'Assumption~'),
  ])
    '\\$name': TokenMacro.parse('\\text{$word}\\ref{#1}', numArgs: 1),
  r'\fullfunction': TokenMacro.parse(
    r'\begin{aligned}#1\colon #2&\to #3\\#4&\mapsto #5\end{aligned}',
    numArgs: 5,
  ),

  // ---- units ---------------------------------------------------------------------
  r'\unitfrac': _xparse(
    'o m m',
    (a) => [
      if (a.has(0)) ...[a[0], r'\,'],
      r'\nicefrac{\mathrm{',
      a[1],
      r'}}{\mathrm{',
      a[2],
      '}}',
    ],
  ),

  // ---- mleftright: \left…\right that space as an opening and a closing
  // symbol do.
  r'\mleft': _mleft,

  // ---- xcolor, colortbl ------------------------------------------------------
  r'\definecolor': _defineColor(),
  r'\providecolor': _defineColor(provide: true),
  r'\colorlet': _defineColor(let: true),
  // `>{\columncolor{…}}` puts it in every cell of the column; the
  // overhangs (`[left][right]`) have nothing to extend here.
  r'\columncolor': _xparse(
    'o m o o',
    (a) => [r'\cellcolor', ..._grp(a.arg(0), '[', ']'), '{', a[1], '}'],
  ),

  // ---- MathJax's own commands (its extensions, not LaTeX packages) -------
  // \unicode[font]{x263A} or {9786}: the character (a font or a
  // height,depth option has nothing to choose here).
  r'\unicode': FunctionMacro((e, call) {
    e.readOptionalArgument();
    e.readOptionalArgument();
    final a = e.readArgument();
    if (a.incomplete) return const [];
    final s = _text(a.tokens).trim();
    final hex = RegExp(r'^(?:0?[xX]|U\+)([0-9A-Fa-f]+)$').firstMatch(s);
    final cp = hex != null ? int.tryParse(hex[1]!, radix: 16) : int.tryParse(s);
    if (cp == null || cp > 0x10FFFF) {
      e.report(
        Diagnostic(
          code: 'invalidCharacter',
          message: "Invalid character code '$s' for \\unicode",
          span: SourceSpan(call.span.start, a.end),
        ),
      );
      return const [];
    }
    return _out(call, a.end, ['\\char"${cp.toRadixString(16).toUpperCase()}']);
  }),
  // Configuration: nothing to load or set.
  r'\require': _ignore('m'),
  r'\setOptions': _ignore('o m'),
  // braket's sized \ketbra.
  r'\Ketbra': TokenMacro.parse(
    r'\left\vert{#1}\middle\rangle\!\middle\langle{#2}\right\vert',
    numArgs: 2,
  ),
  r'\upomicron': TokenMacro.parse(r'\mathrm{ο}'),
  r'\stackbin': TokenMacro.parse(r'\mathbin{\mathop{#2}\limits^{#1}}'),
  // \Space{width}{height}{depth}: blank space of that size.
  r'\Space': TokenMacro.parse(
    r'\rule{0pt}{#2}\rule[-#3]{0pt}{#3}\hspace{#1}',
    numArgs: 3,
  ),
  // The action extension: a still formula shows the first of the
  // toggled expressions and leaves tooltips out.
  r'\toggle': FunctionMacro((e, call) {
    final first = e.readArgument();
    var end = first.end;
    while (true) {
      e.skipRawSpaces();
      final t = e.peekRaw();
      if (t.isEof) break;
      if (t.isControl && t.text == r'\endtoggle') {
        e.popRaw();
        end = t.span.end;
        break;
      }
      // No \endtoggle: the expressions end with the braced ones.
      if (t.kind != TokenKind.character || t.text != '{') break;
      final a = e.readArgument();
      end = a.end;
      if (a.incomplete) break;
    }
    return _out(call, end, ['{', first, '}']);
  }),
  r'\mathtip': TokenMacro.parse('{#1}', numArgs: 2),
  r'\texttip': TokenMacro.parse('{#1}', numArgs: 2),

  // ---- stmaryrd's arrow pieces and wasysym's composites.
  // \arrownot, \Arrownot: a slash to strike through the next arrow.
  r'\arrownot': TokenMacro.parse(r'\not'),
  r'\Arrownot': TokenMacro.parse(r'\not'),
  // The bar of ↦ and ⤇ (before an arrow) and of ↤ and ⤆ (after one), of
  // no width (fontmath.ltx, stmaryrd).
  r'\mapstochar': TokenMacro.parse(
    r'\mathrel{\mathrlap{\mkern1mu\rule[0.07em]{0.04em}{0.36em}}}',
  ),
  r'\Mapstochar': TokenMacro.parse(
    r'\mathrel{\mathrlap{\mkern1mu\rule[0em]{0.04em}{0.5em}}}',
  ),
  r'\mapsfromchar': TokenMacro.parse(
    r'\mathrel{\mathllap{\rule[0.07em]{0.04em}{0.36em}\mkern1mu}}',
  ),
  r'\Mapsfromchar': TokenMacro.parse(
    r'\mathrel{\mathllap{\rule[0em]{0.04em}{0.5em}\mkern1mu}}',
  ),
  // \HF: two of \AC's waves, one above the other.
  r'\HF': TokenMacro.parse(
    r'\mbox{\rlap{\raisebox{-0.09em}{$\AC$}}\raisebox{0.09em}{$\AC$}}',
  ),
  r'\APLminus': TokenMacro.parse(r'\raisebox{0.3em}{$-$}'),

  // ---- textcomp (TS1) glyphs with no Unicode character, after txsymbol.mf:
  // dashes 12 u and 13.5 u long at 0.618 of the x-height, and the straight
  // quotes dropped to the baseline.
  r'\texttwelveudash': TokenMacro.parse(r'\rule[0.25em]{0.667em}{0.04em}'),
  r'\textthreequartersemdash': TokenMacro.parse(
    r'\rule[0.25em]{0.75em}{0.04em}',
  ),
  r'\textquotestraightbase': TokenMacro.parse(
    r'\raisebox{-0.36em}{\textquotesingle}',
  ),
  r'\textquotestraightdblbase': TokenMacro.parse(
    r'\raisebox{-0.36em}{\textquotedbl}',
  ),

  // ---- diffcoeff ------------------------------------------------------------------
  r'\diff': _diffcoeff('f'),
  r'\diffp': _diffcoeff('fp'),
  r'\difs': _diffcoeff('s'),
  r'\difsp': _diffcoeff('sp'),
  r'\difc': _diffcoeff('c'),
  r'\difcp': _diffcoeff('cp'),
  r'\diffr': _diffcoeff('f'),
  r'\dl': _dl,
  r'\difl': _dl,
  r'\jacob': _jacob,
  r'\difj': _jacob,
  r'\difdef': const FunctionMacro(_difdef),
  // \difsfrac{f}{x}: a split-level slash fraction without operators.
  r'\difsfrac': _xparse('o m m', (a) => ['{}^{', a[1], '}/{}_{', a[2], '}']),

  // ---- amsthm ------------------------------------------------------------------
  r'\qedhere': TokenMacro.parse(''),
  r'\openbox': TokenMacro.parse(r'\square'),
  r'\textsquare': TokenMacro.parse(r'\square'),
  r'\mathqed': TokenMacro.parse(r'\quad\square'),
  r'\proofname': TokenMacro.parse(r'\text{Proof}'),

  // ---- mathabx: dot accents over a wide parenthesis -------------------------
  for (final (name, dot) in const [
    ('widedot', 'dot'), ('wideddot', 'ddot'), //
    ('widedddot', 'dddot'), ('wideddddot', 'ddddot'),
  ])
    '\\$name': TokenMacro.parse('\\$dot{\\wideparen{#1}}', numArgs: 1),
  // ---- mathtools: the rest of its commands ------------------------------
  // LaTeX's own braces, which mathtools keeps under these names.
  r'\LaTeXunderbrace': TokenMacro.parse(r'\underbrace'),
  r'\LaTeXoverbrace': TokenMacro.parse(r'\overbrace'),
  // \nuparrow, \ndownarrow: mathtools rotates \nrightarrow and
  // \nleftarrow (and reflects them, so the stroke leans as in theirs): an
  // arrow struck through.
  r'\nuparrow': TokenMacro.parse(r'\mathrel{\centernot\uparrow}'),
  r'\ndownarrow': TokenMacro.parse(r'\mathrel{\centernot\downarrow}'),
  // End the row; the space they also remove is not modelled.
  r'\MTFlushSpaceAbove': TokenMacro.parse(r'\\'),
  r'\MTFlushSpaceBelow': TokenMacro.parse(r'\\'),
  // Changes how a \DeclarePairedDelimiter command wraps its argument;
  // not modelled.
  r'\reDeclarePairedDelimiterInnerWrapper': _ignore('m m m'),
  r'\newgathered': const FunctionMacro(_defineGathered),
  r'\renewgathered': const FunctionMacro(_defineGathered),
  r'\newcases': const FunctionMacro(_defineCases),
  r'\renewcases': const FunctionMacro(_defineCases),
  // MathJax's text-mode laps (its mathtools extension).
  r'\textllap': TokenMacro.parse(r'\llap{#1}', numArgs: 1),
  r'\textrlap': TokenMacro.parse(r'\rlap{#1}', numArgs: 1),
  r'\textclap': TokenMacro.parse(r'\clap{#1}', numArgs: 1),

  // ---- extpfeil: \newextarrow{\cs}{spacing}{pieces}; MathJax's
  // \Newextarrow{\cs}{lspace,rspace}{code point}.
  r'\newextarrow': const FunctionMacro(_newExtArrow),
  r'\Newextarrow': const FunctionMacro(_newExtArrow),

  // ---- interval -----------------------------------------------------------
  r'\interval': _interval(''),
  r'\ointerval': _interval('open,'),
  r'\linterval': _interval('open left,'),
  r'\rinterval': _interval('open right,'),
  r'\intervalconfig': const FunctionMacro(_intervalConfig),

  // ---- empheq: its delimiters (\DeclareLeftDelimiter…), sized to the
  // display they are given to with left= and right=; alone, to nothing.
  for (final (l, r) in const [
    ('lbrace', 'rbrace'), ('lbrack', 'rbrack'), ('langle', 'rangle'), //
    ('lvert', 'rvert'), ('lVert', 'rVert'), ('lfloor', 'rfloor'),
    ('lceil', 'rceil'), ('lparen', 'rparen'),
  ])
    for (final big in const ['', 'big']) ...{
      '\\empheq$big$l': TokenMacro.parse(
        '\\left\\$l\\mkern-3mu\\right.\\kern-1.2pt',
      ),
      '\\empheq$big$r': TokenMacro.parse(
        '\\kern-1.2pt\\left.\\mkern-3mu\\right\\$r',
      ),
    },
  // Sets defaults for the document's displays: not modelled.
  r'\empheqset': _ignore('m'),

  // ---- mleftright: \left and \right as \mleft and \mright from here on.
  r'\mleftright': const FunctionMacro(_mleftright),
  r'\mleftrightrestoredefault': const FunctionMacro(_mleftrightRestore),
};

/// mleftright's `\mleft D … \mright D`:
/// `\mathopen{}\mathclose{\left D … \right D}`.
final _mleft = FunctionMacro((e, call) {
  final body = <Token>[];
  var depth = 0, braces = 0;
  while (true) {
    final t = e.popRaw();
    // Unclosed, as while streaming: a plain \left.
    if (t.isEof) return _out(call, t.span.end, [r'\left', body]);
    if (t.kind == TokenKind.character) {
      if (t.text == '{') braces++;
      if (t.text == '}') braces--;
    }
    if (braces == 0 && t.text == r'\mleft') depth++;
    if (braces == 0 && t.text == r'\mright') {
      if (depth == 0) {
        final delimiter = e.popRaw();
        if (delimiter.isEof) {
          return _out(call, delimiter.span.end, [r'\left', body, r'\right']);
        }
        return _out(call, delimiter.span.end, [
          r'\mathopen{}\mathclose{\left',
          body,
          r'\right',
          [delimiter],
          '}',
        ]);
      }
      depth--;
    }
    body.add(t);
  }
});
