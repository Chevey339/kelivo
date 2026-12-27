import '../../app_control/transcript.dart';
import '../../network/provider_http_exception.dart';
import '../../network/inline_response.dart';
import '../request_history_context.dart';
import '../request_image_context.dart';
import '../../../utils/provider_url.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../custom_request_merger.dart';
import '../../../models/token_usage.dart';
import '../../../providers/model_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../utils/multimodal_input_utils.dart';
import '../../../../utils/inline_image_file.dart';
import '../../../../utils/app_directories.dart';
import '../../../../utils/markdown_media_sanitizer.dart';
import '../../../../utils/mcp_structured_image.dart';
import '../../../../utils/sandbox_path_resolver.dart';
import '../builtin_tools.dart';
import '../chat_api_helpers.dart';
import '../native_input_attachments.dart';
import '../tool_result_content.dart';
import '../../model_spec/model_spec_resolver.dart';
import '../gemini_tool_config.dart';
import '../reasoning/reasoning_dialects.dart';
import '../generation/tool_loop_runner.dart';
import '../response_incomplete_exception.dart';
import '../stream/sse_framing.dart';
import '../stream/stream_chunk.dart';
import '../stream/stream_chunk_emit.dart';
import '../stream/stream_chunk_ids.dart';
import 'google/google_decoder.dart';

import 'google_gemini.dart';
import 'google_vertex.dart';

/// Builds the Gemini tools array, handling Gemini 3+ coexistence vs 2.x mutual exclusion.
///
/// Gemini 3+: built-in tools can coexist with functionDeclarations (MCP).
/// Gemini 2.x and below: codeExecution is exclusive; search/urlContext exclude MCP.
List<Map<String, dynamic>> _buildGeminiToolsArray({
  required Set<String> builtIns,
  required bool allowCoexistence,
  List<Map<String, dynamic>>? geminiTools,
}) {
  final toolsArr = <Map<String, dynamic>>[];
  final codeExecution = builtIns.contains(BuiltInToolNames.codeExecution);
  if (codeExecution) toolsArr.add({'codeExecution': {}});
  if (allowCoexistence || !codeExecution) {
    if (builtIns.contains(BuiltInToolNames.search)) {
      toolsArr.add({'googleSearch': {}});
    }
    if (builtIns.contains(BuiltInToolNames.urlContext)) {
      toolsArr.add({'urlContext': {}});
    }
  }
  if (geminiTools != null &&
      allowsGeminiFunctionDeclarations(
        builtIns,
        allowCoexistence: allowCoexistence,
      )) {
    toolsArr.addAll(geminiTools);
  }
  return toolsArr;
}

Map<String, dynamic>? _googleToolMetadata(Map<String, dynamic> message) {
  final metadata = message['metadata'];
  if (metadata is! Map) return null;
  final google = metadata['google'];
  if (google is! Map) return null;
  return google.cast<String, dynamic>();
}

Map<String, dynamic>? _googleFunctionCallPartFromToolCall(Map toolCall) {
  final metadata = toolCall['metadata'];
  if (metadata is Map) {
    final google = metadata['google'];
    if (google is Map) {
      final part = google['part'];
      if (part is Map && part['functionCall'] is Map) {
        // Mutable copy: callers may need to backfill a thought signature.
        return Map<String, dynamic>.from(part);
      }
    }
  }

  final fn = toolCall['function'];
  if (fn is! Map) return null;
  final name = (fn['name'] ?? '').toString();
  if (name.isEmpty) return null;
  Map<String, dynamic> args = const <String, dynamic>{};
  try {
    args = (jsonDecode((fn['arguments'] ?? '{}').toString()) as Map)
        .cast<String, dynamic>();
  } catch (_) {}
  final part = <String, dynamic>{
    'functionCall': {'name': name, 'args': args},
  };
  final id = (toolCall['id'] ?? '').toString();
  if (id.isNotEmpty) part['id'] = id;
  return part;
}

/// The thought signatures a history message carries: the stored artifact
/// under [multimodalInternalGeminiThoughtSignatureKey], or — for messages
/// saved before the artifact existed — the comment still embedded in its text.
GeminiSignatureMeta _geminiHistoryMeta(Map<String, dynamic> msg) {
  final fromText = extractGeminiThoughtMeta((msg['content'] ?? '').toString());
  return decodeGeminiThoughtSignature(
        msg[multimodalInternalGeminiThoughtSignatureKey],
        cleanedText: fromText.cleanedText,
      ) ??
      fromText;
}

/// A history message's text without any legacy signature comment.
String _geminiHistoryText(Map<String, dynamic> msg) =>
    extractGeminiThoughtMeta((msg['content'] ?? '').toString()).cleanedText;

/// Gemini 3 requires at least one functionCall part of a replayed model turn
/// to carry a thought signature (it signs only the first call of a parallel
/// batch); none at all fails the whole request with "Function call is missing
/// a thought_signature in functionCall parts".
/// When the original signature was not persisted (legacy history, non-streaming
/// responses), fall back to the documented placeholder so old conversations
/// keep working.
void _ensureGeminiFunctionCallThoughtSig(List<Map<String, dynamic>> parts) {
  for (final part in parts) {
    if (part['functionCall'] is! Map) continue;
    final hasSig =
        part.containsKey('thoughtSignature') ||
        part.containsKey('thought_signature');
    if (!hasSig) {
      part['thoughtSignature'] = geminiDummyThoughtSignature;
    }
    return; // One signed functionCall satisfies the check.
  }
}

Future<List<Map<String, dynamic>>> _googleFunctionResponsePartsFromToolMessage(
  Map<String, dynamic> message, {
  required bool canImageInput,
}) async {
  final google = _googleToolMetadata(message);
  final rawPart = google?['part'];
  final rawFunctionCall = rawPart is Map ? rawPart['functionCall'] : null;
  return _googleFunctionResponseParts(
    (message['name'] ?? '').toString(),
    (message['content'] ?? '').toString(),
    metadata: (message['metadata'] as Map?)?.cast<String, dynamic>(),
    canImageInput: canImageInput,
    id: rawFunctionCall is Map ? rawFunctionCall['id']?.toString() : null,
    toolCallId: message['tool_call_id']?.toString(),
  );
}

/// Gemini requires every call of a parallel batch to be answered in one user
/// turn, so a tool message following another joins its turn.
void _addGoogleFunctionResponseParts(
  List<Map<String, dynamic>> contents,
  List<Map<String, dynamic>> parts,
) {
  final last = contents.lastOrNull;
  final lastParts = last?['parts'];
  if (last?['role'] == 'user' &&
      lastParts is List<Map<String, dynamic>> &&
      lastParts.firstOrNull?['functionResponse'] != null) {
    lastParts.addAll(parts);
    return;
  }
  contents.add({'role': 'user', 'parts': parts});
}

/// The `functionResponse` part answering call [id], then the result's images.
Future<List<Map<String, dynamic>>> _googleFunctionResponseParts(
  String name,
  String content, {
  Map<String, dynamic>? metadata,
  required bool canImageInput,
  String? id,
  String? toolCallId,
}) async {
  final result = await ToolResultContent.read(
    name,
    content,
    metadata: metadata,
    toolCallId: toolCallId ?? id,
    canImageInput: canImageInput,
  );
  Map<String, dynamic> response;
  try {
    response = (jsonDecode(result.text) as Map).cast<String, dynamic>();
  } catch (_) {
    response = {'result': result.text};
  }
  return [
    {
      if (toolCallId != null) toolSourceKey: toolCallId,
      'functionResponse': {
        'name': name,
        'response': response,
        if (id != null && id.isNotEmpty) 'id': id,
      },
    },
    ...result.googleImageParts,
  ];
}

List<Map<String, dynamic>> _googleApiContents(
  List<Map<String, dynamic>> contents,
) {
  return [
    for (final content in contents)
      {
        ...content,
        if (content['parts'] is List)
          'parts': [
            for (final part in content['parts'] as List)
              if ((part is Map ? _googleApiPart(part) : part)
                  case final apiPart?)
                apiPart,
          ],
      },
  ];
}

Map<String, dynamic>? _googleApiPart(Map part) {
  final out = Map<String, dynamic>.from(part);
  out.remove('id');
  // Some relays emit unsigned empty text chunks but reject them on replay.
  // Keep signatures and any other part fields intact, even with empty text.
  if (out.length == 1 && out['text'] == '') return null;
  return out;
}

/// A function call can arrive after any number of inline image frames. Keep
/// their exact wire fragments for that possible follow-up without pinning
/// every frame in the model transcript while the round is streaming.
class _GoogleRoundImages {
  Directory? _directory;
  File? _file;
  RandomAccessFile? _writer;
  final _fragments = <({Map inline, int start, int end})>[];

  Future<void> store(Map<String, dynamic> part) async {
    final key = part['inlineData'] != null ? 'inlineData' : 'inline_data';
    final inline = part[key];
    if (inline is! Map || inline['data'] is! String) return;
    final data = inline['data'] as String;
    if (data.isEmpty) return;
    final dir = _directory ??= await Directory.systemTemp.createTemp(
      'kelivo-gemini-round-',
    );
    final file = _file ??= File.fromUri(dir.uri.resolve('parts'));
    final writer = _writer ??= await file.open(mode: FileMode.write);
    final start = _fragments.isEmpty ? 0 : _fragments.last.end;
    for (final block in inlineImageBlocks(data)) {
      await writer.writeString(block);
    }
    final metadata = Map<String, dynamic>.from(inline)..remove('data');
    part[key] = metadata;
    _fragments.add((
      inline: metadata,
      start: start,
      end: await writer.position(),
    ));
  }

  Future<void> restore() async {
    for (final fragment in _fragments) {
      fragment.inline['data'] = await _file!
          .openRead(fragment.start, fragment.end)
          .transform(utf8.decoder)
          .join();
    }
  }

  Future<void> close() async {
    try {
      await _writer?.close();
    } finally {
      await _directory?.delete(recursive: true);
    }
  }
}

Future<InlineImageFile> _downloadChatImage(
  http.Client client,
  ProviderConfig config,
  String uri,
  String mime,
  String modelId,
) async => writeImageBytes(
  downloadGoogleMedia(client, config, uri, modelId: modelId),
  await AppDirectories.getImagesDirectory(),
  AppDirectories.extFromMime(mime),
);

/// Gemini reports prompt-level blocks (safety filters etc.) in-band as
/// `promptFeedback.blockReason` on a frame without candidates; surface those
/// as a stream error instead of an empty "normal" completion.
void _throwIfGeminiPromptBlocked(String data) {
  if (!data.contains('blockReason')) return;
  Object? decoded;
  try {
    decoded = jsonDecode(data);
  } catch (_) {
    return;
  }
  if (decoded is! Map) return;
  final candidates = decoded['candidates'];
  if (candidates is List && candidates.isNotEmpty) return;
  final feedback = decoded['promptFeedback'];
  if (feedback is! Map) return;
  final reason = (feedback['blockReason'] ?? '').toString().trim();
  if (reason.isEmpty || reason == 'BLOCK_REASON_UNSPECIFIED') return;
  final message = (feedback['blockReasonMessage'] ?? '').toString().trim();
  throw HttpException(
    message.isEmpty
        ? 'Prompt blocked ($reason)'
        : 'Prompt blocked ($reason): $message',
  );
}

/// Output-side content filtering ends the candidate with one of these
/// `finishReason` values and then closes the stream like a regular
/// completion, so a mid-generation block would otherwise just look like a
/// short reply.
const Set<String> _geminiBlockedFinishReasons = {
  'SAFETY',
  'RECITATION',
  'BLOCKLIST',
  'PROHIBITED_CONTENT',
  'SPII',
  'IMAGE_SAFETY',
};

void _throwIfGeminiStreamCandidateFailed(String data) {
  if (!data.contains('finishReason')) return;
  Object? decoded;
  try {
    decoded = jsonDecode(data);
  } catch (_) {
    return;
  }
  if (decoded is! Map) return;
  final candidates = decoded['candidates'];
  if (candidates is! List) return;
  for (final cand in candidates) {
    if (cand is! Map) continue;
    _throwIfGeminiCandidateFailed(cand);
  }
}

/// Surfaces candidate-level filtering and malformed function calls as errors
/// instead of persisting an empty or truncated reply as a normal finish.
void _throwIfGeminiCandidateFailed(Map candidate) {
  final reason = (candidate['finishReason'] ?? '').toString().trim();
  final String summary;
  if (reason == 'MALFORMED_FUNCTION_CALL') {
    summary = 'Gemini function call failed ($reason)';
  } else if (_geminiBlockedFinishReasons.contains(reason)) {
    summary = 'Response blocked ($reason)';
  } else {
    return;
  }
  final message = (candidate['finishMessage'] ?? '').toString().trim();
  throw HttpException(message.isEmpty ? summary : '$summary: $message');
}

Stream<StreamChunk> sendGoogleStream(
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
}) async* {
  // Check for Vertex AI Claude models (prefix "claude-")
  // If it's a Claude model on Vertex, route to special handling
  if (config.isVertexClaude(modelId)) {
    yield* sendGoogleVertexClaudeStream(
      client: client,
      config: config,
      modelId: modelId,
      messages: messages,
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
    return;
  }

  final upstreamModelId = apiModelId(config, modelId);
  RequestHistoryContext.current?.format = HistoryWireFormat.google;
  final bool mixedBuiltInAndFunctionTools =
      supportsMixedBuiltInAndFunctionTools(upstreamModelId);
  final builtIns = builtInTools(config, modelId);
  final enableYoutube = builtIns.contains(BuiltInToolNames.youtube);
  // Effective model features (includes user overrides)
  final effective = ModelSpecResolver.instance.spec(config, modelId);
  final bool persistGeminiThoughtSigs =
      effective.reasoning.replay != ReasoningReplayPolicy.none;
  final wantsImageOutput = effective.output.contains(Modality.image);
  final lastUserIndex = lastUserInputIndex(messages);
  // Non-streaming path: use generateContent
  if (!stream) {
    final isVertex = config.vertexAI == true;
    final url = resolveRequestUrl(
      config,
      modelId: upstreamModelId,
      stream: false,
    );

    // Extract system messages into systemInstruction (Google Gemini API best practice)
    String systemPrompt = '';
    final contents = <Map<String, dynamic>>[];
    for (int i = 0; i < messages.length; i++) {
      final msg = messages[i];
      final sourceStart = contents.length;
      try {
        final roleRaw = (msg['role'] ?? 'user').toString();
        if (roleRaw == 'system') {
          final s = (msg['content'] ?? '').toString();
          if (s.isNotEmpty) {
            systemPrompt = systemPrompt.isEmpty ? s : '$systemPrompt\n\n$s';
          }
          continue;
        }
        final role = roleRaw == 'assistant' ? 'model' : 'user';
        if (roleRaw == 'tool') {
          _addGoogleFunctionResponseParts(
            contents,
            await _googleFunctionResponsePartsFromToolMessage(
              msg,
              canImageInput: effective.input.contains(Modality.image),
            ),
          );
          continue;
        }
        if (roleRaw == 'assistant' && msg['tool_calls'] is List) {
          final parts = <Map<String, dynamic>>[];
          final raw = _geminiHistoryText(msg);
          if (raw.trim().isNotEmpty && raw.trim() != '\n\n') {
            parts.add({'text': raw});
          }
          for (final tc in msg['tool_calls'] as List) {
            if (tc is! Map) continue;
            final part = _googleFunctionCallPartFromToolCall(tc);
            if (part != null) parts.add(part);
          }
          if (persistGeminiThoughtSigs) {
            _ensureGeminiFunctionCallThoughtSig(parts);
          }
          if (parts.isNotEmpty) contents.add({'role': 'model', 'parts': parts});
          continue;
        }
        final isLast = i == lastUserIndex;
        final parts = <Map<String, dynamic>>[];
        parts.addAll(
          await NativeInputAttachments(
            config: config,
            spec: effective,
            protocol: NativeInputProtocol.gemini,
          ).build(msg, userPaths: isLast ? userImagePaths : null),
        );
        final meta = _geminiHistoryMeta(msg);
        final raw = meta.cleanedText;
        final seenSources = <String>{};
        String normalizeSrc(String src) => SandboxPathResolver.dedupeKey(src);

        // Semantic media detection only - custom attachment markers are not
        // recognized. Attachments arrive via structured media-path keys /
        // userImagePaths, plus Markdown ![](...).
        final hasMarkdownImages = shouldParseMarkdownImages(
          raw,
          skipImageParsing: skipImageParsing,
        );
        final internalMediaRefs = parseInternalMediaRefs(
          msg[multimodalInternalMediaPathsKey],
        );
        // Consume injected media refs for user and assistant history turns.
        final hasInternalMedia = internalMediaRefs.isNotEmpty;
        final hasAttachedImages =
            isLast && role == 'user' && (userImagePaths?.isNotEmpty == true);
        if (hasMarkdownImages || hasAttachedImages || hasInternalMedia) {
          final parsed = await parseTextAndImages(
            raw,
            literalText: internalLiteralText(msg),
            imageReferences: internalImageReferences(msg),
            // Gemini API 目前无法直接拉取远程 http(s) 图片
            allowRemoteImages: false,
            allowLocalImages: true,
            keepRemoteMarkdownText: true,
            skipImageParsing: skipImageParsing,
          );
          if (parsed.text.isNotEmpty) parts.add({'text': parsed.text});
          for (final ref in parsed.images) {
            final normalized = normalizeSrc(ref.src);
            if (!seenSources.add(normalized)) continue;
            if (ref.kind == 'data') {
              final mime = mimeFromDataUrl(ref.src);
              final idx = ref.src.indexOf('base64,');
              if (idx > 0) {
                final b64 = ref.src.substring(idx + 7);
                parts.add({
                  'inlineData': {'mimeType': mime, 'data': b64},
                });
              } else {
                parts.add({'text': ref.src});
              }
            } else if (ref.kind == 'path') {
              final mime = mimeFromPath(ref.src);
              final b64 = await tryEncodeBase64File(ref.src, withPrefix: false);
              if (b64 == null) continue;
              parts.add({
                'inlineData': {'mimeType': mime, 'data': b64},
              });
            } else {
              parts.add({'text': '(image) ${ref.src}'});
            }
          }
          final supplementalRefs = supplementalMediaRefs(
            internalRaw: msg[multimodalInternalMediaPathsKey],
            userPaths: userImagePaths,
            includeUserPaths: hasAttachedImages,
          );
          if (supplementalRefs.isNotEmpty) {
            for (final mediaRef in supplementalRefs) {
              final p = mediaRef.uri;
              final inputMime = mimeForInternalMediaRef(mediaRef);
              if (role == 'user' &&
                  (isAudioMime(inputMime) ||
                      isVideoMime(inputMime) ||
                      isPdfMime(inputMime))) {
                continue;
              }
              final normalized = normalizeSrc(p);
              if (!seenSources.add(normalized)) continue;
              if (p.startsWith('data:')) {
                final mime = mimeForInternalMediaRef(mediaRef);
                final idx = p.indexOf('base64,');
                if (idx > 0) {
                  final b64 = p.substring(idx + 7);
                  parts.add({
                    'inlineData': {'mimeType': mime, 'data': b64},
                  });
                }
              } else if (!(p.startsWith('http://') ||
                  p.startsWith('https://'))) {
                final mime = mimeForInternalMediaRef(mediaRef);
                final b64 = await tryEncodeBase64File(p, withPrefix: false);
                if (b64 == null) continue;
                parts.add({
                  'inlineData': {'mimeType': mime, 'data': b64},
                });
              } else {
                parts.add({'text': '(image) $p'});
              }
            }
          }
        } else {
          if (raw.isNotEmpty) parts.add({'text': raw});
        }
        // YouTube URL ingestion as fileData parts (Gemini official API)
        // Only inject on the last user message of this request.
        if (role == 'user' && isLast && enableYoutube) {
          final urls = extractYouTubeUrls(raw);
          for (final u in urls) {
            // Vertex AI requires mimeType for fileData
            if (isVertex) {
              parts.add({
                'fileData': {'fileUri': u, 'mimeType': 'video/*'},
              });
            } else {
              parts.add({
                'fileData': {'fileUri': u},
              });
            }
          }
        }
        if (role == 'model') {
          applyGeminiThoughtSignatures(
            meta,
            parts,
            attachDummyWhenMissing: persistGeminiThoughtSigs,
          );
        }
        contents.add({'role': role, 'parts': parts});
      } finally {
        RequestHistoryContext.mark(msg, contents.skip(sourceStart));
      }
    }

    // Map OpenAI-style tools to Gemini functionDeclarations (MCP)
    List<Map<String, dynamic>>? geminiTools;
    if (tools != null && tools.isNotEmpty) {
      final decls = <Map<String, dynamic>>[];
      for (final t in tools) {
        final fn = (t['function'] as Map<String, dynamic>?);
        if (fn == null) continue;
        final name = (fn['name'] ?? '').toString();
        if (name.isEmpty) continue;
        final desc = (fn['description'] ?? '').toString();
        final params = (fn['parameters'] as Map?)?.cast<String, dynamic>();
        final d = <String, dynamic>{
          'name': name,
          if (desc.isNotEmpty) 'description': desc,
        };
        if (params != null) {
          d['parameters'] = cleanSchemaForGemini(
            params,
            stringEnumOnly: true,
            vertexAI: isVertex,
          );
        }
        decls.add(d);
      }
      if (decls.isNotEmpty) {
        geminiTools = [
          {'functionDeclarations': decls},
        ];
      }
    }

    final requestHeaders = <String, String>{'Content-Type': 'application/json'};
    if (isVertex) {
      final token = await maybeVertexAccessToken(config, modelId: modelId);
      if (token != null) requestHeaders['Authorization'] = 'Bearer $token';
      final proj = (config.projectId ?? '').trim();
      if (proj.isNotEmpty) {
        requestHeaders['X-Goog-User-Project'] = proj;
      }
    } else {
      final apiKey = apiKeyForRequest(config, modelId);
      if (apiKey.isNotEmpty) {
        requestHeaders['x-goog-api-key'] = apiKey;
      }
    }
    final headers = customHeaders(
      config,
      modelId,
      baseHeaders: requestHeaders,
      assistantHeaders: extraHeaders,
    );

    final toolsArr = _buildGeminiToolsArray(
      builtIns: builtIns,
      allowCoexistence: mixedBuiltInAndFunctionTools,
      geminiTools: geminiTools,
    );
    final geminiToolConfig = buildGeminiToolConfig(
      tools: toolsArr,
      allowServerSideToolInvocations: mixedBuiltInAndFunctionTools && !isVertex,
    );

    final generationConfig = <String, dynamic>{
      if (maxTokens ?? effective.maxOutput case final resolvedMaxTokens?)
        'maxOutputTokens': resolvedMaxTokens,
      if (temperature != null) 'temperature': temperature,
      if (topP != null) 'topP': topP,
      if (wantsImageOutput) 'responseModalities': ['TEXT', 'IMAGE'],
    };

    Map<String, dynamic> baseBody = {
      'contents': contents,
      if (systemPrompt.isNotEmpty)
        'systemInstruction': {
          'parts': [
            {'text': systemPrompt},
          ],
        },
      if (generationConfig.isNotEmpty) 'generationConfig': generationConfig,
      if (toolsArr.isNotEmpty) 'tools': toolsArr,
      if (geminiToolConfig != null) 'toolConfig': geminiToolConfig,
    };
    final spec = effective;
    applyReasoning(
      baseBody,
      spec,
      reasoning,
      transport: ReasoningTransport.geminiGenerateContent,
    );
    final resolution = resolveReasoning(spec, reasoning);
    applySamplingPolicy(
      baseBody,
      spec,
      resolution,
      transport: ReasoningTransport.geminiGenerateContent,
    );
    // Custom body keys win over the reasoning dialect.
    final extraG = customBody(config, modelId, assistantBody: extraBody);
    CustomRequestMerger.applyBody(baseBody, extraG);

    TokenUsage? totalUsage;
    String? finishReason;
    List<Map<String, dynamic>> currentContents =
        List<Map<String, dynamic>>.from(contents);
    var pendingCalls = <EmitToolCall>[];
    var lastParts = <dynamic>[];
    var lastFunctionCallParts = <dynamic>[];

    yield* runProviderToolRounds(
      retryRound: retryRound,
      sendRound: () async* {
        totalUsage = null;
        finishReason = null;
        pendingCalls = [];
        lastParts = [];
        lastFunctionCallParts = [];
        final req = http.Request('POST', Uri.parse(url));
        req.headers.addAll(headers);
        final body = Map<String, dynamic>.from(baseBody);
        body['contents'] = _googleApiContents(currentContents);
        req.body = await RequestImageContext.encodeBody(body);
        final resp = await client.send(req);
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          final errorBody = await resp.stream.bytesToString();
          throw ProviderHttpException(resp, errorBody);
        }
        final obj =
            await decodeInlineResponseJson(resp.stream) as Map<String, dynamic>;
        try {
          final u = (obj['usageMetadata'] as Map?)?.cast<String, dynamic>();
          if (u != null) {
            final next = googleUsageFromMetadata(u);
            if (next.hasReportedTokens) totalUsage = next.asSnapshot();
          }
        } catch (_) {}
        final candidates = (obj['candidates'] as List?) ?? const <dynamic>[];
        if (candidates.isEmpty) return;
        final cand = (candidates.first as Map).cast<String, dynamic>();
        _throwIfGeminiCandidateFailed(cand);
        finishReason = cand['finishReason']?.toString();
        final parts = (cand['content']?['parts'] as List?) ?? const <dynamic>[];
        final functionCallParts = parts
            .where((e) => e is Map && e.containsKey('functionCall'))
            .toList();
        lastParts = parts;
        lastFunctionCallParts = functionCallParts;
        final ids = StreamChunkIds('round-${currentContents.length}');
        // Provider-hosted code execution stays on ServerTool*, not ToolCallResult.
        var codeExecIdx = 0;
        for (final p in parts) {
          if (p is! Map) continue;
          final ec = p['executableCode'] ?? p['executable_code'];
          if (ec is Map) {
            final lang = (ec['language'] ?? '').toString().toLowerCase();
            final code = (ec['code'] ?? '').toString();
            if (code.isNotEmpty) {
              final ceId = ids.indexed('code_exec', codeExecIdx);
              codeExecIdx++;
              yield ToolCallStart(id: ceId, toolName: 'code_execution');
              yield ToolCallDelta(
                id: ceId,
                inputDelta: jsonEncode({'language': lang, 'code': code}),
              );
              yield ToolCallEnd(ceId);
            }
          }
          final cr = p['codeExecutionResult'] ?? p['code_execution_result'];
          if (cr is Map) {
            final outcome = (cr['outcome'] ?? '').toString();
            final output = (cr['output'] ?? '').toString();
            final resultId = ids.indexed(
              'code_exec',
              codeExecIdx > 0 ? codeExecIdx - 1 : 0,
            );
            yield ServerToolStart(id: resultId, toolName: 'code_execution');
            yield ServerToolEnd(
              id: resultId,
              output: output.isEmpty ? outcome : output,
            );
          }
        }
        final buf = StringBuffer();
        final reasoningBuf = StringBuffer();
        var segmentIds = ids;
        Stream<StreamChunk> flushText({bool finalSegment = false}) async* {
          if (buf.isNotEmpty || reasoningBuf.isNotEmpty) {
            yield* emitDelta(
              ids: segmentIds,
              content: buf.toString(),
              reasoning: reasoningBuf.toString(),
              usage: finalSegment ? totalUsage : null,
              totalTokens: finalSegment ? totalUsage?.totalTokens ?? 0 : 0,
            );
            buf.clear();
            reasoningBuf.clear();
          }
        }

        for (final p in parts) {
          if (p is! Map) continue;
          final text = p['text'];
          if (text is String && text.isNotEmpty) {
            (p['thought'] == true ? reasoningBuf : buf).write(text);
          }
          final inline = p['inlineData'] ?? p['inline_data'];
          final remote = p['fileData'] ?? p['file_data'];
          final media = inline ?? remote;
          if (media is Map && p['thought'] != true) {
            final mime = (media['mimeType'] ?? media['mime_type'] ?? '')
                .toString();
            if (mime.startsWith('image/')) {
              InlineImageFile? image;
              if (inline is Map && inline['data'] is String) {
                image = await AppDirectories.storeInlineImage(
                  Stream.fromIterable(
                    inlineImageBlocks(inline['data'] as String),
                  ),
                  mime,
                );
              } else if (remote is Map) {
                final uri =
                    remote['fileUri'] ?? remote['file_uri'] ?? remote['uri'];
                if (uri is String && RequestImageContext.isRemoteHttpUrl(uri)) {
                  image = await _downloadChatImage(
                    client,
                    config,
                    uri,
                    mime,
                    modelId,
                  );
                }
              }
              if (image != null) {
                yield* flushText();
                yield* emitImages([(uri: image.uri, mimeType: mime)], ids: ids);
                segmentIds = StreamChunkIds(ids.next('after-image'));
              }
            }
          }
        }
        yield* flushText(finalSegment: true);
        if (functionCallParts.isNotEmpty && onToolCall != null) {
          pendingCalls = [
            for (var idx = 0; idx < functionCallParts.length; idx++)
              () {
                final fc = functionCallParts[idx] as Map;
                final call = (fc['functionCall'] as Map)
                    .cast<String, dynamic>();
                return emitToolCall(
                  id: effectiveToolCallId(call['id'], 'fn', idx),
                  name: (call['name'] ?? '').toString(),
                  arguments:
                      googleFunctionArguments(call, finishReason) ??
                      (throw ToolCallInterruption.invalidArguments()),
                  metadata: AppControlTranscript.googleMetadata(
                    fc.cast<String, dynamic>(),
                  ),
                );
              }(),
          ];
          return;
        }
        if (persistGeminiThoughtSigs) {
          final signature = collectGeminiThoughtSignatureFromParts(parts);
          if (signature.isNotEmpty) {
            yield ProviderArtifact(
              kind: geminiThoughtSignatureArtifactKind,
              payload: signature,
            );
          }
        }
      },
      takeCalls: () => pendingCalls,
      continueWithoutCalls: () => false,
      executeAfterRound: true,
      emitCalls: true,
      onToolCall: onToolCall,
      append: (executed) async {
        final responseParts = <Map<String, dynamic>>[];
        for (var i = 0; i < executed.length; i++) {
          final item = executed[i];
          final call = (lastFunctionCallParts[i] as Map)['functionCall'] as Map;
          responseParts.addAll(
            await _googleFunctionResponseParts(
              item.call.name,
              item.content,
              metadata: item.metadata,
              toolCallId: item.call.id,
              id: call['id']?.toString(),
              canImageInput: effective.input.contains(Modality.image),
            ),
          );
        }
        currentContents = [
          ...currentContents,
          {'role': 'model', 'parts': lastParts},
          {'role': 'user', 'parts': responseParts},
        ];
      },
      finish: () => emitFinish(
        ids: StreamChunkIds('finish'),
        finishReason: finishReason,
        usage: totalUsage,
        totalTokens: totalUsage?.totalTokens ?? 0,
      ),
      usageOf: () => totalUsage,
    );
    return;
  }

  // Implement SSE streaming via :streamGenerateContent with alt=sse
  // Build endpoint per Vertex vs Gemini
  final baseUrl = resolveRequestUrl(config, modelId: upstreamModelId);

  // Build query with alt=sse
  final uriBase = Uri.parse(baseUrl);
  final qp = Map<String, String>.from(uriBase.queryParameters);
  qp['alt'] = 'sse';
  final uri = uriBase.replace(queryParameters: qp);
  final isVertex = config.vertexAI == true;

  // Extract system messages into systemInstruction (Google Gemini API best practice)
  String systemPrompt = '';
  final contents = <Map<String, dynamic>>[];
  for (int i = 0; i < messages.length; i++) {
    final msg = messages[i];
    final sourceStart = contents.length;
    try {
      final roleRaw = (msg['role'] ?? 'user').toString();
      if (roleRaw == 'system') {
        final s = (msg['content'] ?? '').toString();
        if (s.isNotEmpty) {
          systemPrompt = systemPrompt.isEmpty ? s : '$systemPrompt\n\n$s';
        }
        continue;
      }
      final role = roleRaw == 'assistant' ? 'model' : 'user';
      if (roleRaw == 'tool') {
        _addGoogleFunctionResponseParts(
          contents,
          await _googleFunctionResponsePartsFromToolMessage(
            msg,
            canImageInput: effective.input.contains(Modality.image),
          ),
        );
        continue;
      }
      if (roleRaw == 'assistant' && msg['tool_calls'] is List) {
        final parts = <Map<String, dynamic>>[];
        final raw = _geminiHistoryText(msg);
        if (raw.trim().isNotEmpty && raw.trim() != '\n\n') {
          parts.add({'text': raw});
        }
        for (final tc in msg['tool_calls'] as List) {
          if (tc is! Map) continue;
          final part = _googleFunctionCallPartFromToolCall(tc);
          if (part != null) parts.add(part);
        }
        if (persistGeminiThoughtSigs) {
          _ensureGeminiFunctionCallThoughtSig(parts);
        }
        if (parts.isNotEmpty) contents.add({'role': 'model', 'parts': parts});
        continue;
      }
      final isLast = i == lastUserIndex;
      final parts = <Map<String, dynamic>>[];
      parts.addAll(
        await NativeInputAttachments(
          config: config,
          spec: effective,
          protocol: NativeInputProtocol.gemini,
        ).build(msg, userPaths: isLast ? userImagePaths : null),
      );
      final meta = _geminiHistoryMeta(msg);
      final raw = meta.cleanedText;
      final seenSources = <String>{};
      String normalizeSrc(String src) => SandboxPathResolver.dedupeKey(src);

      // Only parse images if there are images to process.
      // Semantic media detection only - custom attachment markers are not
      // recognized. Attachments arrive via structured media-path keys /
      // userImagePaths, plus Markdown ![](...).
      final hasMarkdownImages = shouldParseMarkdownImages(
        raw,
        skipImageParsing: skipImageParsing,
      );
      final internalMediaRefs = parseInternalMediaRefs(
        msg[multimodalInternalMediaPathsKey],
      );
      // Consume injected media refs for user and assistant history turns.
      final hasInternalMedia = internalMediaRefs.isNotEmpty;
      final hasAttachedImages =
          isLast && role == 'user' && (userImagePaths?.isNotEmpty == true);

      if (hasMarkdownImages || hasAttachedImages || hasInternalMedia) {
        final parsed = await parseTextAndImages(
          raw,
          literalText: internalLiteralText(msg),
          imageReferences: internalImageReferences(msg),
          // Gemini API 目前无法直接拉取远程 http(s) 图片
          allowRemoteImages: false,
          allowLocalImages: true,
          keepRemoteMarkdownText: true,
          skipImageParsing: skipImageParsing,
        );
        if (parsed.text.isNotEmpty) parts.add({'text': parsed.text});
        // Images extracted from this message's text
        for (final ref in parsed.images) {
          final normalized = normalizeSrc(ref.src);
          if (!seenSources.add(normalized)) continue;
          if (ref.kind == 'data') {
            final mime = mimeFromDataUrl(ref.src);
            final idx = ref.src.indexOf('base64,');
            if (idx > 0) {
              final b64 = ref.src.substring(idx + 7);
              parts.add({
                'inlineData': {'mimeType': mime, 'data': b64},
              });
            } else {
              // If malformed data URL, include as plain text fallback
              parts.add({'text': ref.src});
            }
          } else if (ref.kind == 'path') {
            final mime = mimeFromPath(ref.src);
            final b64 = await tryEncodeBase64File(ref.src, withPrefix: false);
            if (b64 == null) continue;
            parts.add({
              'inlineData': {'mimeType': mime, 'data': b64},
            });
          } else {
            // Remote URL: Gemini official API doesn't fetch http(s) here; keep short reference
            parts.add({'text': '(image) ${ref.src}'});
          }
        }
        final supplementalRefs = supplementalMediaRefs(
          internalRaw: msg[multimodalInternalMediaPathsKey],
          userPaths: userImagePaths,
          includeUserPaths: hasAttachedImages,
        );
        if (supplementalRefs.isNotEmpty) {
          for (final mediaRef in supplementalRefs) {
            final p = mediaRef.uri;
            final inputMime = mimeForInternalMediaRef(mediaRef);
            if (role == 'user' &&
                (isAudioMime(inputMime) ||
                    isVideoMime(inputMime) ||
                    isPdfMime(inputMime))) {
              continue;
            }
            final normalized = normalizeSrc(p);
            if (!seenSources.add(normalized)) continue;
            if (p.startsWith('data:')) {
              final mime = mimeForInternalMediaRef(mediaRef);
              final idx = p.indexOf('base64,');
              if (idx > 0) {
                final b64 = p.substring(idx + 7);
                parts.add({
                  'inlineData': {'mimeType': mime, 'data': b64},
                });
              }
            } else if (!(p.startsWith('http://') || p.startsWith('https://'))) {
              final mime = mimeForInternalMediaRef(mediaRef);
              final b64 = await tryEncodeBase64File(p, withPrefix: false);
              if (b64 == null) continue;
              parts.add({
                'inlineData': {'mimeType': mime, 'data': b64},
              });
            } else {
              // http url fallback reference text
              parts.add({'text': '(image) $p'});
            }
          }
        }
      } else {
        // No images, use simple text content
        if (raw.isNotEmpty) parts.add({'text': raw});
      }
      // YouTube URL ingestion as fileData parts (Gemini official API)
      // Only inject on the last user message of this request.
      if (role == 'user' && isLast && enableYoutube) {
        final urls = extractYouTubeUrls(raw);
        for (final u in urls) {
          // Vertex AI requires mimeType for fileData
          if (isVertex) {
            parts.add({
              'fileData': {'fileUri': u, 'mimeType': 'video/*'},
            });
          } else {
            parts.add({
              'fileData': {'fileUri': u},
            });
          }
        }
      }
      if (role == 'model') {
        applyGeminiThoughtSignatures(
          meta,
          parts,
          attachDummyWhenMissing: persistGeminiThoughtSigs,
        );
      }
      contents.add({'role': role, 'parts': parts});
    } finally {
      RequestHistoryContext.mark(msg, contents.skip(sourceStart));
    }
  }

  bool expectImage = wantsImageOutput;
  bool receivedImage = false;

  // Map OpenAI-style tools to Gemini functionDeclarations (MCP)
  List<Map<String, dynamic>>? geminiTools;
  if (tools != null && tools.isNotEmpty) {
    final decls = <Map<String, dynamic>>[];
    for (final t in tools) {
      final fn = (t['function'] as Map<String, dynamic>?);
      if (fn == null) continue;
      final name = (fn['name'] ?? '').toString();
      if (name.isEmpty) continue;
      final desc = (fn['description'] ?? '').toString();
      final params = (fn['parameters'] as Map?)?.cast<String, dynamic>();
      final d = <String, dynamic>{
        'name': name,
        if (desc.isNotEmpty) 'description': desc,
      };
      if (params != null) {
        // Google Gemini requires strict JSON Schema compliance
        // Fix array properties that are missing 'items' field
        final cleanedParams = cleanSchemaForGemini(
          params,
          stringEnumOnly: true,
          vertexAI: isVertex,
        );
        d['parameters'] = cleanedParams;
      }
      decls.add(d);
    }
    if (decls.isNotEmpty) {
      geminiTools = [
        {'functionDeclarations': decls},
      ];
    }
  }
  final toolsArr = _buildGeminiToolsArray(
    builtIns: builtIns,
    allowCoexistence: mixedBuiltInAndFunctionTools,
    geminiTools: geminiTools,
  );
  final geminiToolConfig = buildGeminiToolConfig(
    tools: toolsArr,
    allowServerSideToolInvocations: mixedBuiltInAndFunctionTools && !isVertex,
  );

  // Maintain a rolling conversation for multi-round tool calls
  List<Map<String, dynamic>> convo = List<Map<String, dynamic>>.from(contents);
  TokenUsage? usage;
  String? finishReason;
  int totalTokens = 0;

  // Accumulate built-in search citations across stream rounds
  final List<Map<String, dynamic>> builtinCitations = <Map<String, dynamic>>[];
  int malformedResponseRetryCount = 0;
  var streamRound = 0;
  var lastRoundCalls = <GoogleFunctionCall>[];
  var lastRoundModelParts = <dynamic>[];
  var retryMalformed = false;

  yield* runProviderToolRounds(
    retryRound: retryRound,
    sendRound: () async* {
      usage = null;
      totalTokens = 0;
      lastRoundCalls = [];
      lastRoundModelParts = [];
      retryMalformed = false;
      final gen = <String, dynamic>{
        if (temperature != null) 'temperature': temperature,
        if (topP != null) 'topP': topP,
        if (maxTokens ?? effective.maxOutput case final resolvedMaxTokens?)
          'maxOutputTokens': resolvedMaxTokens,
        if (wantsImageOutput) 'responseModalities': ['TEXT', 'IMAGE'],
      };
      final body = <String, dynamic>{
        'contents': convo,
        if (systemPrompt.isNotEmpty)
          'systemInstruction': {
            'parts': [
              {'text': systemPrompt},
            ],
          },
        if (gen.isNotEmpty) 'generationConfig': gen,
        if (toolsArr.isNotEmpty) 'tools': toolsArr,
        if (geminiToolConfig != null) 'toolConfig': geminiToolConfig,
      };

      final request = http.Request('POST', uri);
      final requestHeaders = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'text/event-stream',
      };
      if (config.vertexAI == true) {
        final token = await maybeVertexAccessToken(config, modelId: modelId);
        if (token != null && token.isNotEmpty) {
          requestHeaders['Authorization'] = 'Bearer $token';
        }
        final proj = (config.projectId ?? '').trim();
        if (proj.isNotEmpty) requestHeaders['X-Goog-User-Project'] = proj;
      } else {
        final apiKey = apiKeyForRequest(config, modelId);
        if (apiKey.isNotEmpty) {
          requestHeaders['x-goog-api-key'] = apiKey;
        }
      }
      final headers = customHeaders(
        config,
        modelId,
        baseHeaders: requestHeaders,
        assistantHeaders: extraHeaders,
      );
      request.headers.addAll(headers);
      final spec = effective;
      applyReasoning(
        body,
        spec,
        reasoning,
        transport: ReasoningTransport.geminiGenerateContent,
      );
      final resolution = resolveReasoning(spec, reasoning);
      applySamplingPolicy(
        body,
        spec,
        resolution,
        transport: ReasoningTransport.geminiGenerateContent,
      );
      // Custom body keys win over the reasoning dialect.
      final extra = customBody(config, modelId, assistantBody: extraBody);
      CustomRequestMerger.applyBody(body, extra);
      body['contents'] = _googleApiContents(convo);
      request.body = await RequestImageContext.encodeBody(body);

      final resp = await client.send(request);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        final errorBody = await resp.stream.bytesToString();
        throw ProviderHttpException(resp, errorBody);
      }

      final sse = resp.stream.transform(utf8.decoder);
      final sourceId = 'round-${streamRound++}';
      final decoder = GoogleStreamDecoder(
        persistThoughtSigs: persistGeminiThoughtSigs,
        expectImage: expectImage,
        receivedImage: receivedImage,
        initialUsage: usage,
        citations: builtinCitations,
        sourceId: sourceId,
      );
      Future<String> sanitizeTextIfNeeded(String input) async {
        if (input.isEmpty) return input;
        if (input.contains('data:image') && input.contains('base64,')) {
          try {
            return await MarkdownMediaSanitizer.replaceInlineBase64Images(
              input,
            );
          } catch (_) {
            return input;
          }
        }
        return input;
      }

      // Tools run alongside the stream, look-only ones together.
      final toolRound = onToolCall == null ? null : ClientToolRound(onToolCall);
      final startedCallIds = <String>{};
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
              decoder.functionCallById(item.call.id)!.result = ClientToolResult(
                (resultChunk.output ?? '').toString(),
                metadata: resultChunk.metadata,
              );
            }
            yield resultChunk;
          }
        }
      }

      final roundImages = _GoogleRoundImages();
      try {
        final events = parseSseEventStrings(sse);
        await for (final event in toolRound?.alongside(events) ?? events) {
          if (event == null) {
            // A tool finished while the server had nothing to say.
            yield* reportToolResults(toolRound!.takeFinished());
            continue;
          }
          final data = event.data;
          if (data.isEmpty) continue;
          // Gemini can deliver {"error":{code,message,status}}, a prompt-level
          // block, or a candidate-level failure in-band on a 2xx
          // stream; raise before the malformed-chunk guard below can swallow it.
          throwIfInBandStreamError(data);
          _throwIfGeminiPromptBlocked(data);
          _throwIfGeminiStreamCandidateFailed(data);
          final start = decoder.roundModelParts.length;
          final decoded = decoder.accept(event);
          if (decoder.invalidToolArguments) {
            toolRound?.interrupt(ToolCallInterruption.invalidArguments());
          }
          for (final part in decoder.roundModelParts.skip(start)) {
            if (part.containsKey('inlineData') ||
                part.containsKey('inline_data')) {
              await roundImages.store(part);
            }
          }
          for (final remote in decoder.takePendingRemoteImages()) {
            try {
              final image = await _downloadChatImage(
                client,
                config,
                remote.uri,
                remote.mimeType,
                modelId,
              );
              for (final chunk in decoder.ingestImageData(
                remote.mimeType,
                image.uri,
                thoughtSigKey: remote.thoughtSigKey,
                thoughtSigVal: remote.thoughtSigVal,
              )) {
                yield await sanitizeStreamChunk(chunk, sanitizeTextIfNeeded);
              }
            } on InlineResponseTooLarge {
              rethrow;
            } catch (_) {}
          }
          for (final chunk in decoder.takeOrphanedTrailingText()) {
            yield await sanitizeStreamChunk(chunk, sanitizeTextIfNeeded);
          }
          for (final chunk in decoded.chunks) {
            if (toolRound?.interrupted == true &&
                (chunk is ToolCallStart ||
                    chunk is ToolCallDelta ||
                    chunk is ToolCallEnd)) {
              continue;
            }
            yield await sanitizeStreamChunk(chunk, sanitizeTextIfNeeded);
            if (chunk is ToolCallEnd &&
                decoder.isClientFunctionCall(chunk.id) &&
                toolRound != null) {
              final call = decoder.functionCallById(chunk.id)!;
              if (call.result == null && startedCallIds.add(call.id)) {
                toolRound.add(
                  emitToolCall(
                    id: call.id,
                    name: call.name,
                    arguments: call.args,
                    metadata: AppControlTranscript.googleMetadata(call.part),
                  ),
                  defer: !(call.part['functionCall'] as Map).containsKey(
                    'args',
                  ),
                );
              }
            }
          }
          if (toolRound != null) {
            yield* reportToolResults(toolRound.takeFinished());
          }
          if (decoded.completed || decoder.canFinishNow) break;
        }
        if (toolRound != null) {
          if (toolRound.hasDeferred && decoder.finishReason != 'STOP') {
            toolRound.interrupt(ToolCallInterruption.invalidArguments());
          }
          await for (final item in toolRound.finish()) {
            yield* reportToolResults([item]);
          }
        }
        if (decoder.functionCalls.isNotEmpty &&
            !decoder.retryMalformedResponse) {
          await roundImages.restore();
        }
      } finally {
        // A reply that failed or was cancelled starts no tool still waiting.
        toolRound?.close();
        await roundImages.close();
      }
      for (final chunk in decoder.onClosed()) {
        yield await sanitizeStreamChunk(chunk, sanitizeTextIfNeeded);
      }

      finishReason = decoder.finishReason;
      receivedImage = decoder.receivedImage;
      usage = decoder.usage ?? usage;
      totalTokens = usage?.totalTokens ?? totalTokens;
      final calls = decoder.functionCalls;
      final retryMalformedResponse = decoder.retryMalformedResponse;
      final responseTextThoughtSigKey = decoder.textThoughtSigKey;
      final responseTextThoughtSigVal = decoder.textThoughtSigVal;
      final responseImageThoughtSigs = decoder.imageThoughtSigs;

      if (retryMalformedResponse) {
        // This is a transient model-generation failure, so retry the unchanged
        // round once without adding the malformed candidate to conversation.
        if (malformedResponseRetryCount == 0) {
          malformedResponseRetryCount++;
          retryMalformed = true;
          return;
        }
        throw const HttpException(
          'Gemini response generation failed (MALFORMED_RESPONSE)',
        );
      }

      if (calls.isEmpty) {
        // No tool calls; this round finished. Citations already left the decoder.
        if (persistGeminiThoughtSigs) {
          final signature = encodeGeminiThoughtSignature(
            textKey: responseTextThoughtSigKey,
            textValue: responseTextThoughtSigVal,
            imageSigs: responseImageThoughtSigs,
          );
          if (signature.isNotEmpty) {
            yield ProviderArtifact(
              kind: geminiThoughtSignatureArtifactKind,
              payload: signature,
            );
          }
        }
        return;
      }

      malformedResponseRetryCount = 0;
      lastRoundCalls = calls;
      lastRoundModelParts = decoder.roundModelParts;
    },
    takeCalls: () => [
      for (final c in lastRoundCalls)
        emitToolCall(id: c.id, name: c.name, arguments: c.args),
    ],
    continueWithoutCalls: () => retryMalformed,
    executeAfterRound: false,
    onToolCall: onToolCall,
    append: (executed) async {
      if (retryMalformed) return;
      convo.add({'role': 'model', 'parts': lastRoundModelParts});
      final responseParts = <Map<String, dynamic>>[];
      for (final call in lastRoundCalls) {
        responseParts.addAll(
          await _googleFunctionResponseParts(
            call.name,
            call.result?.content ?? '',
            metadata: call.result?.metadata,
            canImageInput: effective.input.contains(Modality.image),
            id: call.apiId,
            toolCallId: call.id,
          ),
        );
      }
      convo.add({'role': 'user', 'parts': responseParts});
    },
    finish: () => emitDone(
      ids: StreamChunkIds('finish'),
      finishReason: finishReason,
      usage: usage,
      totalTokens: totalTokens,
    ),
    usageOf: () => usage,
  );
}
