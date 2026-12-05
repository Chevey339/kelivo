import 'dart:collection';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../models/chat_message.dart';

// Keep the typed map shape of dart:convert when decoding private spool records.
final class _RecordCodec extends StandardMessageCodec {
  const _RecordCodec();
  @override
  Object? readValueOfType(int type, ReadBuffer buffer) {
    final value = super.readValueOfType(type, buffer);
    return value is Map ? value.cast<String, dynamic>() : value;
  }
}

typedef LegacyRecordRange = ({int start, int bytes});

final class LegacyChatMessageRef {
  const LegacyChatMessageRef({
    required this.id,
    required this.conversationId,
    required this.groupId,
    required this.version,
    required this.body,
  });
  final String id;
  final String conversationId;
  final String? groupId;
  final int version;
  final LegacyRecordRange body;

  LegacyChatMessageRef copyWith({String? conversationId, int? version}) =>
      LegacyChatMessageRef(
        id: id,
        conversationId: conversationId ?? this.conversationId,
        groupId: groupId,
        version: version ?? this.version,
        body: body,
      );
}

/// The worker sends offsets and ordering metadata to the live restore. Chat
/// bodies, tool results and signatures stay on disk until their batch is due.
class LegacyRecordWriter {
  LegacyRecordWriter(File file)
    : _output = file.openSync(mode: FileMode.writeOnly);
  final RandomAccessFile _output;

  int _position = 0;

  LegacyRecordRange write(Object? value) {
    final bytes = Uint8List.sublistView(
      const _RecordCodec().encodeMessage(value)!,
    );
    final range = (start: _position, bytes: bytes.length);
    _output.writeFromSync(bytes);
    _position += bytes.length;
    return range;
  }

  void close() => _output.closeSync();
}

class LegacyRecordReader {
  LegacyRecordReader(File file) : _input = file.openSync();
  final RandomAccessFile _input;

  Object? read(LegacyRecordRange range) {
    _input.setPositionSync(range.start);
    final bytes = _input.readSync(range.bytes);
    if (bytes.length != range.bytes) {
      throw const FormatException('legacy_record');
    }
    return const _RecordCodec().decodeMessage(ByteData.sublistView(bytes));
  }

  ChatMessage message(LegacyChatMessageRef header) {
    final result = ChatMessage.fromJson(
      read(header.body) as Map<String, dynamic>,
    );
    return result.conversationId == header.conversationId &&
            result.version == header.version
        ? result
        : result.copyWith(
            conversationId: header.conversationId,
            version: header.version,
          );
  }

  void close() => _input.closeSync();
}

class LegacyRecordMap<T> extends UnmodifiableMapBase<String, T> {
  LegacyRecordMap(this.ranges, this.reader, this.decode);
  final Map<String, LegacyRecordRange> ranges;
  final LegacyRecordReader reader;
  final T Function(Object?) decode;

  @override
  Iterable<String> get keys => ranges.keys;

  @override
  bool containsKey(Object? key) => ranges.containsKey(key);

  @override
  T? operator [](Object? key) {
    final range = ranges[key];
    return range == null ? null : decode(reader.read(range));
  }
}
