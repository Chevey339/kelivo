import 'dart:async';
import 'dart:io' show HttpException;
import 'dart:math' as math;

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../../core/providers/model_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/api_key_manager.dart';
import '../../../core/services/logging/log_redactor.dart';
import '../../../core/services/media/media_model_overrides.dart';
import '../../../core/services/media/modelscope_models.dart';
import '../../../core/services/model_spec/model_list_metadata_cache.dart';
import '../../../core/services/model_spec/provider_model_catalog.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/configurable_avatar.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/model_tag_wrap.dart';
import '../../../shared/widgets/optional_shader_mask.dart';
import '../../../shared/widgets/plain_text_input.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart'
    show handoffCurve, handoffDuration;
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../../theme/palettes.dart';
import '../../../utils/brand_assets.dart';
import '../../../utils/model_grouping.dart';
import 'key_group_forms.dart';
import 'model_protocol.dart';
import 'provider_avatar.dart';

part 'model_fetch_controls.dart';
part 'model_fetch_list.dart';

Future<void> showModelFetchSheet(
  BuildContext context, {
  required String providerKey,
  required String providerDisplayName,
}) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  barrierColor: Colors.black.withValues(
    alpha: Theme.of(context).brightness == Brightness.dark ? .54 : .30,
  ),
  elevation: 0,
  builder: (context) => AnimatedPadding(
    duration: handoffDuration(context, 180),
    curve: Curves.easeOutCubic,
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .74,
      child: ModelFetchPicker(
        providerKey: providerKey,
        providerDisplayName: providerDisplayName,
        desktop: false,
      ),
    ),
  ),
);

enum _FetchFilter {
  all,
  added,
  notAdded,
  reasoning,
  vision,
  embedding,
  image,
  video,
  decision;

  bool accepts(ModelSpec m, bool included, ModelListOutputs? catalogOutputs) =>
      switch (this) {
        all => true,
        added => included,
        notAdded => !included,
        reasoning => m.supportsReasoning,
        vision => m.supportsImageInput,
        embedding => m.isEmbedding || catalogOutputs?.embedding == true,
        image =>
          m.output.contains(Modality.image) || catalogOutputs?.image == true,
        video => m.type == ModelType.video || catalogOutputs?.video == true,
        decision =>
          m.type == ModelType.decision || catalogOutputs?.decision == true,
      };

  String label(AppLocalizations l) => switch (this) {
    all => l.creationFilterAll,
    added => l.modelFetchAdded,
    notAdded => l.modelFetchNotAdded,
    reasoning => l.modelDetailSheetReasoningAbility,
    vision => l.providerDetailPageCapsVision,
    embedding => l.modelDetailSheetEmbeddingType,
    image => l.providerDetailPageCapsImage,
    video => l.modelSpecFormVideoMode,
    decision => l.modelTypeDecision,
  };
}

class _FetchMatches {
  _FetchMatches(
    Map<String, List<ModelSpec>> catalog,
    this.added,
    Map<String, ModelListOutputs> catalogOutputs,
    String query,
    _FetchFilter filter,
  ) {
    for (final entry in catalog.entries) {
      for (final model in entry.value) {
        if (query.isNotEmpty &&
            !model.displayName.toLowerCase().contains(query) &&
            !model.id.toLowerCase().contains(query) &&
            !model.upstreamId.toLowerCase().contains(query)) {
          continue;
        }
        final included = added.contains(model.id);
        final output = catalogOutputs[model.id];
        for (final chip in _FetchFilter.values) {
          if (chip.accepts(model, included, output)) {
            counts[chip] = counts[chip]! + 1;
          }
        }
        if (!filter.accepts(model, included, output)) continue;
        (groups[entry.key] ??= []).add(model);
        if (included) {
          addedCount++;
          addedByGroup[entry.key] = (addedByGroup[entry.key] ?? 0) + 1;
        }
        total++;
      }
    }
  }
  final counts = {for (final chip in _FetchFilter.values) chip: 0};
  final Set<String> added;
  final groups = <String, List<ModelSpec>>{};
  final addedByGroup = <String, int>{};
  int total = 0, addedCount = 0;
  Iterable<ModelSpec> get models => groups.values.expand((m) => m);
}

class ModelFetchPicker extends StatefulWidget {
  const ModelFetchPicker({
    super.key,
    required this.providerKey,
    required this.providerDisplayName,
    required this.desktop,
    this.fetch,
  });
  final String providerKey, providerDisplayName;
  final bool desktop;
  final Future<List<ModelSpec>> Function(ProviderConfig)? fetch;

  @override
  State<ModelFetchPicker> createState() => _ModelFetchPickerState();
}

class _ModelFetchPickerState extends State<ModelFetchPicker> {
  final _search = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _key);
  final _list = GlobalKey<_FetchListState>();
  CancelToken? _cancel;
  Map<String, CatalogRoute> _routes = {};
  ProviderConfig? _boundConfig;
  late final _defaults = ProviderConfig.defaultsFor(
    widget.providerKey,
    displayName: widget.providerDisplayName,
  );

  ProviderConfig _config(SettingsProvider settings) =>
      settings.providerConfigs[widget.providerKey] ?? _defaults;
  Set<String> _failedGroups = {};
  String? _groupFilter;
  List<ModelSpec> _items = const [];
  List<ModelSpec>? _groupedItems;
  Locale? _groupLocale;
  Map<String, List<ModelSpec>> _catalog = {};
  final _catalogOutputs = <String, ModelListOutputs>{};
  (Map<String, List<ModelSpec>>, List<String>, String, _FetchFilter)?
  _matchInputs;
  late _FetchMatches _matches;
  _FetchFilter _filter = _FetchFilter.all;
  Set<String> _folded = {}, _filteredFolds = {};
  bool _loading = false;
  String? _error;
  bool get _filtering =>
      _search.text.trim().isNotEmpty ||
      _filter != _FetchFilter.all ||
      _groupFilter != null;
  Set<String> get _folds => _filtering ? _filteredFolds : _folded;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cancel?.cancel();
    _focus.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    final settings = context.read<SettingsProvider>();
    final cfg = _config(settings);
    var expected = cfg;
    setState(() {
      _loading = true;
      _items = const [];
      _failedGroups = {};
      _groupFilter = null;
      _error = null;
    });
    try {
      final catalog = await ProviderModelCatalog.fetch(
        cfg,
        load: widget.fetch,
        cancelToken: _cancel = CancelToken(),
        onSplit: (split) async {
          if (!mounted ||
              keySetSignature(_config(settings)) != keySetSignature(expected)) {
            return null;
          }
          final accept = await suggestKeySplit(
            context,
            settings,
            widget.providerKey,
            split,
            desktop: widget.desktop,
          );
          if (!mounted || accept != true) return null;
          expected = _config(settings);
          return expected;
        },
        onFirstResult: (partial) {
          if (mounted) _showCatalog(cfg, partial);
        },
      );
      if (!mounted) return;
      final current = _config(settings);
      if (current.multiKeyEnabled != expected.multiKeyEnabled ||
          (current.multiKeyEnabled == true &&
              !identical(current.apiKeys, expected.apiKeys) &&
              keySetSignature(current) != keySetSignature(expected))) {
        _loading = false;
        return await _load();
      }
      _showCatalog(current, catalog);
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final l = AppLocalizations.of(context)!;
        _error = e is KeyGroupUnavailable
            ? l.keyGroupUnavailable(
                e.group.isEmpty ? l.keyGroupDefault : e.group,
              )
            : LogRedactor.redactText(
                e is HttpException ? e.message : e.toString(),
              );
        _loading = false;
      });
    }
  }

  void _showCatalog(ProviderConfig cfg, ProviderModelCatalog catalog) {
    final ids = catalog.logicalIds(cfg);
    final routes = <String, CatalogRoute>{};
    final items = <ModelSpec>[];
    final modelScopeHost = isModelScopeInferenceHost(
      Uri.tryParse(cfg.baseUrl)?.host,
    );
    for (final entry in catalog.entries) {
      final id = ids[entry.route]!;
      final model = entry.spec;
      routes[id] = entry.route;
      final protocol = switch (model.type) {
        ModelType.image => MediaApiProtocol.modelScopeImage,
        ModelType.video => MediaApiProtocol.modelScopeVideo,
        _ => null,
      };
      final scope =
          protocol != null &&
          (modelScopeHost ||
              MediaModelOverrides.fromModelOverride(
                    cfg.modelOverrides[id],
                  ).protocol ==
                  protocol);
      final spec = scope ? mediaCapsuleModel(cfg, model) : model;
      final group = cfg.hasKeyGroups
          ? cfg.groupsById[entry.route.groupId]
          : null;
      final label = group == null
          ? null
          : keyGroupLabel(AppLocalizations.of(context)!, group);
      items.add(
        id == spec.id && group == null
            ? spec
            : spec.copyWith(
                id: id,
                apiModelId: entry.route.upstream,
                displayName: label == null
                    ? spec.displayName
                    : '${spec.displayName} | $label',
              ),
      );
    }
    setState(() {
      _items = items;
      _boundConfig = cfg;
      _routes = routes;
      _failedGroups = catalog.failedGroups.toSet();
    });
  }

  // Model settings can also change through app control while this picker
  // is open. Never let a newly claimed logical ID stand for another route.
  void _rebind(ProviderConfig cfg) {
    if (identical(_boundConfig, cfg) || _loading || _items.isEmpty) return;
    final ids = ProviderModelCatalog.assignLogicalIds(cfg, _routes.values);
    final next = <String, CatalogRoute>{};
    final items = <ModelSpec>[];
    for (final model in _items) {
      final route = _routes[model.id]!;
      final id = ids[route]!;
      next[id] = route;
      items.add(
        id == model.id
            ? model
            : model.copyWith(id: id, apiModelId: route.upstream),
      );
    }
    _items = items;
    _routes = next;
    _boundConfig = cfg;
  }

  // The provider updates its in-memory config synchronously. Read it at the
  // time of the gesture so rapid taps and edits outside this sheet compose.
  Future<void> _toggle(
    Iterable<ModelSpec> models, {
    bool invert = false,
  }) async {
    final settings = context.read<SettingsProvider>();
    final current = _config(settings);
    if (_loading ||
        identical(current, _defaults) &&
            !SettingsProvider.isBuiltInProvider(widget.providerKey)) {
      return;
    }
    if (!identical(_boundConfig, current)) {
      setState(() => _rebind(current));
      return;
    }
    final ids = models.map((m) => m.id).toSet();
    if (ids.isEmpty) return;
    final existing = current.models.toSet();
    final next = {...existing};
    if (invert) {
      for (final id in ids) {
        if (!next.remove(id)) next.add(id);
      }
    } else if (next.containsAll(ids)) {
      next.removeAll(ids);
    } else {
      next.addAll(ids);
    }
    final overrides = Map.of(current.modelOverrides);
    final changes = <String, ({ChatProtocol? before, ChatProtocol? after})>{};
    for (final model in models) {
      final id = model.id;
      if (!next.contains(id) || existing.contains(id)) continue;
      final route = _routes[id]!;
      if (!overrides.containsKey(id)) {
        if (route.groupId.isNotEmpty || route.upstream != id) {
          overrides[id] = {
            if (route.groupId.isNotEmpty) 'keyGroupId': route.groupId,
            if (route.upstream != id) ...{
              'apiModelId': route.upstream,
              'name': route.upstream,
            },
          };
        }
        if (model.type == ModelType.chat && current.supportsChatProtocols) {
          final protocol = suggestedProtocol(
            current,
            route.upstream,
            groupId: route.groupId,
          );
          if (protocol != null) changes[id] = (before: null, after: protocol);
        }
      }
    }
    try {
      final updated = current.copyWith(
        models: next.toList(),
        modelOverrides: overrides,
      );
      final saved = withProtocols(updated, changes);
      _boundConfig = saved;
      await settings.setProviderConfig(widget.providerKey, saved);
      if (mounted) {
        showProtocolUndo(context, widget.providerKey, changes, declared: true);
      }
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          message: AppLocalizations.of(
            context,
          )!.modelDetailSheetSaveFailedMessage,
          type: NotificationType.error,
        );
      }
    }
  }

  void _changeFilter(_FetchFilter filter, {bool clear = false}) {
    if (clear) {
      _search.clear();
      _groupFilter = null;
      _groupedItems = null;
    }
    setState(() {
      _filter = filter;
      _filteredFolds = {};
    });
    _list.currentState?.reset();
  }

  void _fold(Set<String> groups) {
    final next = {..._folds};
    if (next.containsAll(groups)) {
      next.removeAll(groups);
    } else {
      next.addAll(groups);
    }
    setState(() {
      if (_filtering) {
        _filteredFolds = next;
      } else {
        _folded = next;
      }
    });
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (!widget.desktop ||
        e is KeyUpEvent ||
        !_search.value.composing.isCollapsed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isControlPressed) {
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey, list = _list.currentState;
    if (HardwareKeyboard.instance.isShiftPressed &&
        k != LogicalKeyboardKey.tab) {
      return KeyEventResult.ignored;
    }
    if (k == LogicalKeyboardKey.escape) {
      if (e is KeyRepeatEvent) return KeyEventResult.handled;
      if (_search.text.isNotEmpty) {
        _changeFilter(_filter, clear: true);
      } else {
        Navigator.of(context).maybePop();
      }
      return KeyEventResult.handled;
    }
    if (!_focus.hasPrimaryFocus) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
      if (list == null) return KeyEventResult.ignored;
      list.move(k == LogicalKeyboardKey.arrowDown ? 1 : -1);
    } else if (k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.space && list?.navigating == true) {
      if (e is KeyRepeatEvent) return KeyEventResult.handled;
      if (list != null) {
        list.toggleActive();
      } else if (!_loading) {
        if (_error == null && _filtering) {
          _changeFilter(_FetchFilter.all, clear: true);
        } else {
          _load();
        }
      }
    } else if (k == LogicalKeyboardKey.tab) {
      if (_loading ||
          _error != null ||
          _items.isEmpty ||
          list?.navigating == true) {
        return KeyEventResult.ignored;
      }
      final filters = _FetchFilter.values;
      final next =
          _filter.index + (HardwareKeyboard.instance.isShiftPressed ? -1 : 1);
      // At either end, let normal traversal reach the other dialog actions.
      if (next < 0 || next >= filters.length) return KeyEventResult.ignored;
      _changeFilter(filters[next]);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context);
    final cfg = context.select<SettingsProvider, ProviderConfig>(_config);
    _rebind(cfg);
    if (!identical(_groupedItems, _items) || _groupLocale != locale) {
      final grouped = <String, List<ModelSpec>>{};
      _catalogOutputs.clear();
      for (final m in _items) {
        if (_groupFilter != null && _routes[m.id]?.groupId != _groupFilter) {
          continue;
        }
        if (ModelListMetadataCache.instance
                .lookup(cfg, m.upstreamId)
                ?.catalogOutputs
            case final output?) {
          _catalogOutputs[m.id] = output;
        }
        final group = ModelGrouping.groupFor(
          m,
          embeddingsLabel: l.providerDetailPageEmbeddingsGroupTitle,
          otherLabel: l.providerDetailPageOtherModelsGroupTitle,
        );
        (grouped[group] ??= []).add(m);
      }
      final keys = grouped.keys.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      _catalog = {for (final key in keys) key: grouped[key]!};
      _groupedItems = _items;
      _groupLocale = locale;
    }
    final query = _search.text.trim();
    final normalizedQuery = query.toLowerCase();
    final inputs = (_catalog, cfg.models, normalizedQuery, _filter);
    if (_matchInputs != inputs) {
      _matches = _FetchMatches(
        _catalog,
        cfg.models.toSet(),
        _catalogOutputs,
        normalizedQuery,
        _filter,
      );
      _matchInputs = inputs;
    }
    final matches = _matches;
    final desktop = widget.desktop;
    final allFolded =
        matches.groups.isNotEmpty && _folds.containsAll(matches.groups.keys);
    final panel = LayoutBuilder(
      builder: (context, bounds) {
        final ready = !_loading && _error == null;
        return Column(
          children: [
            if (!desktop)
              SizedBox(
                height: 18,
                child: Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context._strongFill,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: math.max(
                  0,
                  (bounds.maxHeight - (desktop ? 0 : 18)) * .60,
                ),
              ),
              child: SingleChildScrollView(
                primary: false,
                child: Column(
                  children: [
                    _FetchControls(
                      desktop: desktop,
                      providerKey: widget.providerKey,
                      providerName: cfg.name.isEmpty
                          ? widget.providerDisplayName
                          : cfg.name,
                      endpoint: ProviderManager.modelListPath(cfg),
                      search: _search,
                      focus: _focus,
                      filter: _filter,
                      counts: matches.counts,
                      loading: _loading,
                      onSearch: (_) => _changeFilter(_filter),
                      onClear: () => _changeFilter(_filter, clear: true),
                      onFilter: _changeFilter,
                      allFolded: allFolded,
                      onFold: ready && matches.groups.isNotEmpty
                          ? () => _fold(matches.groups.keys.toSet())
                          : null,
                      onRefresh: _load,
                    ),
                    if (cfg.hasKeyGroups)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        child: Row(
                          spacing: 6,
                          children: [
                            for (final id in <String?>[
                              null,
                              ...cfg.groupsById.values
                                  .where((g) => g.enabled)
                                  .map((g) => g.id),
                            ])
                              IosCardPress(
                                onTap: () {
                                  _groupedItems = null;
                                  _groupFilter = id;
                                  _changeFilter(_filter);
                                },
                                baseColor: id == _groupFilter
                                    ? context._accentFill
                                    : context._fill,
                                borderRadius: BorderRadius.circular(8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                child: Text(
                                  id == null
                                      ? l.keyGroupAll
                                      : keyGroupLabel(l, cfg.groupsById[id]!),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: id == _groupFilter
                                        ? context._accent
                                        : context._muted,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    for (final id in _failedGroups)
                      if (cfg.groupsById[id] case final group?)
                        Builder(
                          builder: (_) {
                            final count = cfg.models
                                .where((m) => cfg.modelGroupId(m) == id)
                                .length;
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 4,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      [
                                        l.keyGroupFetchFailed(
                                          keyGroupLabel(l, group),
                                        ),
                                        if (count > 0) l.keyGroupKept(count),
                                      ].join(' '),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: context._muted,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: _load,
                                    child: Text(l.modelFetchRefresh),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                    if (_loading && _items.isNotEmpty)
                      const LinearProgressIndicator(minHeight: 2),
                  ],
                ),
              ),
            ),
            Expanded(
              child: switch ((_loading && _items.isEmpty, _error)) {
                (true, _) => const Center(child: CupertinoActivityIndicator()),
                (_, final String error) => _FetchStateView(
                  error: error,
                  action: _load,
                ),
                _ when matches.total == 0 => _FetchStateView(
                  filtered: _filtering,
                  action: _filtering
                      ? () => _changeFilter(_FetchFilter.all, clear: true)
                      : _load,
                ),
                _ => _FetchList(
                  key: _list,
                  desktop: desktop,
                  groups: matches.groups,
                  addedByGroup: matches.addedByGroup,
                  added: matches.added,
                  folded: _folds,
                  config: cfg,
                  query: query,
                  onFold: (g) => _fold({g}),
                  onToggle: _toggle,
                ),
              },
            ),
            if (ready && matches.total > 0 && bounds.maxHeight > 125)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: bounds.maxHeight * .34),
                child: SingleChildScrollView(
                  primary: false,
                  child: _FetchFooter(
                    desktop: desktop,
                    filter: _filter,
                    filtering: _filtering,
                    total: matches.total,
                    added: matches.addedCount,
                    onSelect: () => _toggle(matches.models),
                    onInvert: () => _toggle(matches.models, invert: true),
                  ),
                ),
              ),
          ],
        );
      },
    );
    final radius = desktop
        ? BorderRadius.circular(18)
        : const BorderRadius.vertical(top: Radius.circular(24));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = context.overlaySurface;
    final neutral = ThemePalettes.defaultPalette;
    // A theme tween can vary the floating-point channels of the same ARGB color.
    final argb = surface.toARGB32();
    final color = argb == neutral.light.surface.toARGB32()
        ? Colors.white
        : argb == neutral.dark.surface.toARGB32()
        ? const Color(0xff1e1e20)
        : surface;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: desktop ? (dark ? .62 : .20) : (dark ? .55 : .12),
            ),
            blurRadius: desktop ? (dark ? 80 : 72) : (dark ? 40 : 36),
            offset: Offset(0, desktop ? (dark ? 28 : 24) : (dark ? -12 : -10)),
          ),
          if (desktop && !dark)
            const BoxShadow(
              color: Color(0x0f000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
        ],
      ),
      child: Material(
        color: color,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        textStyle: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(letterSpacing: 0),
        child: SafeArea(
          top: false,
          bottom: !desktop,
          child: desktop
              ? TextFieldTapRegion(
                  child: Focus(
                    onKeyEvent: (node, e) => _focus.hasPrimaryFocus
                        ? KeyEventResult.ignored
                        : _key(node, e),
                    child: panel,
                  ),
                )
              : panel,
        ),
      ),
    );
  }
}
