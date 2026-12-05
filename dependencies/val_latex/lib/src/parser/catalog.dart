part of 'parser.dart';

/// Every name val_latex understands, grouped by the table that defines it
/// — for galleries, completion lists and documentation.
///
/// Read from the same tables the parser uses, so it cannot drift from what
/// actually parses.
final class LatexCatalog {
  const LatexCatalog._();

  /// The catalog.
  static const instance = LatexCatalog._();

  /// Math symbol commands (`\alpha`, `\le`): the Unicode text and TeX
  /// atom class of each.
  Map<String, (String, AtomType)> get symbols => {
    for (final MapEntry(:key, :value) in mathSymbols.entries)
      key: (value.text, value.atom),
  };

  /// Large operators that take limits above and below in display style.
  Set<String> get limitsOperators => limitsByDefault;

  /// Named operators (`\sin`, `\lim`) and whether they take limits.
  Map<String, bool> get namedOperators => _namedOps;

  /// Text-mode symbol commands (`\textdagger`) and their text.
  Map<String, String> get textSymbols => _textSyms;

  /// Math accents (`\hat`, `\widetilde`, `\overrightarrow`).
  Iterable<String> get accents => _accentNames;

  /// Text accents (`\'`, `\"`, `\v`), used inside `\text{…}`.
  Iterable<String> get textAccents => _textAccentMarks.keys;

  /// Horizontal braces (`\overbrace`, `\underbracket`).
  Iterable<String> get braces => _braceNames;

  /// Extensible arrows (`\xrightarrow`).
  Iterable<String> get extensibleArrows => _arrowNames;

  /// Commands the parser implements directly (`\frac`, `\sqrt`, `\left`,
  /// `\mathbf`, `\boxed`…).
  Iterable<String> get commands => _commands.keys;

  /// Infix fraction commands (`\over`, `\choose`, `\atop`).
  Iterable<String> get infixCommands => _infixCommands.keys;

  /// Font switches (`\rm`, `\bf`, `\itshape`).
  Iterable<String> get fontSwitches => _fontSwitches.keys;

  /// Style switches (`\displaystyle`…).
  Iterable<String> get styleSwitches => _styleSwitches.keys;

  /// Size switches (`\tiny` … `\Huge`).
  Iterable<String> get sizeSwitches => _sizeSwitches.keys;

  /// Commands handled inside other constructs (`\right`, `\middle`, `\end`,
  /// `\\`…), which have no meaning alone.
  Iterable<String> get structural => const [
    r'\middle',
    r'\right',
    r'\end',
    r'\endgroup',
    r'\cr',
    r'\newline',
    r'\tabularnewline',
    r'\item',
    r'\\',
    r'\verb',
  ];

  /// Environments (`matrix`, `align`, `CD`…).
  Iterable<String> get environments => _environments.keys;

  /// Built-in macros (`\pmod`, `\braket`, `\newcommand`, `\dots`…).
  Iterable<String> get macros => builtinMacros.keys;

  /// Commands of common packages (`\abs`, `\sfrac`, `\vv`…)
  /// that apply wherever nothing else defines the name.
  Iterable<String> get fallbacks => LatexParser._fallbacks.keys;

  /// The commands an optional [extension] adds.
  Iterable<String> extension(LatexExtension extension) =>
      extensionCommands(extension);

  /// Named colours: CSS (`red`, `teal`) and xcolor's dvipsnames
  /// (`NavyBlue`).
  Iterable<String> get colors => [...namedColors.keys, ...dvipsColors.keys];

  /// Every command name above (not environments or colours), once.
  Set<String> get allCommands => {
    ...symbols.keys,
    ...namedOperators.keys,
    ...textSymbols.keys,
    ...accents,
    ...textAccents,
    ...braces,
    ...extensibleArrows,
    ...commands,
    ...infixCommands,
    ...fontSwitches,
    ...styleSwitches,
    ...sizeSwitches,
    ...structural,
    ...macros,
    ...fallbacks,
    for (final e in LatexExtension.values) ...extension(e),
  };
}

// The class's getters shadow these table names inside it.
Map<String, bool> get _namedOps => namedOperators;
Map<String, String> get _textSyms => textSymbols;
Iterable<String> get _accentNames => accents.keys;
Iterable<String> get _braceNames => braces.keys;
Iterable<String> get _arrowNames => extensibleArrows;
