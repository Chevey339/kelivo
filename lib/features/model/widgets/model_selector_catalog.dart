part of 'model_select_sheet.dart';

enum _ModelFilter {
  all,
  selected,
  favorites,
  reasoning,
  vision,
  tools;

  static const standard = [all, favorites, reasoning, vision, tools];

  String label(AppLocalizations l10n) => switch (this) {
    all => l10n.creationFilterAll,
    selected => l10n.modelSelectSheetSelected,
    favorites => l10n.modelSelectSheetFavoritesSection,
    reasoning => l10n.modelDetailSheetReasoningAbility,
    vision => l10n.providerDetailPageCapsVision,
    tools => l10n.modelDetailSheetToolsAbility,
  };

  bool accepts(_PickerModel m, {Set<ModelRoute>? checked}) => switch (this) {
    all => true,
    selected => checked?.contains(m.route) == true,
    favorites => m.pinned,
    reasoning => m.spec.abilities.contains(ModelAbility.reasoning),
    vision => m.spec.input.contains(Modality.image),
    tools => m.spec.abilities.contains(ModelAbility.tool),
  };
}

// Notify the visible rows and the selection bar without remeasuring the list.
class _CheckedModels extends ValueNotifier<Set<ModelRoute>> {
  _CheckedModels(Iterable<ModelRoute> initial, this.limit)
    : super(initial.take(limit).toSet());
  final int limit;

  bool get full => value.length >= limit;

  void toggle(ModelRoute route) {
    final next = Set.of(value);
    if (!next.remove(route)) {
      if (full) return;
      next.add(route);
    }
    value = next;
  }
}

class _PickerModel {
  const _PickerModel(
    this.providerKey,
    this.providerName,
    this.id,
    this.spec, {
    required this.pinned,
    required this.favoriteOnly,
    required this.stale,
    this.group,
  });
  final String providerKey, providerName, id;
  final String? group;
  String? suffix(bool favorite) {
    if (!favorite) return group;
    return group == null ? providerName : '$providerName · $group';
  }

  final ModelSpec spec;
  final bool pinned, favoriteOnly, stale;
  ModelRoute get route => (providerKey: providerKey, modelId: id);
  String get key => '$providerKey::$id';

  bool isSelected(ModelRoute? selection) =>
      selection?.providerKey == providerKey && selection?.modelId == id;

  bool matches(String q) =>
      q.isEmpty ||
      spec.displayName.toLowerCase().contains(q) ||
      id.toLowerCase().contains(q) ||
      spec.upstreamId.toLowerCase().contains(q) ||
      providerName.toLowerCase().contains(q) ||
      group?.toLowerCase().contains(q) == true;
}

List<_PickerModel> _pickerModels(
  SettingsProvider settings,
  String? limit,
  CreationModelSlot? slot, {
  required bool chatOnly,
}) {
  final configured = settings.providerConfigs;
  final providerKeys = {...settings.providersOrder, ...configured.keys};
  final order = limit != null
      ? [limit]
      : buildProviderKeysInGroupedDisplayOrder(
          providersOrder: settings.providersOrder,
          groups: settings.providerGroups,
          ungroupedIndex: settings.providerUngroupedDisplayIndex,
          providerGroupMap: {
            for (final key in providerKeys)
              if (settings.groupIdForProvider(key) case final id?) key: id,
          },
          knownProviderKeys: providerKeys,
        );
  // Imported favorites may refer to an alias outside the provider's current list.
  final pinnedIds = <String, List<String>>{};
  if (!chatOnly && slot == null && limit == null) {
    for (final key in settings.pinnedModels) {
      final separator = key.indexOf('::');
      if (separator < 0) continue;
      (pinnedIds[key.substring(0, separator)] ??= []).add(
        key.substring(separator + 2),
      );
    }
  }
  final models = <_PickerModel>[];
  for (final key in order) {
    if (key.trim().isEmpty) continue;
    // Only configured providers can be dispatched to by delegation.
    if (chatOnly && !configured.containsKey(key)) continue;
    final cfg = settings.getProviderConfig(key, defaultName: key);
    if (!cfg.enabled) continue;
    final enabled = cfg.enabledModels.toSet();
    if (enabled.isEmpty) continue;
    final providerModels = <_PickerModel>[];
    for (final id in {...enabled, ...?pinnedIds[key]}) {
      if (cfg.disabledModels.contains(id) || !cfg.isModelGroupEnabled(id)) {
        continue;
      }
      if (cfg.isLlamaCpp && !enabled.contains(id)) continue;
      final spec = ModelSpecResolver.instance.spec(cfg, id);
      if (slot == null) {
        if (spec.type != ModelType.chat &&
            (chatOnly || spec.type != ModelType.embedding)) {
          continue;
        }
      } else if (slot.mode case final mode?) {
        if (resolveMediaModel(cfg, id, mode, resolvedSpec: spec) == null) {
          continue;
        }
      } else if (spec.type != ModelType.chat ||
          cfg.isOAuth && cfg.oauthCredentials?.requiresLogin != false) {
        continue;
      }
      providerModels.add(
        _PickerModel(
          key,
          cfg.name.isEmpty ? key : cfg.name,
          id,
          mediaCapsuleModel(cfg, spec),
          pinned: settings.isModelPinned(key, id),
          favoriteOnly: !enabled.contains(id),
          stale: cfg.llamaCatalog?.failure != null,
          group: cfg.modelGroupName(id),
        ),
      );
    }
    if (providerModels.any((m) => !m.favoriteOnly)) {
      models.addAll(providerModels);
    }
  }
  return models;
}

class _PickerSection {
  const _PickerSection(this.providerKey, this.models);
  final String? providerKey; // null is the favorites section.
  final List<_PickerModel> models;
  String title(AppLocalizations l10n) => providerKey == null
      ? l10n.modelSelectSheetFavoritesSection
      : models.first.providerName;
}

class _PickerResults {
  _PickerResults(
    List<_PickerModel> models,
    List<String> pins,
    String query,
    _ModelFilter filter, {
    required bool grouped,
    Set<ModelRoute>? checked,
  }) {
    final favorites = <String, _PickerModel>{};
    final providers = <String, List<_PickerModel>>{};
    final showFavorites =
        grouped &&
        filter != _ModelFilter.selected &&
        filter != _ModelFilter.favorites;
    for (final model in models) {
      if (!model.matches(query)) continue;
      for (final cap in _ModelFilter.standard) {
        if (cap.accepts(model)) counts[cap] = counts[cap]! + 1;
      }
      if (!filter.accepts(model, checked: checked)) continue;
      if (showFavorites && model.pinned) favorites[model.key] = model;
      if ((model.favoriteOnly && filter != _ModelFilter.favorites) ||
          (showFavorites &&
              query.isNotEmpty &&
              model.pinned &&
              !model.providerName.toLowerCase().contains(query))) {
        continue;
      }
      (providers[model.providerKey] ??= []).add(model);
    }
    if (favorites.isNotEmpty) {
      sections.add(
        _PickerSection(null, [
          for (final key in pins)
            if (favorites[key] case final model?) model,
        ]),
      );
    }
    for (final entry in providers.entries) {
      sections.add(_PickerSection(entry.key, entry.value));
    }
  }
  final counts = {for (final f in _ModelFilter.standard) f: 0};
  final sections = <_PickerSection>[];
}
