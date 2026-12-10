import 'package:flutter/material.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/adaptive_form.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../utils/platform_utils.dart';
import '../utils/stats_format.dart';
import 'stats_model_card.dart';
import 'stats_section_card.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

class StatsRankEntry {
  const StatsRankEntry({
    required this.label,
    required this.count,
    required this.leading,
  });

  final String label;
  final int count;
  final Widget leading;
}

/// A ranking of what the chat history holds: the busiest five, and the rest
/// behind "show all" (a page on a phone, a dialog on wider screens).
class StatsRankCard extends StatelessWidget {
  const StatsRankCard({
    super.key,
    required this.title,
    required this.leftHeader,
    required this.rightHeader,
    required this.entries,
  });

  static const _collapsed = 5;

  final String title;
  final String leftHeader;
  final String rightHeader;

  /// Busiest first.
  final List<StatsRankEntry> entries;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return StatsSectionCard(
      title: title,
      trailing: entries.length > _collapsed
          ? StatsLink(
              label: l10n.statsPageShowAll,
              onTap: () => _showAll(context),
            )
          : null,
      child: _RankList(
        leftHeader: leftHeader,
        rightHeader: rightHeader,
        entries: entries.take(_collapsed).toList(),
      ),
    );
  }

  void _showAll(BuildContext context) {
    final list = _RankList(
      leftHeader: leftHeader,
      rightHeader: rightHeader,
      entries: entries,
    );
    if (PlatformUtils.isDesktopTarget ||
        MediaQuery.sizeOf(context).width >= 560) {
      showDialog<void>(
        context: context,
        builder: (_) =>
            AdaptiveForm(desktop: true, title: title, children: [list]),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(
            leading: IosIconButton(
              icon: Lucide.backArrow(context),
              minSize: 44,
              size: 22,
              tooltip: AppLocalizations.of(context)!.settingsPageBackButton,
              onTap: () => Navigator.of(context).maybePop(),
            ),
            title: Text(title),
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                SectionCard(padding: const EdgeInsets.all(16), child: list),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RankList extends StatelessWidget {
  const _RankList({
    required this.leftHeader,
    required this.rightHeader,
    required this.entries,
  });

  static const _countWidth = 48.0;

  final String leftHeader;
  final String rightHeader;
  final List<StatsRankEntry> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(
            AppLocalizations.of(context)!.statsPageRankEmpty,
            style: statsSubStyle(context, size: 13),
          ),
        ),
      );
    }
    final peak = entries.first.count;
    final fill = context.appColors.surfaceCardFill;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(leftHeader, style: statsSubStyle(context))),
            Text(rightHeader, style: statsSubStyle(context)),
          ],
        ),
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 34,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        // The bar is the share of the busiest row.
                        FractionallySizedBox(
                          widthFactor: peak <= 0
                              ? 0.04
                              : (entry.count / peak).clamp(0.04, 1.0),
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: fill,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: [
                              SizedBox.square(
                                dimension: 20,
                                child: Center(child: entry.leading),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  entry.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: statsNumberStyle(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: _countWidth,
                  child: Text(
                    formatStatsCount(entry.count),
                    textAlign: TextAlign.right,
                    style: statsNumberStyle(context),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
