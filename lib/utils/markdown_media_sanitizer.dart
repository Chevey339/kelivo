import 'dart:convert';
import 'dart:io';
import './app_directories.dart';
import 'inline_image_file.dart';
import './sandbox_path_resolver.dart';

class MarkdownMediaSanitizer {
  static final RegExp imageHeader = RegExp(
    r'(!\[[^\]]*\]\()data:(image/[a-zA-Z0-9.+-]+);base64,',
    multiLine: true,
  );

  // Spaces can introduce a Markdown title; CR/LF are accepted inside base64.
  static final imagePayloadDelimiter = RegExp(r'[^A-Za-z0-9+/=_\r\n-]');
  static bool isImageUrlTerminator(String char) =>
      char == ')' || char == ' ' || char == '\t';

  /// Reference inventory needs local links in the same text, but embedded
  /// bytes cannot identify a filesystem path.
  static String withoutImageBytes(String text) {
    if (!text.contains('data:image/')) return text;
    final output = StringBuffer();
    var start = 0;
    for (final match in _dataImagePrefix.allMatches(text)) {
      if (match.start < start) continue;
      output.write(text.substring(start, match.start));
      output.write('data:,');
      final end = text.indexOf(imagePayloadDelimiter, match.end);
      start = end < 0 ? text.length : end;
    }
    if (start == 0) return text;
    return (output..write(text.substring(start))).toString();
  }

  static final _dataImagePrefix = RegExp(r'data:image/[a-zA-Z0-9.+-]+;base64,');

  static Future<String> replaceInlineBase64Images(
    String markdown, {
    void Function(String uri, String header)? onStored,
  }) async {
    if (!markdown.contains('data:image')) return markdown;
    final output = StringBuffer();
    var last = 0;
    for (final match in imageHeader.allMatches(markdown)) {
      if (match.start < last) continue;
      final separator = markdown.indexOf(imagePayloadDelimiter, match.end);
      final close = separator < 0 ? markdown.length : separator;
      final urlStart = match.start + match.group(1)!.length;
      String? uri;
      if (separator >= 0 && isImageUrlTerminator(markdown[separator])) {
        try {
          final saved = await AppDirectories.storeInlineImage(
            Stream.fromIterable(
              inlineImageBlocks(markdown, start: match.end, end: close),
            ),
            match.group(2)!,
          );
          uri = saved.uri;
          onStored?.call(uri, markdown.substring(urlStart, match.end));
        } on FormatException {
          // Keep small literal examples. Never put a corrupt binary body back
          // into a message or a native provider artifact.
        }
      }
      if (uri == null && close - match.end <= inlineImageBlockSize) continue;
      output.write(markdown.substring(last, urlStart));
      output.write(uri ?? 'data:,');
      last = close; // Preserve the closing parenthesis or the optional title.
    }
    if (last == 0) return markdown;
    return (output..write(markdown.substring(last))).toString();
  }

  // Replace Markdown image links pointing to local file paths with inline base64 data URLs.
  // Example: "![image](/data/user/0/.../images/xxx.png)" -> "![image](data:image/png;base64,...)"
  static Future<String> inlineLocalImagesToBase64(
    String markdown, {
    String? literalText,
  }) async {
    // Quick check: contains a Markdown image and looks like a local path
    if (!(markdown.contains('![') && markdown.contains(']('))) return markdown;

    final re = RegExp(r'!\[[^\]]*\]\(([^)]+)\)', multiLine: true);
    final matches = re.allMatches(markdown).toList();
    if (matches.isEmpty) return markdown;

    final literalRanges = literalText == null || literalText.isEmpty
        ? <Match>[]
        : literalText.allMatches(markdown).toList();
    final sb = StringBuffer();
    int last = 0;
    var literalIndex = 0;
    for (final m in matches) {
      sb.write(markdown.substring(last, m.start));
      while (literalIndex < literalRanges.length &&
          literalRanges[literalIndex].end <= m.start) {
        literalIndex++;
      }
      if (literalIndex < literalRanges.length &&
          literalRanges[literalIndex].start < m.end) {
        sb.write(markdown.substring(m.start, m.end));
        last = m.end;
        continue;
      }
      final url = (m.group(1) ?? '').trim();
      // Only convert local file paths; skip http(s) and existing data URLs
      final isRemote = url.startsWith('http://') || url.startsWith('https://');
      final isData = url.startsWith('data:');
      final isFileUri = url.startsWith('file://');
      final isLikelyLocalPath =
          (!isRemote && !isData) &&
          (isFileUri || url.startsWith('/') || url.contains(':'));

      if (!isLikelyLocalPath) {
        // Keep original
        sb.write(markdown.substring(m.start, m.end));
        last = m.end;
        continue;
      }

      try {
        // Single I/O gate: resolveForIo rejects UNC/SMB and avoids fix()'s
        // generic `/images/` aliasing. null ⇒ do not touch disk.
        final resolved = SandboxPathResolver.resolveForIo(url);
        if (resolved == null) {
          sb.write(markdown.substring(m.start, m.end));
          last = m.end;
          continue;
        }
        final f = File(resolved);
        if (!f.existsSync()) {
          // Fallback to original if missing
          sb.write(markdown.substring(m.start, m.end));
          last = m.end;
          continue;
        }
        final b64 = await f.openRead().transform(base64.encoder).join();
        final mime = _guessMimeFromPath(resolved);
        final dataUrl = 'data:$mime;base64,$b64';
        final replaced = markdown
            .substring(m.start, m.end)
            .replaceFirst(url, dataUrl);
        sb.write(replaced);
      } catch (_) {
        // On failure, keep original
        sb.write(markdown.substring(m.start, m.end));
      }
      last = m.end;
    }
    sb.write(markdown.substring(last));
    return sb.toString();
  }

  static String _guessMimeFromPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/png';
  }
}
