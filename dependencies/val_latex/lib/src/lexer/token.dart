import '../source/span.dart';

/// What kind of [Token] this is.
enum TokenKind {
  /// `\` followed by letters (and `@`), e.g. `\frac`. Text includes the
  /// backslash. A lone `\` at the end of input is also a control word with
  /// text `\`.
  controlWord,

  /// `\` followed by one non-letter character, e.g. `\,` or `\\`.
  controlSymbol,

  /// One grapheme cluster that is not a control sequence or whitespace.
  character,

  /// One or more whitespace characters, collapsed.
  space,

  /// A complete `\verb` or `\verb*` form; text is the whole form.
  verb,

  /// End of input.
  eof,
}

/// One lexical token.
final class Token {
  /// Creates a token.
  const Token(
    this.kind,
    this.text,
    this.span, {
    this.noexpand = false,
    this.incomplete = false,
  });

  /// End-of-input token at [offset].
  Token.eof(int offset) : this(TokenKind.eof, '', SourceSpan.empty(offset));

  /// The kind of token.
  final TokenKind kind;

  /// The token text. Control sequences include the backslash.
  final String text;

  /// Where the token came from. Tokens produced by expanding a macro carry
  /// the span of the macro call.
  final SourceSpan span;

  /// Set by `\noexpand`: this control sequence must not be expanded.
  final bool noexpand;

  /// The token was cut off by the end of input (an unterminated `\verb`).
  final bool incomplete;

  /// Whether this is a control word or control symbol.
  bool get isControl =>
      kind == TokenKind.controlWord || kind == TokenKind.controlSymbol;

  /// Whether this is end of input.
  bool get isEof => kind == TokenKind.eof;

  /// A copy with a different span.
  Token withSpan(SourceSpan span) =>
      Token(kind, text, span, noexpand: noexpand, incomplete: incomplete);

  /// A copy marked as not expandable.
  Token asNoexpand() =>
      Token(kind, text, span, noexpand: true, incomplete: incomplete);

  @override
  bool operator ==(Object other) =>
      other is Token && other.kind == kind && other.text == text;

  @override
  int get hashCode => Object.hash(kind, text);

  @override
  String toString() => kind == TokenKind.eof ? '<EOF>' : text;
}
