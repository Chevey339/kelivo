import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/services/auth/provider_oauth_service.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../theme/app_font_weights.dart';
import '../../provider/widgets/oauth_account_card.dart';
import 'stats_section_card.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// What is left of each signed-in subscription's usage windows.
/// Renders nothing when no subscription is signed in.
class StatsQuotaCard extends StatefulWidget {
  const StatsQuotaCard({super.key});

  @override
  State<StatsQuotaCard> createState() => _StatsQuotaCardState();
}

class _StatsQuotaCardState extends State<StatsQuotaCard> {
  bool _loading = false;
  bool _requested = false;

  List<ProviderConfig> _accounts(SettingsProvider settings) => [
    for (final config in settings.providerConfigs.values)
      if (config.enabled &&
          config.isOAuth &&
          config.oauthCredentials != null &&
          !config.oauthCredentials!.requiresLogin)
        config,
  ];

  Future<void> _refresh(List<ProviderConfig> accounts) async {
    if (_loading) return;
    setState(() => _loading = true);
    await Future.wait([
      for (final account in accounts)
        ProviderOAuthService.instance
            .fetchUsage(account)
            .then<ProviderUsageSnapshot?>((usage) => usage)
            // A window that cannot be read keeps its last reading.
            .catchError((Object _) => null),
    ]);
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final accounts = _accounts(context.watch<SettingsProvider>());
    if (accounts.isEmpty) return const SizedBox.shrink();
    final service = ProviderOAuthService.instance;
    if (!_requested &&
        accounts.any((account) => service.cachedUsage(account) == null)) {
      _requested = true;
      scheduleMicrotask(() => _refresh(accounts));
    }
    DateTime? fetchedAt;
    for (final account in accounts) {
      final at = service.cachedUsage(account)?.fetchedAt;
      if (at != null && (fetchedAt == null || at.isBefore(fetchedAt))) {
        fetchedAt = at;
      }
    }
    return StatsSectionCard(
      title: l10n.statsPageQuotaTitle,
      trailing: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (fetchedAt != null)
            Flexible(
              child: Text(
                l10n.oauthLastUpdated(oauthDisplayTime(context, fetchedAt)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: statsSubStyle(context),
              ),
            ),
          const SizedBox(width: 4),
          IosIconButton(
            icon: Lucide.RefreshCw,
            size: 15,
            minSize: 28,
            padding: const EdgeInsets.all(6),
            tooltip: l10n.oauthRefreshUsage,
            onTap: _loading ? null : () => _refresh(accounts),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < accounts.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1, color: context.appColors.hairline),
              ),
            Text(
              [
                accounts[i].name,
                ?service.cachedUsage(accounts[i])?.plan,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: AppFontWeights.medium,
                color: cs.onSurface.withValues(alpha: 0.92),
              ),
            ),
            if (service.cachedUsage(accounts[i]) case final usage?)
              for (final window in usage.windows.take(3))
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: OAuthUsageBar(window: window, showDetails: false),
                )
            else
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _loading
                      ? l10n.oauthRefreshUsage
                      : l10n.oauthUsageUnavailable,
                  style: statsSubStyle(context),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
