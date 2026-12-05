import 'package:characters/characters.dart';

import '../source/span.dart';
import 'token.dart';

/// Splits TeX source into [Token]s.
///
/// Characters are grapheme clusters (UAX #29), so a base letter and its
/// combining marks — Latin accents, Arabic harakat, Indic vowel signs — stay
/// one token. Comments (`%` to end of line) are skipped. Whitespace runs
/// collapse into one [TokenKind.space] token; spaces after a control word
/// are dropped, as in TeX.
final class Lexer {
  /// Creates a lexer over [input]. [spanOffset] is added to every span, for
  /// lexing macro bodies that do not come from the user's source.
  ///
  /// With [paragraphs], whitespace holding an empty line is a `\par`
  /// control word, as in TeX. With [undoubleBackslashes], every `\\` is
  /// read as one `\` (source whose backslashes were all doubled, as in a
  /// JSON string written twice).
  Lexer(
    this.input, {
    this.spanOffset = 0,
    this.paragraphs = false,
    this.undoubleBackslashes = false,
  });

  /// The source being lexed.
  final String input;

  /// Added to every span.
  final int spanOffset;

  /// Whether an empty line is a `\par` token.
  final bool paragraphs;

  /// Whether doubled backslashes are read as single ones.
  final bool undoubleBackslashes;

  int _pos = 0;

  /// Current offset in [input].
  int get position => _pos;

  /// Whether all input has been consumed.
  bool get atEnd => _pos >= input.length;

  /// Lexes the whole input (without the final EOF token).
  List<Token> tokenize() {
    final tokens = <Token>[];
    while (true) {
      final t = next();
      if (t.isEof) return tokens;
      tokens.add(t);
    }
  }

  /// Returns the next token.
  Token next() {
    _skipComments();
    if (_pos >= input.length) return Token.eof(input.length + spanOffset);
    final start = _pos;
    final c = input.codeUnitAt(_pos);

    if (_isSpace(c)) {
      // An empty line: two line ends with only spaces between.
      var lineEnds = 0;
      while (_pos < input.length) {
        final d = input.codeUnitAt(_pos);
        if (_isSpace(d)) {
          if (d == 0x0A) lineEnds++;
          _pos++;
        } else if (d == 0x25 /* % */ ) {
          // A comment line is not empty.
          lineEnds = 0;
          _skipComments();
        } else {
          break;
        }
      }
      if (paragraphs && lineEnds >= 2) {
        return _token(TokenKind.controlWord, r'\par', start);
      }
      return _token(TokenKind.space, ' ', start);
    }

    if (c == 0x5C /* \ */ ) {
      _pos++;
      // `\\x` read as `\x`: the first backslash only doubles the second.
      if (undoubleBackslashes &&
          _pos < input.length &&
          input.codeUnitAt(_pos) == 0x5C) {
        _pos++;
      }
      final escape = _pos - 1;
      if (_pos >= input.length) {
        return _token(TokenKind.controlWord, r'\', start);
      }
      final d = input.codeUnitAt(_pos);
      if (_isLetter(d)) {
        while (_pos < input.length && _isLetter(input.codeUnitAt(_pos))) {
          _pos++;
        }
        final name = input.substring(escape, _pos);
        if (name == r'\verb') return _verb(start);
        final end = _pos;
        _skipSpacesAfterControlWord();
        return Token(
          TokenKind.controlWord,
          name,
          SourceSpan(start + spanOffset, end + spanOffset),
        );
      }
      // A doubled `\\` after the escape is one backslash: `\\\\` is `\\`.
      if (undoubleBackslashes &&
          d == 0x5C &&
          _pos + 1 < input.length &&
          input.codeUnitAt(_pos + 1) == 0x5C) {
        _pos += 2;
        return _token(TokenKind.controlSymbol, r'\\', start);
      }
      if (_isSpace(d)) {
        // A control space: `\` before a space, tab or line end, as TeX
        // reads it (plain TeX defines `\^^M` and `\^^I` as `\ `). The
        // blanks after it are skipped, over at most one line end.
        _skipBlanks();
        if (_pos < input.length && input.codeUnitAt(_pos) == 0x0A) _pos++;
        _skipBlanks();
        return _token(TokenKind.controlSymbol, r'\ ', start);
      }
      final symbolEnd = _graphemeEnd(_pos);
      _pos = symbolEnd;
      return _token(
        TokenKind.controlSymbol,
        input.substring(escape, _pos),
        start,
      );
    }

    _pos = _graphemeEnd(_pos);
    return _token(TokenKind.character, input.substring(start, _pos), start);
  }

  Token _token(TokenKind kind, String text, int start) =>
      Token(kind, text, SourceSpan(start + spanOffset, _pos + spanOffset));

  /// `\verb` has been read; `_pos` is right after it.
  Token _verb(int start) {
    if (_pos < input.length && input.codeUnitAt(_pos) == 0x2A /* * */ ) {
      _pos++;
    }
    if (_pos >= input.length) {
      return Token(
        TokenKind.verb,
        input.substring(start),
        SourceSpan(start + spanOffset, _pos + spanOffset),
        incomplete: true,
      );
    }
    final delimEnd = _graphemeEnd(_pos);
    final delim = input.substring(_pos, delimEnd);
    final close = input.indexOf(delim, delimEnd);
    if (close < 0) {
      _pos = input.length;
      return Token(
        TokenKind.verb,
        input.substring(start),
        SourceSpan(start + spanOffset, _pos + spanOffset),
        incomplete: true,
      );
    }
    _pos = close + delim.length;
    return _token(TokenKind.verb, input.substring(start, _pos), start);
  }

  void _skipComments() {
    while (_pos < input.length && input.codeUnitAt(_pos) == 0x25) {
      final nl = input.indexOf('\n', _pos);
      if (nl < 0) {
        _pos = input.length;
        return;
      }
      // TeX drops the comment, its newline and the next line's indentation.
      _pos = nl + 1;
      while (_pos < input.length) {
        final d = input.codeUnitAt(_pos);
        if (d == 0x20 || d == 0x09) {
          _pos++;
        } else {
          break;
        }
      }
    }
  }

  void _skipSpacesAfterControlWord() {
    while (_pos < input.length) {
      final d = input.codeUnitAt(_pos);
      if (_isSpace(d)) {
        _pos++;
      } else if (d == 0x25) {
        _skipComments();
      } else {
        return;
      }
    }
  }

  int _graphemeEnd(int from) {
    final c = input.codeUnitAt(from);
    // A combining mark after `{`, `}`, `^`… does not join them: the braces
    // must stay braces (`\text{⃝}`).
    if (_isSpecial(c)) return from + 1;
    // Fast path: ASCII not followed by anything that could extend it.
    if (c < 0x80) {
      if (from + 1 >= input.length) return from + 1;
      final n = input.codeUnitAt(from + 1);
      if (n < 0x300) return from + 1;
    }
    // Look at a bounded window: no real grapheme cluster is this long, and
    // it keeps lexing linear.
    final windowEnd = from + 64 < input.length ? from + 64 : input.length;
    final window = input.substring(from, windowEnd);
    final first = window.characters.first;
    var end = from + (first.isEmpty ? 1 : first.length);
    for (var i = from + 1; i < end; i++) {
      if (_isSpecial(input.codeUnitAt(i))) {
        end = i;
        break;
      }
    }
    return end;
  }

  /// Skips spaces, tabs and carriage returns (not line feeds).
  void _skipBlanks() {
    while (_pos < input.length) {
      final c = input.codeUnitAt(_pos);
      if (c != 0x20 && c != 0x09 && c != 0x0D) break;
      _pos++;
    }
  }

  static bool _isSpace(int c) =>
      c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;

  static bool _isLetter(int c) =>
      (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x40;

  static bool _isSpecial(int c) =>
      c == 0x5C ||
      c == 0x7B ||
      c == 0x7D ||
      c == 0x24 ||
      c == 0x26 ||
      c == 0x23 ||
      c == 0x5E ||
      c == 0x5F ||
      c == 0x25 ||
      c == 0x7E ||
      _isSpace(c);
}
