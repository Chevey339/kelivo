import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The transform lives only as long as the reader route. Keep small blocks
/// centered and prevent a wide or tall block from panning off the screen.
class MarkdownReaderTransform extends TransformationController {
  static const maxZoom = 3.0;
  double minZoom = 1;
  double _fit = 1;
  Size _viewport = Size.zero;
  Size _content = Size.zero;
  bool _scrollsInternally = false;
  bool _rotated = false;

  double get zoom => value.getMaxScaleOnAxis();
  bool get fitted => (zoom - _fit).abs() < .001;

  @override
  set value(Matrix4 next) {
    final scale = next.getMaxScaleOnAxis();
    double offset(double available, double extent, double proposed) {
      if (_scrollsInternally) return 0;
      final space = available - extent * scale;
      return space >= 0 ? space / 2 : proposed.clamp(space, 0.0);
    }

    final translation = next.getTranslation();
    final x = offset(_viewport.width, _content.width, translation.x);
    final y = offset(_viewport.height, _content.height, translation.y);
    if (x != translation.x || y != translation.y) {
      next = next.clone()..setTranslationRaw(x, y, 0);
    }
    super.value = next;
  }

  void _layout(
    Size viewport,
    Size content,
    bool scrollsInternally, {
    required bool rotated,
    required bool reset,
  }) {
    final wasFitted = fitted;
    final oldWidth = _content.width;
    _rotated = rotated;
    _viewport = rotated ? viewport.flipped : viewport;
    _content = rotated ? content.flipped : content;
    _scrollsInternally = scrollsInternally;
    final byWidth = viewport.width / content.width;
    final byHeight = viewport.height / content.height;
    _fit = math.min(byWidth, math.max(1.0, byHeight)).clamp(minZoom, 1.5);
    if (reset) {
      fitWidth();
      return;
    }
    // A clockwise block grows to the left. Anchor its right edge when
    // paging adds rows, then clamp to the new bounds in either orientation.
    final dx = rotated && !scrollsInternally ? oldWidth - _content.width : 0.0;
    value = value.clone()..translateByDouble(dx, 0, 0, 1);
    if (wasFitted && !fitted) zoomTo(_fit);
  }

  void fitWidth() {
    // In a clockwise quarter turn the first line starts at the right edge.
    final x = _rotated ? _viewport.width - _content.width * _fit : 0.0;
    value = Matrix4.diagonal3Values(_fit, _fit, _fit)
      ..setTranslationRaw(x, 0, 0);
  }

  void step(double delta) {
    final next = zoom + delta;
    zoomTo((zoom - 1) * (next - 1) < 0 ? 1 : (next * 100).round() / 100);
  }

  void zoomTo(double target) {
    final scale = target.clamp(minZoom, maxZoom);
    final center = _viewport.center(Offset.zero);
    final translation = center - toScene(center) * scale;
    value = Matrix4.diagonal3Values(scale, scale, scale)
      ..setTranslationRaw(translation.dx, translation.dy, 0);
  }
}

/// Measure the laid-out block instead of painting another copy of the source.
/// On a pinch only the transform changes. A virtual list needs a finite window
/// at every scale and continues to handle its own scrolling.
class MarkdownReaderViewport extends StatefulWidget {
  const MarkdownReaderViewport({
    super.key,
    required this.controller,
    required this.size,
    required this.fontSize,
    required this.wrap,
    required this.virtualized,
    required this.rotated,
    required this.child,
  });

  final MarkdownReaderTransform controller;
  final Size size;
  final double fontSize;
  final bool wrap;
  final bool virtualized;
  final bool rotated;
  final Widget child;

  @override
  State<MarkdownReaderViewport> createState() => _MarkdownReaderViewportState();
}

class _MarkdownReaderViewportState extends State<MarkdownReaderViewport> {
  final _body = GlobalKey();
  double _widestChunk = 0;

  @override
  void initState() {
    super.initState();
    _measure(reset: true);
  }

  @override
  void didUpdateWidget(MarkdownReaderViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.fontSize != oldWidget.fontSize) _widestChunk = 0;
    if (widget.size != oldWidget.size ||
        widget.rotated != oldWidget.rotated ||
        widget.wrap != oldWidget.wrap ||
        widget.fontSize != oldWidget.fontSize) {
      _measure(reset: true);
    }
  }

  void _measure({bool reset = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.size.isEmpty) return;
      final content = widget.virtualized
          ? Size(
              widget.wrap
                  ? widget.size.width
                  : math.max(widget.size.width, _widestChunk),
              widget.size.height,
            )
          : _body.currentContext?.size;
      if (content == null || content.isEmpty) return;
      widget.controller._layout(
        widget.size,
        content,
        widget.virtualized,
        rotated: widget.rotated,
        reset: reset,
      );
    });
  }

  // A lazy list has no intrinsic width. Its horizontal scroll metrics give
  // the exact width of each mounted chunk without laying out hidden lines.
  bool _measureChunk(ScrollMetricsNotification notification) {
    final metrics = notification.metrics;
    if (metrics.axis == Axis.horizontal && metrics.maxScrollExtent > 0) {
      final width = metrics.viewportDimension + metrics.maxScrollExtent;
      if (width > _widestChunk + .01) {
        _widestChunk = width;
        _measure();
        WidgetsBinding.instance.ensureVisualUpdate();
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    // Never auto-shrink below an 11sp equivalent, including accessibility scale.
    controller.minZoom = (11 / widget.fontSize).clamp(.5, 1.0);
    // InteractiveViewer pans using local coordinates but uses screen velocity
    // for inertia. Keep gestures in screen axes and turn only the block.
    final turns = widget.rotated ? 1 : 0;
    return RotatedBox(
      quarterTurns: -turns,
      child: GestureDetector(
        onDoubleTap: () =>
            controller.fitted ? controller.zoomTo(1) : controller.fitWidth(),
        child: InteractiveViewer(
          transformationController: controller,
          constrained: false,
          panEnabled: !widget.virtualized,
          boundaryMargin: const EdgeInsets.all(double.infinity),
          minScale: controller.minZoom,
          maxScale: MarkdownReaderTransform.maxZoom,
          child: RotatedBox(
            quarterTurns: turns,
            child: widget.virtualized
                ? ValueListenableBuilder<Matrix4>(
                    valueListenable: controller,
                    builder: (_, transform, child) => SizedBox.fromSize(
                      size: widget.size / transform.getMaxScaleOnAxis(),
                      child: child,
                    ),
                    child: NotificationListener<ScrollMetricsNotification>(
                      onNotification: _measureChunk,
                      child: widget.child,
                    ),
                  )
                : NotificationListener<SizeChangedLayoutNotification>(
                    onNotification: (_) {
                      _measure();
                      return true;
                    },
                    child: SizeChangedLayoutNotifier(
                      key: _body,
                      child: RepaintBoundary(child: widget.child),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
