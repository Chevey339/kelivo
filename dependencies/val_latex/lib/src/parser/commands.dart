part of 'parser.dart';

typedef _Handler = MathNode? Function(LatexParser p, Token t);

/// A command implemented by the parser. [math]/[text] say where it belongs;
/// using it elsewhere is non-strict (reported, still parsed).
final class _CommandSpec {
  const _CommandSpec(this.handler, {this.math = true, this.text = false});

  final _Handler handler;
  final bool math;
  final bool text;
}

_CommandSpec _spec(_Handler h, [({bool math, bool text})? where]) =>
    _CommandSpec(h, math: where?.math ?? true, text: where?.text ?? false);

_CommandSpec _textSpec(_Handler h) => _CommandSpec(h, math: true, text: true);

/// Every command the parser implements directly (symbols, accents and named
/// operators are looked up in their own tables).
final Map<String, _CommandSpec> _commands = {
  // ---- Fractions ---------------------------------------------------------
  r'\frac': _spec(_frac),
  r'\dfrac': _spec(_frac),
  r'\tfrac': _spec(_frac),
  r'\cfrac': _spec(_cfrac),
  r'\binom': _spec(_binom),
  r'\dbinom': _spec(_binom),
  r'\tbinom': _spec(_binom),
  r'\genfrac': _spec(_genfrac),

  // ---- Radicals ----------------------------------------------------------
  r'\sqrt': _spec(_sqrt),
  r'\root': _spec(_root),

  // ---- Operators and classes ----------------------------------------------
  r'\operatorname': _spec(_operatorname),
  r'\operatornamewithlimits': _spec(_operatorname),
  r'\mathop': _spec(_mathop),
  r'\mathord': _spec(_mathClass),
  r'\mathbin': _spec(_mathClass),
  r'\mathrel': _spec(_mathClass),
  r'\mathopen': _spec(_mathClass),
  r'\mathclose': _spec(_mathClass),
  r'\mathpunct': _spec(_mathClass),
  r'\mathinner': _spec(_mathClass),
  r'\limits': _spec(_misplacedLimits),
  r'\nolimits': _spec(_misplacedLimits),
  r'\displaylimits': _spec(_misplacedLimits),
  r'\not': _spec(_not),

  // ---- Delimiters ----------------------------------------------------------
  r'\left': _spec(_left),
  for (final size in const ['big', 'Big', 'bigg', 'Bigg'])
    for (final suffix in const ['', 'l', 'r', 'm'])
      '\\$size$suffix': _spec(_bigDelimiter),

  // ---- Over, under, stacking -------------------------------------------------
  r'\overline': _spec(_line),
  r'\underline': _textSpec(_line),
  r'\overset': _spec(_overset),
  r'\underset': _spec(_underset),
  r'\stackrel': _spec(_stackrel),
  r'\substack': _spec(_substack),
  r'\sideset': _spec(_sideset),
  r'\prescript': _spec(_prescript),

  // ---- Enclosures -------------------------------------------------------------
  r'\boxed': _spec(_boxed),
  r'\fbox': _textSpec(_fbox),
  r'\doublebox': _textSpec(_fbox),
  r'\shadowbox': _textSpec(_fbox),
  r'\colorbox': _textSpec(_colorbox),
  r'\fcolorbox': _textSpec(_fcolorbox),
  r'\cancel': _spec(_cancel),
  r'\bcancel': _spec(_cancel),
  r'\xcancel': _spec(_cancel),
  r'\sout': _textSpec(_cancel),
  r'\cancelto': _spec(_cancelto),
  // Plain TeX: \skew{n}{\hat}{x} moves the accent n mu right.
  r'\skew': _spec(_skew),
  r'\multirow': _textSpec(_multirow),
  // mathtools: the cramped style; operators whose limits overhang.
  r'\cramped': _spec(_cramped),
  r'\smashoperator': _spec(_smashoperator),
  // amsmath: nudges of a root's index, read by \sqrt.
  r'\leftroot': _spec(_rootNudge),
  r'\uproot': _spec(_rootNudge),
  // slashed (Feynman notation): a slash through the symbol.
  r'\slashed': _spec(_cancel),
  // centernot: a slash centred on a relation, still a relation.
  r'\centernot': _spec(_cancel),
  // unicode-math: the long solidus overlay.
  r'\notaccent': _spec(_cancel),
  r'\angl': _spec(_notation),
  r'\phase': _spec(_notation),
  r'\longdiv': _spec(_notation),
  r'\textcircled': _textSpec(_textcircled),
  r'\enclose': _spec(_enclose),
  // MathJax's \bbox and \centerOver.
  r'\bbox': _spec(_bbox),
  r'\centerOver': _spec(_centerOver),

  // ---- Phantoms, smash, laps, boxes ------------------------------------------
  r'\phantom': _textSpec(_phantom),
  r'\hphantom': _textSpec(_phantom),
  r'\vphantom': _textSpec(_phantom),
  r'\smash': _textSpec(_smash),
  r'\llap': _textSpec(_lap),
  r'\rlap': _textSpec(_lap),
  r'\clap': _textSpec(_lap),
  r'\mathllap': _spec(_lap),
  r'\mathrlap': _spec(_lap),
  r'\mathclap': _spec(_lap),
  r'\reflectbox': _textSpec(_reflect),
  r'\mathreflectbox': _spec(_reflect),
  r'\raisebox': _textSpec(_raisebox),
  r'\raise': _textSpec(_raise),
  r'\lower': _textSpec(_raise),
  r'\vcenter': _spec(_vcenter),
  r'\rule': _textSpec(_rule),

  // ---- Text -------------------------------------------------------------------
  r'\text': _textSpec(_text),
  r'\textrm': _textSpec(_text),
  r'\textsf': _textSpec(_text),
  r'\texttt': _textSpec(_text),
  r'\textnormal': _textSpec(_text),
  r'\textbf': _textSpec(_text),
  r'\textmd': _textSpec(_text),
  r'\textit': _textSpec(_text),
  r'\textsl': _textSpec(_text),
  r'\textup': _textSpec(_text),
  r'\textsc': _textSpec(_text),
  r'\emph': _textSpec(_text),
  r'\mbox': _textSpec(_text),
  // amsmath: a line of text between the rows of an alignment.
  r'\intertext': _textSpec(_text),
  r'\shortintertext': _textSpec(_text),
  r'\hbox': _textSpec(_text),
  r'\(': _textSpec((p, t) => p._mathIsland(t)),
  // \[…\] inside a formula (LaTeX rejects it): display math, warned.
  r'\[': _textSpec(_displayIsland),
  // plain TeX's vertical boxes: lines stacked, the baseline at the last
  // (\vbox) or the first (\vtop).
  r'\vbox': _textSpec(_vbox),
  r'\vtop': _textSpec(_vbox),
  r'\moveleft': _textSpec(_move),
  r'\moveright': _textSpec(_move),

  // ---- Math fonts ---------------------------------------------------------------
  for (final f in const [
    'mathrm', 'mathit', 'mathbf', 'mathsf', 'mathtt', 'mathcal', //
    'mathscr', 'mathfrak', 'mathbb', 'mathnormal', 'boldsymbol', 'pmb',
    'mathsfit', 'mathbfit',
    // unicode-math's alphabets.
    'mathup', 'mathbfup', 'mathsfup', 'mathbfsf', 'mathbfsfup', //
    'mathbfsfit', 'mathbfcal', 'mathbfscr', 'mathbffrak', 'mathbbit',
    'symup', 'symrm', 'symit', 'symbf', 'symbfup', 'symbfit', 'symsf',
    'symsfup', 'symsfit', 'symbfsf', 'symbfsfup', 'symbfsfit', 'symtt',
    'symbb', 'symbbit', 'symcal', 'symbfcal', 'symscr', 'symbfscr',
    'symfrak', 'symbffrak', 'symnormal', 'symliteral',
  ])
    '\\$f': _spec(_mathFont),
  r'\Bbb': _spec(_mathFont),
  r'\bold': _spec(_mathFont),
  r'\frak': _spec(_mathFont),
  r'\bm': _spec(_mathFont),

  // ---- Colour -------------------------------------------------------------------
  r'\textcolor': _textSpec(_textcolor),
  r'\color': _textSpec(_textcolor), // only when colorIsTextColor
  // ---- Style choice ------------------------------------------------------------
  r'\mathchoice': _spec(_mathchoice),

  // ---- Spacing -------------------------------------------------------------------
  for (final name in _fixedSpaces.keys) name: _textSpec(_fixedSpace),
  r'\ ': _textSpec(_interwordSpace),
  r'\space': _textSpec(_interwordSpace),
  r'\nobreakspace': _textSpec(_interwordSpace),
  r'\hspace': _textSpec(_hspace),
  // Vertical space after the line or table row it is in (LaTeX's \vspace
  // in a line works as \vadjust); negative pulls the next line closer.
  r'\vspace': _textSpec(_vspace),
  // Fills: a quad on a line of its own, the rest of a table cell inside
  // one (the array layout shares the cell's spare width among them).
  r'\hfill': _textSpec(_fill),
  r'\hfil': _textSpec(_fill),
  // Leaders: dots or a rule filling the same space.
  r'\dotfill': _textSpec(_fill),
  r'\hrulefill': _textSpec(_fill),
  // A brace across the cell: tip up (\downbracefill, as \overbrace)
  // or down (\upbracefill).
  r'\downbracefill': _textSpec(_fill),
  r'\upbracefill': _textSpec(_fill),
  r'\hskip': _textSpec(_kern),
  r'\kern': _textSpec(_kern),
  r'\mkern': _spec(_kern),
  r'\mskip': _spec(_kern),
  // Infinite glue: shares a cell's spare width with the other fills,
  // nothing elsewhere (\hfilneg cancels a fil: not applied).
  r'\hss': _textSpec(_zeroFill),
  r'\hfilll': _textSpec(_fill),
  r'\hfilneg': _textSpec(_zeroFill),
  r'\rightarrowfill': _textSpec(_fill),
  r'\leftarrowfill': _textSpec(_fill),
  // Vertical space after the line (\vskip<glue>).
  r'\vskip': _textSpec(_vskip),
  // Rules with TeX's keywords: \vrule height…depth…width….
  r'\vrule': _textSpec(_texRule),
  r'\hrule': _textSpec(_texRule),
  // A rule the height of an array row, in a cell.
  r'\vline': _textSpec(_vline),
  // The discretionary multiplication sign: a place to break, nothing
  // shown on the line (LaTeX's \* in math).
  r'\*': _spec((p, t) => BreakNode(t.span, 700, command: t.text)),
  // A discretionary hyphen: nothing shown unless broken (not applied).
  r'\-': _textSpec((p, t) => null),
  r'\par': _textSpec((p, t) => null),
  // A control space typed with a no-break space.
  '\\\u00A0': _textSpec(
    (p, t) => SpaceNode(t.span, spaceKind: SpaceKind.interword, command: r'\ '),
  ),

  // ---- Line breaking and grouping ---------------------------------------------
  r'\allowbreak': _textSpec((p, t) => BreakNode(t.span, 0, command: t.text)),
  r'\nobreak': _textSpec((p, t) => BreakNode(t.span, 10000, command: t.text)),
  r'\penalty': _textSpec(_penalty),
  r'\linebreak': _textSpec(_linebreak),
  r'\nolinebreak': _textSpec(_linebreak),
  r'\relax': _textSpec((p, t) => null),
  r'\nonscript': _textSpec((p, t) => null),
  r'\/': _textSpec((p, t) => null),
  r'\@': _textSpec((p, t) => null),
  r'\begingroup': _textSpec(_begingroup),

  // ---- Numbering ---------------------------------------------------------------
  r'\tag': _spec(_tagCommand),
  // plain TeX: the rest of the line is its number, at the right margin
  // (\eqno) or the left (\leqno).
  r'\eqno': _spec(_eqno),
  r'\leqno': _spec(_eqno),
  r'\newtagform': _textSpec(_newtagform),
  r'\renewtagform': _textSpec(_newtagform),
  r'\usetagform': _textSpec(_usetagform),
  r'\label': _textSpec(_labelCommand),
  r'\ref': _textSpec(_ref),
  r'\eqref': _textSpec(_ref),
  r'\notag': _spec(_notag),
  r'\nonumber': _spec(_notag),

  // ---- Links and hooks -----------------------------------------------------------
  r'\href': _textSpec(_href),
  r'\url': _textSpec(_url),
  r'\htmlClass': _textSpec(_html),
  r'\htmlId': _textSpec(_html),
  r'\htmlStyle': _textSpec(_html),
  r'\htmlData': _textSpec(_html),
  r'\class': _textSpec(_html),
  r'\cssId': _textSpec(_html),
  r'\style': _textSpec(_html),
  r'\includegraphics': _textSpec(_includegraphics),

  // ---- Arrays ----------------------------------------------------------------------
  r'\begin': _textSpec(_begin),
  r'\noalign': _textSpec(_misplacedNoalign),
  // Registers by number: \count3=5, \dimen0=2pt.
  r'\count': _textSpec(_numberedRegister),
  r'\dimen': _textSpec(_numberedRegister),
  r'\skip': _textSpec(_numberedRegister),
  r'\muskip': _textSpec(_numberedRegister),
  r'\toks': _textSpec(_numberedRegister),
  // plain TeX's matrices, cases and alignments: rows end with \cr.
  r'\matrix': _spec(_plainArray),
  r'\pmatrix': _spec(_plainArray),
  r'\bordermatrix': _spec(_plainArray),
  r'\cases': _spec(_plainArray),
  r'\displaylines': _spec(_plainArray),
  r'\eqalignno': _spec(_plainArray),
  r'\leqalignno': _spec(_plainArray),
  r'\oalign': _textSpec(_plainArray),
  r'\ooalign': _textSpec(_ooalign),
  r'\hline': _textSpec(_misplacedRule),
  r'\hdashline': _textSpec(_misplacedRule),
  r'\cline': _textSpec(_misplacedRule),
  r'\multicolumn': _textSpec(_multicolumn),
  r'\APLnot': _spec(_overprint),
  r'\APLcirc': _spec(_overprint),
  r'\APLvert': _spec(_overprint),
  r'\hdotsfor': _spec(_hdotsfor),
  r'\cellcolor': _textSpec(_cellcolor),
  r'\rowcolor': _textSpec(_cellcolor),
  r'\columncolor': _textSpec(_cellcolor),
};

// ---------------------------------------------------------------------------
// Helpers

RowNode _asRow(MathNode n) => n is RowNode ? n : RowNode(n.span, [n]);

SourceSpan _through(Token t, MathNode last) => t.span.cover(last.span);

// ---------------------------------------------------------------------------
// Fractions

MathNode _frac(LatexParser p, Token t) {
  final num = p._mathArgument(t);
  final den = p._mathArgument(t);
  return FracNode(
    _through(t, den),
    num,
    den,
    style: switch (t.text) {
      r'\dfrac' => MathStyle.display,
      r'\tfrac' => MathStyle.text,
      _ => null,
    },
    command: t.text,
  );
}

MathNode _cfrac(LatexParser p, Token t) {
  final align = p._rawStringArg(optional: true).trim();
  final num = p._mathArgument(t);
  final den = p._mathArgument(t);
  if (align.isNotEmpty && align != 'l' && align != 'r' && align != 'c') {
    p._error('invalidAlign', r'\cfrac alignment must be l, c or r', t.span);
  }
  return FracNode(
    _through(t, den),
    num,
    den,
    style: MathStyle.display,
    continued: true,
    numeratorAlign: align == 'l' || align == 'r' ? align : null,
    command: t.text,
  );
}

MathNode _binom(LatexParser p, Token t) {
  final num = p._mathArgument(t);
  final den = p._mathArgument(t);
  return FracNode(
    _through(t, den),
    num,
    den,
    hasBar: false,
    leftDelim: '(',
    rightDelim: ')',
    style: switch (t.text) {
      r'\dbinom' => MathStyle.display,
      r'\tbinom' => MathStyle.text,
      _ => null,
    },
    command: t.text,
  );
}

MathNode _genfrac(LatexParser p, Token t) {
  String? delim(String raw) {
    final s = raw.trim();
    if (s.isEmpty || s == '.') return null;
    return delimiterText(s);
  }

  final left = delim(p._rawStringArg());
  final right = delim(p._rawStringArg());
  final thicknessText = p._rawStringArg().trim();
  final thicknessCutOff = p._rawCutOff;
  final styleText = p._rawStringArg().trim();
  final num = p._mathArgument(t);
  final den = p._mathArgument(t);
  Dimension? thickness;
  if (thicknessText.isNotEmpty) {
    thickness = p._dimensionOf(thicknessText, t);
    if (thickness == null && !thicknessCutOff) {
      p._error('invalidSize', "Invalid bar thickness '$thicknessText'", t.span);
    }
  }
  final style = switch (styleText) {
    '0' => MathStyle.display,
    '1' => MathStyle.text,
    '2' => MathStyle.script,
    '3' => MathStyle.scriptScript,
    _ => null,
  };
  return FracNode(
    _through(t, den),
    num,
    den,
    hasBar: thickness == null || thickness.value != 0,
    barThickness: thickness,
    leftDelim: left,
    rightDelim: right,
    style: style,
    command: t.text,
  );
}

/// Infix fraction commands and how they build their node.
final Map<String, FracNode Function(_Infix, RowNode, RowNode, SourceSpan)>
_infixCommands = {
  r'\over': (i, n, d, s) => FracNode(s, n, d, command: i.token.text),
  r'\atop': (i, n, d, s) =>
      FracNode(s, n, d, hasBar: false, command: i.token.text),
  r'\choose': (i, n, d, s) => FracNode(
    s,
    n,
    d,
    hasBar: false,
    leftDelim: '(',
    rightDelim: ')',
    command: i.token.text,
  ),
  r'\brace': (i, n, d, s) => FracNode(
    s,
    n,
    d,
    hasBar: false,
    leftDelim: '{',
    rightDelim: '}',
    command: i.token.text,
  ),
  r'\brack': (i, n, d, s) => FracNode(
    s,
    n,
    d,
    hasBar: false,
    leftDelim: '[',
    rightDelim: ']',
    command: i.token.text,
  ),
  // Plain TeX's fractions with delimiters (amsmath keeps them).
  r'\overwithdelims': (i, n, d, s) => FracNode(
    s,
    n,
    d,
    leftDelim: i.leftDelim,
    rightDelim: i.rightDelim,
    command: i.token.text,
  ),
  r'\atopwithdelims': (i, n, d, s) => FracNode(
    s,
    n,
    d,
    hasBar: false,
    leftDelim: i.leftDelim,
    rightDelim: i.rightDelim,
    command: i.token.text,
  ),
  r'\abovewithdelims': (i, n, d, s) => FracNode(
    s,
    n,
    d,
    hasBar: i.barThickness == null || i.barThickness!.value != 0,
    barThickness: i.barThickness,
    leftDelim: i.leftDelim,
    rightDelim: i.rightDelim,
    command: i.token.text,
  ),
  r'\above': (i, n, d, s) => FracNode(
    s,
    n,
    d,
    hasBar: i.barThickness == null || i.barThickness!.value != 0,
    barThickness: i.barThickness,
    command: i.token.text,
  ),
};

extension on LatexParser {
  FracNode _infixFraction(
    _Infix infix,
    RowNode numerator,
    RowNode denominator,
    SourceSpan span,
  ) => _infixCommands[infix.token.text]!(infix, numerator, denominator, span);
}

// ---------------------------------------------------------------------------
// Radicals

MathNode _sqrt(LatexParser p, Token t) {
  final index = p._optionalArgument(t);
  final body = p._mathArgument(t);
  return SqrtNode(_through(t, body), body, index: index);
}

/// amsmath's `\leftroot{n}` / `\uproot{n}` in a root's index: kept in the
/// index, applied by the radical's layout.
MathNode _rootNudge(LatexParser p, Token t) {
  final text = p._rawStringArg().trim();
  final n = p._factor(text, t) ?? 0;
  return SpaceNode(t.span, width: Dimension(n, LengthUnit.mu), command: t.text);
}

MathNode _cramped(LatexParser p, Token t) {
  final option = p._rawStringArg(optional: true).trim();
  final style = switch (option) {
    r'\displaystyle' => MathStyle.display,
    r'\textstyle' => MathStyle.text,
    r'\scriptstyle' => MathStyle.script,
    r'\scriptscriptstyle' => MathStyle.scriptScript,
    _ => null,
  };
  final body = p._mathArgument(t);
  return StyleNode(
    _through(t, body),
    style ?? MathStyle.text,
    _asRow(body),
    cramped: true,
    inheritStyle: style == null,
  );
}

MathNode _smashoperator(LatexParser p, Token t) {
  final sides = p._rawStringArg(optional: true).trim();
  final body = p._mathArgument(t);
  final which = sides.isEmpty ? 'lr' : sides;
  MathNode smash(MathNode n) => switch (n) {
    OpNode() => n.withSmashedLimits(which),
    ScriptsNode(:final OpNode base) => ScriptsNode(
      n.span,
      base: base.withSmashedLimits(which),
      sub: n.sub,
      sup: n.sup,
      preSub: n.preSub,
      preSup: n.preSup,
    ),
    RowNode() => RowNode(n.span, [
      for (final c in n.nodes) smash(c),
    ], braced: n.braced),
    _ => n,
  };
  // Unbraced: the operator keeps its class.
  final out = smash(body);
  return out is RowNode ? RowNode(out.span, out.nodes) : out;
}

/// Plain TeX `\root 3 \of {x}`.
MathNode _root(LatexParser p, Token t) {
  final index = <Token>[];
  while (true) {
    final next = p._x.popRaw();
    if (next.isEof) {
      p._incomplete(r'\of', next.span);
      break;
    }
    if (next.isControl && next.text == r'\of') break;
    index.add(next);
  }
  p._x.pushAll([
    Token(TokenKind.character, '{', t.span),
    ...index,
    Token(TokenKind.character, '}', t.span),
  ]);
  final indexNode = p._mathArgument(t);
  final body = p._mathArgument(t);
  return SqrtNode(_through(t, body), body, index: indexNode);
}

// ---------------------------------------------------------------------------
// Operators

MathNode _operatorname(LatexParser p, Token t) {
  var limits = t.text == r'\operatornamewithlimits';
  if (LatexParser._isChar(p._x.peekRaw(), '*')) {
    p._x.popRaw();
    limits = true;
  }
  final body = p._mathArgument(t);
  return OpNode(
    _through(t, body),
    body,
    isSymbol: false,
    limitsByDefault: limits,
    command: t.text,
  );
}

MathNode _mathop(LatexParser p, Token t) {
  final body = p._mathArgument(t);
  var inner = body;
  if (inner is RowNode && inner.nodes.length == 1) inner = inner.nodes.first;
  if (inner is OpNode) {
    return OpNode(
      _through(t, body),
      inner.body,
      isSymbol: inner.isSymbol,
      limitsByDefault: true,
      command: t.text,
    );
  }
  return OpNode(
    _through(t, body),
    body,
    isSymbol: inner is SymbolNode,
    limitsByDefault: true,
    command: t.text,
  );
}

MathNode _mathClass(LatexParser p, Token t) {
  final body = p._mathArgument(t);
  final atom = switch (t.text) {
    r'\mathord' => AtomType.ord,
    r'\mathbin' => AtomType.bin,
    r'\mathrel' => AtomType.rel,
    r'\mathopen' => AtomType.open,
    r'\mathclose' => AtomType.close,
    r'\mathpunct' => AtomType.punct,
    _ => AtomType.inner,
  };
  return ClassNode(_through(t, body), atom, body);
}

MathNode _misplacedLimits(LatexParser p, Token t) => p._errorNode(
  'limitsWithoutOperator',
  '${t.text} must follow a large operator',
  t,
);

/// Negations for `\not`: the precomposed character where Unicode has one.
const Map<String, String> _negations = {
  '=': '≠', '<': '≮', '>': '≯', '≤': '≰', '≥': '≱', '∈': '∉', '∋': '∌', //
  '⊂': '⊄', '⊃': '⊅', '⊆': '⊈', '⊇': '⊉', '∼': '≁', '≃': '≄', '≈': '≉',
  '≅': '≇', '≡': '≢', '∣': '∤', '∥': '∦', '≺': '⊀', '≻': '⊁', '⊢': '⊬',
  '⊨': '⊭', '⊩': '⊮', '⊫': '⊯', '→': '↛', '←': '↚', '↔': '↮', '⇒': '⇏',
  '⇐': '⇍', '⇔': '⇎', '∃': '∄', '≍': '≭', '⊑': '⋢', '⊒': '⋣', '⊲': '⋪',
  '⊳': '⋫', '⊴': '⋬', '⊵': '⋭', '≲': '≴', '≳': '≵', '≶': '≸', '≷': '≹',
  '⪯': '⪯̸', '⪰': '⪰̸',
};

MathNode _not(LatexParser p, Token t) {
  p._skipSpaces();
  final next = p._peek();
  if (next.isEof) {
    p._incomplete(r'a relation after \not', next.span);
    return SymbolNode(t.span, '̸', AtomType.rel, command: t.text);
  }
  if (p._stopsArgument(next)) {
    return SymbolNode(t.span, '̸', AtomType.rel, command: t.text);
  }
  final target = p._mathArgument(t);
  if (target is SymbolNode) {
    final negated = _negations[target.text] ?? '${target.text}̸';
    return SymbolNode(
      _through(t, target),
      negated,
      target.atom,
      // `\not=` and `\not\in`, but `\not q`: a letter needs the space.
      command: target.command != null
          ? '${t.text}${target.command}'
          : _startsWithAsciiLetter(target.text)
          ? '${t.text} ${target.text}'
          : '${t.text}${target.text}',
    );
  }
  // Something other than a symbol: overlay a slash.
  return RowNode(_through(t, target), [
    SymbolNode(t.span, '̸', AtomType.rel, command: t.text),
    target,
  ]);
}

// ---------------------------------------------------------------------------
// Delimiters

MathNode _left(LatexParser p, Token t) {
  final left = p._delimiter(t);
  p._macros.beginGroup();
  final nodes = <MathNode>[];
  String right;
  var end = t.span.end;
  var incomplete = false;
  final stops = p._stops.withRight();
  while (true) {
    final (row, stop) = p._parseRow(stops);
    nodes.addAll(row.nodes);
    if (stop.isControl && stop.text == r'\middle') {
      p._pop();
      final d = p._delimiter(stop);
      nodes.add(MiddleNode(stop.span, d));
      continue;
    }
    if (stop.isControl && stop.text == r'\right') {
      p._pop();
      p._delimiterEnd = stop.span.end;
      right = p._delimiter(stop);
      end = p._delimiterEnd > stop.span.end ? p._delimiterEnd : stop.span.end;
      break;
    }
    right = '.';
    incomplete = true;
    if (stop.isEof) {
      p._incomplete(r'\right', stop.span);
      end = p.source.text.length;
    } else {
      p._error('missingRight', r'Missing \right', t.span);
      end = stop.span.start;
    }
    break;
  }
  p._macros.endGroup();
  final span = SourceSpan.between(t.span.start, end);
  return LeftRightNode(
    span,
    left,
    right,
    RowNode(span, nodes),
    incomplete: incomplete,
  );
}

MathNode _bigDelimiter(LatexParser p, Token t) {
  final name = t.text.substring(1);
  final base = name.endsWith('l') || name.endsWith('r') || name.endsWith('m')
      ? name.substring(0, name.length - 1)
      : name;
  final suffix = name.substring(base.length);
  final size = const {'big': 1, 'Big': 2, 'bigg': 3, 'Bigg': 4}[base]!;
  final atom = switch (suffix) {
    'l' => AtomType.open,
    'r' => AtomType.close,
    'm' => AtomType.rel,
    _ => AtomType.ord,
  };
  final delim = p._delimiter(t);
  return DelimSizeNode(t.span, delim, size, atom);
}

// ---------------------------------------------------------------------------
// Over, under, stacking

MathNode _line(LatexParser p, Token t) {
  final body = p._mathArgument(t);
  return LineNode(_through(t, body), body, over: t.text == r'\overline');
}

MathNode _overset(LatexParser p, Token t) {
  final over = p._mathArgument(t);
  final base = p._mathArgument(t);
  return OverUnderNode(_through(t, base), base, over: over);
}

MathNode _underset(LatexParser p, Token t) {
  final under = p._mathArgument(t);
  final base = p._mathArgument(t);
  return OverUnderNode(_through(t, base), base, under: under);
}

MathNode _stackrel(LatexParser p, Token t) {
  final over = p._mathArgument(t);
  final base = p._mathArgument(t);
  return OverUnderNode(_through(t, base), base, over: over, atom: AtomType.rel);
}

MathNode _substack(LatexParser p, Token t) {
  p._skipSpaces();
  final open = p._peek();
  if (open.isEof) {
    p._incomplete(r'the argument of \substack', open.span);
    return IncompleteNode(SourceSpan.empty(open.span.start));
  }
  if (!LatexParser._isChar(open, '{')) {
    if (p._stopsArgument(open)) {
      return p._errorNode('missingArgument', r'\substack needs {…}', t);
    }
    // One token: a substack of one line.
    final only = p._mathArgument(t);
    return ArrayNode(_through(t, only), r'\substack', ArrayKind.substack, [
      ArrayRow([only]),
    ], style: MathStyle.script);
  }
  p._pop();
  return p._arrayNode(
    t,
    r'\substack',
    ArrayKind.substack,
    untilBrace: true,
    style: MathStyle.script,
  );
}

(MathNode?, MathNode?) _scriptsOf(MathNode node) {
  var n = node;
  if (n is RowNode && n.nodes.length == 1) n = n.nodes.first;
  if (n is ScriptsNode && n.base == null) return (n.sub, n.sup);
  if (n is RowNode && n.nodes.isEmpty) return (null, null);
  return (null, null);
}

MathNode _sideset(LatexParser p, Token t) {
  final pre = p._mathArgument(t);
  final post = p._mathArgument(t);
  final base = p._mathArgument(t);
  final (preSub, preSup) = _scriptsOf(pre);
  final (sub, sup) = _scriptsOf(post);
  final op = base is OpNode
      ? base.withLimits(LimitsMode.limits, base.span)
      : base;
  return ScriptsNode(
    _through(t, base),
    base: op,
    preSub: preSub,
    preSup: preSup,
    sub: sub,
    sup: sup,
  );
}

MathNode _prescript(LatexParser p, Token t) {
  final sup = p._mathArgument(t);
  final sub = p._mathArgument(t);
  final base = p._mathArgument(t);
  bool empty(MathNode n) => n is RowNode && n.nodes.isEmpty;
  return ScriptsNode(
    _through(t, base),
    base: base,
    preSup: empty(sup) ? null : sup,
    preSub: empty(sub) ? null : sub,
  );
}

// ---------------------------------------------------------------------------
// Enclosures

/// Wraps a text-mode argument in a [TextGroupNode] when used from math mode.
MathNode _textBody(LatexParser p, Token t, {String? command}) {
  final body = p._textArgument(t);
  if (p._mode == Mode.text) return body;
  return TextGroupNode(body.span, _asRow(body), command: command);
}

MathNode _boxed(LatexParser p, Token t) {
  final body = p._mathArgument(t);
  return EncloseNode(
    _through(t, body),
    StyleNode(body.span, MathStyle.display, _asRow(body)),
    const {'box'},
    command: t.text,
    padding: p._lengthSet(r'\fboxsep'),
    ruleWidth: p._lengthSet(r'\fboxrule'),
  );
}

MathNode _fbox(LatexParser p, Token t) {
  final body = _textBody(p, t);
  return EncloseNode(
    _through(t, body),
    body,
    const {'box'},
    command: t.text,
    padding: p._lengthSet(r'\fboxsep'),
    ruleWidth: p._lengthSet(r'\fboxrule'),
    shadowSize: t.text == r'\shadowbox' ? p._lengthSet(r'\shadowsize') : null,
  );
}

MathNode _colorbox(LatexParser p, Token t) {
  final color = p._colorArg(t);
  final body = _textBody(p, t);
  return EncloseNode(
    _through(t, body),
    body,
    const {},
    background: color,
    command: t.text,
    padding: p._lengthSet(r'\fboxsep'),
  );
}

MathNode _fcolorbox(LatexParser p, Token t) {
  // xcolor: `\fcolorbox[model]{frame}{background}`, one model for both,
  // or `\fcolorbox[m1]{frame}[m2]{background}`.
  final model = p._rawStringArg(optional: true);
  final border = p._colorArg(t, model: model);
  final background = p._colorArg(t, model: model);
  final body = _textBody(p, t);
  return EncloseNode(
    _through(t, body),
    body,
    const {'box'},
    borderColor: border,
    background: background,
    command: t.text,
    padding: p._lengthSet(r'\fboxsep'),
    ruleWidth: p._lengthSet(r'\fboxrule'),
  );
}

MathNode _cancel(LatexParser p, Token t) {
  final body = p._mathArgument(t);
  final notations = switch (t.text) {
    r'\cancel' => const {'updiagonalstrike'},
    r'\bcancel' => const {'downdiagonalstrike'},
    r'\xcancel' => const {'updiagonalstrike', 'downdiagonalstrike'},
    r'\slashed' || r'\centernot' || r'\notaccent' => const {'slash'},
    _ => const {'horizontalstrike'},
  };
  return EncloseNode(_through(t, body), body, notations, command: t.text);
}

/// wasysym's `\APLnot{x}`, `\APLcirc{x}`, `\APLvert{x}`: ∼, ∘ or | struck
/// over the argument.
MathNode _overprint(LatexParser p, Token t) {
  final body = p._mathArgument(t);
  final (char, atom) = switch (t.text) {
    r'\APLnot' => ('∼', AtomType.rel),
    r'\APLcirc' => ('∘', AtomType.bin),
    _ => ('|', AtomType.ord),
  };
  return EncloseNode(
    _through(t, body),
    body,
    const {'overprint'},
    target: SymbolNode(t.span, char, atom),
    command: t.text,
  );
}

MathNode _cancelto(LatexParser p, Token t) {
  final target = p._mathArgument(t);
  final body = p._mathArgument(t);
  return EncloseNode(
    _through(t, body),
    body,
    const {'updiagonalarrow'},
    target: target,
    command: t.text,
  );
}

MathNode _notation(LatexParser p, Token t) {
  final body = p._mathArgument(t);
  final notation = switch (t.text) {
    r'\angl' => 'actuarial',
    r'\phase' => 'phasorangle',
    _ => 'longdiv',
  };
  return EncloseNode(_through(t, body), body, {notation}, command: t.text);
}

MathNode _textcircled(LatexParser p, Token t) {
  final body = _textBody(p, t);
  return EncloseNode(_through(t, body), body, const {
    'circle',
  }, command: t.text);
}

/// MathJax `\enclose{notations}[attributes]{body}`.
MathNode _enclose(LatexParser p, Token t) {
  final notations = p
      ._rawStringArg()
      .split(RegExp(r'[\s,]+'))
      .where((s) => s.isNotEmpty)
      .toSet();
  p._rawStringArg(optional: true);
  final body = p._mathArgument(t);
  return EncloseNode(_through(t, body), body, notations, command: t.text);
}

/// MathJax background, padding and solid CSS borders.
MathNode _bbox(LatexParser p, Token t) {
  final options = p._rawStringArg(optional: true);
  LatexColor? background, border;
  Dimension? padding, rule;
  var framed = false;
  LatexColor? color(String value) =>
      parseColor(value, defined: (name) => definedColor(p._macros, name));
  Dimension? length(String value) {
    final d = value == '0' ? Dimension.zero : parseDimension(value);
    return d == null || d.value < 0 ? null : p._clampSize(d, t);
  }

  void invalid(String value) =>
      p._error('invalidBboxOption', "Unsupported bbox option '$value'", t.span);
  for (final part in options.split(',')) {
    final s = part.trim();
    if (s.isEmpty) continue;
    if (!s.contains(':')) {
      if (length(s) case final d?) {
        padding = d;
      } else if (color(s) case final c?) {
        background = c;
      } else {
        invalid(s);
      }
      continue;
    }
    for (final declaration in s.split(';')) {
      if (declaration.trim().isEmpty) continue;
      final colon = declaration.indexOf(':');
      if (colon < 0) {
        invalid(declaration);
        continue;
      }
      final property = declaration.substring(0, colon).trim();
      final value = declaration.substring(colon + 1).trim();
      framed = true;
      switch (property) {
        case 'border':
          for (final word in value.split(RegExp(r'\s+'))) {
            if (word == 'solid') continue;
            if (length(word) case final d?) {
              rule = d;
            } else if (color(word) case final c?) {
              border = c;
            } else {
              invalid(word);
            }
          }
        case 'border-color':
          border = color(value);
          if (border == null) invalid(value);
        case 'border-width':
          rule = length(value);
          if (rule == null) invalid(value);
        default:
          invalid(property);
      }
    }
  }
  final body = p._mathArgument(t);
  return EncloseNode(
    _through(t, body),
    body,
    framed ? const {'box'} : const {},
    background: background,
    borderColor: border,
    command: t.text,
    padding: padding,
    ruleWidth: rule,
  );
}

/// MathJax's `\centerOver{base}{over}`: over centred on base, the whole
/// keeping base's class (as its `\centernot` is `\centerOver{#1}{⧸}`).
MathNode _centerOver(LatexParser p, Token t) {
  final base = p._mathArgument(t);
  final over = p._mathArgument(t);
  final node = EncloseNode(
    _through(t, over),
    base,
    const {'overprint'},
    target: over,
    command: t.text,
  );
  final only = base is RowNode && base.nodes.length == 1
      ? base.nodes.single
      : base;
  return only is SymbolNode && only.atom != AtomType.ord
      ? ClassNode(node.span, only.atom, node)
      : node;
}

// ---------------------------------------------------------------------------
// Phantoms, smash, laps, boxes

MathNode _phantom(LatexParser p, Token t) {
  final body = p._mathArgument(t);
  return PhantomNode(
    _through(t, body),
    body,
    keepWidth: t.text != r'\vphantom',
    keepHeight: t.text != r'\hphantom',
  );
}

MathNode _smash(LatexParser p, Token t) {
  final which = p._rawStringArg(optional: true).trim();
  final body = p._mathArgument(t);
  return SmashNode(
    _through(t, body),
    body,
    height: which.isEmpty || which.contains('t'),
    depth: which.isEmpty || which.contains('b'),
  );
}

MathNode _reflect(LatexParser p, Token t) {
  final body = t.text == r'\mathreflectbox'
      ? p._argumentIn(Mode.math, t)
      : _textBody(p, t);
  return ReflectNode(_through(t, body), body, command: t.text);
}

MathNode _lap(LatexParser p, Token t) {
  final math = t.text.startsWith(r'\math');
  final body = math ? p._argumentIn(Mode.math, t) : _textBody(p, t);
  final side = switch (t.text.substring(math ? 5 : 1, math ? 6 : 2)) {
    'l' => 'left',
    'r' => 'right',
    _ => 'center',
  };
  return LapNode(_through(t, body), body, side, command: t.text);
}

MathNode _raisebox(LatexParser p, Token t) {
  // The lift may use the box's size: \raisebox{-0.5\height}.
  final lift = p._lengthArg(t, box: true)?.base ?? TexLength.zero;
  final shift = p._clampSize(
    TexLength(pt: lift.pt, em: lift.em, ex: lift.ex, mu: lift.mu).toDimension(),
    t,
  );
  // \raisebox{lift}[height][depth]{…}: the box claims that height and
  // depth instead of its own.
  final height = p._sizeArg(t, optional: true);
  final depth = height == null ? null : p._sizeArg(t, optional: true);
  final body = _textBody(p, t);
  final raised = RaiseNode(
    _through(t, body),
    body,
    shift,
    byHeight: lift.height,
    byDepth: lift.depth,
    byWidth: lift.width,
  );
  if (height == null) return raised;
  return RowNode(raised.span, [
    SmashNode(raised.span, raised, depth: depth != null),
    RuleNode(t.span, Dimension.zero, height),
    if (depth != null) RuleNode(t.span, Dimension.zero, depth, shift: -depth),
  ]);
}

MathNode _raise(LatexParser p, Token t) {
  final shift = p._sizeArg(t) ?? Dimension.zero;
  final body = p._mathArgument(t);
  return RaiseNode(
    _through(t, body),
    body,
    t.text == r'\lower' ? -shift : shift,
  );
}

MathNode _vcenter(LatexParser p, Token t) {
  final body = p._mathArgument(t);
  return VCenterNode(_through(t, body), body);
}

MathNode _rule(LatexParser p, Token t) {
  final shift = p._sizeArg(t, optional: true);
  final width = p._sizeArg(t) ?? Dimension.zero;
  final height = p._sizeArg(t) ?? Dimension.zero;
  return RuleNode(t.span, width, height, shift: shift);
}

// ---------------------------------------------------------------------------
// Text

const Map<String, String> _textFonts = {
  r'\textrm': 'textrm',
  r'\textsf': 'textsf',
  r'\texttt': 'texttt',
  r'\textnormal': 'textnormal',
  r'\textbf': 'textbf',
  r'\textmd': 'textmd',
  r'\textit': 'textit',
  r'\textsl': 'textsl',
  r'\textup': 'textup',
  r'\textsc': 'textsc',
  r'\emph': 'emph',
};

MathNode _text(LatexParser p, Token t) {
  if (t.text == r'\hbox') {
    final sized = _hboxTo(p, t);
    if (sized != null) return sized;
  }
  final savedLigatures = p._ligatures;
  if (t.text == r'\texttt') p._ligatures = false;
  final MathNode body;
  try {
    body = _textBody(p, t, command: t.text);
  } finally {
    p._ligatures = savedLigatures;
  }
  final font = _textFonts[t.text];
  if (font == null) {
    // In a \vbox each \hbox is a line of its own: kept apart.
    if (t.text == r'\hbox' && p._vboxLevel > 0 && body is RowNode) {
      return TextGroupNode(body.span, body, command: t.text);
    }
    return body;
  }
  return FontNode(_through(t, body), font, body);
}

MathNode _mathFont(LatexParser p, Token t) {
  final font = switch (t.text) {
    r'\Bbb' => 'mathbb',
    r'\bold' => 'mathbf',
    r'\frak' => 'mathfrak',
    r'\bm' => 'boldsymbol',
    _ => t.text.substring(1),
  };
  var body = p._mathArgument(t);
  if (font == 'boldsymbol' &&
      body is RowNode &&
      body.braced &&
      body.nodes.length == 1 &&
      body.nodes.single is SymbolNode) {
    // amsbsy keeps the class of one symbol: \boldsymbol{=} is a relation.
    body = body.nodes.single;
  } else if (body is! RowNode &&
      !(font == 'boldsymbol' && body is SymbolNode)) {
    // `\mathbf =` is `\mathbf{=}`: the alphabet's group makes an ordinary
    // atom either way.
    body = RowNode(body.span, [body], braced: true);
  }
  return FontNode(_through(t, body), font, body);
}

MathNode _textcolor(LatexParser p, Token t) {
  final color = p._colorArg(t);
  final body = p._mathArgument(t);
  if (color == null) return body;
  return ColorNode(_through(t, body), color, body);
}

MathNode _mathchoice(LatexParser p, Token t) {
  final d = p._mathArgument(t);
  final tt = p._mathArgument(t);
  final s = p._mathArgument(t);
  final ss = p._mathArgument(t);
  return MathChoiceNode(_through(t, ss), d, tt, s, ss);
}

// ---------------------------------------------------------------------------
// Spacing

const Map<String, Dimension> _fixedSpaces = {
  r'\,': Dimension(3, LengthUnit.mu),
  r'\:': Dimension(4, LengthUnit.mu),
  r'\>': Dimension(4, LengthUnit.mu),
  r'\;': Dimension(5, LengthUnit.mu),
  r'\!': Dimension(-3, LengthUnit.mu),
  r'\negmedspace': Dimension(-4, LengthUnit.mu),
  r'\negthickspace': Dimension(-5, LengthUnit.mu),
  r'\quad': Dimension(1, LengthUnit.em),
  r'\qquad': Dimension(2, LengthUnit.em),
  r'\enspace': Dimension(0.5, LengthUnit.em),
  r'\enskip': Dimension(0.5, LengthUnit.em),
};

MathNode _fixedSpace(LatexParser p, Token t) {
  // \, \: \; \! are \mskip\thinmuskip and so on: set, they follow.
  if (p._macros.hasState) {
    final register = switch (t.text) {
      r'\,' || r'\!' => r'\thinmuskip',
      r'\:' || r'\>' => r'\medmuskip',
      r'\;' => r'\thickmuskip',
      _ => null,
    };
    final set = register == null ? null : p._lengthSet(register);
    if (set != null) {
      return SpaceNode(
        t.span,
        width: t.text == r'\!' ? -set : set,
        command: r'\mskip',
      );
    }
  }
  return SpaceNode(t.span, width: _fixedSpaces[t.text], command: t.text);
}

MathNode _interwordSpace(LatexParser p, Token t) => SpaceNode(
  t.span,
  spaceKind: t.text == r'\nobreakspace'
      ? SpaceKind.nonBreaking
      : SpaceKind.interword,
  command: t.text,
);

MathNode _hspace(LatexParser p, Token t) {
  if (LatexParser._isChar(p._x.peekRaw(), '*')) p._x.popRaw();
  final glue = p._lengthArg(t);
  // \hspace{\fill}, \hspace{\stretch{2}}: fills, as many as the stretch.
  final fill = glue == null ? null : _fills(p, t, glue);
  if (fill != null) return fill;
  final width = glue == null ? null : p._clampSize(glue.base.toDimension(), t);
  return SpaceNode(t.span, width: width ?? Dimension.zero, command: t.text);
}

/// Infinite [glue] with no natural width as `\hfill`s (one per unit of
/// stretch, up to ten), or null.
MathNode? _fills(LatexParser p, Token t, TexGlue glue) {
  if (!glue.isFill || !glue.base.isZero || glue.stretch < 0) return null;
  final n = glue.stretch.round().clamp(1, 10);
  final command = glue.stretchOrder == 1 ? r'\hfil' : r'\hfill';
  final fill = SpaceNode(
    t.span,
    width: const Dimension(1, LengthUnit.em),
    command: command,
  );
  return n == 1 ? fill : RowNode(t.span, [for (var i = 0; i < n; i++) fill]);
}

MathNode _kern(LatexParser p, Token t) {
  // \hskip and \mskip take glue: `\hskip 0pt plus 1fill` is a fill.
  final glue = p._lengthArg(
    t,
    glue: t.text == r'\hskip' || t.text == r'\mskip',
  );
  final fill = glue == null ? null : _fills(p, t, glue);
  if (fill != null) return fill;
  final width = glue == null ? null : p._clampSize(glue.base.toDimension(), t);
  if (width != null) {
    final isMu = width.unit == LengthUnit.mu;
    final wantsMu = t.text == r'\mkern' || t.text == r'\mskip';
    if (isMu != wantsMu) {
      p._nonstrict(
        'muUnit',
        wantsMu
            ? '${t.text} expects mu units'
            : '${t.text} does not accept mu units; use \\mkern',
        t.span,
      );
    }
  }
  return SpaceNode(t.span, width: width ?? Dimension.zero, command: t.text);
}

// ---------------------------------------------------------------------------
// Breaks and groups

MathNode _penalty(LatexParser p, Token t) {
  final b = StringBuffer();
  p._skipSpaces();
  while (true) {
    final next = p._peek();
    if (next.kind == TokenKind.character &&
        (next.text == '-' ||
            next.text == '+' ||
            int.tryParse(next.text) != null)) {
      b.write(p._pop().text);
    } else {
      break;
    }
  }
  final value = int.tryParse(b.toString().replaceAll('+', ''));
  if (value == null && p._peek().isEof) {
    p._incomplete(r'a number after \penalty', t.span);
    return IncompleteNode(t.span);
  }
  if (value == null) {
    return p._errorNode('invalidPenalty', r'\penalty needs a number', t);
  }
  return BreakNode(t.span, value, command: t.text);
}

MathNode _linebreak(LatexParser p, Token t) {
  final level = p._rawStringArg(optional: true).trim();
  const penalties = [0, 51, 151, 301, 10000];
  final n = int.tryParse(level) ?? 4;
  final magnitude = penalties[n.clamp(0, 4)];
  return BreakNode(
    t.span,
    t.text == r'\linebreak' ? -magnitude : magnitude,
    command: t.text,
  );
}

MathNode _begingroup(LatexParser p, Token t) {
  p._macros.beginGroup();
  final (row, stop) = p._parseRow(const _Stops(endGroup: true));
  p._macros.endGroup();
  if (stop.isEof) {
    p._incomplete(r'\endgroup', stop.span);
    return RowNode(
      SourceSpan.between(t.span.start, p.source.text.length),
      row.nodes,
      incomplete: true,
    );
  }
  final end = p._pop();
  return RowNode(
    SourceSpan(t.span.start, math.max(t.span.end, end.span.end)),
    row.nodes,
  );
}

// ---------------------------------------------------------------------------
// Numbering

MathNode? _tagCommand(LatexParser p, Token t) {
  var starred = false;
  if (LatexParser._isChar(p._x.peekRaw(), '*')) {
    p._x.popRaw();
    starred = true;
  }
  final body = p._textArgument(t);
  p._setTag(TagNode(_through(t, body), _asRow(body), starred: starred));
  return null;
}

MathNode? _eqno(LatexParser p, Token t) {
  final tokens = <Token>[];
  var depth = 0;
  while (true) {
    final u = p._x.peekRaw();
    if (u.isEof) break;
    if (u.kind == TokenKind.character && !u.noexpand) {
      if (u.text == '{') depth++;
      if (u.text == '}') {
        if (depth == 0) break;
        depth--;
      }
      if (u.text == '&' && depth == 0) break;
    }
    if (depth == 0 &&
        u.isControl &&
        const {r'\\', r'\cr', r'\end'}.contains(u.text)) {
      break;
    }
    tokens.add(p._x.popRaw());
  }
  final at = tokens.isEmpty ? t.span : t.span.cover(tokens.last.span);
  // Math, set as the number: \tag*{$…$}.
  p._x.pushAll([
    Token(TokenKind.character, '{', t.span),
    Token(TokenKind.character, r'$', t.span),
    ...tokens,
    Token(TokenKind.character, r'$', at),
    Token(TokenKind.character, '}', at),
  ]);
  final body = p._textArgument(t);
  p._setTag(
    TagNode(
      SourceSpan(t.span.start, at.end),
      _asRow(body),
      starred: true,
      left: t.text == r'\leqno',
    ),
  );
  return null;
}

MathNode? _newtagform(LatexParser p, Token t) {
  final name = p._rawStringArg().trim();
  final format = p._rawStringArg(optional: true).trim();
  final left = p._textArgument(t);
  final right = p._textArgument(t);
  p._tagForms[name] = TagForm(
    name,
    _asRow(left),
    _asRow(right),
    // The text font commands; other formats are not applied.
    format: _tagFormats.contains(format) ? format : null,
  );
  return null;
}

const _tagFormats = {
  r'\textbf',
  r'\textit',
  r'\textsl',
  r'\textsf',
  r'\texttt',
  r'\textrm',
  r'\textup',
  r'\textsc',
  r'\emph',
};

MathNode? _usetagform(LatexParser p, Token t) {
  final name = p._rawStringArg().trim();
  p._tagForm = name == 'default' ? null : p._tagForms[name];
  if (name != 'default' && p._tagForm == null && !p._rawCutOff) {
    p._error('unknownTagForm', "Unknown tag form '$name'", t.span);
  }
  return null;
}

MathNode? _labelCommand(LatexParser p, Token t) {
  final name = p._rawStringArg().trim();
  p._setLabel(name, t.span);
  return null;
}

MathNode _ref(LatexParser p, Token t) {
  final name = p._rawStringArg().trim();
  return RefNode(t.span, name, parenthesized: t.text == r'\eqref');
}

MathNode? _notag(LatexParser p, Token t) {
  p._noNumber = true;
  return null;
}

// ---------------------------------------------------------------------------
// Links and hooks

String _urlArg(LatexParser p) => p._rawStringArg().replaceAllMapped(
  RegExp(r'\\([#$%&~_^{}\\])'),
  (m) => m[1]!,
);

String _protocol(String url) {
  final m = RegExp(r'^\s*([a-zA-Z][a-zA-Z0-9+\-.]*):').firstMatch(url);
  return m == null ? '_relative' : m[1]!.toLowerCase();
}

bool _trusted(LatexParser p, Token t, {String? url}) {
  final ok = p.options.isTrusted(
    TrustContext(
      command: t.text,
      url: url,
      protocol: url == null ? null : _protocol(url),
      span: t.span,
    ),
  );
  if (!ok) {
    p._report(
      Diagnostic(
        code: 'untrusted',
        message: '${t.text} is not trusted; its content is shown without it',
        span: t.span,
        severity: Severity.warning,
      ),
    );
  }
  return ok;
}

MathNode _href(LatexParser p, Token t) {
  final url = _urlArg(p);
  final body = p._mathArgument(t);
  if (!_trusted(p, t, url: url)) return body;
  return LinkNode(_through(t, body), url, body);
}

MathNode _url(LatexParser p, Token t) {
  final url = _urlArg(p);
  final MathNode text = FontNode(t.span, 'texttt', TextNode(t.span, url));
  final body = p._mode == Mode.text
      ? text
      : TextGroupNode(t.span, RowNode(t.span, [text]));
  if (!_trusted(p, t, url: url)) return body;
  return LinkNode(t.span, url, body);
}

MathNode _html(LatexParser p, Token t) {
  final value = p._rawStringArg();
  final body = p._mathArgument(t);
  if (!_trusted(p, t)) return body;
  final attribute = switch (t.text) {
    r'\htmlClass' || r'\class' => 'class',
    r'\htmlId' || r'\cssId' => 'id',
    r'\htmlStyle' || r'\style' => 'style',
    _ => 'data',
  };
  return HtmlNode(_through(t, body), attribute, value, body);
}

MathNode _includegraphics(LatexParser p, Token t) {
  final optionsText = p._rawStringArg(optional: true);
  final src = _urlArg(p);
  if (!_trusted(p, t, url: src)) {
    // Kept as typed, arguments included, so toLatex gives it back.
    final end = math.max(t.span.end, p._x.peekRaw().span.start);
    return ErrorNode(
      SourceSpan(t.span.start, end),
      'untrusted',
      r'\includegraphics is not trusted',
      p.source.text.substring(t.span.start, end).trimRight(),
    );
  }
  Dimension? width;
  Dimension? height;
  Dimension? totalHeight;
  String? alt;
  for (final pair in optionsText.split(',')) {
    final kv = pair.split('=');
    if (kv.length != 2) continue;
    final key = kv[0].trim();
    final value = kv[1].trim();
    switch (key) {
      case 'width':
        width = p._dimensionOf(value, t);
      case 'height':
        height = p._dimensionOf(value, t);
      case 'totalheight':
        totalHeight = p._dimensionOf(value, t);
      case 'alt':
        alt = value;
    }
  }
  return GraphicsNode(
    t.span,
    src,
    width: width,
    height: height,
    totalHeight: totalHeight,
    alt: alt,
  );
}

// ---------------------------------------------------------------------------
// Array helpers used outside environments

MathNode _misplacedRule(LatexParser p, Token t) {
  if (t.text == r'\cline') p._rawStringArg();
  return p._errorNode(
    'misplacedRule',
    '${t.text} is only allowed at the start of an array row',
    t,
  );
}

MathNode _multicolumn(LatexParser p, Token t) {
  final countText = p._rawStringArg().trim();
  final countCutOff = p._rawCutOff;
  final columns = p._columnSpec(t);
  final body = p._spanningBody(t, columns.whereType<AlignColumn>().firstOrNull);
  final count = int.tryParse(countText);
  if (!countCutOff && (count == null || count < 1)) {
    p._error(
      'invalidMulticolumn',
      r'\multicolumn needs a column count',
      t.span,
    );
  }
  final span = count == null || count < 1 ? 1 : count;
  return MultiColumnNode(_through(t, body), span, columns, body);
}

/// amsmath's `\hdotsfor[factor]{n}`: dots across [n] columns, spaced
/// [factor] times `\dotsspace@` (1.5 mu) on each side of each dot.
MathNode _hdotsfor(LatexParser p, Token t) {
  final factorText = p._rawStringArg(optional: true).trim();
  final countText = p._rawStringArg().trim();
  final count = int.tryParse(countText);
  final factor = p._factor(factorText, t) ?? 1;
  if (!p._rawCutOff && (count == null || count < 1)) {
    p._error('invalidMulticolumn', r'\hdotsfor needs a column count', t.span);
  }
  final span = SourceSpan.between(t.span.start, p._x.peekRaw().span.start);
  return MultiColumnNode(span, count == null || count < 1 ? 1 : count, const [
    AlignColumn('c'),
  ], SpaceNode(span, width: Dimension(factor, LengthUnit.em), command: t.text));
}

MathNode? _cellcolor(LatexParser p, Token t) {
  final color = p._colorArg(t);
  final target = switch (t.text) {
    r'\rowcolor' => TableColorTarget.row,
    r'\columncolor' => TableColorTarget.column,
    _ => TableColorTarget.cell,
  };
  if (target != TableColorTarget.cell) {
    p._rawStringArg(optional: true); // left and right overhang
    p._rawStringArg(optional: true);
  }
  if (color == null) {
    return ErrorNode(t.span, 'invalidColor', 'Invalid colour', t.text);
  }
  final fill = CellColorNode(t.span, color, target: target);
  final fills = p._cellFills;
  if (fills == null) return fill;
  fills.add(fill);
  return null;
}

// ---------------------------------------------------------------------------
// Accents and arrows (called from LatexParser._command)

extension on LatexParser {
  MathNode _accent(Token t, AccentInfo info) {
    if (_mode == Mode.text) {
      if (!info.text) {
        _nonstrict(
          'mathAccentInText',
          '${t.text} is a math accent used in text mode',
          t.span,
        );
      } else {
        final arg = _textArgument(t);
        final composed = _composeTextAccent(t, arg);
        if (composed != null) return composed;
        return AccentNode(
          _through(t, arg),
          arg,
          info.accent,
          under: info.under,
          command: t.text,
        );
      }
    } else if (!info.math) {
      _nonstrict(
        'textAccentInMath',
        '${t.text} is a text accent used in math mode',
        t.span,
      );
    }
    final base = _mathArgument(t);
    return AccentNode(
      _through(t, base),
      base,
      info.accent,
      stretchy: info.stretchy,
      under: info.under,
      command: t.text,
    );
  }

  MathNode _extensibleArrow(Token t) {
    final below = _optionalArgument(t);
    final above = _mathArgument(t);
    bool empty(MathNode? n) => n == null || (n is RowNode && n.nodes.isEmpty);
    return ExtArrowNode(
      _through(t, above),
      t.text,
      above: empty(above) ? null : above,
      below: empty(below) ? null : below,
    );
  }
}

/// multirow: `\multirow[vpos]{rows}[struts]{width}[vmove]{text}`.
MathNode _multirow(LatexParser p, Token t) {
  final position = p._rawStringArg(optional: true).trim();
  final count = int.tryParse(p._rawStringArg().trim()) ?? 1;
  p._rawStringArg(optional: true); // bigstruts
  final widthText = p._rawStringArg().trim();
  final move = p._rawStringArg(optional: true).trim();
  final body = _textBody(p, t);
  return MultiRowNode(
    _through(t, body),
    count,
    body,
    position: position == 't' || position == 'b' ? position : null,
    width: widthText == '*' || widthText == '='
        ? null
        : p._dimensionOf(widthText, t),
    move: move.isEmpty ? null : p._dimensionOf(move, t),
  );
}

MathNode _fill(LatexParser p, Token t) => SpaceNode(
  t.span,
  width: const Dimension(1, LengthUnit.em),
  command: t.text,
);

MathNode _skew(LatexParser p, Token t) {
  final n = p._factor(p._rawStringArg().trim(), t) ?? 0;
  // The accent's name ({\hat} or \hat), then its base.
  final name = p._rawStringArg().trim();
  final info = accents[name];
  final base = p._mathArgument(t);
  if (info == null) return base;
  return AccentNode(
    _through(t, base),
    base,
    info.accent,
    stretchy: info.stretchy,
    under: info.under,
    command: name,
    skew: n,
  );
}

MathNode _vspace(LatexParser p, Token t) {
  if (LatexParser._isChar(p._x.peekRaw(), '*')) p._x.popRaw();
  final height = p._sizeArg(t) ?? Dimension.zero;
  return SpaceNode(t.span, width: height, command: t.text);
}

// ---------------------------------------------------------------------------
// TeX and LaTeX kernel commands

/// `\[…\]` inside a formula (or text): display-style math, with a warning
/// (LaTeX allows it only to start display math).
MathNode _displayIsland(LatexParser p, Token t) {
  p._nonstrict(
    'displayMathInMath',
    r'\[…\] inside a formula: read as display-style math',
    t.span,
  );
  final saved = p._mode;
  p._setMode(Mode.math);
  final (row, stop) = p._parseRow(const _Stops(island: r'\]'));
  p._setMode(saved);
  int end;
  if (stop.isEof) {
    p._incomplete(r'\]', stop.span);
    end = p.source.text.length;
  } else {
    end = p._pop().span.end;
  }
  final span = SourceSpan.between(t.span.start, end);
  final display = StyleNode(span, MathStyle.display, RowNode(span, row.nodes));
  // In text, an unbraced row is math.
  return saved == Mode.text ? RowNode(span, [display]) : display;
}

/// `\vbox{…}` and `\vtop{…}`: lines (each `\hbox`, `\\`- or `\par`-ended
/// line of text) stacked, the baseline at the last line or the first.
/// `to` and `spread` are read and not applied.
MathNode _vbox(LatexParser p, Token t) {
  _boxSize(p, t);
  p._skipSpaces();
  final open = p._peek();
  if (!LatexParser._isChar(open, '{')) {
    if (open.isEof) {
      p._incomplete('{', open.span);
      return IncompleteNode(SourceSpan.empty(open.span.start));
    }
    return p._errorNode('missingArgument', '${t.text} needs {…}', t);
  }
  p._pop();
  final saved = p._mode;
  p._setMode(Mode.text);
  p._vboxLevel++;
  p._macros.beginGroup();
  final RowNode body;
  final Token stop;
  try {
    (body, stop) = p._parseRow(const _Stops(closeBrace: true));
  } finally {
    p._macros.endGroup();
    p._vboxLevel--;
    p._setMode(saved);
  }
  var end = p.source.text.length;
  var incomplete = false;
  if (stop.isEof) {
    p._incomplete('}', stop.span);
    incomplete = true;
  } else {
    end = p._pop().span.end;
  }
  // Lines: each box on its own, text between them as one line.
  final lines = <List<MathNode>>[[]];
  for (final n in body.nodes) {
    final box =
        n is TextGroupNode && n.command == r'\hbox' ||
        n is ArrayNode &&
            (n.environment == r'\vbox' || n.environment == r'\vtop');
    if (n is LineBreakNode) {
      lines.add([]);
    } else if (box) {
      if (lines.last.isNotEmpty) lines.add([]);
      lines.last.add(n);
      lines.add([]);
    } else {
      lines.last.add(n);
    }
  }
  lines.removeWhere(
    (l) => l.every(
      (n) => n is SpaceNode || (n is TextNode && n.text.trim().isEmpty),
    ),
  );
  final span = SourceSpan.between(t.span.start, end);
  final none = SpacerColumn(RowNode(SourceSpan.empty(t.span.end), const []));
  return ArrayNode(
    span,
    t.text,
    ArrayKind.array,
    [
      for (final l in lines)
        ArrayRow([
          RowNode(_cover(l, span), [
            if (l.length == 1 && l.single is TextGroupNode)
              l.single
            else
              TextGroupNode(
                _cover(l, span),
                _Environments._trimText(RowNode(_cover(l, span), l)),
              ),
          ]),
        ]),
    ],
    columns: [none, const AlignColumn('l'), none],
    position: t.text == r'\vtop' ? 't' : 'b',
    incomplete: incomplete,
  );
}

SourceSpan _cover(List<MathNode> nodes, SourceSpan fallback) =>
    nodes.isEmpty ? fallback : nodes.first.span.cover(nodes.last.span);

/// Reads `to <dimen>` or `spread <dimen>` after a box command: the size and
/// whether it is `spread`, or null when neither is there.
(Dimension, bool)? _boxSize(LatexParser p, Token t) {
  p._x.skipRawSpaces();
  final next = p._x.peekRaw();
  if (!(LatexParser._isChar(next, 't') || LatexParser._isChar(next, 's'))) {
    return null;
  }
  final s = TexScanner(p._x);
  try {
    final spread = s.keyword('spread');
    if (!spread && !s.keyword('to')) return null;
    final size = p._sizeArg(t) ?? Dimension.zero;
    return (size, spread);
  } on LimitExceeded catch (e) {
    p._abort(e);
    return null;
  }
}

/// `\hbox to 3em{a\hss b}`: the text in a box that wide, its fills
/// (`\hss`, `\hfil`) sharing what is left. `spread` is read and not
/// applied.
MathNode? _hboxTo(LatexParser p, Token t) {
  final size = _boxSize(p, t);
  if (size == null) return null;
  final body = _textBody(p, t, command: t.text);
  if (size.$2) return body;
  final cell = body is TextGroupNode
      ? RowNode(body.span, [body])
      : RowNode(body.span, [
          TextGroupNode(body.span, body is RowNode ? body : _asRow(body)),
        ]);
  return ArrayNode(
    _through(t, body),
    r'\hbox',
    ArrayKind.multline,
    [
      ArrayRow([cell]),
    ],
    columns: [AlignColumn('l', width: size.$1)],
    position: 't',
  );
}

/// `\moveleft<dimen>` and `\moveright<dimen>` before a box: the box moved
/// sideways.
MathNode _move(LatexParser p, Token t) {
  final d = p._sizeArg(t) ?? Dimension.zero;
  final body = p._mathArgument(t);
  final shift = t.text == r'\moveleft' ? -d : d;
  return RowNode(_through(t, body), [
    SpaceNode(t.span, width: shift, command: r'\hspace'),
    body,
    SpaceNode(t.span, width: -shift, command: r'\hspace'),
  ]);
}

/// Infinite glue with no width of its own (`\hss`).
MathNode _zeroFill(LatexParser p, Token t) => SpaceNode(
  t.span,
  width: const Dimension(0, LengthUnit.em),
  command: t.text,
);

/// `\vskip<glue>`: vertical space after the line, as `\vspace`.
MathNode _vskip(LatexParser p, Token t) {
  final glue = p._lengthArg(t, glue: true);
  final height = glue == null
      ? Dimension.zero
      : p._clampSize(glue.base.toDimension(), t);
  return SpaceNode(t.span, width: height, command: r'\vspace');
}

/// `\vrule` and `\hrule` with TeX's `width`, `height` and `depth`, in any
/// order. Unspecified: a vertical rule 0.4 pt wide spans a line (0.75 em
/// up, 0.25 em down); a horizontal one is 0.4 pt thick and 1 em long.
MathNode _texRule(LatexParser p, Token t) {
  final vertical = t.text == r'\vrule';
  Dimension? width, height, depth;
  final s = TexScanner(p._x);
  try {
    while (true) {
      if (s.keyword('width')) {
        width = p._sizeArg(t);
      } else if (s.keyword('height')) {
        height = p._sizeArg(t);
      } else if (s.keyword('depth')) {
        depth = p._sizeArg(t);
      } else {
        break;
      }
    }
  } on LimitExceeded catch (e) {
    p._abort(e);
  }
  width ??= vertical
      ? const Dimension(0.4, LengthUnit.pt)
      : const Dimension(1, LengthUnit.em);
  height ??= vertical
      ? const Dimension(0.75, LengthUnit.em)
      : const Dimension(0.4, LengthUnit.pt);
  depth ??= vertical ? const Dimension(0.25, LengthUnit.em) : Dimension.zero;
  final total =
      (TexLength.fromDimension(height) + TexLength.fromDimension(depth))
          .toDimension();
  return RuleNode(t.span, width, total, shift: -depth);
}

/// `\vline` in a cell: a rule through the row (the array strut's height
/// and depth, 0.84 and 0.36 em).
MathNode _vline(LatexParser p, Token t) => RuleNode(
  t.span,
  const Dimension(0.4, LengthUnit.pt),
  const Dimension(1.2, LengthUnit.em),
  shift: const Dimension(-0.36, LengthUnit.em),
);

MathNode _misplacedNoalign(LatexParser p, Token t) {
  p._rawGroupTokens();
  return p._errorNode(
    'misplacedNoalign',
    r'\noalign is only allowed between the rows of an alignment',
    t,
  );
}

/// `\count3=5` and the like: an assignment to a numbered register.
MathNode? _numberedRegister(LatexParser p, Token t) {
  try {
    final n = TexScanner(p._x).scanInt() ?? 0;
    assignRegister(p._x, numberedRegister(t.text, n));
  } on LimitExceeded catch (e) {
    p._abort(e);
  }
  return null;
}

/// plain TeX's `\matrix{…}`, `\pmatrix`, `\bordermatrix`, `\cases`,
/// `\displaylines`, `\eqalignno`, `\leqalignno` and `\oalign`: rows end
/// with `\cr`, the argument ends the alignment.
MathNode _plainArray(LatexParser p, Token t) {
  p._skipSpaces();
  final open = p._peek();
  if (!LatexParser._isChar(open, '{')) {
    if (open.isEof) {
      p._incomplete('the argument of ${t.text}', open.span);
      return IncompleteNode(SourceSpan.empty(open.span.start));
    }
    return p._errorNode('missingArgument', '${t.text} needs {…}', t);
  }
  p._pop();
  final none = SpacerColumn(RowNode(SourceSpan.empty(t.span.end), const []));
  final spec = switch (t.text) {
    r'\pmatrix' => const _EnvSpec(
      ArrayKind.matrix,
      leftDelim: '(',
      rightDelim: ')',
    ),
    // The second column is text, as in plain TeX.
    r'\cases' => const _EnvSpec(
      ArrayKind.cases,
      columns: [_l, _l],
      leftDelim: '{',
      textColumns: {1},
    ),
    r'\displaylines' => const _EnvSpec(ArrayKind.gathered, columns: [_c]),
    r'\eqalignno' || r'\leqalignno' => const _EnvSpec(ArrayKind.aligned),
    r'\oalign' => const _EnvSpec(ArrayKind.array, textCells: true),
    _ => const _EnvSpec(ArrayKind.matrix),
  };
  final oalign = t.text == r'\oalign';
  final a = p._arrayNode(
    t,
    t.text,
    spec.kind,
    spec: spec,
    untilBrace: true,
    columnsGiven: oalign ? [none, _l, none] : null,
    position: oalign ? 't' : null,
  );
  if (t.text != r'\eqalignno' && t.text != r'\leqalignno') return a;
  // The third column is the equation number (at the left for
  // \leqalignno).
  return ArrayNode(
    a.span,
    a.environment,
    a.arrayKind,
    [
      for (final r in a.rows)
        r.cells.length < 3
            ? r
            : ArrayRow(
                r.cells.sublist(0, 2),
                gap: r.gap,
                linesAbove: r.linesAbove,
                label: r.label,
                tag: TagNode(
                  r.cells[2].span,
                  RowNode(r.cells[2].span, [
                    RowNode(r.cells[2].span, [r.cells[2]]),
                  ], braced: true),
                  starred: true,
                  left: t.text == r'\leqalignno',
                ),
              ),
    ],
    linesBelow: a.linesBelow,
    incomplete: a.incomplete,
  );
}

/// plain TeX's `\ooalign{a\cr b}`: the lines on top of each other, each
/// centred on the first.
MathNode _ooalign(LatexParser p, Token t) {
  final a = _plainArray(p, Token(t.kind, r'\oalign', t.span));
  if (a is! ArrayNode || a.rows.isEmpty) return a;
  final lines = [
    for (final r in a.rows)
      if (r.cells.isNotEmpty) r.cells.first,
  ];
  var node = lines.first;
  for (final line in lines.skip(1)) {
    node = EncloseNode(
      a.span,
      node,
      const {'overprint'},
      target: line,
      command: r'\ooalign',
    );
  }
  return node;
}
