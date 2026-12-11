import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../models/chat_message.dart';
import '../../models/message_part.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../../utils/kelivo_file_uri.dart';
import 'workspace_tool_context.dart';
import '../storage/storage_attachment_usage.dart';
import 'workspace_file_coordinator.dart';

const sessionAttachmentIndexName = '.attachment-index.json';

/// Keep the original upload-to-filename mapping for inherited attachment
/// copies, so the next sync reuses their names in the new session.
Future<void> copySessionAttachmentIndex(Directory source, Directory target) =>
    Isolate.run(() {
      final attachments = Directory(p.join(target.path, 'attachments'));
      final index = File(p.join(source.path, sessionAttachmentIndexName));
      if (!attachments.existsSync() ||
          FileSystemEntity.typeSync(index.path, followLinks: false) !=
              FileSystemEntityType.file) {
        return;
      }
      final Object? records;
      try {
        records = jsonDecode(index.readAsStringSync());
      } on FormatException {
        return;
      }
      if (records is! Map<String, dynamic>) return;
      records.removeWhere((_, record) {
        final name = record is Map ? record['name'] : null;
        return name is! String ||
            name != _safeName(name) ||
            p.basename(name) != name ||
            FileSystemEntity.typeSync(
                  p.join(attachments.path, name),
                  followLinks: false,
                ) !=
                FileSystemEntityType.file;
      });
      if (records.isNotEmpty) {
        File(
          p.join(target.path, sessionAttachmentIndexName),
        ).writeAsStringSync(jsonEncode(records));
      }
    });

class AttachmentInfo {
  const AttachmentInfo({
    required this.name,
    required this.size,
    required this.modelPath,
    this.sourceUri = '',
  });

  final String name;
  final int size;
  final String modelPath;
  final String sourceUri;
}

/// Copies user-message files/images into the conversation session attachments
/// folder before generation or while browsing historical attachments.
/// Missing history is skipped; files in [requiredMessageId] belong to the new
/// submission and must still be readable. Copy failures always propagate.
Future<List<AttachmentInfo>> syncAttachments(
  WorkspaceToolContext ctx,
  List<ChatMessage> messages, {
  String? requiredMessageId,
}) {
  final hasUploads = messages.any(
    (message) =>
        message.role == 'user' &&
        message.parts.any(
          (part) =>
              part is FilePart && !part.unavailable ||
              part is ImagePart && !part.unavailable,
        ),
  );
  if (!hasUploads) return Future.value(const []);
  return _serializeSessionMutation(
    ctx.sessionDir,
    () => _syncAttachments(ctx, messages, requiredMessageId: requiredMessageId),
  );
}

Future<T> _serializeSessionMutation<T>(
  Directory session,
  Future<T> Function() action,
) => WorkspaceFileCoordinator.run(session.path, action);

/// Removes only copies explicitly associated with deleted uploads. Shares the
/// copy queue so a copy already in flight cannot finish after cleanup.
Future<void> deleteSessionAttachmentCopies(
  Set<String> sourcePaths, {
  required Directory sessionsDirectory,
  Set<String> protectedPaths = const {},
  bool generationActive = false,
}) => WorkspaceFileCoordinator.run(sessionsDirectory.path, () async {
  if (!await sessionsDirectory.exists()) return;
  final sources = sourcePaths
      .map((path) => p.normalize(p.absolute(path)))
      .toSet();
  final appRoot = sessionsDirectory.parent.path;
  final copies = <String>{};
  await for (final session in sessionsDirectory.list(followLinks: false)) {
    if (session is! Directory) continue;

    final attachments = Directory(p.join(session.path, 'attachments'));
    if (await FileSystemEntity.type(attachments.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      continue;
    }
    final indexFile = File(p.join(session.path, sessionAttachmentIndexName));
    if (!await indexFile.exists()) continue;
    final Map<String, dynamic> index;
    try {
      final decoded = jsonDecode(await indexFile.readAsString());
      if (decoded is! Map<String, dynamic>) continue;
      index = decoded;
    } on FormatException {
      continue;
    }
    for (final entry in index.entries) {
      final record = entry.value;
      final savedName = record is Map ? record['name'] : null;
      if (savedName is! String || savedName != _safeName(savedName)) continue;
      final canonical = KelivoFileUri.isKelivoFileUri(entry.key)
          ? entry.key
          : KelivoFileUri.tryEncodeLegacyAbsolutePath(
              entry.key,
              allowGenericFallback: false,
            );
      final source =
          (canonical == null
              ? null
              : KelivoFileUri.resolveToAbsolute(canonical, root: appRoot)) ??
          SandboxPathResolver.resolveForIo(entry.key);
      if (source == null ||
          !sources.contains(p.normalize(p.absolute(source)))) {
        continue;
      }
      final copy = File(p.join(attachments.path, savedName));
      if (await FileSystemEntity.type(copy.path, followLinks: false) ==
          FileSystemEntityType.file) {
        copies.add(copy.path);
      }
    }

    // Retain identity records: subsequent turns may still contain these old
    // message parts. Missing originals must not recreate deleted attachments
    // or block generation. Restoring an original allows a fresh copy again.
  }
  await StorageAttachmentUsage.deleteUnusedFiles(
    copies,
    sessionCopies: true,
    protectedPaths: protectedPaths,
    generationActive: generationActive,
  );
});

Future<List<AttachmentInfo>> _syncAttachments(
  WorkspaceToolContext ctx,
  List<ChatMessage> messages, {
  required String? requiredMessageId,
}) async {
  final out = <AttachmentInfo>[];
  final attachmentsDir = Directory(p.join(ctx.sessionDir.path, 'attachments'));
  await attachmentsDir.create(recursive: true);
  // Keep identity outside the visible attachments directory. Equal filename
  // and size do not imply equal content; the original URI owns its saved name.
  final indexFile = File(
    p.join(ctx.sessionDir.path, sessionAttachmentIndexName),
  );
  final index = await indexFile.exists()
      ? Map<String, dynamic>.from(
          jsonDecode(await indexFile.readAsString()) as Map,
        )
      : <String, dynamic>{};
  // Deleting a copy does not release its name: restoring that source must not
  // overwrite another file that arrived in the meantime.
  final reservedNames = <String>{
    for (final record in index.values)
      if (record is Map && record['name'] is String)
        (record['name'] as String).toLowerCase(),
  };
  final seen = <String>{};

  for (final message in messages) {
    if (message.role != 'user') continue;
    for (final part in message.parts) {
      final info = await _syncPart(
        ctx,
        attachmentsDir,
        part,
        index,
        indexFile,
        reservedNames,
        requiredForRequest: message.id == requiredMessageId,
      );
      if (info != null && seen.add(info.sourceUri)) out.add(info);
    }
  }
  return out;
}

Future<AttachmentInfo?> _syncPart(
  WorkspaceToolContext ctx,
  Directory attachmentsDir,
  MessagePart part,
  Map<String, dynamic> index,
  File indexFile,
  Set<String> reservedNames, {
  required bool requiredForRequest,
}) async {
  late final String uri;
  late final String preferredName;
  if (part is FilePart) {
    if (part.unavailable) return null;
    uri = part.uri;
    preferredName = part.name.trim().isEmpty
        ? _nameFromUri(part.uri)
        : part.name;
  } else if (part is ImagePart) {
    if (part.unavailable) return null;
    uri = part.uri;
    preferredName = _nameFromUri(part.uri, fallback: 'image.png');
  } else {
    return null;
  }

  final sourcePath = SandboxPathResolver.resolveForIo(uri);
  if (uri.startsWith('https://') ||
      uri.startsWith('http://') ||
      uri.startsWith('data:')) {
    return null;
  }
  if (sourcePath == null || sourcePath.isEmpty) {
    throw FileSystemException('Cannot read attachment $preferredName', uri);
  }
  final record = index[uri];
  final source = File(sourcePath);
  final stat = await source.stat();
  if (stat.type != FileSystemEntityType.file) {
    if (stat.type == FileSystemEntityType.notFound && !requiredForRequest) {
      return null;
    }
    throw FileSystemException(
      'Attachment is missing: $preferredName',
      sourcePath,
    );
  }
  final savedName = record is Map ? record['name'] : null;
  final destName = savedName is String && savedName == _safeName(savedName)
      ? savedName
      : await _uniqueName(
          attachmentsDir,
          _safeName(preferredName),
          reservedNames,
        );
  final dest = File(p.join(attachmentsDir.path, destName));
  final sourceSize = stat.size;
  if (record is! Map ||
      record['size'] != sourceSize ||
      record['modified'] != stat.modified.microsecondsSinceEpoch ||
      !await dest.exists() ||
      await dest.length() != sourceSize) {
    final temp = File(
      p.join(ctx.sessionDir.path, '.attachment-${const Uuid().v4()}'),
    );
    try {
      await source.copy(temp.path);
      await temp.rename(dest.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
    index[uri] = {
      'name': destName,
      'size': sourceSize,
      'modified': stat.modified.microsecondsSinceEpoch,
    };
    final tempIndex = File('${indexFile.path}.tmp');
    await tempIndex.writeAsString(jsonEncode(index), flush: true);
    await tempIndex.rename(indexFile.path);
    reservedNames.add(destName.toLowerCase());
  }
  final size = await dest.length();
  return AttachmentInfo(
    name: destName,
    size: size,
    modelPath: ctx.paths.toModelPath(dest.path),
    sourceUri: uri,
  );
}

String _safeName(String name) {
  final cleaned = name.replaceAll('\\', '/').split('/').last.trim();
  return cleaned.isEmpty || cleaned == '.' || cleaned == '..'
      ? 'attachment'
      : cleaned;
}

/// Picks a name that cannot overwrite a different attachment.
Future<String> _uniqueName(
  Directory dir,
  String preferred,
  Set<String> reservedNames,
) async {
  final cleaned = preferred.trim().isEmpty ? 'attachment' : preferred;
  var candidate = cleaned;
  var n = 2;
  while (true) {
    final file = File(p.join(dir.path, candidate));
    // Reserve case variants too, including after the file has been deleted
    // from a case-insensitive volume.
    if (!reservedNames.contains(candidate.toLowerCase()) &&
        await FileSystemEntity.type(file.path, followLinks: false) ==
            FileSystemEntityType.notFound) {
      return candidate;
    }
    candidate = _withSuffix(cleaned, n);
    n++;
  }
}

String _withSuffix(String name, int n) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return '$name ($n)';
  return '${name.substring(0, dot)} ($n)${name.substring(dot)}';
}

String _nameFromUri(String uri, {String fallback = 'attachment'}) {
  final resolved = SandboxPathResolver.resolveForIo(uri) ?? uri;
  var name = p.basename(resolved.split('?').first);
  if (name.isEmpty || name == '/' || name == '.') return fallback;
  return name;
}
