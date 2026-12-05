import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/services/backup/backup_file_digest.dart';
import 'package:Kelivo/core/services/backup/backup_settings_validator.dart';
import 'package:Kelivo/core/services/backup/legacy_chat_json.dart';
import 'package:Kelivo/core/services/backup/legacy_chat_records.dart';

void main() {
  late Directory dir;
  setUp(
    () async => dir = await Directory.systemTemp.createTemp('backup_stream_'),
  );
  tearDown(() => dir.delete(recursive: true));

  test(
    'visits legacy records in file order across a split UTF-8 character',
    () async {
      const prefix = '{"messages":[{"content":"';
      final body = 'a' * (65535 - prefix.length) + '😀 结束 "\n\\';
      final message = {
        'content': body,
        'parts': [
          {'kind': 'text', 'payload': r'"}]'},
        ],
      };
      final tool = [
        {
          'id': 'call',
          'args': {
            'value': [true, null, 1.25],
          },
        },
      ];
      final data = {
        'messages': [message],
        'ignored': [
          {
            'messages': [5],
          },
        ],
        'toolEvents': {'m': tool},
        'geminiThoughtSigs': null,
        'conversations': [],
        'version': 1,
      };
      final file = await File(
        '${dir.path}/old.json',
      ).writeAsString(jsonEncode(data));
      final sections = <String>[];
      final records = <(String, String?, Object?)>[];
      await readLegacyChatJson(
        file,
        startSection: sections.add,
        checkCancelled: () {},
        record: (name, id, value) => records.add((name, id, value)),
      );
      expect(sections, [
        'messages',
        'toolEvents',
        'geminiThoughtSigs',
        'conversations',
      ]);
      expect(records.map((r) => [r.$1, r.$2, r.$3]), [
        ['messages', null, message],
        ['toolEvents', 'm', tool],
        ['version', null, 1],
      ]);
    },
  );

  test(
    'trailing input and a truncated final record fail during preflight',
    () async {
      for (final text in [
        '{"messages":[]} null',
        '{"messages":[{"id":"cut',
        '[]',
      ]) {
        final file = await File('${dir.path}/invalid.json').writeAsString(text);
        await expectLater(
          readLegacyChatJson(
            file,
            startSection: (_) {},
            checkCancelled: () {},
            record: (_, _, _) {},
          ),
          throwsFormatException,
        );
      }
    },
  );

  test('writes each legacy overlay before decoding the next one', () async {
    final spool = File('${dir.path}/records');
    final writer = LegacyRecordWriter(spool);
    const ids = ['a', 'b', 'c'];
    final tools = {
      for (final id in ids)
        id: writer.write([
          {'id': id},
        ]),
    };
    final signatures = {for (final id in ids) id: writer.write(id)};
    writer.close();
    final reader = LegacyRecordReader(spool);
    addTearDown(reader.close);
    late sqlite.Database raw;
    final repository = ChatDatabaseRepository(
      AppDatabase(
        NativeDatabase.memory(
          setup: (database) {
            raw = database;
            AppDatabase.installSearchFunctions(database);
          },
        ),
      ),
    );
    addTearDown(repository.close);
    final messages = [
      for (final id in ids)
        ChatMessage(
          id: id,
          role: 'assistant',
          content: 'short',
          conversationId: 'chat',
        ),
    ];
    var toolsRead = 0;
    var signaturesRead = 0;
    await repository.replaceBackupData(
      conversations: [Conversation(id: 'chat', title: 'Chat', messageIds: ids)],
      messages: ChatDatabaseRepository.orderBackupMessages(messages),
      toolEventsByMessageId: LegacyRecordMap(tools, reader, (value) {
        expect(
          raw
              .select(
                "SELECT COUNT(*) AS n FROM message_part_rows WHERE kind = 'tool_call'",
              )
              .single['n'],
          toolsRead++,
        );
        return (value as List).cast<Map<String, dynamic>>();
      }),
      geminiSignaturesByMessageId: LegacyRecordMap(signatures, reader, (value) {
        expect(
          raw
              .select('SELECT COUNT(*) AS n FROM provider_artifact_rows')
              .single['n'],
          signaturesRead++,
        );
        return value as String;
      }),
    );
    expect(toolsRead, ids.length);
    expect(signaturesRead, ids.length);
    expect(await repository.getGeminiThoughtSignature(ids.last), ids.last);
  });

  test(
    'reads a multi-block settings object and observes cancellation',
    () async {
      final value = '中文😀' * 18000;
      final file = await File(
        '${dir.path}/settings.json',
      ).writeAsString(jsonEncode({'notes': value}));
      var checks = 0;
      expect(
        BackupSettingsValidator.readFile(file, checkCancelled: () => checks++),
        {'notes': value},
      );
      expect(checks, greaterThan(1));
      expect(
        () => BackupSettingsValidator.readFile(
          file,
          checkCancelled: () => throw StateError('stop'),
        ),
        throwsStateError,
      );
    },
  );

  test(
    'file digest and copy match SHA-256 across a short final slice',
    () async {
      final input = Uint8List.fromList(
        List.generate(8195, (i) => (i * 17) & 255),
      );
      final file = await File('${dir.path}/source').writeAsBytes(input);
      final copy = File('${dir.path}/copy');
      final scratch = Uint8List(1031);
      final actual = digestBackupFile(
        file,
        copyTo: copy,
        buffer: Uint8List.sublistView(scratch, 7, 1031),
      );
      expect(actual, (
        bytes: input.length,
        sha256: sha256.convert(input).toString(),
      ));
      expect(await copy.readAsBytes(), input);
      final empty = await File('${dir.path}/empty').create();
      expect(digestBackupFile(empty).sha256, sha256.convert([]).toString());
    },
  );
}
