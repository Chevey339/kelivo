import 'dart:math' as math;

import 'package:characters/characters.dart';

import '../ast/nodes.dart';
import '../ast/values.dart';
import '../diagnostics.dart';
import '../lexer/lexer.dart';
import '../lexer/token.dart';
import '../macros/builtins.dart';
import '../macros/expander.dart';
import '../macros/extensions/extensions.dart';
import '../macros/macro.dart';
import '../macros/mathchar.dart';
import '../macros/tex.dart';
import '../options.dart';
import '../source/nfc.dart';
import '../source/span.dart';
import '../symbols/accents.dart';
import '../symbols/colors.dart';
import '../symbols/symbols.dart';
import 'result.dart';

part 'catalog.dart';
part 'commands.dart';
part 'diagrams.dart';
part 'environments.dart';
part 'text.dart';

/// Where a row stops. Each row knows which tokens end it; anything else
/// that would end a row elsewhere is reported and skipped.
final class _Stops {
  const _Stops({
    this.closeBrace = false,
    this.cells = false,
    this.right = false,
    this.bracket = false,
    this.endGroup = false,
    this.island,
    this.stopChar,
    this.item = false,
  });

  /// `}` ends the row (a braced group).
  final bool closeBrace;

  /// `&`, `\\`, `\cr`, `\end` end the row (an array cell).
  final bool cells;

  /// `\right`, `\middle` end the row (a `\left` body).
  final bool right;

  /// `]` ends the row (an optional argument).
  final bool bracket;

  /// `\endgroup` ends the row.
  final bool endGroup;

  /// `$` or `\)` ends the row (math inside text).
  final String? island;

  /// A character that ends the row (`CD` arrow labels end at `>`, `@`…).
  final String? stopChar;

  /// `\item` and `\end` end the row (a list item).
  final bool item;

  _Stops withRight() => _Stops(
    closeBrace: closeBrace,
    cells: cells,
    right: true,
    bracket: bracket,
    endGroup: endGroup,
    island: island,
    stopChar: stopChar,
    item: item,
  );
}

/// A pending infix fraction command (`\over`, `\choose`…) in a row.
final class _Infix {
  _Infix(
    this.token,
    this.index, {
    this.barThickness,
    this.leftDelim,
    this.rightDelim,
  });
  final Token token;
  final int index;
  final Dimension? barThickness;

  /// The delimiters of `\overwithdelims` and its kin.
  final String? leftDelim;
  final String? rightDelim;
}

/// Parses LaTeX math into a [MathNode] tree.
///
/// The parser never throws for bad input (unless
/// [ParseOptions.throwOnError] is set): unknown commands become
/// [ErrorNode]s, input cut off at the end becomes [IncompleteNode]s and
/// `incomplete` flags, and every problem is recorded as a [Diagnostic].
final class LatexParser {
  /// Creates a parser for [input]. Pass a shared [macros] table to keep
  /// `\gdef` / `\newcommand` definitions across formulas.
  LatexParser(
    String input, {
    this.options = const ParseOptions(),
    MacroTable? macros,
  }) : source = SourceText(input),
       _sharedMacros = macros,
       _macros = macros ?? MacroTable(builtinMacros) {
    _macros.extensions = extensionMacros(
      options.extensions,
      physics: options.physics,
    );
    _macros.fallbacks = _fallbacks;
    final label = options.captionLabel;
    if (label != null) {
      // Numbered captions: each \caption takes the next number.
      var number = 0;
      _macros.set(
        r'\caption',
        FunctionMacro((e, call) {
          e.readOptionalArgument();
          final text = e.readArgument();
          number++;
          return [
            ...Lexer('\\\\\\text{$label $number: ').tokenize()
              ..removeWhere((t) => t.isEof),
            ...text.tokens,
            ...Lexer('}\\\\').tokenize()..removeWhere((t) => t.isEof),
          ];
        }),
      );
    }
    options.macros.forEach((name, body) {
      _macros.set(name, TokenMacro.parse(body));
    });
    _doubled = _looksDoubled(source.text);
    _x = MacroExpander(
      Lexer(
        source.text,
        paragraphs: true,
        undoubleBackslashes: _doubled != null,
      ),
      _macros,
      maxExpand: options.maxExpand,
      maxTokens: options.maxTokens,
      report: _report,
      isDefined: _isDefined,
      overBudget: options.timeBudget == null
          ? null
          : () => _clock.elapsed > options.timeBudget!,
    );
  }

  /// A macro table preloaded with the built-in macros.
  static MacroTable newMacroTable() => MacroTable(builtinMacros);

  /// Options.
  final ParseOptions options;

  /// The normalized source.
  final SourceText source;

  final MacroTable _macros;
  final MacroTable? _sharedMacros;
  late final MacroExpander _x;

  /// Where the source shows its backslashes were all doubled (`\\frac`),
  /// or null: then every `\\` is read as `\`.
  SourceSpan? _doubled;

  /// Set when `&` appears outside any environment: the formula is parsed
  /// again as the rows of an `aligned` environment.
  bool _wantsAlignment = false;
  bool _implicitAlignment = false;

  /// How many `\vbox`es are being read (their `\hbox`es and paragraphs
  /// are lines).
  int _vboxLevel = 0;
  final List<Diagnostic> _diagnostics = [];

  Mode _mode = Mode.math;
  // Table fills belong to the cell even inside a font switch or text group.
  // A nested alignment installs its own collector while reading its cells.
  List<CellColorNode>? _cellFills;
  int _depth = 0;
  int _atoms = 0;
  bool _aborted = false;

  /// The limit that stopped the parse, until an error node shows it.
  LimitExceeded? _unshownLimit;
  final Stopwatch _clock = Stopwatch();

  // Numbering state for the row being parsed.
  TagNode? _tag;
  String? _label;

  /// mathtools' tag forms by name, and the one in use.
  final Map<String, TagForm> _tagForms = {};
  TagForm? _tagForm;
  bool _noNumber = false;

  // Inside \texttt and \verb-like contexts TeX ligatures are off.
  bool _ligatures = true;

  /// How deep inside lists the parser is (labels change with depth).
  int _listDepth = 0;

  // The stops of the row being parsed (for \left, which inherits them).
  _Stops _stops = const _Stops();

  // Set by _rawStringArg when the end of input cut the argument off.
  bool _rawCutOff = false;

  /// Parses the whole input.
  ParseResult parse() {
    _clock.start();
    if (!options.globalGroup) _macros.beginGroup();
    final doubled = _doubled;
    if (doubled != null) {
      // Leniency: source escaped twice (a JSON string encoded again) has
      // `\\frac` for `\frac`; it is read as written once.
      _report(
        Diagnostic(
          code: 'doubledBackslashes',
          message:
              r'Every backslash is doubled (\\frac); read as single '
              r'backslashes',
          span: doubled,
          severity: Severity.warning,
        ),
      );
    }
    RowNode root;
    try {
      final RowNode row;
      if (_implicitAlignment) {
        row = _alignedRoot();
      } else {
        (row, _) = _parseRow(const _Stops());
      }
      final limit = _unshownLimit;
      // A limit hit outside any group still shows where the formula
      // stopped, as one hit inside a group does.
      root = limit == null
          ? row
          : RowNode(row.span, [
              ...row.nodes,
              ErrorNode(limit.span, limit.code, limit.message, ''),
            ]);
    } finally {
      if (!options.globalGroup) _macros.endGroup();
      _clock.stop();
    }
    if (_wantsAlignment) {
      // Leniency: `a &= b \\ &= c` with no environment is laid out as
      // the rows of `aligned` (LaTeX: "Misplaced alignment tab").
      return (LatexParser(
        source.original,
        options: options,
        macros: _sharedMacros,
      ).._implicitAlignment = true).parse();
    }
    final result = ParseResult(
      source: source,
      root: root,
      diagnostics: List.unmodifiable(_diagnostics),
      tag: _tag,
      label: _label,
      noNumber: _noNumber,
      incomplete: _sawIncomplete || _x.hitEndOfInput,
      tagForm: _tagForm,
    );
    if (options.throwOnError) {
      for (final d in _diagnostics) {
        if (d.severity == Severity.error) throw LatexParseException(d);
      }
    }
    return result;
  }

  bool _sawIncomplete = false;

  // ---------------------------------------------------------------------
  // Diagnostics

  void _report(Diagnostic d) => _diagnostics.add(d);

  void _error(String code, String message, SourceSpan span) =>
      _report(Diagnostic(code: code, message: message, span: span));

  /// Records non-strict input according to [ParseOptions.strict].
  void _nonstrict(String code, String message, SourceSpan span) {
    switch (options.strictFor(code, message)) {
      case Strict.ignore:
        return;
      case Strict.warn:
        _report(
          Diagnostic(
            code: code,
            message: message,
            span: span,
            severity: Severity.warning,
          ),
        );
      case Strict.error:
        _error(code, message, span);
    }
  }

  /// Marks the end of input as reached where more was expected.
  void _incomplete(String what, SourceSpan span) {
    _sawIncomplete = true;
    if (!options.streaming) {
      _error('unexpectedEnd', 'Unexpected end of input: expected $what', span);
    }
  }

  ErrorNode _errorNode(String code, String message, Token token) {
    _error(code, message, token.span);
    return ErrorNode(token.span, code, message, token.text);
  }

  // ---------------------------------------------------------------------
  // Token access (guards against runaway expansion)

  Token _peek() {
    if (_aborted) return Token.eof(source.text.length);
    try {
      return _x.peek();
    } on LimitExceeded catch (e) {
      _abort(e);
      return Token.eof(source.text.length);
    }
  }

  Token _pop() {
    if (_aborted) return Token.eof(source.text.length);
    try {
      return _x.pop();
    } on LimitExceeded catch (e) {
      _abort(e);
      return Token.eof(source.text.length);
    }
  }

  void _abort(LimitExceeded e) {
    _aborted = true;
    _unshownLimit = e;
    _error(e.code, e.message, e.span);
  }

  void _skipSpaces() {
    while (_peek().kind == TokenKind.space) {
      _pop();
    }
  }

  bool _isDefined(String name) =>
      // `{name}`: whether environment `name` exists.
      (name.startsWith('{') &&
          _environments.containsKey(name.substring(1, name.length - 1))) ||
      _macros.hasOwn(name) ||
      _commands.containsKey(name) ||
      mathSymbols.containsKey(name) ||
      textSymbols.containsKey(name) ||
      namedOperators.containsKey(name) ||
      accents.containsKey(name) ||
      braces.containsKey(name) ||
      extensibleArrows.contains(name) ||
      _fontSwitches.containsKey(name) ||
      _styleSwitches.containsKey(name) ||
      _sizeSwitches.containsKey(name) ||
      _infixCommands.containsKey(name) ||
      registerOf(_macros, name) != null;

  /// Whether [t] is a control word at the very end of the input that could
  /// still grow into another command (`\right` → `\rightarrow`, `\lan` →
  /// `\langle`). Only when streaming.
  bool _isPartialAtEnd(Token t) {
    if (!_typedAtEnd(t)) return false;
    final name = t.text;
    bool longer(String known) =>
        known.length > name.length && known.startsWith(name);
    return _allCommandNames.any(longer) || _macros.definedNames.any(longer);
  }

  /// Whether [t] is a control word typed literally at the very end of the
  /// source (not produced by a macro), while streaming.
  bool _typedAtEnd(Token t) =>
      options.streaming &&
      t.kind == TokenKind.controlWord &&
      t.span.end == source.text.length &&
      t.span.textOf(source.text) == t.text;

  /// [fallbackMacros] whose names no table here defines: a symbol or
  /// command of the same name (`\degree` is a symbol) wins, since macros
  /// expand before either is looked up.
  static final Map<String, MacroDefinition> _fallbacks = fixedMacros({
    for (final MapEntry(:key, :value) in fallbackMacros.entries)
      if (!_commands.containsKey(key) &&
          !mathSymbols.containsKey(key) &&
          !textSymbols.containsKey(key) &&
          !namedOperators.containsKey(key) &&
          !accents.containsKey(key) &&
          !braces.containsKey(key) &&
          !extensibleArrows.contains(key) &&
          !builtinMacros.containsKey(key) &&
          !_fontSwitches.containsKey(key) &&
          !_styleSwitches.containsKey(key) &&
          !_sizeSwitches.containsKey(key) &&
          !_infixCommands.containsKey(key))
        key: value,
  });

  static final List<String> _allCommandNames = [
    ..._commands.keys,
    ...mathSymbols.keys,
    ...textSymbols.keys,
    ...namedOperators.keys,
    ...accents.keys,
    ...braces.keys,
    ...extensibleArrows,
    ...builtinMacros.keys,
    ...allExtensionCommands,
    ..._fallbacks.keys,
    ..._fontSwitches.keys,
    ..._styleSwitches.keys,
    ..._sizeSwitches.keys,
    ..._infixCommands.keys,
    r'\limits',
    r'\nolimits',
    r'\displaylimits',
    r'\middle',
    r'\right',
    r'\end',
    r'\endgroup',
    r'\cr',
    r'\newline',
    r'\tabularnewline',
    r'\item',
    r'\verb',
    r'\color',
    // Read by the number and length scanner, not commands of their own.
    r'\numexpr',
    r'\dimexpr',
    r'\glueexpr',
    r'\muexpr',
    ...builtinRegisters.keys,
  ];

  /// The commands [_parseRowInner] treats specially: those that end a row
  /// ([_stopsRow]) or are misplaced in one ([_misplaced]), infix
  /// fractions and switches ([_isSwitch]).
  static final Set<String> _rowCommands = {
    r'\item',
    r'\end',
    r'\\',
    r'\cr',
    r'\tabularnewline',
    r'\newline',
    r'\right',
    r'\middle',
    r'\endgroup',
    r'\)',
    r'\]',
    r'\par',
    ..._infixCommands.keys,
    ..._fontSwitches.keys,
    ..._styleSwitches.keys,
    ..._sizeSwitches.keys,
    r'\color',
  };

  static bool _isChar(Token t, String c) =>
      t.kind == TokenKind.character && t.text == c;

  void _setMode(Mode mode) {
    _mode = mode;
    _x.mode = mode;
  }

  // ---------------------------------------------------------------------
  // Limits

  void _enter(Token at) {
    _depth++;
    if (_depth > options.maxNesting) {
      throw LimitExceeded(
        'maxNesting',
        'Nesting deeper than ${options.maxNesting} levels',
        at.span,
      );
    }
  }

  void _leave() => _depth--;

  void _countAtom(Token at) {
    _atoms++;
    if (_atoms > options.maxNodes) {
      throw LimitExceeded(
        'maxNodes',
        'Formula has more than ${options.maxNodes} nodes',
        at.span,
      );
    }
    final budget = options.timeBudget;
    if (budget != null && (_atoms & 63) == 0 && _clock.elapsed > budget) {
      throw LimitExceeded(
        'timeBudget',
        'Parsing took longer than ${budget.inMilliseconds} ms',
        at.span,
      );
    }
  }

  /// Runs [body] one nesting level deeper; a limit hit inside aborts the
  /// rest of the parse and yields an error node instead.
  MathNode _nested(Token at, MathNode Function() body) =>
      _nestedOrNull(at, body)!;

  MathNode? _nestedOrNull(Token at, MathNode? Function() body) {
    try {
      _enter(at);
      return body();
    } on LimitExceeded catch (e) {
      if (!_aborted) _abort(e);
      _unshownLimit = null;
      return ErrorNode(e.span, e.code, e.message, '');
    } finally {
      _leave();
    }
  }

  // ---------------------------------------------------------------------
  // Rows

  bool _stopsRow(Token t, _Stops stops) {
    if (t.isEof) return true;
    if (t.kind == TokenKind.character && t.noexpand) return false;
    if (t.kind == TokenKind.character) {
      if (t.text == '}' && stops.closeBrace) return true;
      if (t.text == '&' && stops.cells) return true;
      if (t.text == ']' && stops.bracket) return true;
      if (t.text == r'$' && stops.island == r'$') return true;
      if (t.text == stops.stopChar) return true;
      return false;
    }
    if (!t.isControl) return false;
    switch (t.text) {
      case r'\item':
        return stops.item;
      case r'\end':
        return stops.cells || stops.item;
      case r'\\' || r'\cr' || r'\tabularnewline':
        return stops.cells;
      case r'\right' || r'\middle':
        return stops.right;
      case r'\endgroup':
        return stops.endGroup;
      case r'\)':
        return stops.island == r'\)';
      case r'\]':
        return stops.island == r'\]';
    }
    return false;
  }

  /// Parses nodes until a token in [stops] (not consumed). Returns the row
  /// and the token that ended it.
  (RowNode, Token) _parseRow(_Stops stops, {bool braced = false}) {
    final saved = _stops;
    _stops = stops;
    try {
      return _parseRowInner(stops, braced: braced);
    } finally {
      _stops = saved;
    }
  }

  (RowNode, Token) _parseRowInner(_Stops stops, {bool braced = false}) {
    final nodes = <MathNode>[];
    final text = _TextBuffer();
    _Infix? infix;
    Token stop;
    final startOffset = _peek().span.start;

    void flushText() {
      final node = text.take();
      if (node != null) nodes.add(node);
    }

    while (true) {
      final t = _peek();
      // Most commands (`\alpha`, `\frac`, `\mathrm`) neither end a row nor
      // are misplaced, infix or switches: one lookup rules all that out.
      final plain = t.isControl && !_rowCommands.contains(t.text);
      if (!plain && _stopsRow(t, stops)) {
        stop = t;
        break;
      }

      // Text mode: characters accumulate into one run.
      if (_mode == Mode.text && _textModeStep(t, text)) continue;

      if (plain) {
        flushText();
        final node = _mode == Mode.math ? _parseAtom(stops) : _parseBase(stops);
        if (node != null) nodes.add(node);
        continue;
      }

      // Tokens that end a row somewhere else are errors here.
      final misplaced = _misplaced(t, stops);
      if (misplaced != null) {
        flushText();
        nodes.add(misplaced);
        continue;
      }

      if (t.kind == TokenKind.space) {
        _pop();
        continue;
      }

      // Infix fractions: \over, \choose, …
      if (t.isControl && _infixCommands.containsKey(t.text)) {
        flushText();
        _pop();
        Dimension? bar;
        String? left, right;
        if (t.text.endsWith('withdelims')) {
          // Two delimiter tokens follow (`\overwithdelims()`).
          String? delimiter() {
            _x.skipRawSpaces();
            final d = _x.peekRaw();
            if (d.isEof) return null;
            _x.popRaw();
            final text = delimiterText(d.text);
            return text == '.' ? null : text;
          }

          left = delimiter();
          right = delimiter();
        }
        if (t.text == r'\above' || t.text == r'\abovewithdelims') {
          bar = _sizeArg(t);
        }
        if (infix != null) {
          _error(
            'multipleInfix',
            'Only one infix operator (${infix.token.text}) per group',
            t.span,
          );
        } else {
          infix = _Infix(
            t,
            nodes.length,
            barThickness: bar,
            leftDelim: left,
            rightDelim: right,
          );
        }
        continue;
      }

      // Switches (\displaystyle, \color, \bf, \tiny…) take the rest of the
      // row as their body.
      if (t.isControl && _isSwitch(t.text)) {
        flushText();
        _pop();
        final wrap = _beginSwitch(t);
        final (rest, restStop) = _parseRow(stops);
        nodes.add(wrap(rest));
        stop = restStop;
        break;
      }

      flushText();
      final node = _mode == Mode.math ? _parseAtom(stops) : _parseBase(stops);
      if (node != null) nodes.add(node);
    }
    flushText();

    final end = stop.isEof ? source.text.length : stop.span.start;
    final span = SourceSpan(
      startOffset > end ? end : startOffset,
      end < startOffset ? startOffset : end,
    );
    if (infix != null) {
      final i = infix;
      // Text merges on each side of the \over, never across it.
      final above = _mergeText(nodes.sublist(0, i.index));
      final below = _mergeText(nodes.sublist(i.index));
      final numSpan = above.isEmpty
          ? SourceSpan.empty(span.start)
          : _cover(above, span.start);
      final denSpan = _cover(below, i.token.span.end);
      final numerator = RowNode(numSpan, above);
      final denominator = RowNode(denSpan, below);
      final frac = _infixFraction(i, numerator, denominator, span);
      return (RowNode(span, [frac], braced: braced), stop);
    }
    return (RowNode(span, _mergeText(nodes), braced: braced), stop);
  }

  static SourceSpan _cover(List<MathNode> nodes, int fallback) {
    if (nodes.isEmpty) return SourceSpan.empty(fallback);
    var span = nodes.first.span;
    for (final n in nodes.skip(1)) {
      span = span.cover(n.span);
    }
    return span;
  }

  /// Handles a token that ends rows in other contexts but not in this one.
  /// Returns an error (or line-break) node, or null if [t] is not such a
  /// token.
  MathNode? _misplaced(Token t, _Stops stops) {
    if (t.kind == TokenKind.character && t.noexpand) return null;
    if (t.kind == TokenKind.character) {
      switch (t.text) {
        case '}':
          _pop();
          return _errorNode('extraBrace', 'Unmatched }', t);
        case '&':
          if (_mode == Mode.math &&
              _depth == 0 &&
              !_implicitAlignment &&
              _isRoot(stops)) {
            // Parsed again as an alignment (see [parse]).
            _wantsAlignment = true;
            _aborted = true;
            return null;
          }
          _pop();
          return _errorNode(
            'misplacedAlignment',
            '& is only allowed inside an array or aligned environment',
            t,
          );
        case r'$' when _mode == Mode.math:
          return _dollarInMath(t);
      }
      return null;
    }
    if (!t.isControl) return null;
    const misplacedCommands = {
      r'\cr', r'\tabularnewline', r'\end', r'\right', r'\middle', //
      r'\endgroup', r'\)',
    };
    if (misplacedCommands.contains(t.text) && _isPartialAtEnd(t)) {
      // `\right` at the very end may be the start of `\rightarrow`.
      _pop();
      _sawIncomplete = true;
      return IncompleteNode(t.span, partial: t.text);
    }
    switch (t.text) {
      case r'\par':
        _pop();
        if (_mode == Mode.text) {
          return _vboxLevel > 0 ? LineBreakNode(t.span) : null;
        }
        // An empty line in math: TeX's "Missing $ inserted". Leniency: a
        // line break between top-level lines, a space elsewhere.
        _nonstrict(
          'paragraphInMath',
          'An empty line (\\par) ends a paragraph, not allowed in math',
          t.span,
        );
        if (_depth == 0 && _isRoot(stops)) return LineBreakNode(t.span);
        return null;
      case r'\]':
        _pop();
        return _errorNode('unmatchedBracket', r'\] without \[', t);
      case r'\\' || r'\newline':
        _pop();
        final gap = t.text == r'\\' ? _optionalGap() : null;
        // A new line starts with its text: spaces after the break go.
        if (_mode == Mode.text) _x.skipRawSpaces();
        return LineBreakNode(
          t.span,
          gap: gap,
          command: t.text == r'\newline' ? t.text : null,
        );
      case r'\cr' || r'\tabularnewline':
        _pop();
        return _errorNode(
          'misplacedCr',
          '${t.text} is only allowed inside an environment',
          t,
        );
      case r'\end':
        _pop();
        final name = _rawStringArg();
        return _errorNode(
          'unexpectedEnd',
          r'\end{'
              '$name} without a matching \\begin',
          t,
        );
      case r'\right':
        _pop();
        _delimiter(t);
        return _errorNode('unmatchedRight', r'\right without \left', t);
      case r'\middle':
        _pop();
        _delimiter(t);
        return _errorNode('unmatchedMiddle', r'\middle without \left', t);
      case r'\endgroup':
        _pop();
        return _errorNode(
          'unmatchedEndgroup',
          r'\endgroup without \begingroup',
          t,
        );
      case r'\)':
        _pop();
        return _errorNode('unmatchedParen', r'\) without \(', t);
    }
    return null;
  }

  /// Whether a row with [s] is the formula's own (no group, argument,
  /// cell or delimiter around it).
  static bool _isRoot(_Stops s) =>
      !s.closeBrace &&
      !s.cells &&
      !s.right &&
      !s.bracket &&
      !s.endGroup &&
      s.island == null &&
      s.stopChar == null &&
      !s.item;

  /// `$…$` or `$$…$$` inside math, which LaTeX rejects. Leniency: a
  /// wrapper doing nothing (`$$…$$` in display style), with a warning; a
  /// `$` that is never closed stays an error.
  MathNode _dollarInMath(Token open) {
    _pop();
    final display = _isChar(_x.peekRaw(), r'$');
    if (display) _x.popRaw();
    return _nested(open, () {
      final (row, stop) = _parseRow(const _Stops(island: r'$'));
      if (!_isChar(stop, r'$')) {
        _error(
          'misplacedDollar',
          r'$ cannot appear inside math; use \$ for a dollar sign',
          open.span,
        );
        return RowNode(
          SourceSpan.between(open.span.start, row.span.end),
          row.nodes,
        );
      }
      var end = _pop().span.end;
      if (display && _isChar(_x.peekRaw(), r'$')) end = _x.popRaw().span.end;
      final span = SourceSpan.between(open.span.start, end);
      _nonstrict(
        'mathShiftInMath',
        '${display ? r'$$' : r'$'} inside math does nothing here',
        open.span,
      );
      if (!display) return RowNode(span, row.nodes);
      return StyleNode(span, MathStyle.display, RowNode(span, row.nodes));
    });
  }

  /// Parses `[dimension]` after `\\`, if present. A `[` on the next line is
  /// not taken as a gap (amsmath behaviour).
  Dimension? _optionalGap() {
    var t = _x.peekRaw();
    // `\\*`: no page break after the line, nothing to do here.
    if (_isChar(t, '*')) {
      _x.popRaw();
      t = _x.peekRaw();
    }
    if (!_isChar(t, '[')) return null;
    return _sizeArg(t, optional: true);
  }

  // ---------------------------------------------------------------------
  // Atoms and scripts (math mode)

  MathNode? _parseAtom(_Stops stops) {
    var base = _parseBase(stops);
    MathNode? sub;
    MathNode? sup;
    var start = base?.span.start ?? _peek().span.start;
    var end = base?.span.end ?? start;

    while (true) {
      final t = _peek();
      if (t.kind == TokenKind.space) {
        _pop();
        continue;
      }
      if (t.isControl &&
          (t.text == r'\limits' ||
              t.text == r'\nolimits' ||
              t.text == r'\displaylimits')) {
        _pop();
        final mode = switch (t.text) {
          r'\limits' => LimitsMode.limits,
          r'\nolimits' => LimitsMode.noLimits,
          _ => LimitsMode.displayLimits,
        };
        if (base is OpNode) {
          base = base.withLimits(mode, base.span.cover(t.span));
        } else {
          _error(
            'limitsWithoutOperator',
            '${t.text} must follow a large operator',
            t.span,
          );
        }
        end = t.span.end;
        continue;
      }
      if (_isChar(t, '^') || _isChar(t, '_')) {
        _pop();
        final isSup = t.text == '^';
        if (base == null && start == t.span.start) start = t.span.start;
        final arg = _scriptArg(t);
        if ((isSup && sup != null) || (!isSup && sub != null)) {
          // TeX's "Double superscript" stays an error; the formula is
          // drawn as `{x^2}^3`, the first scripts grouped with the base.
          _error(
            isSup ? 'doubleSuperscript' : 'doubleSubscript',
            isSup ? 'Double superscript' : 'Double subscript',
            t.span,
          );
          base = _scriptedBase(start, end, base, sub, sup);
          sub = null;
          sup = null;
        }
        end = arg.span.end > t.span.end ? arg.span.end : t.span.end;
        if (isSup) {
          sup = arg;
        } else {
          sub = arg;
        }
        continue;
      }
      if (_isChar(t, "'")) {
        // Primes: x' is x^{\prime}; x'^2 is x^{\prime 2}.
        final primes = <MathNode>[];
        var span = t.span;
        while (_isChar(_peek(), "'")) {
          final p = _pop();
          primes.add(SymbolNode(p.span, '′', AtomType.ord, command: "'"));
          span = span.cover(p.span);
        }
        if (_isChar(_peek(), '^')) {
          final caret = _pop();
          final arg = _scriptArg(caret);
          primes.add(arg);
          span = span.cover(arg.span);
        }
        final row = RowNode(span, primes);
        if (sup != null) {
          // `x^2'`: TeX's "Double superscript". Leniency: `{x^2}'`, with a
          // warning.
          _nonstrict(
            'primeAfterSuperscript',
            "A prime after a superscript: read as {…}'",
            t.span,
          );
          base = _scriptedBase(start, end, base, sub, sup);
          sub = null;
        }
        sup = row;
        end = span.end;
        continue;
      }
      // Unicode super/subscript characters: x² or a₁.
      if (t.kind == TokenKind.character) {
        final isSup = _unicodeSuperscripts.containsKey(t.text);
        final isSub = !isSup && _unicodeSubscripts.containsKey(t.text);
        if (isSup || isSub) {
          final map = isSup ? _unicodeSuperscripts : _unicodeSubscripts;
          final chars = <MathNode>[];
          var span = t.span;
          while (true) {
            final c = _peek();
            final mapped = c.kind == TokenKind.character ? map[c.text] : null;
            if (mapped == null) break;
            _pop();
            chars.add(SymbolNode(c.span, mapped, atomForCharacter(mapped)));
            span = span.cover(c.span);
          }
          final row = RowNode(span, chars);
          if (isSup) {
            sup = sup == null ? row : _joinRows(sup, row);
          } else {
            sub = sub == null ? row : _joinRows(sub, row);
          }
          end = span.end;
          continue;
        }
      }
      break;
    }
    if (sub == null && sup == null) return base;
    return ScriptsNode(
      SourceSpan.between(start, end),
      base: base,
      sub: sub,
      sup: sup,
    );
  }

  /// [base] with its scripts so far, as one group: the base of further
  /// scripts.
  static MathNode _scriptedBase(
    int start,
    int end,
    MathNode? base,
    MathNode? sub,
    MathNode? sup,
  ) {
    final span = SourceSpan.between(start, end);
    return RowNode(span, [
      ScriptsNode(span, base: base, sub: sub, sup: sup),
    ], braced: true);
  }

  static MathNode _joinRows(MathNode a, MathNode b) =>
      RowNode(a.span.cover(b.span), [
        ...(a is RowNode && !a.braced ? a.nodes : [a]),
        ...(b is RowNode && !b.braced ? b.nodes : [b]),
      ]);

  MathNode _scriptArg(Token script) {
    _skipSpaces();
    final t = _peek();
    if (t.isEof) {
      _incomplete(
        'a ${script.text == '^' ? 'superscript' : 'subscript'}',
        t.span,
      );
      return IncompleteNode(SourceSpan.empty(script.span.end));
    }
    if (_stopsArgument(t)) {
      return _errorNode(
        'missingScript',
        'Expected a ${script.text == '^' ? 'superscript' : 'subscript'} '
            'after ${script.text}',
        script,
      );
    }
    return _mathArgument(script);
  }

  // ---------------------------------------------------------------------
  // Bases

  /// Parses one base: a group, a command with its arguments, or a symbol.
  MathNode? _parseBase(_Stops stops) {
    final t = _peek();
    try {
      _countAtom(t);
    } on LimitExceeded catch (e) {
      _abort(e);
      return null;
    }
    if (t.kind == TokenKind.character && t.noexpand) return _character(t);
    if (t.kind == TokenKind.character) {
      if (t.text == '{') return _group();
      if (t.text == r'$' && _mode == Mode.text) {
        _pop();
        return _mathIsland(t);
      }
      return _character(t);
    }
    if (t.kind == TokenKind.verb) {
      _pop();
      return _verb(t);
    }
    if (t.isControl) return _command(t, stops);
    // Space tokens (text mode handles its own).
    _pop();
    return null;
  }

  /// `{…}`: a braced group with its own macro scope.
  MathNode _group() {
    final open = _pop();
    return _nested(open, () {
      _macros.beginGroup();
      final (row, stop) = _parseRow(
        const _Stops(closeBrace: true),
        braced: true,
      );
      _macros.endGroup();
      if (stop.isEof) {
        _incomplete('}', stop.span);
        return RowNode(
          SourceSpan.between(open.span.start, source.text.length),
          row.nodes,
          braced: true,
          incomplete: true,
        );
      }
      final close = _pop();
      return RowNode(
        SourceSpan.between(open.span.start, close.span.end),
        row.nodes,
        braced: true,
      );
    });
  }

  MathNode? _character(Token t) {
    _pop();
    final c = t.text;
    if (t.noexpand) {
      return SymbolNode(t.span, c, atomForCharacter(c));
    }
    if (c == '#') {
      return _errorNode(
        'parameterOutsideMacro',
        '# is only allowed inside a macro definition; use \\# for the sign',
        t,
      );
    }
    if (c == '^' || c == '_') {
      // A script with no base, e.g. a leading ^2.
      _x.push(t);
      return null;
    }
    // A base letter with combining accents: x̂ → \hat{x}.
    if (c.length > 1) {
      final accented = _combiningAccent(t);
      if (accented != null) return accented;
    }
    // Latin Extended Additional (ẋ, ẍ, ṙ…), which math fonts do not have:
    // its letters as base and accents, as typed with combining marks.
    final first = c.codeUnitAt(0);
    if (c.length == 1 && first >= 0x1E00 && first <= 0x1EFF) {
      final parts = canonicalDecomposition(first);
      if (parts.length > 1) {
        final accented = _combiningAccent(
          Token(t.kind, String.fromCharCodes(parts), t.span),
        );
        if (accented != null) return accented;
      }
    }
    // Unicode super/subscripts with nothing before them.
    if (_unicodeSuperscripts.containsKey(c) ||
        _unicodeSubscripts.containsKey(c)) {
      _x.push(t);
      return null;
    }
    final text = literalReplacements[c] ?? c;
    final atom = atomForCharacter(c);
    if (atom == AtomType.op) {
      return OpNode(
        t.span,
        SymbolNode(t.span, text, atom),
        isSymbol: true,
        limitsByDefault: _limitsByDefaultChars.contains(text),
      );
    }
    return SymbolNode(t.span, text, atom);
  }

  MathNode? _combiningAccent(Token t) {
    final runes = t.text.runes.toList();
    var i = runes.length;
    while (i > 1 &&
        combiningAccents.containsKey(String.fromCharCode(runes[i - 1]))) {
      i--;
    }
    if (i == runes.length) return null;
    final baseText = String.fromCharCodes(runes.take(i));
    MathNode node = SymbolNode(t.span, baseText, atomForCharacter(baseText));
    for (final mark in runes.skip(i)) {
      node = AccentNode(
        t.span,
        node,
        combiningAccents[String.fromCharCode(mark)]!,
      );
    }
    return node;
  }

  MathNode _verb(Token t) {
    if (t.incomplete) _incomplete(r'the closing delimiter of \verb', t.span);
    final starred = t.text.startsWith(r'\verb*');
    final body = t.text.substring(starred ? 6 : 5);
    if (body.isEmpty) return VerbNode(t.span, '', starred: starred);
    final delim = body.characters.first;
    final end = t.incomplete ? body.length : body.length - delim.length;
    final text = end > delim.length ? body.substring(delim.length, end) : '';
    return VerbNode(t.span, text, starred: starred);
  }

  /// A control sequence: a registered command, a symbol, or an error.
  MathNode? _command(Token t, _Stops stops) {
    final name = t.text;
    // \newcount\i, \chardef\c: a user's register replaces the command.
    if (_macros.hasState) {
      final bound = _macros.state('b$name');
      if (bound is RegisterRef) {
        _pop();
        return _register(t, bound);
      }
    }
    final spec = _commands[name];
    if (spec != null) {
      if (_mode == Mode.text && !spec.text) {
        _nonstrict(
          'mathCommandInText',
          '$name is a math command used in text mode',
          t.span,
        );
      } else if (_mode == Mode.math && !spec.math) {
        _nonstrict(
          'textCommandInMath',
          '$name is a text command used in math mode',
          t.span,
        );
      }
      _pop();
      return _nestedOrNull(t, () => spec.handler(this, t));
    }
    if (_mode == Mode.math) {
      final symbol = mathSymbols[name];
      if (symbol != null) {
        _pop();
        return _symbolNode(t, symbol);
      }
      final named = namedOperators[name];
      if (named != null) {
        _pop();
        return _namedOperator(t, name.substring(1), limits: named);
      }
      final textSym = textSymbols[name];
      if (textSym != null) {
        _pop();
        _nonstrict(
          'textSymbolInMath',
          '$name is a text symbol used in math mode',
          t.span,
        );
        return SymbolNode(t.span, textSym, AtomType.ord, command: name);
      }
    } else {
      final textSym = textSymbols[name];
      if (textSym != null) {
        _pop();
        return TextNode(t.span, _protect(textSym));
      }
      final symbol = mathSymbols[name];
      if (symbol != null) {
        _pop();
        _nonstrict(
          'mathSymbolInText',
          '$name is a math symbol used in text mode',
          t.span,
        );
        return TextNode(t.span, symbol.text);
      }
    }
    final accent = accents[name];
    if (accent != null) {
      _pop();
      return _nested(t, () => _accent(t, accent));
    }
    final brace = braces[name];
    if (brace != null) {
      _pop();
      return _nested(t, () {
        // mathtools' \overbracket[rule thickness][height]: read; the
        // bracket keeps its usual size.
        if (name == r'\overbracket' || name == r'\underbracket') {
          _rawStringArg(optional: true);
          _rawStringArg(optional: true);
        }
        final body = _mathArgument(t);
        return BraceNode(
          t.span.cover(body.span),
          body,
          brace.$1,
          over: brace.$2,
        );
      });
    }
    if (extensibleArrows.contains(name)) {
      _pop();
      return _nested(t, () => _extensibleArrow(t));
    }
    // A register: an assignment (`\arraycolsep=2pt`), or a \chardef'd
    // character.
    final register = registerOf(_macros, name);
    if (register != null) {
      _pop();
      return _register(t, register);
    }
    // Undefined.
    _pop();
    if (_isPartialAtEnd(t)) {
      // Probably still being typed: \fra → \frac.
      _sawIncomplete = true;
      return IncompleteNode(t.span, partial: name);
    }
    final guess = suggestCommand(name, [
      ..._allCommandNames,
      ..._macros.definedNames,
    ]);
    return _errorNode(
      'undefinedControlSequence',
      guess == null
          ? 'Undefined control sequence: $name'
          : 'Undefined control sequence: $name (did you mean $guess?)',
      t,
    );
  }

  MathNode? _register(Token t, RegisterRef r) {
    switch (r.kind) {
      case RegisterKind.chardef:
        final code = (r.initial as int?) ?? 0;
        if (code < 0 || code > 0x10FFFF) return null;
        final c = String.fromCharCode(code);
        return _mode == Mode.text
            ? TextNode(t.span, c)
            : SymbolNode(t.span, c, atomForCharacter(c));
      case RegisterKind.mathchardef:
        _x.pushAll(mathCharTokens((r.initial as int?) ?? 0, t.span));
        return null;
      default:
        try {
          assignRegister(_x, r);
        } on LimitExceeded catch (e) {
          _abort(e);
        }
        return null;
    }
  }

  /// The known command closest to [name] (at most two edits for longer
  /// names, one for short ones; swapped neighbours count as one), or
  /// null when nothing is close.
  static String? suggestCommand(String name, Iterable<String> known) {
    final limit = name.length <= 4 ? 1 : 2;
    String? best;
    var bestDistance = limit + 1;
    for (final k in known) {
      if ((k.length - name.length).abs() > limit) continue;
      final d = _distance(name, k, limit);
      if (d < bestDistance ||
          (d == bestDistance && best != null && k.length < best.length)) {
        best = k;
        bestDistance = d;
      }
    }
    return bestDistance <= limit ? best : null;
  }

  /// Optimal string alignment distance (Levenshtein plus adjacent
  /// transpositions), giving up early above [limit].
  static int _distance(String a, String b, int limit) {
    final d = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
    for (var i = 0; i <= a.length; i++) {
      d[i][0] = i;
    }
    for (var j = 0; j <= b.length; j++) {
      d[0][j] = j;
    }
    for (var i = 1; i <= a.length; i++) {
      var rowMin = 1 << 30;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        var v = [
          d[i - 1][j] + 1,
          d[i][j - 1] + 1,
          d[i - 1][j - 1] + cost,
        ].reduce((x, y) => x < y ? x : y);
        if (i > 1 &&
            j > 1 &&
            a[i - 1] == b[j - 2] &&
            a[i - 2] == b[j - 1] &&
            d[i - 2][j - 2] + 1 < v) {
          v = d[i - 2][j - 2] + 1;
        }
        d[i][j] = v;
        if (v < rowMin) rowMin = v;
      }
      if (rowMin > limit) return limit + 1;
    }
    return d[a.length][b.length];
  }

  MathNode _symbolNode(Token t, SymbolInfo info) {
    final node = SymbolNode(
      t.span,
      info.text,
      info.atom,
      command: t.text,
      variant: info.variant,
    );
    if (info.atom == AtomType.op) {
      return OpNode(
        t.span,
        node,
        isSymbol: true,
        limitsByDefault: limitsByDefault.contains(t.text),
        command: t.text,
      );
    }
    return node;
  }

  MathNode _namedOperator(Token t, String name, {required bool limits}) {
    final letters = <MathNode>[
      for (final c in name.split('')) SymbolNode(t.span, c, AtomType.ord),
    ];
    return OpNode(
      t.span,
      RowNode(t.span, letters),
      isSymbol: false,
      limitsByDefault: limits,
      command: t.text,
    );
  }

  // ---------------------------------------------------------------------
  // Arguments

  /// Whether [t] cannot start an argument.
  bool _stopsArgument(Token t) {
    if (t.kind == TokenKind.character && t.noexpand) return false;
    if (t.kind == TokenKind.character) {
      return t.text == '}' || t.text == '&' || t.text == '^' || t.text == '_';
    }
    if (t.isControl) {
      return const {
        r'\\', r'\cr', r'\end', r'\right', r'\middle', r'\endgroup', //
      }.contains(t.text);
    }
    return false;
  }

  /// A mandatory argument in the current mode: a braced group or a single
  /// token (with its own arguments, if it is a command).
  MathNode _mathArgument(Token command) {
    _skipSpaces();
    final t = _peek();
    if (t.isEof) {
      _incomplete('an argument for ${command.text}', t.span);
      return IncompleteNode(SourceSpan.empty(t.span.start));
    }
    if (_stopsArgument(t)) {
      _error(
        'missingArgument',
        'Expected an argument for ${command.text}',
        t.span,
      );
      return ErrorNode(
        SourceSpan.empty(t.span.start),
        'missingArgument',
        'Expected an argument for ${command.text}',
        '',
      );
    }
    if (_isChar(t, '{')) return _group();
    if (_mode == Mode.text) {
      final text = _TextBuffer();
      if (_textModeStep(t, text)) {
        final node = text.take();
        if (node == null) return RowNode(t.span, const []);
        return _ligatures
            ? TextNode(node.span, _applyLigatures(node.text))
            : node;
      }
    }
    return _parseBase(const _Stops()) ??
        RowNode(SourceSpan.empty(t.span.start), const []);
  }

  /// A mandatory argument parsed in [mode], restoring the mode afterwards.
  MathNode _argumentIn(Mode mode, Token command) {
    final saved = _mode;
    _setMode(mode);
    try {
      return _mathArgument(command);
    } finally {
      _setMode(saved);
    }
  }

  /// A text-mode argument (for `\text`, `\mbox`, `\fbox`…).
  MathNode _textArgument(Token command) => _argumentIn(Mode.text, command);

  /// `[…]` parsed in the current mode, or null when absent.
  RowNode? _optionalArgument(Token command) {
    _skipSpaces();
    final open = _peek();
    if (!_isChar(open, '[')) return null;
    _pop();
    final result = _nested(open, () {
      final (row, stop) = _parseRow(const _Stops(bracket: true));
      if (stop.isEof) {
        _incomplete(']', stop.span);
        return RowNode(
          SourceSpan.between(open.span.start, source.text.length),
          row.nodes,
          incomplete: true,
        );
      }
      final close = _pop();
      return RowNode(
        SourceSpan.between(open.span.start, close.span.end),
        row.nodes,
      );
    });
    return result is RowNode ? result : RowNode(result.span, [result]);
  }

  /// Raw text of a braced argument (no expansion): colour names,
  /// environment names, URLs, labels.
  String _rawStringArg({bool optional = false}) {
    _rawCutOff = false;
    _x.skipRawSpaces();
    final open = _x.peekRaw();
    if (optional) {
      if (!_isChar(open, '[')) return '';
    }
    final isGroup = _isChar(open, '{') || (optional && _isChar(open, '['));
    if (!isGroup) {
      if (optional) return '';
      if (open.isEof) {
        _rawCutOff = true;
        _incomplete('an argument', open.span);
        return '';
      }
      // A token that closes something outside cannot be the argument
      // (`x^{\eqref}`): it is missing, and the token stays.
      if ((open.kind == TokenKind.character &&
              (open.text == '}' || open.text == '&')) ||
          (open.isControl &&
              const {r'\\', r'\end', r'\right', r'\cr'}.contains(open.text))) {
        _error('missingArgument', 'Expected an argument', open.span);
        return '';
      }
      // A single token.
      _x.popRaw();
      return open.text;
    }
    _x.popRaw();
    final close = open.text == '{' ? '}' : ']';
    final b = StringBuffer();
    var depth = 0;
    while (true) {
      final t = _x.popRaw();
      if (t.isEof) {
        _rawCutOff = true;
        _incomplete(close, t.span);
        return b.toString();
      }
      if (t.kind == TokenKind.character) {
        if (t.text == '{') depth++;
        if (t.text == '}') {
          if (depth == 0 && close == '}') return b.toString();
          depth--;
        }
        if (t.text == ']' && depth == 0 && close == ']') return b.toString();
      }
      b.write(t.kind == TokenKind.space ? ' ' : t.text);
    }
  }

  /// A dimension argument: braced (`{1em}`), bracketed when [optional]
  /// (`[1em]`), or bare (`-3mu`, as after `\kern`). Registers
  /// (`\arraycolsep`), `\dimexpr` and factors (`2\jot`) are read as TeX
  /// reads them.
  Dimension? _sizeArg(Token command, {bool optional = false}) {
    final len = _lengthArg(command, optional: optional);
    if (len == null) return null;
    return _clampSize(len.base.toDimension(), command);
  }

  /// A glue or length argument, as [_sizeArg] reads it; [box] allows the
  /// content's `\height`, `\depth`, `\width` and `\totalheight`
  /// (`\raisebox`); [glue] reads `plus` and `minus` parts after a bare
  /// length.
  TexGlue? _lengthArg(
    Token command, {
    bool optional = false,
    bool box = false,
    bool glue = false,
  }) {
    _x.skipRawSpaces();
    final open = _x.peekRaw();
    if (optional && !_isChar(open, '[')) return null;
    if (optional || _isChar(open, '{')) {
      final tokens = _rawGroupTokens(optional: optional);
      final cutOff = _rawCutOff;
      // Most arguments are one length, read by a pattern.
      if (!tokens.any((t) => t.isControl)) {
        final text = _tokenText(tokens);
        final d = parseDimension(text);
        if (d != null) return TexGlue(TexLength.fromDimension(d));
        if (!RegExp(
          'plus|minus|fil|true',
          caseSensitive: false,
        ).hasMatch(text)) {
          if (cutOff) {
            _sawIncomplete = true;
            return null;
          }
          _error(
            'invalidSize',
            "Invalid size '$text' for ${command.text}",
            command.span,
          );
          return null;
        }
      }
      if (cutOff) {
        _sawIncomplete = true;
        return null;
      }
      return _scanLength(command, tokens, box: box);
    }
    // Bare: `\kern-3mu`, `\hskip 2pt plus 1fil`.
    String? problem;
    final s = TexScanner(
      _x,
      boxDimensions: box,
      onError: (_, m, _) {
        problem ??= m;
      },
    );
    try {
      final TexGlue? v = glue
          ? s.scanGlue()
          : switch (s.scanDimen()) {
              null => null,
              final d => TexGlue(d),
            };
      if (s.incomplete) {
        _sawIncomplete = true;
        return v;
      }
      if (problem != null) {
        _error('invalidSize', '$problem for ${command.text}', command.span);
      }
      return v;
    } on LimitExceeded catch (e) {
      _abort(e);
      return null;
    }
  }

  /// [tokens] (an argument's) read as glue, with one error for anything
  /// wrong.
  TexGlue? _scanLength(Token command, List<Token> tokens, {bool box = false}) {
    String? problem;
    try {
      final at = SourceSpan(command.span.end, command.span.end);
      _x.pushAll([...tokens, scanEnd(at)]);
      final s = TexScanner(
        _x,
        boxDimensions: box,
        onError: (_, m, _) {
          problem ??= m;
        },
      );
      final v = s.scanGlue();
      var junk = false;
      while (true) {
        final t = _x.popRaw();
        if (t.isEof || isScanEnd(t)) break;
        if (t.kind != TokenKind.space) junk = true;
      }
      if (v == null || problem != null || junk) {
        _error(
          'invalidSize',
          "Invalid size '${_tokenText(tokens).trim()}' for ${command.text}",
          command.span,
        );
      }
      return v;
    } on LimitExceeded catch (e) {
      _abort(e);
      return null;
    }
  }

  /// The raw tokens of a braced (or, when [optional], bracketed) argument,
  /// or the single token given instead of one. Sets [_rawCutOff].
  List<Token> _rawGroupTokens({bool optional = false}) {
    _rawCutOff = false;
    _x.skipRawSpaces();
    final open = _x.peekRaw();
    final isGroup = _isChar(open, '{') || (optional && _isChar(open, '['));
    if (!isGroup) {
      if (open.isEof) {
        _rawCutOff = true;
        return const [];
      }
      return [_x.popRaw()];
    }
    _x.popRaw();
    final close = open.text == '{' ? '}' : ']';
    final out = <Token>[];
    var depth = 0;
    while (true) {
      final t = _x.popRaw();
      if (t.isEof) {
        _rawCutOff = true;
        return out;
      }
      if (t.kind == TokenKind.character && !t.noexpand) {
        if (t.text == '{') depth++;
        if (t.text == '}') {
          if (depth == 0 && close == '}') return out;
          depth--;
        }
        if (t.text == ']' && depth == 0 && close == ']') return out;
      }
      out.add(t);
    }
  }

  /// TeX's `\maxdimen` (16383.99999pt) in em at the 10pt base: no
  /// dimension is larger, whatever [ParseOptions.maxSize] says.
  static const _maxDimenEm = 1638.399999;

  /// TeX's largest factor or dimension in points, 16383.99999.
  static const _maxFactor = 16383.99999;

  /// [text] as a dimension (see [parseDimension]), limited as by
  /// [_clampSize]; null when it is not one.
  Dimension? _dimensionOf(String text, Token command) {
    final d = parseDimension(text);
    return d == null ? null : _clampSize(d, command);
  }

  /// [d] limited to [ParseOptions.maxSize] em and to TeX's `\maxdimen`,
  /// whatever its unit (absolute units at TeX's 10pt base, as the layout
  /// converts them). Past `\maxdimen` TeX stops with "Dimension too
  /// large": an error here, the length clamped; past only maxSize, a
  /// warning.
  /// [d] limited to `\maxdimen` and [ParseOptions.maxSize], reported
  /// against [command] (silently without one: a register's value, whose
  /// arithmetic reports its own overflow).
  Dimension _clampSize(Dimension d, [Token? command]) {
    final perEm = switch (d.unit) {
      LengthUnit.em => 1.0,
      LengthUnit.ex => 1 / 0.431,
      LengthUnit.mu => 18.0,
      _ => 10 / d.unit.points,
    };
    final em = d.value / perEm;
    final limit = math.min(options.maxSize, _maxDimenEm);
    if (em.abs() > limit) {
      final tooLarge = em.abs() > _maxDimenEm;
      if (command != null) {
        _report(
          Diagnostic(
            code: 'dimensionTooLarge',
            message: tooLarge
                ? 'Dimension too large for ${command.text} '
                      r'(the largest is \maxdimen, 16383.99999pt)'
                : 'Size for ${command.text} larger than maxSize '
                      '(${options.maxSize}em); clamped',
            span: command.span,
            severity: tooLarge ? Severity.error : Severity.warning,
          ),
        );
      }
      return Dimension(em.sign * limit * perEm, d.unit);
    }
    return d;
  }

  /// A plain number ([text]) as `\leftroot`, `\skew` or `\hdotsfor` takes:
  /// null unless finite; limited to TeX's largest, 16383.99999, with an
  /// error past it.
  double? _factor(String text, Token command) {
    final n = double.tryParse(text);
    if (n == null || !n.isFinite) return null;
    if (n.abs() <= _maxFactor) return n;
    _error(
      'dimensionTooLarge',
      'Number too large for ${command.text} (the largest is 16383.99999)',
      command.span,
    );
    return n.sign * _maxFactor;
  }

  /// A colour argument, with an optional xcolor model: `[rgb]{…}`, else
  /// [model] (`\fcolorbox[rgb]{1,0,0}{0,1,0}`: one model for both).
  /// Colours `\definecolor` defined win over the built-in names.
  LatexColor? _colorArg(Token command, {String model = ''}) {
    final own = _rawStringArg(optional: true);
    if (own.isNotEmpty) model = own;
    final value = _rawStringArg();
    LatexColor? defined(String name) => definedColor(_macros, name);
    final color = model.isEmpty
        ? parseColor(value, defined: defined)
        : parseModelColor(model, value, defined: defined);
    if (color == null) {
      if (_rawCutOff) return null;
      _error('invalidColor', "Invalid colour '$value'", command.span);
    }
    return color;
  }

  /// A delimiter after `\left`, `\right`, `\middle` or `\big`.
  String _delimiter(Token command) {
    _x.skipRawSpaces();
    // A command still being typed (`\left\del` → `\delimiter`), before a
    // macro of that name expands.
    final raw = _x.peekRaw();
    if (raw.kind == TokenKind.controlWord &&
        delimiterText(raw.text) == null &&
        _isPartialAtEnd(raw)) {
      _x.popRaw();
      _sawIncomplete = true;
      return '.';
    }
    _skipSpaces();
    final t = _pop();
    if (t.isEof) {
      _incomplete('a delimiter after ${command.text}', t.span);
      return '.';
    }
    var d = delimiterText(t.text);
    if (d == null && (t.text == r'\[' || t.text == r'\]')) {
      // Leniency: Markdown escapes `\left\[`; LaTeX rejects `\[` here.
      d = t.text.substring(1);
      _nonstrict(
        'escapedBracket',
        '${t.text} is not a delimiter; read as ${t.text.substring(1)}',
        t.span,
      );
    }
    if (d == null && t.isControl && _isPartialAtEnd(t)) {
      _sawIncomplete = true;
      return '.';
    }
    if (d == null) {
      _error(
        'invalidDelimiter',
        "Invalid delimiter '${t.text}' after ${command.text}",
        t.span,
      );
      _x.push(t);
      return '.';
    }
    _delimiterEnd = t.span.end;
    return d;
  }

  /// Where the last delimiter read by [_delimiter] ends (for spans that
  /// must include it, such as `\left…\right)`).
  int _delimiterEnd = 0;

  // ---------------------------------------------------------------------
  // Numbering

  void _setTag(TagNode tag) {
    if (_tag != null) {
      _error('multipleTag', r'Multiple \tag', tag.span);
      return;
    }
    _tag = tag;
  }

  void _setLabel(String label, SourceSpan span) {
    if (_label != null) {
      _error('multipleLabel', r'Multiple \label', span);
      return;
    }
    _label = label;
  }

  /// The whole formula as the rows of an implicit `aligned`.
  RowNode _alignedRoot() {
    const at = Token(TokenKind.controlWord, r'\begin', SourceSpan.empty(0));
    _report(
      Diagnostic(
        code: 'implicitAlignment',
        message:
            '& outside an environment: the formula is laid out as '
            r'\begin{aligned}…\end{aligned}',
        span: SourceSpan(0, source.text.length),
        severity: Severity.warning,
      ),
    );
    final array = _nested(
      at,
      () => _arrayNode(
        at,
        'aligned',
        ArrayKind.aligned,
        spec: _environments['aligned'],
        untilEnd: true,
      ),
    );
    return RowNode(SourceSpan(0, source.text.length), [array]);
  }

  /// Where [text] shows that every backslash in it was doubled: every run
  /// of backslashes has an even length and one `\\` is followed by the
  /// name of a known command of two letters or more (`\\frac`). Null
  /// otherwise.
  SourceSpan? _looksDoubled(String text) {
    if (!text.contains(r'\\')) return null;
    SourceSpan? evidence;
    var i = 0;
    while (i < text.length) {
      if (text.codeUnitAt(i) != 0x5C) {
        i++;
        continue;
      }
      var j = i;
      while (j < text.length && text.codeUnitAt(j) == 0x5C) {
        j++;
      }
      if ((j - i).isOdd) return null;
      if (evidence == null && j - i == 2) {
        var k = j;
        while (k < text.length && _isAsciiLetterCode(text.codeUnitAt(k))) {
          k++;
        }
        if (k - j >= 2 && _isDefined('\\${text.substring(j, k)}')) {
          evidence = SourceSpan(i, k);
        }
      }
      i = j;
    }
    return evidence;
  }

  /// Takes the numbering state of the current row and resets it.
  (TagNode?, String?, bool) _takeNumbering() {
    final result = (_tag, _label, _noNumber);
    _tag = null;
    _label = null;
    _noNumber = false;
    return result;
  }
}

final _dimension = RegExp(
  r'^\s*([-+]*)\s*(\d+(?:[.,]\d*)?|[.,]\d+)\s*([a-zA-Z]{2})\s*$',
);

/// Whether [s] starts with an ASCII letter.
bool _startsWithAsciiLetter(String s) =>
    s.isNotEmpty && _isAsciiLetterCode(s.codeUnitAt(0));

bool _isAsciiLetterCode(int c) =>
    (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

/// Parses a TeX dimension such as `-1.5em` or `3 mu`.
Dimension? parseDimension(String text) {
  final m = _dimension.firstMatch(text);
  if (m == null) return null;
  final unit = LengthUnit.parse(m[3]!);
  if (unit == null) return null;
  final negative = '-'.allMatches(m[1]!).length.isOdd;
  final value = double.parse(m[2]!.replaceAll(',', '.'));
  return Dimension(negative ? -value : value, unit);
}

const Map<String, String> _unicodeSuperscripts = {
  '⁰': '0', '¹': '1', '²': '2', '³': '3', '⁴': '4', '⁵': '5', '⁶': '6', //
  '⁷': '7', '⁸': '8', '⁹': '9', '⁺': '+', '⁻': '−', '⁼': '=', '⁽': '(',
  '⁾': ')', 'ⁿ': 'n', 'ⁱ': 'i',
  // Modifier letters (their compatibility decompositions), typed as
  // superscripts: Aᵀ, eⁱᵖ.
  'ᴬ': 'A', 'ᴮ': 'B', 'ᴰ': 'D', 'ᴱ': 'E', 'ᴳ': 'G', 'ᴴ': 'H', 'ᴵ': 'I',
  'ᴶ': 'J', 'ᴷ': 'K', 'ᴸ': 'L', 'ᴹ': 'M', 'ᴺ': 'N', 'ᴼ': 'O', 'ᴾ': 'P',
  'ᴿ': 'R', 'ᵀ': 'T', 'ᵁ': 'U', 'ⱽ': 'V', 'ᵂ': 'W', 'ᵃ': 'a', 'ᵇ': 'b',
  'ᶜ': 'c', 'ᵈ': 'd', 'ᵉ': 'e', 'ᶠ': 'f', 'ᵍ': 'g', 'ʰ': 'h', 'ʲ': 'j',
  'ᵏ': 'k', 'ˡ': 'l', 'ᵐ': 'm', 'ᵒ': 'o', 'ᵖ': 'p', 'ʳ': 'r', 'ˢ': 's',
  'ᵗ': 't', 'ᵘ': 'u', 'ᵛ': 'v', 'ʷ': 'w', 'ˣ': 'x', 'ʸ': 'y', 'ᶻ': 'z',
  'ᵅ': 'α', 'ᵝ': 'β', 'ᵞ': 'γ', 'ᵟ': 'δ', 'ᵋ': 'ε', 'ᶿ': 'θ', 'ᶥ': 'ι',
  'ᵠ': 'φ', 'ᵡ': 'χ',
};

const Map<String, String> _unicodeSubscripts = {
  '₀': '0', '₁': '1', '₂': '2', '₃': '3', '₄': '4', '₅': '5', '₆': '6', //
  '₇': '7', '₈': '8', '₉': '9', '₊': '+', '₋': '−', '₌': '=', '₍': '(',
  '₎': ')', 'ₐ': 'a', 'ₑ': 'e', 'ₒ': 'o', 'ₓ': 'x', 'ₕ': 'h', 'ₖ': 'k',
  'ₗ': 'l', 'ₘ': 'm', 'ₙ': 'n', 'ₚ': 'p', 'ₛ': 's', 'ₜ': 't', 'ᵢ': 'i',
  'ⱼ': 'j', 'ᵣ': 'r', 'ᵤ': 'u', 'ᵥ': 'v', 'ₔ': 'ə', 'ᵦ': 'β', 'ᵧ': 'γ',
  'ᵨ': 'ρ', 'ᵩ': 'φ', 'ᵪ': 'χ',
};

// A typed ∫ is \int (limits beside), not \intop, which shares its glyph.
final Set<String> _limitsByDefaultChars = {
  for (final c in limitsByDefault)
    if (c != r'\intop') mathSymbols[c]!.text,
};
