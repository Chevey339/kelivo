import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/update_provider.dart';
import '../../../core/services/update/update_manifest.dart';
import '../../../l10n/app_localizations.dart';
import '../../../theme/app_semantic_colors.dart';
import '../pages/update_install_action.dart';
import 'update_controls.dart';

class UpdateDetailBody extends StatelessWidget {
  const UpdateDetailBody({
    super.key,
    required this.desktop,
    this.whatsNew = false,
  });
  final bool desktop, whatsNew;
  @override
  Widget build(BuildContext context) {
    final u = context.watch<UpdateProvider>();
    final release = whatsNew ? u.installed : u.release;
    if (release == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context);
    final from = whatsNew ? u.previousVersion : u.currentVersion;
    final meta = [
      l.appUpdateDate(DateFormat.MMMd(locale.toString()).format(release.date)),
      if (!whatsNew && u.total > 0) updateSize(u.total),
      if (!whatsNew && u.platform.target == UpdateTarget.appStore) 'App Store',
    ].join(' · ');
    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        desktop ? 24 : 20,
        desktop ? 24 : 8,
        desktop ? 24 : 20,
        16,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset('assets/app_icon.png', width: 52, height: 52),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  whatsNew
                      ? l.appUpdateNotes(release.version)
                      : 'Kelivo ${release.version}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (from != null)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.appColors.surfaceFill,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          child: Text(
                            '$from → ${release.version}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    Text(
                      meta,
                      style: TextStyle(
                        fontSize: 13,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final notes = release.notes[locale.languageCode == 'zh' ? 'zh' : 'en']!;
    final h = desktop ? 24.0 : 20.0;
    final noteList = Padding(
      padding: EdgeInsets.symmetric(horizontal: h),
      child: Column(
        children: [
          Divider(height: 1, color: context.appColors.hairline),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ListView(
                  padding: const EdgeInsets.only(top: 12, bottom: 40),
                  primary: false,
                  children: [
                    for (final section in notes) ...[
                      if (section.title?.isNotEmpty == true)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8, top: 4),
                          child: Text(
                            section.title!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      for (final item in section.items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(4, 8, 8, 0),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: cs.onSurfaceVariant,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const SizedBox.square(dimension: 4),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  item,
                                  style: TextStyle(
                                    fontSize: desktop ? 14 : 15,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 32,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            context.overlaySurface.withValues(alpha: 0),
                            context.overlaySurface,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final footer = _UpdateActions(desktop: desktop, whatsNew: whatsNew);
    return LayoutBuilder(
      builder: (ctx, limits) {
        final short =
            limits.maxHeight < 420 ||
            MediaQuery.textScalerOf(ctx).scale(14) > 20;
        final body = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!desktop)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) > 100) Navigator.of(ctx).pop();
                },
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(0, 8, 0, 8),
                  child: UpdateSheetHandle(),
                ),
              ),
            header,
            if (short)
              SizedBox(height: 200, child: noteList)
            else
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: desktop ? 304 : 312),
                  child: noteList,
                ),
              ),
            Divider(height: 1, color: context.appColors.hairline),
            Padding(
              padding: EdgeInsets.fromLTRB(h, 16, h, desktop ? 20 : 8),
              child: footer,
            ),
          ],
        );
        return SizedBox(
          width: double.infinity,
          child: short ? SingleChildScrollView(child: body) : body,
        );
      },
    );
  }
}

class _UpdateActions extends StatelessWidget {
  const _UpdateActions({required this.desktop, required this.whatsNew});
  final bool desktop, whatsNew;
  @override
  Widget build(BuildContext context) {
    final u = context.watch<UpdateProvider>();
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    void close() => Navigator.of(context).pop();
    final later = UpdateButton(l.appUpdateLater, close, tonal: desktop);
    final skip = UpdateButton(l.appUpdateSkip, () {
      u.skip();
      close();
    });
    final link = UpdateButton(
      l.appUpdateReleaseLink,
      () => u.openRelease(),
      icon: LucideIcons.externalLink,
    );
    final widgets = <Widget>[];
    Widget buttons(List<Widget> trailing, {Widget? leading}) => OverflowBar(
      alignment: leading == null
          ? MainAxisAlignment.end
          : MainAxisAlignment.spaceBetween,
      overflowAlignment: OverflowBarAlignment.end,
      spacing: 8,
      overflowSpacing: 6,
      children: [
        ?leading,
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 6,
          children: trailing,
        ),
      ],
    );
    Widget section(String title, String detail, IconData icon, Color color) =>
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      detail,
                      style: const TextStyle(fontSize: 13, height: 1.45),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    if (whatsNew) {
      widgets.add(
        buttons(
          [UpdateButton(l.appUpdateDone, close, primary: true)],
          leading: UpdateButton(
            l.appUpdateAllNotes,
            () => u.openRelease(info: u.installed),
            icon: LucideIcons.externalLink,
          ),
        ),
      );
    } else {
      switch (u.phase) {
        case UpdatePhase.available:
          final store = u.platform.target == UpdateTarget.appStore;
          final external = u.external;
          final android = u.platform.target == UpdateTarget.android;
          final action = UpdateButton(
            store
                ? l.appUpdateStore
                : external
                ? l.appUpdateReleaseLink
                : android
                ? l.appUpdateDownloadInstall
                : l.appUpdateDownload,
            external ? () => u.openRelease(store: store) : u.download,
            primary: true,
            wide: !desktop,
            icon: external ? LucideIcons.externalLink : LucideIcons.download,
          );
          if (desktop) {
            widgets.add(buttons([later, action], leading: skip));
          } else {
            widgets.addAll([
              action,
              Row(
                children: [
                  Expanded(child: skip),
                  Expanded(child: later),
                ],
              ),
            ]);
          }
        case UpdatePhase.downloading:
          widgets.addAll([
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: [
                Text(
                  l.appUpdateProgress,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                Text(
                  [
                    updateProgress(u),
                    if (u.secondsLeft != null)
                      l.appUpdateRemaining(u.secondsLeft!),
                  ].join(' · '),
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
              ],
            ),
            LinearProgressIndicator(
              value: u.progress,
              minHeight: 5,
              borderRadius: BorderRadius.circular(4),
            ),
            buttons(
              [UpdateButton(l.appUpdateBackground, close, tonal: true)],
              leading: UpdateButton(
                l.appUpdateCancelDownload,
                u.cancelDownload,
              ),
            ),
          ]);
        case UpdatePhase.ready:
          final android = u.platform.target == UpdateTarget.android;
          final status = Text.rich(
            TextSpan(
              children: [
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Icon(
                    LucideIcons.circleCheck,
                    size: 16,
                    color: context.appColors.success,
                  ),
                ),
                TextSpan(
                  text:
                      '  ${u.waitingForReplies ? l.appUpdateWaiting : l.appUpdateDownloaded}',
                ),
              ],
            ),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.appColors.success, fontSize: 13),
          );
          final action = u.waitingForReplies
              ? UpdateButton(l.homePageCancel, u.cancelWaiting, tonal: true)
              : UpdateButton(
                  android ? l.appUpdateInstall : l.appUpdateRestartInstall,
                  () => runUpdateInstall(context),
                  primary: true,
                  wide: !desktop,
                  icon: android ? null : LucideIcons.rotateCw,
                );
          if (desktop) {
            widgets.add(buttons([later, action], leading: status));
          } else {
            widgets.addAll([status, action]);
          }
          if (android) {
            widgets.addAll([
              Text(
                l.appUpdateAndroidHint,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              link,
            ]);
          }
        case UpdatePhase.failed:
          widgets.add(
            section(
              u.invalidPackage
                  ? l.appUpdateInvalidPackage
                  : l.appUpdateInterrupted,
              u.invalidPackage
                  ? l.appUpdateInvalidHint
                  : l.appUpdateInterruptedHint(updateSize(u.received)),
              LucideIcons.triangleAlert,
              cs.error,
            ),
          );
          final resume = UpdateButton(
            u.invalidPackage
                ? l.appUpdateDownloadAgain
                : l.appUpdateResumeDownload,
            u.download,
            primary: true,
            wide: !desktop,
          );
          if (desktop) {
            widgets.add(buttons([later, resume], leading: link));
          } else {
            widgets.addAll([resume, link]);
          }
        case UpdatePhase.unreadable:
          widgets.add(
            section(
              l.appUpdateCannotRead,
              l.appUpdateCannotReadHint,
              LucideIcons.triangleAlert,
              cs.error,
            ),
          );
          widgets.add(
            buttons([
              UpdateButton(
                l.appUpdateDownloadAgain,
                u.waitingForReplies ? null : u.download,
                tonal: true,
              ),
              u.waitingForReplies
                  ? UpdateButton(l.homePageCancel, u.cancelWaiting)
                  : UpdateButton(
                      l.retry,
                      () => runUpdateInstall(context),
                      primary: true,
                    ),
            ], leading: later),
          );
        case UpdatePhase.manual:
          widgets.add(
            section(
              l.appUpdateManual,
              switch (u.platform.target) {
                UpdateTarget.macos => l.appUpdateManualMac,
                UpdateTarget.linuxAppImage => l.appUpdateManualLinux,
                _ => l.appUpdateManualDesktop,
              },
              LucideIcons.info,
              context.appColors.warning,
            ),
          );
          widgets.add(
            buttons([
              later,
              UpdateButton(
                u.platform.target == UpdateTarget.linuxAppImage
                    ? l.appUpdateOpenFolder
                    : l.appUpdateOpenPackage,
                () => runUpdateInstall(context),
                primary: true,
                icon: LucideIcons.folderOpen,
              ),
            ]),
          );
        case UpdatePhase.installing:
          widgets.addAll([
            Text(
              l.appUpdateInstalling(u.release!.version),
              textAlign: TextAlign.center,
            ),
            const LinearProgressIndicator(),
          ]);
          if (u.platform.target != UpdateTarget.android) {
            widgets.add(Text(l.appUpdateReopen, textAlign: TextAlign.center));
          }
        case UpdatePhase.idle:
          break;
      }
    }
    if (u.openFailed) {
      widgets.add(
        Text(l.appUpdateOpenFailed, style: TextStyle(color: cs.error)),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: widgets,
    );
  }
}
