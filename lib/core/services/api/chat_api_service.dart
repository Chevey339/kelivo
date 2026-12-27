import '../model_spec/llamacpp_discovery.dart';
import 'providers/openai/llamacpp_chat_client.dart';
import 'request_tool_declarations.dart';
import 'providers/openai/native_compaction.dart';
import 'providers/openai/responses_request.dart';
import 'providers/openai/responses_media.dart';
import '../../models/native_compaction.dart';
import 'native_compaction_context.dart';
import 'generation/model_request_attempts.dart';
import '../../models/compress_context_options.dart'
    show isCompressionCapacityError;
import 'request_history_context.dart';
import 'request_image_context.dart';
import 'request_timeout.dart';
import '../auth/provider_oauth_service.dart';
import '../auth/codex_turn_state.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;
import '../../providers/settings_provider.dart';
import '../../providers/model_provider.dart';
import '../network/provider_http_client.dart';
import '../../../utils/unicode_sanitizer.dart';
import '../../models/model_spec.dart';
import '../../models/usage_event.dart';
import '../../utils/model_cost.dart';
import '../../utils/token_estimator.dart';
import '../usage/usage_meter.dart';
import '../usage/usage_recorder.dart';
import '../../utils/multimodal_input_utils.dart';
import 'generation/text_generation_result.dart';
import 'generation/tool_loop_runner.dart';
import 'stream/stream_chunk.dart';
import 'stream/stream_chunk_handler.dart';

import '../../models/auto_retry_options.dart';
import '../../models/reasoning_request.dart';
import '../model_override_payload_parser.dart';
import '../model_spec/model_spec_resolver.dart';
import 'builtin_tools.dart';
import 'chat_api_helpers.dart';
import '../quota/exhaustion.dart';
import 'provider_request_headers.dart';
import 'providers/claude_official.dart';
import 'providers/google_gemini.dart';
import 'providers/google_vertex.dart';
import 'providers/openai_chat_completions.dart';
import 'providers/openai_responses.dart';
import 'providers/zhipu_layout_parsing.dart';
import 'retry_policy.dart';
import 'tool_call_cancellation.dart';
import 'stream/retrying_stream.dart';
import 'stream/stream_chunk_emit.dart';

export 'chat_api_helpers.dart' show ToolCallHandler;
export 'generation/text_generation_result.dart';
export 'generation/tool_loop_runner.dart';
export 'stream/stream_chunk_emit.dart';

/// Controls which built-in tools are available to a generation request.
enum BuiltInToolMode { configured, searchOnly, none }

class ChatApiService {
  static Future<Map<String, dynamic>> prepareNativeCompactionBody({
    required ProviderConfig config,
    required String modelId,
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>>? tools,
    RequestImageContext? imageContext,
    bool stream = false,
  }) {
    Future<Map<String, dynamic>> build() async {
      final body = await buildOpenAIResponsesBody(
        nativeResponsesConfig(config),
        modelId,
        RequestHistoryContext.identify(
          imageContext == null
              ? messages
              : messages.map(imageContext.nativeCompactionMessage).toList(),
        ),
        tools: tools,
        media: ResponsesMediaInput.forCompaction(),
        stream: stream,
      );
      return await imageContext?.project(body, preserveSources: true) ?? body;
    }

    return imageContext?.runFuture(build) ?? build();
  }

  static Future<NativeCompactionResult> compactHistory({
    required ProviderConfig config,
    required String modelId,
    required List<Map<String, dynamic>> messages,
    required String requestId,
    required String conversationId,
    List<Map<String, dynamic>>? tools,
    RequestImageContext? imageContext,
    Map<String, String>? extraHeaders,
    bool Function()? isCancelled,
    Duration? requestTimeout,
    NativeUserRetention retention = NativeUserRetention.auto,
  }) async {
    final token = CancelToken();
    _activeCancelTokens.remove(requestId)?.cancel('replaced');
    _activeCancelTokens[requestId] = token;
    final timeout = cancelOnRequestTimeout(
      token,
      requestTimeout ?? const Duration(minutes: 5),
    );
    http.Client? client;
    void check() {
      checkRequestTimeout(token);
      if (token.isCancelled || (isCancelled?.call() ?? false)) {
        throw StateError('cancelled');
      }
    }

    try {
      check();
      config = await Future.any<ProviderConfig>([
        ProviderOAuthService.instance.resolve(config),
        _whenCancelled(token).then((_) => throw StateError('cancelled')),
      ]);
      check();
      config = config.forModelProtocol(modelId);
      requireNativeTransport(config);
      validateNativeCompactionScope(messages, config);
      config = nativeResponsesConfig(config);
      final projected = await prepareNativeCompactionBody(
        config: config,
        modelId: modelId,
        messages: messages,
        tools: tools,
        imageContext: imageContext,
        stream: config.oauthProvider == OAuthProvider.chatgpt,
      );
      check();
      client = ProviderOAuthService.instance.authenticatedClient(
        providerHttpClient(
          config,
          cancelToken: token,
          logMode: HttpLogMode.disabled,
        ),
        config,
        cancelToken: token,
      );
      final authenticatedClient = client;
      Future<NativeCompactionResult> sendCompact() => requestNativeCompaction(
        authenticatedClient,
        config,
        modelId,
        projected,
        retention: retention,
        extraHeaders: providerSessionHeaders(
          config,
          conversationId: conversationId,
          extraHeaders: extraHeaders,
        ),
        conversationId: conversationId,
      );
      final result =
          await (imageContext?.runFuture(sendCompact) ?? sendCompact());
      check();
      return result;
    } catch (_) {
      checkRequestTimeout(token);
      rethrow;
    } finally {
      timeout?.cancel();
      client?.close();
      if (identical(_activeCancelTokens[requestId], token)) {
        _activeCancelTokens.remove(requestId);
      }
    }
  }

  static final Map<String, CancelToken> _activeCancelTokens =
      <String, CancelToken>{};

  @visibleForTesting
  static bool shouldAttachVertexMediaAuthForTest(Uri uri) =>
      shouldAttachVertexMediaAuth(uri);

  @visibleForTesting
  static String normalizeClaudeImageMimeForTest(String mime) =>
      normalizeClaudeImageMime(mime);

  static void cancelRequest(String requestId) {
    final key = requestId.trim();
    if (key.isEmpty) return;
    final token = _activeCancelTokens.remove(key);
    if (token == null) return;
    try {
      if (!token.isCancelled) token.cancel('cancelled');
    } catch (_) {}
  }

  static Future<String> _stripImageMarkersFromText(
    String raw, {
    String? literalText,
  }) async {
    final parsed = await parseTextAndImages(
      raw,
      literalText: literalText,
      allowRemoteImages: false,
      allowLocalImages: false,
      allowDataImages: false,
      // Remote links are plain text to a text-only model; only the
      // payload-carrying data:/local forms are dropped.
      keepRemoteMarkdownText: true,
      keepDisallowedImageText: false,
    );
    return parsed.text;
  }

  static Future<dynamic> _stripImageInputsFromContent(
    dynamic content, {
    String? literalText,
  }) async {
    if (content is String) {
      return _stripImageMarkersFromText(content, literalText: literalText);
    }
    if (content is List) {
      return _stripImageMarkersFromText(
        textFromContentParts(content),
        literalText: literalText,
      );
    }
    if (content is Map) {
      return _stripImageMarkersFromText(
        textFromContentParts([content]),
        literalText: literalText,
      );
    }
    return content;
  }

  static ModelSpec _stripSpecForRequest({
    required ModelSpec spec,
    required bool keepImages,
  }) {
    if (!keepImages || spec.supportsImageInput) return spec;
    return spec.copyWith(input: [...spec.input, Modality.image]);
  }

  static String _mediaRefMime(InternalMediaRef ref) {
    final explicit = ref.mime?.trim() ?? '';
    if (explicit.isNotEmpty) return explicit;
    return inferMediaMimeFromSource(ref.uri);
  }

  static bool _specAcceptsMime(ModelSpec spec, String mime) {
    if (isImageMime(mime)) return spec.supportsImageInput;
    if (isAudioMime(mime)) return spec.supportsAudioInput;
    if (isVideoMime(mime)) return spec.supportsVideoInput;
    return true;
  }

  static bool _specAcceptsMediaPath(ModelSpec spec, String path) {
    final mime = inferMediaMimeFromSource(path);
    if (mime.isEmpty) return spec.supportsImageInput;
    return _specAcceptsMime(spec, mime);
  }

  static List<String> _filterUserMediaPaths(
    List<String> paths,
    ModelSpec spec,
  ) {
    return [
      for (final path in paths)
        if (_specAcceptsMediaPath(spec, path)) path,
    ];
  }

  /// Drops image / audio / video the [spec] cannot accept. Documents stay.
  @visibleForTesting
  static Future<List<Map<String, dynamic>>> stripUnsupportedMediaFromMessages(
    List<Map<String, dynamic>> messages,
    ModelSpec spec,
  ) async {
    final keepImage = spec.supportsImageInput;
    final keepAudio = spec.supportsAudioInput;
    final keepVideo = spec.supportsVideoInput;
    if (keepImage && keepAudio && keepVideo) return messages;

    final out = <Map<String, dynamic>>[];
    for (final message in messages) {
      final copy = Map<String, dynamic>.from(message);
      if (copy.containsKey(multimodalInternalMediaPathsKey)) {
        final refs = parseInternalMediaRefs(
          copy[multimodalInternalMediaPathsKey],
          includeUnavailable: true,
        );
        final kept = [
          for (final ref in refs)
            if (_specAcceptsMime(spec, _mediaRefMime(ref))) ref,
        ];
        if (kept.isEmpty) {
          copy.remove(multimodalInternalMediaPathsKey);
        } else if (kept.length != refs.length) {
          copy[multimodalInternalMediaPathsKey] = encodeInternalMediaRefs(
            kept,
            includeUnavailable: true,
          );
        }
      }
      if (!keepImage && copy.containsKey('content')) {
        copy['content'] = await _stripImageInputsFromContent(
          copy['content'],
          literalText: internalLiteralText(copy),
        );
      }
      out.add(copy);
    }
    return out;
  }

  /// Apply request restrictions after resolving credentials. OAuth resolution
  /// reloads the stored provider, so a caller's filtered copy is not sufficient.
  static ProviderConfig _textOnlyConfig(ProviderConfig config, String modelId) {
    final raw = config.modelOverrides[modelId];
    final override = raw is Map ? raw : const <String, dynamic>{};
    return config.copyWith(
      customBody: const [],
      modelOverrides: {
        modelId: {
          for (final key in [
            'apiModelId',
            'api_model_id',
            'type',
            'headers',
            'abilities',
            'reasoning',
            'sampling',
            'contextWindow',
            'maxOutput',
            'apiProtocol',
            'keyGroupId',
          ])
            if (override.containsKey(key)) key: override[key],
          'builtInTools': <String>[],
          'input': ['text'],
          'output': ['text'],
        },
      },
    );
  }

  static ProviderConfig _withoutBuiltInTools(
    ProviderConfig config,
    String modelId,
  ) {
    final override = ModelOverridePayloadParser.modelOverride(
      config.modelOverrides,
      modelId,
    );
    return config.copyWith(
      // The filtered, merged body is passed through extraBody for this request.
      customBody: const [],
      modelOverrides: {
        ...config.modelOverrides,
        modelId: {...override, 'builtInTools': const <String>[]}
          ..remove('tools') // Older model overrides store tool switches here.
          ..remove('webSearch')
          ..remove('body'),
      },
    );
  }

  static Stream<StreamChunk> sendMessageStream({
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
    String? requestId,
    String? conversationId,
    String? serviceTier,
    bool ocrActive = false,
    BuiltInToolMode builtInToolMode = BuiltInToolMode.configured,
    bool skipImageParsing = false,
    bool parseMarkdownImageLinks = true,
    // Disallow media, tools and body overrides for detached text generation.
    bool textOnly = false,
    AutoRetryOptions? retryOverride,
    RequestImageContext? imageContext,
    RequestHistoryContext? historyContext,
    LlamaCppModel? preparedLlamaModel,
    RequestToolDeclarations? toolDeclarations,
    Duration? requestTimeout,
    void Function()? onRequestDispatched,
    // Who the statistics charge this to. Requests are recorded either way.
    UsageAttribution? attribution,
  }) async* {
    final sessionToken = CancelToken();
    final meter = UsageRecorder.instance.isAttached
        ? _usageMeter(
            config.forModelProtocol(modelId),
            modelId,
            messages,
            attribution,
            tools: textOnly ? null : tools,
            images: userImagePaths?.length ?? 0,
          )
        : null;
    var usageStatus = UsageStatus.cancelled;
    var streamFailed = false;
    final toolCancellation = ToolCallCancellation(
      declarations: toolDeclarations,
      isCancelled: () => sessionToken.isCancelled,
      cancelled: _whenCancelled(sessionToken),
    );
    final rid = (requestId ?? '').trim();
    if (rid.isNotEmpty) {
      final prev = _activeCancelTokens.remove(rid);
      try {
        prev?.cancel('replaced');
      } catch (_) {}
      _activeCancelTokens[rid] = sessionToken;
    }
    final timeout = cancelOnRequestTimeout(sessionToken, requestTimeout);
    try {
      config = await Future.any<ProviderConfig>([
        ProviderOAuthService.instance.resolve(config),
        _whenCancelled(sessionToken).then(
          (_) => throw const ProviderOAuthException(
            ProviderOAuthFailure.cancelled,
          ),
        ),
      ]);
      checkRequestTimeout(sessionToken);
      if (sessionToken.isCancelled) return;
      config = config.forModelProtocol(modelId);
      final nativeHistory = hasNativeCompaction(messages);
      final nativeTransport =
          nativeHistory || historyContext?.nativeCompression == true;
      if (nativeTransport) requireNativeTransport(config);
      preparedLlamaModel = config.preparedLlamaModel ?? preparedLlamaModel;
      if (config.llamaCatalog case final catalog?) {
        final model = await catalog.prepare(
          config,
          apiModelId(config, modelId),
          cancelToken: sessionToken,
        );
        if (preparedLlamaModel != null &&
            !preparedLlamaModel.sameRequestAs(model)) {
          throw LlamaCppFailure.changed;
        }
        config = config.copyWith(preparedLlamaModel: model);
        checkRequestTimeout(sessionToken);
        if (sessionToken.isCancelled) return;
      } else if (preparedLlamaModel != null) {
        throw LlamaCppFailure.changed;
      }
      if (textOnly) {
        config = _textOnlyConfig(config, modelId);
      } else if (builtInToolMode == BuiltInToolMode.none) {
        final body = customBody(config, modelId, assistantBody: extraBody);
        BuiltInToolsHelper.removeToolOverrides(body, config);
        extraBody = body;
        config = _withoutBuiltInTools(config, modelId);
      }
      if (config.oauthProvider == OAuthProvider.chatgpt) stream = true;
      if (nativeTransport) {
        validateNativeCompactionScope(messages, config);
        config = nativeResponsesConfig(config);
      }
      final options = retryOverride ?? AutoRetryConfig.current;
      final sessionHeaders = providerSessionHeaders(
        config,
        conversationId: conversationId,
        extraHeaders: extraHeaders,
      );
      final commandCodeSession = commandCodeSessionId(
        config,
        conversationId: conversationId,
      );
      final codexTurnState = config.oauthProvider == OAuthProvider.chatgpt
          ? CodexTurnState()
          : null;
      final kind = ProviderConfig.classify(
        config.id,
        explicitType: config.providerType,
      );
      final useZhipuLayoutParsing =
          !nativeTransport &&
          imageContext?.omitImages != true &&
          !textOnly &&
          shouldUseZhipuLayoutParsing(config, modelId);
      final unicodeSafeMessages = _sanitizeMessages(
        historyContext == null
            ? messages
            : RequestHistoryContext.identify(messages),
      );
      final spec = _stripSpecForRequest(
        spec: ModelSpecResolver.instance.spec(config, modelId),
        keepImages:
            !textOnly &&
            (skipImageParsing || ocrActive || useZhipuLayoutParsing),
      );
      if (!textOnly &&
          kind == ProviderKind.openai &&
          config.useResponseApi == true) {
        ResponsesMediaInput.validateLatest(
          config,
          spec,
          unicodeSafeMessages,
          userImagePaths,
        );
      }
      final safeMessages = await stripUnsupportedMediaFromMessages(
        spec.supportsImageInput
            ? unicodeSafeMessages
            : imageContext?.withoutImageInput(unicodeSafeMessages) ??
                  unicodeSafeMessages,
        spec,
      );
      final safeUserImagePaths = userImagePaths == null
          ? null
          : _filterUserMediaPaths(userImagePaths, spec);
      final toolHandler = textOnly ? null : onToolCall;

      final imageOutput = ModelSpecResolver.instance
          .spec(config, modelId)
          .output
          .contains(Modality.image);
      final retryNetworkErrors = !useZhipuLayoutParsing && !imageOutput;
      final emitRetryUi = options.enabled && options.maxRetries > 0;
      Stream<StreamChunk> retryRound(Stream<StreamChunk> Function() sendRound) {
        return retryingStream<StreamChunk>(
          options: options,
          isCancelled: () => sessionToken.isCancelled,
          cancelled: _whenCancelled(sessionToken),
          shouldRetry: (error) =>
              !knownQuotaFailure(error) &&
              !isCompressionCapacityError(error) &&
              shouldRetryError(
                error,
                options,
                retryOnNetworkError: retryNetworkErrors ? null : false,
              ),
          retryEvent: emitRetryUi
              ? (attempt, delay, error) => RetryPending(
                  attempt: attempt + 1,
                  maxRetries: options.maxRetries,
                  delay: delay,
                  errorText: error.toString(),
                  retryAt: DateTime.now().add(delay),
                )
              : null,
          attemptStartEvent: emitRetryUi
              ? () => const RetryAttemptStart()
              : null,
          attempt: (_) => carrySplitSurrogates(
            historyContext == null
                ? sendRound()
                : historyContext.recoverOverflow(sendRound),
          ),
        );
      }

      Stream<StreamChunk> inImageContext(
        Stream<StreamChunk> Function() action,
      ) {
        Stream<StreamChunk> withImages() => imageContext == null
            ? RequestImageContext.without(action)
            : imageContext.run(action);
        return historyContext == null
            ? RequestHistoryContext.without(withImages)
            : historyContext.run(withImages);
      }

      final rounds = retryRound(
        () => inImageContext(
          () => toolCancellation.runStream(
            () => _sendOnce(
              config: config,
              modelId: modelId,
              messages: safeMessages,
              userImagePaths: safeUserImagePaths,
              reasoning: reasoning,
              temperature: temperature,
              topP: topP,
              maxTokens: maxTokens,
              tools: textOnly ? null : tools,
              onToolCall: toolHandler == null
                  ? null
                  : (name, args, {toolCallId}) => toolCancellation.run(
                      () => toolHandler(name, args, toolCallId: toolCallId),
                    ),
              extraHeaders: sessionHeaders,
              commandCodeSession: commandCodeSession,
              extraBody: textOnly ? null : extraBody,
              serviceTier: textOnly ? null : serviceTier,
              conversationId: conversationId,
              stream: stream,
              builtInSearchOnly: builtInToolMode == BuiltInToolMode.searchOnly,
              skipImageParsing:
                  textOnly || skipImageParsing || !parseMarkdownImageLinks,
              kind: kind,
              useZhipuLayoutParsing: useZhipuLayoutParsing,
              sessionToken: sessionToken,
              onRequestDispatched: meter == null
                  ? onRequestDispatched
                  : () {
                      onRequestDispatched?.call();
                      meter.dispatched();
                    },
              codexTurnState: codexTurnState,
              retryRound: retryRound,
            ),
          ),
        ),
      );
      yield* (meter == null ? rounds : rounds.map(meter.add))
          .where((chunk) => chunk is! AssistantRoundEnd || chunk.hasClientTools)
          .handleError((Object error, StackTrace stack) {
            streamFailed = true;
            // Errors forwarded by yield* do not enter the surrounding catch.
            checkRequestTimeout(sessionToken);
            Error.throwWithStackTrace(error, stack);
          });
      checkRequestTimeout(sessionToken);
      if (!streamFailed) usageStatus = UsageStatus.ok;
    } catch (_) {
      streamFailed = true;
      checkRequestTimeout(sessionToken);
      rethrow;
    } finally {
      // A cancelled subscription lands here with neither outcome recorded.
      meter?.finish(
        // A deadline cancels the token too, but nobody stopped the request.
        sessionToken.isCancelled && !isRequestTimeout(sessionToken)
            ? UsageStatus.cancelled
            : streamFailed
            ? UsageStatus.error
            : usageStatus,
      );
      timeout?.cancel();
      if (rid.isNotEmpty) {
        final cur = _activeCancelTokens[rid];
        if (identical(cur, sessionToken)) {
          _activeCancelTokens.remove(rid);
        }
      }
    }
  }

  static UsageMeter _usageMeter(
    ProviderConfig config,
    String modelId,
    List<Map<String, dynamic>> messages,
    UsageAttribution? attribution, {
    required List<Map<String, dynamic>>? tools,
    required int images,
  }) {
    return UsageMeter(
      attribution: attribution ?? const UsageAttribution(UsagePurpose.other),
      providerId: config.id,
      modelId: modelId,
      price: () => resolveUsagePrice(
        ModelSpecResolver.instance.spec(config, modelId).pricing,
        claude: config.kind == ProviderKind.claude,
        priceRate: config.priceRateForModel(modelId),
        topUpRate: config.topUpRate,
        topUpCurrency: config.topUpCurrency,
        currency: UsageRecorder.instance.currency,
      ),
      estimateInput: () {
        var tokens = images * estimateImageTokens(config.kind);
        if (tools != null) tokens += estimateTokens(jsonEncode(tools));
        for (final message in messages) {
          final content = message['content'];
          if (content is String) {
            tokens += estimateTokens(content);
          } else if (content is List) {
            for (final part in content) {
              final text = part is Map ? part['text'] : null;
              if (text is String) tokens += estimateTokens(text);
            }
          }
        }
        return tokens;
      },
      emit: UsageRecorder.instance.record,
    );
  }

  static Future<void> _whenCancelled(CancelToken token) async {
    try {
      await token.whenCancel;
    } catch (_) {}
  }

  static void _bridgeCancel(CancelToken parent, CancelToken child) {
    if (parent.isCancelled) {
      if (!child.isCancelled) {
        try {
          child.cancel('cancelled');
        } catch (_) {}
      }
      return;
    }
    parent.whenCancel.then(
      (_) {
        if (!child.isCancelled) {
          try {
            child.cancel('cancelled');
          } catch (_) {}
        }
      },
      onError: (_) {
        if (!child.isCancelled) {
          try {
            child.cancel('cancelled');
          } catch (_) {}
        }
      },
    );
  }

  static Stream<StreamChunk> _sendOnce({
    required ProviderConfig config,
    required String? commandCodeSession,
    String? conversationId,
    String? serviceTier,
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
    required bool stream,
    required bool builtInSearchOnly,
    required bool skipImageParsing,
    required ProviderKind kind,
    required bool useZhipuLayoutParsing,
    required CancelToken sessionToken,
    required void Function()? onRequestDispatched,
    required CodexTurnState? codexTurnState,
    required StreamRoundRunner retryRound,
  }) async* {
    if (sessionToken.isCancelled) {
      throw http.ClientException('cancelled');
    }
    final cancelToken = CancelToken();
    _bridgeCancel(sessionToken, cancelToken);
    final authenticated = ProviderOAuthService.instance.authenticatedClient(
      ModelRequestAttempts.wrap(
        providerHttpClient(
          config,
          cancelToken: cancelToken,
          logMode: config.isLlamaCpp
              ? HttpLogMode.disabled
              : HttpLogMode.standard,
          onRequestDispatched: onRequestDispatched == null
              ? null
              : (request) {
                  if (ModelRequestAttempts.isModelRequest(request)) {
                    onRequestDispatched();
                  }
                },
        ),
      ),
      config,
      codexTurnState: codexTurnState,
      cancelToken: cancelToken,
    );
    final transport = withCommandCodeSession(authenticated, commandCodeSession);
    final preparedLlamaModel = config.preparedLlamaModel;
    final client = preparedLlamaModel == null
        ? transport
        : LlamaCppChatClient(
            transport,
            config,
            preparedLlamaModel,
            cancelToken,
          );
    try {
      if (useZhipuLayoutParsing) {
        yield* sendZhipuLayoutParsingStream(
          client,
          config,
          modelId,
          messages,
          userImagePaths: userImagePaths,
          extraHeaders: extraHeaders,
        );
      } else if (kind == ProviderKind.openai) {
        if (config.useResponseApi == true) {
          yield* sendOpenAIResponsesStream(
            client,
            config,
            modelId,
            messages,
            conversationId: conversationId,
            serviceTier: serviceTier,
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
            builtInSearchOnly: builtInSearchOnly,
            skipImageParsing: skipImageParsing,
            retryRound: retryRound,
          );
        } else {
          yield* sendOpenAIChatCompletionsStream(
            client,
            config,
            modelId,
            messages,
            conversationId: conversationId,
            serviceTier: serviceTier,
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
            builtInSearchOnly: builtInSearchOnly,
            skipImageParsing: skipImageParsing,
            retryRound: retryRound,
          );
        }
      } else if (kind == ProviderKind.claude) {
        yield* sendClaudeStream(
          client,
          config,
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
          builtInSearchOnly: builtInSearchOnly,
          skipImageParsing: skipImageParsing,
          retryRound: retryRound,
        );
      } else if (kind == ProviderKind.google) {
        final isVertex = config.vertexAI == true;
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
        } else if (isVertex) {
          yield* sendGoogleVertexStream(
            client,
            config,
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
        } else {
          yield* sendGoogleGeminiStream(
            client,
            config,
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
      }
    } finally {
      client.close();
    }
  }

  /// Non-stream generation folded through [StreamChunkHandler].
  static Future<TextGenerationResult> generateMessage({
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
    String? requestId,
    String? conversationId,
    bool ocrActive = false,
    BuiltInToolMode builtInToolMode = BuiltInToolMode.configured,
    bool skipImageParsing = false,
    bool parseMarkdownImageLinks = true,
    bool textOnly = false,
    AutoRetryOptions? retryOverride,
    void Function(RetryPending? pending)? onRetry,
    void Function(Usage update)? onUsage,
    Duration? requestTimeout,
    UsageAttribution? attribution,
  }) async {
    final handler = StreamChunkHandler(
      onRetry: onRetry == null ? null : (pending) => onRetry(pending),
    );
    await for (final chunk in sendMessageStream(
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
      stream: false,
      requestId: requestId,
      conversationId: conversationId,
      ocrActive: ocrActive,
      builtInToolMode: builtInToolMode,
      skipImageParsing: skipImageParsing,
      parseMarkdownImageLinks: parseMarkdownImageLinks,
      textOnly: textOnly,
      retryOverride: retryOverride,
      requestTimeout: requestTimeout,
      attribution: attribution,
    )) {
      if (chunk is RetryAttemptStart) {
        onRetry?.call(null);
      }
      if (textOnly && chunk is Usage && chunk.estimated) continue;
      handler.handle(chunk);
      if (chunk is Usage) onUsage?.call(chunk);
    }
    return handler.toResult();
  }

  // Non-streaming text generation for utilities like title summarization
  static Future<String> generateText({
    required ProviderConfig config,
    required String modelId,
    required String prompt,
    String? conversationId,
    String? requestId,
    Map<String, String>? extraHeaders,
    Map<String, dynamic>? extraBody,
    ReasoningRequest reasoning = ReasoningRequest.auto,
    bool skipImageParsing = false,
    UsageAttribution? attribution,
  }) async {
    final result = await generateMessage(
      attribution: attribution,
      config: config,
      modelId: modelId,
      conversationId: conversationId,
      requestId: requestId,
      messages: [
        {'role': 'user', 'content': prompt},
      ],
      extraHeaders: extraHeaders,
      extraBody: extraBody,
      reasoning: reasoning,
      // Utility calls only ever want search; never image generation or a
      // code interpreter.
      builtInToolMode: BuiltInToolMode.searchOnly,
      skipImageParsing: skipImageParsing,
    );
    return result.text;
  }

  static List<Map<String, dynamic>> _sanitizeMessages(
    List<Map<String, dynamic>> messages,
  ) {
    List<Map<String, dynamic>>? out;
    for (int i = 0; i < messages.length; i++) {
      final m = messages[i];
      final content = m['content'];
      if (content is String) {
        final cleaned = UnicodeSanitizer.sanitize(content);
        if (cleaned != content) {
          out ??= <Map<String, dynamic>>[
            for (int j = 0; j < i; j++) Map<String, dynamic>.from(messages[j]),
          ];
          final copy = Map<String, dynamic>.from(m);
          copy['content'] = cleaned;
          out.add(copy);
          continue;
        }
      }
      if (out != null) out.add(Map<String, dynamic>.from(m));
    }
    return out ?? messages;
  }
}
