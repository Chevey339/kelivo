part of 'nodes.dart';

// ---------------------------------------------------------------------------
// tikz-cd: commutative diagrams

/// An arrow tip of a [DiagramArrow], at its start or end.
enum DiagramTip {
  /// No tip.
  none,

  /// An arrowhead pointing away from the arrow (`->`, the start of `<-`).
  arrow,

  /// Two arrowheads (`two heads`, `->>`).
  twoHeads,

  /// A bar across the line (the start of `mapsto`, `|->`).
  bar,

  /// A hook (`hook`), curling to the arrow's left.
  hook,

  /// A hook curling to the arrow's right (`hook'`).
  hookOpposite,

  /// An arrowhead pointing along the arrow (`tail`, `>->`).
  tail,

  /// A one-sided arrowhead on the arrow's left (`harpoon`).
  harpoon,

  /// A one-sided arrowhead on the arrow's right (`harpoon'`).
  harpoonOpposite,
}

/// How the line of a [DiagramArrow] is drawn.
enum DiagramLine {
  /// A solid line.
  solid,

  /// A dashed line (`dashed`).
  dashed,

  /// A dotted line (`dotted`).
  dotted,
}

/// Where a [DiagramLabel] sits relative to its arrow.
enum DiagramLabelPlacement {
  /// Beside the arrow, on its left (on its right when swapped), as
  /// TikZ's `auto` places labels.
  auto,

  /// On the arrow, which is broken around it (`description`).
  description,

  /// Centred on the arrow, which is not broken (`marking`, and every
  /// label of a `phantom` arrow).
  center,

  /// Above the point (`above`).
  above,

  /// Below the point (`below`).
  below,

  /// Left of the point (`left`).
  left,

  /// Right of the point (`right`).
  right,
}

/// A label on a [DiagramArrow]: `"f"`, `"f"'`, `"f" near start`.
final class DiagramLabel {
  /// Creates a label.
  const DiagramLabel(
    this.body, {
    this.options = const [],
    this.swap = false,
    this.position = 0.5,
    this.placement = DiagramLabelPlacement.auto,
    this.color,
  });

  /// The label, laid out as math (in script style).
  final MathNode body;

  /// The options after the closing quote, as written (`'` for a swap),
  /// for writing the label back.
  final List<String> options;

  /// On the arrow's right instead of its left (`'`, `swap`).
  final bool swap;

  /// Where along the arrow, from 0 (start) to 1 (end): `near start` is
  /// 0.25, `near end` 0.75.
  final double position;

  /// How it is placed.
  final DiagramLabelPlacement placement;

  /// Its colour, or null for the arrow's.
  final LatexColor? color;
}

/// An arrow of a [DiagramNode]: tikz-cd's `\arrow[options]` (or `\ar`).
final class DiagramArrow {
  /// Creates an arrow.
  const DiagramArrow(
    this.span, {
    required this.row,
    required this.column,
    required this.fromRow,
    required this.fromColumn,
    required this.toRow,
    required this.toColumn,
    this.direction = '',
    this.labels = const [],
    this.options = const [],
    this.head = DiagramTip.arrow,
    this.tail = DiagramTip.none,
    this.doubleLine = false,
    this.line = DiagramLine.solid,
    this.drawn = true,
    this.bend = 0,
    this.shift,
    this.crossingOver = false,
    this.color,
  });

  /// The `\arrow` command and its arguments.
  final SourceSpan span;

  /// The cell the arrow was written in (0-based).
  final int row, column;

  /// The cell it starts from: its own cell unless `from=` says otherwise.
  final int fromRow, fromColumn;

  /// The cell it ends at.
  final int toRow, toColumn;

  /// The direction as written (`r`, `dr`, `rr`), or empty when `to=` gives
  /// the target.
  final String direction;

  /// Labels, in order.
  final List<DiagramLabel> labels;

  /// The other options, as written and in order (`hook`, `bend left=20`,
  /// `dashed`): written back by toLatex; layout reads the fields below.
  final List<String> options;

  /// The tip at the end.
  final DiagramTip head;

  /// The tip at the start.
  final DiagramTip tail;

  /// Drawn as a double line (`Rightarrow`, `equal`).
  final bool doubleLine;

  /// Solid, dashed or dotted.
  final DiagramLine line;

  /// False for `phantom` and `draw=none`: only the labels show.
  final bool drawn;

  /// `bend left` (positive) or `bend right` (negative), in degrees.
  final double bend;

  /// `shift left` (positive) or `shift right` (negative), or null.
  final Dimension? shift;

  /// `crossing over`: arrows drawn before this one are broken where it
  /// crosses them.
  final bool crossingOver;

  /// The arrow's colour, or null for the diagram's.
  final LatexColor? color;

  /// Rows down from [fromRow] to [toRow].
  int get rowOffset => toRow - fromRow;

  /// Columns right from [fromColumn] to [toColumn].
  int get columnOffset => toColumn - fromColumn;

  /// The Unicode arrow closest to this one (`→`, `⇒`, `↘`, `↦`, `↪`),
  /// for text outputs; empty for a `phantom` arrow.
  String get symbol {
    if (!drawn) return '';
    final dx = columnOffset.sign, dy = rowOffset.sign;
    // Index: right, left, down, up, down-right, down-left, up-right,
    // up-left.
    final i = switch ((dx, dy)) {
      (1, 0) => 0,
      (-1, 0) => 1,
      (0, 1) => 2,
      (0, -1) => 3,
      (1, 1) => 4,
      (-1, 1) => 5,
      (1, -1) => 6,
      (-1, -1) => 7,
      _ => 0,
    };
    final forward = head != DiagramTip.none && head != DiagramTip.bar;
    final backward = tail == DiagramTip.arrow || tail == DiagramTip.twoHeads;
    if (i == 0 && !doubleLine && forward && !backward) {
      final special = switch (tail) {
        DiagramTip.bar => '↦',
        DiagramTip.hook => '↪',
        DiagramTip.hookOpposite => '↪',
        DiagramTip.tail => '↣',
        _ => null,
      };
      if (special != null) return special;
      if (head == DiagramTip.twoHeads) return '↠';
      if (line != DiagramLine.solid) return '⇢';
    }
    const single = ['→', '←', '↓', '↑', '↘', '↙', '↗', '↖'];
    const double = ['⇒', '⇐', '⇓', '⇑', '⇘', '⇙', '⇗', '⇖'];
    const both = ['↔', '↔', '↕', '↕', '⤡', '⤢', '⤢', '⤡'];
    const plain = ['—', '—', '|', '|', '╲', '╱', '╱', '╲'];
    const equal = ['=', '=', '‖', '‖', '╲', '╱', '╱', '╲'];
    final reversed = const [1, 0, 3, 2, 7, 6, 5, 4][i];
    if (forward && backward) return doubleLine ? '⇔⇔⇕⇕⇔⇔⇔⇔'[i] : both[i];
    if (forward) return (doubleLine ? double : single)[i];
    if (backward) return (doubleLine ? double : single)[reversed];
    return (doubleLine ? equal : plain)[i];
  }
}

/// tikz-cd's `tikzcd` environment: a grid of objects and the arrows
/// between them.
final class DiagramNode extends MathNode {
  /// Creates a diagram.
  const DiagramNode(
    super.span,
    this.rows, {
    this.arrows = const [],
    this.options = const [],
    this.rowSep,
    this.columnSep,
    this.rowSepBetweenOrigins = false,
    this.columnSepBetweenOrigins = false,
    this.incomplete = false,
  });

  /// The cells, row by row.
  final List<List<MathNode>> rows;

  /// The arrows, in the order they were written.
  final List<DiagramArrow> arrows;

  /// The environment's options as written (`row sep=large`), for writing
  /// them back.
  final List<String> options;

  /// Space between rows (`row sep`), or null for tikz-cd's `normal`.
  final Dimension? rowSep;

  /// Space between columns (`column sep`), or null for `normal`.
  final Dimension? columnSep;

  /// [rowSep] is the distance between row baselines, not between rows
  /// (`row sep={2em,between origins}`).
  final bool rowSepBetweenOrigins;

  /// [columnSep] is the distance between column centres.
  final bool columnSepBetweenOrigins;

  /// `\end{tikzcd}` was missing at the end of input.
  final bool incomplete;

  /// Number of columns: the longest row.
  int get columnCount => rows.fold(0, (m, r) => r.length > m ? r.length : m);

  @override
  String get kind => 'tikzcd';

  @override
  Map<String, Object?> get props => {
    'options': options.isEmpty ? null : options.join(', '),
    'incomplete': incomplete,
  };

  @override
  List<(String, MathNode?)> get slots => [
    for (var r = 0; r < rows.length; r++)
      for (var c = 0; c < rows[r].length; c++) ('r${r}c$c', rows[r][c]),
    for (var a = 0; a < arrows.length; a++)
      for (var l = 0; l < arrows[a].labels.length; l++)
        ('a${a}l$l', arrows[a].labels[l].body),
  ];

  @override
  void _dump(StringBuffer b) {
    b.write('(tikzcd');
    MathNode._dumpProps(b, props);
    for (final row in rows) {
      b.write(' (tr');
      for (final cell in row) {
        b.write(' ');
        cell._dump(b);
      }
      b.write(')');
    }
    for (final a in arrows) {
      b.write(
        ' (arrow from=${a.fromRow},${a.fromColumn} to=${a.toRow},${a.toColumn}',
      );
      if (a.options.isNotEmpty) {
        b.write(' opts=${MathNode._quote(a.options.join(', '))}');
      }
      for (final l in a.labels) {
        b.write(' label');
        if (l.options.isNotEmpty) {
          b.write('[${l.options.join(', ')}]');
        }
        b.write(':');
        l.body._dump(b);
      }
      b.write(')');
    }
    b.write(')');
  }
}

// ---------------------------------------------------------------------------
// bussproofs: proof trees

/// How the line of a [ProofStep] is drawn.
enum ProofRule {
  /// One line (`\singleLine`).
  single,

  /// Two lines (`\doubleLine`).
  double,

  /// No line (`\noLine`).
  none,
}

/// One inference of a [ProofTreeNode] (an axiom when it has no premises):
/// `\AxiomC{…}`, `\UnaryInfC{…}`, `\BinaryInfC{…}`…
final class ProofStep {
  /// Creates an inference.
  const ProofStep(
    this.span,
    this.command,
    this.conclusion, {
    this.premises = const [],
    this.beforeCenter,
    this.leftLabel,
    this.rightLabel,
    this.rule = ProofRule.single,
    this.ruleStyle = DiagramLine.solid,
  });

  /// The command and its argument.
  final SourceSpan span;

  /// The command as written (`\AxiomC`, `\UIC`, `\BinaryInf`).
  final String command;

  /// What is inferred: text (with math in `$…$`) for the `C` forms; for
  /// the `$…$` forms, the math after `\fCenter` (all of it when there is
  /// no `\fCenter`).
  final MathNode conclusion;

  /// The `$…$` forms: the math before `\fCenter`, or null. Premises and
  /// conclusion line up on their `\fCenter`s.
  final MathNode? beforeCenter;

  /// The premises, left to right (none for an axiom).
  final List<ProofStep> premises;

  /// `\LeftLabel{…}` (text).
  final MathNode? leftLabel;

  /// `\RightLabel{…}` (text).
  final MathNode? rightLabel;

  /// Single, double or no line.
  final ProofRule rule;

  /// Solid, dashed or dotted line.
  final DiagramLine ruleStyle;

  /// Whether this is an axiom (`\AxiomC`, `\Axiom`): a formula with no line.
  bool get isAxiom =>
      const {r'\AxiomC', r'\AXC', r'\Axiom', r'\AX'}.contains(command);

  /// Whether the formula is math (the `$…$` forms), not text.
  bool get isMath => !command.endsWith('C');
}

/// bussproofs' `prooftree` environment: inference rules stacked into a
/// tree, the conclusion at the bottom.
final class ProofTreeNode extends MathNode {
  /// Creates a proof tree.
  const ProofTreeNode(
    super.span,
    this.roots, {
    this.rootAtTop = false,
    this.incomplete = false,
  });

  /// The finished trees; one in a well-formed proof.
  final List<ProofStep> roots;

  /// `\rootAtTop`: the tree grows downwards.
  final bool rootAtTop;

  /// `\end{prooftree}` was missing at the end of input.
  final bool incomplete;

  @override
  String get kind => 'prooftree';

  @override
  Map<String, Object?> get props => {
    'rootAtTop': rootAtTop,
    'incomplete': incomplete,
  };

  /// Every step, premises before their conclusion (the order written).
  Iterable<ProofStep> get steps sync* {
    Iterable<ProofStep> walk(ProofStep s) sync* {
      for (final p in s.premises) {
        yield* walk(p);
      }
      yield s;
    }

    for (final r in roots) {
      yield* walk(r);
    }
  }

  @override
  List<(String, MathNode?)> get slots => [
    for (final (i, s) in steps.indexed) ...[
      ('s${i}left', s.leftLabel),
      ('s${i}before', s.beforeCenter),
      ('s$i', s.conclusion),
      ('s${i}right', s.rightLabel),
    ],
  ];

  @override
  void _dump(StringBuffer b) {
    void step(ProofStep s) {
      b.write(' (infer cmd=${MathNode._quote(s.command)}');
      if (s.rule != ProofRule.single) b.write(' rule=${s.rule.name}');
      if (s.ruleStyle != DiagramLine.solid) {
        b.write(' style=${s.ruleStyle.name}');
      }
      for (final p in s.premises) {
        step(p);
      }
      if (s.leftLabel != null) {
        b.write(' left:');
        s.leftLabel!._dump(b);
      }
      if (s.beforeCenter != null) {
        b.write(' before:');
        s.beforeCenter!._dump(b);
      }
      b.write(' ');
      s.conclusion._dump(b);
      if (s.rightLabel != null) {
        b.write(' right:');
        s.rightLabel!._dump(b);
      }
      b.write(')');
    }

    b.write('(prooftree');
    MathNode._dumpProps(b, props);
    roots.forEach(step);
    b.write(')');
  }
}
