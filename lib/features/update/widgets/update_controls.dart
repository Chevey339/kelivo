import 'package:flutter/material.dart';

import '../../../core/providers/update_provider.dart';
import '../../../theme/app_semantic_colors.dart';

const updateDetailsRouteName = 'kelivo-update-details';

String updateSize(int bytes) => '${(bytes / 1000000).toStringAsFixed(1)} MB';
String updateProgress(UpdateProvider u) =>
    '${(u.progress * 100).floor()}% · ${(u.received / 1000000).toStringAsFixed(1)} / ${updateSize(u.total)}';

class UpdateSheetHandle extends StatelessWidget {
  const UpdateSheetHandle({super.key});
  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 36,
      height: 5,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(3),
      ),
    ),
  );
}

class UpdateButton extends StatelessWidget {
  const UpdateButton(
    this.label,
    this.onTap, {
    super.key,
    this.primary = false,
    this.tonal = false,
    this.wide = false,
    this.icon,
  });
  final String label;
  final VoidCallback? onTap;
  final bool primary, tonal, wide;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: wide ? double.infinity : null,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: primary
              ? cs.onPrimary
              : tonal
              ? cs.onSurface
              : cs.onSurfaceVariant,
          backgroundColor: primary
              ? cs.primary
              : tonal
              ? context.appColors.surfaceFill
              : Colors.transparent,
          padding: EdgeInsets.symmetric(
            horizontal: primary || tonal ? 16 : 8,
            vertical: 8,
          ),
          minimumSize: Size(0, wide ? 48 : 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: TextStyle(
            fontSize: wide ? 16 : 14,
            fontWeight: wide ? FontWeight.w600 : FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(wide ? 14 : 12),
          ),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            if (icon != null) Icon(icon, size: wide ? 18 : 16),
            Text(label, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
