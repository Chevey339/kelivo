import 'package:flutter/cupertino.dart' show CupertinoScrollbar;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:intl/intl.dart' show DateFormat;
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
    final (release, from, size, store) = context.select(
      (UpdateProvider u) => (
        whatsNew ? u.installed : u.release,
        whatsNew ? u.previousVersion : u.currentVersion,
        whatsNew ? 0 : u.total,
        !whatsNew && u.platform.target == UpdateTarget.appStore,
      ),
    );
    if (release == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context);
    final meta = [
      l.appUpdateDate(DateFormat.MMMd(locale.toString()).format(release.date)),
      if (size > 0) updateSize(size),
      if (store) 'App Store',
    ].join(' · ');
    final inset = desktop ? 24.0 : 20.0;
    final dark = cs.brightness == Brightness.dark;
    final secondary = cs.onSurface.withValues(alpha: dark ? .68 : .66);
    final tertiary = cs.onSurface.withValues(alpha: .50);
    final header = Padding(
      padding: EdgeInsets.fromLTRB(inset, desktop ? 24 : 8, inset, 16),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image(
              image: updateDetailsIcon(context),
              width: updateDetailsIconSize,
              height: updateDetailsIconSize,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    whatsNew
                        ? l.appUpdateNotes(release.version)
                        : 'Kelivo ${release.version}',
                    style: TextStyle(
                      fontSize: 18,
                      height: 24 / 18,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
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
                          color: updatePanelFill(context),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            '$from → ${release.version}',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontSize: 12,
                              height: 20 / 12,
                              fontWeight: FontWeight.w500,
                              color: cs.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    Text(
                      meta,
                      style: TextStyle(
                        fontSize: 13,
                        height: 20 / 13,
                        fontWeight: FontWeight.w400,
                        color: secondary,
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
    final headerRule = Divider(
      indent: inset,
      endIndent: inset,
      height: 1,
      thickness: 1,
      color: (dark ? Colors.white : Colors.black).withValues(
        alpha: dark ? .09 : .07,
      ),
    );
    final notes = release.notes[locale.languageCode == 'zh' ? 'zh' : 'en']!;
    final lineHeight = desktop ? 20.0 : 22.0;
    final textSize = desktop ? 14.0 : 15.0;
    final bulletTop =
        (MediaQuery.textScalerOf(context).scale(textSize) *
                lineHeight /
                textSize -
            4) /
        2;
    final sections = <WidgetBuilder>[
      for (final section in notes) ...[
        (_) => const SizedBox(height: 16),
        if (section.title?.isNotEmpty == true)
          (_) => Padding(
            padding: EdgeInsets.fromLTRB(inset, 0, inset, 8),
            child: Semantics(
              header: true,
              child: Text(
                section.title!,
                style: TextStyle(
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w600,
                  color: tertiary,
                ),
              ),
            ),
          ),
        for (final (index, item) in section.items.indexed)
          (_) => Padding(
            padding: EdgeInsets.fromLTRB(inset, index == 0 ? 0 : 8, inset, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(4, bulletTop, 8, 0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: tertiary,
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox.square(dimension: 4),
                  ),
                ),
                Expanded(
                  child: Text(
                    item,
                    style: TextStyle(
                      fontSize: textSize,
                      height: lineHeight / textSize,
                      fontWeight: FontWeight.w400,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ];
    final footer = Padding(
      padding: EdgeInsets.fromLTRB(inset, 16, inset, desktop ? 20 : 8),
      child: _UpdateActions(desktop: desktop, whatsNew: whatsNew),
    );
    final handle = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragEnd: (drag) {
        if ((drag.primaryVelocity ?? 0) > 100) Navigator.of(context).pop();
      },
      child: const Padding(
        padding: EdgeInsets.only(top: 8, bottom: 8),
        child: UpdateSheetHandle(),
      ),
    );
    final heading = [if (!desktop) handle, header, headerRule];
    return LayoutBuilder(
      builder: (context, panel) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: LayoutBuilder(
              builder: (context, available) {
                // Keep actions reachable. Let the heading scroll with the notes
                // when wrapping or a tall action area leaves little reading room.
                if (available.maxHeight < 320 ||
                    MediaQuery.textScalerOf(context).scale(14) > 20) {
                  return _UpdateScrollView(
                    inset: inset,
                    heading: heading,
                    entries: sections,
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...heading,
                    Flexible(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: desktop ? 303 : 311,
                        ),
                        child: _UpdateScrollView(
                          inset: inset,
                          entries: sections,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: panel.maxHeight * .55),
            child: SingleChildScrollView(primary: false, child: footer),
          ),
        ],
      ),
    );
  }
}

class _UpdateScrollView extends StatelessWidget {
  const _UpdateScrollView({
    required this.inset,
    required this.entries,
    this.heading = const [],
  });

  final double inset;
  final List<WidgetBuilder> entries;
  final List<Widget> heading;

  @override
  Widget build(BuildContext context) {
    final controller = PrimaryScrollController.of(context);
    final surface = updatePanelSurface(context);
    const fadeHeight = 48.0;
    return Focus(
      child: Builder(
        builder: (context) {
          final focused =
              Focus.of(context).hasPrimaryFocus &&
              FocusManager.instance.highlightMode ==
                  FocusHighlightMode.traditional;
          return Stack(
            fit: StackFit.expand,
            children: [
              CupertinoScrollbar(
                controller: controller,
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(
                    context,
                  ).copyWith(scrollbars: false),
                  child: ListView.builder(
                    primary: true,
                    // Lay out the visible notes and the next couple of lines
                    // when the panel opens. These static rows scroll together.
                    scrollCacheExtent: const ScrollCacheExtent.pixels(48),
                    addAutomaticKeepAlives: false,
                    addRepaintBoundaries: false,
                    // At the end of a long release the last line can scroll clear of the fade.
                    padding: const EdgeInsets.only(bottom: fadeHeight),
                    itemCount: heading.length + entries.length,
                    itemBuilder: (context, index) => index < heading.length
                        ? heading[index]
                        : entries[index - heading.length](context),
                  ),
                ),
              ),
              PositionedDirectional(
                start: inset,
                end: inset,
                bottom: 0,
                height: fadeHeight,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [surface.withValues(alpha: 0), surface],
                      ),
                    ),
                  ),
                ),
              ),
              if (focused)
                PositionedDirectional(
                  start: 2,
                  top: 2,
                  bottom: 2,
                  width: 2,
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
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
            iconAfter: store && !desktop,
          );
          if (desktop) {
            widgets.add(buttons([later, action], leading: skip));
          } else {
            widgets.addAll([
              action,
              Row(
                spacing: 8,
                children: [
                  Expanded(child: skip),
                  Expanded(child: later),
                ],
              ),
            ]);
          }
        case UpdatePhase.downloading:
          final cancel = UpdateButton(
            l.appUpdateCancelDownload,
            u.cancelDownload,
          );
          final background = UpdateButton(
            l.appUpdateBackground,
            close,
            tonal: true,
          );
          widgets.addAll([
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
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
                      style: TextStyle(
                        fontSize: 13,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                LinearProgressIndicator(
                  value: u.progress,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
              ],
            ),
            if (desktop)
              buttons([background], leading: cancel)
            else
              Row(
                spacing: 8,
                children: [
                  Expanded(child: cancel),
                  Expanded(child: background),
                ],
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
      spacing: desktop ? 12 : 8,
      children: widgets,
    );
  }
}
