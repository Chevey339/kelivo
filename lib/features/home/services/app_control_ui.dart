import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/assistant.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/app_control/command.dart';
import '../../../desktop/desktop_settings_navigation_bus.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/responsive/screen_type_helper.dart';
import '../../../shared/widgets/adaptive_form.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../../utils/platform_utils.dart';
import '../../backup/pages/backup_page.dart';
import '../../mcp/pages/mcp_page.dart';
import '../../media/widgets/creation_controls.dart';
import '../../model/pages/default_model_page.dart';
import '../../provider/pages/providers_page.dart';
import '../../provider/pages/provider_detail_page.dart';

Future<bool> explainAppControl(
  BuildContext context,
  Assistant assistant, {
  VoidCallback? beforeDialog,
}) async {
  final settings = context.read<SettingsProvider>();
  if (await settings.appControlExplained(assistant.id)) return true;
  if (!context.mounted) return false;
  final l = AppLocalizations.of(context)!;
  final desktop =
      PlatformUtils.isDesktopTarget || ResponsiveHelper.isDesktop(context);
  beforeDialog?.call();
  final allowed = await showAdaptiveForm<bool>(
    context,
    desktop: desktop,
    builder: (dialog) {
      final colors = Theme.of(dialog).colorScheme;
      Widget row(IconData icon, String title, String body, Color color) =>
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(7),
                    child: Icon(icon, color: color, size: 16),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        body,
                        style: TextStyle(
                          fontSize: 13,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
      Widget action(bool enable) {
        final button = CreationAction(
          tone: enable ? CreationActionTone.primary : CreationActionTone.tonal,
          fill: enable ? null : dialog.appColors.surfaceFill,
          foreground: enable ? null : colors.onSurface,
          minHeight: desktop ? 36 : 46,
          borderRadius: desktop ? 10 : 14,
          horizontalPadding: 18,
          onPressed: () => Navigator.pop(dialog, enable),
          child: Text(
            enable ? l.appControlEnableAction : l.homePageCancel,
            style: TextStyle(
              fontSize: desktop ? 14 : 15,
              fontWeight: AppFontWeights.semibold,
            ),
          ),
        );
        return desktop ? button : Expanded(child: button);
      }

      return AdaptiveForm(
        desktop: desktop,
        title: l.appControlEnableTitle,
        actions: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            action(false),
            SizedBox(width: desktop ? 8 : 10),
            action(true),
          ],
        ),
        children: [
          Text(l.appControlEnableIntro(assistant.name)),
          const SizedBox(height: 10),
          row(
            LucideIcons.check,
            l.appControlDirectTitle,
            l.appControlDirectBody,
            colors.primary,
          ),
          row(
            LucideIcons.hand,
            l.appControlAskTitle,
            l.appControlAskBody,
            colors.tertiary,
          ),
          row(
            LucideIcons.ban,
            l.appControlLimitsTitle,
            l.appControlLimitsBody,
            colors.onSurfaceVariant,
          ),
          if (assistant.searchEnabled ||
              assistant.localToolIds.contains('browser'))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                l.appControlWebNotice,
                style: TextStyle(fontSize: 13, color: colors.tertiary),
              ),
            ),
        ],
      );
    },
  );
  if (allowed != true) return false;
  await settings.markAppControlExplained(assistant.id);
  return true;
}

/// Opening a route completes the command immediately. Waiting for the settings
/// page to pop would stall the model until the user closed it.
void openAppControlPage(
  BuildContext context,
  String page, {
  String? providerId,
  String? providerName,
}) {
  if (!context.mounted) throw const ControlError('Navigation is unavailable.');
  if (PlatformUtils.isDesktopTarget) {
    final bus = DesktopSettingsNavigationBus.instance;
    switch (page) {
      case 'providers':
        bus.openProviders(providerKey: providerId);
      case 'default-model':
        bus.openDefaultModel();
      case 'mcp':
        bus.openMcp();
      case 'backup':
        bus.openBackup();
      default:
        throw const ControlError('Unknown settings page.');
    }
    return;
  }
  final Widget child = switch (page) {
    'providers' =>
      providerId == null
          ? const ProvidersPage()
          : ProviderDetailPage(
              keyName: providerId,
              displayName: providerName ?? providerId,
            ),
    'default-model' => const DefaultModelPage(),
    'mcp' => const McpPage(),
    'backup' => const BackupPage(),
    _ => throw const ControlError('Unknown settings page.'),
  };
  unawaited(
    Navigator.of(
      context,
      rootNavigator: true,
    ).push<void>(MaterialPageRoute(builder: (_) => child)),
  );
}
