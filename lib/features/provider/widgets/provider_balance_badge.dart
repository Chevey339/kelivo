import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/models/provider_oauth.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/provider_balance_refresh.dart';
import '../../../core/services/quota/query.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/responsive/screen_type_helper.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../theme/app_font_weights.dart';
import '../../../utils/platform_utils.dart';
import '../../settings/widgets/custom_theme_widgets.dart';
import '../pages/provider_balance_page.dart';
import 'provider_avatar.dart';
import 'quota_usage.dart';
import 'usage_visibility.dart';

String quotaError(BuildContext context, Object error) {
  final l = AppLocalizations.of(context)!;
  if (error is ProviderOAuthException) return l.oauthUsageUnavailable;
  if (error is! QuotaException) {
    return l.providerDetailPageBalanceError(error.toString());
  }
  return switch (error.reason) {
    QuotaFailure.invalidKey => l.providerQuotaInvalidKey,
    QuotaFailure.noSubscription => l.providerQuotaNoSubscription,
    QuotaFailure.forbidden => l.oauthPermissionDenied,
    QuotaFailure.offline => l.providerQuotaOffline,
    QuotaFailure.invalidResponse => l.providerQuotaInvalidResponse,
    QuotaFailure.unsafeAddress => l.providerQuotaInvalidAddress,
    QuotaFailure.noApi => l.providerQuotaNoApi,
  };
}

String quotaUpdated(AppLocalizations l, ProviderBalanceSnapshot state) {
  final at = state.usage?.fetchedAt.toLocal();
  if (at == null) {
    return state.error == null ? l.providerDetailPageBalanceQuerying : '';
  }
  final now = clock.now();
  if (state.error == null && now.difference(at).inMinutes < 1) {
    return l.providerQuotaJustNow;
  }
  final time = DateUtils.isSameDay(at, now)
      ? DateFormat.Hm(l.localeName).format(at)
      : DateFormat.Md(l.localeName).add_Hm().format(at);
  return state.error == null
      ? l.oauthLastUpdated(time)
      : l.providerQuotaAt(time);
}

String? _dashboard(ProviderConfig config) {
  if (config.isOAuth) {
    return switch (config.oauthProvider!) {
      OAuthProvider.chatgpt => 'https://chatgpt.com',
      OAuthProvider.claude => 'https://claude.ai/settings/usage',
      OAuthProvider.grok => 'https://grok.com',
      OAuthProvider.kimi => 'https://www.kimi.com/code/console',
    };
  }
  final base = Uri.tryParse(config.baseUrl);
  if (base == null ||
      base.scheme != 'https' ||
      base.host.isEmpty ||
      base.userInfo.isNotEmpty) {
    return null;
  }
  return config.quotaVendor?.dashboardFor(base.host) ?? base.origin;
}

Future<void> showQuotaDetail(
  BuildContext context,
  ProviderConfig config,
) async {
  final settings = context.read<SettingsProvider>();
  final desktop =
      (PlatformUtils.isDesktopTarget || ResponsiveHelper.isDesktop(context));
  Widget panel() => ChangeNotifierProvider.value(
    value: settings,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: ProviderQuotaDetail(providerKey: config.id, showSettings: true),
    ),
  );
  final edit = desktop
      ? await showAppDialog<bool>(context, maxWidth: 440, child: panel())
      : await showModalBottomSheet<bool>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => SafeArea(top: false, child: panel()),
        );
  if (edit == true && context.mounted) {
    await openBalanceSettings(context, config);
  }
}

class ProviderQuotaDetail extends StatelessWidget {
  const ProviderQuotaDetail({
    super.key,
    required this.providerKey,
    this.showSettings = false,
  });
  final String providerKey;
  final bool showSettings;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final config = settings.getProviderConfig(providerKey);
    if (!canQueryUsage(config)) return const SizedBox.shrink();
    final entry = settings.balanceRefresh.forProvider(providerKey);
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final dashboard = _dashboard(config);
    return UsageVisibility(
      entries: [entry],
      child: ValueListenableBuilder(
        valueListenable: entry,
        builder: (context, state, _) {
          final usage = state.usage;
          final balance = usage?.balance;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ProviderAvatar(
                    providerKey: providerKey,
                    displayName: config.name,
                    size: 32,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          config.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: AppFontWeights.semibold,
                          ),
                        ),
                        Text(
                          quotaUpdated(l, state),
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (usage?.windows.isNotEmpty == true) const QuotaToggle(),
                  QuotaRefreshButton(
                    busy: state.loading,
                    onRefresh: entry.refresh,
                  ),
                ],
              ),
              if (balance != null) ...[
                const SizedBox(height: 14),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: QuotaNumber(
                    balance.display,
                    low: balance.low,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    if (balance.paid case final n?)
                      Text(l.providerQuotaTopUp(balance.format(n))),
                    if (balance.bonus case final n?)
                      Text(l.providerQuotaGift(balance.format(n))),
                  ],
                ),
                if (config.balanceMode.relay)
                  Text(
                    l.providerQuotaRelay,
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
                  ),
              ],
              for (final w in usage?.windows ?? const <ProviderUsageWindow>[])
                QuotaWindowRow(window: w, detail: true),
              if (state.error case final error?)
                _ErrorNote(quotaError(context, error)),
              if (dashboard != null || showSettings)
                Row(
                  children: [
                    if (dashboard != null)
                      Expanded(
                        child: IosTextButton(
                          label: l.providerQuotaVisit,
                          icon: LucideIcons.arrowUpRight,
                          padding: EdgeInsets.zero,
                          fontSize: 13,
                          mainAxisAlignment: MainAxisAlignment.start,
                          onPressed: () => launchUrl(
                            Uri.parse(dashboard),
                            mode: LaunchMode.externalApplication,
                          ),
                        ),
                      ),
                    if (showSettings)
                      IosIconButton(
                        icon: LucideIcons.settings2,
                        size: 17,
                        tooltip: l.settingsPageTitle,
                        onTap: () => Navigator.of(context).pop(true),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ErrorNote extends StatelessWidget {
  const _ErrorNote(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(
      message,
      style: TextStyle(
        fontSize: 12,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

enum ProviderBalanceLayout { compact, header, detail }

class ProviderBalanceBadge extends StatelessWidget {
  const ProviderBalanceBadge({
    super.key,
    required this.providerKey,
    required this.displayName,
    this.style,
    this.color,
    this.iconSize,
    this.showManualResultWhenDisabled = false,
    this.layout = ProviderBalanceLayout.compact,
    this.onSettings,
  });

  final String providerKey;
  final String displayName;
  final TextStyle? style;
  final Color? color;
  final double? iconSize;
  final bool showManualResultWhenDisabled;
  final ProviderBalanceLayout layout;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final config = settings.getProviderConfig(
      providerKey,
      defaultName: displayName,
    );
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    void edit() {
      if (onSettings != null) {
        onSettings!();
      } else {
        openBalanceSettings(context, config);
      }
    }

    Widget line(Widget value, {bool balance = false}) => IosNavRow(
      label: balance || config.isFal
          ? l.providerDetailPageBalanceTitle
          : l.providerQuotaTitle,
      labelMaxLines: null,
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
      trailing: Flexible(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Flexible(child: value),
            const SizedBox(width: 12),
            Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: cs.onSurfaceVariant,
            ),
          ],
        ),
      ),
      onTap: edit,
    );
    if (config.balanceEnabled && settings.needsBalanceApproval(config)) {
      final pending = Text(
        l.providerBalanceGatewayPending,
        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
      );
      if (layout == ProviderBalanceLayout.detail) return line(pending);
      return showManualResultWhenDisabled ? pending : const SizedBox.shrink();
    }
    if (!canQueryUsage(config) ||
        (!config.enabled && !showManualResultWhenDisabled)) {
      if (layout != ProviderBalanceLayout.detail) {
        return const SizedBox.shrink();
      }
      final detect =
          !config.balanceDisabled &&
          config.balanceMode == BalanceMode.automatic &&
          config.quotaVendor == null &&
          !config.isFal &&
          config.apiKey.isNotEmpty;
      return line(
        Text(
          detect
              ? l.providerQuotaDetect
              : config.balanceEnabled
              ? l.multiKeyPageKey
              : l.providerDetailBalanceOff,
          style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
        ),
      );
    }
    final entry = settings.balanceRefresh.forProvider(providerKey);
    return UsageVisibility(
      entries: [entry],
      child: ValueListenableBuilder(
        valueListenable: entry,
        builder: (context, state, _) {
          final usage = state.usage;
          final balance = usage?.balance;
          if (layout != ProviderBalanceLayout.detail) {
            if (!config.enabled && usage == null && state.error == null) {
              return const SizedBox.shrink();
            }
            final w = usage?.tightest;
            final reset = w?.resetsAt;
            final header = layout == ProviderBalanceLayout.header;
            final String text;
            if (header) {
              text = balance?.display ?? (state.error == null ? '~' : '!');
            } else if (balance != null) {
              text = l.searchServiceEditorUsageBalance(balance.display);
            } else if (w != null) {
              text = [
                quotaLabel(l, w),
                quotaValue(l, w, settings.quotaRemaining, named: true),
                if (w.exhausted && reset != null)
                  quotaReset(l, reset, absolute: true),
              ].join(' ');
            } else {
              text = state.error != null
                  ? '!'
                  : usage == null
                  ? '…'
                  : l.oauthUsageDetails;
            }
            final low = usage?.low == true;
            final icon = switch (state) {
              _ when low => LucideIcons.triangleAlert,
              (error: != null, usage: != null, loading: _) => LucideIcons.clock,
              _ when header => LucideIcons.coins,
              _ => null,
            };
            final fg = low
                ? quotaWarningColor(context)
                : color ?? cs.onSurfaceVariant;
            final label = Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (style ?? Theme.of(context).textTheme.labelSmall)
                  ?.copyWith(color: fg),
            );
            final status = [
              quotaUpdated(l, state),
              if (state.error case final error?) quotaError(context, error),
            ].join(' ');
            return Tooltip(
              message: status,
              child: IosCardPress(
                onTap: () => showQuotaDetail(context, config),
                onLongPress: entry.refresh,
                baseColor: Colors.transparent,
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: iconSize ?? 12, color: fg),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: header
                          ? label
                          : FittedBox(fit: BoxFit.scaleDown, child: label),
                    ),
                  ],
                ),
              ),
            );
          }
          if (balance != null ||
              (!config.enabled && usage == null && state.error == null)) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                line(
                  balance == null
                      ? const SizedBox.shrink()
                      : QuotaNumber(
                          balance.display,
                          low: balance.low,
                          size: 14,
                        ),
                  balance: true,
                ),
                if (state.error case final error?)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: _ErrorNote(
                      '${quotaUpdated(l, state)} · ${quotaError(context, error)}',
                    ),
                  ),
              ],
            );
          }
          final windows = usage?.windows ?? const <ProviderUsageWindow>[];
          final updated = quotaUpdated(l, state);
          final placeholderCount = config.quotaVendor == QuotaVendor.openCode
              ? 3
              : 1;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            config.quotaVendor?.subscription == true
                                ? l.providerQuotaSubscription
                                : l.providerQuotaTitle,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: AppFontWeights.medium,
                            ),
                          ),
                          if (updated.isNotEmpty)
                            Text(
                              updated,
                              style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (windows.isNotEmpty) const QuotaToggle(),
                    if (windows.isNotEmpty || state.error == null)
                      QuotaRefreshButton(
                        busy: state.loading,
                        onRefresh: entry.refresh,
                      ),
                    if (onSettings != null ||
                        windows.isEmpty && state.error != null)
                      IosIconButton(
                        icon: LucideIcons.settings2,
                        size: 16,
                        onTap: edit,
                        tooltip: l.settingsPageTitle,
                      ),
                  ],
                ),
                if (windows.isNotEmpty)
                  IosCardPress(
                    onTap: edit,
                    baseColor: Colors.transparent,
                    child: QuotaWindows(windows: windows),
                  )
                else if (state.error == null)
                  IosCardPress(
                    onTap: edit,
                    baseColor: Colors.transparent,
                    child: Column(
                      children: [
                        for (var i = 0; i < placeholderCount; i++)
                          Container(
                            height: 5,
                            margin: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(
                              color: cs.onSurface.withValues(alpha: .06),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (state.error case final error?)
                  Row(
                    children: [
                      Expanded(child: _ErrorNote(quotaError(context, error))),
                      if (windows.isEmpty)
                        IosTextButton(
                          label: l.retry,
                          fontSize: 12,
                          onPressed: state.loading ? null : entry.refresh,
                        ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
