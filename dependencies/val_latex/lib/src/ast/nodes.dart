import '../source/span.dart';
import 'values.dart';

part 'diagrams.dart';

/// A node of the math syntax tree.
///
/// Nodes are immutable and carry the [span] of source they came from. The
/// tree is syntactic: it records what was written (a fraction, a font
/// change, a delimiter) and leaves every size and position to layout.
sealed class MathNode {
  const MathNode(this.span);

  /// Where in the normalized source this node came from.
  final SourceSpan span;

  /// Short name used by [dump].
  String get kind;

  /// Scalar attributes, for [dump] and tooling.
  Map<String, Object?> get props => const {};

  /// Named child slots, in source order. Absent children are null.
  List<(String, MathNode?)> get slots => const [];

  /// The non-null children.
  Iterable<MathNode> get children sync* {
    for (final (_, node) in slots) {
      if (node != null) yield node;
    }
  }

  /// A compact, deterministic s-expression of the subtree, for tests and
  /// debugging. Spans are omitted.
  String dump() {
    final b = StringBuffer();
    _dump(b);
    return b.toString();
  }

  void _dump(StringBuffer b) {
    b.write('(');
    b.write(kind);
    _dumpProps(b, props);
    for (final (name, node) in slots) {
      if (node == null) continue;
      b.write(' ');
      if (name.isNotEmpty) {
        b.write(name);
        b.write(':');
      }
      node._dump(b);
    }
    b.write(')');
  }

  static void _dumpProps(StringBuffer b, Map<String, Object?> props) {
    props.forEach((key, value) {
      if (value == null || value == false) return;
      b.write(' ');
      b.write(key);
      if (value == true) return;
      b.write('=');
      b.write(value is String ? _quote(value) : value.toString());
    });
  }

  static String _quote(String s) =>
      '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

  @override
  String toString() => dump();
}

/// How limits are placed on a large operator.
enum LimitsMode {
  /// The operator's default: above/below in display style for `\sum`-like
  /// operators, beside for `\int`-like ones.
  auto,

  /// `\limits`: always above and below.
  limits,

  /// `\nolimits`: always beside.
  noLimits,

  /// `\displaylimits`: above/below in display style only.
  displayLimits,
}

// ---------------------------------------------------------------------------
// Containers

/// An ordered list of nodes: the body of a group, an argument, a formula.
final class RowNode extends MathNode {
  /// Creates a row.
  const RowNode(
    super.span,
    this.nodes, {
    this.braced = false,
    this.incomplete = false,
  });

  /// The row's nodes.
  final List<MathNode> nodes;

  /// Written as `{…}`; in TeX a braced group becomes a single ord atom.
  final bool braced;

  /// The closing brace was missing at the end of input.
  final bool incomplete;

  @override
  String get kind => 'row';

  @override
  Map<String, Object?> get props => {
    'braced': braced,
    'incomplete': incomplete,
  };

  @override
  List<(String, MathNode?)> get slots => [for (final n in nodes) ('', n)];

  @override
  Iterable<MathNode> get children => nodes;
}

// ---------------------------------------------------------------------------
// Leaves

/// One math-mode symbol: a letter, digit, operator or delimiter character.
final class SymbolNode extends MathNode {
  /// Creates a symbol.
  const SymbolNode(
    super.span,
    this.text,
    this.atom, {
    this.command,
    this.variant = false,
  });

  /// The Unicode text (one grapheme cluster).
  final String text;

  /// Its TeX atom class.
  final AtomType atom;

  /// The command that produced it (`\alpha`), or null for a literal.
  final String? command;

  /// Use the font's variant glyph (e.g. `\varnothing`, italic `\varGamma`).
  final bool variant;

  @override
  String get kind => 'sym';

  @override
  Map<String, Object?> get props => {
    'text': text,
    'atom': atom.name,
    'cmd': command,
    'variant': variant,
  };
}

/// A run of text-mode characters, shaped as one unit.
final class TextNode extends MathNode {
  /// Creates a text run.
  const TextNode(super.span, this.text);

  /// The text, including interior spaces.
  final String text;

  @override
  String get kind => 'text';

  @override
  Map<String, Object?> get props => {'text': text};
}

/// Kind of [SpaceNode].
enum SpaceKind {
  /// A fixed width.
  fixed,

  /// A normal inter-word space (`\ `, `\space`), width from the font.
  interword,

  /// A non-breaking inter-word space (`~`, `\nobreakspace`).
  nonBreaking,
}

/// Explicit horizontal space.
final class SpaceNode extends MathNode {
  /// Creates a space.
  const SpaceNode(
    super.span, {
    this.width,
    this.spaceKind = SpaceKind.fixed,
    this.command,
  });

  /// Width for [SpaceKind.fixed]; null otherwise.
  final Dimension? width;

  /// Kind of space.
  final SpaceKind spaceKind;

  /// The command, e.g. `\quad`.
  final String? command;

  @override
  String get kind => 'space';

  @override
  Map<String, Object?> get props => {
    'width': width,
    'kind': spaceKind == SpaceKind.fixed ? null : spaceKind.name,
    'cmd': command,
  };
}

/// A filled rectangle: `\rule[shift]{width}{height}`.
final class RuleNode extends MathNode {
  /// Creates a rule.
  const RuleNode(super.span, this.width, this.height, {this.shift});

  /// Width.
  final Dimension width;

  /// Height.
  final Dimension height;

  /// Raise above the baseline.
  final Dimension? shift;

  @override
  String get kind => 'rule';

  @override
  Map<String, Object?> get props => {
    'width': width,
    'height': height,
    'shift': shift,
  };
}

/// Verbatim text from `\verb`.
final class VerbNode extends MathNode {
  /// Creates verbatim text.
  const VerbNode(super.span, this.text, {this.starred = false});

  /// The verbatim content.
  final String text;

  /// `\verb*` (spaces shown as ␣).
  final bool starred;

  @override
  String get kind => 'verb';

  @override
  Map<String, Object?> get props => {'text': text, 'starred': starred};
}

/// An image from `\includegraphics` (trusted input only).
final class GraphicsNode extends MathNode {
  /// Creates an image.
  const GraphicsNode(
    super.span,
    this.source, {
    this.width,
    this.height,
    this.totalHeight,
    this.alt,
  });

  /// Image URL.
  final String source;

  /// Requested width.
  final Dimension? width;

  /// Requested height above the baseline.
  final Dimension? height;

  /// Requested height plus depth.
  final Dimension? totalHeight;

  /// Alternative text.
  final String? alt;

  @override
  String get kind => 'graphics';

  @override
  Map<String, Object?> get props => {
    'src': source,
    'width': width,
    'height': height,
    'totalheight': totalHeight,
    'alt': alt,
  };
}

// ---------------------------------------------------------------------------
// Structures

/// A fraction or binomial.
final class FracNode extends MathNode {
  /// Creates a fraction.
  const FracNode(
    super.span,
    this.numerator,
    this.denominator, {
    this.hasBar = true,
    this.barThickness,
    this.leftDelim,
    this.rightDelim,
    this.style,
    this.continued = false,
    this.numeratorAlign,
    this.command,
  });

  /// Top part.
  final MathNode numerator;

  /// Bottom part.
  final MathNode denominator;

  /// Whether a bar is drawn.
  final bool hasBar;

  /// Bar thickness; null means the font's default.
  final Dimension? barThickness;

  /// Left delimiter (`(` for `\binom`), or null.
  final String? leftDelim;

  /// Right delimiter, or null.
  final String? rightDelim;

  /// Forced style (`\dfrac` → display, `\tfrac` → text), or null.
  final MathStyle? style;

  /// `\cfrac`: continued-fraction spacing.
  final bool continued;

  /// `\cfrac[l]`/`[r]` numerator alignment: `l`, `r`, or null (centre).
  final String? numeratorAlign;

  /// The command, e.g. `\frac`, `\over`.
  final String? command;

  @override
  String get kind => 'frac';

  @override
  Map<String, Object?> get props => {
    'nobar': !hasBar,
    'bar': barThickness,
    'left': leftDelim,
    'right': rightDelim,
    'style': style?.name,
    'continued': continued,
    'align': numeratorAlign,
  };

  @override
  List<(String, MathNode?)> get slots => [
    ('num', numerator),
    ('den', denominator),
  ];
}

/// A base with subscript and/or superscript, and optionally prescripts.
final class ScriptsNode extends MathNode {
  /// Creates a scripted node.
  const ScriptsNode(
    super.span, {
    this.base,
    this.sub,
    this.sup,
    this.preSub,
    this.preSup,
  });

  /// The base; null for scripts with nothing before them (`^2`).
  final MathNode? base;

  /// Subscript.
  final MathNode? sub;

  /// Superscript.
  final MathNode? sup;

  /// Pre-subscript (`\sideset`, `\prescript`).
  final MathNode? preSub;

  /// Pre-superscript.
  final MathNode? preSup;

  @override
  String get kind => 'scripts';

  @override
  List<(String, MathNode?)> get slots => [
    ('presub', preSub),
    ('presup', preSup),
    ('base', base),
    ('sub', sub),
    ('sup', sup),
  ];
}

/// A radical: `\sqrt[index]{body}`.
final class SqrtNode extends MathNode {
  /// Creates a radical.
  const SqrtNode(super.span, this.body, {this.index});

  /// Radicand.
  final MathNode body;

  /// Root index, or null.
  final MathNode? index;

  @override
  String get kind => 'sqrt';

  @override
  List<(String, MathNode?)> get slots => [('index', index), ('body', body)];
}

/// A large operator: a symbol (`\sum`) or a name (`\lim`, `\operatorname`).
final class OpNode extends MathNode {
  /// Creates an operator.
  const OpNode(
    super.span,
    this.body, {
    required this.isSymbol,
    required this.limitsByDefault,
    this.limits = LimitsMode.auto,
    this.command,
    this.smashLimits,
  });

  /// The operator: a [SymbolNode] for symbols, a row for names.
  final MathNode body;

  /// Whether [body] is a single large symbol.
  final bool isSymbol;

  /// Whether limits go above/below in display style by default.
  final bool limitsByDefault;

  /// Explicit `\limits` / `\nolimits` / `\displaylimits`.
  final LimitsMode limits;

  /// The command, e.g. `\sum`.
  final String? command;

  /// mathtools' `\smashoperator`: which sides' limits take no width
  /// (`lr`, `l`, `r`), or null.
  final String? smashLimits;

  /// A copy with a different [limits] mode.
  OpNode withLimits(LimitsMode mode, SourceSpan span) => OpNode(
    span,
    body,
    isSymbol: isSymbol,
    limitsByDefault: limitsByDefault,
    limits: mode,
    command: command,
    smashLimits: smashLimits,
  );

  /// A copy whose limits overhang on [sides] (`\smashoperator`).
  OpNode withSmashedLimits(String sides) => OpNode(
    span,
    body,
    isSymbol: isSymbol,
    limitsByDefault: limitsByDefault,
    limits: limits,
    command: command,
    smashLimits: sides,
  );

  @override
  String get kind => 'op';

  @override
  Map<String, Object?> get props => {
    'symbol': isSymbol,
    'defaultLimits': limitsByDefault,
    'limits': limits == LimitsMode.auto ? null : limits.name,
    'cmd': command,
  };

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\left … \middle … \right`.
final class LeftRightNode extends MathNode {
  /// Creates a delimited group.
  const LeftRightNode(
    super.span,
    this.left,
    this.right,
    this.body, {
    this.incomplete = false,
  });

  /// Left delimiter (`.` for none).
  final String left;

  /// Right delimiter (`.` for none).
  final String right;

  /// Content, possibly containing [MiddleNode]s.
  final RowNode body;

  /// `\right` was missing at the end of input.
  final bool incomplete;

  @override
  String get kind => 'leftright';

  @override
  Map<String, Object?> get props => {
    'left': left,
    'right': right,
    'incomplete': incomplete,
  };

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\middle` delimiter inside a [LeftRightNode].
final class MiddleNode extends MathNode {
  /// Creates a middle delimiter.
  const MiddleNode(super.span, this.delim);

  /// The delimiter.
  final String delim;

  @override
  String get kind => 'middle';

  @override
  Map<String, Object?> get props => {'delim': delim};
}

/// A delimiter of fixed size: `\big(`, `\Biggr]`.
final class DelimSizeNode extends MathNode {
  /// Creates a sized delimiter.
  const DelimSizeNode(super.span, this.delim, this.size, this.atom);

  /// The delimiter.
  final String delim;

  /// 1 (`\big`) to 4 (`\Bigg`).
  final int size;

  /// Atom class: open (`l`), close (`r`), rel (`m`) or ord (plain).
  final AtomType atom;

  @override
  String get kind => 'delimsize';

  @override
  Map<String, Object?> get props => {
    'delim': delim,
    'size': size,
    'atom': atom.name,
  };
}

/// An accent over or under a base: `\hat`, `\widetilde`, `\overrightarrow`,
/// `\utilde`, and text accents.
final class AccentNode extends MathNode {
  /// Creates an accent.
  const AccentNode(
    super.span,
    this.base,
    this.accent, {
    this.stretchy = false,
    this.under = false,
    this.command,
    this.skew = 0,
  });

  /// The accented node.
  final MathNode base;

  /// The accent: a spacing Unicode character (`^`, `˜`, `→`) or, for
  /// stretchy shapes without one, a name (`overgroup`).
  final String accent;

  /// Stretches to the base width.
  final bool stretchy;

  /// Drawn below the base.
  final bool under;

  /// The command.
  final String? command;

  /// `\skew{n}…`: the accent moved right by this many mu.
  final double skew;

  @override
  String get kind => 'accent';

  @override
  Map<String, Object?> get props => {
    'accent': accent,
    'stretchy': stretchy,
    'under': under,
    'cmd': command,
    'skew': skew == 0 ? null : skew,
  };

  @override
  List<(String, MathNode?)> get slots => [('', base)];
}

/// `\overline` / `\underline`.
final class LineNode extends MathNode {
  /// Creates an over- or underline.
  const LineNode(super.span, this.body, {required this.over});

  /// The content.
  final MathNode body;

  /// Over (true) or under (false).
  final bool over;

  @override
  String get kind => over ? 'overline' : 'underline';

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\overbrace` / `\underbrace` and similar stretchy braces. A label is a
/// script on the enclosing [ScriptsNode].
final class BraceNode extends MathNode {
  /// Creates a horizontal brace.
  const BraceNode(super.span, this.body, this.brace, {required this.over});

  /// The content.
  final MathNode body;

  /// The brace character (`⏞`, `⏟`, `⏠`, `⏡`).
  final String brace;

  /// Above (true) or below (false).
  final bool over;

  @override
  String get kind => 'brace';

  @override
  Map<String, Object?> get props => {'brace': brace, 'over': over};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\overset`, `\underset`, `\stackrel`: a base with material stacked
/// above and/or below at script size.
final class OverUnderNode extends MathNode {
  /// Creates a stacked node.
  const OverUnderNode(
    super.span,
    this.base, {
    this.over,
    this.under,
    this.atom,
  });

  /// The base.
  final MathNode base;

  /// Above.
  final MathNode? over;

  /// Below.
  final MathNode? under;

  /// Atom class of the result; null means the base's class.
  final AtomType? atom;

  @override
  String get kind => 'overunder';

  @override
  Map<String, Object?> get props => {'atom': atom?.name};

  @override
  List<(String, MathNode?)> get slots => [
    ('over', over),
    ('base', base),
    ('under', under),
  ];
}

/// An extensible arrow with labels: `\xrightarrow[below]{above}`.
final class ExtArrowNode extends MathNode {
  /// Creates an extensible arrow.
  const ExtArrowNode(super.span, this.command, {this.above, this.below});

  /// The command, which names the arrow shape.
  final String command;

  /// Label above.
  final MathNode? above;

  /// Label below.
  final MathNode? below;

  @override
  String get kind => 'xarrow';

  @override
  Map<String, Object?> get props => {'cmd': command};

  @override
  List<(String, MathNode?)> get slots => [('above', above), ('below', below)];
}

/// A box around, through or behind content: `\boxed`, `\fbox`,
/// `\colorbox`, `\fcolorbox`, `\cancel`, `\bcancel`, `\xcancel`, `\sout`,
/// `\cancelto`, `\angl`, `\phase`, `\longdiv`, `\textcircled`.
final class EncloseNode extends MathNode {
  /// Creates an enclosure.
  const EncloseNode(
    super.span,
    this.body,
    this.notations, {
    this.background,
    this.borderColor,
    this.target,
    this.command,
    this.padding,
    this.ruleWidth,
    this.shadowSize,
  });

  /// The content.
  final MathNode body;

  /// Space between the frame and the content (`\fboxsep`), when set.
  final Dimension? padding;

  /// The frame's thickness (`\fboxrule`), when set.
  final Dimension? ruleWidth;

  /// Offset of the bottom and right rules of a shadow box.
  final Dimension? shadowSize;

  /// MathML-style notations: `box`, `updiagonalstrike`,
  /// `downdiagonalstrike`, `horizontalstrike`, `updiagonalarrow`, `actuarial`,
  /// `phasorangle`, `longdiv`, `circle`, `roundedbox`.
  final Set<String> notations;

  /// Fill colour.
  final LatexColor? background;

  /// Border colour.
  final LatexColor? borderColor;

  /// `\cancelto` target value.
  final MathNode? target;

  /// The command.
  final String? command;

  @override
  String get kind => 'enclose';

  @override
  Map<String, Object?> get props => {
    'notation': (notations.toList()..sort()).join(','),
    'bg': background,
    'border': borderColor,
    'cmd': command,
    'pad': padding,
    'rule': ruleWidth,
    'shadow': shadowSize,
  };

  @override
  List<(String, MathNode?)> get slots => [('', body), ('to', target)];
}

/// `\phantom`, `\hphantom`, `\vphantom`: invisible content that keeps some
/// of its size.
final class PhantomNode extends MathNode {
  /// Creates a phantom.
  const PhantomNode(
    super.span,
    this.body, {
    this.keepWidth = true,
    this.keepHeight = true,
  });

  /// The invisible content.
  final MathNode body;

  /// Keeps the content's width (false for `\vphantom`).
  final bool keepWidth;

  /// Keeps the content's height and depth (false for `\hphantom`).
  final bool keepHeight;

  @override
  String get kind => 'phantom';

  @override
  Map<String, Object?> get props => {'width': keepWidth, 'height': keepHeight};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\smash`: content whose height and/or depth count as zero.
final class SmashNode extends MathNode {
  /// Creates a smash.
  const SmashNode(
    super.span,
    this.body, {
    this.height = true,
    this.depth = true,
  });

  /// The content.
  final MathNode body;

  /// Zero the height (`\smash` and `\smash[t]`).
  final bool height;

  /// Zero the depth (`\smash` and `\smash[b]`).
  final bool depth;

  @override
  String get kind => 'smash';

  @override
  Map<String, Object?> get props => {'height': height, 'depth': depth};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\llap`, `\rlap`, `\clap` and their `\math…` forms: zero-width content
/// overlapping its neighbours.
final class LapNode extends MathNode {
  /// Creates a lap.
  const LapNode(super.span, this.body, this.side, {this.command});

  /// The command, e.g. `\mathllap`.
  final String? command;

  /// The content.
  final MathNode body;

  /// `left`, `right` or `center`.
  final String side;

  @override
  String get kind => 'lap';

  @override
  Map<String, Object?> get props => {'side': side};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// graphicx's `\reflectbox` (its argument is text, as a box's) and
/// `\mathreflectbox` (math): content mirrored left to right.
final class ReflectNode extends MathNode {
  /// Creates a reflected box.
  const ReflectNode(super.span, this.body, {this.command = r'\reflectbox'});

  /// The command, `\reflectbox` or `\mathreflectbox`.
  final String command;

  /// The content.
  final MathNode body;

  @override
  String get kind => 'reflect';

  @override
  Map<String, Object?> get props => {'command': command};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\raisebox`, `\raise`, `\lower`.
final class RaiseNode extends MathNode {
  /// Creates a raised box.
  const RaiseNode(
    super.span,
    this.body,
    this.shift, {
    this.byHeight = 0,
    this.byDepth = 0,
    this.byWidth = 0,
  });

  /// The content.
  final MathNode body;

  /// Upward shift (negative lowers).
  final Dimension shift;

  /// Added to [shift]: multiples of the content's height, depth and width
  /// (`\raisebox{-0.5\height}`).
  final double byHeight, byDepth, byWidth;

  @override
  String get kind => 'raise';

  @override
  Map<String, Object?> get props => {
    'shift': shift,
    'height': byHeight == 0 ? null : byHeight,
    'depth': byDepth == 0 ? null : byDepth,
    'width': byWidth == 0 ? null : byWidth,
  };

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\vcenter`: content centred on the math axis.
final class VCenterNode extends MathNode {
  /// Creates a centred box.
  const VCenterNode(super.span, this.body);

  /// The content.
  final MathNode body;

  @override
  String get kind => 'vcenter';

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

// ---------------------------------------------------------------------------
// Style changes

/// `\displaystyle` and friends: the rest of the group in another style.
final class StyleNode extends MathNode {
  /// Creates a style change.
  const StyleNode(
    super.span,
    this.style,
    this.body, {
    this.cramped = false,
    this.inheritStyle = false,
  });

  /// The new style.
  final MathStyle style;

  /// Affected content.
  final RowNode body;

  /// mathtools' `\cramped`: the cramped form of the style (superscripts
  /// lower, as in a denominator).
  final bool cramped;

  /// Keep the surrounding style ([style] is not used): `\cramped{…}`
  /// without a style.
  final bool inheritStyle;

  @override
  String get kind => 'style';

  @override
  Map<String, Object?> get props => {
    'style': inheritStyle ? null : style.name,
    'cramped': cramped ? true : null,
  };

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\tiny` … `\Huge`: the rest of the group at another size.
final class SizeNode extends MathNode {
  /// Creates a size change.
  const SizeNode(super.span, this.size, this.body);

  /// 1 (`\tiny`) … 6 (`\normalsize`) … 11 (`\Huge`).
  final int size;

  /// Affected content.
  final RowNode body;

  @override
  String get kind => 'size';

  @override
  Map<String, Object?> get props => {'size': size};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// A font change: `\mathbb{…}`, `\textbf{…}`, `\bf`, `\boldsymbol`, `\emph`.
final class FontNode extends MathNode {
  /// Creates a font change.
  const FontNode(super.span, this.font, this.body);

  /// The font command without backslash: `mathbb`, `mathcal`, `mathscr`,
  /// `mathfrak`, `mathsf`, `mathtt`, `mathit`, `mathrm`, `mathbf`,
  /// `mathnormal`, `boldsymbol`, `pmb`, `textrm`, `textsf`, `texttt`,
  /// `textbf`, `textmd`, `textit`, `textup`, `textsc`, `textnormal`, `emph`.
  final String font;

  /// Affected content.
  final MathNode body;

  @override
  String get kind => 'font';

  @override
  Map<String, Object?> get props => {'font': font};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// A colour change: `\textcolor{c}{…}` or `\color{c}` (rest of group).
final class ColorNode extends MathNode {
  /// Creates a colour change.
  const ColorNode(super.span, this.color, this.body);

  /// The colour.
  final LatexColor color;

  /// Affected content.
  final MathNode body;

  @override
  String get kind => 'color';

  @override
  Map<String, Object?> get props => {'color': color};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// Text mode: `\text{…}`, `\mbox{…}`, `\hbox{…}`. The body holds
/// [TextNode] runs and math islands (`$…$`).
final class TextGroupNode extends MathNode {
  /// Creates a text-mode group.
  const TextGroupNode(super.span, this.body, {this.command});

  /// The content.
  final RowNode body;

  /// The command.
  final String? command;

  @override
  String get kind => 'textgroup';

  @override
  Map<String, Object?> get props => {'cmd': command};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// Forces an atom class: `\mathbin{…}`, `\mathrel{…}`, `\mathord{…}`,
/// `\mathopen`, `\mathclose`, `\mathpunct`, `\mathinner`.
final class ClassNode extends MathNode {
  /// Creates a class override.
  const ClassNode(super.span, this.atom, this.body);

  /// The forced class.
  final AtomType atom;

  /// The content.
  final MathNode body;

  @override
  String get kind => 'class';

  @override
  Map<String, Object?> get props => {'atom': atom.name};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\mathchoice{D}{T}{S}{SS}`: content chosen by the current style.
final class MathChoiceNode extends MathNode {
  /// Creates a style-dependent choice.
  const MathChoiceNode(
    super.span,
    this.display,
    this.text,
    this.script,
    this.scriptScript,
  );

  /// Display style content.
  final MathNode display;

  /// Text style content.
  final MathNode text;

  /// Script style content.
  final MathNode script;

  /// Scriptscript style content.
  final MathNode scriptScript;

  @override
  String get kind => 'mathchoice';

  @override
  List<(String, MathNode?)> get slots => [
    ('d', display),
    ('t', text),
    ('s', script),
    ('ss', scriptScript),
  ];
}

// ---------------------------------------------------------------------------
// Arrays and environments

/// The layout family of an [ArrayNode].
enum ArrayKind {
  /// `array`, `darray`, `subarray`: explicit column spec.
  array,

  /// `matrix` family and `smallmatrix`.
  matrix,

  /// `cases` family: left column math, right column often text.
  cases,

  /// `aligned`, `align`, `alignat`, `split`, `eqnarray`: alternating
  /// right/left aligned columns.
  aligned,

  /// `gathered`, `gather`: centred rows.
  gathered,

  /// `equation`: one centred row.
  equation,

  /// `multline`: first row left, last right, middle centred.
  multline,

  /// `CD`: commutative diagram.
  cd,

  /// `\substack`: centred rows at script size.
  substack,
}

/// A column separator line style.
enum LineStyle {
  /// Solid line.
  solid,

  /// Dashed line.
  dashed,
}

/// One entry of an array column specification.
sealed class ColumnSpec {
  const ColumnSpec();
}

/// A content column: `l`, `c` or `r`, or a paragraph column `p{w}`,
/// `m{w}`, `b{w}` whose text-mode cells break into lines [width] wide
/// (aligned to the row at their top, middle or bottom line).
final class AlignColumn extends ColumnSpec {
  /// Creates a column.
  const AlignColumn(this.align, {this.width, this.before, this.after});

  /// `l`, `c`, `r`, or `p`, `m`, `b` for paragraph columns.
  final String align;

  /// The line width of a paragraph column; null for `l`, `c`, `r`.
  final Dimension? width;

  /// The array package's `>{…}`: TeX put at the start of each cell.
  final String? before;

  /// The array package's `<{…}`: TeX put at the end of each cell.
  final String? after;

  /// Whether this is a paragraph column (`p`, `m`, `b`).
  bool get isParagraph => width != null;

  /// How a paragraph column's lines sit: `c` after `>{\centering}`, `r`
  /// after `>{\raggedleft}`, `l` after `>{\raggedright}`, else `j`
  /// (justified, as TeX sets paragraphs).
  String get lineAlign {
    final code = before ?? '';
    if (code.contains(r'\centering')) return 'c';
    if (code.contains(r'\raggedleft')) return 'r';
    if (code.contains(r'\raggedright')) return 'l';
    return 'j';
  }

  /// Whether `>{$}` and `<{$}` make the cells math.
  bool get isMathColumn => before?.trim() == r'$' && after?.trim() == r'$';

  /// This column with [before] and [after] set.
  AlignColumn withCode({String? before, String? after}) => AlignColumn(
    align,
    width: width,
    before: before ?? this.before,
    after: after ?? this.after,
  );

  @override
  String toString() =>
      '${before == null ? '' : '>{$before}'}'
      '${width == null ? align : '$align{$width}'}'
      '${after == null ? '' : '<{$after}'}';
}

/// A vertical rule between columns: `|` or `:`.
final class SeparatorColumn extends ColumnSpec {
  /// Creates a separator.
  const SeparatorColumn(this.style);

  /// Line style.
  final LineStyle style;

  @override
  String toString() => style == LineStyle.solid ? '|' : ':';
}

/// `@{…}`: material replacing the inter-column space.
final class SpacerColumn extends ColumnSpec {
  /// Creates a spacer.
  const SpacerColumn(this.content);

  /// The material.
  final RowNode content;

  @override
  String toString() => '@{${content.dump()}}';
}

/// A horizontal rule between rows.
final class HLine {
  /// Creates a rule. [fromColumn]/[toColumn] limit a `\cline` (1-based,
  /// inclusive); null means full width.
  const HLine(
    this.style, {
    this.fromColumn,
    this.toColumn,
    this.thickness = 1,
    this.spaceAbove = 0,
    this.spaceBelow = 0,
    this.command,
  });

  /// Line style.
  final LineStyle style;

  /// Thickness as a multiple of the default rule width (booktabs rules are
  /// heavier or lighter); 0 draws nothing (`\addlinespace`).
  final double thickness;

  /// Space above and below the rule, in em (booktabs pads its rules).
  final double spaceAbove, spaceBelow;

  /// The command that made it when it is not `\hline`, `\hdashline` or
  /// `\cline` (`\toprule`, `\midrule`, `\bottomrule`, `\cmidrule`,
  /// `\addlinespace`), for writing it back.
  final String? command;

  /// First column for `\cline`.
  final int? fromColumn;

  /// Last column for `\cline`.
  final int? toColumn;

  @override
  String toString() {
    if (command != null) {
      final name = command!.substring(1);
      return fromColumn == null ? name : '$name$fromColumn-$toColumn';
    }
    final s = style == LineStyle.solid ? 'hline' : 'hdashline';
    return fromColumn == null ? s : 'cline$fromColumn-$toColumn';
  }
}

/// One row of an [ArrayNode].
final class ArrayRow {
  /// Creates a row.
  const ArrayRow(
    this.cells, {
    this.gap,
    this.linesAbove = const [],
    this.tag,
    this.label,
    this.numbered = false,
  });

  /// The cells.
  final List<MathNode> cells;

  /// Extra space after this row (`\\[1em]`).
  final Dimension? gap;

  /// Rules drawn above this row.
  final List<HLine> linesAbove;

  /// `\tag` for this row.
  final TagNode? tag;

  /// `\label` for this row.
  final String? label;

  /// Whether this row gets an automatic equation number.
  final bool numbered;
}

/// A tabular structure: arrays, matrices, aligned equations, cases, `CD`.
final class ArrayNode extends MathNode {
  /// Creates an array.
  const ArrayNode(
    super.span,
    this.environment,
    this.arrayKind,
    this.rows, {
    this.columns = const [],
    this.linesBelow = const [],
    this.leftDelim,
    this.rightDelim,
    this.style,
    this.arrayStretch,
    this.incomplete = false,
    this.container,
    this.position,
    this.columnSep,
    this.jot,
  });

  /// Environment name (`pmatrix`, `align*`) or command (`\substack`,
  /// plain TeX's `\matrix`).
  final String environment;

  /// Layout family.
  final ArrayKind arrayKind;

  /// Rows.
  final List<ArrayRow> rows;

  /// Column specification for `array`-like environments. For starred
  /// matrices (`pmatrix*[r]`) a single entry applies to every column.
  /// Empty when the environment's default applies.
  final List<ColumnSpec> columns;

  /// Rules below the last row.
  final List<HLine> linesBelow;

  /// Surrounding left delimiter (`(` for `pmatrix`, `{` for `cases`).
  final String? leftDelim;

  /// Surrounding right delimiter.
  final String? rightDelim;

  /// Forced style (`smallmatrix` → script, `dcases` → display).
  final MathStyle? style;

  /// Row-height factor from `\def\arraystretch{…}`, or null.
  final double? arrayStretch;

  /// `\end` was missing at the end of input.
  final bool incomplete;

  /// An environment around this one that only wraps it (`subequations`,
  /// `fleqn`): this environment keeps its numbers, and toLatex writes the
  /// wrapper back.
  final String? container;

  /// Vertical position (`\begin{aligned}[t]`, `\begin{array}[b]`): `t`
  /// puts the first row's baseline on the surrounding baseline, `b` the
  /// last row's; null centres the array on the math axis.
  final String? position;

  /// The space on each side of a column (`\arraycolsep`, `\tabcolsep`),
  /// when set; null uses the environment's default.
  final Dimension? columnSep;

  /// Extra space between the rows of alignments (`\jot`), when set.
  final Dimension? jot;

  /// This array with the given position (null keeps the current one).
  ArrayNode withPosition(String? position) => ArrayNode(
    span,
    environment,
    arrayKind,
    rows,
    columns: columns,
    linesBelow: linesBelow,
    leftDelim: leftDelim,
    rightDelim: rightDelim,
    style: style,
    arrayStretch: arrayStretch,
    incomplete: incomplete,
    container: container,
    position: position ?? this.position,
    columnSep: columnSep,
    jot: jot,
  );

  @override
  String get kind => 'array';

  @override
  Map<String, Object?> get props => {
    'env': environment,
    'kind': arrayKind.name,
    'cols': columns.isEmpty ? null : columns.join(),
    'left': leftDelim,
    'right': rightDelim,
    'style': style?.name,
    'stretch': arrayStretch,
    'incomplete': incomplete,
    'container': container,
    'pos': position,
    'colsep': columnSep,
    'jot': jot,
  };

  @override
  List<(String, MathNode?)> get slots => [
    for (var r = 0; r < rows.length; r++) ...[
      for (var c = 0; c < rows[r].cells.length; c++)
        ('r${r}c$c', rows[r].cells[c]),
      if (rows[r].tag != null) ('r${r}tag', rows[r].tag),
    ],
  ];

  @override
  void _dump(StringBuffer b) {
    b.write('(array');
    MathNode._dumpProps(b, props);
    for (final row in rows) {
      b.write(' (tr');
      for (final line in row.linesAbove) {
        b.write(' $line');
      }
      if (row.gap != null) b.write(' gap=${row.gap}');
      if (row.numbered) b.write(' numbered');
      if (row.label != null) b.write(' label="${row.label}"');
      for (final cell in row.cells) {
        b.write(' ');
        cell._dump(b);
      }
      if (row.tag != null) {
        b.write(' tag:');
        row.tag!._dump(b);
      }
      b.write(')');
    }
    for (final line in linesBelow) {
      b.write(' $line');
    }
    b.write(')');
  }
}

/// `\multicolumn{n}{spec}{body}`: a cell spanning [count] columns.
final class MultiColumnNode extends MathNode {
  /// Creates a spanning cell.
  const MultiColumnNode(super.span, this.count, this.columns, this.body);

  /// Number of columns spanned.
  final int count;

  /// Column specification for the spanning cell.
  final List<ColumnSpec> columns;

  /// Cell content.
  final MathNode body;

  @override
  String get kind => 'multicolumn';

  @override
  Map<String, Object?> get props => {'count': count, 'cols': columns.join()};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// multirow's `\multirow[vpos]{rows}{width}[vmove]{text}`: text set across
/// several rows of a table, centred on them by default.
final class MultiRowNode extends MathNode {
  /// Creates a cell spanning [count] rows (negative: the rows above).
  const MultiRowNode(
    super.span,
    this.count,
    this.body, {
    this.position,
    this.width,
    this.move,
  });

  /// Rows spanned, counting this one; negative counts go upward.
  final int count;

  /// The text.
  final MathNode body;

  /// `t`, `b` or null (centred): which spanned row's baseline the text
  /// takes.
  final String? position;

  /// A paragraph width the text wraps to; null for its natural width
  /// (`*`).
  final Dimension? width;

  /// Raised by this much (multirow's `vmove`).
  final Dimension? move;

  @override
  String get kind => 'multirow';

  @override
  Map<String, Object?> get props => {
    'count': count,
    'pos': position,
    'width': width?.toString(),
    'move': move?.toString(),
  };

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// The table layer to which a background color applies.
enum TableColorTarget { cell, spanRow, row, column }

/// A colortbl background directive inside an alignment.
final class CellColorNode extends MathNode {
  /// Creates a table background fill.
  const CellColorNode(
    super.span,
    this.color, {
    this.target = TableColorTarget.cell,
  });

  /// Fill colour.
  final LatexColor color;

  /// `\rowcolor`: the fill covers the whole row.
  bool get wholeRow => target == TableColorTarget.row;

  /// Cell colors take precedence over row colors, then column colors.
  final TableColorTarget target;

  @override
  String get kind => 'cellcolor';

  @override
  Map<String, Object?> get props => {
    'color': color,
    'row': wholeRow,
    if (target == TableColorTarget.column) 'column': true,
    if (target == TableColorTarget.spanRow) 'spanRow': true,
  };
}

/// An arrow cell in a `CD` diagram: `@>a>b>`, `@VVV`, `@=`, `@.`.
final class CdArrowNode extends MathNode {
  /// Creates a CD arrow.
  const CdArrowNode(super.span, this.direction, {this.first, this.second});

  /// `right`, `left`, `up`, `down`, `equals` (horizontal `=`),
  /// `vequals` (vertical `|`), or `none` (`@.`).
  final String direction;

  /// Label above (horizontal) or left (vertical).
  final MathNode? first;

  /// Label below (horizontal) or right (vertical).
  final MathNode? second;

  @override
  String get kind => 'cdarrow';

  @override
  Map<String, Object?> get props => {'dir': direction};

  @override
  List<(String, MathNode?)> get slots => [('a', first), ('b', second)];
}

// ---------------------------------------------------------------------------
// Numbering, links, hooks

/// `\tag{…}` / `\tag*{…}`.
final class TagNode extends MathNode {
  /// Creates a tag.
  const TagNode(
    super.span,
    this.body, {
    this.starred = false,
    this.left = false,
  });

  /// The tag text (text mode).
  final RowNode body;

  /// `\tag*`: no parentheses.
  final bool starred;

  /// plain TeX's `\leqno`: the number goes at the left margin.
  final bool left;

  @override
  String get kind => 'tag';

  @override
  Map<String, Object?> get props => {'starred': starred, 'left': left};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\ref{name}` / `\eqref{name}`; resolved against a document at layout.
final class RefNode extends MathNode {
  /// Creates a reference.
  const RefNode(super.span, this.name, {this.parenthesized = false});

  /// The label referred to.
  final String name;

  /// `\eqref`: shown in parentheses.
  final bool parenthesized;

  @override
  String get kind => 'ref';

  @override
  Map<String, Object?> get props => {'name': name, 'eq': parenthesized};
}

/// `\href{url}{…}` and `\url{…}`.
final class LinkNode extends MathNode {
  /// Creates a link.
  const LinkNode(super.span, this.url, this.body);

  /// Target URL.
  final String url;

  /// Link content.
  final MathNode body;

  @override
  String get kind => 'link';

  @override
  Map<String, Object?> get props => {'url': url};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

/// `\htmlClass`, `\htmlId`, `\htmlStyle`, `\htmlData`, `\class`: a hook the
/// renderer maps to theme classes, ids or semantic tags.
final class HtmlNode extends MathNode {
  /// Creates a hook.
  const HtmlNode(super.span, this.attribute, this.value, this.body);

  /// `class`, `id`, `style` or `data`.
  final String attribute;

  /// The attribute value.
  final String value;

  /// Wrapped content.
  final MathNode body;

  @override
  String get kind => 'html';

  @override
  Map<String, Object?> get props => {'attr': attribute, 'value': value};

  @override
  List<(String, MathNode?)> get slots => [('', body)];
}

// ---------------------------------------------------------------------------
// Line control

/// `\\` or `\newline` outside an environment: start a new line.
final class LineBreakNode extends MathNode {
  /// Creates a line break.
  const LineBreakNode(super.span, {this.gap, this.command});

  /// Extra vertical space (`\\[2pt]`).
  final Dimension? gap;

  /// `\newline`, or null for `\\` (in an array cell `\\` ends the row,
  /// `\newline` breaks the line inside it).
  final String? command;

  @override
  String get kind => 'newline';

  @override
  Map<String, Object?> get props => {'gap': gap};
}

/// A break opportunity or prohibition: `\allowbreak`, `\nobreak`,
/// `\penalty`, `\linebreak`, `\nolinebreak`.
final class BreakNode extends MathNode {
  /// Creates a break control. [penalty] follows TeX: ≤ −10000 forces a break,
  /// ≥ 10000 forbids one.
  const BreakNode(super.span, this.penalty, {this.command});

  /// TeX penalty.
  final int penalty;

  /// The command.
  final String? command;

  @override
  String get kind => 'break';

  @override
  Map<String, Object?> get props => {'penalty': penalty, 'cmd': command};
}

// ---------------------------------------------------------------------------
// Problems

/// Input that could not be understood. The rest of the formula renders; this
/// node shows [raw] in the error style.
final class ErrorNode extends MathNode {
  /// Creates an error node.
  const ErrorNode(super.span, this.code, this.message, this.raw);

  /// Diagnostic code.
  final String code;

  /// Human-readable message.
  final String message;

  /// The offending source text.
  final String raw;

  @override
  String get kind => 'error';

  @override
  Map<String, Object?> get props => {'code': code, 'raw': raw};
}

/// A placeholder for input that has not arrived yet: a missing argument
/// at the end of input, or a half-typed command (`\fra`).
final class IncompleteNode extends MathNode {
  /// Creates a placeholder.
  const IncompleteNode(super.span, {this.partial = ''});

  /// What was typed so far (`\fra`), empty for a missing argument.
  final String partial;

  @override
  String get kind => 'incomplete';

  @override
  Map<String, Object?> get props => {
    'partial': partial.isEmpty ? null : partial,
  };
}
