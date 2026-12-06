import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/compression_config.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/snackbar.dart';
import 'context_dialog.dart';

/// Actions for the conversation whose context window is open.
class ConversationCompressionActions extends StatefulWidget {
  const ConversationCompressionActions({
    super.key,
    required this.conversationId,
    required this.onCompress,
    required this.onCustomize,
  });

  final String conversationId;
  final VoidCallback? onCompress, onCustomize;

  @override
  State<ConversationCompressionActions> createState() =>
      _ConversationCompressionActionsState();
}

class _ConversationCompressionActionsState
    extends State<ConversationCompressionActions> {
  (ChatService, String, int)? _loaded;
  Future<Map<String, dynamic>>? _overrides;
  bool _saving = false;

  Future<void> _toggle(ChatService chat, bool enabled) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await chat.setConversationAutoCompression(
        widget.conversationId,
        enabled,
        context.read<SettingsProvider>().compressionDefaults,
      );
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          message: error.toString(),
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final chat = context.read<ChatService?>();
    final defaults = context.select<SettingsProvider?, AutoCompressionMode?>(
      (s) => s?.compressionDefaults.mode,
    );
    return SectionCard(
      padding: EdgeInsets.zero,
      children: [
        if (chat != null && defaults != null) ...[
          ValueListenableBuilder<int>(
            valueListenable: chat.compressionSettingsRevision,
            builder: (context, revision, _) {
              final source = (chat, widget.conversationId, revision);
              if (_loaded != source) {
                _loaded = source;
                _overrides = chat.compressionOverrides(widget.conversationId);
              }
              return FutureBuilder<Map<String, dynamic>>(
                future: _overrides,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return ContextActionRow(
                      icon: Lucide.Sparkles,
                      label: l.compressionThisChatAuto,
                      trailing: IosTextButton(
                        label: l.retry,
                        onPressed: () => setState(() => _loaded = null),
                      ),
                    );
                  }
                  final resolved = snapshot.data?['mode'];
                  final enabled =
                      resolved == 'auto' ||
                      (resolved != 'off' &&
                          defaults == AutoCompressionMode.auto);
                  final ready =
                      snapshot.connectionState == ConnectionState.done &&
                      !_saving;
                  return ContextActionRow(
                    icon: Lucide.Sparkles,
                    label: l.compressionThisChatAuto,
                    onTap: ready ? () => _toggle(chat, !enabled) : null,
                    trailing: IosSwitch(
                      value: enabled,
                      semanticLabel: l.compressionThisChatAuto,
                      onChanged: ready ? (value) => _toggle(chat, value) : null,
                    ),
                  );
                },
              );
            },
          ),
          const IosRowDivider(indent: 43),
        ],
        Row(
          children: [
            Expanded(
              child: ContextActionRow(
                icon: Lucide.package2,
                label: l.compressionQuickAction,
                onTap: widget.onCompress,
              ),
            ),
            if (widget.onCustomize != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: IosTextButton(
                  label: l.compressionCustomize,
                  onPressed: widget.onCustomize,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
