import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/providers/settings_provider.dart';
import '../../features/chat/models/message_token_usage.dart';
import '../../features/settings/widgets/settings_search_target.dart';
import '../../features/settings/widgets/token_usage_preview.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/ios_checkbox.dart';
import '../../shared/widgets/ios_switch.dart';
import '../../shared/widgets/ios_tactile.dart';
import '../../shared/widgets/section_card.dart';
import '../widgets/desktop_select_dropdown.dart';

class DesktopTokenUsageSettings extends StatelessWidget {
  const DesktopTokenUsageSettings({super.key});
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final s = context.watch<SettingsProvider>();
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final divider = Divider(
      height: 1,
      thickness: 1,
      color: cs.outlineVariant.withValues(alpha: dark ? .12 : .08),
    );
    Widget toggle(String label, bool value, ValueChanged<bool> onChanged) =>
        IosSwitch(
          focusable: true,
          semanticLabel: label,
          value: value,
          onChanged: onChanged,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSearchTarget.wrap(
          context,
          l.displaySettingsPageChatItemDisplayTitle,
          Text(
            l.displaySettingsPageChatItemDisplayTitle,
            style: TextStyle(
              fontSize: 13,
              height: 20 / 13,
              fontWeight: FontWeight.w600,
              color: cs.onSurface.withValues(alpha: .76),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SettingsSearchTarget.wrap(
          context,
          l.tokenUsageDisplayTitle,
          const TokenUsagePreview(desktop: true),
        ),
        const SizedBox(height: 16),
        SectionCard(
          radius: 14,
          borderSide: tokenSettingsBorder(context),
          padding: EdgeInsets.zero,
          children: [
            _Row(
              label: l.displaySettingsPageShowTokenStatsTitle,
              control: toggle(
                l.displaySettingsPageShowTokenStatsTitle,
                s.showTokenStats,
                s.setShowTokenStats,
              ),
            ),
            divider,
            _Row(
              label: l.tokenUsagePosition,
              control: DesktopSelectDropdown<TokenFooterPlacement>(
                value: s.tokenFooterPlacement,
                minWidth: 0,
                minHeight: 32,
                compact: true,
                semanticLabel: l.tokenUsagePosition,
                triggerFillColor: cs.onSurface.withValues(
                  alpha: Theme.of(context).brightness == Brightness.dark
                      ? .10
                      : .05,
                ),
                padding: const EdgeInsets.fromLTRB(12, 4, 10, 4),
                options: [
                  for (final p in TokenFooterPlacement.values)
                    DesktopSelectOption(
                      value: p,
                      label: tokenPlacementLabel(p, l),
                    ),
                ],
                onSelected: s.setTokenFooterPlacement,
              ),
            ),
            divider,
            _Row(
              label: l.tokenUsageInlineDesktop,
              hint: l.tokenUsageHoverHint,
              wide: true,
              control: Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: [
                  for (final item in TokenFooterItem.values)
                    _ItemOption(
                      item: item,
                      selected: s.tokenFooterItems.contains(item),
                      onTap:
                          s.tokenFooterItems.length == 1 &&
                              s.tokenFooterItems.contains(item)
                          ? null
                          : () => s.toggleTokenFooterItem(item),
                    ),
                ],
              ),
            ),
            divider,
            _Row(
              label: l.displaySettingsPageShowTotalTokensTitle,
              hint: l.displaySettingsPageShowTotalTokensSubtitle,
              control: toggle(
                l.displaySettingsPageShowTotalTokensTitle,
                s.showTotalTokens,
                s.setShowTotalTokens,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.control,
    this.hint,
    this.wide = false,
  });
  final String label;
  final String? hint;
  final Widget control;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final title = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 14)),
        if (hint != null)
          Text(
            hint!,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: cs.onSurface.withValues(alpha: .64),
            ),
          ),
      ],
    );
    return SettingsSearchTarget.wrap(
      context,
      label,
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 47),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 4),
          child: LayoutBuilder(
            builder: (context, bounds) {
              if (wide && bounds.maxWidth < 520) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [title, const SizedBox(height: 8), control],
                );
              }
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(flex: 2, child: title),
                  const SizedBox(width: 24),
                  if (wide) Flexible(flex: 5, child: control) else control,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ItemOption extends StatelessWidget {
  const _ItemOption({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final TokenFooterItem item;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final label = item.label(AppLocalizations.of(context)!);
    final toggle = onTap;
    return Semantics(
      checked: selected,
      label: label,
      enabled: toggle != null,
      child: IosCardPress(
        onTap: toggle,
        haptics: false,
        focusable: true,
        baseColor: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        padding: const EdgeInsetsDirectional.only(end: 4),
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IosCheckbox(
                value: selected,
                onChanged: toggle == null ? null : (_) => toggle(),
                size: 18,
                hitTestSize: 26,
                borderWidth: 1.6,
              ),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurface.withValues(alpha: .76),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
