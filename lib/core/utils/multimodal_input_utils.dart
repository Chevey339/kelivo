import '../models/carried_original.dart';
import 'dart:io';
import 'dart:typed_data';

import '../models/chat_input_data.dart';
import '../../utils/sandbox_path_resolver.dart';

const String multimodalInternalMediaPathsKey = '_kelivo_media_paths';
const String multimodalInternalRevisionIdKey = '_kelivo_revision_id';
const String multimodalInternalImageReferencesKey = '_kelivo_image_references';
Map<String, String> internalImageReferences(Map<String, dynamic> message) {
  final value = message[multimodalInternalImageReferencesKey];
  return value is Map
      ? {
          for (final entry in value.entries)
            if (entry.key is String && entry.value is String)
              entry.key as String: entry.value as String,
        }
      : const {};
}

/// A separately persisted plain-text part that must bypass Markdown media
/// extraction. Set from structured message parts, never inferred from markers
/// inside ordinary content. Providers consume this metadata before the wire.
const String multimodalInternalLiteralTextKey = '_kelivo_literal_text';
String? internalLiteralText(Map<String, dynamic> message) {
  final value = message[multimodalInternalLiteralTextKey];
  return value is String &&
          value.isNotEmpty &&
          (value.length <= 4096 || message[carriedTextOnlyKey] == true)
      ? value
      : null;
}

/// Internal message key listing a user message's document attachments as
/// `{uri, name, mime}` entries — the `FilePart`s that are not images, audio
/// or video. They normally reach the model as extracted text; this key lets a
/// provider that can hand a file to a sandbox take the file itself instead.
/// Stripped before anything reaches the wire, like the other `_kelivo_` keys.
const String multimodalInternalDocumentPathsKey = '_kelivo_document_paths';

/// Extensions of files that are data to compute over rather than prose to
/// read: a sandbox with pandas makes more of them than the context window
/// does, where a spreadsheet arrives as flattened cells and a large CSV as
/// a wall of tokens.
const Set<String> _sandboxDataFileExtensions = <String>{
  'csv',
  'tsv',
  'xls',
  'xlsx',
  'xlsm',
  'json',
  'jsonl',
  'ndjson',
  'xml',
  'parquet',
  'feather',
  'arrow',
  'avro',
  'orc',
  'sqlite',
  'sqlite3',
  'db',
};

/// Whether an attachment is a data file a code execution sandbox should
/// receive whole, judged by its extension alone: pickers report a
/// `Dockerfile` or `LICENSE` as an octet stream too, and those read fine as
/// text.
bool isSandboxDataFile({required String fileName, required String mime}) {
  final dot = fileName.lastIndexOf('.');
  final ext = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  return _sandboxDataFileExtensions.contains(ext);
}

/// One `_kelivo_document_paths` entry.
typedef InternalDocumentRef = ({String uri, String name, String mime});

Map<String, dynamic> encodeInternalDocumentRef(InternalDocumentRef ref) =>
    <String, dynamic>{
      'uri': ref.uri,
      'name': ref.name,
      if (ref.mime.isNotEmpty) 'mime': ref.mime,
    };

List<InternalDocumentRef> parseInternalDocumentRefs(dynamic raw) {
  if (raw is! List) return const <InternalDocumentRef>[];
  return <InternalDocumentRef>[
    for (final entry in raw)
      if (entry is Map && (entry['uri'] ?? '').toString().trim().isNotEmpty)
        (
          uri: entry['uri'].toString().trim(),
          name: (entry['name'] ?? '').toString().trim(),
          mime: (entry['mime'] ?? '').toString().trim(),
        ),
  ];
}

/// Provider state stored against an assistant message and carried into the
/// next request under an internal key, which every provider strips before
/// anything reaches the wire.
const String multimodalInternalClaudeContainerKey = '_kelivo_claude_container';
const String multimodalInternalClaudeTurnKey = '_kelivo_claude_turn';
const String multimodalInternalClaudeThinkingRecoveryKey =
    '_kelivo_claude_thinking_recovery';
const String multimodalInternalResponsesItemKey = '_kelivo_responses_item';
const String multimodalInternalGeminiThoughtSignatureKey =
    '_kelivo_gemini_thought_signature';

bool isImageMime(String mime) => mime.toLowerCase().startsWith('image/');

bool isAudioMime(String mime) => mime.toLowerCase().startsWith('audio/');

bool isVideoMime(String mime) => mime.toLowerCase().startsWith('video/');

bool isPdfMime(String mime) =>
    mime.toLowerCase().split(';').first.trim() == 'application/pdf';

String inferMediaMimeFromSource(String source, {String fallbackMime = ''}) {
  var lower = source.toLowerCase();
  if (lower.startsWith('data:')) {
    final start = lower.indexOf(':');
    final semi = lower.indexOf(';');
    if (start >= 0 && semi > start) {
      return lower.substring(start + 1, semi);
    }
  }
  // Signed download URLs still retain their file extension in the path.
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    lower = Uri.tryParse(lower)?.path ?? lower;
  }
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
    return 'image/jpeg';
  }
  if (lower.endsWith('.heic')) return 'image/heic';
  if (lower.endsWith('.heif')) return 'image/heif';
  if (lower.endsWith('.heics')) return 'image/heic-sequence';
  if (lower.endsWith('.heifs')) return 'image/heif-sequence';
  if (lower.endsWith('.avif')) return 'image/avif';
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.bmp')) return 'image/bmp';
  if (lower.endsWith('.wav')) return 'audio/wav';
  if (lower.endsWith('.mp3')) return 'audio/mpeg';
  if (lower.endsWith('.m4a')) return 'audio/mp4';
  if (lower.endsWith('.aac')) return 'audio/aac';
  if (lower.endsWith('.flac')) return 'audio/flac';
  if (lower.endsWith('.ogg') || lower.endsWith('.oga')) return 'audio/ogg';
  if (lower.endsWith('.opus')) return 'audio/opus';
  if (lower.endsWith('.aiff') || lower.endsWith('.aif')) return 'audio/aiff';
  if (lower.endsWith('.pcm16')) return 'audio/pcm16';
  if (lower.endsWith('.pcm')) return 'audio/pcm';
  if (lower.endsWith('.mp4')) return 'video/mp4';
  if (lower.endsWith('.mpeg') || lower.endsWith('.mpg')) return 'video/mpeg';
  if (lower.endsWith('.mov')) return 'video/quicktime';
  if (lower.endsWith('.avi')) return 'video/x-msvideo';
  if (lower.endsWith('.mkv')) return 'video/x-matroska';
  if (lower.endsWith('.flv')) return 'video/x-flv';
  if (lower.endsWith('.wmv')) return 'video/x-ms-wmv';
  if (lower.endsWith('.webm')) return 'video/webm';
  if (lower.endsWith('.3gp') || lower.endsWith('.3gpp')) return 'video/3gpp';
  if (lower.endsWith('.pdf')) return 'application/pdf';
  return fallbackMime;
}

String resolveMediaAttachmentMime({
  required String explicitMime,
  required String fileName,
  required String path,
}) {
  final normalizedExplicit = explicitMime.trim().toLowerCase();
  if (isImageMime(normalizedExplicit) ||
      isAudioMime(normalizedExplicit) ||
      isVideoMime(normalizedExplicit)) {
    return normalizedExplicit;
  }

  final byName = inferMediaMimeFromSource(fileName);
  if (byName.isNotEmpty) return byName;

  final byPath = inferMediaMimeFromSource(path);
  if (byPath.isNotEmpty) return byPath;

  return normalizedExplicit;
}

String resolveDocumentAttachmentMime(DocumentAttachment attachment) {
  final mime = resolveMediaAttachmentMime(
    explicitMime: attachment.mime,
    fileName: attachment.fileName,
    path: attachment.path,
  );
  if (!const {
    '',
    '*/*',
    'application/octet-stream',
    'binary/octet-stream',
  }.contains(mime.split(';').first.trim())) {
    return mime;
  }
  final name = attachment.fileName.toLowerCase();
  if (name.endsWith('.pdf')) return 'application/pdf';
  if (name.endsWith('.doc')) return 'application/msword';
  if (name.endsWith('.docx')) {
    return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
  }
  return mime;
}

/// Parsed form of one `_kelivo_media_paths` entry (legacy [String] or map).
///
/// Wire contract:
/// - bare [String] URI, or
/// - map with keys `uri` / `mime` / `unavailable` (legacy `path` accepted
///   when reading for compatibility).
typedef InternalMediaRef = ({String uri, String? mime, bool unavailable});

bool _mediaRefAsBool(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final lower = value.trim().toLowerCase();
    return lower == 'true' || lower == '1' || lower == 'yes';
  }
  return false;
}

/// Parse a single internal media ref from a bare URI string or
/// `{uri, mime?, unavailable?}` map. Returns null when no usable URI exists.
///
/// Unavailable map entries are skipped unless [includeUnavailable] is true.
InternalMediaRef? parseInternalMediaRef(
  dynamic entry, {
  bool includeUnavailable = false,
}) {
  if (entry == null) return null;
  if (entry is String) {
    final uri = entry.trim();
    if (uri.isEmpty) return null;
    return (uri: uri, mime: null, unavailable: false);
  }
  if (entry is Map) {
    final uri = (entry['uri'] ?? entry['path'] ?? '').toString().trim();
    if (uri.isEmpty) return null;
    final unavailable = _mediaRefAsBool(entry['unavailable']);
    if (unavailable && !includeUnavailable) return null;
    final rawMime = entry['mime'];
    final mime = rawMime?.toString().trim();
    return (
      uri: uri,
      mime: (mime == null || mime.isEmpty) ? null : mime,
      unavailable: unavailable,
    );
  }
  final uri = entry.toString().trim();
  if (uri.isEmpty) return null;
  return (uri: uri, mime: null, unavailable: false);
}

/// Encode a structured media ref for `_kelivo_media_paths`.
///
/// Writes `{uri, mime?, unavailable?}`. Writers should skip unavailable parts
/// rather than encoding them; [unavailable] is only for rare diagnostic cases.
Map<String, dynamic> encodeInternalMediaRef({
  required String uri,
  String? mime,
  bool unavailable = false,
}) {
  final trimmedUri = uri.trim();
  final trimmedMime = mime?.trim();
  return <String, dynamic>{
    'uri': trimmedUri,
    if (trimmedMime != null && trimmedMime.isNotEmpty) 'mime': trimmedMime,
    if (unavailable) 'unavailable': true,
  };
}

/// Parse usable refs from a `_kelivo_media_paths` list value.
///
/// Skips unavailable map entries unless [includeUnavailable] is true.
List<InternalMediaRef> parseInternalMediaRefs(
  dynamic raw, {
  bool includeUnavailable = false,
}) {
  if (raw is! List) return const <InternalMediaRef>[];
  final out = <InternalMediaRef>[];
  for (final entry in raw) {
    final ref = parseInternalMediaRef(
      entry,
      includeUnavailable: includeUnavailable,
    );
    if (ref != null) out.add(ref);
  }
  return out;
}

/// Encode many refs; skips empty URIs and unavailable entries by default.
List<Map<String, dynamic>> encodeInternalMediaRefs(
  Iterable<InternalMediaRef> refs, {
  bool includeUnavailable = false,
}) {
  final out = <Map<String, dynamic>>[];
  for (final ref in refs) {
    final uri = ref.uri.trim();
    if (uri.isEmpty) continue;
    if (ref.unavailable && !includeUnavailable) continue;
    out.add(
      encodeInternalMediaRef(
        uri: uri,
        mime: ref.mime,
        unavailable: includeUnavailable ? ref.unavailable : false,
      ),
    );
  }
  return out;
}

/// URI-only view of `_kelivo_media_paths` (String|Map entries).
/// Unavailable map entries are omitted.
List<String> internalMediaPathsFromRaw(dynamic raw) {
  return [for (final ref in parseInternalMediaRefs(raw)) ref.uri];
}

bool isRemoteOrDataUri(String uri) {
  final lower = uri.toLowerCase();
  return lower.startsWith('data:') ||
      lower.startsWith('http://') ||
      lower.startsWith('https://');
}

/// Correct local HEIF labels in either direction without changing the bytes.
String preferImageSignature(String mime, String? detected) {
  if (detected != null &&
      isImageMime(mime) &&
      isImageMime(detected) &&
      (isHeifFamilyMime(mime.toLowerCase()) || isHeifFamilyMime(detected))) {
    return detected;
  }
  return mime;
}

/// Shared MIME inference used by legacy decoder and new create paths.
/// The picker infers video/webm from the extension even for audio recordings.
/// Correct that ambiguous type once when persisting the selected attachment.
Future<String?> inferAttachmentMime({
  required String uri,
  String? explicitMime,
  String? fileName,
}) async {
  final explicit = explicitMime?.trim();
  if (explicit != null && explicit.isNotEmpty) {
    if (!isRemoteOrDataUri(uri)) {
      if (explicit == 'video/webm' &&
          await sniffMimeFromFile(uri) == 'audio/webm') {
        return 'audio/webm';
      }
      if (isImageMime(explicit)) {
        return preferImageSignature(explicit, await sniffMimeFromFile(uri));
      }
    }
    return explicit;
  }

  if (uri.toLowerCase().startsWith('data:')) {
    final declared = inferMediaMimeFromSource(uri);
    if (declared.isNotEmpty) return declared;
  }

  if (!isRemoteOrDataUri(uri)) {
    final sniffed = await sniffMimeFromFile(uri);
    if (sniffed != null) return sniffed;
  }

  if (fileName != null) {
    final byName = inferMediaMimeFromSource(fileName);
    if (byName.isNotEmpty) return byName;
  }
  final byUri = inferMediaMimeFromSource(uri);
  if (byUri.isNotEmpty) return byUri;
  return null;
}

const mediaMimeHeaderBytes = 512;

Future<String?> sniffMimeFromFile(String path) async {
  try {
    final resolved = SandboxPathResolver.resolveForIo(path);
    if (resolved == null) return null;
    final file = File(resolved);
    if (!file.existsSync()) return null;
    final raf = await file.open();
    try {
      final length = await raf.length();
      if (length <= 0) return null;
      final toRead = length < mediaMimeHeaderBytes
          ? length
          : mediaMimeHeaderBytes;
      final bytes = await raf.read(toRead);
      if (bytes.length >= 4 &&
          ByteData.sublistView(bytes).getUint32(0) == 0x1a45dfa3 &&
          path.toLowerCase().endsWith('.webm')) {
        await raf.setPosition(0);
        if (_audioOnlyWebM(await raf.read(64 * 1024))) return 'audio/webm';
      }
      return sniffMimeFromBytes(bytes);
    } finally {
      await raf.close();
    }
  } catch (_) {
    return null;
  }
}

/// Inspect only a complete WebM Tracks header, never the encoded frames.
/// Keep the original type for truncated, unrecognized or mixed tracks.
bool _audioOnlyWebM(Uint8List bytes) {
  var offset = 0;
  int readVint({bool id = false}) {
    if (offset >= bytes.length || bytes[offset] == 0) {
      throw const FormatException();
    }
    final first = bytes[offset++];
    final extra = 8 - first.bitLength;
    if (offset + extra > bytes.length || (id && extra > 3)) {
      throw const FormatException();
    }
    var value = id ? first : first ^ (0x80 >> extra);
    for (var i = 0; i < extra; i++) {
      value = (value << 8) | bytes[offset++];
    }
    // All value bits set means an unknown element size.
    if (!id && value == (1 << (7 * (extra + 1))) - 1) return -1;
    return value;
  }

  // Only descend Segment -> Tracks -> TrackEntry, with fixed nesting depth.
  // IDs: https://www.matroska.org/technical/elements.html
  bool scan(int end, int depth) {
    var audio = false;
    while (offset < end) {
      final id = readVint(id: true);
      final size = readVint();
      final next = offset + size;
      if (depth == 0 && id == 0x18538067) {
        // Streaming recordings can use an unknown (all ones) Segment size.
        return scan(size < 0 ? end : next.clamp(0, end), 1);
      }
      if (size < 0 || next > end) return false;
      if (depth == 1 && id == 0x1654ae6b) return scan(next, 2);
      if (depth == 2 && id == 0xae) {
        if (!scan(next, 3)) return false;
        audio = true;
      }
      if (depth == 3 && id == 0x83) {
        if (size == 0 || size > 8) return false;
        var type = 0;
        while (offset < next) {
          type = (type << 8) | bytes[offset++];
        }
        if (type != 2) return false;
        audio = true;
      }
      offset = next;
    }
    return audio;
  }

  return scan(bytes.length, 0);
}

bool isHeifMime(String? mime) => mime == 'image/heic' || mime == 'image/heif';

bool isHeifFamilyMime(String? mime) =>
    isHeifMime(mime) ||
    mime == 'image/heic-sequence' ||
    mime == 'image/heif-sequence';

/// ISO BMFF brands are confined to ftyp. The minor version is not a brand.
/// A sequence or AVIF can also advertise compatibility with mif1 stills.
String? _isoImageMime(Uint8List bytes) {
  if (bytes.length < 16 || String.fromCharCodes(bytes, 4, 8) != 'ftyp') {
    return null;
  }
  final size = ByteData.sublistView(bytes).getUint32(0);
  if (size < 16 ||
      size > bytes.length ||
      size > mediaMimeHeaderBytes ||
      size % 4 != 0) {
    return null;
  }
  const heic = {'heic', 'heix', 'heim', 'heis'};
  const sequences = {'hevc', 'hevx', 'hevm', 'hevs'};
  final major = String.fromCharCodes(bytes, 8, 12);
  if (!heic.contains(major) &&
      !sequences.contains(major) &&
      !const {'mif1', 'mif2', 'miaf', 'msf1', 'avif', 'avis'}.contains(major)) {
    return null;
  }
  final brands = {
    major,
    for (var i = 16; i < size; i += 4) String.fromCharCodes(bytes, i, i + 4),
  };
  if (brands.contains('avif') || brands.contains('avis')) return 'image/avif';
  if (brands.any(sequences.contains)) return 'image/heic-sequence';
  if (brands.contains('msf1')) return 'image/heif-sequence';
  if (brands.any(heic.contains)) return 'image/heic';
  return brands.contains('mif1') ? 'image/heif' : null;
}

String? sniffMimeFromBytes(Uint8List bytes) {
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
      bytes[3] == 0x47) {
    return 'image/png';
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38) {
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
  if (bytes.length >= 4 &&
      bytes[0] == 0x25 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x44 &&
      bytes[3] == 0x46) {
    return 'application/pdf';
  }
  return _isoImageMime(bytes);
}
