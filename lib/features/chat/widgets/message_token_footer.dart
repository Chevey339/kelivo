import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../core/providers/settings_provider.dart';

class MessageTokenFooter extends StatelessWidget {
  const MessageTokenFooter({
    super.key,
    required this.actions,
    this.usage,
    required this.placement,
    required this.horizontalInset,
  }) : assert(horizontalInset >= labelPadding);

  static const double labelPadding = 6;

  final Widget actions;
  final Widget? usage;
  final TokenFooterPlacement placement;
  final double horizontalInset;

  @override
  Widget build(BuildContext context) {
    final below = placement == TokenFooterPlacement.below;
    final trailing = usage;
    const start = EdgeInsetsDirectional.only(start: labelPadding);
    const end = EdgeInsetsDirectional.only(end: labelPadding);
    // The label's outer padding occupies the message gutter. Lay it out there
    // so the rounded background and its entire touch target stay together.
    final children = [
      Padding(padding: below ? start : end, child: actions),
      if (trailing != null)
        Padding(padding: below ? end : start, child: trailing),
    ];
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: below ? horizontalInset - labelPadding : horizontalInset,
        end: below ? horizontalInset : horizontalInset - labelPadding,
      ),
      child: SizedBox(
        width: double.infinity,
        child: below
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              )
            : _CornerWrap(children: children),
      ),
    );
  }
}

/// Flutter's Wrap lays out both children at their real widths, including
/// translated metrics and version controls. Only the trailing child's
/// alignment changes when it occupies a run on its own.
class _CornerWrap extends Wrap {
  const _CornerWrap({required super.children})
    : super(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
      );

  @override
  RenderWrap createRenderObject(BuildContext context) => _CornerRenderWrap(
    textDirection: Directionality.of(context),
    alignment: alignment,
    crossAxisAlignment: crossAxisAlignment,
  );
}

class _CornerRenderWrap extends RenderWrap {
  _CornerRenderWrap({
    required super.textDirection,
    required super.alignment,
    required super.crossAxisAlignment,
  });

  @override
  void performLayout() {
    super.performLayout();
    final label = lastChild;
    if (label == null || label == firstChild) return;
    final data = label.parentData! as WrapParentData;
    data.offset = Offset(
      textDirection == TextDirection.rtl ? 0 : size.width - label.size.width,
      data.offset.dy,
    );
  }
}
