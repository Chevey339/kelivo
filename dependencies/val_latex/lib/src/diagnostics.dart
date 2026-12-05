import 'source/span.dart';

/// How serious a [Diagnostic] is.
enum Severity {
  /// Input LaTeX would reject but we accept (non-strict behaviour).
  warning,

  /// Input that could not be understood; an error node marks the spot.
  error,
}

/// A problem found while parsing.
final class Diagnostic {
  /// Creates a diagnostic.
  const Diagnostic({
    required this.code,
    required this.message,
    required this.span,
    this.severity = Severity.error,
  });

  /// Stable machine-readable identifier, e.g. `undefinedControlSequence`.
  final String code;

  /// Human-readable description.
  final String message;

  /// Where in the normalized source the problem is.
  final SourceSpan span;

  /// How serious it is.
  final Severity severity;

  /// The message with a caret excerpt of [source] under the span.
  String format(String source) {
    final lineStart = source.lastIndexOf('\n', span.start - 1) + 1;
    var lineEnd = source.indexOf('\n', span.start);
    if (lineEnd < 0) lineEnd = source.length;
    final line = source.substring(lineStart, lineEnd);
    final caretEnd = span.end > lineEnd ? lineEnd : span.end;
    final width = caretEnd - span.start;
    final carets = '^' * (width < 1 ? 1 : width);
    return '$message\n$line\n${' ' * (span.start - lineStart)}$carets';
  }

  @override
  String toString() => '${severity.name} $code at $span: $message';
}

/// Thrown by `parseLatex` only when `ParseOptions.throwOnError` is set.
final class LatexParseException implements Exception {
  /// Creates an exception for [diagnostic].
  const LatexParseException(this.diagnostic);

  /// The first error found.
  final Diagnostic diagnostic;

  @override
  String toString() => 'LatexParseException: ${diagnostic.message}';
}

/// Thrown internally when a hard limit (expansion count, nesting, node
/// count, time) is exceeded. Always converted to a diagnostic by the parser.
final class LimitExceeded implements Exception {
  /// Creates the exception.
  const LimitExceeded(this.code, this.message, this.span);

  /// Diagnostic code.
  final String code;

  /// Message.
  final String message;

  /// Where the limit was hit.
  final SourceSpan span;
}
