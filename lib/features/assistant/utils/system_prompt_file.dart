import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../../../core/services/chat/text_file_decoder.dart';

// Reject common non-text picks before opening a path or subscribing to a
// browser stream. Other extensions (including no extension) are content-checked.
const _binaryExtensions = {
  'pdf',
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'bmp',
  'tiff',
  'tif',
  'heic',
  'heif',
  'avif',
  'zip',
  'rar',
  '7z',
  'doc',
  'docx',
  'xls',
  'xlsx',
  'ppt',
  'pptx',
};

final _binaryControls = RegExp(r'[\x00-\x08\x0e-\x1f]');

/// Native pickers return a path. Open it in the worker so neither the bytes
/// nor the cost of decoding a large document go through the UI isolate.
Future<String?> readSystemPromptFile(PlatformFile file) async {
  if (_binaryExtensions.contains(file.extension?.toLowerCase()) &&
      file.name.contains('.')) {
    throw AttachmentReadError(AttachmentProblem.notText, file.name);
  }
  final path = file.path;
  if (!kIsWeb && path != null && path.isNotEmpty) {
    return compute(_readPath, (path, file.name));
  }
  if (file.readStream case final stream?) {
    return _readText(stream, file.name);
  }
  if (file.bytes case final bytes?) {
    return compute(_readBytes, (bytes, file.name));
  }
  throw StateError('The selected file has no readable source');
}

Future<String?> _readPath((String, String) source) =>
    _readText(File(source.$1).openRead(), source.$2);

Future<String?> _readBytes((Uint8List, String) source) =>
    _readText(Stream.value(source.$1), source.$2);

Future<String?> _readText(Stream<List<int>> bytes, String name) async {
  final chunks = StreamIterator(bytes);
  final notText = AttachmentReadError(AttachmentProblem.notText, name);
  try {
    // A picker may split a signature or UTF-8 character between chunks.
    final header = <int>[];
    List<int> remainder = const [];
    while (header.length < 16 && await chunks.moveNext()) {
      final chunk = chunks.current;
      final count = (16 - header.length).clamp(0, chunk.length);
      header.addAll(chunk.take(count));
      if (count < chunk.length) {
        remainder = chunk is Uint8List
            ? Uint8List.sublistView(chunk, count)
            : chunk.sublist(count);
      }
    }
    final signature = String.fromCharCodes(header);
    final pdfHeader = signature.startsWith('\xef\xbb\xbf')
        ? signature.substring(3)
        : signature;
    if (pdfHeader.trimLeft().startsWith('%PDF-') ||
        signature.startsWith('GIF87a') ||
        signature.startsWith('GIF89a') ||
        signature.startsWith('\x89PNG') ||
        signature.startsWith('\xff\xd8\xff') ||
        signature.startsWith('PK\x03\x04') ||
        signature.length >= 12 &&
            signature.startsWith('RIFF') &&
            signature.startsWith('WEBP', 8)) {
      throw notText;
    }

    Stream<List<int>> contents([int skip = 0]) async* {
      yield skip == 0 ? header : header.sublist(skip);
      if (remainder.isNotEmpty) yield remainder;
      while (await chunks.moveNext()) {
        yield chunks.current;
      }
    }

    if (signature.startsWith('\xff\xfe') || signature.startsWith('\xfe\xff')) {
      return await _readUtf16(
        contents(2),
        name,
        littleEndian: header.first == 0xff,
      );
    }
    return await _readUnmarkedText(
      contents(),
      name,
      utf8Bom: signature.startsWith('\xef\xbb\xbf'),
    );
  } catch (error) {
    await chunks.cancel();
    if (error is FormatException) {
      throw AttachmentReadError(AttachmentProblem.encoding, name);
    }
    rethrow;
  }
}

Future<String?> _readUtf16(
  Stream<List<int>> chunks,
  String name, {
  required bool littleEndian,
}) async {
  final output = StringBuffer();
  int? carry;
  bool needsLowSurrogate = false;
  await for (final chunk in chunks) {
    final units = Uint16List((chunk.length + (carry == null ? 0 : 1)) ~/ 2);
    var written = 0;
    for (final byte in chunk) {
      if (carry == null) {
        carry = byte;
        continue;
      }
      final unit = littleEndian ? carry | (byte << 8) : (carry << 8) | byte;
      carry = null;
      if (needsLowSurrogate != (unit >= 0xdc00 && unit <= 0xdfff)) {
        throw AttachmentReadError(AttachmentProblem.encoding, name);
      }
      needsLowSurrogate = unit >= 0xd800 && unit <= 0xdbff;
      units[written++] = unit;
    }
    final part = String.fromCharCodes(units);
    if (_binaryControls.hasMatch(part)) {
      throw AttachmentReadError(AttachmentProblem.notText, name);
    }
    output.write(part);
  }
  if (carry != null || needsLowSurrogate) {
    throw AttachmentReadError(AttachmentProblem.encoding, name);
  }
  return _nonBlank(output.toString());
}

String? _nonBlank(String text) => text.contains(RegExp(r'\S')) ? text : null;

/// UTF-8 is losslessly reversible. On the first encoding error, replay the
/// already decoded prefix and the decoder's (at most three) unfinished bytes
/// into the same GB18030/Big5 detector used for chat attachments. This also
/// works for single-subscription pickers without buffering a second UTF-8 file.
Future<String?> _readUnmarkedText(
  Stream<List<int>> chunks,
  String name, {
  required bool utf8Bom,
}) async {
  final output = StringBuffer();
  final decoder = utf8.decoder.startChunkedConversion(
    StringConversionSink.fromStringSink(output),
  );
  BytesBuilder? legacy;
  var consumed = 0;
  var tail = <int>[];
  void decode(List<int> chunk, {bool end = false}) {
    if (legacy case final bytes?) {
      bytes.add(chunk);
      return;
    }
    final priorLength = output.length;
    try {
      if (end) {
        decoder.close();
      } else {
        decoder.add(chunk);
      }
    } on FormatException {
      if (utf8Bom) rethrow;
      final prefix = utf8.encode(output.toString().substring(0, priorLength));
      final unfinished = consumed - prefix.length;
      legacy = BytesBuilder(copy: false)
        ..add(prefix)
        ..add(tail.sublist(tail.length - unfinished))
        ..add(chunk);
      output.clear();
      return;
    }
    consumed += chunk.length;
    if (chunk.length >= 3) {
      tail = chunk.sublist(chunk.length - 3);
    } else if (chunk.isNotEmpty) {
      final last = [...tail, ...chunk];
      tail = last.sublist((last.length - 3).clamp(0, last.length));
    }
  }

  await for (final chunk in chunks) {
    // These control bytes cannot be part of a multibyte character in any
    // of the three encodings. Reject binary content before reading its tail.
    if (chunk.any((b) => b < 9 || (b >= 14 && b < 32))) {
      throw AttachmentReadError(AttachmentProblem.notText, name);
    }
    decode(chunk);
  }
  decode(const [], end: true);
  if (legacy case final bytes?) {
    final text = decodeTextFile(bytes.takeBytes(), name: name).text;
    if (text.contains('\uFFFD')) {
      throw AttachmentReadError(AttachmentProblem.encoding, name);
    }
    return _nonBlank(text);
  }
  return _nonBlank(output.toString());
}
