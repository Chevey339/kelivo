import '../request_history_context.dart';
import 'dart:async';

import '../../../../utils/mcp_structured_image.dart';
import '../../../models/token_usage.dart';
import '../chat_api_helpers.dart';
import '../tool_call_cancellation.dart';
import '../stream/stream_chunk.dart';
import '../stream/stream_chunk_emit.dart';

typedef StreamRoundRunner =
    Stream<StreamChunk> Function(Stream<StreamChunk> Function() sendRound);

/// Tag the first usage of each HTTP round, including non-stream responses
/// whose usage is only available after parsing. Tagging happens outside the
/// retry runner so bookkeeping cannot disable retries of empty failed attempts.
/// Hosts reset [usageOf] for each request so it never returns an earlier round.
Stream<StreamChunk> _withRequestUsage(
  Stream<StreamChunk> source,
  TokenUsage? Function()? usageOf,
) async* {
  var startsRequest = true;
  await for (final chunk in source) {
    if (chunk is Usage) {
      yield Usage(
        chunk.usage,
        startsRequest: startsRequest,
        estimated: chunk.estimated,
      );
      startsRequest = false;
    } else {
      yield chunk;
    }
  }
  final usage = usageOf?.call();
  if (usage != null || startsRequest) {
    // Missing usage must not count the preceding request again.
    yield Usage(usage ?? const TokenUsage(), startsRequest: startsRequest);
  }
}

final class ExecutedClientTool {
  const ExecutedClientTool({
    required this.call,
    required this.content,
    this.metadata,
  });

  final EmitToolCall call;

  /// Markdown / plain text sent back to the model and persisted as content.
  final String content;

  /// Result metadata (e.g. `mcpResult`). Merged with [call.metadata] on emit.
  final Map<String, dynamic>? metadata;
}

EmitToolResult _emitExecuted(ExecutedClientTool item) {
  return emitToolResult(
    id: item.call.id,
    name: item.call.name,
    arguments: item.call.arguments,
    content: item.content,
    metadata: mergeToolResultMetadata(item.call.metadata, item.metadata),
  );
}

/// Client tools that only look: reading and listing files, searching file
/// contents, viewing an image, searching the web and fetching a page.
///
/// Several of them asked for in a row run at the same time. Every other tool
/// (commands, writes, edits, MCP tools, questions to the user) runs alone, in
/// the order the model asked for it.
const Set<String> parallelSafeToolNames = {
  'read_file',
  'list_dir',
  'glob',
  'grep',
  'view_image',
  'search_web',
  'fetch_url',
};

/// How many look-only tools of one round run at the same time.
const int maxParallelToolCalls = 8;

/// The client tools of one model round, run as their calls come in.
///
/// Look-only tools ([parallelSafeToolNames]) run together, up to
/// [maxParallelToolCalls] at a time. A tool of any other kind waits for every
/// call before it and holds back every call after it. Results are handed out
/// in the order the model asked for them, whatever order they finish in.
///
/// A host that executes while the response is still streaming reads its
/// events through [alongside], [add]s each call as it ends, reports
/// [takeFinished] at every turn of that loop, and [finish]es once the stream
/// is over. Reading the stream never waits for a tool, and a result never
/// waits for the stream. Every host [close]s the round when it leaves it.
final class ClientToolRound {
  ClientToolRound(this._onToolCall);

  final ToolCallHandler _onToolCall;
  final _calls = <_RoundCall>[];
  var _nextToStart = 0;
  var _nextToReport = 0;
  var _running = 0;
  var _exclusiveRunning = false;
  var _stopped = false;
  Completer<void>? _resultFinished;

  void add(EmitToolCall call) {
    _calls.add(_RoundCall(call));
    _startReady();
  }

  /// [events], with a `null` in between whenever a result is waiting to be
  /// reported, so the host can report it while the server is silent.
  ///
  /// Events are pulled one at a time, as a plain `await for` would pull them:
  /// the source stays paused while the host handles an event, so a host that
  /// leaves at the protocol's end marker is not kept waiting for a server
  /// that holds the connection open.
  Stream<T?> alongside<T extends Object>(Stream<T> events) async* {
    final source = StreamIterator<T>(events);
    Future<bool>? next;
    try {
      while (true) {
        if (_resultWaiting) {
          yield null;
          continue;
        }
        final finished = _resultFinished = Completer<void>();
        final hasEvent = await Future.any<bool?>([
          next ??= source.moveNext(),
          finished.future.then((_) => null),
        ]);
        if (hasEvent == null) continue;
        next = null;
        if (!hasEvent) return;
        yield source.current;
      }
    } finally {
      _resultFinished = null;
      await source.cancel();
    }
  }

  bool get _resultWaiting =>
      _nextToReport < _calls.length && _calls[_nextToReport].item != null;

  /// No call that has not started will start. For a host leaving the round,
  /// above all one whose reply failed or was cancelled: nothing would carry
  /// a later tool's result back.
  void close() => _stopped = true;

  /// Results that are in, in call order, up to the first call still running.
  List<ExecutedClientTool> takeFinished() {
    final finished = <ExecutedClientTool>[];
    while (_nextToReport < _calls.length) {
      final item = _calls[_nextToReport].item;
      if (item == null) break;
      finished.add(item);
      _nextToReport++;
    }
    return finished;
  }

  /// Every result not yet handed out, in call order, each as soon as it and
  /// all before it are in. A handler's failure is rethrown when its turn comes.
  Stream<ExecutedClientTool> finish() async* {
    while (_nextToReport < _calls.length) {
      yield await _calls[_nextToReport++].done.future;
    }
  }

  void _startReady() {
    // After a failure nothing new starts either: the round ends when
    // [finish] reaches the failed call. A cancelled generation is checked
    // here because its host only notices at its next event.
    while (!_stopped && _nextToStart < _calls.length) {
      if (ToolCallCancellation.current?.isCancelled() ?? false) {
        _stopped = true;
        return;
      }
      final entry = _calls[_nextToStart];
      final shared = parallelSafeToolNames.contains(entry.call.name);
      if (_exclusiveRunning ||
          _running >= (shared ? maxParallelToolCalls : 1)) {
        return;
      }
      _nextToStart++;
      _running++;
      _exclusiveRunning = !shared;
      _executeClientTool(entry.call, _onToolCall).then(
        (item) {
          _running--;
          _exclusiveRunning = false;
          entry.item = item;
          entry.done.complete(item);
          _startReady();
          final finished = _resultFinished;
          _resultFinished = null;
          finished?.complete();
        },
        onError: (Object error, StackTrace stackTrace) {
          _running--;
          _exclusiveRunning = false;
          _stopped = true;
          entry.done.completeError(error, stackTrace);
        },
      );
    }
  }
}

class _RoundCall {
  _RoundCall(this.call) {
    // Rethrown by [ClientToolRound.finish] in its turn. A round abandoned
    // before then (a cancelled stream) must not report it as unhandled.
    done.future.ignore();
  }

  final EmitToolCall call;
  final done = Completer<ExecutedClientTool>();
  ExecutedClientTool? item;
}

/// The chunks that report [item]'s result.
Stream<StreamChunk> emitExecutedClientTool(
  ExecutedClientTool item, {
  TokenUsage? usage,
  int totalTokens = 0,
}) => emitToolResults(
  [_emitExecuted(item)],
  usage: usage,
  totalTokens: totalTokens,
);

Stream<StreamChunk> _executeWithResults(
  List<EmitToolCall> calls,
  ToolCallHandler onToolCall, {
  List<ExecutedClientTool>? transcript,
  TokenUsage? usage,
  int totalTokens = 0,
}) async* {
  final round = ClientToolRound(onToolCall);
  try {
    calls.forEach(round.add);
    var first = true;
    await for (final item in round.finish()) {
      transcript?.add(item);
      yield* emitExecutedClientTool(
        item,
        usage: first ? usage : null,
        totalTokens: first ? totalTokens : 0,
      );
      first = false;
    }
  } finally {
    round.close();
  }
}

/// After-round client-tool loop: execute → append → send follow-up → repeat.
///
/// The host owns protocol-specific HTTP and transcript shape. This runner
/// owns execute + [ToolCallResult] emit + the loop.
///
/// Two entries stay on purpose. [runProviderToolRounds] owns the first HTTP
/// round via [sendRound] (Claude / Gemini). OpenAI's first round is consumed
/// by the caller (`await for` SSE or one-shot JSON); only later rounds enter
/// [runClientToolFollowUps]. Unifying stream/non-stream return types does not
/// change who drives the first request, so these cannot merge.
Stream<StreamChunk> runClientToolFollowUps({
  required List<EmitToolCall> initialCalls,
  required ToolCallHandler onToolCall,
  required FutureOr<void> Function(List<ExecutedClientTool> executed) append,
  required Stream<StreamChunk> Function() sendFollowUp,
  required List<EmitToolCall> Function() takeCallsAfterRound,
  required Stream<StreamChunk> Function() finish,
  dynamic Function()? reasoningDetailsOf,
  StreamRoundRunner? retryRound,
  bool emitCalls = false,
  TokenUsage? Function()? usageOf,
}) async* {
  RequestHistoryContext.current?.roundCompleted();
  var calls = List<EmitToolCall>.from(initialCalls);
  while (calls.isNotEmpty) {
    final usage = usageOf?.call();
    final totalTokens = usage?.totalTokens ?? 0;
    final executed = <ExecutedClientTool>[];
    // Do not clear [emitCalls] after the first round. OpenAI non-stream
    // follow-ups have no decoder emitting ToolCall*, so later rounds would
    // otherwise land as ToolCallResult-only cards with empty name/args.
    if (emitCalls) {
      yield* emitToolCalls(calls, usage: usage, totalTokens: totalTokens);
    }
    final details = reasoningDetailsOf?.call();
    yield AssistantRoundEnd(
      reasoningDetails: details is List ? List<dynamic>.of(details) : null,
    );
    yield* _executeWithResults(
      calls,
      onToolCall,
      transcript: executed,
      usage: usage,
      totalTokens: totalTokens,
    );
    await append(executed);
    yield* _withRequestUsage(
      retryRound?.call(sendFollowUp) ?? sendFollowUp(),
      usageOf,
    );
    RequestHistoryContext.current?.roundCompleted();
    calls = takeCallsAfterRound();
  }
  yield* finish();
}

/// In-round loop used by Claude / Gemini: send (and maybe execute mid-stream),
/// then append and repeat for client calls, [resumeServerTools] or a retry.
Stream<StreamChunk> runProviderToolRounds({
  required Stream<StreamChunk> Function() sendRound,
  required List<EmitToolCall> Function() takeCalls,
  required FutureOr<void> Function(List<ExecutedClientTool> executed) append,
  required Stream<StreamChunk> Function() finish,
  bool Function()? continueWithoutCalls,
  bool Function()? resumeServerTools,
  ToolCallHandler? onToolCall,
  bool emitCalls = false,
  bool executeAfterRound = true,
  StreamRoundRunner? retryRound,
  TokenUsage? Function()? usageOf,
}) async* {
  while (true) {
    yield* _withRequestUsage(
      retryRound?.call(sendRound) ?? sendRound(),
      usageOf,
    );
    RequestHistoryContext.current?.roundCompleted();
    final calls = takeCalls();
    final resume = calls.isEmpty && (resumeServerTools?.call() ?? false);
    if (calls.isEmpty && !resume && !(continueWithoutCalls?.call() ?? false)) {
      yield* finish();
      return;
    }
    final executed = <ExecutedClientTool>[];
    final execute = executeAfterRound && calls.isNotEmpty ? onToolCall : null;
    final usage = usageOf?.call();
    final totalTokens = usage?.totalTokens ?? 0;
    if (execute != null && emitCalls) {
      yield* emitToolCalls(calls, usage: usage, totalTokens: totalTokens);
    }
    if (calls.isNotEmpty) yield const AssistantRoundEnd();
    if (resume) yield const AssistantRoundEnd.serverTools();
    if (execute != null) {
      yield* _executeWithResults(
        calls,
        execute,
        transcript: executed,
        usage: usage,
        totalTokens: totalTokens,
      );
    }
    await append(executed);
  }
}

Future<ExecutedClientTool> _executeClientTool(
  EmitToolCall call,
  ToolCallHandler onToolCall,
) async {
  final raw = await onToolCall(call.name, call.arguments, toolCallId: call.id);
  final parsed = ClientToolResult.fromHandler(raw);
  return ExecutedClientTool(
    call: call,
    content: parsed.content,
    metadata: parsed.metadata,
  );
}
