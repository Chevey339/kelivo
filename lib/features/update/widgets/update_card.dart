import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/update_provider.dart';
import '../../../core/services/update/update_manifest.dart';
import '../../../l10n/app_localizations.dart';
import '../pages/update_details.dart';
import '../pages/update_install_action.dart';
import '../../../shared/widgets/interactive_drawer.dart';
import 'update_controls.dart';

class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, required this.desktop});
  final bool desktop;
  @override
  Widget build(BuildContext context) {
    final u = context.watch<UpdateProvider?>();
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: desktop ? 260 : 320);
    return AnimatedSize(
      duration: duration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: u == null || !u.visible
          ? const SizedBox.shrink()
          : Padding(
              padding: EdgeInsets.fromLTRB(12, 8, 12, desktop ? 10 : 0),
              child: _CardContent(u: u, desktop: desktop),
            ),
    );
  }
}

class _CardContent extends StatelessWidget {
  const _CardContent({required this.u, required this.desktop});
  final UpdateProvider u;
  final bool desktop;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final version = u.release!.version;
    final dark = cs.brightness == Brightness.dark;
    final failed =
        u.phase == UpdatePhase.failed || u.phase == UpdatePhase.unreadable;
    final accent = failed ? cs.error : cs.primary;
    final shape = BorderRadius.circular(desktop ? 14 : 16);
    final android = u.platform.target == UpdateTarget.android;
    final external = u.external;
    final reduce = MediaQuery.disableAnimationsOf(context);
    void details() {
      showUpdateDetails(context);
      if (!desktop) InteractiveDrawer.maybeControllerOf(context)?.close();
    }

    final (icon, title, sub, label, action) = switch (u.phase) {
      UpdatePhase.available => (
        LucideIcons.circleArrowUp,
        l.appUpdateNew(version),
        external
            ? u.platform.target == UpdateTarget.appStore
                  ? l.appUpdateStoreHint
                  : l.appUpdateReleaseHint
            : '${l.appUpdateCurrent(u.currentVersion)} · ${updateSize(u.total)}',
        external ? l.appUpdateView : l.appUpdateUpdate,
        external ? details : u.download,
      ),
      UpdatePhase.downloading => (
        LucideIcons.download,
        l.appUpdateDownloading(version),
        updateProgress(u),
        l.appUpdateCancelDownload,
        u.cancelDownload,
      ),
      UpdatePhase.failed => (
        LucideIcons.triangleAlert,
        u.invalidPackage ? l.appUpdateInvalidPackage : l.appUpdateInterrupted,
        u.invalidPackage
            ? l.appUpdateInvalidHint
            : l.appUpdatePartial(updateSize(u.received)),
        u.invalidPackage ? l.appUpdateDownloadAgain : l.appUpdateResume,
        u.download,
      ),
      UpdatePhase.unreadable => (
        LucideIcons.triangleAlert,
        l.appUpdateCannotRead,
        l.appUpdateCannotReadHint,
        u.waitingForReplies ? l.homePageCancel : l.retry,
        u.waitingForReplies ? u.cancelWaiting : () => runUpdateInstall(context),
      ),
      UpdatePhase.ready => (
        LucideIcons.circleCheck,
        l.appUpdateReady,
        u.waitingForReplies
            ? l.appUpdateWaiting
            : android
            ? l.appUpdateInstallHint(version)
            : l.appUpdateRestartHint(version),
        u.waitingForReplies
            ? l.homePageCancel
            : android
            ? l.appUpdateInstall
            : l.appUpdateRestart,
        u.waitingForReplies ? u.cancelWaiting : () => runUpdateInstall(context),
      ),
      UpdatePhase.manual => (
        LucideIcons.package,
        l.appUpdateManualTitle(version),
        l.appUpdateManualHint,
        l.workspacePreviewOpen,
        () => runUpdateInstall(context),
      ),
      UpdatePhase.installing => (
        LucideIcons.refreshCw,
        l.appUpdateInstalling(version),
        android ? l.appUpdateDownloaded : l.appUpdateReopen,
        '',
        null,
      ),
      UpdatePhase.idle => (LucideIcons.circleArrowUp, '', '', '', null),
    };
    final downloading = u.phase == UpdatePhase.downloading;
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: shape,
        side: BorderSide(color: accent.withValues(alpha: dark ? .32 : .22)),
      ),
      color: accent.withValues(
        alpha: failed
            ? .08
            : dark
            ? .16
            : .10,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (downloading)
            Positioned.fill(
              child: TweenAnimationBuilder<double>(
                duration: reduce
                    ? Duration.zero
                    : const Duration(milliseconds: 300),
                tween: Tween(end: u.progress),
                builder: (ctx, f, _) => FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: f,
                  child: ColoredBox(
                    color: accent.withValues(alpha: dark ? .20 : .16),
                  ),
                ),
              ),
            ),
          InkWell(
            onTap: details,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: desktop ? 56 : 64),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  desktop ? 12 : 14,
                  8,
                  desktop ? 10 : 12,
                  8,
                ),
                child: Row(
                  spacing: desktop ? 10 : 12,
                  children: [
                    AnimatedSwitcher(
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      switchInCurve: Curves.easeOut,
                      child: Icon(
                        icon,
                        key: ValueKey(icon),
                        color: accent,
                        size: desktop ? 18 : 20,
                      ),
                    ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: reduce
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        switchInCurve: Curves.easeOut,
                        layoutBuilder: (current, previous) => Stack(
                          alignment: AlignmentDirectional.centerStart,
                          children: [...previous, ?current],
                        ),
                        child: Column(
                          key: ValueKey(u.phase),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: desktop ? 13 : 15,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                              ),
                            ),
                            Text(
                              u.openFailed ? l.appUpdateOpenFailed : sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: desktop ? 12 : 13,
                                height: 1.33,
                                color: cs.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (action != null)
                      if (downloading)
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 16),
                          tooltip: label,
                          onPressed: action,
                          visualDensity: VisualDensity.compact,
                        )
                      else
                        Flexible(
                          flex: 0,
                          child: TextButton(
                            onPressed: action,
                            style: TextButton.styleFrom(
                              foregroundColor: failed ? accent : cs.onPrimary,
                              backgroundColor: failed
                                  ? Colors.transparent
                                  : accent,
                              side: failed
                                  ? BorderSide(
                                      color: accent.withValues(alpha: .3),
                                    )
                                  : null,
                              minimumSize: Size(0, desktop ? 28 : 36),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: EdgeInsets.symmetric(
                                horizontal: desktop ? 12 : 16,
                              ),
                              shape: const StadiumBorder(),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: desktop ? 12 : 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
