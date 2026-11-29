import 'package:flutter/material.dart';
import '../../../theme/app_font_weights.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';

class StatsSectionCard extends StatelessWidget {
  const StatsSectionCard({
    super.key,
    required this.child,
    this.title,
    this.trailing,
  });

  final String? title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null || trailing != null) ...[
            // The trailing control sits at the right edge at its own width,
            // and drops under the title when the two do not fit one line.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                if (title != null)
                  Text(
                    title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cs.onSurface.withValues(alpha: 0.92),
                      fontSize: 15,
                      height: 1.35,
                      fontWeight: AppFontWeights.emphasis,
                    ),
                  ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

/// Secondary text inside a statistics card.
TextStyle statsSubStyle(BuildContext context, {double size = 12}) => TextStyle(
  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62),
  fontSize: size,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// Figures line up in columns across the page.
TextStyle statsNumberStyle(
  BuildContext context, {
  double size = 13,
  FontWeight? weight,
}) => TextStyle(
  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.92),
  fontSize: size,
  fontWeight: weight,
  fontFeatures: const [FontFeature.tabularFigures()],
);
