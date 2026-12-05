import 'nfc.dart';

/// A half-open range `[start, end)` of UTF-16 offsets into the parsed
/// source.
///
/// Offsets are into the *normalized* source ([SourceText.text]); use
/// [SourceText.originalSpan] to map back to the caller's string.
final class SourceSpan {
  /// Creates a span from [start] (inclusive) to [end] (exclusive).
  const SourceSpan(this.start, this.end)
    : assert(start >= 0),
      assert(end >= start);

  /// An empty span at [offset].
  const SourceSpan.empty(int offset) : this(offset, offset);

  /// The span between two offsets in either order. Tokens produced by macros
  /// carry the macro call's span, so an opening token can sit after its
  /// closing one.
  factory SourceSpan.between(int a, int b) =>
      a <= b ? SourceSpan(a, b) : SourceSpan(b, a);

  /// First code unit covered.
  final int start;

  /// One past the last code unit covered.
  final int end;

  /// Number of code units covered.
  int get length => end - start;

  /// Whether the span covers nothing.
  bool get isEmpty => start == end;

  /// The smallest span covering both this and [other].
  SourceSpan cover(SourceSpan other) => SourceSpan(
    start < other.start ? start : other.start,
    end > other.end ? end : other.end,
  );

  /// Whether [offset] lies inside this span.
  bool contains(int offset) => offset >= start && offset < end;

  /// The covered text of [source].
  String textOf(String source) => source.substring(start, end);

  @override
  bool operator ==(Object other) =>
      other is SourceSpan && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => '[$start, $end)';
}

/// The source after normalization, with a map back to the original string.
///
/// Normalization turns `\r\n` and lone `\r` into `\n`, so every line
/// ending is one code unit, and puts the text in Unicode NFC (so `é`
/// typed as `e` + a combining accent matches the precomposed letter).
/// Spans point into [text]; [originalSpan] maps them back.
final class SourceText {
  SourceText._(this.original, this.text, this._lines, this._nfc);

  /// Normalizes [original].
  factory SourceText(String original) {
    var lines = const <(int, int)>[];
    var text = original;
    if (original.contains('\r')) {
      final buffer = StringBuffer();
      // Each entry is (normalized offset, original offset) at a point after
      // which the two offsets differ by a new amount.
      final breaks = <(int, int)>[];
      var i = 0;
      while (i < original.length) {
        final c = original.codeUnitAt(i);
        if (c == 0x0D) {
          buffer.writeCharCode(0x0A);
          if (i + 1 < original.length && original.codeUnitAt(i + 1) == 0x0A) {
            i += 2;
            breaks.add((buffer.length, i));
            continue;
          }
        } else {
          buffer.writeCharCode(c);
        }
        i++;
      }
      text = buffer.toString();
      lines = breaks;
    }
    final (nfc, nfcBreaks) = toNfc(text);
    return SourceText._(original, nfc, lines, nfcBreaks);
  }

  /// The string as given by the caller.
  final String original;

  /// The normalized string every span points into.
  final String text;

  /// Line-ending breaks (text before NFC → original).
  final List<(int, int)> _lines;

  /// NFC breaks ([text] → text before NFC).
  final List<(int, int)> _nfc;

  static int _map(List<(int, int)> breaks, int offset) {
    var delta = 0;
    for (final (norm, orig) in breaks) {
      if (norm > offset) break;
      delta = orig - norm;
    }
    return offset + delta;
  }

  /// Maps an offset in [text] to the matching offset in [original].
  int originalOffset(int offset) => _map(_lines, _map(_nfc, offset));

  /// Maps a span in [text] to the matching span in [original].
  SourceSpan originalSpan(SourceSpan span) =>
      SourceSpan(originalOffset(span.start), originalOffset(span.end));
}
