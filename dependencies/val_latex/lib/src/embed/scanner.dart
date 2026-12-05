import '../source/span.dart';

/// A piece of mixed text: plain text or a formula.
sealed class Segment {
  const Segment(this.span);

  /// Where the segment is in the scanned string (delimiters included for
  /// math).
  final SourceSpan span;
}

/// Plain text between formulas.
final class TextSegment extends Segment {
  /// Creates a text segment.
  const TextSegment(super.span, this.text);

  /// The text, with `\$` unescaped to `$`.
  final String text;

  @override
  String toString() => 'Text(${_show(text)})';
}

/// A formula found in text.
final class MathSegment extends Segment {
  /// Creates a math segment.
  const MathSegment(
    super.span,
    this.tex, {
    required this.display,
    required this.open,
    required this.close,
    this.complete = true,
  });

  /// The TeX source between the delimiters (for environments, the whole
  /// `\begin…\end`).
  final String tex;

  /// Display math (`$$…$$`, `\[…\]`, environments) rather than inline.
  final bool display;

  /// The opening delimiter as written.
  final String open;

  /// The closing delimiter (empty when [complete] is false).
  final String close;

  /// False when the text ended before the closing delimiter (streaming).
  final bool complete;

  @override
  String toString() =>
      'Math(${display ? 'display' : 'inline'}${complete ? '' : ', open'}: '
      '${_show(tex)})';
}

String _show(String s) => s.replaceAll('\n', r'\n');

/// A pair of math delimiters.
final class MathDelimiter {
  /// Creates a delimiter pair.
  const MathDelimiter(this.open, this.close, {required this.display});

  /// Opening string.
  final String open;

  /// Closing string.
  final String close;

  /// Whether the math is display math.
  final bool display;

  /// `$$…$$`, `\[…\]`, `\(…\)`, `$…$`: the delimiters KaTeX's auto-render
  /// and most Markdown/LLM output use; and `\\[…\\]`, `\\(…\\)`, the same
  /// delimiters with their backslash doubled, as text that went through
  /// JSON escaping twice has them.
  ///
  /// Inside doubled delimiters every backslash run is halved when all of
  /// them have even length (`\\frac` is `\frac`); a single backslash
  /// anywhere means the inside was not escaped twice, and it is kept as
  /// written.
  static const standard = [
    MathDelimiter(r'$$', r'$$', display: true),
    MathDelimiter(r'\[', r'\]', display: true),
    MathDelimiter(r'\(', r'\)', display: false),
    MathDelimiter(r'$', r'$', display: false),
    MathDelimiter(r'\\[', r'\\]', display: true),
    MathDelimiter(r'\\(', r'\\)', display: false),
  ];
}

/// Environments recognised as display math without delimiters.
const Set<String> mathEnvironments = {
  'equation', 'equation*', 'align', 'align*', 'alignat', 'alignat*', //
  'gather', 'gather*', 'multline', 'multline*', 'flalign', 'flalign*',
  'eqnarray', 'eqnarray*', 'xalignat', 'xalignat*', 'xxalignat', 'CD',
  'displaymath', 'math',
  // Math-only environments (amsmath, mathtools) that chat replies often
  // write bare, without `$$` around them.
  'aligned', 'alignedat', 'gathered', 'split', 'multlined', //
  'array', 'darray', 'cases', 'cases*', 'dcases', 'dcases*', 'rcases',
  'rcases*', 'drcases', 'drcases*', 'matrix', 'matrix*', 'pmatrix',
  'pmatrix*', 'bmatrix', 'bmatrix*', 'Bmatrix', 'Bmatrix*', 'vmatrix',
  'vmatrix*', 'Vmatrix', 'Vmatrix*', 'smallmatrix', 'smallmatrix*',
  // Text tables, which chat replies often write bare.
  'tabular', 'tabular*', 'tabularx', 'longtable', 'table', 'table*',
  'subequations',
  // Lists, likewise.
  'itemize', 'enumerate', 'description',
};

/// Finds formulas in text (like KaTeX's auto-render, in pure Dart).
///
/// - Delimiters are tried in the order given; a closing delimiter must
///   come before a blank line for inline math.
/// - `\$` is a literal dollar sign; `\\$` is a backslash and then a `$`
///   that may open math (an even run of backslashes escapes no `$`).
/// - `$` follows Pandoc's rule so prices are not math: the opening `$`
///   must be followed by a non-space, the closing `$` preceded by a
///   non-space and not followed by a digit (`$5 and $10` stays text).
///   [spacedDollars] lifts the space rule.
/// - Inline `$…$` never contains a `$` that could open a formula itself:
///   such a `$` (one followed by a non-space) ends the attempt, and the
///   reader's pairing wins. `It costs $5 while $x$ is unknown` finds `x`,
///   not `5 while $x`.
/// - `$a$$b$` is two formulas; a `$$` that opens nothing (`$$x$`) is
///   text, not a stray `$` before an inline formula.
/// - With [markdown], code is skipped: code spans, fenced code blocks
///   (``` and ~~~; an unclosed fence runs to the end, as in CommonMark),
///   indented code blocks (4 spaces or a tab after a blank line, unless the
///   paragraph before is a list item or indented, where the indent is list
///   content) and HTML comments. Display math opened inside a block quote
///   (`> $$`) drops the `>` markers from its later lines.
/// - With [streaming], a formula still open at the end of the text is
///   returned as an incomplete [MathSegment] instead of as text, and a
///   dangling opening delimiter is withheld rather than shown. An open
///   `$` followed by a digit stays text (a price) until what follows is
///   clearly math: a command, `^`, `_`, `=` or a brace. With [markdown],
///   a code span or HTML comment not yet closed hides the rest of the
///   text as code until it closes.
final class MathScanner {
  /// Creates a scanner.
  const MathScanner({
    this.delimiters = MathDelimiter.standard,
    this.environments = true,
    this.markdown = true,
    this.streaming = false,
    this.spacedDollars = false,
  });

  /// Delimiter pairs, tried in order at each position.
  final List<MathDelimiter> delimiters;

  /// Recognise `\begin{equation}…\end{equation}` and friends without
  /// delimiters.
  final bool environments;

  /// Skip Markdown code (spans, fenced and indented blocks) and HTML
  /// comments; strip block-quote markers inside display math.
  final bool markdown;

  /// Treat text ending inside a formula as an incomplete formula.
  final bool streaming;

  /// Accept spaces just inside `$…$` (`$ x + y $`), as KaTeX's
  /// auto-render does. Off by default: with it, `$ 5 and $` is a formula,
  /// so prose with prices needs `\$`. Prices like `$5 and $10` stay text
  /// either way (a closing `$` is never followed by a digit).
  final bool spacedDollars;

  static const _end = -1; // the text ended first: may still close
  static const _never = -2; // cannot close here

  static final _begin = RegExp(r'\\begin\{([a-zA-Z]+\*?)\}');

  /// Splits [text] into text and math segments.
  List<Segment> scan(String text) {
    final out = <Segment>[];
    final buffer = StringBuffer();
    var textStart = 0;
    var i = 0;

    void flushText(int end) {
      if (buffer.isNotEmpty) {
        out.add(TextSegment(SourceSpan(textStart, end), buffer.toString()));
        buffer.clear();
      }
    }

    void copy(int end) {
      if (buffer.isEmpty) textStart = i;
      buffer.write(text.substring(i, end));
      i = end;
    }

    void add(MathSegment math) {
      flushText(i);
      out.add(markdown ? _unquote(text, math) : math);
      i = math.span.end;
      textStart = i;
    }

    while (i < text.length) {
      final c = text.codeUnitAt(i);

      // Markdown code and comments: copy through untouched.
      if (markdown) {
        final end = _markdownSkip(text, i);
        if (end > i) {
          copy(end);
          continue;
        }
      }

      // A delimiter or `\begin{…}` still being typed: withheld, like a
      // dangling `$`, rather than shown as text for a moment.
      if (streaming && c == 0x5C && _partialOpener(text, i)) {
        add(
          MathSegment(
            SourceSpan(i, text.length),
            '',
            display: true,
            open: text.substring(i),
            close: '',
            complete: false,
          ),
        );
        continue;
      }

      if (c == 0x5C /* \ */ && i + 1 < text.length) {
        var run = 1;
        while (i + run < text.length && text.codeUnitAt(i + run) == 0x5C) {
          run++;
        }
        if (run > 1) {
          // `\\[`, `\\(`: doubled delimiters.
          if (run == 2) {
            final math = _delimited(text, i);
            if (math != null) {
              add(math);
              continue;
            }
          }
          // Backslashes in pairs escape each other: after an even run a
          // `$` is not escaped (`\\$x$` is a backslash, then math). The
          // last backslash of any other run is read as usual: `\\\$` is a
          // dollar sign, `\\(x\)` a backslash and then math.
          final after = i + run < text.length ? text.codeUnitAt(i + run) : -1;
          copy(i + (run.isEven && after == 0x24 ? run : run - 1));
          continue;
        }
        final next = text.codeUnitAt(i + 1);
        if (next == 0x24 /* $ */ ) {
          if (buffer.isEmpty) textStart = i;
          buffer.write(r'$');
          i += 2;
          continue;
        }
        if (environments && text.startsWith(r'\begin{', i)) {
          final env = _environment(text, i);
          if (env != null) {
            add(env);
            continue;
          }
        }
      }

      final math = _delimited(text, i);
      if (math != null) {
        add(math);
        continue;
      }

      // A `$$` that opened nothing is text: its second `$` does not open
      // inline math (`$$x$`).
      if (c == 0x24 && i + 1 < text.length && text.codeUnitAt(i + 1) == 0x24) {
        copy(i + 2);
        continue;
      }

      if (buffer.isEmpty) textStart = i;
      buffer.writeCharCode(c);
      i++;
    }
    flushText(text.length);
    return out;
  }

  MathSegment? _delimited(String text, int i) {
    for (final d in delimiters) {
      if (!text.startsWith(d.open, i)) continue;
      final start = i + d.open.length;
      final dollar = d.open == r'$';
      if (dollar) {
        // Pandoc: no space after the opening $, and $$ is not $.
        if (start >= text.length) {
          return streaming ? _open(text, i, d, start) : null;
        }
        final next = text.codeUnitAt(start);
        if (next == 0x24 || (!spacedDollars && _isSpace(next))) continue;
      }
      final (close, mathy) = _findClose(text, start, d);
      if (close >= 0) {
        // `$$$$`, `$ $`: nothing inside.
        if (d.display && close == start) continue;
        if (spacedDollars &&
            dollar &&
            text.substring(start, close).trim().isEmpty) {
          continue;
        }
        return MathSegment(
          SourceSpan(i, close + d.close.length),
          _inside(d, text.substring(start, close)),
          display: d.display,
          open: d.open,
          close: d.close,
        );
      }
      if (close == _end && streaming) {
        // `$5`, `$3.50 each`: a price, not a formula that has not closed
        // yet, unless what follows is clearly math (`$5 \times 3`).
        if (dollar && _isDigit(text.codeUnitAt(start)) && !mathy) continue;
        return _open(text, i, d, start);
      }
    }
    return null;
  }

  MathSegment _open(String text, int i, MathDelimiter d, int start) =>
      MathSegment(
        SourceSpan(i, text.length),
        _inside(d, text.substring(start > text.length ? text.length : start)),
        display: d.display,
        open: d.open,
        close: '',
        complete: false,
      );

  /// Where [d] closes after [from], or [_end] (the text ended first) or
  /// [_never]; and whether the inside so far is clearly math (a command,
  /// `^`, `_`, `=` or a brace).
  (int, bool) _findClose(String text, int from, MathDelimiter d) {
    final dollar = d.close == r'$';
    var j = from;
    var depth = 0;
    var mathy = false;
    while (j < text.length) {
      final c = text.codeUnitAt(j);
      if (c == 0x5C /* \ */ ) {
        // Escaped character inside math: skip it, unless the escape itself
        // starts the closing delimiter (\] or \)).
        if (depth == 0 && text.startsWith(d.close, j)) return (j, mathy);
        if (j + 1 < text.length && _isLetter(text.codeUnitAt(j + 1))) {
          mathy = true;
        }
        j += 2;
        continue;
      }
      if (c == 0x7B /* { */ ) {
        depth++;
        mathy = true;
      } else if (c == 0x7D /* } */ ) {
        if (depth > 0) depth--;
      } else if (c == 0x5E /* ^ */ || c == 0x5F /* _ */ || c == 0x3D /* = */ ) {
        mathy = true;
      } else if (c == 0x0A && !d.display && _blankLineAt(text, j)) {
        return (_never, mathy);
      }
      if (depth == 0 && text.startsWith(d.close, j)) {
        if (dollar) {
          // Pandoc: no space before the closing $, no digit after it.
          final after = j + 1 < text.length ? text.codeUnitAt(j + 1) : -1;
          final closes =
              j > from &&
              (spacedDollars || !_isSpace(text.codeUnitAt(j - 1))) &&
              !_isDigit(after);
          if (!closes) {
            // A `$` that could open a formula of its own is not inside
            // this one: `$5 while $x$` pairs as the reader does.
            if (after < 0 || spacedDollars || !_isSpace(after)) {
              return (_never, mathy);
            }
            j++;
            continue;
          }
        }
        return (j, mathy);
      }
      j++;
    }
    return (_end, mathy);
  }

  MathSegment? _environment(String text, int i) {
    final m = _begin.matchAsPrefix(text, i);
    if (m == null) return null;
    final name = m[1]!;
    if (!mathEnvironments.contains(name)) return null;
    final begin = m[0]!;
    final end = '\\end{$name}';
    // The matching \end: the same environment may nest.
    var depth = 1;
    var k = m.end;
    var close = -1;
    while (true) {
      final e = text.indexOf(end, k);
      if (e < 0) break;
      for (var b = text.indexOf(begin, k); b >= 0 && b < e;) {
        depth++;
        b = text.indexOf(begin, b + begin.length);
      }
      if (--depth == 0) {
        close = e;
        break;
      }
      k = e + end.length;
    }
    if (close < 0) {
      if (!streaming) return null;
      return MathSegment(
        SourceSpan(i, text.length),
        _unwrap(name, text.substring(i)),
        display: true,
        open: begin,
        close: '',
        complete: false,
      );
    }
    final full = text.substring(i, close + end.length);
    return MathSegment(
      SourceSpan(i, close + end.length),
      _unwrap(name, full),
      display: true,
      open: begin,
      close: end,
    );
  }

  /// Whether the text from [i] (a backslash) to the end could still grow
  /// into an opening delimiter or a recognised `\begin{…}`.
  bool _partialOpener(String text, int i) {
    final rest = text.length - i;
    if (rest > 40) return false;
    final s = text.substring(i);
    for (final d in delimiters) {
      if (d.open.length > s.length && d.open.startsWith(s)) return true;
    }
    if (!environments) return false;
    if (s.length < r'\begin{'.length) return r'\begin{'.startsWith(s);
    if (!s.startsWith(r'\begin{')) return false;
    final name = s.substring(r'\begin{'.length);
    return mathEnvironments.any((e) => e.startsWith(name));
  }

  /// `displaymath` and `math` are wrappers, not layouts: keep their inside.
  static String _unwrap(String name, String full) {
    if (name != 'displaymath' && name != 'math') return full;
    final start = '\\begin{$name}'.length;
    final endTag = '\\end{$name}';
    final end = full.endsWith(endTag)
        ? full.length - endTag.length
        : full.length;
    return full.substring(start, end);
  }

  /// The TeX inside [d]: as written, or, inside doubled delimiters
  /// (`\\[…\\]`), with every backslash run halved when all are even.
  static String _inside(MathDelimiter d, String tex) {
    if (!d.open.startsWith(r'\\') || !tex.contains(r'\')) return tex;
    final b = StringBuffer();
    var k = 0;
    while (k < tex.length) {
      if (tex.codeUnitAt(k) != 0x5C) {
        b.writeCharCode(tex.codeUnitAt(k));
        k++;
        continue;
      }
      var run = 0;
      while (k + run < tex.length && tex.codeUnitAt(k + run) == 0x5C) {
        run++;
      }
      if (run.isOdd) return tex;
      b.write(r'\' * (run ~/ 2));
      k += run;
    }
    return b.toString();
  }

  /// [math] without the block-quote markers of its later lines, when its
  /// first line is quoted (`> $$` … `> $$`). Lines without a marker are
  /// lazy continuations and stay as they are.
  static MathSegment _unquote(String text, MathSegment math) {
    if (!math.tex.contains('\n')) return math;
    final start = math.span.start;
    final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    var depth = 0;
    for (var k = lineStart; k < start; k++) {
      final c = text.codeUnitAt(k);
      if (c == 0x3E /* > */ ) {
        depth++;
      } else if (c != 0x20 && c != 0x09) {
        break;
      }
    }
    if (depth == 0) return math;
    final marker = RegExp('\n[ \t]{0,3}(?:>[ \t]?){1,$depth}');
    return MathSegment(
      math.span,
      math.tex.replaceAll(marker, '\n'),
      display: math.display,
      open: math.open,
      close: math.close,
      complete: math.complete,
    );
  }

  /// Where Markdown code or a comment starting at [i] ends, or -1.
  int _markdownSkip(String text, int i) {
    final c = text.codeUnitAt(i);
    final lineStart = i == 0 || text.codeUnitAt(i - 1) == 0x0A;
    if (lineStart &&
        (c == 0x20 || c == 0x09 || c == 0x60 /* ` */ || c == 0x7E /* ~ */ )) {
      final end = _codeBlockEnd(text, i);
      if (end >= 0) return end;
    }
    if (c == 0x60) return _codeSpanEnd(text, i);
    if (c == 0x3C /* < */ && text.startsWith('<!--', i)) {
      final close = text.indexOf('-->', i + 4);
      if (close >= 0) return close + 3;
      // Unclosed: an HTML block runs to the end; inline, it is text.
      if (lineStart || streaming) return text.length;
    }
    return -1;
  }

  /// End of a fenced or indented code block starting on the line at [ls],
  /// or -1.
  static int _codeBlockEnd(String text, int ls) {
    var j = ls;
    var indent = 0;
    while (j < text.length) {
      final c = text.codeUnitAt(j);
      if (c == 0x20) {
        indent++;
      } else if (c == 0x09) {
        indent += 4;
      } else {
        break;
      }
      j++;
    }
    if (j >= text.length || text.codeUnitAt(j) == 0x0A) return -1;
    if (indent >= 4 && _indentedCodeStarts(text, ls)) {
      return _indentedCodeEnd(text, ls);
    }
    final f = text.codeUnitAt(j);
    if (f != 0x60 && f != 0x7E) return -1;
    var n = 0;
    while (j + n < text.length && text.codeUnitAt(j + n) == f) {
      n++;
    }
    if (n < 3) return -1;
    final eol = _lineEnd(text, j + n);
    // A backtick fence's info string has no backticks (```a``` is a span).
    if (f == 0x60 && text.substring(j + n, eol).contains('`')) return -1;
    var k = eol;
    while (k < text.length) {
      var m = k + 1;
      while (m < text.length &&
          (text.codeUnitAt(m) == 0x20 || text.codeUnitAt(m) == 0x09)) {
        m++;
      }
      var r = 0;
      while (m + r < text.length && text.codeUnitAt(m + r) == f) {
        r++;
      }
      final end = _lineEnd(text, m + r);
      if (r >= n && text.substring(m + r, end).trim().isEmpty) return end;
      k = end;
    }
    // Unclosed: the block runs to the end (CommonMark), and while
    // streaming it is still arriving.
    return text.length;
  }

  /// Whether an indented line at [ls] starts an indented code block: it
  /// follows a blank line (or starts the text), and the paragraph before
  /// is neither indented nor a list item (there the indent is content).
  static bool _indentedCodeStarts(String text, int ls) {
    if (ls == 0) return true;
    var k = ls - 2; // the end of the line before
    while (k >= 0 && text.codeUnitAt(k) != 0x0A) {
      if (!_isSpace(text.codeUnitAt(k))) return false;
      k--;
    }
    while (k >= 0 && _isSpace(text.codeUnitAt(k))) {
      k--;
    }
    if (k < 0) return true;
    final p = k == 0 ? 0 : text.lastIndexOf('\n', k) + 1;
    final c = text.codeUnitAt(p);
    if (c == 0x20 || c == 0x09) return false;
    return !_isListItem(text, p);
  }

  static int _indentedCodeEnd(String text, int ls) {
    var k = ls;
    var end = ls;
    while (k < text.length) {
      final le = _lineEnd(text, k);
      var indent = 0;
      var m = k;
      while (m < le) {
        final c = text.codeUnitAt(m);
        if (c == 0x20) {
          indent++;
        } else if (c == 0x09) {
          indent += 4;
        } else {
          break;
        }
        m++;
      }
      if (m < le) {
        if (indent < 4) break;
        end = le;
      }
      k = le + 1;
    }
    return end;
  }

  static bool _isListItem(String text, int p) {
    if (p >= text.length) return false;
    final c = text.codeUnitAt(p);
    var q = p;
    if (c == 0x2D || c == 0x2A || c == 0x2B) {
      q = p + 1;
    } else {
      while (q < text.length && _isDigit(text.codeUnitAt(q)) && q - p < 9) {
        q++;
      }
      if (q == p || q >= text.length) return false;
      final m = text.codeUnitAt(q);
      if (m != 0x2E && m != 0x29) return false;
      q++;
    }
    return q >= text.length || _isSpace(text.codeUnitAt(q));
  }

  /// End of a code span starting at [i]: after the closing run of as many
  /// backticks, in the same paragraph. Unclosed, the backticks are text,
  /// unless streaming, where the span may still close: the rest is code.
  int _codeSpanEnd(String text, int i) {
    var n = 0;
    while (i + n < text.length && text.codeUnitAt(i + n) == 0x60) {
      n++;
    }
    var k = i + n;
    while (k < text.length) {
      final c = text.codeUnitAt(k);
      if (c == 0x60) {
        var r = 0;
        while (k + r < text.length && text.codeUnitAt(k + r) == 0x60) {
          r++;
        }
        if (r == n) return k + r;
        k += r;
        continue;
      }
      if (c == 0x0A && _blankLineAt(text, k)) return i + n;
      k++;
    }
    return streaming ? text.length : i + n;
  }

  static int _lineEnd(String text, int from) {
    final e = text.indexOf('\n', from);
    return e < 0 ? text.length : e;
  }

  /// Whether the newline at [k] is followed by a blank line.
  static bool _blankLineAt(String text, int k) {
    var m = k + 1;
    while (m < text.length) {
      final c = text.codeUnitAt(m);
      if (c == 0x0A) return true;
      if (c != 0x20 && c != 0x09 && c != 0x0D) return false;
      m++;
    }
    return false;
  }

  static bool _isSpace(int c) =>
      c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;

  static bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

  static bool _isLetter(int c) =>
      (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
}
