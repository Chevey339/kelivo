import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/services/browser/browser_image.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../utils/clipboard_image_data.dart';

Future<void> showBrowserImageMenu(
  BuildContext context,
  Uri source, {
  required Future<Map<String, String>> Function(String) headersForUrl,
  required bool Function() isCurrentDocument,
  String? referer,
}) async {
  final l = AppLocalizations.of(context)!;
  Future<void> action(
    String label,
    String success,
    Future<void> Function() run,
  ) async {
    if (!context.mounted || !isCurrentDocument()) return;
    try {
      await run();
      if (context.mounted && success.isNotEmpty) {
        showAppSnackBar(
          context,
          message: success,
          type: NotificationType.success,
        );
      }
    } catch (_) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          message: l.browserActionFailed(label),
          type: NotificationType.error,
        );
      }
    }
  }

  await showMobileActionSheet(
    context,
    items: [
      ActionSheetItem(
        icon: LucideIcons.imageDown,
        label: l.imageViewerPageSaveButton,
        onTap: () => action(
          l.imageViewerPageSaveButton,
          l.imageViewerPageSaveSuccess,
          () async {
            // Android 10 in this app opts into legacy external storage.
            if ((await DeviceInfoPlugin().androidInfo).version.sdkInt <= 29 &&
                !(await Permission.storage.request()).isGranted) {
              throw StateError('Gallery permission denied');
            }
            await withBrowserImageFile(
              source,
              headersForUrl: headersForUrl,
              referer: referer,
              use: (file, _) async {
                final result = await ImageGallerySaverPlus.saveFile(file.path);
                if (result is! Map || result['isSuccess'] != true) {
                  throw StateError('Gallery write failed');
                }
              },
            );
          },
        ),
      ),
      ActionSheetItem(
        icon: LucideIcons.copy,
        label: l.imageViewerPageCopyButton,
        onTap: () => action(
          l.imageViewerPageCopyButton,
          l.chatMessageWidgetCopiedToClipboard,
          () => withBrowserImageFile(
            source,
            headersForUrl: headersForUrl,
            referer: referer,
            use: (file, format) async {
              if (!await writeClipboardImage(
                await file.readAsBytes(),
                format: format,
                suggestedName: 'image.$format',
              )) {
                throw StateError('Clipboard unavailable');
              }
            },
          ),
        ),
      ),
      // Large data URLs exceed Android's text clipboard transaction budget.
      if (source.toString().length <= 32 * 1024)
        ActionSheetItem(
          icon: LucideIcons.link,
          label: l.browserCopyImageAddress,
          onTap: () => action(
            l.browserCopyImageAddress,
            l.browserLinkCopied,
            () => Clipboard.setData(ClipboardData(text: source.toString())),
          ),
        ),
      if (!source.isScheme('data'))
        ActionSheetItem(
          icon: LucideIcons.externalLink,
          label: l.browserOpenExternal,
          onTap: () => action(l.browserOpenExternal, '', () async {
            if (!await launchUrl(
              source,
              mode: LaunchMode.externalApplication,
            )) {
              throw StateError('Could not open URL');
            }
          }),
        ),
    ],
  );
}
