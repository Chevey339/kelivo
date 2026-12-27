import 'package:dio/dio.dart' show CancelToken;
import '../utils/provider_url.dart';
import '../services/api/chat_api_service.dart';
import '../services/auth/provider_oauth_service.dart';
import '../services/auth/claude_oauth_request.dart';
export '../models/model_spec.dart';

import 'dart:convert';
import 'dart:io' show HttpException;
import 'settings_provider.dart';
import '../services/network/provider_http_client.dart';
import '../services/api_key_manager.dart';
import '../services/api/provider_request_headers.dart';
import '../services/api/chat_api_helpers.dart' show throwIfInBandStreamError;
import '../services/api/stream/sse_framing.dart';
import '../services/model_override_payload_parser.dart';
import '../services/custom_request_merger.dart';
import '../services/api/embedding/embedding_api_service.dart';
import '../services/api/google_service_account_auth.dart';
import '../models/model_spec.dart';
import '../services/media/openrouter_media_catalog.dart';
import '../services/media/fal_model_discovery.dart';
import '../services/media/replicate_models.dart';
import '../services/media/modelscope_models.dart';
import '../services/media/gemini_media_models.dart';
import '../services/media/adapters/gemini_images.dart';
import '../services/media/adapters/veo_video.dart';
import '../services/model_spec/model_list_metadata_cache.dart';
import '../services/model_spec/model_spec_resolver.dart';
import '../services/model_spec/ollama_model_service.dart';
import '../services/model_catalog/model_catalog_service.dart';

abstract class BaseProvider {
  Future<List<ModelSpec>> listModels(
    ProviderConfig cfg, {
    CancelToken? cancelToken,
    ModelListRefresh? onRows,
  });
}

class _Http {
  static String modelsUrl(ProviderConfig cfg) =>
      "${cfg.baseUrl.replaceFirst(RegExp(r'/+$'), '')}/models";

  static HttpException listFailure(int status, String? reason, Uri uri) {
    final detail = reason == null || reason.isEmpty ? '' : ' $reason';
    return HttpException('HTTP $status$detail · GET ${uri.origin}${uri.path}');
  }

  static Iterable<ModelListRow> modelRows(List data) sync* {
    for (final row in data.whereType<Map>()) {
      if (row['id'] case final String id) yield (id: id, json: row);
    }
  }

  static Iterable<ModelListRow> compatibleModelRows(Object? body, String host) {
    if (body case {'data': final List data}) return modelRows(data);
    if (body case {'models': final List models}) {
      // System One catalogs use the model name as the request ID.
      final decisionApi = host == 'api.typesafe.ai' || host == 'system-one.dev';
      return [
        for (final row in models.whereType<Map>())
          if ((row['id'] ?? row['name']) case final String id
              when id.trim().isNotEmpty)
            (
              id: id,
              json: {
                ...row,
                if (decisionApi) 'type': 'decision',
                if (row['displayName'] case final String label)
                  'display_name': label,
              },
            ),
      ];
    }
    throw const FormatException('Expected a model list in data or models.');
  }

  static Map<String, String> modelListHeaders(
    ProviderConfig cfg,
    Map<String, String> base,
  ) {
    return CustomRequestMerger.mergeHeaders(
      base: base,
      provider: ModelOverridePayloadParser.customHeadersFromRows(
        cfg.customHeaders,
      ),
    );
  }
}

class OpenAIProvider extends BaseProvider {
  OpenAIProvider({OllamaModelService? ollama, ModelSpecResolver? resolver})
    : _ollama = ollama ?? OllamaModelService.instance,
      _resolver = resolver ?? ModelSpecResolver.instance;

  final OllamaModelService _ollama;
  final ModelSpecResolver _resolver;

  @override
  Future<List<ModelSpec>> listModels(
    ProviderConfig cfg, {
    CancelToken? cancelToken,
    ModelListRefresh? onRows,
  }) async {
    final catalog = cfg.llamaCatalog;
    if (catalog != null) {
      if (!await catalog.refresh(cfg, cancelToken: cancelToken)) {
        throw catalog.failure ?? StateError('llama.cpp');
      }
      return [for (final id in cfg.models) _resolver.spec(cfg, id)];
    }
    if (cfg.isFal) {
      final client = providerHttpClient(
        cfg,
        logMode: HttpLogMode.media,
        cancelToken: cancelToken,
        timeout: const Duration(seconds: 15),
      );
      try {
        return await FalModelDiscovery.forProvider(client, cfg).listModels();
      } finally {
        client.close();
      }
    }
    final replaceMetadata =
        onRows ?? await _resolver.startModelListRefresh(cfg);
    if (ReplicateMediaModel.isHost(Uri.tryParse(cfg.baseUrl)?.host)) {
      await replaceMetadata(const []);
      return [
        for (final model in ReplicateMediaModel.values)
          _resolver.spec(cfg, model.id),
      ];
    }
    final key = ProviderManager._effectiveApiKey(cfg);
    final client = providerHttpClient(cfg, cancelToken: cancelToken);
    try {
      final uri = Uri.parse(_Http.modelsUrl(cfg));
      final headers = <String, String>{};
      if (key.isNotEmpty) headers['Authorization'] = 'Bearer $key';
      final mergedHeaders = _Http.modelListHeaders(cfg, headers);
      final ollamaIds = await _ollama.fetchModels(cfg, mergedHeaders);
      if (ollamaIds != null) {
        await replaceMetadata(const []);
        return [for (final id in ollamaIds) _resolver.spec(cfg, id)];
      }
      // Keep video rows even when the supplementary video capability catalog is down.
      final openRouter = OpenRouterMediaModel.isHost(uri.host);
      final listUri = openRouter
          ? uri.replace(
              queryParameters: {
                ...uri.queryParameters,
                'output_modalities': 'text,video,decisions,embeddings',
              },
            )
          : uri;
      final res = await client.get(listUri, headers: mergedHeaders);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final catalogRows = _Http.compatibleModelRows(
          jsonDecode(utf8.decode(res.bodyBytes)),
          uri.host,
        );
        final keyed = {for (final row in catalogRows) row.id: row.json};
        if (ModelScopeRegion.forHost(uri.host) case final region?) {
          for (final id in region.creationModels) {
            keyed.putIfAbsent(id, () => {'id': id});
          }
        }
        if (openRouter) {
          await mergeOpenRouterMediaCatalogs(
            client,
            Uri.parse(cfg.baseUrl),
            mergedHeaders,
            keyed,
            cached: (mode) => _resolver.cachedOpenRouterMedia(cfg, mode),
          );
        }
        final rows = keyed.entries.map(
          (entry) => (id: entry.key, json: entry.value),
        );
        await replaceMetadata(rows);
        return [
          for (final row in rows)
            _resolver.spec(
              cfg,
              row.id,
              displayName: switch ((
                row.json['display_name'],
                row.json['name'],
              )) {
                (final String label, _) when label.trim().isNotEmpty => label,
                (_, final String label) when label.trim().isNotEmpty => label,
                _ => row.id,
              },
            ),
        ];
      }
      throw _Http.listFailure(res.statusCode, res.reasonPhrase, uri);
    } finally {
      client.close();
    }
  }
}

class ClaudeProvider extends BaseProvider {
  static const String anthropicVersion = '2023-06-01';
  @override
  Future<List<ModelSpec>> listModels(
    ProviderConfig cfg, {
    CancelToken? cancelToken,
    ModelListRefresh? onRows,
  }) async {
    final resolver = ModelSpecResolver.instance;
    final replaceMetadata = onRows ?? await resolver.startModelListRefresh(cfg);
    final key = ProviderManager._effectiveApiKey(cfg);
    final client = providerHttpClient(cfg, cancelToken: cancelToken);
    try {
      final uri = Uri.parse(_Http.modelsUrl(cfg));
      final headers = <String, String>{'anthropic-version': anthropicVersion};
      if (key.isNotEmpty) headers['x-api-key'] = key;
      final res = await client.get(
        uri,
        headers: _Http.modelListHeaders(cfg, headers),
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final obj = jsonDecode(res.body) as Map<String, dynamic>;
        final data = obj['data'] as List?;
        if (data == null) {
          throw const FormatException(
            'Expected a model list in the data field.',
          );
        }
        final rows = _Http.modelRows(data);
        await replaceMetadata(rows);
        return [
          for (final row in rows)
            resolver.spec(
              cfg,
              row.id,
              displayName: switch (row.json['display_name']) {
                final String name => name,
                _ => row.id,
              },
            ),
        ];
      }
      throw _Http.listFailure(res.statusCode, res.reasonPhrase, uri);
    } finally {
      client.close();
    }
  }
}

class GoogleProvider extends BaseProvider {
  static String _buildUrl(ProviderConfig cfg) {
    final host = Uri.tryParse(cfg.baseUrl)?.host ?? '';
    final directGoogle =
        host == 'generativelanguage.googleapis.com' ||
        host == 'aiplatform.googleapis.com' ||
        host.endsWith('-aiplatform.googleapis.com') ||
        host.endsWith('.rep.googleapis.com');
    if (cfg.vertexAI == true &&
        (directGoogle ||
            (cfg.projectId ?? '').trim().isNotEmpty ||
            (cfg.serviceAccountJson ?? '').trim().isNotEmpty)) {
      final location = (cfg.location ?? '').trim();
      return "${providerVertexOrigin(cfg, location.isEmpty ? 'us-central1' : location)}/v1beta1/publishers/google/models";
    }
    return _Http.modelsUrl(cfg);
  }

  @override
  Future<List<ModelSpec>> listModels(
    ProviderConfig cfg, {
    CancelToken? cancelToken,
    ModelListRefresh? onRows,
  }) async {
    final resolver = ModelSpecResolver.instance;
    final replaceMetadata = onRows ?? await resolver.startModelListRefresh(cfg);
    final client = providerHttpClient(cfg, cancelToken: cancelToken);
    try {
      final url = _buildUrl(cfg);
      final headers = <String, String>{};
      if (cfg.vertexAI == true) {
        final jsonStr = (cfg.serviceAccountJson ?? '').trim();
        if (jsonStr.isNotEmpty) {
          try {
            final token = await GoogleServiceAccountAuth.getAccessTokenFromJson(
              jsonStr,
            );
            headers['Authorization'] = 'Bearer $token';
            final proj = (cfg.projectId ?? '').trim();
            if (proj.isNotEmpty) headers['X-Goog-User-Project'] = proj;
          } catch (_) {}
        } else {
          final key = ProviderManager._effectiveApiKey(cfg);
          if (key.isNotEmpty) {
            // Fallback: treat apiKey as a bearer token if user pasted one
            headers['Authorization'] = 'Bearer $key';
          }
        }
      } else {
        final key = ProviderManager._effectiveApiKey(cfg);
        if (key.isNotEmpty) {
          headers['x-goog-api-key'] = key;
        }
      }
      final out = <ModelSpec>[];
      Object? failure;
      try {
        final base = Uri.parse(url);
        final rows = <String, ModelListRow>{};
        final tokens = <String>{};
        Uri page = base;
        var complete = false;
        while (true) {
          final Map<String, dynamic> data;
          try {
            final res = await client.get(
              page,
              headers: _Http.modelListHeaders(cfg, headers),
            );
            if (res.statusCode < 200 || res.statusCode >= 300) {
              throw _Http.listFailure(res.statusCode, res.reasonPhrase, page);
            }
            data = jsonDecode(res.body) as Map<String, dynamic>;
          } catch (error) {
            failure = error;
            break;
          }
          final models = cfg.vertexAI == true
              ? data['publisherModels'] ?? data['models']
              : data['models'];
          if (models is! List) {
            failure = const FormatException(
              'Expected a models array in the response.',
            );
            break;
          }
          for (final row in models.whereType<Map>()) {
            final name = row['name'];
            if (name is! String) continue;
            final id = name.replaceFirst(
              RegExp(r'^(?:publishers/google/)?models/'),
              '',
            );
            if (id.trim().isNotEmpty) rows[id] = (id: id, json: row);
          }
          final next = data['nextPageToken'];
          if (next == null || next == '') {
            complete = true;
            break;
          }
          if (next is! String || !tokens.add(next)) break;
          page = base.replace(
            queryParameters: {...base.queryParameters, 'pageToken': next},
          );
        }
        // A partial page cannot prove that two keys have different access.
        if (!complete && onRows != null) {
          throw failure ?? const FormatException('Incomplete model list.');
        }
        if (complete) await replaceMetadata(rows.values);
        for (final row in rows.values) {
          if (cfg.vertexAI == true &&
              (VeoVideoAdapter.retiredOnVertex(row.id) ||
                  GeminiImagesAdapter.retiredOnVertex(row.id))) {
            continue;
          }
          final methods = row.json['supportedGenerationMethods'];
          final nativeMedia =
              isGeminiOmniVideoModel(row.id) ||
              cfg.vertexAI == true && row.id.startsWith('veo-') ||
              base.host != 'generativelanguage.googleapis.com' &&
                  GeminiImagesAdapter.isImagen(row.id) &&
                  (cfg.vertexAI != true ||
                      !GeminiImagesAdapter.retiredOnVertex(row.id));
          if (!nativeMedia &&
              methods != null &&
              (methods is! List ||
                  !(methods.contains('generateContent') ||
                      methods.contains('embedContent')))) {
            continue;
          }
          final name = row.json['displayName'];
          out.add(
            resolver.spec(
              cfg,
              row.id,
              displayName: name is String ? name : row.id,
            ),
          );
        }
      } catch (error) {
        failure = error;
      }

      if (failure != null && onRows != null) throw failure;
      // Vertex listModels only returns Gemini under publishers/google.
      // Merge Anthropic ids from the models.dev Vertex Anthropic catalog.
      if (cfg.vertexAI == true) {
        final catalog = ModelCatalogService.instance;
        await catalog.ensureLoaded();
        for (final model in catalog.modelsOfProvider(
          'google-vertex-anthropic',
        )) {
          if (!out.any((m) => m.id == model.id)) {
            out.add(
              resolver.spec(
                cfg,
                model.id,
                displayName: model.name.isEmpty ? null : model.name,
              ),
            );
          }
        }
      }
      if (out.isEmpty && failure != null) throw failure;
      return out;
    } finally {
      client.close();
    }
  }
}

class ProviderManager {
  static String _effectiveApiKey(ProviderConfig cfg, [String? modelId]) {
    return ApiKeyManager().effectiveKeyForProvider(cfg, modelId: modelId);
  }

  // Per-model override helpers (duplicated logic from ChatApiService)
  static Map<String, dynamic> _modelOverride(
    ProviderConfig cfg,
    String modelId,
  ) {
    return ModelOverridePayloadParser.modelOverride(
      cfg.modelOverrides,
      modelId,
    );
  }

  static Map<String, String> _customHeaders(
    ProviderConfig cfg,
    String modelId,
  ) {
    final ov = _modelOverride(cfg, modelId);
    return CustomRequestMerger.mergeHeaders(
      providerAutomatic: providerDefaultHeaders(cfg),
      provider: ModelOverridePayloadParser.customHeadersFromRows(
        cfg.customHeaders,
      ),
      model: ModelOverridePayloadParser.customHeaders(ov),
    );
  }

  static Map<String, dynamic> _customBody(ProviderConfig cfg, String modelId) {
    final ov = _modelOverride(cfg, modelId);
    return CustomRequestMerger.mergeBody(
      providerRows: cfg.customBody,
      model: ModelOverridePayloadParser.customBody(ov),
    );
  }

  static BaseProvider forConfig(ProviderConfig cfg) {
    final kind = ProviderConfig.classify(
      cfg.id,
      explicitType: cfg.providerType,
    );
    switch (kind) {
      case ProviderKind.google:
        return GoogleProvider();
      case ProviderKind.claude:
        return ClaudeProvider();
      case ProviderKind.openai:
        return OpenAIProvider();
    }
  }

  /// A fixed HTTP path is only meaningful for providers with one list endpoint.
  static String? modelListPath(ProviderConfig cfg) {
    if (cfg.isLlamaCpp ||
        cfg.isOAuth ||
        cfg.isFal ||
        OllamaModelService.apiRoot(cfg) != null ||
        ReplicateMediaModel.isHost(Uri.tryParse(cfg.baseUrl)?.host)) {
      return null;
    }
    final kind = ProviderConfig.classify(
      cfg.id,
      explicitType: cfg.providerType,
    );
    return Uri.tryParse(
      kind == ProviderKind.google
          ? GoogleProvider._buildUrl(cfg)
          : _Http.modelsUrl(cfg),
    )?.path;
  }

  static Future<List<ModelSpec>> listModels(
    ProviderConfig cfg, {
    CancelToken? cancelToken,
  }) {
    if (cfg.isOAuth) return ProviderOAuthService.instance.models(cfg);
    return forConfig(cfg).listModels(cfg, cancelToken: cancelToken);
  }

  static String connectionTestUrl(
    ProviderConfig cfg,
    String modelId, {
    bool useStream = false,
  }) {
    if (ModelSpecResolver.instance.spec(cfg, modelId).isEmbedding) {
      return EmbeddingApiService.requestUrl(cfg, modelId).toString();
    }
    cfg = cfg.forModelProtocol(modelId);
    final ov = _modelOverride(cfg, modelId);
    final upstream = (ov['apiModelId'] ?? ov['api_model_id'])
        ?.toString()
        .trim();
    return resolveRequestUrl(
      cfg,
      modelId: upstream == null || upstream.isEmpty ? modelId : upstream,
      stream: useStream,
    );
  }

  static void _validateResponsesStream(String body) {
    final parser = SseEventParser();
    var completed = false;
    for (final event in [...parser.add(body), ...parser.close()]) {
      final data = event.data.trim();
      if (data.isEmpty || data == '[DONE]') continue;
      throwIfInBandStreamError(data);
      final dynamic payload;
      try {
        payload = jsonDecode(data);
      } on FormatException {
        throw HttpException('Invalid Responses stream event');
      }
      if (payload is! Map) {
        throw HttpException('Invalid Responses stream event');
      }
      final type = payload['type'] ?? event.event;
      // Some SSE servers put the type only in the event field.
      if (payload['type'] == null && type != null) {
        throwIfInBandStreamError(jsonEncode({...payload, 'type': type}));
      }
      if (type == 'response.completed') {
        final response = payload['response'];
        if (response is! Map || response['status'] != 'completed') {
          throw HttpException('Response did not complete successfully');
        }
        throwIfInBandStreamError(jsonEncode(response));
        completed = true;
      }
    }
    if (!completed) {
      throw HttpException('Stream ended without a completed response');
    }
  }

  static Future<void> testConnection(
    ProviderConfig cfg,
    String modelId, {
    bool useStream = false,
    void Function(String)? onRequestUrl,
  }) async {
    if (cfg.isLlamaCpp) {
      onRequestUrl?.call(connectionTestUrl(cfg, modelId));
      await ChatApiService.sendMessageStream(
        config: cfg,
        modelId: modelId,
        messages: const [
          {'role': 'user', 'content': 'hello'},
        ],
        stream: useStream,
        maxTokens: 1,
      ).drain<void>();
      return;
    }
    if (ModelSpecResolver.instance.spec(cfg, modelId).isEmbedding) {
      onRequestUrl?.call(connectionTestUrl(cfg, modelId, useStream: useStream));
      await EmbeddingApiService.embed(
        config: cfg,
        modelId: modelId,
        inputs: const ['hello'],
      );
      return;
    }
    cfg = await ProviderOAuthService.instance.resolve(cfg);
    if (cfg.oauthProvider == OAuthProvider.chatgpt) useStream = true;
    cfg = cfg.forModelProtocol(modelId);
    final kind = ProviderConfig.classify(
      cfg.id,
      explicitType: cfg.providerType,
    );
    onRequestUrl?.call(connectionTestUrl(cfg, modelId, useStream: useStream));
    final client = withCommandCodeSession(
      ProviderOAuthService.instance.authenticatedClient(
        providerHttpClient(cfg),
        cfg,
      ),
      commandCodeSessionId(cfg),
    );
    try {
      if (kind == ProviderKind.openai) {
        final url = Uri.parse(
          resolveRequestUrl(cfg, modelId: modelId, stream: useStream),
        );
        final ov = _modelOverride(cfg, modelId);
        String upstreamId = modelId;
        try {
          final raw = (ov['apiModelId'] ?? ov['api_model_id'])
              ?.toString()
              .trim();
          if (raw != null && raw.isNotEmpty) upstreamId = raw;
        } catch (_) {}
        final Map<String, dynamic> body = cfg.useResponseApi == true
            ? <String, dynamic>{
                'model': upstreamId,
                'input': [
                  {'role': 'user', 'content': 'hello'},
                ],
                if (useStream) 'stream': true,
              }
            : <String, dynamic>{
                'model': upstreamId,
                'messages': [
                  {'role': 'user', 'content': 'hello'},
                ],
                if (useStream) 'stream': true,
              };
        // Merge custom body overrides
        final extra = _customBody(cfg, modelId);
        CustomRequestMerger.applyBody(body, extra);
        // Merge custom headers overrides
        final apiKey = _effectiveApiKey(cfg, modelId);
        final headers = <String, String>{
          'Authorization': 'Bearer $apiKey',
          'Content-Type': 'application/json',
          ...?providerSessionHeaders(cfg),
        };
        headers.addAll(_customHeaders(cfg, modelId));
        final res = await client.post(
          url,
          headers: headers,
          body: jsonEncode(body),
        );
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw HttpException(
            'HTTP ${res.statusCode} ${res.reasonPhrase ?? ''}: ${res.body}',
          );
        }
        // For streaming, verify the response contains SSE data
        if (useStream && cfg.useResponseApi == true) {
          _validateResponsesStream(res.body);
        } else if (useStream) {
          final contentType = res.headers['content-type'] ?? '';
          if (!contentType.contains('text/event-stream') && res.body.isEmpty) {
            throw HttpException('Stream response expected but not received');
          }
        }
        return;
      } else if (kind == ProviderKind.claude) {
        final url = Uri.parse(
          resolveRequestUrl(cfg, modelId: modelId, stream: useStream),
        );
        final ov = _modelOverride(cfg, modelId);
        String upstreamId = modelId;
        try {
          final raw = (ov['apiModelId'] ?? ov['api_model_id'])
              ?.toString()
              .trim();
          if (raw != null && raw.isNotEmpty) upstreamId = raw;
        } catch (_) {}
        final body = <String, dynamic>{
          'model': upstreamId,
          'max_tokens': 8,
          'messages': [
            {'role': 'user', 'content': 'hello'},
          ],
          if (useStream) 'stream': true,
        };
        final extra = _customBody(cfg, modelId);
        CustomRequestMerger.applyBody(body, extra);
        if (cfg.oauthProvider == OAuthProvider.claude) {
          applyClaudeOAuthOutputLimits(
            body,
            maxOutput: ModelSpecResolver.instance.spec(cfg, modelId).maxOutput,
          );
        }
        final headers = <String, String>{
          'x-api-key': _effectiveApiKey(cfg, modelId),
          'anthropic-version': ClaudeProvider.anthropicVersion,
          'Content-Type': 'application/json',
        };
        headers.addAll(_customHeaders(cfg, modelId));
        final res = await client.post(
          url,
          headers: headers,
          body: jsonEncode(body),
        );
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw HttpException(
            'HTTP ${res.statusCode} ${res.reasonPhrase ?? ''}: ${res.body}',
          );
        }
        // For streaming, verify the response contains SSE data
        if (useStream) {
          final contentType = res.headers['content-type'] ?? '';
          if (!contentType.contains('text/event-stream') && res.body.isEmpty) {
            throw HttpException('Stream response expected but not received');
          }
        }
        return;
      } else if (kind == ProviderKind.google) {
        // Generative Language API (default) or Vertex AI when vertexAI == true
        final ov = _modelOverride(cfg, modelId);
        // Resolve upstream/api model id for this logical key when present.
        String upstreamId = modelId;
        try {
          final raw = (ov['apiModelId'] ?? ov['api_model_id'])
              ?.toString()
              .trim();
          if (raw != null && raw.isNotEmpty) upstreamId = raw;
        } catch (_) {}

        final url = resolveRequestUrl(
          cfg,
          modelId: upstreamId,
          stream: useStream,
        );
        final isVertexClaude = cfg.isVertexClaude(modelId);
        final wantsImageOutput = ModelSpecResolver.instance
            .spec(cfg, modelId)
            .output
            .contains(Modality.image);
        final Map<String, dynamic> body = isVertexClaude
            ? <String, dynamic>{
                'anthropic_version': 'vertex-2023-10-16',
                'messages': [
                  {'role': 'user', 'content': 'hello'},
                ],
                'max_tokens': 32,
                if (useStream) 'stream': true,
              }
            : <String, dynamic>{
                'contents': [
                  {
                    'role': 'user',
                    'parts': [
                      {'text': 'hello'},
                    ],
                  },
                ],
                if (wantsImageOutput)
                  'generationConfig': {
                    'responseModalities': ['TEXT', 'IMAGE'],
                  },
              };
        final headers = <String, String>{'Content-Type': 'application/json'};
        final effectiveKey = _effectiveApiKey(cfg, modelId);
        if (cfg.vertexAI == true) {
          final jsonStr = (cfg.serviceAccountJson ?? '').trim();
          if (jsonStr.isNotEmpty) {
            try {
              final token =
                  await GoogleServiceAccountAuth.getAccessTokenFromJson(
                    jsonStr,
                  );
              headers['Authorization'] = 'Bearer $token';
            } catch (_) {}
          } else if (effectiveKey.isNotEmpty) {
            headers['Authorization'] = 'Bearer $effectiveKey';
          }
        } else {
          if (effectiveKey.isNotEmpty) {
            headers['x-goog-api-key'] = effectiveKey;
          }
        }
        headers.addAll(_customHeaders(cfg, modelId));
        final extra = _customBody(cfg, modelId);
        CustomRequestMerger.applyBody(body, extra);
        final res = await client.post(
          Uri.parse(url),
          headers: headers,
          body: jsonEncode(body),
        );
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw HttpException(
            'HTTP ${res.statusCode} ${res.reasonPhrase ?? ''}: ${res.body}',
          );
        }
        // For streaming, verify the response is not empty
        if (useStream && res.body.isEmpty) {
          throw HttpException('Stream response expected but not received');
        }
        return;
      }
    } finally {
      client.close();
    }
  }
}
