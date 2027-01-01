import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/option_sheet.dart';
import '../../../theme/app_semantic_colors.dart';
import 'client_certificate_import.dart';

const _noCertificate = '';
const _importCertificate = '#import';

class ClientCertificateField extends StatelessWidget {
  const ClientCertificateField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final String? value;
  final ValueChanged<String?> onChanged;

  Future<void> _choose(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final certificates = context.read<SettingsProvider>().clientCertificates;
    final choice = await showOptionSheet<String>(
      context,
      title: l10n.clientCertificateFieldLabel,
      selected: value ?? _noCertificate,
      items: [
        OptionSheetItem(
          value: _noCertificate,
          label: l10n.clientCertificateNone,
        ),
        for (final certificate in certificates)
          OptionSheetItem(
            value: certificate.id,
            icon: Lucide.FileKey,
            label: certificate.name,
          ),
        OptionSheetItem(
          value: _importCertificate,
          icon: Lucide.Plus,
          label: l10n.clientCertificatesImport,
        ),
      ],
    );
    if (choice == null || !context.mounted) return;
    if (choice == _importCertificate) {
      final imported = await importClientCertificate(context);
      if (imported != null) onChanged(imported.id);
      return;
    }
    onChanged(choice == _noCertificate ? null : choice);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final certificates = context.watch<SettingsProvider>().clientCertificates;
    final selected = certificates.where((c) => c.id == value).firstOrNull;
    final missing = value != null && selected == null;
    final label = value == null
        ? l10n.clientCertificateNone
        : selected?.name ?? l10n.clientCertificateMissing;
    return Semantics(
      button: true,
      label: l10n.clientCertificateFieldLabel,
      value: label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _choose(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: context.appColors.surfaceFill,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.12),
                width: 0.6,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      color: missing
                          ? cs.error
                          : cs.onSurface.withValues(alpha: 0.88),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  Lucide.ChevronDown,
                  size: 18,
                  color: cs.onSurface.withValues(alpha: 0.55),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
