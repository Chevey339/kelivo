import 'package:flutter/material.dart';

import '../../../core/models/sidebar_layout.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../theme/app_font_weights.dart';
import '../../settings/pages/settings_page.dart';
import 'mobile_sidebar_entries.dart';
import 'mobile_sidebar_profile_sheet.dart';

class SidebarUserBar extends StatelessWidget {
  const SidebarUserBar({
    super.key,
    required this.name,
    required this.embedded,
    required this.entries,
    required this.onOpen,
    required this.onEditAvatar,
    required this.onEditName,
    this.desktop = false,
    this.creationSelected = false,
  });

  final String name;
  final bool embedded;
  final Map<SidebarEntry, SidebarVisibility> entries;
  final ValueChanged<SidebarEntry> onOpen;
  final ValueChanged<BuildContext> onEditAvatar;
  final VoidCallback onEditName;
  final bool desktop, creationSelected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final icons = sidebarEntriesWithVisibility(
      entries,
      SidebarVisibility.show,
    ).where((entry) => !sidebarSearchRowEntries.contains(entry)).toList();
    final compact = !desktop && entries.isNotEmpty;
    final actionWidth = compact ? MobileSidebarEntryIcon.compactWidth : 45.0;
    final actionGap = compact ? 2.0 : 4.0;
    final nameGap = compact ? 8.0 : 20.0;
    final afterName = compact ? 2.0 : 8.0;
    final nameStyle = DefaultTextStyle.of(context).style.copyWith(
      fontSize: desktop ? 14 : 16,
      fontWeight: AppFontWeights.emphasis,
      color: cs.onSurface,
    );
    final nameLabel = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: nameStyle,
    );
    return Container(
      color: embedded ? Colors.transparent : cs.surface,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fixedWidth =
              46 + actionWidth; // Avatar, left inset and Settings.
          final iconSlot = actionWidth + actionGap;
          final slots = ((constraints.maxWidth - fixedWidth) ~/ iconSlot).clamp(
            0,
            3,
          );
          var shownCount = icons.length.clamp(0, slots.clamp(0, 2));
          if (icons.length > shownCount ||
              entries.containsValue(SidebarVisibility.more)) {
            shownCount = shownCount.clamp(0, (slots - 1).clamp(0, 2));
          }
          final more = mobileSidebarOverflow(entries, iconLimit: shownCount);
          final occupied = shownCount + (more.isNotEmpty ? 1 : 0);
          final nameSpace =
              constraints.maxWidth - fixedWidth - occupied * iconSlot;
          final hideName = desktop
              ? occupied >= 3 || nameSpace < 50
              : nameSpace <= nameGap + afterName;
          return Row(
            children: [
              const SizedBox(width: 6),
              if (desktop) ...[
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onEditAvatar(context),
                  child: SidebarUserAvatar(name: name),
                ),
                if (hideName)
                  const Spacer()
                else ...[
                  const SizedBox(width: 20),
                  Expanded(
                    child: IosCardPress(
                      borderRadius: BorderRadius.circular(6),
                      baseColor: Colors.transparent,
                      padding: EdgeInsets.zero,
                      onTap: onEditName,
                      child: SizedBox(
                        height: 45,
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: nameLabel,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ] else ...[
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Semantics(
                      button: true,
                      label: l10n.sideDrawerProfileTitle,
                      child: IosCardPress(
                        focusable: true,
                        baseColor: Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => showMobileSidebarProfile(
                          context,
                          onEditAvatar: onEditAvatar,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 45),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ExcludeSemantics(
                                child: SidebarUserAvatar(name: name),
                              ),
                              if (!hideName) ...[
                                SizedBox(width: nameGap),
                                Flexible(child: nameLabel),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!hideName) SizedBox(width: afterName),
              ],
              for (final entry in icons.take(shownCount)) ...[
                MobileSidebarEntryIcon(
                  entry: entry,
                  compact: compact,
                  selected: entry == SidebarEntry.media && creationSelected,
                  onTap: () => onOpen(entry),
                ),
                SizedBox(width: actionGap),
              ],
              if (more.isNotEmpty) ...[
                IosIconButton(
                  icon: Lucide.Ellipsis,
                  shape: desktop ? BoxShape.rectangle : BoxShape.circle,
                  size: 22,
                  minSize: actionWidth,
                  padding: compact
                      ? MobileSidebarEntryIcon.compactPadding
                      : const EdgeInsets.all(6),
                  semanticLabel: l10n.sidebarMore,
                  onTap: () => showMobileSidebarMore(
                    context,
                    onOpen,
                    iconLimit: shownCount,
                    allowCreation: entries.containsKey(SidebarEntry.media),
                  ),
                ),
                SizedBox(width: actionGap),
              ],
              IosIconButton(
                icon: Lucide.Settings,
                shape: desktop ? BoxShape.rectangle : BoxShape.circle,
                size: 22,
                minSize: actionWidth,
                padding: compact
                    ? MobileSidebarEntryIcon.compactPadding
                    : const EdgeInsets.all(10),
                semanticLabel: l10n.desktopNavSettingsTooltip,
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const SettingsPage()),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
