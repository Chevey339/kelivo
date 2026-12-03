import '../request_history_context.dart';
import 'dart:async';

import '../../../../utils/mcp_structured_image.dart';
import '../../../models/token_usage.dart';
import '../chat_api_helpers.dart';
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

/// Execute [calls] and yield [ToolCallResult]s (and optionally [ToolCall*]).
Stream<StreamChunk> executeClientTools({
  required List<EmitToolCall> calls,
  required ToolCallHandler onToolCall,
  bool emitCalls = false,
  TokenUsage? usage,
  int totalTokens = 0,
}) async* {
  if (calls.isEmpty) return;
  if (emitCalls) {
    yield* emitToolCalls(calls, usage: usage, totalTokens: totalTokens);
  }
  yield* _executeWithResults(
    calls,
    onToolCall,
    usage: usage,
    totalTokens: totalTokens,
  );
}

Stream<StreamChunk> _executeWithResults(
  List<EmitToolCall> calls,
  ToolCallHandler onToolCall, {
  List<ExecutedClientTool>? transcript,
  TokenUsage? usage,
  int totalTokens = 0,
}) async* {
  for (final (index, call) in calls.indexed) {
    final item = await _executeClientTool(call, onToolCall);
    transcript?.add(item);
    yield* emitToolResults(
      [_emitExecuted(item)],
      usage: index == 0 ? usage : null,
      totalTokens: index == 0 ? totalTokens : 0,
    );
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
