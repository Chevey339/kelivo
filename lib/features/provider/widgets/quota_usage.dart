import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/provider_usage.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../theme/app_font_weights.dart';

Color quotaWarningColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xffffbe68)
    : const Color(0xff935007);

String quotaLabel(AppLocalizations l, ProviderUsageWindow w) {
  final d = w.duration;
  final title = switch (w.id) {
    'extra' => l.oauthExtraUsage,
    'monthly' => l.providerQuotaMonth,
    'weekly' => l.providerQuotaWeek,
    'limit_month_total' => l.oauthMonthlyTotal,
    'limit_month_code' => l.oauthMonthlyCode,
    'spend-cap' => l.oauthSpendCap,
    'on-demand' => l.oauthOnDemand,
    'total' => l.oauthTotal,
    _ when d?.inDays == 7 => l.providerQuotaWeek,
    _ when d != null && d.inDays > 0 => l.oauthDays('${d.inDays}'),
    _ when d != null && d.inHours > 0 => l.providerQuotaHours('${d.inHours}'),
    _ when d != null && d.inMinutes > 0 => l.oauthMinutes('${d.inMinutes}'),
    _ when w.id.endsWith('primary_window') => l.oauthPrimaryWindow,
    _ when w.id.endsWith('secondary_window') => l.oauthSecondaryWindow,
    _ => l.oauthWindow,
  };
  if (w.label == null) return title;
  return d == null && w.id != 'monthly' ? w.label! : '${w.label} · $title';
}

String quotaReset(AppLocalizations l, DateTime time, {bool absolute = false}) {
  final local = time.toLocal();
  final delta = local.difference(clock.now());
  if (delta <= Duration.zero) return l.providerQuotaDue;
  if (delta.inDays >= 7) {
    return l.providerQuotaResets(DateFormat.MMMd(l.localeName).format(local));
  }
  if (delta.inDays >= 1) {
    return l.providerQuotaResets(
      DateFormat.E(l.localeName).add_Hm().format(local),
    );
  }
  final hm = DateFormat.Hm(l.localeName).format(local);
  if (absolute) return l.providerQuotaResets(hm);
  final minutes = (delta.inSeconds / 60).ceil().clamp(1, 1440);
  return minutes < 60
      ? l.providerQuotaInMinutes('$minutes')
      : l.providerQuotaInHours('${minutes ~/ 60}', '${minutes % 60}');
}

String quotaValue(
  AppLocalizations l,
  ProviderUsageWindow w,
  bool remaining, {
  bool named = false,
}) {
  if (w.exhausted) return l.providerQuotaExhausted;
  final percent = w.percent(remaining);
  if (w.unit == 'credits' || w.unit == 'usd') {
    final currency = w.unit == 'usd';
    String format(double? amount) => amount == null
        ? '—'
        : '${currency ? r'$' : ''}${amount.toStringAsFixed(2)}';
    final left =
        w.remaining ??
        (w.used != null && w.limit != null ? w.limit! - w.used! : null);
    final showLeft = left != null && (remaining || w.used == null);
    final number = format(showLeft ? left : w.used);
    final value = w.limit == null ? number : '$number / ${format(w.limit)}';
    final amount = currency ? value : l.oauthCreditsValue(value);
    return showLeft ? l.oauthRemainingValue(amount) : l.oauthUsedValue(amount);
  }
  if (percent == null) return '—';
  final value = '$percent%';
  return !named
      ? value
      : remaining
      ? l.oauthRemainingValue(value)
      : l.oauthUsedValue(value);
}

class QuotaToggle extends StatelessWidget {
  const QuotaToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final remaining = context.select<SettingsProvider, bool>(
      (s) => s.quotaRemaining,
    );
    final l = AppLocalizations.of(context)!;
    final label = remaining ? l.providerQuotaRemaining : l.providerQuotaUsed;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 110),
      child: IosCardPress(
        baseColor: Colors.transparent,
        pressedBlendStrength: 0,
        onTap: () =>
            context.read<SettingsProvider>().setQuotaRemaining(!remaining),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: AppFontWeights.medium,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(LucideIcons.arrowUpDown, size: 12),
          ],
        ),
      ),
    );
  }
}

class QuotaRefreshButton extends StatelessWidget {
  const QuotaRefreshButton({
    super.key,
    required this.busy,
    required this.onRefresh,
  });
  final bool busy;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) => IosIconButton(
    size: 16,
    minSize: 36,
    tooltip: AppLocalizations.of(context)!.oauthRefreshUsage,
    onTap: busy ? null : onRefresh,
    builder: (color) {
      final icon = Icon(LucideIcons.refreshCw, size: 16, color: color);
      if (!busy || MediaQuery.disableAnimationsOf(context)) return icon;
      return icon.animate(onPlay: (c) => c.repeat()).rotate(duration: 900.ms);
    },
  );
}

class QuotaNumber extends StatelessWidget {
  const QuotaNumber(this.text, {super.key, this.low = false, this.size = 13});
  final String text;
  final bool low;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = low
        ? quotaWarningColor(context)
        : Theme.of(context).colorScheme.onSurface;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (low) ...[
          Icon(LucideIcons.triangleAlert, color: color, size: 13),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            child: Text(
              text,
              key: ValueKey(text),
              textAlign: TextAlign.end,
              style: TextStyle(
                fontFeatures: const [FontFeature.tabularFigures()],
                fontSize: size,
                fontWeight: AppFontWeights.semibold,
                color: color,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Wide provider and statistics panes place the same meters side by side.
class QuotaWindows extends StatelessWidget {
  const QuotaWindows({super.key, required this.windows});
  final List<ProviderUsageWindow> windows;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final columns = (width / MediaQuery.textScalerOf(context).scale(165))
          .floor()
          .clamp(1, 3);
      if (columns < 3 || windows.length < 2) {
        return Column(
          children: [for (final w in windows) QuotaWindowRow(window: w)],
        );
      }
      final count = windows.length.clamp(1, columns);
      return Wrap(
        spacing: 18,
        children: [
          for (final w in windows)
            SizedBox(
              width: (width - 18 * (count - 1)) / count,
              child: QuotaWindowRow(window: w),
            ),
        ],
      );
    },
  );
}

class QuotaWindowRow extends StatelessWidget {
  const QuotaWindowRow({super.key, required this.window, this.detail = false});
  final ProviderUsageWindow window;
  final bool detail;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final remaining = context.select<SettingsProvider, bool>(
      (s) => s.quotaRemaining,
    );
    final w = window;
    final label = quotaLabel(l, w);
    final text = quotaValue(l, w, remaining);
    final reset = w.resetsAt;
    final time = reset == null
        ? (w.id == 'rolling' && w.usedPercent == 0
              ? l.providerQuotaNotStarted
              : '')
        : quotaReset(l, reset);
    final percent = w.percent(remaining);
    final muted = TextStyle(fontSize: 11, color: cs.onSurfaceVariant);
    final title = Text(label, style: const TextStyle(fontSize: 12));
    final value = QuotaNumber(text, low: w.low);
    final bar = percent == null
        ? null
        : ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: ColoredBox(
              color: cs.onSurface.withValues(alpha: .08),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: percent / 100),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                builder: (_, factor, child) => Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: factor,
                    child: child,
                  ),
                ),
                child: Container(
                  height: 5,
                  color: w.low ? quotaWarningColor(context) : cs.primary,
                ),
              ),
            ),
          );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: detail ? 10 : 5),
      child: LayoutBuilder(
        builder: (context, box) {
          final showAdvisory =
              w.advisory && w.id == 'monthly' && w.label == null;
          final compact =
              !detail &&
              !showAdvisory &&
              bar != null &&
              label.length <= 9 &&
              text.length < 9 &&
              box.maxWidth >= MediaQuery.textScalerOf(context).scale(295);
          if (compact) {
            return Row(
              children: [
                SizedBox(width: box.maxWidth * .15, child: title),
                Expanded(child: bar),
                const SizedBox(width: 6),
                SizedBox(
                  width: box.maxWidth * .18,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: value,
                  ),
                ),
                if (time.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: box.maxWidth * .36,
                    child: Text(time, textAlign: TextAlign.end, style: muted),
                  ),
                ],
              ],
            );
          }
          final when =
              detail &&
                  reset != null &&
                  reset.isAfter(clock.now()) &&
                  reset.difference(clock.now()).inDays == 0
              ? '$time · ${DateFormat.Hm(l.localeName).format(reset.toLocal())}'
              : time;
          final inline =
              detail &&
              box.maxWidth >= MediaQuery.textScalerOf(context).scale(290);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 7,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        title,
                        if (inline && when.isNotEmpty) Text(when, style: muted),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * .65),
                    child: value,
                  ),
                ],
              ),
              if (bar != null) ...[const SizedBox(height: 7), bar],
              if (!inline && when.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(when, style: muted),
                ),
              if (showAdvisory) Text(l.oauthQuotaAdvisory, style: muted),
            ],
          );
        },
      ),
    );
  }
}
