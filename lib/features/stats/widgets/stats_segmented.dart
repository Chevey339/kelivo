import 'package:flutter/material.dart';

import '../../../shared/widgets/segmented_tabs.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// The app's segmented control at the size the statistics cards use.
class StatsSegmented<T> extends StatelessWidget {
  const StatsSegmented({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.expand = false,
    this.iconOf,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onChanged;
  final bool expand;
  final IconData? Function(T value)? iconOf;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SegmentedTabs(
      tabs: [
        for (final value in values)
          SegmentedTab(label: labelOf(value), icon: iconOf?.call(value)),
      ],
      index: values.indexOf(selected),
      onChanged: (index) => onChanged(values[index]),
      expand: expand,
      height: 36,
      backgroundColor: context.appColors.surfaceCardFill,
      selectedColor: cs.onSurface.withValues(alpha: 0.12),
      selectedForegroundColor: cs.onSurface,
      foregroundColor: cs.onSurface.withValues(alpha: 0.62),
    );
  }
}
