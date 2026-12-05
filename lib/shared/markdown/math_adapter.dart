import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_math_fork/tex.dart';
import 'package:markstream/markstream.dart';

import '../widgets/export_capture_scope.dart';
import 'chat_math_formula.dart';

/// The parser retains original LaTeX; repairs belong only to its visual adapter.
class KelivoMathRenderer implements MathRenderer {
  const KelivoMathRenderer({this.allowExtended = true});

  final bool allowExtended;

  @override
  Widget build(
    BuildContext context,
    String tex, {
    required TextStyle style,
    required bool displayMode,
    bool closed = true,
  }) => _ParsedMath(
    tex: tex,
    style: style,
    displayMode: displayMode,
    tryExtended: closed && allowExtended,
  );
}

/// A fenced formula keeps its source-code UI if it cannot be typeset.
class KelivoMathBlock extends StatelessWidget {
  const KelivoMathBlock({
    super.key,
    required this.node,
    required this.theme,
    required this.fallback,
  });

  final CodeBlockNode node;
  final MarkstreamTheme theme;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final exporting = ExportCaptureScope.of(context);
    return _ParsedMath(
      tex: node.code,
      style: theme.body,
      displayMode: true,
      tryExtended: node.closed,
      fallback: fallback,
      wrap: (math) => MarkstreamMathBlock(
        node: node,
        theme: theme,
        exporting: exporting,
        child: math,
      ),
    );
  }
}

class _ParsedMath extends StatefulWidget {
  const _ParsedMath({
    required this.tex,
    required this.style,
    required this.displayMode,
    required this.tryExtended,
    this.fallback,
    this.wrap,
  });

  final String tex;
  final TextStyle style;
  final bool displayMode;
  final bool tryExtended;
  final Widget? fallback;
  final Widget Function(Widget math)? wrap;

  @override
  State<_ParsedMath> createState() => _ParsedMathState();
}

class _ParsedMathState extends State<_ParsedMath> {
  // The legacy tree owns widgets and GlobalKeys. Only cache it on this mount.
  late String _normalized;
  SyntaxTree? _ast;

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(_ParsedMath oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tex != widget.tex) _parse();
  }

  void _parse() {
    _normalized = normalizeMathTex(widget.tex);
    try {
      _ast = SyntaxTree(
        greenRoot: TexParser(_normalized, const TexParserSettings()).parse(),
      );
    } catch (_) {
      _ast = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ast = _ast;
    if (ast != null) {
      final math = ChatMathFormula(
        tex: _normalized,
        defaultMath: Math(
          ast: ast,
          mathStyle: widget.displayMode ? MathStyle.display : MathStyle.text,
          textStyle: widget.style,
          onErrorFallback: (_) => Text(widget.tex, style: widget.style),
        ),
      );
      return widget.wrap?.call(math) ?? math;
    }

    final fallback = widget.fallback ?? Text(widget.tex, style: widget.style);
    if (!widget.tryExtended) return fallback;
    // The extended parser understands TeX color arguments and macro parameters
    // itself. Give it the source before the legacy renderer's visual repairs.
    return ChatMathFormula.extended(
      tex: widget.tex,
      style: widget.style,
      displayMode: widget.displayMode,
      fallback: fallback,
      wrap: widget.wrap,
    );
  }
}

String normalizeMathTex(String tex) {
  final escapedSpecials = _escapeInlineMathSpecials(tex);
  final normalizedBraces = _escapeLikelyLiteralMathBraces(escapedSpecials);
  if (!normalizedBraces.contains(r'\|')) return normalizedBraces;
  return normalizedBraces.replaceAllMapped(RegExp(r'\\\|([\s\S]*?)\\\|'), (
    match,
  ) {
    final body = match.group(1) ?? '';
    return r'\lVert '
        '$body'
        r' \rVert';
  });
}

String _escapeInlineMathSpecials(String tex) {
  StringBuffer? escaped;
  var start = 0;
  for (
    var hash = tex.indexOf('#');
    hash >= 0;
    hash = tex.indexOf('#', hash + 1)
  ) {
    if (_isEscaped(tex, hash) || _isTexColorHexArgumentPrefix(tex, hash)) {
      continue;
    }
    (escaped ??= StringBuffer())
      ..write(tex.substring(start, hash))
      ..write(r'\#');
    start = hash + 1;
  }
  if (escaped == null) return tex;
  return (escaped..write(tex.substring(start))).toString();
}

bool _isTexColorHexArgumentPrefix(String tex, int hash) {
  // A color hash must immediately follow its opening brace. Searching from
  // the beginning for each colored cell makes normalization quadratic.
  final open = hash - 1;
  if (open < 0 || tex.codeUnitAt(open) != 0x7B || _isEscaped(tex, open)) {
    return false;
  }
  var close = hash + 1;
  while (close < tex.length &&
      close <= hash + 6 &&
      _isAsciiHexDigit(tex.codeUnitAt(close))) {
    close++;
  }
  final digits = close - hash - 1;
  return (digits == 3 || digits == 6) &&
      close < tex.length &&
      tex.codeUnitAt(close) == 0x7D &&
      _isTexColorArgumentGroup(tex, open);
}

bool _isAsciiHexDigit(int codeUnit) {
  return _isAsciiDigit(codeUnit) ||
      (codeUnit >= 0x41 && codeUnit <= 0x46) ||
      (codeUnit >= 0x61 && codeUnit <= 0x66);
}

int _findMatchingOpenBrace(String tex, int close) {
  var depth = 0;
  for (var i = close; i >= 0; i--) {
    final ch = tex.codeUnitAt(i);
    if ((ch != 0x7D && ch != 0x7B) || _isEscaped(tex, i)) continue;
    if (ch == 0x7D) {
      depth++;
    } else if (ch == 0x7B) {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

String? _controlWordEndingAt(String tex, int index) {
  if (index < 0 ||
      index >= tex.length ||
      !_isAsciiLetter(tex.codeUnitAt(index))) {
    return null;
  }

  var start = index;
  while (start >= 0 && _isAsciiLetter(tex.codeUnitAt(start))) {
    start--;
  }
  if (start < 0 || tex.codeUnitAt(start) != 0x5C) return null;
  return tex.substring(start, index + 1);
}

bool _isTexColorArgumentGroup(String tex, int open) {
  var argOpen = open;
  var argumentIndex = 0;

  while (true) {
    var prev = _previousNonWhitespaceIndex(tex, argOpen - 1);
    if (prev == -1) return false;

    if (tex.codeUnitAt(prev) == 0x5D) {
      final optionalOpen = _findMatchingOpenBracket(tex, prev);
      if (optionalOpen == -1) return false;
      prev = _previousNonWhitespaceIndex(tex, optionalOpen - 1);
      if (prev == -1) return false;
    }

    if (tex.codeUnitAt(prev) == 0x7D && !_isEscaped(tex, prev)) {
      if (argumentIndex == 1) return false;
      final previousArgOpen = _findMatchingOpenBrace(tex, prev);
      if (previousArgOpen == -1) return false;
      argumentIndex++;
      argOpen = previousArgOpen;
      continue;
    }

    final command = _controlWordEndingAt(tex, prev);
    if (command == null) return false;
    return _isTexColorCommandArgument(command, argumentIndex);
  }
}

bool _isTexColorCommandArgument(String command, int argumentIndex) {
  switch (command) {
    case r'\color':
    case r'\textcolor':
    case r'\colorbox':
      return argumentIndex == 0;
    case r'\fcolorbox':
      return argumentIndex == 0 || argumentIndex == 1;
  }
  return false;
}

String _escapeLikelyLiteralMathBraces(String tex) {
  final escapeOpens = <int>{};
  final escapeCloses = <int>{};
  final stack = <int>[];

  for (var i = 0; i < tex.length; i++) {
    final ch = tex.codeUnitAt(i);
    if (ch == 0x5C) {
      i++;
      continue;
    }
    if (ch == 0x7B) {
      stack.add(i);
      continue;
    }
    if (ch != 0x7D || stack.isEmpty) continue;

    final open = stack.removeLast();
    if (stack.isNotEmpty) continue;
    if (_looksLikeLiteralMathBraceGroup(tex, open, i)) {
      escapeOpens.add(open);
      escapeCloses.add(i);
    }
  }

  if (escapeOpens.isEmpty) return tex;
  final buf = StringBuffer();
  for (var i = 0; i < tex.length; i++) {
    if (escapeOpens.contains(i)) {
      buf.write(r'\{');
    } else if (escapeCloses.contains(i)) {
      buf.write(r'\}');
    } else {
      buf.writeCharCode(tex.codeUnitAt(i));
    }
  }
  return buf.toString();
}

bool _looksLikeLiteralMathBraceGroup(String tex, int open, int close) {
  if (_isCommandArgumentBrace(tex, open) || _isScriptArgumentBrace(tex, open)) {
    return false;
  }
  if (!_hasLiteralBraceBoundaryBefore(tex, open)) return false;

  final body = tex.substring(open + 1, close).trim();
  if (body.isEmpty) return true;
  if (body.startsWith(r'\')) return false;
  if (_nextNonWhitespaceCodeUnit(tex, close + 1) == 0x5F &&
      body.contains('_')) {
    return true;
  }
  return body.contains(',') ||
      body.contains(':') ||
      body.contains(';') ||
      body.contains(r'\in') ||
      body.contains(r'\notin') ||
      body.contains(r'\mid') ||
      body.contains('|');
}

bool _isCommandArgumentBrace(String tex, int open) {
  final prev = _previousNonWhitespaceIndex(tex, open - 1);
  if (prev == -1) return false;

  if (tex.codeUnitAt(prev) == 0x5D) {
    final optionalOpen = _findMatchingOpenBracket(tex, prev);
    if (optionalOpen != -1) {
      final beforeOptional = _previousNonWhitespaceIndex(tex, optionalOpen - 1);
      if (beforeOptional != -1 && _endsControlWordAt(tex, beforeOptional)) {
        return true;
      }
    }
  }

  return _endsControlWordAt(tex, prev);
}

bool _isScriptArgumentBrace(String tex, int open) {
  final prev = _previousNonWhitespaceIndex(tex, open - 1);
  if (prev == -1) return false;
  final ch = tex.codeUnitAt(prev);
  return ch == 0x5E || ch == 0x5F;
}

bool _hasLiteralBraceBoundaryBefore(String tex, int open) {
  final prev = _previousNonWhitespaceIndex(tex, open - 1);
  if (prev == -1) return true;
  final ch = tex.codeUnitAt(prev);
  if (ch == 0x5C || ch == 0x5E || ch == 0x5F || ch == 0x7D) return false;
  if (_isAsciiLetterOrDigit(ch)) return false;
  return true;
}

int _previousNonWhitespaceIndex(String input, int index) {
  for (var i = index; i >= 0; i--) {
    if (!_isWhitespaceCodeUnit(input.codeUnitAt(i))) return i;
  }
  return -1;
}

int _nextNonWhitespaceCodeUnit(String input, int index) {
  for (var i = index; i < input.length; i++) {
    final ch = input.codeUnitAt(i);
    if (!_isWhitespaceCodeUnit(ch)) return ch;
  }
  return -1;
}

bool _endsControlWordAt(String tex, int index) {
  if (index < 0 || index >= tex.length) return false;
  var start = index;
  while (start >= 0 && _isAsciiLetter(tex.codeUnitAt(start))) {
    start--;
  }
  return start < index && start >= 0 && tex.codeUnitAt(start) == 0x5C;
}

bool _isAsciiLetter(int codeUnit) {
  return (codeUnit >= 0x41 && codeUnit <= 0x5A) ||
      (codeUnit >= 0x61 && codeUnit <= 0x7A);
}

int _findMatchingOpenBracket(String tex, int close) {
  var depth = 0;
  for (var i = close; i >= 0; i--) {
    final ch = tex.codeUnitAt(i);
    if (ch == 0x5C) {
      i--;
      continue;
    }
    if (ch == 0x5D) {
      depth++;
    } else if (ch == 0x5B) {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

bool _isEscaped(String input, int index) {
  var backslashes = 0;
  for (var i = index - 1; i >= 0 && input.codeUnitAt(i) == 0x5C; i--) {
    backslashes++;
  }
  return backslashes.isOdd;
}

bool _isWhitespaceCodeUnit(int codeUnit) {
  return codeUnit == 0x20 ||
      codeUnit == 0x09 ||
      codeUnit == 0x0A ||
      codeUnit == 0x0D;
}

bool _isAsciiDigit(int codeUnit) {
  return codeUnit >= 0x30 && codeUnit <= 0x39;
}

bool _isAsciiLetterOrDigit(int codeUnit) {
  return _isAsciiDigit(codeUnit) ||
      (codeUnit >= 0x41 && codeUnit <= 0x5A) ||
      (codeUnit >= 0x61 && codeUnit <= 0x7A);
}
