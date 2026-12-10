import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/providers/environment_provider.dart';
import 'package:Kelivo/core/services/workspace/workspace_runtime.dart';
import 'package:Kelivo/features/workspace/pages/workspaces_page.dart';
import 'package:Kelivo/features/workspace/widgets/environment/environment_labels.dart';
import 'package:Kelivo/features/workspace/workspace_navigation.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/features/workspace/workspace_layout.dart';
import 'package:Kelivo/shared/widgets/ios_settings_rows.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import 'package:Kelivo/theme/app_font_weights.dart';
import 'package:Kelivo/utils/platform_utils.dart';

/// Mobile settings hub for workspaces and the sandbox environment.
class WorkspaceSettingsPage extends StatefulWidget {
  const WorkspaceSettingsPage({super.key});

  @override
  State<WorkspaceSettingsPage> createState() => _WorkspaceSettingsPageState();
}

class _WorkspaceSettingsPageState extends State<WorkspaceSettingsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final runtime = context.read<WorkspaceRuntimeProvider>();
      if (runtime.runtime == null) return;
      if (runtime.lastStatus == null) {
        unawaited(runtime.refresh());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isDesktopTarget) {
      return const WorkspacesPage();
    }
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final desktopLayout = useDesktopWorkspaceLayout(context);
    final showEnv = PlatformUtils.isMobileTarget;
    final headings = <Widget>[
      if (showEnv) ...[
        IosSectionHeader(text: l10n.workspaceEnvTitle, first: true),
        const _EnvironmentNavRow(),
        const SizedBox(height: 12),
      ],
      IosSectionHeader(text: l10n.workspacesTitle, first: !showEnv),
    ];
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        leading: IosIconButton(
          icon: Lucide.backArrow(context),
          color: cs.onSurface,
          size: 22,
          minSize: 44,
          tooltip: l10n.settingsPageBackButton,
          semanticLabel: l10n.settingsPageBackButton,
          onTap: () => Navigator.of(context).maybePop(),
        ),
        title: Text(l10n.settingsPageWorkspace),
        actions: desktopLayout ? null : workspaceMgmtCreateActions(context),
      ),
      body: desktopLayout
          ? Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(children: headings),
                ),
                const Expanded(child: WorkspacesPane(showHeader: false)),
              ],
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [...headings, const WorkspacesPane(showHeader: false)],
            ),
    );
  }
}

class _EnvironmentNavRow extends StatelessWidget {
  const _EnvironmentNavRow();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final env = context.watch<EnvironmentProvider>();
    final runtime = context.watch<WorkspaceRuntimeProvider>();
    final status = runtime.lastStatus;
    final label = workspaceEnvEngineLabel(
      l10n: l10n,
      state: env.state,
      status: status,
    );
    return SectionCard(
      children: [
        IosNavRow(
          icon: workspaceEnvEngineIcon(state: env.state, status: status),
          label: label,
          subtitle: workspaceEnvPhaseLabel(l10n, env.state.phase),
          labelWeight: AppFontWeights.medium,
          onTap: () => WorkspaceNavigation.openEnvironmentPage(context),
        ),
      ],
    );
  }
}
