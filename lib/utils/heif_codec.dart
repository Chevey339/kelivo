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
    int quality,
    int maxLongEdge,
  ) async {
    if (Platform.isLinux) {
      return compress(await _decodeLinux(bytes), quality, maxLongEdge);
    }
    final image = await _decodeBuffer(
      await ui.ImmutableBuffer.fromUint8List(bytes),
    );
    try {
      return await jpeg(image, quality, maxLongEdge);
    } finally {
      image.dispose();
    }
  }

  Future<ui.Image> decode(File file, {int? maxEdge}) async {
    if (await file.length() > ToolImage.maxFileBytes) {
      throw const FormatException('HEIF file too large');
    }
    if (Platform.isLinux) {
      final handle = await file.open();
      final Uint8List bytes;
      try {
        bytes = await handle.read(ToolImage.maxFileBytes + 1);
      } finally {
        await handle.close();
      }
      final pixels = await _decodeLinux(bytes, premultiply: true);
      return _decodeBuffer(
        await ui.ImmutableBuffer.fromUint8List(pixels.rgba),
        raw: pixels,
        maxEdge: maxEdge,
      );
    }
    return _decodeBuffer(
      await ui.ImmutableBuffer.fromFilePath(file.path),
      maxEdge: maxEdge,
    );
  }

  Future<ui.Image> _decodeBuffer(
    ui.ImmutableBuffer buffer, {
    HeifPixels? raw,
    int? maxEdge,
  }) async {
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    try {
      descriptor = raw == null
          ? await ui.ImageDescriptor.encoded(buffer)
          : ui.ImageDescriptor.raw(
              buffer,
              width: raw.width,
              height: raw.height,
              pixelFormat: ui.PixelFormat.rgba8888,
            );
      _checkSize(descriptor.width, descriptor.height);
      final edge = math.max(descriptor.width, descriptor.height);
      final scale = maxEdge != null && edge > maxEdge ? maxEdge / edge : 1.0;
      codec = await descriptor.instantiateCodec(
        targetWidth: math.max(1, (descriptor.width * scale).round()),
        targetHeight: math.max(1, (descriptor.height * scale).round()),
      );
      if (codec.frameCount != 1) throw const FormatException('HEIF sequence');
      return (await codec.getNextFrame()).image;
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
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
    return Downsize().compressJpg(
      image: image,
      config: Config(
        data: pixels.rgba,
        quality: quality,
        maxLongEdge: maxLongEdge,
      ),
    );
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

/// Force ImageMagick's libheif reader to render the primary item, including
/// its tiles, transforms and auxiliary alpha. PAM keeps the output bounded
/// and leaves the only JPEG encode to Downsize.
Future<HeifPixels> _decodeLinux(
  Uint8List input, {
  bool premultiply = false,
}) async {
  if (input.length > ToolImage.maxFileBytes) {
    throw const FormatException('HEIF file too large');
  }
  final scratch = await Directory.systemTemp.createTemp('kelivo-heif-');
  try {
    final process = await Process.start(
      'magick',
      [
        '-regard-warnings',
        '-limit', 'thread', '2',
        '-limit', 'width', '32768',
        '-limit', 'height', '32768',
        '-limit', 'area', '${ToolImage.maxPixels}',
        '-limit', 'memory', '768MiB',
        '-limit', 'map', '0',
        '-limit', 'disk', '0',
        '-limit', 'list-length', '2',
        '-define', 'heic:primary-image=true',
        'HEIC:-',
        '-colorspace', 'sRGB',
        '-type', 'TrueColorAlpha',
        // Flutter's raw descriptor expects premultiplied RGBA. Downsize
        // expects straight RGBA and composites it before resizing.
        if (premultiply) ...['-alpha', 'associate'],
        '-depth', '8',
        'PAM:-',
      ],
      environment: {'MAGICK_TEMPORARY_PATH': scratch.path},
    );
    final timeout = Timer(
      const Duration(seconds: 20),
      () => process.kill(ProcessSignal.sigkill),
    );
    final stderr = process.stderr.drain<void>();
    final sent = _writeInput(process, input);
    try {
      final buffer = BytesBuilder(copy: false);
      await for (final chunk in process.stdout) {
        if (buffer.length + chunk.length > ToolImage.maxPixels * 4 + 128) {
          throw const FormatException('Invalid HEIF image');
        }
        buffer.add(chunk);
      }
      final exitCode = await process.exitCode;
      if (!await sent || exitCode != 0) {
        throw const FormatException(
          'Invalid HEIF image or missing HEIC support in ImageMagick',
        );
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
      await process.exitCode;
      await sent;
      await stderr;
    }
  } finally {
    await scratch.delete(recursive: true);
  }
}

Future<bool> _writeInput(Process process, Uint8List input) async {
  try {
    process.stdin.add(input);
    await process.stdin.close();
    return true;
  } on IOException {
    return false;
  }
}
