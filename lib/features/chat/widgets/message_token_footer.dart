import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../core/providers/settings_provider.dart';

class MessageTokenFooter extends StatelessWidget {
  const MessageTokenFooter({
    super.key,
    required this.actions,
    this.usage,
    required this.placement,
  });

  final Widget actions;
  final Widget? usage;
  final TokenFooterPlacement placement;

  @override
  Widget build(BuildContext context) {
    final below = placement == TokenFooterPlacement.below;
    final trailing = usage;
    final edge = below
        ? AlignmentDirectional.centerStart
        : AlignmentDirectional.centerEnd;
    // Let the text align with the message edge while the touch target keeps
    // six pixels of padding on either side.
    final children = [
      actions,
      if (trailing != null)
        Transform.translate(
          offset: Offset(edge.resolve(Directionality.of(context)).x * 6, 0),
          child: trailing,
        ),
    ];
    return SizedBox(
      width: double.infinity,
      child: below
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            )
          : _CornerWrap(children: children),
    );
  }
}

/// Flutter's Wrap lays out both children at their real widths, including
/// translated metrics and version controls. Only the trailing child's
/// alignment changes when it occupies a run on its own.
class _CornerWrap extends Wrap {
  const _CornerWrap({required super.children})
    : super(
        spacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
      );

  @override
  RenderWrap createRenderObject(BuildContext context) => _CornerRenderWrap(
    textDirection: Directionality.of(context),
    spacing: spacing,
    alignment: alignment,
    crossAxisAlignment: crossAxisAlignment,
  );
}

class _CornerRenderWrap extends RenderWrap {
  _CornerRenderWrap({
    required super.textDirection,
    required super.spacing,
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
