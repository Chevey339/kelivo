import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/text_attachment_limit.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/text_input_dialog.dart';
import 'settings_search_target.dart';

class TextAttachmentLimitRow extends StatelessWidget {
  const TextAttachmentLimitRow({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final limit = context.select(
      (SettingsProvider s) => s.textAttachmentLimitMiB,
    );
    return SettingsSearchTarget.wrap(
      context,
      l.textAttachmentReadLimitTitle,
      IosNavRow(
        icon: Lucide.FileText,
        label: l.textAttachmentReadLimitTitle,
        subtitle: l.textAttachmentReadLimitHint,
        subtitleMaxLines: null,
        labelMaxLines: 2,
        detailText: '$limit',
        focusable: true,
        onTap: () async {
          final result = await showDialog<String>(
            context: context,
            builder: (context) => TextInputDialog(
              title: l.textAttachmentReadLimitTitle,
              initialValue: '$limit',
              hint: '${TextAttachmentLimit.defaultMiB}',
              invalidMessage: l.textAttachmentReadLimitHint,
              submitLabel: MaterialLocalizations.of(context).okButtonLabel,
              keyboardType: TextInputType.number,
              valid: (text) {
                final value = int.tryParse(text, radix: 10);
                return value != null && TextAttachmentLimit.isValidMiB(value);
              },
            ),
          );
          if (result != null && context.mounted) {
            await context.read<SettingsProvider>().setTextAttachmentLimitMiB(
              int.parse(result, radix: 10),
            );
          }
        },
      ),
    );
  }
}
