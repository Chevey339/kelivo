part of 'engine.dart';

/// One laid-out cell.
final class _Cell {
  _Cell(
    this.box,
    this.span,
    this.align, {
    this.background,
    this.rowBackground,
    this.columnBackground,
    this.rules,
    this.full = false,
    this.multirow,
    this.source,
  });
  final Box box;

  /// The cell's node, kept when it holds `\hfill` (laid out again at the
  /// column's width).
  final MathNode? source;

  /// A `\multirow` cell: its node and its text, drawn over the rows it
  /// spans once their heights are known ([box] takes no height).
  final (MultiRowNode, Box)? multirow;
  final int span;
  final String align;
  final LatexColor? background;
  final LatexColor? rowBackground;
  final LatexColor? columnBackground;

  /// A `\multicolumn`'s own rules (left, right), which replace the
  /// column specification's at the edges of its span.
  final (List<LineStyle>, List<LineStyle>)? rules;

  /// An `\intertext` line: across every column, from the left edge, and
  /// no part of any column's width (its span is 0).
  final bool full;
}

/// Whether [cell] is a `\shortintertext` line.
bool _isShortInterText(MathNode cell) =>
    cell is RowNode &&
    cell.nodes.length == 1 &&
    cell.nodes.single is TextGroupNode &&
    (cell.nodes.single as TextGroupNode).command == r'\shortintertext';

/// Whether [cell] is an `\intertext` line.
bool _isInterText(MathNode cell) =>
    cell is RowNode &&
    cell.nodes.length == 1 &&
    cell.nodes.single is TextGroupNode &&
    const {
      r'\intertext',
      r'\shortintertext',
    }.contains((cell.nodes.single as TextGroupNode).command);

/// The rules before the first and after the last column of [spec].
(List<LineStyle>, List<LineStyle>) _edgeRules(List<ColumnSpec> spec) {
  final left = <LineStyle>[], right = <LineStyle>[];
  var seenColumn = false;
  for (final c in spec) {
    switch (c) {
      case SeparatorColumn(:final style):
        (seenColumn ? right : left).add(style);
      case AlignColumn():
        seenColumn = true;
        right.clear();
      case SpacerColumn():
        break;
    }
  }
  return (left, right);
}

extension on _Engine {
  /// Wrappers that preserve a single cell's structure.
  static MathNode? _cellContent(MathNode node) => switch (node) {
    RowNode(nodes: [final only]) => only,
    RowNode(nodes: [TextNode(text: final left), final only])
        when left.trim().isEmpty =>
      only,
    RowNode(nodes: [final only, TextNode(text: final right)])
        when right.trim().isEmpty =>
      only,
    RowNode(
      nodes: [
        TextNode(text: final left),
        final only,
        TextNode(text: final right),
      ],
    )
        when left.trim().isEmpty && right.trim().isEmpty =>
      only,
    FontNode(:final body) || ColorNode(:final body) => body,
    TextGroupNode(:final body) ||
    SizeNode(:final body) ||
    StyleNode(:final body) => body,
    _ => null,
  };

  /// Find the span before deriving its styled context. Ordinary cells only
  /// inspect their outer wrappers and allocate no extra layout contexts.
  (MultiRowNode, Box)? _layoutMultirow(MathNode cell, LayoutContext ctx) {
    var node = cell;
    while (node is! MultiRowNode) {
      final child = _cellContent(node);
      if (child == null) return null;
      node = child;
    }
    for (
      var wrapper = cell;
      !identical(wrapper, node);
      wrapper = _cellContent(wrapper)!
    ) {
      ctx = switch (wrapper) {
        FontNode(:final font) => _withFont(ctx, font),
        ColorNode(:final color) => ctx.copyWith(color: color),
        SizeNode(:final size) => ctx.copyWith(
          sizeMultiplier: _Engine._sizeMultipliers[size],
        ),
        StyleNode(:final style, :final inheritStyle, :final cramped) =>
          ctx.copyWith(
            style: inheritStyle ? ctx.style : style,
            cramped: cramped,
          ),
        _ => ctx,
      };
    }
    final body = node.body;
    final width = node.width;
    final box = width == null
        ? nodeBox(body, ctx)
        : _paragraph(
            body is RowNode ? TextGroupNode(body.span, body) : body,
            ctx,
            ctx.length(width),
            'l',
            lineAlign: 'l',
          );
    return (node, box);
  }

  MathStyle _arrayStyle(ArrayNode n) =>
      n.style ??
      switch (n.arrayKind) {
        ArrayKind.aligned ||
        ArrayKind.gathered ||
        ArrayKind.equation ||
        ArrayKind.multline => MathStyle.display,
        _ => MathStyle.text,
      };

  /// Most dots one leader (`\dotfill`, `\hdotsfor`) draws.
  static const _maxLeaders = 10000;

  /// The `\hfill`s in [n], through rows, text groups, fonts and colours.
  static const _fills = {
    r'\hfill',
    r'\hfil',
    r'\hfilll',
    r'\hss',
    r'\rightarrowfill',
    r'\leftarrowfill',
    r'\dotfill',
    r'\hrulefill',
    r'\hdotsfor',
    r'\downbracefill',
    r'\upbracefill',
  };

  static int _countFills(MathNode n) => switch (n) {
    SpaceNode(:final command) when _fills.contains(command) => 1,
    RowNode(:final nodes) => nodes.fold(0, (s, c) => s + _countFills(c)),
    TextGroupNode(:final body) => _countFills(body),
    FontNode(:final body) || ColorNode(:final body) => _countFills(body),
    _ => 0,
  };

  /// A fill (`\dotfill`, `\hrulefill`, `\upbracefill`, `\downbracefill`,
  /// `\hdotsfor`) where no table cell gives it a width: drawn 2 em wide,
  /// so the leader shows.
  Box _fillBox(SpaceNode n, LayoutContext ctx) =>
      nodeBox(_withFills(n, _minimumFill), ctx);

  /// The width of a fill outside a table cell, in em.
  static const _minimumFill = 2.0;

  /// [n] with every `\hfill` [em] wide.
  static MathNode _withFills(MathNode n, double em) => switch (n) {
    // Dot leaders: as many dots, 0.44 em apart, as fit, centred
    // (\hdotsfor: 1.5 mu times its factor each side of a dot).
    SpaceNode(command: r'\dotfill' || r'\hdotsfor', :final width) => () {
      final side = n.command == r'\hdotsfor'
          ? (width?.value ?? 1) * 1.5 / 18
          : 0.081;
      final pitch = 0.278 + 2 * side;
      // As TeX's leaders: none from a box of no width; and no more than
      // ever fit on a page, however close a negative factor packs them.
      final count = pitch > 0 && em > 0
          ? math.min((em / pitch).floor(), _maxLeaders)
          : 0;
      final rest = (em - count * pitch) / 2;
      return RowNode(n.span, [
        SpaceNode(n.span, width: Dimension(rest, LengthUnit.em)),
        for (var k = 0; k < count; k++) ...[
          SpaceNode(n.span, width: Dimension(side, LengthUnit.em)),
          SymbolNode(n.span, '.', AtomType.ord),
          SpaceNode(n.span, width: Dimension(side, LengthUnit.em)),
        ],
        SpaceNode(n.span, width: Dimension(rest, LengthUnit.em)),
      ]);
    }(),
    // fontmath.ltx: four brace pieces with rules between, the tip in the
    // middle (narrower than the pieces: the brace glyph).
    SpaceNode(command: r'\downbracefill' || r'\upbracefill') => () {
      final down = n.command == r'\downbracefill';
      const piece = 0.45, thickness = 0.08;
      final bar = (em - 4 * piece) / 2;
      // Measured empty, so the fills share the whole spare width.
      if (em <= 0) {
        return SpaceNode(n.span, width: const Dimension(0, LengthUnit.em));
      }
      if (bar < 0) {
        return BraceNode(
          n.span,
          SpaceNode(n.span, width: Dimension(em, LengthUnit.em)),
          down ? '⏞' : '⏟',
          over: down,
        );
      }
      // The pieces' private-use characters (package_symbols.dart).
      const pieces = {
        r'\braceld': '\u{F0029}',
        r'\bracerd': '\u{F002A}',
        r'\bracelu': '\u{F002B}',
        r'\braceru': '\u{F002C}',
      };
      MathNode p(String command) =>
          SymbolNode(n.span, pieces[command]!, AtomType.ord, command: command);
      MathNode rule() => RuleNode(
        n.span,
        Dimension(bar, LengthUnit.em),
        const Dimension(thickness, LengthUnit.em),
        shift: const Dimension(-thickness / 2, LengthUnit.em),
      );
      return RowNode(
        n.span,
        down
            ? [
                p(r'\braceld'),
                rule(),
                p(r'\braceru'),
                p(r'\bracelu'),
                rule(),
                p(r'\bracerd'),
              ]
            : [
                p(r'\bracelu'),
                rule(),
                p(r'\bracerd'),
                p(r'\braceld'),
                rule(),
                p(r'\braceru'),
              ],
      );
    }(),
    // fontmath.ltx's arrow fills: an arrow as long as the space.
    SpaceNode(command: r'\rightarrowfill' || r'\leftarrowfill') =>
      em <= 0
          ? SpaceNode(n.span, width: const Dimension(0, LengthUnit.em))
          : ExtArrowNode(
              n.span,
              n.command == r'\rightarrowfill'
                  ? r'\xrightarrow'
                  : r'\xleftarrow',
              above: SpaceNode(
                n.span,
                width: Dimension(math.max(0, em - 0.7), LengthUnit.em),
              ),
            ),
    SpaceNode(command: r'\hrulefill') => RuleNode(
      n.span,
      Dimension(em, LengthUnit.em),
      const Dimension(0.04, LengthUnit.em),
    ),
    SpaceNode(:final command) when _fills.contains(command) => SpaceNode(
      n.span,
      width: Dimension(em, LengthUnit.em),
    ),
    RowNode(:final nodes, :final braced) => RowNode(n.span, [
      for (final c in nodes) _withFills(c, em),
    ], braced: braced),
    TextGroupNode(:final body, :final command) => TextGroupNode(
      n.span,
      _withFills(body, em) as RowNode,
      command: command,
    ),
    FontNode(:final font, :final body) => FontNode(
      n.span,
      font,
      _withFills(body, em),
    ),
    ColorNode(:final color, :final body) => ColorNode(
      n.span,
      color,
      _withFills(body, em),
    ),
    _ => n,
  };

  /// Lays out a list item's text with nested lists wrapped to [width].
  Box _listCell(bool isList, double width, Box Function() layout) {
    if (!isList) return layout();
    final saved = listWidth;
    listWidth = width;
    try {
      return layout();
    } finally {
      listWidth = saved;
    }
  }

  static const _lists = {'itemize', 'enumerate', 'description'};

  Box _array(ArrayNode n, LayoutContext outer) {
    if (!_lists.contains(n.environment)) return _arrayBox(n, outer);
    final nested = _listNesting > 0;
    _listNesting++;
    try {
      return _arrayBox(n, outer, hang: nested);
    } finally {
      _listNesting--;
    }
  }

  /// [n] laid out; with [hang], its first baseline is the box's (a list
  /// inside a list item), else it is centred on the math axis.
  Box _arrayBox(ArrayNode n, LayoutContext outer, {bool hang = false}) {
    if (n.arrayKind == ArrayKind.cd) return _cd(n, outer);
    // nccmath: medium size, 80% of the text.
    if (n.container == 'medsize' || n.environment == 'mmatrix') {
      outer = outer.copyWith(sizeMultiplier: 0.8 * outer.sizeMultiplier);
    }
    final ctx = outer.copyWith(style: _arrayStyle(n), cramped: false);
    final s = ctx.scale;
    // subarray and smallmatrix are set tight (amsmath: \arraystretch 0.5).
    final tight = n.environment == 'subarray' || n.environment == 'smallmatrix';
    final stretch = n.arrayStretch ?? (tight ? 0.5 : 1.0);

    // --- Column specification -------------------------------------------
    final aligns = <String>[];
    final separators = <int, List<LineStyle>>{};
    final spacers = <int, RowNode>{};
    // Paragraph columns (p, m, b): their line width in em.
    final paragraphWidths = <int, double>{};
    final lineAligns = <int, String>{};
    if (n.arrayKind == ArrayKind.array) {
      for (final c in n.columns) {
        switch (c) {
          case AlignColumn(:final align, :final width):
            if (width != null) {
              paragraphWidths[aligns.length] = ctx.length(width);
              lineAligns[aligns.length] = c.lineAlign;
            }
            aligns.add(align);
          case SeparatorColumn(:final style):
            (separators[aligns.length] ??= []).add(style);
          case SpacerColumn(:final content):
            spacers[aligns.length] = content;
        }
      }
    }

    // A list given a width wraps its items: the text column becomes a
    // paragraph of what the labels and the column spacing leave.
    final isList = _lists.contains(n.environment);
    final width = listWidth;
    // A proof wraps like a list item.
    if (n.environment == 'proof' && width != null) {
      if (aligns.isEmpty) aligns.add('l');
      paragraphWidths[0] = width - 1.0 * s;
    }
    if (isList && width != null && aligns.length == 2) {
      var label = 0.0;
      for (final r in n.rows) {
        if (r.cells.isNotEmpty) {
          label = math.max(label, nodeBox(r.cells.first, ctx).width);
        }
      }
      final text = width - label - 2.0 * s;
      if (text > 2.0 * s) paragraphWidths[1] = text;
    }

    // --- Cells --------------------------------------------------------------
    final rows = <List<_Cell>>[];
    var columns = aligns.length;
    // The parser limits spans to the columns there are; an AST built
    // otherwise gets the same limit (no row of a million empty columns).
    final spanLimit = n.rows.fold(
      columns > 0 ? columns : 10,
      (m, r) => math.max(m, r.cells.length),
    );
    for (final r in n.rows) {
      final cells = <_Cell>[];
      if (r.cells.length == 1 && _isInterText(r.cells.single)) {
        rows.add([_Cell(nodeBox(r.cells.single, ctx), 0, 'l', full: true)]);
        continue;
      }
      var col = 0;
      for (final raw in r.cells) {
        var node = raw;
        var span = 1;
        AlignColumn? spanColumn;
        LatexColor? bg, spanBg, rowBg, columnBg;
        if (node is RowNode &&
            node.nodes.length == 1 &&
            node.nodes.single is MultiColumnNode) {
          node = node.nodes.single;
        }
        (List<LineStyle>, List<LineStyle>)? rules;
        if (node is MultiColumnNode) {
          span = node.count.clamp(1, math.max(1, spanLimit - col));
          rules = _edgeRules(node.columns);
          spanColumn = node.columns.whereType<AlignColumn>().firstOrNull;
          node = node.body;
        }
        if (node is RowNode && node.nodes.any((n) => n is CellColorNode)) {
          final content = <MathNode>[];
          for (final n in node.nodes) {
            if (n is! CellColorNode) {
              content.add(n);
            } else {
              switch (n.target) {
                case TableColorTarget.cell:
                  bg = n.color;
                case TableColorTarget.spanRow:
                  spanBg = n.color;
                case TableColorTarget.row:
                  rowBg = n.color;
                case TableColorTarget.column:
                  columnBg = n.color;
              }
            }
          }
          node = RowNode(node.span, content);
        }
        final multirow = _layoutMultirow(node, ctx);
        // amsmath starts each right-hand cell of an alignment with `{}`,
        // so a leading relation gets its spacing.
        final rightOfPair =
            n.arrayKind == ArrayKind.aligned &&
            !n.environment.startsWith('eqnarray') &&
            col.isOdd;
        final paragraphWidth = switch (spanColumn) {
          AlignColumn(width: final width?) => ctx.length(width),
          null when span == 1 => paragraphWidths[col],
          _ => null,
        };
        // Fills (\dotfill…) take no room until the column's spare width
        // is shared out among them below.
        final hasFills = _countFills(node) > 0;
        final laid = hasFills ? _withFills(node, 0) : node;
        final box = multirow != null
            ? Box(multirow.$2.width, 0, 0, const [])
            : paragraphWidth != null
            ? _listCell(isList, paragraphWidth, () {
                return _paragraph(
                  node,
                  ctx,
                  paragraphWidth,
                  spanColumn?.align ?? aligns[col],
                  // Lists and proofs justify, as LaTeX's paragraphs do.
                  lineAlign: spanColumn?.lineAlign ?? lineAligns[col] ?? 'j',
                );
              })
            : rightOfPair
            ? row([
                RowNode(node.span, const [], braced: true),
                ...(laid is RowNode ? laid.nodes : [laid]),
              ], ctx)
            : nodeBox(laid, ctx);
        final align = spanColumn?.align ?? _defaultAlign(n, col, aligns);
        cells.add(
          _Cell(
            box,
            span,
            align,
            background: bg ?? spanBg,
            rowBackground: rowBg,
            columnBackground: columnBg,
            rules: rules,
            multirow: multirow,
            source: hasFills ? node : null,
          ),
        );
        col += span;
      }
      columns = math.max(columns, col);
      rows.add(cells);
    }
    while (aligns.length < columns) {
      aligns.add(_defaultAlign(n, aligns.length, const []));
    }

    // --- Column widths --------------------------------------------------------
    final widths = List<double>.filled(columns, 0);
    for (final cells in rows) {
      var col = 0;
      for (final c in cells) {
        if (c.span == 1 && col < columns) {
          widths[col] = math.max(widths[col], c.box.width);
        }
        col += c.span;
      }
    }
    // Spanning cells widen their last column if needed (below, once the
    // gaps between columns are known).

    // --- Horizontal spacing -----------------------------------------------------
    // before[i] is the space left of column i; after[i] right of it.
    final before = List<double>.filled(columns, 0);
    final after = List<double>.filled(columns, 0);
    final bordered = n.environment == r'\bordermatrix';
    final borderGap = 0.65 * s;
    // \arraycolsep = 5pt (or as set); smallmatrix uses a thick space.
    final colsep = n.columnSep != null
        ? ctx.length(n.columnSep!)
        : (tight && n.environment == 'smallmatrix' ? 5 / 18 : 0.5) * s;
    switch (n.arrayKind) {
      case ArrayKind.array:
        for (var i = 0; i < columns; i++) {
          before[i] = spacers.containsKey(i) ? 0 : colsep;
          after[i] = spacers.containsKey(i + 1) ? 0 : colsep;
        }
        if (n.environment == 'eqnarray' || n.environment == 'eqnarray*') {
          before[0] = 0;
          after[columns - 1] = 0;
        }
      case ArrayKind.matrix:
        for (var i = 0; i < columns; i++) {
          before[i] = i == 0 ? 0 : colsep;
          after[i] = i == columns - 1 ? 0 : colsep;
        }
        // plain TeX's \bordermatrix: room for the parentheses around all
        // but the first row and column.
        if (bordered && columns > 1) {
          after[0] += borderGap;
          after[columns - 1] += borderGap;
        }
      case ArrayKind.cases:
        if (columns > 1) after[0] = 1.0 * s;
      case ArrayKind.aligned:
        if (n.environment.startsWith('eqnarray')) {
          for (var i = 0; i < columns; i++) {
            before[i] = i == 0 ? 0 : colsep;
            after[i] = i == columns - 1 ? 0 : colsep;
          }
        } else {
          for (var i = 1; i < columns; i += 2) {
            if (i + 1 < columns) after[i] = 1.0 * s;
          }
        }
      case ArrayKind.substack ||
          ArrayKind.gathered ||
          ArrayKind.equation ||
          ArrayKind.multline ||
          ArrayKind.cd:
        break;
    }
    final spacerBoxes = {
      for (final e in spacers.entries) e.key: row(e.value.nodes, ctx),
    };
    final ruleWidth = _thick(0.04 * s);
    const doubleRuleSep = 0.2;
    double boundaryWidth(int i) {
      var w = spacerBoxes[i]?.width ?? 0;
      final seps = separators[i];
      if (seps != null) {
        w += seps.length * ruleWidth + (seps.length - 1) * doubleRuleSep * s;
      }
      return w;
    }

    // multlined[…][width]: at least that wide.
    if (n.arrayKind == ArrayKind.multline && columns == 1) {
      final w = n.columns.whereType<AlignColumn>().firstOrNull?.width;
      if (w != null) widths[0] = math.max(widths[0], ctx.length(w));
    }

    // A spanning cell wider than the columns it spans (with the gaps
    // between them) widens the last of them, as LaTeX does.
    for (final cells in rows) {
      var col = 0;
      for (final c in cells) {
        if (c.span > 1 && col < columns) {
          final last = math.min(col + c.span, columns) - 1;
          var room = 0.0;
          for (var i = col; i <= last; i++) {
            room += widths[i];
            if (i < last) {
              room += after[i] + boundaryWidth(i + 1) + before[i + 1];
            }
          }
          if (c.box.width > room) widths[last] += c.box.width - room;
        }
        col += c.span;
      }
    }

    // x of each column's content start.
    final colX = List<double>.filled(columns, 0);
    final boundaryX = List<double>.filled(columns + 1, 0);
    var x = 0.0;
    for (var i = 0; i < columns; i++) {
      boundaryX[i] = x;
      x += boundaryWidth(i) + before[i];
      colX[i] = x;
      x += widths[i] + after[i];
    }
    boundaryX[columns] = x;
    x += boundaryWidth(columns);
    for (final cells in rows) {
      for (final c in cells) {
        if (c.full) x = math.max(x, c.box.width);
      }
    }
    final totalWidth = x;

    // --- Rows ---------------------------------------------------------------------
    final strutH = 0.7 * 1.2 * stretch * s;
    final strutD = 0.3 * 1.2 * stretch * s;
    final jot = switch (n.arrayKind) {
      ArrayKind.aligned ||
      ArrayKind.gathered ||
      ArrayKind.equation ||
      ArrayKind.multline => n.jot == null ? 0.3 * s : ctx.length(n.jot!),
      _ => 0.0,
    };
    final useStrut = n.arrayKind != ArrayKind.substack;
    final heights = <double>[];
    final depths = <double>[];
    for (var r = 0; r < rows.length; r++) {
      var h = useStrut ? strutH : 0.0, d = useStrut ? strutD : 0.0;
      for (final c in rows[r]) {
        h = math.max(h, c.box.height);
        d = math.max(d, c.box.depth);
      }
      final gap = n.rows[r].gap;
      if (gap != null) d += ctx.length(gap);
      // \vspace in the row: after it.
      d += _vspaceIn(n.rows[r].cells) * s;
      if (r < rows.length - 1) d += jot;
      heights.add(h);
      depths.add(d);
    }
    if (n.arrayKind == ArrayKind.substack) {
      // Tight rows for \substack.
      for (var r = 0; r < rows.length; r++) {
        heights[r] = math.max(heights[r], 0.5 * s);
        depths[r] = math.max(depths[r], 0.15 * s);
      }
    }

    // Horizontal lines add space when stacked.
    final lineSpace = <int, double>{};
    List<HLine> linesAt(int boundary) =>
        boundary < n.rows.length ? n.rows[boundary].linesAbove : n.linesBelow;
    for (var b = 0; b <= rows.length; b++) {
      final lines = linesAt(b);
      final count = lines.length;
      var space = count > 1 ? (count - 1) * doubleRuleSep * s : 0.0;
      // booktabs rules carry their own padding.
      for (final l in lines) {
        space += (l.spaceAbove + l.spaceBelow) * s;
      }
      lineSpace[b] = space;
    }

    // Baselines, top of the array at y = 0 for now.
    final baselines = <double>[];
    var y = 0.0;
    for (var r = 0; r < rows.length; r++) {
      y += lineSpace[r]!;
      // \itemsep (4pt) before each list item after the first; a row
      // continuing an item (after a nested list) has none.
      final label = n.rows[r].cells.firstOrNull;
      final continues = label is RowNode && label.nodes.isEmpty;
      if (isList && r > 0 && !continues) y += 0.4 * s;
      // amsmath's display skips around \intertext (10pt each side) and
      // \shortintertext (none above, 7pt below).
      final inter = rows[r].length == 1 && rows[r].single.full;
      final short = inter && _isShortInterText(n.rows[r].cells.single);
      if (inter && r > 0) y += (short ? 0 : 1.0) * s;
      y += heights[r];
      baselines.add(y);
      y += depths[r];
      if (inter && r < rows.length - 1) y += (short ? 0.7 : 1.0) * s;
    }
    y += lineSpace[rows.length]!;
    final total = y;

    // --- Items ------------------------------------------------------------------
    final items = <DisplayItem>[];
    final backgrounds = <DisplayItem>[];
    final i = info(n);
    for (var r = 0; r < rows.length; r++) {
      final rowTop = baselines[r] - heights[r];
      final rowBg = rows[r].map((c) => c.rowBackground).nonNulls.firstOrNull;
      if (rowBg != null) {
        backgrounds.add(
          RectItem(
            0,
            rowTop,
            totalWidth,
            heights[r] + depths[r],
            color: rowBg,
            info: i,
          ),
        );
      }
      var col = 0;
      for (final c in rows[r]) {
        if (c.full) {
          items.addAll(c.box.itemsAt(0, baselines[r]));
          continue;
        }
        if (col >= columns) break;
        final last = math.min(col + c.span, columns) - 1;
        final left = colX[col];
        final right = colX[last] + widths[last];
        final space = right - left;
        final align = n.arrayKind == ArrayKind.multline
            ? (r == 0 ? 'l' : (r == rows.length - 1 ? 'r' : 'c'))
            : c.align;
        final dx = switch (align) {
          'l' || 'p' || 'm' || 'b' => 0.0,
          'r' => space - c.box.width,
          _ => (space - c.box.width) / 2,
        };
        final fill =
            c.background ?? (rowBg == null ? c.columnBackground : null);
        if (fill != null) {
          backgrounds.add(
            RectItem(
              left - before[col],
              rowTop,
              space + before[col] + after[last],
              heights[r] + depths[r],
              color: fill,
              info: i,
            ),
          );
        }
        // \hfill in a cell: laid out again, its fills sharing the spare
        // width of the column.
        final fills = c.source == null ? 0 : _countFills(c.source!);
        if (fills > 0 && space > c.box.width + 1e-9) {
          final natural = nodeBox(_withFills(c.source!, 0), ctx).width;
          final each = (space - natural) / fills / ctx.scale;
          final box = nodeBox(_withFills(c.source!, each), ctx);
          items.addAll(box.itemsAt(left, baselines[r]));
          col += c.span;
          continue;
        }
        final multirow = c.multirow;
        if (multirow != null) {
          // Centred between the top of the first spanned row and the
          // bottom of the last, or on the top or bottom row's baseline.
          final (node, text) = multirow;
          final first = node.count >= 0 ? r : math.max(0, r + node.count + 1);
          final last = node.count >= 0
              ? math.min(rows.length - 1, r + node.count - 1)
              : r;
          final top = baselines[first] - heights[first];
          final bottom = baselines[last] + depths[last];
          var y = switch (node.position) {
            't' => baselines[first],
            'b' => baselines[last],
            _ => (top + bottom) / 2 + (text.height - text.depth) / 2,
          };
          if (node.move != null) y -= ctx.length(node.move!);
          final mx = switch (align) {
            'r' => space - text.width,
            'c' => (space - text.width) / 2,
            _ => 0.0,
          };
          items.addAll(text.itemsAt(left + mx, y));
          col += c.span;
          continue;
        }
        items.addAll(c.box.itemsAt(left + dx, baselines[r]));
        col += c.span;
      }
    }
    // A later row's background must sit behind text spanning from an earlier row.
    if (backgrounds.isNotEmpty) items.insertAll(0, backgrounds);
    // Spacers (@{…}) on every row.
    for (final e in spacerBoxes.entries) {
      final bx = boundaryX[e.key];
      for (var r = 0; r < rows.length; r++) {
        items.addAll(e.value.itemsAt(bx, baselines[r]));
      }
    }
    // Vertical rules, per row: none inside a \multicolumn's span, and a
    // \multicolumn's own rules at its edges (its left edge only when it
    // starts the row), as in LaTeX. Runs of rows with the same rules are
    // drawn as one segment, so dashes stay continuous.
    final rowRules = [
      for (final cells in rows)
        () {
          final at = <int, List<LineStyle>>{};
          var col = 0;
          for (final c in cells) {
            for (var b = col + 1; b < col + c.span; b++) {
              at[b] = const [];
            }
            if (c.rules case (final left, final right)?) {
              if (col == 0) at[0] = left;
              at[col + c.span] = right;
            }
            col += c.span;
          }
          return at;
        }(),
    ];
    double rowBottom(int r) =>
        r == rows.length - 1 ? total : baselines[r] + depths[r];
    final boundaries = {
      ...separators.keys,
      for (final at in rowRules) ...at.keys,
    };
    for (final b in boundaries) {
      if (b > columns) continue;
      List<LineStyle> stylesAt(int r) =>
          rowRules[r][b] ?? separators[b] ?? const [];
      final runs = <(double, double, List<LineStyle>)>[];
      if (rows.isEmpty) {
        runs.add((0, total, separators[b] ?? const []));
      }
      var start = 0;
      for (var r = 1; r <= rows.length; r++) {
        if (r < rows.length && _sameRules(stylesAt(r), stylesAt(start))) {
          continue;
        }
        runs.add((
          start == 0 ? 0.0 : rowBottom(start - 1),
          rowBottom(r - 1),
          stylesAt(start),
        ));
        start = r;
      }
      final x0 = boundaryX[b] + (spacerBoxes[b]?.width ?? 0);
      for (final (y1, y2, styles) in runs) {
        var bx = x0;
        for (final style in styles) {
          if (style == LineStyle.solid) {
            items.add(
              RectItem(bx, y1, ruleWidth, y2 - y1, color: ctx.color, info: i),
            );
          } else {
            items.add(
              LineItem(
                bx + ruleWidth / 2,
                y1,
                bx + ruleWidth / 2,
                y2,
                ruleWidth,
                dashed: true,
                color: ctx.color,
                info: i,
              ),
            );
          }
          bx += ruleWidth + doubleRuleSep * s;
        }
      }
    }
    // Horizontal rules.
    for (var b = 0; b <= rows.length; b++) {
      var ly = b == 0 ? 0.0 : baselines[b - 1] + depths[b - 1];
      for (final line in linesAt(b)) {
        ly += line.spaceAbove * s;
        if (line.thickness == 0) {
          ly += line.spaceBelow * s; // \addlinespace: space only
          continue;
        }
        final weight = ruleWidth * line.thickness;
        final x1 = line.fromColumn == null
            ? 0.0
            : colX[(line.fromColumn! - 1).clamp(0, columns - 1)] -
                  before[(line.fromColumn! - 1).clamp(0, columns - 1)];
        final lastCol = line.toColumn == null
            ? columns - 1
            : (line.toColumn! - 1).clamp(0, columns - 1);
        final x2 = line.toColumn == null
            ? totalWidth
            : colX[lastCol] + widths[lastCol] + after[lastCol];
        if (line.style == LineStyle.solid) {
          items.add(
            RectItem(
              x1,
              ly - weight / 2,
              x2 - x1,
              weight,
              color: ctx.color,
              info: i,
            ),
          );
        } else {
          items.add(
            LineItem(
              x1,
              ly,
              x2,
              ly,
              weight,
              dashed: true,
              color: ctx.color,
              info: i,
            ),
          );
        }
        ly += line.spaceBelow * s + doubleRuleSep * s;
      }
    }

    // \bordermatrix: parentheses around the rows and columns after the
    // first (the labels), which are centred on the axis.
    double? borderCentre;
    var borderTop = 0.0, borderBottom = 0.0;
    if (bordered && columns > 1 && rows.length > 1) {
      final top = baselines[1] - heights[1];
      final bottom = baselines.last + depths.last;
      final size = bottom - top;
      final left = _delimiter('(', size, outer, i);
      final right = _delimiter(')', size, outer, i);
      final leftX = colX[1] - before[1] - borderGap;
      final rightX = colX[columns - 1] + widths[columns - 1];
      final middle = (top + bottom) / 2;
      double baselineFor(Box d) => middle + (d.height - d.depth) / 2;
      items
        ..addAll(left.itemsAt(leftX, baselineFor(left)))
        ..addAll(right.itemsAt(rightX, baselineFor(right)));
      borderCentre = middle;
      borderTop = baselineFor(left) - left.height;
      borderBottom = baselineFor(left) + left.depth;
    }

    // Centre on the math axis, or hang from the first baseline; [t] and
    // [b] put the first or last row's baseline on the baseline.
    final axis = outer.c('axisHeight');
    final shift = (hang || n.position == 't') && baselines.isNotEmpty
        ? baselines.first
        : n.position == 'b' && baselines.isNotEmpty
        ? baselines.last
        : (borderCentre ?? total / 2) + axis;
    var box = Box(
      totalWidth,
      math.max(shift, shift - borderTop),
      math.max(total - shift, borderBottom - shift),
      [for (final it in items) it.translate(0, -shift)],
    );

    // Equation numbers for top-level numbered environments; in
    // subequations they share one number and take letters (1a), (1b).
    if (_topLevel.contains(n)) {
      if (n.container == 'subequations') {
        _subequationNumber = ++_equationCounter;
        _subequationLetter = 0;
      }
      for (var r = 0; r < rows.length; r++) {
        final row = n.rows[r];
        Box? label;
        if (row.tag != null) {
          label = _tagBox(row.tag!, ctx);
        } else if (row.numbered) {
          label = _autoNumber(ctx, n);
        }
        if (label != null) {
          _numbers.add(
            EquationNumber(
              label,
              baselines[r] - shift,
              left: row.tag?.left ?? false,
            ),
          );
        }
      }
      _subequationNumber = null;
    }

    // Delimiters.
    if (n.leftDelim != null || n.rightDelim != null) {
      final a = outer.c('axisHeight');
      final delta = math.max(box.height - a, box.depth + a);
      // Around an alignment (empheq): \EmphEqdelimiterfactor 950 and
      // \EmphEqdelimitershortfall 1 pt, so the delimiter covers it.
      final empheq = switch (n.arrayKind) {
        ArrayKind.aligned ||
        ArrayKind.gathered ||
        ArrayKind.equation ||
        ArrayKind.multline => true,
        _ => false,
      };
      final size = empheq
          ? math.max(delta * 2 * 0.95, 2 * delta - 0.1 * outer.scale)
          : math.max(delta * 2 * 0.901, 2 * delta - 0.5 * outer.scale);
      final left = n.leftDelim == null
          ? const Box.empty()
          : _delimiter(n.leftDelim!, size, outer, i);
      final right = n.rightDelim == null
          ? const Box.empty()
          : _delimiter(n.rightDelim!, size, outer, i);
      final nullSpace = Box.kern(0.12 * outer.scale);
      box = Box.hbox([
        if (n.leftDelim == null) nullSpace else left,
        box,
        if (n.rightDelim == null) nullSpace else right,
      ]);
    }
    return box.decorate(color: ctx.color);
  }

  String _defaultAlign(ArrayNode n, int col, List<String> aligns) {
    if (col < aligns.length) return aligns[col];
    switch (n.arrayKind) {
      case ArrayKind.matrix:
        final single = n.columns.whereType<AlignColumn>().firstOrNull;
        return single?.align ?? 'c';
      case ArrayKind.cases:
        return 'l';
      case ArrayKind.aligned:
        if (n.environment.startsWith('eqnarray')) {
          return const ['r', 'c', 'l'][col % 3];
        }
        return col.isEven ? 'r' : 'l';
      case ArrayKind.array:
        return 'c';
      case _:
        return 'c';
    }
  }

  // -------------------------------------------------------------------------
  // Commutative diagrams

  Box _cd(ArrayNode n, LayoutContext outer) {
    final ctx = outer.copyWith(style: MathStyle.text, cramped: false);
    final s = ctx.scale;
    // amscd: arrows at least \minCDarrowwidth (2.5pc = 3em at 10pt), and
    // half an em of space each side of an arrow column.
    const minArrow = 3.0;
    const arrowPad = 0.5;
    // Normalise every row to object/arrow columns: objects at even indices.
    final grid = <List<MathNode?>>[];
    for (final r in n.rows) {
      final vertical = r.cells.any(
        (c) =>
            c is CdArrowNode &&
            (c.direction == 'up' ||
                c.direction == 'down' ||
                c.direction == 'vequals'),
      );
      if (vertical) {
        final arrows = r.cells.whereType<CdArrowNode>().toList();
        grid.add([
          for (var k = 0; k < arrows.length; k++) ...[
            if (k > 0) null,
            arrows[k],
          ],
        ]);
      } else {
        grid.add(r.cells);
      }
    }
    final columns = grid.fold(0, (m, r) => math.max(m, r.length));
    final widths = List<double>.filled(columns, 0);
    final boxes = <List<Box?>>[];
    for (final r in grid) {
      final line = <Box?>[];
      for (var c = 0; c < r.length; c++) {
        final cell = r[c];
        if (cell == null || cell is CdArrowNode) {
          line.add(null);
          continue;
        }
        final b = nodeBox(cell, ctx);
        widths[c] = math.max(widths[c], b.width);
        line.add(b);
      }
      boxes.add(line);
    }
    for (var c = 1; c < columns; c += 2) {
      widths[c] = math.max(widths[c], minArrow * s) + 2 * arrowPad * s;
    }
    // Horizontal arrows may widen their column to fit labels.
    for (final r in grid) {
      for (var c = 0; c < r.length; c++) {
        final cell = r[c];
        if (cell is CdArrowNode &&
            (cell.direction == 'right' ||
                cell.direction == 'left' ||
                cell.direction == 'equals')) {
          final labels = math.max(
            cell.first == null ? 0.0 : nodeBox(cell.first!, ctx.sup).width,
            cell.second == null ? 0.0 : nodeBox(cell.second!, ctx.sub).width,
          );
          widths[c] = math.max(widths[c], labels + (0.7 + 2 * arrowPad) * s);
        }
      }
    }
    final colX = <double>[];
    var x = 0.0;
    for (var c = 0; c < columns; c++) {
      colX.add(x);
      x += widths[c];
    }
    final totalWidth = x;

    final items = <DisplayItem>[];
    var y = 0.0;
    final rowGap = 0.3 * s;
    for (var r = 0; r < grid.length; r++) {
      final line = grid[r];
      final vertical = line.any(
        (c) =>
            c is CdArrowNode &&
            c.direction != 'right' &&
            c.direction != 'left' &&
            c.direction != 'equals',
      );
      var h = 0.84 * s, d = 0.36 * s;
      if (vertical) {
        // Vertical arrows are taller than an object row, as in amscd.
        h = 1.5 * s;
        d = 0.8 * s;
      }
      for (final b in boxes[r]) {
        if (b == null) continue;
        h = math.max(h, b.height);
        d = math.max(d, b.depth);
      }
      final baseline = y + h;
      for (var c = 0; c < line.length; c++) {
        final cell = line[c];
        if (cell is CdArrowNode) {
          final arrow = _cdArrow(
            cell,
            ctx,
            vertical ? h + d : widths[c] - 2 * arrowPad * s,
          );
          final dx = colX[c] + (widths[c] - arrow.width) / 2;
          items.addAll(arrow.itemsAt(dx, baseline));
        } else if (boxes[r][c] != null) {
          final b = boxes[r][c]!;
          items.addAll(
            b.itemsAt(colX[c] + (widths[c] - b.width) / 2, baseline),
          );
        }
      }
      y = baseline + d + rowGap;
    }
    final total = y - rowGap;
    final axis = outer.c('axisHeight');
    final shift = total / 2 + axis;
    return Box(totalWidth, shift, total - shift, [
      for (final it in items) it.translate(0, -shift),
    ]).decorate(color: ctx.color);
  }

  /// A CD arrow of [length]: horizontal arrows span the column, vertical
  /// ones the row.
  Box _cdArrow(CdArrowNode n, LayoutContext ctx, double length) {
    final i = info(n);
    final first = n.first == null ? null : nodeBox(n.first!, ctx.sup);
    final second = n.second == null ? null : nodeBox(n.second!, ctx.sub);
    switch (n.direction) {
      case 'right' || 'left' || 'equals':
        final char = switch (n.direction) {
          'right' => '→',
          'left' => '←',
          _ => '=',
        };
        final arrow = _arrowShape(char, length, ctx, i);
        return _stackArrow(arrow, first, second, ctx);
      case 'up' || 'down' || 'vequals':
        final char = switch (n.direction) {
          'up' => '↑',
          'down' => '↓',
          _ => '‖',
        };
        final g = font.glyph(char.runes.first);
        final arrow = g == 0
            ? const Box.kern(0)
            : stretcher.vertical(g, length * 0.9, ctx.scale, info: i);
        final centred = _centerOnAxis(arrow, ctx).decorate(color: ctx.color);
        final gap = 0.15 * ctx.scale;
        final parts = <Box>[
          if (first != null) ...[
            first.raise(ctx.c('axisHeight') - (first.height - first.depth) / 2),
            Box.kern(gap),
          ],
          centred,
          if (second != null) ...[
            Box.kern(gap),
            second.raise(
              ctx.c('axisHeight') - (second.height - second.depth) / 2,
            ),
          ],
        ];
        final b = Box.hbox(parts);
        // Keep the arrow itself centred in its column.
        final leftWidth = first == null ? 0.0 : first.width + gap;
        final rightWidth = second == null ? 0.0 : second.width + gap;
        final pad = leftWidth - rightWidth;
        if (pad > 0) return Box.hbox([b, Box.kern(pad)]);
        if (pad < 0) return Box.hbox([Box.kern(-pad), b]);
        return b;
      default:
        return const Box.empty();
    }
  }
}

bool _sameRules(List<LineStyle> a, List<LineStyle> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
