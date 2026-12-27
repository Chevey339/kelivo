import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/models/api_keys.dart';
import '../features/provider/widgets/provider_key_list.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_font_weights.dart';
import '../theme/app_semantic_colors.dart';
import 'widgets/desktop_form_dialog.dart';
import 'widgets/desktop_labeled_control.dart';
import 'widgets/desktop_select_dropdown.dart';

class DesktopMultiKeyDialog extends StatelessWidget {
  const DesktopMultiKeyDialog({
    super.key,
    required this.actions,
    required this.strategy,
    required this.onStrategyChanged,
    required this.onAdd,
    required this.child,
  });

  final List<Widget> actions;
  final LoadBalanceStrategy strategy;
  final ValueChanged<LoadBalanceStrategy> onStrategyChanged;
  final VoidCallback onAdd;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return DesktopFormDialog(
      constraints: const BoxConstraints(maxWidth: 620, maxHeight: 620),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DesktopFormDialogHeader(
            title: l.multiKeyPageTitle,
            actions: actions,
            closeTooltip: l.commonClose,
            onClose: () => Navigator.of(context).pop(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: DesktopLabeledControl(
              label: Text(
                l.multiKeyPageStrategyTitle,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: AppFontWeights.medium,
                ),
              ),
              controlWidth: 160,
              control: DesktopSelectDropdown<LoadBalanceStrategy>(
                value: strategy,
                semanticLabel: l.multiKeyPageStrategyTitle,
                triggerFillColor: context.appColors.surfaceFill,
                compact: true,
                minWidth: 132,
                options: [
                  for (final option in keyStrategies)
                    DesktopSelectOption(
                      value: option,
                      label: keyStrategyLabel(l, option),
                    ),
                ],
                placeholder: keyStrategyLabel(l, strategy),
                onSelected: onStrategyChanged,
              ),
            ),
          ),
          Flexible(child: child),
          DesktopFormDialogFooter(
            primaryLabel: l.multiKeyPageAdd,
            primaryIcon: LucideIcons.plus,
            onPrimary: onAdd,
          ),
        ],
      ),
    );
  }
}
