import 'dart:io' show Directory, File;
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart'
    show SharePlatform;

bool get _isWindows => defaultTargetPlatform == TargetPlatform.windows;

Future<String> _windowsSharePath(String path) async {
  // GetFileFromPathAsync requires an absolute path with backslashes. Convert
  // before parsing so //server/share remains a UNC root in package:path.
  var native = path.replaceAll('/', p.windows.separator);
  if (p.windows.isRelative(native) || p.windows.isRootRelative(native)) {
    // Only Windows knows the working directory of another drive (D:pic.png).
    native = native.length > 1 && native[1] == ':'
        ? await File(native).resolveSymbolicLinks()
        : p.windows.join(Directory.current.path, native);
  }
  return p.windows.normalize(native);
}

/// Shares an existing file without reading or copying its contents.
Future<ShareResult> shareHostFile(
  String path, {
  String? fileName,
  String? mimeType,
  String? subject,
  Rect? sharePositionOrigin,
}) async {
  final source = _isWindows ? await _windowsSharePath(path) : path;
  return _share(
    ShareParams(
      files: [XFile(source, name: fileName, mimeType: mimeType)],
      fileNameOverrides: fileName == null ? null : [fileName],
      // Windows requires a title even when sharing only a file.
      title: _isWindows ? p.windows.basename(fileName ?? source) : null,
      text: _isWindows ? '' : null,
      subject: subject,
      sharePositionOrigin: sharePositionOrigin,
    ),
  );
}

Future<ShareResult> sharePlainText(
  String text, {
  String? subject,
  Rect? sharePositionOrigin,
}) {
  return _share(
    ShareParams(
      text: text,
      files: _isWindows ? const [] : null,
      title: _isWindows ? subject ?? 'Kelivo' : null,
      subject: subject,
      sharePositionOrigin: sharePositionOrigin,
    ),
  );
}

// share_plus 12 on Windows reuses the previous text and paths when omitted
// (fluttercommunity/plus_plugins#3558). Send explicit empty values through
// the registered platform implementation because SharePlus rejects them.
Future<ShareResult> _share(ShareParams params) => _isWindows
    ? SharePlatform.instance.share(params)
    : SharePlus.instance.share(params);
