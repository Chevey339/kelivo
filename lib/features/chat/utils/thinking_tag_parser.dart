import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/utils/source_text_map.dart';
import 'package:markstream/markstream_core.dart';

class ThinkingTagParseResult {
  const ThinkingTagParseResult({
    required this.visibleContent,
    required this.thinkingTexts,
    this.sourceMap,
  });

  final String visibleContent;
  final List<String> thinkingTexts;
  final SourceTextMap? sourceMap;

  bool get hasThinking => thinkingTexts.isNotEmpty;
}

class ThinkingTagHiddenRange {
  const ThinkingTagHiddenRange({
    required this.start,
    required this.end,
    required this.bodyStart,
    required this.bodyEnd,
  });

  /// Inclusive-start, exclusive-end span covering the open tag, body, and
  /// close tag (or the rest of the string when the block is unclosed).
  final int start;
  final int end;

  /// Inclusive-start, exclusive-end span of the think body only.
  final int bodyStart;
  final int bodyEnd;
}

class ThinkingTagParseRanges {
  const ThinkingTagParseRanges({
    required this.visibleContent,
    required this.thinkingTexts,
    required this.hiddenRanges,
  });

  final String visibleContent;
  final List<String> thinkingTexts;

  /// One entry per think block, including empty `<think></think>`.
  final List<ThinkingTagHiddenRange> hiddenRanges;

  bool get hasThinking => thinkingTexts.isNotEmpty || hiddenRanges.isNotEmpty;
}

const _thinkTags = {
  '<think>': '</think>',
  '<thinking>': '</thinking>',
  '<thought>': '</thought>',
  '<|channel>thought': '<channel|>',
};
final _legacyThinkOpenTagRe = RegExp(
  _thinkTags.keys.map(RegExp.escape).join('|'),
  caseSensitive: false,
);
final _closePatterns = {
  for (final tag in _thinkTags.values)
    tag: RegExp(RegExp.escape(tag), caseSensitive: false),
};
final _maxOpenLength = _thinkTags.keys.fold<int>(
  0,
  (max, tag) => tag.length > max ? tag.length : max,
);

/// Extract visible text from successive model deltas without retaining a
/// reasoning block. Only a possible unfinished tag crosses chunk boundaries.
class StreamingThinkingTagFilter {
  String _pending = '';
  String? _close;
  bool get thinking => _close != null;

  String add(String delta) {
    if (_pending.isEmpty && !delta.contains('<')) return thinking ? '' : delta;
    final input = _pending.isEmpty ? delta : _pending + delta;
    _pending = '';
    final visible = StringBuffer();
    var start = 0;
    while (start < input.length) {
      final close = _close;
      final pattern = close == null
          ? _legacyThinkOpenTagRe
          : _closePatterns[close]!;
      final match = pattern.allMatches(input, start).firstOrNull;
      if (match != null) {
        if (close == null) visible.write(input.substring(start, match.start));
        _close = close == null ? _thinkTags[match[0]!.toLowerCase()] : null;
        start = match.end;
        continue;
      }
      var end = input.length;
      final tail = input.lastIndexOf('<');
      if (tail >= start && end - tail < (close?.length ?? _maxOpenLength)) {
        final suffix = input.substring(tail).toLowerCase();
        if (close?.startsWith(suffix) ??
            _thinkTags.keys.any((tag) => tag.startsWith(suffix))) {
          _pending = input.substring(tail);
          end = tail;
        }
      }
      if (close == null) visible.write(input.substring(start, end));
      break;
    }
    return visible.toString();
  }
}

class ThinkingTagParser {
  /// Test hook: number of [parseLegacyInlineBlocks] executions.
  static int debugParseCount = 0;

  /// Whole-string parse with hidden ranges in input coordinates.
  ///
  /// An unclosed think block at the end is a hidden range plus a thinking
  /// text so export can hide it or render it in the thinking section.
  static ThinkingTagParseRanges parseWithRanges(
    String input, {
    bool includeUnclosed = true,
    List<SourceSpan> protectedRanges = const [],
  }) {
    if (!input.contains('<')) {
      return ThinkingTagParseRanges(
        visibleContent: input,
        thinkingTexts: const [],
        hiddenRanges: const [],
      );
    }
    final visible = StringBuffer();
    final thinkingTexts = <String>[];
    final hiddenRanges = <ThinkingTagHiddenRange>[];
    var cursor = 0;

    while (cursor < input.length) {
      final openMatch = _nextOutside(
        _legacyThinkOpenTagRe,
        input,
        cursor,
        protectedRanges,
      );
      if (openMatch == null) {
        visible.write(input.substring(cursor));
        break;
      }

      final openStart = openMatch.start;
      final openEnd = openMatch.end;
      final closeTag = _thinkTags[openMatch[0]!.toLowerCase()]!;
      final closeMatch = _nextOutside(
        _closePatterns[closeTag]!,
        input,
        openEnd,
        protectedRanges,
      );
      final closeStart = closeMatch?.start ?? -1;
      visible.write(input.substring(cursor, openStart));

      if (closeStart < 0) {
        if (!includeUnclosed) {
          visible.write(input.substring(openStart));
          break;
        }
        hiddenRanges.add(
          ThinkingTagHiddenRange(
            start: openStart,
            end: input.length,
            bodyStart: openEnd,
            bodyEnd: input.length,
          ),
        );
        final thinking = input.substring(openEnd);
        if (thinking.isNotEmpty) thinkingTexts.add(thinking);
        break;
      }

      hiddenRanges.add(
        ThinkingTagHiddenRange(
          start: openStart,
          end: closeStart + closeTag.length,
          bodyStart: openEnd,
          bodyEnd: closeStart,
        ),
      );
      final thinking = input.substring(openEnd, closeStart);
      if (thinking.isNotEmpty) thinkingTexts.add(thinking);
      cursor = closeStart + closeTag.length;
    }

    return ThinkingTagParseRanges(
      visibleContent: visible.toString(),
      thinkingTexts: List.unmodifiable(thinkingTexts),
      hiddenRanges: List.unmodifiable(hiddenRanges),
    );
  }

  /// Walk text spans without moving intervening tools or attachments.
  static void walkSlices(
    List<MessagePart> parts,
    String joined,
    ThinkingTagParseRanges ranges, {
    required void Function(String text, int partOrdinal, SourceSpan partSpan)
    onVisible,
    required void Function(int rangeIndex, String text) onThinking,
    required void Function(MessagePart part) onOther,
  }) {
    var offset = 0;
    var hiddenIndex = 0;
    var pendingRangeIndex = -1;
    final hiddenRanges = ranges.hiddenRanges;
    final pendingThinking = StringBuffer();

    void flushThinking() {
      final thinking = pendingThinking.toString();
      pendingThinking.clear();
      if (thinking.isNotEmpty && pendingRangeIndex >= 0) {
        onThinking(pendingRangeIndex, thinking);
      }
      pendingRangeIndex = -1;
    }

    for (final (partOrdinal, part) in parts.indexed) {
      if (part is! TextPart) {
        flushThinking();
        onOther(part);
        continue;
      }
      final start = offset;
      final end = offset + part.text.length;
      var cursor = start;
      while (cursor < end) {
        if (hiddenIndex < hiddenRanges.length &&
            hiddenRanges[hiddenIndex].start <= cursor &&
            cursor < hiddenRanges[hiddenIndex].end) {
          final range = hiddenRanges[hiddenIndex];
          final sliceStart = cursor < range.bodyStart
              ? range.bodyStart
              : cursor;
          final sliceEnd = range.bodyEnd < end ? range.bodyEnd : end;
          if (sliceEnd > sliceStart) {
            pendingRangeIndex = hiddenIndex;
            pendingThinking.write(joined.substring(sliceStart, sliceEnd));
          }
          cursor = range.end < end ? range.end : end;
          if (cursor >= range.end) {
            hiddenIndex++;
            flushThinking();
          }
          continue;
        }
        final visibleEnd = hiddenIndex < hiddenRanges.length
            ? hiddenRanges[hiddenIndex].start
            : end;
        final sliceEnd = visibleEnd < end ? visibleEnd : end;
        if (sliceEnd > cursor) {
          flushThinking();
          onVisible(
            joined.substring(cursor, sliceEnd),
            partOrdinal,
            SourceSpan(cursor - start, sliceEnd - start),
          );
        }
        cursor = sliceEnd;
      }
      offset = end;
    }
    flushThinking();
  }

  /// Visible characters of `[start, end)` after subtracting [hiddenRanges].
  static String visibleSlice(
    String input, {
    required int start,
    required int end,
    required List<ThinkingTagHiddenRange> hiddenRanges,
  }) {
    if (start >= end) return '';
    if (hiddenRanges.isEmpty) return input.substring(start, end);
    final out = StringBuffer();
    var cursor = start;
    for (final range in hiddenRanges) {
      if (range.end <= cursor) continue;
      if (range.start >= end) break;
      if (range.start > cursor) {
        out.write(input.substring(cursor, range.start.clamp(cursor, end)));
      }
      if (range.end > cursor) {
        cursor = range.end < end ? range.end : end;
      }
    }
    if (cursor < end) out.write(input.substring(cursor, end));
    return out.toString();
  }

  static ThinkingTagParseResult parseLegacyInlineBlocks(
    String input, {
    List<SourceSpan> protectedRanges = const [],
    bool includeUnclosed = false,
  }) {
    debugParseCount++;
    final parsed = parseWithRanges(
      input,
      includeUnclosed: includeUnclosed,
      protectedRanges: protectedRanges,
    );
    final text = parsed.visibleContent;
    final trimmed = text.trim();
    final start = trimmed.length == text.length
        ? 0
        : text.length - text.trimLeft().length;
    return ThinkingTagParseResult(
      visibleContent: trimmed,
      sourceMap: parsed.hiddenRanges.isEmpty
          ? SourceTextMap.identity(trimmed.length, offset: start)
          : SourceTextMap.identity(input.length)
                .replace([
                  for (final range in parsed.hiddenRanges)
                    (range.start, range.end, 0),
                ])
                .slice(start, start + trimmed.length),
      thinkingTexts: List.unmodifiable(
        parsed.thinkingTexts.map((s) => s.trim()).where((s) => s.isNotEmpty),
      ),
    );
  }

  static RegExpMatch? _nextOutside(
    RegExp expression,
    String input,
    int start,
    List<SourceSpan> protectedRanges,
  ) {
    for (final match in expression.allMatches(input, start)) {
      if (!protectedRanges.any(
        (span) => span.start <= match.start && match.start < span.end,
      )) {
        return match;
      }
    }
    return null;
  }
}
