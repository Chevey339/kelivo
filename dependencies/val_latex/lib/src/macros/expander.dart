import '../diagnostics.dart';
import '../lexer/lexer.dart';
import '../lexer/token.dart';
import '../source/span.dart';
import 'macro.dart';

/// Parsing mode, which some macros (`\TextOrMath`, `\dots`) depend on.
enum Mode {
  /// Math mode.
  math,

  /// Text mode (inside `\text{…}` and friends).
  text,
}

/// Reads tokens from a [Lexer] and expands macros.
///
/// The parser reads through [peek]/[pop], which return the next token that
/// is not a macro. Raw access ([peekRaw]/[popRaw]) is for arguments that must
/// not be expanded, such as a `\def` body.
final class MacroExpander {
  /// Creates an expander over [lexer].
  MacroExpander(
    this._lexer,
    this.macros, {
    required this.maxExpand,
    required this.report,
    required this.isDefined,
    required this.maxTokens,
    this.overBudget,
  });

  /// Returns true when the parse has run out of time. Checked as work is
  /// done (expansions and the tokens they produce), never more than a few
  /// thousand tokens apart, so no single expansion can outrun it.
  final bool Function()? overBudget;

  /// Maximum number of tokens all expansions together may produce.
  final int maxTokens;

  final Lexer _lexer;

  /// The macro definitions in effect.
  final MacroTable macros;

  /// Maximum number of expansions.
  final int maxExpand;

  /// Receives diagnostics raised while expanding.
  final void Function(Diagnostic diagnostic) report;

  /// Whether a control sequence has any meaning (macro, function, symbol).
  final bool Function(String name) isDefined;

  /// Current mode, kept in sync by the parser.
  Mode mode = Mode.math;

  /// Set when an argument or definition was cut off by the end of input.
  bool hitEndOfInput = false;

  final List<Token> _stack = [];
  int _expansions = 0;

  /// Tokens produced by expansions so far.
  int _tokens = 0;

  /// [_tokens] plus [_expansions] at which [overBudget] is next asked.
  int _nextTimeCheck = _timeCheckEvery;

  static const _timeCheckEvery = 4096;

  /// While non-null, reads below this stack height return end of input.
  /// Used to expand a closed token list (`\edef`).
  int? _floor;

  /// Number of expansions performed so far.
  int get expansionCount => _expansions;

  /// Number of tokens expansions have produced so far.
  int get tokenCount => _tokens;

  /// Accounts for an expansion of [call] about to produce [count] tokens:
  /// throws [LimitExceeded] past [maxTokens] or the time budget. Called
  /// before the tokens are built where their number is known in advance.
  void _produce(int count, Token call) {
    _tokens += count;
    if (_tokens > maxTokens) {
      throw LimitExceeded(
        'maxTokens',
        'Macro expansion produced more than $maxTokens tokens; '
            'the input may contain a runaway definition',
        call.span,
      );
    }
    if (_tokens + _expansions >= _nextTimeCheck) {
      _nextTimeCheck = _tokens + _expansions + _timeCheckEvery;
      _checkTime(call);
    }
  }

  void _checkTime(Token at) {
    if (overBudget?.call() ?? false) {
      throw LimitExceeded(
        'timeBudget',
        'Macro expansion ran past the time budget',
        at.span,
      );
    }
  }

  // ---------------------------------------------------------------------
  // Raw access

  /// The next token without expanding it.
  Token peekRaw() {
    if (_stack.isNotEmpty && (_floor == null || _stack.length > _floor!)) {
      return _stack.last;
    }
    if (_floor != null) return Token.eof(_lastOffset);
    final t = _lexer.next();
    if (t.isEof) return t;
    _stack.add(t);
    return t;
  }

  /// Removes and returns the next token without expanding it.
  Token popRaw() {
    final t = peekRaw();
    if (!t.isEof) _stack.removeLast();
    if (t.isEof) hitEndOfInput = true;
    return t;
  }

  int get _lastOffset => _lexer.position;

  /// Pushes [token] back so it is read next.
  void push(Token token) => _stack.add(token);

  /// Pushes [tokens] so that `tokens.first` is read next.
  void pushAll(List<Token> tokens) {
    for (var i = tokens.length - 1; i >= 0; i--) {
      _stack.add(tokens[i]);
    }
  }

  /// Skips space tokens without expanding.
  void skipRawSpaces() {
    while (peekRaw().kind == TokenKind.space) {
      popRaw();
    }
  }

  // ---------------------------------------------------------------------
  // Expanded access

  /// The next unexpandable token, expanding macros as needed.
  Token peek() {
    while (true) {
      final t = peekRaw();
      if (!_expandable(t)) return t;
      _expandOnce();
    }
  }

  /// Removes and returns the next unexpandable token.
  Token pop() {
    final t = peek();
    if (t.isEof) {
      hitEndOfInput = true;
      return t;
    }
    _stack.removeLast();
    return t;
  }

  /// Skips expanded space tokens.
  void skipSpaces() {
    while (peek().kind == TokenKind.space) {
      pop();
    }
  }

  bool _expandable(Token t) {
    if (t.noexpand) return false;
    if (t.isControl || (t.kind == TokenKind.character && t.text == '~')) {
      return macros[t.text] != null;
    }
    return false;
  }

  /// Whether [t] is the last thing in the source (nothing, not even a
  /// space, follows it).
  bool isAtEnd(Token t) => t.span.end >= _lexer.input.length;

  /// Whether [t] is a macro that would be expanded.
  bool isExpandable(Token t) => _expandable(t);

  /// Expands the next token once if it is a macro. Returns false otherwise.
  bool expandOnce() {
    final t = peekRaw();
    if (!_expandable(t)) return false;
    _expandOnce();
    return true;
  }

  void _expandOnce() {
    final call = popRaw();
    final def = macros[call.text]!;
    if (++_expansions > maxExpand) {
      throw LimitExceeded(
        'maxExpand',
        'Too many macro expansions (limit $maxExpand); '
            'the input may contain an infinite loop',
        call.span,
      );
    }
    switch (def) {
      case LetMacro(:final token):
        _produce(1, call);
        push(token.withSpan(call.span).asNoexpand());
      case FunctionMacro(:final expand):
        _produce(0, call);
        final out = expand(this, call);
        _produce(out.length, call);
        pushAll(out);
      case TokenMacro():
        // Counted before substitution: one expansion may double its input.
        pushAll(_expandTokenMacro(def, call));
    }
  }

  List<Token> _expandTokenMacro(TokenMacro def, Token call) {
    final args = <List<Token>>[];
    int? cutOffArg;
    var end = call.span.end;
    final delimiters = def.delimiters;
    if (delimiters != null) {
      if (!_matchDelimiter(delimiters[0])) {
        report(
          Diagnostic(
            code: 'macroDelimiterMismatch',
            message: "Use of ${call.text} doesn't match its definition",
            span: call.span,
          ),
        );
        return const [];
      }
      for (var i = 1; i <= def.numArgs; i++) {
        final delim = i < delimiters.length ? delimiters[i] : const <Token>[];
        final arg = delim.isEmpty
            ? readArgument()
            : _readDelimitedArgument(delim);
        if (arg.incomplete) cutOffArg ??= args.length;
        args.add(arg.tokens);
        end = arg.end > end ? arg.end : end;
      }
    } else {
      var remaining = def.numArgs;
      if (def.optionalDefault != null) {
        final opt = readOptionalArgument();
        if (opt != null && opt.incomplete) cutOffArg ??= args.length;
        args.add(opt?.tokens ?? def.optionalDefault!);
        if (opt != null && opt.end > end) end = opt.end;
        remaining--;
      }
      for (var i = 0; i < remaining; i++) {
        final arg = readArgument();
        if (arg.incomplete) cutOffArg ??= args.length;
        args.add(arg.tokens);
        if (arg.end > end) end = arg.end;
      }
    }
    _produce(_substitutedLength(def.body, args), call);
    final span = SourceSpan(call.span.start, end);
    return substitute(def.body, args, span, cutOffArg: cutOffArg);
  }

  /// How many tokens [substitute] makes of [body] with [args] (at most).
  static int _substitutedLength(List<Token> body, List<List<Token>> args) {
    var n = 0;
    for (var i = 0; i < body.length; i++) {
      final t = body[i];
      if (t.kind == TokenKind.character &&
          t.text == '#' &&
          i + 1 < body.length) {
        final index = int.tryParse(body[i + 1].text);
        if (index != null && index >= 1 && index <= args.length) {
          n += args[index - 1].length;
          i++;
          continue;
        }
      }
      n++;
    }
    return n;
  }

  /// Replaces `#n` in [body] with [args] and `##` with `#`. Body tokens get
  /// [span]; argument tokens keep their own.
  ///
  /// When argument [cutOffArg] (0-based) was cut off by the end of input,
  /// the expansion stops right after its first use: the rest of the body
  /// (closing delimiters, `\right`…) belongs to input that has not arrived.
  static List<Token> substitute(
    List<Token> body,
    List<List<Token>> args,
    SourceSpan span, {
    int? cutOffArg,
  }) {
    final out = <Token>[];
    for (var i = 0; i < body.length; i++) {
      final t = body[i];
      if (t.kind == TokenKind.character &&
          t.text == '#' &&
          i + 1 < body.length) {
        final n = body[i + 1];
        if (n.kind == TokenKind.character && n.text == '#') {
          out.add(n.withSpan(span));
          i++;
          continue;
        }
        final index = int.tryParse(n.text);
        if (n.kind == TokenKind.character &&
            index != null &&
            index >= 1 &&
            index <= 9) {
          if (index <= args.length) out.addAll(args[index - 1]);
          if (cutOffArg != null && index - 1 == cutOffArg) return out;
          i++;
          continue;
        }
      }
      out.add(t.withSpan(span));
    }
    return out;
  }

  // ---------------------------------------------------------------------
  // Arguments

  /// Reads one undelimited argument: a braced group (without its braces) or
  /// a single token. Spaces before it are skipped.
  MacroArgument readArgument() {
    skipRawSpaces();
    final first = popRaw();
    if (first.isEof) {
      return MacroArgument(const [], first.span.end, incomplete: true);
    }
    if (first.kind == TokenKind.character && first.text == '{') {
      return _readBalanced(first);
    }
    if (first.kind == TokenKind.character && first.text == '}') {
      // Not an argument: put it back for the parser to report.
      push(first);
      return MacroArgument(const [], first.span.start, incomplete: false);
    }
    return MacroArgument([first], first.span.end);
  }

  /// Reads `[…]` if present (after optional spaces), balanced on braces.
  MacroArgument? readOptionalArgument() {
    skipRawSpaces();
    final open = peekRaw();
    if (!(open.kind == TokenKind.character && open.text == '[')) return null;
    popRaw();
    final tokens = <Token>[];
    var depth = 0;
    while (true) {
      final t = popRaw();
      if (t.isEof) {
        return MacroArgument(tokens, t.span.end, incomplete: true);
      }
      if (t.kind == TokenKind.character) {
        if (t.text == '{') depth++;
        if (t.text == '}') depth--;
        if (t.text == ']' && depth == 0) {
          return MacroArgument(tokens, t.span.end);
        }
      }
      tokens.add(t);
    }
  }

  MacroArgument _readBalanced(Token open) {
    final tokens = <Token>[];
    var depth = 1;
    while (true) {
      final t = popRaw();
      if (t.isEof) return MacroArgument(tokens, t.span.end, incomplete: true);
      if (t.kind == TokenKind.character) {
        if (t.text == '{') depth++;
        if (t.text == '}') {
          depth--;
          if (depth == 0) return MacroArgument(tokens, t.span.end);
        }
      }
      tokens.add(t);
      // A long argument (one a runaway macro built) is work too.
      if ((tokens.length & 4095) == 0) _checkTime(open);
    }
  }

  MacroArgument _readDelimitedArgument(List<Token> delimiter) {
    final tokens = <Token>[];
    var depth = 0;
    while (true) {
      if (depth == 0 && _matchDelimiter(delimiter)) {
        // A single braced group around the whole argument is stripped.
        if (tokens.length >= 2 &&
            tokens.first.text == '{' &&
            tokens.last.text == '}' &&
            _isOneGroup(tokens)) {
          return MacroArgument(
            tokens.sublist(1, tokens.length - 1),
            tokens.last.span.end,
          );
        }
        return MacroArgument(
          tokens,
          tokens.isEmpty ? _lastOffset : tokens.last.span.end,
        );
      }
      final t = popRaw();
      if (t.isEof) return MacroArgument(tokens, t.span.end, incomplete: true);
      if (t.kind == TokenKind.character) {
        if (t.text == '{') depth++;
        if (t.text == '}') depth--;
      }
      tokens.add(t);
    }
  }

  static bool _isOneGroup(List<Token> tokens) {
    var depth = 0;
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      if (t.kind != TokenKind.character) continue;
      if (t.text == '{') depth++;
      if (t.text == '}') {
        depth--;
        if (depth == 0 && i != tokens.length - 1) return false;
      }
    }
    return true;
  }

  /// Consumes [delimiter] if the input starts with it.
  bool _matchDelimiter(List<Token> delimiter) {
    if (delimiter.isEmpty) return true;
    final taken = <Token>[];
    for (final expected in delimiter) {
      final t = peekRaw();
      if (t.kind != expected.kind || t.text != expected.text) {
        for (var i = taken.length - 1; i >= 0; i--) {
          push(taken[i]);
        }
        return false;
      }
      taken.add(popRaw());
    }
    return true;
  }

  // ---------------------------------------------------------------------
  // Helpers for function macros

  /// Fully expands [tokens] (for `\edef`, `\xdef`).
  List<Token> expandTokens(List<Token> tokens) {
    final savedFloor = _floor;
    final savedHitEnd = hitEndOfInput;
    final base = _stack.length;
    _floor = base;
    pushAll(tokens);
    final out = <Token>[];
    try {
      while (_stack.length > base) {
        final t = peekRaw();
        if (_expandable(t)) {
          _expandOnce();
          continue;
        }
        if (_stack.length <= base) break;
        out.add(_stack.removeLast());
      }
    } finally {
      _floor = savedFloor;
      hitEndOfInput = savedHitEnd;
    }
    return out;
  }

  /// Reads a control-sequence name, either bare (`\foo`) or braced
  /// (`{\foo}`). Returns null (and leaves input) when neither is present.
  Token? readMacroName() {
    skipRawSpaces();
    final t = peekRaw();
    if (t.isControl || (t.kind == TokenKind.character && t.text == '~')) {
      return popRaw();
    }
    if (t.kind == TokenKind.character && t.text == '{') {
      popRaw();
      skipRawSpaces();
      final name = popRaw();
      skipRawSpaces();
      final close = peekRaw();
      if (close.kind == TokenKind.character && close.text == '}') popRaw();
      if (name.isControl) return name;
      return null;
    }
    return null;
  }
}

/// A macro argument read by [MacroExpander].
final class MacroArgument {
  /// Creates an argument.
  const MacroArgument(this.tokens, this.end, {this.incomplete = false});

  /// The argument's tokens (braces removed).
  final List<Token> tokens;

  /// Source offset just after the argument.
  final int end;

  /// Whether the end of input cut the argument off.
  final bool incomplete;
}
