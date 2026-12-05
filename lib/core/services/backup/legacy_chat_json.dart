import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:json_events/json_events.dart';

/// Visits one conversation, message or artifact at a time on the restore worker.
/// Section order is arbitrary. The decoder validates the entire JSON document.
Future<void> readLegacyChatJson(
  File file, {
  required void Function(String section) startSection,
  required FutureOr<void> Function(String section, String? key, Object? value)
  record,
  required void Function() checkCancelled,
}) async {
  final input = file.openSync();
  try {
    final tokens = _JsonTokens(_events(input, checkCancelled).iterator);
    tokens.expect(JsonEventType.beginObject);
    var token = tokens.next();
    while (token.type != JsonEventType.endObject) {
      final name = tokens.key(token);
      final first = tokens.next();
      switch (name) {
        case 'messages':
        case 'conversations':
          if (first.type != JsonEventType.beginArray) {
            throw FormatException(name);
          }
          startSection(name);
          for (
            var item = tokens.next();
            item.type != JsonEventType.endArray;
            item = tokens.next()
          ) {
            await record(
              name,
              null,
              tokens.value(item, JsonEventType.arrayElement),
            );
          }
          tokens.expect(JsonEventType.propertyValue);
        case 'toolEvents':
        case 'geminiThoughtSigs':
          startSection(name);
          if (first.type == JsonEventType.propertyValue &&
              first.value == null) {
            break;
          }
          if (first.type != JsonEventType.beginObject) {
            throw FormatException(name);
          }
          for (
            var item = tokens.next();
            item.type != JsonEventType.endObject;
            item = tokens.next()
          ) {
            final key = tokens.key(item);
            await record(
              name,
              key,
              tokens.value(tokens.next(), JsonEventType.propertyValue),
            );
          }
          tokens.expect(JsonEventType.propertyValue);
        case 'version':
          await record(
            name,
            null,
            tokens.value(first, JsonEventType.propertyValue),
          );
        default:
          tokens.skip(first);
      }
      token = tokens.next();
    }
    if (tokens.iterator.moveNext()) throw const FormatException('chats.json');
  } finally {
    input.closeSync();
  }
}

Iterable<JsonEvent> _events(
  RandomAccessFile input,
  void Function() check,
) sync* {
  final pending = _EventsSink();
  final json = const JsonEventDecoder().startChunkedConversion(pending);
  final decoder = utf8.decoder.startChunkedConversion(json);
  final buffer = Uint8List(64 * 1024);
  while (true) {
    check();
    final count = input.readIntoSync(buffer);
    if (count == 0) break;
    decoder.addSlice(buffer, 0, count, false);
    yield* pending.events;
    pending.events.clear();
  }
  decoder.close();
  yield* pending.events;
}

final class _EventsSink implements Sink<List<JsonEvent>> {
  final events = <JsonEvent>[];
  @override
  void add(List<JsonEvent> value) => events.addAll(value);
  @override
  void close() {}
}

final class _JsonTokens {
  _JsonTokens(this.iterator);
  final Iterator<JsonEvent> iterator;

  JsonEvent next() {
    if (!iterator.moveNext()) throw const FormatException('chats.json');
    return iterator.current;
  }

  void expect(JsonEventType type) {
    if (next().type != type) throw const FormatException('chats.json');
  }

  String key(JsonEvent token) {
    if (token.type != JsonEventType.propertyName) {
      throw const FormatException('chats.json');
    }
    return token.value as String;
  }

  Object? value(JsonEvent first, JsonEventType terminal) {
    if (first.type == terminal) return first.value;
    if (first.type == JsonEventType.beginObject) {
      final map = <String, dynamic>{};
      for (var t = next(); t.type != JsonEventType.endObject; t = next()) {
        final name = key(t);
        map[name] = value(next(), JsonEventType.propertyValue);
      }
      expect(terminal);
      return map;
    }
    if (first.type == JsonEventType.beginArray) {
      final list = <dynamic>[];
      for (var t = next(); t.type != JsonEventType.endArray; t = next()) {
        list.add(value(t, JsonEventType.arrayElement));
      }
      expect(terminal);
      return list;
    }
    throw const FormatException('chats.json');
  }

  void skip(JsonEvent first) {
    if (first.type == JsonEventType.propertyValue) return;
    var depth = 1;
    while (depth > 0) {
      switch (next().type) {
        case JsonEventType.beginObject:
        case JsonEventType.beginArray:
          depth++;
        case JsonEventType.endObject:
        case JsonEventType.endArray:
          depth--;
        default:
          break;
      }
    }
    expect(JsonEventType.propertyValue);
  }
}
