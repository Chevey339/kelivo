import 'dart:async';
import 'dart:convert';

import 'package:Kelivo/core/services/plugins/plugin_host_service.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_labels.dart';
import 'package:Kelivo/features/settings/widgets/custom_theme_widgets.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/responsive/screen_type_helper.dart';
import 'package:Kelivo/shared/widgets/form_sheet.dart';
import 'package:Kelivo/shared/widgets/ios_form_text_field.dart';
import 'package:Kelivo/shared/widgets/ios_tile_button.dart';
import 'package:Kelivo/shared/widgets/section_card.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

Future<void> showPluginDetail(
  BuildContext context, {
  required String pluginId,
}) {
  if (ResponsiveHelper.isDesktop(context)) {
    return showAppDialog<void>(
      context,
      maxWidth: 640,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: PluginDetailView(pluginId: pluginId, dialog: true),
      ),
    );
  }
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => PluginDetailPage(pluginId: pluginId),
    ),
  );
}

class PluginDetailPage extends StatelessWidget {
  const PluginDetailPage({super.key, required this.pluginId});

  final String pluginId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.pluginsDetails)),
      body: PluginDetailView(pluginId: pluginId),
    );
  }
}

class PluginDetailView extends StatelessWidget {
  const PluginDetailView({
    super.key,
    required this.pluginId,
    this.dialog = false,
  });

  final String pluginId;
  final bool dialog;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final plugins = context.watch<PluginHostService>().plugins;
    final matches = plugins.where((item) => item.manifest.id == pluginId);
    final plugin = matches.isEmpty ? null : matches.first;
    final body = plugin == null
        ? Center(child: Text(l10n.pluginsNotFound))
        : SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, dialog ? 20 : 32),
            child: _PluginDetailContent(
              key: ValueKey(plugin.manifest.id),
              plugin: plugin,
            ),
          );
    if (!dialog) return body;
    return Column(
      children: [
        AppDialogHeader(title: plugin?.manifest.name ?? l10n.pluginsDetails),
        Expanded(child: body),
      ],
    );
  }
}

class _PluginDetailContent extends StatefulWidget {
  const _PluginDetailContent({super.key, required this.plugin});

  final PluginInstallation plugin;

  @override
  State<_PluginDetailContent> createState() => _PluginDetailContentState();
}

class _PluginDetailContentState extends State<_PluginDetailContent> {
  final _controllers = <String, TextEditingController>{};
  final _defaults = <String, Object?>{};
  bool _saving = false;
  bool _deleting = false;
  String? _configError;

  @override
  void initState() {
    super.initState();
    final manifest = widget.plugin.manifest;
    final properties = manifest.configSchema['properties'];
    final keys = <String>{
      ...manifest.configDefaults.keys,
      ...widget.plugin.config.keys,
      if (properties is Map) ...properties.keys.map((key) => key.toString()),
    }.toList()..sort();
    for (final key in keys) {
      final hasValue =
          widget.plugin.config.containsKey(key) ||
          manifest.configDefaults.containsKey(key);
      final value = widget.plugin.config.containsKey(key)
          ? widget.plugin.config[key]
          : manifest.configDefaults[key];
      _controllers[key] = TextEditingController(
        text: hasValue ? jsonEncode(value) : '',
      );
      if (manifest.configDefaults.containsKey(key)) {
        _defaults[key] = manifest.configDefaults[key];
      }
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _deleting) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _saving = true;
      _configError = null;
    });
    final config = <String, dynamic>{};
    for (final entry in _controllers.entries) {
      final source = entry.value.text.trim();
      if (source.isEmpty) continue;
      try {
        config[entry.key] = jsonDecode(source);
      } on FormatException {
        setState(() {
          _saving = false;
          _configError = l10n.pluginsConfigInvalid(entry.key);
        });
        return;
      }
    }
    try {
      await context.read<PluginHostService>().updateConfig(
        widget.plugin.manifest.id,
        config,
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: l10n.pluginsConfigSaved,
        type: NotificationType.success,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _configError = pluginErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _uninstall() async {
    if (_deleting || _saving) return;
    final l10n = AppLocalizations.of(context)!;
    final service = context.read<PluginHostService>();
    final navigator = Navigator.of(context);
    final confirmed = await showAppDialog<bool>(
      context,
      maxWidth: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDialogHeader(
            title: l10n.pluginsDeleteTitle(widget.plugin.manifest.name),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.pluginsDeleteMessage,
                  style: const TextStyle(height: 1.4),
                ),
                const SizedBox(height: 18),
                FormSheetActions(
                  key: PluginsKeys.deleteConfirm,
                  cancelLabel: l10n.pluginsCancel,
                  confirmLabel: l10n.pluginsDeleteConfirm,
                  destructive: true,
                  onCancel: () => Navigator.of(context).pop(false),
                  onConfirm: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await service.uninstall(widget.plugin.manifest.id);
      if (navigator.mounted) await navigator.maybePop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _deleting = false);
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
    final manifest = widget.plugin.manifest;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (manifest.description.trim().isNotEmpty) ...[
          Text(manifest.description, style: const TextStyle(height: 1.45)),
          const SizedBox(height: 18),
        ],
        _DetailRow(label: l10n.pluginsId, value: manifest.id),
        _DetailRow(
          label: l10n.pluginsVersion(manifest.version),
          value: manifest.entry,
        ),
        if (widget.plugin.loadError?.trim().isNotEmpty == true) ...[
          const SizedBox(height: 12),
          Text(
            '${l10n.pluginsLoadError}: ${widget.plugin.loadError}',
            key: PluginsKeys.loadError(manifest.id),
            style: TextStyle(color: cs.error, height: 1.4),
          ),
        ],
        const SizedBox(height: 20),
        _DetailList(
          title: l10n.pluginsPermissions,
          emptyLabel: l10n.pluginsNoPermissions,
          values: [
            for (final permission in manifest.httpPermissions)
              permission.origin
                  .replace(path: permission.path ?? '/')
                  .toString(),
          ],
        ),
        const SizedBox(height: 16),
        _DetailList(
          title: l10n.pluginsTools,
          emptyLabel: l10n.pluginsNoTools,
          values: [
            for (final tool in manifest.tools)
              '${tool.name} — ${tool.description}',
          ],
        ),
        const SizedBox(height: 20),
        Text(
          l10n.pluginsConfiguration,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SectionCard(
          key: PluginsKeys.config,
          children: [
            if (_controllers.isEmpty)
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  l10n.pluginsConfigEmpty,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              )
            else
              for (final entry in _controllers.entries) ...[
                IosFormTextField(
                  label: entry.key,
                  controller: entry.value,
                  hintText: _defaults.containsKey(entry.key)
                      ? l10n.pluginsConfigDefault(
                          jsonEncode(_defaults[entry.key]),
                        )
                      : l10n.pluginsConfigJsonHint,
                  inlineLabel: false,
                  minLines: 1,
                  maxLines: 5,
                  enabled: !_saving && !_deleting,
                  autocorrect: false,
                  enableSuggestions: false,
                  textStyle: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                  ),
                ),
              ],
            if (_configError != null)
              Padding(
                key: PluginsKeys.configError,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Text(
                  _configError!,
                  style: TextStyle(color: cs.error, fontSize: 13, height: 1.35),
                ),
              ),
          ],
        ),
        if (_controllers.isNotEmpty) ...[
          const SizedBox(height: 12),
          IosTileButton(
            key: PluginsKeys.configSave,
            icon: Lucide.Check,
            label: l10n.pluginsConfigSave,
            enabled: !_saving && !_deleting,
            backgroundColor: cs.primary,
            foregroundColor: cs.primary,
            onTap: () => unawaited(_save()),
          ),
        ],
        const SizedBox(height: 24),
        IosTileButton(
          key: PluginsKeys.delete,
          icon: Lucide.Trash2,
          label: l10n.pluginsDelete,
          enabled: !_deleting && !_saving,
          backgroundColor: cs.error,
          foregroundColor: cs.error,
          onTap: () => unawaited(_uninstall()),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          SelectableText(
            value,
            style: const TextStyle(fontFamily: 'monospace'),
          ),
        ],
      ),
    );
  }
}

class _DetailList extends StatelessWidget {
  const _DetailList({
    required this.title,
    required this.emptyLabel,
    required this.values,
  });

  final String title;
  final String emptyLabel;
  final List<String> values;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        if (values.isEmpty)
          Text(
            emptyLabel,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (final value in values)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: SelectableText(value),
            ),
      ],
    );
  }
}
