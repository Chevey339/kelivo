import 'dart:async';

import 'package:Kelivo/core/services/haptics.dart';
import 'package:Kelivo/core/services/plugins/plugin_host_service.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_detail.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_import.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_labels.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_settings_rows.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/ios_tile_button.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:Kelivo/theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

/// Embeddable plugin list shared by responsive pages and desktop settings.
class PluginsPane extends StatefulWidget {
  const PluginsPane({super.key, this.padding, this.showHeader = true});

  final EdgeInsetsGeometry? padding;
  final bool showHeader;

  static const Key emptyKey = PluginsKeys.empty;
  static const Key listKey = PluginsKeys.list;
  static const Key loadingKey = PluginsKeys.loading;
  static const Key searchKey = PluginsKeys.search;
  static const Key importKey = PluginsKeys.import;
  static const Key importFileKey = PluginsKeys.importFile;
  static const Key importSubmitKey = PluginsKeys.importSubmit;
  static const Key importErrorKey = PluginsKeys.importError;
  static const Key deleteKey = PluginsKeys.delete;

  static Key itemKey(String id) => PluginsKeys.item(id);

  static Key enableKey(String id) => PluginsKeys.enable(id);

  static Key loadErrorKey(String id) => PluginsKeys.loadError(id);

  @override
  State<PluginsPane> createState() => PluginsPaneState();
}

class PluginsPaneState extends State<PluginsPane> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<PluginInstallation> _filtered(List<PluginInstallation> plugins) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return plugins;
    return [
      for (final plugin in plugins)
        if (plugin.manifest.name.toLowerCase().contains(query) ||
            plugin.manifest.description.toLowerCase().contains(query) ||
            plugin.manifest.id.toLowerCase().contains(query))
          plugin,
    ];
  }

  Widget _emptyState(AppLocalizations l10n, ColorScheme cs) {
    return Center(
      key: PluginsPane.emptyKey,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Lucide.Boxes,
                size: 44,
                color: cs.onSurface.withValues(alpha: 0.26),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.pluginsEmptyTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: AppFontWeights.semibold,
                  color: cs.onSurface.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.pluginsEmptyHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: cs.onSurface.withValues(alpha: 0.52),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.appColors.surfaceFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  l10n.pluginsEmptyFormat,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    height: 1.4,
                    color: cs.onSurface.withValues(alpha: 0.72),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: 260,
                child: IosTileButton(
                  key: PluginsPane.importFileKey,
                  icon: Lucide.FileUp,
                  label: l10n.pluginsImportFile,
                  onTap: () => unawaited(importPluginFromFile(context)),
                ),
              ),
            ],
          ),
        ),
      ),
    ).animate().fadeIn(duration: 200.ms);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final service = context.watch<PluginHostService>();
    final plugins = service.plugins;
    final filtered = _filtered(plugins);

    return Padding(
      padding: widget.padding ?? EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showHeader)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.pluginsTitle,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: AppFontWeights.emphasis,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  const PluginsImportButton(key: PluginsKeys.import),
                ],
              ),
            ),
          if (plugins.length > 8)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _PluginsSearchField(
                controller: _searchController,
                onChanged: () => setState(() {}),
              ),
            ),
          Expanded(
            child: FutureBuilder<void>(
              future: service.loaded,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(key: PluginsKeys.loading),
                  );
                }
                if (plugins.isEmpty) return _emptyState(l10n, cs);
                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      l10n.pluginsNoneFound,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  );
                }
                return ListView(
                  key: PluginsPane.listKey,
                  padding: const EdgeInsets.fromLTRB(0, 4, 0, 24),
                  children: [
                    SectionCard(
                      children: [
                        for (var i = 0; i < filtered.length; i++) ...[
                          if (i > 0) const IosRowDivider(),
                          _PluginTile(plugin: filtered[i]),
                        ],
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PluginsSearchField extends StatelessWidget {
  const _PluginsSearchField({
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return TextField(
      key: PluginsPane.searchKey,
      controller: controller,
      onChanged: (_) => onChanged(),
      cursorColor: cs.primary,
      style: TextStyle(color: cs.onSurface),
      decoration: InputDecoration(
        hintText: l10n.pluginsSearchHint,
        prefixIcon: Icon(
          Lucide.Search,
          size: 18,
          color: cs.onSurface.withValues(alpha: 0.6),
        ),
        suffixIcon: controller.text.isEmpty
            ? null
            : Tooltip(
                message: l10n.pluginsSearchClear,
                child: IosIconButton(
                  icon: Lucide.X,
                  size: 16,
                  semanticLabel: l10n.pluginsSearchClear,
                  onTap: () {
                    Haptics.light();
                    controller.clear();
                    onChanged();
                  },
                ),
              ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        filled: true,
        fillColor: context.appColors.surfaceFill,
        border: _searchBorder(cs.outlineVariant.withValues(alpha: 0.4)),
        enabledBorder: _searchBorder(cs.outlineVariant.withValues(alpha: 0.4)),
        focusedBorder: _searchBorder(cs.primary.withValues(alpha: 0.5)),
      ),
    );
  }

  OutlineInputBorder _searchBorder(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color),
  );
}

class _PluginTile extends StatelessWidget {
  const _PluginTile({required this.plugin});

  final PluginInstallation plugin;

  Future<void> _setEnabled(BuildContext context, bool value) async {
    try {
      await context.read<PluginHostService>().setEnabled(
        plugin.manifest.id,
        value,
      );
    } catch (error) {
      if (!context.mounted) return;
      showAppSnackBar(
        context,
        message: pluginErrorMessage(error),
        type: NotificationType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final manifest = plugin.manifest;
    final description = manifest.description.trim();
    final loadError = plugin.loadError?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IosNavRow(
          key: PluginsPane.itemKey(manifest.id),
          icon: Lucide.Box,
          label: manifest.name,
          labelWeight: AppFontWeights.medium,
          subtitle: description.isEmpty ? null : description,
          caption: l10n.pluginsVersion(manifest.version),
          onTap: () =>
              unawaited(showPluginDetail(context, pluginId: manifest.id)),
          trailing: IosSwitch(
            key: PluginsPane.enableKey(manifest.id),
            value: plugin.enabled,
            semanticLabel: l10n.pluginsEnabled,
            onChanged: (value) => unawaited(_setEnabled(context, value)),
          ),
        ),
        if (loadError != null && loadError.isNotEmpty)
          Padding(
            key: PluginsPane.loadErrorKey(manifest.id),
            padding: const EdgeInsets.fromLTRB(60, 0, 16, 10),
            child: Text(
              '${l10n.pluginsLoadError}: $loadError',
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
      ],
    );
  }
}
