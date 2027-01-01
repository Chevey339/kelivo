import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/client_certificate.dart';
import '../../../core/providers/mcp_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_tile_button.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../theme/app_font_weights.dart';
import '../widgets/client_certificate_import.dart';
import '../widgets/custom_theme_widgets.dart';

class ClientCertificatesPage extends StatelessWidget {
  const ClientCertificatesPage({super.key});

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
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(l10n.settingsPageClientCertificates),
      ),
      body: const ClientCertificatesContent(),
    );
  }
}

class ClientCertificatesContent extends StatelessWidget {
  const ClientCertificatesContent({super.key, this.padding});

  final EdgeInsetsGeometry? padding;

  Future<void> _rename(
    BuildContext context,
    ClientCertificate certificate,
  ) async {
    final settings = context.read<SettingsProvider>();
    final name = await askClientCertificateName(
      context,
      initialValue: certificate.name,
    );
    if (name == null || name == certificate.name) return;
    await settings.renameClientCertificate(certificate.id, name);
  }

  Future<void> _delete(
    BuildContext context,
    ClientCertificate certificate,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final settings = context.read<SettingsProvider>();
    final mcp = context.read<McpProvider>();
    final confirmed = await showAppDialog<bool>(
      context,
      maxWidth: 380,
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.clientCertificatesDeleteTitle,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: AppFontWeights.emphasis,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                l10n.clientCertificatesDeleteMessage(certificate.name),
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
              const SizedBox(height: 16),
              IosTileButton(
                icon: Lucide.Trash2,
                label: l10n.clientCertificatesDelete,
                backgroundColor: cs.error,
                onTap: () => Navigator.of(ctx).pop(true),
              ),
              const SizedBox(height: 8),
              IosTileButton(
                icon: Lucide.X,
                label: l10n.clientCertificatesCancel,
                onTap: () => Navigator.of(ctx).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true) return;
    await mcp.clearClientCertificate(certificate.id);
    await settings.removeClientCertificate(certificate.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final certificates = context.watch<SettingsProvider>().clientCertificates;
    return ListView(
      padding: padding ?? const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(
            l10n.clientCertificatesDescription,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: cs.onSurface.withValues(alpha: 0.7),
            ),
          ),
        ),
        SectionCard(
          children: [
            if (certificates.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
                child: Text(
                  l10n.clientCertificatesEmpty,
                  style: TextStyle(
                    fontSize: 14,
                    color: cs.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ),
            for (var i = 0; i < certificates.length; i++) ...[
              if (i > 0) const IosRowDivider(),
              IosNavRow(
                icon: Lucide.FileKey,
                label: certificates[i].name,
                onTap: () => _rename(context, certificates[i]),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IosIconButton(
                      icon: Lucide.Pencil,
                      size: 18,
                      minSize: 36,
                      tooltip: l10n.clientCertificatesRename,
                      semanticLabel: l10n.clientCertificatesRename,
                      onTap: () => _rename(context, certificates[i]),
                    ),
                    IosIconButton(
                      icon: Lucide.Trash2,
                      size: 18,
                      minSize: 36,
                      color: cs.error,
                      tooltip: l10n.clientCertificatesDelete,
                      semanticLabel: l10n.clientCertificatesDelete,
                      onTap: () => _delete(context, certificates[i]),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        IosTileButton(
          icon: Lucide.Plus,
          label: l10n.clientCertificatesImport,
          onTap: () => importClientCertificate(context),
        ),
      ],
    );
  }
}
