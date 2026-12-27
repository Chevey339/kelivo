import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:downsize/downsize.dart';
import 'package:image/image.dart' as img;

import '../core/services/tool_image.dart';
import '../core/utils/multimodal_input_utils.dart';

/// Decode only at import or explicit edit. Keep the same pixel limits for
/// editor previews and final exports, including tiled primary images.
class HeifCodec {
  const HeifCodec();

  Future<Uint8List?> convert(
    Uint8List bytes,
    int quality,
    int maxLongEdge, {
    required bool includeTransparent,
  }) async {
    final alpha = _requiresAlpha(bytes);
    if (alpha && !includeTransparent) return null;
    return _compress(
      await decodePixels(bytes),
      quality,
      maxLongEdge,
      includeTransparent: includeTransparent,
      expectsAlpha: alpha,
    );
  }

  Future<HeifPixels> decodePixels(Uint8List bytes) async {
    if (Platform.isLinux) return _decodeLinux(bytes);
    final image = await _decodeBuffer(
      await ui.ImmutableBuffer.fromUint8List(bytes),
    );
    try {
      return await _pixels(image);
    } finally {
      image.dispose();
    }
  }

  Future<ui.Image> decode(File file, {int? maxEdge}) async {
    final handle = await file.open();
    final Uint8List bytes;
    try {
      bytes = await handle.read(ToolImage.maxFileBytes + 1);
    } finally {
      await handle.close();
    }
    if (bytes.length > ToolImage.maxFileBytes) {
      throw const FormatException('HEIF file too large');
    }
    final alpha = _requiresAlpha(bytes);
    if (Platform.isLinux) {
      final pixels = await _decodeLinux(bytes, premultiply: true);
      if (alpha && !_hasTransparency(pixels.rgba)) throw _lostAlpha;
      return _decodeBuffer(
        await ui.ImmutableBuffer.fromUint8List(pixels.rgba),
        raw: pixels,
        maxEdge: maxEdge,
      );
    }
    final image = await _decodeBuffer(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      maxEdge: maxEdge,
    );
    try {
      if (alpha && !_hasTransparency((await _pixels(image)).rgba)) {
        throw _lostAlpha;
      }
      return image;
    } catch (_) {
      image.dispose();
      rethrow;
    }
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
      // Sequence uploads require opt-in upstream. Like GIF, keep frame zero.
      return (await codec.getNextFrame()).image;
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
  }

  Future<HeifPixels> _pixels(ui.Image image) async {
    final bytes = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (bytes == null) throw const FormatException('Missing HEIF pixels');
    return (
      width: image.width,
      height: image.height,
      rgba: Uint8List.sublistView(bytes),
    );
  }

  Future<Uint8List?> jpeg(
    ui.Image image,
    int quality,
    int maxLongEdge, {
    required bool includeTransparent,
  }) async {
    return _compress(
      await _pixels(image),
      quality,
      maxLongEdge,
      includeTransparent: includeTransparent,
    );
  }

  Future<Uint8List?> _compress(
    HeifPixels pixels,
    int quality,
    int maxLongEdge, {
    required bool includeTransparent,
    bool expectsAlpha = false,
  }) => Isolate.run(() {
    if (expectsAlpha && !_hasTransparency(pixels.rgba)) throw _lostAlpha;
    if (!includeTransparent && _hasTransparency(pixels.rgba)) return null;
    return encode(pixels, quality, maxLongEdge);
  });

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

const _lostAlpha = FormatException('HEIF decoder lost source alpha');

bool _hasTransparency(Uint8List rgba) {
  for (var i = 3; i < rgba.length; i += 4) {
    if (rgba[i] != 255) return true;
  }
  return false;
}

const _uncertainAlpha = FormatException('Uncertain HEIF source alpha');

// Flutter exposes no source alpha flag. Check auxiliary items (auxC, including
// tiles) and tracks (auxi) before trusting an opaque decode. An uncertain type
// must throw, since a policy skip would make the original sendable.
bool _requiresAlpha(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);

  // Bound the type string to its own box, including extended-size headers.
  ({int start, int end}) bounds(int offset, int limit) {
    if (offset < 0 || offset + 8 > limit) throw _uncertainAlpha;
    var size = data.getUint32(offset);
    var header = 8;
    if (size == 1) {
      header = 16;
      if (offset + header > limit) throw _uncertainAlpha;
      size = data.getUint64(offset + 8);
    }
    if (size < header || size > limit - offset) throw _uncertainAlpha;
    return (start: offset + header, end: offset + size);
  }

  var alpha = false;
  var hasReference = false;
  var hasType = false;
  for (var offset = 0; offset < bytes.length;) {
    // Compressed media can contain any byte pattern, including "auxC".
    final media =
        offset + 8 <= bytes.length &&
        data.getUint32(offset + 4) == 0x6d646174; // mdat
    if (media && data.getUint32(offset) == 0) break; // extends to EOF
    final box = bounds(offset, bytes.length);
    final first = offset + 4;
    offset = box.end;
    if (media) continue;
    for (var i = first; i + 4 <= box.end; i++) {
      if (bytes[i] != 0x61 || bytes[i + 1] != 0x75 || bytes[i + 2] != 0x78) {
        continue;
      }
      final marker = String.fromCharCodes(bytes, i, i + 4);
      if (marker == 'auxl') hasReference = true;
      if (marker != 'auxC' && marker != 'auxi') continue;
      final aux = bounds(i - 4, box.end);
      // FullBox version and flags must be zero. Do not borrow the NUL
      // terminator from the next box or accept a prefix of a known type.
      final start = aux.start + 4;
      if (start >= aux.end || data.getUint32(aux.start) != 0) {
        throw _uncertainAlpha;
      }
      final type = Uint8List.sublistView(bytes, start, aux.end);
      final length = type.indexOf(0);
      if (length <= 0 || length > 64) throw _uncertainAlpha;
      switch (String.fromCharCodes(type, 0, length)) {
        case 'urn:mpeg:hevc:2015:auxid:1':
        case 'urn:mpeg:avc:2015:auxid:1':
        case 'urn:mpeg:mpegB:cicp:systems:auxiliary:alpha':
          alpha = true;
        case 'urn:mpeg:hevc:2015:auxid:2':
        case 'urn:mpeg:mpegB:cicp:systems:auxiliary:depth':
        case 'urn:com:apple:photo:2020:aux:hdrgainmap':
          break;
        default:
          throw _uncertainAlpha;
      }
      hasType = true;
      // Skip the identifier itself ("auxiliary" also starts with "auxi").
      i = start + length;
    }
  }
  if (hasReference && !hasType) throw _uncertainAlpha;
  return alpha;
}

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
        if (isHeifMime(sniffMimeFromBytes(input))) ...[
          '-define',
          'heic:primary-image=true',
          'HEIC:-',
        ] else
          'HEIC:-[0]',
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
