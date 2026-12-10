import 'dart:convert';

import 'command.dart';

/// Project only protocol fields carrying a tool invocation. User messages,
/// signed reasoning and binary content pass through untouched.
abstract final class AppControlTranscript {
  static Map<String, dynamic> block(Map<String, dynamic> block) {
    final name = block['name'];
    if (name != 'kelivo' && name != '_kelivo') return block;
    if (block['type'] == 'tool_use') {
      return {...block, 'input': AppCommand.publicArguments(block['input'])};
    }
    if (block.containsKey('arguments')) {
      final raw = block['arguments'];
      dynamic decoded = raw;
      if (raw is String) {
        try {
          decoded = jsonDecode(raw);
        } on FormatException {
          decoded = null;
        }
      }
      final args = AppCommand.publicArguments(decoded);
      return {...block, 'arguments': raw is String ? jsonEncode(args) : args};
    }
    if (block.containsKey('args')) {
      return {...block, 'args': AppCommand.publicArguments(block['args'])};
    }
    return block;
  }

  /// Gemini replays this part (including its opaque thought signature) from
  /// tool-card metadata. The executor receives the original arguments separately.
  static Map<String, dynamic> googleMetadata(Map<String, dynamic> part) => {
    'google': {'part': _item(part)},
  };

  static Map<String, dynamic> _item(Map<String, dynamic> item) {
    var result = block(item);
    for (final key in ['function', 'functionCall', 'function_call']) {
      final value = item[key];
      if (value is Map<String, dynamic>) {
        final safe = block(value);
        if (!identical(safe, value)) result = {...result, key: safe};
      }
    }
    return result;
  }

  static List<dynamic> _map(
    List<dynamic> source,
    Map<String, dynamic> Function(Map<String, dynamic>) transform,
  ) {
    List<dynamic>? copy;
    for (var i = 0; i < source.length; i++) {
      final item = source[i];
      if (item is! Map<String, dynamic>) continue;
      final next = transform(item);
      if (!identical(next, item)) (copy ??= List.of(source))[i] = next;
    }
    return copy ?? source;
  }

  static Map<String, dynamic> _message(Map<String, dynamic> m) {
    var result = _item(m);
    for (final k in ['parts', 'content', 'tool_calls']) {
      final v = m[k];
      if (v is List) {
        final next = _map(v, _item);
        if (!identical(v, next)) result = {...result, k: next};
      }
    }
    return result;
  }

  static Map<String, dynamic> request(Map<String, dynamic> body) {
    var result = body;
    for (final k in ['messages', 'input', 'contents']) {
      final v = body[k];
      if (v is List) {
        final next = _map(v, _message);
        if (!identical(v, next)) result = {...result, k: next};
      }
    }
    return result;
  }
}
