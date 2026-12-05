import 'dart:math' as math;

import 'package:characters/characters.dart';

import '../ast/nodes.dart';
import '../ast/values.dart';
import '../font/math_font.dart';
import '../font/path.dart';
import '../parser/result.dart';
import '../source/span.dart';
import '../symbols/accents.dart' show extensibleArrowChars;
import '../symbols/symbols.dart' show atomForCharacter;
import 'alphabets.dart';
import 'box.dart';
import 'context.dart';
import 'dingbats.dart';
import 'items.dart';
import 'linebreak.dart';
import 'options.dart';
import 'shaper.dart';
import 'stretchy.dart';

part 'arrays.dart';
part 'breaking.dart';
part 'diagrams.dart';
part 'enclose.dart';
part 'hyphenation.dart';
part 'hyphenation_data.dart';
part 'structures.dart';
part 'substitutes.dart';
part 'synthetic.dart';
part 'text_layout.dart';

/// An equation number placed by the renderer at the margin.
final class EquationNumber {
  /// Creates an equation number.
  const EquationNumber(this.box, this.baseline, {this.left = false});

  /// Asked for at the left margin (plain TeX's `\leqno`), whatever the
  /// renderer's default side.
  final bool left;

  /// The number, e.g. `(3)`.
  final Box box;

  /// Its baseline, relative to the formula's baseline (y down).
  final double baseline;
}

/// A laid-out formula.
final class MathLayout {
  /// Creates a layout.
  const MathLayout(
    this.box, {
    this.equationNumbers = const [],
    this.rtl = false,
    this.lineCount = 1,
    this.breakPoints = const [],
    this.lineSpans = const [],
  });

  /// The formula. Lengths are in em of the base font size.
  final Box box;

  /// Equation numbers to place at the right (or left, with `leqno`)
  /// margin of display equations.
  final List<EquationNumber> equationNumbers;

  /// Laid out right to left: renderers put equation numbers on the left
  /// (on the right with `leqno`).
  final bool rtl;

  /// Number of lines after line breaking.
  final int lineCount;

  /// Whether the formula puts its equation numbers at the left margin
  /// (`\leqno`), as a renderer's `leqno` option does for all.
  bool get leqno => equationNumbers.any((n) => n.left);

  /// Where the formula could break (x in em on its single line), when
  /// [LayoutOptions.recordBreakPoints] asked for them.
  final List<double> breakPoints;

  /// The source each line covers, after line breaking (empty when the
  /// formula was not broken).
  final List<SourceSpan> lineSpans;

  /// Width.
  double get width => box.width;

  /// Height above the baseline.
  double get height => box.height;

  /// Depth below the baseline.
  double get depth => box.depth;

  /// Items to paint.
  List<DisplayItem> get items => box.items;
}

/// Lays out a parsed formula.
///
/// [font] defaults to the bundled Latin Modern Math; [shaper] measures text
/// runs and defaults to a [FallbackTextShaper] over [font].
///
/// Symbols the math [font] lacks are taken from [fallbackFonts] (in
/// order), then from the bundled STIX Two Math ([MathFont.stixTwo]), then
/// shaped as text, or drawn as a missing-glyph box
/// ([LayoutOptions.missingGlyphs]).
MathLayout layoutFormula(
  ParseResult result, {
  LayoutOptions options = const LayoutOptions(),
  MathFont? font,
  TextShaper? shaper,
  List<MathFont> fallbackFonts = const [],
}) {
  final f = font ?? MathFont.latinModern;
  return (_Engine(
    result,
    options,
    f,
    shaper ?? FallbackTextShaper(f),
    fallbackFonts,
  )..listWidth = options.maxWidth).run();
}

/// A formula laid out once, ready to be broken to any width: [layoutAt]
/// re-runs only the line breaker (a widget resizing, a window dragged).
final class PreparedFormula {
  PreparedFormula._(this._engine);

  final _Engine _engine;
  final Map<double?, MathLayout> _byWidth = {};

  /// The layout at [maxWidth] em (null: unbounded).
  MathLayout layoutAt(double? maxWidth) {
    final hit = _byWidth[maxWidth];
    if (hit != null) return hit;
    if (_byWidth.length > 16) _byWidth.remove(_byWidth.keys.first);
    return _byWidth[maxWidth] = _engine.layoutAt(maxWidth);
  }
}

/// Prepares [result] for layout at several widths (see [PreparedFormula]);
/// [LayoutOptions.maxWidth] is ignored in favour of `layoutAt`'s width.
PreparedFormula prepareFormula(
  ParseResult result, {
  LayoutOptions options = const LayoutOptions(),
  MathFont? font,
  TextShaper? shaper,
  List<MathFont> fallbackFonts = const [],
}) {
  final f = font ?? MathFont.latinModern;
  return PreparedFormula._(
    _Engine(result, options, f, shaper ?? FallbackTextShaper(f), fallbackFonts),
  );
}

/// Splits an inline formula into pieces at its TeX break points (after
/// binary operators and relations, at `\allowbreak`, at spaces in
/// `\text`), for placing in a wrapping paragraph one piece at a time.
///
/// With [maxWidth] (the paragraph's line width, in em) the pieces are
/// weighed as TeX weighs breaks: they always end at relations, at `+`,
/// `−` and the other operators only within a piece wider than half the
/// line, and inside brackets only within one wider than the line.
List<MathLayout> layoutFormulaSegments(
  ParseResult result, {
  LayoutOptions options = const LayoutOptions(),
  MathFont? font,
  TextShaper? shaper,
  List<MathFont> fallbackFonts = const [],
  double? maxWidth,
}) {
  final f = font ?? MathFont.latinModern;
  return _Engine(
    result,
    options,
    f,
    shaper ?? FallbackTextShaper(f),
    fallbackFonts,
  ).segments(maxWidth: maxWidth);
}

// ---------------------------------------------------------------------------

/// A piece of a row: an atom (with a TeX class) or glue between atoms.
sealed class _Piece {
  const _Piece(this.box);
  final Box box;
}

final class _Atom extends _Piece {
  _Atom(super.box, this.type, this.ctx, {this.isChar = false});
  AtomType type;
  final LayoutContext ctx;

  /// A single character: its italic correction is added after it.
  final bool isChar;

  /// Extra cost of breaking at this atom.
  int breakCost = 0;

  /// The character of a one-symbol atom (`+`, `\times`), for ranking
  /// break points.
  String? symbol;

  /// +1 for an opening bracket, -1 for a closing one: breaking inside a
  /// pair of brackets is a last resort.
  int bracket = 0;

  /// Re-lays the atom to fit a width, when it can (a long fraction).
  Box Function(double width)? fit;

  /// Words of one right-to-left text run share an id: on each line they
  /// are laid out right to left.
  int? rtlRun;
}

final class _Glue extends _Piece {
  const _Glue(super.box, {this.breakPenalty, this.rtlRun});

  /// When set, a line may break here (the glue then disappears).
  final int? breakPenalty;

  /// See [_Atom.rtlRun].
  final int? rtlRun;
}

/// An explicit break penalty (`\allowbreak`, `\nobreak`, `\penalty`).
final class _Break extends _Piece {
  const _Break(this.penalty, {this.preBreak}) : super(const Box.empty());
  final int penalty;

  /// Drawn at the end of the line when it breaks here (a hyphen).
  final Box? preBreak;
}

/// TeX inter-atom spacing (TeXbook chapter 18). Rows: left atom; columns:
/// right atom, in [AtomType] order. 1 = thin, 2 = medium, 3 = thick;
/// negative values apply only in display and text styles.
const List<List<int>> _spacing = [
  //  ord op bin rel open close punct inner
  [0, 1, -2, -3, 0, 0, 0, -1], // ord
  [1, 1, 0, -3, 0, 0, 0, -1], // op
  [-2, -2, 0, 0, -2, 0, 0, -2], // bin
  [-3, -3, 0, 0, -3, 0, 0, -3], // rel
  [0, 0, 0, 0, 0, 0, 0, 0], // open
  [0, 1, -2, -3, 0, 0, 0, -1], // close
  [-1, -1, 0, -1, -1, -1, -1, -1], // punct
  [-1, 1, -2, -3, -1, 0, -1, -1], // inner
];

final class _Engine {
  _Engine(
    this.result,
    this.options,
    this.font,
    this.shaper, [
    this.fallbackFonts = const [],
  ]) : stretcher = Stretcher(font);

  /// Math fonts tried, in order, for symbols [font] lacks.
  final List<MathFont> fallbackFonts;

  final ParseResult result;
  final LayoutOptions options;
  final MathFont font;
  final TextShaper shaper;
  final Stretcher stretcher;
  int _equationCounter = 0;
  final List<EquationNumber> _numbers = [];

  ItemInfo info(MathNode node) => ItemInfo.deferred(
    span: node.span,
    nodeId: () {
      try {
        return result.idOf(node);
      } on ArgumentError {
        return null;
      }
    },
  );

  MathLayout run() => layoutAt(options.maxWidth);

  /// The `\vspace` in [nodes] (through rows, text groups, fonts), in em.
  double _vspaceIn(Iterable<MathNode> nodes) {
    var em = 0.0;
    for (final n in nodes) {
      switch (n) {
        case SpaceNode(command: r'\vspace', :final width?):
          em += _ctx.length(width) / _ctx.scale;
        case RowNode(:final nodes):
          em += _vspaceIn(nodes);
        case TextGroupNode(:final body):
          em += _vspaceIn(body.nodes);
        case FontNode(:final body) || ColorNode(:final body):
          em += _vspaceIn([body]);
        default:
          break;
      }
    }
    return em;
  }

  /// The width lists (`itemize`, `enumerate`) wrap their items to; null
  /// leaves items on one line. A nested list wraps to its item's width.
  double? listWidth;

  /// Whether paragraph text may be hyphenated (justified paragraphs).
  bool _hyphenating = false;

  /// The cost of breaking a line at a hyphen: more than at a space.
  static const _hyphenPenalty = 300;

  /// How many lists' items are being laid out: a list inside one hangs
  /// from its first line, as LaTeX's do.
  int _listNesting = 0;

  /// Whether the formula holds a list anywhere.
  late final bool _hasList = _containsList(result.root);

  static bool _containsList(MathNode n) =>
      (n is ArrayNode &&
          const {
            'itemize',
            'enumerate',
            'description',
            'proof',
          }.contains(n.environment)) ||
      n.slots.any((s) => s.$2 != null && _containsList(s.$2!));

  // Laid out once, reused for every width ([layoutAt]).
  late final LayoutContext _ctx = LayoutContext(
    font: font,
    style: options.displayMode ? MathStyle.display : MathStyle.text,
  );
  late final List<List<MathNode>> _lines;
  late final MathLayout _unbroken = _layoutUnbroken();
  late final double _naturalWidth;

  MathLayout _layoutUnbroken() {
    _equationCounter = options.firstEquationNumber - 1;
    final ctx = _ctx;
    final lines = <List<MathNode>>[[]];
    final gaps = <Dimension?>[];
    for (final n in result.root.nodes) {
      if (n is LineBreakNode) {
        // \vspace on the line adds to the gap below it.
        final extra = _vspaceIn(lines.last);
        lines.add([]);
        gaps.add(
          extra == 0
              ? n.gap
              : Dimension(
                  (n.gap == null ? 0 : ctx.length(n.gap!) / ctx.scale) + extra,
                  LengthUnit.em,
                ),
        );
      } else {
        lines.last.add(n);
      }
    }
    _lines = lines;
    final boxes = <Box>[];
    for (final line in lines) {
      boxes.add(_rowWithNumbers(line, ctx));
    }
    var box = boxes.first;
    if (boxes.length > 1) box = _stackLines(boxes, gaps, ctx);
    // \vspace on the last line: space after the formula.
    final after = _vspaceIn(lines.last);
    if (after > 0) box = box.withSize(depth: box.depth + after * ctx.scale);

    final tag = result.tag;
    if (tag != null) {
      final label = _tagBox(tag, ctx);
      _numbers.add(EquationNumber(label, 0, left: tag.left));
    }
    _naturalWidth = box.width;
    final rtl = options.mathDirection == MathDirection.rtl;
    if (rtl) box = _mirror(box);
    return MathLayout(
      box,
      equationNumbers: List.unmodifiable(_numbers),
      rtl: rtl,
      breakPoints: options.recordBreakPoints && lines.length == 1 && !rtl
          ? _breakPoints(lines.single, ctx)
          : const [],
    );
  }

  /// The layout at [maxWidth] em (null: unbounded). The formula is laid
  /// out once; a new width only re-runs the line breaker.
  MathLayout layoutAt(double? maxWidth) {
    final unbroken = _unbroken;
    // A list too wide is laid out again, its items wrapped to the width.
    if (maxWidth != null &&
        listWidth == null &&
        _hasList &&
        _naturalWidth > maxWidth) {
      return (_Engine(
        result,
        options,
        font,
        shaper,
        fallbackFonts,
      )..listWidth = maxWidth).layoutAt(maxWidth);
    }
    // Break only when the formula does not fit as it is.
    if (maxWidth != null &&
        _policy != LineBreaking.none &&
        _naturalWidth > maxWidth) {
      return _runBroken(_lines, _ctx, maxWidth);
    }
    return unbroken;
  }

  /// The x positions after chunks where the policy allows a break.
  List<double> _breakPoints(List<MathNode> nodes, LayoutContext ctx) {
    final numbers = List.of(_numbers);
    final counter = _equationCounter;
    _breakingNow = true;
    try {
      final pieces = <_Piece>[];
      _rowPieces(nodes, ctx, pieces);
      final chunks = _chunks(pieces, ctx, _policy);
      final out = <double>[];
      var x = 0.0;
      for (var i = 0; i < chunks.length - 1; i++) {
        x += chunks[i].box.width;
        final p = chunks[i].breakAfter;
        if (p != null && p < 10000) out.add(x);
      }
      return out;
    } finally {
      _breakingNow = false;
      // Laying out again must not number equations twice.
      _numbers
        ..clear()
        ..addAll(numbers);
      _equationCounter = counter;
    }
  }

  /// Break-ready chunks of each forced line and the equation numbers they
  /// produced, computed on the first broken layout and reused.
  List<List<_Chunk>>? _brokenChunks;
  List<EquationNumber> _brokenNumbers = const [];

  /// Lays out with line breaking to fit [maxWidth].
  MathLayout _runBroken(
    List<List<MathNode>> forced,
    LayoutContext ctx,
    double maxWidth,
  ) {
    if (_brokenChunks == null) {
      _numbers.clear();
      _equationCounter = options.firstEquationNumber - 1;
      _breakingNow = true;
      try {
        _brokenChunks = [for (final nodes in forced) _lineChunks(nodes, ctx)];
      } finally {
        _breakingNow = false;
      }
      _brokenNumbers = List.of(_numbers);
    }
    _numbers
      ..clear()
      ..addAll(_brokenNumbers);
    final all = <Box>[
      for (final chunks in _brokenChunks!)
        ..._breakLines(chunks, maxWidth, ctx),
    ];
    final (box0, lastBaseline) = _stackBroken(all, ctx);
    var box = box0;
    final tag = result.tag;
    if (tag != null) {
      _numbers.add(
        EquationNumber(_tagBox(tag, ctx), lastBaseline, left: tag.left),
      );
    }
    final rtl = options.mathDirection == MathDirection.rtl;
    if (rtl) box = _mirror(box);
    return MathLayout(
      box,
      equationNumbers: List.unmodifiable(_numbers),
      rtl: rtl,
      lineCount: all.length,
      lineSpans: [for (final line in all) _spanOf(line)],
    );
  }

  /// The source a line's items come from. Items that carry a whole
  /// group's span (a `\left…\right` delimiter, a fraction bar) are
  /// ignored when the group's own content is there to say which part of it
  /// the line holds.
  static SourceSpan _spanOf(Box line) {
    final spans = <SourceSpan>{
      for (final item in line.items)
        if (item.info.span case final s? when !s.isEmpty) s,
    }.toList();
    bool encloses(SourceSpan a) => spans.any(
      (b) =>
          b != a &&
          b.start >= a.start &&
          b.end <= a.end &&
          (b.end - b.start) < (a.end - a.start),
    );
    final leaves = spans.where((s) => !encloses(s)).toList();
    final use = leaves.isEmpty ? spans : leaves;
    if (use.isEmpty) return const SourceSpan(0, 0);
    var start = use.first.start, end = use.first.end;
    for (final s in use) {
      if (s.start < start) start = s.start;
      if (s.end > end) end = s.end;
    }
    return SourceSpan(start, end);
  }

  List<_Chunk> _lineChunks(List<MathNode> nodes, LayoutContext ctx) {
    _topLevel = _topLevelArrays(nodes);
    try {
      final pieces = <_Piece>[];
      _rowPieces(nodes, ctx, pieces);
      return _chunks(pieces, ctx, _policy);
    } finally {
      _topLevel = const {};
    }
  }

  /// Splits an inline formula into pieces at its TeX break points, so a
  /// paragraph can wrap it along with the surrounding text. Each piece
  /// keeps the spacing that follows it.
  List<MathLayout> segments({double? maxWidth}) {
    final ctx = LayoutContext(
      font: font,
      style: options.displayMode ? MathStyle.display : MathStyle.text,
    );
    _breakingNow = true;
    _segmentsMode = true;
    final pieces = <_Piece>[];
    try {
      _rowPieces(
        [
          for (final n in result.root.nodes)
            if (n is! LineBreakNode) n,
        ],
        ctx,
        pieces,
      );
    } finally {
      _breakingNow = false;
      _segmentsMode = false;
    }
    final chunks = _chunks(pieces, ctx, LineBreaking.tex);
    if (chunks.isEmpty) return [const MathLayout(Box.empty())];
    // The paragraph may break between any two pieces and cannot weigh
    // them, so pieces end only at breaks outside brackets — and inside a
    // bracketed group only when the group alone is wide, a level at a
    // time.
    double width(int a, int b) {
      var w = 0.0;
      for (var i = a; i <= b; i++) {
        w += chunks[i].box.width;
      }
      return w;
    }

    var ranges = [(0, chunks.length - 1)];
    // Without a width: at operators and commas outside brackets; then, in
    // pieces still wide, between bracket groups and a level of brackets
    // deeper at a time. With one: at relations, then at operators in
    // pieces wider than half the line, then deeper in pieces wider than
    // the line.
    final w = maxWidth;
    final levels = w == null
        ? [
            (_Cost.juxtaposition, 0.0),
            (_Cost.depth, 10 * ctx.scale),
            (2 * _Cost.depth, 10 * ctx.scale),
            (3 * _Cost.depth, 10 * ctx.scale),
          ]
        : [
            (_Cost.relation + 1, 0.0),
            (_Cost.multiplicative + 1, 0.5 * w * ctx.scale),
            (_Cost.juxtaposition, 0.75 * w * ctx.scale),
            (_Cost.depth, w * ctx.scale),
            (2 * _Cost.depth, w * ctx.scale),
            (3 * _Cost.depth, w * ctx.scale),
          ];
    for (final (limit, threshold) in levels) {
      final next = <(int, int)>[];
      for (final (a, b) in ranges) {
        if (width(a, b) <= threshold) {
          next.add((a, b));
          continue;
        }
        var start = a;
        for (var i = a; i < b; i++) {
          final p = chunks[i].breakAfter;
          if (p != null && p < limit) {
            next.add((start, i));
            start = i + 1;
          }
        }
        next.add((start, b));
      }
      ranges = next;
    }
    return [
      for (final (a, b) in ranges)
        MathLayout(Box.hbox([for (var i = a; i <= b; i++) chunks[i].box])),
    ];
  }

  bool _breakingNow = false;
  bool _segmentsMode = false;
  int _nesting = 0;
  int _rtlRuns = 0;

  /// Lays out a top-level line; environments directly on it may add
  /// equation numbers.
  Box _rowWithNumbers(List<MathNode> nodes, LayoutContext ctx) {
    _topLevel = _topLevelArrays(nodes);
    try {
      return row(nodes, ctx);
    } finally {
      _topLevel = const {};
    }
  }

  Set<ArrayNode> _topLevel = const {};

  /// Environments directly on a top-level line, also inside unbraced rows
  /// (`numcases` is its left-hand side and its cases).
  static Set<ArrayNode> _topLevelArrays(List<MathNode> nodes) => {
    for (final n in nodes)
      if (n is ArrayNode)
        n
      else if (n is RowNode && !n.braced)
        ..._topLevelArrays(n.nodes)
      // empheq's box: the numbers stay outside it.
      else if (n is EncloseNode)
        ..._topLevelArrays([n.body])
      // empheq's delimiters around an inner box.
      else if (n is LeftRightNode)
        ..._topLevelArrays(n.body.nodes),
  };

  Box _stackLines(List<Box> lines, List<Dimension?> gaps, LayoutContext ctx) {
    const baselineSkip = 1.2;
    const lineSkip = 0.1;
    final children = <(Box, double, double)>[];
    var y = 0.0;
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) {
        final prev = lines[i - 1];
        final extra = gaps[i - 1] == null ? 0.0 : ctx.length(gaps[i - 1]!);
        var skip = baselineSkip * ctx.scale;
        if (skip - prev.depth - lines[i].height < 0) {
          skip = prev.depth + lines[i].height + lineSkip;
        }
        y += skip + extra;
      }
      children.add((lines[i], y, 0));
    }
    return Box.vbox(children);
  }

  // -------------------------------------------------------------------------
  // Rows

  /// Lays out [nodes] as one row with TeX spacing.
  Box row(List<MathNode> nodes, LayoutContext ctx) {
    _nesting++;
    try {
      final pieces = <_Piece>[];
      _rowPieces(nodes, ctx, pieces);
      return _assemble(pieces, ctx);
    } finally {
      _nesting--;
    }
  }

  /// Pieces of a list of nodes; runs of digits become one number.
  void _rowPieces(List<MathNode> nodes, LayoutContext ctx, List<_Piece> out) {
    var i = 0;
    while (i < nodes.length) {
      final end = ctx.textMode ? i : _numberEnd(nodes, i);
      if (end > i) {
        out.add(
          _Atom(
            _number(nodes.sublist(i, end).cast<SymbolNode>(), ctx),
            AtomType.ord,
            ctx,
          ),
        );
        i = end;
        continue;
      }
      final n = nodes[i];
      if (!ctx.textMode && n is SymbolNode && n.command == null) {
        final c = n.text.isEmpty ? 0 : n.text.codeUnitAt(0);
        // A word in a script whose letters join or reorder: one text run.
        if (c >= 0x0590) {
          final wordEnd = _wordEnd(nodes, i);
          if (wordEnd > i) {
            i = _word(nodes, i, wordEnd, ctx, out);
            continue;
          }
        }
        // Typed √, ∛, ∜ before an operand: a radical over it, as
        // unicode-math reads them.
        if (c >= 0x221A && c <= 0x221C && i + 1 < nodes.length) {
          final radical = _typedRadical(n, nodes[i + 1]);
          if (radical != null) {
            _pieces(radical, ctx, out);
            i += 2;
            continue;
          }
        }
      }
      _pieces(n, ctx, out);
      i++;
    }
  }

  /// The script of [n] when it is a plain character of a script whose
  /// words are shaped whole ([_scriptOf]), else 0.
  static int _wordScript(MathNode n) {
    if (n is! SymbolNode || n.command != null || n.text.isEmpty) return 0;
    return _scriptOf(n.text.runes.first);
  }

  /// The end of a word starting at [i]: characters of one script whose
  /// words are shaped whole. Returns [i] when there is none.
  static int _wordEnd(List<MathNode> nodes, int i) {
    final script = _wordScript(nodes[i]);
    if (script == 0) return i;
    var j = i + 1;
    while (j < nodes.length && _wordScript(nodes[j]) == script) {
      j++;
    }
    return j;
  }

  /// Adds the word in [nodes] from [i] to [end] as one text run, the
  /// text engine shaping it whole (Arabic letters joined, Indic vowel
  /// signs and conjuncts formed); returns where to go on. A script on
  /// the word's last letter (`গতি^2`) goes on the whole word.
  int _word(
    List<MathNode> nodes,
    int i,
    int end,
    LayoutContext ctx,
    List<_Piece> out,
  ) {
    final word = nodes.sublist(i, end).cast<SymbolNode>();
    if (end < nodes.length) {
      final next = nodes[end];
      if (next is ScriptsNode &&
          next.preSub == null &&
          next.preSup == null &&
          _wordScript(next.base ?? next) == _wordScript(word.first)) {
        _pieces(
          ScriptsNode(
            word.first.span.cover(next.span),
            base: RowNode(word.first.span.cover(next.base!.span), [
              ...word,
              next.base!,
            ]),
            sub: next.sub,
            sup: next.sup,
          ),
          ctx,
          out,
        );
        return end + 1;
      }
    }
    final span = word.first.span.cover(word.last.span);
    out.add(
      _Atom(
        _shapeText(
          word.map((s) => s.text).join(),
          ctx.textFont,
          ctx,
          ItemInfo(span: span),
        ),
        AtomType.ord,
        ctx,
      ),
    );
    return end;
  }

  /// `√x`, `∛x`, `∜x` typed as characters: `\sqrt`, `\sqrt[3]`, `\sqrt[4]`
  /// over [operand] (with any scripts on it outside the radical, as in
  /// `\sqrt{2}^3`); null when [operand] cannot be one.
  static MathNode? _typedRadical(SymbolNode sign, MathNode operand) {
    switch (operand) {
      case SymbolNode(:final atom)
          when atom == AtomType.bin ||
              atom == AtomType.rel ||
              atom == AtomType.punct ||
              atom == AtomType.close:
        return null;
      case SpaceNode() || BreakNode() || LineBreakNode() || CellColorNode():
        return null;
      default:
        break;
    }
    final c = sign.text.runes.first;
    final index = c == 0x221A
        ? null
        : RowNode(sign.span, [
            SymbolNode(sign.span, c == 0x221B ? '3' : '4', AtomType.ord),
          ]);
    if (operand is ScriptsNode &&
        operand.base != null &&
        operand.preSub == null &&
        operand.preSup == null) {
      return ScriptsNode(
        sign.span.cover(operand.span),
        base: SqrtNode(
          sign.span.cover(operand.base!.span),
          operand.base!,
          index: index,
        ),
        sub: operand.sub,
        sup: operand.sup,
      );
    }
    return SqrtNode(sign.span.cover(operand.span), operand, index: index);
  }

  static bool _isDigit(MathNode n) =>
      n is SymbolNode &&
      n.command == null &&
      n.text.length == 1 &&
      n.text.codeUnitAt(0) >= 0x30 &&
      n.text.codeUnitAt(0) <= 0x39;

  static bool _isSeparator(MathNode n) =>
      n is SymbolNode &&
      n.command == null &&
      (n.text == '.' || n.text == ',' || n.text == '٫' || n.text == '٬');

  /// The end of a number starting at [i]: digits, with single separators
  /// between digits. Returns [i] when there is no number.
  int _numberEnd(List<MathNode> nodes, int i) {
    if (!_isDigit(nodes[i])) return i;
    var j = i + 1;
    while (j < nodes.length) {
      if (_isDigit(nodes[j])) {
        j++;
      } else if (_isSeparator(nodes[j]) &&
          j + 1 < nodes.length &&
          _isDigit(nodes[j + 1])) {
        j += 2;
      } else {
        break;
      }
    }
    return j;
  }

  int _islands = 0;

  /// A number: one left-to-right island, in the requested digit style.
  Box _number(List<SymbolNode> symbols, LayoutContext ctx) {
    final island = ++_islands;
    final digits = options.digits;
    if (digits == DigitStyle.western || ctx.mathFont != null) {
      if (symbols.length == 1) {
        return _symbol(symbols.single, ctx).island(island);
      }
      final boxes = [for (final s in symbols) _symbol(s, ctx)];
      return Box.hbox(boxes).island(island);
    }
    final zero = digits == DigitStyle.arabicIndic ? 0x660 : 0x6F0;
    final text = StringBuffer();
    for (final s in symbols) {
      final c = s.text.codeUnitAt(0);
      if (c >= 0x30 && c <= 0x39) {
        text.writeCharCode(zero + c - 0x30);
      } else if (s.text == '.' || s.text == '٫') {
        text.write('٫');
      } else {
        text.write('٬');
      }
    }
    final span = symbols.first.span.cover(symbols.last.span);
    return _shapeText(
      text.toString(),
      TextFont.roman,
      ctx,
      ItemInfo(span: span),
    ).decorate(color: ctx.color).island(island);
  }

  /// Mirrors a finished formula for right-to-left math.
  Box _mirror(Box box) {
    final w = box.width;
    final left = <int, double>{};
    final right = <int, double>{};
    double leftOf(DisplayItem i) => switch (i) {
      GlyphItem() => i.x,
      RectItem() => i.x,
      LineItem() => math.min(i.x1, i.x2),
      TextItem() => i.x,
      ImageItem() => i.x,
      PathItem() => 0,
      FillItem() => _xs(i.commands).fold(double.infinity, math.min),
      CompositeItem() => [
        ...i.backdrop,
        ...i.source,
      ].map(leftOf).fold(double.infinity, math.min),
    };
    double rightOf(DisplayItem i) => switch (i) {
      GlyphItem() => i.x + i.advance,
      RectItem() => i.x + i.width,
      LineItem() => math.max(i.x1, i.x2),
      TextItem() => i.x + i.width,
      ImageItem() => i.x + i.width,
      PathItem() => 0,
      FillItem() => _xs(i.commands).fold(double.negativeInfinity, math.max),
      CompositeItem() => [
        ...i.backdrop,
        ...i.source,
      ].map(rightOf).fold(double.negativeInfinity, math.max),
    };
    for (final i in box.items) {
      final id = i.info.island;
      if (id == null) continue;
      left[id] = math.min(left[id] ?? double.infinity, leftOf(i));
      right[id] = math.max(right[id] ?? double.negativeInfinity, rightOf(i));
    }
    final out = <DisplayItem>[];
    for (final i in box.items) {
      final id = i.info.island;
      if (id != null) {
        // Move the island as a whole; keep its inside left to right.
        out.add(i.translate(w - right[id]! - left[id]!, 0));
        continue;
      }
      out.add(switch (i) {
        GlyphItem() => _mirrorGlyph(i, w),
        RectItem() => RectItem(
          w - i.x - i.width,
          i.y,
          i.width,
          i.height,
          color: i.color,
          info: i.info,
        ),
        LineItem() => LineItem(
          w - i.x1,
          i.y1,
          w - i.x2,
          i.y2,
          i.thickness,
          dashed: i.dashed,
          color: i.color,
          info: i.info,
        ),
        PathItem() => PathItem(
          [for (final c in i.commands) _mirrorCommand(c, w)],
          stroke: i.stroke,
          fill: i.fill,
          source: i.source?.mapped(Affine(-1, 0, 0, 1, w, 0)),
          color: i.color,
          info: i.info,
        ),
        TextItem() => i.translate(w - 2 * i.x - i.width, 0),
        ImageItem() => i.translate(w - 2 * i.x - i.width, 0),
        FillItem() => i.mapped(Affine(-1, 0, 0, 1, w, 0)),
        CompositeItem() => i.map(
          (c) => _mirror(Box(w, 0, 0, [c])).items.single,
        ),
      });
    }
    return Box(box.width, box.height, box.depth, out);
  }

  /// [box] reflected left to right (`\reflectbox`): every glyph, rule,
  /// path and text run drawn mirrored in the same space.
  static Box _reflect(Box box) {
    final w = box.width;
    DisplayItem reflect(DisplayItem i) => switch (i) {
      GlyphItem() => i.withFlip(flipped: !i.flipped, x: w - i.x - i.advance),
      RectItem() => RectItem(
        w - i.x - i.width,
        i.y,
        i.width,
        i.height,
        color: i.color,
        info: i.info,
      ),
      LineItem() => LineItem(
        w - i.x1,
        i.y1,
        w - i.x2,
        i.y2,
        i.thickness,
        dashed: i.dashed,
        color: i.color,
        info: i.info,
      ),
      PathItem() => PathItem(
        [for (final c in i.commands) _mirrorCommand(c, w)],
        stroke: i.stroke,
        fill: i.fill,
        source: i.source?.mapped(Affine(-1, 0, 0, 1, w, 0)),
        color: i.color,
        info: i.info,
      ),
      TextItem() => i.withReflected(!i.reflected, x: w - i.x - i.width),
      ImageItem() => i.withReflected(!i.reflected, x: w - i.x - i.width),
      FillItem() => i.mapped(Affine(-1, 0, 0, 1, w, 0)),
      CompositeItem() => i.map(reflect),
    };
    return Box(box.width, box.height, box.depth, [
      for (final i in box.items) reflect(i),
    ]);
  }

  /// The x coordinates of a path's points.
  static Iterable<double> _xs(List<PathCommand> commands) => [
    for (final c in commands)
      ...switch (c) {
        MoveTo(:final x) || LineTo(:final x) => [x],
        QuadTo() => [c.cx, c.x],
        CubicTo() => [c.c1x, c.c2x, c.x],
        ClosePath() => const <double>[],
      },
  ];

  /// A glyph mirrored into position: the font's own right-to-left form
  /// (`rtlm`) when it has one, otherwise the outline reflected.
  static GlyphItem _mirrorGlyph(GlyphItem i, double w) {
    final x = w - i.x - i.advance;
    if (i.mirrorable && !i.flipped) {
      final rtlm = i.font.mirroredVariant(i.glyph);
      if (rtlm != null) {
        final g = GlyphItem(
          i.font,
          rtlm,
          0,
          i.y,
          i.size,
          color: i.color,
          info: i.info,
        );
        // Right-aligned where the original's advance ended.
        return g.translate(w - i.x - g.advance, 0);
      }
    }
    return i.withFlip(flipped: i.mirrorable ? !i.flipped : i.flipped, x: x);
  }

  static PathCommand _mirrorCommand(PathCommand c, double w) => switch (c) {
    MoveTo(:final x, :final y) => MoveTo(w - x, y),
    LineTo(:final x, :final y) => LineTo(w - x, y),
    QuadTo() => QuadTo(w - c.cx, c.cy, w - c.x, c.y),
    CubicTo() => CubicTo(w - c.c1x, c.c1y, w - c.c2x, c.c2y, w - c.x, c.y),
    ClosePath() => c,
  };

  /// Lays out a single node as a box (braced semantics).
  Box nodeBox(MathNode node, LayoutContext ctx) {
    if (node is RowNode) {
      if (node.nodes.isEmpty && node.incomplete) {
        return _incomplete(IncompleteNode(node.span), ctx);
      }
      if (node.nodes.isEmpty && node.braced && options.showEmptyGroups) {
        return _slot(node, ctx);
      }
      return row(node.nodes, ctx);
    }
    _nesting++;
    try {
      final pieces = <_Piece>[];
      _rowPieces([node], ctx, pieces);
      return _assemble(pieces, ctx);
    } finally {
      _nesting--;
    }
  }

  Box _assemble(List<_Piece> pieces, LayoutContext ctx) {
    if (ctx.textMode) {
      return Box.hbox([for (final p in pieces) p.box]);
    }
    final chunks = _chunks(pieces, ctx, LineBreaking.none);
    if (chunks.isEmpty) return const Box.empty();
    return Box.hbox([for (final c in chunks) c.box]);
  }

  /// TeX rules 5 and 6: binary operators become ordinary where they have
  /// no left operand or are followed by a relation or closing symbol.
  static void _binToOrd(List<_Atom> atoms) {
    for (var i = 0; i < atoms.length; i++) {
      final a = atoms[i];
      if (a.type != AtomType.bin) continue;
      final prev = i == 0 ? null : atoms[i - 1].type;
      if (prev == null ||
          prev == AtomType.bin ||
          prev == AtomType.op ||
          prev == AtomType.rel ||
          prev == AtomType.open ||
          prev == AtomType.punct) {
        a.type = AtomType.ord;
      }
    }
    for (var i = 1; i < atoms.length; i++) {
      final t = atoms[i].type;
      if ((t == AtomType.rel || t == AtomType.close || t == AtomType.punct) &&
          atoms[i - 1].type == AtomType.bin) {
        atoms[i - 1].type = AtomType.ord;
      }
    }
    if (atoms.isNotEmpty && atoms.last.type == AtomType.bin) {
      atoms.last.type = AtomType.ord;
    }
  }

  /// Appends the pieces of [node] to [out]. Transparent wrappers (style,
  /// size, font, colour, unbraced rows) contribute their children so TeX
  /// spacing continues across them.
  void _pieces(MathNode node, LayoutContext ctx, List<_Piece> out) {
    switch (node) {
      case RowNode(:final braced, :final nodes):
        if (!braced) {
          _rowPieces(nodes, ctx, out);
          return;
        }
        if (nodes.isEmpty && !node.incomplete && options.showEmptyGroups) {
          out.add(_Atom(_slot(node, ctx), AtomType.ord, ctx));
          return;
        }
        if (nodes.isEmpty && node.incomplete) {
          // `{` typed, content not yet: show the placeholder if asked.
          out.add(
            _Atom(
              _incomplete(IncompleteNode(node.span), ctx),
              AtomType.ord,
              ctx,
            ),
          );
          return;
        }
        out.add(_Atom(row(nodes, ctx), AtomType.ord, ctx));
        return;
      case StyleNode(:final style, :final body, :final cramped):
        final inner = ctx.copyWith(
          style: node.inheritStyle ? ctx.style : style,
          cramped: cramped,
        );
        for (final n in body.nodes) {
          _pieces(n, inner, out);
        }
        return;
      case SizeNode(:final size, :final body):
        final inner = ctx.copyWith(sizeMultiplier: _sizeMultipliers[size]);
        for (final n in body.nodes) {
          _pieces(n, inner, out);
        }
        return;
      case FontNode(:final font, :final body):
        final inner = _withFont(ctx, font);
        _pieces(body, inner, out);
        return;
      case ColorNode(:final color, :final body):
        _pieces(body, ctx.copyWith(color: color), out);
        return;
      case MathChoiceNode():
        final chosen = switch (ctx.style) {
          MathStyle.display => node.display,
          MathStyle.text => node.text,
          MathStyle.script => node.script,
          MathStyle.scriptScript => node.scriptScript,
        };
        _pieces(chosen, ctx, out);
        return;
      case HtmlNode(:final attribute, :final value, :final body):
        final start = out.length;
        final scale = attribute == 'class' ? _classScale(value) : 1.0;
        _pieces(
          body,
          scale == 1
              ? ctx
              : ctx.copyWith(sizeMultiplier: ctx.sizeMultiplier * scale),
          out,
        );
        _decorateFrom(
          out,
          start,
          addClass: attribute == 'class' ? value : '$attribute:$value',
        );
        return;
      case LinkNode(:final url, :final body):
        final start = out.length;
        _pieces(body, ctx, out);
        _decorateFrom(out, start, link: url);
        return;
      case SpaceNode():
        out.add(_Glue(_space(node, ctx)));
        return;
      case BreakNode(:final penalty):
        if (_breakingNow && _nesting == 0) out.add(_Break(penalty));
        return;
      case LineBreakNode() || CellColorNode():
        return;
      case TextGroupNode() when _breakingNow && _nesting == 0 && !ctx.textMode:
        _textWords(node.body.nodes, ctx, out);
        return;
      case LeftRightNode()
          when _breakingNow &&
              _nesting == 0 &&
              !ctx.textMode &&
              _policy != LineBreaking.none:
        out.addAll(_leftRightPieces(node, ctx));
        return;
      // `\left( … \right)^2`: the pieces, with the scripts on the closing
      // delimiter.
      case ScriptsNode(base: final LeftRightNode base)
          when _breakingNow &&
              _nesting == 0 &&
              !ctx.textMode &&
              _policy != LineBreaking.none &&
              node.preSub == null &&
              node.preSup == null:
        final inner = _leftRightPieces(base, ctx);
        final right = inner.removeLast() as _Atom;
        out
          ..addAll(inner)
          ..add(
            _scripts(node, ctx, baseBox: right.box)
              ..type = AtomType.close
              ..bracket = -1,
          );
        return;
      default:
        break;
    }
    if (ctx.textMode) {
      out.add(_Glue(_textNode(node, ctx)));
      return;
    }
    if (node is SymbolNode && node.text.isNotEmpty) {
      final c = node.text.codeUnitAt(0);
      if (c >= 0xAD && _invisible(node.text)) {
        // Invisible operators (U+2061–U+2064), bidi controls, joiners,
        // variation selectors, the soft hyphen: no box, and no spacing.
        return;
      }
      if (c == 0x3000 && node.text.length == 1) {
        // Ideographic space: an em.
        out.add(_Glue(Box.kern(ctx.scale)));
        return;
      }
    }
    out.add(_atomFor(node, ctx));
  }

  /// Whether every character of [text] is invisible ([isDefaultIgnorable]).
  static bool _invisible(String text) {
    for (final r in text.runes) {
      if (!isDefaultIgnorable(r)) return false;
    }
    return true;
  }

  void _decorateFrom(
    List<_Piece> out,
    int start, {
    String? addClass,
    String? link,
  }) {
    for (var i = start; i < out.length; i++) {
      final p = out[i];
      final b = p.box.decorate(addClass: addClass, link: link);
      out[i] = switch (p) {
        _Atom() =>
          _Atom(b, p.type, p.ctx, isChar: p.isChar)
            ..breakCost = p.breakCost
            ..symbol = p.symbol
            ..bracket = p.bracket
            ..fit = p.fit
            ..rtlRun = p.rtlRun,
        _Glue() => _Glue(b, breakPenalty: p.breakPenalty, rtlRun: p.rtlRun),
        _Break() => p,
      };
    }
  }

  /// The size factor for a `\htmlClass` value (several classes may be
  /// given, space-separated; their factors multiply).
  double _classScale(String classes) {
    if (options.classScales.isEmpty) return 1;
    var f = 1.0;
    for (final c in classes.split(' ')) {
      f *= options.classScales[c] ?? 1;
    }
    return f;
  }

  static const _sizeMultipliers = {
    1: 0.5,
    2: 0.6,
    3: 0.7,
    4: 0.8,
    5: 0.9,
    6: 1.0,
    7: 1.2,
    8: 1.44,
    9: 1.728,
    10: 2.074,
    11: 2.488,
  };

  LayoutContext _withFont(LayoutContext ctx, String font) {
    final t = ctx.textFont;
    switch (font) {
      case 'textrm':
        return ctx.copyWith(textFont: t.copyWith(family: TextFamily.roman));
      case 'textsf':
        return ctx.copyWith(textFont: t.copyWith(family: TextFamily.sans));
      case 'texttt':
        return ctx.copyWith(textFont: t.copyWith(family: TextFamily.mono));
      case 'textbf':
        return ctx.copyWith(textFont: t.copyWith(bold: true));
      case 'textmd':
        return ctx.copyWith(textFont: t.copyWith(bold: false));
      case 'textit':
        return ctx.copyWith(textFont: t.copyWith(italic: true, slanted: false));
      case 'textsl':
        return ctx.copyWith(textFont: t.copyWith(italic: false, slanted: true));
      case 'textup':
        return ctx.copyWith(
          textFont: t.copyWith(italic: false, slanted: false),
        );
      case 'textsc':
        return ctx.copyWith(textFont: t.copyWith(smallCaps: true));
      case 'textnormal':
        return ctx.copyWith(textFont: TextFont.roman);
      case 'emph':
        return ctx.copyWith(textFont: t.copyWith(italic: !t.italic));
    }
    // Math fonts also set the matching text style, so \mathbf{\text{x}}
    // stays bold.
    final textFont = switch (font) {
      'mathbf' || 'boldsymbol' || 'pmb' => t.copyWith(bold: true),
      'mathit' => t.copyWith(italic: true),
      'mathsf' => t.copyWith(family: TextFamily.sans),
      'mathtt' => t.copyWith(family: TextFamily.mono),
      'mathrm' => t,
      _ => t,
    };
    return ctx.copyWith(mathFont: font, textFont: textFont);
  }

  Box _space(SpaceNode n, LayoutContext ctx) {
    // \vspace: no width; the line or row below moves instead.
    if (n.command == r'\vspace') return const Box.empty();
    // Leaders outside a table: drawn at a minimum width.
    if (const {
      r'\dotfill',
      r'\hrulefill',
      r'\upbracefill',
      r'\downbracefill',
      r'\hdotsfor',
    }.contains(n.command)) {
      return _fillBox(n, ctx);
    }
    switch (n.spaceKind) {
      case SpaceKind.fixed:
        return Box.kern(n.width == null ? 0 : ctx.length(n.width!));
      case SpaceKind.interword:
      case SpaceKind.nonBreaking:
        final g = font.glyph(0x20);
        final w = g == 0 ? 0.3333 : font.metrics(g).advance;
        return Box.kern(w * ctx.scale);
    }
  }

  // -------------------------------------------------------------------------
  // Atoms

  _Atom _atomFor(MathNode node, LayoutContext ctx) {
    switch (node) {
      case SymbolNode():
        final atom = _symbolAtom(node);
        return _Atom(_symbol(node, ctx), atom, ctx, isChar: true)
          ..symbol = node.text
          ..bracket = switch (atom) {
            AtomType.open => 1,
            AtomType.close => -1,
            _ => 0,
          };
      case OpNode():
        return _Atom(_op(node, ctx), AtomType.op, ctx);
      case ScriptsNode():
        final atom = _scripts(node, ctx);
        // `(a+b)^2` still closes a bracket.
        final base = node.base;
        if (base is SymbolNode) {
          atom.bracket = switch (base.atom) {
            AtomType.open => 1,
            AtomType.close => -1,
            _ => 0,
          };
        }
        return atom;
      case FracNode():
        final atom = _Atom(_frac(node, ctx), AtomType.inner, ctx);
        // Line breaking may re-lay a fraction too wide for a line.
        if (_breakingNow && _policy != LineBreaking.none) {
          atom.fit = (width) => _fracFit(node, ctx, width);
        }
        return atom;
      case SqrtNode():
        return _Atom(_sqrt(node, ctx), AtomType.ord, ctx);
      case LeftRightNode():
        return _Atom(_leftRight(node, ctx), AtomType.inner, ctx);
      case DelimSizeNode():
        return _Atom(_delimSize(node, ctx), node.atom, ctx)
          ..bracket = switch (node.atom) {
            AtomType.open => 1,
            AtomType.close => -1,
            _ => 0,
          };
      case MiddleNode():
        return _Atom(
          _delimiter(node.delim, 1.0 * ctx.scale, ctx, info(node)),
          AtomType.ord,
          ctx,
        );
      case AccentNode():
        return _Atom(_accent(node, ctx), AtomType.ord, ctx);
      case LineNode():
        return _Atom(_line(node, ctx), AtomType.ord, ctx);
      case BraceNode():
        return _Atom(_brace(node, ctx), AtomType.op, ctx);
      case OverUnderNode():
        final baseType = _typeOf(node.base, ctx);
        return _Atom(_overUnder(node, ctx), node.atom ?? baseType, ctx);
      case ExtArrowNode():
        return _Atom(_extArrow(node, ctx), AtomType.rel, ctx);
      case ArrayNode():
        return _Atom(_array(node, ctx), AtomType.ord, ctx);
      case EncloseNode():
        return _Atom(
          _enclose(node, ctx),
          node.command == r'\centernot' ? AtomType.rel : AtomType.ord,
          ctx,
        );
      case PhantomNode():
        return _Atom(_phantom(node, ctx), AtomType.ord, ctx);
      case SmashNode():
        final b = nodeBox(node.body, ctx);
        return _Atom(
          b.withSize(
            height: node.height ? 0 : b.height,
            depth: node.depth ? 0 : b.depth,
          ),
          AtomType.ord,
          ctx,
        );
      case LapNode():
        return _Atom(_lap(node, ctx), AtomType.ord, ctx);
      case ReflectNode():
        return _Atom(_reflect(nodeBox(node.body, ctx)), AtomType.ord, ctx);
      case RaiseNode():
        final b = nodeBox(node.body, ctx);
        // \raisebox{-0.5\height}: parts of the shift by the box's size.
        final by =
            node.byHeight * b.height +
            node.byDepth * b.depth +
            node.byWidth * b.width;
        return _Atom(b.raise(ctx.length(node.shift) + by), AtomType.ord, ctx);
      case VCenterNode():
        final b = nodeBox(node.body, ctx);
        return _Atom(_centerOnAxis(b, ctx), AtomType.ord, ctx);
      case RuleNode():
        return _Atom(_rule(node, ctx), AtomType.ord, ctx);
      case ClassNode():
        return _Atom(nodeBox(node.body, ctx), node.atom, ctx);
      case TextGroupNode():
        return _Atom(
          _textGroup(node.body, ctx.textModeHere),
          AtomType.ord,
          ctx,
        );
      case TextNode() || VerbNode():
        return _Atom(_textNode(node, ctx), AtomType.ord, ctx);
      case ErrorNode():
        return _Atom(_error(node, ctx), AtomType.ord, ctx);
      case IncompleteNode():
        return _Atom(_incomplete(node, ctx), AtomType.ord, ctx);
      case RefNode():
        return _Atom(_ref(node, ctx), AtomType.ord, ctx);
      case GraphicsNode():
        return _Atom(_graphics(node, ctx), AtomType.ord, ctx);
      case TagNode():
        return _Atom(_tagBox(node, ctx), AtomType.ord, ctx);
      case MultiColumnNode():
        return _Atom(nodeBox(node.body, ctx), AtomType.ord, ctx);
      case MultiRowNode():
        // Outside a table: just its text.
        return _Atom(nodeBox(node.body, ctx), AtomType.ord, ctx);
      case CdArrowNode():
        return _Atom(_cdArrow(node, ctx, 2.5 * ctx.scale), AtomType.rel, ctx);
      case DiagramNode():
        return _Atom(_diagram(node, ctx), AtomType.ord, ctx);
      case ProofTreeNode():
        return _Atom(_proofTree(node, ctx), AtomType.ord, ctx);
      case RowNode() ||
          StyleNode() ||
          SizeNode() ||
          FontNode() ||
          ColorNode() ||
          MathChoiceNode() ||
          HtmlNode() ||
          LinkNode() ||
          SpaceNode() ||
          BreakNode() ||
          LineBreakNode() ||
          CellColorNode():
        return _Atom(nodeBox(node, ctx), AtomType.ord, ctx);
    }
  }

  /// The atom class a node would get in a row.
  AtomType _typeOf(MathNode node, LayoutContext ctx) => switch (node) {
    SymbolNode() => _symbolAtom(node),
    OpNode() => AtomType.op,
    ClassNode(:final atom) => atom,
    FracNode() || LeftRightNode() => AtomType.inner,
    EncloseNode(command: r'\centernot') => AtomType.rel,
    ExtArrowNode() => AtomType.rel,
    BraceNode() => AtomType.op,
    DelimSizeNode(:final atom) => atom,
    ScriptsNode(:final base) =>
      base == null ? AtomType.ord : _typeOf(base, ctx),
    RowNode(:final braced, :final nodes) =>
      !braced && nodes.length == 1 ? _typeOf(nodes.single, ctx) : AtomType.ord,
    // amsmath's \overset, \underset, \stackrel keep a binary operator or
    // relation's class, braced or not (\binrel@).
    OverUnderNode(:final atom, :final base) =>
      atom ??
          switch (_typeOf(
            base is RowNode && base.nodes.length == 1
                ? base.nodes.single
                : base,
            ctx,
          )) {
            AtomType.bin => AtomType.bin,
            AtomType.rel => AtomType.rel,
            _ => AtomType.ord,
          },
    _ => AtomType.ord,
  };

  /// The atom class of a symbol: its own, except that a fullwidth or CJK
  /// character typed as an ordinary symbol takes the class of the one it
  /// stands for (`（` opens, `＝` is a relation).
  static AtomType _symbolAtom(SymbolNode node) {
    final atom = node.atom;
    if (atom != AtomType.ord || node.command != null) return atom;
    final text = node.text;
    if (text.isEmpty || text.codeUnitAt(0) < 0x3000) return atom;
    return _wideAtom(text.runes.first) ?? atom;
  }

  // -------------------------------------------------------------------------
  // Leaves

  /// A math symbol: picks the alphabet variant, then the glyph.
  Box _symbol(SymbolNode node, LayoutContext ctx) {
    final runes = node.text.runes.toList();
    // An empty symbol (`\textcompwordmark`) takes no room.
    if (runes.isEmpty) return const Box.empty();
    if (runes.length > 1) {
      // Variation selectors, joiners and other invisible characters are
      // not drawn from the math fonts (✔️ is ✔); a text run keeps them,
      // so a host emoji font still sees VS16.
      final visible = [
        for (final r in runes)
          if (!isDefaultIgnorable(r)) r,
      ];
      if (visible.isEmpty) return const Box.empty();
      if (_scriptOf(visible.first) != 0) {
        return _shapeText(node.text, ctx.textFont, ctx, info(node));
      }
      if (visible.length == 1) {
        return _glyphOf(node, visible.single, ctx) ??
            _unsupported(node, visible.single, ctx);
      }
      return _composite(node, visible, ctx);
    }
    final cp = runes.single;
    if (isDefaultIgnorable(cp)) return const Box.empty();
    return _glyphOf(node, cp, ctx) ?? _unsupported(node, cp, ctx);
  }

  /// [node] (the character [cp]) from the math font, the fallback fonts,
  /// a construction, or STIX Two Math; null when none of them has it.
  Box? _glyphOf(SymbolNode node, int cp, LayoutContext ctx) {
    // Ellipses are TeX's spaced dots (`\mathinner{\ldotp\ldotp\ldotp}`),
    // wider than the fonts' single glyphs.
    if (cp == 0x2026 || cp == 0x22EF || cp == 0x22F1 || cp == 0x22EE) {
      return _dots(node, cp, ctx);
    }
    final variant = ctx.mathFont != null
        ? variantFor(ctx.mathFont!, cp)
        : defaultVariant(cp);
    var g = font.glyph(styledCodePoint(cp, variant));
    if (g == 0) g = font.glyph(cp);
    if (g == 0) {
      for (final fallback in fallbackFonts) {
        var fg = fallback.glyph(styledCodePoint(cp, variant));
        if (fg == 0) fg = fallback.glyph(cp);
        if (fg != 0) {
          return Stretcher(fallback)
              .glyphBox(
                fg,
                ctx.scale,
                info: info(node),
                mirrorable: _hasDirection(cp, node.atom),
              )
              .decorate(color: ctx.color);
        }
      }
      // A few symbols no common math font has are built from ones it does.
      final built = _synthetic(cp, node, ctx);
      if (built != null) return built;
      // The bundled STIX Two Math has nearly every other math symbol, and
      // the Latin, Greek and Cyrillic letters Latin Modern lacks.
      final stix = MathFont.stixTwo;
      if (!identical(stix, font) && _scriptOf(cp) == 0) {
        var sg = stix.glyph(styledCodePoint(cp, variant));
        if (sg == 0) sg = stix.glyph(cp);
        if (sg != 0) {
          return Stretcher(stix)
              .glyphBox(
                sg,
                ctx.scale,
                info: info(node),
                mirrorable: _hasDirection(cp, node.atom),
              )
              .decorate(color: ctx.color);
        }
      }
      // Characters that stand for others (fullwidth forms, Roman
      // numerals, Arabic mathematical letters…).
      return _substitute(cp, node, ctx);
    }
    // Script-size glyph designs (`ssty`), as TeX uses cmr7/cmr5.
    final level = !options.scriptSizeGlyphs
        ? 0
        : switch (ctx.style) {
            MathStyle.script => 1,
            MathStyle.scriptScript => 2,
            _ => 0,
          };
    if (level > 0) g = font.scriptVariant(g, level);
    return stretcher
        .glyphBox(
          g,
          ctx.scale,
          info: info(node),
          mirrorable: _hasDirection(cp, node.atom),
        )
        .decorate(color: ctx.color);
  }

  /// A character no font draws: a missing-glyph box when asked for one
  /// (math symbols only), otherwise a text run for the renderer's text
  /// engine.
  Box _unsupported(SymbolNode node, int cp, LayoutContext ctx) {
    if (options.missingGlyphs == MissingGlyphs.box && _isMathSymbol(cp)) {
      return _missingBox(node, ctx);
    }
    // Not a math character (Arabic, CJK…): shape it as text.
    return _shapeText(node.text, ctx.textFont, ctx, info(node));
  }

  /// `\ldots` / `\cdots`: three dots with a thin space after the first
  /// two (punctuation spacing, none in script styles). `\ddots`: three
  /// dots raised 0.7, 0.4 and 0.1 em, 1mu/2mu/2mu/1mu apart, as plain TeX
  /// builds it.
  Box _dots(SymbolNode node, int cp, LayoutContext ctx) {
    final dot = _symbol(
      SymbolNode(node.span, cp == 0x22EF ? '⋅' : '.', AtomType.ord),
      ctx,
    );
    final mu = ctx.scale / 18;
    // Plain TeX's \vdots: three dots 4pt apart under a 6pt kern
    // (\vbox{\baselineskip4pt \kern6pt \hbox{.}\hbox{.}\hbox{.}}).
    if (cp == 0x22EE) {
      final s = ctx.scale;
      final box = Box.vbox([
        (dot, -0.8 * s, 0.0),
        (dot, -0.4 * s, 0.0),
        (dot, 0.0, 0.0),
      ], width: dot.width);
      return box.withSize(height: 0.8 * s + dot.height + 0.6 * s, depth: 0);
    }
    if (cp == 0x22F1) {
      return Box.hbox([
        Box.kern(mu),
        dot.raise(0.7 * ctx.scale),
        Box.kern(2 * mu),
        dot.raise(0.4 * ctx.scale),
        Box.kern(2 * mu),
        dot.raise(0.1 * ctx.scale),
        Box.kern(mu),
      ]);
    }
    final thin = ctx.isScript ? 0.0 : 3 * mu;
    return Box.hbox([dot, Box.kern(thin), dot, Box.kern(thin), dot]);
  }

  /// Symbol blocks where a missing glyph is a font gap rather than text
  /// in another script.
  static bool _isMathSymbol(int cp) =>
      (cp >= 0x2000 && cp <= 0x2BFF) ||
      (cp >= 0x1D400 && cp <= 0x1D7FF) ||
      (cp >= 0x1EE00 && cp <= 0x1EEFF);

  /// An outlined box standing in for a symbol no font has.
  Box _missingBox(SymbolNode node, LayoutContext ctx) {
    final w = 0.55 * ctx.scale, h = 0.7 * ctx.scale;
    final l = 0.05 * ctx.scale, r = w - 0.05 * ctx.scale;
    return Box(w, h, 0, [
      PathItem(
        [
          MoveTo(l, 0),
          LineTo(r, 0),
          LineTo(r, -h),
          LineTo(l, -h),
          const ClosePath(),
        ],
        stroke: 0.04 * ctx.scale,
        fill: false,
        color: ctx.color,
        info: info(node),
      ),
    ]);
  }

  /// Whether a symbol points somewhere and so mirrors in right-to-left
  /// math: brackets, arrows, ordered relations, large operators, radicals.
  static bool _hasDirection(int cp, AtomType atom) {
    if (atom == AtomType.open || atom == AtomType.close) return true;
    if (atom == AtomType.op) return true;
    if (cp >= 0x2190 && cp <= 0x21FF) return true; // arrows
    if (cp >= 0x27F0 && cp <= 0x27FF) return true; // long arrows
    if (cp >= 0x2900 && cp <= 0x297F) return true; // more arrows
    const mirrored = {
      '<', '>', '(', ')', '[', ']', '{', '}', '≤', '≥', '≦', '≧', '⩽', '⩾', //
      '≪', '≫', '⋘', '⋙', '≺', '≻', '⪯', '⪰', '≼', '≽', '⊂', '⊃', '⊆', '⊇',
      '⊊', '⊋', '⫅', '⫆', '⊏', '⊐', '⊑', '⊒', '∈', '∋', '∉', '∌', '⊢', '⊣',
      '⊨', '⊩', '∝', '∖', '≲', '≳', '⊲', '⊳', '⊴', '⊵', '√', '∂', '¬', '∑',
      '∫', '∬', '∭', '∮', '∯', '∰', '⋉', '⋊', '⋋', '⋌', '≮', '≯', '≰', '≱',
      '⊄', '⊅', '⊈', '⊉', '⟨', '⟩', '⌊', '⌋', '⌈', '⌉', '⟦', '⟧', '∁',
    };
    return mirrored.contains(String.fromCharCode(cp));
  }

  /// Symbols made of several characters: a base with a combining overlay
  /// (`≦̸`), or two glyphs side by side (`∶≈`).
  Box _composite(SymbolNode node, List<int> runes, LayoutContext ctx) {
    if (runes[1] != 0x338 && runes.skip(1).every(_isCombiningMark)) {
      return _marked(node, runes, ctx);
    }
    if (runes.length == 2 && runes[1] == 0x338) {
      final base = _symbol(
        SymbolNode(node.span, String.fromCharCode(runes[0]), node.atom),
        ctx,
      );
      final slash = _symbol(SymbolNode(node.span, '/', AtomType.ord), ctx);
      final dx = (base.width - slash.width) / 2;
      return Box(
        base.width,
        math.max(base.height, slash.height),
        math.max(base.depth, slash.depth),
        [...base.items, ...slash.itemsAt(dx, 0)],
      ).decorate(color: ctx.color);
    }
    final parts = [
      for (final r in runes)
        _symbol(SymbolNode(node.span, String.fromCharCode(r), node.atom), ctx),
    ];
    // Tighten the pair slightly, as `\mathrel{\mathop:}\!=` would.
    final kerned = <Box>[];
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) kerned.add(Box.kern(-0.06 * ctx.scale));
      kerned.add(parts[i]);
    }
    return Box.hbox(kerned);
  }

  Box _shapeText(
    String text,
    TextFont textFont,
    LayoutContext ctx,
    ItemInfo i,
  ) {
    final s = shaper.shape(text, textFont);
    if (!s.complete && s.glyphs == null) {
      final parts = _drawableParts(text, textFont);
      if (parts != null) {
        return Box.hbox([
          for (final p in parts) _shapedRun(p, textFont, ctx, i),
        ]);
      }
    }
    return _shapedRun(text, textFont, ctx, i, shaped: s);
  }

  /// A run the shaper could not draw whole, split where what it can draw
  /// meets what it cannot, so only the characters no font has are left
  /// to the renderer's text engine (in `\text{area in m²}` the letters
  /// keep their outlines). Null when there is nothing to split, or the
  /// run reads right to left (its pieces would lose their order).
  List<String>? _drawableParts(String text, TextFont textFont) {
    if (options.textDirection == TextRunDirection.rtl || isRtlText(text)) {
      return null;
    }
    final parts = <String>[];
    final current = StringBuffer();
    bool? drawable;
    // Not `for (… in text.characters)`: dart2js (Dart < 3.14) crashes
    // inlining CharacterRange.moveNext into a for-in when any code in the
    // app keeps moveNext's optional `count` alive (dart-lang/sdk#51246).
    final graphemes = text.characters.iterator;
    while (graphemes.moveNext()) {
      final g = graphemes.current;
      final d = shaper.shape(g, textFont).complete;
      if (drawable != null && d != drawable) {
        parts.add(current.toString());
        current.clear();
      }
      drawable = d;
      current.write(g);
    }
    if (current.isNotEmpty) parts.add(current.toString());
    return parts.length > 1 ? parts : null;
  }

  Box _shapedRun(
    String text,
    TextFont textFont,
    LayoutContext ctx,
    ItemInfo i, {
    ShapedText? shaped,
  }) {
    final s = shaped ?? shaper.shape(text, textFont);
    final scale = ctx.scale;
    return Box(s.width * scale, s.ascent * scale, s.descent * scale, [
      TextItem(
        text,
        textFont,
        0,
        0,
        scale,
        s.width * scale,
        glyphs: s.glyphs == null
            ? null
            : [for (final g in s.glyphs!) _scaledItem(g, scale, i)],
        rtl: switch (options.textDirection) {
          TextRunDirection.auto => null,
          TextRunDirection.ltr => false,
          TextRunDirection.rtl => true,
        },
        color: ctx.color,
        info: i,
      ),
    ]);
  }

  /// A shaped item (em at size 1) at [scale], with metadata [i]: x, y
  /// (marks sit above or below the baseline) and size all scale.
  static DisplayItem _scaledItem(DisplayItem g, double scale, ItemInfo i) =>
      switch (g) {
        GlyphItem() => GlyphItem(
          g.font,
          g.glyph,
          g.x * scale,
          g.y * scale,
          g.size * scale,
          flipped: g.flipped,
          color: g.color,
          info: i,
        ),
        FillItem() => () {
          final m = g.mapped(Affine(scale, 0, 0, scale, 0, 0));
          return FillItem(
            m.commands,
            m.fill,
            clip: m.clip,
            color: g.color,
            info: i,
          );
        }(),
        ImageItem() => ImageItem(
          g.source,
          g.x * scale,
          g.y * scale,
          g.width * scale,
          g.height * scale,
          alt: g.alt,
          info: i,
        ),
        CompositeItem() => g.map((c) => _scaledItem(c, scale, i)),
        PathItem() => PathItem(
          [for (final c in g.commands) _scaleCommand(c, scale)],
          stroke: g.stroke == null ? null : g.stroke! * scale,
          fill: g.fill,
          source: g.source?.mapped(Affine(scale, 0, 0, scale, 0, 0)),
          color: g.color,
          info: i,
        ),
        _ => g.translate(0, 0),
      };

  Box _centerOnAxis(Box b, LayoutContext ctx) {
    final axis = ctx.c('axisHeight');
    return b.raise(axis - (b.height - b.depth) / 2);
  }

  Box _rule(RuleNode n, LayoutContext ctx) {
    final w = ctx.length(n.width);
    final h = _thick(ctx.length(n.height));
    final shift = n.shift == null ? 0.0 : ctx.length(n.shift!);
    return Box(w, h + shift, -shift, [
      RectItem(0, -(h + shift), w, h, color: ctx.color, info: info(n)),
    ]);
  }

  double _thick(double t) =>
      t < options.minRuleThickness ? options.minRuleThickness : t;

  Box _phantom(PhantomNode n, LayoutContext ctx) {
    final b = nodeBox(n.body, ctx);
    return Box(
      n.keepWidth ? b.width : 0,
      n.keepHeight ? b.height : 0,
      n.keepHeight ? b.depth : 0,
      const [],
    );
  }

  Box _lap(LapNode n, LayoutContext ctx) {
    final b = nodeBox(n.body, ctx);
    final dx = switch (n.side) {
      'left' => -b.width,
      'center' => -b.width / 2,
      _ => 0.0,
    };
    return Box(0, b.height, b.depth, b.itemsAt(dx, 0).toList());
  }

  Box _error(ErrorNode n, LayoutContext ctx) {
    final text = n.raw.isEmpty ? '?' : n.raw;
    return _shapeText(
      text,
      TextFont.roman,
      ctx,
      info(n),
    ).decorate(color: options.errorColor);
  }

  /// An empty group shown as a slot ([LayoutOptions.showEmptyGroups]).
  Box _slot(RowNode n, LayoutContext ctx) {
    final w = 0.5 * ctx.scale, h = 0.7 * ctx.scale;
    return Box(w, h, 0, [
      RectItem(
        0.05 * ctx.scale,
        -h,
        w - 0.1 * ctx.scale,
        h,
        color: options.placeholderColor,
        info: info(n),
      ),
    ]);
  }

  Box _incomplete(IncompleteNode n, LayoutContext ctx) {
    if (options.incomplete == IncompleteStyle.hide) return const Box.empty();
    if (options.incomplete == IncompleteStyle.show) {
      if (n.partial.isEmpty) return const Box.empty();
      return _shapeText(
        n.partial,
        const TextFont(family: TextFamily.mono),
        ctx,
        info(n),
      ).decorate(color: options.placeholderColor);
    }
    final w = 0.5 * ctx.scale, h = 0.7 * ctx.scale;
    return Box(w, h, 0, [
      RectItem(
        0.05 * ctx.scale,
        -h,
        w - 0.1 * ctx.scale,
        h,
        color: options.placeholderColor,
        info: info(n),
      ),
    ]);
  }

  Box _ref(RefNode n, LayoutContext ctx) {
    final resolved = options.labels[n.name] ?? '??';
    if (n.parenthesized && result.tagForm != null) {
      final textCtx = ctx.copyWith(textMode: true);
      return _formed(RowNode(n.span, [TextNode(n.span, resolved)]), textCtx, n);
    }
    final text = n.parenthesized ? '($resolved)' : resolved;
    return _shapeText(text, TextFont.roman, ctx, info(n));
  }

  /// [number] in the tag form's brackets and format (mathtools), or in
  /// parentheses.
  Box _formed(RowNode number, LayoutContext textCtx, MathNode at) {
    final form = result.tagForm;
    if (form == null) {
      return Box.hbox([
        _shapeText('(', TextFont.roman, textCtx, info(at)),
        _textGroup(number, textCtx),
        _shapeText(')', TextFont.roman, textCtx, info(at)),
      ]);
    }
    final format = form.format;
    return Box.hbox([
      _textGroup(form.left, textCtx),
      _textGroup(
        format == null
            ? number
            : RowNode(number.span, [
                FontNode(number.span, format.substring(1), number),
              ]),
        textCtx,
      ),
      _textGroup(form.right, textCtx),
    ]);
  }

  Box _graphics(GraphicsNode n, LayoutContext ctx) {
    final w = n.width == null ? 1.0 * ctx.scale : ctx.length(n.width!);
    final total = n.totalHeight == null ? null : ctx.length(n.totalHeight!);
    final h = n.height == null ? (total ?? w) : ctx.length(n.height!);
    final d = total == null ? 0.0 : math.max(0.0, total - h);
    return Box(w, h, d, [
      ImageItem(n.source, 0, -h, w, h + d, alt: n.alt, info: info(n)),
    ]);
  }

  Box _tagBox(TagNode tag, LayoutContext ctx) {
    final textCtx = ctx.copyWith(style: MathStyle.text, textMode: true);
    if (tag.starred) return _textGroup(tag.body, textCtx);
    return _formed(tag.body, textCtx, tag);
  }

  /// Inside `subequations`: the number they share and the letters used.
  int? _subequationNumber;
  int _subequationLetter = 0;

  Box _autoNumber(LayoutContext ctx, MathNode at) {
    final String letter;
    final int number;
    if (_subequationNumber != null) {
      number = _subequationNumber!;
      letter = String.fromCharCode(0x61 + _subequationLetter++ % 26);
    } else {
      number = ++_equationCounter;
      letter = '';
    }
    final textCtx = ctx.copyWith(style: MathStyle.text, textMode: true);
    var digits = '$number';
    if (options.digits != DigitStyle.western) {
      final zero = options.digits == DigitStyle.arabicIndic ? 0x660 : 0x6F0;
      digits = String.fromCharCodes(
        digits.codeUnits.map((c) => zero + c - 0x30),
      );
    }
    if (result.tagForm == null) {
      return _shapeText('($digits$letter)', TextFont.roman, textCtx, info(at));
    }
    return _formed(
      RowNode(at.span, [TextNode(at.span, '$digits$letter')]),
      textCtx,
      at,
    );
  }
}
