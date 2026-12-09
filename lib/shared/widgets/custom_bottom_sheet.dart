import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../icons/lucide_adapter.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_font_weights.dart';
import '../../theme/app_semantic_colors.dart';
import 'ios_tactile.dart';

typedef CustomBottomSheetBuilder =
    Widget Function(BuildContext context, ScrollController scrollController);

const _defaultHeaderPadding = EdgeInsets.fromLTRB(20, 8, 16, 0);

Future<T?> showCustomBottomSheet<T>({
  required BuildContext context,
  required String title,
  required CustomBottomSheetBuilder builder,
  EdgeInsets headerPadding = _defaultHeaderPadding,
  int? count,
  String? closeSemanticLabel,
  double partialHeightFactor = 0.60,
  double expandedHeightFactor = 0.90,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierColor: Colors.transparent,
    barrierDismissible: false,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    transitionDuration: Duration.zero,
    pageBuilder: (dialogContext, _, __) {
      return CustomBottomSheet(
        title: title,
        headerPadding: headerPadding,
        count: count,
        closeSemanticLabel: closeSemanticLabel,
        partialHeightFactor: partialHeightFactor,
        expandedHeightFactor: expandedHeightFactor,
        onDismiss: () => _closeSheetRoute(dialogContext),
        builder: builder,
      );
    },
  );
}

/// Takes the sheet route off the navigator instead of asking through
/// [Navigator.maybePop]. Content is free to install a [PopScope] to steer the
/// system back gesture — the file browser does, to walk up its folder stack —
/// and a refused pop would strand the route with the panel already animated off
/// screen, where its full-screen barrier silently swallows every touch.
void _closeSheetRoute(BuildContext dialogContext) {
  final route = ModalRoute.of(dialogContext);
  if (route == null || !route.isActive) return;
  Navigator.of(dialogContext).removeRoute(route);
}

class CustomBottomSheet extends StatefulWidget {
  const CustomBottomSheet({
    super.key,
    required this.title,
    required this.onDismiss,
    this.headerPadding = _defaultHeaderPadding,
    this.count,
    this.closeSemanticLabel,
    this.child,
    this.builder,
    this.partialHeightFactor = 0.60,
    this.expandedHeightFactor = 0.90,
  }) : assert(
         child != null || builder != null,
         'Either child or builder must be provided',
       );

  static const panelKey = ValueKey('custom_bottom_sheet_panel');
  static const dragHandleKey = ValueKey('custom_bottom_sheet_drag_handle');
  static const closeButtonKey = ValueKey('custom_bottom_sheet_close_button');

  final String title;
  final EdgeInsets headerPadding;
  final int? count;
  final String? closeSemanticLabel;
  final VoidCallback onDismiss;
  final Widget? child;
  final CustomBottomSheetBuilder? builder;
  final double partialHeightFactor;
  final double expandedHeightFactor;

  @override
  State<CustomBottomSheet> createState() => _CustomBottomSheetState();
}

class _CustomBottomSheetState extends State<CustomBottomSheet>
    with SingleTickerProviderStateMixin {
  static const double _minFlingVelocity = 700;
  static const double _closeProgressThreshold = 0.7;

  late final AnimationController _sheetAnimationController;
  final ScrollController _scrollController = ScrollController();
  Animation<double>? _topAnimation;
  VoidCallback? _animationComplete;
  final ValueNotifier<double?> _sheetTop = ValueNotifier<double?>(null);
  double? _lastParentHeight;
  double _handleDragStartTop = 0;
  double _contentDragStartTop = 0;
  int? _contentPointer;
  Offset? _contentPointerStart;
  double? _lastContentPointerY;
  bool? _contentDragIsVertical;
  VelocityTracker? _contentVelocityTracker;
  bool _contentDragChangedSheetTop = false;

  /// Set the moment a close starts. The closing animation owns the sheet from
  /// then on, so every drag handler below stands down: one that stopped the
  /// animation would drop the completion callback that pops the route, leaving
  /// the sheet either stuck on screen with a dead close button or invisible on
  /// top of an app that no longer takes touches.
  bool _dismissScheduled = false;

  @override
  void initState() {
    super.initState();
    _sheetAnimationController = AnimationController(vsync: this)
      ..addListener(() {
        final animation = _topAnimation;
        if (animation == null) return;
        _sheetTop.value = animation.value;
      })
      ..addStatusListener((status) {
        if (status != AnimationStatus.completed) return;
        _topAnimation = null;
        final onComplete = _animationComplete;
        _animationComplete = null;
        onComplete?.call();
      });
  }

  @override
  void dispose() {
    _sheetAnimationController.dispose();
    _scrollController.dispose();
    _sheetTop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final parentHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height;
        final partialExtent = widget.partialHeightFactor;
        final expandedExtent = widget.expandedHeightFactor;
        final expandedTop = parentHeight * (1 - expandedExtent);
        final partialTop = parentHeight * (1 - partialExtent);
        final hiddenTop = parentHeight;
        final expandedHeight = parentHeight * expandedExtent;

        _syncSheetTop(
          parentHeight: parentHeight,
          expandedTop: expandedTop,
          partialTop: partialTop,
          hiddenTop: hiddenTop,
        );

        return Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _dismiss,
                  child: ValueListenableBuilder<double?>(
                    valueListenable: _sheetTop,
                    builder: (context, top, _) {
                      final range = hiddenTop - expandedTop;
                      final progress = range <= 0
                          ? 1.0
                          : ((hiddenTop - (top ?? hiddenTop)) / range)
                                .clamp(0.0, 1.0)
                                .toDouble();
                      return ColoredBox(
                        color: cs.scrim.withValues(alpha: 0.12 * progress),
                      );
                    },
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: expandedTop,
                height: expandedHeight,
                child: ValueListenableBuilder<double?>(
                  valueListenable: _sheetTop,
                  builder: (context, top, child) => Transform.translate(
                    offset: Offset(0, (top ?? hiddenTop) - expandedTop),
                    child: child,
                  ),
                  child: RepaintBoundary(
                    child: _buildPanel(
                      context,
                      surface: context.overlaySurface,
                      handleColor: cs.onSurface,
                      expandedTop: expandedTop,
                      partialTop: partialTop,
                      hiddenTop: hiddenTop,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Builds the sheet panel once per layout pass; the drag/settle animation only
  /// rebuilds the [Transform] wrapper around it.
  Widget _buildPanel(
    BuildContext context, {
    required Color surface,
    required Color handleColor,
    required double expandedTop,
    required double partialTop,
    required double hiddenTop,
  }) {
    return ClipRRect(
      key: CustomBottomSheet.panelKey,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: ColoredBox(
        color: surface,
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragStart: (_) {
                  if (_dismissScheduled) return;
                  _handleDragStartTop = _currentTop(partialTop);
                },
                onVerticalDragUpdate: (details) {
                  if (_dismissScheduled) return;
                  _dragSheetBy(
                    details.delta.dy,
                    expandedTop: expandedTop,
                    hiddenTop: hiddenTop,
                  );
                },
                onVerticalDragEnd: (details) {
                  if (_dismissScheduled) return;
                  _settleDrag(
                    startTop: _handleDragStartTop,
                    currentTop: _currentTop(partialTop),
                    velocityY: details.primaryVelocity ?? 0,
                    expandedTop: expandedTop,
                    partialTop: partialTop,
                    hiddenTop: hiddenTop,
                  );
                },
                onVerticalDragCancel: () {
                  if (_dismissScheduled) return;
                  _animateToTop(partialTop);
                },
                child: _DragHandle(color: handleColor),
              ),
              _SheetHeader(
                title: widget.title,
                padding: widget.headerPadding,
                count: widget.count,
                closeSemanticLabel: widget.closeSemanticLabel,
                onClose: _dismiss,
              ),
              Expanded(
                child: Listener(
                  onPointerDown: (event) =>
                      _startContentDrag(event, partialTop: partialTop),
                  onPointerMove: (event) => _updateContentDrag(
                    event,
                    expandedTop: expandedTop,
                    partialTop: partialTop,
                    hiddenTop: hiddenTop,
                  ),
                  onPointerUp: (event) => _endContentDrag(
                    event,
                    expandedTop: expandedTop,
                    partialTop: partialTop,
                    hiddenTop: hiddenTop,
                  ),
                  onPointerCancel: (event) =>
                      _cancelContentDrag(event.pointer, partialTop: partialTop),
                  child:
                      widget.builder?.call(context, _scrollController) ??
                      SingleChildScrollView(
                        controller: _scrollController,
                        child: widget.child,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _syncSheetTop({
    required double parentHeight,
    required double expandedTop,
    required double partialTop,
    required double hiddenTop,
  }) {
    final previousHeight = _lastParentHeight;
    if (_sheetTop.value == null) {
      _sheetTop.value = hiddenTop;
      _lastParentHeight = parentHeight;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _dismissScheduled) return;
        _animateToTop(partialTop, duration: const Duration(milliseconds: 260));
      });
      return;
    }

    if (previousHeight != null && previousHeight != parentHeight) {
      final previousExpandedTop =
          previousHeight * (1 - widget.expandedHeightFactor);
      final previousHiddenTop = previousHeight;
      final previousRange = previousHiddenTop - previousExpandedTop;
      final progress = previousRange <= 0
          ? 0.0
          : ((previousHiddenTop - _sheetTop.value!) / previousRange).clamp(
              0.0,
              1.0,
            );
      _sheetTop.value = hiddenTop - progress * (hiddenTop - expandedTop);
    }
    _lastParentHeight = parentHeight;
  }

  double _currentTop(double fallback) => _sheetTop.value ?? fallback;

  void _startContentDrag(PointerDownEvent event, {required double partialTop}) {
    if (_dismissScheduled) return;
    if (_contentPointer != null) return;
    _contentPointer = event.pointer;
    _contentPointerStart = event.position;
    _lastContentPointerY = event.position.dy;
    _contentDragIsVertical = null;
    _contentVelocityTracker = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
    _contentDragStartTop = _currentTop(partialTop);
    _contentDragChangedSheetTop = false;
  }

  void _updateContentDrag(
    PointerMoveEvent event, {
    required double expandedTop,
    required double partialTop,
    required double hiddenTop,
  }) {
    if (_dismissScheduled) return;
    if (_contentPointer != event.pointer) return;
    _contentVelocityTracker?.addPosition(event.timeStamp, event.position);
    final lastY = _lastContentPointerY;
    if (lastY == null) return;
    final positionY = event.position.dy;
    final deltaY = positionY - lastY;
    _lastContentPointerY = positionY;
    if (_contentDragIsVertical == false) return;
    if (_contentDragIsVertical == null) {
      final start = _contentPointerStart;
      if (start == null) return;
      final dx = event.position.dx - start.dx;
      final dy = event.position.dy - start.dy;
      if (dx.abs() < kTouchSlop && dy.abs() < kTouchSlop) return;
      _contentDragIsVertical = dy.abs() >= dx.abs();
      if (_contentDragIsVertical == false) return;
    }
    if (deltaY == 0) return;

    final currentTop = _currentTop(partialTop);
    final shouldExpandSheet = deltaY < 0 && currentTop > expandedTop + 0.5;
    final shouldCollapseSheet = deltaY > 0 && _contentScrollIsAtTop();
    if (!shouldExpandSheet && !shouldCollapseSheet) return;

    _contentDragChangedSheetTop = true;
    if (shouldExpandSheet) _restoreScrollToTop();
    _dragSheetBy(deltaY, expandedTop: expandedTop, hiddenTop: hiddenTop);
    _restoreScrollToTopAfterPointerEvent();
  }

  void _endContentDrag(
    PointerUpEvent event, {
    required double expandedTop,
    required double partialTop,
    required double hiddenTop,
  }) {
    if (_dismissScheduled) return;
    if (_contentPointer != event.pointer) return;
    final velocityY =
        _contentVelocityTracker?.getVelocity().pixelsPerSecond.dy ?? 0;
    _contentPointer = null;
    _contentPointerStart = null;
    _lastContentPointerY = null;
    _contentDragIsVertical = null;
    _contentVelocityTracker = null;
    if (!_contentDragChangedSheetTop) return;
    _contentDragChangedSheetTop = false;
    _settleDrag(
      startTop: _contentDragStartTop,
      currentTop: _currentTop(partialTop),
      velocityY: velocityY,
      expandedTop: expandedTop,
      partialTop: partialTop,
      hiddenTop: hiddenTop,
    );
  }

  void _cancelContentDrag(int pointer, {required double partialTop}) {
    if (_dismissScheduled) return;
    if (_contentPointer != pointer) return;
    _contentPointer = null;
    _contentPointerStart = null;
    _lastContentPointerY = null;
    _contentDragIsVertical = null;
    _contentVelocityTracker = null;
    _contentDragChangedSheetTop = false;
    _animateToTop(partialTop);
  }

  bool _contentScrollIsAtTop() {
    if (!_scrollController.hasClients) return true;
    final position = _scrollController.position;
    return position.pixels <= position.minScrollExtent + 1;
  }

  void _restoreScrollToTop() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final top = position.minScrollExtent;
    if ((position.pixels - top).abs() < 0.5) return;
    position.jumpTo(top);
  }

  void _restoreScrollToTopAfterPointerEvent() {
    scheduleMicrotask(() {
      if (!mounted || !_contentDragChangedSheetTop) return;
      _restoreScrollToTop();
    });
  }

  void _dragSheetBy(
    double deltaY, {
    required double expandedTop,
    required double hiddenTop,
  }) {
    final current = _currentTop(hiddenTop);
    final next = (current + deltaY).clamp(expandedTop, hiddenTop).toDouble();
    if ((next - current).abs() < 0.1) return;
    _sheetAnimationController.stop();
    _topAnimation = null;
    _animationComplete = null;
    _sheetTop.value = next;
  }

  void _settleDrag({
    required double startTop,
    required double currentTop,
    required double velocityY,
    required double expandedTop,
    required double partialTop,
    required double hiddenTop,
  }) {
    final dragged = currentTop - startTop;

    if (velocityY <= -_minFlingVelocity || dragged < -0.5) {
      _animateToTop(expandedTop);
      return;
    }

    if (velocityY > _minFlingVelocity || dragged > 0.5) {
      if (_shouldDismissAfterDownDrag(
        currentTop: currentTop,
        velocityY: velocityY,
        partialTop: partialTop,
        hiddenTop: hiddenTop,
      )) {
        _dismiss();
        return;
      }
      _animateToTop(partialTop);
      return;
    }

    _animateToTop(_nearestVisibleTop(currentTop, expandedTop, partialTop));
  }

  bool _shouldDismissAfterDownDrag({
    required double currentTop,
    required double velocityY,
    required double partialTop,
    required double hiddenTop,
  }) {
    if (currentTop <= partialTop) return false;
    if (velocityY > _minFlingVelocity) return true;

    final dismissRange = hiddenTop - partialTop;
    if (dismissRange <= 0) return false;
    final progress = ((hiddenTop - currentTop) / dismissRange)
        .clamp(0.0, 1.0)
        .toDouble();
    return progress < _closeProgressThreshold;
  }

  double _nearestVisibleTop(
    double currentTop,
    double expandedTop,
    double partialTop,
  ) {
    final expandedDistance = (currentTop - expandedTop).abs();
    final partialDistance = (currentTop - partialTop).abs();
    return expandedDistance < partialDistance ? expandedTop : partialTop;
  }

  void _animateToTop(
    double targetTop, {
    Duration duration = const Duration(milliseconds: 220),
    Curve curve = Curves.easeOutCubic,
    VoidCallback? onComplete,
  }) {
    final current = _currentTop(targetTop);
    _sheetAnimationController.stop();
    _animationComplete = null;
    if ((current - targetTop).abs() < 0.5) {
      _sheetTop.value = targetTop;
      onComplete?.call();
      return;
    }
    _topAnimation = Tween<double>(
      begin: current,
      end: targetTop,
    ).animate(CurvedAnimation(parent: _sheetAnimationController, curve: curve));
    _animationComplete = onComplete;
    _sheetAnimationController.duration = duration;
    _sheetAnimationController.forward(from: 0);
  }

  void _dismiss() {
    if (_dismissScheduled) return;
    _dismissScheduled = true;
    final hiddenTop = _lastParentHeight;
    if (hiddenTop == null) {
      widget.onDismiss();
      return;
    }
    _animateToTop(
      hiddenTop,
      duration: const Duration(milliseconds: 220),
      onComplete: widget.onDismiss,
    );
  }
}

class _DragHandle extends StatelessWidget {
  const _DragHandle({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 30,
      child: Center(
        child: Container(
          key: CustomBottomSheet.dragHandleKey,
          width: 32,
          height: 4,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.title,
    required this.padding,
    required this.onClose,
    this.count,
    this.closeSemanticLabel,
  });

  final String title;
  final EdgeInsets padding;
  final int? count;
  final String? closeSemanticLabel;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final titleStyle = TextStyle(
      color: cs.onSurface,
      fontSize: 15,
      fontWeight: AppFontWeights.emphasis,
      height: 1.2,
    );

    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle,
                  ),
                ),
                if (count != null && count! > 1) ...[
                  const SizedBox(width: 4),
                  Text(
                    count!.toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle.copyWith(
                      color: cs.onSurface.withValues(alpha: 0.62),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(
            key: CustomBottomSheet.closeButtonKey,
            width: 24,
            height: 24,
            child: Tooltip(
              message:
                  AppLocalizations.of(context)?.commonClose ??
                  closeSemanticLabel ??
                  MaterialLocalizations.of(context).closeButtonTooltip,
              child: IosIconButton(
                icon: Lucide.X,
                size: 20,
                padding: EdgeInsets.zero,
                color: cs.onSurface.withValues(alpha: 0.62),
                semanticLabel: closeSemanticLabel,
                onTap: onClose,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
