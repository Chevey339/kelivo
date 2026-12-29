import '../../models/token_usage.dart';
import '../../models/usage_event.dart';
import '../../utils/model_cost.dart';
import '../../utils/token_estimator.dart';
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

  /// Resolve once per turn, but apply the schedule separately on each call.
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
  bool _isToolRound = false;
  late final UsagePrice? _price = price();

  /// What earlier requests produced and their tools returned. Every later
  /// request sends it back as input.
  int _carriedBytes = 0;

  /// Tool results of the request still open; the next one carries them.
  int _resultBytes = 0;

  /// An HTTP request left. Before any output it is the truest start time.
  void dispatched() {
    final at = _clock.elapsedMicroseconds;
    // A provider can retry after reporting usage without a tool round.
    // The previous request's usage is already complete.
    if (!_roundEnded && _usage != null) {
      _write(UsageStatus.ok);
      _advance(_Round(at));
    }
    final round = _roundEnded ? (_next ??= _Round(at)) : _round;
    round.dispatched = true;
    round.dispatchedAt = _now();
    if (round.firstAt == null) round.startAt = at;
  }

  /// Return the same stream, annotating timed usage for the message footer
  /// and imports. All consumers then share the exact same clock reading.
  StreamChunk add(StreamChunk chunk) {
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
          _advance(_next);
        }
        _usage = startsRequest || _usage == null ? usage : _usage!.merge(usage);
        _usageEstimated =
            (startsRequest ? false : _usageEstimated) || estimated;
        if (_price?.schedule != null && _round.dispatchedAt != null) {
          return Usage(
            usage.copyWith(
              dispatchedAtMicros: _round.dispatchedAt!.microsecondsSinceEpoch,
            ),
            startsRequest: startsRequest,
            estimated: estimated,
          );
        }
      case AssistantRoundEnd():
        _roundEnded = true;
        // Tools can wait on approval past midnight; the request is dated now.
        _round.endedAt = _now();
      case ToolCallResult(:final output):
        if (output is String) _resultBytes += utf8ByteLength(output);
        if (_roundEnded) _next = _Round(_clock.elapsedMicroseconds);
      case RetryPending():
        // The empty attempt failed. Stopping during backoff must not charge
        // it as an in-flight cancellation. The next dispatch sets this again.
        final round = _roundEnded ? _next : _round;
        round?.dispatched = false;
      case RetryAttemptStart():
        // The failed attempt's partial output is not part of this request.
        final round = _roundEnded ? _next : _round;
        round
          ?..startAt = _clock.elapsedMicroseconds
          ..firstAt = null;
      default:
        break;
    }
    return chunk;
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
    if (_roundEnded) _isToolRound = true;
    _carriedBytes += _round.output.bytes + _resultBytes;
    _resultBytes = 0;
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
    final reportedUsage = _usage?.withInferredSplit();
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
    }
    if (!reported || status != UsageStatus.ok) {
      if (input == 0) {
        input = estimateInput() + estimateTokensFromBytes(_carriedBytes);
        estimated = estimated || input > 0;
      }
      final guessed = round.output.tokens;
      if (output == 0 && guessed > 0) {
        output = guessed;
        estimated = true;
      }
    }
    // Some flat-rate relays return a successful response with zero counters.
    if (input == 0 && output == 0 && _price?.perRequestMicros == null) return;

    final usage = TokenUsage(
      promptTokens: input,
      completionTokens: output,
      cachedTokens: reportedUsage?.cachedTokens ?? 0,
      cacheWriteTokens: reportedUsage?.cacheWriteTokens ?? 0,
      reasoningTokens: reportedUsage?.reasoningTokens ?? 0,
    );
    final first = round.firstAt;
    final end = round.lastAt ?? _clock.elapsedMicroseconds;
    final purpose = _isToolRound && attribution.purpose == UsagePurpose.chat
        ? UsagePurpose.toolRound
        : attribution.purpose;
    final sent = _price?.schedule == null ? null : round.dispatchedAt;
    final timestamp = sent ?? round.endedAt ?? _now();
    emit(
      UsageEvent(
        timestamp: timestamp,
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
        costMicros: _price?.micros(usage, at: timestamp).round(),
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
  DateTime? dispatchedAt;
  DateTime? endedAt;
  final TokenTextSize output = TokenTextSize();
}
