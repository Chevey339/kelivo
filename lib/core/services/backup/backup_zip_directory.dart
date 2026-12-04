import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:chinese_codec/chinese_codec.dart';
import 'package:collection/collection.dart';

import 'backup_archive_limits.dart';

/// Keeps each ZIP member separate until its final path has been validated.
/// In particular, a GBK trail byte of 0x5c is not a directory separator.
class BackupZipDirectory {
  BackupZipDirectory.read(InputStream input) {
    final directory = ZipDirectory()..read(input);
    if (directory.fileHeaders.length > BackupArchiveLimits.entries) {
      throw const FormatException('zip_entry_count');
    }
    for (final header in directory.fileHeaders) {
      final file = header.file!;
      if (header.versionMadeBy >> 8 == 3 &&
          (header.externalFileAttributes >> 16) & 0xf000 == 0xa000) {
        throw FormatException('symbolic_link:${file.filename}');
      }
      files.add(file);

      // archive exposes the decoded name. Read the original bytes only when
      // needed for the Unicode Path CRC or an alternative character encoding.
      late final bytes = _localNameBytes(input, header.localHeaderOffset);
      final unicode =
          _unicodePath(header.extraField, () => bytes) ??
          _unicodePath(file.extraField, () => bytes);
      if (unicode != null) {
        file.filename = unicode;
        continue;
      }
      final flags = file.flags | header.generalPurposeBitFlag;
      if (flags & ZipEncoder.languageEncodingBitUtf8 != 0 ||
          file.filename.codeUnits.every((c) => c < 0x80)) {
        continue;
      }
      final candidate = _decode(gbk, bytes);
      if (candidate != null && candidate != file.filename) {
        _gbkNames[file] = (name: candidate, bytes: bytes);
      }
    }
  }

  final files = <ZipFile>[];
  final _gbkNames = <ZipFile, ({String name, Uint8List bytes})>{};

  /// A matching original path identifies the legacy encoding of a repack.
  /// Apply it to newly added names too, preserving known names and unmarked
  /// UTF-8 when the archive contains a mix.
  void resolveGbkNames(File manifest) {
    if (_gbkNames.isEmpty) return;
    final json = jsonDecode(manifest.readAsStringSync());
    if (json is! Map || json['entries'] is! Map) return;
    final paths = json['entries'] as Map;
    late final sortedPaths = paths.keys.cast<String>().toList()..sort();
    bool listed(String name) {
      final path = name.replaceAll('\\', '/');
      if (!path.endsWith('/')) return paths.containsKey(path);
      // The manifest lists files. A directory is evidenced by any child.
      final index = lowerBound(sortedPaths, path);
      return index < sortedPaths.length && sortedPaths[index].startsWith(path);
    }

    var usesGbk = false;
    final unlisted = <ZipFile, String>{};
    for (final entry in _gbkNames.entries) {
      final file = entry.key;
      if (listed(file.filename)) continue;
      final candidate = entry.value;
      final utf8Name = _decode(utf8, candidate.bytes);
      final matched = listed(candidate.name)
          ? candidate.name
          : _withKnownGbkDirectory(candidate, utf8Name, listed);
      if (matched != null) {
        file.filename = matched;
        usesGbk = true;
      } else if (utf8Name == null) {
        unlisted[file] = candidate.name;
      }
    }
    if (usesGbk) {
      for (final entry in unlisted.entries) {
        entry.key.filename = entry.value;
      }
    }
  }
}

/// A repacker can omit directory entries, and an edited leaf may be absent
/// from the manifest. Recover the deepest known parent. Preserve the spelling
/// of an unknown suffix only if the whole path was also valid UTF-8.
String? _withKnownGbkDirectory(
  ({String name, Uint8List bytes}) candidate,
  String? utf8Name,
  bool Function(String) listed,
) {
  final bytes = candidate.bytes;
  final firstNonAscii = bytes.indexWhere((byte) => byte >= 0x80);
  for (var i = bytes.length - 2; i > firstNonAscii; i--) {
    if (bytes[i] != 0x2f && bytes[i] != 0x5c) continue;
    final prefix = Uint8List.sublistView(bytes, 0, i + 1);
    final directory = _decode(gbk, prefix);
    // A raw backslash can also be the second byte of a GBK character.
    if (directory == null ||
        !(directory.endsWith('/') || directory.endsWith('\\'))) {
      continue;
    }
    final other = _decode(utf8, prefix) ?? latin1.decode(prefix);
    if (directory == other || !listed(directory) || listed(other)) continue;
    if (utf8Name == null) return candidate.name;
    return directory + utf8Name.substring(other.length);
  }
  return null;
}

Uint8List _localNameBytes(InputStream input, int offset) {
  // Fixed local header: name length at byte 26, extra length, then the name.
  final header = input.subset(position: offset + 26);
  final length = header.readUint16();
  header.skip(2);
  return header.readBytes(length).toUint8List();
}

String? _unicodePath(Uint8List? extra, Uint8List Function() rawName) {
  if (extra == null || extra.isEmpty) return null;
  final fields = InputMemoryStream(extra);
  while (fields.length >= 4) {
    final id = fields.readUint16();
    final size = fields.readUint16();
    if (size > fields.length) break;
    final field = fields.readBytes(size);
    // Info-ZIP Unicode Path, APPNOTE 4.6.9.
    if (id == 0x7075 &&
        size > 5 &&
        field.readByte() == 1 &&
        field.readUint32() == getCrc32(rawName())) {
      final name = _decode(utf8, field.toUint8List());
      if (name != null && name.isNotEmpty) return name;
    }
  }
  return null;
}

String? _decode(Encoding encoding, Uint8List bytes) {
  try {
    return encoding.decode(bytes);
  } on FormatException {
    return null;
  }
}
