import 'package:Kelivo/features/plugins/widgets/plugin_import.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_labels.dart';
import 'package:Kelivo/features/plugins/widgets/plugins_pane.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/theme/app_font_weights.dart';
import 'package:flutter/material.dart';

class DesktopPluginsSettingsPane extends StatelessWidget {
  const DesktopPluginsSettingsPane({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 36,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.pluginsTitle,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: AppFontWeights.regular,
                          color: cs.onSurface.withValues(alpha: 0.9),
                        ),
                      ),
                    ),
                    const PluginsImportButton(
                      key: PluginsKeys.import,
                      size: 18,
                      minSize: 32,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Expanded(child: PluginsPane(showHeader: false)),
            ],
          ),
        ),
      ),
    );
  }
}
