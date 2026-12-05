/// TeX/LaTeX math typesetting in pure Dart.
///
/// ```dart
/// import 'package:val_latex/val_latex.dart';
///
/// final result = parseLatex(r'\frac{a}{b} + \sqrt{x}');
/// print(result.dump());
/// ```
///
/// This is the shared core used by `val_latex_flutter`. It has no Flutter
/// dependency: parsing, macro expansion, layout and font metrics all run on
/// the Dart VM, in an isolate, on a server, or compiled to JavaScript.
library;

import 'src/layout/engine.dart';
import 'src/layout/options.dart';
import 'src/layout/shaper.dart';
import 'src/font/math_font.dart';
import 'src/macros/macro.dart';
import 'src/options.dart';
import 'src/parser/parser.dart';
import 'src/parser/result.dart';

export 'src/ast/nodes.dart';
export 'src/ast/values.dart';
export 'src/diagnostics.dart' show Diagnostic, LatexParseException, Severity;
export 'src/macros/macro.dart' show MacroTable;
export 'src/options.dart';
export 'src/parser/parser.dart' show LatexCatalog;
export 'src/parser/result.dart';
export 'src/embed/scanner.dart';
export 'src/font/math_font.dart' show MathFont, GlyphMetrics;
export 'src/font/variations.dart' show FontAxis, NamedInstance;
export 'src/font/path.dart';
export 'src/layout/box.dart';
export 'src/layout/engine.dart'
    show
        EquationNumber,
        MathLayout,
        PreparedFormula,
        layoutFormula,
        layoutFormulaSegments,
        prepareFormula;
export 'src/layout/background.dart';
export 'src/layout/items.dart';
export 'src/layout/transfer.dart';
export 'src/layout/linebreak.dart'
    show lineBreaks, lineBreakClass, LineBreakOpportunity;
export 'src/layout/options.dart';
export 'src/layout/shaper.dart';
export 'src/layout/hit_test.dart';
export 'src/notices.dart';
export 'src/notices_data.dart';
export 'src/output/latex.dart';
export 'src/output/speech.dart';
export 'src/source/span.dart';

/// The version of this package.
const valLatexVersion = '0.1.4';

/// Parses LaTeX math [source].
///
/// Never throws for bad input unless [ParseOptions.throwOnError] is set:
/// problems become error nodes plus [ParseResult.diagnostics]. Pass one
/// [macros] table to several calls to share `\gdef`/`\newcommand`
/// definitions between formulas; create it with [newMacroTable].
ParseResult parseLatex(
  String source, {
  ParseOptions options = const ParseOptions(),
  MacroTable? macros,
}) => LatexParser(source, options: options, macros: macros).parse();

/// A macro table preloaded with the built-in macros, for sharing
/// definitions across [parseLatex] calls.
MacroTable newMacroTable() => LatexParser.newMacroTable();

/// Parses and lays out [source] in one step.
///
/// Uses [LayoutOptions.displayMode] from [layoutOptions]; the parse sees
/// the same display mode.
MathLayout renderLatex(
  String source, {
  ParseOptions parseOptions = const ParseOptions(),
  LayoutOptions layoutOptions = const LayoutOptions(),
  MathFont? font,
  TextShaper? shaper,
  MacroTable? macros,
  List<MathFont> fallbackFonts = const [],
}) => layoutFormula(
  parseLatex(source, options: parseOptions, macros: macros),
  options: layoutOptions,
  font: font,
  shaper: shaper,
  fallbackFonts: fallbackFonts,
);
