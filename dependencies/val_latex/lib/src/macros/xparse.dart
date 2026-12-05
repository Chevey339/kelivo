// Document commands and environments: LaTeX's \newenvironment and the
// xparse (ltcmd) interface, \NewDocumentCommand and its kin, written from
// the LaTeX 2e manual (usrguide) and the xparse documentation: argument
// types m, o, O{…}, s, t, r, R, d, D, e, E, v and the + prefix; the
// \IfValueTF, \IfNoValueTF and \IfBooleanTF tests.

import '../diagnostics.dart';
import '../lexer/lexer.dart';
import '../lexer/token.dart';
import '../source/span.dart';
import 'expander.dart';
import 'macro.dart';

bool _isChar(Token t, String c) => t.kind == TokenKind.character && t.text == c;

List<Token> _lex(String s, SourceSpan at) => [
  for (final t in Lexer(s).tokenize()) t.withSpan(at),
];

/// The value an absent optional argument has.
const _noValue = '-NoValue-';

Token _boolean(bool value, SourceSpan at) => Token(
  TokenKind.controlWord,
  value ? r'\BooleanTrue' : r'\BooleanFalse',
  at,
);

/// One argument of an xparse specification.
final class _Arg {
  const _Arg(this.type, {this.open, this.close, this.defaults = const []});

  /// m, o, O, s, t, r, R, d, D, e, E, v.
  final String type;

  /// The delimiters of t (the token), r, R, d, D.
  final Token? open, close;

  /// Defaults of O, R, D (one) and E (one per embellishment); for e and E
  /// [embellishments] lists the tokens.
  final List<List<Token>> defaults;
}

/// A parsed argument specification.
final class _Spec {
  _Spec(this.args, this.embellished);

  final List<_Arg> args;

  /// For e and E arguments: their tokens, in order (index into args gives
  /// one argument per token).
  final Map<int, List<Token>> embellished;

  /// How many `#` parameters the arguments give.
  int get count {
    var n = 0;
    for (var i = 0; i < args.length; i++) {
      n += embellished[i]?.length ?? 1;
    }
    return n;
  }
}

/// Splits [tokens] into braced groups and single tokens.
List<List<Token>> _groups(List<Token> tokens) {
  final out = <List<Token>>[];
  var i = 0;
  while (i < tokens.length) {
    final t = tokens[i];
    if (t.kind == TokenKind.space) {
      i++;
      continue;
    }
    if (_isChar(t, '{')) {
      var depth = 0;
      final start = i;
      for (; i < tokens.length; i++) {
        if (_isChar(tokens[i], '{')) depth++;
        if (_isChar(tokens[i], '}') && --depth == 0) break;
      }
      out.add(tokens.sublist(start + 1, i.clamp(start + 1, tokens.length)));
      i++;
    } else {
      out.add([t]);
      i++;
    }
  }
  return out;
}

/// Parses an xparse argument specification; null (reported) when invalid.
_Spec? _parseSpec(MacroExpander e, List<Token> spec, SourceSpan at) {
  final args = <_Arg>[];
  final embellished = <int, List<Token>>{};
  final items = _groups(spec);
  var i = 0;
  List<Token>? next() => i < items.length ? items[i++] : null;
  Token? nextToken() {
    final g = next();
    return g == null || g.isEmpty ? null : g.first;
  }

  while (i < items.length) {
    final item = items[i++];
    if (item.length != 1) {
      e.report(
        Diagnostic(
          code: 'invalidArgumentSpec',
          message: 'Invalid argument specification',
          span: at,
        ),
      );
      return null;
    }
    final type = item.single.text;
    switch (type) {
      // Prefixes: long arguments, no space skipping. Processors and
      // key–value handling are not applied.
      case '+' || '!':
        continue;
      case '>' || '=':
        next();
        continue;
      case 'm' || 'o' || 's' || 'v' || 'l' || 'b':
        args.add(_Arg(type));
      case 'O':
        args.add(_Arg(type, defaults: [next() ?? const []]));
      case 't':
        args.add(_Arg(type, open: nextToken()));
      case 'r' || 'd':
        args.add(_Arg(type, open: nextToken(), close: nextToken()));
      case 'R' || 'D':
        args.add(
          _Arg(
            type,
            open: nextToken(),
            close: nextToken(),
            defaults: [next() ?? const []],
          ),
        );
      case 'e' || 'E':
        final tokens = [
          for (final t in next() ?? const <Token>[])
            if (t.kind != TokenKind.space) t,
        ];
        final defaults = type == 'E'
            ? _groups(next() ?? const [])
            : const <List<Token>>[];
        embellished[args.length] = tokens;
        args.add(_Arg(type, defaults: defaults));
      default:
        e.report(
          Diagnostic(
            code: 'invalidArgumentSpec',
            message: "Unknown argument type '$type'",
            span: at,
          ),
        );
        return null;
    }
  }
  final result = _Spec(args, embellished);
  if (result.count > 9) {
    e.report(
      Diagnostic(
        code: 'invalidArgumentSpec',
        message: 'More than 9 arguments',
        span: at,
      ),
    );
    return null;
  }
  return result;
}

/// Reads the arguments [spec] describes from [e].
List<List<Token>> _readArgs(MacroExpander e, _Spec spec, Token call) {
  final out = <List<Token>>[];
  final at = call.span;
  List<Token> noValue() => _lex(_noValue, at);
  for (var k = 0; k < spec.args.length; k++) {
    final a = spec.args[k];
    switch (a.type) {
      case 'm' || 'l':
        out.add(e.readArgument().tokens);
      case 'b':
        out.add(const []);
      case 'o' || 'O':
        final opt = e.readOptionalArgument();
        out.add(opt?.tokens ?? (a.type == 'o' ? noValue() : a.defaults.first));
      case 's' || 't':
        e.skipRawSpaces();
        final mark = a.type == 's' ? '*' : a.open?.text;
        final t = e.peekRaw();
        final present = mark != null && !t.isEof && t.text == mark;
        if (present) e.popRaw();
        out.add([_boolean(present, at)]);
      case 'r' || 'R' || 'd' || 'D':
        e.skipRawSpaces();
        final t = e.peekRaw();
        final open = a.open, close = a.close;
        if (open == null || close == null || t.isEof || t.text != open.text) {
          if (a.type == 'r' || a.type == 'R') {
            e.report(
              Diagnostic(
                code: 'missingArgument',
                message:
                    'Failed to find required argument starting with '
                    "'${open?.text}' for ${call.text}",
                span: at,
              ),
            );
          }
          out.add(
            a.type == 'R' || a.type == 'D' ? a.defaults.first : noValue(),
          );
          continue;
        }
        e.popRaw();
        final tokens = <Token>[];
        var depth = 0, nest = 0;
        while (true) {
          final u = e.popRaw();
          if (u.isEof) break;
          if (_isChar(u, '{')) depth++;
          if (_isChar(u, '}')) depth--;
          if (depth == 0 && u.text == open.text && open.text != close.text) {
            nest++;
          } else if (depth == 0 && u.text == close.text) {
            if (nest == 0) break;
            nest--;
          }
          tokens.add(u);
        }
        out.add(tokens);
      case 'e' || 'E':
        final marks = spec.embellished[k]!;
        final values = List<List<Token>?>.filled(marks.length, null);
        while (true) {
          e.skipRawSpaces();
          final t = e.peekRaw();
          final at = marks.indexWhere((m) => m.text == t.text && !t.isEof);
          if (at < 0 || values[at] != null) break;
          e.popRaw();
          values[at] = e.readArgument().tokens;
        }
        for (var m = 0; m < marks.length; m++) {
          out.add(
            values[m] ??
                (a.type == 'E' && m < a.defaults.length
                    ? a.defaults[m]
                    : noValue()),
          );
        }
      case 'v':
        e.skipRawSpaces();
        final open = e.popRaw();
        if (open.isEof) {
          out.add(const []);
          continue;
        }
        final close = _isChar(open, '{') ? '}' : open.text;
        final b = StringBuffer();
        var depth = 0;
        while (true) {
          final u = e.popRaw();
          if (u.isEof) break;
          if (close == '}' && _isChar(u, '{')) depth++;
          if (u.text == close && u.kind != TokenKind.controlWord) {
            if (depth == 0) break;
            depth--;
          }
          b.write(u.kind == TokenKind.space ? ' ' : u.text);
          if (u.kind == TokenKind.controlWord) b.write(' ');
        }
        out.add([
          for (final c in b.toString().runes)
            c == 0x20
                ? Token(TokenKind.space, ' ', at)
                : Token(
                    TokenKind.character,
                    String.fromCharCode(c),
                    at,
                    noexpand: true,
                  ),
        ]);
    }
  }
  return out;
}

/// A macro taking [spec]'s arguments into [body].
FunctionMacro _documentCommand(_Spec spec, List<Token> body) =>
    FunctionMacro((e, call) {
      final args = _readArgs(e, spec, call);
      return MacroExpander.substitute(body, args, call.span);
    });

enum _Define { mustBeNew, mustExist, ifMissing, always }

List<Token> _newDocumentCommand(MacroExpander e, Token call, _Define mode) {
  final name = e.readMacroName();
  final spec = e.readArgument();
  final body = e.readArgument();
  if (name == null) {
    if (!e.peekRaw().isEof) {
      e.report(
        Diagnostic(
          code: 'invalidDefinition',
          message: "${call.text}'s first argument must be a macro name",
          span: call.span,
        ),
      );
    }
    return const [];
  }
  if (spec.incomplete || body.incomplete) return const [];
  final parsed = _parseSpec(e, spec.tokens, call.span);
  if (parsed == null) return const [];
  final exists = e.isDefined(name.text);
  if (!_mayDefine(e, call, name.text, exists, mode, 'command')) {
    return const [];
  }
  e.macros.set(name.text, _documentCommand(parsed, body.tokens));
  return const [];
}

/// Reports a definition that the [mode] forbids; false when nothing
/// should be defined (`\Provide…` of an existing name).
bool _mayDefine(
  MacroExpander e,
  Token call,
  String name,
  bool exists,
  _Define mode,
  String what,
) {
  switch (mode) {
    case _Define.mustBeNew when exists:
      e.report(
        Diagnostic(
          code: 'redefinition',
          message: '${call.text}: $what $name already defined',
          span: call.span,
          severity: Severity.warning,
        ),
      );
    case _Define.mustExist when !exists:
      e.report(
        Diagnostic(
          code: 'redefinition',
          message: '${call.text}: $what $name is not defined',
          span: call.span,
          severity: Severity.warning,
        ),
      );
    case _Define.ifMissing when exists:
      return false;
    default:
      break;
  }
  return true;
}

// ---------------------------------------------------------------------------
// Environments

/// A user-defined environment.
final class _Environment {
  const _Environment({this.spec, this.begin = const [], this.end = const []});

  /// For xparse environments: the arguments, which the end code may use
  /// too. Null for `\newenvironment` ones, whose begin code is the macro
  /// `\name` and end code `\endname` (LaTeX's own scheme).
  final _Spec? spec;
  final List<Token> begin;
  final List<Token> end;
}

String _envName(MacroExpander e) =>
    e.readArgument().tokens.map((t) => t.text).join().trim();

_Environment? _environment(MacroTable m, String name) =>
    m.hasState ? m.state('env:$name') as _Environment? : null;

void _defineEnvironment(MacroExpander e, String name, _Environment env) {
  e.macros.setState('env:$name', env);
  // \begin and \end look for user environments from now on.
  if (!identical(e.macros[r'\begin'], _begin)) e.macros.set(r'\begin', _begin);
  if (!identical(e.macros[r'\end'], _end)) e.macros.set(r'\end', _end);
}

bool _environmentExists(MacroExpander e, String name) =>
    _environment(e.macros, name) != null ||
    e.isDefined('\\$name') ||
    // The parser's own environments.
    e.isDefined('{$name}');

/// LaTeX's `\newenvironment{name}[n][default]{begin}{end}`.
List<Token> _newenvironment(MacroExpander e, Token call, _Define mode) {
  if (_isChar(e.peekRaw(), '*')) e.popRaw();
  final name = _envName(e);
  var numArgs = 0;
  final count = e.readOptionalArgument();
  if (count != null) {
    final n = int.tryParse(count.tokens.map((t) => t.text).join().trim());
    if (n == null || n < 0 || n > 9) {
      if (!count.incomplete) {
        e.report(
          Diagnostic(
            code: 'invalidDefinition',
            message: 'Invalid number of arguments',
            span: call.span,
          ),
        );
      }
    } else {
      numArgs = n;
    }
  }
  final defaultArg = e.readOptionalArgument();
  final begin = e.readArgument();
  final end = e.readArgument();
  if (name.isEmpty || end.incomplete) return const [];
  final exists = _environmentExists(e, name);
  if (!_mayDefine(e, call, name, exists, mode, 'environment')) {
    return const [];
  }
  e.macros.set(
    '\\$name',
    TokenMacro(
      begin.tokens,
      numArgs: numArgs,
      optionalDefault: defaultArg == null || numArgs == 0
          ? null
          : defaultArg.tokens,
    ),
  );
  e.macros.set('\\end$name', TokenMacro(end.tokens));
  _defineEnvironment(e, name, const _Environment());
  return const [];
}

/// xparse's `\NewDocumentEnvironment{name}{spec}{begin}{end}`.
List<Token> _newDocumentEnvironment(MacroExpander e, Token call, _Define mode) {
  final name = _envName(e);
  final spec = e.readArgument();
  final begin = e.readArgument();
  final end = e.readArgument();
  if (name.isEmpty || end.incomplete) return const [];
  final parsed = _parseSpec(e, spec.tokens, call.span);
  if (parsed == null) return const [];
  final exists = _environmentExists(e, name);
  if (!_mayDefine(e, call, name, exists, mode, 'environment')) {
    return const [];
  }
  _defineEnvironment(
    e,
    name,
    _Environment(spec: parsed, begin: begin.tokens, end: end.tokens),
  );
  return const [];
}

/// `\begin` while user environments exist: theirs open a group and run
/// the begin code; others go to the parser.
final FunctionMacro _begin = FunctionMacro((e, call) {
  final arg = e.readArgument();
  final name = arg.tokens.map((t) => t.text).join().trim();
  final env = _environment(e.macros, name);
  if (env == null || arg.incomplete) return _passOn(call, arg);
  final at = SourceSpan(call.span.start, arg.end);
  final group = Token(TokenKind.controlWord, r'\begingroup', at);
  final spec = env.spec;
  if (spec == null) {
    return [group, Token(TokenKind.controlWord, '\\$name', at)];
  }
  final args = _readArgs(e, spec, call);
  final end = MacroExpander.substitute(env.end, args, at);
  return [
    group,
    // The end code, its arguments filled in, for \end to find.
    ..._lex(r'\def', at),
    Token(TokenKind.controlWord, '\\end$name', at),
    Token(TokenKind.character, '{', at),
    for (final t in end) ...(_isChar(t, '#') ? [t, t] : [t]),
    Token(TokenKind.character, '}', at),
    ...MacroExpander.substitute(env.begin, args, at),
  ];
});

/// `\end` while user environments exist.
final FunctionMacro _end = FunctionMacro((e, call) {
  final arg = e.readArgument();
  // `\end{na` at the end of input: still being typed.
  if (arg.incomplete) return const [];
  final name = arg.tokens.map((t) => t.text).join().trim();
  final env = _environment(e.macros, name);
  if (env == null) return _passOn(call, arg);
  final at = SourceSpan(call.span.start, arg.end);
  return [
    Token(TokenKind.controlWord, '\\end$name', at),
    Token(TokenKind.controlWord, r'\endgroup', at),
  ];
});

/// [call] and its argument as they were, for the parser.
List<Token> _passOn(Token call, MacroArgument arg) => [
  call.asNoexpand(),
  Token(TokenKind.character, '{', call.span),
  ...arg.tokens,
  if (!arg.incomplete) Token(TokenKind.character, '}', call.span),
];

/// Whether [tokens] are xparse's "no value".
bool _isNoValue(List<Token> tokens) {
  final text = tokens
      .where((t) => t.kind != TokenKind.space)
      .map((t) => t.text)
      .join();
  return text == _noValue;
}

bool _isTrue(List<Token> tokens) {
  final first = tokens.where((t) => t.kind != TokenKind.space).firstOrNull;
  return first != null && first.isControl && first.text == r'\BooleanTrue';
}

/// `\IfValueTF{arg}{true}{false}` and the T and F forms.
FunctionMacro _test(bool Function(List<Token>) test, String form) =>
    FunctionMacro((e, call) {
      final value = e.readArgument().tokens;
      final yes = form.contains('T')
          ? e.readArgument().tokens
          : const <Token>[];
      final no = form.contains('F') ? e.readArgument().tokens : const <Token>[];
      return test(value) ? yes : no;
    });

/// The document-command and environment definitions.
final Map<String, MacroDefinition> xparseMacros = {
  for (final (prefix, mode) in const [
    ('New', _Define.mustBeNew),
    ('Renew', _Define.mustExist),
    ('Provide', _Define.ifMissing),
    ('Declare', _Define.always),
  ]) ...{
    '\\${prefix}DocumentCommand': FunctionMacro(
      (e, call) => _newDocumentCommand(e, call, mode),
    ),
    '\\${prefix}ExpandableDocumentCommand': FunctionMacro(
      (e, call) => _newDocumentCommand(e, call, mode),
    ),
    '\\${prefix}DocumentEnvironment': FunctionMacro(
      (e, call) => _newDocumentEnvironment(e, call, mode),
    ),
  },
  r'\newenvironment': FunctionMacro(
    (e, call) => _newenvironment(e, call, _Define.mustBeNew),
  ),
  r'\renewenvironment': FunctionMacro(
    (e, call) => _newenvironment(e, call, _Define.mustExist),
  ),
  r'\provideenvironment': FunctionMacro(
    (e, call) => _newenvironment(e, call, _Define.ifMissing),
  ),
  for (final form in const ['TF', 'T', 'F']) ...{
    '\\IfValue$form': _test((t) => !_isNoValue(t), form),
    '\\IfNoValue$form': _test(_isNoValue, form),
    '\\IfBoolean$form': _test(_isTrue, form),
  },
  // Stray booleans (an `s` argument used directly) typeset nothing.
  r'\BooleanTrue': TokenMacro(const []),
  r'\BooleanFalse': TokenMacro(const []),
};
