part of 'parser.dart';

/// Collects consecutive text-mode characters into one run.
final class _TextBuffer {
  final StringBuffer _text = StringBuffer();
  SourceSpan? _span;

  void add(String text, SourceSpan span) {
    _text.write(text);
    _span = _span == null ? span : _span!.cover(span);
  }

  bool get isEmpty => _span == null;

  TextNode? take() {
    final span = _span;
    if (span == null) return null;
    final node = TextNode(span, _text.toString());
    _text.clear();
    _span = null;
    return node;
  }
}

/// Combining marks produced by text accents: `\'e` → `e` + U+0301.
const Map<String, String> _textAccentMarks = {
  r"\'": '́',
  r'\`': '̀',
  r'\^': '̂',
  r'\~': '̃',
  r'\=': '̄',
  r'\u': '̆',
  r'\.': '̇',
  r'\"': '̈',
  r'\r': '̊',
  r'\H': '̋',
  r'\v': '̌',
  r'\c': '̧',
  r'\k': '̨',
  r'\d': '̣',
  // The tie, and textcomp's capital forms of the accents (the same
  // marks; the fonts' capital variants are not separate characters).
  r'\t': '͡',
  r'\newtie': '͡',
  r'\capitalacute': '́',
  r'\capitalgrave': '̀',
  r'\capitalcircumflex': '̂',
  r'\capitaltilde': '̃',
  r'\capitalmacron': '̄',
  r'\capitalbreve': '̆',
  r'\capitaldotaccent': '̇',
  r'\capitaldieresis': '̈',
  r'\capitalring': '̊',
  r'\capitalhungarumlaut': '̋',
  r'\capitalcaron': '̌',
  r'\capitalcedilla': '̧',
  r'\capitalogonek': '̨',
  r'\capitaltie': '͡',
  r'\capitalnewtie': '͡',
  r'\b': '̱',
};

/// A text symbol's characters, kept out of the ligatures (`\textquotesingle`
/// stays straight): `'` and `` ` `` become noncharacters until
/// [_unprotect].
String _protect(String s) =>
    s.replaceAll("'", '\uFDD0').replaceAll('`', '\uFDD1');

String _unprotect(String s) =>
    s.replaceAll('\uFDD0', "'").replaceAll('\uFDD1', '`');

/// TeX's text ligatures for roman fonts (OT1/T1): dashes, quotes, and
/// the inverted marks ?` ¿ and !` ¡.
String _applyLigatures(String s) => s
    .replaceAll('?`', '¿')
    .replaceAll('!`', '¡')
    .replaceAll('---', '—')
    .replaceAll('--', '–')
    .replaceAll('``', '“')
    .replaceAll("''", '”')
    .replaceAll('`', '‘')
    .replaceAll("'", '’');

/// Old-style and LaTeX 2e font switches, mapped to font names.
const Map<String, String> _fontSwitches = {
  r'\rm': 'mathrm',
  r'\sf': 'mathsf',
  r'\tt': 'mathtt',
  r'\bf': 'mathbf',
  r'\it': 'mathit',
  r'\cal': 'mathcal',
  // MathJax's script and double-struck switches.
  r'\scr': 'mathscr',
  r'\bbFont': 'mathbb',
  r'\sl': 'textsl',
  r'\sc': 'textsc',
  // plain TeX's math italic (\fam1), as for capital Greek.
  r'\mit': 'mathit',
  // The bold math version (LaTeX's \boldmath, outside math), and back.
  r'\boldmath': 'boldsymbol',
  r'\unboldmath': 'mathnormal',
  r'\rmfamily': 'textrm',
  r'\sffamily': 'textsf',
  r'\ttfamily': 'texttt',
  r'\bfseries': 'textbf',
  r'\mdseries': 'textmd',
  r'\itshape': 'textit',
  r'\slshape': 'textsl',
  r'\upshape': 'textup',
  r'\scshape': 'textsc',
  r'\normalfont': 'textnormal',
  r'\em': 'emph',
};

/// LaTeX 2.09's font switches in text: each sets the whole font (shape,
/// series and family), as \normalfont then one attribute.
const Map<String, String> _oldTextSwitches = {
  r'\rm': 'textrm',
  r'\sf': 'textsf',
  r'\tt': 'texttt',
  r'\bf': 'textbf',
  r'\it': 'textit',
  r'\sl': 'textsl',
  r'\sc': 'textsc',
};

/// Text symbols with a different math meaning (`\th` is an operator in
/// math, þ in text).
const Map<String, String> _textOnlySymbols = {r'\th': 'þ'};

const Map<String, MathStyle> _styleSwitches = {
  r'\displaystyle': MathStyle.display,
  r'\textstyle': MathStyle.text,
  r'\scriptstyle': MathStyle.script,
  r'\scriptscriptstyle': MathStyle.scriptScript,
};

const Map<String, int> _sizeSwitches = {
  r'\tiny': 1,
  r'\sixptsize': 2,
  r'\scriptsize': 3,
  r'\footnotesize': 4,
  r'\small': 5,
  r'\normalsize': 6,
  r'\large': 7,
  r'\Large': 8,
  r'\LARGE': 9,
  r'\huge': 10,
  r'\Huge': 11,
};

extension on LatexParser {
  /// Handles [t] in text mode if it is plain text. Returns whether it was
  /// consumed into [buffer].
  bool _textModeStep(Token t, _TextBuffer buffer) {
    switch (t.kind) {
      case TokenKind.space:
        _pop();
        buffer.add(' ', t.span);
        return true;
      case TokenKind.character:
        switch (t.text) {
          case '{' || '}' || '&' || r'$' || '#':
            return false;
          case '^' || '_':
            _pop();
            _nonstrict(
              'scriptInText',
              '${t.text} is only meaningful in math mode',
              t.span,
            );
            buffer.add(t.text, t.span);
            return true;
        }
        _pop();
        buffer.add(t.text, t.span);
        return true;
      case TokenKind.controlSymbol:
      case TokenKind.controlWord:
        final symbol = textSymbols[t.text];
        if (symbol != null) {
          _pop();
          buffer.add(_protect(symbol), t.span);
          return true;
        }
        final textOnly = _textOnlySymbols[t.text];
        if (textOnly != null) {
          _pop();
          buffer.add(textOnly, t.span);
          return true;
        }
        switch (t.text) {
          case r'\ ' || r'\space' || '\\\u00A0':
            _pop();
            buffer.add(' ', t.span);
            return true;
          case r'\nobreakspace':
            _pop();
            buffer.add(' ', t.span);
            return true;
          case r'\/' || r'\@' || r'\relax' || r'\-':
            _pop();
            return true;
          // An empty line in text: a space (in a \vbox, a new line).
          case r'\par' when _vboxLevel == 0:
            _pop();
            buffer.add(' ', t.span);
            return true;
        }
        return false;
      case TokenKind.verb:
      case TokenKind.eof:
        return false;
    }
  }

  /// Merges adjacent [TextNode]s and applies ligatures.
  List<MathNode> _mergeText(List<MathNode> nodes) {
    if (!nodes.any((n) => n is TextNode)) return nodes;
    final out = <MathNode>[];
    for (final n in nodes) {
      if (n is TextNode && out.isNotEmpty && out.last is TextNode) {
        final prev = out.removeLast() as TextNode;
        out.add(TextNode(prev.span.cover(n.span), prev.text + n.text));
      } else {
        out.add(n);
      }
    }
    return [
      for (final n in out)
        n is TextNode
            ? TextNode(
                n.span,
                _unprotect(_ligatures ? _applyLigatures(n.text) : n.text),
              )
            : n,
    ];
  }

  /// Math inside text: `$…$` or `\(…\)`.
  MathNode _mathIsland(Token open) {
    final close = open.text == r'$' ? r'$' : r'\)';
    return _nested(open, () {
      final saved = _mode;
      _setMode(Mode.math);
      final (row, stop) = _parseRow(_Stops(island: close));
      _setMode(saved);
      if (stop.isEof) {
        _incomplete(close, stop.span);
        return RowNode(
          SourceSpan.between(open.span.start, source.text.length),
          row.nodes,
          incomplete: true,
        );
      }
      final end = _pop();
      return RowNode(
        SourceSpan.between(open.span.start, end.span.end),
        row.nodes,
      );
    });
  }

  bool _isSwitch(String name) =>
      _fontSwitches.containsKey(name) ||
      _styleSwitches.containsKey(name) ||
      _sizeSwitches.containsKey(name) ||
      (name == r'\color' && !options.colorIsTextColor);

  /// Reads a switch's own arguments and returns how to wrap the rest of the
  /// row.
  MathNode Function(RowNode rest) _beginSwitch(Token t) {
    final style = _styleSwitches[t.text];
    if (style != null) {
      return (rest) => StyleNode(t.span.cover(rest.span), style, rest);
    }
    final size = _sizeSwitches[t.text];
    if (size != null) {
      return (rest) => SizeNode(t.span.cover(rest.span), size, rest);
    }
    final font = _fontSwitches[t.text];
    final old = _mode == Mode.text ? _oldTextSwitches[t.text] : null;
    if (old != null) {
      // `\it a \rm b`: \rm resets the shape too (LaTeX 2.09 switches
      // select a whole font).
      return (rest) {
        final span = t.span.cover(rest.span);
        return FontNode(
          span,
          'textnormal',
          old == 'textrm' ? rest : FontNode(span, old, rest),
        );
      };
    }
    if (font == 'boldsymbol' && _mode == Mode.math) {
      // LaTeX: "\boldmath invalid in math mode". Leniency: bold math.
      _nonstrict(
        'boldmathInMath',
        '${t.text} is for text (it changes the math that follows)',
        t.span,
      );
    }
    if (font != null) {
      return (rest) => FontNode(t.span.cover(rest.span), font, rest);
    }
    // \color{…}
    final color = _colorArg(t);
    return (rest) =>
        color == null ? rest : ColorNode(t.span.cover(rest.span), color, rest);
  }

  /// Applies a text accent by composing it into the text: `\'e` → `é`.
  /// Returns null when the argument is not plain text.
  MathNode? _composeTextAccent(Token t, MathNode arg) {
    final mark = _textAccentMarks[t.text];
    if (mark == null) return null;
    String? text;
    if (arg is TextNode) text = arg.text;
    if (arg is RowNode &&
        arg.nodes.length == 1 &&
        arg.nodes.first is TextNode) {
      text = (arg.nodes.first as TextNode).text;
    }
    if (arg is RowNode && arg.nodes.isEmpty) text = '';
    if (text == null) return null;
    if (text.isEmpty) {
      // An accent on nothing: the spacing form.
      return TextNode(t.span.cover(arg.span), accents[t.text]!.accent);
    }
    final first = text.characters.first;
    // Composed (NFC) where a precomposed letter exists: fonts design those,
    // and it matches what typing `á` directly gives.
    final (composed, _) = toNfc('$first$mark');
    return TextNode(
      t.span.cover(arg.span),
      '$composed${text.substring(first.length)}',
    );
  }
}
