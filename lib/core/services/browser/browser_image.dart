import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../utils/clipboard_image_data.dart';
import '../../../utils/svg_image_provider.dart';
import 'browser_download.dart';
import 'browser_workspace_resources.dart';

const _maxImageBytes = 32 * 1024 * 1024;

Uri? browserImageSource(InAppWebViewHitTestResult hit) {
  if (hit.type != InAppWebViewHitTestResultType.IMAGE_TYPE &&
      hit.type != InAppWebViewHitTestResultType.SRC_IMAGE_ANCHOR_TYPE) {
    return null;
  }
  // Android WebView reports the image URL in extra for both hit types.
  final value = hit.extra;
  if (value == null || value.length > _maxImageBytes * 3 + 256) return null;
  final uri = Uri.tryParse(value);
  if (uri == null) return null;
  if (isBrowserDownloadUrl(uri) &&
      !BrowserWorkspaceResources.isInternalHost(uri.host)) {
    return uri;
  }
  try {
    return uri.data?.mimeType.toLowerCase().startsWith('image/') == true
        ? uri
        : null;
  } on FormatException {
    return null;
  }
}

/// Supply a correctly named temporary image for the duration of the action.
/// Original PNG/GIF/WebP/JPEG bytes survive both clipboard and gallery writes.
Future<void> withBrowserImageFile(
  Uri source, {
  required Future<Map<String, String>> Function(String) headersForUrl,
  required Future<void> Function(File, String format) use,
  String? referer,
}) async {
  final directory = await (await getTemporaryDirectory()).createTemp(
    'browser-image-',
  );
  try {
    final file = File(p.join(directory.path, 'image'));
    final data = source.data;
    if (data != null) {
      final bytes = data.contentAsBytes();
      if (bytes.length > _maxImageBytes) {
        throw const FormatException('Image too large');
      }
      await file.writeAsBytes(bytes);
    } else {
      final token = CancelToken();
      await downloadBrowserFile(
        source,
        file.path,
        headersForUrl: headersForUrl,
        referer: referer,
        cancelToken: token,
        onProgress: (received, total) {
          if (received > _maxImageBytes || total > _maxImageBytes) {
            token.cancel('Image too large');
          }
        },
      );
    }
    if (await file.length() > _maxImageBytes) {
      throw const FormatException('Image too large');
    }
    final reader = await file.open();
    late final Uint8List prefix;
    try {
      prefix = await reader.read(128);
    } finally {
      await reader.close();
    }
    var format = detectClipboardImageFormat(bytes: prefix);
    if (format.isEmpty) {
      final xml = String.fromCharCodes(prefix).trimLeft().startsWith('<');
      final Uint8List bytes;
      if (xml ||
          data?.mimeType == 'image/svg+xml' ||
          p.url.extension(source.path).toLowerCase() == '.svg') {
        bytes = await SvgImageProvider(
          file.path,
        ).pngBytes(requireSupportedContent: true);
      } else {
        final prepared = await prepareClipboardImageBytes(
          bytes: await file.readAsBytes(),
        );
        if (prepared == null) throw const FormatException('Unsupported image');
        bytes = prepared.bytes;
      }
      format = 'png';
      await file.writeAsBytes(bytes);
    }
    await use(await file.rename('${file.path}.$format'), format);
  } finally {
    await directory.delete(recursive: true);
  }
}
