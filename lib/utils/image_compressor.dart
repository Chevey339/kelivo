import 'dart:io';
import 'dart:ui' as ui;

import 'package:downsize/downsize.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/services/tool_image.dart';
import '../core/utils/multimodal_input_utils.dart';
import 'app_directories.dart';
import 'heif_codec.dart';
import 'svg_image_provider.dart';
import 'upload_dedupe.dart';

class ImageCompressConfig {
  const ImageCompressConfig({
    required this.enabled,
    required this.quality,
    required this.maxLongEdge,
    required this.includeTransparent,
  });

  final bool enabled;
  final int quality;
  final int maxLongEdge;
  final bool includeTransparent;
}

class ImageCompressor {
  static const int kMinBytesToCompress = 64 * 1024;

  @visibleForTesting
  static HeifCodec heifCodec = const HeifCodec();

  static Future<Uint8List> _readSource(
    File file,
    ImageCompressConfig config,
  ) async {
    if (!config.enabled) return file.readAsBytes();
    final handle = await file.open();
    try {
      final length = await handle.length();
      if (length > ToolImage.maxFileBytes) {
        final header = await handle.read(mediaMimeHeaderBytes);
        if (_isHeifSource(header, file.path)) {
          throw const FormatException('HEIF file too large');
        }
        await handle.setPosition(0);
      }
      return await handle.read(length);
    } finally {
      await handle.close();
    }
  }

  /// Keeps the imported pixels as an edit baseline without making our own
  /// source copy look like a shared upload during a second dedupe pass.
  static Future<({UploadWrite source, UploadWrite? image})?> prepareForEditing(
    String sourcePath,
    Directory directory,
    ImageCompressConfig config, {
    bool ownsSource = false,
    bool reuseSourceInPlace = false,
    Future<UploadWrite> Function(String sourcePath)? renderEdits,
  }) async {
    try {
      final file = File(sourcePath);
      final svg =
          p.extension(sourcePath).toLowerCase() == '.svg' &&
          await sniffMimeFromFile(sourcePath) == null;
      final bytes = svg
          ? await SvgImageProvider(file.absolute.path).pngBytes(scale: 1)
          : await _readSource(file, config);
      final source =
          !svg &&
              (ownsSource || reuseSourceInPlace) &&
              _inDirectory(sourcePath, directory)
          ? UploadWrite(sourcePath, reused: !ownsSource)
          : await _writeToUploadDir(
              svg ? p.setExtension(sourcePath, '.png') : sourcePath,
              directory,
              bytes,
              asJpeg: false,
            );
      try {
        if (renderEdits != null) {
          return (source: source, image: await renderEdits(source.path));
        }
        final compressed = await compressBytes(
          bytes,
          config,
          sourcePath: source.path,
        );
        if (compressed == null) return (source: source, image: source);
        final image = await _writeToUploadDir(
          sourcePath,
          directory,
          compressed,
          asJpeg: true,
        );
        return (source: source, image: image);
      } catch (error) {
        debugPrint(
          '[ImageCompressor] Failed to prepare image $sourcePath: $error',
        );
        return (source: source, image: null);
      }
    } catch (error) {
      debugPrint('[ImageCompressor] Failed to import $sourcePath: $error');
      return null;
    }
  }

  /// Compresses [srcPath] into [dir].
  ///
  /// Optional compression may keep the original. Required HEIF conversion
  /// instead returns null on failure so the draft remains recoverable.
  static Future<UploadWrite?> compressToUploadDir(
    String srcPath,
    Directory dir,
    ImageCompressConfig config, {
    bool reuseSourceInPlace = false,
  }) async {
    Uint8List? originalBytes;
    try {
      originalBytes = await _readSource(File(srcPath), config);
      final compressed = await compressBytes(
        originalBytes,
        config,
        sourcePath: srcPath,
      );
      if (compressed == null &&
          reuseSourceInPlace &&
          _inDirectory(srcPath, dir)) {
        return UploadWrite(srcPath, reused: true);
      }
      return await _writeToUploadDir(
        srcPath,
        dir,
        compressed ?? originalBytes,
        asJpeg: compressed != null,
      );
    } catch (error, stackTrace) {
      debugPrint('[ImageCompressor] Failed to compress $srcPath: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (originalBytes != null &&
          !(config.enabled && _isHeifSource(originalBytes, srcPath))) {
        try {
          return await _writeToUploadDir(
            srcPath,
            dir,
            originalBytes,
            asJpeg: false,
          );
        } catch (copyError) {
          debugPrint(
            '[ImageCompressor] Failed to copy original $srcPath: $copyError',
          );
        }
      }
      return null;
    }
  }

  static bool _inDirectory(String path, Directory directory) =>
      p.equals(File(path).absolute.parent.path, directory.absolute.path);

  /// Use the same single JPEG pass for a rendered HEIF edit as for import.
  static Future<UploadWrite?> storeHeifEdit(
    ui.Image image,
    Directory directory,
    ImageCompressConfig config,
  ) async {
    final bytes = await heifCodec.jpeg(
      image,
      config.quality,
      config.maxLongEdge,
      includeTransparent: config.includeTransparent,
    );
    if (bytes == null) return null;
    return _writeToUploadDir(
      'edit_${DateTime.now().microsecondsSinceEpoch}.jpg',
      directory,
      bytes,
      asJpeg: true,
    );
  }

  /// Persists already encoded pixels without introducing a second owner for
  /// the file that this operation just created.
  static Future<UploadWrite> storeEncodedImage(
    String name,
    Directory directory,
    Uint8List bytes,
    ImageCompressConfig config,
  ) async {
    final compressed = await compressBytes(bytes, config);
    return _writeToUploadDir(
      name,
      directory,
      compressed ?? bytes,
      asJpeg: compressed != null,
    );
  }

  static bool _isHeifSource(Uint8List bytes, String? path) {
    final mime =
        sniffMimeFromBytes(bytes) ?? inferMediaMimeFromSource(path ?? '');
    return isHeifFamilyMime(mime);
  }

  /// Eligible HEIF photos bypass the size thresholds. A policy skip keeps
  /// the original, whereas a failed conversion must propagate to the draft.
  static Future<Uint8List?> compressBytes(
    Uint8List bytes,
    ImageCompressConfig config, {
    String? sourcePath,
  }) async {
    if (!config.enabled) return null;
    if (_isHeifSource(bytes, sourcePath)) {
      final mime = sniffMimeFromBytes(bytes);
      if (!isHeifFamilyMime(mime) || bytes.length > ToolImage.maxFileBytes) {
        throw const FormatException('Unsupported HEIF image');
      }
      if (!isHeifMime(mime) && !config.includeTransparent) return null;
      return heifCodec.convert(
        bytes,
        config.quality,
        config.maxLongEdge,
        includeTransparent: config.includeTransparent,
      );
    }
    if (bytes.lengthInBytes < kMinBytesToCompress) {
      return null;
    }

    try {
      return await compute(
        _compressTask,
        _CompressTaskParams(
          bytes: bytes,
          quality: config.quality,
          maxLongEdge: config.maxLongEdge,
          includeTransparent: config.includeTransparent,
        ),
      );
    } catch (error, stackTrace) {
      debugPrint('[ImageCompressor] Compression failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  static Future<UploadWrite> _writeToUploadDir(
    String srcPath,
    Directory dir,
    Uint8List bytes, {
    required bool asJpeg,
  }) async {
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    // A picker can return JPEG pixels under a HEIC name or vice versa.
    var originalName = p.basename(srcPath);
    if (!asJpeg) {
      final mime = sniffMimeFromBytes(bytes);
      final heifName = isHeifFamilyMime(inferMediaMimeFromSource(originalName));
      final extension = switch (mime) {
        final mime? when isHeifFamilyMime(mime) =>
          '.${AppDirectories.extFromMime(mime)}',
        'image/jpeg' when heifName => '.jpg',
        'image/png' when heifName => '.png',
        _ => null,
      };
      if (extension != null) {
        originalName = p.setExtension(originalName, extension);
      }
    }
    final baseName = p.basenameWithoutExtension(originalName);
    final outputName = asJpeg
        ? '${baseName.isEmpty ? 'image' : baseName}.jpg'
        : (originalName.isEmpty ? 'image' : originalName);

    // Reuse an already stored image with the same name and bytes instead of
    // piling up copies; this also covers re-importing a file from [dir].
    final existing = await UploadDedupe.findIdentical(dir, bytes, outputName);
    if (existing != null) return UploadWrite(existing, reused: true);

    final reserved = await UploadDedupe.reserveUniqueFile(dir, outputName);
    try {
      await reserved.writeAsBytes(bytes, flush: true);
      return UploadWrite(reserved.path, reused: false);
    } catch (_) {
      try {
        await reserved.delete();
      } catch (_) {}
      rethrow;
    }
  }
}

enum _DetectedImageFormat { jpeg, png, gif, other }

class _CompressTaskParams {
  const _CompressTaskParams({
    required this.bytes,
    required this.quality,
    required this.maxLongEdge,
    required this.includeTransparent,
  });

  final Uint8List bytes;
  final int quality;
  final int maxLongEdge;
  final bool includeTransparent;
}

Uint8List? _compressTask(_CompressTaskParams params) {
  final format = _detectFormat(params.bytes);

  switch (format) {
    case _DetectedImageFormat.jpeg:
      break;
    case _DetectedImageFormat.png:
      if (!params.includeTransparent && _pngNeedsOptIn(params.bytes)) {
        return null;
      }
      break;
    case _DetectedImageFormat.gif:
    case _DetectedImageFormat.other:
      if (!params.includeTransparent) {
        return null;
      }
      break;
  }

  final compressed = Downsize().compress(
    Config(
      data: params.bytes,
      quality: params.quality,
      maxLongEdge: params.maxLongEdge,
    ),
  );
  if (compressed == null ||
      compressed.lengthInBytes >= params.bytes.lengthInBytes) {
    return null;
  }
  return compressed;
}

_DetectedImageFormat _detectFormat(Uint8List bytes) {
  if (bytes.lengthInBytes >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return _DetectedImageFormat.jpeg;
  }
  if (bytes.lengthInBytes >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0d &&
      bytes[5] == 0x0a &&
      bytes[6] == 0x1a &&
      bytes[7] == 0x0a) {
    return _DetectedImageFormat.png;
  }
  if (bytes.lengthInBytes >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38 &&
      (bytes[4] == 0x37 || bytes[4] == 0x39) &&
      bytes[5] == 0x61) {
    return _DetectedImageFormat.gif;
  }
  return _DetectedImageFormat.other;
}

bool _pngNeedsOptIn(Uint8List bytes) {
  const ihdrChunkEnd = 33;
  if (bytes.lengthInBytes < ihdrChunkEnd ||
      _readUint32(bytes, 8) != 13 ||
      !_isChunkType(bytes, 12, 0x49, 0x48, 0x44, 0x52)) {
    return false;
  }

  // This is intentionally conservative: color types 4/6 and tRNS mean the
  // image can contain transparency. An all-opaque alpha channel is therefore
  // skipped too; proving otherwise would require the full pixel scan avoided
  // here.
  final colorType = bytes[25];
  if (colorType == 4 || colorType == 6) return true;

  var offset = ihdrChunkEnd;
  while (offset + 12 <= bytes.lengthInBytes) {
    final dataLength = _readUint32(bytes, offset);
    if (dataLength > bytes.lengthInBytes - offset - 12) return false;

    final typeOffset = offset + 4;
    if (_isChunkType(bytes, typeOffset, 0x74, 0x52, 0x4e, 0x53) ||
        _isChunkType(bytes, typeOffset, 0x61, 0x63, 0x54, 0x4c)) {
      return true;
    }
    if (_isChunkType(bytes, typeOffset, 0x49, 0x44, 0x41, 0x54) ||
        _isChunkType(bytes, typeOffset, 0x49, 0x45, 0x4e, 0x44)) {
      return false;
    }
    offset += dataLength + 12;
  }
  return false;
}

int _readUint32(Uint8List bytes, int offset) {
  return bytes[offset] << 24 |
      bytes[offset + 1] << 16 |
      bytes[offset + 2] << 8 |
      bytes[offset + 3];
}

bool _isChunkType(Uint8List bytes, int offset, int a, int b, int c, int d) {
  return bytes[offset] == a &&
      bytes[offset + 1] == b &&
      bytes[offset + 2] == c &&
      bytes[offset + 3] == d;
}
