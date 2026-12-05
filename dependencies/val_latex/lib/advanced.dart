/// Engine-level access to val_latex: the lexer, the macro expander, the
/// parser class and the symbol tables.
///
/// Most code only needs `package:val_latex/val_latex.dart`. This library is
/// for tooling (editors, linters, custom front ends) and may change more
/// often.
library;

export 'src/lexer/lexer.dart';
export 'src/lexer/token.dart';
export 'src/macros/expander.dart' show MacroExpander, MacroArgument, Mode;
export 'src/macros/extensions/mhchem.dart';
export 'src/macros/extensions/siunitx.dart';
export 'src/macros/macro.dart';
export 'src/parser/parser.dart' show LatexParser, parseDimension;
export 'src/symbols/accents.dart';
export 'src/symbols/colors.dart';
export 'src/symbols/symbols.dart';
export 'src/font/math_font.dart';
export 'src/font/math_table.dart'
    show
        MathConstants,
        MathKern,
        MathKernInfo,
        GlyphConstruction,
        GlyphVariant,
        GlyphPart;
export 'src/font/opentype.dart';
export 'src/font/variations.dart' show FontAxis, NamedInstance;
export 'src/font/path.dart';
export 'src/font/reader.dart' show FontFormatException;
export 'src/layout/engine.dart' show hyphenationPoints;
