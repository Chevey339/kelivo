import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/models/sidebar_layout.dart';
import 'mobile_sidebar_entries.dart' show sidebarExpandCurve;

class MobileSidebarLayout extends StatelessWidget {
  const MobileSidebarLayout({
    super.key,
    required this.layout,
    required this.blocks,
    required this.conversations,
    required this.conversationController,
    required this.assistantList,
    this.assistantsExpanded = false,
    this.header,
    this.footer,
    this.updateCard,
    this.fade,
  });

  final SidebarLayout layout;
  final Map<SidebarBlock, Widget> blocks;

  final Widget conversations;
  final ScrollController conversationController;
  final Widget assistantList;
  final bool assistantsExpanded;
  final Widget? header;
  final Widget? footer;
  final Widget? updateCard;
  final Widget? fade;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: assistantsExpanded ? 1.0 : 0.0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 380),
      curve: sidebarExpandCurve,
      builder: (context, fraction, _) => _buildLayout(context, fraction),
    );
  }

  Widget _buildLayout(BuildContext context, double fraction) {
    final top = <Widget>[if (header != null) header!];
    final bottom = <Widget>[];
    var hasTopBlocks = false;
    for (final block in layout.visibleOrder) {
      final child = blocks[block];
      if (child == null) continue;
      if (layout.isBelowConversations(block)) {
        bottom.add(child);
      } else {
        hasTopBlocks = true;
        top.add(child);
      }
    }
    if (footer != null) bottom.add(footer!);
    final fadeBottom = bottom.isNotEmpty;
    if (updateCard != null) bottom.insert(0, updateCard!);

    final below = layout.isBelowConversations(SidebarBlock.assistant);
    final assistant = blocks[SidebarBlock.assistant];
    final inline = <Widget>[];
    if (assistant != null) {
      final section = below ? bottom : top;
      final index = section.indexOf(assistant) + (below ? 0 : 1);
      section.insert(
        index,
        Padding(
          padding: EdgeInsets.fromLTRB(16, below ? 12 : 0, 16, 0),
          child: fraction == 0
              ? const SizedBox.shrink()
              : ClipRect(
                  key: const ValueKey('assistants-inline'),
                  child: Align(
                    alignment: below
                        ? Alignment.bottomCenter
                        : Alignment.topCenter,
                    heightFactor: fraction,
                    child: IgnorePointer(
                      ignoring: !assistantsExpanded,
                      child: assistantList,
                    ),
                  ),
                ),
        ),
      );
      if (fraction > 0) {
        // Keep the selector anchored. Blocks between it and the conversations
        // scroll with the assistants in their configured order.
        final start = below ? 0 : index;
        final end = below ? index + 1 : section.length;
        inline.addAll(section.getRange(start, end));
        section.removeRange(start, end);
      }
    }

    const bottomEdge = ValueKey('mobile-sidebar-bottom-edge');
    final panes = <Widget>[
      _AssistantPane(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: inline,
        ),
      ),
      _TopicPane(
        key: const ValueKey('mobile-sidebar-topic-pane'),
        below: below,
        fade: fadeBottom ? fade : null,
        child: conversations,
      ),
    ];
    return CustomMultiChildLayout(
      delegate: _SidebarRegions(hasTopBlocks),
      children: [
        LayoutId(
          id: _Region.top,
          child: _FixedBlocks(children: top),
        ),
        LayoutId(
          id: _Region.list,
          child: NotificationListener<ScrollNotification>(
            onNotification: inline.isEmpty
                ? null
                : (event) =>
                      _continueScroll(event, conversationController, below),
            child: CustomScrollView(
              primary: false,
              scrollBehavior: inline.isEmpty
                  ? null
                  : _sidebarScrollBehavior(context, atEnd: !below),
              // Grow upward from the bottom edge while keeping both scrollables
              // on the same axis when Flutter reveals a focused conversation.
              anchor: below ? 1 : 0,
              center: below ? bottomEdge : null,
              slivers: below
                  ? [
                      ...panes.reversed,
                      const SliverToBoxAdapter(key: bottomEdge),
                    ]
                  : panes,
            ),
          ),
        ),
        LayoutId(
          id: _Region.bottom,
          child: _FixedBlocks(reverse: true, children: bottom),
        ),
      ],
    );
  }
}

class _TopicPane extends StatefulWidget {
  const _TopicPane({
    super.key,
    required this.below,
    this.fade,
    required this.child,
  });

  final bool below;
  final Widget? fade;
  final Widget child;

  @override
  State<_TopicPane> createState() => _TopicPaneState();
}

class _TopicPaneState extends State<_TopicPane> {
  double _contentExtent = double.infinity;

  @override
  Widget build(BuildContext context) {
    final scrolling = ScrollConfiguration.of(context);
    final shared = _sidebarScrollBehavior(context, atEnd: widget.below);
    final withoutTopicDrags = shared.copyWith(dragDevices: const {});
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.viewportMainAxisExtent;
        final remaining = math.max(
          0.0,
          height - constraints.precedingScrollExtent,
        );
        // A short history ends at its last row. A longer history can take the
        // full viewport as the user scrolls past the assistant groups.
        final extent = _contentExtent.clamp(remaining, height);
        final visible = constraints.remainingPaintExtent.clamp(0.0, extent);
        final partlyExposed =
            remaining < _minimumListHeight(height) &&
            extent - visible > precisionErrorTolerance;
        final nested = constraints.precedingScrollExtent > 0;
        final history = ScrollConfiguration(
          behavior: partlyExposed
              ? withoutTopicDrags
              : nested
              ? shared
              : scrolling,
          child: Align(alignment: Alignment.topCenter, child: widget.child),
        );
        return SliverToBoxAdapter(
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (event) =>
                _updateContentExtent(event, remaining, height),
            child: SizedBox(
              height: extent,
              child: Align(
                alignment: widget.below
                    ? Alignment.bottomCenter
                    : Alignment.topCenter,
                child: SizedBox(
                  height: visible,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      history,
                      if (widget.fade != null)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: widget.fade!,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  bool _updateContentExtent(
    ScrollMetricsNotification event,
    double remaining,
    double height,
  ) {
    if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
    final next = event.metrics.extentTotal;
    final change =
        next.clamp(remaining, height) - _contentExtent.clamp(remaining, height);
    if (change.abs() > precisionErrorTolerance) {
      setState(() => _contentExtent = next);
    } else {
      _contentExtent = next;
    }
    return false;
  }
}

ScrollBehavior _sidebarScrollBehavior(
  BuildContext context, {
  required bool atEnd,
}) {
  final scrolling = ScrollConfiguration.of(context);
  return scrolling.copyWith(
    physics: _SidebarScrollPhysics(
      atEnd: atEnd,
      parent: scrolling.getScrollPhysics(context),
    ),
    overscroll: false,
  );
}

// Clamp at the handoff so the other pane can consume the remainder. Fling
// deceleration still comes from the platform's scroll physics.
class _SidebarScrollPhysics extends ScrollPhysics {
  const _SidebarScrollPhysics({required this.atEnd, super.parent});

  final bool atEnd;

  @override
  bool operator ==(Object other) =>
      other is _SidebarScrollPhysics &&
      other.atEnd == atEnd &&
      other.parent == parent;

  @override
  int get hashCode => Object.hash(atEnd, parent);

  @override
  _SidebarScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _SidebarScrollPhysics(atEnd: atEnd, parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    if (atEnd
        ? value > position.maxScrollExtent
        : value < position.minScrollExtent) {
      return const ClampingScrollPhysics().applyBoundaryConditions(
        position,
        value,
      );
    }
    return super.applyBoundaryConditions(position, value);
  }
}

bool _continueScroll(
  ScrollNotification event,
  ScrollController topicController,
  bool assistantBelow,
) {
  if (event.depth > 1 || event.metrics.axis != Axis.vertical) return false;
  final (distance, velocity) = switch (event) {
    OverscrollNotification() => (event.overscroll, event.velocity),
    ScrollEndNotification(dragDetails: final details?) => (
      0.0,
      -details.velocity.pixelsPerSecond.dy,
    ),
    _ => (0.0, 0.0),
  };
  // The topic list sits one viewport inside the assistant pane.
  final fromTopics = event.depth == 1;
  final atEnd = fromTopics ? assistantBelow : !assistantBelow;
  final sign = atEnd ? 1 : -1;
  if ((distance == 0 ? velocity : distance) * sign <= 0 ||
      (atEnd ? event.metrics.extentAfter : event.metrics.extentBefore) >
          precisionErrorTolerance) {
    return false;
  }
  final topics = topicController.positions.singleOrNull;
  final source = Scrollable.of(event.context!);
  if (topics == null || (fromTopics && source.position != topics)) return false;
  final next = fromTopics ? Scrollable.of(source.context).position : topics;
  if (next is! ScrollPositionWithSingleContext ||
      !next.hasContentDimensions ||
      (atEnd ? next.extentAfter : next.extentBefore) <=
          precisionErrorTolerance) {
    return false;
  }
  if (distance != 0) {
    next.jumpTo(
      (next.pixels + distance).clamp(
        next.minScrollExtent,
        next.maxScrollExtent,
      ),
    );
  }
  if (velocity * sign > 0) {
    final motion = next.physics.createBallisticSimulation(next, velocity);
    if (motion != null) {
      // A touch on a coasting list should stop it before activating a row.
      next.beginActivity(
        BallisticScrollActivity(
          next,
          motion,
          next.context.vsync,
          source.position.shouldIgnorePointer,
        ),
      );
    }
  }
  return false;
}

class _AssistantPane extends SliverToBoxAdapter {
  const _AssistantPane({required super.child});

  @override
  RenderSliverToBoxAdapter createRenderObject(BuildContext context) =>
      _RenderAssistantPane();
}

class _RenderAssistantPane extends RenderSliverToBoxAdapter {
  double _previousExtent = 0;

  @override
  void performLayout() {
    super.performLayout();
    final previous = _previousExtent;
    final extent = geometry!.scrollExtent;
    _previousExtent = extent;
    if (constraints.growthDirection != GrowthDirection.reverse ||
        previous == 0 ||
        extent == 0 ||
        constraints.scrollOffset <= 0) {
      return;
    }
    // A bottom picker grows from its lower edge. Keep the scrolled content
    // in place as a group below its heading changes height.
    final correction = math.max(-constraints.scrollOffset, extent - previous);
    if (correction.abs() > precisionErrorTolerance) {
      geometry = SliverGeometry(scrollOffsetCorrection: correction);
    }
  }
}

class _FixedBlocks extends StatelessWidget {
  const _FixedBlocks({required this.children, this.reverse = false});

  final List<Widget> children;
  final bool reverse;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    primary: false,
    reverse: reverse,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

enum _Region { top, list, bottom }

double _minimumListHeight(double height) => math.min(100.0, height / 3);

class _SidebarRegions extends MultiChildLayoutDelegate {
  _SidebarRegions(this.hasTopBlocks);

  final bool hasTopBlocks;

  @override
  void performLayout(Size size) {
    final fixedHeight = size.height - _minimumListHeight(size.height);
    final topReserve = hasTopBlocks ? math.min(100.0, fixedHeight / 2) : 0.0;
    final fixed = BoxConstraints.tightFor(width: size.width);
    final bottom = layoutChild(
      _Region.bottom,
      fixed.copyWith(maxHeight: fixedHeight - topReserve),
    );
    final top = layoutChild(
      _Region.top,
      fixed.copyWith(maxHeight: fixedHeight - bottom.height),
    );
    final listHeight = math.max(0.0, size.height - top.height - bottom.height);
    layoutChild(
      _Region.list,
      BoxConstraints.tightFor(width: size.width, height: listHeight),
    );
    positionChild(_Region.top, Offset.zero);
    positionChild(_Region.list, Offset(0, top.height));
    positionChild(_Region.bottom, Offset(0, size.height - bottom.height));
  }

  @override
  bool shouldRelayout(covariant _SidebarRegions oldDelegate) =>
      hasTopBlocks != oldDelegate.hasTopBlocks;
}
