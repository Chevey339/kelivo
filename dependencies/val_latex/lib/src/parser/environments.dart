part of 'parser.dart';

/// How an environment is laid out and numbered.
final class _EnvSpec {
  const _EnvSpec(
    this.kind, {
    this.columns,
    this.leftDelim,
    this.rightDelim,
    this.style,
    this.numbered = false,
    this.lastRowNumbered = false,
    this.argument = _EnvArgument.none,
    this.alignOption = false,
    this.textCells = false,
    this.widthArgument = false,
    this.positionOption = false,
    this.dropEmptyRows = false,
    this.storedAs,
    this.textColumns = const {},
    this.list,
    this.verticalPosition = false,
  });

  final ArrayKind kind;

  /// Fixed column specification; null uses the kind's default.
  final List<ColumnSpec>? columns;
  final String? leftDelim;
  final String? rightDelim;
  final MathStyle? style;

  /// Every row gets an equation number unless `\notag`/`\tag`.
  final bool numbered;

  /// Only the last row is numbered (`multline`).
  final bool lastRowNumbered;

  final _EnvArgument argument;

  /// Starred matrices take `[l|c|r]`.
  final bool alignOption;

  /// Cells are text, with `$…$` for math (`tabular`).
  final bool textCells;

  /// A width comes before the column specification (`tabularx`,
  /// `tabular*`).
  final bool widthArgument;

  /// An optional position (`[t]`, `[h!]`) comes first and is ignored.
  final bool positionOption;

  /// Rows left empty are dropped (`table`, where `\caption` starts rows).
  final bool dropEmptyRows;

  /// The environment name kept in the tree, when another reads the same
  /// (`tabularx` → `tabular` with its X columns resolved).
  final String? storedAs;

  /// Columns whose cells are text (`cases*`: the condition column).
  final Set<int> textColumns;

  /// A list (`itemize`, `enumerate`, `description`): `\item` starts a
  /// row of a label and its text.
  final _ListKind? list;

  /// An optional `[t]`, `[b]` or `[c]` comes first: where the baseline
  /// is (`aligned`, `array`, `tabular`).
  final bool verticalPosition;
}

enum _EnvArgument { none, columnSpec, count }

enum _ListKind { bullet, number, description }

const _l = AlignColumn('l');
const _c = AlignColumn('c');

final Map<String, _EnvSpec> _environments = {
  'array': const _EnvSpec(
    ArrayKind.array,
    argument: _EnvArgument.columnSpec,
    verticalPosition: true,
  ),
  'darray': const _EnvSpec(
    ArrayKind.array,
    argument: _EnvArgument.columnSpec,
    style: MathStyle.display,
    verticalPosition: true,
  ),
  'subarray': const _EnvSpec(
    ArrayKind.array,
    argument: _EnvArgument.columnSpec,
    style: MathStyle.script,
  ),
  for (final (name, left, right) in const [
    ('matrix', null, null),
    ('pmatrix', '(', ')'),
    ('bmatrix', '[', ']'),
    ('Bmatrix', '{', '}'),
    ('vmatrix', '∣', '∣'),
    ('Vmatrix', '∥', '∥'),
  ]) ...{
    name: _EnvSpec(ArrayKind.matrix, leftDelim: left, rightDelim: right),
    '$name*': _EnvSpec(
      ArrayKind.matrix,
      leftDelim: left,
      rightDelim: right,
      alignOption: true,
    ),
  },
  'smallmatrix': const _EnvSpec(ArrayKind.matrix, style: MathStyle.script),
  'cases': const _EnvSpec(ArrayKind.cases, columns: [_l, _l], leftDelim: '{'),
  'dcases': const _EnvSpec(
    ArrayKind.cases,
    columns: [_l, _l],
    leftDelim: '{',
    style: MathStyle.display,
  ),
  'rcases': const _EnvSpec(ArrayKind.cases, columns: [_l, _l], rightDelim: '}'),
  'drcases': const _EnvSpec(
    ArrayKind.cases,
    columns: [_l, _l],
    rightDelim: '}',
    style: MathStyle.display,
  ),
  'aligned': const _EnvSpec(ArrayKind.aligned, verticalPosition: true),
  'alignedat': const _EnvSpec(
    ArrayKind.aligned,
    argument: _EnvArgument.count,
    verticalPosition: true,
  ),
  'align': const _EnvSpec(ArrayKind.aligned, numbered: true),
  'align*': const _EnvSpec(ArrayKind.aligned),
  'alignat': const _EnvSpec(
    ArrayKind.aligned,
    numbered: true,
    argument: _EnvArgument.count,
  ),
  'alignat*': const _EnvSpec(ArrayKind.aligned, argument: _EnvArgument.count),
  'flalign': const _EnvSpec(ArrayKind.aligned, numbered: true),
  'flalign*': const _EnvSpec(ArrayKind.aligned),
  'split': const _EnvSpec(ArrayKind.aligned),
  'eqnarray': const _EnvSpec(
    ArrayKind.aligned,
    columns: [AlignColumn('r'), _c, _l],
    numbered: true,
  ),
  'eqnarray*': const _EnvSpec(
    ArrayKind.aligned,
    columns: [AlignColumn('r'), _c, _l],
  ),
  'gathered': const _EnvSpec(
    ArrayKind.gathered,
    columns: [_c],
    verticalPosition: true,
  ),
  'gather': const _EnvSpec(ArrayKind.gathered, columns: [_c], numbered: true),
  'gather*': const _EnvSpec(ArrayKind.gathered, columns: [_c]),
  'equation': const _EnvSpec(ArrayKind.equation, columns: [_c], numbered: true),
  'equation*': const _EnvSpec(ArrayKind.equation, columns: [_c]),
  'multline': const _EnvSpec(ArrayKind.multline, lastRowNumbered: true),
  'multline*': const _EnvSpec(ArrayKind.multline),
  'CD': const _EnvSpec(ArrayKind.cd),
  // Text tables. Their cells are text (math in `$…$`), as in LaTeX.
  'tabular': const _EnvSpec(
    ArrayKind.array,
    argument: _EnvArgument.columnSpec,
    textCells: true,
    positionOption: true,
    verticalPosition: true,
  ),
  'tabular*': const _EnvSpec(
    ArrayKind.array,
    argument: _EnvArgument.columnSpec,
    textCells: true,
    positionOption: true,
    verticalPosition: true,
    widthArgument: true,
    storedAs: 'tabular',
  ),
  'tabularx': const _EnvSpec(
    ArrayKind.array,
    argument: _EnvArgument.columnSpec,
    textCells: true,
    positionOption: true,
    verticalPosition: true,
    widthArgument: true,
    storedAs: 'tabular',
  ),
  'longtable': const _EnvSpec(
    ArrayKind.array,
    argument: _EnvArgument.columnSpec,
    textCells: true,
    positionOption: true,
    verticalPosition: true,
    storedAs: 'tabular',
  ),
  // mathtools: the condition column is text.
  for (final (name, left, right, style) in const [
    ('cases*', '{', null, null),
    ('dcases*', '{', null, MathStyle.display),
    ('rcases*', null, '}', null),
    ('drcases*', null, '}', MathStyle.display),
  ])
    name: _EnvSpec(
      ArrayKind.cases,
      columns: const [_l, _l],
      leftDelim: left,
      rightDelim: right,
      style: style,
      textColumns: const {1},
    ),
  // amsmath's obsolete alignat forms.
  'xalignat': const _EnvSpec(
    ArrayKind.aligned,
    numbered: true,
    argument: _EnvArgument.count,
  ),
  'xalignat*': const _EnvSpec(ArrayKind.aligned, argument: _EnvArgument.count),
  'xxalignat': const _EnvSpec(ArrayKind.aligned, argument: _EnvArgument.count),
  // mathtools.
  'multlined': const _EnvSpec(ArrayKind.multline, positionOption: true),
  'smallmatrix*': const _EnvSpec(
    ArrayKind.matrix,
    style: MathStyle.script,
    alignOption: true,
  ),
  // mathtools' fenced small matrices (\MT_fenced_sm_generator:nnn), the
  // starred ones with an alignment option; and its flush-left and
  // flush-right gathered (\newgathered{lgathered}{}{\hfil}{}).
  for (final (name, left, right) in const [
    ('psmallmatrix', '(', ')'),
    ('bsmallmatrix', '[', ']'),
    ('Bsmallmatrix', '{', '}'),
    ('vsmallmatrix', '∣', '∣'),
    ('Vsmallmatrix', '∥', '∥'),
  ]) ...{
    name: _EnvSpec(
      ArrayKind.matrix,
      leftDelim: left,
      rightDelim: right,
      style: MathStyle.script,
    ),
    '$name*': _EnvSpec(
      ArrayKind.matrix,
      leftDelim: left,
      rightDelim: right,
      style: MathStyle.script,
      alignOption: true,
    ),
  },
  'lgathered': const _EnvSpec(
    ArrayKind.gathered,
    columns: [_l],
    positionOption: true,
  ),
  'rgathered': const _EnvSpec(
    ArrayKind.gathered,
    columns: [AlignColumn('r')],
    positionOption: true,
  ),
  'crampedsubarray': const _EnvSpec(
    ArrayKind.array,
    argument: _EnvArgument.columnSpec,
    style: MathStyle.script,
  ),
  // Its argument only spreads the lines: kept as gathered.
  'spreadlines': const _EnvSpec(
    ArrayKind.gathered,
    columns: [_c],
    widthArgument: true,
    dropEmptyRows: true,
    storedAs: 'gathered',
  ),
  // nccmath.
  'mmatrix': const _EnvSpec(ArrayKind.matrix),
  for (final name in const ['medsize', 'fleqn', 'ceqn'])
    name: const _EnvSpec(
      ArrayKind.gathered,
      columns: [_c],
      positionOption: true,
      dropEmptyRows: true,
    ),
  // cases (the package): numbered cases after a left-hand side.
  for (final name in const ['numcases', 'subnumcases'])
    name: const _EnvSpec(
      ArrayKind.cases,
      columns: [_l, _l],
      leftDelim: '{',
      numbered: true,
      textColumns: {1},
    ),
  // empheq: its inner environment, with a box or delimiters around.
  'empheq': const _EnvSpec(ArrayKind.gathered),
  // amsthm's proof: "Proof." in italic, the text, a box at the end.
  'proof': const _EnvSpec(ArrayKind.gathered, columns: [_l]),
  // amsmath: equations numbered as one (the letters are not shown).
  'subequations': const _EnvSpec(
    ArrayKind.gathered,
    columns: [_c],
    dropEmptyRows: true,
  ),
  // Lists, which text with math (and LLM answers) mixes with formulas.
  'itemize': const _EnvSpec(
    ArrayKind.array,
    columns: [AlignColumn('r'), _l],
    list: _ListKind.bullet,
  ),
  'enumerate': const _EnvSpec(
    ArrayKind.array,
    columns: [AlignColumn('r'), _l],
    list: _ListKind.number,
  ),
  'description': const _EnvSpec(
    ArrayKind.array,
    columns: [_l, _l],
    list: _ListKind.description,
  ),
  // LaTeX's display math and text environments.
  'displaymath': const _EnvSpec(ArrayKind.equation, columns: [_c]),
  'math': const _EnvSpec(ArrayKind.equation),
  'center': const _EnvSpec(ArrayKind.gathered, columns: [_c], textCells: true),
  'flushleft': const _EnvSpec(
    ArrayKind.gathered,
    columns: [_l],
    textCells: true,
  ),
  'flushright': const _EnvSpec(
    ArrayKind.gathered,
    columns: [AlignColumn('r')],
    textCells: true,
  ),
  // A paragraph box: one paragraph column of the given width.
  'minipage': const _EnvSpec(ArrayKind.array, textCells: true),
  // A float around a table: its body stacked and centred, `\caption`
  // on a line of its own.
  for (final name in const ['table', 'table*'])
    name: const _EnvSpec(
      ArrayKind.gathered,
      columns: [_c],
      positionOption: true,
      dropEmptyRows: true,
    ),
  // tikz-cd and bussproofs: their own nodes (parser/diagrams.dart).
  'tikzcd': const _EnvSpec(ArrayKind.cd),
  'prooftree': const _EnvSpec(ArrayKind.gathered),
};

MathNode _begin(LatexParser p, Token t) {
  final name = p._rawStringArg().trim();
  final nameCutOff = p._rawCutOff;
  final spec = _environments[name];
  if (spec == null) {
    if (nameCutOff) {
      return IncompleteNode(
        SourceSpan.between(t.span.start, p.source.text.length),
        partial: '\\begin{$name',
      );
    }
    p._error(
      'unknownEnvironment',
      "Unknown environment '$name'",
      SourceSpan.between(t.span.start, p._x.peekRaw().span.start),
    );
    // Parse the body anyway so its content still renders.
    return p._arrayNode(t, name, ArrayKind.gathered);
  }
  if (spec.list != null) return p._listNode(t, name, spec);
  if (name == 'tikzcd') return p._tikzcdNode(t);
  if (name == 'prooftree') return p._proofTreeNode(t);
  if (name == 'proof') return p._proofNode(t);
  if (name == 'math') return p._mathEnvironment(t);
  if (name == 'minipage') return p._minipage(t, spec);
  if (const {'subequations', 'medsize', 'fleqn', 'ceqn'}.contains(name)) {
    // A wrapper around one environment: that environment, marked, so it
    // keeps its equation numbers.
    final a = p._arrayNode(t, name, spec.kind, spec: spec, style: spec.style);
    final cells = [
      for (final r in a.rows)
        for (final c in r.cells) c,
    ];
    final only = cells.length == 1 && cells.single is RowNode
        ? (cells.single as RowNode).nodes.where((n) => n is! SpaceNode)
        : const <MathNode>[];
    if (only.length == 1 && only.single is ArrayNode) {
      final inner = only.single as ArrayNode;
      return ArrayNode(
        a.span,
        inner.environment,
        inner.arrayKind,
        inner.rows,
        columns: inner.columns,
        linesBelow: inner.linesBelow,
        leftDelim: inner.leftDelim,
        rightDelim: inner.rightDelim,
        style: inner.style,
        arrayStretch: inner.arrayStretch,
        incomplete: inner.incomplete || a.incomplete,
        container: name,
      );
    }
    return a;
  }
  if (name == 'empheq') return p._empheqNode(t);
  if (name == 'numcases' || name == 'subnumcases') {
    // The left-hand side is an argument; the cases follow it.
    final lhs = p._mathArgument(t);
    final cases = p._arrayNode(t, name, spec.kind, spec: spec);
    return RowNode(
      SourceSpan(t.span.start, math.max(t.span.end, cases.span.end)),
      [
        // Unbraced, so a trailing relation keeps its spacing.
        if (lhs is RowNode) ...lhs.nodes else lhs,
        cases,
      ],
    );
  }
  return p._arrayNode(t, name, spec.kind, spec: spec, style: spec.style);
}

/// From [begin] to [end], or [begin] alone when [end] comes from a macro's
/// output placed earlier in the source.
SourceSpan _spanFrom(Token begin, int end) =>
    SourceSpan(begin.span.start, math.max(end, begin.span.end));

bool _isList(String environment) => _environments[environment]?.list != null;

/// The label of item [n] (from 1) of a list at nesting [depth] (from 0),
/// as LaTeX numbers and marks them.
String _listLabel(_ListKind kind, int n, int depth) => switch (kind) {
  _ListKind.bullet => const ['•', '–', '∗', '·'][depth % 4],
  _ListKind.number => switch (depth % 4) {
    0 => '$n.',
    1 => '(${_alpha(n)})',
    2 => '${_roman(n)}.',
    _ => '${_alpha(n).toUpperCase()}.',
  },
  _ListKind.description => '',
};

String _alpha(int n) {
  final b = StringBuffer();
  for (var k = n; k > 0; k = (k - 1) ~/ 26) {
    b.write(String.fromCharCode(0x61 + (k - 1) % 26));
  }
  return b.toString().split('').reversed.join();
}

String _roman(int n) {
  const values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
  const digits = [
    'm', 'cm', 'd', 'cd', 'c', 'xc', 'l', 'xl', 'x', 'ix', //
    'v', 'iv', 'i',
  ];
  final b = StringBuffer();
  var k = n;
  for (var i = 0; i < values.length; i++) {
    while (k >= values[i]) {
      b.write(digits[i]);
      k -= values[i];
    }
  }
  return b.toString();
}

extension _Environments on LatexParser {
  /// empheq: `\begin{empheq}[box=\fbox, left=\empheqlbrace]{align}`. The
  /// inner environment is laid out as usual; `box` frames it, `left` and
  /// `right` put delimiters around it.
  MathNode _empheqNode(Token begin) {
    final options = _rawStringArg(optional: true);
    var inner = _rawStringArg().trim();
    // `{alignat=2}`: the inner environment's argument after `=`.
    final eq = inner.indexOf('=');
    if (eq > 0) {
      final at = SourceSpan(begin.span.start, begin.span.start);
      _x.pushAll([
        Token(TokenKind.character, '{', at),
        for (final t in Lexer(inner.substring(eq + 1)).tokenize())
          if (!t.isEof) t.withSpan(at),
        Token(TokenKind.character, '}', at),
      ]);
      inner = inner.substring(0, eq).trim();
    }
    final spec = _environments[inner];
    if (spec == null || spec.list != null || inner == 'empheq') {
      if (!_rawCutOff) {
        _error(
          'unknownEnvironment',
          "Unknown environment '$inner' in empheq",
          begin.span,
        );
      }
      return _arrayNode(begin, 'empheq', ArrayKind.gathered);
    }
    final a = _arrayNode(
      begin,
      'empheq',
      spec.kind,
      spec: spec,
      style: spec.style,
    );
    // The options: key=value pairs, values unbraced.
    final opts = <String, String>{};
    var depth = 0, start = 0;
    for (var k = 0; k <= options.length; k++) {
      final c = k < options.length ? options[k] : ',';
      if (c == '{') depth++;
      if (c == '}') depth--;
      if (c == ',' && depth == 0) {
        final pair = options.substring(start, k);
        final eq = pair.indexOf('=');
        if (eq > 0) {
          var value = pair.substring(eq + 1).trim();
          if (value.startsWith('{') && value.endsWith('}')) {
            value = value.substring(1, value.length - 1);
          }
          opts[pair.substring(0, eq).trim()] = value;
        }
        start = k + 1;
      }
    }

    // left= and right=: \empheql…/\empheqr… delimiters, and material.
    const shapes = {
      'brace': ('{', '}'),
      'brack': ('[', ']'),
      'paren': ('(', ')'),
      'vert': ('∣', '∣'),
      'Vert': ('∥', '∥'),
      'angle': ('⟨', '⟩'),
      'floor': ('⌊', '⌋'),
      'ceil': ('⌈', '⌉'),
    };
    final delim = RegExp(
      r'\\empheq(?:big)?([lr])(brace|brack|paren|vert|Vert|angle|floor|ceil)',
    );
    (String?, String) side(String key) {
      final value = opts[key] ?? '';
      final m = delim.firstMatch(value);
      final shape = m == null ? null : shapes[m[2]];
      final d = shape == null ? null : (m![1] == 'l' ? shape.$1 : shape.$2);
      return (d, value.replaceAll(delim, '').trim());
    }

    final (leftDelim, before) = side('left');
    final (rightDelim, after) = side('right');
    // Material: parsed here, with no source of its own.
    MathNode? material(String tex) {
      if (tex.isEmpty) return null;
      final at = SourceSpan(begin.span.start, begin.span.start);
      _x.pushAll([
        Token(TokenKind.character, '{', at),
        for (final t in Lexer(tex).tokenize())
          if (!t.isEof) t.withSpan(at),
        Token(TokenKind.character, '}', at),
      ]);
      final node = _mathArgument(begin);
      return node is RowNode ? RowNode(node.span, node.nodes) : node;
    }

    // innerbox frames the equations alone, inside the delimiters and
    // the material; box (marginbox, outerbox) frames all of it.
    final innerBox = opts['innerbox'];
    final outerBox = opts['box'] ?? opts['outerbox'] ?? opts['marginbox'];
    final l = leftDelim ?? a.leftDelim, r = rightDelim ?? a.rightDelim;
    ArrayNode array({required bool delimited}) => ArrayNode(
      a.span,
      spec.storedAs ?? inner,
      a.arrayKind,
      a.rows,
      columns: a.columns,
      linesBelow: a.linesBelow,
      leftDelim: delimited ? l : null,
      rightDelim: delimited ? r : null,
      style: a.style,
      arrayStretch: a.arrayStretch,
      incomplete: a.incomplete,
    );

    EncloseNode framed(MathNode body, String boxCommand) {
      final colours = [
        for (final m in RegExp(r'\{([^{}]*)\}').allMatches(boxCommand))
          parseColor(m[1]!.trim()),
      ];
      final frame =
          !boxCommand.contains(r'\colorbox') ||
          boxCommand.contains(r'\fcolorbox');
      final background = boxCommand.contains(r'\fcolorbox')
          ? (colours.length > 1 ? colours[1] : null)
          : boxCommand.contains(r'\colorbox')
          ? colours.firstOrNull
          : null;
      final border = boxCommand.contains(r'\fcolorbox')
          ? colours.firstOrNull
          : null;
      return EncloseNode(
        a.span,
        body,
        {if (frame) boxCommand.contains(r'\ovalbox') ? 'roundedbox' : 'box'},
        background: background,
        borderColor: border,
      );
    }

    MathNode core;
    if (innerBox == null) {
      core = array(delimited: true);
    } else {
      core = framed(array(delimited: false), innerBox);
      if (l != null || r != null) {
        core = LeftRightNode(
          a.span,
          l ?? '.',
          r ?? '.',
          RowNode(a.span, [core]),
        );
      }
    }
    final pre = material(before);
    final post = material(after);
    final all = pre == null && post == null
        ? core
        : RowNode(a.span, [?pre, core, ?post]);
    return outerBox == null ? all : framed(all, outerBox);
  }

  /// amsthm's `proof`: an optional title (`[Proof of 1]`), the text, and
  /// the box. The title and box have empty source spans: they are not
  /// typed (toLatex leaves them out).
  ArrayNode _proofNode(Token begin) {
    final savedMode = _mode;
    _setMode(Mode.text);
    var end = begin.span.end;
    var incomplete = false;
    RowNode? title;
    try {
      _x.skipRawSpaces();
      if (LatexParser._isChar(_peek(), '[')) {
        _pop();
        final (label, close) = _parseRow(const _Stops(bracket: true));
        if (LatexParser._isChar(close, ']')) _pop();
        title = _trimText(label);
      }
      _macros.beginGroup();
      final (body, stop) = _parseRow(const _Stops(item: true));
      _macros.endGroup();
      if (stop.isEof) {
        _incomplete(r'\end{proof}', stop.span);
        incomplete = true;
        end = source.text.length;
      } else if (stop.isControl && stop.text == r'\end') {
        _pop();
        final endName = _rawStringArg().trim();
        end = _x.peekRaw().span.start;
        if (_rawCutOff) {
          incomplete = true;
        } else if (endName != 'proof') {
          _error(
            'mismatchedEnvironment',
            '\\begin{proof} ended by \\end{$endName}',
            stop.span,
          );
        }
      }
      final at = SourceSpan(begin.span.end, begin.span.end);
      final heading = title ?? RowNode(at, [TextNode(at, 'Proof')]);
      final text = _trimText(body);
      final qed = SourceSpan(text.span.end, text.span.end);
      final cell = RowNode(text.span, [
        TextGroupNode(
          text.span,
          RowNode(text.span, [
            FontNode(
              heading.span,
              'textit',
              TextGroupNode(heading.span, heading),
            ),
            TextNode(at, '. '),
            ...text.nodes,
            if (!incomplete) TextNode(qed, '\u2003□'),
          ]),
        ),
      ]);
      return ArrayNode(
        _spanFrom(begin, end),
        'proof',
        ArrayKind.gathered,
        [
          ArrayRow([cell]),
        ],
        columns: const [_l],
        incomplete: incomplete,
      );
    } finally {
      _setMode(savedMode);
    }
  }

  /// A list up to `\end{name}`: one row per `\item`, its label (given
  /// with `\item[…]` or numbered/marked as LaTeX does) and its text.
  ArrayNode _listNode(Token begin, String name, _EnvSpec spec) {
    final kind = spec.list!;
    const stops = _Stops(item: true);
    final rows = <ArrayRow>[];
    var incomplete = false;
    var end = begin.span.end;
    final savedMode = _mode;
    _setMode(Mode.text);
    final depth = _listDepth++;
    try {
      _macros.beginGroup();
      // Text before the first \item is not shown (LaTeX rejects it).
      var (_, stop) = _parseRow(stops);
      _macros.endGroup();
      var n = 0;
      while (stop.isControl && stop.text == r'\item') {
        _pop();
        n++;
        _macros.beginGroup();
        RowNode? custom;
        _x.skipRawSpaces();
        if (LatexParser._isChar(_peek(), '[')) {
          _pop();
          final (label, close) = _parseRow(const _Stops(bracket: true));
          if (LatexParser._isChar(close, ']')) _pop();
          custom = _trimText(label);
        }
        final (body, next) = _parseRow(stops);
        _macros.endGroup();
        stop = next;
        final at = SourceSpan(stop.span.start, stop.span.start);
        final generated = SourceSpan(body.span.start, body.span.start);
        final labelRow =
            custom ??
            RowNode(generated, [
              TextNode(generated, _listLabel(kind, n, depth)),
            ]);
        MathNode text(RowNode row, {String? font}) {
          final group = TextGroupNode(row.span, row);
          return RowNode(row.span, [
            if (font == null) group else FontNode(row.span, font, group),
          ]);
        }

        // A nested list starts on a line of its own, as do words after
        // it: each piece is a row with an empty label.
        final pieces = <RowNode>[];
        var run = <MathNode>[];
        void flush() {
          if (run.isEmpty) return;
          final row = _trimText(
            RowNode(
              SourceSpan(
                run.first.span.start,
                math.max(run.first.span.end, run.last.span.end),
              ),
              run,
            ),
          );
          if (row.nodes.isNotEmpty || pieces.isEmpty) pieces.add(row);
          run = [];
        }

        for (final node in body.nodes) {
          if (node is ArrayNode && _isList(node.environment)) {
            flush();
            if (pieces.length == 1 && pieces.single.nodes.isEmpty) {
              pieces.clear();
            }
            pieces.add(RowNode(node.span, [node]));
          } else {
            run.add(node);
          }
        }
        flush();
        if (pieces.isEmpty) pieces.add(RowNode(generated, const []));
        for (final (i, piece) in pieces.indexed) {
          rows.add(
            ArrayRow([
              if (i == 0)
                text(
                  labelRow,
                  font: kind == _ListKind.description ? 'textbf' : null,
                )
              else
                RowNode(
                  SourceSpan(piece.span.start, piece.span.start),
                  const [],
                ),
              text(piece),
            ]),
          );
        }
        end = at.end;
      }
      if (stop.isEof) {
        _incomplete('\\end{$name}', stop.span);
        incomplete = true;
        end = source.text.length;
      } else if (stop.isControl && stop.text == r'\end') {
        _pop();
        final endName = _rawStringArg().trim();
        end = _x.peekRaw().span.start;
        if (_rawCutOff) {
          incomplete = true;
        } else if (endName != name) {
          _error(
            'mismatchedEnvironment',
            '\\begin{$name} ended by \\end{$endName}',
            stop.span,
          );
        }
      }
    } finally {
      _listDepth--;
      _setMode(savedMode);
    }
    return ArrayNode(
      _spanFrom(begin, end),
      name,
      ArrayKind.array,
      rows,
      columns: spec.columns!,
      incomplete: incomplete,
    );
  }

  /// Parses rows and cells up to `\end{name}` (or `}` when [untilBrace]).
  ArrayNode _arrayNode(
    Token begin,
    String name,
    ArrayKind kind, {
    _EnvSpec? spec,
    MathStyle? style,
    bool untilBrace = false,
    bool untilEnd = false,
    List<ColumnSpec>? columnsGiven,
    String? position,
  }) {
    var columns = columnsGiven ?? spec?.columns ?? const <ColumnSpec>[];
    if (spec?.verticalPosition ?? false) position = _positionOption();
    if (spec?.positionOption ?? false) _rawStringArg(optional: true);
    // mathtools' multlined[pos][width]: the lines spread over that width.
    if (name == 'multlined') {
      final width = _dimensionOf(_rawStringArg(optional: true).trim(), begin);
      if (width != null) columns = [AlignColumn('c', width: width)];
    }
    Dimension? tableWidth;
    if (spec?.widthArgument ?? false) {
      final text = _rawStringArg();
      tableWidth = _dimensionOf(text.trim(), begin);
      if (tableWidth == null && !_rawCutOff) {
        _error('invalidArgument', "Invalid table width '$text'", begin.span);
      }
    }
    switch (spec?.argument) {
      case _EnvArgument.columnSpec:
        columns = _columnSpec(begin);
        columns = _resolveFlexibleColumns(columns, tableWidth);
      case _EnvArgument.count:
        final n = _rawStringArg().trim();
        if (int.tryParse(n) == null && !_rawCutOff) {
          _error(
            'invalidArgument',
            'Expected a column count, got "$n"',
            begin.span,
          );
        }
      case _EnvArgument.none || null:
        break;
    }
    if (spec?.alignOption ?? false) {
      final align = _rawStringArg(optional: true).trim();
      if (align.isNotEmpty) {
        if (align == 'l' || align == 'c' || align == 'r') {
          columns = [AlignColumn(align)];
        } else {
          _error(
            'invalidAlign',
            'Matrix alignment must be l, c or r',
            begin.span,
          );
        }
      }
    }

    final outer = _takeNumbering();
    final rows = <ArrayRow>[];
    var linesBelow = const <HLine>[];
    var incomplete = false;
    var end = begin.span.end;
    final cellStops = _Stops(
      cells: true,
      closeBrace: untilBrace,
      stopChar: kind == ArrayKind.cd ? '@' : null,
    );

    // Paragraph columns (p, m, b) hold text-mode cells, as in LaTeX; in a
    // text table every cell is text.
    final textTable = spec?.textCells ?? false;
    final textColumns = spec?.textColumns ?? const <int>{};
    final alignColumns = columns.whereType<AlignColumn>().toList();
    final fills = <CellColorNode>[];
    final outerMode = _mode;
    final firstMode = _columnMode(
      alignColumns.firstOrNull,
      textTable || textColumns.contains(0),
      outerMode,
    );
    while (true) {
      // Looking for a leading rule may expand the first cell's first macro.
      _setMode(firstMode);
      final linesAbove = _hlines();
      _setMode(outerMode);
      // amsmath's \intertext: a line of text between rows, across them.
      if (kind == ArrayKind.aligned) {
        _skipSpaces();
        final t = _peek();
        if (t.isControl &&
            (t.text == r'\intertext' || t.text == r'\shortintertext')) {
          _pop();
          final text = _textBody(this, t, command: t.text);
          rows.add(
            ArrayRow([
              RowNode(text.span, [text]),
            ], linesAbove: linesAbove),
          );
          end = text.span.end;
          continue;
        }
      }
      final cells = <MathNode>[];
      var columnIndex = 0;
      Token stop;
      while (true) {
        final column = columnIndex < alignColumns.length
            ? alignColumns[columnIndex]
            : null;
        final (cell, cellStop) = _readAlignmentCell(
          cellStops,
          column,
          fills,
          textMode: textTable || textColumns.contains(columnIndex),
          trim: textTable || textColumns.isNotEmpty,
        );
        stop = cellStop;
        // Every cell counts towards maxNodes, so `&&&…` cannot build an
        // unbounded table of empty cells.
        _countAtom(stop);
        if (kind == ArrayKind.cd && LatexParser._isChar(stop, '@')) {
          cells.add(cell);
          _pop();
          cells.add(_cdArrow(stop));
          columnIndex = math.min(columnIndex + 2, alignColumns.length);
          continue;
        }
        cells.add(cell);
        if (LatexParser._isChar(stop, '&')) {
          final span = switch (cell.nodes) {
            [MultiColumnNode(:final count)] => count,
            _ => 1,
          };
          columnIndex += math.min(span, alignColumns.length - columnIndex);
          _pop();
          continue;
        }
        break;
      }

      final (tag, label, noNumber) = _takeNumbering();
      Dimension? gap;
      var last = false;
      if (stop.isEof && untilEnd) {
        // The implicit alignment of a whole formula ends with it.
        end = source.text.length;
        last = true;
      } else if (stop.isEof) {
        _incomplete(untilBrace ? '}' : '\\end{$name}', stop.span);
        incomplete = true;
        end = source.text.length;
        last = true;
      } else if (stop.isControl && stop.text == r'\end') {
        _pop();
        final endName = _rawStringArg().trim();
        end = _x.peekRaw().span.start;
        if (_rawCutOff) {
          incomplete = true;
        } else if (endName != name) {
          _error(
            'mismatchedEnvironment',
            '\\begin{$name} ended by \\end{$endName}',
            stop.span,
          );
        }
        last = true;
      } else if (LatexParser._isChar(stop, '}')) {
        end = _pop().span.end;
        last = true;
      } else {
        // \\, \cr, \tabularnewline
        _pop();
        if (stop.text == r'\\') gap = _optionalGap();
        end = stop.span.end;
      }

      var numberedRow = (spec?.numbered ?? false) && !noNumber && tag == null;
      var rowTag = tag;
      if (numberedRow && _countsEquations) {
        // The equation counter set by hand (\setcounter{equation}…): the
        // row takes its next value, as \theequation writes it.
        rowTag = _nextEquationTag(stop.span.start);
        numberedRow = false;
      }
      rows.add(
        ArrayRow(
          cells,
          gap: gap,
          linesAbove: linesAbove,
          tag: rowTag,
          label: label,
          numbered: numberedRow,
        ),
      );
      if (last) break;
    }

    // A trailing \\ leaves an empty last row: drop it, keeping its rules.
    if (rows.length > 1) {
      final lastRow = rows.last;
      final lastCells = lastRow.cells;
      final empty =
          lastCells.length == 1 &&
          _isEmptyCell(lastCells.first) &&
          lastRow.tag == null;
      if (empty) {
        rows.removeLast();
        linesBelow = lastRow.linesAbove;
      }
    }
    if (spec?.dropEmptyRows ?? false) {
      rows.removeWhere(
        (r) =>
            r.tag == null &&
            r.linesAbove.isEmpty &&
            r.cells.every(
              (c) =>
                  c is RowNode &&
                  c.nodes.every(
                    (n) => n is SpaceNode || (n is RowNode && n.nodes.isEmpty),
                  ),
            ),
      );
    }
    if ((spec?.lastRowNumbered ?? false) && rows.isNotEmpty) {
      final r = rows.removeLast();
      rows.add(
        ArrayRow(
          r.cells,
          gap: r.gap,
          linesAbove: r.linesAbove,
          tag: r.tag,
          label: r.label,
          numbered: r.tag == null,
        ),
      );
    }

    _limitSpans(rows, alignColumns.length);

    _tag = outer.$1;
    _label = outer.$2;
    _noNumber = outer.$3;

    return ArrayNode(
      SourceSpan(
        begin.span.start,
        end < begin.span.start ? begin.span.end : end,
      ),
      spec?.storedAs ?? name,
      kind,
      rows,
      columns: columns,
      linesBelow: linesBelow,
      leftDelim: spec?.leftDelim,
      rightDelim: spec?.rightDelim,
      style: style,
      arrayStretch: _arrayStretch(begin),
      incomplete: incomplete,
      position: position,
      columnSep: _lengthSet(
        (spec?.textCells ?? false) ? r'\tabcolsep' : r'\arraycolsep',
      ),
      jot: _lengthSet(r'\jot'),
    );
  }

  /// The value of length register [name] when it was set, else null.
  Dimension? _lengthSet(String name) {
    if (!_macros.hasState) return null;
    final r = registerOf(_macros, name);
    if (r == null || !registerChanged(_macros, r)) return null;
    final v = registerValue(_macros, r);
    final len = v is TexGlue ? v.base : v as TexLength;
    return _clampSize(len.toDimension());
  }

  /// Whether rows are numbered from the equation counter (set by hand).
  bool get _countsEquations =>
      _macros.hasState && _macros.state('eqUser') == true ||
      _macros.hasUserDefinition(r'\theequation');

  /// Steps the equation counter and returns its new value as a tag.
  TagNode _nextEquationTag(int at) {
    final span = SourceSpan.empty(at);
    final r = registerOf(_macros, r'\c@equation')!;
    final n = registerValue(_macros, r) as int;
    setRegister(_macros, r, n + 1, global: true);
    var text = '${n + 1}';
    try {
      final tokens = _x.expandTokens([
        Token(TokenKind.controlWord, r'\theequation', span),
      ]);
      text = _tokenText(tokens).trim();
    } on LimitExceeded catch (e) {
      _abort(e);
    }
    return TagNode(span, RowNode(span, [TextNode(span, text)]));
  }

  /// An optional `[t]`, `[b]` or `[c]` (spaces allowed): the position,
  /// null for `c` or none. Anything else in brackets stays (it is the
  /// content).
  String? _positionOption() {
    _x.skipRawSpaces();
    if (!LatexParser._isChar(_x.peekRaw(), '[')) return null;
    final taken = <Token>[_x.popRaw()];
    String? letter;
    var ok = false;
    while (true) {
      final t = _x.peekRaw();
      if (t.isEof) {
        // `[t` still being typed: the option, cut off.
        _sawIncomplete = true;
        return null;
      }
      taken.add(_x.popRaw());
      if (t.kind == TokenKind.space) continue;
      if (LatexParser._isChar(t, ']')) {
        ok = letter != null;
        break;
      }
      if (letter == null && const {'t', 'b', 'c'}.contains(t.text)) {
        letter = t.text;
        continue;
      }
      break;
    }
    if (!ok) {
      _x.pushAll(taken);
      return null;
    }
    return letter == 'c' ? null : letter;
  }

  /// LaTeX's `math` environment: inline math, as `\(…\)`.
  MathNode _mathEnvironment(Token begin) {
    _macros.beginGroup();
    final (row, stop) = _parseRow(const _Stops(item: true));
    _macros.endGroup();
    var end = source.text.length;
    if (stop.isEof) {
      _incomplete(r'\end{math}', stop.span);
    } else if (stop.isControl && stop.text == r'\end') {
      _pop();
      final endName = _rawStringArg().trim();
      end = _x.peekRaw().span.start;
      if (!_rawCutOff && endName != 'math') {
        _error(
          'mismatchedEnvironment',
          '\\begin{math} ended by \\end{$endName}',
          stop.span,
        );
      }
    } else {
      // \item: not in math.
      _pop();
      _error('misplacedItem', r'\item outside a list', stop.span);
    }
    return RowNode(_spanFrom(begin, end), row.nodes);
  }

  /// `\begin{minipage}[pos][height][inner]{width}`: a paragraph of that
  /// width (its lines broken), placed by its top, centre or bottom.
  MathNode _minipage(Token begin, _EnvSpec spec) {
    final position = _positionOption();
    _rawStringArg(optional: true); // height
    _rawStringArg(optional: true); // inner position
    final width = _sizeArg(begin) ?? const Dimension(10, LengthUnit.em);
    final none = SpacerColumn(
      RowNode(SourceSpan.empty(begin.span.end), const []),
    );
    return _arrayNode(
      begin,
      'minipage',
      ArrayKind.array,
      spec: spec,
      columnsGiven: [
        none,
        AlignColumn('p', width: width),
        none,
      ],
      position: position,
    );
  }

  /// Limits each `\multicolumn` and `\hdotsfor` in [rows] to the columns
  /// left of the array: those of its specification ([specColumns]) or,
  /// without one, amsmath's `MaxMatrixCols` (10); or of its widest row,
  /// if more. LaTeX stops with "Extra alignment tab" past the template;
  /// an unbounded span would lay out that many empty columns.
  void _limitSpans(List<ArrayRow> rows, int specColumns) {
    var columns = specColumns > 0 ? specColumns : 10;
    for (final r in rows) {
      columns = math.max(columns, r.cells.length);
    }
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      List<MathNode>? cells;
      var col = 0;
      for (var j = 0; j < row.cells.length; j++) {
        final cell = row.cells[j];
        final multi = switch (cell) {
          MultiColumnNode() => cell,
          RowNode(nodes: [final MultiColumnNode only]) => only,
          _ => null,
        };
        final room = math.max(1, columns - col);
        if (multi == null || multi.count <= room) {
          col += multi?.count ?? 1;
          continue;
        }
        final command = switch (multi.body) {
          SpaceNode(command: r'\hdotsfor') => r'\hdotsfor',
          _ => r'\multicolumn',
        };
        _error(
          'multicolumnTooWide',
          '$command spans ${multi.count} columns; the array has $room left',
          multi.span,
        );
        final fixed = MultiColumnNode(
          multi.span,
          room,
          multi.columns,
          multi.body,
        );
        (cells ??= [...row.cells])[j] = cell is RowNode
            ? RowNode(
                cell.span,
                [fixed],
                braced: cell.braced,
                incomplete: cell.incomplete,
              )
            : fixed;
        col += room;
      }
      if (cells != null) {
        rows[i] = ArrayRow(
          cells,
          gap: row.gap,
          linesAbove: row.linesAbove,
          tag: row.tag,
          label: row.label,
          numbered: row.numbered,
        );
      }
    }
  }

  double? _arrayStretch(Token begin) {
    final def = _macros[r'\arraystretch'];
    if (def is! TokenMacro) return null;
    final n = double.tryParse(def.body.map((t) => t.text).join().trim());
    if (n == null || !n.isFinite) return null;
    // LaTeX multiplies \baselineskip (12pt) by it: past \maxdimen there.
    const most = LatexParser._maxFactor / 12;
    if (n.abs() <= most) return n;
    _error(
      'dimensionTooLarge',
      r'\arraystretch too large (the rows would pass \maxdimen)',
      begin.span,
    );
    return n.sign * most;
  }

  /// `\hline`, `\hdashline` and `\cline{a-b}` at the start of a row.
  List<HLine> _hlines() {
    final lines = <HLine>[];
    while (true) {
      _skipSpaces();
      final t = _peek();
      if (!t.isControl) return lines;
      switch (t.text) {
        case r'\hline':
          _pop();
          lines.add(const HLine(LineStyle.solid));
        case r'\hdashline':
          _pop();
          lines.add(const HLine(LineStyle.dashed));
        // booktabs: heavier outer rules, a lighter middle one, all padded.
        case r'\toprule' || r'\bottomrule':
          _pop();
          _rawStringArg(optional: true); // [thickness]
          lines.add(
            HLine(
              LineStyle.solid,
              thickness: 2,
              spaceAbove: t.text == r'\toprule' ? 0 : 0.15,
              spaceBelow: t.text == r'\toprule' ? 0.15 : 0,
              command: t.text,
            ),
          );
        case r'\midrule':
          _pop();
          _rawStringArg(optional: true);
          lines.add(
            const HLine(
              LineStyle.solid,
              thickness: 1.25,
              spaceAbove: 0.15,
              spaceBelow: 0.15,
              command: r'\midrule',
            ),
          );
        case r'\addlinespace':
          _pop();
          _rawStringArg(optional: true);
          lines.add(
            const HLine(
              LineStyle.solid,
              thickness: 0,
              spaceAbove: 0.25,
              command: r'\addlinespace',
            ),
          );
        case r'\cmidrule':
          _pop();
          _skipTrim();
          _rawStringArg(optional: true);
          final range = _rawStringArg().trim();
          final m = RegExp(r'^(\d{1,9})\s*-\s*(\d{1,9})$').firstMatch(range);
          if (m != null) {
            lines.add(
              HLine(
                LineStyle.solid,
                fromColumn: int.parse(m[1]!),
                toColumn: int.parse(m[2]!),
                thickness: 0.75,
                spaceAbove: 0.1,
                spaceBelow: 0.1,
                command: r'\cmidrule',
              ),
            );
          } else if (!_rawCutOff) {
            _error(
              'invalidCline',
              r'\cmidrule needs a column range like 2-3',
              t.span,
            );
          }
        // plain TeX's \noalign{…} between rows: rules and vertical space
        // become lines; anything else is a line of text.
        case r'\noalign':
          _pop();
          final ok = _noalign(t, lines);
          if (!ok) return lines;
        case r'\cline':
          _pop();
          final range = _rawStringArg().trim();
          final m = RegExp(r'^(\d{1,9})\s*-\s*(\d{1,9})$').firstMatch(range);
          if (m == null && _rawCutOff) {
            return lines;
          } else if (m == null) {
            _error(
              'invalidCline',
              r'\cline needs a column range like 2-3',
              t.span,
            );
          } else {
            lines.add(
              HLine(
                LineStyle.solid,
                fromColumn: int.parse(m[1]!),
                toColumn: int.parse(m[2]!),
              ),
            );
          }
        default:
          return lines;
      }
    }
  }

  /// `\noalign{…}`'s rules and space as [HLine]s added to [lines]. Returns
  /// false when its content is something else: it is pushed back as an
  /// `\intertext` line.
  bool _noalign(Token t, List<HLine> lines) {
    final tokens = _rawGroupTokens();
    if (_rawCutOff) {
      _sawIncomplete = true;
      return true;
    }
    final items = [
      for (final u in tokens)
        if (u.kind != TokenKind.space) u,
    ];
    final found = <HLine>[];
    var i = 0;
    var plain = true;
    while (i < items.length && plain) {
      final u = items[i];
      double? space;
      switch (u.text) {
        case r'\hrule':
          found.add(const HLine(LineStyle.solid));
          i++;
          // Its dimensions (height, depth, width) are not applied.
          while (i < items.length && !items[i].isControl) {
            i++;
          }
          continue;
        case r'\smallskip':
          space = 0.3;
        case r'\medskip':
          space = 0.6;
        case r'\bigskip':
          space = 1.2;
        case r'\vskip' || r'\kern' || r'\vspace':
          var j = i + 1;
          while (j < items.length && !items[j].isControl) {
            j++;
          }
          var amount = items.sublist(i + 1, j);
          if (amount.length >= 2 &&
              LatexParser._isChar(amount.first, '{') &&
              LatexParser._isChar(amount.last, '}')) {
            amount = amount.sublist(1, amount.length - 1);
          }
          final g = _scanLength(t, amount);
          found.add(
            HLine(
              LineStyle.solid,
              thickness: 0,
              spaceAbove: (g?.base.points ?? 0) / 10,
            ),
          );
          i = j;
          continue;
        default:
          plain = false;
          continue;
      }
      found.add(HLine(LineStyle.solid, thickness: 0, spaceAbove: space));
      i++;
    }
    if (plain) {
      lines.addAll(found);
      return true;
    }
    final at = SourceSpan.empty(t.span.end);
    _x.pushAll([
      Token(TokenKind.controlWord, r'\intertext', t.span),
      Token(TokenKind.character, '{', at),
      ...tokens,
      Token(TokenKind.character, '}', at),
    ]);
    return false;
  }

  /// An array column specification: `{l|c:r@{\,}}`, with `*{n}{…}`
  /// repetition and paragraph columns `p{…}`, `m{…}`, `b{…}`.
  List<ColumnSpec> _columnSpec(Token command) {
    _x.skipRawSpaces();
    final open = _x.popRaw();
    if (!LatexParser._isChar(open, '{')) {
      if (open.isEof) {
        _incomplete('a column specification', open.span);
        return const [];
      }
      // A single-letter spec written without braces.
      final single = _columnLetter(open.text);
      if (single != null) return [single];
      _error(
        'invalidColumnSpec',
        "Invalid column specification '${open.text}'",
        open.span,
      );
      return const [];
    }
    final columns = <ColumnSpec>[];
    // array package: `>{…}` waits for the next column.
    String? before;
    void addColumn(AlignColumn c) {
      columns.add(before == null ? c : c.withCode(before: before));
      before = null;
    }

    // Column types and macros expanded so far: bounded, so a type
    // defined by itself cannot loop.
    var expansions = 0;
    while (true) {
      final t = _x.popRaw();
      if (t.isEof) {
        _incomplete('}', t.span);
        return columns;
      }
      if (t.kind == TokenKind.space) continue;
      if (LatexParser._isChar(t, '}')) return columns;
      final letter = _columnLetter(t.text);
      if (letter != null) {
        addColumn(letter);
        continue;
      }
      // A macro in the specification (`{\mycols}`) is expanded, as are
      // array's \newcolumntype letters.
      if (expansions < 100 && t.isControl && _x.isExpandable(t)) {
        expansions++;
        _x.push(t);
        try {
          _x.expandOnce();
        } on LimitExceeded catch (e) {
          _abort(e);
          return columns;
        }
        continue;
      }
      final custom = _macros.hasState
          ? _macros.state('coltype:${t.text}')
          : null;
      if (expansions < 100 && custom is TokenMacro) {
        expansions++;
        final args = [
          for (var i = 0; i < custom.numArgs; i++) _x.readArgument().tokens,
        ];
        _x.pushAll(MacroExpander.substitute(custom.body, args, t.span));
        continue;
      }
      switch (t.text) {
        // tabularx: a column that takes the width left over.
        case 'X':
          addColumn(const AlignColumn('X'));
        // array package: code before / after each cell of a column
        // (`>{\bfseries}l`, `>{$}c<{$}`).
        case '>':
          before = _tokenText(_rawTokenGroup());
        case '<':
          final after = _tokenText(_rawTokenGroup());
          final i = columns.lastIndexWhere((c) => c is AlignColumn);
          if (i >= 0) {
            columns[i] = (columns[i] as AlignColumn).withCode(after: after);
          }
        case '|':
          columns.add(const SeparatorColumn(LineStyle.solid));
        case ':':
          columns.add(const SeparatorColumn(LineStyle.dashed));
        case '@' || '!':
          final content = _argumentIn(Mode.math, t);
          columns.add(SpacerColumn(_asRow(content)));
        case 'p' || 'm' || 'b':
          final text = _rawStringArg();
          final width = _dimensionOf(text.trim(), t);
          if (width == null) {
            if (!_rawCutOff) {
              _error(
                'invalidColumnSpec',
                "Invalid width '$text' for a ${t.text} column",
                t.span,
              );
            }
            addColumn(const AlignColumn('l'));
          } else {
            addColumn(AlignColumn(t.text, width: width));
          }
        case '*':
          final count = int.tryParse(_rawStringArg().trim()) ?? 0;
          final repeated = _rawTokenGroup();
          final tokens = <Token>[
            for (var i = 0; i < count.clamp(0, 100); i++) ...repeated,
          ];
          _x.pushAll(tokens);
        default:
          _error(
            'invalidColumnSpec',
            "Unknown column type '${t.text}'",
            t.span,
          );
      }
    }
  }

  static AlignColumn? _columnLetter(String s) => switch (s) {
    'l' || 'c' || 'r' => AlignColumn(s),
    _ => null,
  };

  static Mode _columnMode(AlignColumn? column, bool textMode, Mode outer) =>
      column?.isMathColumn == true
      ? Mode.math
      : textMode || column?.isParagraph == true
      ? Mode.text
      : outer;

  (RowNode, Token) _readAlignmentCell(
    _Stops stops,
    AlignColumn? column,
    List<CellColorNode> fills, {
    required bool textMode,
    required bool trim,
  }) {
    _macros.beginGroup();
    final savedMode = _mode;
    final outerFills = _cellFills;
    _cellFills = fills..clear();
    try {
      _setMode(_columnMode(column, textMode, savedMode));
      if (column?.before != null ||
          column?.after != null ||
          column?.isParagraph == true) {
        // A spanning cell replaces the original preamble, including its
        // suffix. Row and cell colors can precede the span.
        _skipSpaces();
        while (const {r'\rowcolor', r'\cellcolor'}.contains(_peek().text)) {
          _parseBase(stops);
          _skipSpaces();
        }
        if (const {r'\multicolumn', r'\hdotsfor'}.contains(_peek().text)) {
          column = null;
          _setMode(textMode ? Mode.text : savedMode);
        }
      }
      final text =
          column?.isMathColumn != true &&
          (textMode || column?.isParagraph == true);
      if (column != null && !column.isMathColumn) {
        final prefix = column.before;
        if (prefix != null) {
          _x.pushAll(_columnTokens(prefix, _x.peekRaw().span.start));
        }
        final suffix = column.after;
        if (suffix != null && suffix.trim().isNotEmpty) {
          _insertBeforeCellEnd(suffix);
        }
      }
      final (body, stop) = _parseRow(stops);
      return (_alignmentCell(body, fills, text: text, trim: trim), stop);
    } finally {
      _setMode(savedMode);
      _cellFills = outerFills;
      _macros.endGroup();
    }
  }

  static List<Token> _columnTokens(String code, int offset) => [
    for (final t in Lexer(code).tokenize())
      if (!t.isEof) t.withSpan(SourceSpan.empty(offset)),
  ];

  /// Apply a multicolumn's own preamble inside its argument group.
  MathNode _spanningBody(Token command, AlignColumn? column) {
    final mode = _columnMode(column, false, _mode);
    if (column != null &&
        !column.isMathColumn &&
        (column.before != null || column.after != null)) {
      _x.skipRawSpaces();
      final start = _x.peekRaw().span.start;
      final content = _rawGroupTokens();
      final end = _x.peekRaw().span.start;
      _x.pushAll([
        Token(TokenKind.character, '{', SourceSpan.empty(start)),
        if (column.before case final code?) ..._columnTokens(code, start),
        ...content,
        if (column.after case final code?) ..._columnTokens(code, end),
        if (!_rawCutOff) Token(TokenKind.character, '}', SourceSpan.empty(end)),
      ]);
    }
    // In a replacement preamble \rowcolor overrides the default row and
    // column colors for this span alone. A preceding row color stays global.
    final fills = _cellFills;
    final start = fills?.length ?? 0;
    final body = _argumentIn(mode, command);
    if (fills != null) {
      for (var i = start; i < fills.length; i++) {
        final fill = fills[i];
        if (fill.wholeRow) {
          fills[i] = CellColorNode(
            fill.span,
            fill.color,
            target: TableColorTarget.spanRow,
          );
        }
      }
    }
    return body;
  }

  /// A span stays at the top of its cell for width validation and layout.
  static RowNode _alignmentCell(
    RowNode cell,
    List<CellColorNode> fills, {
    required bool text,
    required bool trim,
  }) {
    final body = text && trim ? _trimText(cell) : cell;
    final only = body.nodes.singleOrNull;
    if (only is MultiColumnNode) {
      final column = only.columns.whereType<AlignColumn>().firstOrNull;
      final innerText =
          column?.isMathColumn != true && (text || column?.isParagraph == true);
      if (!innerText && fills.isEmpty) return body;
      return RowNode(cell.span, [
        MultiColumnNode(
          only.span,
          only.count,
          only.columns,
          _alignmentCell(_asRow(only.body), fills, text: innerText, trim: true),
        ),
      ]);
    }
    if (!text && fills.isEmpty) return body;
    return RowNode(cell.span, [
      ...fills,
      if (text && only is! MultiRowNode)
        TextGroupNode(cell.span, body)
      else
        ...body.nodes,
    ]);
  }

  /// [row] (text) without spaces at its start and end.
  static RowNode _trimText(RowNode row) {
    final nodes = [...row.nodes];
    // Spaces at the edges go; fills (`\hfill`) stay.
    bool edge(MathNode n) => n is SpaceNode && !_isFill(n);
    while (nodes.isNotEmpty && edge(nodes.first)) {
      nodes.removeAt(0);
    }
    while (nodes.isNotEmpty && edge(nodes.last)) {
      nodes.removeLast();
    }
    if (nodes.isNotEmpty && nodes.first is TextNode) {
      final t = nodes.first as TextNode;
      final trimmed = t.text.trimLeft();
      nodes[0] = TextNode(
        SourceSpan(t.span.start + t.text.length - trimmed.length, t.span.end),
        trimmed,
      );
    }
    if (nodes.isNotEmpty && nodes.last is TextNode) {
      final t = nodes.last as TextNode;
      final trimmed = t.text.trimRight();
      nodes[nodes.length - 1] = TextNode(
        SourceSpan(t.span.start, t.span.end - (t.text.length - trimmed.length)),
        trimmed,
      );
    }
    nodes.removeWhere((n) => n is TextNode && n.text.isEmpty);
    // A switch from `>{\bfseries}` wraps the cell: trim inside it too.
    if (nodes.length == 1) {
      final only = nodes.single;
      if (only is FontNode && only.body is RowNode) {
        nodes[0] = FontNode(
          only.span,
          only.font,
          _trimText(only.body as RowNode),
        );
      } else if (only is ColorNode && only.body is RowNode) {
        nodes[0] = ColorNode(
          only.span,
          only.color,
          _trimText(only.body as RowNode),
        );
      }
    }
    return RowNode(row.span, nodes, braced: row.braced);
  }

  /// A cell with nothing in it (text cells hold an empty text group).
  /// `\hfill` and the leaders: content, not space to trim.
  static bool _isFill(SpaceNode n) => const {
    r'\hfill',
    r'\hfil',
    r'\hfilll',
    r'\hss',
    r'\rightarrowfill',
    r'\leftarrowfill',
    r'\dotfill',
    r'\hrulefill',
    r'\downbracefill',
    r'\upbracefill',
  }.contains(n.command);

  static bool _isEmptyCell(MathNode cell) =>
      cell is RowNode &&
      (cell.nodes.isEmpty ||
          (cell.nodes.length == 1 &&
              cell.nodes.single is TextGroupNode &&
              (cell.nodes.single as TextGroupNode).body.nodes.every(
                (n) =>
                    (n is SpaceNode && !_isFill(n)) ||
                    (n is TextNode && n.text.trim().isEmpty),
              )));

  /// Skips `\cmidrule`'s trim option `(lr)`.
  void _skipTrim() {
    _x.skipRawSpaces();
    final t = _x.peekRaw();
    if (!LatexParser._isChar(t, '(')) return;
    while (true) {
      final u = _x.popRaw();
      if (u.isEof || LatexParser._isChar(u, ')')) return;
    }
  }

  /// tabularx's X columns as paragraph columns sharing [width] with the
  /// rest (each column is given an equal share: the other columns' natural
  /// widths are not known while parsing).
  List<ColumnSpec> _resolveFlexibleColumns(
    List<ColumnSpec> columns,
    Dimension? width,
  ) {
    if (!columns.any((c) => c is AlignColumn && c.align == 'X')) {
      return columns;
    }
    final count = columns.whereType<AlignColumn>().length;
    final share = width == null
        ? const Dimension(10, LengthUnit.em)
        : Dimension(width.value / count, width.unit);
    return [
      for (final c in columns)
        c is AlignColumn && c.align == 'X' ? AlignColumn('p', width: share) : c,
    ];
  }

  /// The raw tokens of a braced group (braces removed).
  /// Puts [code] in front of the end of the cell being read (its `&`,
  /// `\\`, `\end` or closing brace), scanning raw tokens ahead.
  void _insertBeforeCellEnd(String code) {
    final ahead = <Token>[];
    var braces = 0;
    var environments = 0;
    while (true) {
      final t = _x.peekRaw();
      if (t.isEof) {
        // Input cut off: the cell has no end yet.
        _x.pushAll(ahead);
        return;
      }
      if (t.kind == TokenKind.character) {
        if (t.text == '{') braces++;
        if (t.text == '}') {
          if (braces == 0) break;
          braces--;
        }
        if (t.text == '&' && braces == 0 && environments == 0) break;
      } else if (t.isControl && braces == 0) {
        if (t.text == r'\begin') environments++;
        if (t.text == r'\end') {
          if (environments == 0) break;
          environments--;
        }
        if (environments == 0 &&
            const {r'\\', r'\cr', r'\tabularnewline'}.contains(t.text)) {
          break;
        }
      }
      ahead.add(_x.popRaw());
    }
    // array.sty unskips before the inserted code.
    while (ahead.isNotEmpty && ahead.last.kind == TokenKind.space) {
      ahead.removeLast();
    }
    // Nothing before `\end`: no row was started (a trailing `\\`).
    final end = _x.peekRaw();
    if (ahead.isEmpty && (end.isControl && end.text == r'\end')) return;
    final at = _x.peekRaw().span;
    _x.pushAll([
      ...ahead,
      for (final t in Lexer(code).tokenize())
        if (!t.isEof) t.withSpan(SourceSpan(at.start, at.start)),
    ]);
  }

  /// [tokens] as source text.
  String _tokenText(List<Token> tokens) {
    final b = StringBuffer();
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      b.write(t.kind == TokenKind.space ? ' ' : t.text);
      if (t.kind == TokenKind.controlWord &&
          i + 1 < tokens.length &&
          _startsWithAsciiLetter(tokens[i + 1].text)) {
        b.write(' ');
      }
    }
    return b.toString();
  }

  List<Token> _rawTokenGroup() {
    _x.skipRawSpaces();
    final open = _x.popRaw();
    if (!LatexParser._isChar(open, '{')) return open.isEof ? const [] : [open];
    final tokens = <Token>[];
    var depth = 1;
    while (true) {
      final t = _x.popRaw();
      if (t.isEof) return tokens;
      if (LatexParser._isChar(t, '{')) depth++;
      if (LatexParser._isChar(t, '}') && --depth == 0) return tokens;
      tokens.add(t);
    }
  }

  /// An arrow in a `CD` diagram, after its `@`.
  MathNode _cdArrow(Token at) {
    final t = _x.popRaw();
    if (t.isEof) {
      _incomplete('a CD arrow', t.span);
      return CdArrowNode(at.span, 'none');
    }
    final span = at.span.cover(t.span);
    switch (t.text) {
      case '=':
        return CdArrowNode(span, 'equals');
      case '|':
        return CdArrowNode(span, 'vequals');
      case '.':
        return CdArrowNode(span, 'none');
      case '>' || '<' || 'A' || 'V':
        final direction = const {
          '>': 'right',
          '<': 'left',
          'A': 'up',
          'V': 'down',
        }[t.text]!;
        MathNode label() {
          final (row, stop) = _parseRow(_Stops(stopChar: t.text));
          if (LatexParser._isChar(stop, t.text)) {
            _pop();
          } else if (stop.isEof) {
            _incomplete("'${t.text}'", stop.span);
          }
          return row;
        }

        final first = label();
        final second = label();
        bool empty(MathNode n) => n is RowNode && n.nodes.isEmpty;
        return CdArrowNode(
          at.span.cover(second.span),
          direction,
          first: empty(first) ? null : first,
          second: empty(second) ? null : second,
        );
    }
    _error('invalidCdArrow', "Invalid CD arrow '@${t.text}'", span);
    return CdArrowNode(span, 'none');
  }
}
