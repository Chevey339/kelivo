import '../ast/values.dart';

/// How an incomplete (still streaming) part of a formula is shown.
enum IncompleteStyle {
  /// Not shown: takes no space.
  hide,

  /// A small grey placeholder box.
  placeholder,

  /// What has been typed so far (`\fra`), in the placeholder colour; a
  /// missing argument shows nothing.
  show,
}

/// Base direction of text runs (`\text{…}`) — how neutral characters
/// and mixed-direction words inside a run are ordered.
enum TextRunDirection {
  /// Each run from its first strong character (so `(1)` stays `(1)` in
  /// right-to-left math); in `Math` widgets with left-to-right math, the
  /// surrounding `Directionality`.
  auto,

  /// Left to right.
  ltr,

  /// Right to left.
  rtl,
}

/// What a symbol no math font has becomes.
enum MissingGlyphs {
  /// A text run (the host's text engine may find it in a system font).
  shape,

  /// A visible outlined box, for symbols in math blocks.
  box,
}

/// Reading direction of the math itself.
enum MathDirection {
  /// Left to right (the default, also inside right-to-left text).
  ltr,

  /// Right to left, for Arabic mathematical notation: the formula is
  /// mirrored, directional symbols (brackets, radicals, ∑, ∫, arrows, <)
  /// are drawn mirrored, numbers and text keep their own direction.
  rtl,
}

/// How numbers are written.
enum DigitStyle {
  /// 0123456789.
  western,

  /// ٠١٢٣٤٥٦٧٨٩ (Arabic-Indic), with ٫ and ٬ as separators.
  arabicIndic,

  /// ۰۱۲۳۴۵۶۷۸۹ (Extended Arabic-Indic, Persian and Urdu), with ٫ and ٬.
  persian,
}

/// Arabic names for common operators, as used in Arabic-language school
/// mathematics (Mashriq conventions). Have a native reader check them for
/// your audience; pass your own table to [LayoutOptions.operatorNames].
const Map<String, String> arabicOperatorNames = {
  r'\sin': 'جا',
  r'\cos': 'جتا',
  r'\tan': 'ظا',
  r'\cot': 'ظتا',
  r'\sec': 'قا',
  r'\csc': 'قتا',
  r'\lim': 'نها',
  r'\log': 'لو',
};

/// Where a formula may break across lines.
enum LineBreaking {
  /// Display math: [display]; inline math: [tex].
  auto,

  /// TeX's rule: after binary operators and relations.
  tex,

  /// Display style: before binary operators and relations, so each
  /// continuation line starts with its operator; also inside
  /// `\left…\right` and at spaces in `\text`.
  display,

  /// Never break.
  none,
}

/// Options that affect layout.
final class LayoutOptions {
  /// Creates layout options.
  const LayoutOptions({
    this.displayMode = false,
    this.errorColor = const LatexColor(0xFFCC0000),
    this.minRuleThickness = 0,
    this.fleqn = false,
    this.leqno = false,
    this.firstEquationNumber = 1,
    this.labels = const {},
    this.incomplete = IncompleteStyle.hide,
    this.placeholderColor = const LatexColor(0x66888888),
    this.mathDirection = MathDirection.ltr,
    this.digits = DigitStyle.western,
    this.operatorNames = const {},
    this.maxWidth,
    this.lineBreaking = LineBreaking.auto,
    this.continuationIndent = 2,
    this.alignContinuation = true,
    this.showEmptyGroups = false,
    this.repeatOperator = false,
    this.textDirection = TextRunDirection.auto,
    this.classScales = const {},
    this.scriptSizeGlyphs = true,
    this.missingGlyphs = MissingGlyphs.shape,
    this.kashida = true,
    this.recordBreakPoints = false,
  });

  /// Display style (`$$…$$`) rather than text style (`$…$`).
  final bool displayMode;

  /// Colour of error nodes.
  final LatexColor errorColor;

  /// Minimum thickness of rules (fraction bars, radicals, table lines), in
  /// em; thinner rules are thickened so they stay visible.
  final double minRuleThickness;

  /// Display equations aligned left instead of centred.
  final bool fleqn;

  /// Equation numbers on the left.
  final bool leqno;

  /// Number given to the first automatically numbered row.
  final int firstEquationNumber;

  /// Resolved `\label` → number text, for `\ref` / `\eqref`.
  final Map<String, String> labels;

  /// How incomplete input is drawn.
  final IncompleteStyle incomplete;

  /// Colour of incomplete placeholders.
  final LatexColor placeholderColor;

  /// Direction of the math (Arabic notation uses [MathDirection.rtl]).
  final MathDirection mathDirection;

  /// How numbers are written.
  final DigitStyle digits;

  /// Replacement names for named operators, e.g. [arabicOperatorNames].
  /// Keys are commands (`\sin`); values are shaped as text.
  final Map<String, String> operatorNames;

  /// Available width in em. When set, long formulas break into lines
  /// (see [lineBreaking]); a formula that cannot break stays wider.
  final double? maxWidth;

  /// Line-breaking policy.
  final LineBreaking lineBreaking;

  /// Indent of continuation lines, in em, when they are not aligned at a
  /// relation.
  final double continuationIndent;

  /// Align continuation lines at the first relation (`=`) of the first
  /// line, as in hand-set display math.
  final bool alignContinuation;

  /// Draws empty groups (`\frac{}{}`, `x^{}`) as placeholder boxes, for
  /// editors where they are slots waiting for input.
  final bool showEmptyGroups;

  /// When a line breaks before a binary operator or relation (display
  /// line breaking), also show it at the end of the line before — the
  /// convention in some countries (Russia, for one).
  final bool repeatOperator;

  /// Base direction of text runs. Math itself stays left to right unless
  /// [mathDirection] says otherwise.
  final TextRunDirection textDirection;

  /// Size factors for parts marked `\htmlClass{name}{…}`, by class name
  /// (a theme's "sizes per class"): `{'small': 0.8}`.
  final Map<String, double> classScales;

  /// Use the font's script-size glyph designs (`ssty`) in scripts, as TeX
  /// does with cmr7/cmr5. Off matches KaTeX, which scales text-size glyphs.
  final bool scriptSizeGlyphs;

  /// What symbols missing from every math font become.
  final MissingGlyphs missingGlyphs;

  /// Stretch Arabic operator names ([operatorNames]) with kashida (ـ) to
  /// span wide limits, as Arabic notation does (نهـــا).
  final bool kashida;

  /// Record where the formula could break ([MathLayout.breakPoints]), for
  /// debug overlays.
  final bool recordBreakPoints;

  @override
  bool operator ==(Object other) =>
      other is LayoutOptions &&
      other.displayMode == displayMode &&
      other.errorColor == errorColor &&
      other.minRuleThickness == minRuleThickness &&
      other.fleqn == fleqn &&
      other.leqno == leqno &&
      other.firstEquationNumber == firstEquationNumber &&
      _mapEquals(other.labels, labels) &&
      other.incomplete == incomplete &&
      other.placeholderColor == placeholderColor &&
      other.mathDirection == mathDirection &&
      other.digits == digits &&
      _mapEquals(other.operatorNames, operatorNames) &&
      other.maxWidth == maxWidth &&
      other.lineBreaking == lineBreaking &&
      other.continuationIndent == continuationIndent &&
      other.alignContinuation == alignContinuation &&
      other.showEmptyGroups == showEmptyGroups &&
      other.repeatOperator == repeatOperator &&
      other.textDirection == textDirection &&
      _scalesEqual(other.classScales, classScales) &&
      other.scriptSizeGlyphs == scriptSizeGlyphs &&
      other.missingGlyphs == missingGlyphs &&
      other.kashida == kashida &&
      other.recordBreakPoints == recordBreakPoints;

  @override
  int get hashCode => Object.hashAll([
    displayMode,
    errorColor,
    minRuleThickness,
    fleqn,
    leqno,
    firstEquationNumber,
    incomplete,
    placeholderColor,
    mathDirection,
    digits,
    maxWidth,
    lineBreaking,
    continuationIndent,
    alignContinuation,
    showEmptyGroups,
    repeatOperator,
    textDirection,
    classScales.length,
    scriptSizeGlyphs,
    missingGlyphs,
    kashida,
    recordBreakPoints,
    labels.length,
    operatorNames.length,
  ]);

  static bool _scalesEqual(Map<String, double> a, Map<String, double> b) =>
      identical(a, b) ||
      (a.length == b.length && a.entries.every((e) => b[e.key] == e.value));

  static bool _mapEquals(Map<String, String> a, Map<String, String> b) =>
      identical(a, b) ||
      (a.length == b.length && a.entries.every((e) => b[e.key] == e.value));

  /// A copy with the given fields replaced (null keeps the current value).
  LayoutOptions copyWith({
    bool? displayMode,
    LatexColor? errorColor,
    double? minRuleThickness,
    bool? fleqn,
    bool? leqno,
    int? firstEquationNumber,
    Map<String, String>? labels,
    IncompleteStyle? incomplete,
    LatexColor? placeholderColor,
    MathDirection? mathDirection,
    DigitStyle? digits,
    Map<String, String>? operatorNames,
    double? maxWidth,
    LineBreaking? lineBreaking,
    double? continuationIndent,
    bool? alignContinuation,
    bool? showEmptyGroups,
    bool? repeatOperator,
    TextRunDirection? textDirection,
    Map<String, double>? classScales,
    bool? scriptSizeGlyphs,
    MissingGlyphs? missingGlyphs,
    bool? kashida,
    bool? recordBreakPoints,
  }) => LayoutOptions(
    displayMode: displayMode ?? this.displayMode,
    errorColor: errorColor ?? this.errorColor,
    minRuleThickness: minRuleThickness ?? this.minRuleThickness,
    fleqn: fleqn ?? this.fleqn,
    leqno: leqno ?? this.leqno,
    firstEquationNumber: firstEquationNumber ?? this.firstEquationNumber,
    labels: labels ?? this.labels,
    incomplete: incomplete ?? this.incomplete,
    placeholderColor: placeholderColor ?? this.placeholderColor,
    mathDirection: mathDirection ?? this.mathDirection,
    digits: digits ?? this.digits,
    operatorNames: operatorNames ?? this.operatorNames,
    maxWidth: maxWidth ?? this.maxWidth,
    lineBreaking: lineBreaking ?? this.lineBreaking,
    continuationIndent: continuationIndent ?? this.continuationIndent,
    alignContinuation: alignContinuation ?? this.alignContinuation,
    showEmptyGroups: showEmptyGroups ?? this.showEmptyGroups,
    repeatOperator: repeatOperator ?? this.repeatOperator,
    textDirection: textDirection ?? this.textDirection,
    classScales: classScales ?? this.classScales,
    scriptSizeGlyphs: scriptSizeGlyphs ?? this.scriptSizeGlyphs,
    missingGlyphs: missingGlyphs ?? this.missingGlyphs,
    kashida: kashida ?? this.kashida,
    recordBreakPoints: recordBreakPoints ?? this.recordBreakPoints,
  );
}
