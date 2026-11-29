import '../../models/token_usage.dart';
import '../../models/usage_event.dart';
import '../../utils/model_cost.dart';
import '../api/stream/stream_chunk.dart';

/// Turns the chunks of one `sendMessageStream` call into ledger requests.
///
/// A call can make several upstream requests (tool rounds, continuations).
/// A request ends at `AssistantRoundEnd`, or when the next one's `Usage`
/// chunk tagged `startsRequest` arrives; later `Usage` chunks replace that
/// request's counters. The next request starts when its last tool result is
/// in, or when it is dispatched.
final class UsageMeter {
  UsageMeter({
    required this.attribution,
    required this.providerId,
    required this.modelId,
    required this.price,
    required this.estimateInput,
    required this.emit,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _round = _Round(_clock.elapsedMicroseconds);
  }

  final UsageAttribution attribution;
  final String providerId;
  final String modelId;

  /// Resolved once, when the first request is written.
  final UsagePrice? Function() price;

  /// The prompt's size when the provider reports none.
  final int Function() estimateInput;
  final void Function(UsageEvent event) emit;
  final DateTime Function() _now;

  final Stopwatch _clock = Stopwatch()..start();
  late _Round _round;
  _Round? _next;
  TokenUsage? _usage;
  bool _usageEstimated = false;
  bool _roundEnded = false;
  bool _finished = false;
  int _written = 0;
  UsagePrice? _price;
  bool _priceResolved = false;

  /// What earlier requests produced and their tools returned. Every later
  /// request sends it back as input.
  final _TextSize _carried = _TextSize();

  /// Tool results of the request still open; the next one carries them.
  final _TextSize _results = _TextSize();

  /// An HTTP request left. Before any output it is the truest start time.
  void dispatched() {
    final at = _clock.elapsedMicroseconds;
    final round = _roundEnded ? (_next ??= _Round(at)) : _round;
    round.dispatched = true;
    if (round.firstAt == null) round.startAt = at;
  }

  void add(StreamChunk chunk) {
    switch (chunk) {
      case TextDelta(:final text) || ReasoningDelta(:final text):
        _content(text);
      case ToolCallDelta(:final inputDelta):
        // The arguments are output the model was billed for.
        _content(inputDelta);
      case ToolCallStart() || ServerToolStart() || ImageStart():
        _content('');
      case Usage(:final usage, :final startsRequest, :final estimated):
        // The request before this one is over, even if it reported nothing.
        if (startsRequest && (_usage != null || _roundEnded)) {
          _write(UsageStatus.ok);
          _advance(_roundEnded ? _next : null);
        }
        _usage = startsRequest || _usage == null ? usage : _usage!.merge(usage);
        _usageEstimated =
            (startsRequest ? false : _usageEstimated) || estimated;
      case AssistantRoundEnd():
        _roundEnded = true;
        // Tools can wait on approval past midnight; the request is dated now.
        _round.endedAt = _now();
      case ToolCallResult(:final output):
        if (output is String) _results.add(output);
        if (_roundEnded) _next = _Round(_clock.elapsedMicroseconds);
      case RetryAttemptStart():
        // The failed attempt's partial output is not part of this request.
        final round = _roundEnded ? _next : _round;
        round
          ?..startAt = _clock.elapsedMicroseconds
          ..firstAt = null;
      default:
        break;
    }
  }

  void _content(String text) {
    final round = _roundEnded
        ? (_next ??= _Round(_clock.elapsedMicroseconds))
        : _round;
    final at = _clock.elapsedMicroseconds;
    round
      ..firstAt ??= at
      ..lastAt = at
      ..output.add(text);
  }

  /// Moves on to the request after the one just written.
  void _advance(_Round? next) {
    _carried
      ..absorb(_round.output)
      ..absorb(_results);
    _results.clear();
    // Without a round end the next request is already under way.
    _round = next ?? (_Round(_clock.elapsedMicroseconds)..dispatched = true);
    _next = null;
    _roundEnded = false;
  }

  /// Writes the request still open. Safe to call more than once.
  void finish(UsageStatus status) {
    if (_finished) return;
    _finished = true;
    if (_roundEnded) {
      // That round was served in full, whatever became of the one after it.
      _write(UsageStatus.ok);
      final next = _next;
      if (next == null) return;
      _advance(next);
    }
    _write(status);
  }

  void _write(UsageStatus status) {
    final round = _round;
    final reportedUsage = _usage;
    var estimated = _usageEstimated;
    _usage = null;
    _usageEstimated = false;
    var reported = reportedUsage?.hasReportedTokens ?? false;
    final received = round.firstAt != null;
    // Nothing was sent, or it failed before the provider served anything.
    if (!reported && !received) {
      if (!round.dispatched || status != UsageStatus.cancelled) return;
    }
    var input = reportedUsage?.promptTokens ?? 0;
    var output = reportedUsage?.completionTokens ?? 0;
    final total = reportedUsage?.totalTokens ?? 0;
    if (input == 0 && output == 0 && total > 0) {
      if (estimated) {
        // An adapter's rough guess; the two sides are estimated apart below.
        reported = false;
      } else {
        // Only a total is known. What came back is output; the rest was sent.
        output = round.output.tokens.clamp(0, total);
        input = total - output;
        estimated = true;
      }
    } else if (total > input + output) {
      // One side and the total were reported; the other side is the rest.
      if (output == 0) {
        output = total - input;
      } else if (input == 0) {
        input = total - output;
      }
    }
    if (!reported || status != UsageStatus.ok) {
      if (input == 0) {
        input = estimateInput() + _carried.tokens;
        estimated = estimated || input > 0;
      }
      final guessed = round.output.tokens;
      if (output == 0 && guessed > 0) {
        output = guessed;
        estimated = true;
      }
    }
    if (input == 0 && output == 0) return;

    final usage = TokenUsage(
      promptTokens: input,
      completionTokens: output,
      cachedTokens: reportedUsage?.cachedTokens ?? 0,
      cacheWriteTokens: reportedUsage?.cacheWriteTokens ?? 0,
      reasoningTokens: reportedUsage?.reasoningTokens ?? 0,
    );
    if (!_priceResolved) {
      _priceResolved = true;
      _price = price();
    }
    final first = round.firstAt;
    final end = round.lastAt ?? _clock.elapsedMicroseconds;
    final purpose = _written > 0 && attribution.purpose == UsagePurpose.chat
        ? UsagePurpose.toolRound
        : attribution.purpose;
    _written++;
    emit(
      UsageEvent(
        timestamp: round.endedAt ?? _now(),
        purpose: purpose,
        providerId: providerId,
        modelId: modelId,
        usage: usage,
        assistantId: attribution.assistantId,
        conversationId: attribution.conversationId,
        messageId: attribution.messageId,
        estimated: estimated,
        status: status,
        durationMs: (end - round.startAt) ~/ 1000,
        ttftMs: first == null ? null : (first - round.startAt) ~/ 1000,
        costMicros: _price?.micros(usage).round(),
        currency: _price?.currency,
      ),
    );
  }
}

class _Round {
  _Round(this.startAt);

  int startAt;
  int? firstAt;
  int? lastAt;
  bool dispatched = false;
  DateTime? endedAt;
  final _TextSize output = _TextSize();
}

/// A running, rough token count of text.
class _TextSize {
  int _wide = 0;
  int _narrow = 0;

  void add(String text) {
    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) >= 0x2E80) {
        _wide++;
      } else {
        _narrow++;
      }
    }
  }

  void absorb(_TextSize other) {
    _wide += other._wide;
    _narrow += other._narrow;
  }

  void clear() => _wide = _narrow = 0;

  /// CJK text runs near one token per character, other text near four.
  int get tokens => (_wide / 1.15 + _narrow / 4).ceil();
}
