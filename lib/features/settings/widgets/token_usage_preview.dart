import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/token_usage.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/utils/model_cost.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/section_card.dart';
import '../../chat/models/message_token_usage.dart';
import '../../chat/widgets/message_token_footer.dart';
import '../../chat/widgets/token_display_widget.dart';

class TokenUsagePreview extends StatelessWidget {
  const TokenUsagePreview({super.key, required this.desktop});

  final bool desktop;
  static const data = MessageTokenUsage(
    turn: TokenUsage(
      promptTokens: 12480,
      cachedTokens: 9216,
      cacheWriteTokens: 1024,
      completionTokens: 1862,
      reasoningTokens: 1204,
    ),
    requests: 3,
    durationMs: 21600,
    firstResponseMs: 820,
    firstTokenMs: 3410,
  );
  static const price = UsagePrice(
    input: 3,
    output: 15,
    cacheRead: .30,
    cacheWrite: 3.75,
    currency: 'USD',
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final s = context.watch<SettingsProvider>();
    final cs = Theme.of(context).colorScheme;
    Widget icon(IconData icon) => SizedBox.square(
      dimension: 28,
      child: Icon(icon, size: 16, color: cs.onSurface.withValues(alpha: .9)),
    );
    final actions = Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final i in [
          Lucide.Copy,
          Lucide.RefreshCw,
          Lucide.Volume2,
          Lucide.Languages,
          Lucide.Ellipsis,
        ])
          icon(i),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon(Lucide.ChevronLeft),
            const SizedBox(
              width: 28,
              child: Text(
                '2/3',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            icon(Lucide.forwardChevron(context)),
          ],
        ),
      ],
    );
    return SectionCard(
      radius: 14,
      borderSide: tokenSettingsBorder(context),
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              desktop ? l.tokenUsagePreviewDesktop : l.tokenUsagePreviewMobile,
              style: TextStyle(
                fontSize: 14,
                height: 22 / 14,
                color: cs.onSurface.withValues(alpha: .76),
              ),
            ),
          ),
          const SizedBox(height: 8),
          MessageTokenFooter(
            horizontalInset: 16,
            placement: s.tokenFooterPlacement,
            actions: ExcludeSemantics(child: actions),
            usage: s.showTokenStats
                ? TokenFooterLabel(
                    data: data,
                    items: s.tokenFooterItems,
                    wholeTurn: s.showTotalTokens,
                    price: price,
                  )
                : null,
          ),
        ],
      ),
    );
  }
}

String tokenPlacementLabel(
  TokenFooterPlacement placement,
  AppLocalizations l,
) => placement == TokenFooterPlacement.corner
    ? l.tokenUsageCorner
    : l.tokenUsageBelow;

BorderSide tokenSettingsBorder(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return BorderSide(
    color: cs.outlineVariant.withValues(
      alpha: cs.brightness == Brightness.dark ? .12 : .08,
    ),
    strokeAlign: BorderSide.strokeAlignOutside,
  );
}
