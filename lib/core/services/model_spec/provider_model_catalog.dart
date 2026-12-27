import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart' show setEquals;

import '../../models/api_keys.dart';
import '../../providers/model_provider.dart';
import '../../providers/settings_provider.dart';
import '../api_key_manager.dart';
import 'model_list_metadata_cache.dart';
import 'model_spec_resolver.dart';

typedef CatalogRoute = ({String upstream, String groupId});

/// A single discovery session. Per-key membership is needed only while the
/// picker is open. Neither the keys nor the full lists become model overrides.
class ProviderModelCatalog {
  final _models = <String, ModelSpec>{};
  final _membership = <String, Set<String>>{};
  final _failures = <String, Object>{};
  final _groups = <String, Set<String>>{};

  Iterable<String> get failedGroups =>
      _failures.keys.where((id) => !_groups.containsKey(id));

  bool isMissingKey(String groupId) =>
      _failures[groupId] is KeyGroupUnavailable;

  Iterable<({CatalogRoute route, ModelSpec spec})> get entries sync* {
    for (final group in _groups.entries) {
      for (final id in group.value) {
        yield (route: (upstream: id, groupId: group.key), spec: _models[id]!);
      }
    }
  }

  void _add(String groupId, Iterable<ModelSpec> models, {String? keyId}) {
    final group = _groups.putIfAbsent(groupId, () => {});
    final ids = keyId == null ? group : <String>{};
    for (final model in models) {
      if (model.id.trim().isEmpty) continue;
      _models[model.id] = model;
      ids.add(model.id);
    }
    if (keyId != null) {
      group.addAll(ids);
      _membership[keyId] = ids;
    }
  }

  static Future<ProviderModelCatalog> fetch(
    ProviderConfig cfg, {
    CancelToken? cancelToken,
    Future<List<ModelSpec>> Function(ProviderConfig)? load,
    void Function(ProviderModelCatalog)? onFirstResult,
    Future<ProviderConfig?> Function(KeySplit)? onSplit,
  }) async {
    final result = ProviderModelCatalog();
    if (cfg.multiKeyEnabled != true || cfg.isOAuth) {
      result._add(
        '',
        await (load?.call(cfg) ??
            ProviderManager.listModels(cfg, cancelToken: cancelToken)),
      );
      return result;
    }
    final keys = [
      for (final key in cfg.apiKeys ?? const <ApiKeyConfig>[])
        if (key.isEnabled &&
            key.status != ApiKeyStatus.disabled &&
            key.key.trim().isNotEmpty &&
            cfg.groupsById[key.groupId]?.enabled == true)
          key,
    ];
    for (final g in cfg.groupsById.values) {
      if (g.enabled &&
          !keys.any((k) => k.groupId == g.id) &&
          cfg.models.any((id) => cfg.modelGroupId(id) == g.id)) {
        result._failures[g.id] = KeyGroupUnavailable(g.name);
      }
    }
    if (keys.isEmpty) {
      // Prefer a group with saved models over an unused or disabled default.
      final first = cfg.groupsById.values
          .where((group) => group.enabled)
          .firstOrNull;
      throw result._failures.values.firstOrNull ??
          KeyGroupUnavailable(first?.name ?? '');
    }

    // Commit one union to the metadata cache, never one competing replacement
    // per key. Only the first copy of each upstream row is retained.
    final rows = <String, ModelListRow>{};
    final declarations = <String, ChatEndpoints>{};
    final byModel = <String, Map<String, ChatEndpoints>>{};
    var receivedList = false;
    final replace = load == null
        ? await ModelListMetadataCache.instance.startRefresh(
            cfg,
            preserveMissing: () => result._failures.isNotEmpty,
            declarations: declarations,
          )
        : null;
    var next = 0;
    var ready = false;
    Future<void> worker() async {
      while (next < keys.length && cancelToken?.isCancelled != true) {
        final key = keys[next++];
        final single = cfg.copyWith(
          apiKey: key.key,
          multiKeyEnabled: false,
          apiKeys: const [],
        );
        try {
          final models =
              await (load?.call(single) ??
                  ProviderManager.forConfig(single).listModels(
                    single,
                    cancelToken: cancelToken,
                    onRows: (batch) async {
                      receivedList = true;
                      for (final row in batch) {
                        rows.putIfAbsent(row.id, () => row);
                        final endpoints = ChatEndpoints.parse(
                          row.json['supported_endpoint_types'],
                        );
                        if (endpoints != ChatEndpoints.none) {
                          (byModel[row.id] ??= {})[key.id] = endpoints;
                        }
                      }
                    },
                  ));
          result._add(key.groupId, models, keyId: key.id);
          if (!ready && models.isNotEmpty && keys.length > 1) {
            ready = true;
            onFirstResult?.call(result);
          }
        } catch (error) {
          result._failures[key.groupId] = error;
        }
      }
    }

    await Future.wait([
      for (var i = 0; i < 4 && i < keys.length; i++) worker(),
    ]);
    if (cancelToken?.isCancelled == true) throw cancelToken!.cancelError!;
    if (result._groups.isEmpty) throw result._failures.values.first;
    // Finalize the groups before merging declarations. One accepted split
    // can give the same upstream two different protocols without refetching.
    var grouped = cfg;
    if (onSplit != null) {
      for (final split in result.suggestions(cfg)) {
        final next = await onSplit(split);
        if (next == null) break;
        grouped = next;
      }
    }
    if (cancelToken?.isCancelled == true) throw cancelToken!.cancelError!;
    if (replace != null && receivedList) {
      // Group membership determines the eligible keys. With conflicting
      // declarations inside a rotation pool, leave the choice to the user.
      for (final model in byModel.entries) {
        final groups = <String, ChatEndpoints>{};
        for (final key in grouped.apiKeys!) {
          if (result._membership[key.id]?.contains(model.key) != true) continue;
          final endpoints = model.value[key.id] ?? ChatEndpoints.none;
          groups.update(
            key.groupId,
            (existing) => existing == endpoints ? existing : ChatEndpoints.none,
            ifAbsent: () => endpoints,
          );
        }
        declarations[model.key.trim()] = ChatEndpoints.forGroups(groups);
      }
      await replace(rows.values);
      result._models.updateAll(
        // Ollama and static catalogs supply complete specs without HTTP
        // metadata rows. Keep the per-key result for those models.
        (id, model) => rows.containsKey(id)
            ? ModelSpecResolver.instance.spec(
                cfg,
                id,
                displayName: model.displayName,
              )
            : model,
      );
    }
    result.regroup(grouped);
    return result;
  }

  void regroup(ProviderConfig config) {
    _groups.clear();
    for (final group in config.groupsById.values) {
      for (final key in config.apiKeys ?? const <ApiKeyConfig>[]) {
        if (key.groupId != group.id) continue;
        if (_membership[key.id] case final ids?) {
          _groups.putIfAbsent(group.id, () => {}).addAll(ids);
        }
      }
    }
  }

  /// Match an existing logical entry by upstream and group. Keep unsaved
  /// identities stable across toggles, including overrides of removed models.
  Map<CatalogRoute, String> logicalIds(ProviderConfig cfg) =>
      assignLogicalIds(cfg, entries.map((entry) => entry.route));

  static Map<CatalogRoute, String> assignLogicalIds(
    ProviderConfig cfg,
    Iterable<CatalogRoute> routes,
  ) {
    final used = {...cfg.models, ...cfg.modelOverrides.keys};
    final byRoute = <CatalogRoute, String>{};
    for (final id in used) {
      final route = (
        upstream: cfg.upstreamId(id),
        groupId: cfg.modelGroupId(id),
      );
      byRoute.putIfAbsent(route, () => id);
    }
    final result = <CatalogRoute, String>{};
    for (final route in routes) {
      final id = byRoute[route] ?? nextModelKey(used, route.upstream);
      used.add(id);
      result[route] = id;
    }
    return result;
  }

  Iterable<KeySplit> suggestions(ProviderConfig cfg) sync* {
    if (_membership.length < 2 ||
        cfg.dismissedKeySplit == keySetSignature(cfg)) {
      return;
    }
    for (final group in cfg.groupsById.values) {
      if (_failures.containsKey(group.id)) continue;
      final buckets = <KeyBucket>[];
      for (final key in cfg.apiKeys ?? const <ApiKeyConfig>[]) {
        if (key.groupId != group.id) continue;
        final ids = _membership[key.id];
        if (ids == null) continue;
        final match = buckets.where((b) => setEquals(b.ids, ids)).firstOrNull;
        if (match != null) {
          match.keys.add(key);
        } else {
          buckets.add((ids: ids, keys: [key]));
        }
      }
      if (buckets.length > 1) yield KeySplit(group, buckets);
    }
  }
}

String nextModelKey(Set<String> used, String upstream) {
  if (!used.contains(upstream)) return upstream;
  for (var i = 2; ; i++) {
    final candidate = '$upstream#$i';
    if (!used.contains(candidate)) return candidate;
  }
}

String keySetSignature(ProviderConfig cfg) => sha256
    .convert(
      utf8.encode(
        jsonEncode([
          for (final k in cfg.apiKeys ?? const <ApiKeyConfig>[])
            [k.id, k.key, k.groupId, k.isEnabled],
        ]),
      ),
    )
    .toString();

typedef KeyBucket = ({Set<String> ids, List<ApiKeyConfig> keys});

class KeySplit {
  const KeySplit(this.group, this.buckets);
  final ApiKeyGroup group;
  final List<KeyBucket> buckets;

  ProviderConfig apply(ProviderConfig cfg, List<String> names) {
    final groups = [group, for (final name in names) ApiKeyGroup.create(name)];
    final groupForKey = {
      for (var i = 0; i < buckets.length; i++)
        for (final k in buckets[i].keys) k.id: groups[i].id,
    };
    final overrides = Map.of(cfg.modelOverrides);
    for (final id in cfg.models) {
      if (cfg.modelGroupId(id) != group.id) continue;
      final upstream = cfg.upstreamId(id);
      final index = buckets.indexWhere((b) => b.ids.contains(upstream));
      if (index <= 0) continue;
      overrides[id] = {
        ...?overrides[id] as Map?,
        'keyGroupId': groups[index].id,
      };
    }
    return cfg.copyWith(
      apiKeys: [
        // A failed probe against the old mixed group's model does not
        // describe any of the new groups, including the first bucket.
        for (final k in cfg.apiKeys!)
          if (groupForKey[k.id] case final id?)
            k.copyWith(
              groupId: id,
              status: k.status == ApiKeyStatus.error
                  ? ApiKeyStatus.active
                  : null,
            )
          else
            k,
      ],
      keyGroups: [...cfg.keyGroups, ...groups.skip(1)],
      modelOverrides: overrides,
    );
  }
}
