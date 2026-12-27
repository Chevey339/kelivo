import '../models/api_keys.dart';
import '../providers/model_provider.dart';
import '../providers/settings_provider.dart';
import 'api/chat_api_helpers.dart';
import 'api_key_manager.dart';
import 'model_spec/llamacpp_discovery.dart';
import 'model_spec/model_spec_resolver.dart';
import 'model_override_payload_parser.dart';

// Ignore cosmetic edits and changes to unrelated models. Invalidate both
// in-flight and completed tests when their request settings change.
List<Object?> connectionTestSettings(ProviderConfig cfg, String modelId) {
  final model = ModelOverridePayloadParser.modelOverride(
    cfg.modelOverrides,
    modelId,
  );
  return [
    cfg.apiKey,
    cfg.baseUrl,
    cfg.kind,
    cfg.isLlamaCpp,
    cfg.chatPath,
    cfg.useResponseApi,
    cfg.multiKeyEnabled,
    cfg.apiKeys,
    cfg.keyManagement,
    cfg.keyGroups,
    model['keyGroupId'],
    cfg.vertexAI,
    cfg.projectId,
    cfg.location,
    cfg.serviceAccountJson,
    cfg.promptCacheKeyEnabled,
    cfg.aihubmixAppCodeEnabled,
    cfg.claudePromptCachingEnabled,
    cfg.claudePromptCachingTtl,
    cfg.proxyEnabled,
    cfg.proxyType,
    cfg.proxyHost,
    cfg.proxyPort,
    cfg.proxyUsername,
    cfg.proxyPassword,
    cfg.customHeaders,
    cfg.customBody,
    model['type'],
    cfg.upstreamId(modelId),
    model['apiProtocol'],
    model['headers'],
    model['body'],
  ];
}

/// The provider-scoped picker and connection tests support chat and embeddings.
Iterable<String> connectionTestModels(ProviderConfig config) {
  if (!config.enabled) return const [];
  return config.enabledModels.where((id) => _canTest(config, id));
}

bool _canTest(ProviderConfig config, String id) {
  final type = ModelSpecResolver.instance.spec(config, id).type;
  return type == ModelType.chat || type == ModelType.embedding;
}

/// Only probe with a model from the key's own group. A missing model
/// does not imply a bad credential. Merge results into the latest settings.
Future<Set<ApiKeyGroup>> testKeysInGroups(
  SettingsProvider settings,
  String providerId,
  Iterable<ApiKeyConfig> keys,
  String preferred, {
  void Function(ApiKeyGroup group, LlamaCppFailure? failure)? onSkipped,
}) async {
  final cfg = settings.getProviderConfig(providerId);
  final targets = {
    for (final k in keys)
      if (k.isEnabled) k.groupId,
  };
  final models = <String, String>{};
  final preferredGroup = cfg.modelGroupId(preferred);
  if (targets.contains(preferredGroup) &&
      cfg.isModelEnabled(preferred) &&
      _canTest(cfg, preferred)) {
    models[preferredGroup] = preferred;
    targets.remove(preferredGroup);
  }
  for (final id in cfg.enabledModels) {
    if (targets.isEmpty) break;
    final group = cfg.modelGroupId(id);
    if (targets.contains(group) && _canTest(cfg, id)) {
      models[group] = id;
      targets.remove(group);
    }
  }
  final results = <String, ApiKeyConfig>{};
  final missing = <ApiKeyGroup>{};
  for (final key in keys) {
    final live = settings.providerConfigs[providerId];
    if (live == null ||
        live.baseUrl != cfg.baseUrl ||
        live.multiKeyEnabled != true) {
      break;
    }
    final group = live.groupsById[key.groupId];
    if (group == null || !group.enabled || !key.isEnabled) continue;
    final id = models[key.groupId];
    if (id == null) {
      missing.add(group);
      continue;
    }
    if ((live.isLlamaCpp || !identical(live, cfg)) &&
        (!live.isModelEnabled(id) ||
            live.modelGroupId(id) != key.groupId ||
            live.apiKeys?.any(
                  (k) =>
                      k.id == key.id &&
                      k.groupId == key.groupId &&
                      k.key == key.key &&
                      k.isEnabled,
                ) !=
                true)) {
      continue;
    }
    var ok = false;
    try {
      var probe = live.copyWith(
        apiKeys: [key.copyWith(status: ApiKeyStatus.active)],
      );
      if (probe.isLlamaCpp) {
        final auth = 'Bearer ${apiKeyForRequest(probe, id)}';
        final headers = customHeaders(
          probe,
          id,
          baseHeaders: {'Authorization': auth},
        );
        // A custom Authorization override would test a different credential.
        if (!headers.entries.any(
          (e) => e.key.toLowerCase() == 'authorization' && e.value == auth,
        )) {
          throw KeyGroupUnavailable(group.name);
        }
        probe = probe.copyWith(llamaProbeHeaders: headers);
      }
      await ProviderManager.testConnection(probe, id);
      ok = true;
    } on KeyGroupUnavailable {
      onSkipped?.call(group, null);
      continue;
    } on LlamaCppFailure catch (failure) {
      if (failure != LlamaCppFailure.connection &&
          failure != LlamaCppFailure.unauthorized) {
        onSkipped?.call(group, failure);
        continue;
      }
    } catch (_) {}
    final now = DateTime.now().millisecondsSinceEpoch;
    results[key.id] = key.copyWith(
      status: ok ? ApiKeyStatus.active : ApiKeyStatus.error,
      updatedAt: now,
      usage: key.usage.copyWith(
        totalRequests: key.usage.totalRequests + 1,
        successfulRequests: key.usage.successfulRequests + (ok ? 1 : 0),
        failedRequests: key.usage.failedRequests + (ok ? 0 : 1),
        consecutiveFailures: ok ? 0 : key.usage.consecutiveFailures + 1,
        lastUsed: now,
      ),
    );
  }
  if (results.isNotEmpty &&
      settings.providerConfigs[providerId]?.baseUrl == cfg.baseUrl) {
    final current = settings.getProviderConfig(providerId);
    await settings.setProviderConfig(
      providerId,
      current.copyWith(
        apiKeys: [
          for (final key in current.apiKeys ?? const <ApiKeyConfig>[])
            if (results[key.id] case final tested?
                when tested.key == key.key &&
                    tested.groupId == key.groupId &&
                    current.modelGroupId(models[key.groupId]!) == key.groupId)
              key.copyWith(
                status: tested.status,
                usage: tested.usage,
                updatedAt: tested.updatedAt,
              )
            else
              key,
        ],
      ),
    );
  }
  return missing;
}
