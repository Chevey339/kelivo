import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../../../../utils/app_directories.dart';
import '../../../../../utils/inline_image_file.dart';
import '../../../../../utils/markdown_media_sanitizer.dart';

const responsesImageFields = [
  'imageUrl',
  'image_url',
  'imageB64',
  'image_b64',
  'result',
];

bool isResponsesImageGenerationType(dynamic type) =>
    type == 'image_generation_call' || type == 'openrouter:image_generation';

String responsesImageMime(dynamic format) =>
    switch (format?.toString().trim().toLowerCase()) {
      'jpeg' || 'jpg' => 'image/jpeg',
      'webp' => 'image/webp',
      _ => 'image/png',
    };

const _storedFields = '_kelivo_image_files';
final _generatedFile = RegExp(r'^img_[0-9a-f]{64}\.(?:png|jpg|webp|gif|svg)$');
final _dataHeader = RegExp(r'^data:image/[a-zA-Z0-9.+-]+;base64,$');
final _markdownFile = RegExp(
  r'!\[[^\]]*\]\((kelivo-file:///images/(img_[0-9a-f]{64}\.[a-z]+))(?=[) \t])',
);

// Native message items can contain a string or annotated output_text parts.
// Work on copies: the immediate provider tool loop still owns its wire data.
Future<Map<String, dynamic>> _mapNativeText(
  Map<String, dynamic> item,
  Future<String> Function(String) convert,
) async {
  final out = Map<String, dynamic>.of(item)..remove(_storedFields);
  final content = item['content'];
  if (content is String) {
    out['content'] = await convert(content);
  } else if (content is List) {
    out['content'] = [
      for (final part in content)
        if (part is Map &&
            (part['type'] == 'output_text' || part['type'] == 'text'))
          {
            ...part,
            if (part['text'] case final String text)
              'text': await convert(text),
            if (part['content'] case final String text)
              'content': await convert(text),
          }
        else
          part,
    ];
  }
  return out;
}

bool _isTextItem(Map item) =>
    item['type'] == 'message' || item['type'] == 'output_text';

Iterable<String> storedResponsesImageUris(Map item) sync* {
  final fields = item[_storedFields];
  if (fields is! Map) return;
  if (_isTextItem(item)) {
    yield* fields.keys.whereType<String>();
  } else if (isResponsesImageGenerationType(item['type'])) {
    for (final key in responsesImageFields.where(fields.containsKey)) {
      final field = item[key];
      final name = field is Map ? field['url'] : field;
      if (name is String && _generatedFile.hasMatch(name)) {
        yield 'kelivo-file:///images/$name';
      }
    }
  }
}

/// Explicit storage deletion detaches only owned files. Keep other hosted
/// results, annotations and opaque reasoning intact for future tool rounds.
String? detachResponsesImages(
  String payload,
  bool Function(String uri) matches,
  String Function(String text) removeMarkdown,
) {
  final artifact = jsonDecode(payload);
  if (artifact is! Map ||
      artifact['imageFiles'] is! List ||
      artifact['rounds'] is! List) {
    return null;
  }
  final files = artifact['imageFiles'] as List;
  final removed = files.whereType<String>().where(matches).toSet();
  if (removed.isEmpty) return null;
  for (final round in artifact['rounds'] as List) {
    if (round is! Map || round['output'] is! List) continue;
    for (final item in (round['output'] as List).whereType<Map>()) {
      final fields = item[_storedFields];
      if (fields is! Map) continue;
      if (_isTextItem(item)) {
        if (!fields.keys.any(removed.contains)) continue;
        fields.removeWhere((uri, _) => removed.contains(uri));
        final content = item['content'];
        if (content is String) {
          item['content'] = removeMarkdown(content);
        } else if (content is List) {
          for (final part in content.whereType<Map>()) {
            if (part['type'] != 'output_text' && part['type'] != 'text') {
              continue;
            }
            for (final key in ['text', 'content']) {
              if (part[key] case final String text) {
                part[key] = removeMarkdown(text);
              }
            }
          }
        }
      } else if (isResponsesImageGenerationType(item['type'])) {
        for (final key
            in responsesImageFields.where(fields.containsKey).toList()) {
          final field = item[key];
          final name = field is Map ? field['url'] : field;
          if (removed.contains('kelivo-file:///images/$name')) {
            fields.remove(key);
            item.remove(key);
          }
        }
      }
      if (fields.isEmpty) item.remove(_storedFields);
    }
  }
  files.removeWhere(removed.contains);
  if (files.isEmpty) artifact.remove('imageFiles');
  return jsonEncode(artifact);
}

Future<List<Map<String, dynamic>>> storeResponsesOutput(
  List<Map<String, dynamic>> items,
) async => [for (final item in items) await storeResponsesImageFields(item)];

/// Native replay can require the original result, even when store=false. Keep
/// its wire shape but retain only a file name in the persisted transcript.
Future<Map<String, dynamic>> storeResponsesImageFields(
  Map<String, dynamic> item,
) async {
  if (_isTextItem(item)) {
    final files = <String, String>{};
    final out = await _mapNativeText(
      item,
      (text) => MarkdownMediaSanitizer.replaceInlineBase64Images(
        text,
        onStored: (uri, header) => files[uri] = header,
      ),
    );
    if (files.isNotEmpty) out[_storedFields] = files;
    return out;
  }
  if (!isResponsesImageGenerationType(item['type'])) return item;
  final out = Map<String, dynamic>.of(item)..remove(_storedFields);
  final headers = <String, String>{};
  for (final key in responsesImageFields) {
    final field = item[key];
    final source = field is Map ? field['url'] : field;
    if (source is! String || source.isEmpty) continue;
    final uri = source.trim();
    final prefix = uri.substring(0, uri.length.clamp(0, 8)).toLowerCase();
    if (prefix.startsWith('http://') || prefix == 'https://') continue;
    final comma = uri.startsWith('data:') ? uri.indexOf(',') : -1;
    final header = comma < 0 ? '' : uri.substring(0, comma + 1);
    if (header.isNotEmpty && !_dataHeader.hasMatch(header)) continue;
    final mime = header.isEmpty
        ? responsesImageMime(item['output_format'] ?? item['outputFormat'])
        : header.substring(5, header.indexOf(';'));
    try {
      final image = await AppDirectories.storeInlineImage(
        Stream.fromIterable(inlineImageBlocks(uri, start: comma + 1)),
        mime,
      );
      final name = p.basename(image.file.path);
      out[key] = field is Map ? {...field, 'url': name} : name;
      headers[key] = header;
    } on FormatException {
      // Small opaque relay values may be identifiers. Do not checkpoint a
      // large, corrupt image as part of the native tool transcript.
      if (uri.length > inlineImageBlockSize) out.remove(key);
    }
  }
  if (headers.isNotEmpty) out[_storedFields] = headers;
  return out;
}

Future<Map<String, dynamic>> expandResponsesImageFields(
  Map<String, dynamic> item,
) async {
  if (!item.containsKey(_storedFields)) {
    return item;
  }
  final out = Map<String, dynamic>.of(item);
  final headers = out.remove(_storedFields);
  if (headers is! Map) return out;
  final dir = await AppDirectories.getImagesDirectory();
  final directoryIsLocal =
      await FileSystemEntity.type(dir.path, followLinks: false) ==
      FileSystemEntityType.directory;
  if (_isTextItem(item)) {
    return _mapNativeText(out, (text) async {
      if (!text.contains('kelivo-file:///images/')) return text;
      final result = StringBuffer();
      var start = 0;
      for (final match in _markdownFile.allMatches(text)) {
        final uri = match.group(1)!;
        final header = headers[uri];
        // Only materialize URLs this recorder created, never a path supplied
        // in the provider's prose.
        if (header is! String || !_dataHeader.hasMatch(header)) continue;
        result.write(text.substring(start, match.end - uri.length));
        if (directoryIsLocal) {
          result.write(
            await _readStoredImage(dir, match.group(2)!, header) ?? '',
          );
        }
        start = match.end;
      }
      if (start == 0) return text;
      return (result..write(text.substring(start))).toString();
    });
  }
  if (!isResponsesImageGenerationType(item['type'])) return out;
  for (final key in responsesImageFields.where(headers.containsKey)) {
    final header = headers[key];
    final field = out.remove(key);
    final name = field is Map ? field['url'] : field;
    if (!directoryIsLocal ||
        name is! String ||
        !_generatedFile.hasMatch(name) ||
        header is! String ||
        (header.isNotEmpty && !_dataHeader.hasMatch(header))) {
      continue;
    }
    final source = await _readStoredImage(dir, name, header);
    if (source != null) {
      out[key] = field is Map ? {...field, 'url': source} : source;
    }
  }
  return out;
}

Future<String?> _readStoredImage(
  Directory dir,
  String name,
  String header,
) async {
  if (!_generatedFile.hasMatch(name)) return null;
  final file = File(p.join(dir.path, name));
  try {
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      return null;
    }
    final text = StringBuffer(header);
    final encoder = base64.encoder.startChunkedConversion(
      StringConversionSink.fromStringSink(text),
    );
    late final Digest hash;
    try {
      hash = await sha256
          .bind(
            file.openRead().map((bytes) {
              encoder.add(bytes);
              return bytes;
            }),
          )
          .first;
    } finally {
      encoder.close();
    }
    // Never send an unrelated file placed under a previous image's name.
    return name.startsWith('img_$hash.') ? text.toString() : null;
  } on FileSystemException {
    return null;
  }
}
