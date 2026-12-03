import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import 'kelivo_file_uri.dart';

/// Decode in bounded blocks, including when one network event contains the
/// entire image. The decoder carries incomplete base64 quartets between blocks.
const inlineImageBlockSize = 64 * 1024;

Iterable<String> inlineImageBlocks(
  String text, {
  int start = 0,
  int? end,
}) sync* {
  final stop = end ?? text.length;
  while (start < stop) {
    final next = (start + inlineImageBlockSize).clamp(start, stop);
    yield text.substring(start, next);
    start = next;
  }
}

typedef InlineImageFile = ({File file, String hash, int size});

extension InlineImageLocation on InlineImageFile {
  String get uri => KelivoFileUri.encodeFromAbsolute(
    file.path,
    root: file.parent.parent.path,
  )!;
}

Future<InlineImageFile> writeInlineImage(
  Stream<String> encoded,
  Directory dir,
  String extension, {
  String prefix = 'img',
  Directory? stagingDirectory,
}) => writeImageBytes(
  encoded
      .map((chunk) => chunk.replaceAll(_whitespace, ''))
      .transform(base64.decoder),
  dir,
  extension,
  prefix: prefix,
  stagingDirectory: stagingDirectory,
);

final _whitespace = RegExp(r'\s');
final _activeStages = <String>{};
const _stageDirectory = '.kelivo-image-staging';

/// iOS can terminate a process before its finally block. Only reclaim our
/// abandoned files; recent writes can also belong to another app instance.
Future<void> clearStaleImageStages(Directory root) async {
  final dir = Directory(p.join(root.path, _stageDirectory));
  if (await FileSystemEntity.type(dir.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    return;
  }
  final cutoff = DateTime.now().subtract(const Duration(days: 1));
  await for (final entry in dir.list(followLinks: false)) {
    final name = p.basename(entry.path);
    if (entry is! File ||
        _activeStages.contains(entry.path) ||
        name.length != 42 ||
        !name.startsWith('.') ||
        !name.endsWith('.part') ||
        !Uuid.isValidUUID(fromString: name.substring(1, name.length - 5))) {
      continue;
    }
    try {
      if ((await entry.lastModified()).isBefore(cutoff)) await entry.delete();
    } on FileSystemException {
      // A concurrent writer or sweep can already have removed it.
    }
  }
}

Future<InlineImageFile> writeImageBytes(
  Stream<List<int>> bytes,
  Directory dir,
  String extension, {
  String prefix = 'img',
  Directory? stagingDirectory,
}) async {
  await dir.create(recursive: true);
  // Stage on the same volume, outside the directory exported in chat backups.
  final cache =
      stagingDirectory ?? Directory(p.join(dir.parent.path, _stageDirectory));
  await cache.create(recursive: true);
  final staging = File(p.join(cache.path, '.${const Uuid().v4()}.part'));
  _activeStages.add(staging.path);
  var size = 0;
  try {
    final writer = await staging.open(mode: FileMode.write);
    late final Digest digest;
    try {
      digest = await sha256
          .bind(
            bytes.asyncMap((block) async {
              await writer.writeFrom(block);
              size += block.length;
              return block;
            }),
          )
          .first;
      await writer.flush();
    } finally {
      await writer.close();
    }
    if (size == 0) throw const FormatException('Empty image');
    final hash = digest.toString();
    final file = File(p.join(dir.path, '${prefix}_$hash.$extension'));
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.file) {
      throw FileSystemException(
        'Invalid generated image destination',
        file.path,
      );
    }
    Future<bool> matches() async =>
        await FileSystemEntity.type(file.path, followLinks: false) ==
            FileSystemEntityType.file &&
        await file.length() == size &&
        (await sha256.bind(file.openRead()).first) == digest;
    if (type == FileSystemEntityType.notFound || !await matches()) {
      try {
        await staging.rename(file.path);
      } on FileSystemException {
        // A concurrent save of the same bytes may have published first.
        if (!await matches()) rethrow;
      }
    }
    return (file: file, hash: hash, size: size);
  } finally {
    try {
      if (await staging.exists()) await staging.delete();
    } finally {
      _activeStages.remove(staging.path);
    }
  }
}
