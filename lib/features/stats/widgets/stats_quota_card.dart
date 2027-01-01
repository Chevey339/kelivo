import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/services/provider_balance_refresh.dart';
import '../../../core/services/quota/query.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../provider/widgets/provider_avatar.dart';
import '../../provider/widgets/provider_balance_badge.dart';
import '../../provider/widgets/quota_usage.dart';
import '../../provider/widgets/usage_visibility.dart';
import 'stats_section_card.dart';

class StatsQuotaCard extends StatelessWidget {
  const StatsQuotaCard({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final accounts = {
      for (final cfg in settings.providerConfigs.values)
        if (cfg.enabled &&
            canQueryUsage(cfg) &&
            !settings.needsBalanceApproval(cfg))
          cfg: settings.balanceRefresh.forProvider(cfg.id),
    };
    if (accounts.isEmpty) return const SizedBox.shrink();
    final entries = accounts.values.toList();
    final l = AppLocalizations.of(context)!;
    return UsageVisibility(
      entries: entries,
      child: ListenableBuilder(
        listenable: Listenable.merge(entries),
        builder: (context, _) {
          final sorted = accounts.entries.toList();
          sorted.sort((a, b) {
            final first = a.value.value.usage;
            final second = b.value.value.usage;
            final low = first?.low == true;
            if (low != (second?.low == true)) return low ? -1 : 1;
            final left = first?.tightest?.usedPercent;
            final right = second?.tightest?.usedPercent;
            if (left != right) {
              if (left == null) return 1;
              if (right == null) return -1;
              return right.compareTo(left);
            }
            return a.key.name.compareTo(b.key.name);
          });
          return StatsSectionCard(
            title: l.providerQuotaTitle,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (entries.any(
                  (e) => e.value.usage?.windows.isNotEmpty == true,
                ))
                  const Flexible(child: QuotaToggle()),
                QuotaRefreshButton(
                  busy: entries.any((e) => e.value.loading),
                  onRefresh: () {
                    for (final entry in entries) {
                      entry.requestRefresh();
                    }
                  },
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final account in sorted) ...[
                  if (account != sorted.first)
                    Divider(height: 18, color: context.appColors.hairline),
                  _AccountQuota(
                    key: ValueKey(account.key.id),
                    config: account.key,
                    state: account.value.value,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AccountQuota extends StatelessWidget {
  const _AccountQuota({super.key, required this.config, required this.state});
  final ProviderConfig config;
  final ProviderBalanceSnapshot state;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final usage = state.usage;
    return IosCardPress(
      onTap: () => showQuotaDetail(context, config),
      baseColor: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProviderAvatar(
                providerKey: config.id,
                displayName: config.name,
                size: 24,
                framed: false,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  [config.name, ?usage?.plan].join(' · '),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: AppFontWeights.medium,
                  ),
                ),
              ),
              if (usage?.balance case final balance?)
                Flexible(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: QuotaNumber(balance.display, low: balance.low),
                  ),
                )
              else if (state.error == null)
                Expanded(
                  child: Text(
                    quotaUpdated(l, state),
                    textAlign: TextAlign.end,
                    style: statsSubStyle(context, size: 11),
                  ),
                ),
            ],
          ),
          if (usage != null) QuotaWindows(windows: usage.windows),
          if (state.error case final error?)
            Text(
              [
                if (usage != null) quotaUpdated(l, state),
                quotaError(context, error),
              ].join(' · '),
              style: statsSubStyle(context),
            ),
        ],
      ),
    );
  }
}
