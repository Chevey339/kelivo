import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:xml/xml.dart';
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../../models/chat_input_data.dart';
import '../../models/text_attachment_limit.dart';
import '../../utils/multimodal_input_utils.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../../utils/unicode_sanitizer.dart';
import '../../../shared/cache/byte_lru_cache.dart';
import 'text_file_decoder.dart';

export 'text_file_decoder.dart'
    show AttachmentProblem, AttachmentReadError, DocumentText;

const _maxStructuredDocumentBytes = 16 * 1024 * 1024;
const _docx =
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document';

String _baseMime(String mime) => mime.split(';').first.trim().toLowerCase();

bool _isStructured(String mime) =>
    mime == 'application/pdf' || mime == _docx || mime == 'application/msword';

typedef _Input = ({String path, String name, String mime, int textLimitBytes});

class DocumentTextExtractor {
  static Future<DocumentText> extractResolved({
    required String path,
    required String mime,
    String? name,
    int textLimitBytes = TextAttachmentLimit.defaultBytes,
  }) => compute(_extractTask, (
    path: path,
    mime: mime,
    name: name ?? p.basename(path),
    textLimitBytes: textLimitBytes,
  ));

  static DocumentText _extractTask(_Input input) {
    final mime = _baseMime(input.mime);
    final structured = _isStructured(mime);
    try {
      final file = File(input.path).openSync();
      late Uint8List bytes;
      late int size;
      try {
        size = file.lengthSync();
        if (structured && size > _maxStructuredDocumentBytes) {
          throw AttachmentReadError(AttachmentProblem.tooLarge, input.name);
        }
        if (mime == 'application/msword') {
          const text =
              '[[DOC format (.doc) not supported for text extraction]]';
          return DocumentText(text, count: text.length);
        }
        bytes = file.readSync(
          structured ? size : math.min(size, input.textLimitBytes),
        );
      } finally {
        file.closeSync();
      }
      if (!structured) {
        return decodeTextFile(
          bytes,
          name: input.name,
          byteLimit: size > input.textLimitBytes,
        );
      }
      final String text;
      if (mime == 'application/pdf') {
        try {
          final document = PdfDocument(inputBytes: bytes);
          try {
            final extracted = UnicodeSanitizer.sanitize(
              PdfTextExtractor(document).extractText(),
            );
            text = extracted.trim().isNotEmpty
                ? extracted
                : '[PDF] Unable to extract text from file.';
          } finally {
            document.dispose();
          }
        } catch (e) {
          return DocumentText('[[Failed to read PDF: $e]]');
        }
      } else {
        text = _extractDocxSync(bytes);
      }
      return DocumentText(text, count: text.runes.length);
    } on FileSystemException {
      throw AttachmentReadError(AttachmentProblem.missing, input.name);
    }
  }

  /// Synchronous DOCX extraction for isolate use.
  static String _extractDocxSync(Uint8List input) {
    try {
      final archive = ZipDecoder().decodeBytes(input);
      final docXml = archive.findFile('word/document.xml');
      if (docXml == null) return '[DOCX] document.xml not found';

      final xml = XmlDocument.parse(utf8.decode(docXml.content as List<int>));
      final buffer = StringBuffer();
      for (final p in xml.findAllElements('w:p')) {
        final texts = p.findAllElements('w:t');
        if (texts.isEmpty) {
          buffer.writeln();
          continue;
        }
        for (final t in texts) {
          buffer.write(t.innerText);
        }
        buffer.writeln();
      }
      return UnicodeSanitizer.sanitize(buffer.toString());
    } catch (e) {
      return '[[Failed to parse DOCX: $e]]';
    }
  }
}

typedef _Version = ({
  String path,
  String mime,
  DateTime modified,
  int size,
  int readBytes,
});

class DocumentTextPreview {
  DocumentTextPreview._(DocumentText result)
    : truncatedCount = result.truncated ? result.count : null;

  final int? truncatedCount;
}

/// Preflights need only the truncation status. Keep it when a decoded body
/// exceeds the text cache budget. Stat each file before reusing either result.
class DocumentExtractionCache {
  static const _maxEntries = 32;

  DocumentExtractionCache({int maxBytes = 8 * 1024 * 1024})
    : _completed = ByteLruCache(
        maxBytes: maxBytes,
        maxEntries: _maxEntries,
        sizeOf: (_, value) => value.text.length * 2,
      );

  final _pending = <_Version, Future<DocumentText>>{};
  final ByteLruCache<_Version, DocumentText> _completed;
  final _previews = <_Version, DocumentTextPreview>{};

  _Version _version(
    File file,
    String mime,
    FileStat stat,
    int textLimitBytes,
  ) => (
    path: file.path,
    mime: mime,
    modified: stat.modified,
    size: stat.size,
    readBytes: _isStructured(mime)
        ? stat.size
        : math.min(stat.size, textLimitBytes),
  );

  DocumentTextPreview _rememberPreview(
    _Version key,
    DocumentTextPreview preview,
  ) {
    _previews[key] = preview;
    if (_previews.length > _maxEntries) _previews.remove(_previews.keys.first);
    return preview;
  }

  /// Publication copies a private draft to a new path. Transfer the verified
  /// result only when its actual source is unchanged across the copy.
  Future<void> reusePublishedCopy(
    DocumentAttachment doc,
    File source,
    FileStat beforeCopy,
    File destination, {
    int textLimitBytes = TextAttachmentLimit.defaultBytes,
  }) async {
    final mime = _baseMime(resolveDocumentAttachmentMime(doc));
    final sourceVersion = _version(source, mime, beforeCopy, textLimitBytes);
    final completed = _completed.get(sourceVersion);
    final preview = _previews[sourceVersion];
    final pending = _pending[sourceVersion];
    if (preview == null && completed == null && pending == null) return;
    try {
      final cached = completed ?? await pending;
      final after = await source.stat();
      final published = await destination.stat();
      if (after.type == FileSystemEntityType.file &&
          _version(source, mime, after, textLimitBytes) == sourceVersion &&
          published.type == FileSystemEntityType.file &&
          published.size == beforeCopy.size) {
        final key = _version(destination, mime, published, textLimitBytes);
        if (cached != null) _completed.put(key, cached);
        _rememberPreview(key, preview ?? DocumentTextPreview._(cached!));
      }
    } on AttachmentReadError {
      // Never copy failures: the published file gets its own preflight.
    } on FileSystemException {
      // If the copy or source disappeared, the normal send guard handles it.
    }
  }

  Future<_Version> _currentVersion(
    DocumentAttachment file,
    int textLimitBytes,
  ) async {
    final path = SandboxPathResolver.resolveForIo(file.path);
    if (path == null) {
      throw AttachmentReadError(AttachmentProblem.missing, file.fileName);
    }
    final mime = _baseMime(resolveDocumentAttachmentMime(file));
    final source = File(path);
    final FileStat stat;
    try {
      stat = await source.stat();
    } on FileSystemException {
      throw AttachmentReadError(AttachmentProblem.missing, file.fileName);
    }
    if (stat.type != FileSystemEntityType.file) {
      throw AttachmentReadError(AttachmentProblem.missing, file.fileName);
    }
    return _version(source, mime, stat, textLimitBytes);
  }

  Future<DocumentTextPreview> preview(
    DocumentAttachment file, {
    int textLimitBytes = TextAttachmentLimit.defaultBytes,
  }) async {
    final key = await _currentVersion(file, textLimitBytes);
    final cached = _previews[key];
    if (cached != null) return cached;
    final result = await _read(key, file.fileName, textLimitBytes);
    return _rememberPreview(key, DocumentTextPreview._(result));
  }

  Future<DocumentText> read(
    DocumentAttachment file, {
    int textLimitBytes = TextAttachmentLimit.defaultBytes,
  }) async {
    final key = await _currentVersion(file, textLimitBytes);
    return _read(key, file.fileName, textLimitBytes);
  }

  Future<DocumentText> _read(
    _Version key,
    String name,
    int textLimitBytes,
  ) async {
    final completed = _completed.get(key);
    if (completed != null) return completed;
    final result = _pending.putIfAbsent(
      key,
      () => DocumentTextExtractor.extractResolved(
        path: key.path,
        mime: key.mime,
        textLimitBytes: textLimitBytes,
      ),
    );
    try {
      final completed = await result;
      if (identical(_pending[key], result)) _completed.put(key, completed);
      return completed;
    } on AttachmentReadError catch (e) {
      throw AttachmentReadError(e.problem, name);
    } finally {
      if (identical(_pending[key], result)) _pending.remove(key);
    }
  }
}
