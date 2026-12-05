part of 'extensions.dart';

// Commands that define things or keep settings, used from
// packages.dart: mathtools' \newgathered and \newcases, extpfeil's
// \newextarrow, the interval package, mleftright's \mleftright.

// ---------------------------------------------------------------------------
// Environments defined in a formula (\newgathered, \newcases)

/// What `\begin{name}…\end{name}` of an environment defined by
/// \newgathered or \newcases becomes, from the rows of its body and the
/// row separators (`\\` with its `*` and `[skip]`) between them.
typedef _UserEnvironment =
    List<Object> Function(
      MacroExpander e,
      Token call,
      List<List<Token>> rows,
      List<List<Token>> separators,
    );

/// The environments each meaning of `\begin` knows.
final Expando<Map<String, _UserEnvironment>> _userEnvironments = Expando();

/// Defines environment [name]: `\begin` becomes a macro that knows it
/// (and those defined before), in the current group.
void _defineEnvironment(
  MacroExpander e,
  String name,
  _UserEnvironment environment,
) {
  final previous = e.macros[r'\begin'];
  final known = <String, _UserEnvironment>{
    ...?(previous == null ? null : _userEnvironments[previous]),
    name: environment,
  };
  final begin = FunctionMacro((e, call) => _userBegin(e, call, known));
  _userEnvironments[begin] = known;
  e.macros.set(r'\begin', begin);
}

/// Reads `{name}` after a `\begin` or `\end` already read; the tokens
/// read and the name.
(List<Token>, String) _environmentName(MacroExpander e) {
  final read = <Token>[];
  final name = StringBuffer();
  if (!_nextIs(e, '{')) return (read, '');
  read.add(e.popRaw());
  while (true) {
    final t = e.popRaw();
    if (t.isEof) break;
    read.add(t);
    if (t.kind == TokenKind.character && t.text == '}') break;
    name.write(t.text);
  }
  return (read, name.toString().trim());
}

/// `\begin{name}` of a [known] environment: its body up to the matching
/// `\end{name}`, split into rows. Other environments go to the parser.
List<Token> _userBegin(
  MacroExpander e,
  Token call,
  Map<String, _UserEnvironment> known,
) {
  final (read, name) = _environmentName(e);
  final environment = known[name];
  if (environment == null || read.isEmpty || read.last.text != '}') {
    return [call.asNoexpand(), ...read];
  }
  final body = <Token>[];
  var nested = 0;
  var end = read.last.span.end;
  var closed = false;
  while (true) {
    final t = e.popRaw();
    if (t.isEof) {
      end = t.span.end;
      break;
    }
    if (t.isControl && (t.text == r'\begin' || t.text == r'\end')) {
      final (group, inner) = _environmentName(e);
      if (inner == name) {
        if (t.text == r'\begin') {
          nested++;
        } else if (nested == 0) {
          end = group.isEmpty ? t.span.end : group.last.span.end;
          closed = true;
          break;
        } else {
          nested--;
        }
      }
      body
        ..add(t)
        ..addAll(group);
      continue;
    }
    body.add(t);
  }

  // Rows: split at \\ outside braces and inner environments.
  final rows = <List<Token>>[[]];
  final separators = <List<Token>>[];
  var braces = 0, environments = 0;
  for (var i = 0; i < body.length; i++) {
    final t = body[i];
    if (t.kind == TokenKind.character && t.text == '{') braces++;
    if (t.kind == TokenKind.character && t.text == '}') braces--;
    if (t.isControl && t.text == r'\begin') environments++;
    if (t.isControl && t.text == r'\end') environments--;
    if (braces == 0 &&
        environments == 0 &&
        t.isControl &&
        (t.text == r'\\' || t.text == r'\cr')) {
      final separator = [t];
      if (i + 1 < body.length && body[i + 1].text == '*') {
        separator.add(body[++i]);
      }
      if (i + 1 < body.length && body[i + 1].text == '[') {
        while (i + 1 < body.length) {
          separator.add(body[++i]);
          if (body[i].text == ']') break;
        }
      }
      separators.add(separator);
      rows.add([]);
      continue;
    }
    rows.last.add(t);
  }
  // A last \\ before \end ends the rows, as in an alignment.
  if (rows.length > 1 && _blank(rows.last)) {
    rows.removeLast();
    separators.removeLast();
  }
  final out = environment(e, call, rows, separators);
  if (!closed) {
    // Still being typed: leave the environment open.
    final i = out.lastIndexWhere(
      (p) => p is List<Token> && p.isNotEmpty && p.first.text == r'\end',
    );
    return _out(call, end, i < 0 ? out : out.sublist(0, i));
  }
  return _out(call, end, out);
}

/// [tokens] without `\hfil`, `\hfill` and `\hss`, and whether there was
/// one.
(List<Token>, bool) _withoutFil(List<Token> tokens) {
  final kept = <Token>[];
  var fil = false;
  for (final t in tokens) {
    if (t.isControl && const {r'\hfil', r'\hfill', r'\hss'}.contains(t.text)) {
      fil = true;
    } else {
      kept.add(t);
    }
  }
  return (kept, fil);
}

bool _blank(List<Token> tokens) =>
    tokens.every((t) => t.kind == TokenKind.space);

/// `\begin{name}` or `\end{name}` that the environments defined here do
/// not catch again (\renewgathered{gathered} uses gathered).
List<Token> _envToken(String command, Token call, String name) => [
  Token(TokenKind.controlWord, command, call.span, noexpand: true),
  for (final t in _lexed('{$name}'))
    if (!t.isEof) t.withSpan(call.span),
];

/// mathtools' `\newgathered{name}{pre_line}{post_line}{after}` (and
/// \renewgathered): a gathered whose lines get pre_line before and
/// post_line after them (text; `\hfil` in them aligns the lines), and
/// after at its end.
List<Token> _defineGathered(MacroExpander e, Token call) {
  final name = _text(e.readArgument().tokens).trim();
  final (pre, preFil) = _withoutFil(e.readArgument().tokens);
  final (post, postFil) = _withoutFil(e.readArgument().tokens);
  final after = e.readArgument().tokens;
  if (name.isEmpty) return const [];
  final inner = preFil && postFil
      ? 'gathered'
      : preFil
      ? 'rgathered'
      : 'lgathered';
  _defineEnvironment(e, name, (e, call, rows, separators) {
    final position = e.readOptionalArgument();
    return [
      _envToken(r'\begin', call, inner),
      if (position != null && inner != 'gathered') ...['[', position, ']'],
      for (final (i, row) in rows.indexed) ...[
        if (i > 0) separators[i - 1],
        if (!_blank(pre)) ...[r'\text{', pre, '}'],
        row,
        if (!_blank(post)) ...[r'\text{', post, '}'],
      ],
      _envToken(r'\end', call, inner),
      after,
    ];
  });
  return const [];
}

final _fil = RegExp(r'\\h(?:fil+|ss)(?![A-Za-z])');

/// A column template of \newcases (`$\displaystyle##$\hfil`), in text
/// mode with `##` the cell: the cell as the template wraps it, and the
/// column's alignment (from where its `\hfil`s are).
(List<Object> Function(List<Token> cell), String) _casesColumn(String text) {
  final template = text.replaceAll(r'\m@th', '');
  final hash = template.contains('##') ? '##' : '#';
  final at = template.indexOf(hash);
  final before = at < 0 ? template : template.substring(0, at);
  final after = at < 0 ? '' : template.substring(at + hash.length);
  final align = _fil.hasMatch(before) && _fil.hasMatch(after)
      ? 'c'
      : _fil.hasMatch(before)
      ? 'r'
      : 'l';
  var b = before.replaceAll(_fil, '').trim();
  var a = after.replaceAll(_fil, '').trim();
  if (at < 0) return ((cell) => [cell], align);
  if (b.startsWith(r'$') && a.endsWith(r'$')) {
    b = b.substring(1);
    a = a.substring(0, a.length - 1);
    return ((cell) => ['{$b ', _trimmed(cell), ' $a}'], align);
  }
  return ((cell) => ['\\text{$b', _trimmed(cell), '$a}'], align);
}

/// [tokens] without spaces at either end.
List<Token> _trimmed(List<Token> tokens) {
  var start = 0, end = tokens.length;
  while (start < end && tokens[start].kind == TokenKind.space) {
    start++;
  }
  while (end > start && tokens[end - 1].kind == TokenKind.space) {
    end--;
  }
  return tokens.sublist(start, end);
}

/// mathtools' `\newcases{name}{sep}{left column}{right column}{left
/// delimiter}{right delimiter}` (and \renewcases).
List<Token> _defineCases(MacroExpander e, Token call) {
  final name = _text(e.readArgument().tokens).trim();
  final sep = _text(e.readArgument().tokens);
  final (left, leftAlign) = _casesColumn(_text(e.readArgument().tokens));
  final (right, rightAlign) = _casesColumn(_text(e.readArgument().tokens));
  final open = _text(e.readArgument().tokens).trim();
  final close = _text(e.readArgument().tokens).trim();
  if (name.isEmpty) return const [];
  _defineEnvironment(e, name, (e, call, rows, separators) {
    final out = <Object>[
      '\\left${open.isEmpty ? '.' : open}',
      _envToken(r'\begin', call, 'array'),
      '{@{}$leftAlign@{\\text{$sep}}$rightAlign@{}}',
    ];
    for (final (i, row) in rows.indexed) {
      if (i > 0) out.add(separators[i - 1]);
      var depth = 0;
      var split = -1;
      for (var k = 0; k < row.length; k++) {
        final t = row[k];
        if (t.kind == TokenKind.character && t.text == '{') depth++;
        if (t.kind == TokenKind.character && t.text == '}') depth--;
        if (depth == 0 && t.kind == TokenKind.character && t.text == '&') {
          split = k;
          break;
        }
      }
      out.addAll(left(split < 0 ? row : row.sublist(0, split)));
      if (split >= 0) out.addAll(['&', ...right(row.sublist(split + 1))]);
    }
    out.addAll([
      _envToken(r'\end', call, 'array'),
      '\\right${close.isEmpty ? '.' : close}',
    ]);
    return out;
  });
  return const [];
}

// ---------------------------------------------------------------------------
// extpfeil

/// extpfeil's `\newextarrow{\cs}{spacing}{pieces}` and MathJax's
/// `\Newextarrow{\cs}{lspace,rspace}{code point}`: an arrow like
/// `\xrightarrow`, with `[below]{above}`. When the arrow drawn is one of
/// the extensible arrows, `\cs` is that arrow (with its own spacing);
/// otherwise the pieces, not stretched, with the labels over and under.
List<Token> _newExtArrow(MacroExpander e, Token call) {
  final name = e.readMacroName();
  e.readArgument();
  final pieces = e.readArgument().tokens;
  if (name == null) return const [];
  String? char;
  if (call.text == r'\Newextarrow') {
    final text = _text(pieces).trim();
    final code = text.startsWith('0x') || text.startsWith('0X')
        ? int.tryParse(text.substring(2), radix: 16)
        : int.tryParse(text);
    if (code == null || code < 0x20 || code > 0x10FFFF) return const [];
    char = String.fromCharCode(code);
  } else {
    final names = [
      for (final t in pieces)
        if (t.isControl) t.text,
    ];
    final heads = {
      for (final n in names)
        if (mathSymbols[n]?.text case final c?)
          if (extensibleArrowChars.containsValue(c)) c,
    };
    if (heads.length == 1 &&
        heads.first == '→' &&
        names.contains(r'\mapstochar')) {
      char = '↦';
    } else if (heads.length == 1) {
      char = heads.first;
    } else if (heads.isEmpty &&
        names.isNotEmpty &&
        names.every((n) => n == r'\Relbar')) {
      char = '=';
    }
  }
  final arrow = char == null
      ? null
      : extensibleArrowChars.entries
            .where((x) => x.value == char)
            .map((x) => x.key)
            .firstOrNull;
  if (arrow != null) {
    e.macros.set(
      name.text,
      LetMacro(Token(TokenKind.controlWord, arrow, call.span)),
    );
    return const [];
  }
  final body = char ?? _text(pieces);
  e.macros.set(
    name.text,
    TokenMacro.parse(
      '\\mathrel{\\overset{#2}{\\underset{#1}{$body}}}',
      numArgs: 2,
      optionalDefault: const [],
    ),
  );
  return const [];
}

// ---------------------------------------------------------------------------
// interval

/// The key list \intervalconfig has set, kept under a name no input can
/// reach so that groups scope it as they scope pgfkeys.
const _intervalConfigName = r'\interval config';

List<Token> _intervalConfig(MacroExpander e, Token call) {
  final keys = e.readArgument();
  final previous = e.macros[_intervalConfigName];
  final before = previous is TokenMacro ? _text(previous.body) : '';
  e.macros.set(
    _intervalConfigName,
    TokenMacro(List.unmodifiable(_lexed('$before,${_text(keys.tokens)}'))),
  );
  return const [];
}

/// `\interval[options]{a}{b}`; \ointerval, \linterval and \rinterval
/// put [preset] before the options.
FunctionMacro _interval(String preset) => FunctionMacro((e, call) {
  final options = e.readOptionalArgument();
  if (options?.incomplete ?? false) return _out(call, options!.end, ['{']);
  final a = e.readArgument();
  final b = a.incomplete
      ? MacroArgument(const [], a.end, incomplete: true)
      : e.readArgument();
  final config = e.macros[_intervalConfigName];
  var leftOpenFence = ']', leftClosedFence = '[';
  var rightOpenFence = '[', rightClosedFence = ']';
  var leftOpen = false, rightOpen = false;
  var separator = ',';
  String? scaled;
  var colorize = '';
  final keys = [
    if (config is TokenMacro) _text(config.body),
    preset,
    if (options != null) _text(options.tokens),
  ].join(',');
  for (final (key, value) in _keyvals(keys)) {
    final v = value ?? '';
    switch (key) {
      case 'left open fence':
        leftOpenFence = v;
      case 'left closed fence':
        leftClosedFence = v;
      case 'right open fence':
        rightOpenFence = v;
      case 'right closed fence':
        rightClosedFence = v;
      case 'separator symbol':
        separator = v;
      case 'open left':
        leftOpen = true;
      case 'open right':
        rightOpen = true;
      case 'open':
        leftOpen = rightOpen = true;
      case 'scaled':
        scaled = value ?? 'auto';
      case 'soft open fences':
        leftOpenFence = '(';
        rightOpenFence = ')';
      case 'colorize':
        colorize = v;
    }
  }
  final l = leftOpen ? leftOpenFence : leftClosedFence;
  final r = rightOpen ? rightOpenFence : rightClosedFence;
  final auto = scaled == 'auto';
  return _out(call, b.end, [
    // colorize applies to the interval alone.
    if (colorize.isNotEmpty) '{$colorize ',
    if (auto)
      '\\mathopen{}\\mathclose{\\left$l '
    else
      '\\mathopen{${scaled ?? ''}$l}',
    a,
    separator,
    b,
    if (auto) '\\right$r}' else '\\mathclose{${scaled ?? ''}$r}',
    if (colorize.isNotEmpty) '}',
  ]);
});

// ---------------------------------------------------------------------------
// mleftright

/// `\mleftright`: from here to the end of the group, `\left D … \right D`
/// is `\mathopen{}\mathclose{\left D … \right D}` (as \mleft…\mright).
List<Token> _mleftright(MacroExpander e, Token call) {
  e.macros.set(r'\left', const FunctionMacro(_mleftAsLeft));
  return const [];
}

/// `\mleftrightrestoredefault`: \left and \right as TeX has them.
List<Token> _mleftrightRestore(MacroExpander e, Token call) {
  e.macros.set(r'\left', null);
  return const [];
}

List<Token> _mleftAsLeft(MacroExpander e, Token call) {
  final left = call.asNoexpand();
  final body = <Token>[];
  var depth = 0, braces = 0;
  while (true) {
    final t = e.popRaw();
    if (t.isEof) return [left, ...body];
    if (t.kind == TokenKind.character) {
      if (t.text == '{') braces++;
      if (t.text == '}') braces--;
    }
    if (braces == 0 && t.isControl && t.text == r'\left') depth++;
    if (braces == 0 && t.isControl && t.text == r'\right') {
      if (depth == 0) {
        final delimiter = e.popRaw();
        if (delimiter.isEof) return [left, ...body, t];
        return _out(call, delimiter.span.end, [
          r'\mathopen{}\mathclose{',
          [left],
          body,
          [t.asNoexpand(), delimiter],
          '}',
        ]);
      }
      depth--;
    }
    body.add(t);
  }
}
