import 'source/span.dart';

/// What to do with input LaTeX would reject but we can still handle.
enum Strict {
  /// Accept silently.
  ignore,

  /// Accept and record a warning diagnostic.
  warn,

  /// Treat as an error.
  error,
}

/// Optional command sets, enabled through [ParseOptions.extensions].
enum LatexExtension {
  /// Chemistry: `\ce`, `\pu` (mhchem).
  mhchem,

  /// Numbers and units: `\num`, `\si`, `\SI`, `\qty`, `\unit`, `\ang`,
  /// ranges and lists (a siunitx subset).
  siunitx,

  /// Physics notation: `\abs`, `\norm`, `\qty`, `\dv`, `\pdv`,
  /// `\expval`, `\mel`, `\comm`, `\vb`, `\grad`… (physics package
  /// subset). Off by default: like the package, it redefines `\div`, `\Re`,
  /// `\Im` and (over siunitx) `\qty`. Its other commands work without it,
  /// wherever nothing else defines them (`LatexCatalog.fallbacks`).
  physics;

  /// The extensions enabled by default.
  static const defaults = {mhchem, siunitx};
}

/// The physics package's options (`\usepackage[…]{physics}`), for
/// [ParseOptions.physics].
final class PhysicsOptions {
  /// Creates options; the defaults are the package's.
  const PhysicsOptions({
    this.trig = true,
    this.italicDiff = false,
    this.arrowDel = false,
  });

  /// `trig` (default) / `notrig`: `\sin`, `\cos`… take automatically
  /// sized brackets (`\sin(x)`, `\sin[2](x)`).
  final bool trig;

  /// `italicdiff` / `uprightdiff` (default): the differential d of
  /// `\dd`, `\dv`, `\pdv`… is italic.
  final bool italicDiff;

  /// `arrowdel` / `bolddel` (default): `\grad`, `\div`, `\curl` use an
  /// arrowed rather than a bold nabla.
  final bool arrowDel;

  @override
  bool operator ==(Object other) =>
      other is PhysicsOptions &&
      other.trig == trig &&
      other.italicDiff == italicDiff &&
      other.arrowDel == arrowDel;

  @override
  int get hashCode => Object.hash(trig, italicDiff, arrowDel);
}

/// A request to use a feature gated by [ParseOptions.trust].
final class TrustContext {
  /// Creates a trust request.
  const TrustContext({
    required this.command,
    this.url,
    this.protocol,
    this.span,
  });

  /// The command asking, e.g. `\href`.
  final String command;

  /// The URL involved, if any.
  final String? url;

  /// The URL's protocol in lower case (`https`, `mailto`, `_relative`).
  final String? protocol;

  /// Where the command is.
  final SourceSpan? span;
}

/// Options that affect parsing. Layout options live elsewhere.
final class ParseOptions {
  /// Creates parse options. Every default is safe for untrusted input.
  const ParseOptions({
    this.displayMode = false,
    this.throwOnError = false,
    this.strict = Strict.warn,
    this.strictCallback,
    this.trust = false,
    this.trustCallback,
    this.macros = const {},
    this.globalGroup = false,
    this.colorIsTextColor = false,
    this.maxExpand = 1000,
    this.maxTokens = 500000,
    this.maxNesting = 128,
    this.maxNodes = 100000,
    this.maxSize = double.infinity,
    this.timeBudget,
    this.streaming = true,
    this.extensions = LatexExtension.defaults,
    this.captionLabel,
    this.physics = const PhysicsOptions(),
  });

  /// Parse as display math (`$$…$$`) rather than inline (`$…$`).
  final bool displayMode;

  /// Throw [LatexParseException] on the first error instead of producing an
  /// error node. Off by default: the formula always renders.
  final bool throwOnError;

  /// How to treat non-strict input when [strictCallback] is null.
  final Strict strict;

  /// Per-case decision for non-strict input: receives the diagnostic code
  /// and message and returns the level to apply.
  final Strict Function(String code, String message)? strictCallback;

  /// Whether untrusted commands (`\href`, `\url`, `\includegraphics`,
  /// `\htmlClass`…) are allowed when [trustCallback] is null.
  final bool trust;

  /// Per-case decision for untrusted commands.
  final bool Function(TrustContext context)? trustCallback;

  /// Extra macros: name (with backslash) to replacement text. `#1`…`#9`
  /// are arguments; the argument count is inferred from the highest `#n`.
  final Map<String, String> macros;

  /// Whether definitions made with `\def`/`\newcommand` at top level escape
  /// the formula (see `MacroTable` for sharing across formulas).
  final bool globalGroup;

  /// Whether `\color` behaves like `\textcolor` (takes a body argument).
  final bool colorIsTextColor;

  /// Maximum number of macro expansions before giving up.
  final int maxExpand;

  /// Maximum number of tokens macro expansion may produce in one parse,
  /// all expansions together (TeX's equivalent is its main memory).
  /// [maxExpand] counts expansions, not their size: a definition that
  /// doubles its argument (`\def\a#1{\a{#1#1}}`) or itself
  /// (`\edef\b{\b\b}`) grows exponentially in a few dozen expansions.
  /// Past the limit the parse stops with a `maxTokens` error, like the
  /// other limits.
  final int maxTokens;

  /// Maximum depth of nested groups, arguments and environments.
  final int maxNesting;

  /// Maximum number of AST nodes.
  final int maxNodes;

  /// Largest dimension (in em) accepted for sizes such as `\rule`; larger
  /// values are clamped.
  final double maxSize;

  /// Wall-clock budget for one parse. Null means unlimited.
  final Duration? timeBudget;

  /// Treat unfinished input at the end of the source (unclosed groups,
  /// environments, `\left`, a half-typed command) as *incomplete* rather
  /// than as errors. Right for text that is still arriving.
  final bool streaming;

  /// Optional command sets to enable.
  final Set<LatexExtension> extensions;

  /// When set, `\caption` numbers its tables as LaTeX does: "Table 1: …"
  /// with this word ("Table", or a translation). Null (the default) leaves
  /// captions unnumbered, as fits a formula shown on its own.
  final String? captionLabel;

  /// The physics package's options, when [LatexExtension.physics] is on.
  final PhysicsOptions physics;

  /// The effective strict level for [code].
  Strict strictFor(String code, String message) =>
      strictCallback?.call(code, message) ?? strict;

  /// Whether [context] is trusted.
  bool isTrusted(TrustContext context) => trustCallback?.call(context) ?? trust;

  /// These options with [streaming] set to [value] (this object when it
  /// already is).
  ParseOptions withStreaming(bool value) => value == streaming
      ? this
      : ParseOptions(
          displayMode: displayMode,
          throwOnError: throwOnError,
          strict: strict,
          strictCallback: strictCallback,
          trust: trust,
          trustCallback: trustCallback,
          macros: macros,
          globalGroup: globalGroup,
          colorIsTextColor: colorIsTextColor,
          maxExpand: maxExpand,
          maxNesting: maxNesting,
          maxNodes: maxNodes,
          maxSize: maxSize,
          timeBudget: timeBudget,
          streaming: value,
          extensions: extensions,
          captionLabel: captionLabel,
          physics: physics,
        );

  /// Equal when every option is (callbacks by identity), so options
  /// written inline in a `build` method still find cached parses.
  @override
  bool operator ==(Object other) =>
      other is ParseOptions &&
      other.displayMode == displayMode &&
      other.throwOnError == throwOnError &&
      other.strict == strict &&
      other.strictCallback == strictCallback &&
      other.trust == trust &&
      other.trustCallback == trustCallback &&
      _mapEquals(other.macros, macros) &&
      other.globalGroup == globalGroup &&
      other.colorIsTextColor == colorIsTextColor &&
      other.maxExpand == maxExpand &&
      other.maxTokens == maxTokens &&
      other.maxNesting == maxNesting &&
      other.maxNodes == maxNodes &&
      other.maxSize == maxSize &&
      other.timeBudget == timeBudget &&
      other.streaming == streaming &&
      other.extensions.length == extensions.length &&
      other.extensions.containsAll(extensions) &&
      other.captionLabel == captionLabel &&
      other.physics == physics;

  @override
  int get hashCode => Object.hash(
    displayMode,
    throwOnError,
    strict,
    strictCallback,
    trust,
    trustCallback,
    Object.hashAllUnordered([
      for (final e in macros.entries) Object.hash(e.key, e.value),
    ]),
    globalGroup,
    colorIsTextColor,
    maxExpand,
    maxTokens,
    maxNesting,
    maxNodes,
    maxSize,
    timeBudget,
    streaming,
    Object.hashAllUnordered(extensions),
    captionLabel,
    physics,
  );

  static bool _mapEquals(Map<String, String> a, Map<String, String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }
}
