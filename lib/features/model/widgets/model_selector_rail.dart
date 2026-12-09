part of 'model_select_sheet.dart';

class _RailStop {
  const _RailStop({
    required this.providerKey,
    required this.name,
    required this.modelCount,
    required this.folded,
  });

  /// `null` represents the Favorites section at the top of the rail.
  final String? providerKey;
  final String name;
  final int modelCount;
  final bool folded;
}

class _MobileProviderRailBody extends StatefulWidget {
  const _MobileProviderRailBody({
    super.key,
    required this.stops,
    required this.list,
    required this.onJump,
    required this.onOpenProvider,
  });

  final List<_RailStop> stops;
  final Widget list;
  final bool Function(String? key, {required bool isTap}) onJump;
  final ValueChanged<String> onOpenProvider;

  @override
  State<_MobileProviderRailBody> createState() =>
      _MobileProviderRailBodyState();
}

class _MobileProviderRailBodyState extends State<_MobileProviderRailBody>
    with SingleTickerProviderStateMixin {
  static const _railWidth = 34.0;
  static const _itemSize = 28.0;
  static const _itemGap = 3.0;
  static const _itemPitch = _itemSize + _itemGap;
  static const _capsuleVerticalPad = 5.0;
  static const _trackInset = 7.0;

  late final _waveStrength = AnimationController(vsync: this, value: 0);
  final _railScroll = ScrollController();
  final _railEdges = ValueNotifier((top: false, bottom: false));

  late final _active = ValueNotifier<String?>(widget.stops.first.providerKey);
  final _pointerY = ValueNotifier<double?>(null);
  late final _wave = Listenable.merge([_waveStrength, _pointerY]);
  final _preview = ValueNotifier<_RailPreview?>(null);
  bool _pressed = false;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _railScroll.addListener(_updateRailEdges);
  }

  @override
  void didUpdateWidget(_MobileProviderRailBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.stops.any((s) => s.providerKey == _active.value)) {
      _active.value = widget.stops.first.providerKey;
      _preview.value = null;
      _pressed = false;
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _railScroll.dispose();
    _waveStrength.dispose();
    _active.dispose();
    _pointerY.dispose();
    _preview.dispose();
    _railEdges.dispose();
    super.dispose();
  }

  void _animateWaveTo(double target, int milliseconds) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _waveStrength.value = target;
      return;
    }
    _waveStrength.animateTo(
      target,
      duration: Duration(milliseconds: milliseconds),
      curve: Curves.easeOutCubic,
    );
  }

  void _updateRailEdges() {
    if (!_railScroll.hasClients || !_railScroll.position.hasContentDimensions) {
      return;
    }
    final pos = _railScroll.position;
    _railEdges.value = (
      top: pos.extentBefore > .5,
      bottom: pos.extentAfter > .5,
    );
  }

  void showGroup(String? key) {
    if (_pressed || _active.value == key) return;
    final index = widget.stops.indexWhere((stop) => stop.providerKey == key);
    if (index < 0) return;
    _active.value = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _pressed ||
          _active.value != key ||
          !_railScroll.hasClients) {
        return;
      }
      final pos = _railScroll.position;
      if (!pos.hasContentDimensions || pos.maxScrollExtent == 0) return;
      final currentIndex = widget.stops.indexWhere(
        (stop) => stop.providerKey == key,
      );
      if (currentIndex < 0) return;
      final center =
          _capsuleVerticalPad + currentIndex * _itemPitch + _itemSize / 2;
      final target = (center - pos.viewportDimension / 2).clamp(
        0.0,
        pos.maxScrollExtent,
      );
      if (MediaQuery.disableAnimationsOf(context) ||
          (target - pos.pixels).abs() < 1) {
        if (pos.isScrollingNotifier.value || target != pos.pixels) {
          _railScroll.jumpTo(target);
        }
      } else {
        _railScroll.animateTo(
          target,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  double _itemCenter(int i) =>
      _capsuleVerticalPad +
      i * _itemPitch +
      _itemSize / 2 -
      (_railScroll.hasClients ? _railScroll.offset : 0);

  int _hitIndex(double y, double height, {required bool scrub}) {
    final last = widget.stops.length - 1;
    if (scrub &&
        _railScroll.hasClients &&
        _railScroll.position.maxScrollExtent > 0) {
      final ratio = ((y - 18) / math.max(1, height - 36)).clamp(0.0, 1.0);
      final offset = ratio * _railScroll.position.maxScrollExtent;
      if (_railScroll.offset != offset) _railScroll.jumpTo(offset);
      return (ratio * last).round();
    }
    final offset = _railScroll.hasClients ? _railScroll.offset : 0.0;
    return ((y - _capsuleVerticalPad + offset) / _itemPitch).floor().clamp(
      0,
      last,
    );
  }

  void _activate(int i, double y, {required bool isTap}) {
    final stop = widget.stops[i];
    var expanded = false;
    if (isTap || !_pressed || _active.value != stop.providerKey) {
      Haptics.soft();
      expanded = widget.onJump(stop.providerKey, isTap: isTap);
    }
    _pressed = true;
    _active.value = stop.providerKey;
    _showPreview(i, y, expanded: expanded);
  }

  void _showPreview(int i, double y, {bool expanded = false}) {
    _hideTimer?.cancel();
    _pointerY.value = y;
    _preview.value = (
      stop: widget.stops[i],
      index: i,
      expanded: expanded,
      visible: true,
    );
  }

  void _tap(int i, double y) {
    _activate(i, y, isTap: true);
    _release(420);
  }

  void _release(int delay) {
    _pressed = false;
    _animateWaveTo(0, 200);
    _hideTimer?.cancel();
    _hideTimer = Timer(Duration(milliseconds: delay), () {
      final p = _preview.value;
      if (p != null) {
        _preview.value = (
          stop: p.stop,
          index: p.index,
          expanded: p.expanded,
          visible: false,
        );
      }
    });
  }

  Widget _stop(BuildContext context, int index) {
    final stop = widget.stops[index];
    final providerKey = stop.providerKey;
    final VoidCallback? openDetails = providerKey == null
        ? null
        : () {
            Haptics.medium();
            widget.onOpenProvider(providerKey);
          };
    final cs = Theme.of(context).colorScheme;
    final icon = stop.providerKey == null
        ? _heart(true, 15, cs.primary)
        : ProviderAvatar(
            providerKey: stop.providerKey!,
            displayName: stop.name,
            size: 20,
            iconScale: 16 / 20,
            framed: false,
          );
    final button = ValueListenableBuilder(
      valueListenable: _active,
      child: icon,
      builder: (context, key, icon) {
        final selected = key == stop.providerKey;
        return Semantics(
          key: ValueKey(
            'model-selector-rail-stop-${stop.providerKey ?? 'favorites'}',
          ),
          button: true,
          selected: selected,
          label: stop.name,
          excludeSemantics: true,
          onTap: () => _tap(index, _itemCenter(index)),
          onLongPress: openDetails,
          child: AnimatedContainer(
            width: _itemSize,
            height: _itemSize,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: selected ? context._softAccent : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Opacity(opacity: selected ? 1 : .78, child: icon),
                if (stop.folded)
                  PositionedDirectional(
                    end: 2,
                    bottom: 2,
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: cs.onSurface.withValues(alpha: .35),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    final item = Align(
      alignment: Alignment.topCenter,
      child: AnimatedBuilder(
        animation: _wave,
        child: button,
        builder: (context, child) {
          final y = _pointerY.value;
          final d = y == null ? 0.0 : y - _itemCenter(index);
          const sigma = 38.0;
          final w = _waveStrength.value <= .001 || y == null
              ? 0.0
              : math.exp(-(d * d) / (2 * sigma * sigma)) * _waveStrength.value;
          final rtl = Directionality.of(context) == TextDirection.rtl;
          return Transform.translate(
            offset: Offset((rtl ? 4.5 : -4.5) * w, 0),
            child: Transform.scale(scale: 1 + .26 * w, child: child),
          );
        },
      ),
    );
    if (openDetails == null) return item;
    return GestureDetector(
      key: ValueKey(providerKey),
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onLongPress: openDetails,
      child: item,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return LayoutBuilder(
      builder: (context, bounds) {
        final bodyHeight = bounds.maxHeight;
        final natural =
            2 * _capsuleVerticalPad +
            widget.stops.length * _itemPitch -
            _itemGap;
        final height = math.min(
          natural,
          math.max(0.0, bodyHeight - 2 * _trackInset),
        );
        final capsuleTop = (bodyHeight - height) / 2;
        final items = NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            _updateRailEdges();
            return false;
          },
          child: ListView.builder(
            controller: _railScroll,
            primary: false,
            // Let assistive navigation scroll to entries beyond the viewport.
            // Direct touch uses the parent rail's proportional scrub gesture.
            physics: MediaQuery.accessibleNavigationOf(context)
                ? const ClampingScrollPhysics()
                : const NeverScrollableScrollPhysics(),
            clipBehavior: Clip.none,
            padding: const EdgeInsets.only(
              top: _capsuleVerticalPad,
              bottom: _capsuleVerticalPad - _itemGap,
            ),
            itemExtent: _itemPitch,
            itemCount: widget.stops.length,
            itemBuilder: _stop,
          ),
        );
        final faded = ValueListenableBuilder(
          valueListenable: _railEdges,
          child: items,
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
                  edges.top ? math.min(.45, 18 / h) : 0,
                  edges.bottom ? math.max(.55, 1 - 22 / h) : 1,
                  1,
                ],
              ).createShader(rect);
            },
            child: child,
          ),
        );
        void scrub(double y) =>
            _activate(_hitIndex(y, height, scrub: true), y, isTap: false);
        final rail = Semantics(
          key: const ValueKey('model-selector-rail'),
          container: true,
          explicitChildNodes: true,
          label: l10n.modelSelectSheetRailSemanticsLabel,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: (d) {
              _animateWaveTo(.45, 120);
              // Preview until the gesture resolves to a tap, drag or long press.
              final y = d.localPosition.dy;
              _showPreview(_hitIndex(y, height, scrub: false), y);
            },
            onTapUp: (d) {
              final y = d.localPosition.dy;
              _tap(_hitIndex(y, height, scrub: false), y);
            },
            onTapCancel: () => _release(220),
            onVerticalDragStart: (d) {
              _animateWaveTo(1, 150);
              scrub(d.localPosition.dy);
            },
            onVerticalDragUpdate: (d) => scrub(d.localPosition.dy),
            onVerticalDragEnd: (_) => _release(220),
            onVerticalDragCancel: () => _release(220),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, end: 6),
              child: AnimatedBuilder(
                animation: _waveStrength,
                child: faded,
                builder: (context, child) {
                  final base = context._dark ? .042 : .034;
                  final active = context._dark ? .072 : .058;
                  return Container(
                    width: _railWidth,
                    height: height,
                    clipBehavior: height < natural ? Clip.hardEdge : Clip.none,
                    decoration: BoxDecoration(
                      color: cs.onSurface.withValues(
                        alpha: base + (active - base) * _waveStrength.value,
                      ),
                      borderRadius: BorderRadius.circular(_railWidth / 2),
                    ),
                    child: child,
                  );
                },
              ),
            ),
          ),
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              children: [
                Expanded(child: widget.list),
                rail,
              ],
            ),
            ValueListenableBuilder(
              valueListenable: _preview,
              builder: (context, p, _) {
                if (p == null) return const SizedBox.shrink();
                final card = IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: p.visible ? 1 : 0,
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    onEnd: () {
                      if (_preview.value?.visible == false) {
                        _preview.value = null;
                      }
                    },
                    child: AnimatedScale(
                      scale: p.visible ? 1 : .90,
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      child: _RailCalloutCard(
                        stop: p.stop,
                        index: p.index,
                        total: widget.stops.length,
                        autoExpanded: p.expanded,
                      ),
                    ),
                  ),
                );
                return ValueListenableBuilder(
                  valueListenable: _pointerY,
                  child: card,
                  builder: (context, y, child) {
                    final top = (capsuleTop + (y ?? height / 2)).clamp(
                      36.0,
                      math.max(36.0, bodyHeight - 36.0),
                    );
                    return PositionedDirectional(
                      end: _railWidth + 16,
                      top: top - 28,
                      child: child!,
                    );
                  },
                );
              },
            ),
          ],
        );
      },
    );
  }
}

typedef _RailPreview = ({
  _RailStop stop,
  int index,
  bool expanded,
  bool visible,
});

class _RailCalloutCard extends StatelessWidget {
  const _RailCalloutCard({
    required this.stop,
    required this.index,
    required this.total,
    required this.autoExpanded,
  });

  final _RailStop stop;
  final int index;
  final int total;
  final bool autoExpanded;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final dark = context._dark;
    return ConstrainedBox(
      key: const ValueKey('model-selector-rail-callout'),
      constraints: const BoxConstraints(maxWidth: 260),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.appColors.surfaceCard,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .56 : .15),
              blurRadius: dark ? 32 : 28,
              offset: Offset(0, dark ? 12 : 10),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .28 : .06),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 9, 14, 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: context._softAccent,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: stop.providerKey == null
                    ? _heart(true, 16, cs.primary)
                    : ProviderAvatar(
                        providerKey: stop.providerKey!,
                        displayName: stop.name,
                        size: 20,
                        iconScale: 18 / 20,
                        framed: false,
                      ),
              ),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        Flexible(
                          child: Text(
                            stop.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.25,
                              fontWeight: AppFontWeights.semibold,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                        Text(
                          '${index + 1}/$total',
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.2,
                            fontWeight: AppFontWeights.semibold,
                            color: context._faint,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.modelSelectSheetRailModelCount(stop.modelCount),
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.25,
                            color: context._muted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (stop.providerKey != null)
                          ProviderBalanceBadge(
                            providerKey: stop.providerKey!,
                            displayName: stop.name,
                            color: cs.primary,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.25,
                              fontWeight: AppFontWeights.semibold,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        if (autoExpanded)
                          Container(
                            height: 17,
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            decoration: BoxDecoration(
                              color: context._softAccent,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              l10n.modelSelectSheetRailExpandedBadge,
                              style: TextStyle(
                                fontSize: 10.5,
                                height: 1,
                                fontWeight: AppFontWeights.semibold,
                                color: cs.primary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
