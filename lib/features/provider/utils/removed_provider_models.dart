import '../../../core/providers/settings_provider.dart';

/// Only put back removed entries. The provider can be edited, reordered or
/// deleted while the undo notification is visible.
class RemovedProviderModels {
  RemovedProviderModels(ProviderConfig before, Set<String> ids)
    : _provider = before.id,
      _positions = {
        for (final (index, id) in before.models.indexed)
          if (ids.contains(id)) id: index,
      },
      _overrides = {
        for (final id in ids)
          if (before.modelOverrides.containsKey(id))
            id: before.modelOverrides[id],
      },
      _disabled = before.disabledModels.intersection(ids);

  final String _provider;
  final Map<String, int> _positions;
  final Map<String, dynamic> _overrides;
  final Set<String> _disabled;

  Future<Set<String>> restore(SettingsProvider settings) async {
    final current = settings.providerConfigs[_provider];
    if (current == null) return {};
    final models = [...current.models];
    final overrides = {...current.modelOverrides};
    final disabled = {...current.disabledModels};
    final restored = _positions.keys.toSet()..removeAll(models);
    if (restored.isEmpty) return restored;
    for (final id in restored) {
      models.insert(_positions[id]!.clamp(0, models.length), id);
      if (_overrides.containsKey(id)) {
        overrides.putIfAbsent(id, () => _overrides[id]);
      }
      if (_disabled.contains(id)) disabled.add(id);
    }
    await settings.setProviderConfig(
      _provider,
      current.copyWith(
        models: models,
        modelOverrides: overrides,
        disabledModels: disabled,
      ),
    );
    return restored;
  }
}
