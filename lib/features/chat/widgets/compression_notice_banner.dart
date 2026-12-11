import '../../../core/models/compression_config.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/chat/context_compression_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/snackbar.dart';
import 'chat_surface.dart';

class CompressionNoticeBanner extends StatefulWidget {
  const CompressionNoticeBanner({
    super.key,
    required this.conversationId,
    required this.hasDraft,
    required this.onCompress,
  });
  final String conversationId;
  final bool hasDraft;
  final Future<void> Function(CompressionNotice) onCompress;
  @override
  State<CompressionNoticeBanner> createState() =>
      _CompressionNoticeBannerState();
}

class _CompressionNoticeBannerState extends State<CompressionNoticeBanner> {
  bool busy = false;
  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          message: error.toString(),
          type: NotificationType.error,
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.read<ChatService>();
    final service = chat.contextCompression;
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final id = widget.conversationId;
        final notice = service.noticeFor(id);
        if (notice == null) return const SizedBox.shrink();
        final cost = notice.kind == CompressionNoticeKind.multipleRequests;
        final message = switch (notice.kind) {
          CompressionNoticeKind.nearLimit => l10n.compressionNearLimit,
          CompressionNoticeKind.multipleRequests =>
            l10n.compressionMultipleNotice(
              notice.requests,
              notice.used.toString(),
            ),
          CompressionNoticeKind.overflow => l10n.compressionOverflowNotice,
        };
        final wallpaper = chatWallpaperCardColors(context, floating: true);
        return SectionCard(
          backgroundColor: wallpaper?.fill,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message),
                Wrap(
                  spacing: 12,
                  children: [
                    IosTextButton(
                      color: wallpaper?.accent,
                      label: notice.failedMessage != null
                          ? l10n.compressionOverflowAction
                          : widget.hasDraft && !cost
                          ? l10n.compressionCompressAndSend
                          : l10n.compressionQuickAction,
                      onPressed: busy
                          ? null
                          : () => run(() => widget.onCompress(notice)),
                    ),
                    IosTextButton(
                      color: wallpaper?.accent,
                      label: cost
                          ? l10n.compressionAlwaysAllow
                          : l10n.compressionEnableGlobal,
                      onPressed: busy
                          ? null
                          : () => run(() async {
                              final settings = context.read<SettingsProvider>();
                              await settings.setCompressionDefaults(
                                settings.compressionDefaults.withOverrides(
                                  cost
                                      ? {'confirmMultipleRequests': false}
                                      : {'mode': 'auto'},
                                ),
                              );
                              if (!cost) {
                                await chat.setConversationCompressionMode(
                                  id,
                                  null,
                                );
                                if (notice.kind ==
                                        CompressionNoticeKind.nearLimit &&
                                    identical(service.noticeFor(id), notice)) {
                                  service.clearNotice(id);
                                }
                              } else if (mounted &&
                                  widget.conversationId == id &&
                                  identical(service.noticeFor(id), notice)) {
                                await widget.onCompress(notice);
                              }
                            }),
                    ),
                    if (notice.kind == CompressionNoticeKind.nearLimit)
                      IosTextButton(
                        color: wallpaper?.accent,
                        label: l10n.compressionDisableChat,
                        onPressed: busy
                            ? null
                            : () => run(() async {
                                await chat.setConversationCompressionMode(
                                  id,
                                  AutoCompressionMode.off,
                                );
                                service.clearNotice(id);
                              }),
                      ),
                    IosTextButton(
                      color: wallpaper?.accent,
                      label: l10n.commonClose,
                      onPressed: busy
                          ? null
                          : () => service.clearNotice(id, snooze: true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
