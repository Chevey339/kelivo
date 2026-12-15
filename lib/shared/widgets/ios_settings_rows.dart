import 'package:flutter/material.dart';

import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/theme/app_font_weights.dart';
import 'package:Kelivo/utils/platform_utils.dart';

/// Keeps the detail at the end of the row when it fits, or below the label.
class IosRowLabelAndDetail extends StatelessWidget {
  const IosRowLabelAndDetail({
    super.key,
    required this.label,
    required this.detail,
  });

  final Widget label;
  final Widget detail;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 2,
    children: [label, detail],
  );
}

/// Settings-style rows matching Backup (`_iosNavRow` / `_iosSwitchRow` /
/// `_iosDivider` / `header()` / snapshot footer) and World Book
/// (`_IosEntryRow`). Leading icon is a plain 20px [Icon] in a 36-wide slot —
/// no tinted well.
class IosNavRow extends StatelessWidget {
  const IosNavRow({
    super.key,
    this.icon,
    this.leading,
    required this.label,
    this.subtitle,
    this.caption,
    this.subtitleMaxLines = 1,
    this.detailText,
    this.labelTrailing,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.destructive = false,
    this.labelWeight,
    this.labelMaxLines = 1,
    this.iconColor,
    this.haptics = true,
    this.focusable = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
  });

  final IconData? icon;

  /// Custom content in the existing icon slot, such as a file thumbnail.
  final Widget? leading;
  final String label;
  final String? subtitle;

  /// Extra muted line under [subtitle] (12 / α0.55), e.g. usage counts.
  final String? caption;

  /// `null` lets a long subtitle wrap. Defaults to one line with ellipsis.
  final int? subtitleMaxLines;

  /// A mobile row can place a long detail below its label.
  final String? detailText;
  final Widget? labelTrailing;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool destructive;

  /// `null` matches Backup (no weight). World Book rows pass
  /// [AppFontWeights.medium].
  final FontWeight? labelWeight;

  /// Line limit for a dedicated label column. Mobile label/detail pairs wrap.
  final int? labelMaxLines;
  final Color? iconColor;
  final bool haptics;
  final bool focusable;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final baseColor = destructive
        ? cs.error
        : cs.onSurface.withValues(alpha: 0.9);
    final resolvedIconColor = iconColor ?? baseColor;
    final interactive = onTap != null || onLongPress != null;
    final wrapDetail =
        detailText != null &&
        labelTrailing == null &&
        PlatformUtils.isMobileTarget;
    final nameLines = labelTrailing != null || wrapDetail
        ? null
        : labelMaxLines;
    final name = Text(
      label,
      style: TextStyle(fontSize: 15, color: baseColor, fontWeight: labelWeight),
      maxLines: nameLines,
      overflow: nameLines == null
          ? TextOverflow.visible
          : TextOverflow.ellipsis,
    );
    final content = subtitle == null && caption == null
        ? name
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              name,
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: TextStyle(
                    fontSize: 13,
                    color: cs.onSurface.withValues(alpha: 0.6),
                  ),
                  maxLines: subtitleMaxLines,
                  overflow: subtitleMaxLines == null
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                ),
              if (caption != null)
                Text(
                  caption!,
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurface.withValues(alpha: 0.55),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          );
    final detail = detailText == null
        ? null
        : Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: Text(
              detailText!,
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withValues(alpha: 0.6),
              ),
            ),
          );

    return IosCardPress(
      baseColor: Colors.transparent,
      borderRadius: BorderRadius.zero,
      pressedBlendStrength: focusable ? null : 0,
      focusable: focusable,
      pressedScale: 1.0,
      haptics: interactive && haptics,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            if (icon != null || leading != null) ...[
              SizedBox(
                width: 36,
                child: leading != null
                    ? Center(child: leading)
                    : Icon(icon, size: 20, color: resolvedIconColor),
              ),
              const SizedBox(width: 12),
            ],
            if (detail != null && wrapDetail)
              Expanded(
                child: IosRowLabelAndDetail(label: content, detail: detail),
              )
            else ...[
              Expanded(child: content),
              ?labelTrailing,
              ?detail,
            ],
            if (trailing != null)
              trailing!
            else if (onTap != null)
              Icon(Lucide.ChevronRight, size: 16, color: baseColor),
          ],
        ),
      ),
    );
  }
}

/// Switch row matching Backup `_iosSwitchRow` (padding h12 v2).
class IosSwitchRow extends StatelessWidget {
  const IosSwitchRow({
    super.key,
    this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    this.onLongPress,
    this.destructive = false,
    this.iconColor,
    this.subtitle,
    this.labelTrailing,
    this.focusable = false,
    this.padding,
  });

  final IconData? icon;
  final String label;
  final String? subtitle;
  final Widget? labelTrailing;
  final bool value;
  final ValueChanged<bool> onChanged;
  final VoidCallback? onLongPress;
  final bool destructive;
  final Color? iconColor;
  final bool focusable;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final baseColor = destructive
        ? cs.error
        : cs.onSurface.withValues(alpha: 0.9);
    final resolvedIconColor = iconColor ?? baseColor;
    final hasSubtitle = subtitle != null && subtitle!.isNotEmpty;

    return IosCardPress(
      baseColor: Colors.transparent,
      borderRadius: BorderRadius.zero,
      pressedBlendStrength: focusable ? null : 0,
      focusable: focusable,
      pressedScale: 1.0,
      haptics: true,
      onTap: () => onChanged(!value),
      onLongPress: onLongPress,
      child: Padding(
        padding:
            padding ??
            EdgeInsets.symmetric(
              horizontal: 12,
              vertical: hasSubtitle ? 11 : 2,
            ),
        child: Row(
          children: [
            if (icon != null) ...[
              SizedBox(
                width: 36,
                child: Icon(icon, size: 20, color: resolvedIconColor),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: hasSubtitle
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: TextStyle(fontSize: 15, color: baseColor),
                        ),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    )
                  : Text(
                      label,
                      style: TextStyle(fontSize: 15, color: baseColor),
                    ),
            ),
            if (labelTrailing != null) labelTrailing!,
            IosSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// Hairline between settings rows. Indent 54 = 12 pad + 36 icon + 12 gap.
/// Matches Backup / World Book `_iosDivider`.
class IosRowDivider extends StatelessWidget {
  const IosRowDivider({super.key, this.indent = 54});

  final double indent;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Divider(
      height: 6,
      thickness: 0.6,
      indent: indent,
      endIndent: 12,
      color: cs.outlineVariant.withValues(alpha: 0.18),
    );
  }
}

/// Section label matching Backup `header()`.
class IosSectionHeader extends StatelessWidget {
  const IosSectionHeader({super.key, required this.text, this.first = false});

  final String text;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, first ? 2 : 18, 12, 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: AppFontWeights.semibold,
          color: cs.onSurface.withValues(alpha: 0.8),
        ),
      ),
    );
  }
}

/// Hint under a section matching Backup local-snapshot footer.
class IosSectionFooter extends StatelessWidget {
  const IosSectionFooter({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          height: 1.45,
          color: cs.onSurface.withValues(alpha: 0.55),
        ),
      ),
    );
  }
}
