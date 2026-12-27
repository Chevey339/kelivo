import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/models/provider_oauth.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_tile_button.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';
import 'quota_usage.dart';

String oauthDisplayTime(BuildContext context, DateTime value) => DateFormat.Md(
  AppLocalizations.of(context)!.localeName,
).add_Hm().format(value.toLocal());

class OAuthAccountCard extends StatelessWidget {
  const OAuthAccountCard({
    super.key,
    required this.avatar,
    required this.name,
    this.email,
    this.plan,
    this.usage,
    this.refreshing = false,
    this.loadingUsage = false,
    this.expired = false,
    this.usageError,
    this.showDetails = false,
    this.onRefresh,
    this.onSettings,
    this.onDetails,
    this.onLogin,
  });
  final Widget avatar;
  final String name;
  final String? email;
  final String? plan;
  final ProviderUsageSnapshot? usage;
  final bool refreshing;
  final bool loadingUsage;
  final bool expired;
  final String? usageError;
  final bool showDetails;
  final VoidCallback? onRefresh;
  final VoidCallback? onSettings;
  final VoidCallback? onDetails;
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final subtitle = cs.onSurface.withValues(alpha: .55);
    return SectionCard(
      variant: SectionCardVariant.emphasized,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              avatar,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      email ?? name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: AppFontWeights.semibold,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 8,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if ((usage?.plan ?? plan) case final plan?)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: .1),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              plan,
                              style: TextStyle(fontSize: 11, color: cs.primary),
                            ),
                          ),
                        Text(
                          expired ? l.oauthNeedsLogin : l.oauthConnected,
                          style: TextStyle(
                            fontSize: 12,
                            color: expired
                                ? cs.error
                                : context.appColors.success,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!expired && usage?.windows.isNotEmpty == true)
                const QuotaToggle(),
              if (onRefresh != null)
                QuotaRefreshButton(busy: loadingUsage, onRefresh: onRefresh),
            ],
          ),
          if (expired && onLogin != null) ...[
            const SizedBox(height: 16),
            IosTileButton(
              label: l.oauthRelogin,
              icon: LucideIcons.logIn,
              foregroundColor: cs.error,
              onTap: onLogin!,
            ),
          ],
          if (!expired) ...[
            if (usage != null && usage!.windows.isNotEmpty) ...[
              const SizedBox(height: 18),
              Container(
                height: .5,
                color: cs.outlineVariant.withValues(alpha: .35),
              ),
              const SizedBox(height: 8),
              for (final window in usage!.windows)
                QuotaWindowRow(window: window, detail: showDetails),
            ],
            if (usage?.allowed == false || usage?.limitReached == true)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  l.oauthQuotaExceeded,
                  style: TextStyle(fontSize: 12, color: cs.error),
                ),
              )
            else if (usage?.allowed == true && usage!.windows.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  l.oauthQuotaAvailable,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.appColors.success,
                  ),
                ),
              ),
            if (usage?.resetCredits case final count?)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  l.oauthSavedResets('$count'),
                  style: TextStyle(fontSize: 12, color: subtitle),
                ),
              ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    refreshing
                        ? l.oauthRefreshing
                        : loadingUsage
                        ? l.oauthRefreshUsage
                        : usageError != null
                        ? [
                            if (usage != null)
                              l.oauthLastUpdated(
                                oauthDisplayTime(context, usage!.fetchedAt),
                              ),
                            usageError!,
                          ].join(' · ')
                        : (usage == null
                              ? l.oauthUsageUnavailable
                              : l.oauthLastUpdated(
                                  oauthDisplayTime(context, usage!.fetchedAt),
                                )),
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      color: usageError == null ? subtitle : cs.error,
                    ),
                  ),
                ),
                if (onSettings != null)
                  IosIconButton(
                    icon: LucideIcons.settings2,
                    tooltip: l.providerQuotaTitle,
                    size: 15,
                    minSize: 28,
                    onTap: onSettings,
                  ),
                if (onDetails != null && usage?.windows.isNotEmpty == true)
                  IosCardPress(
                    onTap: onDetails,
                    baseColor: Colors.transparent,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12, bottom: 2),
                      child: Text(
                        l.oauthUsageDetails,
                        style: TextStyle(fontSize: 12, color: cs.primary),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
