import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../../utils/app_directories.dart';
import '../../../../utils/inline_image_file.dart';
import '../../../../utils/markdown_media_sanitizer.dart';
import 'stream_chunk.dart';

/// Only complete file references reach the chat UI, its queue and the
/// streaming checkpoint. Deltas can split a base64 quartet at any offset.
Stream<StreamChunk> materializeChatImages(
  Stream<StreamChunk> source, {
  Future<void> Function(InlineImageFile image, String uri)? onStored,
}) async* {
  final images = <String, _PendingImage>{};
  final markdown = <String, _MarkdownImageText>{};
  Directory? directory;
  var sequence = 0;

  Future<File> newSpool() async {
    final dir = directory ??= await Directory.systemTemp.createTemp(
      'kelivo-chat-image-',
    );
    return File(p.join(dir.path, '${sequence++}'));
  }

  Future<ImageSnapshot> publish(String id, _PendingImage image) async {
    final saved = await AppDirectories.storeInlineImage(
      image.spool!.openRead().transform(utf8.decoder),
      image.mime,
    );
    final uri = saved.uri;
    await onStored?.call(saved, uri);
    image.dirty = false;
    return ImageSnapshot(id: id, data: uri, metadata: image.metadata);
  }

  try {
    await for (final chunk in source) {
      if (markdown.isNotEmpty) {
        for (final id in markdown.keys.toList()) {
          if (chunk is TextDelta && id == chunk.id) continue;
          final text = markdown[id]!;
          if (chunk is Finish ||
              chunk is AssistantRoundEnd ||
              (chunk is TextEnd && chunk.id == id)) {
            final tail = await text.finish();
            if (tail.isNotEmpty) yield TextDelta(id: id, text: tail);
            markdown.remove(id);
          }
        }
      }
      switch (chunk) {
        case TextDelta(:final id, :final text):
          if (!markdown.containsKey(id) && !text.contains('!')) {
            yield chunk;
            continue;
          }
          final parser = markdown[id] ??= _MarkdownImageText();
          final visible = await parser.add(text, newSpool);
          if (visible.isNotEmpty) yield TextDelta(id: id, text: visible);
          if (!parser.pending) markdown.remove(id);
        case ImageStart(:final id, :final mimeType):
          (images[id] ??= _PendingImage()).mime = mimeType;
          yield chunk;
        case ImageDelta(:final id, :final data) ||
            ImageSnapshot(:final id, :final data):
          if (data.isEmpty) continue;
          final image = images[id] ??= _PendingImage();
          final snapshot = chunk is ImageSnapshot;
          var offset = 0;
          final dataUri = data.startsWith('data:');
          if (dataUri) {
            final comma = data.indexOf(',');
            if (comma < 7 || !data.startsWith(';base64,', comma - 7)) {
              await image.discard();
              yield chunk;
              continue;
            }
            offset = comma + 1;
            if (offset == data.length) continue;
            final mime = mimeTypeFromImageUri(data);
            if (mime != null && image.mime != mime) {
              image.mime = mime;
              yield ImageStart(id: id, mimeType: mime);
            }
          } else if (isCompleteImageUri(data)) {
            await image.discard();
            yield chunk;
            continue;
          }
          image.spool ??= await newSpool();
          final replaces = snapshot || dataUri;
          await image.write(data, offset, replace: replaces);
          if (chunk is ImageSnapshot) image.metadata = chunk.metadata;
          if (replaces) {
            // Some Gemini snapshots are the beginning of a replacement frame.
            // Keep the encoded bytes on disk until its remaining deltas arrive.
            ImageSnapshot? preview;
            try {
              preview = await publish(id, image);
            } on FormatException {
              continue;
            }
            yield preview;
          }
        case ImageEnd(:final id):
          final image = images.remove(id);
          if (image != null) {
            try {
              if (image.dirty) yield await publish(id, image);
            } finally {
              await image.discard();
            }
          }
          yield chunk;
        default:
          yield chunk;
      }
    }
    for (final entry in markdown.entries) {
      final tail = await entry.value.finish();
      if (tail.isNotEmpty) yield TextDelta(id: entry.key, text: tail);
    }
  } catch (error, stack) {
    // Preserve ordinary unfinished text, such as the last exclamation mark,
    // before propagating a network error to the generation finalizer.
    for (final entry in markdown.entries) {
      final tail = entry.value.takePendingHeader();
      if (tail.isNotEmpty) yield TextDelta(id: entry.key, text: tail);
    }
    Error.throwWithStackTrace(error, stack);
  } finally {
    for (final image in images.values) {
      await image.close();
    }
    for (final text in markdown.values) {
      await text.image?.close();
    }
    final spoolDirectory = directory;
    if (spoolDirectory != null && await spoolDirectory.exists()) {
      await spoolDirectory.delete(recursive: true);
    }
  }
}

class _PendingImage {
  String mime = 'image/png';
  File? spool;
  RandomAccessFile? writer;
  bool dirty = false;
  Map<String, dynamic>? metadata;

  Future<void> write(
    String data,
    int offset, {
    int? end,
    bool replace = false,
  }) async {
    final handle = writer ??= await spool!.open(mode: FileMode.write);
    if (replace) {
      await handle.truncate(0);
      await handle.setPosition(0);
    }
    for (final block in inlineImageBlocks(data, start: offset, end: end)) {
      await handle.writeString(block);
    }
    dirty = true;
  }

  Future<void> close() async {
    await writer?.close();
    writer = null;
  }

  Future<void> discard() async {
    await close();
    final file = spool;
    if (file != null && await file.exists()) await file.delete();
    spool = null;
    dirty = false;
  }
}

/// An image link may span thousands of text deltas. Only an unfinished
/// Markdown header is kept in memory. Its body goes to the same spool as a
/// structured image, before the text can reach Markdown or SQLite.
class _MarkdownImageText {
  String _header = '';
  String _originalDataHeader = '';
  bool _inAlt = false;
  bool _pendingBang = false;
  static final _urlHeader = RegExp(r'\]\(data:(image/[a-zA-Z0-9.+-]+);base64,');
  _PendingImage? image;
  bool get pending =>
      _header.isNotEmpty || _pendingBang || _inAlt || image != null;

  String takePendingHeader() {
    final value = _header;
    _header = '';
    return value;
  }

  Future<String> add(String text, Future<File> Function() newSpool) async {
    final visible = StringBuffer();
    for (final fragment in inlineImageBlocks(text)) {
      final block = _header.isEmpty
          ? fragment
          : '${takePendingHeader()}$fragment';
      var start = 0;
      if (_pendingBang) {
        _pendingBang = false;
        if (block.startsWith('[')) {
          visible.write('[');
          _inAlt = true;
          start = 1;
        }
      }
      while (start < block.length) {
        final current = image;
        if (current != null) {
          final close = block.indexOf(
            MarkdownMediaSanitizer.imagePayloadDelimiter,
            start,
          );
          await current.write(
            block,
            start,
            end: close < 0 ? block.length : close,
          );
          if (close < 0) break;
          try {
            if (MarkdownMediaSanitizer.isImageUrlTerminator(block[close])) {
              final saved = await AppDirectories.storeInlineImage(
                current.spool!.openRead().transform(utf8.decoder),
                current.mime,
              );
              visible.write(saved.uri);
            } else {
              visible.write(await _literal(current));
            }
          } on FormatException {
            visible.write(await _literal(current));
          } finally {
            await current.discard();
            image = null;
          }
          start = close;
          continue;
        }
        if (!_inAlt) {
          final bang = block.indexOf('![', start);
          if (bang < 0) {
            visible.write(block.substring(start));
            _pendingBang = block.endsWith('!');
            break;
          }
          visible.write(block.substring(start, bang + 2));
          start = bang + 2;
          _inAlt = true;
          continue;
        }
        // Stream even very long alt text immediately. Only the short URL
        // header after its closing bracket can straddle the next text delta.
        final bracket = block.indexOf(']', start);
        if (bracket < 0) {
          visible.write(block.substring(start));
          break;
        }
        visible.write(block.substring(start, bracket));
        final match = _urlHeader.matchAsPrefix(block, bracket);
        if (match == null) {
          if (block.length - bracket <= 256 &&
              _unfinishedUrlHeader(block.substring(bracket))) {
            _header = block.substring(bracket);
            break;
          }
          visible.write(']');
          _inAlt = false;
          start = bracket + 1;
          continue;
        }
        _inAlt = false;
        visible.write('](');
        _originalDataHeader = block.substring(bracket + 2, match.end);
        image = _PendingImage()
          ..mime = match.group(1)!
          ..spool = await newSpool();
        start = match.end;
      }
    }
    return visible.toString();
  }

  static bool _unfinishedUrlHeader(String tail) {
    const prefix = '](data:image/';
    return prefix.startsWith(tail) ||
        (tail.startsWith(prefix) &&
            !tail.contains(RegExp(r'[,\s()]'), prefix.length));
  }

  Future<String> _literal(_PendingImage frame) async {
    final file = frame.spool!;
    // Invalid examples and short interrupted links remain ordinary text.
    // A broken multi-megabyte image must never be reinserted into a message.
    if (await file.exists() && await file.length() > inlineImageBlockSize) {
      return 'data:,';
    }
    return _originalDataHeader +
        (await file.exists() ? await file.readAsString() : '');
  }

  Future<String> finish() async {
    final current = image;
    if (current == null) return takePendingHeader();
    try {
      return await _literal(current);
    } finally {
      await current.discard();
      image = null;
    }
  }
}
