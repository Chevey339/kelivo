import 'dart:math';
import '../models/api_keys.dart';
import '../providers/settings_provider.dart';

class KeyGroupUnavailable implements Exception {
  const KeyGroupUnavailable(this.group);
  final String group;

  @override
  String toString() =>
      'No available API key in group "${group.isEmpty ? 'Default' : group}".';
}

class KeySelectionResult {
  final ApiKeyConfig? key;
  final String reason;
  const KeySelectionResult(this.key, this.reason);
}

class ApiKeyManager {
  static final ApiKeyManager _instance = ApiKeyManager._internal();
  factory ApiKeyManager() => _instance;
  ApiKeyManager._internal();

  static const _builtInKeyMask = 'kelivo';
  static const _kelivoPayload = <int>[
    24,
    14,
    65,
    2,
    69,
    3,
    2,
    19,
    92,
    54,
    41,
    12,
    3,
    81,
    91,
    54,
    41,
    9,
    25,
    86,
    95,
  ];

  static const _seanTrialPayload = <int>[
    24,
    14,
    65,
    36,
    33,
    23,
    62,
    31,
    31,
    63,
    50,
    9,
    92,
    8,
    40,
    30,
    24,
    3,
    32,
    20,
    89,
    34,
    21,
    27,
    4,
    41,
    45,
    15,
    78,
    38,
    40,
    40,
    93,
    43,
    58,
    9,
    40,
    82,
    47,
    81,
    70,
    14,
    14,
    39,
    57,
    6,
    37,
    1,
    29,
    6,
    27,
  ];

  final _roundRobinIndexMap = <(String, String), int>{};
  final Map<String, int> _keyUsageMap = {};

  String effectiveKeyForProvider(ProviderConfig provider, {String? modelId}) {
    final groupId = modelId == null ? '' : provider.modelGroupId(modelId);
    if (provider.multiKeyEnabled == true || groupId.isNotEmpty) {
      if (provider.multiKeyEnabled == true) {
        final selected = selectForProvider(provider, groupId: groupId);
        if (selected.key != null) return selected.key!.key;
      }
      throw KeyGroupUnavailable(provider.groupsById[groupId]?.name ?? groupId);
    }
    if (provider.isLlamaCpp || provider.apiKey.trim().isNotEmpty) {
      return provider.apiKey;
    }
    final uri = Uri.tryParse(provider.baseUrl);
    if (uri == null || uri.scheme != 'https' || uri.port != 443) {
      return provider.apiKey;
    }
    final payload = switch (uri.host) {
      'api.psycheas.top' => _kelivoPayload,
      'speed.toter.me'
          when provider.id == 'Sean AI' &&
              provider.providerType == ProviderKind.openai &&
              (uri.path == '/v1' || uri.path == '/v1/') =>
        _seanTrialPayload,
      _ => null,
    };
    if (payload == null) return provider.apiKey;

    // Decode only for requests; keep built-in keys out of saved settings.
    final mask = _builtInKeyMask.codeUnits;
    return String.fromCharCodes([
      for (var i = 0; i < payload.length; i++)
        payload[i] ^ mask[i % mask.length],
    ]);
  }

  KeySelectionResult selectForProvider(
    ProviderConfig provider, {
    String groupId = '',
  }) {
    if (provider.groupsById[groupId]?.enabled != true) {
      return const KeySelectionResult(null, 'group_disabled');
    }
    final available = [
      for (final k in provider.apiKeys ?? const <ApiKeyConfig>[])
        if (k.groupId == groupId &&
            k.isEnabled &&
            k.status == ApiKeyStatus.active &&
            k.key.trim().isNotEmpty)
          k,
    ];
    if (available.isEmpty) {
      return const KeySelectionResult(null, 'no_available_keys');
    }

    final strategy =
        provider.keyManagement?.strategy ?? LoadBalanceStrategy.roundRobin;
    if (available.length == 1) {
      return KeySelectionResult(available.single, 'strategy_${strategy.name}');
    }
    ApiKeyConfig chosen;
    switch (strategy) {
      case LoadBalanceStrategy.priority:
        available.sort((a, b) => a.priority.compareTo(b.priority));
        chosen = available.first;
        break;
      case LoadBalanceStrategy.leastUsed:
        int uses(ApiKeyConfig k) =>
            k.usage.totalRequests + (_keyUsageMap[k.id] ?? 0);
        chosen = available.reduce((a, b) => uses(a) <= uses(b) ? a : b);
        recordKeyUsage(chosen.id, true);
        break;
      case LoadBalanceStrategy.random:
        chosen = available[Random().nextInt(available.length)];
        break;
      case LoadBalanceStrategy.roundRobin:
        final route = (provider.id, groupId);
        final cur =
            _roundRobinIndexMap[route] ??
            (provider.keyManagement?.roundRobinIndex ?? 0);
        final idx = cur % available.length;
        chosen = available[idx];
        final next = (idx + 1) % available.length;
        if (_roundRobinIndexMap.length >= 512 &&
            !_roundRobinIndexMap.containsKey(route)) {
          _roundRobinIndexMap.remove(_roundRobinIndexMap.keys.first);
        }
        _roundRobinIndexMap[route] = next;
        break;
    }

    return KeySelectionResult(chosen, 'strategy_${strategy.name}');
  }

  ApiKeyConfig updateKeyStatus(
    ProviderConfig provider,
    ApiKeyConfig key,
    bool success, {
    String? error,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    var updated = key.copyWith(
      usage: key.usage.copyWith(
        totalRequests: key.usage.totalRequests + 1,
        successfulRequests: key.usage.successfulRequests + (success ? 1 : 0),
        failedRequests: key.usage.failedRequests + (success ? 0 : 1),
        consecutiveFailures: success ? 0 : (key.usage.consecutiveFailures + 1),
        lastUsed: now,
      ),
      status: success
          ? ApiKeyStatus.active
          : (key.usage.consecutiveFailures + 1) >=
                (provider.keyManagement?.maxFailuresBeforeDisable ?? 3)
          ? ApiKeyStatus.error
          : key.status,
      lastError: success ? null : (error ?? key.lastError),
      updatedAt: now,
    );
    recordKeyUsage(updated.id, success);
    return updated;
  }

  void recordKeyUsage(String keyId, bool success) {
    if (_keyUsageMap.length >= 2048 && !_keyUsageMap.containsKey(keyId)) {
      _keyUsageMap.remove(_keyUsageMap.keys.first);
    }
    _keyUsageMap[keyId] = (_keyUsageMap[keyId] ?? 0) + 1;
  }
}
