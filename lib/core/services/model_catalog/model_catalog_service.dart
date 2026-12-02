import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/settings_provider.dart';
import '../../../utils/app_directories.dart';
import '../network/dio_http_client.dart';
import 'catalog_entry.dart';
import 'media_price_catalog.dart';
import '../../models/media_pricing.dart';
import 'model_catalog_trim.dart';

const String kModelCatalogAssetPath = 'assets/model_catalog/models_dev.json';
const String kModelCatalogAutoUpdatePrefsKey = 'model_catalog_auto_update_v1';
const String kModelCatalogCacheFileName = 'models_dev.json';

const Duration kModelCatalogStaleAfter = Duration(hours: 24);
const Duration kModelCatalogRefreshTimeout = Duration(seconds: 60);

final Uri kModelCatalogRemoteUri = Uri.parse('https://models.dev/api.json');

/// Exact hosts for catalog providers that omit `api` in models.dev.
const Map<String, List<String>> kCatalogExactHostProviders =
    <String, List<String>>{
      'api.openai.com': <String>['openai'],
      'api.anthropic.com': <String>['anthropic'],
      'generativelanguage.googleapis.com': <String>['google'],
      'api.x.ai': <String>['xai'],
      'api.mistral.ai': <String>['mistral'],
      'api.groq.com': <String>['groq'],
      'api.cerebras.ai': <String>['cerebras'],
      'api.cohere.com': <String>['cohere'],
      'api.cohere.ai': <String>['cohere'],
      'api.deepinfra.com': <String>['deepinfra'],
      'api.together.xyz': <String>['togetherai'],
      'api.perplexity.ai': <String>['perplexity'],
      'aihubmix.com': <String>['aihubmix'],
      'api.venice.ai': <String>['venice'],
      'ai-gateway.vercel.sh': <String>['vercel'],
      'gateway.ai.cloudflare.com': <String>['cloudflare-ai-gateway'],
      'api.v0.dev': <String>['v0'],
      'gitlab.com': <String>['gitlab'],
      'cloud.gitlab.com': <String>['gitlab'],
      'ai.salad.cloud': <String>['salad-cloud'],
    };

/// Slash-prefix on aggregator ids → first-party catalog provider id.
///
/// Only includes mappings whose target id exists in the bundled snapshot.
const Map<String, String> kCatalogVendorPrefixToProviderId = <String, String>{
  'openai': 'openai',
  'anthropic': 'anthropic',
  'google': 'google',
  'deepseek': 'deepseek',
  'moonshotai': 'moonshotai',
  'qwen': 'alibaba',
  'x-ai': 'xai',
  'z-ai': 'zai',
  'mistralai': 'mistral',
  'meta-llama': 'meta',
};

/// First-party ranking for global fallback.
///
/// All ids exist in the bundled snapshot.
const List<String> kCatalogFirstPartyPriority = <String>[
  'openai',
  'anthropic',
  'google',
  'google-vertex',
  'deepseek',
  'moonshotai',
  'alibaba',
  'alibaba-cn',
  'zhipuai',
  'zai',
  'xai',
  'mistral',
  'minimax',
  'minimax-cn',
  'volcengine',
  'stepfun',
  'meta',
  'cohere',
  'groq',
  'cerebras',
  'togetherai',
  'fireworks-ai',
  'openrouter',
];

enum CatalogMatchKind { providerExact, providerNormalized, global }

class CatalogMatch {
  const CatalogMatch({
    required this.provider,
    required this.model,
    required this.kind,
    this.inferred = false,
    this.contextWindowHint,
  });

  final CatalogProvider provider;
  final CatalogModel model;
  final CatalogMatchKind kind;
  final bool inferred;
  final int? contextWindowHint;
}

class ModelCatalogService extends ChangeNotifier {
  static final ModelCatalogService instance = ModelCatalogService();

  ModelCatalogService({
    Future<String> Function()? loadBundledJson,
    Future<Directory> Function()? cacheDirectory,
    http.Client Function()? clientFactory,
    Future<SharedPreferences> Function()? prefs,
    Uri? remoteUri,
    DateTime Function()? now,
  }) : _loadBundledJson = loadBundledJson ?? _defaultLoadBundledJson,
       _cacheDirectory = cacheDirectory ?? _defaultCacheDirectory,
       _clientFactory = clientFactory ?? _defaultClientFactory,
       _prefs = prefs ?? SharedPreferences.getInstance,
       _remoteUri = remoteUri ?? kModelCatalogRemoteUri,
       _now = now ?? DateTime.now;

  final Future<String> Function() _loadBundledJson;
  final Future<Directory> Function() _cacheDirectory;
  final http.Client Function() _clientFactory;
  final Future<SharedPreferences> Function() _prefs;
  final Uri _remoteUri;
  final DateTime Function() _now;

  ModelCatalogData? _data;
  int _version = 0;
  bool _refreshing = false;
  String? _lastError;
  String? _mediaPriceError;
  bool _isBundled = true;
  bool _autoUpdate = true;
  bool _prefsLoaded = false;

  Future<void>? _loadInFlight;
  Future<bool>? _refreshInFlight;

  _CatalogIndex? _index;

  ModelCatalogData? get data => _data;
  bool get isLoaded => _data != null;
  int get version => _version;
  bool get refreshing => _refreshing;
  String? get lastError => _lastError;
  String? get mediaPriceError => _mediaPriceError;
  DateTime? get generatedAt => _data?.generatedAt;
  bool get isBundled => _isBundled;
  bool get autoUpdate => _autoUpdate;
  int get providerCount => _data?.providers.length ?? 0;
  int get modelCount {
    final providers = _data?.providers;
    if (providers == null) return 0;
    var total = 0;
    for (final provider in providers.values) {
      total += provider.models.length;
    }
    return total;
  }

  bool get isStale {
    final data = _data;
    if (data == null || _isBundled) {
      return true;
    }
    return _now().toUtc().difference(data.generatedAt.toUtc()) >
        kModelCatalogStaleAfter;
  }

  Future<void> setAutoUpdate(bool value) async {
    final changed = _autoUpdate != value;
    _autoUpdate = value;
    if (changed) {
      notifyListeners();
    }
    try {
      final prefs = await _prefs();
      await prefs.setBool(kModelCatalogAutoUpdatePrefsKey, value);
      _prefsLoaded = true;
    } catch (error) {
      _lastError = error.toString();
    }
  }

  Future<void> ensureLoaded() {
    if (_data != null) {
      return Future<void>.value();
    }
    return _loadInFlight ??= _load().whenComplete(() {
      _loadInFlight = null;
    });
  }

  Future<bool> refresh({bool force = false}) {
    return _refreshInFlight ??= _refresh(force: force).whenComplete(() {
      _refreshInFlight = null;
    });
  }

  Future<void> maybeAutoRefresh() async {
    try {
      await _ensurePrefsLoaded();
      await ensureLoaded();
      if (_autoUpdate && isStale) {
        await refresh();
      }
    } catch (error) {
      _lastError = error.toString();
    }
  }

  List<String> catalogProviderIdsFor(ProviderConfig cfg) {
    if (cfg.vertexAI == true) {
      return const <String>['google-vertex', 'google-vertex-anthropic'];
    }

    final baseUrl = cfg.baseUrl.trim();
    if (baseUrl.isEmpty) {
      return <String>[
        switch (cfg.providerType) {
          ProviderKind.claude => 'anthropic',
          ProviderKind.google => 'google',
          _ => 'openai',
        },
      ];
    }

    final host = hostFromProviderBaseUrl(baseUrl);
    final ids = <String>{};
    if (host != null) {
      ids.addAll(catalogProvidersForHost(host));
      final data = _data;
      if (data != null) {
        for (final provider in data.providers.values) {
          if (provider.apiHost == host) {
            ids.add(provider.id);
          }
        }
      }
    }

    if (ids.isEmpty) {
      if (cfg.providerType == ProviderKind.claude) {
        ids.add('anthropic');
      } else if (cfg.providerType == ProviderKind.google) {
        ids.add('google');
      }
    }

    final list = ids.toList()
      ..sort((a, b) {
        final byLength = a.length.compareTo(b.length);
        return byLength != 0 ? byLength : a.compareTo(b);
      });
    return list;
  }

  /// Models for [providerId] in the currently loaded catalog.
  ///
  /// Uses whatever snapshot is loaded (bundled, cache, or post-refresh).
  /// Returns an empty list when the catalog is not loaded or the provider
  /// is absent. Call [ensureLoaded] first when a load is required.
  List<CatalogModel> modelsOfProvider(String providerId) {
    final provider = _data?.providers[providerId];
    if (provider == null) {
      return const <CatalogModel>[];
    }
    return List<CatalogModel>.of(provider.models.values);
  }

  CatalogMatch? lookup(ProviderConfig cfg, String modelId) {
    if (_data == null) {
      unawaited(ensureLoaded());
      return null;
    }

    final trimmed = modelId.trim();
    if (trimmed.isEmpty) {
      return null;
    }

    final index = _ensureIndex();
    final candidates = catalogProviderIdsFor(cfg);
    return _lookupProvider(index, candidates, trimmed) ??
        _lookupCleaned(index, candidates, trimmed);
  }

  CatalogMatch? _lookupProvider(
    _CatalogIndex index,
    List<String> candidates,
    String id,
  ) =>
      _lookupProviderKey(
        index,
        candidates,
        index.exactByProvider,
        id,
        kind: CatalogMatchKind.providerExact,
      ) ??
      _lookupProviderKey(
        index,
        candidates,
        index.lowerByProvider,
        id.toLowerCase(),
      ) ??
      _lookupProviderKey(
        index,
        candidates,
        index.normalizedByProvider,
        normalizeCatalogModelId(id),
      );

  CatalogMatch? _lookupProviderKey(
    _CatalogIndex index,
    List<String> candidates,
    Map<String, Map<String, CatalogModel>> byProvider,
    String key, {
    CatalogMatchKind kind = CatalogMatchKind.providerNormalized,
  }) {
    for (final providerId in candidates) {
      final model = byProvider[providerId]?[key];
      if (model != null) {
        return CatalogMatch(
          provider: index.providers[providerId]!,
          model: model,
          kind: kind,
        );
      }
    }
    return null;
  }

  CatalogMatch? _lookupCleaned(
    _CatalogIndex index,
    List<String> candidates,
    String raw,
  ) {
    final slash = raw.indexOf('/');
    final mapped = slash > 0
        ? kCatalogVendorPrefixToProviderId[raw
              .substring(0, slash)
              .toLowerCase()]
        : null;
    final providers = mapped == null ? candidates : [mapped];
    var id = _bareCatalogModelId(raw);
    if (id.isEmpty) return null;

    int? contextWindowHint;
    CatalogMatch asCleaned(CatalogMatch match) => CatalogMatch(
      provider: match.provider,
      model: match.model,
      kind: CatalogMatchKind.global,
      inferred: mapped == null,
      contextWindowHint: contextWindowHint,
    );

    while (true) {
      final match =
          _lookupProvider(index, providers, id) ??
          (mapped == null
              ? _lookupGlobal(
                  index,
                  index.globalByNormalized,
                  normalizeCatalogModelId(id),
                )
              : null);
      if (match != null) return asCleaned(match);

      final marker = _windowMarker(id);
      if (marker != null) {
        if (contextWindowHint != null) break;
        contextWindowHint = marker.tokens;
        id = marker.id;
        continue;
      }
      final untagged = _stripChannelTag(id);
      if (untagged == null) break;
      id = untagged;
    }

    final folded = _foldCatalogModelId(id);
    final match =
        _lookupProviderKey(index, providers, index.foldedByProvider, folded) ??
        (mapped == null
            ? _lookupGlobal(index, index.globalByFolded, folded)
            : null);
    if (match != null) return asCleaned(match);
    if (mapped != null ||
        _catalogRouteNames.contains(normalizeCatalogModelId(id)) ||
        _catalogRouteNames.contains(folded)) {
      return null;
    }
    return _lookupGlobal(
      index,
      index.globalByNormalized,
      normalizeCatalogModelId(raw),
    );
  }

  MediaPricing? mediaPrice(ProviderConfig config, String upstreamId) {
    final data = _data;
    if (data == null) {
      unawaited(ensureLoaded());
      return null;
    }
    return data.mediaPrices.lookup(
      catalogProviderIdsFor(config),
      upstreamId,
      canonical: lookup(config, upstreamId)?.model.canonical,
    );
  }

  CatalogModel? listPrice(String modelId) {
    if (_data == null) {
      unawaited(ensureLoaded());
      return null;
    }
    final prices = _ensureIndex().listPrices;
    var id = _bareCatalogModelId(modelId);
    while (id.isNotEmpty) {
      final folded = _foldCatalogModelId(id);
      if (_catalogRouteNames.contains(folded)) return null;
      final model =
          prices[folded] ?? prices[folded.replaceFirst(_requestVariant, '')];
      if (model != null) return model;
      id = _windowMarker(id)?.id ?? _stripChannelTag(id) ?? '';
    }
    return null;
  }

  @visibleForTesting
  void debugSetData(ModelCatalogData data, {bool bundled = false}) {
    _replaceData(data, bundled: bundled);
  }

  CatalogMatch? _lookupGlobal(
    _CatalogIndex index,
    Map<String, List<_IndexedModel>> byKey,
    String key,
  ) {
    if (_catalogRouteNames.contains(key)) return null;
    final matches = byKey[key];
    if (matches == null) return null;

    var best = matches.first;
    for (var i = 1; i < matches.length; i++) {
      if (_compareGlobal(best, matches[i], index) > 0) {
        best = matches[i];
      }
    }
    return CatalogMatch(
      provider: best.provider,
      model: best.model,
      kind: CatalogMatchKind.global,
      inferred: true,
    );
  }

  int _compareGlobal(_IndexedModel a, _IndexedModel b, _CatalogIndex index) {
    final byPriority = _priorityRank(
      a.provider.id,
    ).compareTo(_priorityRank(b.provider.id));
    if (byPriority != 0) {
      return byPriority;
    }
    final byPrefix =
        (_isProviderPrefixMatch(a) ? 0 : 1) -
        (_isProviderPrefixMatch(b) ? 0 : 1);
    if (byPrefix != 0) {
      return byPrefix;
    }
    return (index.insertionOrder[a.provider.id] ?? 1 << 20).compareTo(
      index.insertionOrder[b.provider.id] ?? 1 << 20,
    );
  }

  Future<void> _load() async {
    try {
      await _ensurePrefsLoaded();
      final cacheFile = await _cacheFile();
      if (await cacheFile.exists()) {
        try {
          final parsed = await _parseTrimmedInIsolate(
            await cacheFile.readAsString(),
          );
          _lastError = null;
          _replaceData(parsed, bundled: false);
          return;
        } catch (error) {
          _lastError = error.toString();
          try {
            await cacheFile.delete();
          } catch (_) {}
        }
      }

      final bundled = await _parseTrimmedInIsolate(await _loadBundledJson());
      _lastError = null;
      _replaceData(bundled, bundled: true);
    } catch (error) {
      _lastError = error.toString();
    }
  }

  Future<bool> _refresh({required bool force}) async {
    try {
      await ensureLoaded();
      if (!force && !isStale) {
        return false;
      }

      _setRefreshing(true);
      final generatedAt = _now().toUtc();
      final (models, mediaPrices) = await (
        _downloadCatalog(
          _remoteUri,
          (body) => _parseRemoteModels(body, generatedAt),
          (error) => _lastError = error,
        ),
        _downloadCatalog(
          Uri.parse(mediaPriceCatalogUrl),
          _parseRemoteMediaPrices,
          (error) => _mediaPriceError = error,
        ),
      ).wait;
      final base = models ?? _data;
      if (base == null || (models == null && mediaPrices == null)) {
        _setRefreshing(false);
        return false;
      }
      final data = ModelCatalogData(
        schemaVersion: base.schemaVersion,
        generatedAt: base.generatedAt,
        providers: base.providers,
        mediaPrices:
            mediaPrices ?? _data?.mediaPrices ?? MediaPriceCatalog.empty,
      );
      await _writeCacheAtomically(await _encodeCatalog(data));
      _refreshing = false;
      _replaceData(data, bundled: models == null && _isBundled);
      return models != null;
    } catch (error) {
      _mediaPriceError = _lastError = error.toString();
      _setRefreshing(false);
      return false;
    }
  }

  Future<T?> _downloadCatalog<T>(
    Uri uri,
    Future<T> Function(String) parse,
    void Function(String?) setError,
  ) async {
    final client = _clientFactory();
    try {
      final response = await client
          .get(uri)
          .timeout(kModelCatalogRefreshTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('HTTP ${response.statusCode}', uri: uri);
      }
      final data = await parse(response.body);
      setError(null);
      return data;
    } catch (error) {
      setError(error.toString());
      return null;
    } finally {
      client.close();
    }
  }

  Future<void> _writeCacheAtomically(String json) async {
    final dir = await _cacheDirectory();
    await dir.create(recursive: true);
    final dest = File('${dir.path}/$kModelCatalogCacheFileName');
    final tmp = File('${dest.path}.tmp');
    await tmp.writeAsString(json);
    if (await dest.exists()) {
      await dest.delete();
    }
    await tmp.rename(dest.path);
  }

  Future<File> _cacheFile() async {
    final dir = await _cacheDirectory();
    return File('${dir.path}/$kModelCatalogCacheFileName');
  }

  Future<void> _ensurePrefsLoaded() async {
    if (_prefsLoaded) {
      return;
    }
    try {
      final prefs = await _prefs();
      final value = prefs.getBool(kModelCatalogAutoUpdatePrefsKey) ?? true;
      final changed = _autoUpdate != value;
      _autoUpdate = value;
      if (changed) {
        notifyListeners();
      }
    } catch (error) {
      _lastError = error.toString();
    } finally {
      _prefsLoaded = true;
    }
  }

  void _setRefreshing(bool value) {
    if (_refreshing == value) {
      return;
    }
    _refreshing = value;
    notifyListeners();
  }

  void _replaceData(ModelCatalogData data, {required bool bundled}) {
    _data = data;
    _isBundled = bundled;
    _version += 1;
    _index = null;
    notifyListeners();
  }

  _CatalogIndex _ensureIndex() {
    final data = _data;
    final existing = _index;
    if (data == null) {
      throw StateError('catalog is not loaded');
    }
    if (existing != null && existing.version == _version) {
      return existing;
    }
    final built = _CatalogIndex(version: _version, data: data);
    _index = built;
    return built;
  }
}

class _IndexedModel {
  const _IndexedModel({required this.provider, required this.model});

  final CatalogProvider provider;
  final CatalogModel model;
}

class _CatalogIndex {
  _CatalogIndex({required this.version, required ModelCatalogData data}) {
    var order = 0;
    for (final provider in data.providers.values) {
      providers[provider.id] = provider;
      insertionOrder[provider.id] = order++;
      final exact = <String, CatalogModel>{};
      final lower = <String, CatalogModel>{};
      final normalized = <String, CatalogModel>{};
      final folded = <String, CatalogModel>{};
      for (final model in provider.models.values) {
        exact[model.id] = model;
        lower.putIfAbsent(model.id.toLowerCase(), () => model);
        final norm = normalizeCatalogModelId(model.id);
        normalized.putIfAbsent(norm, () => model);
        final spelling = _foldCatalogModelId(_bareCatalogModelId(model.id));
        if (spelling.isNotEmpty) folded.putIfAbsent(spelling, () => model);
      }
      for (final entry in normalized.entries) {
        globalByNormalized
            .putIfAbsent(entry.key, () => <_IndexedModel>[])
            .add(_IndexedModel(provider: provider, model: entry.value));
      }
      for (final entry in folded.entries) {
        globalByFolded
            .putIfAbsent(entry.key, () => <_IndexedModel>[])
            .add(_IndexedModel(provider: provider, model: entry.value));
      }
      exactByProvider[provider.id] = exact;
      lowerByProvider[provider.id] = lower;
      normalizedByProvider[provider.id] = normalized;
      foldedByProvider[provider.id] = folded;
    }
    _indexListPrices();
  }

  void _indexListPrices() {
    final labs = <(int, CatalogProvider)>[];
    for (final provider in providers.values) {
      final own = provider.models.values.where(
        (model) => sellsOwnModel(provider.id, model.canonical),
      );
      if (own.isEmpty) continue;
      final prefix = '${provider.id.toLowerCase()}/';
      final regional = own.every(
        (model) => !model.canonical!.toLowerCase().startsWith(prefix),
      );
      labs.add((regional ? 1 : 0, provider));
    }
    labs.sort((a, b) {
      final byRegion = a.$1.compareTo(b.$1);
      return byRegion != 0 ? byRegion : a.$2.id.compareTo(b.$2.id);
    });

    final renamed = <String, CatalogModel>{};
    for (final (_, provider) in labs) {
      final aliases = <String, CatalogModel?>{};
      for (final model in provider.models.values) {
        if (!_hasPrice(model)) continue;
        final canonical = model.canonical;
        if (canonical != null && !sellsOwnModel(provider.id, canonical)) {
          continue;
        }
        listPrices.putIfAbsent(
          _foldCatalogModelId(_bareCatalogModelId(model.id)),
          () => model,
        );
        if (canonical == null) continue;
        final name = _foldCatalogModelId(_bareCatalogModelId(canonical));
        for (final alias in {name, name.replaceFirst(_releaseDate, '')}) {
          if (!aliases.containsKey(alias)) {
            aliases[alias] = model;
          } else if (aliases[alias] case final seen?
              when !_samePrice(seen, model)) {
            aliases[alias] = null;
          }
        }
      }
      for (final entry in aliases.entries) {
        if (entry.value case final model?) {
          renamed.putIfAbsent(entry.key, () => model);
        }
      }
    }
    for (final entry in renamed.entries) {
      listPrices.putIfAbsent(entry.key, () => entry.value);
    }

    final offers = <String, Map<(double?, double?), (int, CatalogModel)>>{};
    for (final provider in foldedByProvider.entries) {
      if (provider.key.contains('-plan')) continue;
      for (final entry in provider.value.entries) {
        final model = entry.value;
        if (listPrices.containsKey(entry.key) || !_hasPrice(model)) continue;
        offers
            .putIfAbsent(entry.key, () => {})
            .update(
              (model.costInput, model.costOutput),
              (offer) => (offer.$1 + 1, offer.$2),
              ifAbsent: () => (1, model),
            );
      }
    }
    for (final entry in offers.entries) {
      var total = 0;
      var top = entry.value.values.first;
      for (final offer in entry.value.values) {
        total += offer.$1;
        if (offer.$1 > top.$1) top = offer;
      }
      if (top.$1 >= 3 && top.$1 * 2 > total) listPrices[entry.key] = top.$2;
    }
  }

  final int version;
  final Map<String, CatalogProvider> providers = <String, CatalogProvider>{};
  final Map<String, int> insertionOrder = <String, int>{};
  final Map<String, Map<String, CatalogModel>> exactByProvider =
      <String, Map<String, CatalogModel>>{};
  final Map<String, Map<String, CatalogModel>> lowerByProvider =
      <String, Map<String, CatalogModel>>{};
  final Map<String, Map<String, CatalogModel>> normalizedByProvider =
      <String, Map<String, CatalogModel>>{};
  final Map<String, Map<String, CatalogModel>> foldedByProvider =
      <String, Map<String, CatalogModel>>{};
  final Map<String, List<_IndexedModel>> globalByNormalized =
      <String, List<_IndexedModel>>{};
  final Map<String, List<_IndexedModel>> globalByFolded =
      <String, List<_IndexedModel>>{};
  final Map<String, CatalogModel> listPrices = <String, CatalogModel>{};
}

bool _hasPrice(CatalogModel model) =>
    (model.costInput ?? 0) > 0 || (model.costOutput ?? 0) > 0;

bool _samePrice(CatalogModel a, CatalogModel b) =>
    a.costInput == b.costInput &&
    a.costOutput == b.costOutput &&
    a.costCacheRead == b.costCacheRead &&
    a.costCacheWrite == b.costCacheWrite;

Future<String> _encodeCatalog(ModelCatalogData data) =>
    Isolate.run(() => jsonEncode(data.toJson()));

Future<ModelCatalogData> _parseRemoteModels(
  String body,
  DateTime generatedAt,
) => Isolate.run(() {
  final decoded = jsonDecode(body);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('models.dev payload is not an object');
  }
  final data = parseModelsDevCatalog(decoded, generatedAt: generatedAt);
  if (!_isValidCatalog(data)) {
    throw const FormatException('catalog has no providers or models');
  }
  return data;
});

Future<MediaPriceCatalog> _parseRemoteMediaPrices(String body) =>
    Isolate.run(() {
      final media = jsonDecode(body);
      if (media is! Map) {
        throw const FormatException('invalid media price catalog');
      }
      final prices = MediaPriceCatalog.fromUpstream(media);
      if (prices.length == 0) {
        throw const FormatException('media catalog has no prices');
      }
      return prices;
    });

Future<ModelCatalogData> _parseTrimmedInIsolate(String json) {
  return Isolate.run(() {
    final decoded = jsonDecode(json);
    if (decoded is! Map) {
      throw const FormatException('catalog is not an object');
    }
    return parseTrimmedCatalog(Map<String, dynamic>.from(decoded));
  });
}

bool _isValidCatalog(ModelCatalogData data) {
  if (data.providers.isEmpty) {
    return false;
  }
  for (final provider in data.providers.values) {
    if (provider.models.isNotEmpty) {
      return true;
    }
  }
  return false;
}

int _priorityRank(String providerId) {
  final index = kCatalogFirstPartyPriority.indexOf(providerId);
  return index < 0 ? kCatalogFirstPartyPriority.length : index;
}

bool _isProviderPrefixMatch(_IndexedModel entry) {
  final providerId = entry.provider.id.toLowerCase();
  if (providerId.isEmpty) {
    return false;
  }
  if (entry.model.id.toLowerCase().startsWith(providerId)) {
    return true;
  }
  final family = entry.model.family;
  return family != null && family.toLowerCase().startsWith(providerId);
}

const _catalogRouteNames = {'auto', 'default', 'free'};

String _bareCatalogModelId(String id) {
  final path = id.split('/');
  // When a slash is present, the first segment identifies the relay/vendor.
  for (var i = path.length - 1; i >= (path.length == 1 ? 0 : 1); i--) {
    final segment = path[i].trim();
    if (segment.isNotEmpty) return segment.toLowerCase();
  }
  return '';
}

final _tagEdges = RegExp(r'^[\s_.·-]+|[\s_.·-]+$');
final _letter = RegExp(r'\p{L}', unicode: true);
const _tagPairs = [('(', ')'), ('[', ']'), ('（', '）'), ('【', '】'), ('「', '」')];
const _parenthesizedVariants = {
  'preview',
  'thinking',
  'beta',
  'free',
  'experimental',
};

String? _stripChannelTag(String id) {
  for (final (open, close) in _tagPairs) {
    if (id.endsWith(close)) {
      final start = id.lastIndexOf(open);
      if (start > 0 && (open != '[' || id[start - 1].trim().isEmpty)) {
        final tag = id.substring(start + 1, id.length - 1).trim();
        if ((open != '(' && open != '（') ||
            !_parenthesizedVariants.contains(tag)) {
          final base = id.substring(0, start).replaceAll(_tagEdges, '');
          return _letter.hasMatch(base) ? base : null;
        }
      }
    }
    if (id.startsWith(open)) {
      final end = id.indexOf(close);
      if (end > 0 && end < id.length - 1) {
        final tag = id.substring(1, end).trim();
        if ((open != '(' && open != '（') ||
            !_parenthesizedVariants.contains(tag)) {
          final base = id.substring(end + 1).replaceAll(_tagEdges, '');
          return _letter.hasMatch(base) ? base : null;
        }
      }
    }
  }
  return null;
}

final _windowSuffix = RegExp(r'\[(\d+(?:\.\d*)?|\.\d+)([km])\]$');

({String id, int tokens})? _windowMarker(String id) {
  final match = _windowSuffix.firstMatch(id);
  if (match == null || match.start == 0) return null;
  final base = id.substring(0, match.start);
  if (_tagEdges.allMatches(base).any((edge) => edge.end == base.length)) {
    return null;
  }
  final parts = match[1]!.split('.');
  final precision = match[2] == 'm' ? 6 : 3;
  final fraction = parts.length > 1 ? parts[1] : '';
  final scaled = fraction.padRight(precision, '0').substring(0, precision);
  final tokens = int.tryParse('${parts[0]}$scaled');
  return tokens == null || tokens <= 0 ? null : (id: base, tokens: tokens);
}

final _modelGaps = RegExp(r'[\s_-]+');
final _edgeDashes = RegExp(r'^-+|-+$');
final _versionSeparator = RegExp(r'(?<=\d)[.p](?=\d)');
final _snapshotSuffix = RegExp(
  r'[-@](?:20\d{6}|(?:2[3-9]|3\d)(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01]))$',
);

final _releaseDate = RegExp(r'-(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])$');
final _requestVariant = RegExp(
  r'-(?:thinking|nothinking|minimal|low|medium|high|xhigh|latest)$',
);

String _foldCatalogModelId(String bareId) => normalizeCatalogModelId(bareId)
    .replaceAll(_modelGaps, '-')
    .replaceAll(_edgeDashes, '')
    .replaceAll(_versionSeparator, '-')
    .replaceFirst(_snapshotSuffix, '');

String normalizeCatalogModelId(String id) {
  var value = id.trim().toLowerCase();
  if (value.endsWith(':free')) {
    value = value.substring(0, value.length - 5);
  }
  final at = value.lastIndexOf('@');
  if (at >= 0) {
    final suffix = value.substring(at + 1);
    if (suffix.isNotEmpty && _isDigits(suffix)) {
      value = value.substring(0, at);
    }
  }
  return value;
}

bool _isDigits(String value) {
  for (var i = 0; i < value.length; i++) {
    final code = value.codeUnitAt(i);
    if (code < 48 || code > 57) {
      return false;
    }
  }
  return true;
}

String? hostFromProviderBaseUrl(String baseUrl) {
  final raw = baseUrl.trim();
  if (raw.isEmpty) {
    return null;
  }
  final parsed = Uri.tryParse(raw);
  if (parsed != null && parsed.host.isNotEmpty) {
    return parsed.host.toLowerCase();
  }
  final withScheme = Uri.tryParse(raw.contains('://') ? raw : 'https://$raw');
  if (withScheme != null && withScheme.host.isNotEmpty) {
    return withScheme.host.toLowerCase();
  }
  return null;
}

List<String> catalogProvidersForHost(String host) {
  final exact = kCatalogExactHostProviders[host];
  if (exact != null) {
    return exact;
  }
  if (host == 'aiplatform.googleapis.com' ||
      host.endsWith('.aiplatform.googleapis.com') ||
      host.endsWith('-aiplatform.googleapis.com')) {
    return const <String>['google-vertex', 'google-vertex-anthropic'];
  }
  if (host.endsWith('.openai.azure.com')) {
    return const <String>['azure'];
  }
  if (host.endsWith('.cognitiveservices.azure.com')) {
    return const <String>['azure-cognitive-services'];
  }
  if (host.startsWith('bedrock-runtime.') && host.endsWith('.amazonaws.com')) {
    return const <String>['amazon-bedrock'];
  }
  if (host.endsWith('.aihubmix.com')) {
    return const <String>['aihubmix'];
  }
  if (host == 'ai.salad.cloud' || host.endsWith('.salad.cloud')) {
    return const <String>['salad-cloud'];
  }
  if (host.endsWith('.gitlab.com')) {
    return const <String>['gitlab'];
  }
  if (host.endsWith('.ml.cloud.ibm.com')) {
    return const <String>['watsonx'];
  }
  return const <String>[];
}

Future<String> _defaultLoadBundledJson() {
  return rootBundle.loadString(kModelCatalogAssetPath, cache: false);
}

Future<Directory> _defaultCacheDirectory() async {
  final support = Platform.isWindows
      ? await AppDirectories.getAppDataDirectory()
      : await getApplicationSupportDirectory();
  return Directory('${support.path}/model_catalog');
}

http.Client _defaultClientFactory() {
  return DioHttpClient(
    timeout: kModelCatalogRefreshTimeout,
    logMode: HttpLogMode.disabled,
  );
}
