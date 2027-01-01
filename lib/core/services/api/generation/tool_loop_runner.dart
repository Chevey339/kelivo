import '../request_tool_declarations.dart';
import '../request_history_context.dart';
import '../../app_control/command.dart';
import 'dart:async';

import '../../../../utils/mcp_structured_image.dart';
import '../../../models/token_usage.dart';
import '../chat_api_helpers.dart';
import '../tool_call_cancellation.dart';
import '../response_incomplete_exception.dart';
import 'client_tool_guard.dart';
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
/// the order the model asked for it. App control additionally separates
/// independent resources using the parsed command and its target aliases.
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
/// [maxParallelToolCalls] at a time. App control also runs independent targets
/// together. Approvals fence the target while freeing their execution slot.
/// Other mutations wait for every earlier call. In rounds with app control,
/// each completed card is published immediately, independently of the ordered
/// transcript that the provider receives.
///
/// A host that executes while the response is still streaming reads its
/// events through [alongside], [add]s each call as it ends, reports
/// [takeFinished] at every turn of that loop, and [finish]es once the stream
/// is over. Reading the stream never waits for a tool, and a result never
/// waits for the stream. Every host [close]s the round when it leaves it.
final class ClientToolRound {
  ClientToolRound(this._onToolCall) {
    _removeCancel = ToolCallCancellation.current?.onCancel(_cancel);
  }
  void Function()? _removeCancel;

  final ToolCallHandler _onToolCall;
  final _calls = <_RoundCall>[];
  final _waiting = <_RoundCall>[];
  final _active = <_RoundCall>{};
  final _completed = <_RoundCall>{};
  var _hasAppControl = false;
  var _nextToReport = 0;

  Iterable<ExecutedClientTool> get orderedResults =>
      _calls.map((entry) => entry.item!);
  var _stopped = false;
  Completer<void>? _resultFinished;

  final _guard = ClientToolGuard();
  ToolCallInterruption? _interruption;
  bool get interrupted => _interruption != null;

  /// Abort the incoming response before dispatching the offending call.
  /// Keep running and completed calls in transcript order so finish() can
  /// publish their real results, even if they finish after the cutoff.
  void interrupt(ToolCallInterruption error) {
    if (_stopped || interrupted) return;
    _interruption = error;
    _waiting.clear();
    for (final entry in _active) {
      entry.closeApproval();
    }
    _wake();
  }

  // Some protocols only confirm an omitted argument object at the end
  // of a response. Hold all later calls behind it in provider order.
  final _deferred = <EmitToolCall>[];
  bool get hasDeferred => _deferred.isNotEmpty;

  void add(EmitToolCall call, {bool defer = false}) {
    if (_stopped || interrupted) return;
    if (_guard.repeats(call.name, call.arguments)) {
      interrupt(ToolCallInterruption.repeated());
      return;
    }
    if (defer || hasDeferred) {
      _deferred.add(call);
    } else {
      _enqueue(call);
    }
  }

  void _enqueue(EmitToolCall call) {
    if (_stopped) return;
    final entry = _RoundCall(call, Zone.current.bindCallback(_startReady));
    _hasAppControl |= call.name == 'kelivo';
    _calls.add(entry);
    _waiting.add(entry);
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
        if (_stopped || interrupted) return;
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

  bool get _resultWaiting => _hasAppControl
      ? _completed.isNotEmpty
      : _nextToReport < _calls.length && _calls[_nextToReport].item != null;

  /// No call that has not started will start. For a host leaving the round,
  /// above all one whose reply failed or was cancelled: nothing would carry
  /// a later tool's result back.
  void close() {
    if (_stopped) return;
    _removeCancel?.call();
    _stopped = true;
    for (final entry in _active) {
      entry.closeApproval();
    }
    for (final entry in _waiting) {
      entry.done.completeError(StateError('tool_round_closed'));
    }
    _waiting.clear();
    _wake();
  }

  void _cancel() {
    close();
    // Running tools own cancellation of their underlying operations. Keep
    // their futures attached until cleanup completes (in particular shells).
  }

  void _wake() {
    final finished = _resultFinished;
    _resultFinished = null;
    finished?.complete();
  }

  List<ExecutedClientTool> takeFinished() {
    final results = <ExecutedClientTool>[];
    if (_hasAppControl) {
      for (final entry in _completed) {
        entry.reported = true;
        results.add(entry.item!);
      }
      _completed.clear();
    }
    while (_nextToReport < _calls.length) {
      final entry = _calls[_nextToReport];
      if (entry.item == null) break;
      if (!entry.reported) {
        results.add(entry.item!);
        _completed.remove(entry);
      }
      _nextToReport++;
    }
    return results;
  }

  Stream<ExecutedClientTool> finish() async* {
    if (_interruption case final error?) {
      // Withdrawn approvals can fail and queued calls never get a result.
      // Neither may hide a real result that finished after the cutoff.
      while (_active.isNotEmpty) {
        await (_resultFinished ??= Completer<void>()).future;
      }
      for (final entry in _calls.skip(_nextToReport)) {
        if (!entry.reported && entry.item != null) yield entry.item!;
      }
      throw error;
    }
    _deferred.forEach(_enqueue);
    _deferred.clear();
    while (_nextToReport < _calls.length) {
      for (final item in takeFinished()) {
        yield item;
      }
      if (_nextToReport == _calls.length) return;
      final next = _calls[_nextToReport];
      if (!_hasAppControl || next.done.isCompleted || _stopped) {
        await next.done.future;
      } else if (!_resultWaiting) {
        await (_resultFinished ??= Completer<void>()).future;
      }
    }
  }

  void _startReady() {
    if (_stopped || interrupted) return;
    if (ToolCallCancellation.current?.isCancelled() ?? false) {
      _cancel();
      return;
    }
    // A later call may pass a pending approval only when the two cannot
    // interfere. Older blocked writes still fence subsequent reads of that
    // resource. Keep protocol results in model order via _calls.
    var running = _active.where((call) => !call.parked).length;
    for (final entry in _active) {
      if (running >= maxParallelToolCalls) return;
      if (entry.resumeIfApproved()) running++;
    }
    final preceding = [..._active];
    for (final entry in List.of(_waiting)) {
      if (running >= maxParallelToolCalls) break;
      final blocked = preceding.any(entry.conflicts);
      preceding.add(entry);
      if (blocked) {
        if (entry.accesses == null) break;
        continue;
      }
      _waiting.remove(entry);
      _active.add(entry);
      running++;
      final execution = runZoned(
        () => _executeClientTool(entry.call, _onToolCall),
        zoneValues: {ToolApprovalWait: entry},
      );
      execution.then(
        (item) {
          _active.remove(entry);
          entry.item = item;
          _completed.add(entry);
          if (!entry.done.isCompleted) entry.done.complete(item);
          _startReady();
          _wake();
        },
        onError: (Object error, StackTrace stack) {
          _active.remove(entry);
          if (!entry.done.isCompleted) entry.done.completeError(error, stack);
          close();
          _wake();
        },
      );
    }
  }
}

class _RoundCall implements ToolApprovalWait {
  _RoundCall(this.call, this.schedule) {
    done.future.ignore();
    if (call.name == 'kelivo') {
      final declarations = RequestToolDeclarations.current;
      declarations?.recordAppControlId(call.id, call.providerCallId);
      accesses = AppCommand.access(
        call.arguments['command'],
        resolve: declarations?.appControlTargets,
      );
    } else {
      accesses = switch (call.name) {
        'read_file' ||
        'view_image' ||
        'list_dir' ||
        'glob' ||
        'grep' => [AppResourceAccess('workspace-files')],
        'search_web' || 'fetch_url' => [AppResourceAccess('search')],
        _ => null,
      };
    }
  }
  final void Function() schedule;
  void Function()? _cancelApproval;
  Completer<void>? _resume;
  bool _closed = false;
  // All approvals are revocable. Only app control releases its execution
  // slot while waiting, keeping other tools' existing scheduling rules.
  bool get parked => call.name == 'kelivo' && _cancelApproval != null;

  @override
  Future<T> waitForApproval<T>(
    Future<T> decision,
    void Function() cancel,
    bool Function(T) approved,
  ) async {
    _cancelApproval = cancel;
    if (_closed) cancel();
    // A handler can request approval synchronously from inside _startReady.
    if (parked) scheduleMicrotask(schedule);
    try {
      final value = await decision;
      if (_closed) throw StateError('tool_round_closed');
      if (!parked || !approved(value)) return value;
      final resume = _resume = Completer<void>();
      schedule();
      await resume.future;
      if (_closed) throw StateError('tool_round_closed');
      return value;
    } finally {
      _cancelApproval = null;
      _resume = null;
    }
  }

  bool resumeIfApproved() {
    final resume = _resume;
    if (resume == null || resume.isCompleted) return false;
    _cancelApproval = null;
    resume.complete();
    return true;
  }

  void closeApproval() {
    _closed = true;
    _cancelApproval?.call();
    final resume = _resume;
    if (resume != null && !resume.isCompleted) {
      resume.completeError(StateError('tool_round_closed'));
    }
  }

  final EmitToolCall call;
  late final List<AppResourceAccess>? accesses;
  bool conflicts(_RoundCall other) {
    if (call.name == 'delegate' && other.call.name == 'delegate') return false;
    final mine = accesses, theirs = other.accesses;
    return mine == null ||
        theirs == null ||
        mine.any((a) => theirs.any(a.conflicts));
  }

  final done = Completer<ExecutedClientTool>();
  ExecutedClientTool? item;
  bool reported = false;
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
    // The whole batch was checked before emitting any calls.
    calls.forEach(round._enqueue);
    var first = true;
    await for (final item in round.finish()) {
      yield* emitExecutedClientTool(
        item,
        usage: first ? usage : null,
        totalTokens: first ? totalTokens : 0,
      );
      first = false;
    }
    transcript?.addAll(round.orderedResults);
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
    ClientToolGuard.checkBatch(calls);
    final usage = usageOf?.call();
    RequestHistoryContext.current?.recordToolRoundUsage(usage);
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
    // A forwarded error (yield*) would leave the previous calls available
    // to a listener that keeps reading the stream after an interruption.
    await for (final chunk in _withRequestUsage(
      retryRound?.call(sendFollowUp) ?? sendFollowUp(),
      usageOf,
    )) {
      yield chunk;
    }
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
    await for (final chunk in _withRequestUsage(
      retryRound?.call(sendRound) ?? sendRound(),
      usageOf,
    )) {
      yield chunk;
    }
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
    RequestHistoryContext.current?.recordToolRoundUsage(usage);
    final totalTokens = usage?.totalTokens ?? 0;
    if (execute != null) ClientToolGuard.checkBatch(calls);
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
