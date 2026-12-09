import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart';
import '../../../theme/app_font_weights.dart';

class TitleGenerationTiming extends StatelessWidget {
  const TitleGenerationTiming({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.titleModelAutoTiming,
          style: TextStyle(fontWeight: AppFontWeights.semibold),
        ),
        const SizedBox(height: 8),
        SlidingSegmentedTabs(
          fitLabels: true,
          tabs: [
            SegmentedTab(label: l10n.titleModelAfterFirstMessage),
            SegmentedTab(label: l10n.titleModelAfterFirstReply),
          ],
          index: settings.titleOnFirstMessage ? 0 : 1,
          onChanged: (index) => settings.setTitleOnFirstMessage(index == 0),
        ),
      ],
    );
  }
}
