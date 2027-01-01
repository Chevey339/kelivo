part of 'model_select_sheet.dart';

extension _PickerColors on BuildContext {
  // The approved neutral panel sits above the chat background. A custom or
  // layered theme already supplies its own overlay surface.
  Color get _panelSurface {
    final surface = overlaySurface;
    final neutral = ThemePalettes.defaultPalette;
    if (surface == neutral.light.surface) return Colors.white;
    if (surface == neutral.dark.surface) return const Color(0xFF1E1E20);
    return surface;
  }

  bool get _dark => Theme.of(this).brightness == Brightness.dark;
  Color get _fill => Theme.of(
    this,
  ).colorScheme.onSurface.withValues(alpha: _dark ? .07 : .055);
  Color get _strongFill =>
      Theme.of(this).colorScheme.onSurface.withValues(alpha: _dark ? .16 : .12);
  Color get _softAccent =>
      Theme.of(this).colorScheme.primary.withValues(alpha: _dark ? .14 : .10);
  Color get _muted =>
      Theme.of(this).colorScheme.onSurface.withValues(alpha: _dark ? .68 : .64);
  Color get _faint =>
      Theme.of(this).colorScheme.onSurface.withValues(alpha: _dark ? .45 : .44);
}

class _MobilePickerSheet extends StatelessWidget {
  const _MobilePickerSheet({
    required this.toolbar,
    required this.list,
    this.dock,
    this.inherit,
  });
  static const _openingFraction = .85;

  final Widget toolbar, list;
  final Widget? dock, inherit;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      top: false,
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: LayoutBuilder(
          builder: (context, viewport) {
            final available = viewport.maxHeight;
            final minContent =
                170 + 2 * MediaQuery.textScalerOf(context).scale(16);
            final minSize = available > 0
                ? (minContent / available).clamp(.4, .94)
                : .94;
            final compact = minSize >= _openingFraction;
            // The sheet percentage includes its bottom safe area. The drag
            // controller measures only the remaining space below the status bar.
            final initial = compact
                ? .94
                : ((screenHeight * _openingFraction - safeBottom) / available)
                      .clamp(minSize, .94);
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: initial,
              minChildSize: compact ? .94 : minSize,
              maxChildSize: .94,
              shouldCloseOnMinExtent: !compact,
              builder: (context, controller) => LayoutBuilder(
                builder: (context, bounds) {
                  final height = bounds.maxHeight;
                  return Column(
                    children: [
                      ColoredBox(
                        key: const ValueKey('model-selector-header'),
                        color: context._panelSurface,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // The list owns its scroll position. The grip resizes the sheet;
                            // the route handles dismissal above a landscape keyboard.
                            IgnorePointer(
                              ignoring: compact,
                              child: SingleChildScrollView(
                                controller: controller,
                                physics: const AlwaysScrollableScrollPhysics(
                                  parent: ClampingScrollPhysics(),
                                ),
                                child: SizedBox(
                                  height: math.min(height, 20),
                                  width: double.infinity,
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
                              ),
                            ),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: math.max(0, height - 72),
                              ),
                              child: SingleChildScrollView(
                                primary: false,
                                child: Column(
                                  children: [
                                    toolbar,
                                    if (inherit != null)
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          12,
                                          4,
                                          12,
                                          2,
                                        ),
                                        child: inherit,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ColoredBox(
                          key: const ValueKey('model-selector-list'),
                          color: context._panelSurface,
                          child: list,
                        ),
                      ),
                      if (dock != null && height >= minContent + 32)
                        ColoredBox(
                          key: const ValueKey('model-selector-bottom-tabs'),
                          color: context._panelSurface,
                          child: dock!,
                        ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DesktopPickerPanel extends StatelessWidget {
  const _DesktopPickerPanel({
    required this.toolbar,
    required this.list,
    required this.grouped,
  });
  final bool grouped;
  final Widget toolbar, list;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Container(
          width: 600,
          height: 548,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: context._dark ? .62 : .20,
                ),
                blurRadius: context._dark ? 80 : 72,
                offset: Offset(0, context._dark ? 28 : 24),
              ),
              if (!context._dark)
                const BoxShadow(
                  color: Color(0x0F000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
            ],
          ),
          child: Material(
            color: context._panelSurface,
            textStyle: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(letterSpacing: 0),
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: LayoutBuilder(
              builder: (context, bounds) => Column(
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: bounds.maxHeight * .65,
                    ),
                    child: SingleChildScrollView(
                      primary: false,
                      child: toolbar,
                    ),
                  ),
                  Expanded(child: list),
                  if (bounds.maxHeight >= 180)
                    _KeyboardFooter(grouped: grouped),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModelSelectionBar extends StatelessWidget {
  const _ModelSelectionBar({
    required this.title,
    required this.help,
    required this.checked,
    required this.onClear,
  });

  final String title, help;
  final _CheckedModels checked;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        PlatformUtils.isDesktopTarget ? 4 : 0,
        12,
        0,
      ),
      child: CreationLabeledActions(
        label: Row(
          children: [
            Flexible(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: AppFontWeights.semibold,
                ),
              ),
            ),
            TipIcon(message: help),
          ],
        ),
        actions: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            ValueListenableBuilder(
              valueListenable: checked,
              builder: (context, models, _) => IosTextButton(
                label: l.modelSelectSheetClearSelection,
                fontSize: 12.5,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                color: context._muted,
                onPressed: models.isEmpty ? null : onClear,
              ),
            ),
            CreationAction(
              tone: CreationActionTone.primary,
              small: true,
              horizontalPadding: 12,
              hitTestPadding: const EdgeInsets.symmetric(vertical: 8),
              onPressed: () =>
                  Navigator.of(context).pop(checked.value.toList()),
              child: Text(l.homePageDone),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickerToolbar extends StatelessWidget {
  const _PickerToolbar({
    required this.hasKeyGroups,
    required this.desktop,
    required this.search,
    required this.focus,
    required this.filter,
    required this.checked,
    required this.counts,
    required this.onSearch,
    required this.onFilter,
    required this.onClear,
    required this.allFolded,
    required this.onFold,
    required this.grouped,
  });
  final bool desktop, grouped, allFolded, hasKeyGroups;
  final TextEditingController search;
  final FocusNode focus;
  final _ModelFilter filter;
  final _CheckedModels? checked;
  final Map<_ModelFilter, int> counts;
  final ValueChanged<String> onSearch;
  final ValueChanged<_ModelFilter> onFilter;
  final VoidCallback onClear;
  final VoidCallback? onFold;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final radius = desktop ? 10.0 : 12.0;
    final side = desktop ? 36.0 : 40.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        desktop && checked == null ? 12 : 0,
        12,
        desktop ? 6 : 4,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: ListenableBuilder(
                  listenable: focus,
                  builder: (context, _) => AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: side,
                    padding: EdgeInsetsDirectional.only(
                      start: desktop ? 10 : 12,
                      end: desktop ? 6 : 4,
                    ),
                    decoration: BoxDecoration(
                      color: focus.hasFocus
                          ? context._strongFill
                          : context._fill,
                      borderRadius: BorderRadius.circular(radius),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Lucide.Search,
                          size: desktop ? 15 : 16,
                          color: context._faint,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: PlainTextInput(
                            controller: search,
                            focusNode: focus,
                            autofocus: desktop,
                            singleLinePlaceholder: true,
                            placeholder: hasKeyGroups
                                ? l10n.keyGroupSearch
                                : desktop
                                ? l10n.modelSelectSheetDesktopSearchHint
                                : l10n.modelSelectSheetSearchHint,
                            style: TextStyle(fontSize: desktop ? 13 : 14),
                            onChanged: onSearch,
                            textInputAction: TextInputAction.search,
                          ),
                        ),
                        if (search.text.isNotEmpty)
                          IosIconButton(
                            icon: Lucide.X,
                            size: 15,
                            minSize: desktop ? 28 : 40,
                            padding: EdgeInsets.zero,
                            color: context._faint,
                            tooltip: MaterialLocalizations.of(
                              context,
                            ).clearButtonTooltip,
                            onTap: onClear,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (grouped) ...[
                const SizedBox(width: 8),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: allFolded ? context._softAccent : context._fill,
                    borderRadius: BorderRadius.circular(radius),
                  ),
                  child: IosIconButton(
                    icon: allFolded
                        ? Lucide.ChevronsUpDown
                        : Lucide.ChevronsDownUp,
                    size: desktop ? 16 : 17,
                    minSize: side,
                    borderRadius: radius,
                    color: allFolded ? cs.primary : context._muted,
                    enabled: onFold != null,
                    onTap: onFold,
                    tooltip: allFolded
                        ? l10n.modelSelectSheetExpandAll
                        : l10n.modelSelectSheetCollapseAll,
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: desktop ? 8 : 6),
          SizedBox(
            width: double.infinity,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: desktop ? 6 : 5,
                children: [
                  for (final cap in _ModelFilter.values)
                    if (cap == _ModelFilter.selected) ...[
                      if (checked case final selection?)
                        ValueListenableBuilder(
                          valueListenable: selection,
                          builder: (_, models, _) => _FilterChip(
                            desktop: desktop,
                            filter: cap,
                            selected: filter == cap,
                            count: '${models.length}/${selection.limit}',
                            onTap: models.isEmpty && filter != cap
                                ? null
                                : () => onFilter(cap),
                          ),
                        ),
                    ] else
                      _FilterChip(
                        desktop: desktop,
                        filter: cap,
                        selected: filter == cap,
                        count: '${counts[cap]!}',
                        onTap: () => onFilter(cap),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.desktop,
    required this.filter,
    required this.selected,
    required this.count,
    required this.onTap,
  });
  final bool desktop, selected;
  final _ModelFilter filter;
  final String count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = selected ? cs.primary : context._muted;
    final title = filter.label(AppLocalizations.of(context)!);
    final glyph = switch (filter) {
      _ModelFilter.all => null,
      _ModelFilter.selected => Icon(
        LucideIcons.circleCheck,
        size: 12,
        color: color,
      ),
      _ModelFilter.favorites => Icon(Lucide.Heart, size: 12, color: color),
      _ModelFilter.reasoning => SvgPicture.asset(
        'assets/icons/deepthink.svg',
        width: 12,
        height: 12,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      ),
      _ModelFilter.vision => Icon(Lucide.Eye, size: 12, color: color),
      _ModelFilter.tools => Icon(Lucide.Hammer, size: 12, color: color),
    };
    return Semantics(
      selected: selected,
      button: true,
      child: IosCardPress(
        key: ValueKey('model-filter-${filter.name}'),
        focusable: filter == _ModelFilter.selected,
        haptics: false,
        onTap: onTap,
        baseColor: Colors.transparent,
        borderRadius: BorderRadius.circular(desktop ? 7 : 8),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: desktop ? 0 : 6),
          child: Container(
            height: desktop ? 26 : 28,
            padding: EdgeInsets.symmetric(horizontal: desktop ? 10 : 8),
            decoration: BoxDecoration(
              color: selected ? context._softAccent : null,
              borderRadius: BorderRadius.circular(desktop ? 7 : 8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: desktop ? 5 : 4,
              children: [
                if (glyph != null) glyph,
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    color: color,
                    fontWeight: selected
                        ? AppFontWeights.semibold
                        : AppFontWeights.medium,
                  ),
                ),
                Text(
                  count,
                  style: TextStyle(
                    fontSize: desktop ? 12 : 11,
                    color: color.withValues(alpha: color.a * .7),
                    fontFeatures: const [FontFeature.tabularFigures()],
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

class _KeyboardFooter extends StatelessWidget {
  const _KeyboardFooter({required this.grouped});
  final bool grouped;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SizedBox(
      height: 38,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                KeyboardShortcutHint(const [
                  Lucide.ArrowUp,
                  Lucide.ArrowDown,
                ], l10n.modelSelectSheetKeyMove),
                KeyboardShortcutHint(const [
                  Lucide.CornerDownLeft,
                ], l10n.conversationSearchKeySelect),
                if (grouped)
                  KeyboardShortcutHint(const [
                    Lucide.ArrowLeft,
                    Lucide.ArrowRight,
                  ], l10n.modelSelectSheetKeyFold),
                KeyboardShortcutHint([
                  l10n.modelSelectSheetRightClick,
                ], l10n.modelSelectSheetEditParameters),
                KeyboardShortcutHint(const [
                  'Esc',
                ], l10n.conversationSearchKeyClose),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProviderDock extends StatefulWidget {
  const _ProviderDock({
    super.key,
    required this.providers,
    required this.selected,
    required this.onJump,
    required this.onSettings,
  });
  final Map<String, String> providers;
  final String? selected;
  final ValueChanged<String> onJump, onSettings;

  @override
  State<_ProviderDock> createState() => _ProviderDockState();
}

class _ProviderDockState extends State<_ProviderDock> {
  final _scroll = ScrollController();
  final _keys = <String, GlobalKey>{};
  String? _active;

  void showProvider(String? key) {
    if (!mounted ||
        key == null ||
        !widget.providers.containsKey(key) ||
        _active == key) {
      return;
    }
    setState(() => _active = key);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _keys[key]?.currentContext?.findRenderObject();
      if (!mounted ||
          !_scroll.hasClients ||
          target == null ||
          !target.attached) {
        return;
      }
      final position = _scroll.position;
      final viewport = RenderAbstractViewport.of(target);
      final start = viewport.getOffsetToReveal(target, 0).offset - 12;
      final end = viewport.getOffsetToReveal(target, 1).offset + 22;
      final offset = position.pixels
          .clamp(math.min(start, end), math.max(start, end))
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble();
      if ((offset - position.pixels).abs() > .5) {
        _scroll.animateTo(
          offset,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = widget.providers.containsKey(_active)
        ? _active
        : widget.providers.containsKey(widget.selected)
        ? widget.selected
        : widget.providers.keys.firstOrNull;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => LinearGradient(
        colors: const [Colors.white, Colors.transparent],
        stops: [(1 - 22 / rect.width).clamp(0.0, 1.0), 1],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ).createShader(rect),
      child: SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 2, 20, 4),
        child: Row(
          spacing: 6,
          children: [
            for (final entry in widget.providers.entries)
              SizedBox(
                key: _keys.putIfAbsent(entry.key, GlobalKey.new),
                child: Semantics(
                  key: ValueKey('model-selector-provider-tab-${entry.key}'),
                  button: true,
                  selected: entry.key == active,
                  child: IosCardPress(
                    baseColor: Colors.transparent,
                    onTap: () {
                      showProvider(entry.key);
                      widget.onJump(entry.key);
                    },
                    onLongPress: () => widget.onSettings(entry.key),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Container(
                        height: 32,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: entry.key == active
                              ? context._softAccent
                              : context._fill,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          spacing: 6,
                          children: [
                            _ProviderIcon(
                              providerKey: entry.key,
                              name: entry.value,
                            ),
                            Text(
                              entry.value,
                              style: TextStyle(
                                fontSize: 12,
                                color: entry.key == active
                                    ? cs.primary
                                    : cs.onSurface,
                                fontWeight: entry.key == active
                                    ? AppFontWeights.semibold
                                    : AppFontWeights.medium,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
