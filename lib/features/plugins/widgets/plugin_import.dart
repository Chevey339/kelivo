import 'dart:async';

import 'package:Kelivo/core/services/plugins/plugin_archive.dart';
import 'package:Kelivo/core/services/plugins/plugin_host_service.dart';
import 'package:Kelivo/features/plugins/widgets/plugin_labels.dart';
import 'package:Kelivo/features/settings/widgets/custom_theme_widgets.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/responsive/screen_type_helper.dart';
import 'package:Kelivo/shared/widgets/custom_bottom_sheet.dart';
import 'package:Kelivo/shared/widgets/form_sheet.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Selects a ZIP archive, previews its manifest, and installs after confirmation.
Future<void> importPluginFromFile(BuildContext context) async {
  final service = context.read<PluginHostService>();
  final l10n = AppLocalizations.of(context)!;
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['zip'],
    withData: true,
  );
  if (!context.mounted || result == null) return;
  final bytes = result.files.single.bytes;
  if (bytes == null) {
    showAppSnackBar(
      context,
      message: l10n.pluginsImportReadError,
      type: NotificationType.error,
    );
    return;
  }

  final PluginImportPreview preview;
  try {
    preview = await service.previewImport(bytes);
  } catch (error) {
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      message: pluginErrorMessage(error),
      type: NotificationType.error,
    );
    return;
  }
  if (!context.mounted) return;
  final installed = await _showImportPreview(context, service, preview);
  if (installed == true && context.mounted) {
    showAppSnackBar(
      context,
      message: l10n.pluginsImportSuccess,
      type: NotificationType.success,
    );
  }
}

Future<bool?> _showImportPreview(
  BuildContext context,
  PluginHostService service,
  PluginImportPreview preview,
) {
  final l10n = AppLocalizations.of(context)!;
  if (ResponsiveHelper.isDesktop(context)) {
    return showAppDialog<bool>(
      context,
      maxWidth: 560,
      child: _PluginImportForm(service: service, preview: preview),
    );
  }
  return showCustomBottomSheet<bool>(
    context: context,
    title: l10n.pluginsImportTitle,
    partialHeightFactor: 0.72,
    builder: (context, controller) => _PluginImportForm(
      service: service,
      preview: preview,
      scrollController: controller,
    ),
  );
}

class PluginsImportButton extends StatelessWidget {
  const PluginsImportButton({
    super.key,
    this.size = 22,
    this.minSize = 44,
    this.color,
  });

  final double size;
  final double? minSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Tooltip(
      message: l10n.pluginsImportTooltip,
      child: IosIconButton(
        icon: Lucide.Plus,
        size: size,
        minSize: minSize,
        color: color,
        semanticLabel: l10n.pluginsImportTooltip,
        onTap: () => unawaited(importPluginFromFile(context)),
      ),
    );
  }
}

class _PluginImportForm extends StatefulWidget {
  const _PluginImportForm({
    required this.service,
    required this.preview,
    this.scrollController,
  });

  final PluginHostService service;
  final PluginImportPreview preview;
  final ScrollController? scrollController;

  @override
  State<_PluginImportForm> createState() => _PluginImportFormState();
}

class _PluginImportFormState extends State<_PluginImportForm> {
  bool _busy = false;
  String? _error;

  Future<void> _install() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.install(widget.preview);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = pluginErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final desktop = ResponsiveHelper.isDesktop(context);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ManifestPreview(preview: widget.preview),
        if (_error != null)
          Padding(
            key: PluginsKeys.importError,
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        const SizedBox(height: 16),
        FormSheetActions(
          key: PluginsKeys.importSubmit,
          cancelLabel: l10n.pluginsCancel,
          confirmLabel: l10n.pluginsImportConfirm,
          onCancel: () => Navigator.of(context).pop(false),
          onConfirm: _busy ? null : _install,
          busy: _busy,
        ),
      ],
    );
    if (!desktop) {
      return SingleChildScrollView(
        controller: widget.scrollController,
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: content,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppDialogHeader(title: l10n.pluginsImportTitle),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.62,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: content,
          ),
        ),
      ],
    );
  }
}

class _ManifestPreview extends StatelessWidget {
  const _ManifestPreview({required this.preview});

  final PluginImportPreview preview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final manifest = preview.manifest;
    final secondary = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          manifest.name,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Text(
          '${manifest.id} · ${l10n.pluginsVersion(manifest.version)}',
          style: TextStyle(color: secondary, fontSize: 13),
        ),
        if (manifest.description.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(manifest.description, style: const TextStyle(height: 1.4)),
        ],
        const SizedBox(height: 18),
        Text(
          l10n.pluginsPermissions,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        if (manifest.httpPermissions.isEmpty)
          Text(l10n.pluginsNoPermissions, style: TextStyle(color: secondary))
        else
          for (final permission in manifest.httpPermissions)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                permission.origin
                    .replace(path: permission.path ?? '/')
                    .toString(),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
        const SizedBox(height: 14),
        Text(
          l10n.pluginsTools,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        if (manifest.tools.isEmpty)
          Text(l10n.pluginsNoTools, style: TextStyle(color: secondary))
        else
          for (final tool in manifest.tools)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('${tool.name} — ${tool.description}'),
            ),
      ],
    );
  }
}
