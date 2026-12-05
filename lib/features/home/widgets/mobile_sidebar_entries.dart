import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/sidebar_layout.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_sheet.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/sidebar_entry_labels.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../settings/pages/sidebar_settings_page.dart';

const sidebarExpandCurve = Cubic(.32, .72, 0, 1);

Map<SidebarEntry, SidebarVisibility> availableMobileSidebarEntries(
  SettingsProvider settings, {
  required bool allowCreation,
}) => allowCreation
    ? settings.mobileSidebarEntries
    : {
        for (final entry in settings.mobileSidebarEntries.entries)
          if (entry.key != SidebarEntry.media) entry.key: entry.value,
      };

void _showEntryActions(
  BuildContext context,
  SidebarEntry entry, {
  VoidCallback? openSettings,
}) {
  final settings = context.read<SettingsProvider>();
  final l10n = AppLocalizations.of(context)!;
  showMobileActionSheet(
    context,
    title: entry.label(l10n),
    items: [
      for (final value in SidebarVisibility.values)
        ActionSheetItem(
          icon: switch (value) {
            SidebarVisibility.show => Lucide.Eye,
            SidebarVisibility.more => Lucide.Ellipsis,
            SidebarVisibility.hidden => Lucide.EyeOff,
          },
          label: value.menuLabel(l10n),
          checked: value == settings.mobileSidebarEntries[entry],
          onTap: () => settings.setMobileSidebarEntries({
            ...settings.mobileSidebarEntries,
            entry: value,
          }),
        ),
      ActionSheetItem(
        icon: Lucide.Settings2,
        label: l10n.sidebarCustomize,
        onTap:
            openSettings ??
            () {
              if (context.mounted) openSidebarSettings(context);
            },
      ),
    ],
  );
}

enum _Customize { open }

void _showCustomizeActions(BuildContext context, {VoidCallback? openSettings}) {
  final settings = context.read<SettingsProvider>();
  final l10n = AppLocalizations.of(context)!;
  showMobileActionSheet(
    context,
    title: l10n.sidebarCustomize,
    items: [
      ActionSheetItem(
        icon: Lucide.EyeOff,
        label: l10n.sidebarHideCustomize,
        onTap: () => settings.setShowSidebarCustomizeInMore(false),
      ),
      ActionSheetItem(
        icon: Lucide.Settings2,
        label: l10n.sidebarOpenSettings,
        onTap:
            openSettings ??
            () {
              if (context.mounted) openSidebarSettings(context);
            },
      ),
    ],
  );
}

class MobileSidebarEntries extends StatefulWidget {
  const MobileSidebarEntries({
    super.key,
    required this.entries,
    required this.onOpen,
    this.creationSelected = false,
  });

  final Map<SidebarEntry, SidebarVisibility> entries;
  final ValueChanged<SidebarEntry> onOpen;
  final bool creationSelected;

  @override
  State<MobileSidebarEntries> createState() => _MobileSidebarEntriesState();
}

class _MobileSidebarEntriesState extends State<MobileSidebarEntries> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final settings = context.watch<SettingsProvider>();
    final entries = widget.entries;
    final visible = sidebarEntriesWithVisibility(
      entries,
      SidebarVisibility.show,
    );
    final more = sidebarEntriesWithVisibility(entries, SidebarVisibility.more);
    final customize = settings.showSidebarCustomizeInMore;
    final hasMore = more.isNotEmpty || customize;
    if (visible.isEmpty && !hasMore) return const SizedBox.shrink();

    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 340);
    Widget row(SidebarEntry entry, {bool nested = false}) => _EntryRow(
      icon: entry.icon,
      label: entry.label(l10n),
      muted: nested,
      selected: entry == SidebarEntry.media && widget.creationSelected,
      unread: entry == SidebarEntry.media && !settings.mediaEntrySeen,
      onTap: () => widget.onOpen(entry),
      onLongPress: (context) => _showEntryActions(context, entry),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Column(
        children: [
          for (final entry in visible) ...[
            row(entry),
            if (entry != visible.last || hasMore) const SizedBox(height: 2),
          ],
          if (hasMore) ...[
            Semantics(
              expanded: _expanded,
              child: _EntryRow(
                icon: Lucide.Ellipsis,
                label: l10n.sidebarMore,
                trailing: AnimatedRotation(
                  turns: _expanded ? .5 : 0,
                  duration: duration,
                  curve: sidebarExpandCurve,
                  child: Icon(
                    Lucide.ChevronDown,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                onTap: () => setState(() => _expanded = !_expanded),
              ),
            ),
            AnimatedSize(
              duration: duration,
              curve: sidebarExpandCurve,
              alignment: Alignment.topCenter,
              child: _expanded
                  ? Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: 10,
                        top: 2,
                      ),
                      child: Column(
                        children: [
                          for (final entry in more) row(entry, nested: true),
                          if (customize)
                            _EntryRow(
                              icon: Lucide.panelLeft,
                              label: l10n.sidebarCustomize,
                              muted: true,
                              onTap: () => openSidebarSettings(context),
                              onLongPress: _showCustomizeActions,
                            ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.trailing,
    this.muted = false,
    this.selected = false,
    this.unread = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final ValueChanged<BuildContext>? onLongPress;
  final Widget? trailing;
  final bool muted, selected, unread;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = selected
        ? cs.primary
        : muted
        ? cs.onSurfaceVariant
        : cs.onSurface;
    return SizedBox(
      height: 40,
      child: IosCardPress(
        focusable: true,
        baseColor: selected
            ? cs.primary.withValues(
                alpha: cs.brightness == Brightness.dark ? .16 : .12,
              )
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        onLongPress: onLongPress == null ? null : () => onLongPress!(context),
        child: Row(
          children: [
            SidebarEntryGlyph(
              icon: icon,
              size: 18,
              color: color,
              unread: unread,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: color),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

class MobileSidebarEntryIcon extends StatelessWidget {
  const MobileSidebarEntryIcon({
    super.key,
    required this.entry,
    required this.onTap,
    this.selected = false,
    this.compact = false,
  });

  static const compactWidth = 36.0;
  static const compactPadding = EdgeInsets.symmetric(
    horizontal: 6,
    vertical: 11,
  );

  final SidebarEntry entry;
  final VoidCallback onTap;
  final bool selected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final history = sidebarSearchRowEntries.contains(entry);
    final cs = Theme.of(context).colorScheme;
    final unread =
        entry == SidebarEntry.media &&
        !context.watch<SettingsProvider>().mediaEntrySeen;
    final button = IosIconButton(
      key: ValueKey(entry),
      shape: compact ? BoxShape.circle : BoxShape.rectangle,
      builder: (color) => SidebarEntryGlyph(
        icon: entry.icon,
        size: history ? 20 : 22,
        color: color,
        unread: unread,
      ),
      color: selected ? cs.primary : null,
      size: history ? 20 : 22,
      minSize: compact ? compactWidth : (history ? 44 : 45),
      padding: compact ? compactPadding : EdgeInsets.all(history ? 8 : 10),
      semanticLabel: entry.label(AppLocalizations.of(context)!),
      onTap: onTap,
      onLongPress: () => _showEntryActions(context, entry),
    );
    if (!selected) return button;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.primary.withValues(
          alpha: cs.brightness == Brightness.dark ? .16 : .12,
        ),
      ),
      child: button,
    );
  }
}

List<SidebarEntry> mobileSidebarOverflow(
  Map<SidebarEntry, SidebarVisibility> entries, {
  required int iconLimit,
}) {
  final overflow = sidebarEntriesWithVisibility(entries, SidebarVisibility.show)
      .where((entry) => !sidebarSearchRowEntries.contains(entry))
      .skip(iconLimit)
      .toSet();
  return [
    for (final entry in entries.entries)
      if (entry.value == SidebarVisibility.more || overflow.contains(entry.key))
        entry.key,
  ];
}

Future<void> showMobileSidebarMore(
  BuildContext context,
  ValueChanged<SidebarEntry> onOpen, {
  required int iconLimit,
  bool allowCreation = true,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final selection = await showFormSheet<Object>(
    context,
    builder: (context) {
      final settings = context.watch<SettingsProvider>();
      final entries = mobileSidebarOverflow(
        availableMobileSidebarEntries(settings, allowCreation: allowCreation),
        iconLimit: iconLimit,
      );
      final cs = Theme.of(context).colorScheme;
      return FormSheet(
        title: l10n.sidebarMore,
        titleAction: IosTextButton(
          label: l10n.commonClose,
          onPressed: () => Navigator.of(context).pop(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          if (entries.isNotEmpty)
            Container(
              width: double.infinity,
              padding: EdgeInsets.only(
                bottom: settings.showSidebarCustomizeInMore ? 14 : 0,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) => Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in entries)
                      Builder(
                        builder: (context) => SizedBox(
                          width: (constraints.maxWidth - 24) / 4,
                          child: IosCardPress(
                            focusable: true,
                            baseColor: Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            onTap: () => Navigator.of(context).pop(entry),
                            onLongPress: () => _showEntryActions(
                              context,
                              entry,
                              openSettings: () {
                                if (context.mounted) {
                                  Navigator.of(context).pop(_Customize.open);
                                }
                              },
                            ),
                            child: Column(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: context.appColors.surfaceFill,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: SidebarEntryGlyph(
                                    icon: entry.icon,
                                    size: 21,
                                    color: cs.onSurface,
                                    unread:
                                        entry == SidebarEntry.media &&
                                        !settings.mediaEntrySeen,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  entry.label(l10n),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (settings.showSidebarCustomizeInMore)
            Material(
              color: context.appColors.surfaceFill,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: IosNavRow(
                  label: l10n.sidebarCustomize,
                  icon: Lucide.panelLeft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 10,
                  ),
                  onTap: () => Navigator.of(context).pop(_Customize.open),
                  onLongPress: () => _showCustomizeActions(
                    context,
                    openSettings: () {
                      if (context.mounted) {
                        Navigator.of(context).pop(_Customize.open);
                      }
                    },
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
  if (!context.mounted) return;
  if (selection is SidebarEntry) {
    onOpen(selection);
  } else if (selection == _Customize.open) {
    openSidebarSettings(context);
  }
}
