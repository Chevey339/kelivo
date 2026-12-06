import '../features/chat/widgets/conversation_compression_actions.dart';
import '../features/chat/widgets/context_dialog.dart';
import '../features/chat/widgets/image_context_panel.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../features/home/services/context_usage_service.dart';
import '../icons/lucide_adapter.dart';
import '../l10n/app_localizations.dart';
import '../shared/widgets/context_usage_details.dart';
import '../shared/widgets/ios_tactile.dart';
import 'desktop_glass_popover.dart';
import 'model_spec_edit_dialog.dart';

const Key contextUsagePopoverKey = ValueKey<String>('context-usage-popover');

Future<void> showContextUsagePopover(
  BuildContext context, {
  required GlobalKey anchorKey,
  required String conversationId,
  required String draftText,
  ValueChanged<String>? onAttachImage,
  Future<void> Function()? onOperations,
  Future<void> Function()? onCompress,
  Future<void> Function()? onCustomize,
}) async {
  final keyContext = anchorKey.currentContext;
  if (keyContext == null) return;

  final box = keyContext.findRenderObject() as RenderBox?;
  if (box == null) return;
  final offset = box.localToGlobal(Offset.zero);
  final size = box.size;
  final anchorRect = Rect.fromLTWH(
    offset.dx,
    offset.dy,
    size.width,
    size.height,
  );

  final usage = context.read<ContextUsageService>();
  unawaited(usage.refresh(conversationId, draftText: draftText));

  var requestSetWindow = false;
  var requestImages = false;
  Future<void> Function()? afterClose;
  await showDesktopGlassPopover(
    context,
    anchorRect: anchorRect,
    width: (size.width - 16).clamp(260.0, 720.0),
    builder: (ctx, handle) => _ContextUsagePopoverContent(
      conversationId: conversationId,
      onOperations: onOperations == null
          ? null
          : () async {
              afterClose = onOperations;
              await handle.close();
            },
      onCompress: onCompress == null
          ? null
          : () async {
              afterClose = onCompress;
              await handle.close();
            },
      onCustomize: onCustomize == null
          ? null
          : () async {
              afterClose = onCustomize;
              await handle.close();
            },
      onImages: () async {
        requestImages = true;
        await handle.close();
      },
      onRequestSetWindow: () async {
        requestSetWindow = true;
        await handle.close();
      },
    ),
  );
  if (!context.mounted) return;
  if (afterClose case final action?) {
    await action();
    return;
  }
  if (requestImages) {
    await showImageContextPanel(
      context,
      conversationId,
      onAttach: onAttachImage,
    );
    return;
  }
  if (!requestSetWindow) return;

  final snap = usage.snapshot(conversationId) ?? usage.current;
  if (snap == null || snap.providerKey.isEmpty || snap.modelId.isEmpty) {
    return;
  }
  final saved = await showDesktopModelSpecEditDialog(
    context,
    providerKey: snap.providerKey,
    modelKey: snap.modelId,
  );
  if (saved == true && context.mounted) {
    await usage.refresh(conversationId, force: true);
  }
}

class _ContextUsagePopoverContent extends StatelessWidget {
  const _ContextUsagePopoverContent({
    required this.conversationId,
    required this.onRequestSetWindow,
    required this.onImages,
    this.onOperations,
    this.onCompress,
    this.onCustomize,
  });

  final VoidCallback? onCompress, onCustomize;
  final String conversationId;
  final Future<void> Function() onImages;
  final Future<void> Function()? onOperations;
  final Future<void> Function() onRequestSetWindow;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final usage = context.watch<ContextUsageService>();
    final snapshot = usage.snapshot(conversationId) ?? usage.current;
    final refreshLabel = snapshot?.state == ContextUsageState.failed
        ? l10n.retry
        : l10n.contextUsageRefresh;
    final showSetWindow =
        snapshot != null &&
        snapshot.contextWindow == null &&
        snapshot.providerKey.isNotEmpty &&
        snapshot.modelId.isNotEmpty;

    return ConstrainedBox(
      key: contextUsagePopoverKey,
      constraints: const BoxConstraints(maxHeight: 420),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ContextUsageBreakdown(
              snapshot: snapshot,
              headerTrailing: IosIconButton(
                tooltip: refreshLabel,
                semanticLabel: refreshLabel,
                icon: Lucide.RefreshCw,
                size: 16,
                onTap: () => usage.refresh(conversationId, force: true),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Divider(
                height: 1,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.08),
              ),
            ),
            if (onCompress != null)
              ConversationCompressionActions(
                conversationId: conversationId,
                onCompress: onCompress,
                onCustomize: onCustomize,
              ),
            if (onOperations != null)
              ContextActionRow(
                icon: Lucide.History,
                label: l10n.contextOperationsTitle,
                showChevron: true,
                onTap: () => unawaited(onOperations!()),
              ),
            ContextActionRow(
              icon: Lucide.Image,
              label: l10n.imageContextTitle,
              showChevron: true,
              onTap: () => unawaited(onImages()),
            ),
            if (showSetWindow)
              ContextActionRow(
                key: const ValueKey('context-usage-set-window'),
                icon: Lucide.Settings2,
                label: l10n.contextUsageSetWindow,
                showChevron: true,
                onTap: () => unawaited(onRequestSetWindow()),
              ),
          ],
        ),
      ),
    );
  }
}
