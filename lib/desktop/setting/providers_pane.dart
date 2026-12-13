part of '../desktop_settings_page.dart';

// ===== Providers (Desktop right content) =====

void openDesktopProviderSettings(BuildContext context, String providerKey) {
  final route = ModalRoute.of(context);
  if (route != null &&
      route.isFirst &&
      route.isCurrent &&
      route.navigator == Navigator.of(context, rootNavigator: true)) {
    DesktopSettingsNavigationBus.instance.openProviders(
      providerKey: providerKey,
    );
    return;
  }

  _showDesktopProviderDialog(context, providerKey);
}

// Keep an open editor and its unsaved changes underneath the provider details.
void _showDesktopProviderDialog(BuildContext context, String providerKey) {
  unawaited(
    showDialog<void>(
      context: context,
      builder: (ctx) => DesktopFormDialog(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 800),
        child: Column(
          children: [
            DesktopFormDialogHeader(
              title: AppLocalizations.of(ctx)!.settingsPageProviders,
              closeTooltip: AppLocalizations.of(ctx)!.commonClose,
              onClose: () => Navigator.of(ctx).pop(),
            ),
            Expanded(child: _DesktopProvidersBody(providerKey: providerKey)),
          ],
        ),
      ),
    ),
  );
}

class _DesktopProvidersBody extends StatefulWidget {
  const _DesktopProvidersBody({
    super.key,
    this.providerKey,
    this.navigationRevision = 0,
  });
  final String? providerKey;
  final int navigationRevision;
  @override
  State<_DesktopProvidersBody> createState() => _DesktopProvidersBodyState();
}

class _DesktopProvidersBodyState extends State<_DesktopProvidersBody> {
  bool _showDetail = false;
  static const Duration _groupReorderRestoreDelay = Duration(milliseconds: 300);
  static const Duration _groupReorderCollapseDelay = Duration(milliseconds: 32);

  String? _selectedKey;
  GlobalKey<_DesktopProviderDetailPaneState> _detailKey =
      GlobalKey<_DesktopProviderDetailPaneState>();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Timer? _groupReorderRestoreTimer;
  Timer? _groupReorderCollapseTimer;
  Timer? _groupReorderRestoreStartTimer;
  bool _temporarilyCollapseGroupedProviders = false;
  bool _groupHeaderDragActive = false;
  bool _groupHeaderRestorePending = false;
  final GlobalKey _catalogAnchorKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _selectedKey = widget.providerKey;
    _showDetail = _selectedKey != null;
    unawaited(ModelCatalogService.instance.ensureLoaded());
  }

  @override
  void didUpdateWidget(covariant _DesktopProvidersBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationRevision == widget.navigationRevision) return;
    final key = widget.providerKey;
    if (key != null) _resetDetailFor(key);
    _showDetail = key != null;
    _searchQuery = '';
    _searchController.clear();
  }

  void _resetDetailFor(String? providerKey) {
    _selectedKey = providerKey;
    // Revealed credentials, filters and in-flight controls belong to this provider.
    _detailKey = GlobalKey<_DesktopProviderDetailPaneState>();
  }

  void _openProvider(String providerKey) {
    setState(() {
      if (_selectedKey != providerKey) _resetDetailFor(providerKey);
      _showDetail = true;
    });
  }

  @override
  void dispose() {
    _groupReorderRestoreTimer?.cancel();
    _groupReorderCollapseTimer?.cancel();
    _groupReorderRestoreStartTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  bool _effectiveGroupCollapsed(SettingsProvider settings, String groupKey) =>
      _temporarilyCollapseGroupedProviders ||
      settings.isGroupCollapsed(groupKey);

  void _startTemporaryGroupCollapse() {
    _groupReorderRestoreTimer?.cancel();
    setState(() {
      _temporarilyCollapseGroupedProviders = true;
      _groupHeaderRestorePending = false;
    });
  }

  void _scheduleTemporaryGroupCollapse() {
    _groupReorderCollapseTimer?.cancel();
    _groupReorderCollapseTimer = Timer(_groupReorderCollapseDelay, () {
      if (!mounted || !_groupHeaderDragActive) return;
      _startTemporaryGroupCollapse();
    });
  }

  void _scheduleTemporaryGroupRestore() {
    _groupReorderCollapseTimer?.cancel();
    _groupReorderRestoreTimer?.cancel();
    _groupReorderRestoreStartTimer?.cancel();
    _groupReorderRestoreStartTimer = Timer(Duration.zero, () {
      if (!mounted) return;
      setState(() => _groupHeaderRestorePending = true);
    });
    _groupReorderRestoreTimer = Timer(_groupReorderRestoreDelay, () {
      if (!mounted) return;
      setState(() {
        _temporarilyCollapseGroupedProviders = false;
        _groupHeaderRestorePending = false;
      });
    });
  }

  String _normalizeSearchQuery(String value) => value.trim().toLowerCase();

  bool _matchesQuery(String value, String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    return value.toLowerCase().contains(normalizedQuery);
  }

  bool _providerMatches({
    required ({String name, String key}) item,
    required SettingsProvider settings,
    required String normalizedQuery,
  }) {
    if (normalizedQuery.isEmpty) return true;
    final cfg = settings.getProviderConfig(item.key, defaultName: item.name);
    final displayName = cfg.name.isNotEmpty ? cfg.name : item.name;
    return _matchesQuery(displayName, normalizedQuery);
  }

  List<({String name, String key})> _applySearchToProviders({
    required List<({String name, String key})> items,
    required SettingsProvider settings,
    required String normalizedQuery,
  }) {
    if (normalizedQuery.isEmpty) return items;
    return [
      for (final item in items)
        if (_providerMatches(
          item: item,
          settings: settings,
          normalizedQuery: normalizedQuery,
        ))
          item,
    ];
  }

  List<_DesktopProviderGroupingRowVM> _buildProviderGroupingRows({
    required AppLocalizations l10n,
    required SettingsProvider settings,
    required List<({String name, String key})> items,
    required bool Function(String groupKey) isGroupCollapsed,
    String normalizedQuery = '',
  }) {
    final ungroupedKey = SettingsProvider.providerUngroupedGroupKey;
    final groups = settings.providerGroups;
    final groupById = {for (final g in groups) g.id: g};
    final providersByGroupKey = <String, List<({String name, String key})>>{
      for (final g in groups) g.id: <({String name, String key})>[],
      ungroupedKey: <({String name, String key})>[],
    };

    for (final p in items) {
      final gid = settings.groupIdForProvider(p.key);
      final groupKey = (gid != null && groupById.containsKey(gid))
          ? gid
          : ungroupedKey;
      (providersByGroupKey[groupKey] ??= <({String name, String key})>[]).add(
        p,
      );
    }

    final rows = <_DesktopProviderGroupingRowVM>[];
    final searching = normalizedQuery.isNotEmpty;

    List<({String name, String key})> providersForGroup(
      String groupKey,
      String title,
    ) {
      final list =
          providersByGroupKey[groupKey] ??
          const <({String name, String key})>[];
      if (!searching) return list;
      final groupMatched = _matchesQuery(title, normalizedQuery);
      if (groupMatched) return list;
      return [
        for (final item in list)
          if (_providerMatches(
            item: item,
            settings: settings,
            normalizedQuery: normalizedQuery,
          ))
            item,
      ];
    }

    final displayKeys = buildProviderGroupDisplayKeys(
      groups: groups,
      ungroupedIndex: settings.providerUngroupedDisplayIndex,
    );

    for (final groupKey in displayKeys) {
      final isUngrouped = groupKey == ungroupedKey;
      final title = isUngrouped
          ? l10n.providerGroupsOther
          : groupById[groupKey]?.name;
      if (title == null) continue;
      final list = providersForGroup(groupKey, title);
      if (list.isEmpty) continue;
      final collapsed = searching ? false : isGroupCollapsed(groupKey);
      rows.add(
        _DesktopProviderGroupingHeaderVM(
          groupKey: groupKey,
          title: title,
          count: list.length,
          collapsed: collapsed,
        ),
      );
      for (final p in list) {
        rows.add(
          _DesktopProviderGroupingProviderVM(item: p, groupKey: groupKey),
        );
      }
    }
    return rows;
  }

  Future<void> _showShareDialog(String providerKey, String displayName) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _DesktopProviderShareDialog(
        providerKey: providerKey,
        displayName: displayName,
      ),
    );
  }

  Widget _buildDesktopProviderRow({
    required ({String name, String key}) item,
    required SettingsProvider settings,
    required Set<String> baseKeys,
    required ColorScheme colorScheme,
  }) {
    final cfg = settings.getProviderConfig(item.key, defaultName: item.name);
    final enabled = cfg.enabled;
    final selected = item.key == _selectedKey;
    final bg = selected
        ? colorScheme.primary.withValues(alpha: 0.08)
        : Colors.transparent;
    return _ProviderListRow(
      name: item.name,
      keyName: item.key,
      enabled: enabled,
      needsLogin:
          cfg.isOAuth &&
          (cfg.oauthCredentials == null || cfg.oauthCredentials!.requiresLogin),
      selected: selected,
      background: bg,
      onTap: () => _openProvider(item.key),
      onEdit: () {
        _openProvider(item.key);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _detailKey.currentState?._showProviderSettingsDialog(context);
        });
      },
      onShare: () {
        _openProvider(item.key);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showShareDialog(
            item.key,
            cfg.name.isNotEmpty ? cfg.name : item.name,
          );
        });
      },
      onDelete: baseKeys.contains(item.key)
          ? null
          : () async {
              final l10n = AppLocalizations.of(context)!;
              final ap = context.read<AssistantProvider>();
              final chatService = context.read<ChatService>();
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(l10n.providerDetailPageDeleteProviderTitle),
                  content: Text(l10n.providerDetailPageDeleteProviderContent),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: Text(l10n.providerDetailPageCancelButton),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: Text(
                        l10n.providerDetailPageDeleteButton,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              );
              if (ok != true) return;
              try {
                for (final assistant in ap.assistants) {
                  if (assistant.chatModelProvider == item.key) {
                    await ap.updateAssistant(
                      assistant.copyWith(clearChatModel: true),
                    );
                  }
                }
                // Conversations can pin a model too.
                await chatService.clearConversationModelOverrides(
                  providerKey: item.key,
                );
              } catch (_) {}
              await settings.removeProviderConfig(item.key);
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final settings = context.watch<SettingsProvider>();

    // Base providers (same as mobile list)
    List<({String name, String key})> base() => [
      (name: 'OpenAI', key: 'OpenAI'),
      (name: 'Gemini', key: 'Gemini'),
      (name: 'STA1N API', key: 'STA1N API'),
      (name: 'OpenRouter', key: 'OpenRouter'),
      (name: 'KelivoIN', key: 'KelivoIN'),
      (name: '10dian-API', key: '10dian-API'),
      (name: 'Sean AI', key: 'Sean AI'),
      (name: 'DeepSeek', key: 'DeepSeek'),
      (name: l10n.providersPageSiliconFlowName, key: 'SiliconFlow'),
      (name: 'AIhubmix', key: 'AIhubmix'),
      (name: 'x6.ai', key: 'x6.ai'),
      (name: '随想AI中转站', key: '随想AI中转站'),
      (name: 'Mumu API', key: 'Mumu API'),
      (name: '芯云', key: '芯云'),
      (name: 'MaruCode', key: 'MaruCode'),
      (name: '砂糖酒馆', key: '砂糖酒馆'),
      (name: 'Vercel AI Gateway', key: 'Vercel'),
      (name: 'Tensdaq', key: 'Tensdaq'),
      (name: l10n.providersPageAliyunName, key: 'Aliyun'),
      (name: l10n.providersPageZhipuName, key: 'Zhipu AI'),
      (name: 'Claude', key: 'Claude'),
      (name: 'Grok', key: 'Grok'),
      (name: l10n.providersPageByteDanceName, key: 'ByteDance'),
      (name: 'fal', key: 'fal'),
    ];

    final cfgs = settings.providerConfigs;
    final baseKeys = {for (final p in base()) p.key};
    final dynamicItems = <({String name, String key})>[];
    cfgs.forEach((key, cfg) {
      if (!baseKeys.contains(key)) {
        dynamicItems.add((
          name: (cfg.name.isNotEmpty ? cfg.name : key),
          key: key,
        ));
      }
    });
    // Apply saved order
    final merged = <({String name, String key})>[...base(), ...dynamicItems];
    final order = settings.providersOrder;
    final map = {for (final p in merged) p.key: p};
    final ordered = <({String name, String key})>[];
    for (final k in order) {
      final v = map.remove(k);
      if (v != null) ordered.add(v);
    }
    ordered.addAll(map.values);
    final filteredOrdered = _applySearchToProviders(
      items: ordered,
      settings: settings,
      normalizedQuery: _searchQuery,
    );
    final groupingActive = settings.providerGroupingActive;
    final groupingRows = groupingActive
        ? _buildProviderGroupingRows(
            l10n: l10n,
            settings: settings,
            items: ordered,
            isGroupCollapsed: (groupKey) =>
                _effectiveGroupCollapsed(settings, groupKey),
            normalizedQuery: _searchQuery,
          )
        : const <_DesktopProviderGroupingRowVM>[];

    if (!baseKeys.contains(_selectedKey) && !cfgs.containsKey(_selectedKey)) {
      _resetDetailFor(ordered.firstOrNull?.key);
    }
    final selectedKey = _selectedKey;
    final selectedName = cfgs[selectedKey]?.name;
    final rightPane = selectedKey == null
        ? const SizedBox()
        : settings.getProviderConfig(selectedKey).isOAuth
        ? OAuthProviderDetailPage(
            key: ValueKey(selectedKey),
            providerId: selectedKey,
            embedded: true,
            desktopPaneKey: _detailKey,
          )
        : DesktopProviderDetailPane(
            key: _detailKey,
            providerKey: selectedKey,
            displayName: selectedName != null && selectedName.isNotEmpty
                ? selectedName
                : ordered
                          .where((p) => p.key == selectedKey)
                          .firstOrNull
                          ?.name ??
                      selectedKey,
          );

    return Container(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: DesktopAdaptivePanes(
            sidebarWidth: 269,
            showDetail: _showDetail,
            onBack: () => setState(() => _showDetail = false),
            backLabel: l10n.settingsPageProviders,
            sidebar: SizedBox(
              width: 256,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _DesktopProvidersSearchField(
                          controller: _searchController,
                          hintText: l10n.providersPageSearchHint,
                          onChanged: (value) {
                            setState(() {
                              _searchQuery = _normalizeSearchQuery(value);
                            });
                          },
                          onClear: () {
                            if (_searchController.text.isEmpty) return;
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 4),
                      Tooltip(
                        message: l10n.modelCatalogTitle,
                        child: KeyedSubtree(
                          key: _catalogAnchorKey,
                          child: _IconBtn(
                            icon: lucide.Lucide.BookOpen,
                            onTap: () {
                              unawaited(
                                showDesktopModelCatalogPopover(
                                  context,
                                  anchorKey: _catalogAnchorKey,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Tooltip(
                        message: l10n.providersPageImportTooltip,
                        child: _IconBtn(
                          icon: lucide.Lucide.cloudDownload,
                          onTap: () async {
                            final keys = await showDesktopImportProviderDialog(
                              context,
                            );
                            if (!mounted || keys == null || keys.isEmpty) {
                              return;
                            }
                            _openProvider(keys.first);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: groupingActive
                        ? ReorderableListView.builder(
                            buildDefaultDragHandles: false,
                            padding: EdgeInsets.zero,
                            itemCount: groupingRows.length,
                            onReorderStart: (index) {
                              if (index < 0 || index >= groupingRows.length) {
                                return;
                              }
                              if (groupingRows[index]
                                  is! _DesktopProviderGroupingHeaderVM) {
                                return;
                              }
                              _groupHeaderDragActive = true;
                              _scheduleTemporaryGroupCollapse();
                            },
                            onReorderEnd: (_) {
                              if (!_groupHeaderDragActive) return;
                              _groupHeaderDragActive = false;
                              if (_temporarilyCollapseGroupedProviders) {
                                _scheduleTemporaryGroupRestore();
                              } else {
                                _groupReorderCollapseTimer?.cancel();
                                _groupReorderRestoreStartTimer?.cancel();
                              }
                            },
                            onReorderItem: (oldIndex, newIndex) async {
                              if (_searchQuery.isNotEmpty) {
                                return;
                              }
                              if (groupingRows.isEmpty) return;
                              final sp = context.read<SettingsProvider>();

                              final logicRows = <ProviderGroupingRowVM>[
                                for (final r in groupingRows)
                                  if (r is _DesktopProviderGroupingHeaderVM)
                                    ProviderGroupingHeaderVM(
                                      groupKey: r.groupKey,
                                    )
                                  else if (r
                                      is _DesktopProviderGroupingProviderVM)
                                    ProviderGroupingProviderVM(
                                      providerKey: r.item.key,
                                      groupKey: r.groupKey,
                                    ),
                              ];

                              if (logicRows[oldIndex]
                                  is ProviderGroupingHeaderVM) {
                                final intent =
                                    analyzeProviderGroupingHeaderReorder(
                                      rows: logicRows,
                                      oldIndex: oldIndex,
                                      newIndex: newIndex,
                                    );
                                if (intent == null) return;

                                final visibleHeaderKeys = [
                                  for (final row in groupingRows)
                                    if (row is _DesktopProviderGroupingHeaderVM)
                                      row.groupKey,
                                ];
                                final fullDisplayKeys =
                                    buildProviderGroupDisplayKeys(
                                      groups: sp.providerGroups,
                                      ungroupedIndex:
                                          sp.providerUngroupedDisplayIndex,
                                    );
                                final oldActualIndex = fullDisplayKeys.indexOf(
                                  intent.groupKey,
                                );
                                if (oldActualIndex < 0) return;

                                final targetInsertIndex =
                                    mapVisibleGroupTargetToActualInsertIndex(
                                      fullDisplayKeys: fullDisplayKeys,
                                      visibleHeaderKeys: visibleHeaderKeys,
                                      movedGroupKey: intent.groupKey,
                                      targetVisibleIndex:
                                          intent.targetDisplayIndex,
                                    );
                                final rawNewIndex =
                                    targetInsertIndex > oldActualIndex
                                    ? targetInsertIndex + 1
                                    : targetInsertIndex;

                                try {
                                  await sp.reorderProviderGroupsWithUngrouped(
                                    oldActualIndex,
                                    rawNewIndex,
                                  );
                                } finally {
                                  if (!_groupHeaderDragActive) {
                                    _scheduleTemporaryGroupRestore();
                                  }
                                }
                                return;
                              }

                              final analysis = analyzeProviderGroupingReorder(
                                rows: logicRows,
                                oldIndex: oldIndex,
                                newIndex: newIndex,
                                isGroupCollapsed: sp.isGroupCollapsed,
                              );

                              if (analysis.blockedReason ==
                                  ProviderGroupingReorderBlockedReason
                                      .targetGroupCollapsed) {
                                showAppSnackBar(
                                  context,
                                  message: l10n.providerGroupsExpandToMoveToast,
                                  type: NotificationType.info,
                                );
                                if (mounted) setState(() {});
                                return;
                              }

                              final intent = analysis.intent;
                              if (intent == null) return;
                              final targetGroupId =
                                  intent.targetGroupKey ==
                                      SettingsProvider.providerUngroupedGroupKey
                                  ? null
                                  : intent.targetGroupKey;
                              await sp.moveProvider(
                                intent.providerKey,
                                targetGroupId,
                                intent.targetPos,
                              );
                            },
                            proxyDecorator: (child, index, animation) {
                              return AnimatedBuilder(
                                animation: animation,
                                builder: (context, _) => ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: child,
                                ),
                              );
                            },
                            itemBuilder: (ctx, i) {
                              final row = groupingRows[i];
                              if (row is _DesktopProviderGroupingHeaderVM) {
                                return KeyedSubtree(
                                  key: ValueKey(
                                    'desktop-provider-group-header-${row.groupKey}',
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      bottom: 6,
                                      top: i == 0 ? 0 : 6,
                                    ),
                                    child:
                                        _searchQuery.isNotEmpty ||
                                            _groupHeaderRestorePending
                                        ? _DesktopProviderGroupHeaderRow(
                                            title: row.title,
                                            count: row.count,
                                            collapsed: row.collapsed,
                                            onToggle: _searchQuery.isNotEmpty
                                                ? null
                                                : () => unawaited(
                                                    context
                                                        .read<
                                                          SettingsProvider
                                                        >()
                                                        .toggleGroupCollapsed(
                                                          row.groupKey,
                                                        ),
                                                  ),
                                          )
                                        : ReorderableDragStartListener(
                                            index: i,
                                            child:
                                                _DesktopProviderGroupHeaderRow(
                                                  title: row.title,
                                                  count: row.count,
                                                  collapsed: row.collapsed,
                                                  onToggle: () => unawaited(
                                                    context
                                                        .read<
                                                          SettingsProvider
                                                        >()
                                                        .toggleGroupCollapsed(
                                                          row.groupKey,
                                                        ),
                                                  ),
                                                ),
                                          ),
                                  ),
                                );
                              }
                              if (row is _DesktopProviderGroupingProviderVM) {
                                final collapsed = _searchQuery.isNotEmpty
                                    ? false
                                    : _effectiveGroupCollapsed(
                                        settings,
                                        row.groupKey,
                                      );
                                return KeyedSubtree(
                                  key: ValueKey('desktop-prov-${row.item.key}'),
                                  child: AnimatedSize(
                                    duration: const Duration(milliseconds: 260),
                                    curve: Curves.easeInOutCubic,
                                    alignment: Alignment.topCenter,
                                    child: collapsed
                                        ? const SizedBox.shrink()
                                        : Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: _searchQuery.isNotEmpty
                                                ? _buildDesktopProviderRow(
                                                    item: row.item,
                                                    settings: settings,
                                                    baseKeys: baseKeys,
                                                    colorScheme: cs,
                                                  )
                                                : ReorderableDragStartListener(
                                                    index: i,
                                                    child:
                                                        _buildDesktopProviderRow(
                                                          item: row.item,
                                                          settings: settings,
                                                          baseKeys: baseKeys,
                                                          colorScheme: cs,
                                                        ),
                                                  ),
                                          ),
                                  ),
                                );
                              }
                              return const SizedBox.shrink();
                            },
                          )
                        : ReorderableListView.builder(
                            buildDefaultDragHandles: false,
                            padding: EdgeInsets.zero,
                            itemCount: filteredOrdered.length,
                            onReorderItem: (oldIndex, newIndex) async {
                              if (_searchQuery.isNotEmpty) return;
                              final list =
                                  List<({String name, String key})>.from(
                                    ordered,
                                  );
                              final item = list.removeAt(oldIndex);
                              list.insert(newIndex, item);
                              final newOrder = [for (final e in list) e.key];
                              await settings.setProvidersOrder(newOrder);
                              if (mounted) setState(() {});
                            },
                            proxyDecorator: (child, index, animation) {
                              // No shadow; clip to rounded corners to avoid white outside of the grey card
                              return AnimatedBuilder(
                                animation: animation,
                                builder: (context, _) => ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: child,
                                ),
                              );
                            },
                            itemBuilder: (ctx, i) {
                              final item = filteredOrdered[i];
                              final row = _buildDesktopProviderRow(
                                item: item,
                                settings: settings,
                                baseKeys: baseKeys,
                                colorScheme: cs,
                              );
                              return KeyedSubtree(
                                key: ValueKey('desktop-prov-${item.key}'),
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _searchQuery.isNotEmpty
                                      ? row
                                      : ReorderableDragStartListener(
                                          index: i,
                                          child: row,
                                        ),
                                ),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 8),
                  // Bottom add button
                  _AddFullWidthButton(
                    height: 36,
                    label: l10n.addProviderSheetAddButton,
                    onTap: () async {
                      final created = await showDesktopAddProviderDialog(
                        context,
                      );
                      if (!mounted) return;
                      if (created != null && created.isNotEmpty) {
                        _openProvider(created);
                      }
                    },
                  ),
                ],
              ),
            ),
            detail: rightPane,
          ),
        ),
      ),
    );
  }
}

sealed class _DesktopProviderGroupingRowVM {
  const _DesktopProviderGroupingRowVM();
}

class _DesktopProviderGroupingHeaderVM extends _DesktopProviderGroupingRowVM {
  const _DesktopProviderGroupingHeaderVM({
    required this.groupKey,
    required this.title,
    required this.count,
    required this.collapsed,
  });

  final String groupKey;
  final String title;
  final int count;
  final bool collapsed;
}

class _DesktopProviderGroupingProviderVM extends _DesktopProviderGroupingRowVM {
  const _DesktopProviderGroupingProviderVM({
    required this.item,
    required this.groupKey,
  });

  final ({String name, String key}) item;
  final String groupKey;
}

class _DesktopProvidersSearchField extends StatelessWidget {
  const _DesktopProvidersSearchField({
    required this.controller,
    required this.hintText,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final hasText = controller.text.trim().isNotEmpty;

    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: TextStyle(color: cs.onSurface, fontSize: 14),
      cursorColor: cs.primary,
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(
          color: cs.onSurface.withValues(alpha: 0.5),
          fontSize: 13.5,
        ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        prefixIcon: Icon(
          lucide.Lucide.Search,
          size: 16,
          color: cs.onSurface.withValues(alpha: 0.5),
        ),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 34,
          minHeight: 34,
        ),
        suffixIcon: hasText
            ? IconButton(
                onPressed: onClear,
                icon: Icon(
                  lucide.Lucide.X,
                  size: 14,
                  color: cs.onSurface.withValues(alpha: 0.48),
                ),
                tooltip: hintText,
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                hoverColor: Colors.transparent,
              )
            : null,
        suffixIconConstraints: const BoxConstraints(
          minWidth: 34,
          minHeight: 34,
        ),
        filled: true,
        fillColor: cs.onSurface.withValues(alpha: isDark ? 0.12 : 0.08),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _DesktopProviderGroupHeaderRow extends StatefulWidget {
  const _DesktopProviderGroupHeaderRow({
    required this.title,
    required this.count,
    required this.collapsed,
    this.onToggle,
  });

  final String title;
  final int count;
  final bool collapsed;
  final VoidCallback? onToggle;

  @override
  State<_DesktopProviderGroupHeaderRow> createState() =>
      _DesktopProviderGroupHeaderRowState();
}

class _DesktopProviderGroupHeaderRowState
    extends State<_DesktopProviderGroupHeaderRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = _hover
        ? (cs.onSurface.withValues(alpha: isDark ? 0.06 : 0.04))
        : Colors.transparent;

    return MouseRegion(
      cursor: widget.onToggle == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggle,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Row(
            children: [
              AnimatedRotation(
                turns: widget.collapsed ? 0.0 : 0.25, // right -> down
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                child: Icon(
                  lucide.Lucide.ChevronRight,
                  size: 16,
                  color: cs.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: AppFontWeights.emphasis,
                    color: cs.onSurface.withValues(alpha: 0.9),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _GreyCapsule(label: '${widget.count}'),
            ],
          ),
        ),
      ),
    );
  }
}

class DesktopProviderDetailPane extends StatefulWidget {
  const DesktopProviderDetailPane({
    super.key,
    required this.providerKey,
    required this.displayName,
    this.oauthAccount,
    this.oauthFooter,
    this.onSyncModels,
    this.syncingModels = false,
    this.onClose,
  });
  final String providerKey;
  final String displayName;
  final Widget? oauthAccount;
  final Widget? oauthFooter;
  final VoidCallback? onSyncModels;
  final bool syncingModels;
  final VoidCallback? onClose;
  @override
  State<DesktopProviderDetailPane> createState() =>
      _DesktopProviderDetailPaneState();
}

class _DesktopProviderDetailPaneState extends State<DesktopProviderDetailPane> {
  late SettingsProvider _settings;
  BuildContext? _notificationContext;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _settings = context.read<SettingsProvider>();
    _notificationContext = Navigator.maybeOf(context)?.context;
  }

  bool _showSearch = false;
  final TextEditingController _filterCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  bool _showApiKey = false;

  // 批量选择模式相关
  bool _isSelectionMode = false;
  final Set<String> _selectedModels = {};
  bool _isDetecting = false;
  bool _detectUseStream = false;
  final Map<String, bool> _detectionResults = {};
  final Map<String, String> _detectionErrorMessages = {};
  String? _currentDetectingModel;
  final Set<String> _pendingModels = {};
  int _providerScopedStateEpoch = 0;

  ({String model, int ms, ProviderTestFailure? failure})? _lastTest;
  int _testRun = 0;

  // Persistent controllers for provider top inputs (desktop)
  // Avoid rebuilding controllers each frame which breaks focus/IME
  final TextEditingController _apiKeyCtrl = TextEditingController();
  final TextEditingController _baseUrlCtrl = TextEditingController();
  ProviderUrlEditor? _baseEditor;
  final _baseFieldKey = GlobalKey<ProviderBaseUrlFieldState>();
  final TextEditingController _locationCtrl = TextEditingController();
  final TextEditingController _projectIdCtrl = TextEditingController();
  final TextEditingController _saJsonCtrl = TextEditingController();
  final TextEditingController _apiPathCtrl = TextEditingController();
  final TextEditingController _balanceApiPathCtrl = TextEditingController();
  final TextEditingController _balanceResultPathCtrl = TextEditingController();
  final TextEditingController _balanceBodyCtrl = TextEditingController();
  final TextEditingController _providerSettingsNameCtrl =
      TextEditingController();
  final TextEditingController _proxyHostCtrl = TextEditingController();
  final TextEditingController _proxyPortCtrl = TextEditingController();
  final TextEditingController _proxyUserCtrl = TextEditingController();
  final TextEditingController _proxyPassCtrl = TextEditingController();
  bool _balanceLoading = false;

  void _syncCtrl(TextEditingController c, String newText) {
    final v = c.value;
    // Do not disturb ongoing IME composition
    if (v.composing.isValid) return;
    if (c.text != newText) {
      c.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: newText.length),
      );
    }
  }

  void _syncControllersFromConfig(ProviderConfig cfg) {
    _syncCtrl(_apiKeyCtrl, cfg.apiKey);
    if (_baseEditor == null) {
      _syncCtrl(_baseUrlCtrl, cfg.baseUrl);
      _baseEditor = ProviderUrlEditor(
        _baseUrlCtrl,
        autoVersionDisabled: cfg.isFal || cfg.autoVersionDisabled,
      );
    } else {
      _baseEditor!.sync(cfg);
    }
    _syncCtrl(_apiPathCtrl, cfg.chatPath ?? '/chat/completions');
    _syncCtrl(_locationCtrl, cfg.location ?? '');
    _syncCtrl(_projectIdCtrl, cfg.projectId ?? '');
    _syncCtrl(_saJsonCtrl, cfg.serviceAccountJson ?? '');
    _syncCtrl(_balanceBodyCtrl, cfg.balanceBody);
    _syncCtrl(
      _balanceApiPathCtrl,
      cfg.balanceApiPath ??
          ProviderConfig.defaultsFor(
            widget.providerKey,
            displayName: widget.displayName,
          ).balanceApiPath ??
          '/credits',
    );
    _syncCtrl(
      _balanceResultPathCtrl,
      cfg.balanceResultPath ??
          ProviderConfig.defaultsFor(
            widget.providerKey,
            displayName: widget.displayName,
          ).balanceResultPath ??
          'data.total_usage',
    );
  }

  void _syncProviderSettingsControllersFromConfig(ProviderConfig cfg) {
    _syncCtrl(_providerSettingsNameCtrl, cfg.name);
    _syncCtrl(_proxyHostCtrl, cfg.proxyHost ?? '');
    _syncCtrl(_proxyPortCtrl, cfg.proxyPort ?? '8080');
    _syncCtrl(_proxyUserCtrl, cfg.proxyUsername ?? '');
    _syncCtrl(_proxyPassCtrl, cfg.proxyPassword ?? '');
  }

  void _clearProviderScopedState({bool cancelRunningDetection = false}) {
    if (cancelRunningDetection) {
      _providerScopedStateEpoch += 1;
      _isDetecting = false;
    }
    _selectedModels.clear();
    _detectionResults.clear();
    _detectionErrorMessages.clear();
    _pendingModels.clear();
    _currentDetectingModel = null;
    _isSelectionMode = false;
  }

  @override
  void didUpdateWidget(covariant DesktopProviderDetailPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.providerKey == widget.providerKey) return;
    _clearProviderScopedState(cancelRunningDetection: true);
    _lastTest = null;
    _testRun++;
    _commitPendingBaseUrl(oldWidget.providerKey);
    _baseEditor?.dispose();
    _baseEditor = null;
    final cfg = context.read<SettingsProvider>().getProviderConfig(
      widget.providerKey,
      defaultName: widget.displayName,
    );
    _syncControllersFromConfig(cfg);
    _syncProviderSettingsControllersFromConfig(cfg);
  }

  void _commitPendingBaseUrl(String providerKey) {
    final editor = _baseEditor;
    if (editor == null || !editor.dirty) return;
    final settings = _settings;
    if (!settings.providerConfigs.containsKey(providerKey) &&
        !SettingsProvider.isBuiltInProvider(providerKey)) {
      return;
    }
    final previous = settings.getProviderConfig(providerKey);
    final kind = ProviderConfig.classify(
      providerKey,
      explicitType: previous.providerType,
    );
    final bare = normalizeBaseUrl(
      editor.controller.text,
      kind,
      allowAutoVersion: false,
    ).value;
    final result = editor.commit(kind);
    if (result.error != null) return;
    final disabled = editor.autoVersionDisabled;
    final notificationContext = _notificationContext;
    // Notify settings after the old pane's subtree has finished unmounting.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!settings.providerConfigs.containsKey(providerKey) &&
          !SettingsProvider.isBuiltInProvider(providerKey)) {
        return;
      }
      final latest = settings.getProviderConfig(providerKey);
      await settings.setProviderConfig(
        providerKey,
        latest.copyWith(
          baseUrl: result.value,
          autoVersionDisabled: disabled,
          chatPath: kind == ProviderKind.openai ? result.movedPath : null,
        ),
      );
      if (notificationContext == null ||
          !notificationContext.mounted ||
          !result.notes.contains(NormalizeNote.addedVersion)) {
        return;
      }
      final l10n = AppLocalizations.of(notificationContext)!;
      showAppSnackBar(
        notificationContext,
        message: l10n.providerAutoVersionAdded(providerUrlVersion(kind)),
        actionLabel: l10n.providerUndo,
        onAction: () =>
            undoSavedProviderUrl(settings, providerKey, bare, result.value),
      );
    });
  }

  void _saveApiPath() {
    final old = _settings.getProviderConfig(
      widget.providerKey,
      defaultName: widget.displayName,
    );
    if (_apiPathCtrl.text == (old.chatPath ?? '/chat/completions')) return;
    _settings.setProviderConfig(
      widget.providerKey,
      old.copyWith(chatPath: _apiPathCtrl.text),
    );
  }

  @override
  void dispose() {
    _commitPendingBaseUrl(widget.providerKey);
    _filterCtrl.dispose();
    _searchFocus.dispose();
    _apiKeyCtrl.dispose();
    _baseEditor?.dispose();
    _baseUrlCtrl.dispose();
    _locationCtrl.dispose();
    _projectIdCtrl.dispose();
    _saJsonCtrl.dispose();
    _apiPathCtrl.dispose();
    _balanceApiPathCtrl.dispose();
    _balanceResultPathCtrl.dispose();
    _balanceBodyCtrl.dispose();
    _providerSettingsNameCtrl.dispose();
    _proxyHostCtrl.dispose();
    _proxyPortCtrl.dispose();
    _proxyUserCtrl.dispose();
    _proxyPassCtrl.dispose();
    super.dispose();
  }

  Future<String?> _inputDialog(
    BuildContext context, {
    required String title,
    required String hint,
  }) async {
    final ctrl = TextEditingController();
    String? result;
    await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        backgroundColor: context.overlaySurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: AppFontWeights.emphasis,
                        ),
                      ),
                    ),
                    _IconBtn(
                      icon: lucide.Lucide.X,
                      onTap: () => Navigator.of(ctx).maybePop(),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  style: TextStyle(fontSize: 13),
                  decoration: _inputDecoration(ctx).copyWith(hintText: hint),
                  onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: _DeskIosButton(
                    label: AppLocalizations.of(
                      context,
                    )!.assistantEditEmojiDialogSave,
                    filled: true,
                    dense: true,
                    onTap: () => Navigator.of(ctx).pop(ctrl.text.trim()),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).then((v) => result = v);
    return (result ?? '').trim().isEmpty ? null : result!.trim();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final sp = context.watch<SettingsProvider>();
    final cfg = sp.getProviderConfig(
      widget.providerKey,
      defaultName: widget.displayName,
    );
    // Keep controllers synced without breaking IME composition
    _syncControllersFromConfig(cfg);
    final kind = ProviderConfig.classify(
      widget.providerKey,
      explicitType: cfg.providerType,
    );

    final models = List<String>.from(cfg.models);
    final allSelected =
        _selectedModels.length == models.length && models.isNotEmpty;
    final hasFailedDetectedModels = _failedDetectedModels(models).isNotEmpty;
    final filter = _filterCtrl.text.trim();
    final filtered = _applyFilter(models, filter);
    final groups = _groupModels(filtered);

    if (cfg.isOAuth) return _buildOAuthDetails(context, cfg, groups);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._buildHeader(context, cfg),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              // Partner info banners
              if (widget.providerKey.toLowerCase() == 'tensdaq') ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: cs.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '革命性竞价 AI MaaS 平台，价格由市场供需决定，告别高成本固定定价。',
                        style: TextStyle(
                          color: cs.onSurface.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text.rich(
                        TextSpan(
                          text: '官网：',
                          style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.8),
                          ),
                          children: [
                            TextSpan(
                              text: 'https://dashboard.x-aio.com',
                              style: TextStyle(
                                color: cs.primary,
                                fontWeight: AppFontWeights.emphasis,
                              ),
                              recognizer: TapGestureRecognizer()
                                ..onTap = () async {
                                  final uri = Uri.parse(
                                    'https://dashboard.x-aio.com',
                                  );
                                  try {
                                    final ok = await launchUrl(
                                      uri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                    if (!ok) {
                                      await launchUrl(uri);
                                    }
                                  } catch (_) {
                                    await launchUrl(uri);
                                  }
                                },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              if (widget.providerKey.toLowerCase() == 'siliconflow') ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: cs.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          text: '官网：',
                          style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.8),
                          ),
                          children: [
                            TextSpan(
                              text: 'https://siliconflow.cn',
                              style: TextStyle(
                                color: cs.primary,
                                fontWeight: AppFontWeights.emphasis,
                              ),
                              recognizer: TapGestureRecognizer()
                                ..onTap = () async {
                                  final uri = Uri.parse(
                                    'https://siliconflow.cn',
                                  );
                                  try {
                                    final ok = await launchUrl(
                                      uri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                    if (!ok) {
                                      await launchUrl(uri);
                                    }
                                  } catch (_) {
                                    await launchUrl(uri);
                                  }
                                },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              if (widget.providerKey.toLowerCase() == '随想ai中转站') ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: cs.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '可靠高效的 API 中继服务，提供 Claude、Codex、Gemini 等中继服务。注重隐私·无数据倒卖·无模型掺水，充值额度 1:1，按量付费。多线路冗余、跨区域容灾、自动故障切换，长链路 SSE 不中断。',
                        style: TextStyle(
                          color: cs.onSurface.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text.rich(
                        TextSpan(
                          text: '官网：',
                          style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.8),
                          ),
                          children: [
                            TextSpan(
                              text: 'https://sui-xiang.com',
                              style: TextStyle(
                                color: cs.primary,
                                fontWeight: AppFontWeights.emphasis,
                              ),
                              recognizer: TapGestureRecognizer()
                                ..onTap = () async {
                                  final uri = Uri.parse(
                                    'https://sui-xiang.com',
                                  );
                                  try {
                                    final ok = await launchUrl(
                                      uri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                    if (!ok) {
                                      await launchUrl(uri);
                                    }
                                  } catch (_) {
                                    await launchUrl(uri);
                                  }
                                },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              if (widget.providerKey.toLowerCase() == 'marucode') ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: cs.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '偶尔做做慈善的小破站 API，自营号池，主要提供 Codex、Claude Code、GPT Image 等主流模型。支持 Websocket 协议，明码标价(Codex 0.25x, CC 1.5x)，透明汇率(1:1)，新用户注册送 2 刀。',
                        style: TextStyle(
                          color: cs.onSurface.withValues(alpha: 0.8),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text.rich(
                        TextSpan(
                          text: '官网：',
                          style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.8),
                          ),
                          children: [
                            TextSpan(
                              text: 'https://api.muteki.site',
                              style: TextStyle(
                                color: cs.primary,
                                fontWeight: AppFontWeights.emphasis,
                              ),
                              recognizer: TapGestureRecognizer()
                                ..onTap = () async {
                                  final uri = Uri.parse(
                                    'https://api.muteki.site/register?aff=kelivo&promo=kelivo',
                                  );
                                  try {
                                    final ok = await launchUrl(
                                      uri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                    if (!ok) {
                                      await launchUrl(uri);
                                    }
                                  } catch (_) {
                                    await launchUrl(uri);
                                  }
                                },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              ProviderSponsorCard(providerKey: widget.providerKey),

              // API Key (hidden when Google Vertex)
              if (!(kind == ProviderKind.google && (cfg.vertexAI == true))) ...[
                Row(
                  children: [
                    Expanded(
                      child: _sectionLabel(
                        context,
                        AppLocalizations.of(context)!.multiKeyPageKey,
                        bold: true,
                      ),
                    ),
                    if (_lastTest case final result?) ...[
                      Flexible(
                        flex: 4,
                        child: _lastTestResult(context, result),
                      ),
                    ],
                    const SizedBox(width: 8),
                    Tooltip(
                      message: l10n.providerDetailPageTestButton,
                      child: _IconTextBtn(
                        icon: lucide.Lucide.HeartPulse,
                        label: l10n.providerDetailPageTestButton,
                        onTap: () => _showTestConnectionDialog(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (cfg.multiKeyEnabled == true)
                  Row(
                    children: [
                      Expanded(
                        child: AbsorbPointer(
                          child: Opacity(
                            opacity: 0.6,
                            child: TextField(
                              controller: TextEditingController(
                                text: '••••••••',
                              ),
                              readOnly: true,
                              style: TextStyle(fontSize: 14),
                              decoration: _inputDecoration(context),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _DeskIosButton(
                        label: l10n.providerDetailPageManageKeysButton,
                        filled: false,
                        dense: true,
                        onTap: () => _showMultiKeyDialog(context),
                      ),
                    ],
                  )
                else
                  ProviderInputRow(
                    controller: _apiKeyCtrl,
                    desktop: true,
                    obscure: !_showApiKey,
                    enableSuggestions: false,
                    mono: _showApiKey,
                    hint: cfg.isFal
                        ? l10n.creationFalKeyHint
                        : l10n.providerDetailPageApiKeyExample,
                    trailing: TrailingKind.eye,
                    onTrailingTap: () =>
                        setState(() => _showApiKey = !_showApiKey),
                    onChanged: (value) {
                      final old = sp.getProviderConfig(
                        widget.providerKey,
                        defaultName: widget.displayName,
                      );
                      sp.setProviderConfig(
                        widget.providerKey,
                        old.copyWith(apiKey: value),
                      );
                    },
                  ),
                const SizedBox(height: 14),
              ],

              // API Base URL or Vertex AI fields
              if (!(kind == ProviderKind.google && (cfg.vertexAI == true))) ...[
                ProviderBaseUrlField(
                  key: _baseFieldKey,
                  editor: _baseEditor!,
                  config: cfg,
                  desktop: true,
                  enabled: widget.providerKey.toLowerCase() != 'kelivoin',
                  onDetachedUndo: (bare, replaced) =>
                      undoSavedProviderUrl(sp, cfg.id, bare, replaced),
                  restoreDefault: SettingsProvider.isBuiltInProvider(
                    widget.providerKey,
                  ),
                  defaultBaseUrl: ProviderConfig.defaultsFor(
                    widget.providerKey,
                    displayName: widget.displayName,
                  ).baseUrl,
                  onCommit: (result) {
                    final old = sp.getProviderConfig(
                      widget.providerKey,
                      defaultName: widget.displayName,
                    );
                    sp.setProviderConfig(
                      widget.providerKey,
                      old.copyWith(
                        baseUrl: result.value,
                        autoVersionDisabled: _baseEditor!.autoVersionDisabled,
                        chatPath: kind == ProviderKind.openai
                            ? result.movedPath
                            : null,
                      ),
                    );
                  },
                ),
              ] else ...[
                _sectionLabel(
                  context,
                  l10n.providerDetailPageLocationLabel,
                  bold: true,
                ),
                const SizedBox(height: 6),
                Focus(
                  onFocusChange: (has) async {
                    if (!has) {
                      final v = _locationCtrl.text.trim();
                      final old = sp.getProviderConfig(
                        widget.providerKey,
                        defaultName: widget.displayName,
                      );
                      await sp.setProviderConfig(
                        widget.providerKey,
                        old.copyWith(location: v),
                      );
                    }
                  },
                  child: TextField(
                    controller: _locationCtrl,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) async {
                      final v = _locationCtrl.text.trim();
                      final old = sp.getProviderConfig(
                        widget.providerKey,
                        defaultName: widget.displayName,
                      );
                      await sp.setProviderConfig(
                        widget.providerKey,
                        old.copyWith(location: v),
                      );
                    },
                    onEditingComplete: () async {
                      final v = _locationCtrl.text.trim();
                      final old = sp.getProviderConfig(
                        widget.providerKey,
                        defaultName: widget.displayName,
                      );
                      await sp.setProviderConfig(
                        widget.providerKey,
                        old.copyWith(location: v),
                      );
                    },
                    onChanged: (v) async {
                      if (_locationCtrl.value.composing.isValid) return;
                      final old = sp.getProviderConfig(
                        widget.providerKey,
                        defaultName: widget.displayName,
                      );
                      await sp.setProviderConfig(
                        widget.providerKey,
                        old.copyWith(location: v.trim()),
                      );
                    },
                    style: TextStyle(fontSize: 14),
                    decoration: _inputDecoration(
                      context,
                    ).copyWith(hintText: 'us-central1'),
                  ),
                ),
                const SizedBox(height: 14),
                _sectionLabel(
                  context,
                  l10n.providerDetailPageProjectIdLabel,
                  bold: true,
                ),
                const SizedBox(height: 6),
                Focus(
                  onFocusChange: (has) async {
                    if (!has) {
                      final v = _projectIdCtrl.text.trim();
                      final old = sp.getProviderConfig(
                        widget.providerKey,
                        defaultName: widget.displayName,
                      );
                      await sp.setProviderConfig(
                        widget.providerKey,
                        old.copyWith(projectId: v),
                      );
                    }
                  },
                  child: TextField(
                    controller: _projectIdCtrl,
                    onChanged: (v) async {
                      if (_projectIdCtrl.value.composing.isValid) return;
                      final old = sp.getProviderConfig(
                        widget.providerKey,
                        defaultName: widget.displayName,
                      );
                      await sp.setProviderConfig(
                        widget.providerKey,
                        old.copyWith(projectId: v.trim()),
                      );
                    },
                    onSubmitted: (_) async {
                      final v = _projectIdCtrl.text.trim();
                      final old = sp.getProviderConfig(
                        widget.providerKey,
                        defaultName: widget.displayName,
                      );
                      await sp.setProviderConfig(
                        widget.providerKey,
                        old.copyWith(projectId: v),
                      );
                    },
                    onEditingComplete: () async {
                      final v = _projectIdCtrl.text.trim();
                      final old = sp.getProviderConfig(
                        widget.providerKey,
                        defaultName: widget.displayName,
                      );
                      await sp.setProviderConfig(
                        widget.providerKey,
                        old.copyWith(projectId: v),
                      );
                    },
                    style: TextStyle(fontSize: 14),
                    decoration: _inputDecoration(
                      context,
                    ).copyWith(hintText: 'my-project-id'),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 2, top: 5),
                  child: ProviderRequestUrlPreview(config: cfg),
                ),
                const SizedBox(height: 14),
                _sectionLabel(
                  context,
                  l10n.providerDetailPageServiceAccountJsonLabel,
                  bold: true,
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 120),
                  child: Focus(
                    onFocusChange: (has) async {
                      if (!has) {
                        final v = _saJsonCtrl.text;
                        final old = sp.getProviderConfig(
                          widget.providerKey,
                          defaultName: widget.displayName,
                        );
                        await sp.setProviderConfig(
                          widget.providerKey,
                          old.copyWith(serviceAccountJson: v),
                        );
                      }
                    },
                    child: TextField(
                      controller: _saJsonCtrl,
                      maxLines: null,
                      minLines: 6,
                      onChanged: (v) async {
                        if (_saJsonCtrl.value.composing.isValid) return;
                        final old = sp.getProviderConfig(
                          widget.providerKey,
                          defaultName: widget.displayName,
                        );
                        await sp.setProviderConfig(
                          widget.providerKey,
                          old.copyWith(serviceAccountJson: v),
                        );
                      },
                      style: TextStyle(fontSize: 14),
                      decoration: _inputDecoration(context).copyWith(
                        hintText: '{\n  "type": "service_account", ...\n}',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _DeskIosButton(
                    label: l10n.providerDetailPageImportJsonButton,
                    filled: false,
                    dense: true,
                    onTap: () async {
                      final res = await FilePicker.platform.pickFiles(
                        type: FileType.custom,
                        allowedExtensions: ['json'],
                        withData: true,
                      );
                      if (res == null || res.files.isEmpty) return;

                      final file = res.files.first;
                      // Desktop FilePicker may not include bytes unless withData is true; fall back to disk read.
                      String? content;
                      if (file.bytes != null && file.bytes!.isNotEmpty) {
                        content = utf8.decode(file.bytes!);
                      } else if (file.path != null && file.path!.isNotEmpty) {
                        try {
                          content = await File(file.path!).readAsString();
                        } catch (_) {}
                      }
                      if (!context.mounted) return;
                      if (content == null || content.trim().isEmpty) {
                        showAppSnackBar(
                          context,
                          message: l10n
                              .providerDetailPageImportJsonReadFailedMessage,
                          type: NotificationType.error,
                        );
                        return;
                      }

                      String projectId = cfg.projectId ?? '';
                      try {
                        final obj = jsonDecode(content);
                        projectId =
                            (obj['project_id'] as String?)?.trim() ?? projectId;
                      } catch (_) {}
                      final old = sp.getProviderConfig(
                        widget.providerKey,
                        defaultName: widget.displayName,
                      );
                      final updated = old.copyWith(
                        serviceAccountJson: content,
                        projectId: projectId,
                      );
                      _syncControllersFromConfig(updated);
                      await sp.setProviderConfig(widget.providerKey, updated);
                    },
                  ),
                ),
              ],

              // API Path (OpenAI chat)
              if (kind == ProviderKind.openai &&
                  !cfg.isFal &&
                  (cfg.useResponseApi != true)) ...[
                const SizedBox(height: 14),
                Focus(
                  onFocusChange: (hasFocus) {
                    if (!hasFocus) _saveApiPath();
                  },
                  child: ProviderInputRow(
                    label: l10n.providerDetailPageApiPathLabel,
                    controller: _apiPathCtrl,
                    desktop: true,
                    enabled: !const [
                      'openai',
                      'tensdaq',
                      'kelivoin',
                    ].contains(widget.providerKey.toLowerCase()),
                    hint: '/chat/completions',
                    onSubmitted: (_) => _saveApiPath(),
                    onChanged: (_) {
                      if (_apiPathCtrl.value.composing.isValid) return;
                      _saveApiPath();
                    },
                  ),
                ),
              ],

              const SizedBox(height: 18),
              // Models header with count + search + actions (test / add / fetch)
              LayoutBuilder(
                builder: (context, constraints) {
                  final leading = Row(
                    children: [
                      Text(
                        AppLocalizations.of(
                          context,
                        )!.providerDetailPageModelsTitle,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: AppFontWeights.emphasis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _GreyCapsule(label: '${models.length}'),
                      const Spacer(),
                      Flexible(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            width: _showSearch ? 180 : 28,
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 140),
                              transitionBuilder: (child, anim) =>
                                  FadeTransition(opacity: anim, child: child),
                              child: _showSearch
                                  ? TextField(
                                      key: const ValueKey('search-field'),
                                      controller: _filterCtrl,
                                      focusNode: _searchFocus,
                                      autofocus: true,
                                      style: TextStyle(fontSize: 14),
                                      decoration: _inputDecoration(context)
                                          .copyWith(
                                            hintText: l10n
                                                .providerDetailPageFilterHint,
                                            isDense: true,
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                          ),
                                      onChanged: (_) => setState(() {}),
                                    )
                                  : _IconBtn(
                                      key: const ValueKey('search-icon'),
                                      icon: lucide.Lucide.Search,
                                      onTap: () => setState(() {
                                        _showSearch = true;
                                        _searchFocus.addListener(() {
                                          if (!_searchFocus.hasFocus) {
                                            setState(() => _showSearch = false);
                                          }
                                        });
                                      }),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                  final actions = <Widget>[
                    if (_isSelectionMode) ...[
                      Tooltip(
                        message: l10n.homePageCancel,
                        child: _IconBtn(
                          icon: lucide.Lucide.X,
                          onTap: _exitSelectionMode,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: allSelected
                            ? l10n.mcpAssistantSheetClearAll
                            : l10n.mcpAssistantSheetSelectAll,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 160),
                          transitionBuilder: (child, anim) =>
                              ScaleTransition(scale: anim, child: child),
                          child: _IconBtn(
                            key: ValueKey(allSelected),
                            icon: allSelected
                                ? lucide.Lucide.Square
                                : lucide.Lucide.CheckSquare,
                            color: cs.onSurface.withValues(alpha: 0.85),
                            onTap: () {
                              setState(() {
                                if (allSelected) {
                                  _selectedModels.clear();
                                } else {
                                  _selectedModels.clear();
                                  _selectedModels.addAll(models);
                                }
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: l10n.providerDetailPageUseStreamingLabel,
                        child: GestureDetector(
                          onTap: () => setState(
                            () => _detectUseStream = !_detectUseStream,
                          ),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: _detectUseStream
                                  ? cs.onSurface.withValues(alpha: 0.08)
                                  : Colors.transparent,
                            ),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 160),
                              transitionBuilder: (child, anim) =>
                                  ScaleTransition(scale: anim, child: child),
                              child: Icon(
                                _detectUseStream
                                    ? lucide.Lucide.AudioWaveform
                                    : lucide.Lucide.SquareEqual,
                                key: ValueKey(_detectUseStream),
                                size: 18,
                                color: cs.onSurface.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: _isDetecting
                            ? l10n.providerDetailPageBatchDetecting
                            : l10n.providerDetailPageBatchDetectStart,
                        child: _IconTextBtn(
                          icon: _isDetecting
                              ? lucide.Lucide.Loader
                              : lucide.Lucide.HeartPulse,
                          label: _isDetecting
                              ? l10n.providerDetailPageBatchDetecting
                              : l10n.providerDetailPageBatchDetectButton,
                          color: _selectedModels.isEmpty
                              ? cs.onSurface.withValues(alpha: 0.4)
                              : null,
                          onTap: () {
                            if (_selectedModels.isEmpty) return;
                            _startDetection();
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: l10n
                            .providerDetailPageDeleteFailedDetectedModelsTooltip,
                        child: _IconBtn(
                          icon: lucide.Lucide.CircleX,
                          color: !hasFailedDetectedModels || _isDetecting
                              ? cs.onSurface.withValues(alpha: 0.4)
                              : cs.error,
                          onTap: _confirmDeleteFailedDetectedModels,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message:
                            l10n.providerDetailPageDeleteSelectedModelsTooltip,
                        child: _IconTextBtn(
                          icon: lucide.Lucide.Trash2,
                          label:
                              l10n.providerDetailPageDeleteSelectedModelsButton,
                          color: _selectedModels.isEmpty || _isDetecting
                              ? cs.onSurface.withValues(alpha: 0.4)
                              : cs.error,
                          onTap: _confirmDeleteSelectedModels,
                        ),
                      ),
                    ] else ...[
                      if (!_isDetecting)
                        Tooltip(
                          message: l10n.providerDetailPageMultiSelectButton,
                          child: _IconBtn(
                            icon: lucide.Lucide.CheckSquare,
                            onTap: _enterSelectionMode,
                          ),
                        )
                      else
                        Tooltip(
                          message: l10n.providerDetailPageBatchDetecting,
                          child: _IconBtn(
                            icon: lucide.Lucide.Loader,
                            onTap: () {},
                          ),
                        ),
                      const SizedBox(width: 6),
                      if (models.length > 1 && filter.isEmpty) ...[
                        Tooltip(
                          message: l10n.providerDetailPageReorderModels,
                          child: _IconBtn(
                            icon: lucide.Lucide.ListOrdered,
                            onTap: () {
                              final providerKey = widget.providerKey;
                              showDialog<void>(
                                context: context,
                                builder: (_) => _DesktopModelOrderDialog(
                                  providerKey: providerKey,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Tooltip(
                        message: l10n.providerDetailPageAddNewModelButton,
                        child: _IconBtn(
                          icon: lucide.Lucide.Plus,
                          onTap: () => _createModel(context),
                        ),
                      ),
                      if (models.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message:
                              l10n.providerDetailPageDeleteAllModelsTooltip,
                          child: _IconBtn(
                            icon: lucide.Lucide.Trash2,
                            color: cs.onSurface.withValues(alpha: 0.85),
                            onTap: _confirmDeleteAllModels,
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      Tooltip(
                        message: l10n.providerDetailPageFetchModelsButton,
                        child: _IconTextBtn(
                          icon: lucide.Lucide.RefreshCcwDot,
                          label: l10n.providerDetailPageFetchModelsButton,
                          onTap: () async {
                            final current = sp.getProviderConfig(
                              widget.providerKey,
                            );
                            if (current.isFal) {
                              await showFalModelPicker(
                                context,
                                current,
                                desktop: true,
                              );
                              return;
                            }
                            final providerName = widget.displayName;
                            await showModelFetchDialog(
                              context,
                              providerKey: widget.providerKey,
                              providerDisplayName: providerName,
                            );
                          },
                        ),
                      ),
                    ],
                  ];
                  final compact =
                      constraints.maxWidth < (_isSelectionMode ? 800 : 520);
                  return Flex(
                    direction: compact ? Axis.vertical : Axis.horizontal,
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: compact
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        fit: compact ? FlexFit.loose : FlexFit.tight,
                        child: leading,
                      ),
                      SizedBox(width: compact ? 0 : 6, height: compact ? 8 : 0),
                      Flexible(
                        flex: compact ? 1 : 0,
                        fit: FlexFit.loose,
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          runSpacing: 8,
                          children: actions,
                        ),
                      ),
                    ],
                  );
                },
              ),

              if (cfg.isFal) ...[
                const SizedBox(height: 8),
                const FalCatalogNotice(),
              ],
              const SizedBox(height: 6),
              // Accordion groups
              for (final entry in groups.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ModelGroupAccordion(
                    group: entry.key,
                    modelIds: entry.value,
                    providerKey: widget.providerKey,
                    isSelectionMode: _isSelectionMode,
                    selectedModels: _selectedModels,
                    onSelectionChanged: (newSelection) {
                      setState(() {
                        _selectedModels.clear();
                        _selectedModels.addAll(newSelection);
                      });
                    },
                    detectionResults: _detectionResults,
                    detectionErrorMessages: _detectionErrorMessages,
                    currentDetectingModel: _currentDetectingModel,
                    pendingModels: _pendingModels,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildHeader(BuildContext context, ProviderConfig cfg) {
    final cs = Theme.of(context).colorScheme;
    final sp = context.read<SettingsProvider>();
    return [
      SizedBox(
        height: 36,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              // Title + Settings button grouped at left, per request
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: Text(
                          cfg.name.isNotEmpty ? cfg.name : widget.providerKey,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: AppFontWeights.emphasis,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IosIconButton(
                      key: ValueKey(
                        'desktop-provider-settings-${widget.providerKey}',
                      ),
                      icon: lucide.Lucide.Settings,
                      size: 18,
                      minSize: 28,
                      padding: const EdgeInsets.all(5),
                      tooltip: AppLocalizations.of(
                        context,
                      )!.providerDetailPageEditTooltip,
                      onTap: () => _showProviderSettingsDialog(context),
                    ),
                    const SizedBox(width: 4),
                    IosIconButton(
                      icon: lucide.Lucide.Coins,
                      size: 18,
                      minSize: 28,
                      padding: const EdgeInsets.all(5),
                      tooltip: AppLocalizations.of(
                        context,
                      )!.providerPricingEntry,
                      onTap: () => showProviderPricing(
                        context,
                        providerKey: widget.providerKey,
                      ),
                    ),
                    if (cfg.balanceEnabled == true) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 120),
                        child: ProviderBalanceBadge(
                          providerKey: widget.providerKey,
                          displayName: widget.displayName,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: AppFontWeights.emphasis,
                          ),
                          color: cs.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IosSwitch(
                value: cfg.enabled,
                onChanged: (v) async {
                  if (cfg.isOAuth) {
                    final current = sp.getProviderConfig(cfg.id);
                    await sp.setProviderConfig(
                      cfg.id,
                      current.copyWith(enabled: v),
                    );
                    return;
                  }
                  final ap = context.read<AssistantProvider>();
                  final chatService = context.read<ChatService>();
                  final old = sp.getProviderConfig(
                    widget.providerKey,
                    defaultName: widget.displayName,
                  );
                  await sp.setProviderConfig(
                    widget.providerKey,
                    old.copyWith(enabled: v),
                  );
                  // If provider is now disabled, clear model selections referencing it
                  if (!v && old.enabled) {
                    await sp.clearSelectionsForProvider(widget.providerKey);
                    try {
                      for (final a in ap.assistants) {
                        if (a.chatModelProvider == widget.providerKey) {
                          await ap.updateAssistant(
                            a.copyWith(clearChatModel: true),
                          );
                        }
                      }
                      // Conversations can pin a model too.
                      await chatService.clearConversationModelOverrides(
                        providerKey: widget.providerKey,
                      );
                    } catch (_) {}
                  }
                },
              ),
              if (widget.onClose != null) ...[
                const SizedBox(width: 8),
                _IconBtn(icon: lucide.Lucide.X, onTap: widget.onClose!),
              ],
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Divider(
          height: 1,
          thickness: 0.5,
          color: cs.outlineVariant.withValues(alpha: 0.12),
        ),
      ),
    ];
  }

  Widget _buildOAuthDetails(
    BuildContext context,
    ProviderConfig config,
    Map<String, List<String>> groups,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final canSync = widget.onSyncModels != null && !widget.syncingModels;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._buildHeader(context, config),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              if (widget.oauthAccount != null) widget.oauthAccount!,
              const SizedBox(height: 18),
              Row(
                children: [
                  Text(
                    l10n.providerDetailPageModelsTitle,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: AppFontWeights.emphasis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _GreyCapsule(
                    label:
                        '${config.enabledModels.length}/${config.models.length}',
                  ),
                  const Spacer(),
                  _IconTextBtn(
                    icon: widget.syncingModels
                        ? lucide.Lucide.Loader
                        : lucide.Lucide.RefreshCcwDot,
                    label: widget.syncingModels
                        ? l10n.oauthSyncing
                        : l10n.oauthSyncModels,
                    onTap: canSync ? widget.onSyncModels : null,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (config.models.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    l10n.oauthNoModels,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: .5),
                    ),
                  ),
                ),
              for (final group in groups.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ModelGroupAccordion(
                    group: group.key,
                    modelIds: group.value,
                    providerKey: config.id,
                  ),
                ),
              if (widget.oauthFooter != null) widget.oauthFooter!,
            ],
          ),
        ),
      ],
    );
  }

  Map<String, List<String>> _groupModels(List<String> models) {
    final map = <String, List<String>>{};
    for (final m in models) {
      var g = m;
      if (m.contains('/')) {
        g = m.split('/').first;
      } else if (m.contains(':')) {
        g = m.split(':').first;
      } else if (m.contains('-')) {
        g = m.split('-').first;
      }
      (map[g] ??= <String>[]).add(m);
    }
    // Keep stable order by key
    final entries = map.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    return {for (final e in entries) e.key: e.value};
  }

  List<String> _applyFilter(List<String> src, String q) {
    if (q.isEmpty) return src;
    final k = q.toLowerCase();
    return [
      for (final m in src)
        if (m.toLowerCase().contains(k)) m,
    ];
  }

  InputDecoration _inputDecoration(BuildContext context, {String? errorText}) {
    final cs = Theme.of(context).colorScheme;
    return InputDecoration(
      isDense: true,
      hintStyle: TextStyle(color: cs.onSurface.withValues(alpha: 0.32)),
      errorText: errorText,
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: cs.error, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: cs.error, width: 1.5),
      ),
      filled: true,
      fillColor: context.appColors.surfaceFill,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: cs.outlineVariant.withValues(alpha: 0.12),
          width: 0.6,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: cs.outlineVariant.withValues(alpha: 0.12),
          width: 0.6,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: cs.primary.withValues(alpha: 0.35),
          width: 0.8,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  void _syncControllerText(TextEditingController controller, String value) {
    if (controller.text == value) return;
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  Future<void> _resetProviderBalance(String providerKey) async {
    if (!mounted || providerKey != widget.providerKey) return;

    final defaults = ProviderConfig.defaultsFor(
      providerKey,
      displayName: widget.displayName,
    );
    final apiPath = defaults.balanceApiPath ?? '';
    final resultPath = defaults.balanceResultPath ?? '';
    _syncControllerText(_balanceBodyCtrl, defaults.balanceBody);
    _syncControllerText(_balanceApiPathCtrl, apiPath);
    _syncControllerText(_balanceResultPathCtrl, resultPath);
    final settings = context.read<SettingsProvider>();
    final old = settings.getProviderConfig(
      providerKey,
      defaultName: widget.displayName,
    );
    await settings.setProviderConfig(
      providerKey,
      old.copyWith(
        balanceEnabled: defaults.balanceEnabled ?? false,
        balanceApiPath: apiPath.trim(),
        balanceResultPath: resultPath.trim(),
        balanceMethod: defaults.balanceMethod,
        balanceHeaders: defaults.balanceHeaders,
        balanceBody: defaults.balanceBody,
        balanceRefreshInterval: null,
        balanceRefreshOnReply: null,
      ),
    );
  }

  Future<void> _queryProviderBalance(BuildContext context) async {
    if (_balanceLoading) return;
    final sp = context.read<SettingsProvider>();
    final l10n = AppLocalizations.of(context)!;
    final providerKey = widget.providerKey;
    setState(() {
      _balanceLoading = true;
    });
    try {
      final old = sp.getProviderConfig(
        providerKey,
        defaultName: widget.displayName,
      );
      final updated = old.copyWith(
        balanceApiPath: _balanceApiPathCtrl.text.trim(),
        balanceResultPath: _balanceResultPathCtrl.text.trim(),
        balanceBody: _balanceBodyCtrl.text,
      );
      await sp.setProviderConfig(providerKey, updated);
      if (!mounted || !context.mounted || providerKey != widget.providerKey) {
        return;
      }
      final value = await sp.balanceRefresh.forProvider(providerKey).query();
      if (!mounted || providerKey != widget.providerKey) return;
      if (context.mounted) {
        showAppSnackBar(
          context,
          message: l10n.providerDetailPageBalanceResult(value),
          type: NotificationType.success,
        );
      }
    } catch (e) {
      if (!mounted || providerKey != widget.providerKey) return;
      if (context.mounted) {
        showAppSnackBar(
          context,
          message: l10n.providerDetailPageBalanceError(e.toString()),
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _balanceLoading = false);
    }
  }

  InputDecoration _proxyInputDecoration(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InputDecoration(
      isDense: true,
      filled: true,
      fillColor: context.appColors.surfaceFill,
      hintStyle: TextStyle(
        fontSize: 14,
        color: cs.onSurface.withValues(alpha: 0.5),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: cs.outlineVariant.withValues(alpha: 0.12),
          width: 0.6,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: cs.outlineVariant.withValues(alpha: 0.12),
          width: 0.6,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: cs.primary.withValues(alpha: 0.35),
          width: 0.8,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    );
  }

  Future<void> _showProviderSettingsDialog(BuildContext context) async {
    final cs = Theme.of(context).colorScheme;
    final sp = context.read<SettingsProvider>();
    final l10n = AppLocalizations.of(context)!;
    _syncProviderSettingsControllersFromConfig(
      sp.getProviderConfig(widget.providerKey, defaultName: widget.displayName),
    );
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final GlobalKey avatarKey = GlobalKey();
        return Dialog(
          key: const ValueKey('desktop-provider-settings-dialog'),
          backgroundColor: context.overlaySurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 520,
              maxHeight: MediaQuery.of(ctx).size.height * 0.82,
            ),
            child: Consumer<SettingsProvider>(
              builder: (_, spWatch, _) {
                final providerKey = widget.providerKey;
                final cfgNow = spWatch.getProviderConfig(
                  providerKey,
                  defaultName: widget.displayName,
                );
                // IME-friendly sync: avoid overwriting while composing
                void syncCtrl(TextEditingController ctrl, String text) {
                  final v = ctrl.value;
                  if (v.composing.isValid) return;
                  if (ctrl.text != text) {
                    ctrl.value = TextEditingValue(
                      text: text,
                      selection: TextSelection.collapsed(offset: text.length),
                    );
                  }
                }

                final balanceDefaults = ProviderConfig.defaultsFor(
                  widget.providerKey,
                  displayName: widget.displayName,
                );
                syncCtrl(_balanceBodyCtrl, cfgNow.balanceBody);
                syncCtrl(
                  _balanceApiPathCtrl,
                  cfgNow.balanceApiPath ?? balanceDefaults.balanceApiPath ?? '',
                );
                syncCtrl(
                  _balanceResultPathCtrl,
                  cfgNow.balanceResultPath ??
                      balanceDefaults.balanceResultPath ??
                      '',
                );
                final kindNow =
                    cfgNow.providerType ??
                    ProviderConfig.classify(
                      cfgNow.id,
                      explicitType: cfgNow.providerType,
                    );
                final multiNow = cfgNow.multiKeyEnabled ?? false;
                final respNow = cfgNow.useResponseApi ?? false;
                final vertexNow = cfgNow.vertexAI ?? false;
                final balanceEnabledNow = cfgNow.balanceEnabled ?? false;
                final proxyEnabledNow = cfgNow.proxyEnabled ?? false;
                final proxyTypeNow = ProviderConfig.resolveProxyType(
                  cfgNow.proxyType,
                );
                final aihubmixAppCodeEnabled =
                    cfgNow.aihubmixAppCodeEnabled ?? false;
                final supportsClaudePromptCaching =
                    _supportsClaudePromptCaching(cfgNow, kindNow);
                final claudePromptCachingEnabled =
                    cfgNow.claudePromptCachingEnabled ?? false;
                final claudePromptCachingTtl =
                    ProviderConfig.resolveClaudePromptCachingTtl(
                      cfgNow.claudePromptCachingTtl,
                    );
                final groupsNow = spWatch.providerGroups;
                final groupValue =
                    spWatch.groupIdForProvider(widget.providerKey) ??
                    SettingsProvider.providerUngroupedGroupKey;
                final groupOptions = <DesktopSelectOption<String>>[
                  DesktopSelectOption(
                    value: SettingsProvider.providerUngroupedGroupKey,
                    label: l10n.providerGroupsOtherUngroupedOption,
                  ),
                  for (final g in groupsNow)
                    DesktopSelectOption(value: g.id, label: g.name),
                ];
                final proxyTypeOptions = <DesktopSelectOption<String>>[
                  DesktopSelectOption(
                    value: 'http',
                    label: l10n.networkProxyTypeHttp,
                  ),
                  DesktopSelectOption(
                    value: 'socks5',
                    label: l10n.networkProxyTypeSocks5,
                  ),
                ];
                Widget row(String label, Widget trailing) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: DesktopLabeledControl(
                    label: Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        color: cs.onSurface.withValues(alpha: 0.9),
                      ),
                    ),
                    control: trailing,
                    controlWidth: 260,
                  ),
                );
                return SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 44,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  cfgNow.name.isNotEmpty
                                      ? cfgNow.name
                                      : widget.providerKey,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: AppFontWeights.emphasis,
                                  ),
                                ),
                              ),
                              _IconBtn(
                                icon: lucide.Lucide.X,
                                onTap: () => Navigator.of(ctx).maybePop(),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Divider(
                          height: 1,
                          thickness: 0.5,
                          color: cs.outlineVariant.withValues(alpha: 0.12),
                        ),
                      ),
                      // Centered provider avatar (smaller than user dialog)
                      Padding(
                        padding: const EdgeInsets.only(top: 14, bottom: 6),
                        child: Center(
                          child: GestureDetector(
                            key: avatarKey,
                            onTapDown: (_) async {
                              final source = await showProviderAvatarSourceMenu(
                                context,
                                desktop: true,
                                anchorKey: avatarKey,
                              );
                              if (source == null || !context.mounted) return;
                              switch (source) {
                                case AvatarSource.builtin:
                                  await _pickProviderBuiltinIcon(
                                    context,
                                    widget.providerKey,
                                  );
                                case AvatarSource.lobehub:
                                  await _inputLobehubIcon(
                                    context,
                                    widget.providerKey,
                                  );
                                case AvatarSource.url:
                                  await _inputProviderAvatarUrl(
                                    context,
                                    widget.providerKey,
                                  );
                                case AvatarSource.reset:
                                  await sp.resetProviderAvatar(
                                    widget.providerKey,
                                  );
                                case AvatarSource.image:
                                  try {
                                    final files = await FilePicker.platform
                                        .pickFiles(
                                          allowMultiple: false,
                                          withData: false,
                                          type: FileType.custom,
                                          allowedExtensions: const [
                                            'png',
                                            'jpg',
                                            'jpeg',
                                            'gif',
                                            'webp',
                                            'heic',
                                            'heif',
                                          ],
                                        );
                                    final path = files?.files.firstOrNull?.path;
                                    if (path != null && path.isNotEmpty) {
                                      await sp.setProviderAvatarFilePath(
                                        widget.providerKey,
                                        path,
                                      );
                                    }
                                  } catch (_) {}
                                case AvatarSource.emoji:
                                  break;
                              }
                            },
                            child: ProviderAvatar(
                              key: ValueKey(
                                'desktop-provider-settings-avatar-${widget.providerKey}',
                              ),
                              providerKey: widget.providerKey,
                              displayName: widget.displayName,
                              size: 64,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1) Name
                            row(
                              l10n.providerDetailPageNameLabel,
                              Focus(
                                onFocusChange: (has) async {
                                  if (!has) {
                                    final v = _providerSettingsNameCtrl.text
                                        .trim();
                                    final old = spWatch.getProviderConfig(
                                      widget.providerKey,
                                      defaultName: widget.displayName,
                                    );
                                    await spWatch.setProviderConfig(
                                      widget.providerKey,
                                      old.copyWith(
                                        name: v.isEmpty
                                            ? widget.displayName
                                            : v,
                                      ),
                                    );
                                  }
                                },
                                child: TextField(
                                  controller: _providerSettingsNameCtrl,
                                  style: TextStyle(fontSize: 14),
                                  decoration: _inputDecoration(ctx),
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) async {
                                    final v = _providerSettingsNameCtrl.text
                                        .trim();
                                    final old = spWatch.getProviderConfig(
                                      widget.providerKey,
                                      defaultName: widget.displayName,
                                    );
                                    await spWatch.setProviderConfig(
                                      widget.providerKey,
                                      old.copyWith(
                                        name: v.isEmpty
                                            ? widget.displayName
                                            : v,
                                      ),
                                    );
                                  },
                                  onEditingComplete: () async {
                                    final v = _providerSettingsNameCtrl.text
                                        .trim();
                                    final old = spWatch.getProviderConfig(
                                      widget.providerKey,
                                      defaultName: widget.displayName,
                                    );
                                    await spWatch.setProviderConfig(
                                      widget.providerKey,
                                      old.copyWith(
                                        name: v.isEmpty
                                            ? widget.displayName
                                            : v,
                                      ),
                                    );
                                  },
                                  // onChanged intentionally omitted:
                                  // Saving on every keystroke triggers
                                  // Consumer rebuild which recreates the
                                  // widget tree and steals focus on desktop.
                                  // Saving is handled by onSubmitted,
                                  // onEditingComplete and Focus.onFocusChange.
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            // 1.5) Group
                            row(
                              l10n.providerGroupsGroupLabel,
                              Row(
                                children: [
                                  Expanded(
                                    child: DesktopSelectDropdown<String>(
                                      value: groupValue,
                                      options: groupOptions,
                                      maxLabelWidth: 150,
                                      triggerFillColor:
                                          ctx.appColors.surfaceFill,
                                      onSelected: (v) async {
                                        if (v ==
                                            SettingsProvider
                                                .providerUngroupedGroupKey) {
                                          await spWatch.setProviderGroup(
                                            widget.providerKey,
                                            null,
                                          );
                                        } else {
                                          await spWatch.setProviderGroup(
                                            widget.providerKey,
                                            v,
                                          );
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _IconBtn(
                                    icon: lucide.Lucide.Plus,
                                    onTap: () => unawaited(() async {
                                      final controller =
                                          TextEditingController();
                                      final ok = await showDialog<bool>(
                                        context: ctx,
                                        barrierColor: cs.scrim.withValues(
                                          alpha: 0.12,
                                        ),
                                        builder: (dctx) => AlertDialog(
                                          title: Text(
                                            l10n.providerGroupsCreateDialogTitle,
                                          ),
                                          content: TextField(
                                            controller: controller,
                                            autofocus: true,
                                            decoration: InputDecoration(
                                              hintText:
                                                  l10n.providerGroupsNameHint,
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.of(dctx).pop(false),
                                              child: Text(
                                                l10n.providerGroupsCreateDialogCancel,
                                              ),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.of(dctx).pop(true),
                                              child: Text(
                                                l10n.providerGroupsCreateDialogOk,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (ok != true) return;
                                      final name = controller.text.trim();
                                      if (name.isEmpty) return;
                                      final id = await spWatch.createGroup(
                                        name,
                                      );
                                      if (id.isEmpty) return;
                                      await spWatch.setProviderGroup(
                                        widget.providerKey,
                                        id,
                                      );
                                    }()),
                                  ),
                                  const SizedBox(width: 4),
                                  _IconBtn(
                                    icon: lucide.Lucide.Settings,
                                    onTap: () => unawaited(
                                      showDialog<void>(
                                        context: ctx,
                                        barrierDismissible: true,
                                        barrierColor: cs.scrim.withValues(
                                          alpha: 0.12,
                                        ),
                                        builder: (_) =>
                                            const _DesktopProviderGroupsDialog(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (cfgNow.isOAuth)
                              OAuthConnectionInfo(config: cfgNow, desktop: true)
                            else ...[
                              // 2) Provider type
                              if (!cfgNow.isFal)
                                row(
                                  l10n.providerDetailPageProviderTypeTitle,
                                  _ProviderTypeDropdown(
                                    value: kindNow,
                                    onChanged: (k) async {
                                      final old = spWatch.getProviderConfig(
                                        widget.providerKey,
                                        defaultName: widget.displayName,
                                      );
                                      await spWatch.setProviderConfig(
                                        widget.providerKey,
                                        old.copyWith(providerType: k),
                                      );
                                    },
                                  ),
                                ),
                              const SizedBox(height: 4),
                              // 3) Multi-Key
                              row(
                                l10n.providerDetailPageMultiKeyModeTitle,
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: IosSwitch(
                                    value: multiNow,
                                    onChanged: (v) async {
                                      final old = spWatch.getProviderConfig(
                                        widget.providerKey,
                                        defaultName: widget.displayName,
                                      );
                                      await spWatch.setProviderConfig(
                                        widget.providerKey,
                                        old.copyWith(multiKeyEnabled: v),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              // 4) Response (OpenAI) or Vertex (Google). Hide for Claude, with animation.
                              if (!cfgNow.isFal)
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 180),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  child: () {
                                    if (kindNow == ProviderKind.openai) {
                                      return KeyedSubtree(
                                        key: const ValueKey('openai-resp'),
                                        child: row(
                                          l10n.providerDetailPageResponseApiTitle,
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: IosSwitch(
                                              value: respNow,
                                              onChanged: (v) async {
                                                final old = spWatch
                                                    .getProviderConfig(
                                                      widget.providerKey,
                                                      defaultName:
                                                          widget.displayName,
                                                    );
                                                await spWatch.setProviderConfig(
                                                  widget.providerKey,
                                                  old.copyWith(
                                                    useResponseApi: v,
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                    if (kindNow == ProviderKind.google) {
                                      return KeyedSubtree(
                                        key: const ValueKey('google-vertex'),
                                        child: row(
                                          l10n.providerDetailPageVertexAiTitle,
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: IosSwitch(
                                              value: vertexNow,
                                              onChanged: (v) async {
                                                final old = spWatch
                                                    .getProviderConfig(
                                                      widget.providerKey,
                                                      defaultName:
                                                          widget.displayName,
                                                    );
                                                await spWatch.setProviderConfig(
                                                  widget.providerKey,
                                                  old.copyWith(vertexAI: v),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                    return const SizedBox.shrink(
                                      key: ValueKey('none'),
                                    );
                                  }(),
                                ),
                              const SizedBox(height: 4),
                              if (!cfgNow.isFal &&
                                  kindNow == ProviderKind.openai) ...[
                                row(
                                  l10n.providerDetailPagePromptCacheKeyTitle,
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Tooltip(
                                        message: l10n
                                            .providerDetailPagePromptCacheKeyHelp,
                                        child: Icon(
                                          LucideIcons.circleHelp,
                                          size: 16,
                                          color: cs.onSurface.withValues(
                                            alpha: 0.6,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IosSwitch(
                                        value: cfgNow.promptCacheKeyEnabled,
                                        semanticLabel: l10n
                                            .providerDetailPagePromptCacheKeyTitle,
                                        onChanged: (value) async {
                                          final current = spWatch
                                              .getProviderConfig(
                                                widget.providerKey,
                                                defaultName: widget.displayName,
                                              );
                                          await spWatch.setProviderConfig(
                                            widget.providerKey,
                                            current.copyWith(
                                              promptCacheKeyEnabled: value,
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 4),
                              ],
                              row(
                                l10n.providerDetailPageBalanceInfo,
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: IosSwitch(
                                    key: const ValueKey(
                                      'provider-balance-enabled',
                                    ),
                                    value: balanceEnabledNow,
                                    onChanged: (v) async {
                                      final old = spWatch.getProviderConfig(
                                        widget.providerKey,
                                        defaultName: widget.displayName,
                                      );
                                      await spWatch.setProviderConfig(
                                        widget.providerKey,
                                        old.copyWith(balanceEnabled: v),
                                      );
                                      if (mounted) setState(() {});
                                    },
                                  ),
                                ),
                              ),
                              ProviderBalanceRefreshSettings(
                                providerKey: widget.providerKey,
                                providerDisplayName: widget.displayName,
                                desktopRow: row,
                              ),
                              AnimatedCrossFade(
                                firstChild: const SizedBox.shrink(),
                                secondChild: Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (!cfgNow.isFal)
                                        row(
                                          l10n.providerDetailPageBalanceApiPathLabel,
                                          TextField(
                                            key: const ValueKey(
                                              'provider-balance-api-path',
                                            ),
                                            controller: _balanceApiPathCtrl,
                                            style: TextStyle(fontSize: 13),
                                            decoration: _proxyInputDecoration(
                                              ctx,
                                            ),
                                            onChanged: (_) async {
                                              if (_balanceApiPathCtrl
                                                  .value
                                                  .composing
                                                  .isValid) {
                                                return;
                                              }
                                              final old = spWatch
                                                  .getProviderConfig(
                                                    widget.providerKey,
                                                    defaultName:
                                                        widget.displayName,
                                                  );
                                              await spWatch.setProviderConfig(
                                                widget.providerKey,
                                                old.copyWith(
                                                  balanceApiPath:
                                                      _balanceApiPathCtrl.text
                                                          .trim(),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      const SizedBox(height: 12),
                                      ProviderBalanceRequestEditor(
                                        fal: cfgNow.isFal,
                                        method: cfgNow.balanceMethod,
                                        headers: cfgNow.balanceHeaders,
                                        bodyController: _balanceBodyCtrl,
                                        onMethodChanged: (value) async {
                                          final old = spWatch.getProviderConfig(
                                            widget.providerKey,
                                          );
                                          await spWatch.setProviderConfig(
                                            widget.providerKey,
                                            old.copyWith(balanceMethod: value),
                                          );
                                        },
                                        onHeadersChanged: (headers) async {
                                          final old = spWatch.getProviderConfig(
                                            widget.providerKey,
                                          );
                                          await spWatch.setProviderConfig(
                                            widget.providerKey,
                                            old.copyWith(
                                              balanceHeaders: headers,
                                            ),
                                          );
                                        },
                                        onBodyChanged: (_) async {
                                          final old = spWatch.getProviderConfig(
                                            widget.providerKey,
                                          );
                                          await spWatch.setProviderConfig(
                                            widget.providerKey,
                                            old.copyWith(
                                              balanceBody:
                                                  _balanceBodyCtrl.text,
                                            ),
                                          );
                                        },
                                      ),
                                      const SizedBox(height: 4),
                                      if (!cfgNow.isFal)
                                        row(
                                          l10n.providerDetailPageBalanceResultPathLabel,
                                          TextField(
                                            key: const ValueKey(
                                              'provider-balance-result-path',
                                            ),
                                            controller: _balanceResultPathCtrl,
                                            style: TextStyle(fontSize: 13),
                                            decoration:
                                                _proxyInputDecoration(
                                                  ctx,
                                                ).copyWith(
                                                  helperText: l10n
                                                      .providerDetailPageBalanceResultPathHint(
                                                        'data.quota / 500000',
                                                      ),
                                                  helperMaxLines: 3,
                                                ),
                                            onChanged: (_) async {
                                              if (_balanceResultPathCtrl
                                                  .value
                                                  .composing
                                                  .isValid) {
                                                return;
                                              }
                                              final old = spWatch
                                                  .getProviderConfig(
                                                    widget.providerKey,
                                                    defaultName:
                                                        widget.displayName,
                                                  );
                                              await spWatch.setProviderConfig(
                                                widget.providerKey,
                                                old.copyWith(
                                                  balanceResultPath:
                                                      _balanceResultPathCtrl
                                                          .text
                                                          .trim(),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      const SizedBox(height: 4),
                                      row(
                                        l10n.providerDetailPageBalanceTitle,
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            Flexible(
                                              child: Align(
                                                alignment:
                                                    Alignment.centerRight,
                                                child: ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                        minWidth: 72,
                                                        maxWidth: 120,
                                                      ),
                                                  child: ProviderBalanceBadge(
                                                    providerKey:
                                                        widget.providerKey,
                                                    displayName:
                                                        widget.displayName,
                                                    color: cs.primary,
                                                    showManualResultWhenDisabled:
                                                        true,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Tooltip(
                                              message: _balanceLoading
                                                  ? l10n.providerDetailPageBalanceQuerying
                                                  : l10n.providerDetailPageBalanceQueryButton,
                                              child: _IconBtn(
                                                icon: _balanceLoading
                                                    ? lucide.Lucide.Loader
                                                    : lucide.Lucide.RefreshCw,
                                                color: cs.primary,
                                                onTap: () =>
                                                    _queryProviderBalance(
                                                      context,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      ProviderBalanceResetButton(
                                        onConfirmed: () =>
                                            _resetProviderBalance(providerKey),
                                      ),
                                    ],
                                  ),
                                ),
                                crossFadeState: balanceEnabledNow
                                    ? CrossFadeState.showSecond
                                    : CrossFadeState.showFirst,
                                duration: const Duration(milliseconds: 180),
                                sizeCurve: Curves.easeOutCubic,
                              ),
                              const SizedBox(height: 4),
                              if (_isAihubmix(cfgNow))
                                row(
                                  l10n.providerDetailPageAihubmixAppCodeLabel,
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Tooltip(
                                        message: l10n
                                            .providerDetailPageAihubmixAppCodeHelp,
                                        child: Icon(
                                          Icons.help_outline,
                                          size: 16,
                                          color: cs.onSurface.withValues(
                                            alpha: 0.6,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IosSwitch(
                                        value: aihubmixAppCodeEnabled,
                                        onChanged: (v) async {
                                          final old = spWatch.getProviderConfig(
                                            widget.providerKey,
                                            defaultName: widget.displayName,
                                          );
                                          await spWatch.setProviderConfig(
                                            widget.providerKey,
                                            old.copyWith(
                                              aihubmixAppCodeEnabled: v,
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              if (supportsClaudePromptCaching) ...[
                                const SizedBox(height: 4),
                                row(
                                  l10n.providerDetailPageClaudePromptCachingTitle,
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Tooltip(
                                        message: l10n
                                            .providerDetailPageClaudePromptCachingHelp,
                                        child: Icon(
                                          Icons.help_outline,
                                          size: 16,
                                          color: cs.onSurface.withValues(
                                            alpha: 0.6,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IosSwitch(
                                        value: claudePromptCachingEnabled,
                                        semanticLabel: l10n
                                            .providerDetailPageClaudePromptCachingTitle,
                                        onChanged: (v) async {
                                          final old = spWatch.getProviderConfig(
                                            widget.providerKey,
                                            defaultName: widget.displayName,
                                          );
                                          await spWatch.setProviderConfig(
                                            widget.providerKey,
                                            old.copyWith(
                                              claudePromptCachingEnabled: v,
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                                AnimatedCrossFade(
                                  firstChild: const SizedBox.shrink(),
                                  secondChild: Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: row(
                                      l10n.providerDetailPageClaudePromptCachingTtlTitle,
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          Tooltip(
                                            message: l10n
                                                .providerDetailPageClaudePromptCachingTtlHelp,
                                            child: Icon(
                                              Icons.help_outline,
                                              size: 16,
                                              color: cs.onSurface.withValues(
                                                alpha: 0.6,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          DesktopSelectDropdown<String>(
                                            value: claudePromptCachingTtl,
                                            minWidth: 136,
                                            options: [
                                              DesktopSelectOption(
                                                value: ProviderConfig
                                                    .claudePromptCachingTtl5m,
                                                label: l10n
                                                    .providerDetailPageClaudePromptCachingTtl5m,
                                              ),
                                              DesktopSelectOption(
                                                value: ProviderConfig
                                                    .claudePromptCachingTtl1h,
                                                label: l10n
                                                    .providerDetailPageClaudePromptCachingTtl1h,
                                              ),
                                            ],
                                            triggerFillColor:
                                                ctx.appColors.surfaceFill,
                                            onSelected: (value) async {
                                              final old = spWatch
                                                  .getProviderConfig(
                                                    widget.providerKey,
                                                    defaultName:
                                                        widget.displayName,
                                                  );
                                              await spWatch.setProviderConfig(
                                                widget.providerKey,
                                                old.copyWith(
                                                  claudePromptCachingTtl: value,
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  crossFadeState: claudePromptCachingEnabled
                                      ? CrossFadeState.showSecond
                                      : CrossFadeState.showFirst,
                                  duration: const Duration(milliseconds: 180),
                                  sizeCurve: Curves.easeOutCubic,
                                ),
                              ],
                            ],
                            const SizedBox(height: 4),
                            ProviderCompressionWindowRow(
                              providerId: widget.providerKey,
                            ),
                            ProviderRequestBudgetRow(
                              providerId: widget.providerKey,
                            ),
                            const SizedBox(height: 16),
                            // 5) Network proxy inline
                            row(
                              l10n.providerDetailPageNetworkTab,
                              Align(
                                alignment: Alignment.centerRight,
                                child: IosSwitch(
                                  value: proxyEnabledNow,
                                  onChanged: (v) async {
                                    final old = spWatch.getProviderConfig(
                                      widget.providerKey,
                                      defaultName: widget.displayName,
                                    );
                                    await spWatch.setProviderConfig(
                                      widget.providerKey,
                                      old.copyWith(proxyEnabled: v),
                                    );
                                  },
                                ),
                              ),
                            ),
                            AnimatedCrossFade(
                              firstChild: const SizedBox.shrink(),
                              secondChild: Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    row(
                                      l10n.networkProxyType,
                                      DesktopSelectDropdown<String>(
                                        value: proxyTypeNow,
                                        options: proxyTypeOptions,
                                        triggerFillColor:
                                            ctx.appColors.surfaceFill,
                                        onSelected: (value) async {
                                          final old = spWatch.getProviderConfig(
                                            widget.providerKey,
                                            defaultName: widget.displayName,
                                          );
                                          await spWatch.setProviderConfig(
                                            widget.providerKey,
                                            old.copyWith(proxyType: value),
                                          );
                                        },
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    row(
                                      l10n.providerDetailPageHostLabel,
                                      Focus(
                                        onFocusChange: (has) async {
                                          if (!has) {
                                            final v = _proxyHostCtrl.text
                                                .trim();
                                            final old = spWatch
                                                .getProviderConfig(
                                                  widget.providerKey,
                                                  defaultName:
                                                      widget.displayName,
                                                );
                                            await spWatch.setProviderConfig(
                                              widget.providerKey,
                                              old.copyWith(proxyHost: v),
                                            );
                                          }
                                        },
                                        child: TextField(
                                          controller: _proxyHostCtrl,
                                          style: TextStyle(fontSize: 13),
                                          decoration: _proxyInputDecoration(
                                            ctx,
                                          ).copyWith(hintText: '127.0.0.1'),
                                          onChanged: (_) async {
                                            if (_proxyHostCtrl
                                                .value
                                                .composing
                                                .isValid) {
                                              return;
                                            }
                                            final old = spWatch
                                                .getProviderConfig(
                                                  widget.providerKey,
                                                  defaultName:
                                                      widget.displayName,
                                                );
                                            await spWatch.setProviderConfig(
                                              widget.providerKey,
                                              old.copyWith(
                                                proxyHost: _proxyHostCtrl.text
                                                    .trim(),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    row(
                                      l10n.providerDetailPagePortLabel,
                                      Focus(
                                        onFocusChange: (has) async {
                                          if (!has) {
                                            final v = _proxyPortCtrl.text
                                                .trim();
                                            final old = spWatch
                                                .getProviderConfig(
                                                  widget.providerKey,
                                                  defaultName:
                                                      widget.displayName,
                                                );
                                            await spWatch.setProviderConfig(
                                              widget.providerKey,
                                              old.copyWith(proxyPort: v),
                                            );
                                          }
                                        },
                                        child: TextField(
                                          key: const ValueKey(
                                            'desktop-provider-proxy-port-field',
                                          ),
                                          controller: _proxyPortCtrl,
                                          style: TextStyle(fontSize: 13),
                                          decoration: _proxyInputDecoration(
                                            ctx,
                                          ).copyWith(hintText: '8080'),
                                          keyboardType: TextInputType.number,
                                          onChanged: (_) async {
                                            if (_proxyPortCtrl
                                                .value
                                                .composing
                                                .isValid) {
                                              return;
                                            }
                                            final old = spWatch
                                                .getProviderConfig(
                                                  widget.providerKey,
                                                  defaultName:
                                                      widget.displayName,
                                                );
                                            await spWatch.setProviderConfig(
                                              widget.providerKey,
                                              old.copyWith(
                                                proxyPort: _proxyPortCtrl.text
                                                    .trim(),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    row(
                                      l10n.providerDetailPageUsernameOptionalLabel,
                                      Focus(
                                        onFocusChange: (has) async {
                                          if (!has) {
                                            final v = _proxyUserCtrl.text
                                                .trim();
                                            final old = spWatch
                                                .getProviderConfig(
                                                  widget.providerKey,
                                                  defaultName:
                                                      widget.displayName,
                                                );
                                            await spWatch.setProviderConfig(
                                              widget.providerKey,
                                              old.copyWith(proxyUsername: v),
                                            );
                                          }
                                        },
                                        child: TextField(
                                          controller: _proxyUserCtrl,
                                          style: TextStyle(fontSize: 13),
                                          decoration: _proxyInputDecoration(
                                            ctx,
                                          ),
                                          onChanged: (_) async {
                                            if (_proxyUserCtrl
                                                .value
                                                .composing
                                                .isValid) {
                                              return;
                                            }
                                            final old = spWatch
                                                .getProviderConfig(
                                                  widget.providerKey,
                                                  defaultName:
                                                      widget.displayName,
                                                );
                                            await spWatch.setProviderConfig(
                                              widget.providerKey,
                                              old.copyWith(
                                                proxyUsername: _proxyUserCtrl
                                                    .text
                                                    .trim(),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    row(
                                      l10n.providerDetailPagePasswordOptionalLabel,
                                      Focus(
                                        onFocusChange: (has) async {
                                          if (!has) {
                                            final v = _proxyPassCtrl.text
                                                .trim();
                                            final old = spWatch
                                                .getProviderConfig(
                                                  widget.providerKey,
                                                  defaultName:
                                                      widget.displayName,
                                                );
                                            await spWatch.setProviderConfig(
                                              widget.providerKey,
                                              old.copyWith(proxyPassword: v),
                                            );
                                          }
                                        },
                                        child: TextField(
                                          controller: _proxyPassCtrl,
                                          style: TextStyle(fontSize: 13),
                                          obscureText: true,
                                          decoration: _proxyInputDecoration(
                                            ctx,
                                          ),
                                          onChanged: (_) async {
                                            if (_proxyPassCtrl
                                                .value
                                                .composing
                                                .isValid) {
                                              return;
                                            }
                                            final old = spWatch
                                                .getProviderConfig(
                                                  widget.providerKey,
                                                  defaultName:
                                                      widget.displayName,
                                                );
                                            await spWatch.setProviderConfig(
                                              widget.providerKey,
                                              old.copyWith(
                                                proxyPassword: _proxyPassCtrl
                                                    .text
                                                    .trim(),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              crossFadeState: proxyEnabledNow
                                  ? CrossFadeState.showSecond
                                  : CrossFadeState.showFirst,
                              duration: const Duration(milliseconds: 180),
                              sizeCurve: Curves.easeOutCubic,
                            ),
                            const SizedBox(height: 16),
                            ProviderCustomRequestEditor(
                              key: ValueKey(
                                'desktop-provider-custom-request-${widget.providerKey}',
                              ),
                              headers: cfgNow.customHeaders,
                              body: cfgNow.customBody,
                              onHeadersChanged: (rows) async {
                                final old = spWatch.getProviderConfig(
                                  widget.providerKey,
                                  defaultName: widget.displayName,
                                );
                                await spWatch.setProviderConfig(
                                  widget.providerKey,
                                  old.copyWith(customHeaders: rows),
                                );
                              },
                              onBodyChanged: (rows) async {
                                final old = spWatch.getProviderConfig(
                                  widget.providerKey,
                                  defaultName: widget.displayName,
                                );
                                await spWatch.setProviderConfig(
                                  widget.providerKey,
                                  old.copyWith(customBody: rows),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _inputProviderAvatarUrl(
    BuildContext context,
    String providerKey,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.read<SettingsProvider>();
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        bool valid(String s) =>
            s.trim().startsWith('http://') || s.trim().startsWith('https://');
        String value = '';
        return StatefulBuilder(
          builder: (ctx2, setLocal) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              backgroundColor: context.overlaySurface,
              title: Text(l10n.sideDrawerImageUrlDialogTitle),
              content: TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l10n.sideDrawerImageUrlDialogHint,
                  filled: true,
                  fillColor: ctx2.appColors.surfaceFill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.transparent),
                  ),
                  enabledBorder: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    borderSide: BorderSide(color: Colors.transparent),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: cs.primary.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                onChanged: (v) => setLocal(() => value = v),
                onSubmitted: (_) {
                  if (valid(value)) Navigator.of(ctx2).pop(true);
                },
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: Text(l10n.sideDrawerCancel),
                ),
                TextButton(
                  onPressed: valid(value)
                      ? () => Navigator.of(ctx).pop(true)
                      : null,
                  child: Text(
                    l10n.sideDrawerSave,
                    style: TextStyle(
                      color: valid(value)
                          ? cs.primary
                          : cs.onSurface.withValues(alpha: 0.38),
                      fontWeight: AppFontWeights.semibold,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok == true) {
      final url = controller.text.trim();
      if (url.isNotEmpty) {
        await settings.setProviderAvatarUrl(providerKey, url);
      }
    }
  }

  Future<void> _inputLobehubIcon(
    BuildContext context,
    String providerKey,
  ) async {
    final settings = context.read<SettingsProvider>();
    final avatar = await showAvatarInputDialog(
      context,
      type: AvatarType.lobehub,
      desktop: true,
      initial: settings.getProviderConfig(providerKey).avatar,
      keyPrefix: 'desktop-provider-lobehub-icon',
    );
    if (avatar != null) {
      await settings.setProviderAvatarLobehub(
        providerKey,
        avatar.value,
        monochrome: avatar.monochrome,
      );
    }
  }

  Future<void> _pickProviderBuiltinIcon(
    BuildContext context,
    String providerKey,
  ) async {
    final settings = context.read<SettingsProvider>();
    final cfg = settings.getProviderConfig(providerKey);
    final asset = await showProviderIconPicker(
      context,
      desktop: true,
      selectedAsset: cfg.avatarType == 'icon' ? cfg.avatarValue : null,
    );
    if (asset != null) await settings.setProviderAvatarIcon(providerKey, asset);
  }

  bool _isAihubmix(ProviderConfig cfg) {
    final base = cfg.baseUrl.toLowerCase();
    final key = cfg.id.toLowerCase();
    return key.contains('aihubmix') || base.contains('aihubmix.com');
  }

  bool _isOpenRouter(ProviderConfig cfg) {
    final base = cfg.baseUrl.toLowerCase();
    final key = cfg.id.toLowerCase();
    return key.contains('openrouter') || base.contains('openrouter');
  }

  bool _supportsClaudePromptCaching(ProviderConfig cfg, ProviderKind kind) {
    return kind == ProviderKind.claude ||
        (kind == ProviderKind.openai && _isOpenRouter(cfg));
  }

  Future<void> _showMultiKeyDialog(BuildContext context) async {
    final cs = Theme.of(context).colorScheme;
    final sp = context.read<SettingsProvider>();
    final l10n = AppLocalizations.of(context)!;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final listCtrl = ScrollController();
        Future<void> saveStrategy(LoadBalanceStrategy s) async {
          final old = sp.getProviderConfig(
            widget.providerKey,
            defaultName: widget.displayName,
          );
          final km = (old.keyManagement ?? const KeyManagementConfig())
              .copyWith(strategy: s);
          await sp.setProviderConfig(
            widget.providerKey,
            old.copyWith(keyManagement: km),
          );
        }

        // addKeys defined below after detection helpers
        // Persisted state across inner StatefulBuilder rebuilds
        String? detectModelId;
        bool detecting = false;
        String? testingKeyId;
        StateSetter? setDRef;

        Future<void> pickDetectModel(BuildContext dctx) async {
          final sel = await showModelSelector(
            dctx,
            limitProviderKey: widget.providerKey,
            initialProviderKey: detectModelId == null
                ? null
                : widget.providerKey,
            initialModelId: detectModelId,
          );
          if (sel != null) {
            detectModelId = sel.modelId;
            setDRef?.call(() {});
          }
        }

        Future<void> testSingleKey(
          ProviderConfig baseCfg,
          String modelId,
          ApiKeyConfig key,
        ) async {
          // Force using the specific key by disabling multi-key selection
          final cfg2 = baseCfg.copyWith(
            apiKey: key.key,
            multiKeyEnabled: false,
            apiKeys: const [],
          );
          await ProviderManager.testConnection(cfg2, modelId);
        }

        Future<void> testKeysAndSave(
          BuildContext dctx,
          List<ApiKeyConfig> fullList,
          List<ApiKeyConfig> toTest,
          String modelId,
        ) async {
          final settings = dctx.read<SettingsProvider>();
          final base = settings.getProviderConfig(
            widget.providerKey,
            defaultName: widget.displayName,
          );
          final out = List<ApiKeyConfig>.from(fullList);
          for (int i = 0; i < toTest.length; i++) {
            final k = toTest[i];
            bool ok = true;
            try {
              await testSingleKey(base, modelId, k);
            } catch (_) {
              ok = false;
            }
            final idx = out.indexWhere((e) => e.id == k.id);
            if (idx >= 0) {
              out[idx] = k.copyWith(
                status: ok ? ApiKeyStatus.active : ApiKeyStatus.error,
                usage: k.usage.copyWith(
                  totalRequests: k.usage.totalRequests + 1,
                  successfulRequests: k.usage.successfulRequests + (ok ? 1 : 0),
                  failedRequests: k.usage.failedRequests + (ok ? 0 : 1),
                  consecutiveFailures: ok
                      ? 0
                      : (k.usage.consecutiveFailures + 1),
                  lastUsed: DateTime.now().millisecondsSinceEpoch,
                ),
                lastError: ok ? null : 'Test failed',
                updatedAt: DateTime.now().millisecondsSinceEpoch,
              );
            }
            await Future.delayed(const Duration(milliseconds: 120));
          }
          await settings.setProviderConfig(
            widget.providerKey,
            base.copyWith(apiKeys: out),
          );
        }

        Future<void> detectAll(BuildContext dctx) async {
          if (detecting) return;
          final settings = dctx.read<SettingsProvider>();
          final cfgX = settings.getProviderConfig(
            widget.providerKey,
            defaultName: widget.displayName,
          );
          final models = cfgX.models;
          if (detectModelId == null) {
            if (models.isEmpty) {
              showAppSnackBar(
                dctx,
                message: AppLocalizations.of(dctx)!.multiKeyPagePleaseAddModel,
                type: NotificationType.warning,
              );
              return;
            }
            detectModelId = models.first;
          }
          detecting = true;
          setDRef?.call(() {});
          try {
            final list = List<ApiKeyConfig>.from(
              cfgX.apiKeys ?? const <ApiKeyConfig>[],
            );
            await testKeysAndSave(dctx, list, list, detectModelId!);
          } finally {
            detecting = false;
            setDRef?.call(() {});
          }
        }

        Future<void> detectOnly(BuildContext dctx, List<String> keys) async {
          final settings = dctx.read<SettingsProvider>();
          final cfgX = settings.getProviderConfig(
            widget.providerKey,
            defaultName: widget.displayName,
          );
          final models = cfgX.models;
          if (detectModelId == null) {
            if (models.isEmpty) {
              showAppSnackBar(
                dctx,
                message: AppLocalizations.of(dctx)!.multiKeyPagePleaseAddModel,
                type: NotificationType.warning,
              );
              return;
            }
            detectModelId = models.first;
          }
          final list = List<ApiKeyConfig>.from(
            cfgX.apiKeys ?? const <ApiKeyConfig>[],
          );
          final toTest = list.where((e) => keys.contains(e.key)).toList();
          await testKeysAndSave(dctx, list, toTest, detectModelId!);
        }

        Future<void> detectOne(BuildContext dctx, ApiKeyConfig key) async {
          if (detecting || testingKeyId != null) return;
          final settings = dctx.read<SettingsProvider>();
          final cfgX = settings.getProviderConfig(
            widget.providerKey,
            defaultName: widget.displayName,
          );
          final models = cfgX.models;
          if (detectModelId == null) {
            if (models.isEmpty) {
              showAppSnackBar(
                dctx,
                message: AppLocalizations.of(dctx)!.multiKeyPagePleaseAddModel,
                type: NotificationType.warning,
              );
              return;
            }
            detectModelId = models.first;
          }
          testingKeyId = key.id;
          setDRef?.call(() {});
          try {
            final list = List<ApiKeyConfig>.from(
              cfgX.apiKeys ?? const <ApiKeyConfig>[],
            );
            final toTest = list.where((e) => e.id == key.id).toList();
            await testKeysAndSave(dctx, list, toTest, detectModelId!);
          } finally {
            testingKeyId = null;
            setDRef?.call(() {});
          }
        }

        Future<void> deleteAllErrorKeys(BuildContext dctx) async {
          final settings = dctx.read<SettingsProvider>();
          final cfgX = settings.getProviderConfig(
            widget.providerKey,
            defaultName: widget.displayName,
          );
          final keys = List<ApiKeyConfig>.from(
            cfgX.apiKeys ?? const <ApiKeyConfig>[],
          );
          final errorKeys = keys
              .where((e) => e.status == ApiKeyStatus.error)
              .toList();
          if (errorKeys.isEmpty) return;
          final l10nX = AppLocalizations.of(dctx)!;
          final csX = Theme.of(dctx).colorScheme;
          final ok = await showDialog<bool>(
            context: dctx,
            builder: (ctx2) => AlertDialog(
              title: Text(l10nX.multiKeyPageDeleteErrorsConfirmTitle),
              content: Text(l10nX.multiKeyPageDeleteErrorsConfirmContent),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx2).pop(false),
                  child: Text(l10nX.multiKeyPageCancel),
                ),
                TextButton(
                  onPressed: () => Navigator.of(ctx2).pop(true),
                  style: TextButton.styleFrom(foregroundColor: csX.error),
                  child: Text(l10nX.multiKeyPageDelete),
                ),
              ],
            ),
          );
          if (ok != true) return;
          final remain = keys
              .where((e) => e.status != ApiKeyStatus.error)
              .toList();
          await settings.setProviderConfig(
            widget.providerKey,
            cfgX.copyWith(apiKeys: remain),
          );
          if (!dctx.mounted) return;
          showAppSnackBar(
            dctx,
            message: l10nX.multiKeyPageDeletedErrorsSnackbar(errorKeys.length),
            type: NotificationType.success,
          );
          setDRef?.call(() {});
        }

        Future<ApiKeyConfig?> showEditKeyDialog(
          BuildContext dctx,
          ApiKeyConfig k,
        ) async {
          final cs2 = Theme.of(dctx).colorScheme;
          final l10n2 = AppLocalizations.of(dctx)!;
          final aliasCtrl = TextEditingController(text: k.name ?? '');
          final keyCtrl = TextEditingController(text: k.key);
          final priCtrl = TextEditingController(text: k.priority.toString());
          final res = await showDialog<ApiKeyConfig?>(
            context: dctx,
            barrierDismissible: true,
            builder: (c2) => Dialog(
              backgroundColor: cs2.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 24,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: StatefulBuilder(
                  builder: (cc, setCC) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 44,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n2.multiKeyPageEdit,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: AppFontWeights.emphasis,
                                    ),
                                  ),
                                ),
                                _IconBtn(
                                  icon: lucide.Lucide.X,
                                  onTap: () => Navigator.of(c2).maybePop(),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Divider(
                          height: 1,
                          thickness: 0.5,
                          color: cs2.outlineVariant.withValues(alpha: 0.12),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _sectionLabel(cc, l10n2.multiKeyPageAlias),
                              const SizedBox(height: 6),
                              TextField(
                                controller: aliasCtrl,
                                style: TextStyle(fontSize: 13),
                                decoration: _inputDecoration(cc),
                              ),
                              const SizedBox(height: 12),
                              _sectionLabel(cc, l10n2.multiKeyPageKey),
                              const SizedBox(height: 6),
                              TextField(
                                controller: keyCtrl,
                                style: TextStyle(fontSize: 13),
                                decoration: _inputDecoration(cc),
                              ),
                              const SizedBox(height: 12),
                              _sectionLabel(cc, l10n2.multiKeyPagePriority),
                              const SizedBox(height: 6),
                              TextField(
                                controller: priCtrl,
                                style: TextStyle(fontSize: 13),
                                decoration: _inputDecoration(
                                  cc,
                                ).copyWith(hintText: '1-10'),
                              ),
                              const SizedBox(height: 14),
                              Align(
                                alignment: Alignment.centerRight,
                                child: _DeskIosButton(
                                  label: l10n2.multiKeyPageEdit,
                                  filled: true,
                                  onTap: () {
                                    final p =
                                        int.tryParse(priCtrl.text.trim()) ??
                                        k.priority;
                                    final clamped = p.clamp(1, 10);
                                    Navigator.of(c2).pop(
                                      k.copyWith(
                                        name: aliasCtrl.text.trim().isEmpty
                                            ? null
                                            : aliasCtrl.text.trim(),
                                        key: keyCtrl.text.trim(),
                                        priority: clamped,
                                        updatedAt: DateTime.now()
                                            .millisecondsSinceEpoch,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
          return res;
        }

        // Define addKeys now that helpers are in scope
        Future<void> addKeys(BuildContext c) async {
          final text = await _inputDialog(
            c,
            title: l10n.multiKeyPageAdd,
            hint: l10n.multiKeyPageAddHint,
          );
          if (text == null || text.trim().isEmpty) return;
          final parts = text
              .split(RegExp(r'[\s,]+'))
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
          if (parts.isEmpty) return;
          final existing =
              sp
                  .getProviderConfig(
                    widget.providerKey,
                    defaultName: widget.displayName,
                  )
                  .apiKeys ??
              const <ApiKeyConfig>[];
          final existingSet = existing.map((e) => e.key.trim()).toSet();
          final list = List<ApiKeyConfig>.from(existing);
          final uniqueAdded = <String>[];
          for (final k in parts) {
            if (!existingSet.contains(k)) {
              list.add(ApiKeyConfig.create(k));
              uniqueAdded.add(k);
            }
          }
          final old = sp.getProviderConfig(
            widget.providerKey,
            defaultName: widget.displayName,
          );
          await sp.setProviderConfig(
            widget.providerKey,
            old.copyWith(apiKeys: list, multiKeyEnabled: true),
          );
          if (!c.mounted) return;
          if (uniqueAdded.isNotEmpty) {
            showAppSnackBar(
              c,
              message: l10n.multiKeyPageImportedSnackbar(uniqueAdded.length),
              type: NotificationType.success,
            );
            await detectOnly(c, uniqueAdded);
          } else {
            showAppSnackBar(c, message: l10n.multiKeyPageImportedSnackbar(0));
          }
        }

        return Dialog(
          backgroundColor: context.overlaySurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
            child: StatefulBuilder(
              builder: (dctx, setD) {
                setDRef = setD;
                ProviderConfig cfg2 = sp.getProviderConfig(
                  widget.providerKey,
                  defaultName: widget.displayName,
                );
                final keyList = List<ApiKeyConfig>.from(
                  cfg2.apiKeys ?? const <ApiKeyConfig>[],
                );
                final currentStrat =
                    cfg2.keyManagement?.strategy ??
                    LoadBalanceStrategy.roundRobin;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 44,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n.multiKeyPageTitle,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: AppFontWeights.emphasis,
                                ),
                              ),
                            ),
                            // Delete all error keys
                            Tooltip(
                              message: l10n.multiKeyPageDeleteErrorsTooltip,
                              child: _IconBtn(
                                icon: lucide.Lucide.Trash2,
                                onTap: () => deleteAllErrorKeys(dctx),
                              ),
                            ),
                            const SizedBox(width: 4),
                            // Detect / test all keys
                            if (detecting)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: cs.primary,
                                  ),
                                ),
                              )
                            else
                              Tooltip(
                                message: l10n.multiKeyPageDetect,
                                child: _IconBtn(
                                  icon: lucide.Lucide.HeartPulse,
                                  onTap: () => detectAll(dctx),
                                  onLongPress: () => pickDetectModel(dctx),
                                ),
                              ),
                            const SizedBox(width: 6),
                            _IconBtn(
                              icon: lucide.Lucide.X,
                              onTap: () => Navigator.of(ctx).maybePop(),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: 0.5,
                      color: cs.outlineVariant.withValues(alpha: 0.12),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.multiKeyPageStrategyTitle,
                              style: TextStyle(
                                fontSize: 14,
                                color: cs.onSurface.withValues(alpha: 0.9),
                                fontWeight: AppFontWeights.semibold,
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 220,
                            child: _StrategyDropdown(
                              value: currentStrat,
                              onChanged: (s) async {
                                await saveStrategy(s);
                                setD(() {});
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Scrollbar(
                        thumbVisibility: true,
                        controller: listCtrl,
                        child: ListView(
                          controller: listCtrl,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          children: [
                            _DesktopIosSectionCard(
                              children: [
                                if (keyList.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    child: Center(
                                      child: Text(
                                        AppLocalizations.of(
                                          context,
                                        )!.multiKeyPageNoKeys,
                                      ),
                                    ),
                                  )
                                else
                                  for (int i = 0; i < keyList.length; i++)
                                    _DesktopKeyRow(
                                      keyConfig: keyList[i],
                                      showDivider: false,
                                      onToggle: (v) async {
                                        final old = sp.getProviderConfig(
                                          widget.providerKey,
                                          defaultName: widget.displayName,
                                        );
                                        final list = List<ApiKeyConfig>.from(
                                          old.apiKeys ?? const <ApiKeyConfig>[],
                                        );
                                        final idx = list.indexWhere(
                                          (e) => e.id == keyList[i].id,
                                        );
                                        if (idx >= 0) {
                                          list[idx] = keyList[i].copyWith(
                                            isEnabled: v,
                                            updatedAt: DateTime.now()
                                                .millisecondsSinceEpoch,
                                          );
                                        }
                                        await sp.setProviderConfig(
                                          widget.providerKey,
                                          old.copyWith(apiKeys: list),
                                        );
                                        setD(() {});
                                      },
                                      onEdit: () async {
                                        final updated = await showEditKeyDialog(
                                          dctx,
                                          keyList[i],
                                        );
                                        if (updated == null) return;
                                        if (!dctx.mounted) return;
                                        // Prevent duplicate keys
                                        final latest = sp.getProviderConfig(
                                          widget.providerKey,
                                          defaultName: widget.displayName,
                                        );
                                        final list = List<ApiKeyConfig>.from(
                                          latest.apiKeys ??
                                              const <ApiKeyConfig>[],
                                        );
                                        final dup = list.any(
                                          (e) =>
                                              e.id != keyList[i].id &&
                                              e.key.trim() ==
                                                  updated.key.trim(),
                                        );
                                        if (dup) {
                                          showAppSnackBar(
                                            dctx,
                                            message: AppLocalizations.of(
                                              dctx,
                                            )!.multiKeyPageDuplicateKeyWarning,
                                            type: NotificationType.warning,
                                          );
                                          return;
                                        }
                                        final idx = list.indexWhere(
                                          (e) => e.id == keyList[i].id,
                                        );
                                        if (idx >= 0) list[idx] = updated;
                                        await sp.setProviderConfig(
                                          widget.providerKey,
                                          latest.copyWith(apiKeys: list),
                                        );
                                        setD(() {});
                                      },
                                      onTest: () => detectOne(dctx, keyList[i]),
                                      testing: testingKeyId == keyList[i].id,
                                      onDelete: () async {
                                        final old = sp.getProviderConfig(
                                          widget.providerKey,
                                          defaultName: widget.displayName,
                                        );
                                        final list = List<ApiKeyConfig>.from(
                                          old.apiKeys ?? const <ApiKeyConfig>[],
                                        );
                                        final idx = list.indexWhere(
                                          (e) => e.id == keyList[i].id,
                                        );
                                        if (idx >= 0) {
                                          list.removeAt(idx);
                                          await sp.setProviderConfig(
                                            widget.providerKey,
                                            old.copyWith(apiKeys: list),
                                          );
                                          setD(() {});
                                        }
                                      },
                                    ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          _DeskIosButton(
                            label: l10n.multiKeyPageAdd,
                            filled: false,
                            onTap: () => addKeys(dctx),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  // Replaced with desktop centered dialog: showModelFetchDialog

  // Future<void> _showGetModelsDialog(BuildContext context) async {
  //   // For now this acts similar to Detect, but kept separate per spec.
  //   return _showDetectModelsDialog(context);
  // }

  Future<void> _createModel(BuildContext context) async {
    final res = await showDesktopCreateModelSpecDialog(
      context,
      providerKey: widget.providerKey,
    );
    if (res == true && mounted) setState(() {});
  }

  Widget _lastTestResult(
    BuildContext context,
    ({String model, int ms, ProviderTestFailure? failure}) result,
  ) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final failure = result.failure;
    final status = failure == null
        ? l10n.providerDetailPageTestSuccessMessage
        : l10n.providerDetailTestFailed;
    final detail = failure?.summary ?? '${result.ms} ms';
    return Tooltip(
      message: '$status · $detail\n${result.model}',
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontSize: 13,
          fontWeight: AppFontWeights.medium,
          color: cs.onSurfaceVariant,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: failure == null ? context.appColors.success : cs.error,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                status,
                style: TextStyle(color: cs.onSurface),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '· $detail',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              flex: 2,
              child: IosCardPress(
                onTap: () =>
                    _showTestConnectionDialog(context, pickFirst: true),
                baseColor: context.appColors.surfaceFill,
                borderRadius: BorderRadius.circular(7),
                padding: const EdgeInsetsDirectional.fromSTEB(8, 3, 4, 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        result.model,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(lucide.Lucide.ChevronDown, size: 13),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showTestConnectionDialog(
    BuildContext context, {
    bool pickFirst = false,
  }) async {
    if (_baseFieldKey.currentState?.commit() == false) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final cs = Theme.of(context).colorScheme;
    final provider = widget.providerKey;
    final cfg = _settings.getProviderConfig(provider);
    String? selectedModelId =
        _lastTest != null &&
            connectionTestModels(cfg).contains(_lastTest!.model)
        ? _lastTest?.model
        : null;
    if (pickFirst) {
      final picked = await showModelSelector(
        context,
        limitProviderKey: provider,
        initialProviderKey: provider,
        initialModelId: selectedModelId,
      );
      if (picked == null ||
          !mounted ||
          !context.mounted ||
          widget.providerKey != provider) {
        return;
      }
      selectedModelId = picked.modelId;
    }
    _TestState state = _TestState.idle;
    ProviderTestFailure? failure;
    String requestUrl = '';
    String testBaseUrl = '';
    int latencyMs = 0;
    bool useStream = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        Future<void> pickModel() async {
          // Use the desktop model selector dialog and limit to current provider
          final sel = await showModelSelector(
            ctx,
            limitProviderKey: widget.providerKey,
            initialProviderKey: selectedModelId == null
                ? null
                : widget.providerKey,
            initialModelId: selectedModelId,
          );
          if (sel != null &&
              mounted &&
              ctx.mounted &&
              widget.providerKey == provider) {
            _testRun++;
            selectedModelId = sel.modelId;
            state = _TestState.idle;
            failure = null;
            (ctx as Element).markNeedsBuild();
          }
        }

        Future<void> doTest() async {
          final model = selectedModelId;
          if (model == null || !mounted || widget.providerKey != provider) {
            return;
          }
          final run = ++_testRun;
          bool current() => mounted && run == _testRun;
          final stopwatch = Stopwatch()..start();
          state = _TestState.loading;
          failure = null;
          requestUrl = '';
          (ctx as Element).markNeedsBuild();
          try {
            final sp = context.read<SettingsProvider>();
            final cfg = sp.getProviderConfig(
              widget.providerKey,
              defaultName: widget.displayName,
            );
            testBaseUrl = cfg.baseUrl;
            requestUrl = ProviderManager.connectionTestUrl(
              cfg,
              model,
              useStream: useStream,
            );
            await ProviderManager.testConnection(
              cfg,
              model,
              useStream: useStream,
              onRequestUrl: (url) {
                if (!current()) return;
                requestUrl = url;
                if (ctx.mounted) ctx.markNeedsBuild();
              },
            );
            if (!current()) return;
            latencyMs = stopwatch.elapsedMilliseconds;
            state = _TestState.success;
          } catch (e) {
            if (!current()) return;
            state = _TestState.error;
            failure = ProviderTestFailure(e);
          } finally {
            stopwatch.stop();
          }
          setState(
            () => _lastTest = (model: model, ms: latencyMs, failure: failure),
          );
          if (ctx.mounted) (ctx).markNeedsBuild();
        }

        final l10n = AppLocalizations.of(ctx)!;
        final canTest = selectedModelId != null && state != _TestState.loading;
        String message;
        Color color;
        switch (state) {
          case _TestState.idle:
            message = selectedModelId == null
                ? l10n.modelSelectSheetSearchHint
                : l10n.providerDetailPageTestingMessage;
            color = cs.onSurface.withValues(alpha: 0.8);
            break;
          case _TestState.loading:
            message = l10n.providerDetailPageTestingMessage;
            color = cs.primary;
            break;
          case _TestState.success:
            message = l10n.providerDetailPageTestSuccessWithLatency(
              latencyMs.toString(),
            );
            color = context.appColors.success;
            break;
          case _TestState.error:
            message = l10n.providerDetailPageTestFailedWithCode(
              failure?.summary ?? '',
            );
            color = cs.error;
            break;
        }
        return StatefulBuilder(
          builder: (ctx, setState) {
            return Dialog(
              backgroundColor: context.overlaySurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 24,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Text(
                          l10n.providerDetailPageTestConnectionTitle,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: AppFontWeights.emphasis,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      GestureDetector(
                        onTap: pickModel,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: ctx.appColors.surfaceFill,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: cs.outlineVariant.withValues(alpha: 0.12),
                              width: 0.6,
                            ),
                          ),
                          child: Row(
                            children: [
                              if (selectedModelId != null)
                                CurrentModelIcon(
                                  providerKey: widget.providerKey,
                                  modelId: selectedModelId,
                                  size: 22,
                                  iconScale: .62,
                                ),
                              if (selectedModelId != null)
                                const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  selectedModelId ??
                                      l10n.providerDetailPageSelectModelButton,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: AppFontWeights.semibold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n.providerDetailPageUseStreamingLabel,
                              style: TextStyle(
                                fontSize: 14,
                                color: cs.onSurface.withValues(alpha: 0.9),
                              ),
                            ),
                          ),
                          IosSwitch(
                            value: useStream,
                            onChanged: (v) => setState(() => useStream = v),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (state == _TestState.loading)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: cs.primary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              message,
                              style: TextStyle(
                                color: cs.onSurface.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        )
                      else if (state != _TestState.idle)
                        Center(
                          child: Text(
                            message,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: color,
                              fontSize: 14,
                              fontWeight: state == _TestState.success
                                  ? AppFontWeights.emphasis
                                  : AppFontWeights.semibold,
                            ),
                          ),
                        ),
                      if (state != _TestState.idle)
                        ProviderTestDetails(
                          requestUrl: requestUrl,
                          baseUrl: testBaseUrl,
                          failure: failure,
                        ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          _DeskIosButton(
                            label: l10n.providerDetailPageCancelButton,
                            filled: false,
                            dense: true,
                            onTap: () => Navigator.of(ctx).maybePop(),
                          ),
                          const SizedBox(width: 8),
                          _DeskIosButton(
                            label: l10n.providerDetailPageTestButton,
                            filled: true,
                            dense: true,
                            onTap: canTest ? doTest : () {},
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _enterSelectionMode() {
    setState(() {
      _isSelectionMode = true;
      _selectedModels.clear();
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _isSelectionMode = false;
      _selectedModels.clear();
    });
  }

  Future<void> _clearAssistantSelectionsForModels(
    Set<String> modelIds,
    AssistantProvider assistantProvider,
    ChatService chatService,
  ) async {
    if (modelIds.isEmpty) return;
    try {
      for (final assistant in assistantProvider.assistants) {
        if (assistant.chatModelProvider == widget.providerKey &&
            assistant.chatModelId != null &&
            modelIds.contains(assistant.chatModelId)) {
          await assistantProvider.updateAssistant(
            assistant.copyWith(clearChatModel: true),
          );
        }
      }
      // Conversations can pin a model too.
      for (final modelId in modelIds) {
        await chatService.clearConversationModelOverrides(
          providerKey: widget.providerKey,
          modelId: modelId,
        );
      }
    } catch (e, st) {
      FlutterLogger.log(
        '[DesktopProviders] clear assistant model selections failed: $e\n$st',
        tag: 'Provider',
      );
      assert(() {
        debugPrint(
          '[DesktopProviders] clear assistant model selections failed: $e',
        );
        return true;
      }());
    }
  }

  Future<void> _confirmDeleteSelectedModels() async {
    if (_selectedModels.isEmpty || _isDetecting) return;
    final modelsToDelete = Set<String>.from(_selectedModels);
    final l10n = AppLocalizations.of(context)!;
    await _confirmDeleteModels(
      modelsToDelete,
      l10n.providerDetailPageDeleteSelectedModelsConfirm(modelsToDelete.length),
    );
  }

  Set<String> _failedDetectedModels(Iterable<String> models) {
    final currentModels = models.toSet();
    return {
      for (final entry in _detectionResults.entries)
        if (!entry.value && currentModels.contains(entry.key)) entry.key,
    };
  }

  Future<void> _confirmDeleteFailedDetectedModels() async {
    if (_isDetecting) return;
    final sp = context.read<SettingsProvider>();
    final cfg = sp.getProviderConfig(
      widget.providerKey,
      defaultName: widget.displayName,
    );
    final modelsToDelete = _failedDetectedModels(cfg.models);
    if (modelsToDelete.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    await _confirmDeleteModels(
      modelsToDelete,
      l10n.providerDetailPageDeleteFailedDetectedModelsConfirm(
        modelsToDelete.length,
      ),
    );
  }

  Future<void> _confirmDeleteModels(
    Set<String> modelsToDelete,
    String confirmMessage,
  ) async {
    if (modelsToDelete.isEmpty) return;
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        backgroundColor: context.overlaySurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.providerDetailPageConfirmDeleteTitle,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: AppFontWeights.emphasis,
                        ),
                      ),
                    ),
                    _IconBtn(
                      icon: lucide.Lucide.X,
                      onTap: () => Navigator.of(ctx).maybePop(false),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                thickness: 0.5,
                color: cs.outlineVariant.withValues(alpha: 0.12),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    confirmMessage,
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.85),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _DeskIosButton(
                      label: l10n.providerDetailPageCancelButton,
                      filled: false,
                      dense: true,
                      onTap: () => Navigator.of(ctx).maybePop(false),
                    ),
                    const SizedBox(width: 8),
                    _DeskIosButton(
                      label: l10n.providerDetailPageDeleteButton,
                      filled: true,
                      dense: true,
                      onTap: () => Navigator.of(ctx).maybePop(true),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    if (!mounted) return;

    final sp = context.read<SettingsProvider>();
    final assistantProvider = context.read<AssistantProvider>();
    final chatService = context.read<ChatService>();
    final deletedCount = await sp.deleteModels(
      widget.providerKey,
      modelsToDelete,
    );
    await _clearAssistantSelectionsForModels(
      modelsToDelete,
      assistantProvider,
      chatService,
    );
    if (!mounted) return;
    setState(() {
      _selectedModels.clear();
      _detectionResults.removeWhere((id, _) => modelsToDelete.contains(id));
      _detectionErrorMessages.removeWhere(
        (id, _) => modelsToDelete.contains(id),
      );
      _pendingModels.removeAll(modelsToDelete);
      if (_currentDetectingModel != null &&
          modelsToDelete.contains(_currentDetectingModel)) {
        _currentDetectingModel = null;
      }
      _isSelectionMode = false;
    });
    if (deletedCount > 0) {
      showAppSnackBar(
        context,
        message: l10n.providerDetailPageSelectedModelsDeletedSnackbar(
          deletedCount,
        ),
        type: NotificationType.info,
      );
    }
  }

  Future<void> _confirmDeleteAllModels() async {
    final sp = context.read<SettingsProvider>();
    final cfg = sp.getProviderConfig(
      widget.providerKey,
      defaultName: widget.displayName,
    );
    if (cfg.models.isEmpty) return;
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        backgroundColor: context.overlaySurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.providerDetailPageConfirmDeleteTitle,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: AppFontWeights.emphasis,
                        ),
                      ),
                    ),
                    _IconBtn(
                      icon: lucide.Lucide.X,
                      onTap: () => Navigator.of(ctx).maybePop(false),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                thickness: 0.5,
                color: cs.outlineVariant.withValues(alpha: 0.12),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.providerDetailPageDeleteAllModelsWarning,
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.85),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _DeskIosButton(
                      label: l10n.providerDetailPageCancelButton,
                      filled: false,
                      dense: true,
                      onTap: () => Navigator.of(ctx).maybePop(false),
                    ),
                    const SizedBox(width: 8),
                    _DeskIosButton(
                      label: l10n.providerDetailPageDeleteButton,
                      filled: true,
                      dense: true,
                      onTap: () => Navigator.of(ctx).maybePop(true),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    if (!mounted) return;
    final modelsToDelete = Set<String>.from(cfg.models);
    final assistantProvider = context.read<AssistantProvider>();
    final chatService = context.read<ChatService>();
    await sp.deleteModels(widget.providerKey, modelsToDelete);
    await _clearAssistantSelectionsForModels(
      modelsToDelete,
      assistantProvider,
      chatService,
    );
    if (!mounted) return;
    setState(() {
      _selectedModels.clear();
      _detectionResults.clear();
      _detectionErrorMessages.clear();
      _pendingModels.clear();
      _currentDetectingModel = null;
      _isSelectionMode = false;
    });
  }

  Future<void> _startDetection() async {
    if (_selectedModels.isEmpty || _isDetecting) return;

    final modelsToTest = Set<String>.from(_selectedModels);
    final detectionEpoch = _providerScopedStateEpoch;

    setState(() {
      _isDetecting = true;
      _detectionResults.removeWhere((id, _) => modelsToTest.contains(id));
      _detectionErrorMessages.removeWhere((id, _) => modelsToTest.contains(id));
      _pendingModels.clear();
      _pendingModels.addAll(modelsToTest);
      _currentDetectingModel = null;
    });

    final sp = context.read<SettingsProvider>();
    final cfg = sp.getProviderConfig(
      widget.providerKey,
      defaultName: widget.displayName,
    );

    for (final modelId in modelsToTest) {
      if (!mounted || detectionEpoch != _providerScopedStateEpoch) return;
      if (mounted) {
        setState(() {
          _currentDetectingModel = modelId;
          _pendingModels.remove(modelId);
        });
      }

      try {
        await ProviderManager.testConnection(
          cfg,
          modelId,
          useStream: _detectUseStream,
        );
        if (mounted && detectionEpoch == _providerScopedStateEpoch) {
          setState(() {
            _detectionResults[modelId] = true;
            _detectionErrorMessages.remove(modelId);
          });
        }
      } catch (e) {
        if (mounted && detectionEpoch == _providerScopedStateEpoch) {
          setState(() {
            _detectionResults[modelId] = false;
            _detectionErrorMessages[modelId] = e.toString();
          });
        }
      }
      await Future.delayed(const Duration(milliseconds: 500));
    }

    if (mounted && detectionEpoch == _providerScopedStateEpoch) {
      setState(() {
        _isDetecting = false;
        _currentDetectingModel = null;
        _pendingModels.clear();
      });
    }
  }
}

enum _TestState { idle, loading, success, error }

class _ProviderTypeDropdown extends StatefulWidget {
  const _ProviderTypeDropdown({required this.value, required this.onChanged});
  final ProviderKind value;
  final ValueChanged<ProviderKind> onChanged;
  @override
  State<_ProviderTypeDropdown> createState() => _ProviderTypeDropdownState();
}

class _ProviderTypeDropdownState extends State<_ProviderTypeDropdown> {
  bool _hover = false;
  bool _open = false;
  final GlobalKey _key = GlobalKey();
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;

  void _close() {
    _entry?.remove();
    _entry = null;
    if (mounted) setState(() => _open = false);
  }

  void _openMenu() {
    if (_entry != null) return;
    final rb = _key.currentContext?.findRenderObject() as RenderBox?;
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (rb == null || overlayBox == null) return;
    final size = rb.size;
    final triggerW = size.width;
    final items = const [
      (ProviderKind.openai, 'OpenAI'),
      (ProviderKind.google, 'Google'),
      (ProviderKind.claude, 'Claude'),
    ];
    _entry = OverlayEntry(
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        final content = Material(
          color: Colors.transparent,
          child: Container(
            decoration: BoxDecoration(
              color: ctx.appColors.surfaceCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.12),
                width: 0.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: cs.shadow.withValues(alpha: 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              shrinkWrap: true,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 2),
              itemBuilder: (c, i) {
                final k = items[i].$1;
                final label = items[i].$2;
                final selected = widget.value == k;
                return _OverlayMenuItem(
                  label: label,
                  selected: selected,
                  onTap: () {
                    widget.onChanged(k);
                    _close();
                  },
                );
              },
            ),
          ),
        );
        final width = triggerW; // menu width equals trigger width
        final dx = 0.0; // align left edges
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _close,
                child: const SizedBox.expand(),
              ),
            ),
            CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              offset: Offset(dx, size.height + 6),
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: width, maxWidth: width),
                child: content,
              ),
            ),
          ],
        );
      },
    );
    Overlay.of(context).insert(_entry!);
    setState(() => _open = true);
  }

  @override
  Widget build(BuildContext context) {
    final label = switch (widget.value) {
      ProviderKind.openai => 'OpenAI',
      ProviderKind.google => 'Google',
      ProviderKind.claude => 'Claude',
    };
    return CompositedTransformTarget(
      link: _link,
      child: _HoverDropdownButton(
        key: _key,
        hovered: _hover,
        open: _open,
        label: label,
        fontSize: 14,
        verticalPadding: 10,
        borderRadius: 10,
        rightAlignArrow: true,
        onHover: (v) => setState(() => _hover = v),
        onTap: () => _open ? _close() : _openMenu(),
      ),
    );
  }
}

class _StrategyDropdown extends StatefulWidget {
  const _StrategyDropdown({required this.value, required this.onChanged});
  final LoadBalanceStrategy value;
  final ValueChanged<LoadBalanceStrategy> onChanged;
  @override
  State<_StrategyDropdown> createState() => _StrategyDropdownState();
}

class _StrategyDropdownState extends State<_StrategyDropdown> {
  bool _hover = false;
  bool _open = false;
  final GlobalKey _key = GlobalKey();
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;

  void _close() {
    _entry?.remove();
    _entry = null;
    if (mounted) setState(() => _open = false);
  }

  void _openMenu() {
    if (_entry != null) return;
    final rb = _key.currentContext?.findRenderObject() as RenderBox?;
    if (rb == null) return;
    final size = rb.size;
    final triggerW = size.width;
    String labelFor(LoadBalanceStrategy s) =>
        s == LoadBalanceStrategy.roundRobin
        ? AppLocalizations.of(context)!.multiKeyPageStrategyRoundRobin
        : AppLocalizations.of(context)!.multiKeyPageStrategyRandom;
    final entries = [
      LoadBalanceStrategy.roundRobin,
      LoadBalanceStrategy.random,
    ];
    _entry = OverlayEntry(
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _close,
                child: const SizedBox.expand(),
              ),
            ),
            CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              offset: Offset(0, size.height + 6),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  constraints: BoxConstraints(
                    minWidth: triggerW,
                    maxWidth: triggerW,
                  ),
                  decoration: BoxDecoration(
                    color: ctx.appColors.surfaceCard,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: cs.outlineVariant.withValues(alpha: 0.12),
                      width: 0.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: cs.shadow.withValues(alpha: 0.05),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    shrinkWrap: true,
                    itemCount: entries.length,
                    itemBuilder: (c, i) {
                      final s = entries[i];
                      final selected = widget.value == s;
                      return _OverlayMenuItem(
                        label: labelFor(s),
                        selected: selected,
                        onTap: () {
                          widget.onChanged(s);
                          _close();
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    Overlay.of(context).insert(_entry!);
    setState(() => _open = true);
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.value == LoadBalanceStrategy.roundRobin
        ? AppLocalizations.of(context)!.multiKeyPageStrategyRoundRobin
        : AppLocalizations.of(context)!.multiKeyPageStrategyRandom;
    return CompositedTransformTarget(
      link: _link,
      child: _HoverDropdownButton(
        key: _key,
        hovered: _hover,
        open: _open,
        label: label,
        fontSize: 14,
        verticalPadding: 10,
        borderRadius: 10,
        rightAlignArrow: true,
        onHover: (v) => setState(() => _hover = v),
        onTap: () => _open ? _close() : _openMenu(),
      ),
    );
  }
}

// Small, consistent section label used in providers pane dialogs
Widget _sectionLabel(BuildContext context, String text, {bool bold = false}) {
  final cs = Theme.of(context).colorScheme;
  return Text(
    text,
    style: TextStyle(
      fontSize: 13,
      color: cs.onSurface.withValues(alpha: 0.8),
      fontWeight: bold ? AppFontWeights.emphasis : AppFontWeights.regular,
    ),
  );
}

class _GreyCapsule extends StatelessWidget {
  const _GreyCapsule({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    final bg = context.appColors.surfaceFill;
    final fg = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.85);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: fg,
          fontWeight: AppFontWeights.semibold,
        ),
      ),
    );
  }
}

class _IconBtn extends StatefulWidget {
  const _IconBtn({
    super.key,
    required this.icon,
    required this.onTap,
    this.onLongPress,
    this.color,
  });
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  @override
  State<_IconBtn> createState() => _IconBtnState();
}

class _IconBtnState extends State<_IconBtn> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = _hover
        ? (cs.onSurface.withValues(alpha: isDark ? 0.06 : 0.05))
        : Colors.transparent;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Icon(
            widget.icon,
            size: 18,
            color: widget.color ?? cs.onSurface,
          ),
        ),
      ),
    );
  }
}

class _IconTextBtn extends StatefulWidget {
  const _IconTextBtn({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  @override
  State<_IconTextBtn> createState() => _IconTextBtnState();
}

class _IconTextBtnState extends State<_IconTextBtn> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = widget.onTap != null;
    final foreground =
        widget.color ?? cs.onSurface.withValues(alpha: enabled ? 1 : .4);
    final bg = _hover && enabled
        ? (cs.onSurface.withValues(alpha: isDark ? 0.06 : 0.05))
        : Colors.transparent;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 16, color: foreground),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(fontSize: 13, color: foreground),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopProviderGroupsDialog extends StatefulWidget {
  const _DesktopProviderGroupsDialog();

  @override
  State<_DesktopProviderGroupsDialog> createState() =>
      _DesktopProviderGroupsDialogState();
}

class _DesktopProviderGroupsDialogState
    extends State<_DesktopProviderGroupsDialog> {
  Future<String?> _promptName(
    BuildContext context, {
    required String title,
    String initialText = '',
    required String okText,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(text: initialText);
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.12),
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: l10n.providerGroupsNameHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.providerGroupsCreateDialogCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(okText),
          ),
        ],
      ),
    );
    if (ok != true) return null;
    final name = controller.text.trim();
    if (name.isEmpty) return null;
    return name;
  }

  Future<void> _createGroup(BuildContext context) async {
    final sp = context.read<SettingsProvider>();
    final l10n = AppLocalizations.of(context)!;
    final name = await _promptName(
      context,
      title: l10n.providerGroupsCreateDialogTitle,
      okText: l10n.providerGroupsCreateDialogOk,
    );
    if (name == null) return;
    final id = await sp.createGroup(name);
    if (id.isEmpty && context.mounted) {
      showAppSnackBar(
        context,
        message: l10n.providerGroupsCreateFailedToast,
        type: NotificationType.error,
      );
    }
  }

  Future<void> _renameGroup(
    BuildContext context, {
    required String groupId,
    required String oldName,
  }) async {
    final sp = context.read<SettingsProvider>();
    final l10n = AppLocalizations.of(context)!;
    final name = await _promptName(
      context,
      title: l10n.providerDetailPageEditTooltip,
      initialText: oldName,
      okText: l10n.sideDrawerSave,
    );
    if (name == null) return;
    await sp.renameGroup(groupId, name);
  }

  Future<void> _deleteGroup(BuildContext context, String groupId) async {
    final sp = context.read<SettingsProvider>();
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.12),
      builder: (ctx) => AlertDialog(
        title: Text(l10n.providerGroupsDeleteConfirmTitle),
        content: Text(l10n.providerGroupsDeleteConfirmContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.providerGroupsDeleteConfirmCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              l10n.providerGroupsDeleteConfirmOk,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await sp.deleteGroup(groupId);
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      message: l10n.providerGroupsDeletedToast,
      type: NotificationType.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sp = context.watch<SettingsProvider>();
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final groups = sp.providerGroups;

    final counts = <String, int>{};
    int ungroupedCount = 0;
    for (final k in sp.providersOrder) {
      final gid = sp.groupIdForProvider(k);
      if (gid == null) {
        ungroupedCount++;
      } else {
        counts[gid] = (counts[gid] ?? 0) + 1;
      }
    }
    final displayKeys = buildProviderGroupDisplayKeys(
      groups: groups,
      ungroupedIndex: sp.providerUngroupedDisplayIndex,
    );
    final displayRows = [
      for (final key in displayKeys)
        (
          key: key,
          title: key == SettingsProvider.providerUngroupedGroupKey
              ? l10n.providerGroupsOther
              : (sp.groupById(key)?.name ?? ''),
          count: key == SettingsProvider.providerUngroupedGroupKey
              ? ungroupedCount
              : (counts[key] ?? 0),
          isUngrouped: key == SettingsProvider.providerUngroupedGroupKey,
        ),
    ];

    return Dialog(
      backgroundColor: context.overlaySurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.providerGroupsManageTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: AppFontWeights.emphasis,
                        ),
                      ),
                    ),
                    _IconBtn(
                      icon: lucide.Lucide.Plus,
                      onTap: () => unawaited(_createGroup(context)),
                    ),
                    const SizedBox(width: 6),
                    _IconBtn(
                      icon: lucide.Lucide.X,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: displayRows.isEmpty
                  ? Center(
                      child: Text(
                        l10n.providerGroupsEmptyState,
                        style: TextStyle(
                          color: cs.onSurface.withValues(alpha: 0.7),
                          fontSize: 13,
                        ),
                      ),
                    )
                  : ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                      itemCount: displayRows.length,
                      buildDefaultDragHandles: false,
                      proxyDecorator: (child, index, animation) {
                        return ScaleTransition(
                          scale: Tween<double>(
                            begin: 1.0,
                            end: 1.02,
                          ).animate(animation),
                          child: child,
                        );
                      },
                      onReorderItem: (oldIndex, newIndex) async {
                        await context
                            .read<SettingsProvider>()
                            .reorderProviderGroupsWithUngrouped(
                              oldIndex,
                              newIndex,
                            );
                      },
                      itemBuilder: (ctx, i) {
                        final row = displayRows[i];
                        return KeyedSubtree(
                          key: ValueKey('desktop-provider-group-${row.key}'),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _DesktopProviderGroupCard(
                              title: row.title,
                              count: row.count,
                              onEdit: row.isUngrouped
                                  ? null
                                  : () => unawaited(
                                      _renameGroup(
                                        context,
                                        groupId: row.key,
                                        oldName: row.title,
                                      ),
                                    ),
                              onDelete: row.isUngrouped
                                  ? null
                                  : () => unawaited(
                                      _deleteGroup(context, row.key),
                                    ),
                              dragHandle: ReorderableDragStartListener(
                                index: i,
                                child: const _DesktopDragHandle(),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopProviderGroupCard extends StatelessWidget {
  const _DesktopProviderGroupCard({
    required this.title,
    required this.count,
    this.onEdit,
    this.onDelete,
    required this.dragHandle,
  });

  final String title;
  final int count;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final Widget dragHandle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = context.appColors.surfaceFill;
    final borderColor = cs.outlineVariant.withValues(
      alpha: isDark ? 0.12 : 0.10,
    );
    final editAction = onEdit;
    final deleteAction = onDelete;
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: AppFontWeights.semibold,
              ),
            ),
          ),
          _DesktopCountPill(count: count),
          if (editAction != null) ...[
            const SizedBox(width: 10),
            _IconBtn(icon: lucide.Lucide.Pencil, onTap: editAction),
          ],
          if (deleteAction != null) ...[
            const SizedBox(width: 4),
            _IconBtn(
              icon: lucide.Lucide.Trash2,
              color: cs.error,
              onTap: deleteAction,
            ),
          ],
          const SizedBox(width: 4),
          dragHandle,
        ],
      ),
    );
  }
}

class _DesktopCountPill extends StatelessWidget {
  const _DesktopCountPill({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = cs.primary.withValues(alpha: 0.12);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontSize: 12,
          color: cs.primary,
          fontWeight: AppFontWeights.emphasis,
        ),
      ),
    );
  }
}

class _DesktopDragHandle extends StatefulWidget {
  const _DesktopDragHandle();

  @override
  State<_DesktopDragHandle> createState() => _DesktopDragHandleState();
}

class _DesktopDragHandleState extends State<_DesktopDragHandle> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = _hover
        ? (cs.onSurface.withValues(alpha: isDark ? 0.06 : 0.05))
        : Colors.transparent;
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Icon(
          lucide.Lucide.GripVertical,
          size: 18,
          color: cs.onSurface.withValues(alpha: 0.7),
        ),
      ),
    );
  }
}

class _DesktopProviderShareDialog extends StatefulWidget {
  const _DesktopProviderShareDialog({
    required this.providerKey,
    required this.displayName,
  });
  final String providerKey;
  final String displayName;

  @override
  State<_DesktopProviderShareDialog> createState() =>
      _DesktopProviderShareDialogState();
}

class _DesktopProviderShareDialogState
    extends State<_DesktopProviderShareDialog> {
  late final String _code;
  late final bool _isOAuth;
  final GlobalKey _qrKey = GlobalKey();
  bool _copyingQr = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>();
    final cfg =
        settings.providerConfigs[widget.providerKey] ??
        settings.getProviderConfig(
          widget.providerKey,
          defaultName: widget.displayName,
        );
    _code = encodeProviderConfig(cfg);
    _isOAuth = cfg.isOAuth;
  }

  Future<void> _copyText() async {
    await Clipboard.setData(ClipboardData(text: _code));
    if (!mounted) return;
    showAppSnackBar(
      context,
      message: AppLocalizations.of(context)!.shareProviderSheetCopiedMessage,
      type: NotificationType.success,
    );
  }

  Future<Uint8List?> _captureQrBytes() async {
    try {
      final boundary =
          _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<bool> _writeQrToClipboard(Uint8List bytes) async {
    try {
      final clipboard = SystemClipboard.instance;
      if (clipboard != null) {
        final item = DataWriterItem(suggestedName: 'provider-qr.png');
        item.add(Formats.png(bytes));
        await clipboard.write([item]);
        return true;
      }
    } catch (_) {}

    try {
      final file = File(
        p.join(Directory.systemTemp.path, 'kelivo-provider-qr.png'),
      );
      await file.writeAsBytes(bytes, flush: true);
      return await ClipboardImages.setImagePath(file.path);
    } catch (_) {
      return false;
    }
  }

  Future<void> _copyQr() async {
    if (_copyingQr) return;
    setState(() => _copyingQr = true);
    bool ok = false;
    try {
      final bytes = await _captureQrBytes();
      if (bytes != null && bytes.isNotEmpty) {
        ok = await _writeQrToClipboard(bytes);
      }
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _copyingQr = false);
    final l10n = AppLocalizations.of(context)!;
    showAppSnackBar(
      context,
      message: ok
          ? l10n.shareProviderSheetCopiedMessage
          : l10n.messageExportSheetExportFailed('copy-failed'),
      type: ok ? NotificationType.success : NotificationType.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context)!;
    return Dialog(
      backgroundColor: context.overlaySurface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.shareProviderSheetTitle,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: AppFontWeights.emphasis,
                      ),
                    ),
                  ),
                  _IconBtn(
                    icon: lucide.Lucide.X,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                l10n.shareProviderSheetDescription,
                style: TextStyle(
                  fontSize: 13,
                  color: cs.onSurface.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(height: 12),
              if (!_isOAuth)
                Center(
                  child: RepaintBoundary(
                    key: _qrKey,
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors
                            .white, // color-gate: ignore (QR scannability)
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.2),
                        ),
                      ),
                      child: SizedBox.square(
                        dimension: 180,
                        child: PrettyQrView.data(
                          data: _code,
                          errorCorrectLevel: QrErrorCorrectLevel.M,
                          decoration: const PrettyQrDecoration(
                            shape: PrettyQrSmoothSymbol(roundFactor: 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: isDark ? 0.04 : 0.03),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.25),
                  ),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      _code,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.35,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _DialogActionButton(
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    label: l10n.desktopProviderShareCopyText,
                    filled: false,
                    onTap: _copyText,
                  ),
                  const SizedBox(width: 10),
                  if (!_isOAuth)
                    _DialogActionButton(
                      icon: _copyingQr
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CupertinoActivityIndicator(radius: 8),
                            )
                          : const Icon(Icons.qr_code_2, size: 18),
                      label: l10n.desktopProviderShareCopyQr,
                      filled: true,
                      onTap: _copyingQr ? null : _copyQr,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DialogActionButton extends StatefulWidget {
  const _DialogActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });
  final Widget icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  State<_DialogActionButton> createState() => _DialogActionButtonState();
}

class _DialogActionButtonState extends State<_DialogActionButton> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = widget.onTap != null;
    final baseBg = widget.filled ? cs.primary : Colors.transparent;
    final hoverOverlay = widget.filled
        ? cs.onPrimary.withValues(alpha: isDark ? 0.08 : 0.10)
        : cs.primary.withValues(alpha: isDark ? 0.12 : 0.10);
    final bg = Color.alphaBlend(
      (_hover ? hoverOverlay : Colors.transparent),
      baseBg,
    );
    final borderColor = widget.filled
        ? cs.primary.withValues(alpha: isDark ? 0.30 : 0.25)
        : cs.primary.withValues(alpha: 0.35);
    final fg = widget.filled ? cs.onPrimary : cs.primary;

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() {
        _hover = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1.0,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: enabled ? bg : baseBg.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconTheme.merge(
                  data: IconThemeData(color: fg, size: 18),
                  child: widget.icon,
                ),
                const SizedBox(width: 8),
                Text(
                  widget.label,
                  style: TextStyle(
                    color: enabled ? fg : fg.withValues(alpha: 0.5),
                    fontSize: 13.5,
                    fontWeight: AppFontWeights.semibold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProviderListRow extends StatelessWidget {
  const _ProviderListRow({
    required this.name,
    required this.keyName,
    required this.enabled,
    this.needsLogin = false,
    required this.selected,
    required this.background,
    required this.onTap,
    required this.onEdit,
    required this.onShare,
    this.onDelete,
  });
  final String name;
  final String keyName;
  final bool enabled;
  final bool needsLogin;
  final bool selected;
  final Color background;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onShare;
  final Future<void> Function()? onDelete;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onSecondaryTapDown: (details) async {
          final items = <DesktopContextMenuItem>[
            DesktopContextMenuItem(
              icon: lucide.Lucide.Share2,
              label: AppLocalizations.of(
                context,
              )!.desktopProviderContextMenuShare,
              onTap: onShare,
            ),
            DesktopContextMenuItem(
              icon: lucide.Lucide.Pencil,
              label: AppLocalizations.of(
                context,
              )!.providerDetailPageEditTooltip,
              onTap: onEdit,
            ),
            if (onDelete != null)
              DesktopContextMenuItem(
                icon: lucide.Lucide.Trash2,
                label: AppLocalizations.of(
                  context,
                )!.providerDetailPageDeleteProviderTooltip,
                danger: true,
                onTap: () => onDelete?.call(),
              ),
          ];
          await showDesktopContextMenuAt(
            context,
            globalPosition: details.globalPosition,
            items: items,
          );
        },
        child: IosCardPress(
          focusable: true,
          haptics: false,
          onTap: onTap,
          duration: const Duration(milliseconds: 160),
          baseColor: background,
          borderRadius: BorderRadius.circular(10),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              ProviderAvatar(providerKey: keyName, displayName: name, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: AppFontWeights.semibold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color:
                      (needsLogin
                              ? Theme.of(context).colorScheme.error
                              : enabled
                              ? context.appColors.success
                              : context.appColors.warning)
                          .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                  // No border for left list status
                ),
                child: Text(
                  needsLogin
                      ? AppLocalizations.of(context)!.oauthNeedsLogin
                      : enabled
                      ? AppLocalizations.of(context)!.providersPageEnabledStatus
                      : AppLocalizations.of(
                          context,
                        )!.providersPageDisabledStatus,
                  style: TextStyle(
                    fontSize: 11,
                    color: needsLogin
                        ? Theme.of(context).colorScheme.error
                        : enabled
                        ? context.appColors.success
                        : context.appColors.warning,
                    fontWeight: AppFontWeights.emphasis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddFullWidthButton extends StatefulWidget {
  const _AddFullWidthButton({
    required this.label,
    required this.onTap,
    this.height = 44,
  });
  final String label;
  final VoidCallback onTap;
  final double height;
  @override
  State<_AddFullWidthButton> createState() => _AddFullWidthButtonState();
}

class _AddFullWidthButtonState extends State<_AddFullWidthButton> {
  bool _pressed = false;
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseBg = cs.onSurface.withValues(alpha: isDark ? 0.06 : 0.04);
    final hoverBg = cs.onSurface.withValues(alpha: isDark ? 0.10 : 0.06);
    final bg = _hover ? hoverBg : baseBg;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          child: Container(
            height: widget.height,
            width: double.infinity,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(lucide.Lucide.Plus, size: 16, color: cs.primary),
                const SizedBox(width: 6),
                Text(
                  widget.label,
                  style: TextStyle(
                    color: cs.primary,
                    fontWeight: AppFontWeights.emphasis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopIosSectionCard extends StatelessWidget {
  const _DesktopIosSectionCard({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final Color base = cs.surface;
    final Color bg = Color.lerp(base, cs.onSurface, isDark ? 0.06 : 0.04)!;
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.appColors.hairline, width: 0.6),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _DesktopKeyRow extends StatelessWidget {
  const _DesktopKeyRow({
    required this.keyConfig,
    required this.onToggle,
    required this.onDelete,
    required this.onEdit,
    required this.onTest,
    this.testing = false,
    this.showDivider = false,
  });
  final ApiKeyConfig keyConfig;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;
  final VoidCallback onEdit;
  final VoidCallback onTest;
  final bool testing;
  final bool showDivider;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    String label;
    if ((keyConfig.name ?? '').trim().isNotEmpty) {
      label = keyConfig.name!.trim();
    } else {
      final s = keyConfig.key.trim();
      label = s.length <= 8
          ? '••••'
          : '${s.substring(0, 4)}••••${s.substring(s.length - 4)}';
    }
    Color statusColor(ApiKeyStatus st) {
      switch (st) {
        case ApiKeyStatus.active:
          return context.appColors.success;
        case ApiKeyStatus.disabled:
          return cs.onSurface.withValues(alpha: 0.6);
        case ApiKeyStatus.error:
          return cs.error;
        case ApiKeyStatus.rateLimited:
          return cs.tertiary;
      }
    }

    String statusText(ApiKeyStatus st) {
      switch (st) {
        case ApiKeyStatus.active:
          return l10n.multiKeyPageStatusActive;
        case ApiKeyStatus.disabled:
          return l10n.multiKeyPageStatusDisabled;
        case ApiKeyStatus.error:
          return l10n.multiKeyPageStatusError;
        case ApiKeyStatus.rateLimited:
          return l10n.multiKeyPageStatusRateLimited;
      }
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              // Status capsule
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor(keyConfig.status).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusText(keyConfig.status),
                  style: TextStyle(
                    color: statusColor(keyConfig.status),
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: AppFontWeights.semibold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IosSwitch(
                value: keyConfig.isEnabled,
                onChanged: onToggle,
                width: 46,
                height: 28,
              ),
              const SizedBox(width: 6),
              if (testing)
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: cs.primary,
                  ),
                )
              else
                Tooltip(
                  message: l10n.multiKeyPageDetect,
                  child: _IconBtn(
                    icon: lucide.Lucide.HeartPulse,
                    onTap: onTest,
                    color: cs.primary,
                  ),
                ),
              const SizedBox(width: 4),
              _IconBtn(
                icon: lucide.Lucide.Pencil,
                onTap: onEdit,
                color: cs.primary,
              ),
              const SizedBox(width: 4),
              _IconBtn(
                icon: lucide.Lucide.Trash2,
                onTap: onDelete,
                color: cs.error,
              ),
            ],
          ),
        ),
        if (showDivider)
          Container(
            height: 0.6,
            color: cs.outlineVariant.withValues(alpha: 0.25),
          ),
      ],
    );
  }
}

class _DesktopModelOrderDialog extends StatefulWidget {
  const _DesktopModelOrderDialog({required this.providerKey});

  final String providerKey;

  @override
  State<_DesktopModelOrderDialog> createState() =>
      _DesktopModelOrderDialogState();
}

class _DesktopModelOrderDialogState extends State<_DesktopModelOrderDialog> {
  final _listKey = GlobalKey<ReorderableListState>();
  // The original index keeps row keys stable even when a config has duplicate IDs.
  late List<(int, String)> _rows = context
      .read<SettingsProvider>()
      .getProviderConfig(widget.providerKey)
      .models
      .indexed
      .toList();
  int? _draggedIndex;

  void _finishDrag(int insertIndex) {
    final oldIndex = _draggedIndex;
    _draggedIndex = null;
    if (oldIndex == null) return;

    // The drop position still includes the original row.
    final newIndex = insertIndex > oldIndex ? insertIndex - 1 : insertIndex;
    if (oldIndex == newIndex) return;

    // Let Flutter finish handling pointer-up before ending the drop animation.
    // Otherwise dismissing the dialog can dispose the list before it saves.
    scheduleMicrotask(() {
      if (!mounted) return;
      _listKey.currentState?.cancelReorder();
      unawaited(_reorder(oldIndex, newIndex));
    });
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    _draggedIndex = null;
    final settings = context.read<SettingsProvider>();
    final provider = settings.getProviderConfig(widget.providerKey);
    if (!listEquals(provider.models, [for (final (_, id) in _rows) id])) {
      setState(() => _rows = provider.models.indexed.toList());
      return;
    }

    setState(() => _rows.insert(newIndex, _rows.removeAt(oldIndex)));
    await settings.setProviderConfig(
      widget.providerKey,
      provider.copyWith(models: [for (final (_, id) in _rows) id]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return DesktopFormDialog(
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 520),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopFormDialogHeader(
            title: l10n.providerDetailPageReorderModels,
            closeTooltip: l10n.commonClose,
            onClose: () => Navigator.of(context).pop(),
          ),
          Flexible(
            child: ReorderableList(
              key: _listKey,
              shrinkWrap: true,
              itemCount: _rows.length,
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
              onReorderStart: (index) => _draggedIndex = index,
              onReorderEnd: _finishDrag,
              onReorderItem: _reorder,
              proxyDecorator: (child, _, animation) => ScaleTransition(
                scale: Tween<double>(begin: 1, end: 1.02).animate(animation),
                child: Material(
                  color: context.overlaySurface,
                  elevation: 3,
                  borderRadius: BorderRadius.circular(8),
                  child: child,
                ),
              ),
              itemBuilder: (context, index) {
                final (originalIndex, modelId) = _rows[index];
                return _ModelRow(
                  key: ValueKey((originalIndex, modelId)),
                  modelId: modelId,
                  providerKey: widget.providerKey,
                  dragHandle: ReorderableDragStartListener(
                    index: index,
                    child: const _DesktopDragHandle(),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ModelGroupAccordion extends StatefulWidget {
  const _ModelGroupAccordion({
    required this.group,
    required this.modelIds,
    required this.providerKey,
    this.isSelectionMode = false,
    this.selectedModels = const {},
    this.onSelectionChanged,
    this.detectionResults = const {},
    this.detectionErrorMessages = const {},
    this.currentDetectingModel,
    this.pendingModels = const {},
  });
  final String group;
  final List<String> modelIds;
  final String providerKey;
  final bool isSelectionMode;
  final Set<String> selectedModels;
  final Map<String, String> detectionErrorMessages;
  final ValueChanged<Set<String>>? onSelectionChanged;
  final Map<String, bool> detectionResults;
  final String? currentDetectingModel;
  final Set<String> pendingModels;
  @override
  State<_ModelGroupAccordion> createState() => _ModelGroupAccordionState();
}

class _ModelGroupAccordionState extends State<_ModelGroupAccordion> {
  bool _open = true;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
              ),
              child: InkWell(
                highlightColor: Colors.transparent,
                splashColor: Colors.transparent,
                hoverColor: Colors.transparent,
                focusColor: Colors.transparent,
                onTap: () => setState(() => _open = !_open),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? cs.onSurface.withValues(alpha: 0.03)
                        : cs.onSurface.withValues(alpha: 0.02),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(12),
                      topRight: Radius.circular(12),
                    ),
                  ),
                  child: Row(
                    children: [
                      AnimatedRotation(
                        turns: _open ? 0.25 : 0.0, // right (0) -> down (0.25)
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          lucide.Lucide.ChevronRight,
                          size: 16,
                          color: cs.onSurface.withValues(alpha: 0.9),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          widget.group,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: AppFontWeights.emphasis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedCrossFade(
              firstChild: const SizedBox.shrink(),
              secondChild: Column(
                children: [
                  for (final id in widget.modelIds)
                    _ModelRow(
                      modelId: id,
                      providerKey: widget.providerKey,
                      isSelectionMode: widget.isSelectionMode,
                      isSelected: widget.selectedModels.contains(id),
                      onSelectionChanged: (selected) {
                        final newSelection = Set<String>.from(
                          widget.selectedModels,
                        );
                        if (selected) {
                          newSelection.add(id);
                        } else {
                          newSelection.remove(id);
                        }
                        widget.onSelectionChanged?.call(newSelection);
                      },
                      detectionErrorMessage: widget.detectionErrorMessages[id],
                      detectionResult: widget.detectionResults[id],
                      isDetecting: widget.currentDetectingModel == id,
                      isPending: widget.pendingModels.contains(id),
                    ),
                ],
              ),
              crossFadeState: _open
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              duration: const Duration(milliseconds: 180),
              sizeCurve: Curves.easeOutCubic,
            ),
          ],
        ),
      ),
    );
  }
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    super.key,
    required this.modelId,
    required this.providerKey,
    this.dragHandle,
    this.isSelectionMode = false,
    this.isSelected = false,
    this.detectionErrorMessage,
    this.onSelectionChanged,
    this.detectionResult,
    this.isDetecting = false,
    this.isPending = false,
  });
  final String modelId;
  final String providerKey;
  final Widget? dragHandle;
  final bool isSelectionMode;
  final bool isSelected;
  final String? detectionErrorMessage;
  final ValueChanged<bool>? onSelectionChanged;
  final bool? detectionResult;
  final bool isDetecting;
  final bool isPending;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final sp = context.watch<SettingsProvider>();
    final cfg = sp.getProviderConfig(providerKey);
    final resolved = ModelSpecResolver.instance.resolve(cfg, modelId);
    final info = resolved.spec;
    final baseId = info.upstreamId;
    final displayName = cfg.isFal
        ? info.displayName
        : resolved.override.displayName ?? baseId;

    return GestureDetector(
      onTap: isSelectionMode
          ? () => onSelectionChanged?.call(!isSelected)
          : cfg.isOAuth
          ? () => showDesktopModelSpecEditDialog(
              context,
              providerKey: providerKey,
              modelKey: modelId,
            )
          : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            if (dragHandle case final handle?) ...[
              handle,
              const SizedBox(width: 6),
            ],
            if (isSelectionMode) ...[
              IosCheckbox(
                value: isSelected,
                onChanged: (value) => onSelectionChanged?.call(value),
                size: 18,
                hitTestSize: 26,
                borderWidth: 1.6,
              ),
              const SizedBox(width: 10),
            ],
            CurrentModelIcon(
              providerKey: providerKey,
              modelId: modelId,
              size: 22,
              iconScale: .62,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    Expanded(
                      child: Text(
                        displayName,
                        style: TextStyle(fontSize: 13.5),
                      ),
                    ),
                    if (!isSelectionMode) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        // Leave room for the full name while capabilities wrap
                        // within the trailing half on narrower panes.
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth / 2,
                        ),
                        child: ModelCapsulesRow.providerList(
                          model: mediaCapsuleModel(cfg, info),
                          mobile: false,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (isDetecting) ...[
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: cs.primary,
                ),
              ),
              const SizedBox(width: 8),
            ] else if (isPending) ...[
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: cs.onSurface.withValues(alpha: 0.3),
                    width: 2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ] else if (detectionResult != null) ...[
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Tooltip(
                  message: detectionResult!
                      ? l10n.providerDetailPageDetectSuccess
                      : (detectionErrorMessage ??
                            l10n.providerDetailPageDetectFailed),
                  child: Icon(
                    detectionResult!
                        ? lucide.Lucide.CheckCircle
                        : lucide.Lucide.XCircle,
                    size: 16,
                    color: detectionResult!
                        ? context.appColors.success
                        : cs.error,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (!isSelectionMode && dragHandle == null)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _IconBtn(
                    key: ValueKey('desktop-provider-model-settings-$modelId'),
                    icon: lucide.Lucide.Settings2,
                    onTap: () async {
                      await showDesktopModelSpecEditDialog(
                        context,
                        providerKey: providerKey,
                        modelKey: modelId,
                      );
                    },
                  ),
                  if (cfg.isOAuth) ...[
                    const SizedBox(width: 4),
                    OAuthModelSwitch(providerId: providerKey, modelId: modelId),
                  ] else ...[
                    const SizedBox(width: 4),
                    _IconBtn(
                      key: ValueKey('desktop-provider-model-remove-$modelId'),
                      icon: lucide.Lucide.Minus,
                      onTap: () async {
                        final sp = context.read<SettingsProvider>();
                        final ap = context.read<AssistantProvider>();
                        final chatService = context.read<ChatService>();
                        // Removing the row also unmounts its BuildContext.
                        final host = Navigator.of(context).context;
                        final old = sp.getProviderConfig(providerKey);
                        final index = old.models.indexOf(modelId);
                        if (index < 0) return;
                        final list = List<String>.from(old.models)
                          ..removeWhere((e) => e == modelId);
                        await sp.setProviderConfig(
                          providerKey,
                          old.copyWith(models: list),
                        );
                        // Clear global and assistant-level model selections that reference the deleted model
                        await sp.clearSelectionsForModel(providerKey, modelId);
                        try {
                          for (final a in ap.assistants) {
                            if (a.chatModelProvider == providerKey &&
                                a.chatModelId == modelId) {
                              await ap.updateAssistant(
                                a.copyWith(clearChatModel: true),
                              );
                            }
                          }
                          // Conversations can pin a model too.
                          await chatService.clearConversationModelOverrides(
                            providerKey: providerKey,
                            modelId: modelId,
                          );
                        } catch (_) {}
                        if (!host.mounted) return;
                        showAppSnackBar(
                          host,
                          message: l10n.providerDetailRemoved(modelId),
                          type: NotificationType.success,
                          duration: const Duration(seconds: 5),
                          actionLabel: l10n.providerDetailPageUndoButton,
                          onAction: () async {
                            final current = sp.providerConfigs[providerKey];
                            if (current == null ||
                                current.models.contains(modelId)) {
                              return;
                            }
                            final restored = [...current.models]
                              ..insert(
                                index.clamp(0, current.models.length),
                                modelId,
                              );
                            await sp.setProviderConfig(
                              providerKey,
                              current.copyWith(models: restored),
                            );
                          },
                        );
                      },
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _CardPress extends StatefulWidget {
  const _CardPress({
    required this.builder,
    this.onTap,
    this.pressedScale = 0.98,
  });
  final Widget Function(bool pressed, Color overlay) builder;
  final VoidCallback? onTap;
  final double pressedScale;
  @override
  State<_CardPress> createState() => _CardPressState();
}

class _CardPressState extends State<_CardPress> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final overlay = _pressed
        ? (Theme.of(
            context,
          ).colorScheme.onSurface.withValues(alpha: isDark ? 0.06 : 0.04))
        : Colors.transparent;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null
          ? null
          : (_) => setState(() => _pressed = true),
      onTapUp: widget.onTap == null
          ? null
          : (_) => setState(() => _pressed = false),
      onTapCancel: widget.onTap == null
          ? null
          : () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: widget.builder(_pressed, overlay),
        ),
      ),
    );
  }
}

// Removed embedded default model pane; now in setting/default_model_pane.dart

// Removed default model prompt dialogs; migrated to setting/default_model_pane.dart

// Removed embedded default model card; now in setting/default_model_pane.dart

// ===== Display Settings Body =====
