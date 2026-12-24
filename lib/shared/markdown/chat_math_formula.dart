import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:provider/provider.dart';
import 'package:val_latex_flutter/val_latex_flutter.dart' as latex;

import '../../core/providers/settings_provider.dart';
import '../../core/services/fonts/stix_math_text.dart';
import '../../theme/app_font_weights.dart';
import '../widgets/export_capture_scope.dart';

/// Preserve the selected font for ordinary and extended chat formulas.
class ChatMathFormula extends StatelessWidget {
  ChatMathFormula({super.key, required this.tex, required Math defaultMath})
    : style = defaultMath.textStyle,
      displayMode = defaultMath.mathStyle == MathStyle.display,
      fallback = defaultMath,
      wrap = null,
      _extended = false;

  /// Attempt a completed formula rejected by the standard TeX parser.
  const ChatMathFormula.extended({
    super.key,
    required this.tex,
    required this.style,
    required this.displayMode,
    required this.fallback,
    this.wrap,
  }) : _extended = true;

  final String tex;
  final TextStyle? style;
  final bool displayMode;
  final Widget fallback;
  final Widget Function(Widget math)? wrap;
  final bool _extended;

  @override
  Widget build(BuildContext context) {
    final font = context.select<SettingsProvider?, ChatMathFont>(
      (settings) => settings?.chatMathFont ?? ChatMathFont.standard,
    );
    if (!_extended && font == ChatMathFont.standard) return fallback;
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
    final fonts = latex.MathTextFonts(
      roman: font == ChatMathFont.stixTwo
          ? StixMathText.family
          : latex.MathTextFonts.latinModern.roman,
      fallback: [
        ?effectiveStyle.fontFamily,
        ...?effectiveStyle.fontFamilyFallback,
      ],
    );
    final input = (tex: tex, display: displayMode, extended: _extended);
    // Keep small cards synchronous. A large completed table can take a frame
    // just to parse. An export must be ready when its capture frame paints.
    final background =
        _extended && tex.length >= 4096 && !ExportCaptureScope.of(context);
    return _NativeFormula(
      key: ValueKey((input, background)),
      input: input,
      background: background,
      typography: (
        font: font,
        bold:
            MediaQuery.boldTextOf(context) ||
            (effectiveStyle.fontWeight ?? FontWeight.normal).value >=
                AppFontWeights.semibold.value,
        fonts: fonts,
        direction: Directionality.maybeOf(context) == TextDirection.rtl
            ? latex.TextRunDirection.rtl
            : latex.TextRunDirection.ltr,
      ),
      style: effectiveStyle,
      fallback: fallback,
      wrap: wrap,
    );
  }
}

typedef _MathTypography = ({
  ChatMathFont font,
  bool bold,
  latex.MathTextFonts fonts,
  latex.TextRunDirection direction,
});

typedef _FormulaInput = ({String tex, bool display, bool extended});

latex.ParseResult? _parseFormula(_FormulaInput input) {
  try {
    final parsed = latex.parseLatex(
      input.tex,
      options: latex.ParseOptions(displayMode: input.display, streaming: false),
    );
    if (parsed.hasErrors) return null;
    if (input.extended &&
        (parsed.incomplete ||
            parsed.diagnostics.any((d) => d.code == 'untrusted'))) {
      return null;
    }
    return parsed;
  } catch (_) {
    return null;
  }
}

class _NativeFormula extends StatefulWidget {
  const _NativeFormula({
    super.key,
    required this.input,
    required this.background,
    required this.typography,
    required this.style,
    required this.fallback,
    required this.wrap,
  });

  final _FormulaInput input;
  final bool background;
  final _MathTypography typography;
  final TextStyle style;
  final Widget fallback;
  final Widget Function(Widget math)? wrap;

  @override
  State<_NativeFormula> createState() => _NativeFormulaState();
}

class _NativeFormulaState extends State<_NativeFormula> {
  // The key identifies a parse. Zoom and color only repaint; changing the font
  // or writing direction remeasures the same tree.
  latex.ParseResult? _parsed;
  late latex.ParagraphTextShaper _shaper;
  latex.MathLayout? _layout;

  // Opening a history with multiple big blocks should not start one isolate
  // per block at once. Skip queued work if the source has been replaced.
  static Future<void> _largeParses = Future<void>.value();

  Future<void> _parseInBackground() async {
    if (!mounted) return;
    try {
      final parsed = await compute(
        _parseFormula,
        widget.input,
        debugLabel: 'Chat LaTeX',
      );
      if (!mounted || parsed == null) return;
      setState(() {
        _parsed = parsed;
        _typeset();
      });
    } catch (_) {
      // The source view stays available if the worker could not return a tree.
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.background) {
      _largeParses = _largeParses.then((_) => _parseInBackground());
    } else {
      _parsed = _parseFormula(widget.input);
      _typeset();
    }
  }

  @override
  void didUpdateWidget(_NativeFormula oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.typography != widget.typography) _typeset();
  }

  void _typeset() {
    final parsed = _parsed;
    if (parsed == null) return;
    final typography = widget.typography;
    _shaper = latex.ParagraphTextShaper(typography.fonts);
    try {
      final layout = latex.layoutFormula(
        parsed,
        font: typography.font == ChatMathFont.standard
            ? latex.MathFont.latinModern
            : latex.MathFont.stixTwo,
        shaper: typography.bold ? _BoldTextShaper(_shaper) : _shaper,
        options: latex.LayoutOptions(
          displayMode: widget.input.display,
          textDirection: typography.direction,
        ),
      );
      _layout = typography.bold ? _boldTextLayout(layout) : layout;
    } catch (_) {
      _layout = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final layout = _layout;
    if (layout == null) return widget.fallback;
    final style = widget.style;
    final color = style.color ?? const Color(0xff000000);
    final math = _TypesetGlyphs(
      key: ObjectKey(layout),
      layout: layout,
      result: _parsed!,
      shaper: _shaper,
      fontSize: MediaQuery.textScalerOf(context).scale(style.fontSize ?? 14),
      color: MediaQuery.highContrastOf(context)
          ? color.withValues(alpha: 1)
          : color,
      bold: widget.typography.bold,
      pixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 0,
    );
    return widget.wrap?.call(math) ?? math;
  }
}

// RenderMath emboldens math glyphs. Native paragraphs (such as \text) need
// the same font weight during measurement and painting.
class _BoldTextShaper implements latex.TextShaper {
  const _BoldTextShaper(this.shaper);
  final latex.ParagraphTextShaper shaper;

  @override
  latex.ShapedText shape(String text, latex.TextFont font) =>
      shaper.shape(text, font.copyWith(bold: true));
}

latex.MathLayout _boldTextLayout(latex.MathLayout layout) {
  latex.DisplayItem boldText(latex.DisplayItem item) => switch (item) {
    latex.TextItem() => latex.TextItem(
      item.text,
      item.font.copyWith(bold: true),
      item.x,
      item.y,
      item.size,
      item.width,
      glyphs: item.glyphs,
      rtl: item.rtl,
      reflected: item.reflected,
      color: item.color,
      info: item.info,
    ),
    latex.CompositeItem() => item.map(boldText),
    _ => item,
  };
  latex.Box withBoldText(latex.Box box) => latex.Box(
    box.width,
    box.height,
    box.depth,
    box.items.map(boldText).toList(),
    italic: box.italic,
    skew: box.skew,
  );
  return latex.MathLayout(
    withBoldText(layout.box),
    equationNumbers: [
      for (final number in layout.equationNumbers)
        latex.EquationNumber(
          withBoldText(number.box),
          number.baseline,
          left: number.left,
        ),
    ],
    rtl: layout.rtl,
    lineCount: layout.lineCount,
    breakPoints: layout.breakPoints,
    lineSpans: layout.lineSpans,
  );
}

/// Markstream and GenUI own scrolling and selection around this render box.
class _TypesetGlyphs extends LeafRenderObjectWidget {
  const _TypesetGlyphs({
    super.key,
    required this.layout,
    required this.result,
    required this.shaper,
    required this.fontSize,
    required this.color,
    required this.bold,
    required this.pixelRatio,
  });

  final latex.MathLayout layout;
  final latex.ParseResult result;
  final latex.ParagraphTextShaper shaper;
  final double fontSize;
  final Color color;
  final bool bold;
  final double pixelRatio;

  @override
  latex.RenderMath createRenderObject(BuildContext context) => latex.RenderMath(
    layout: layout,
    result: result,
    painter: latex.MathPainter(shaper),
    fontSize: fontSize,
    color: color,
    bold: bold,
    devicePixelRatio: pixelRatio,
  );

  @override
  void updateRenderObject(BuildContext context, latex.RenderMath renderObject) {
    // Paragraphs also capture their paint size and color.
    if (renderObject.fontSize != fontSize || renderObject.color != color) {
      renderObject.painter.dispose();
      renderObject.painter = latex.MathPainter(shaper);
    }
    renderObject
      ..fontSize = fontSize
      ..color = color
      ..bold = bold
      ..devicePixelRatio = pixelRatio;
  }

  @override
  void didUnmountRenderObject(latex.RenderMath renderObject) =>
      renderObject.painter.dispose();
}
