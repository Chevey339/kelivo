import 'dart:math' as math;

import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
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
    routeSettings: const RouteSettings(name: updateDetailsRouteName),
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: dark ? .5 : .28),
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: desktop ? 300 : 350),
    pageBuilder: (ctx, a, b) => ChangeNotifierProvider.value(
      value: update,
      child: _UpdatePanel(desktop: desktop, whatsNew: whatsNew),
    ),
    transitionBuilder: (ctx, a, b, child) => SafeArea(
      bottom: desktop,
      child: Flow(
        delegate: _PanelTransition(
          a,
          anchor?.shift(
            Offset(
              -MediaQuery.paddingOf(ctx).left,
              -MediaQuery.paddingOf(ctx).top,
            ),
          ),
          desktop,
        ),
        children: [FadeScaleTransition(animation: a, child: child)],
      ),
    ),
  );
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
  void paintChildren(FlowPaintingContext context) {
    final size = context.getChildSize(0)!;
    if (size.isEmpty) return;
    final end = Alignment(
      0,
      desktop ? 0 : 1,
    ).inscribe(size, Offset.zero & context.size);
    final start = anchor ?? end;
    final rect = Rect.lerp(
      start,
      end,
      Curves.easeOutCubic.transform(animation.value),
    )!;
    context.paintChild(
      0,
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
