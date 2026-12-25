import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:downsize/downsize.dart';
import 'package:image/image.dart' as img;

import '../core/services/tool_image.dart';

/// Decode only at import or explicit edit. Keep the same pixel limits for
/// editor previews and final exports, including tiled primary images.
class HeifCodec {
  const HeifCodec();

  Future<Uint8List> convert(
    Uint8List bytes,
    String? path,
    int quality,
    int maxLongEdge,
  ) async {
    // The MOV demuxer needs seekable input for grids. Normal imports already
    // have an owned file, so no additional disk copy is necessary.
    Directory? temporary;
    try {
      if (path == null) {
        temporary = await Directory.systemTemp.createTemp('kelivo-heif-');
        path = (await File(
          '${temporary.path}/source.heic',
        ).writeAsBytes(bytes)).path;
      }
      final file = File(path);
      if (Platform.isLinux) {
        return await compress(await _decodeLinux(file), quality, maxLongEdge);
      }
      final image = await decode(file);
      try {
        return await jpeg(image, quality, maxLongEdge);
      } finally {
        image.dispose();
      }
    } finally {
      await temporary?.delete(recursive: true);
    }
  }

  Future<ui.Image> decode(File file, {int? maxEdge}) async {
    if (await file.length() > ToolImage.maxFileBytes) {
      throw const FormatException('HEIF file too large');
    }
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    try {
      if (Platform.isLinux) {
        final pixels = await _decodeLinux(file);
        buffer = await ui.ImmutableBuffer.fromUint8List(pixels.rgba);
        descriptor = ui.ImageDescriptor.raw(
          buffer,
          width: pixels.width,
          height: pixels.height,
          pixelFormat: ui.PixelFormat.rgba8888,
        );
      } else {
        buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
        descriptor = await ui.ImageDescriptor.encoded(buffer);
      }
      _checkSize(descriptor.width, descriptor.height);
      final edge = math.max(descriptor.width, descriptor.height);
      codec = await descriptor.instantiateCodec(
        targetWidth: maxEdge != null && edge > maxEdge
            ? math.max(1, (descriptor.width * maxEdge / edge).round())
            : null,
      );
      if (codec.frameCount != 1) throw const FormatException('HEIF sequence');
      return (await codec.getNextFrame()).image;
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  Future<Uint8List> jpeg(ui.Image image, int quality, int maxLongEdge) async {
    final bytes = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (bytes == null) throw const FormatException('Missing HEIF pixels');
    final pixels = (
      width: image.width,
      height: image.height,
      rgba: Uint8List.sublistView(bytes),
    );
    return compress(pixels, quality, maxLongEdge);
  }

  Future<Uint8List> compress(HeifPixels pixels, int quality, int maxLongEdge) =>
      Isolate.run(() => encode(pixels, quality, maxLongEdge));

  Uint8List encode(HeifPixels pixels, int quality, int maxLongEdge) {
    final image = img.Image.fromBytes(
      width: pixels.width,
      height: pixels.height,
      bytes: pixels.rgba.buffer,
      bytesOffset: pixels.rgba.offsetInBytes,
      numChannels: 4,
    );
    final output = Downsize().dynamicResize(image, maxLongEdge: maxLongEdge);
    return img.encodeJpg(output, quality: quality);
  }
}

typedef HeifPixels = ({int width, int height, Uint8List rgba});

void _checkSize(int width, int height) {
  if (width <= 0 ||
      height <= 0 ||
      width > 32768 ||
      height > 32768 ||
      width * height > ToolImage.maxPixels) {
    throw const FormatException('Invalid HEIF image');
  }
}

/// Let FFmpeg assemble tiled images. Selecting v:0 can return only the
/// first tile. PAM carries the actual output dimensions and raw RGBA.
Future<HeifPixels> _decodeLinux(File file) async {
  final process = await Process.start('ffmpeg', [
    '-nostdin',
    '-loglevel',
    'error',
    '-xerror',
    '-protocol_whitelist',
    'file',
    '-f',
    'mov',
    '-max_pixels',
    '${ToolImage.maxPixels}',
    '-threads',
    '2',
    '-i',
    file.absolute.path,
    '-frames:v',
    '1',
    '-pix_fmt',
    'rgba',
    '-c:v',
    'pam',
    '-f',
    'image2pipe',
    'pipe:1',
  ]);
  final timeout = Timer(
    const Duration(seconds: 20),
    () => process.kill(ProcessSignal.sigkill),
  );
  try {
    unawaited(process.stderr.drain<void>());
    final buffer = BytesBuilder(copy: false);
    await for (final chunk in process.stdout) {
      if (buffer.length + chunk.length > ToolImage.maxPixels * 4 + 128) {
        throw const FormatException('Invalid HEIF image');
      }
      buffer.add(chunk);
    }
    if (await process.exitCode != 0) {
      throw const FormatException('Invalid HEIF image');
    }
    final bytes = buffer.takeBytes();
    final header = RegExp(
      r'^P7\nWIDTH (\d+)\nHEIGHT (\d+)\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n',
    ).firstMatch(String.fromCharCodes(bytes.take(128)));
    if (header == null) throw const FormatException('Invalid HEIF image');
    final width = int.parse(header[1]!);
    final height = int.parse(header[2]!);
    _checkSize(width, height);
    if (bytes.length - header.end != width * height * 4) {
      throw const FormatException('Invalid HEIF image');
    }
    return (
      width: width,
      height: height,
      rgba: Uint8List.sublistView(bytes, header.end),
    );
  } finally {
    timeout.cancel();
    process.kill(ProcessSignal.sigkill);
  }
}
