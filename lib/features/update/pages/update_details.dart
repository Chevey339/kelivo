import 'dart:math' as math;

import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderFlow;
import 'package:provider/provider.dart';

import '../../../core/providers/update_provider.dart';
import '../widgets/update_detail_body.dart';
import '../widgets/update_controls.dart';

Future<void> showUpdateDetails(BuildContext context, {bool whatsNew = false}) {
  final update = context.read<UpdateProvider>();
  final desktop = desktopUpdateLayout(context);
  final box = context.findRenderObject() as RenderBox?;
  final anchor = !whatsNew && box != null && box.hasSize
      ? box.localToGlobal(Offset.zero) & box.size
      : null;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return showGeneralDialog<void>(
    context: context,
    anchorPoint: anchor?.center,
    routeSettings: const RouteSettings(name: updateDetailsRouteName),
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: dark ? .5 : .28),
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: desktop ? 300 : 350),
    // Flow listens to the route animation at paint time. Keep its delegate and
    // child in the cached route page throughout the flight.
    pageBuilder: (_, animation, _) {
      final panel = ChangeNotifierProvider.value(
        value: update,
        child: _UpdatePanel(desktop: desktop, whatsNew: whatsNew),
      );
      return SafeArea(
        bottom: desktop,
        child: _PanelFlow(
          delegate: _PanelTransition(animation, anchor, desktop),
          children: [
            if (anchor == null)
              FadeScaleTransition(animation: animation, child: panel)
            else
              panel,
          ],
        ),
      );
    },
    transitionBuilder: (_, _, _, child) => child,
  );
}

class _PanelFlow extends Flow {
  _PanelFlow({required super.delegate, required super.children});

  @override
  RenderFlow createRenderObject(BuildContext context) =>
      _PanelRenderFlow(delegate: delegate);
}

class _PanelRenderFlow extends RenderFlow {
  _PanelRenderFlow({required super.delegate});

  // The paint transform also moves the hit targets used by screen readers.
  @override
  void markNeedsPaint() {
    super.markNeedsPaint();
    markNeedsSemanticsUpdate();
  }
}

class _PanelTransition extends FlowDelegate {
  _PanelTransition(this.animation, this.anchor, this.desktop)
    : super(repaint: animation);
  final Animation<double> animation;
  final Rect? anchor;
  final bool desktop;
  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: desktop
            ? math.min(520, math.max(0, constraints.maxWidth - 32))
            : constraints.maxWidth,
        maxHeight: math.max(0, constraints.maxHeight - (desktop ? 32 : 8)),
      );
  @override
  void paintChildren(covariant _PanelRenderFlow context) {
    final size = context.getChildSize(0)!;
    if (size.isEmpty) return;
    final end = Alignment(
      0,
      desktop ? 0 : 1,
    ).inscribe(size, Offset.zero & context.size);
    var rect = end;
    if (anchor case final origin? when animation.value < 1) {
      // The card uses screen coordinates. The flow starts inside the safe
      // area of the display pane selected by the dialog's anchor point.
      final start = context.globalToLocal(origin.topLeft) & origin.size;
      rect = Rect.lerp(
        start,
        end,
        Curves.easeOutCubic.transform(animation.value),
      )!;
    }
    context.paintChild(
      0,
      opacity: anchor == null
          ? 1
          : const Interval(0, .3).transform(animation.value),
      transform: Matrix4.translationValues(rect.left, rect.top, 0)
        ..scaleByDouble(
          rect.width / size.width,
          rect.height / size.height,
          1,
          1,
        ),
    );
  }

  @override
  bool shouldRelayout(_PanelTransition old) => old.desktop != desktop;
  @override
  bool shouldRepaint(_PanelTransition old) =>
      old.anchor != anchor ||
      old.animation != animation ||
      old.desktop != desktop;
}

class _UpdatePanel extends StatelessWidget {
  const _UpdatePanel({required this.desktop, required this.whatsNew});
  final bool desktop, whatsNew;
  @override
  Widget build(BuildContext context) {
    if (ModalRoute.isCurrentOf(context) == false) {
      return const SizedBox.shrink();
    }
    if (!whatsNew && !context.select((UpdateProvider u) => u.release != null)) {
      final route = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted &&
            route?.isCurrent == true &&
            context.read<UpdateProvider>().release == null) {
          Navigator.of(context).pop();
        }
      });
      return const SizedBox.shrink();
    }
    final radius = desktop ? updateDialogRadius : updateSheetRadius;
    final panel = Material(
      color: updatePanelSurface(context),
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        bottom: !desktop,
        child: UpdateDetailBody(desktop: desktop, whatsNew: whatsNew),
      ),
    );
    if (!desktop) return panel;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .60 : .22),
            blurRadius: 80,
            offset: const Offset(0, 24),
          ),
          if (dark)
            BoxShadow(
              color: Colors.white.withValues(alpha: .06),
              spreadRadius: 1,
            )
          else
            const BoxShadow(
              color: Color(0x14000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
        ],
      ),
      child: panel,
    );
  }
}
