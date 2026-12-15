import 'package:Kelivo/core/services/haptics.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_import.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_labels.dart';
import 'package:Kelivo/features/plugins/widgets/plugins_pane.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:flutter/material.dart';

class PluginsPageMobileLayout extends StatelessWidget {
  const PluginsPageMobileLayout({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        leading: Tooltip(
          message: l10n.settingsPageBackButton,
          child: IosIconButton(
            icon: Lucide.ArrowLeft,
            color: cs.onSurface,
            size: 22,
            minSize: 44,
            semanticLabel: l10n.settingsPageBackButton,
            onTap: () {
              Haptics.light();
              Navigator.of(context).maybePop();
            },
          ),
        ),
        title: Text(l10n.pluginsTitle),
        actions: const [
          PluginsImportButton(key: PluginsKeys.import),
          SizedBox(width: 12),
        ],
      ),
      body: const Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: PluginsPane(showHeader: false),
      ),
    );
  }
}
