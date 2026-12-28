import 'dart:async';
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
  bool _wrapped = false;
  bool _followFit = true;
  late final _layoutZoom = ValueNotifier<double>(zoom);
  Timer? _reflow;

  double get zoom => value.getMaxScaleOnAxis();
  bool get fitted => (zoom - _fit).abs() < .001;

  bool get _atStart {
    final offset = value.getTranslation();
    // A clockwise turn puts the first line against the right edge.
    return offset.y >= -.001 &&
        (_rotated
            ? offset.x + _content.width * zoom <= _viewport.width + .001
            : offset.x >= -.001);
  }

  @override
  set value(Matrix4 next) {
    // InteractiveViewer writes the live pinch and its inertia here. Transform
    // immediately, but avoid laying out the entire wrapped paragraph per frame.
    final scale = next.getMaxScaleOnAxis();
    if (scale != zoom) {
      _followFit = false;
      _reflow?.cancel();
      if (_wrapped && !_scrollsInternally) {
        _reflow = Timer(const Duration(milliseconds: 100), () {
          _layoutZoom.value = zoom;
        });
      } else {
        _layoutZoom.value = scale;
      }
    }
    _apply(next);
  }

  void _apply(Matrix4 next) {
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
    required bool wrap,
    required bool reset,
  }) {
    // Keep the chosen zoom even when a lazy chunk reports its width later.
    if (wrap != _wrapped) _followFit = false;
    final oldWidth = _content.width;
    final window = rotated ? viewport.flipped : viewport;
    final refit = window != _viewport && _followFit && _atStart;
    _wrapped = wrap;
    _rotated = rotated;
    _viewport = window;
    _content = rotated ? content.flipped : content;
    _scrollsInternally = scrollsInternally;
    final byWidth = viewport.width / content.width;
    final byHeight = viewport.height / content.height;
    _fit = wrap
        ? 1
        : math.min(byWidth, math.max(1.0, byHeight)).clamp(minZoom, 1.5);
    if (reset || refit) {
      fitWidth();
      return;
    }
    // A clockwise block grows to the left. Anchor its right edge when
    // paging adds rows, then clamp to the new bounds in either orientation.
    final dx = rotated && !scrollsInternally ? oldWidth - _content.width : 0.0;
    value = value.clone()..translateByDouble(dx, 0, 0, 1);
    if (_followFit && !fitted) zoomTo(_fit, followFit: true);
  }

  void fitWidth() {
    _followFit = true;
    // In a clockwise quarter turn the first line starts at the right edge.
    final x = _rotated ? _viewport.width - _content.width * _fit : 0.0;
    _setZoom(_fit, Offset(x, 0));
  }

  void step(double delta) {
    final next = zoom + delta;
    zoomTo((zoom - 1) * (next - 1) < 0 ? 1 : (next * 100).round() / 100);
  }

  void zoomTo(double target, {bool followFit = false}) {
    _followFit = followFit;
    final scale = target.clamp(minZoom, maxZoom);
    final center = _viewport.center(Offset.zero);
    _setZoom(scale, center - toScene(center) * scale);
  }

  void _setZoom(double scale, Offset translation) {
    _reflow?.cancel();
    _layoutZoom.value = scale;
    _apply(
      Matrix4.diagonal3Values(scale, scale, scale)
        ..setTranslationRaw(translation.dx, translation.dy, 0),
    );
  }

  @override
  void dispose() {
    _reflow?.cancel();
    _layoutZoom.dispose();
    super.dispose();
  }
}

/// Measure the laid-out block instead of painting another copy of the source.
/// Unwrapped blocks only transform on a pinch. Wrapped code and virtual
/// lists need a finite line width in the unscaled coordinate system.
class MarkdownReaderViewport extends StatefulWidget {
  const MarkdownReaderViewport({
    super.key,
    required this.controller,
    required this.windowSize,
    required this.size,
    required this.fontSize,
    required this.wrap,
    required this.virtualized,
    required this.rotated,
    required this.child,
  });

  final MarkdownReaderTransform controller;
  final Size windowSize;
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
    // System bars can change the available area without resizing the window.
    // Recalculate fit but keep the user's zoom and pan in that case.
    final reset =
        widget.windowSize != oldWidget.windowSize ||
        widget.rotated != oldWidget.rotated ||
        widget.fontSize != oldWidget.fontSize;
    if (reset ||
        widget.size != oldWidget.size ||
        widget.wrap != oldWidget.wrap) {
      _measure(reset: reset);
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
        wrap: widget.wrap,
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

  Widget _content() {
    final body = widget.virtualized
        ? NotificationListener<ScrollMetricsNotification>(
            onNotification: _measureChunk,
            child: widget.child,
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
          );
    if (!widget.virtualized && !widget.wrap) return body;
    return ValueListenableBuilder<double>(
      valueListenable: widget.controller._layoutZoom,
      builder: (_, scale, child) {
        final window = widget.size / scale;
        return SizedBox(
          width: window.width,
          height: widget.virtualized ? window.height : null,
          child: child,
        );
      },
      child: body,
    );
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
          child: RotatedBox(quarterTurns: turns, child: _content()),
        ),
      ),
    );
  }
}
