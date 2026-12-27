part of 'model_fetch_picker.dart';

// A held key performs one discrete action. Consume repeats before they reach
// the default activation shortcuts on MaterialApp.
const _fetchActionShortcuts = <ShortcutActivator, Intent>{
  SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
      ActivateIntent(),
  SingleActivator(LogicalKeyboardKey.enter): DoNothingIntent(),
  SingleActivator(LogicalKeyboardKey.numpadEnter, includeRepeats: false):
      ActivateIntent(),
  SingleActivator(LogicalKeyboardKey.numpadEnter): DoNothingIntent(),
  SingleActivator(LogicalKeyboardKey.space, includeRepeats: false):
      ActivateIntent(),
  SingleActivator(LogicalKeyboardKey.space): DoNothingIntent(),
};

extension _FetchColors on BuildContext {
  Color get _ink => Theme.of(this).colorScheme.onSurface;
  Color get _accent => Theme.of(this).colorScheme.primary;
  bool get _dark => Theme.of(this).brightness == Brightness.dark;
  Color get _muted => _ink.withValues(alpha: _dark ? .68 : .64);
  Color get _faint => _ink.withValues(alpha: _dark ? .45 : .44);
  Color get _fill => _ink.withValues(alpha: _dark ? .07 : .055);
  Color get _strongFill => _ink.withValues(alpha: _dark ? .16 : .12);
  Color get _accentFill => _accent.withValues(alpha: _dark ? .14 : .10);
}

const _digits = [FontFeature.tabularFigures()];

class _FetchControls extends StatelessWidget {
  const _FetchControls({
    required this.desktop,
    required this.providerKey,
    required this.providerName,
    required this.endpoint,
    required this.search,
    required this.focus,
    required this.filter,
    required this.counts,
    required this.loading,
    required this.onSearch,
    required this.onClear,
    required this.onFilter,
    required this.allFolded,
    required this.onFold,
    required this.onRefresh,
    required this.keyGroups,
  });
  final bool desktop, loading, allFolded;
  final String providerKey, providerName;
  final String? endpoint;
  final TextEditingController search;
  final FocusNode focus;
  final _FetchFilter filter;
  final Map<_FetchFilter, int> counts;
  final ValueChanged<String> onSearch;
  final ValueChanged<_FetchFilter> onFilter;
  final VoidCallback onClear, onRefresh;
  final VoidCallback? onFold;
  final Widget? keyGroups;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final side = desktop ? 38.0 : 40.0;
    final r = desktop ? 11.0 : 12.0;
    final title = Text(
      desktop ? '$providerName · ${l.modelFetchTitle}' : l.modelFetchTitle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 15, fontWeight: AppFontWeights.semibold),
    );
    final detail = desktop ? endpoint : providerName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: desktop
              ? const EdgeInsets.fromLTRB(16, 14, 14, 6)
              : const EdgeInsets.fromLTRB(14, 0, 14, 2),
          child: Row(
            children: [
              ProviderAvatar(
                providerKey: providerKey,
                displayName: providerName,
                framed: false,
                size: 18,
                iconScale: 14 / 18,
              ),
              SizedBox(width: desktop ? 9 : 8),
              Expanded(
                child: Row(
                  children: [
                    Flexible(child: title),
                    if (detail != null && detail.isNotEmpty) ...[
                      SizedBox(width: desktop ? 9 : 8),
                      Flexible(
                        child: Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: desktop ? 11.5 : 12,
                            color: context._faint,
                            fontFamily: desktop ? 'monospace' : null,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IosIconButton(
                icon: LucideIcons.refreshCw,
                tooltip: l.modelFetchRefresh,
                size: desktop ? 15 : 16,
                minSize: desktop ? 32 : 40,
                padding: EdgeInsets.zero,
                borderRadius: desktop ? 9 : 11,
                color: context._muted,
                enabled: !loading,
                onTap: loading ? null : onRefresh,
              ),
              if (desktop) ...[
                const SizedBox(width: 9),
                IosIconButton(
                  icon: LucideIcons.x,
                  size: 17,
                  minSize: 32,
                  borderRadius: 9,
                  padding: EdgeInsets.zero,
                  color: context._muted,
                  tooltip: l.mcpPageClose,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: desktop
              ? const EdgeInsets.fromLTRB(14, 4, 14, 6)
              : const EdgeInsets.fromLTRB(12, 6, 12, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: ListenableBuilder(
                      listenable: focus,
                      builder: (context, _) => AnimatedContainer(
                        duration: handoffDuration(context, 150),
                        height: side,
                        padding: EdgeInsetsDirectional.only(
                          start: desktop ? 11 : 12,
                          end: desktop ? 6 : 4,
                        ),
                        decoration: BoxDecoration(
                          color: desktop && focus.hasFocus
                              ? context._strongFill
                              : context._fill,
                          borderRadius: BorderRadius.circular(r),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.search,
                              size: desktop ? 15 : 16,
                              color: context._faint,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: PlainTextInput(
                                controller: search,
                                focusNode: focus,
                                autofocus: desktop,
                                placeholder: l.modelFetchSearchHint,
                                singleLinePlaceholder: true,
                                style: TextStyle(fontSize: desktop ? 13 : 14),
                                placeholderStyle: TextStyle(
                                  color: context._faint,
                                  fontSize: desktop ? 13 : 14,
                                ),
                                onChanged: onSearch,
                                textInputAction: TextInputAction.search,
                              ),
                            ),
                            if (search.text.isNotEmpty)
                              IosIconButton(
                                icon: LucideIcons.x,
                                size: 15,
                                minSize: desktop ? 28 : 40,
                                padding: EdgeInsets.zero,
                                tooltip: MaterialLocalizations.of(
                                  context,
                                ).clearButtonTooltip,
                                color: context._faint,
                                onTap: onClear,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: allFolded ? context._accentFill : context._fill,
                      borderRadius: BorderRadius.circular(r),
                    ),
                    child: IosIconButton(
                      icon: allFolded
                          ? LucideIcons.chevronsUpDown
                          : LucideIcons.chevronsDownUp,
                      minSize: side,
                      size: desktop ? 16 : 17,
                      padding: EdgeInsets.zero,
                      borderRadius: r,
                      color: allFolded ? context._accent : context._muted,
                      enabled: onFold != null,
                      onTap: onFold,
                      tooltip: allFolded
                          ? l.modelSelectSheetExpandAll
                          : l.modelSelectSheetCollapseAll,
                    ),
                  ),
                ],
              ),
              SizedBox(height: desktop ? 8 : 6),
              _FilterStrip(
                desktop: desktop,
                wrap: desktop,
                children: [
                  for (final f in _FetchFilter.values)
                    _FilterChip(
                      key: ValueKey('fetch-filter-${f.name}'),
                      desktop: desktop,
                      label: f.label(l),
                      count: counts[f],
                      selected: filter == f,
                      onTap: () => onFilter(f),
                      reasoning: f == _FetchFilter.reasoning,
                      icon: switch (f) {
                        _FetchFilter.vision => LucideIcons.eye,
                        _FetchFilter.embedding => LucideIcons.binary,
                        _FetchFilter.image => LucideIcons.image,
                        _FetchFilter.video => LucideIcons.video,
                        _FetchFilter.decision => LucideIcons.gitBranch,
                        _ => null,
                      },
                    ),
                ],
              ),
              if (keyGroups case final groups?) ...[
                if (desktop) const SizedBox(height: 6),
                groups,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.desktop,
    required this.selected,
    required this.label,
    required this.count,
    required this.onTap,
    this.icon,
    this.reasoning = false,
    this.warning = false,
  });

  final bool desktop, selected, reasoning, warning;
  final String label;
  final int? count;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = warning
        ? context._dark
              ? context.appColors.warning
              : context.appColors.onWarningContainer
        : selected
        ? context._accent
        : context._muted;
    return Semantics(
      button: true,
      selected: selected,
      child: IosCardPress(
        haptics: false,
        onTap: onTap,
        baseColor: !selected
            ? Colors.transparent
            : warning
            ? context.appColors.warning.withValues(alpha: .12)
            : context._accentFill,
        borderRadius: BorderRadius.circular(8),
        hitTestPadding: desktop
            ? null
            : const EdgeInsets.symmetric(vertical: 6),
        padding: EdgeInsets.symmetric(horizontal: desktop ? 7 : 9),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              if (warning)
                Icon(
                  LucideIcons.circleAlert,
                  size: 12,
                  color: context.appColors.warning,
                )
              else if (reasoning)
                SvgPicture.asset(
                  'assets/icons/deepthink.svg',
                  width: 12,
                  height: 12,
                  colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                )
              else if (icon != null)
                Icon(icon, size: 12, color: color),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: selected
                      ? AppFontWeights.semibold
                      : AppFontWeights.medium,
                ),
              ),
              if (count != null)
                Text(
                  '$count',
                  style: TextStyle(
                    color: color.withValues(alpha: color.a * .72),
                    fontSize: 11,
                    fontFeatures: _digits,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterStrip extends StatelessWidget {
  const _FilterStrip({
    required this.desktop,
    required this.children,
    this.wrap = false,
  });
  final bool desktop, wrap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final spacing = desktop ? 2.0 : 4.0;
    final strip = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsetsDirectional.only(end: desktop ? 0 : 16),
      child: Row(spacing: spacing, children: children),
    );
    if (desktop) {
      if (!wrap) return strip;
      return LayoutBuilder(
        builder: (context, bounds) =>
            bounds.maxWidth >= 40 * MediaQuery.textScalerOf(context).scale(12)
            ? Wrap(spacing: spacing, runSpacing: 4, children: children)
            : strip,
      );
    }
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => LinearGradient(
        begin: AlignmentDirectional.centerStart,
        end: AlignmentDirectional.centerEnd,
        colors: const [Colors.white, Colors.transparent],
        stops: [(1 - 18 / math.max(1, rect.width)).clamp(0, 1), 1],
      ).createShader(rect, textDirection: Directionality.of(context)),
      child: strip,
    );
  }
}

enum _GroupIssue { noKey, fetch }

class _KeyGroupFilters extends StatelessWidget {
  const _KeyGroupFilters({
    required this.desktop,
    required this.config,
    required this.counts,
    required this.issues,
    required this.selected,
    required this.onSelected,
    required this.onRetry,
  });

  final bool desktop;
  final ProviderConfig config;
  final Map<String, int> counts;
  final Map<String, _GroupIssue> issues;
  final String? selected;
  final ValueChanged<String?> onSelected;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final groups = config.groupsById.values.where((g) => g.enabled);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FilterStrip(
          desktop: desktop,
          children: [
            _FilterChip(
              key: const ValueKey('fetch-keys-all'),
              desktop: desktop,
              label: l.keyGroupAll,
              count: counts.values.fold<int>(0, (sum, count) => sum + count),
              selected: selected == null,
              onTap: () => onSelected(null),
              icon: LucideIcons.keyRound,
            ),
            for (final group in groups)
              _FilterChip(
                key: ValueKey(('fetch-keys', group.id)),
                desktop: desktop,
                label: keyGroupLabel(l, group),
                count: issues.containsKey(group.id)
                    ? null
                    : counts[group.id] ?? 0,
                selected: selected == group.id,
                onTap: () => onSelected(group.id),
                warning: issues.containsKey(group.id),
              ),
          ],
        ),
        for (final group in groups)
          if (issues[group.id] case final issue?
              when selected == null || selected == group.id)
            _notice(context, group.id, keyGroupLabel(l, group), issue),
      ],
    );
  }

  Widget _notice(
    BuildContext context,
    String id,
    String label,
    _GroupIssue issue,
  ) {
    final l = AppLocalizations.of(context)!;
    final warning = context.appColors.warning;
    final missing = issue == _GroupIssue.noKey;
    final count = missing
        ? 0
        : config.models.where((m) => config.modelGroupId(m) == id).length;
    return Container(
      margin: EdgeInsets.only(top: desktop ? 8 : 2, bottom: 2),
      padding: missing
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
          : const EdgeInsetsDirectional.fromSTEB(10, 4, 4, 4),
      constraints: const BoxConstraints(minHeight: 36),
      decoration: BoxDecoration(
        color: warning.withValues(alpha: context._dark ? .09 : .08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        spacing: 8,
        children: [
          Icon(LucideIcons.circleAlert, size: 15, color: warning),
          Expanded(
            child: Text(
              missing
                  ? l.keyGroupUnavailable(label)
                  : [
                      l.keyGroupFetchFailed(label),
                      if (count > 0) l.keyGroupKept(count),
                    ].join(' '),
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: context._ink.withValues(alpha: .8),
              ),
            ),
          ),
          if (!missing)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 112),
              child: IosTextButton(
                label: l.modelFetchRefresh,
                fontSize: 12.5,
                onPressed: onRetry,
              ),
            ),
        ],
      ),
    );
  }
}

class _FetchFooter extends StatelessWidget {
  const _FetchFooter({
    required this.desktop,
    required this.filter,
    required this.filtering,
    required this.total,
    required this.added,
    required this.onSelect,
    required this.onInvert,
  });
  final bool desktop, filtering;
  final _FetchFilter filter;
  final int total, added;
  final VoidCallback onSelect, onInvert;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final summary = filtering
        ? l.modelFetchFilteredSummary(added, total)
        : desktop
        ? l.modelFetchDesktopSummary(added, total)
        : l.modelFetchSummary(added, total);
    final onlyRemove = filter == _FetchFilter.added;
    Widget link(String label, bool primary, VoidCallback tap) => IosCardPress(
      baseColor: Colors.transparent,
      onTap: tap,
      focusable: desktop,
      shortcuts: _fetchActionShortcuts,
      haptics: false,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: desktop ? 30 : 40),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              style: TextStyle(
                fontSize: desktop ? 12.5 : 13,
                color: primary ? context._accent : context._muted,
                fontWeight: primary
                    ? AppFontWeights.semibold
                    : AppFontWeights.medium,
              ),
            ),
          ),
        ),
      ),
    );
    final spans = <InlineSpan>[];
    var end = 0;
    for (final number in RegExp(r'\d+').allMatches(summary)) {
      spans.add(TextSpan(text: summary.substring(end, number.start)));
      spans.add(
        TextSpan(
          text: number.group(0),
          style: TextStyle(
            color: context._muted,
            fontWeight: AppFontWeights.semibold,
          ),
        ),
      );
      end = number.end;
      if (!filtering) break;
    }
    spans.add(TextSpan(text: summary.substring(end)));
    return Padding(
      padding: desktop
          ? const EdgeInsets.fromLTRB(16, 4, 16, 10)
          : const EdgeInsets.fromLTRB(14, 2, 14, 4),
      child: OverflowBar(
        alignment: MainAxisAlignment.spaceBetween,
        overflowAlignment: OverflowBarAlignment.start,
        spacing: 4,
        children: [
          Text.rich(
            TextSpan(children: spans),
            style: TextStyle(
              fontSize: 12,
              color: context._faint,
              fontFeatures: _digits,
            ),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              link(
                onlyRemove
                    ? l.modelFetchRemoveAll
                    : added == total
                    ? l.sideDrawerSelectionDeselectAll
                    : l.mcpAssistantSheetSelectAll,
                !onlyRemove,
                onSelect,
              ),
              if (!onlyRemove) ...[
                Container(
                  width: 3,
                  height: 3,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.appColors.hairlineStrong,
                  ),
                ),
                link(l.modelFetchInvertTooltip, false, onInvert),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _FetchStateView extends StatelessWidget {
  const _FetchStateView({
    required this.action,
    this.error,
    this.filtered = false,
  });
  final String? error;
  final bool filtered;
  final VoidCallback action;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!, cs = Theme.of(context).colorScheme;
    final hasError = error != null;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: hasError
                    ? cs.error.withValues(alpha: context._dark ? .14 : .10)
                    : context._fill,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                hasError ? LucideIcons.circleAlert : LucideIcons.searchX,
                size: 22,
                color: hasError ? cs.error : context._muted,
              ),
            ),
            Text(
              hasError
                  ? l.modelFetchFailed
                  : filtered
                  ? l.modelSelectSheetNoMatches
                  : l.providerDetailPageNoModelsTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: AppFontWeights.semibold,
              ),
            ),
            if (hasError || filtered)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Text(
                  hasError
                      ? l.modelFetchFailureHint
                      : l.modelSelectSheetNoMatchesHint,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 18 / 12.5,
                    color: context._muted,
                  ),
                ),
              ),
            if (error case final detail?)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: context._fill,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Text(
                    detail,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: context._muted,
                    ),
                  ),
                ),
              ),
            const SizedBox.shrink(),
            IosCardPress(
              onTap: action,
              focusable: true,
              shortcuts: _fetchActionShortcuts,
              baseColor: filtered && !hasError
                  ? context._accentFill
                  : cs.primary,
              borderRadius: BorderRadius.circular(11),
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    if (!filtered || hasError)
                      Icon(
                        LucideIcons.refreshCw,
                        size: 14,
                        color: cs.onPrimary,
                      ),
                    Text(
                      filtered && !hasError
                          ? l.modelSelectSheetResetFilters
                          : l.modelFetchRefresh,
                      style: TextStyle(
                        fontSize: 13,
                        color: filtered && !hasError
                            ? cs.primary
                            : cs.onPrimary,
                        fontWeight: AppFontWeights.semibold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
