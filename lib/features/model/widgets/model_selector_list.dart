part of 'model_select_sheet.dart';

const _foldMilliseconds = 200;

class _PickerList extends StatefulWidget {
  const _PickerList({
    super.key,
    required this.desktop,
    required this.twoLine,
    required this.grouped,
    required this.sections,
    required this.folded,
    required this.selected,
    required this.checked,
    required this.onPick,
    required this.query,
    required this.sorting,
    required this.inherit,
    required this.onToggle,
    required this.onEdit,
    required this.onSort,
    required this.onProviderSettings,
    required this.onVisibleGroup,
    required this.onReset,
    required this.rightRail,
  });
  final bool desktop, twoLine, grouped, sorting, rightRail;
  double get rightInset => rightRail ? 2 : _PickerListState._listSideInset;
  final List<_PickerSection> sections;
  final Set<String?> folded;
  final ModelRoute? selected;
  final _CheckedModels? checked;
  final ValueChanged<_PickerModel> onPick;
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

// Only the old and new rows depend on the part of the highlight that changed.
class _RowHighlight extends InheritedModel<int> {
  const _RowHighlight(this.index, {required super.child});
  final int? index;

  static bool active(BuildContext context, int? index) =>
      index != null &&
      InheritedModel.inheritFrom<_RowHighlight>(
            context,
            aspect: index,
          )?.index ==
          index;

  @override
  bool updateShouldNotify(_RowHighlight oldWidget) => index != oldWidget.index;

  @override
  bool updateShouldNotifyDependent(
    _RowHighlight oldWidget,
    Set<int> dependencies,
  ) => dependencies.contains(index) || dependencies.contains(oldWidget.index);
}

class _PickerListState extends State<_PickerList>
    with SingleTickerProviderStateMixin {
  late final _foldMotion = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: _foldMilliseconds),
  )..addStatusListener(_foldStatus);
  Map<String?, double> _foldStarts = {};
  ({String? key, bool animate})? _pendingJump;
  final _scroll = ScrollController();
  final _highlight = ValueNotifier<int?>(null);
  final _edges = ValueNotifier((top: false, bottom: false));
  final _rows = <_PickerEntry>[];
  final _headers = <String?, int>{};
  static const _listSideInset = 10.0;
  static const _rowGap = 2.0;
  double? _measuredWidth;
  List<_PickerSection>? _measuredSections;
  final _extents =
      <
        ({
          String name,
          String? provider,
          double width,
          bool selected,
          double subHeight,
        }),
        double
      >{};
  final _sectionRows = <_PickerSection, List<({double top, double extent})>>{};
  RegExp? _searchPattern;
  double _minimumExtent = 0;
  bool _opened = false;
  bool _useOpeningSelection = true;
  int? _selectedRow;
  Object? _activeJump;
  bool navigating = false;

  static int _wrapLineCount(
    List<double> widths,
    double maxWidth,
    double spacing,
  ) {
    if (widths.isEmpty) return 0;
    var lines = 1;
    var x = 0.0;
    for (final w in widths) {
      if (x > 0 && x + spacing + w - maxWidth > precisionErrorTolerance) {
        lines++;
        x = w;
      } else {
        x = x == 0 ? w : x + spacing + w;
      }
    }
    return lines;
  }

  // Scroll navigation, folding, and reordering all use these same row sizes.
  // Measuring labels needs no model widgets, including for offscreen groups.
  void _measureModelRows(double width) {
    if (_measuredWidth != width) {
      _extents.clear();
      _measuredWidth = width;
    } else if (identical(_measuredSections, widget.sections)) {
      return;
    }
    _measuredSections = widget.sections;
    _sectionRows.clear();
    final layout = widget.desktop
        ? _PickerRowLayout.desktop
        : _PickerRowLayout.mobile;
    final twoLine = !widget.desktop && widget.twoLine;
    final scaler = MediaQuery.textScalerOf(context);
    final minimum = twoLine
        ? math.max(
            _PickerRowLayout.twoLineMinHeight,
            scaler.scale(16) * 1.35 + 16,
          )
        : math.max(layout.minHeight, scaler.scale(16) * 1.35 + 8);
    _minimumExtent = minimum + _rowGap;
    _searchPattern = widget.query.isEmpty
        ? null
        : RegExp(
            RegExp.escape(widget.query),
            caseSensitive: false,
            unicode: true,
          );
    final defaults = DefaultTextStyle.of(context);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: twoLine ? 2 : null,
      locale: Localizations.maybeLocaleOf(context),
      textHeightBehavior:
          defaults.textHeightBehavior ??
          DefaultTextHeightBehavior.maybeOf(context),
    );
    final countStyle = _pickerTextStyle(
      context,
      ModelCapsulesRow.pickerCountStyle,
    );
    final favProviderStyle = _pickerTextStyle(
      context,
      TextStyle(fontSize: 11, height: 1.25, fontWeight: AppFontWeights.medium),
    );
    final counts = <String, double>{};
    double countWidth(String count) => counts.putIfAbsent(count, () {
      painter.maxLines = 1;
      painter.text = TextSpan(text: count, style: countStyle);
      painter.layout();
      return painter.width;
    });
    final provWidths = <String, double>{};
    double providerWidth(String label) => provWidths.putIfAbsent(label, () {
      painter.maxLines = 1;
      painter.text = TextSpan(text: label, style: favProviderStyle);
      painter.layout();
      return painter.width;
    });
    final badgeLineHeight = math.max(19.0, scaler.scale(11) * 1.25);
    try {
      for (final section in widget.sections) {
        final favorite = section.providerKey == null;
        final rows = _sectionRows[section] = [];
        var top = 0.0;
        for (final model in section.models) {
          final caps = ModelCapsulesRow.picker(
            model: model.spec,
            mobile: !widget.desktop,
          );
          final double textWidth;
          final double subHeight;
          if (twoLine) {
            textWidth = layout.middleWidth(width);
            final itemWidths = caps.pickerItemWidths(countWidth);
            if (favorite) {
              final label = caps.hasPickerBadges
                  ? '· ${model.providerName}'
                  : model.providerName;
              itemWidths.add(math.min(textWidth, providerWidth(label)));
            }
            final lines = _wrapLineCount(itemWidths, textWidth, 3.0);
            subHeight = lines == 0
                ? 0.0
                : lines * badgeLineHeight + (lines - 1) * 3.0;
          } else {
            textWidth = layout.nameWidth(width, caps.pickerWidth(countWidth));
            subHeight = 0.0;
          }
          final selected = model.isSelected(widget.selected);
          // The search highlight only changes paint. These are the inputs that
          // can change wrapping within one width, locale and font configuration.
          final key = (
            name: model.spec.displayName,
            provider: favorite && !twoLine ? model.providerName : null,
            width: textWidth,
            selected: selected,
            subHeight: subHeight,
          );
          final extent = _extents.putIfAbsent(key, () {
            final name = layout.nameSpan(
              context,
              model,
              selected: selected,
              favorite: favorite,
              twoLine: twoLine,
            );
            painter.maxLines = twoLine ? 2 : null;
            painter.text = TextSpan(style: defaults.style, children: [name]);
            painter.layout(maxWidth: textWidth);
            final contentHeight = twoLine
                ? painter.height.ceilToDouble() +
                      (subHeight > 0
                          ? _PickerRowLayout.twoLineSubGap + subHeight
                          : 0.0) +
                      2 * _PickerRowLayout.twoLineVerticalPadding
                : painter.height.ceilToDouble() +
                      2 * _PickerRowLayout.verticalPadding;
            return math.max(minimum, contentHeight) + _rowGap;
          });
          rows.add((top: top, extent: extent));
          top += extent;
        }
      }
    } finally {
      painter.dispose();
    }
  }

  void _clearFontMeasurements() {
    if (mounted) setState(() => _measuredWidth = null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _measuredWidth = null;
  }

  void _indexRows() {
    _rows.clear();
    _headers.clear();
    _selectedRow = null;
    final desktop = widget.desktop;
    final scaledLine = MediaQuery.textScalerOf(context).scale(16) * 1.35;
    final headerHeight = math.max(desktop ? 32.0 : 40.0, scaledLine + 4);
    var top = 4.0;
    void add(
      _PickerSection? section,
      _PickerModel? model,
      double height, {
      double before = 0,
    }) {
      final extent = before + height + _rowGap;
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
      final rows = _sectionRows[section]!;
      for (var i = 0; i < rows.length; i++) {
        final extent = rows[i].extent;
        final model = section.models[i];
        if (_selectedRow == null && model.isSelected(widget.selected)) {
          _selectedRow = _rows.length;
        }
        _rows.add(_PickerEntry(section, model, top, extent));
        top += extent;
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scrolled);
    PaintingBinding.instance.systemFonts.addListener(_clearFontMeasurements);
  }

  @override
  void didUpdateWidget(_PickerList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.desktop != oldWidget.desktop ||
        widget.twoLine != oldWidget.twoLine ||
        widget.rightInset != oldWidget.rightInset) {
      _measuredWidth = null;
    }
    if (widget.selected != oldWidget.selected) _measuredSections = null;
    if (!identical(widget.sections, oldWidget.sections)) {
      _highlight.value = null;
      navigating = false;
      _foldStarts.clear();
      _foldMotion.value = 1;
      // A search can replace the first provider while the scroll offset stays zero.
      if (_opened && !widget.desktop) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scroll.hasClients) _scrolled();
        });
      }
      return;
    }
    if (setEquals(oldWidget.folded, widget.folded)) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _foldStarts.clear();
      _foldMotion.value = 1;
      return;
    }
    // A second click can reverse a group, or toggle another one mid-animation.
    // Start the next transition from each group's current visible fraction.
    final starts = <String?, double>{};
    for (final section in widget.sections) {
      final key = section.providerKey;
      final from = _openFraction(key, oldWidget.folded);
      if (from != (widget.folded.contains(key) ? 0 : 1)) starts[key] = from;
    }
    _foldStarts = starts;
    if (starts.isEmpty) {
      _foldMotion.value = 1;
    } else {
      _foldMotion.forward(from: 0);
    }
  }

  double _openFraction(String? key, Set<String?> folded) {
    final end = folded.contains(key) ? 0.0 : 1.0;
    final start = _foldStarts[key];
    if (start == null || _foldMotion.isCompleted) return end;
    return start + (end - start) * handoffCurve.transform(_foldMotion.value);
  }

  void _foldStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _foldMotion.isAnimating) return;
      final jump = _pendingJump;
      _pendingJump = null;
      if (jump != null) {
        jumpToGroup(jump.key, animate: jump.animate);
      } else if (navigating && _target != null) {
        _reveal(_target!);
      }
    });
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_clearFontMeasurements);
    _foldMotion.dispose();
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
        _activeJump != null) {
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
    _pendingJump = null;
    _activeJump = null;
    _opened = true;
    _useOpeningSelection = false;
    navigating = false;
    _highlight.value = null;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> jumpToGroup(String? key, {bool animate = true}) async {
    if (_foldMotion.isAnimating || _pendingJump != null) {
      _pendingJump = (key: key, animate: animate);
      // Scrubbing needs the final row extents on the next layout, even if
      // the pointer keeps crossing collapsed groups faster than they animate.
      if (!animate && _foldMotion.isAnimating) _foldMotion.value = 1;
      return;
    }
    final index = _headers[key];
    if (index == null || !_scroll.hasClients) return;
    // Keep the tapped dock/rail button active even when a short final section
    // cannot reach the top of the viewport.
    final jump = _activeJump = Object();
    final pos = _scroll.position;
    final target = (_rows[index].top - 28).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    await _moveTo(target, animate: animate);
    if (!mounted || !_scroll.hasClients || _activeJump != jump) {
      return;
    }
    _activeJump = null;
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
    if (_foldMotion.isAnimating) return;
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
        row.bottom - _rowGap <= end - bottomInset) {
      return;
    }
    if (row.extent > pos.viewportDimension - 28 - 34) {
      _moveTo(row.top - 28, animate: !opening);
    } else if (opening) {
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
    final selection = widget.selected;
    if (selection == null) return;
    final index = _selectedRow ?? _headers[selection.providerKey];
    if (index == null) return;
    _reveal(index, opening: true);
    // The rail can select Favorites. The bottom dock only has provider tabs.
    widget.onVisibleGroup(
      widget.rightRail
          ? _rows[index].section?.providerKey
          : selection.providerKey,
    );
  }

  bool _sortingFavorites(_PickerSection section) =>
      widget.sorting && section.providerKey == null;

  bool _navigable(_PickerEntry row) {
    final section = row.section;
    if (section == null) return true;
    return row.model != null
        ? !_sortingFavorites(section)
        : widget.folded.contains(section.providerKey);
  }

  int? get _keyboardAnchor {
    final active = _highlight.value;
    if (active != null && active < _rows.length) return active;
    final selection = widget.selected;
    if (!_useOpeningSelection || selection == null || !_scroll.hasClients) {
      return null;
    }
    final selected = _selectedRow ?? _headers[selection.providerKey];
    if (selected == null || !_scroll.position.hasViewportDimension) return null;
    final row = _rows[selected];
    final pos = _scroll.position;
    if (row.bottom <= pos.pixels ||
        row.top >= pos.pixels + pos.viewportDimension) {
      return null;
    }
    return selected;
  }

  int? _firstTarget(int delta) {
    if (_rows.isEmpty) return null;
    final anchor = _keyboardAnchor;
    var first = widget.inherit != null && _rows.length > 1 ? 1 : 0;
    if (anchor == null &&
        delta > 0 &&
        _scroll.hasClients &&
        _scroll.offset > .5) {
      final visible = _rows.indexWhere(
        (row) => row.bottom > _scroll.offset + 28,
      );
      if (visible >= 0) first = visible;
    }
    var index = anchor ?? (delta > 0 ? first - 1 : 0);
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

  int? get _target => _keyboardAnchor ?? _firstTarget(1);

  void activateHighlight() {
    final index = _target;
    if (index == null) return;
    final row = _rows[index];
    if (row.section == null) {
      Navigator.of(context).pop(const ModelSelection.inherit());
    } else if (row.model case final model?) {
      if (_sortingFavorites(row.section!)) return;
      widget.onPick(model);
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

  void _reorder(_PickerSection section, int oldIndex, int newIndex) {
    final keys = [for (final m in section.models) m.key];
    final moved = keys.removeAt(oldIndex);
    keys.insert(newIndex, moved);
    context.read<SettingsProvider>().reorderPinnedModels(keys);
    _highlight.value = null;
  }

  Widget _row(
    int? index,
    _PickerSection? section,
    _PickerModel? model, {
    double before = 0,
    int? favoriteIndex,
    TextSpan? name,
  }) {
    Widget content = Builder(
      builder: (context) {
        final highlighted =
            widget.desktop && _RowHighlight.active(context, index);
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
        if (model != null) {
          Widget tile({required bool selected, bool enabled = true}) =>
              _PickerModelTile(
                desktop: widget.desktop,
                twoLine: widget.twoLine,
                model: model,
                name: name!,
                selected: selected,
                multiSelect: widget.checked != null,
                onPick: enabled ? () => widget.onPick(model) : null,
                highlighted: highlighted,
                favoriteIndex: favoriteIndex,
                favoriteProviderName: pk == null ? model.providerName : null,
                sorting: _sortingFavorites(section),
                onEdit: () => widget.onEdit(model),
              );
          final checked = widget.checked;
          if (checked == null) {
            return tile(selected: model.isSelected(widget.selected));
          }
          return ValueListenableBuilder(
            valueListenable: checked,
            builder: (_, keys, _) {
              final selected = keys.contains(model.route);
              return tile(
                selected: selected,
                enabled: selected || !checked.full,
              );
            },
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
          onLongPress: !widget.desktop && pk != null
              ? () {
                  Haptics.medium();
                  widget.onProviderSettings(pk);
                }
              : null,
          onSort:
              widget.checked == null &&
                  pk == null &&
                  !widget.folded.contains(pk) &&
                  section.models.length > 1 &&
                  widget.query.isEmpty
              ? widget.onSort
              : null,
          onSettings: pk != null && widget.desktop
              ? () => widget.onProviderSettings(pk)
              : null,
        );
      },
    );
    if (widget.desktop && index != null) {
      content = MouseRegion(
        onEnter: (_) {
          if (!navigating) _highlight.value = index;
        },
        onHover: (_) {
          navigating = false;
          _highlight.value = index;
        },
        onExit: (_) {
          if (!navigating && _highlight.value == index) _highlight.value = null;
        },
        child: content,
      );
    }
    return Padding(
      key: ValueKey((section?.providerKey, model?.key, section == null)),
      padding: EdgeInsets.only(top: before, bottom: _rowGap),
      child: content,
    );
  }

  Widget _sectionSliver(_PickerSection section) {
    final key = section.providerKey;
    final header = _headers[key];
    final start = header == null
        ? (widget.inherit == null ? 0 : 1)
        : header + 1;
    final folded = widget.grouped && widget.folded.contains(key);
    final models = section.models;
    final rows = _sectionRows[section]!;
    final sortable =
        widget.checked == null &&
        key == null &&
        models.length > 1 &&
        widget.query.isEmpty;
    Widget modelRow(BuildContext context, int i) => _row(
      folded ? null : start + i,
      section,
      models[i],
      favoriteIndex: sortable ? i : null,
      name:
          (widget.desktop ? _PickerRowLayout.desktop : _PickerRowLayout.mobile)
              .nameSpan(
                context,
                models[i],
                selected: models[i].isSelected(widget.selected),
                favorite: key == null,
                twoLine: !widget.desktop && widget.twoLine,
                pattern: _searchPattern,
              ),
    );
    Widget modelList(int count, {bool reorder = false}) {
      final last = rows[count - 1];
      final total = last.top + last.extent;
      // A group of short names still gets constant-time scrolling.
      final uniform = total == _minimumExtent * count;
      double? itemExtent(int i, SliverLayoutDimensions _) =>
          i < count ? rows[i].extent : null;
      final Widget list;
      if (reorder) {
        list = SliverReorderableList(
          itemCount: count,
          itemExtent: uniform ? _minimumExtent : null,
          itemExtentBuilder: uniform ? null : itemExtent,
          itemBuilder: modelRow,
          onReorderItem: (from, to) => _reorder(section, from, to),
          proxyDecorator: _dragProxy,
        );
      } else if (uniform) {
        return SliverFixedExtentList.builder(
          itemExtent: _minimumExtent,
          itemCount: count,
          itemBuilder: modelRow,
        );
      } else {
        list = SliverVariedExtentList.builder(
          itemExtentBuilder: itemExtent,
          itemCount: count,
          itemBuilder: modelRow,
        );
      }
      return uniform ? list : _MeasuredModelSliver(extent: total, child: list);
    }

    final body = folded
        ? const SliverToBoxAdapter()
        : modelList(models.length, reorder: sortable);
    return SliverMainAxisGroup(
      key: ValueKey(key),
      slivers: [
        if (header != null)
          SliverToBoxAdapter(
            child: SizedBox(
              height: _rows[header].extent,
              child: _row(header, section, null, before: _rows[header].before),
            ),
          ),
        if (!_foldStarts.containsKey(key) || !_foldMotion.isAnimating)
          body
        else
          AnimatedBuilder(
            animation: _foldMotion,
            child: body,
            builder: (context, child) {
              if (_foldMotion.isCompleted) return child!;
              final openness = _openFraction(key, widget.folded);
              final visible = models.length * openness;
              final whole = visible.floor();
              // Reveal the group as one block. Full rows stay lazy and only its
              // moving edge needs clipping, including for providers with many models.
              return SliverIgnorePointer(
                sliver: SliverOpacity(
                  opacity: openness,
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      if (whole > 0) modelList(whole),
                      if (visible > whole)
                        SliverToBoxAdapter(
                          child: ClipRect(
                            child: Align(
                              alignment: Alignment.topCenter,
                              heightFactor: visible - whole,
                              child: SizedBox(
                                height: rows[whole].extent,
                                child: modelRow(context, whole),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      _measureModelRows(
        math.max(0, bounds.maxWidth - _listSideInset - widget.rightInset),
      );
      return _buildList(context);
    },
  );

  Widget _buildList(BuildContext context) {
    _indexRows();
    if (!_opened) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openAtSelection();
      });
    }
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
            padding: EdgeInsetsDirectional.fromSTEB(
              _listSideInset,
              4,
              widget.rightInset,
              widget.sections.isEmpty
                  ? 0
                  : widget.desktop
                  ? 14
                  : 16,
            ),
            sliver: SliverMainAxisGroup(
              slivers: [
                if (widget.inherit != null)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: _rows.first.extent,
                      child: _row(0, null, null),
                    ),
                  ),
                for (final section in widget.sections) _sectionSliver(section),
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
      child: widget.desktop
          ? ValueListenableBuilder<int?>(
              valueListenable: _highlight,
              child: list,
              builder: (_, index, child) => _RowHighlight(index, child: child!),
            )
          : list,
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

// A lazy sliver normally estimates its unfetched tail from the visible rows.
// Give the viewport the measured total so a long name farther down the list
// is already reachable on the first jump, including in the reorderable group.
class _MeasuredModelSliver extends SingleChildRenderObjectWidget {
  const _MeasuredModelSliver({required this.extent, required super.child});
  final double extent;

  @override
  _RenderMeasuredModelSliver createRenderObject(BuildContext context) =>
      _RenderMeasuredModelSliver(extent);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMeasuredModelSliver renderObject,
  ) {
    renderObject.extent = extent;
  }
}

class _RenderMeasuredModelSliver extends RenderProxySliver {
  _RenderMeasuredModelSliver(this._extent);

  double _extent;
  set extent(double value) {
    if (value == _extent) return;
    _extent = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    super.performLayout();
    final measured = geometry!;
    if (measured.scrollOffsetCorrection == null &&
        measured.scrollExtent != _extent) {
      geometry = measured.copyWith(
        scrollExtent: _extent,
        maxPaintExtent: _extent,
      );
    }
  }
}
