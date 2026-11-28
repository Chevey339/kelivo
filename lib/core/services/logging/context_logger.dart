import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show compute;

import '../../../utils/app_directories.dart';
import 'context_log_models.dart';

typedef _PreparedLog = ({
  List<Map<String, dynamic>> messages,
  DateTime timestamp,
  String conversationId,
  String assistantName,
  String provider,
  String model,
});

class ContextLogger {
  ContextLogger._();

  static const String activeFileName = 'context_logs.txt';
  static const String rotatedFilePrefix = 'context_logs_';

  static bool _enabled = false;
  static bool get enabled => _enabled;
  static bool _writeErrorReported = false;

  static Future<void> setEnabled(bool v) async {
    if (_enabled != v) {
      _enabled = v;
      if (v) {
        _writeErrorReported = false;
      } else {
        _writeQueue = _writeQueue.then((_) => _closeSink());
      }
    }
    if (!v) await _writeQueue;
  }

  static IOSink? _sink;
  static DateTime? _sinkDate;
  static Future<void> _writeQueue = Future<void>.value();

  static String _two(int v) => v.toString().padLeft(2, '0');
  static DateTime _dayOf(DateTime dt) => DateTime(dt.year, dt.month, dt.day);
  static String _formatDate(DateTime dt) =>
      '${dt.year}-${_two(dt.month)}-${_two(dt.day)}';

  static Future<void> _closeSink() async {
    try {
      await _sink?.flush();
    } catch (_) {}
    try {
      await _sink?.close();
    } catch (_) {}
    _sink = null;
    _sinkDate = null;
  }

  static Future<IOSink> _ensureSink() async {
    final today = _dayOf(DateTime.now());
    if (_sink != null && _sinkDate == today) return _sink!;
    await _closeSink();
    _sinkDate = today;

    final dir = await AppDirectories.getContentDirectory();
    final logsDir = Directory('${dir.path}/logs');
    if (!await logsDir.exists()) {
      await logsDir.create(recursive: true);
    }

    final active = File('${logsDir.path}/$activeFileName');
    if (await active.exists()) {
      try {
        final stat = await active.stat();
        final fileDay = _dayOf(stat.modified.toLocal());
        if (fileDay != today) {
          final suffix = _formatDate(fileDay);
          var rotated = File('${logsDir.path}/$rotatedFilePrefix$suffix.txt');
          if (await rotated.exists()) {
            int i = 1;
            while (await File(
              '${logsDir.path}/$rotatedFilePrefix${suffix}_$i.txt',
            ).exists()) {
              i++;
            }
            rotated = File(
              '${logsDir.path}/$rotatedFilePrefix${suffix}_$i.txt',
            );
          }
          await active.rename(rotated.path);
        }
      } catch (_) {}
    }

    _sink = active.openWrite(mode: FileMode.append);
    return _sink!;
  }

  static ContextLogSnapshot buildSnapshot({
    required List<Map<String, dynamic>> apiMessages,
    required String conversationId,
    required String assistantName,
    required String provider,
    required String model,
    DateTime? timestamp,
  }) {
    final messages = <ContextLogMessage>[
      for (final message in apiMessages)
        ContextLogMessage(
          role: (message['role'] ?? '').toString(),
          segments: segmentsFromTaggedMessage(message),
        ),
    ];
    return ContextLogSnapshot(
      timestamp: timestamp ?? DateTime.now(),
      conversationId: conversationId,
      assistantName: assistantName,
      provider: provider,
      model: model,
      messages: messages,
      totalTokens: messages.fold(0, (sum, m) => sum + m.tokens),
    );
  }

  static List<int> _encodePrepared(_PreparedLog input) =>
      JsonUtf8Encoder().convert(
        buildSnapshot(
          apiMessages: input.messages,
          conversationId: input.conversationId,
          assistantName: input.assistantName,
          provider: input.provider,
          model: input.model,
          timestamp: input.timestamp,
        ).toJson(),
      );

  // Only copy mutable containers. Attachment strings can be shared even when
  // the provider subsequently modifies its message maps or removes the tags.
  static Object? _copyValue(Object? value) {
    if (value is List) return [for (final item in value) _copyValue(item)];
    if (value is Map) {
      return {
        for (final entry in value.entries) entry.key: _copyValue(entry.value),
      };
    }
    return value;
  }

  static void logPrepared({
    required List<Map<String, dynamic>> apiMessages,
    required String conversationId,
    required String assistantName,
    required String provider,
    required String model,
  }) {
    if (!_enabled) return;
    final input = (
      messages: [
        for (final message in apiMessages)
          <String, dynamic>{
            for (final key in const [
              'role',
              'content',
              'tool_calls',
              kelivoContextSegmentsKey,
            ])
              if (message.containsKey(key)) key: _copyValue(message[key]),
          },
      ],
      conversationId: conversationId,
      assistantName: assistantName,
      provider: provider,
      model: model,
      timestamp: DateTime.now(),
    );
    _writeQueue = _writeQueue.then((_) async {
      try {
        final bytes = await compute(_encodePrepared, input);
        final sink = await _ensureSink();
        sink.add(bytes);
        sink.add(const [10]);
        await sink.flush();
      } catch (_) {
        await _closeSink();
        if (!_writeErrorReported) {
          _writeErrorReported = true;
          try {
            stderr.writeln(
              '[ContextLogger] write failed; further write errors will be suppressed.',
            );
          } catch (_) {}
        }
      }
    });
  }
}
