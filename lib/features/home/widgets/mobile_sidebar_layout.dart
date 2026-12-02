import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/material.dart';

import '../../../core/models/sidebar_layout.dart';

class MobileSidebarLayout extends StatelessWidget {
  const MobileSidebarLayout({
    super.key,
    required this.layout,
    required this.blocks,
    required this.buildConversations,
    required this.assistantList,
    this.assistantsExpanded = false,
    this.header,
    this.footer,
    this.updateCard,
    this.fade,
  });

  final SidebarLayout layout;
  final Map<SidebarBlock, Widget> blocks;

  final Widget Function({required bool shrinkWrap}) buildConversations;
  final Widget assistantList;
  final bool assistantsExpanded;
  final Widget? header;
  final Widget? footer;
  final Widget? updateCard;
  final Widget? fade;

  @override
  Widget build(BuildContext context) {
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
      section.insert(index, assistantList);
      if (assistantsExpanded) {
        // Keep the selector anchored. Blocks between it and the conversations
        // scroll with the assistants in their configured order.
        final start = below ? 0 : index;
        final end = below ? index + 1 : section.length;
        inline.addAll(section.getRange(start, end));
        section.removeRange(start, end);
      }
    }

    // The topic list stays mounted across expansion, including during a fling.
    final topics = buildConversations(shrinkWrap: false);
    final shrinkWrappedTopics = inline.isEmpty
        ? topics
        : buildConversations(shrinkWrap: true);
    final scrolling = ScrollConfiguration.of(context);
    final withoutTopicDrags = scrolling.copyWith(dragDevices: const {});
    const bottomEdge = ValueKey('mobile-sidebar-bottom-edge');
    final panes = <Widget>[
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: inline,
        ),
      ),
      SliverLayoutBuilder(
        key: const ValueKey('mobile-sidebar-topic-pane'),
        builder: (context, constraints) {
          final height = constraints.viewportMainAxisExtent;
          final remaining = math.max(
            0.0,
            height - constraints.precedingScrollExtent,
          );
          final overflow = remaining < _minimumListHeight(height);
          final partlyExposed =
              overflow &&
              height - constraints.remainingPaintExtent >
                  precisionErrorTolerance;
          return SliverToBoxAdapter(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: remaining,
                maxHeight: overflow ? height : remaining,
              ),
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  // Finish revealing the history before a new drag
                  // inside it starts moving the conversations.
                  NotificationListener<ScrollNotification>(
                    onNotification: (event) =>
                        _revealAssistants(event, context, below),
                    child: ScrollConfiguration(
                      behavior: partlyExposed ? withoutTopicDrags : scrolling,
                      child: overflow ? shrinkWrappedTopics : topics,
                    ),
                  ),
                  if (fade != null && fadeBottom)
                    Positioned(left: 0, right: 0, bottom: 0, child: fade!),
                ],
              ),
            ),
          );
        },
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
          child: CustomScrollView(
            primary: false,
            // Grow upward from the bottom edge while keeping both scrollables
            // on the same axis when Flutter reveals a focused conversation.
            anchor: below ? 1 : 0,
            center: below ? bottomEdge : null,
            slivers: below
                ? [...panes.reversed, const SliverToBoxAdapter(key: bottomEdge)]
                : panes,
          ),
        ),
        LayoutId(
          id: _Region.bottom,
          child: _FixedBlocks(reverse: true, children: bottom),
        ),
      ],
    );
  }

  // Transfer a drag past the history edge back to the assistant list. Android
  // reports clamped overscroll, while iOS reports its bouncing position.
  bool _revealAssistants(
    ScrollNotification event,
    BuildContext outerContext,
    bool below,
  ) {
    if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
    final metrics = event.metrics;
    if ((below ? metrics.extentAfter : metrics.extentBefore) > 0) return false;
    final drag = switch (event) {
      OverscrollNotification() => event.dragDetails,
      ScrollUpdateNotification() when metrics.outOfRange => event.dragDetails,
      _ => null,
    };
    final delta = drag?.delta.dy ?? 0.0;
    final towardsAssistants = below ? -delta : delta;
    if (towardsAssistants > 0) {
      final outer = Scrollable.of(outerContext).position;
      final target = (outer.pixels - delta).clamp(
        outer.minScrollExtent,
        outer.maxScrollExtent,
      );
      if (target != outer.pixels) outer.jumpTo(target);
    }
    return false;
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
