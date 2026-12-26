import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../utils/sandbox_path_resolver.dart';
import '../../../utils/kelivo_file_uri.dart';
import '../../database/app_database.dart';

enum MediaReferenceRole { image, video, firstFrame, lastFrame, platform }

class MediaReference {
  const MediaReference(
    this.path, {
    this.role = MediaReferenceRole.image,
    this.parameterKey,
    this.unavailable = false,
    this.durationMs,
    this.videoBytes,
    this.linkTarget,
  });

  final String path;
  final MediaReferenceRole role;
  final String? parameterKey;
  final bool unavailable;
  final int? durationMs, videoBytes;
  // Draft-only scope for signed URLs. Never serialize the provider or the link.
  final (String, String)? linkTarget;
  bool get isVideo => role == MediaReferenceRole.video;
  bool get isVideoLink =>
      isVideo &&
      (path.isEmpty ||
          path.startsWith('https://') ||
          path.startsWith('asset://'));

  MediaReference atPath(String value) => MediaReference(
    value,
    role: role,
    parameterKey: parameterKey,
    durationMs: durationMs,
    videoBytes: videoBytes,
  );

  // Never persist a signed URL or provider asset identifier.
  Map<String, Object?> toJson() => {
    if (isVideoLink) 'remote': true else 'path': path,
    if (durationMs != null) 'durationMs': durationMs,
    if (videoBytes != null) 'videoBytes': videoBytes,
    'role': role.name,
    if (unavailable) 'unavailable': true,
    if (parameterKey != null) 'parameterKey': parameterKey,
  };

  factory MediaReference.fromJson(Map<String, dynamic> json) {
    final role = MediaReferenceRole.values
        .where((value) => value.name == json['role'])
        .firstOrNull;
    if (role == null) {
      throw const FormatException('Invalid stored creation reference role');
    }
    return MediaReference(
      json['path'] as String,
      durationMs: json['durationMs'] as int?,
      videoBytes: json['videoBytes'] as int?,
      role: role,
      parameterKey: json['parameterKey'] as String?,
      unavailable: json['unavailable'] == true,
    );
  }

  static List<MediaReference> forBatch(
    GenerationBatchRow batch, {
    List<String> videoLinks = const [],
  }) {
    final links = videoLinks.iterator;
    final values = jsonDecode(batch.referencesJson);
    if (values is! List) {
      throw const FormatException('Invalid creation references');
    }
    return [
      for (final v in values)
        if (v case {
          'remote': true,
          'role': 'video',
        } when !v.containsKey('path'))
          if (links.moveNext())
            MediaReference(links.current, role: MediaReferenceRole.video)
          else
            const MediaReference(
              '',
              role: MediaReferenceRole.video,
              unavailable: true,
            )
        else if (v is Map &&
            v['path'] is String &&
            KelivoFileUri.isGenerationReference(v['path'] as String, batch.id))
          MediaReference.fromJson(Map<String, dynamic>.from(v))
        else
          throw const FormatException('Invalid stored creation reference'),
    ];
  }
}

enum VideoReferenceError {
  unsupported,
  differentProvider,
  countOrDuration,
  file,
  combinedDuration,
}

/// Reference-only input rules. Frame inputs have a separate contract.
class VideoReferenceLimits {
  const VideoReferenceLimits({
    required this.count,
    required this.seconds,
    this.localMaxMb,
    this.minSeconds = 2,
    this.combinedSeconds,
    this.allowAsset = false,
  });

  final int count, seconds, minSeconds;
  final int? localMaxMb, combinedSeconds;
  final bool allowAsset;

  bool acceptsLink(String link) {
    if (allowAsset && RegExp(r'^asset://[a-zA-Z0-9_-]+$').hasMatch(link)) {
      return true;
    }
    final url = Uri.tryParse(link);
    return link.startsWith('https://') &&
        !RegExp(r'\s').hasMatch(link) &&
        url != null &&
        url.host.isNotEmpty &&
        url.userInfo.isEmpty;
  }

  VideoReferenceError? validate(
    Iterable<MediaReference> videos, {
    int? outputSeconds,
  }) {
    var ms = 0, total = 0;
    for (final video in videos) {
      if (++total > count) return VideoReferenceError.countOrDuration;
      if (video.unavailable) return VideoReferenceError.unsupported;
      if (video.isVideoLink) {
        if (!acceptsLink(video.path)) return VideoReferenceError.unsupported;
        // Never fetch a user URL locally. The provider checks actual duration.
        ms += minSeconds * 1000;
        continue;
      }
      final max = localMaxMb;
      if (max == null) return VideoReferenceError.unsupported;
      final duration = video.durationMs ?? 0;
      if (duration < minSeconds * 1000 ||
          duration > seconds * 1000 ||
          (video.videoBytes ?? 0) <= 0 ||
          video.videoBytes! > max * 1024 * 1024) {
        return VideoReferenceError.file;
      }
      ms += duration;
    }
    if (ms > seconds * 1000) return VideoReferenceError.countOrDuration;
    if (combinedSeconds != null &&
        ms > 0 &&
        outputSeconds != null &&
        ms + outputSeconds * 1000 > combinedSeconds! * 1000) {
      return VideoReferenceError.combinedDuration;
    }
    return null;
  }
}

/// Read only the ISO BMFF movie header. Seek over the encoded media, even
/// when the movie metadata is at the end of a large camera recording.
Future<MediaReference> localVideoReference(String path) async {
  const invalid = FormatException('Invalid MP4/MOV movie header');
  final local = SandboxPathResolver.resolveForIo(path);
  if (local == null ||
      !const {'.mp4', '.mov'}.contains(p.extension(local).toLowerCase())) {
    throw invalid;
  }
  final file = await File(local).open();
  try {
    final size = await file.length();
    var end = size, offset = 0;
    var inMovie = false;
    // Bound the work even for malformed files with many tiny boxes.
    for (var i = 0; i < 128 && offset + 8 <= end; i++) {
      await file.setPosition(offset);
      final bytes = await file.read(48);
      final data = ByteData.sublistView(bytes);
      if (bytes.length < 8) throw invalid;
      var length = data.getUint32(0);
      final type = data.getUint32(4);
      final header = length == 1 ? 16 : 8;
      if (bytes.length < header) throw invalid;
      if (length == 1) length = data.getUint64(8);
      if (length == 0) length = end - offset;
      if (length < header || length > end - offset) throw invalid;
      if (!inMovie && type == 0x6d6f6f76) {
        // moov
        inMovie = true;
        end = offset + length;
        offset += header;
        continue;
      }
      if (inMovie && type == 0x6d766864) {
        // mvhd
        if (bytes.length <= header || bytes[header] > 1) throw invalid;
        final wide = bytes[header] == 1;
        final scaleAt = header + (wide ? 20 : 12);
        final required = scaleAt + (wide ? 12 : 8);
        if (length < required || bytes.length < required) throw invalid;
        final scale = data.getUint32(scaleAt);
        final ticks = wide
            ? data.getUint64(scaleAt + 4)
            : data.getUint32(scaleAt + 4);
        if (scale == 0 || ticks <= 0 || ticks > scale * 86400) throw invalid;
        return MediaReference(
          path,
          role: MediaReferenceRole.video,
          durationMs: (ticks * 1000 / scale).round(),
          videoBytes: size,
        );
      }
      offset += length;
    }
    throw invalid;
  } finally {
    await file.close();
  }
}
