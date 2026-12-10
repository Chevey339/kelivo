import '../app_control/command.dart';

/// The arguments a workspace step needs for its title, read from a tool call
/// whose JSON arguments are still being streamed.
///
/// Returns null when [toolName] is not a workspace tool or nothing usable has
/// arrived yet. A shell `description` and `command` are returned as far as
/// they have been written, so the step shows the command being typed; paths
/// and patterns only once their closing quote has arrived, so a title never
/// names half a file.
Map<String, dynamic>? workspaceToolPreviewArguments(
  String toolName,
  String input,
) {
  final keys = switch (toolName) {
    'kelivo' => const {'description', 'command'},
    'shell' => const {'description', 'command'},
    'read_file' ||
    'view_image' ||
    'write_file' ||
    'edit_file' ||
    'list_dir' => const {'path'},
    'glob' || 'grep' => const {'pattern', 'path'},
    _ => null,
  };
  if (keys == null) return null;
  final fields = _leadingStringFields(
    input,
    keys,
    allowPartial: toolName == 'shell' || toolName == 'kelivo',
  );
  if (toolName == 'kelivo' && fields.isNotEmpty) {
    return AppCommand.publicArguments(fields);
  }
  return fields.isEmpty ? null : fields;
}

/// Top-level string members of an unfinished JSON object, in order, up to the
/// first nested value or the end of [text].
Map<String, dynamic> _leadingStringFields(
  String text,
  Set<String> keys, {
  required bool allowPartial,
}) {
  final fields = <String, dynamic>{};
  var i = _skipSpace(text, 0);
  if (i >= text.length || text.codeUnitAt(i) != _openBrace) return fields;
  i++;
  while (true) {
    i = _skipSpace(text, i);
    if (i < text.length && text.codeUnitAt(i) == _comma) {
      i = _skipSpace(text, i + 1);
    }
    if (i >= text.length || text.codeUnitAt(i) != _quote) return fields;
    final key = _readString(text, i);
    if (!key.complete) return fields;
    i = _skipSpace(text, key.end);
    if (i >= text.length || text.codeUnitAt(i) != _colon) return fields;
    i = _skipSpace(text, i + 1);
    if (i >= text.length) return fields;
    final first = text.codeUnitAt(i);
    if (first == _quote) {
      final value = _readString(text, i);
      if (keys.contains(key.value) && (value.complete || allowPartial)) {
        fields[key.value] = value.value;
      }
      if (!value.complete) return fields;
      i = value.end;
    } else if (first == _openBrace || first == _openBracket) {
      return fields;
    } else {
      while (i < text.length &&
          text.codeUnitAt(i) != _comma &&
          text.codeUnitAt(i) != _closeBrace) {
        i++;
      }
      if (i >= text.length || text.codeUnitAt(i) == _closeBrace) return fields;
    }
  }
}

const _quote = 0x22;
const _backslash = 0x5C;
const _comma = 0x2C;
const _colon = 0x3A;
const _openBrace = 0x7B;
const _closeBrace = 0x7D;
const _openBracket = 0x5B;

int _skipSpace(String text, int i) {
  while (i < text.length) {
    final c = text.codeUnitAt(i);
    if (c != 0x20 && c != 0x0A && c != 0x0D && c != 0x09) break;
    i++;
  }
  return i;
}

/// Decodes the JSON string opening at [start]. An unfinished string yields the
/// characters decoded so far, without a dangling escape or half a surrogate.
({String value, int end, bool complete}) _readString(String text, int start) {
  final out = StringBuffer();
  var i = start + 1;
  while (i < text.length) {
    final c = text.codeUnitAt(i);
    if (c == _quote) {
      return (value: out.toString(), end: i + 1, complete: true);
    }
    if (c != _backslash) {
      out.writeCharCode(c);
      i++;
      continue;
    }
    if (i + 1 >= text.length) break;
    final escape = text.codeUnitAt(i + 1);
    if (escape == 0x75) {
      if (i + 6 > text.length) break;
      final code = int.tryParse(text.substring(i + 2, i + 6), radix: 16);
      if (code == null) break;
      out.writeCharCode(code);
      i += 6;
      continue;
    }
    out.writeCharCode(switch (escape) {
      0x6E => 0x0A,
      0x74 => 0x09,
      0x72 => 0x0D,
      0x62 => 0x08,
      0x66 => 0x0C,
      _ => escape,
    });
    i += 2;
  }
  var value = out.toString();
  if (value.isNotEmpty &&
      (value.codeUnitAt(value.length - 1) & 0xFC00) == 0xD800) {
    value = value.substring(0, value.length - 1);
  }
  return (value: value, end: text.length, complete: false);
}
