import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/providers/settings_provider.dart';
import '../../icons/lucide_adapter.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/ios_tactile.dart';
import '../../shared/widgets/snackbar.dart';
import '../desktop_window_controller.dart';
import '../window_size_manager.dart';

class WindowPinButton extends StatelessWidget {
  const WindowPinButton({super.key});

  @override
  Widget build(BuildContext context) {
    if (!DesktopWindowController.supportsWindowPin(defaultTargetPlatform)) {
      return const SizedBox.shrink();
    }
    final visible = context.select<SettingsProvider, bool>(
      (settings) => settings.desktopShowWindowPinButton,
    );
    if (!visible) return const SizedBox.shrink();

    final window = DesktopWindowController.instance;
    final l10n = AppLocalizations.of(context)!;
    final colors = Theme.of(context).colorScheme;
    return ValueListenableBuilder<bool>(
      valueListenable: window.alwaysOnTop,
      builder: (context, pinned, _) => Semantics(
        toggled: pinned,
        child: IosIconButton(
          icon: pinned ? Lucide.PinOff : Lucide.Pin,
          color: pinned ? colors.primary : colors.onSurfaceVariant,
          minSize: WindowSizeManager.windowPinButtonSize,
          visualSize: 28,
          size: 16,
          tooltip: pinned ? l10n.desktopUnpinWindow : l10n.desktopPinWindow,
          onTap: () async {
            try {
              await window.toggleAlwaysOnTop();
            } catch (_) {
              if (!context.mounted) return;
              showAppSnackBar(
                context,
                message: l10n.desktopWindowPinError,
                type: NotificationType.error,
              );
            }
          },
        ),
      ),
    );
  }
}
