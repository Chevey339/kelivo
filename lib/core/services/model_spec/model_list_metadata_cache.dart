import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart'
    show ChangeNotifier, debugPrint, mapEquals;
import 'package:shared_preferences/shared_preferences.dart';

import '../../database/business_settings_router.dart';
import '../../models/model_spec.dart';
import '../../models/media_creation.dart' show MediaMode;
import '../../models/provider_oauth.dart';
import '../../providers/settings_provider.dart';
import '../media/media_model_overrides.dart';
import '../media/tokendance_media_protocol.dart';
import '../media/openrouter_media_catalog.dart';

typedef ModelListRow = ({String id, Map<dynamic, dynamic> json});
typedef ModelListRefresh = Future<void> Function(Iterable<ModelListRow> rows);

/// Additional catalog outputs, independent of the protocols available for sending requests.
typedef ModelListOutputs = ({
  bool text,
  bool image,
  bool video,
  bool decision,
  bool embedding,
});

/// Keep a value-equal, compact set in the metadata cache. Unknown endpoint
/// types (e.g. image generation) do not advertise a chat protocol.
class ChatEndpoints {
  const ChatEndpoints._(this._bits, [this._groups]);
  final int _bits;
  final Map<String, int>? _groups;

  /// An absent group must not inherit a declaration from a group that
  /// happened to return a list, even if all successful lists agreed.
  factory ChatEndpoints.forGroups(Map<String, ChatEndpoints> values) {
    if (values.values.every((v) => v == none)) return none;
    return ChatEndpoints._(0, {
      for (final e in values.entries) e.key: e.value._bits,
    });
  }

  ChatEndpoints forGroup(String id) =>
      _groups == null ? this : ChatEndpoints._(_groups[id] ?? 0);

  @override
  bool operator ==(Object other) =>
      other is ChatEndpoints &&
      other._bits == _bits &&
      mapEquals(other._groups, _groups);
  @override
  int get hashCode => Object.hash(_bits, _groups?.length);

  static const none = ChatEndpoints._(0);

  factory ChatEndpoints.parse(Object? values) {
    if (values is! List) return none;
    var mask = 0;
    for (final value in values) {
      final protocol = value == 'openai-response'
          ? ChatProtocol.responses
          : ChatProtocol.parse(value);
      if (protocol != null) mask |= 1 << protocol.index;
    }
    return mask == 0 ? none : ChatEndpoints._(mask);
  }

  bool supports(ChatProtocol protocol) => _bits & (1 << protocol.index) != 0;
  Object toJson() => _groups == null
      ? _names
      : {
          for (final entry in _groups.entries)
            entry.key: ChatEndpoints._(entry.value)._names,
        };
  List<String> get _names => [
    for (final p in ChatProtocol.values)
      if (supports(p)) p.name,
  ];

  ChatProtocol? suggested(String upstream, ChatProtocol fallback) {
    if (this == none) return null;
    final family = upstream.toLowerCase().split('/').last;
    final native = family.startsWith('claude-')
        ? ChatProtocol.anthropic
        : family.startsWith('gemini-')
        ? ChatProtocol.gemini
        : null;
    if (native != null && supports(native)) {
      return native == fallback ? null : native;
    }
    if (supports(fallback)) return null;
    if (_bits == 1 << ChatProtocol.responses.index) {
      return ChatProtocol.responses;
    }
    return null;
  }
}

typedef ModelListMetadata = ({
  ChatEndpoints endpoints,
  ModelListOutputs? catalogOutputs,
  int? contextWindow,
  int? maxOutput,
  ModelPricing? pricing,
  TokenDanceMediaProtocol? mediaProtocol,
  MediaApiProtocol? relayVideo,
  OpenRouterMediaModel? openRouterMedia,
});

/// Metadata reported by a provider's model list, separate from manual edits.
class ModelListMetadataCache extends ChangeNotifier {
  ModelListMetadataCache({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  static final instance = ModelListMetadataCache();
  final Future<SharedPreferences> Function() _preferences;
  final _providers = <String, _ProviderModels>{};
  final _scopes = Expando<String>();
  Future<void>? _loadFuture;
  Future<void>? _writes;
  bool _loaded = false;
  int _version = 0;

  int get version => _version;

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loadFuture ??= _load().whenComplete(() {
      _loaded = true;
      _loadFuture = null;
    });
  }

  ModelListMetadata? lookup(ProviderConfig cfg, String modelId) {
    final models = _providers[cfg.id];
    if (models == null || models.exact.isEmpty || models.scope != _scope(cfg)) {
      return null;
    }
    final id = modelId.trim();
    return models.exact.containsKey(id)
        ? models.exact[id]
        : models.byLowercase[id.toLowerCase()];
  }

  Map<String, OpenRouterMediaModel> openRouterCatalog(
    ProviderConfig cfg,
    MediaMode mode,
  ) {
    final cached = _providers[cfg.id];
    if (cached == null || cached.scope != _scope(cfg)) return {};
    return {
      for (final entry in cached.exact.entries)
        if (entry.value?.openRouterMedia case final media?
            when media.mode == mode)
          entry.key: media,
    };
  }

  Future<ModelListRefresh> startRefresh(
    ProviderConfig cfg, {
    bool Function()? preserveMissing,
    Map<String, ChatEndpoints>? declarations,
  }) async {
    final provider = _providers.putIfAbsent(cfg.id, _ProviderModels.new);
    final request = ++provider.started;
    final scope = _scope(cfg);
    await ensureLoaded();
    final pricingPerToken =
        Uri.tryParse(cfg.baseUrl.trim())?.host.toLowerCase() ==
        'ai-gateway.vercel.sh';
    final host = Uri.tryParse(cfg.baseUrl)?.host;
    return (rows) async {
      if (!identical(_providers[cfg.id], provider) ||
          request <= provider.latestSuccess) {
        return;
      }
      provider.latestSuccess = request;
      final entries = <String, ModelListMetadata?>{};
      for (final row in rows) {
        final id = row.id.trim();
        if (id.isEmpty) continue;
        final metadata = parseModelListMetadata(
          row.json,
          modelId: id,
          advertisedChat: declarations?[id],
          host: host,
          pricingPerToken: pricingPerToken,
          relayVideo: MediaApiProtocol.advertisedRelayVideo(
            id,
            row.json['supported_endpoint_types'],
          ),
          advertisedProtocol: TokenDanceMediaProtocol.isHost(host)
              ? TokenDanceMediaProtocol.advertised(
                  id.toLowerCase(),
                  row.json['supported_protocols'],
                )
              : null,
          openRouterMedia: OpenRouterMediaModel.isHost(host)
              ? OpenRouterMediaModel.fromJson(row.json['openrouter_media'])
              : null,
        );
        entries.putIfAbsent(id, () => metadata);
      }
      if (preserveMissing?.call() == true && provider.scope == scope) {
        final configured = cfg.models.map(cfg.upstreamId).toSet();
        for (final old in provider.exact.entries) {
          if (configured.contains(old.key)) {
            entries.putIfAbsent(old.key, () => old.value);
          }
        }
      }
      if (provider.replace(scope, entries)) {
        _notifyChanged();
        await _save();
      }
    };
  }

  Future<void> clearProvider(String providerId) {
    if (!_loaded) {
      _providers.remove(providerId);
      return ensureLoaded().then((_) => clearProvider(providerId));
    }
    final removed = _providers.remove(providerId);
    if (removed == null || removed.exact.isEmpty) return Future<void>.value();
    _notifyChanged();
    return _save();
  }

  void _notifyChanged() {
    _version++;
    notifyListeners();
  }

  Future<void> _load() async {
    try {
      final prefs = await _preferences();
      final raw = prefs.getString(
        BusinessKeyRegistry.modelListMetadataCacheKey,
      );
      if (raw == null) return;
      final data = jsonDecode(raw);
      if (data is! Map) return;
      final mediaProtocols = TokenDanceMediaProtocol.values.asNameMap();
      final videoProtocols = MediaApiProtocol.values.asNameMap();
      var changed = false;
      for (final provider in data.entries) {
        final id = provider.key;
        if (id is! String || provider.value is! Map) continue;
        final stored = provider.value as Map;
        final scope = stored['scope'];
        final models = stored['models'];
        if (scope is! String || models is! Map) continue;
        final entries = <String, ModelListMetadata?>{};
        for (final model in models.entries) {
          if (model.key is! String || model.value is! Map) continue;
          final fields = model.value as Map;
          final endpoints = fields['supported_endpoint_types'];
          entries[model.key as String] = parseModelListMetadata(
            fields,
            advertisedChat: endpoints is Map
                ? ChatEndpoints.forGroups({
                    for (final e in endpoints.entries)
                      e.key as String: ChatEndpoints.parse(e.value),
                  })
                : null,
            advertisedProtocol: mediaProtocols[fields['media_protocol']],
            relayVideo: videoProtocols[fields['relay_video']],
            openRouterMedia: OpenRouterMediaModel.fromJson(
              fields['openrouter_media'],
            ),
          );
        }
        if (_providers
            .putIfAbsent(id, _ProviderModels.new)
            .replace(scope, entries)) {
          changed = true;
        }
      }
      if (changed) _notifyChanged();
    } catch (error) {
      debugPrint('Failed to load model list metadata (${error.runtimeType})');
    }
  }

  Future<void> _save() {
    final pending = _writes;
    final write = pending == null ? _write() : pending.then((_) => _write());
    _writes = write;
    return write.whenComplete(() {
      if (identical(_writes, write)) _writes = null;
    });
  }

  Future<void> _write() async {
    try {
      final prefs = await _preferences();
      final data = {
        for (final provider in _providers.entries)
          if (provider.value.exact.isNotEmpty)
            provider.key: {
              'scope': provider.value.scope,
              'models': {
                for (final entry in provider.value.exact.entries)
                  entry.key: {
                    if (entry.value?.endpoints case final endpoints?
                        when endpoints != ChatEndpoints.none)
                      'supported_endpoint_types': endpoints.toJson(),
                    if (entry.value?.contextWindow case final context?)
                      'context_window': context,
                    if (entry.value?.maxOutput case final output?)
                      'max_output': output,
                    if (entry.value?.pricing case final pricing?)
                      'cost': pricing.toJson(),
                    if (entry.value?.catalogOutputs case final outputs?)
                      'output_modalities': [
                        if (outputs.text) 'text',
                        if (outputs.image) 'image',
                        if (outputs.video) 'video',
                        if (outputs.decision) 'decisions',
                        if (outputs.embedding) 'embeddings',
                      ],
                    if (entry.value?.mediaProtocol case final protocol?)
                      'media_protocol': protocol.name,
                    if (entry.value?.relayVideo case final protocol?)
                      'relay_video': protocol.name,
                    if (entry.value?.openRouterMedia case final media?)
                      'openrouter_media': media.toJson(),
                  },
              },
            },
      };
      if (!await prefs.setString(
        BusinessKeyRegistry.modelListMetadataCacheKey,
        jsonEncode(data),
      )) {
        debugPrint('Failed to save model list metadata');
      }
    } catch (error) {
      debugPrint('Failed to save model list metadata (${error.runtimeType})');
    }
  }

  // A restored config can reuse an ID with a different endpoint or account.
  String _scope(ProviderConfig cfg) => _scopes[cfg] ??= _hashScope(cfg);

  static String _hashScope(ProviderConfig cfg) {
    final oauth = cfg.oauthProvider;
    final vertex =
        oauth == null &&
        cfg.kind == ProviderKind.google &&
        cfg.vertexAI == true;
    final identity = oauth != null
        ? [oauth.name, oauth.baseUrl, cfg.oauthCredentials?.sessionId]
        : [
            (cfg.modelListOrigin?.kind ?? cfg.kind).name,
            (cfg.modelListOrigin?.baseUrl ?? cfg.baseUrl).trim(),
            vertex,
            if (vertex) ...[cfg.projectId, cfg.location],
          ];
    return sha256.convert(utf8.encode(jsonEncode(identity))).toString();
  }
}

class _ProviderModels {
  String? scope;
  var exact = <String, ModelListMetadata?>{};
  var byLowercase = <String, ModelListMetadata>{};
  int started = 0;
  int latestSuccess = 0;

  bool replace(String scope, Map<String, ModelListMetadata?> entries) {
    final lower = <String, ModelListMetadata>{};
    for (final entry in entries.entries) {
      final metadata = entry.value;
      if (metadata != null) {
        lower.putIfAbsent(entry.key.toLowerCase(), () => metadata);
      }
    }
    if (lower.isEmpty) entries.clear();
    final nextScope = entries.isEmpty ? null : scope;
    if (this.scope == nextScope &&
        mapEquals(exact, entries) &&
        mapEquals(byLowercase, lower)) {
      return false;
    }
    this.scope = nextScope;
    exact = entries;
    byLowercase = lower;
    return true;
  }
}

final _jevId = RegExp(
  r'^(?:(?:bocha|ateve)-)?jev(?:[-_](?:latest|preview|v?\d+(?:[._-]\d+)*[bm]?))?(?::[a-z0-9_-]+)?$',
  caseSensitive: false,
);

/// The catalog can advertise outputs that do not have a chat or creation adapter.
ModelListOutputs? _catalogOutputs(
  Map row,
  String? id,
  String? host,
  OpenRouterMediaModel? media,
) {
  final architecture = row['architecture'];
  final modalities = row['modalities'];
  final raw =
      (architecture is Map ? architecture['output_modalities'] : null) ??
      row['output_modalities'] ??
      (modalities is Map ? modalities['output'] : null);
  final outputs = raw is List ? raw : const [];
  // Compatible catalogs can use "model" as the object type for every entry.
  final type =
      row['model_type'] ?? (row['type'] == 'model' ? null : row['type']);
  final protocols = row['supported_protocols'] is List
      ? row['supported_protocols'] as List
      : const [];
  // The native Decisions endpoint shares its model ID with Responses and Chat.
  final nativeLuna = host == 'api.openai.com' && id == 'gpt-6-luna';
  final decisionType = const {
    'decision',
    'decisions',
    'evaluation',
  }.contains(type);
  final decisionOutput =
      outputs.contains('decision') || outputs.contains('decisions');
  final embeddingType = type == 'embedding' || type == 'embeddings';
  final embeddingOutput =
      outputs.contains('embedding') || outputs.contains('embeddings');
  final image =
      type == 'image' ||
      outputs.contains('image') ||
      media?.mode == MediaMode.image;
  final questions = switch (row['capabilities']) {
    {'questions': final List kinds} => kinds,
    _ => const [],
  };
  final idOnly = type == null && outputs.isEmpty && protocols.isEmpty;
  final shortId = idOnly ? id?.split('/').last : null;
  final decision =
      nativeLuna ||
      decisionType ||
      decisionOutput ||
      questions.any(const {'choice', 'score', 'noul'}.contains) ||
      protocols.contains('typesafe:systemone') ||
      (shortId != null &&
          (_jevId.hasMatch(shortId) || shortId == 'gpt-6-luna-decisions'));
  final video =
      type == 'video' ||
      outputs.contains('video') ||
      media?.mode == MediaMode.video ||
      TokenDanceMediaProtocol.advertisesVideo(protocols);
  final embedding = embeddingType || embeddingOutput;
  if (!decision && !video && !embedding && !image) return null;
  final text =
      nativeLuna ||
      type == 'chat' ||
      type == 'text' ||
      type == 'language' ||
      // Gateways can label a dedicated evaluation or embedding result as text.
      (outputs.contains('text') &&
          (!decisionType || decisionOutput) &&
          (!embeddingType || embeddingOutput)) ||
      media?.fields['chat'] == true ||
      TokenDanceMediaProtocol.advertisesChat(protocols);
  return (
    text: text,
    image: image,
    video: video,
    decision: decision,
    embedding: embedding,
  );
}

ModelListMetadata? parseModelListMetadata(
  Map row, {
  String? modelId,
  String? host,
  bool pricingPerToken = false,
  ChatEndpoints? advertisedChat,
  TokenDanceMediaProtocol? advertisedProtocol,
  MediaApiProtocol? relayVideo,
  OpenRouterMediaModel? openRouterMedia,
}) {
  final endpoints =
      advertisedChat ?? ChatEndpoints.parse(row['supported_endpoint_types']);
  final outputs = _catalogOutputs(row, modelId, host, openRouterMedia);
  final top = row['top_provider'];
  final limit = row['limit'];
  final pricing = row['pricing'];
  final cost = row['cost'];
  final contextWindow =
      parseModelListTokenLimit(row['context_length']) ??
      parseModelListTokenLimit(row['context_window']) ??
      parseModelListTokenLimit(row['max_context_length']) ??
      parseModelListTokenLimit(row['max_context_window']) ??
      parseModelListTokenLimit(top is Map ? top['context_length'] : null) ??
      parseModelListTokenLimit(limit is Map ? limit['context'] : null) ??
      parseModelListTokenLimit(row['inputTokenLimit']) ??
      parseModelListTokenLimit(row['input_token_limit']);
  final maxOutput =
      parseModelListTokenLimit(row['max_output']) ??
      parseModelListTokenLimit(row['max_output_tokens']) ??
      parseModelListTokenLimit(row['maxOutput']) ??
      parseModelListTokenLimit(row['max_completion_tokens']) ??
      parseModelListTokenLimit(
        top is Map ? top['max_completion_tokens'] : null,
      ) ??
      parseModelListTokenLimit(limit is Map ? limit['output'] : null) ??
      parseModelListTokenLimit(row['outputTokenLimit']) ??
      parseModelListTokenLimit(row['output_token_limit']);

  final inputPrice =
      _price(pricing is Map ? pricing['prompt'] : null, perToken: true) ??
      _price(
        pricing is Map ? pricing['input'] : null,
        perToken: pricingPerToken,
      ) ??
      _price(cost is Map ? cost['input'] : null);
  final outputPrice =
      _price(pricing is Map ? pricing['completion'] : null, perToken: true) ??
      _price(
        pricing is Map ? pricing['output'] : null,
        perToken: pricingPerToken,
      ) ??
      _price(cost is Map ? cost['output'] : null);
  if (endpoints == ChatEndpoints.none &&
      outputs == null &&
      contextWindow == null &&
      maxOutput == null &&
      inputPrice == null &&
      outputPrice == null &&
      advertisedProtocol == null &&
      relayVideo == null &&
      openRouterMedia == null) {
    return null;
  }
  return (
    endpoints: endpoints,
    catalogOutputs: outputs,
    mediaProtocol: advertisedProtocol,
    relayVideo: relayVideo,
    openRouterMedia: openRouterMedia,
    contextWindow: contextWindow,
    maxOutput: maxOutput,
    pricing: inputPrice != null || outputPrice != null
        ? ModelPricing(input: inputPrice, output: outputPrice)
        : null,
  );
}

int? parseModelListTokenLimit(Object? value) {
  final n = _number(value);
  if (n == null ||
      !n.isFinite ||
      n < 1024 ||
      n > 10000000 ||
      n != n.truncateToDouble()) {
    return null;
  }
  return n.toInt();
}

double? _number(Object? value) => switch (value) {
  num n => n.toDouble(),
  String s => double.tryParse(s),
  _ => null,
};

double? _price(Object? value, {bool perToken = false}) {
  final n = _number(value);
  if (n == null || n < 0) return null;
  // ModelPricing stores rates per million tokens.
  final price = perToken ? n * 1000000 : n;
  return price.isFinite ? price : null;
}
