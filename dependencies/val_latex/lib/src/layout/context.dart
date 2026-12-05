import '../ast/values.dart';
import '../font/math_font.dart';
import 'items.dart';

/// The layout state that flows down the tree: style, size, colour, font.
final class LayoutContext {
  /// Creates a context.
  const LayoutContext({
    required this.font,
    required this.style,
    this.cramped = false,
    this.sizeMultiplier = 1,
    this.color,
    this.mathFont,
    this.textFont = TextFont.roman,
    this.textMode = false,
  });

  /// The math font.
  final MathFont font;

  /// Current TeX style.
  final MathStyle style;

  /// Cramped styles keep superscripts lower.
  final bool cramped;

  /// Size from `\tiny` … `\Huge` (1 = normal).
  final double sizeMultiplier;

  /// Current colour, or null for the renderer's.
  final LatexColor? color;

  /// Current math font command (`mathbf`, `mathbb`…), or null.
  final String? mathFont;

  /// Current text font.
  final TextFont textFont;

  /// Laying out text-mode material.
  final bool textMode;

  /// Scale relative to the base size: size multiplier × style scale.
  double get scale => sizeMultiplier * styleScale;

  /// 1, `scriptPercentScaleDown`, or `scriptScriptPercentScaleDown`.
  double get styleScale => switch (style) {
    MathStyle.display || MathStyle.text => 1,
    MathStyle.script => font.constant('scriptPercentScaleDown'),
    MathStyle.scriptScript => font.constant('scriptScriptPercentScaleDown'),
  };

  /// Whether the style is display.
  bool get isDisplay => style == MathStyle.display;

  /// Whether the style is script or scriptscript.
  bool get isScript =>
      style == MathStyle.script || style == MathStyle.scriptScript;

  /// A `MATH` constant scaled to this context, in base em.
  double c(String name) => font.constant(name) * scale;

  /// A copy with changes.
  LayoutContext copyWith({
    MathStyle? style,
    bool? cramped,
    double? sizeMultiplier,
    LatexColor? color,
    String? mathFont,
    bool clearMathFont = false,
    TextFont? textFont,
    bool? textMode,
  }) => LayoutContext(
    font: font,
    style: style ?? this.style,
    cramped: cramped ?? this.cramped,
    sizeMultiplier: sizeMultiplier ?? this.sizeMultiplier,
    color: color ?? this.color,
    mathFont: clearMathFont ? null : (mathFont ?? this.mathFont),
    textFont: textFont ?? this.textFont,
    textMode: textMode ?? this.textMode,
  );

  /// Style for superscripts.
  LayoutContext get sup => copyWith(style: _smaller(style));

  /// Style for subscripts (cramped).
  LayoutContext get sub => copyWith(style: _smaller(style), cramped: true);

  /// Style for numerators.
  LayoutContext get numerator => copyWith(style: _fractionPart(style));

  /// Style for denominators (cramped).
  LayoutContext get denominator =>
      copyWith(style: _fractionPart(style), cramped: true);

  /// Text mode at the current size (a `\text` inside a subscript stays
  /// small): the style's scale is folded into the size multiplier.
  LayoutContext get textModeHere =>
      copyWith(textMode: true, style: MathStyle.text, sizeMultiplier: scale);

  /// This style, cramped.
  LayoutContext get cramp => copyWith(cramped: true);

  static MathStyle _smaller(MathStyle s) => switch (s) {
    MathStyle.display || MathStyle.text => MathStyle.script,
    _ => MathStyle.scriptScript,
  };

  static MathStyle _fractionPart(MathStyle s) => switch (s) {
    MathStyle.display => MathStyle.text,
    MathStyle.text => MathStyle.script,
    _ => MathStyle.scriptScript,
  };

  /// Converts [d] to base em in this context.
  ///
  /// `em` and `mu` follow the current size; `ex` uses the font's x-height;
  /// absolute units assume TeX's 10pt base size, as KaTeX does. Never
  /// more than TeX's `\maxdimen` (16383.99999pt) either way, whatever
  /// built the node (the parser reports larger lengths and clamps them).
  double length(Dimension d) {
    final em = switch (d.unit) {
      LengthUnit.em => d.value * scale,
      LengthUnit.ex => d.value * font.xHeight * scale,
      LengthUnit.mu => d.value / 18 * scale,
      _ => d.value * d.unit.points / 10,
    };
    if (em.abs() <= maxDimen) return em;
    return em.isNaN ? 0 : em.sign * maxDimen;
  }

  /// TeX's `\maxdimen`, 16383.99999pt, in em at the 10pt base.
  static const maxDimen = 1638.399999;
}
