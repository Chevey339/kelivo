import 'package:Kelivo/features/plugins/pages/plugins_page_desktop_layout.dart';
import 'package:Kelivo/features/plugins/pages/plugins_page_mobile_layout.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_import.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_labels.dart';
import 'package:Kelivo/features/plugins/widgets/plugins_pane.dart';
import 'package:Kelivo/features/settings/widgets/custom_theme_widgets.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/responsive/screen_type_helper.dart';
import 'package:flutter/material.dart';

export 'package:Kelivo/features/plugins/widgets/plugins_pane.dart';

/// Plugin library, with a shared pane for settings and responsive page shells.
class PluginsPage extends StatelessWidget {
  const PluginsPage({super.key});

  @override
  Widget build(BuildContext context) {
    if (ResponsiveHelper.isDesktop(context)) {
      return const PluginsPageDesktopLayout();
    }
    return const PluginsPageMobileLayout();
  }
}

/// Opens a dialog on desktop and pushes a full page on mobile and tablet.
Future<void> openPluginsPage(BuildContext context) {
  if (ResponsiveHelper.isDesktop(context)) {
    final l10n = AppLocalizations.of(context)!;
    return showAppDialog<void>(
      context,
      maxWidth: 640,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          children: [
            AppDialogHeader(
              title: l10n.pluginsTitle,
              actions: const [
                PluginsImportButton(
                  key: PluginsKeys.import,
                  size: 18,
                  minSize: 32,
                ),
              ],
            ),
            const Expanded(
              child: PluginsPane(
                showHeader: false,
                padding: EdgeInsets.fromLTRB(20, 8, 20, 24),
              ),
            ),
          ],
        ),
      ),
    );
  }
  return Navigator.of(
    context,
  ).push<void>(MaterialPageRoute<void>(builder: (_) => const PluginsPage()));
}
