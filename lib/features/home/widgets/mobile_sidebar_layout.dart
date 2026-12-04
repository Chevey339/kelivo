import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/models/sidebar_layout.dart';
import 'mobile_sidebar_entries.dart' show sidebarExpandCurve;

class MobileSidebarLayout extends StatefulWidget {
  const MobileSidebarLayout({
    super.key,
    required this.layout,
    required this.blocks,
    required this.conversationSliver,
    required this.semanticChildCount,
    required this.assistantId,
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

  final Widget conversationSliver;
  final int semanticChildCount;
  final String? assistantId;
  final ScrollController conversationController;
  final Widget assistantList;
  final bool assistantsExpanded;
  final Widget? header;
  final Widget? footer;
  final Widget? updateCard;
  final Widget? fade;

  bool get _pickerOpen =>
      assistantsExpanded && blocks.containsKey(SidebarBlock.assistant);

  @override
  State<MobileSidebarLayout> createState() => _MobileSidebarLayoutState();
}

class _MobileSidebarLayoutState extends State<MobileSidebarLayout> {
  final _inlineKey = GlobalKey();
  double? _topicOffsetBeforeOpening;
  late bool _openingAtBottom = widget._pickerOpen && _below;

  bool get _below => widget.layout.isBelowConversations(SidebarBlock.assistant);
  double get _inlineExtent =>
      (_inlineKey.currentContext?.findRenderObject() as RenderSliver?)
          ?.geometry
          ?.scrollExtent ??
      0;

  void _revealAfterLayout({double? topicOffset, double? fromEnd}) {
    final expanded = widget._pickerOpen;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget._pickerOpen != expanded) return;
      final controller = widget.conversationController;
      if (!controller.hasClients) return;
      final position = controller.position;
      if (fromEnd != null && position.isScrollingNotifier.value) return;
      final target = topicOffset != null
          ? topicOffset + (_below ? 0 : _inlineExtent)
          : _below
          ? position.maxScrollExtent - (fromEnd ?? 0)
          : position.minScrollExtent;
      final offset = target.clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if (offset != position.pixels) controller.jumpTo(offset);
    });
  }

  @override
  void didUpdateWidget(MobileSidebarLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controller = widget.conversationController;
    if (!controller.hasClients) return;
    final position = controller.position;
    final changedAssistant = widget.assistantId != oldWidget.assistantId;
    final wasOpen = oldWidget._pickerOpen;
    final wasBelow = oldWidget.layout.isBelowConversations(
      SidebarBlock.assistant,
    );
    final inPicker =
        (wasBelow ? position.extentAfter : position.extentBefore) <
        _inlineExtent;
    if (!widget._pickerOpen) {
      _openingAtBottom = false;
      final saved = _topicOffsetBeforeOpening;
      _topicOffsetBeforeOpening = null;
      if (changedAssistant) {
        _revealAfterLayout(topicOffset: 0);
      } else if (wasOpen &&
          inPicker &&
          saved != null &&
          (wasBelow || saved > 0)) {
        _revealAfterLayout(topicOffset: saved);
      }
      return;
    }

    if (changedAssistant) {
      _topicOffsetBeforeOpening = 0;
      _openingAtBottom = false;
    } else if (!wasOpen) {
      // A quick reopen can still have part of the old prefix above the topics.
      _topicOffsetBeforeOpening = math.max(
        0,
        position.pixels - (wasBelow ? 0 : _inlineExtent),
      );
    }
    if (!wasOpen || wasBelow != _below) {
      _openingAtBottom = _below;
      if (!_below) _revealAfterLayout();
    } else if (_below &&
        !position.isScrollingNotifier.value &&
        (changedAssistant ||
            (inPicker &&
                widget.conversationSliver != oldWidget.conversationSliver))) {
      // Keep a visible bottom picker in place when the history above it changes.
      _revealAfterLayout(fromEnd: position.extentAfter);
    }
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: widget._pickerOpen ? 1.0 : 0.0),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 380),
    curve: sidebarExpandCurve,
    builder: (context, fraction, _) => _buildLayout(fraction),
  );

  Widget _buildLayout(double fraction) {
    if (_openingAtBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_openingAtBottom) return;
        final controller = widget.conversationController;
        if (controller.hasClients) {
          final position = controller.position;
          if (position.pixels != position.maxScrollExtent) {
            controller.jumpTo(position.maxScrollExtent);
          }
        }
        if (fraction == 1) _openingAtBottom = false;
      });
    }
    final top = <Widget>[if (widget.header != null) widget.header!];
    final bottom = <Widget>[];
    var hasTopBlocks = false;
    for (final block in widget.layout.visibleOrder) {
      final child = widget.blocks[block];
      if (child == null) continue;
      if (widget.layout.isBelowConversations(block)) {
        bottom.add(child);
      } else {
        hasTopBlocks = true;
        top.add(child);
      }
    }
    if (widget.footer != null) bottom.add(widget.footer!);
    final fade = bottom.isNotEmpty ? widget.fade : null;
    if (widget.updateCard != null) bottom.insert(0, widget.updateCard!);

    final below = _below;
    final assistant = widget.blocks[SidebarBlock.assistant];
    final inline = <Widget>[];
    if (assistant != null) {
      final section = below ? bottom : top;
      final selectorIndex = section.indexOf(assistant);
      final afterEntries =
          selectorIndex > 0 &&
          identical(
            section[selectorIndex - 1],
            widget.blocks[SidebarBlock.entries],
          );
      if (!below && !afterEntries) {
        section[selectorIndex] = Padding(
          padding: const EdgeInsets.only(top: 12),
          child: assistant,
        );
      }
      final index = selectorIndex + (below ? 0 : 1);
      section.insert(
        index,
        Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            below && !afterEntries ? 12 : 0,
            16,
            0,
          ),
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
                      ignoring: !widget.assistantsExpanded,
                      child: widget.assistantList,
                    ),
                  ),
                ),
        ),
      );
      if (fraction > 0) {
        // Blocks between the selector and the topics keep their configured order.
        final start = below ? 0 : index;
        final end = below ? index + 1 : section.length;
        inline.addAll(section.getRange(start, end));
        section.removeRange(start, end);
      }
    }
    final controller = widget.conversationController;
    return CustomMultiChildLayout(
      delegate: _SidebarRegions(hasTopBlocks),
      children: [
        LayoutId(
          id: _Region.top,
          child: _FixedBlocks(children: top),
        ),
        LayoutId(
          id: _Region.list,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Listener(
                onPointerDown: (_) => _openingAtBottom = false,
                child: CustomScrollView(
                  controller: controller,
                  primary: false,
                  semanticChildCount: widget.semanticChildCount,
                  slivers: [
                    if (!below)
                      _AssistantPrefix(
                        key: _inlineKey,
                        closing: !widget.assistantsExpanded,
                        child: inline.firstOrNull ?? const SizedBox.shrink(),
                      ),
                    if (!below && inline.length > 1)
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: inline.sublist(1),
                        ),
                      ),
                    widget.conversationSliver,
                    if (below)
                      SliverLayoutBuilder(
                        builder: (_, constraints) => SliverToBoxAdapter(
                          key: _inlineKey,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: math.max(
                                0,
                                constraints.viewportMainAxisExtent -
                                    constraints.precedingScrollExtent,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.end,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: inline,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (fade != null)
                Positioned(left: 0, right: 0, bottom: 0, child: fade),
            ],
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

// Preserve the topic being read when the assistant section above it shrinks.
class _AssistantPrefix extends SliverToBoxAdapter {
  const _AssistantPrefix({
    super.key,
    required this.closing,
    required super.child,
  });
  final bool closing;

  @override
  _RenderAssistantPrefix createRenderObject(BuildContext context) =>
      _RenderAssistantPrefix(closing);
  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAssistantPrefix renderObject,
  ) {
    renderObject.closing = closing;
  }
}

class _RenderAssistantPrefix extends RenderSliverToBoxAdapter {
  _RenderAssistantPrefix(this.closing);
  bool closing;
  double _previousExtent = 0;

  @override
  void performLayout() {
    super.performLayout();
    final extent = geometry!.scrollExtent;
    final previous = _previousExtent;
    _previousExtent = extent;
    if (previous == 0 || (!closing && constraints.scrollOffset < previous)) {
      return;
    }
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
