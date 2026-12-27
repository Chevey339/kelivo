import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/message_part.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/quota/query.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../theme/app_font_weights.dart';
import '../../provider/widgets/quota_usage.dart';
import '../../provider/widgets/usage_visibility.dart';
import 'chat_surface.dart';

class QuotaWarning extends StatelessWidget {
  const QuotaWarning({super.key, required this.providerKey, this.onSwitch});
  final String providerKey;
  final VoidCallback? onSwitch;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final config = settings.getProviderConfig(providerKey);
    if (!config.enabled || !canQueryUsage(config)) {
      return const SizedBox.shrink();
    }
    final entry = settings.balanceRefresh.forProvider(providerKey);
    return UsageVisibility(
      entries: [entry],
      composer: true,
      child: ValueListenableBuilder(
        valueListenable: entry,
        builder: (context, state, _) {
          final usage = state.usage;
          if (usage == null ||
              !usage.low ||
              entry.warningDismissed ||
              state.error != null) {
            return const SizedBox.shrink();
          }
          final w = usage.tightest;
          final l = AppLocalizations.of(context)!;
          final wallpaper = chatWallpaperCardColors(context, floating: true);
          final text = w == null
              ? '${config.name} · ${l.searchServiceEditorUsageBalance(usage.balance!.display)}'
              : [
                  quotaLabel(l, w),
                  quotaValue(l, w, settings.quotaRemaining, named: true),
                  if (w.resetsAt != null) quotaReset(l, w.resetsAt!),
                ].join(' · ');
          return SectionCard(
            backgroundColor: wallpaper?.fill,
            padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
            child: Row(
              children: [
                Icon(
                  LucideIcons.triangleAlert,
                  size: 15,
                  color: quotaWarningColor(context),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 12,
                      color: wallpaper?.foreground,
                    ),
                  ),
                ),
                if (onSwitch != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 108),
                    child: IosTextButton(
                      label: l.providerQuotaSwitch,
                      fontSize: 12,
                      color: wallpaper?.accent,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      onPressed: onSwitch,
                    ),
                  ),
                IosIconButton(
                  icon: LucideIcons.x,
                  size: 15,
                  minSize: 34,
                  color: wallpaper?.foreground,
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onTap: entry.dismissWarning,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class QuotaErrorCard extends StatefulWidget {
  const QuotaErrorCard({
    super.key,
    required this.failure,
    this.onSwitch,
    this.onRetry,
  });
  final ProviderQuotaErrorPart failure;
  final VoidCallback? onSwitch, onRetry;
  @override
  State<QuotaErrorCard> createState() => _QuotaErrorCardState();
}

class _QuotaErrorCardState extends State<QuotaErrorCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final failure = widget.failure;
    final wallpaper = chatWallpaperCardColors(context);
    final cs = Theme.of(context).colorScheme;
    final fg = wallpaper?.foreground ?? cs.onSurface;
    final reset = failure.resetsAt;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SectionCard(
        backgroundColor: wallpaper?.fill,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.triangleAlert,
                  size: 16,
                  color: quotaWarningColor(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    failure.balance
                        ? l.providerQuotaInsufficient(failure.providerName)
                        : l.providerQuotaEmpty(failure.providerName),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: AppFontWeights.semibold,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              reset == null || reset.isBefore(DateTime.now())
                  ? l.providerQuotaTryLater
                  : quotaReset(l, reset, absolute: true),
              style: TextStyle(fontSize: 13, color: fg),
            ),
            Wrap(
              spacing: 14,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.onSwitch != null)
                  IosTextButton(
                    label: l.providerQuotaContinue,
                    color: wallpaper?.accent,
                    padding: EdgeInsets.zero,
                    fontSize: 13,
                    onPressed: widget.onSwitch,
                  ),
                if (widget.onRetry != null)
                  IosTextButton(
                    label: l.retry,
                    color: fg,
                    padding: EdgeInsets.zero,
                    fontSize: 13,
                    onPressed: widget.onRetry,
                  ),
                IosTextButton(
                  label: l.providerQuotaRaw,
                  color: fg.withValues(alpha: .7),
                  icon: _expanded
                      ? LucideIcons.chevronUp
                      : LucideIcons.chevronDown,
                  padding: EdgeInsets.zero,
                  fontSize: 12,
                  onPressed: () => setState(() => _expanded = !_expanded),
                ),
              ],
            ),
            if (_expanded)
              SelectableText(
                failure.raw,
                style: TextStyle(fontSize: 12, color: fg),
              ),
          ],
        ),
      ),
    );
  }
}
