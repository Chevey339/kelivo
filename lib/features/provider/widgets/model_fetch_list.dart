part of 'model_fetch_picker.dart';

class _FetchList extends StatefulWidget {
  const _FetchList({
    super.key,
    required this.desktop,
    required this.config,
    required this.groups,
    required this.groupName,
    required this.addedByGroup,
    required this.added,
    required this.folded,
    required this.query,
    required this.onFold,
    required this.onToggle,
  });
  final bool desktop;
  final ProviderConfig config;
  final Map<String, List<ModelSpec>> groups;
  final String? Function(String)? groupName;
  final Map<String, int> addedByGroup;
  final Set<String> added, folded;
  final String query;
  final ValueChanged<String> onFold;
  final ValueChanged<Iterable<ModelSpec>> onToggle;
  @override
  State<_FetchList> createState() => _FetchListState();
}

class _FetchGroupRange {
  const _FetchGroupRange(this.name, this.models, this.start, this.visible);
  final String name;
  final List<ModelSpec> models;
  final int start;
  final double visible;
  int get end => start + 1 + visible.ceil();
  ModelSpec? modelAt(int index) =>
      index == start ? null : models[index - start - 1];
}

class _FetchListState extends State<_FetchList>
    with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  final _list = ListController();
  final _active = ValueNotifier<String?>(null);
  final _edges = ValueNotifier((top: false, bottom: false));
  final _ranges = <_FetchGroupRange>[];
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: 1,
  );
  Map<String, double> _from = {};
  bool navigating = false;
  RegExp? _pattern;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scrolled);
    _pattern = _queryPattern();
  }

  RegExp? _queryPattern() => widget.query.isEmpty
      ? null
      : RegExp(
          RegExp.escape(widget.query),
          caseSensitive: false,
          unicode: true,
        );

  double _fraction(String name, Set<String> folded) {
    final end = folded.contains(name) ? 0.0 : 1.0, start = _from[name];
    return start == null || _motion.isCompleted
        ? end
        : start + (end - start) * handoffCurve.transform(_motion.value);
  }

  @override
  void didUpdateWidget(_FetchList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) _pattern = _queryPattern();
    if (!oldWidget.folded.containsAll(widget.folded) ||
        !widget.folded.containsAll(oldWidget.folded)) {
      final starts = <String, double>{};
      for (final name in widget.groups.keys) {
        final from = _fraction(name, oldWidget.folded);
        if (from != (widget.folded.contains(name) ? 0 : 1)) starts[name] = from;
      }
      _from = starts;
      if (starts.isEmpty || MediaQuery.disableAnimationsOf(context)) {
        _motion.value = 1;
      } else {
        _motion.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    _scroll.dispose();
    _list.dispose();
    _active.dispose();
    _edges.dispose();
    super.dispose();
  }

  void _updateEdges(ScrollMetrics metrics) {
    _edges.value = (
      top: metrics.extentBefore > .5,
      bottom: metrics.extentAfter > .5,
    );
  }

  void _scrolled() {
    if (_scroll.hasClients && _scroll.position.hasContentDimensions) {
      _updateEdges(_scroll.position);
    }
  }

  void reset() {
    _active.value = null;
    navigating = false;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  _FetchGroupRange _rangeAt(int index) {
    var lo = 0, hi = _ranges.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (index < _ranges[mid].end) {
        hi = mid;
      } else {
        lo = mid + 1;
      }
    }
    return _ranges[lo];
  }

  int? _activeIndex() {
    final id = _active.value;
    if (id == null) return null;
    for (final range in _ranges) {
      final i = range.models.indexWhere((m) => m.id == id);
      if (i >= 0 && i < range.visible.ceil()) return range.start + 1 + i;
    }
    return null;
  }

  int? _next(int delta) {
    if (_ranges.isEmpty) return null;
    final count = _ranges.last.end;
    final first = _list.isAttached ? _list.visibleRange?.$1 ?? 0 : 0;
    var index = _activeIndex() ?? (delta > 0 ? first - 1 : first);
    for (var i = 0; i < count; i++) {
      index = (index + delta) % count;
      if (_rangeAt(index).modelAt(index) != null) return index;
    }
    return null;
  }

  void move(int delta) {
    final index = _next(delta);
    if (index == null) return;
    navigating = true;
    _active.value = _rangeAt(index).modelAt(index)!.id;
    _reveal(index);
  }

  void _reveal(int index) {
    if (!_list.isAttached || !_scroll.hasClients) return;
    final visible = _list.visibleRange;
    if (visible == null || index <= visible.$1 || index >= visible.$2) {
      _list.jumpToItem(
        index: index,
        scrollController: _scroll,
        alignment: visible != null && index <= visible.$1 ? .10 : .90,
      );
    }
  }

  void toggleActive() {
    final index = _activeIndex() ?? _next(1);
    if (index == null) return;
    final model = _rangeAt(index).modelAt(index)!;
    navigating = true;
    _active.value = model.id;
    final following = _next(1);
    final nextId = following == null
        ? null
        : _rangeAt(following).modelAt(following)?.id;
    widget.onToggle([model]);
    // Adding or removing a model may hide it under the active filter.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !navigating ||
          _active.value != model.id ||
          _activeIndex() != null) {
        return;
      }
      _active.value = nextId;
      final next = _activeIndex();
      if (next != null) _reveal(next);
    });
  }

  Widget _row(BuildContext context, int index) {
    final range = _rangeAt(index), model = range.modelAt(index);
    if (model == null) {
      final heading = Padding(
        key: ValueKey(('group', range.name)),
        padding: EdgeInsets.only(top: index == 0 ? 0 : 8, bottom: 2),
        child: _FetchHeading(
          group: range,
          desktop: widget.desktop,
          addedCount: widget.addedByGroup[range.name] ?? 0,
          folded: widget.folded.contains(range.name),
          onFold: () => widget.onFold(range.name),
          onBatch: () => widget.onToggle(range.models),
        ),
      );
      return widget.desktop
          ? MouseRegion(
              onHover: (_) {
                navigating = false;
                _active.value = null;
              },
              child: heading,
            )
          : heading;
    }
    final isAdded = widget.added.contains(model.id);
    final content = _FetchModelContent(
      desktop: widget.desktop,
      model: model,
      groupName: widget.groupName?.call(model.id),
      added: isAdded,
      config: widget.config,
      pattern: _pattern,
    );
    final radius = BorderRadius.circular(widget.desktop ? 11 : 12);
    void toggle() => widget.onToggle([model]);
    Widget tile = ValueListenableBuilder<String?>(
      valueListenable: _active,
      child: content,
      builder: (context, active, child) => Semantics(
        button: true,
        toggled: isAdded,
        child: IosCardPress(
          key: ValueKey('fetch-model-${model.id}'),
          onTap: toggle,
          haptics: false,
          borderRadius: radius,
          pressedBlendStrength: widget.desktop ? 0 : null,
          baseColor: widget.desktop && active == model.id
              ? context._fill
              : Colors.transparent,
          padding: EdgeInsetsDirectional.fromSTEB(
            widget.desktop ? 10 : 8,
            4,
            widget.desktop ? 6 : 4,
            4,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: widget.desktop ? 34 : 40),
            child: Row(
              spacing: 10,
              children: [
                Expanded(child: child!),
                Container(
                  width: widget.desktop ? 28 : 40,
                  height: widget.desktop ? 28 : 40,
                  decoration: BoxDecoration(
                    color: widget.desktop && active == model.id
                        ? context._fill
                        : null,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    isAdded ? LucideIcons.check : LucideIcons.plus,
                    size: 17,
                    color: isAdded
                        ? context._accent
                        : active == model.id
                        ? context._muted
                        : context._faint,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (widget.desktop) {
      tile = MouseRegion(
        onEnter: (_) {
          if (!navigating) _active.value = model.id;
        },
        onHover: (_) {
          navigating = false;
          _active.value = model.id;
        },
        onExit: (_) {
          if (!navigating && _active.value == model.id) _active.value = null;
        },
        child: tile,
      );
    }
    final lastFraction = range.visible - range.visible.floor();
    tile = Padding(padding: const EdgeInsets.only(bottom: 2), child: tile);
    if (index == range.end - 1 && lastFraction > 0) {
      tile = ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: lastFraction,
          child: tile,
        ),
      );
    }
    return KeyedSubtree(key: ValueKey(('model', model.id)), child: tile);
  }

  @override
  Widget build(BuildContext context) {
    final list = AnimatedBuilder(
      animation: _motion,
      builder: (context, _) {
        _ranges.clear();
        var count = 0;
        for (final entry in widget.groups.entries) {
          final range = _FetchGroupRange(
            entry.key,
            entry.value,
            count,
            entry.value.length * _fraction(entry.key, widget.folded),
          );
          _ranges.add(range);
          count = range.end;
        }
        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: SuperListView.builder(
            key: const ValueKey('model-fetch-list'),
            controller: _scroll,
            listController: _list,
            primary: false,
            padding: EdgeInsets.fromLTRB(
              widget.desktop ? 12 : 10,
              4,
              widget.desktop ? 12 : 10,
              16,
            ),
            itemCount: count,
            itemBuilder: _row,
          ),
        );
      },
    );
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        if (n.depth == 0) _updateEdges(n.metrics);
        return false;
      },
      child: ValueListenableBuilder(
        valueListenable: _edges,
        child: list,
        builder: (context, edges, child) => OptionalShaderMask(
          enabled: edges.top || edges.bottom,
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) {
            final h = math.max(1.0, rect.height);
            return LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                edges.top ? Colors.transparent : Colors.white,
                Colors.white,
                Colors.white,
                edges.bottom ? Colors.transparent : Colors.white,
              ],
              stops: [
                0,
                edges.top ? math.min(.5, 28 / h) : 0,
                edges.bottom ? math.max(.5, 1 - 34 / h) : 1,
                1,
              ],
            ).createShader(rect);
          },
          child: child!,
        ),
      ),
    );
  }
}

class _FetchHeading extends StatelessWidget {
  const _FetchHeading({
    required this.group,
    required this.desktop,
    required this.folded,
    required this.addedCount,
    required this.onFold,
    required this.onBatch,
  });
  final _FetchGroupRange group;
  final bool desktop, folded;
  final int addedCount;
  final VoidCallback onFold, onBatch;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final number = addedCount, total = group.models.length;
    final all = number == total;
    final sample = group.models.first;
    final embeddings = group.name == l.providerDetailPageEmbeddingsGroupTitle;
    final icon =
        embeddings || group.name == l.providerDetailPageOtherModelsGroupTitle
        ? Icon(
            embeddings ? LucideIcons.binary : LucideIcons.boxes,
            size: 14,
            color: context._muted,
          )
        : ConfigurableAvatar(
            name: group.name,
            fallbackAsset: BrandAssets.assetForModel(
              sample.upstreamId,
              displayName: sample.displayName,
            ),
            size: 18,
            iconScale: 14 / 18,
            withBackground: false,
          );
    final heading = Semantics(
      button: true,
      expanded: !folded,
      child: IosCardPress(
        key: ValueKey('fetch-group-${group.name}'),
        onTap: onFold,
        pressedBlendStrength: desktop ? 0 : null,
        haptics: false,
        baseColor: Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: desktop ? 36 : 40),
          child: Row(
            spacing: 7,
            children: [
              AnimatedRotation(
                turns: folded ? -.25 : 0,
                duration: handoffDuration(context, 200),
                curve: handoffCurve,
                child: Icon(
                  LucideIcons.chevronDown,
                  size: 14,
                  color: context._faint,
                ),
              ),
              icon,
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: group.name,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: AppFontWeights.semibold,
                          color: context._ink,
                        ),
                      ),
                      const TextSpan(text: '  '),
                      if (number > 0) ...[
                        TextSpan(
                          text: '$number',
                          style: TextStyle(
                            color: context._accent,
                            fontWeight: AppFontWeights.semibold,
                          ),
                        ),
                        const TextSpan(text: ' / '),
                      ],
                      TextSpan(text: '$total'),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: AppFontWeights.medium,
                    color: context._faint,
                    fontFeatures: _digits,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final action = IosCardPress(
      onTap: onBatch,
      focusable: desktop,
      shortcuts: _fetchActionShortcuts,
      haptics: false,
      baseColor: Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        constraints: BoxConstraints(minHeight: desktop ? 26 : 40),
        padding: EdgeInsets.symmetric(horizontal: desktop ? 9 : 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(
              all ? LucideIcons.minus : LucideIcons.plus,
              size: 12,
              color: all ? context._accent : context._faint,
            ),
            Flexible(
              child: Text(
                all
                    ? l.providerDetailPageRemoveGroupTooltip
                    : l.providerDetailPageAddGroupTooltip,
                style: TextStyle(
                  fontSize: 11.5,
                  color: all ? context._accent : context._faint,
                  fontWeight: all
                      ? AppFontWeights.semibold
                      : AppFontWeights.medium,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: LayoutBuilder(
        builder: (context, bounds) => Row(
          spacing: 6,
          children: [
            Expanded(child: heading),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: bounds.maxWidth * .46),
              child: action,
            ),
          ],
        ),
      ),
    );
  }
}

class _FetchModelContent extends StatelessWidget {
  const _FetchModelContent({
    required this.desktop,
    required this.model,
    required this.groupName,
    required this.added,
    required this.config,
    required this.pattern,
  });
  final bool desktop, added;
  final ProviderConfig config;
  final ModelSpec model;
  final String? groupName;
  final RegExp? pattern;

  TextSpan _label(String text, TextStyle style, Color highlight) {
    final match = pattern?.firstMatch(text);
    if (match == null) return TextSpan(text: text, style: style);
    return TextSpan(
      style: style,
      children: [
        TextSpan(text: text.substring(0, match.start)),
        TextSpan(
          text: text.substring(match.start, match.end),
          style: TextStyle(backgroundColor: highlight),
        ),
        TextSpan(text: text.substring(match.end)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!, cs = Theme.of(context).colorScheme;
    final highlight = context.appColors.searchHighlight;
    final name = _label(
      model.displayName,
      TextStyle(
        fontSize: 13.5,
        height: 18 / 13.5,
        fontWeight: added ? AppFontWeights.semibold : AppFontWeights.medium,
        color: added ? context._accent : context._ink,
      ),
      highlight,
    );
    final id = _label(
      model.upstreamId,
      TextStyle(
        fontSize: 11,
        height: 14 / 11,
        color: context._faint,
        fontFamily: 'monospace',
      ),
      highlight,
    );
    final showId = model.upstreamId != model.displayName;
    final details = [
      if (showId) id,
      if (groupName case final label?) ...[
        if (showId) TextSpan(text: desktop ? ' · ' : '  ', style: id.style),
        _label(
          label,
          TextStyle(
            fontSize: 11.5,
            height: 14 / 11.5,
            fontWeight: AppFontWeights.medium,
            color: context._muted,
          ),
          highlight,
        ),
      ],
    ];
    final title = Text.rich(name);
    final subtitle = Text.rich(TextSpan(children: details));
    final text = desktop
        ? Text.rich(
            TextSpan(
              children: [
                name,
                if (details.isNotEmpty) const TextSpan(text: '  '),
                ...details,
              ],
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 1,
            children: [title, if (details.isNotEmpty) subtitle],
          );
    final media = model.type == ModelType.image;
    final caps = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: desktop ? 4 : 3,
      children: [
        if (media || model.isEmbedding)
          Container(
            height: desktop ? 20 : 19,
            padding: EdgeInsets.symmetric(horizontal: desktop ? 6 : 5),
            decoration: BoxDecoration(
              color: media
                  ? cs.tertiary.withValues(alpha: context._dark ? .15 : .12)
                  : context._fill,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 3,
              children: [
                if (media)
                  Icon(LucideIcons.image, size: 12, color: cs.tertiary),
                Text(
                  media
                      ? l.providerDetailPageCapsImage
                      : l.modelDetailSheetEmbeddingType,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1,
                    color: media ? cs.tertiary : context._muted,
                    fontWeight: AppFontWeights.medium,
                  ),
                ),
              ],
            ),
          ),
        if (!media) ModelCapsulesRow.picker(model: model, mobile: !desktop),
      ],
    );
    return Row(
      spacing: 8,
      children: [
        ConfigurableAvatar(
          name: model.id,
          avatar: config.modelAvatar(model.id),
          fallbackAsset: BrandAssets.assetForModel(
            model.upstreamId,
            displayName: model.displayName,
          ),
          size: 22,
          iconScale: 16 / 22,
          withBackground: false,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final badges = FittedBox(fit: BoxFit.scaleDown, child: caps);
              if (box.maxWidth <
                  MediaQuery.textScalerOf(context).scale(13.5) * 15) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [text, badges],
                );
              }
              // Leave the full second line for the API ID and group on phones.
              final fullDetail = !desktop && groupName != null;
              final row = Row(
                spacing: 8,
                children: [
                  Expanded(child: fullDetail ? title : text),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * .52),
                    child: badges,
                  ),
                ],
              );
              if (!fullDetail) return row;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [row, subtitle],
              );
            },
          ),
        ),
      ],
    );
  }
}
