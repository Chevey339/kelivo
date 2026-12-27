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
    this.onLongPress,
    this.onSort,
    this.onSettings,
  });
  final bool desktop, folded, highlighted, sorting;
  final _PickerSection section;
  final VoidCallback onTap;
  final VoidCallback? onLongPress, onSort, onSettings;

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
        onLongPress: onLongPress,
        baseColor: highlighted ? context._fill : Colors.transparent,
        pressedBlendStrength: desktop ? 0 : null,
        haptics: false,
        borderRadius: BorderRadius.circular(desktop ? 8 : 10),
        padding: EdgeInsets.symmetric(horizontal: desktop ? 8 : 6),
        child: LayoutBuilder(
          builder: (context, box) => Row(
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
                      _ProviderIcon(
                        providerKey: pk,
                        name: name,
                        filled: desktop,
                      ),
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
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .44),
                  child: ProviderBalanceBadge(
                    providerKey: pk,
                    displayName: name,
                    color: cs.primary,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: AppFontWeights.semibold,
                    ),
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
      ),
    );
  }
}

// The name and the badges share the space between the avatar and the action.
// Use the same dimensions to lay out a visible row and to locate offscreen rows.
enum _PickerRowLayout {
  mobile(
    start: 8,
    end: 2,
    gap: 8,
    actionGap: 4,
    actionSize: 40,
    minHeight: 48,
    fontSize: 13.5,
  ),
  desktop(
    start: 10,
    end: 6,
    gap: 6,
    actionGap: 8,
    actionSize: 26,
    minHeight: 38,
    fontSize: 13,
  );

  const _PickerRowLayout({
    required this.start,
    required this.end,
    required this.gap,
    required this.actionGap,
    required this.actionSize,
    required this.minHeight,
    required this.fontSize,
  });
  final double start, end, gap, actionGap, actionSize, minHeight, fontSize;
  static const iconSize = 22.0;
  static const verticalPadding = 4.0;
  static const twoLineVerticalPadding = 7.0;
  static const twoLineSubGap = 5.0;
  static const twoLineMinHeight = 56.0;
  double maxBadgeWidth(double middle) => middle * .58;

  double middleWidth(double width) => math.max(
    0.0,
    width - start - end - iconSize - gap - actionGap - actionSize,
  );

  double nameWidth(double width, double badges) {
    final middle = middleWidth(width);
    return math.max(
      0.0,
      middle - gap - math.min(maxBadgeWidth(middle), badges),
    );
  }

  TextSpan nameSpan(
    BuildContext context,
    _PickerModel model, {
    required bool selected,
    required bool favorite,
    bool twoLine = false,
    RegExp? pattern,
  }) {
    final cs = Theme.of(context).colorScheme;
    final name = model.spec.displayName;
    final style = _pickerTextStyle(
      context,
      TextStyle(
        fontSize: fontSize,
        height: 1.33,
        fontWeight: selected ? AppFontWeights.semibold : AppFontWeights.medium,
        color: selected ? cs.primary : cs.onSurface,
      ),
    );
    final match = pattern?.firstMatch(name);
    return TextSpan(
      text: match == null ? name : name.substring(0, match.start),
      style: style,
      children: [
        if (match != null) ...[
          TextSpan(
            text: name.substring(match.start, match.end),
            style: TextStyle(
              backgroundColor: context.appColors.searchHighlight,
            ),
          ),
          TextSpan(text: name.substring(match.end)),
        ],
        if (model.suffix(favorite) case final suffix? when !twoLine)
          TextSpan(
            text: ' | $suffix',
            style: TextStyle(
              fontSize: 11,
              color: context._faint,
              fontWeight: MediaQuery.boldTextOf(context)
                  ? FontWeight.bold
                  : AppFontWeights.regular,
            ),
          ),
      ],
    );
  }
}

TextStyle _pickerTextStyle(BuildContext context, TextStyle style) =>
    DefaultTextStyle.of(context).style
        .merge(style)
        .copyWith(
          fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
          height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
          letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
          wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
        );

class _PickerModelTile extends StatefulWidget {
  const _PickerModelTile({
    required this.desktop,
    required this.twoLine,
    required this.model,
    required this.selected,
    required this.multiSelect,
    required this.onPick,
    required this.highlighted,
    required this.favoriteIndex,
    required this.favoriteProviderName,
    required this.name,
    required this.sorting,
    required this.onEdit,
  });
  final bool desktop, twoLine, selected, highlighted, sorting;
  final bool multiSelect;
  final VoidCallback? onPick;
  final TextSpan name;
  final _PickerModel model;
  final int? favoriteIndex;
  final String? favoriteProviderName;
  final VoidCallback onEdit;

  @override
  State<_PickerModelTile> createState() => _PickerModelTileState();
}

class _PickerModelTileState extends State<_PickerModelTile> {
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
            width: desktop ? _PickerRowLayout.iconSize : 40,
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
    final layout = desktop ? _PickerRowLayout.desktop : _PickerRowLayout.mobile;
    final twoLine = !desktop && widget.twoLine;
    final selectedFill = cs.primary.withValues(
      alpha: context._dark ? .16 : .11,
    );
    final canPick = !widget.sorting;
    final Widget nameAndCaps;
    if (twoLine) {
      final caps = ModelCapsulesRow.picker(
        model: m.spec,
        mobile: true,
        wrap: true,
        trailing: widget.favoriteProviderName == null
            ? null
            : Text(
                ModelCapsulesRow.picker(
                      model: m.spec,
                      mobile: true,
                    ).hasPickerBadges
                    ? '· ${widget.favoriteProviderName!}'
                    : widget.favoriteProviderName!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _pickerTextStyle(
                  context,
                  TextStyle(
                    fontSize: 11,
                    height: 1.25,
                    color: context._faint,
                    fontWeight: AppFontWeights.medium,
                  ),
                ),
              ),
      );
      final showSubRow =
          caps.hasPickerBadges || widget.favoriteProviderName != null;
      nameAndCaps = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            widget.name,
            softWrap: true,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (showSubRow) ...[
            const SizedBox(height: _PickerRowLayout.twoLineSubGap),
            caps,
          ],
        ],
      );
    } else {
      final text = Text.rich(
        widget.name,
        softWrap: true,
        overflow: TextOverflow.clip,
      );
      nameAndCaps = LayoutBuilder(
        builder: (context, bounds) => Row(
          children: [
            Expanded(child: text),
            SizedBox(width: layout.gap),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: layout.maxBadgeWidth(bounds.maxWidth),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: ModelCapsulesRow.picker(model: m.spec, mobile: !desktop),
              ),
            ),
          ],
        ),
      );
    }
    final verticalPad = twoLine
        ? _PickerRowLayout.twoLineVerticalPadding
        : _PickerRowLayout.verticalPadding;
    final modelIcon = m.stale
        ? Tooltip(
            message: l10n.contextUsageStateFailedWithPrevious,
            child: Icon(
              LucideIcons.cloudOff,
              size: _PickerRowLayout.iconSize,
              color: context.appColors.warning,
            ),
          )
        : CurrentModelIcon(
            providerKey: m.providerKey,
            modelId: m.id,
            size: _PickerRowLayout.iconSize,
            iconScale: 16 / _PickerRowLayout.iconSize,
            withBackground: false,
          );
    final row = IosCardPress(
      onTap: canPick ? widget.onPick : null,
      onLongPress: !desktop && canPick ? widget.onEdit : null,
      baseColor: widget.selected
          ? selectedFill
          : widget.highlighted
          ? context._fill
          : Colors.transparent,
      pressedBlendStrength: desktop ? 0 : (context._dark ? .10 : .08),
      borderRadius: BorderRadius.circular(desktop ? 10 : 12),
      padding: EdgeInsetsDirectional.fromSTEB(
        layout.start,
        verticalPad,
        layout.end,
        verticalPad,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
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
          SizedBox(width: layout.gap),
          Expanded(
            child: desktop && widget.sorting && widget.favoriteIndex != null
                ? ReorderableDragStartListener(
                    index: widget.favoriteIndex!,
                    child: nameAndCaps,
                  )
                : nameAndCaps,
          ),
          SizedBox(width: layout.actionGap),
          if (!desktop && widget.sorting && widget.favoriteIndex != null)
            _grip(widget.favoriteIndex!)
          else if (widget.multiSelect)
            IosCheckbox(
              value: widget.selected,
              size: desktop ? 17 : 19,
              hitTestSize: layout.actionSize,
              semanticLabel: m.spec.displayName,
              onChanged: widget.onPick == null ? null : (_) => widget.onPick!(),
            )
          else
            Semantics(
              toggled: m.pinned,
              child: IosIconButton(
                key: ValueKey(
                  '${desktop ? 'desktop' : 'mobile'}-model-favorite-${m.key}',
                ),
                builder: (color) => _heart(m.pinned, desktop ? 14 : 15, color),
                minSize: layout.actionSize,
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
    final content = desktop
        ? GestureDetector(onSecondaryTap: widget.onEdit, child: row)
        : row;
    return Semantics(
      selected: widget.selected,
      button: true,
      child: desktop && widget.favoriteIndex != null
          ? MouseRegion(
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: content,
            )
          : content,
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
