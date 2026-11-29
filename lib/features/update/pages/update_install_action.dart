import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/update_provider.dart';
import '../../../core/services/update/update_manifest.dart';
import '../../../l10n/app_localizations.dart';
import '../../../theme/app_semantic_colors.dart';
import '../widgets/update_controls.dart';

Future<void> runUpdateInstall(BuildContext context) {
  final update = context.read<UpdateProvider>();
  return update.confirmInstall(() => _confirmInstall(context, update));
}

Future<void> _confirmInstall(BuildContext context, UpdateProvider u) async {
  final l = AppLocalizations.of(context)!;
  final overDetails =
      ModalRoute.of(context)?.settings.name == updateDetailsRouteName;
  final barrier = overDetails
      ? Colors.transparent
      : Colors.black.withValues(
          alpha: Theme.of(context).brightness == Brightness.dark ? .5 : .28,
        );
  if (u.phase != UpdatePhase.manual &&
      u.platform.target == UpdateTarget.android &&
      !await u.installer.hasInstallPermission) {
    if (!context.mounted) return;
    final allow = await showModalBottomSheet<bool>(
      context: context,
      barrierColor: barrier,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: context.overlaySurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const UpdateSheetHandle(),
              const SizedBox(height: 16),
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Theme.of(
                    ctx,
                  ).colorScheme.primary.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  LucideIcons.shieldCheck,
                  size: 28,
                  color: Theme.of(ctx).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l.appUpdatePermission,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(l.appUpdatePermissionHint, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              UpdateButton(
                l.appUpdatePermissionOpen,
                () => Navigator.pop(ctx, true),
                primary: true,
                wide: true,
              ),
              UpdateButton(
                l.appUpdatePermissionLater,
                () => Navigator.pop(ctx, false),
              ),
            ],
          ),
        ),
      ),
    );
    if (allow != true || !await u.installer.requestInstallPermission()) return;
  }
  if (u.platform.target != UpdateTarget.android &&
      u.phase != UpdatePhase.manual &&
      u.replies > 0) {
    if (!context.mounted) return;
    final answer = await showDialog<int>(
      context: context,
      barrierColor: barrier,
      builder: (ctx) => Dialog(
        backgroundColor: ctx.overlaySurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.appUpdateBusy(u.replies),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(l.appUpdateBusyHint),
                const SizedBox(height: 20),
                OverflowBar(
                  spacing: 8,
                  alignment: MainAxisAlignment.end,
                  children: [
                    UpdateButton(l.homePageCancel, () => Navigator.pop(ctx)),
                    UpdateButton(
                      l.appUpdateRestartNow,
                      () => Navigator.pop(ctx, 1),
                      tonal: true,
                    ),
                    UpdateButton(
                      l.appUpdateWait,
                      () => Navigator.pop(ctx, 2),
                      primary: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (answer == 2) u.waitForReplies();
    if (answer == 1) await u.install(interruptReplies: true);
    return;
  }
  await u.install();
}
