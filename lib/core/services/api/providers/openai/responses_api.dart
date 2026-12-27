import '../../../network/inline_response.dart';
import '../../../network/provider_http_exception.dart';
import '../../../../models/image_context.dart';
import '../../request_token_estimate.dart';
import '../../../custom_request_merger.dart';
import '../../../../models/provider_oauth.dart';
import 'dart:async';
import 'dart:convert';
import '../../native_compaction_context.dart';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../../models/model_spec.dart';
import '../../../../models/token_usage.dart';
import '../../../../utils/token_estimator.dart';
import '../../../../providers/settings_provider.dart';
import '../../../../../utils/app_directories.dart';
import '../../../../../utils/sandbox_path_resolver.dart';
import '../../chat_api_helpers.dart';
import '../../response_speed.dart';
import '../../tool_result_content.dart';
import '../../generation/client_tool_guard.dart';
import '../../generation/tool_loop_runner.dart';
import '../../reasoning/reasoning_dialects.dart';
import '../../stream/sse_decode_loop.dart';
import '../../stream/sse_framing.dart';
import '../../stream/stream_chunk.dart';
import '../../stream/stream_chunk_emit.dart';
import '../../stream/stream_chunk_ids.dart';
import 'openai_tool_transcript.dart';
import 'openai_request_shaping.dart';
import 'responses_decoder.dart';
import 'responses_history.dart';
import 'responses_media.dart';
import 'responses_image_payload.dart';

export 'responses_decoder.dart' show isResponsesImageGenerationType;

List<Map<String, dynamic>> toResponsesToolsFormat(
  List<Map<String, dynamic>> tools,
) {
  return tools.map((tool) {
    // Keep non-function tools (e.g., web_search) unchanged
    if ((tool['type'] ?? '').toString() != 'function') {
      return Map<String, dynamic>.from(tool);
    }

    // If already flattened (no nested 'function'), return as-is
    if (tool['function'] is! Map) {
      return Map<String, dynamic>.from(tool);
    }

    final fn = Map<String, dynamic>.from(tool['function'] as Map);
    final out = <String, dynamic>{
      'type': 'function',
      if (fn['name'] != null) 'name': fn['name'],
      if (fn['description'] != null) 'description': fn['description'],
    };
    final params = fn['parameters'];
    if (params is Map<String, dynamic>) {
      // Ensure parameters stays as-is (schema)
      out['parameters'] = params;
    }
    // Preserve strict flag if present (either at tool-level or function-level)
    final strict = (tool['strict'] ?? fn['strict']);
    if (strict is bool) {
      out['strict'] = strict;
    }
    return out;
  }).toList();
}

List<Map<String, dynamic>> withResponsesFunctionCallItems(
  List<Map<String, dynamic>> outputItems,
  Iterable<EmitToolCall> calls,
) {
  final replayItems = <Map<String, dynamic>>[
    for (final item in outputItems) Map<String, dynamic>.from(item),
  ];
  final presentCallIds = replayItems
      .where((item) => item['type'] == 'function_call')
      .map((item) => (item['call_id'] ?? '').toString())
      .where((callId) => callId.isNotEmpty)
      .toSet();

  for (final call in calls) {
    final transcriptId = openaiTranscriptCallId(call);
    if (transcriptId.isEmpty || presentCallIds.contains(transcriptId)) continue;
    var argumentsJson = '{}';
    try {
      argumentsJson = jsonEncode(call.arguments);
    } catch (_) {}
    replayItems.add({
      'type': 'function_call',
      'call_id': transcriptId,
      'name': call.name,
      'arguments': argumentsJson,
    });
    presentCallIds.add(transcriptId);
  }

  return replayItems;
}

Future<({String uri, String mimeType})?> saveResponsesImageGeneration(
  String imageData, {
  String? outputFormat,
}) async {
  final normalizedFormat = (outputFormat ?? '').trim().toLowerCase();
  var mime = responsesImageMime(normalizedFormat);
  final imageBase64 = imageData.trim();
  var offset = 0;
  if (imageBase64.startsWith('data:')) {
    final commaIndex = imageBase64.indexOf(',');
    if (commaIndex < 0) return null;
    mime = mimeFromDataUrl(imageBase64);
    offset = commaIndex + 1;
  }
  final savedPath = await AppDirectories.saveBase64Image(
    mime,
    imageBase64,
    start: offset,
  );
  if (savedPath == null || savedPath.isEmpty) return null;
  return (uri: SandboxPathResolver.canonicalize(savedPath), mimeType: mime);
}

List<EmitToolCall> responsesCallsFromIndexMap(
  Map<int, Map<String, String>> byIndex,
) {
  final calls = <EmitToolCall>[];
  final sorted = byIndex.keys.toList()..sort();
  for (final idx in sorted) {
    final m = byIndex[idx]!;
    final vendorId = (m['call_id'] ?? '').toString().trim();
    final seriesId = (m['series_id'] ?? '').toString().trim();
    final id = seriesId.isNotEmpty
        ? seriesId
        : effectiveToolCallId(m['call_id'], 'call', idx);
    calls.add(
      emitToolCall(
        id: id,
        name: (m['name'] ?? '').toString(),
        arguments: requireToolArguments(m['args']),
        providerCallId: vendorId.isNotEmpty ? vendorId : null,
      ),
    );
  }
  return calls;
}

String responsesReasoningText(dynamic rawOutput) {
  if (rawOutput is! List) return '';

  final buffer = StringBuffer();
  for (final item in rawOutput) {
    if (item is! Map || item['type'] != 'reasoning') continue;
    final content = item['content'];
    if (content is String) {
      buffer.write(content);
      continue;
    }
    if (content is! List) continue;
    for (final part in content) {
      if (part is String) {
        buffer.write(part);
      } else if (part is Map &&
          (part['type'] == 'reasoning_text' || part['type'] == 'text')) {
        buffer.write((part['text'] ?? part['content'] ?? '').toString());
      }
    }
  }
  return buffer.toString();
}

List<EmitToolCall> responsesCallsFromOutput(List<Map<String, dynamic>> output) {
  return responsesCallsFromIndexMap({
    for (var i = 0; i < output.length; i++)
      if (output[i]['type'] == 'function_call')
        i: {
          'call_id': (output[i]['call_id'] ?? '').toString(),
          'name': (output[i]['name'] ?? '').toString(),
          'args': responsesToolArguments(output[i]),
        },
  });
}

Stream<StreamChunk> runOpenAIResponsesToolFollowUps({
  required ResponsesTurnRecorder recorder,
  required http.Client client,
  required ProviderConfig config,
  required String modelId,
  required String upstreamModelId,
  required Uri url,
  required ModelSpec spec,
  required List<Map<String, dynamic>> initialInput,
  required List<Map<String, dynamic>> firstOutputItems,
  required List<EmitToolCall> initialCalls,
  required List<Map<String, dynamic>> responsesToolsSpec,
  required String responsesInstructions,
  required List<dynamic>? responsesIncludeParam,
  required ToolCallHandler onToolCall,
  required Map<String, String>? extraHeaders,
  required Map<String, dynamic>? extraBody,
  required String? promptCacheKey,
  String? serviceTier,
  required double? temperature,
  required double? topP,
  required int? maxTokens,
  required ReasoningRequest reasoning,
  required TokenUsage? initialUsage,
  required int streamRound,
  required http.Request initialRequest,
  ResponsesMediaInput? media,
  required int approxCompletionBytes,
  bool stream = true,
  StreamRoundRunner? retryRound,
}) async* {
  var usage = initialUsage;
  String? finishReason;
  var lastRequest = initialRequest;
  var completionBytes = approxCompletionBytes;
  var round = streamRound;
  var currentInput = <Map<String, dynamic>>[];
  var outputItemsForAppend = firstOutputItems;
  var lastCalls = const <EmitToolCall>[];
  String? lastToolSignature;
  var consecutiveDupeCount = 0;

  final rounds = runClientToolFollowUps(
    initialCalls: initialCalls,
    onToolCall: onToolCall,
    emitCalls: !stream,
    append: (executed) async {
      currentInput = [
        ...currentInput,
        ...withResponsesFunctionCallItems(outputItemsForAppend, [
          for (final item in executed) item.call,
        ]),
        for (final item in executed)
          <String, dynamic>{
            'type': 'function_call_output',
            'call_id': openaiTranscriptCallId(item.call),
            'output': (await ToolResultContent.read(
              item.call.name,
              item.content,
              metadata: item.metadata,
              toolCallId: item.call.id,
              canImageInput: spec.input.contains(Modality.image),
            )).responsesOutput,
          },
      ];
    },
    sendFollowUp: () async* {
      usage = null;
      final body2 = <String, dynamic>{
        'model': upstreamModelId,
        'input': [
          ...initialInput,
          for (final item in currentInput)
            await expandResponsesImageFields(item),
        ],
        'stream': stream,
        if (responsesToolsSpec.isNotEmpty) 'tools': responsesToolsSpec,
        if (responsesToolsSpec.isNotEmpty) 'tool_choice': 'auto',
        if (responsesInstructions.isNotEmpty)
          'instructions': responsesInstructions,
        if (temperature != null) 'temperature': temperature,
        if (topP != null) 'top_p': topP,
        if (maxTokens != null) 'max_output_tokens': maxTokens,
        if (responsesIncludeParam != null) 'include': responsesIncludeParam,
      };
      applyOpenAIResolvedRequest(
        body2,
        config: config,
        spec: spec,
        reasoning: reasoning,
        protectResponsesMedia: media?.hasMedia == true,
        transport: ReasoningTransport.responses,
      );
      final extraCfg = customBody(config, modelId, assistantBody: extraBody);
      validateNativeCompactionOverrides(body2, extraCfg);
      CustomRequestMerger.applyBody(body2, extraCfg);
      applyServiceTier(body2, config, serviceTier);
      if (promptCacheKey != null) {
        body2.putIfAbsent('prompt_cache_key', () => promptCacheKey);
      }
      try {
        if (body2['tools'] is List) {
          final raw = (body2['tools'] as List).cast<dynamic>();
          body2['tools'] = toResponsesToolsFormat(
            raw.map((e) => (e as Map).cast<String, dynamic>()).toList(),
          );
        }
      } catch (_) {}

      final base = http.Request('POST', url);
      // A Files API ID belongs to the project that uploaded it. Do not
      // rotate credentials between tool calls referencing that same file.
      base.headers.addAll(
        media?.files?.used == true
            ? initialRequest.headers
            : customHeaders(
                config,
                modelId,
                baseHeaders: <String, String>{
                  'Authorization':
                      'Bearer ${apiKeyForRequest(config, modelId)}',
                  'Content-Type': 'application/json',
                  'Accept': stream ? 'text/event-stream' : 'application/json',
                },
                assistantHeaders: extraHeaders,
              ),
      );
      final (req2, grokTools) = await prepareOpenAIRequest(
        base,
        body2,
        config,
        media,
      );
      lastRequest = req2;
      final http.StreamedResponse resp2;
      try {
        resp2 = await client.send(req2);
        if (resp2.statusCode < 200 || resp2.statusCode >= 300) {
          final errorBody = await resp2.stream.bytesToString();
          throw ProviderHttpException(resp2, errorBody);
        }
      } on ImageContextBudgetException {
        rethrow;
      } on ProviderOAuthException {
        rethrow;
      } on HttpException {
        rethrow;
      } catch (e) {
        throw HttpException('Follow-up request failed: $e');
      }
      if (!stream) {
        final obj = await decodeInlineResponseJson(resp2.stream) as Map;
        final incomplete = checkInBandResponseError(obj, deferIncomplete: true);
        finishReason = responsesFinishReason(obj);
        for (final chunk
            in ResponsesStreamDecoder(
              sourceId: 'round-$round',
            ).decodeSearchResults(
              obj['response'] is Map ? obj['response'] as Map : obj,
            )) {
          yield chunk;
        }
        final output = obj['output'] ?? obj['response']?['output'];
        outputItemsForAppend = [
          if (output is List)
            for (final item in output.whereType<Map>())
              item.cast<String, dynamic>(),
        ];
        usage =
            openaiUsageFromObj({
              'usage': obj['usage'] ?? obj['response']?['usage'],
            }) ??
            usage;
        final text = StringBuffer();
        for (final item in outputItemsForAppend) {
          if (item['type'] == 'message' && item['content'] is List) {
            for (final part in (item['content'] as List).whereType<Map>()) {
              if (part['type'] == 'output_text' || part['type'] == 'text') {
                text.write(part['text'] ?? '');
              }
            }
          }
          if (isResponsesImageGenerationType(item['type'])) {
            final source = responsesImageGenerationSource(item);
            if (source.isNotEmpty) {
              final saved = isRemoteHttpUrl(source)
                  ? (
                      uri: source,
                      mimeType: mimeTypeFromImageUri(source) ?? 'image/png',
                    )
                  : await saveResponsesImageGeneration(
                      source,
                      outputFormat: item['output_format']?.toString(),
                    );
              if (saved != null) {
                yield* emitImages([saved], ids: StreamChunkIds('round-$round'));
              }
            }
          }
        }
        if (text.isEmpty) text.write(obj['output_text'] ?? '');
        completionBytes = utf8ByteLength(text.toString());
        yield* emitDelta(
          ids: StreamChunkIds('round-${round++}'),
          content: text.toString(),
          reasoning: responsesReasoningText(output),
          usage: usage,
        );
        if (incomplete != null) throw incomplete;
        lastCalls = responsesCallsFromOutput(outputItemsForAppend);
        outputItemsForAppend = await storeResponsesOutput(outputItemsForAppend);
      } else {
        final s2 = rethrowFollowUpStreamErrors(
          resp2.stream.transform(utf8.decoder),
        );
        final followUpDecoder = ResponsesStreamDecoder(
          grokTools: grokTools,
          initialUsage: usage,
          sourceId: 'round-${round++}',
        );
        await for (final chunk in decodeSseEvents(
          parseSseEventStrings(s2),
          followUpDecoder,
          accept: followUpDecoder.acceptForReplay,
          deferIncomplete: true,
        )) {
          yield chunk;
        }
        finishReason = followUpDecoder.finishReason;
        usage = followUpDecoder.usage ?? usage;
        completionBytes = followUpDecoder.completionSize.bytes;
        outputItemsForAppend = followUpDecoder.outputItems;
        // Match the first request: an EOF without a terminal event can
        // preserve finished output items but cannot authorize execution.
        lastCalls = followUpDecoder.completed
            ? responsesCallsFromIndexMap({
                for (final call in followUpDecoder.takeFunctionCalls())
                  call.index: call.toIndexFields(),
              })
            : const [];
      }
      yield recorder.record(
        withResponsesFunctionCallItems(outputItemsForAppend, lastCalls),
        lastCalls,
      );
      if (lastCalls.isEmpty) return;
      final currentSig = [
        for (final call in lastCalls)
          '${call.name}:${jsonEncode(call.arguments)}',
      ].join('|');
      if (currentSig == lastToolSignature) {
        consecutiveDupeCount += 1;
        if (consecutiveDupeCount >= 3) {
          lastCalls = const <EmitToolCall>[];
        }
      } else {
        lastToolSignature = currentSig;
        consecutiveDupeCount = 1;
      }
    },
    takeCallsAfterRound: () => lastCalls,
    finish: () async* {
      yield* emitDone(
        ids: StreamChunkIds('finish'),
        finishReason: finishReason,
        usage: usage,
        totalTokens:
            usage?.totalTokens ??
            await estimateSentRequestTotal(
              lastRequest.bodyBytes,
              ProviderKind.openai,
              completionBytes,
              projection: media?.tokenProjection,
            ),
      );
    },
    retryRound: retryRound,
    usageOf: () => usage,
  );
  final files = media?.files;
  yield* files == null || !files.used
      ? rounds
      : rounds.handleError((Object error) {
          files.discardRejected(error.toString());
          throw error;
        });
}
