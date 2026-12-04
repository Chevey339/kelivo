import 'package:flutter/material.dart';

import '../../../shared/widgets/segmented_tabs.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart'
    show SlidingSegmentedTabs;
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';

/// The app's segmented control at the size the statistics cards use.
class StatsSegmented<T> extends StatelessWidget {
  const StatsSegmented({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
    this.expand = false,
    this.fitLabels = false,
    this.allowReselect = false,
    this.iconOf,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onChanged;
  final bool expand;

  /// Fill the available width, wrapping the segments when their labels need it.
  final bool fitLabels;
  final bool allowReselect;
  final IconData? Function(T value)? iconOf;

  @override
  Widget build(BuildContext context) {
    final foreground = Theme.of(context).colorScheme.onSurface;
    final background = context.appColors.surfaceCardFill;
    final selectedFill = foreground.withValues(alpha: 0.12);
    final inactive = foreground.withValues(alpha: 0.62);
    final tabs = [
      for (final value in values)
        SegmentedTab(label: labelOf(value), icon: iconOf?.call(value)),
    ];
    final index = values.indexOf(selected);
    void select(int index) => onChanged(values[index]);

    if (fitLabels) {
      return SlidingSegmentedTabs(
        tabs: tabs,
        index: index,
        onChanged: select,
        allowReselect: allowReselect,
        fitLabels: true,
        height: 36,
        trackPadding: 4,
        borderRadius: 12,
        labelStyle: TextStyle(fontWeight: AppFontWeights.semibold),
        backgroundColor: background,
        selectedColor: selectedFill,
        selectedForegroundColor: foreground,
        foregroundColor: inactive,
      );
    }
    return SegmentedTabs(
      tabs: tabs,
      index: index,
      onChanged: select,
      allowReselect: allowReselect,
      expand: expand,
      height: 36,
      backgroundColor: background,
      selectedColor: selectedFill,
      selectedForegroundColor: foreground,
      foregroundColor: inactive,
    );
  }
}
