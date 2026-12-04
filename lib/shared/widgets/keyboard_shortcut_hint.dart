import 'package:flutter/material.dart';

import '../../theme/app_semantic_colors.dart';

/// Keycaps and their action label in a desktop panel footer.
class KeyboardShortcutHint extends StatelessWidget {
  const KeyboardShortcutHint(this.keys, this.label, {super.key});

  final List<Object> keys;
  final String label;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final keyColor = cs.onSurface.withValues(alpha: .66);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final key in keys)
            Container(
              height: 18,
              constraints: const BoxConstraints(minWidth: 18),
              margin: const EdgeInsetsDirectional.only(end: 4),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.appColors.surfaceFill,
                borderRadius: BorderRadius.circular(5),
              ),
              // Arrow and return glyphs are missing from some system fonts.
              child: switch (key) {
                final IconData icon => Icon(icon, size: 11, color: keyColor),
                _ => Text(
                  '$key',
                  style: TextStyle(fontSize: 11, height: 1, color: keyColor),
                ),
              },
            ),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurface.withValues(alpha: .46),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
