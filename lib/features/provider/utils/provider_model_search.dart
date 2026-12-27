import '../../../core/models/model_spec.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/media/fal_model_catalog.dart';

List<String> filterProviderModels(ProviderConfig config, String query) {
  if (query.isEmpty) return config.models;
  final needle = query.toLowerCase();
  bool matches(String text) => text.toLowerCase().contains(needle);
  final fal = config.isFal;
  if (!fal && config.modelOverrides.isEmpty) {
    return config.models.where(matches).toList();
  }

  // Avoid resolving capabilities for the entire catalog on every keystroke.
  return config.models.where((id) {
    if (matches(id)) return true;
    if (config.modelGroupName(id) case final group? when matches(group)) {
      return true;
    }
    final raw = config.modelOverrides[id];
    final override = raw is Map ? raw : null;
    final apiId = ModelSpecOverride.readApiModelId(override);
    if (apiId != null && matches(apiId)) return true;
    final name =
        ModelSpecOverride.readDisplayName(override) ??
        (fal ? falModelName(apiId ?? id, override) : null);
    return name != null && matches(name);
  }).toList();
}
