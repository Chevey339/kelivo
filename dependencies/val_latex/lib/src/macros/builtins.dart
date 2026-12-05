import '../ast/values.dart';
import '../diagnostics.dart';
import '../lexer/lexer.dart';
import '../lexer/token.dart';
import '../source/span.dart';
import '../symbols/symbols.dart';
import 'expander.dart';
import 'macro.dart';
import 'mathchar.dart';
import 'tex.dart';
import 'xparse.dart';

List<Token> _lex(String s) => Lexer(s).tokenize();

bool _isChar(Token t, String c) => t.kind == TokenKind.character && t.text == c;

/// Macros every parse starts with: TeX/LaTeX definition primitives and
/// convenience commands that are easiest to express as other TeX.
final Map<String, MacroDefinition> builtinMacros = {
  ...texMacros,
  ...xparseMacros,
  ...mathCharMacros,
  // ---- Definition primitives -------------------------------------------
  r'\def': FunctionMacro((e, call) => _def(e, call, global: false)),
  r'\gdef': FunctionMacro((e, call) => _def(e, call, global: true)),
  r'\edef': FunctionMacro(
    (e, call) => _def(e, call, global: false, expand: true),
  ),
  r'\xdef': FunctionMacro(
    (e, call) => _def(e, call, global: true, expand: true),
  ),
  r'\global': const FunctionMacro(_global),
  // Debugging commands: they write to TeX's log and typeset nothing.
  r'\show': const FunctionMacro(_show),
  r'\message': const FunctionMacro(_dropArgument),
  r'\errmessage': const FunctionMacro(_dropArgument),
  r'\let': FunctionMacro((e, call) => _let(e, call, global: false)),
  r'\futurelet': const FunctionMacro(_futurelet),
  r'\newcommand': FunctionMacro(
    (e, call) => _newcommand(e, call, _Redefine.mustBeNew),
  ),
  r'\renewcommand': FunctionMacro(
    (e, call) => _newcommand(e, call, _Redefine.mustExist),
  ),
  r'\providecommand': FunctionMacro(
    (e, call) => _newcommand(e, call, _Redefine.ifMissing),
  ),
  // Defines or redefines, without a warning either way.
  r'\DeclareRobustCommand': FunctionMacro(
    (e, call) => _newcommand(e, call, _Redefine.always),
  ),
  r'\DeclareMathOperator': const FunctionMacro(_declareMathOperator),
  r'\DeclarePairedDelimiter': const FunctionMacro(_declarePairedDelimiter),
  r'\DeclarePairedDelimiterX': FunctionMacro(
    (e, call) => _declarePairedDelimiterX(e, call, prePost: false),
  ),
  r'\DeclarePairedDelimiterXPP': FunctionMacro(
    (e, call) => _declarePairedDelimiterX(e, call, prePost: true),
  ),
  // Outside a delimiter body: nothing (normal size).
  r'\delimsize': TokenMacro.parse(''),
  r'\expandafter': const FunctionMacro(_expandafter),
  r'\noexpand': const FunctionMacro(_noexpand),
  r'\@ifstar': const FunctionMacro(_ifstar),
  r'\@ifnextchar': const FunctionMacro(_ifnextchar),
  r'\@firstoftwo': TokenMacro.parse('#1'),
  r'\@secondoftwo': TokenMacro.parse('#2'),
  r'\TextOrMath': FunctionMacro((e, call) {
    final text = e.readArgument().tokens;
    final math = e.readArgument().tokens;
    return e.mode == Mode.text ? text : math;
  }),
  r'\char': const FunctionMacro(_char),

  // ---- Spaces and shorthands -------------------------------------------
  '~': TokenMacro.parse(r'\nobreakspace'),
  r'\iff': TokenMacro.parse(r'\;\Longleftrightarrow\;'),
  // Tables (tabular and its table float). A caption is a line of its own;
  // \centering, \arraybackslash do nothing here (rows are centred, cells
  // aligned by their column); \multirow shows its text in its first row.
  r'\caption': TokenMacro.parse(
    r'\\\text{#2}\\',
    numArgs: 2,
    optionalDefault: const [],
  ),
  r'\centering': TokenMacro.parse(''),
  r'\raggedright': TokenMacro.parse(''),
  r'\raggedleft': TokenMacro.parse(''),
  r'\arraybackslash': TokenMacro.parse(''),
  // Raised and lowered text (LaTeX 2e), in text and in math.
  r'\textsuperscript': TokenMacro.parse(
    r'\TextOrMath{$^{\text{#1}}$}{{}^{\text{#1}}}',
    numArgs: 1,
  ),
  r'\textsubscript': TokenMacro.parse(
    r'\TextOrMath{$_{\text{#1}}$}{{}_{\text{#1}}}',
    numArgs: 1,
  ),
  r'\vfill': TokenMacro.parse(''),
  r'\implies': TokenMacro.parse(r'\;\Longrightarrow\;'),
  r'\impliedby': TokenMacro.parse(r'\;\Longleftarrow\;'),
  r'\thinspace': TokenMacro.parse(r'\,'),
  r'\medspace': TokenMacro.parse(r'\:'),
  r'\thickspace': TokenMacro.parse(r'\;'),
  r'\negthinspace': TokenMacro.parse(r'\!'),
  r'\mathstrut': TokenMacro.parse(r'\vphantom{(}'),
  r'\strut': TokenMacro.parse(r'\vphantom{(}'),
  r'\hdots': TokenMacro.parse(r'\ldots'),
  r'\dotsb': TokenMacro.parse(r'\cdots'),
  r'\dotsm': TokenMacro.parse(r'\cdots'),
  r'\dotsi': TokenMacro.parse(r'\!\cdots'),
  r'\dotsc': TokenMacro.parse(r'\ldots'),
  r'\dotso': TokenMacro.parse(r'\ldots'),
  r'\dotsx': TokenMacro.parse(r'\ldots'),
  r'\dots': const FunctionMacro(_dots),
  r'\DOTSB': TokenMacro.parse(''),
  r'\DOTSI': TokenMacro.parse(''),
  r'\DOTSX': TokenMacro.parse(''),

  // ---- Modular arithmetic (amsmath) ------------------------------------
  // amsmath adds 5mu around "mod"; a \mathbin already gets 4mu in display
  // and text style but none in script styles.
  r'\bmod': TokenMacro.parse(
    r'\mathchoice{\mskip1mu}{\mskip1mu}{\mskip5mu}{\mskip5mu}'
    r'\mathbin{\mathrm{mod}}\penalty900'
    r'\mathchoice{\mskip1mu}{\mskip1mu}{\mskip5mu}{\mskip5mu}',
  ),
  r'\pod': TokenMacro.parse(
    r'\allowbreak\mathchoice{\mkern18mu}{\mkern8mu}{\mkern8mu}{\mkern8mu}'
    '(#1)',
  ),
  // amsmath: `mod` in the operator font but as an ordinary atom, so no
  // operator spacing is added to the 6mu.
  r'\pmod': TokenMacro.parse(r'\pod{\mathrm{mod}\mkern6mu#1}'),
  r'\mod': TokenMacro.parse(
    r'\allowbreak\mathchoice{\mkern18mu}{\mkern12mu}{\mkern12mu}{\mkern12mu}'
    r'\operatorname{mod}\,\,#1',
  ),

  // ---- Named operators built from others -------------------------------
  r'\argmax': TokenMacro.parse(r'\operatorname*{arg\,max}'),
  r'\argmin': TokenMacro.parse(r'\operatorname*{arg\,min}'),
  r'\plim': TokenMacro.parse(r'\mathop{\operatorname{plim}}\limits'),
  r'\injlim': TokenMacro.parse(r'\operatorname*{inj\,lim}'),
  r'\projlim': TokenMacro.parse(r'\operatorname*{proj\,lim}'),
  r'\varlimsup': TokenMacro.parse(r'\mathop{\overline{\mathrm{lim}}}\limits'),
  r'\varliminf': TokenMacro.parse(r'\mathop{\underline{\mathrm{lim}}}\limits'),
  r'\varinjlim': TokenMacro.parse(
    r'\mathop{\underrightarrow{\mathrm{lim}}}\limits',
  ),
  r'\varprojlim': TokenMacro.parse(
    r'\mathop{\underleftarrow{\mathrm{lim}}}\limits',
  ),

  // ---- Logos ------------------------------------------------------------
  r'\TeX': TokenMacro.parse(
    r'\textrm{T\kern-.1667em\raisebox{-.5ex}{E}\kern-.125em X}',
  ),
  r'\LaTeX': TokenMacro.parse(
    r'\textrm{L\kern-.36em\raisebox{.21em}{\scriptsize A}\kern-.15em\TeX}',
  ),
  r'\KaTeX': TokenMacro.parse(
    r'\textrm{K\kern-.17em\raisebox{.21em}{\scriptsize A}\kern-.15em\TeX}',
  ),

  // ---- braket package ---------------------------------------------------
  r'\bra': TokenMacro.parse(r'\mathinner{\langle{#1}|}'),
  r'\ket': TokenMacro.parse(r'\mathinner{|{#1}\rangle}'),
  r'\braket': TokenMacro.parse(r'\mathinner{\langle{#1}\rangle}'),
  r'\Bra': TokenMacro.parse(r'\left\langle#1\right|'),
  r'\Ket': TokenMacro.parse(r'\left|#1\right\rangle'),
  r'\Braket': _braketSet(
    r'\left\langle ',
    r'\,\middle\vert\,',
    r'\right\rangle ',
    all: true,
  ),
  r'\set': _braketSet(r'\{\,', r'\mid ', r'\,\}', all: false),
  r'\Set': _braketSet(
    r'\left\{\:',
    r'\;\middle\vert\;',
    r'\:\right\}',
    all: false,
  ),

  // ---- LaTeX kernel -------------------------------------------------------
  // \ensuremath{x}: x in math, $x$ in text.
  r'\ensuremath': TokenMacro.parse(r'\TextOrMath{$#1$}{#1}', numArgs: 1),
  // Fragile-command protection and @ as a letter: letters include @ here
  // already, and nothing is fragile.
  r'\protect': TokenMacro.parse(''),
  r'\makeatletter': TokenMacro.parse(''),
  r'\makeatother': TokenMacro.parse(''),
  r'\LaTeXe': TokenMacro.parse(
    r'\textrm{\LaTeX\kern.15em 2$_{\textstyle\varepsilon}$}',
  ),
  // btxdoc's logo.
  r'\BibTeX': TokenMacro.parse(
    r'\textrm{B\kern-.05em\textsc{i\kern-.025em b}\kern-.08em\TeX}',
  ),
  // A formula has no pages: an unresolved reference, as LaTeX shows it.
  r'\pageref': TokenMacro.parse(r'\textbf{??}', numArgs: 1),
  r'\xspace': const FunctionMacro(_xspace),
  // plain.tex: \let\sp=^ \let\sb=_ .
  r'\sp': TokenMacro.parse('^'),
  r'\sb': TokenMacro.parse('_'),
  // \Tiny (beamer, moresize): the smallest size here.
  r'\Tiny': TokenMacro.parse(r'\tiny'),
  r'\fontsize': const FunctionMacro(_fontsize),
  r'\selectfont': TokenMacro.parse(''),
  r'\fontfamily': FunctionMacro((e, call) => _fontAttribute(e, call, 0)),
  r'\fontseries': FunctionMacro((e, call) => _fontAttribute(e, call, 1)),
  r'\fontshape': FunctionMacro((e, call) => _fontAttribute(e, call, 2)),
  r'\usefont': FunctionMacro((e, call) {
    e.readArgument(); // encoding
    return [for (var i = 0; i < 3; i++) ..._fontAttribute(e, call, i)];
  }),
  r'\fontencoding': TokenMacro.parse('', numArgs: 1),
  r'\mathversion': FunctionMacro((e, call) {
    final v = e.readArgument().tokens.map((t) => t.text).join().trim();
    if (e.hitEndOfInput) return const [];
    return _lex(v == 'bold' ? r'\boldmath' : r'\unboldmath');
  }),
  r'\makebox': FunctionMacro((e, call) => _makebox(e, call, frame: false)),
  r'\framebox': FunctionMacro((e, call) => _makebox(e, call, frame: true)),
  // \parbox[pos][height][inner]{width}{text}: a minipage.
  r'\parbox': FunctionMacro((e, call) {
    final pos = e.readOptionalArgument();
    if (pos != null) {
      e.readOptionalArgument();
      e.readOptionalArgument();
    }
    final width = e.readArgument();
    final text = e.readArgument();
    if (width.incomplete) return const [];
    final at = call.span;
    return [
      ..._lexAt(r'\begin{minipage}', at),
      if (pos != null) ...[
        Token(TokenKind.character, '[', at),
        ...pos.tokens,
        Token(TokenKind.character, ']', at),
      ],
      Token(TokenKind.character, '{', at),
      ...width.tokens,
      Token(TokenKind.character, '}', at),
      ...text.tokens,
      ..._lexAt(r'\end{minipage}', at),
    ];
  }),
  // array: \extracolsep{…} in @{…} spreads the columns; not applied.
  r'\extracolsep': TokenMacro.parse('', numArgs: 1),
  r'\newcolumntype': const FunctionMacro(_newcolumntype),
  // Vertical space between lines: \vspace by LaTeX's amounts.
  r'\smallskip': TokenMacro.parse(r'\vspace{\smallskipamount}'),
  r'\medskip': TokenMacro.parse(r'\vspace{\medskipamount}'),
  r'\bigskip': TokenMacro.parse(r'\vspace{\bigskipamount}'),
  // plain.tex's \openup: rows of alignments further apart (by \jot here).
  r'\openup': FunctionMacro((e, call) {
    final d = TexScanner(e).scanDimen();
    final jot = registerOf(e.macros, r'\jot')!;
    if (d != null) {
      setRegister(
        e.macros,
        jot,
        (registerValue(e.macros, jot) as TexLength) + d,
      );
    }
    return const [];
  }),
  // plain.tex: \hskip-1000pt plus 1fill, so the cell's width ignores its
  // content; not applied (the content counts).
  r'\hidewidth': TokenMacro.parse(''),
  // plain.tex's old-style digits (a font feature not applied here).
  r'\oldstyle': TokenMacro.parse(''),
  r'\slash': TokenMacro.parse('/'),
  // plain.tex: \def\buildrel#1\over#2{\mathrel{\mathop{\kern\z@#2}\limits^{#1}}}
  r'\buildrel': TokenMacro.parse(
    r'\mathrel{\mathop{\kern0pt #2}\limits^{#1}}',
    numArgs: 2,
    delimiters: const [
      [],
      [Token(TokenKind.controlWord, r'\over', SourceSpan.empty(0))],
      [],
    ],
  ),
  // \crcr ends a row unless one just ended: here, \cr (an empty last row
  // is dropped).
  r'\crcr': TokenMacro.parse(r'\cr'),
  // latex.ltx: \let\bgroup={ \let\egroup=}.
  r'\bgroup': letCharacter(
    const Token(TokenKind.character, '{', SourceSpan.empty(0)),
  ),
  r'\egroup': letCharacter(
    const Token(TokenKind.character, '}', SourceSpan.empty(0)),
  ),

  // ---- Miscellaneous ----------------------------------------------------
  r'\textcopyright': TokenMacro.parse(r'\text{©}'),
  r'\registered': TokenMacro.parse(r'\text{®}'),
  r'\Rule': TokenMacro.parse(r'\rule{#1}{#2}'),
  // KaTeX's actuarial angle with n: \angl{n}.
  r'\angln': TokenMacro.parse(r'\angl{n}'),
  // amsmath's spacing helper behind \, \: \; \!: #1 a sign, #2 the math
  // skip, #3 the text kern.
  r'\tmspace': TokenMacro.parse(r'\TextOrMath{\kern#1#3}{\mskip#1#2}\relax'),
  // KaTeX's Khan Academy colours: \blue{x} is x in that colour.
  r'\blue': TokenMacro.parse(r'\textcolor[HTML]{6495ED}{#1}'),
  r'\orange': TokenMacro.parse(r'\textcolor[HTML]{FFA500}{#1}'),
  r'\pink': TokenMacro.parse(r'\textcolor[HTML]{FF00AF}{#1}'),
  r'\red': TokenMacro.parse(r'\textcolor[HTML]{DF0030}{#1}'),
  r'\green': TokenMacro.parse(r'\textcolor[HTML]{28AE7B}{#1}'),
  r'\purple': TokenMacro.parse(r'\textcolor[HTML]{9D38BD}{#1}'),
  r'\gray': TokenMacro.parse(r'\textcolor{gray}{#1}'),
  r'\blueA': TokenMacro.parse(r'\textcolor[HTML]{CCFAFF}{#1}'),
  r'\blueB': TokenMacro.parse(r'\textcolor[HTML]{80F6FF}{#1}'),
  r'\blueC': TokenMacro.parse(r'\textcolor[HTML]{63D9EA}{#1}'),
  r'\blueD': TokenMacro.parse(r'\textcolor[HTML]{11ACCD}{#1}'),
  r'\blueE': TokenMacro.parse(r'\textcolor[HTML]{0C7F99}{#1}'),
  r'\tealA': TokenMacro.parse(r'\textcolor[HTML]{94FFF5}{#1}'),
  r'\tealB': TokenMacro.parse(r'\textcolor[HTML]{26EDD5}{#1}'),
  r'\tealC': TokenMacro.parse(r'\textcolor[HTML]{01D1C1}{#1}'),
  r'\tealD': TokenMacro.parse(r'\textcolor[HTML]{01A995}{#1}'),
  r'\tealE': TokenMacro.parse(r'\textcolor[HTML]{208170}{#1}'),
  r'\greenA': TokenMacro.parse(r'\textcolor[HTML]{B6FFB0}{#1}'),
  r'\greenB': TokenMacro.parse(r'\textcolor[HTML]{8AF281}{#1}'),
  r'\greenC': TokenMacro.parse(r'\textcolor[HTML]{74CF70}{#1}'),
  r'\greenD': TokenMacro.parse(r'\textcolor[HTML]{1FAB54}{#1}'),
  r'\greenE': TokenMacro.parse(r'\textcolor[HTML]{0D923F}{#1}'),
  r'\goldA': TokenMacro.parse(r'\textcolor[HTML]{FFD0A9}{#1}'),
  r'\goldB': TokenMacro.parse(r'\textcolor[HTML]{FFBB71}{#1}'),
  r'\goldC': TokenMacro.parse(r'\textcolor[HTML]{FF9C39}{#1}'),
  r'\goldD': TokenMacro.parse(r'\textcolor[HTML]{E07D10}{#1}'),
  r'\goldE': TokenMacro.parse(r'\textcolor[HTML]{A75A05}{#1}'),
  r'\redA': TokenMacro.parse(r'\textcolor[HTML]{FCA9A9}{#1}'),
  r'\redB': TokenMacro.parse(r'\textcolor[HTML]{FF8482}{#1}'),
  r'\redC': TokenMacro.parse(r'\textcolor[HTML]{F9685D}{#1}'),
  r'\redD': TokenMacro.parse(r'\textcolor[HTML]{E84D39}{#1}'),
  r'\redE': TokenMacro.parse(r'\textcolor[HTML]{BC2612}{#1}'),
  r'\maroonA': TokenMacro.parse(r'\textcolor[HTML]{FFBDE0}{#1}'),
  r'\maroonB': TokenMacro.parse(r'\textcolor[HTML]{FF92C6}{#1}'),
  r'\maroonC': TokenMacro.parse(r'\textcolor[HTML]{ED5FA6}{#1}'),
  r'\maroonD': TokenMacro.parse(r'\textcolor[HTML]{CA337C}{#1}'),
  r'\maroonE': TokenMacro.parse(r'\textcolor[HTML]{9E034E}{#1}'),
  r'\purpleA': TokenMacro.parse(r'\textcolor[HTML]{DDD7FF}{#1}'),
  r'\purpleB': TokenMacro.parse(r'\textcolor[HTML]{C6B9FC}{#1}'),
  r'\purpleC': TokenMacro.parse(r'\textcolor[HTML]{AA87FF}{#1}'),
  r'\purpleD': TokenMacro.parse(r'\textcolor[HTML]{7854AB}{#1}'),
  r'\purpleE': TokenMacro.parse(r'\textcolor[HTML]{543B78}{#1}'),
  r'\mintA': TokenMacro.parse(r'\textcolor[HTML]{F5F9E8}{#1}'),
  r'\mintB': TokenMacro.parse(r'\textcolor[HTML]{EDF2DF}{#1}'),
  r'\mintC': TokenMacro.parse(r'\textcolor[HTML]{E0E5CC}{#1}'),
  r'\grayA': TokenMacro.parse(r'\textcolor[HTML]{F6F7F7}{#1}'),
  r'\grayB': TokenMacro.parse(r'\textcolor[HTML]{F0F1F2}{#1}'),
  r'\grayC': TokenMacro.parse(r'\textcolor[HTML]{E3E5E6}{#1}'),
  r'\grayD': TokenMacro.parse(r'\textcolor[HTML]{D6D8DA}{#1}'),
  r'\grayE': TokenMacro.parse(r'\textcolor[HTML]{BABEC2}{#1}'),
  r'\grayF': TokenMacro.parse(r'\textcolor[HTML]{888D93}{#1}'),
  r'\grayG': TokenMacro.parse(r'\textcolor[HTML]{626569}{#1}'),
  r'\grayH': TokenMacro.parse(r'\textcolor[HTML]{3B3E40}{#1}'),
  r'\grayI': TokenMacro.parse(r'\textcolor[HTML]{21242C}{#1}'),
  r'\kaBlue': TokenMacro.parse(r'\textcolor[HTML]{314453}{#1}'),
  r'\kaGreen': TokenMacro.parse(r'\textcolor[HTML]{71B307}{#1}'),
  r'\providecolor': FunctionMacro((e, call) {
    e.readArgument();
    e.readArgument();
    e.readArgument();
    return const [];
  }),
};

// ---------------------------------------------------------------------------

List<Token> _def(
  MacroExpander e,
  Token call, {
  required bool global,
  bool expand = false,
}) {
  final name = e.popRaw();
  if (name.isEof) return const [];
  if (!(name.isControl || _isChar(name, '~'))) {
    e.report(
      Diagnostic(
        code: 'invalidDefinition',
        message: 'Expected a control sequence after ${call.text}',
        span: name.span,
      ),
    );
    e.push(name);
    return const [];
  }
  // Parameter text: tokens up to the opening brace of the body.
  final delimiters = <List<Token>>[[]];
  var numArgs = 0;
  Token? braceDelimiter;
  while (true) {
    final t = e.popRaw();
    if (t.isEof) {
      return const [];
    }
    if (_isChar(t, '{')) break;
    if (_isChar(t, '#')) {
      final n = e.popRaw();
      if (n.isEof) return const [];
      if (_isChar(n, '{')) {
        // `#{`: the brace ends the parameter text and the body, so it is
        // put back where it was (TeX rule).
        delimiters.last.add(n);
        braceDelimiter = n;
        break;
      }
      final index = int.tryParse(n.text);
      if (index == null || index != numArgs + 1) {
        e.report(
          Diagnostic(
            code: 'invalidDefinition',
            message: 'Parameters of ${name.text} must be numbered 1, 2, …',
            span: n.span,
          ),
        );
        return const [];
      }
      numArgs++;
      delimiters.add([]);
      continue;
    }
    delimiters.last.add(t);
  }
  e.push(Token(TokenKind.character, '{', call.span));
  var body = e.readArgument().tokens;
  if (braceDelimiter != null) body = [...body, braceDelimiter];
  if (expand) {
    final saved = inExpandedDefinition;
    inExpandedDefinition = true;
    try {
      body = e.expandTokens(body);
    } finally {
      inExpandedDefinition = saved;
    }
    // \noexpand only kept a token from expanding now: in the stored body
    // it is an ordinary control sequence again (`\edef\b{\noexpand\a}`
    // expands \a when \b is used). Characters made by \char stay marked.
    body = [
      for (final t in body)
        t.noexpand && (t.isControl || _isChar(t, '~'))
            ? Token(t.kind, t.text, t.span, incomplete: t.incomplete)
            : t,
    ];
  }
  final delimited = delimiters.any((d) => d.isNotEmpty);
  e.macros.set(
    name.text,
    TokenMacro(
      body,
      numArgs: numArgs,
      delimiters: delimited ? delimiters : null,
    ),
    global: global,
  );
  afterAssignment(e);
  return const [];
}

List<Token> _global(MacroExpander e, Token call) {
  e.skipRawSpaces();
  final next = e.popRaw();
  if (next.isEof) return const [];
  if (next.kind == TokenKind.controlWord && e.isAtEnd(next)) {
    // \global\de… still being typed.
    return const [];
  }
  switch (next.text) {
    case r'\def' || r'\gdef':
      return _def(e, next, global: true);
    case r'\edef' || r'\xdef':
      return _def(e, next, global: true, expand: true);
    case r'\let':
      return _let(e, next, global: true);
    // Prefixes that change nothing here.
    case r'\global' || r'\long' || r'\outer' || r'\protected':
      return _global(e, next);
    case r'\futurelet':
      return _futurelet(e, next);
  }
  if (isRegisterCommand(e.macros, next.text)) {
    return globalRegisterCommand(e, next);
  }
  // A macro may expand to the definition (`\global\newlength`…).
  if (e.isExpandable(next) && e.macros[next.text] is! TokenMacro) {
    e.push(next);
    return const [];
  }
  e.report(
    Diagnostic(
      code: 'invalidGlobal',
      message: r'\global must be followed by \def, \edef or \let',
      span: next.span,
    ),
  );
  if (!next.isEof) e.push(next);
  return const [];
}

List<Token> _let(MacroExpander e, Token call, {required bool global}) {
  final name = e.popRaw();
  if (name.isEof) return const [];
  if (!(name.isControl || _isChar(name, '~'))) {
    e.report(
      Diagnostic(
        code: 'invalidDefinition',
        message: 'Expected a control sequence after ${call.text}',
        span: name.span,
      ),
    );
    if (!name.isEof) e.push(name);
    return const [];
  }
  // Optional `=` and one optional space after it.
  var target = e.popRaw();
  if (target.kind == TokenKind.space) target = e.popRaw();
  if (_isChar(target, '=')) {
    target = e.popRaw();
    if (target.kind == TokenKind.space) target = e.popRaw();
  }
  _letTo(e, name, target, global: global);
  return const [];
}

void _letTo(MacroExpander e, Token name, Token target, {required bool global}) {
  if (target.isEof) return;
  final existing = target.isControl || _isChar(target, '~')
      ? e.macros[target.text]
      : null;
  // A register: the name becomes the same register.
  final register = existing == null && target.isControl
      ? registerOf(e.macros, target.text)
      : null;
  if (register != null) {
    bindRegister(e.macros, name.text, register);
    return;
  }
  e.macros.set(
    name.text,
    existing ??
        // `\let\bgroup={`: the character itself, still a brace.
        (target.isControl || target.noexpand
            ? LetMacro(target)
            : letCharacter(target)),
    global: global,
  );
  afterAssignment(e);
}

/// `\show\cs`: TeX shows the token's meaning in its log.
List<Token> _show(MacroExpander e, Token call) {
  e.skipRawSpaces();
  if (!e.peekRaw().isEof) e.popRaw();
  return const [];
}

/// `\message{…}`, `\errmessage{…}`: TeX writes the text to its log.
List<Token> _dropArgument(MacroExpander e, Token call) {
  e.readArgument();
  return const [];
}

List<Token> _futurelet(MacroExpander e, Token call) {
  final name = e.popRaw();
  final first = e.popRaw();
  final second = e.peekRaw();
  _letTo(e, name, second, global: false);
  return [first];
}

enum _Redefine { mustBeNew, mustExist, ifMissing, always }

List<Token> _newcommand(MacroExpander e, Token call, _Redefine mode) {
  // Starred forms (\newcommand*) behave the same here.
  if (_isChar(e.peekRaw(), '*')) e.popRaw();
  final name = e.readMacroName();
  if (name == null) {
    if (e.peekRaw().isEof) return const [];
    e.report(
      Diagnostic(
        code: 'invalidDefinition',
        message: "${call.text}'s first argument must be a macro name",
        span: call.span,
      ),
    );
    return const [];
  }
  var numArgs = 0;
  final count = e.readOptionalArgument();
  if (count != null) {
    final text = count.tokens.map((t) => t.text).join().trim();
    final n = int.tryParse(text);
    if (count.incomplete) {
      // Still being typed.
    } else if (n == null || n < 0 || n > 9) {
      e.report(
        Diagnostic(
          code: 'invalidDefinition',
          message: 'Invalid number of arguments: $text',
          span: name.span,
        ),
      );
    } else {
      numArgs = n;
    }
  }
  final defaultArg = e.readOptionalArgument();
  final body = e.readArgument().tokens;

  final exists = e.isDefined(name.text);
  switch (mode) {
    case _Redefine.mustBeNew when exists:
      e.report(
        Diagnostic(
          code: 'redefinition',
          message:
              '${call.text}{${name.text}} redefines an existing command; '
              r'use \renewcommand',
          span: name.span,
          severity: Severity.warning,
        ),
      );
    case _Redefine.mustExist when !exists:
      e.report(
        Diagnostic(
          code: 'redefinition',
          message:
              '${call.text}{${name.text}} defines a new command; '
              r'use \newcommand',
          span: name.span,
          severity: Severity.warning,
        ),
      );
    case _Redefine.ifMissing when exists:
      return const [];
    default:
      break;
  }
  e.macros.set(
    name.text,
    TokenMacro(
      body,
      numArgs: numArgs,
      optionalDefault: defaultArg == null || numArgs == 0
          ? null
          : defaultArg.tokens,
    ),
  );
  return const [];
}

List<Token> _declareMathOperator(MacroExpander e, Token call) {
  final star = _isChar(e.peekRaw(), '*');
  if (star) e.popRaw();
  final name = e.readMacroName();
  final body = e.readArgument().tokens;
  if (name == null) return const [];
  e.macros.set(
    name.text,
    TokenMacro([
      ..._lex(star ? r'\operatorname*' : r'\operatorname'),
      Token(TokenKind.character, '{', call.span),
      ...body,
      Token(TokenKind.character, '}', call.span),
    ]),
  );
  return const [];
}

/// mathtools' `\DeclarePairedDelimiter{\abs}{\lvert}{\rvert}`: `\abs{x}`
/// uses fixed delimiters, `\abs*{x}` uses `\left…\right`, `\abs[\big]{x}`
/// uses the given size.
List<Token> _declarePairedDelimiter(MacroExpander e, Token call) {
  final name = e.readMacroName();
  final left = e.readArgument().tokens;
  final right = e.readArgument().tokens;
  if (name == null) return const [];
  e.macros.set(
    name.text,
    FunctionMacro((e, use) {
      e.skipRawSpaces();
      final star = _isChar(e.peekRaw(), '*');
      if (star) e.popRaw();
      final size = star ? null : e.readOptionalArgument();
      final body = e.readArgument().tokens;
      final open = Token(TokenKind.character, '{', use.span);
      final close = Token(TokenKind.character, '}', use.span);
      if (star) {
        return [
          ..._lex(r'\left'),
          ...left,
          ...body,
          ..._lex(r'\right'),
          ...right,
        ];
      }
      if (size != null && size.tokens.isNotEmpty) {
        final base = size.tokens.map((t) => t.text).join().trim();
        return [
          ..._lex('${base}l'),
          ...left,
          open,
          ...body,
          close,
          ..._lex('${base}r'),
          ...right,
        ];
      }
      return [
        ..._lex(r'\mathopen'),
        open,
        ...left,
        close,
        open,
        ...body,
        close,
        ..._lex(r'\mathclose'),
        open,
        ...right,
        close,
      ];
    }),
  );
  return const [];
}

/// mathtools: `\DeclarePairedDelimiterX{\cmd}[n]{left}{right}{body}` and
/// the `XPP` form with code before and after. The body takes `#1`…`#n`;
/// `\delimsize` in it is the size the delimiters got (`\middle` when
/// starred, `\big`… with a size, nothing otherwise).
List<Token> _declarePairedDelimiterX(
  MacroExpander e,
  Token call, {
  required bool prePost,
}) {
  final name = e.readMacroName();
  final count = e.readOptionalArgument();
  final n = int.tryParse(count?.tokens.map((t) => t.text).join().trim() ?? '');
  final pre = prePost ? e.readArgument().tokens : const <Token>[];
  final left = e.readArgument().tokens;
  final right = e.readArgument().tokens;
  final post = prePost ? e.readArgument().tokens : const <Token>[];
  final body = e.readArgument().tokens;
  if (name == null) return const [];
  e.macros.set(
    name.text,
    FunctionMacro((e, use) {
      e.skipRawSpaces();
      final star = _isChar(e.peekRaw(), '*');
      if (star) e.popRaw();
      final size = star ? null : e.readOptionalArgument();
      final sizeText = size?.tokens.map((t) => t.text).join().trim() ?? '';
      final args = [
        for (var i = 0; i < (n ?? 0).clamp(0, 9); i++) e.readArgument().tokens,
      ];
      final delimsize = star
          ? _lex(r'\middle')
          : sizeText.isEmpty
          ? const <Token>[]
          : _lex(sizeText);
      // The body with #k and \delimsize replaced.
      final filled = <Token>[];
      for (var i = 0; i < body.length; i++) {
        final t = body[i];
        if (_isChar(t, '#') && i + 1 < body.length) {
          final k = int.tryParse(body[i + 1].text);
          if (k != null && k >= 1 && k <= args.length) {
            filled.addAll(args[k - 1]);
            i++;
            continue;
          }
        }
        if (t.isControl && t.text == r'\delimsize') {
          filled.addAll(delimsize);
          continue;
        }
        filled.add(t);
      }
      final open = Token(TokenKind.character, '{', use.span);
      final close = Token(TokenKind.character, '}', use.span);
      final List<Token> core;
      if (star) {
        core = [
          ..._lex(r'\left'),
          ...left,
          ...filled,
          ..._lex(r'\right'),
          ...right,
        ];
      } else if (sizeText.isNotEmpty) {
        core = [
          ..._lex('${sizeText}l'),
          ...left,
          open,
          ...filled,
          close,
          ..._lex('${sizeText}r'),
          ...right,
        ];
      } else {
        core = [
          ..._lex(r'\mathopen'),
          open,
          ...left,
          close,
          open,
          ...filled,
          close,
          ..._lex(r'\mathclose'),
          open,
          ...right,
          close,
        ];
      }
      return [...pre, ...core, ...post];
    }),
  );
  return const [];
}

List<Token> _expandafter(MacroExpander e, Token call) {
  final first = e.popRaw();
  e.expandOnce();
  if (!first.isEof) e.push(first);
  return const [];
}

List<Token> _noexpand(MacroExpander e, Token call) {
  final next = e.popRaw();
  if (next.isEof) return const [];
  return [e.isExpandable(next) ? next.asNoexpand() : next];
}

List<Token> _ifstar(MacroExpander e, Token call) {
  final yes = e.readArgument().tokens;
  final no = e.readArgument().tokens;
  e.skipRawSpaces();
  if (_isChar(e.peekRaw(), '*')) {
    e.popRaw();
    return yes;
  }
  return no;
}

List<Token> _ifnextchar(MacroExpander e, Token call) {
  final char = e.readArgument().tokens;
  final yes = e.readArgument().tokens;
  final no = e.readArgument().tokens;
  e.skipRawSpaces();
  final next = e.peekRaw();
  final match =
      char.length == 1 &&
      next.kind == char.first.kind &&
      next.text == char.first.text;
  return match ? yes : no;
}

/// `\char` followed by a number: decimal, `'` octal, `"` hex, or `` ` ``
/// followed by a character.
List<Token> _char(MacroExpander e, Token call) {
  e.skipRawSpaces();
  var t = e.popRaw();
  var radix = 10;
  if (_isChar(t, "'")) {
    radix = 8;
    t = e.popRaw();
  } else if (_isChar(t, '"')) {
    radix = 16;
    t = e.popRaw();
  } else if (_isChar(t, '`')) {
    final c = e.popRaw();
    final code = c.text.startsWith(r'\') && c.text.length == 2
        ? c.text.codeUnitAt(1)
        : c.text.runes.first;
    return [
      Token(
        TokenKind.character,
        String.fromCharCode(code),
        call.span,
        noexpand: true,
      ),
    ];
  }
  final digits = StringBuffer();
  if (t.kind == TokenKind.character &&
      int.tryParse(t.text, radix: radix) != null) {
    digits.write(t.text);
    while (true) {
      final next = e.peekRaw();
      if (next.kind == TokenKind.character &&
          int.tryParse(next.text, radix: radix) != null) {
        digits.write(e.popRaw().text);
      } else {
        // One optional space ends the number, as in TeX.
        if (next.kind == TokenKind.space) e.popRaw();
        break;
      }
    }
  } else if (!t.isEof) {
    e.push(t);
  }
  final code = int.tryParse(digits.toString(), radix: radix);
  if (code == null && e.peekRaw().isEof) return const [];
  if (code == null || code > 0x10FFFF) {
    e.report(
      Diagnostic(
        code: 'invalidChar',
        message: r'\char needs a character code',
        span: call.span,
      ),
    );
    return const [];
  }
  // Marked noexpand: a character made by \char is never special (`&`,
  // `{`, `^`…), it is just typeset.
  return [
    Token(
      TokenKind.character,
      String.fromCharCode(code),
      call.span,
      noexpand: true,
    ),
  ];
}

/// amsmath's `\dots`: centred dots before binary operators and relations,
/// low dots otherwise.
List<Token> _dots(MacroExpander e, Token call) {
  if (e.mode == Mode.text) return _lex(r'\textellipsis');
  e.skipRawSpaces();
  final next = e.peekRaw();
  var centered = false;
  if (next.isControl) {
    final info = mathSymbols[next.text];
    centered =
        info != null &&
        (info.atom == AtomType.bin ||
            info.atom == AtomType.rel ||
            info.atom == AtomType.op);
    if (const {r'\int', r'\iint', r'\iiint', r'\oint'}.contains(next.text)) {
      centered = true;
    }
  } else if (next.kind == TokenKind.character) {
    final atom = atomForCharacter(next.text);
    centered = atom == AtomType.bin || atom == AtomType.rel;
  }
  return _lex(centered ? r'\cdots' : r'\ldots');
}

/// braket.sty's `\set`-style commands: [open] and [close] around the
/// argument, whose top-level `|` (the first, or [all] of them) becomes
/// [bar]. Argument tokens keep their spans; a cut-off argument ends the
/// output, as for other macros.
FunctionMacro _braketSet(
  String open,
  String bar,
  String close, {
  required bool all,
}) => FunctionMacro((e, call) {
  final a = e.readArgument();
  final span = SourceSpan(
    call.span.start,
    a.end > call.span.end ? a.end : call.span.end,
  );
  List<Token> lex(String s, SourceSpan at) => [
    for (final t in _lex(s)) t.withSpan(at),
  ];
  final out = [...lex(open, span)];
  var depth = 0;
  var replaced = false;
  for (final t in a.tokens) {
    if (_isChar(t, '{')) depth++;
    if (_isChar(t, '}')) depth--;
    if (depth == 0 && _isChar(t, '|') && (all || !replaced)) {
      out.addAll(lex(bar, t.span));
      replaced = true;
    } else {
      out.add(t);
    }
  }
  if (!a.incomplete) out.addAll(lex(close, span));
  return out;
});

List<Token> _lexAt(String s, SourceSpan at) => [
  for (final t in _lex(s)) t.withSpan(at),
];

/// xspace: a space after a command in text, unless punctuation, a brace
/// or a space follows.
List<Token> _xspace(MacroExpander e, Token call) {
  if (e.mode != Mode.text) return const [];
  final next = e.peekRaw();
  if (next.isEof || next.kind == TokenKind.space) return const [];
  if (next.kind == TokenKind.character &&
      const {
        ',', '.', "'", '/', '?', ';', ':', '!', '~', '-', ')', '{', '}', //
        r'$', '"',
      }.contains(next.text)) {
    return const [];
  }
  if (next.isControl &&
      const {
        r'\ ',
        r'\/',
        r'\\',
        r'\space',
        r'\footnote',
      }.contains(next.text)) {
    return const [];
  }
  return [Token(TokenKind.space, ' ', call.span)];
}

/// `\fontsize{size}{skip}`: the size switch nearest that size (at 10 pt).
List<Token> _fontsize(MacroExpander e, Token call) {
  final size = e.readArgument();
  e.readArgument();
  if (e.hitEndOfInput) return const [];
  // A bare number is in points.
  final pt =
      double.tryParse(size.tokens.map((t) => t.text).join().trim()) ??
      scanTokens(e, size.tokens, call.span, (s) => s.scanGlue()?.base.points) ??
      10.0;
  const sizes = [
    (r'\tiny', 5.0), (r'\scriptsize', 7.0), (r'\footnotesize', 8.0), //
    (r'\small', 9.0), (r'\normalsize', 10.0), (r'\large', 12.0),
    (r'\Large', 14.4), (r'\LARGE', 17.28), (r'\huge', 20.74),
    (r'\Huge', 24.88),
  ];
  var best = sizes[4];
  for (final s in sizes) {
    if ((s.$2 - pt).abs() < (best.$2 - pt).abs()) best = s;
  }
  return _lexAt(best.$1, call.span);
}

/// `\fontfamily`, `\fontseries`, `\fontshape` ([which] 0, 1, 2): the
/// matching switch for the NFSS values that have one.
List<Token> _fontAttribute(MacroExpander e, Token call, int which) {
  final v = e.readArgument().tokens.map((t) => t.text).join().trim();
  if (e.hitEndOfInput) return const [];
  final String? command = switch (which) {
    0 => switch (v) {
      'cmr' || 'lmr' || 'ptm' || 'txr' || 'pxr' => r'\rmfamily',
      'cmss' || 'lmss' || 'phv' => r'\sffamily',
      'cmtt' || 'lmtt' || 'pcr' => r'\ttfamily',
      _ => null,
    },
    1 => switch (v) {
      'b' || 'bx' || 'sb' || 'eb' || 'ub' => r'\bfseries',
      'm' || 'n' => r'\mdseries',
      _ => null,
    },
    _ => switch (v) {
      'it' => r'\itshape',
      'sl' => r'\slshape',
      'sc' => r'\scshape',
      'n' || 'up' => r'\upshape',
      _ => null,
    },
  };
  return command == null ? const [] : _lexAt(command, call.span);
}

/// `\makebox[width][pos]{text}`: the text in a box that wide, at its left,
/// right or centre (`s` spreads, here centred); `\framebox` framed.
List<Token> _makebox(MacroExpander e, Token call, {required bool frame}) {
  final width = e.readOptionalArgument();
  final pos = width == null ? null : e.readOptionalArgument();
  final body = e.readArgument();
  final at = call.span;
  Token open() => Token(TokenKind.character, '{', at);
  Token close() => Token(TokenKind.character, '}', at);
  List<Token> group(List<Token> t) => [open(), ...t, close()];
  final box = frame ? r'\fbox' : r'\mbox';
  // Cut off by the end of input: the options are not complete yet; the
  // text shows as it comes.
  if ((width?.incomplete ?? false) || (pos?.incomplete ?? false)) {
    return const [];
  }
  if (body.incomplete) return [..._lexAt(box, at), open(), ...body.tokens];
  // A width given by the box's own size (\width) is its natural width.
  final natural =
      width == null ||
      width.tokens.isEmpty ||
      width.tokens.any(
        (t) =>
            t.isControl &&
            const {
              r'\width', r'\height', r'\depth', r'\totalheight', //
            }.contains(t.text),
      );
  if (natural) return [..._lexAt(box, at), ...group(body.tokens)];
  final w = width.tokens;
  final p = pos?.tokens.map((t) => t.text).join().trim() ?? 'c';
  final half = [..._lexAt(r'0.5\dimexpr', at), ...w, ..._lexAt(r'\relax', at)];
  final List<Token> inner = switch (p) {
    'l' => [
      ..._lexAt(r'\rlap', at),
      ...group(body.tokens),
      ..._lexAt(r'\hspace', at),
      ...group(w),
    ],
    'r' => [
      ..._lexAt(r'\hspace', at),
      ...group(w),
      ..._lexAt(r'\llap', at),
      ...group(body.tokens),
    ],
    _ => [
      ..._lexAt(r'\hspace', at),
      ...group(half),
      ..._lexAt(r'\clap', at),
      ...group(body.tokens),
      ..._lexAt(r'\hspace', at),
      ...group(half),
    ],
  };
  return [..._lexAt(box, at), ...group(inner)];
}

/// array's `\newcolumntype{X}[n]{spec}`: kept for column specifications.
List<Token> _newcolumntype(MacroExpander e, Token call) {
  final name = e.readArgument().tokens.map((t) => t.text).join().trim();
  final count = e.readOptionalArgument();
  final spec = e.readArgument();
  if (name.isEmpty || spec.incomplete) return const [];
  final n = int.tryParse(count?.tokens.map((t) => t.text).join().trim() ?? '');
  e.macros.setState(
    'coltype:$name',
    TokenMacro(spec.tokens, numArgs: (n ?? 0).clamp(0, 9)),
  );
  return const [];
}
