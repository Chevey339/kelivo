import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../utils/utf16_safe_cut.dart';
import 'context_compression_status.dart';

class CompressionErrorNotice extends StatelessWidget {
  const CompressionErrorNotice({
    super.key,
    required this.error,
    this.showOriginal = false,
    this.localOperation = false,
    this.maxLines,
  });

  final String error;
  final int? maxLines;
  final bool showOriginal, localOperation;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final reason = compressionErrorLabel(
      l,
      error,
      localOperation: localOperation,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: SelectableText(reason, maxLines: maxLines),
              ),
            ),
            IosIconButton(
              icon: LucideIcons.copy,
              size: 15,
              minSize: 32,
              tooltip: l.backupProgressCopyError,
              semanticLabel: l.backupProgressCopyError,
              onTap: () => Clipboard.setData(ClipboardData(text: error)),
            ),
          ],
        ),
        if (showOriginal && error != reason)
          SelectableText(
            truncateHeadUtf16Safe(error, 4096),
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}
