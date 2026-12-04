import 'package:flutter/material.dart';

import '../features/provider/widgets/model_fetch_picker.dart';

Future<void> showModelFetchDialog(
  BuildContext context, {
  required String providerKey,
  required String providerDisplayName,
}) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: Colors.black.withValues(
    alpha: Theme.of(context).brightness == Brightness.dark ? .54 : .30,
  ),
  transitionDuration: MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 180),
  transitionBuilder: (_, animation, _, child) {
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween(begin: .97, end: 1.0).animate(curved),
        child: child,
      ),
    );
  },
  pageBuilder: (context, _, _) => SafeArea(
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 680,
          height: 616,
          child: ModelFetchPicker(
            providerKey: providerKey,
            providerDisplayName: providerDisplayName,
            desktop: true,
          ),
        ),
      ),
    ),
  ),
);
