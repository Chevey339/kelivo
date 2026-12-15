import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'plugin_manifest.dart';

const int pluginArchiveMaxEntries = 128;
const int pluginArchiveMaxFileBytes = 1024 * 1024;
const int pluginArchiveMaxTotalBytes = 8 * 1024 * 1024;
const int pluginArchiveMaxCompressionRatio = 1000;

class PluginImportPreview {
  PluginImportPreview({
    required this.manifest,
    required Map<String, List<int>> files,
  }) : files = Map.unmodifiable({
         for (final entry in files.entries)
           entry.key: UnmodifiableListView(Uint8List.fromList(entry.value)),
       });

  final PluginManifest manifest;

  /// Root-relative POSIX paths and their uncompressed contents.
  final Map<String, List<int>> files;
}

/// Parses an in-memory ZIP without executing its entry or writing to disk.
PluginImportPreview previewPluginArchive(List<int> archiveBytes) {
  try {
    if (archiveBytes.length < 4 ||
        archiveBytes[0] != 0x50 ||
        archiveBytes[1] != 0x4b ||
        archiveBytes[2] != 0x03 ||
        archiveBytes[3] != 0x04) {
      throw const PluginFormatException('archive', 'must be a ZIP file');
    }
    final decoder = ZipDecoder();
    final archive = decoder.decodeBytes(archiveBytes);
    final headers = decoder.directory.fileHeaders;
    if (headers.isEmpty || headers.length > pluginArchiveMaxEntries) {
      throw PluginFormatException(
        'archive.entries',
        'must contain between 1 and $pluginArchiveMaxEntries entries',
      );
    }

    final foldedNames = <String>{};
    var declaredTotal = 0;
    for (var index = 0; index < headers.length; index++) {
      final header = headers[index];
      final field = 'archive.entries[$index]';
      final rawName = header.filename;
      final name = rawName.endsWith('/')
          ? rawName.substring(0, rawName.length - 1)
          : rawName;
      _validateArchivePath(name, '$field.name');
      if (!foldedNames.add(name.toLowerCase())) {
        throw PluginFormatException(
          '$field.name',
          'duplicate or case-colliding archive path',
        );
      }
      if (header.generalPurposeBitFlag & 0x1 != 0 ||
          header.compressionMethod == 99) {
        throw PluginFormatException(field, 'encrypted entries are not allowed');
      }
      if (header.compressionMethod != 0 && header.compressionMethod != 8) {
        throw PluginFormatException(
          field,
          'only stored and deflated ZIP entries are supported',
        );
      }
      final fileType = (header.externalFileAttributes >> 16) & 0xf000;
      if (fileType == 0xa000) {
        throw PluginFormatException(field, 'symbolic links are not allowed');
      }
      final declaredSize = header.uncompressedSize;
      if (declaredSize > pluginArchiveMaxFileBytes) {
        throw PluginFormatException(
          '$field.size',
          'exceeds the $pluginArchiveMaxFileBytes-byte file limit',
        );
      }
      declaredTotal += declaredSize;
      if (declaredTotal > pluginArchiveMaxTotalBytes) {
        throw PluginFormatException(
          'archive.totalSize',
          'exceeds the $pluginArchiveMaxTotalBytes-byte limit',
        );
      }
      final compressedSize = header.compressedSize;
      if ((declaredSize > 0 && compressedSize == 0) ||
          (compressedSize > 0 &&
              declaredSize >
                  compressedSize * pluginArchiveMaxCompressionRatio)) {
        throw PluginFormatException(
          '$field.size',
          'compression ratio exceeds $pluginArchiveMaxCompressionRatio:1',
        );
      }
    }

    final files = <String, List<int>>{};
    var actualTotal = 0;
    for (final file in archive) {
      if (file.isSymbolicLink) {
        throw PluginFormatException(
          'archive.${file.name}',
          'symbolic links are not allowed',
        );
      }
      if (file.isDirectory) continue;
      _validateArchivePath(file.name, 'archive.${file.name}');
      final content = file.readBytes();
      if (content == null || content.length != file.size) {
        throw PluginFormatException(
          'archive.${file.name}',
          'declared size does not match uncompressed content',
        );
      }
      if (content.length > pluginArchiveMaxFileBytes) {
        throw PluginFormatException(
          'archive.${file.name}',
          'exceeds the $pluginArchiveMaxFileBytes-byte file limit',
        );
      }
      actualTotal += content.length;
      if (actualTotal > pluginArchiveMaxTotalBytes) {
        throw PluginFormatException(
          'archive.totalSize',
          'exceeds the $pluginArchiveMaxTotalBytes-byte limit',
        );
      }
      if (file.crc32 != null && getCrc32(content) != file.crc32) {
        throw PluginFormatException(
          'archive.${file.name}',
          'CRC does not match uncompressed content',
        );
      }
      files[file.name] = content;
    }
    if (actualTotal != declaredTotal) {
      throw const PluginFormatException(
        'archive.totalSize',
        'declared sizes do not match uncompressed content',
      );
    }
    final manifestBytes = files['manifest.json'];
    if (manifestBytes == null) {
      throw const PluginFormatException(
        'manifest.json',
        'must exist exactly at the archive root',
      );
    }
    final String manifestSource;
    try {
      manifestSource = utf8.decode(manifestBytes);
    } on FormatException catch (error) {
      throw PluginFormatException('manifest.json', error.message);
    }
    final manifest = PluginManifest.parse(manifestSource);
    if (!files.containsKey(manifest.entry)) {
      throw PluginFormatException(
        'entry',
        'archive does not contain ${manifest.entry}',
      );
    }
    return PluginImportPreview(manifest: manifest, files: files);
  } on PluginFormatException {
    rethrow;
  } on Object catch (error) {
    throw PluginFormatException('archive', 'invalid ZIP: $error');
  }
}

void _validateArchivePath(String path, String field) {
  final parts = path.split('/');
  if (path.isEmpty ||
      path.startsWith('/') ||
      path.endsWith('/') ||
      path.contains('\\') ||
      path.contains('\u0000') ||
      parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
    throw PluginFormatException(field, 'must be a safe relative POSIX path');
  }
}
