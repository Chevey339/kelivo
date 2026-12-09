import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:super_clipboard/super_clipboard.dart';

import 'safe_resize_image.dart';

@visibleForTesting
int debugClipboardImageCodecCalls = 0;

@visibleForTesting
({int width, int height})? debugLastClipboardDecodeTarget;

String detectClipboardImageFormat({required List<int> bytes}) {
  if (bytes.isEmpty) return '';
  final view = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  return switch (sniffClipboardImageMime(view)) {
    'image/png' => 'png',
    'image/jpeg' => 'jpeg',
    'image/gif' => 'gif',
    'image/webp' => 'webp',
    _ => '',
  };
}

/// Strict signatures for clipboard passthrough.
@visibleForTesting
String? sniffClipboardImageMime(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    return 'image/png';
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38 &&
      (bytes[4] == 0x37 || bytes[4] == 0x39) &&
      bytes[5] == 0x61) {
    return 'image/gif';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}

Future<({Uint8List bytes, String format, bool converted})?>
prepareClipboardImageBytes({required Uint8List bytes}) async {
  final magic = detectClipboardImageFormat(bytes: bytes);
  if (magic.isNotEmpty) {
    return (bytes: bytes, format: magic, converted: false);
  }

  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    debugClipboardImageCodecCalls += 1;
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final decode = computeViewerDecodePixels(
      logicalWidth: descriptor.width.toDouble(),
      logicalHeight: descriptor.height.toDouble(),
      devicePixelRatio: 1,
    );
    debugLastClipboardDecodeTarget = decode;
    codec = await descriptor.instantiateCodec(
      targetWidth: decode.width,
      targetHeight: decode.height,
    );
    final frame = await codec.getNextFrame();
    image = frame.image;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    return (bytes: data.buffer.asUint8List(), format: 'png', converted: true);
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}

Future<bool> writeClipboardImage(
  Uint8List bytes, {
  required String format,
  required String suggestedName,
}) async {
  final clipboard = SystemClipboard.instance;
  final encoding = switch (format) {
    'png' => Formats.png,
    'jpeg' => Formats.jpeg,
    'gif' => Formats.gif,
    'webp' => Formats.webp,
    _ => null,
  };
  if (clipboard == null || encoding == null) return false;
  await clipboard.write([
    DataWriterItem(suggestedName: suggestedName)..add(encoding(bytes)),
  ]);
  return true;
}
