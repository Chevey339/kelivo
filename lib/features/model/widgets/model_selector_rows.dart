part of 'model_select_sheet.dart';

Widget _heart(bool filled, double size, Color color) => filled
    ? SvgPicture.asset(
        'assets/icons/lucide_heart_filled.svg',
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      )
    : Icon(Lucide.Heart, size: size, color: color);

class _ProviderIcon extends StatelessWidget {
  const _ProviderIcon({
    required this.providerKey,
    required this.name,
    this.filled = false,
  });
  final String providerKey, name;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: filled ? context._fill : null,
        borderRadius: BorderRadius.circular(5),
      ),
      child: ProviderAvatar(
        providerKey: providerKey,
        displayName: name,
        size: 18,
        iconScale: filled ? 12 / 18 : 14 / 18,
        framed: false,
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.desktop,
    required this.section,
    required this.folded,
    required this.highlighted,
    required this.sorting,
    required this.onTap,
    this.onSort,
    this.onSettings,
  });
  final bool desktop, folded, highlighted, sorting;
  final _PickerSection section;
  final VoidCallback onTap;
  final VoidCallback? onSort, onSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final name = section.title(l10n);
    final pk = section.providerKey;
    final count = Text(
      '${section.models.length}',
      style: TextStyle(
        fontSize: desktop ? 11 : 11.5,
        height: 1,
        color: desktop ? context._muted : context._faint,
        fontWeight: AppFontWeights.medium,
      ),
    );
    return Semantics(
      button: true,
      expanded: !folded,
      child: IosCardPress(
        key: ValueKey('model-section-${pk ?? 'favorites'}'),
        onTap: onTap,
        baseColor: highlighted ? context._fill : Colors.transparent,
        pressedBlendStrength: desktop ? 0 : null,
        haptics: false,
        borderRadius: BorderRadius.circular(desktop ? 8 : 10),
        padding: EdgeInsets.symmetric(horizontal: desktop ? 8 : 6),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: folded ? -.25 : 0,
                    duration: handoffDuration(context, _foldMilliseconds),
                    curve: handoffCurve,
                    child: Icon(
                      Lucide.ChevronDown,
                      size: 14,
                      color: context._faint,
                    ),
                  ),
                  const SizedBox(width: 7),
                  if (pk == null)
                    _heart(true, 16, cs.primary)
                  else
                    _ProviderIcon(providerKey: pk, name: name, filled: desktop),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: desktop ? 12 : 12.5,
                        color: cs.onSurface,
                        fontWeight: AppFontWeights.semibold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  if (desktop)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      height: 17,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: context._fill,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: count,
                    )
                  else
                    count,
                  const SizedBox(width: 7),
                ],
              ),
            ),
            if (onSort != null)
              IosCardPress(
                onTap: onSort,
                haptics: false,
                baseColor: desktop && sorting
                    ? context._softAccent
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(desktop ? 6 : 8),
                child: Container(
                  height: desktop ? 24 : 40,
                  padding: EdgeInsets.symmetric(horizontal: desktop ? 7 : 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Icon(
                        sorting ? Lucide.Check : LucideIcons.arrowUpDown,
                        size: desktop ? 12 : 13,
                        color: sorting ? cs.primary : context._faint,
                      ),
                      Text(
                        sorting
                            ? l10n.homePageDone
                            : (desktop
                                  ? l10n.modelSelectSheetDragToReorder
                                  : l10n.modelSelectSheetSort),
                        style: TextStyle(
                          fontSize: desktop ? 11 : 11.5,
                          color: sorting ? cs.primary : context._faint,
                          fontWeight: sorting
                              ? AppFontWeights.semibold
                              : AppFontWeights.medium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (pk != null)
              ProviderBalanceBadge(
                providerKey: pk,
                displayName: name,
                color: cs.primary,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: AppFontWeights.semibold,
                ),
              ),
            if (onSettings != null) ...[
              const SizedBox(width: 7),
              IosIconButton(
                icon: Lucide.Settings2,
                size: 14,
                minSize: 26,
                borderRadius: 6,
                padding: EdgeInsets.zero,
                color: context._faint,
                tooltip: l10n.settingsPageTitle,
                onTap: onSettings,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PickerModelTile extends StatefulWidget {
  const _PickerModelTile({
    required this.desktop,
    required this.model,
    required this.query,
    required this.selected,
    required this.highlighted,
    required this.favoriteIndex,
    required this.inFavorites,
    required this.sorting,
    required this.onEdit,
  });
  final bool desktop, selected, highlighted, inFavorites, sorting;
  final String query;
  final _PickerModel model;
  final int? favoriteIndex;
  final VoidCallback onEdit;

  @override
  State<_PickerModelTile> createState() => _PickerModelTileState();
}

class _PickerModelTileState extends State<_PickerModelTile> {
  static const _iconSize = 22.0;
  bool _hovered = false;

  Widget _grip(int index) {
    final desktop = widget.desktop;
    final label = AppLocalizations.of(context)!.modelSelectSheetDragToReorder;
    return ReorderableDragStartListener(
      key: ValueKey('model-grip-${widget.model.key}'),
      index: index,
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: Semantics(
          label: label,
          child: SizedBox(
            width: desktop ? _iconSize : 40,
            height: desktop ? 24 : 40,
            child: Icon(
              Lucide.GripVertical,
              size: desktop ? 13 : 16,
              color: context._faint,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.model;
    final cs = Theme.of(context).colorScheme;
    final desktop = widget.desktop;
    final l10n = AppLocalizations.of(context)!;
    final name = m.spec.displayName;
    final text = _modelName(
      context,
      name,
      widget.inFavorites ? m.providerName : null,
    );
    final selectedFill = cs.primary.withValues(
      alpha: context._dark ? .16 : .11,
    );
    final canPick = !widget.sorting;
    final nameAndCaps = LayoutBuilder(
      builder: (context, bounds) => Row(
        children: [
          Expanded(child: text),
          SizedBox(width: desktop ? 6 : 8),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: bounds.maxWidth * .58),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: ModelCapsulesRow.picker(model: m.spec, mobile: !desktop),
            ),
          ),
        ],
      ),
    );
    final modelIcon = CurrentModelIcon(
      providerKey: m.providerKey,
      modelId: m.id,
      size: _iconSize,
      iconScale: 16 / _iconSize,
      withBackground: false,
    );
    final row = IosCardPress(
      onTap: canPick
          ? () => Navigator.of(context).pop(ModelSelection(m.providerKey, m.id))
          : null,
      onLongPress: !desktop && canPick ? widget.onEdit : null,
      baseColor: widget.selected
          ? selectedFill
          : widget.highlighted
          ? context._fill
          : Colors.transparent,
      pressedBlendStrength: desktop ? 0 : (context._dark ? .10 : .08),
      borderRadius: BorderRadius.circular(desktop ? 10 : 12),
      padding: EdgeInsetsDirectional.only(
        start: desktop ? 10 : 8,
        end: desktop ? 6 : 2,
      ),
      child: Row(
        children: [
          if (widget.favoriteIndex case final int index when desktop)
            IndexedStack(
              alignment: Alignment.center,
              index: _hovered || widget.sorting ? 1 : 0,
              children: [
                modelIcon,
                Opacity(opacity: .85, child: _grip(index)),
              ],
            )
          else
            modelIcon,
          SizedBox(width: desktop ? 6 : 8),
          Expanded(
            child: desktop && widget.sorting && widget.favoriteIndex != null
                ? ReorderableDragStartListener(
                    index: widget.favoriteIndex!,
                    child: nameAndCaps,
                  )
                : nameAndCaps,
          ),
          SizedBox(width: desktop ? 8 : 4),
          if (!desktop && widget.sorting && widget.favoriteIndex != null)
            _grip(widget.favoriteIndex!)
          else
            Semantics(
              toggled: m.pinned,
              child: IosIconButton(
                key: ValueKey(
                  '${desktop ? 'desktop' : 'mobile'}-model-favorite-${m.key}',
                ),
                builder: (color) => _heart(m.pinned, desktop ? 14 : 15, color),
                minSize: desktop ? 26 : 40,
                borderRadius: desktop ? 7 : 10,
                color: m.pinned ? cs.primary : context._faint,
                tooltip: l10n.modelSelectSheetFavoriteTooltip,
                padding: EdgeInsets.zero,
                onTap: () => context.read<SettingsProvider>().togglePinModel(
                  m.providerKey,
                  m.id,
                ),
              ),
            ),
        ],
      ),
    );
    return Semantics(
      selected: widget.selected,
      button: true,
      child: desktop
          ? MouseRegion(
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: GestureDetector(onSecondaryTap: widget.onEdit, child: row),
            )
          : row,
    );
  }

  Widget _modelName(BuildContext context, String name, String? provider) {
    final cs = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontSize: widget.desktop ? 13 : 13.5,
      height: 1.33,
      fontWeight: widget.selected
          ? AppFontWeights.semibold
          : AppFontWeights.medium,
      color: widget.selected ? cs.primary : cs.onSurface,
    );
    final query = widget.query;
    final match = query.isEmpty
        ? null
        : RegExp(
            RegExp.escape(query),
            caseSensitive: false,
            unicode: true,
          ).firstMatch(name);
    if (provider == null && match == null) {
      return Text(
        name,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          if (match == null)
            TextSpan(text: name)
          else ...[
            TextSpan(text: name.substring(0, match.start)),
            TextSpan(
              text: name.substring(match.start, match.end),
              style: TextStyle(
                backgroundColor: context.appColors.searchHighlight,
              ),
            ),
            TextSpan(text: name.substring(match.end)),
          ],
          if (provider != null)
            TextSpan(
              text: ' | $provider',
              style: TextStyle(
                fontSize: 11,
                color: context._faint,
                fontWeight: AppFontWeights.regular,
              ),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _InheritButton extends StatelessWidget {
  const _InheritButton({
    required this.desktop,
    required this.label,
    this.model,
  });
  final bool desktop;
  final String label;
  final String? model;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IosCardPress(
      onTap: () => Navigator.of(context).pop(const ModelSelection.inherit()),
      baseColor: context._softAccent,
      borderRadius: BorderRadius.circular(desktop ? 10 : 14),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: desktop ? 34 : 40),
        child: Row(
          spacing: 8,
          children: [
            Icon(Lucide.RotateCcw, size: desktop ? 14 : 15, color: cs.primary),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: desktop ? 12 : 13,
                  color: cs.primary,
                  fontWeight: AppFontWeights.semibold,
                ),
              ),
            ),
            if (model case final name?)
              Expanded(
                child: Text(
                  desktop
                      ? AppLocalizations.of(
                          context,
                        )!.modelSelectSheetAssistantModel(name)
                      : name,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: desktop ? 12 : 11,
                    color: context._muted,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyResults extends StatelessWidget {
  const _EmptyResults({required this.onReset});
  final VoidCallback? onReset;
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: context._fill,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Lucide.SearchX, size: 22, color: context._faint),
            ),
            Text(
              onReset == null
                  ? l10n.creationNoSelectableModels
                  : l10n.modelSelectSheetNoMatches,
              style: TextStyle(
                fontSize: 14,
                fontWeight: AppFontWeights.semibold,
              ),
            ),
            if (onReset != null) ...[
              Text(
                l10n.modelSelectSheetNoMatchesHint,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: context._muted),
              ),
              IosCardPress(
                onTap: onReset,
                baseColor: context._softAccent,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(
                    height: 40,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        Icon(Lucide.RotateCcw, size: 14, color: cs.primary),
                        Text(
                          l10n.modelSelectSheetResetFilters,
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.primary,
                            fontWeight: AppFontWeights.semibold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
