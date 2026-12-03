part of 'model_select_sheet.dart';

class _PickerList extends StatefulWidget {
  const _PickerList({
    super.key,
    required this.desktop,
    required this.grouped,
    required this.sections,
    required this.folded,
    required this.selected,
    required this.query,
    required this.sorting,
    required this.inherit,
    required this.onToggle,
    required this.onEdit,
    required this.onSort,
    required this.onProviderSettings,
    required this.onVisibleGroup,
    required this.onReset,
  });
  final bool desktop, grouped, sorting;
  final List<_PickerSection> sections;
  final Set<String?> folded;
  final String? selected;
  final String query;
  final Widget? inherit;
  final ValueChanged<String?> onToggle, onVisibleGroup;
  final ValueChanged<_PickerModel> onEdit;
  final VoidCallback onSort;
  final ValueChanged<String> onProviderSettings;
  final VoidCallback? onReset;

  @override
  State<_PickerList> createState() => _PickerListState();
}

class _PickerEntry {
  const _PickerEntry(
    this.section,
    this.model,
    this.top,
    this.extent, {
    this.before = 0,
  });
  final _PickerSection? section; // null is the inherit action.
  final _PickerModel? model; // null inside a section is its heading.
  final double top, extent, before;
  double get bottom => top + extent;
}

class _PickerListState extends State<_PickerList> {
  final _scroll = ScrollController();
  final _highlight = ValueNotifier<int?>(null);
  final _edges = ValueNotifier((top: false, bottom: false));
  final _rows = <_PickerEntry>[];
  final _headers = <String?, int>{};
  int _favStart = 0, _favCount = 0;
  bool _opened = false;
  String? _jumpingTo;
  bool navigating = false;

  void _indexRows() {
    _rows.clear();
    _headers.clear();
    _favStart = _favCount = 0;
    final desktop = widget.desktop;
    final scaledLine = MediaQuery.textScalerOf(context).scale(16) * 1.35;
    final rowHeight = math.max(desktop ? 38.0 : 48.0, scaledLine + 8);
    final headerHeight = math.max(desktop ? 32.0 : 40.0, scaledLine + 4);
    var top = 4.0;
    void add(
      _PickerSection? section,
      _PickerModel? model,
      double height, {
      double before = 0,
    }) {
      final extent = before + height + 2;
      _rows.add(_PickerEntry(section, model, top, extent, before: before));
      top += extent;
    }

    if (widget.inherit != null) add(null, null, math.max(40, scaledLine + 10));
    for (final section in widget.sections) {
      final pk = section.providerKey;
      if (widget.grouped) {
        _headers[pk] = _rows.length;
        add(
          section,
          null,
          headerHeight,
          before: desktop ? 4 : (_rows.isEmpty ? 0 : 6),
        );
        if (widget.folded.contains(pk)) continue;
      }
      if (pk == null) {
        _favStart = _rows.length;
        _favCount = section.models.length;
      }
      for (final model in section.models) {
        add(section, model, rowHeight);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scrolled);
  }

  @override
  void didUpdateWidget(_PickerList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.sections, oldWidget.sections)) {
      _highlight.value = null;
      navigating = false;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _edges.dispose();
    _highlight.dispose();
    super.dispose();
  }

  void _scrolled() {
    if (!_scroll.position.hasContentDimensions) return;
    _updateEdges(_scroll.position);
    if (widget.desktop ||
        !widget.grouped ||
        _rows.isEmpty ||
        _jumpingTo != null) {
      return;
    }
    // Resolve the first visible provider without visiting its model rows.
    final offset =
        _scroll.offset + (_scroll.position.extentBefore > .5 ? 28 : 0) + 6;
    String? current;
    for (final header in _headers.entries) {
      if (_rows[header.value].top > offset) break;
      current = header.key;
    }
    widget.onVisibleGroup(current);
  }

  void _updateEdges(ScrollMetrics metrics) {
    _edges.value = (
      top: metrics.extentBefore > .5,
      bottom: metrics.extentAfter > .5,
    );
  }

  void resetPosition() {
    _jumpingTo = null;
    _opened = true;
    navigating = false;
    _highlight.value = null;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> jumpToGroup(String key) async {
    final index = _headers[key];
    if (index == null || !_scroll.hasClients) return;
    // Keep the tapped dock button active even when a short final section
    // cannot reach the top of the viewport.
    _jumpingTo = key;
    final pos = _scroll.position;
    final target = (_rows[index].top - 28).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    await _moveTo(target);
    if (!mounted || !_scroll.hasClients || _jumpingTo != key) return;
    _jumpingTo = null;
    if ((_scroll.offset - target).abs() < 1) {
      widget.onVisibleGroup(key);
    } else {
      _scrolled();
    }
  }

  Future<void> _moveTo(double target, {bool animate = true}) async {
    final pos = _scroll.position;
    final offset = target.clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if ((offset - pos.pixels).abs() < .5) return;
    if (!animate || MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(offset);
    } else {
      await _scroll.animateTo(
        offset,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _reveal(int index, {bool opening = false}) {
    if (!_scroll.hasClients || !_scroll.position.hasContentDimensions) return;
    final row = _rows[index];
    final pos = _scroll.position;
    final start = pos.pixels;
    final end = start + pos.viewportDimension;
    final topInset = pos.extentBefore > .5 ? 28.0 : 0.0;
    final bottomInset = pos.extentAfter > .5
        ? (widget.desktop && topInset == 0 ? 30.0 : 34.0)
        : 0.0;
    if (row.top + row.before >= start + topInset &&
        row.bottom - 2 <= end - bottomInset) {
      return;
    }
    if (opening) {
      final inset = widget.desktop
          ? (pos.viewportDimension - row.extent) / 2
          : 28.0;
      _moveTo(row.top - inset, animate: false);
    } else {
      _moveTo(
        row.top < start + topInset
            ? row.top - 28
            : row.bottom + 34 - pos.viewportDimension,
      );
    }
  }

  void _openAtSelection() {
    if (_opened || _rows.isEmpty || !_scroll.hasClients) return;
    _opened = true;
    final key = widget.selected;
    if (key == null) return;
    final index = _rows.indexWhere((row) => row.model?.key == key);
    if (index < 0) return;
    _reveal(index, opening: true);
    widget.onVisibleGroup(_rows[index].model!.providerKey);
  }

  bool _navigable(_PickerEntry row) =>
      row.model != null ||
      row.section == null ||
      widget.folded.contains(row.section!.providerKey);

  int? _firstTarget(int delta) {
    if (_rows.isEmpty) return null;
    final first = widget.inherit != null && _rows.length > 1 ? 1 : 0;
    var index = _highlight.value ?? (delta > 0 ? first - 1 : 0);
    for (var i = 0; i < _rows.length; i++) {
      index = (index + delta) % _rows.length;
      if (_navigable(_rows[index])) return index;
    }
    return null;
  }

  void moveHighlight(int delta) {
    final index = _firstTarget(delta);
    if (index == null) return;
    navigating = true;
    _highlight.value = index;
    _reveal(index);
  }

  int? get _target {
    final index = _highlight.value;
    return index != null && index < _rows.length ? index : _firstTarget(1);
  }

  void activateHighlight() {
    final index = _target;
    if (index == null) return;
    final row = _rows[index];
    if (row.section == null) {
      Navigator.of(context).pop(const ModelSelection.inherit());
    } else if (row.model case final model?) {
      Navigator.of(context).pop(ModelSelection(model.providerKey, model.id));
    } else {
      foldHighlight(!widget.folded.contains(row.section!.providerKey));
    }
  }

  void foldHighlight(bool collapse) {
    final index = _target;
    if (index == null || !widget.grouped) return;
    final section = _rows[index].section;
    if (section == null) return;
    final pk = section.providerKey;
    final header = _headers[pk]!;
    navigating = true;
    if (widget.folded.contains(pk) != collapse) widget.onToggle(pk);
    _highlight.value = collapse ? header : header + 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_highlight.value case final int index when mounted) {
        if (index < _rows.length) _reveal(index);
      }
    });
  }

  void _reorder(int oldIndex, int newIndex) {
    final keys = [
      for (final row in _rows.skip(_favStart).take(_favCount)) row.model!.key,
    ];
    final moved = keys.removeAt(oldIndex);
    keys.insert(newIndex, moved);
    context.read<SettingsProvider>().reorderPinnedModels(keys);
    _highlight.value = null;
  }

  Widget _row(BuildContext context, int index) {
    final row = _rows[index];
    final section = row.section;
    return Padding(
      key: ValueKey((section?.providerKey, row.model?.key, section == null)),
      padding: EdgeInsets.only(top: row.before, bottom: 2),
      child: ValueListenableBuilder<int?>(
        valueListenable: _highlight,
        builder: (context, selectedIndex, _) {
          final highlighted = index == selectedIndex;
          if (section == null) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: highlighted ? context._fill : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: widget.inherit,
              ),
            );
          }
          final pk = section.providerKey;
          if (row.model case final model?) {
            return _PickerModelTile(
              desktop: widget.desktop,
              model: model,
              query: widget.query,
              selected: widget.selected == model.key,
              highlighted: highlighted,
              favoriteIndex: pk == null && _favCount > 1 && widget.query.isEmpty
                  ? index - _favStart
                  : null,
              inFavorites: pk == null,
              sorting: widget.sorting && pk == null,
              onHover: () {
                navigating = false;
                _highlight.value = index;
              },
              onEdit: () => widget.onEdit(model),
            );
          }
          return _SectionHeader(
            desktop: widget.desktop,
            section: section,
            folded: widget.folded.contains(pk),
            highlighted: highlighted,
            sorting: widget.sorting,
            onTap: () {
              _highlight.value = null;
              widget.onToggle(pk);
            },
            onSort: pk == null && _favCount > 1 && widget.query.isEmpty
                ? widget.onSort
                : null,
            onSettings: pk != null && widget.desktop
                ? () => widget.onProviderSettings(pk)
                : null,
          );
        },
      ),
    );
  }

  Widget _rowsSliver(int first, int length) => SliverVariedExtentList.builder(
    itemCount: length,
    itemExtentBuilder: (i, _) => i < length ? _rows[first + i].extent : null,
    itemBuilder: (c, i) => _row(c, first + i),
  );

  @override
  Widget build(BuildContext context) {
    _indexRows();
    if (!_opened) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openAtSelection();
      });
    }
    final afterFavorites = _favStart + _favCount;
    final list = NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) {
        if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
          _updateEdges(n.metrics);
        }
        return false;
      },
      child: CustomScrollView(
        key: const ValueKey('model-selector-scroll'),
        controller: _scroll,
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              10,
              4,
              10,
              widget.sections.isEmpty
                  ? 0
                  : widget.desktop
                  ? 14
                  : 16,
            ),
            sliver: SliverMainAxisGroup(
              slivers: [
                if (_favStart > 0) _rowsSliver(0, _favStart),
                if (_favCount > 0)
                  SliverReorderableList(
                    itemCount: _favCount,
                    itemExtent: _rows[_favStart].extent,
                    itemBuilder: (c, i) => _row(c, _favStart + i),
                    onReorderItem: _reorder,
                    proxyDecorator: _dragProxy,
                  ),
                if (afterFavorites < _rows.length)
                  _rowsSliver(afterFavorites, _rows.length - afterFavorites),
                if (widget.sections.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyResults(onReset: widget.onReset),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return ValueListenableBuilder(
      valueListenable: _edges,
      child: list,
      builder: (context, edges, child) => OptionalShaderMask(
        enabled: edges.top || edges.bottom,
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) {
          final h = math.max(1.0, rect.height);
          final bottomFade = widget.desktop && !edges.top ? 30.0 : 34.0;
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
              edges.bottom ? math.max(.5, 1 - bottomFade / h) : 1,
              1,
            ],
          ).createShader(rect);
        },
        child: child,
      ),
    );
  }

  Widget _dragProxy(Widget child, int index, Animation<double> animation) =>
      AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          final t = Curves.easeOut.transform(animation.value);
          return Transform.scale(
            scale: 1 + .015 * t,
            child: Container(
              decoration: BoxDecoration(
                color: context.appColors.surfaceCard,
                borderRadius: BorderRadius.circular(widget.desktop ? 10 : 12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: (context._dark ? .48 : .14) * t,
                    ),
                    blurRadius: 28 * t,
                    offset: Offset(0, 10 * t),
                  ),
                ],
              ),
              child: child,
            ),
          );
        },
      );
}
