import '../../network/provider_http_exception.dart';
import '../../network/inline_response.dart';
import '../request_history_context.dart';
import '../request_image_context.dart';
import '../../../utils/provider_url.dart';
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../custom_request_merger.dart';
import '../../../models/token_usage.dart';
import '../../../models/model_spec.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/multimodal_input_utils.dart';
import '../../../../utils/mcp_structured_image.dart';
import '../builtin_tools.dart';
import '../chat_api_helpers.dart';
import '../native_input_attachments.dart';
import '../tool_result_content.dart';
import '../../model_spec/model_spec_resolver.dart';
import '../reasoning/reasoning_dialects.dart';
import '../generation/client_tool_guard.dart';
import '../generation/tool_loop_runner.dart';
import '../response_incomplete_exception.dart';
import '../google_service_account_auth.dart';
import '../stream/sse_framing.dart';
import '../stream/stream_chunk.dart';
import '../stream/stream_chunk_emit.dart';
import '../stream/stream_chunk_ids.dart';
import 'claude/claude_decoder.dart';
import 'claude/claude_history.dart';

import 'google_common.dart';

Stream<StreamChunk> sendGoogleVertexStream(
  http.Client client,
  ProviderConfig config,
  String modelId,
  List<Map<String, dynamic>> messages, {
  List<String>? userImagePaths,
  ReasoningRequest reasoning = ReasoningRequest.auto,
  double? temperature,
  double? topP,
  int? maxTokens,
  List<Map<String, dynamic>>? tools,
  ToolCallHandler? onToolCall,
  Map<String, String>? extraHeaders,
  Map<String, dynamic>? extraBody,
  bool stream = true,
  bool skipImageParsing = false,
  StreamRoundRunner? retryRound,
}) {
  final cfg = config.copyWith(vertexAI: true);
  return sendGoogleStream(
    client,
    cfg,
    modelId,
    messages,
    userImagePaths: userImagePaths,
    reasoning: reasoning,
    temperature: temperature,
    topP: topP,
    maxTokens: maxTokens,
    tools: tools,
    onToolCall: onToolCall,
    extraHeaders: extraHeaders,
    extraBody: extraBody,
    stream: stream,
    skipImageParsing: skipImageParsing,
    retryRound: retryRound,
  );
}

/// Whether Vertex media downloads may attach Bearer / X-Goog-User-Project.
///
/// Strict Google host allowlist only — never broad *.google.com.
/// Auth headers are HTTPS-only so tokens are never sent in cleartext on
/// `http://storage.googleapis.com/...` (or any other allowlisted HTTP URL).
bool shouldAttachVertexMediaAuth(Uri uri) {
  if (uri.scheme.toLowerCase() != 'https') return false;
  final host = uri.host.trim().toLowerCase();
  if (host.isEmpty) return false;
  if (host == 'googleapis.com' || host.endsWith('.googleapis.com')) {
    return true;
  }
  if (host == 'googleusercontent.com' ||
      host.endsWith('.googleusercontent.com')) {
    return true;
  }
  if (host == 'storage.cloud.google.com') return true;
  return false;
}

Stream<List<int>> downloadGoogleMedia(
  http.Client client,
  ProviderConfig config,
  String url, {
  String? modelId,
}) async* {
  final uri = Uri.parse(url);
  final req = http.Request('GET', uri);
  // Attach Vertex auth only for allowlisted Google media hosts.
  if (config.vertexAI == true && shouldAttachVertexMediaAuth(uri)) {
    try {
      final token = await maybeVertexAccessToken(config, modelId: modelId);
      if (token != null && token.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $token';
      }
    } catch (_) {}
    final proj = (config.projectId ?? '').trim();
    if (proj.isNotEmpty) {
      req.headers['X-Goog-User-Project'] = proj;
    }
  }
  final resp = await client.send(req);
  if (resp.statusCode < 200 || resp.statusCode >= 300) {
    final err = await boundedInlineResponse(
      resp.stream,
      contentLength: resp.contentLength,
    ).transform(const Utf8Decoder(allowMalformed: true)).join();
    throw ProviderHttpException(resp, err);
  }
  yield* boundedInlineResponse(resp.stream, contentLength: resp.contentLength);
}

// Returns OAuth token for Vertex AI when serviceAccountJson is configured; otherwise null.
Future<String?> maybeVertexAccessToken(
  ProviderConfig cfg, {
  String? modelId,
}) async {
  if (cfg.vertexAI == true) {
    final jsonStr = (cfg.serviceAccountJson ?? '').trim();
    if (jsonStr.isEmpty) {
      // Fallback: some users may paste a temporary OAuth token into apiKey
      final key = modelId == null
          ? effectiveApiKey(cfg)
          : apiKeyForRequest(cfg, modelId);
      return key.isEmpty ? null : key;
    }
    try {
      return await GoogleServiceAccountAuth.getAccessTokenFromJson(jsonStr);
    } catch (_) {
      // On failure, do not crash streaming; let server return 401 and surface error upstream
      return null;
    }
  }
  return null;
}

Stream<StreamChunk> sendGoogleVertexClaudeStream({
  required http.Client client,
  required ProviderConfig config,
  required String modelId,
  required List<Map<String, dynamic>> messages,
  List<String>? userImagePaths,
  ReasoningRequest reasoning = ReasoningRequest.auto,
  double? temperature,
  double? topP,
  int? maxTokens,
  List<Map<String, dynamic>>? tools,
  ToolCallHandler? onToolCall,
  Map<String, String>? extraHeaders,
  Map<String, dynamic>? extraBody,
  bool stream = true,
  bool skipImageParsing = false,
  StreamRoundRunner? retryRound,
}) async* {
  final upstreamId = apiModelId(config, modelId);
  final url = Uri.parse(
    resolveRequestUrl(config, modelId: upstreamId, stream: stream),
  );

  final requestHeaders = <String, String>{'Content-Type': 'application/json'};
  final token = await maybeVertexAccessToken(config, modelId: modelId);
  if (token != null && token.isNotEmpty) {
    requestHeaders['Authorization'] = 'Bearer $token';
  }
  final headers = customHeaders(
    config,
    modelId,
    baseHeaders: requestHeaders,
    assistantHeaders: extraHeaders,
  );

  RequestHistoryContext.current?.format = HistoryWireFormat.claude;
  // Extract system prompt
  String systemPrompt = '';
  final nonSystemMessages = <Map<String, dynamic>>[];
  for (final m in messages) {
    final role = (m['role'] ?? '').toString();
    if (role == 'system') {
      final s = (m['content'] ?? '').toString();
      if (s.isNotEmpty) {
        systemPrompt = systemPrompt.isEmpty ? s : '$systemPrompt\n\n$s';
      }
      continue;
    }
    // Keep media-paths through transform; final request only emits role/content.
    nonSystemMessages.add(
      Map<String, dynamic>.from(m)
        ..remove(multimodalInternalRevisionIdKey)
        ..remove(multimodalInternalClaudeContainerKey)
        ..remove(multimodalInternalClaudeThinkingRecoveryKey)
        ..remove(multimodalInternalGeminiThoughtSignatureKey)
        ..['role'] = role.isEmpty ? 'user' : role,
    );
  }

  final spec = ModelSpecResolver.instance.spec(config, modelId);
  final canImageInput = spec.input.contains(Modality.image);
  final history = ClaudeHistory(
    replayServerToolBlocks: true,
    skipRedactedThinkingBlocks: false,
    requiresThinkingSignature: true,
    reasoningReplay: spec.reasoning.replay,
    skipImageParsing: skipImageParsing,
    canImageInput: canImageInput,
    nativeInputs: NativeInputAttachments(
      config: config,
      spec: spec,
      protocol: NativeInputProtocol.claude,
    ),
    userImagePaths: userImagePaths,
    downloadRemoteImage: (url) => downloadGoogleMedia(
      client,
      config,
      url,
      modelId: modelId,
    ).transform(base64.encoder).join(),
  );
  final initialMessages = await history.build(nonSystemMessages);

  // Tools setup (copy logic from Claude)
  List<Map<String, dynamic>>? anthropicTools;
  if (tools != null && tools.isNotEmpty) {
    anthropicTools = [];
    for (final t in tools) {
      final fn = (t['function'] as Map<String, dynamic>?);
      if (fn == null) continue;
      final name = (fn['name'] ?? '').toString();
      if (name.isEmpty) continue;
      final desc = (fn['description'] ?? '').toString();
      final params =
          (fn['parameters'] as Map?)?.cast<String, dynamic>() ??
          <String, dynamic>{'type': 'object'};
      anthropicTools.add({
        'name': name,
        if (desc.isNotEmpty) 'description': desc,
        'input_schema': params,
      });
    }
  }
  final List<Map<String, dynamic>> allTools = [];
  if (anthropicTools != null && anthropicTools.isNotEmpty) {
    allTools.addAll(anthropicTools);
  }
  if (tools != null && tools.isNotEmpty) {
    for (final t in tools) {
      if (t['type'] is String &&
          (t['type'] as String).startsWith('web_search_')) {
        allTools.add(t);
      }
    }
  }

  final builtIns = builtInTools(config, modelId);
  if (builtIns.contains(BuiltInToolNames.search)) {
    Map<String, dynamic> ws = const <String, dynamic>{};
    try {
      final ov = config.modelOverrides[modelId];
      if (ov is Map && ov['webSearch'] is Map) {
        ws = (ov['webSearch'] as Map).cast<String, dynamic>();
      }
    } catch (_) {}
    final entry = <String, dynamic>{
      'type': 'web_search_20250305',
      'name': 'web_search',
    };
    if (ws['max_uses'] is int && (ws['max_uses'] as int) > 0) {
      entry['max_uses'] = ws['max_uses'];
    }
    if (ws['allowed_domains'] is List) {
      entry['allowed_domains'] = List<String>.from(
        (ws['allowed_domains'] as List).map((e) => e.toString()),
      );
    }
    if (ws['blocked_domains'] is List) {
      entry['blocked_domains'] = List<String>.from(
        (ws['blocked_domains'] as List).map((e) => e.toString()),
      );
    }
    if (ws['user_location'] is Map) {
      entry['user_location'] = (ws['user_location'] as Map)
          .cast<String, dynamic>();
    }
    allTools.add(entry);
  }

  List<Map<String, dynamic>> convo = List<Map<String, dynamic>>.from(
    initialMessages,
  );
  TokenUsage? totalUsage;
  String? finishReason;
  var streamRound = 0;
  var pendingCalls = <EmitToolCall>[];
  var lastAssistantBlocks = <Map<String, dynamic>>[];
  var lastStreamResults = <Map<String, dynamic>>[];
  var pauseTurn = false;
  final turnResponses = <List<Map<String, dynamic>>>[];
  ProviderArtifact recordTurn(List<Map<String, dynamic>> blocks) {
    turnResponses.add(blocks);
    return ProviderArtifact(
      kind: claudeTurnArtifactKind,
      payload: encodeClaudeTurn(turnResponses),
    );
  }

  yield* runProviderToolRounds(
    retryRound: retryRound,
    sendRound: () async* {
      totalUsage = null;
      finishReason = null;
      pendingCalls = [];
      lastStreamResults = [];
      lastAssistantBlocks = [];
      pauseTurn = false;
      final body = <String, dynamic>{
        'anthropic_version': 'vertex-2023-10-16',
        'max_tokens': maxTokens ?? spec.maxOutput ?? 64000,
        if (systemPrompt.isNotEmpty) 'system': systemPrompt,
        'messages': convo,
        'stream': stream,
        if (temperature != null) 'temperature': temperature,
        if (topP != null) 'top_p': topP,
        if (allTools.isNotEmpty) 'tools': allTools,
        if (allTools.isNotEmpty) 'tool_choice': {'type': 'auto'},
      };
      applyReasoning(
        body,
        spec,
        reasoning,
        transport: ReasoningTransport.anthropicMessages,
      );
      final resolution = resolveReasoning(spec, reasoning);
      applySamplingPolicy(
        body,
        spec,
        resolution,
        transport: ReasoningTransport.anthropicMessages,
      );
      // Custom body keys win over the reasoning dialect.
      CustomRequestMerger.applyBody(
        body,
        customBody(config, modelId, assistantBody: extraBody),
      );
      applyAnthropicMessagesProtocolConstraints(body);

      final httpRequest = http.Request('POST', url);
      httpRequest.headers.addAll(headers);
      httpRequest.body = await RequestImageContext.encodeBody(body);

      final response = await client.send(httpRequest);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final errorBody = await response.stream.bytesToString();
        throw ProviderHttpException(response, errorBody);
      }

      if (!stream) {
        // Vertex rawPredict response is same as Anthropic non-stream response
        final txt = await decodeUtf8Stream(response.stream);
        final obj = jsonDecode(txt) as Map;
        finishReason = obj['stop_reason']?.toString();
        // Usage
        try {
          final u = (obj['usage'] as Map?)?.cast<String, dynamic>();
          if (u != null) {
            final next = claudeUsageFromMap(u);
            if (next.hasReportedTokens) totalUsage = next.asSnapshot();
          }
        } catch (_) {}
        final content = (obj['content'] as List?) ?? const <dynamic>[];
        final assistantBlocks = [
          for (final block in content.whereType<Map>())
            Map<String, dynamic>.from(block),
        ];
        final toolUses = <String, EmitToolCall>{};
        final roundId = 'round-${streamRound++}';
        for (var index = 0; index < content.length; index++) {
          final it = content[index];
          if (it is! Map) continue;
          final ids = StreamChunkIds('$roundId-block-$index');
          final type = (it['type'] ?? '').toString();
          if (type == 'text') {
            final t = (it['text'] ?? '').toString();
            if (t.isNotEmpty) {
              yield* emitDelta(ids: ids, content: t);
            }
          } else if (type == 'thinking') {
            yield* emitDelta(
              ids: ids,
              reasoning: (it['thinking'] ?? '').toString(),
            );
          } else if (type == 'tool_use') {
            final id = (it['id'] ?? '').toString();
            final name = (it['name'] ?? '').toString();
            final args = requireToolArguments(it['input']);
            if (id.isNotEmpty) {
              toolUses[id] = emitToolCall(id: id, name: name, arguments: args);
            }
          }
        }
        lastAssistantBlocks = history.sanitize(assistantBlocks);
        // Never persist unanswerable tool_use blocks in the native turn.
        if (toolUses.isNotEmpty && onToolCall != null) {
          pendingCalls = toolUses.values.toList();
          ClientToolGuard.checkBatch(pendingCalls);
        }
        yield recordTurn(assistantBlocks);
        pauseTurn =
            toolUses.isEmpty &&
            allTools.isNotEmpty &&
            finishReason == 'pause_turn';
        return;
      }

      final sse = response.stream.transform(utf8.decoder);
      final decoder = ClaudeStreamDecoder(
        initialUsage: totalUsage,
        sourceId: 'round-${streamRound++}',
      );
      final executedToolIds = <String>{};
      // Tools run alongside the stream, look-only ones together.
      final toolRound = onToolCall == null ? null : ClientToolRound(onToolCall);
      Stream<StreamChunk> reportToolResults(
        Iterable<ExecutedClientTool> executed,
      ) async* {
        for (final item in executed) {
          await for (final resultChunk in emitExecutedClientTool(
            item,
            usage: decoder.usage,
            totalTokens: decoder.usage?.totalTokens ?? 0,
          )) {
            if (resultChunk is ToolCallResult) {
              decoder.recordToolResult(
                item.call.id,
                ClientToolResult(
                  (resultChunk.output ?? '').toString(),
                  metadata: resultChunk.metadata,
                ),
              );
            }
            yield resultChunk;
          }
        }
      }

      void startClientTool(StreamChunk chunk) {
        if (chunk is ToolCallEnd &&
            decoder.isClientTool(chunk.id) &&
            toolRound != null &&
            executedToolIds.add(chunk.id)) {
          final tool = decoder.clientTools[chunk.id]!;
          final arguments = tool.decodedArguments;
          if (arguments == null) {
            toolRound.interrupt(ToolCallInterruption.invalidArguments());
            return;
          }
          final call = emitToolCall(
            id: tool.id,
            name: tool.name,
            arguments: arguments,
          );
          toolRound.add(call);
          pendingCalls.add(call);
        }
      }

      try {
        final events = parseSseEventStrings(sse);
        await for (final event in toolRound?.alongside(events) ?? events) {
          if (event == null) {
            // A tool finished while the server had nothing to say.
            yield* reportToolResults(toolRound!.takeFinished());
            continue;
          }
          // Anthropic-on-Vertex reports failures in-band as `event: error`
          // with {type:"error", error:{type,message}}; raise before the
          // malformed-chunk guard below can swallow it.
          throwIfInBandStreamError(event.data);
          final decoded = decoder.accept(event);
          for (final chunk in decoded.chunks) {
            yield chunk;
            startClientTool(chunk);
          }
          if (toolRound != null) {
            yield* reportToolResults(toolRound.takeFinished());
          }
          if (decoded.completed) break;
        }
        // Some relays never close a tool block; the decoder ends those calls
        // here, and they run like any other.
        if (toolRound?.interrupted != true) {
          for (final chunk in decoder.onClosed()) {
            yield chunk;
            startClientTool(chunk);
            if (toolRound?.interrupted == true) break;
          }
        }
        if (toolRound != null) {
          await for (final item in toolRound.finish()) {
            yield* reportToolResults([item]);
          }
        }
      } finally {
        // A reply that failed or was cancelled starts no tool still waiting.
        toolRound?.close();
      }

      final usage = decoder.usage;
      final assistantBlocks = decoder.assistantBlocks;
      finishReason = decoder.lastStopReason;
      final toolResultsContent = decoder.toolResults;

      totalUsage = usage ?? totalUsage;

      lastAssistantBlocks = history.sanitize(assistantBlocks);
      yield recordTurn(assistantBlocks);
      if (decoder.clientTools.isEmpty) {
        pauseTurn = allTools.isNotEmpty && (finishReason ?? '') == 'pause_turn';
        return;
      }

      for (final tool in decoder.clientTools.values) {
        final res = toolResultsContent[tool.id];
        lastStreamResults.add({
          'type': 'tool_result',
          'tool_use_id': tool.id,
          'content': (await ToolResultContent.read(
            tool.name,
            res?.content ?? '',
            metadata: res?.metadata,
            toolCallId: tool.id,
            canImageInput: canImageInput,
          )).claudeContent,
        });
      }
    },
    takeCalls: () => pendingCalls,
    continueWithoutCalls: () => pauseTurn && lastAssistantBlocks.isNotEmpty,
    executeAfterRound: !stream,
    emitCalls: !stream,
    onToolCall: onToolCall,
    append: (executed) async {
      if (pauseTurn) {
        convo = [
          ...convo,
          {'role': 'assistant', 'content': lastAssistantBlocks},
        ];
        return;
      }
      final results = stream
          ? lastStreamResults
          : [
              for (final item in executed)
                <String, dynamic>{
                  'type': 'tool_result',
                  'tool_use_id': item.call.id,
                  'content': (await ToolResultContent.read(
                    item.call.name,
                    item.content,
                    metadata: item.metadata,
                    toolCallId: item.call.id,
                    canImageInput: canImageInput,
                  )).claudeContent,
                },
            ];
      convo = [
        ...convo,
        {'role': 'assistant', 'content': lastAssistantBlocks},
        {'role': 'user', 'content': results},
      ];
    },
    finish: () => emitDone(
      ids: StreamChunkIds('finish'),
      finishReason: finishReason,
      usage: totalUsage,
      totalTokens: totalUsage?.totalTokens ?? 0,
    ),
    usageOf: () => totalUsage,
  );
}

/// Official Vertex hosts follow [location] (global, the `us` / `eu`
/// multi-regions, or a single region); a custom [ProviderConfig.baseUrl]
/// (tests, gateways) is used as the origin instead.
String vertexOrigin(ProviderConfig config, String loc) =>
    providerVertexOrigin(config, loc);
