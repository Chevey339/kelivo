import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/services/chat/text_file_decoder.dart';
import 'package:Kelivo/features/assistant/utils/system_prompt_file.dart';
import '../../../support/business_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<String?> fromChunks(String name, Stream<List<int>> chunks) =>
      readSystemPromptFile(
        PlatformFile(name: name, size: 0, readStream: chunks),
      );
  Matcher problem(AttachmentProblem expected) => throwsA(
    isA<AttachmentReadError>().having((e) => e.problem, 'problem', expected),
  );

  test(
    'imports a 16 MiB single line from disk and reloads it intact from SQLite',
    () async {
      final temp = await Directory.systemTemp.createTemp('kelivo_prompt_');
      addTearDown(() => temp.delete(recursive: true));
      final file = File('${temp.path}/prompt.TXT');
      final source =
          '  start\r\n${'0123456789abcdef' * (1 << 20)}\n{cur_time}🙂  ';
      await file.writeAsString(source);
      final prompt = await readSystemPromptFile(
        PlatformFile(
          name: 'prompt.TXT',
          path: file.path,
          size: await file.length(),
        ),
      );
      expect(prompt == source, isTrue);

      final harness = await createBusinessTestHarness(
        initial: {
          'assistants_v1': Assistant.encodeList([
            const Assistant(id: 'a', name: 'Test'),
          ]),
        },
      );
      final provider = AssistantProvider(preferences: harness.preferences);
      await provider.loaded;
      addTearDown(provider.dispose);
      await provider.updateAssistant(
        provider.getById('a')!.copyWith(systemPrompt: prompt),
      );
      final reopened = AssistantProvider(
        preferences: BusinessPreferences(harness.repository),
      );
      await reopened.loaded;
      addTearDown(reopened.dispose);
      expect(reopened.getById('a')!.systemPrompt == source, isTrue);
      expect(reopened.getById('a')!.systemPromptPreview.length, lessThan(300));
    },
  );

  test('rejects PDF and image names before opening their streams', () async {
    Stream<List<int>> unread() async* {
      fail('binary file was opened');
    }

    for (final name in ['scan.PDF', 'photo.png', 'photo.JPEG']) {
      await expectLater(
        fromChunks(name, unread()),
        problem(AttachmentProblem.notText),
      );
    }
  });

  test(
    'stops at the signature of renamed documents, images and archives',
    () async {
      for (final header in [
        '%PDF-1.7',
        'GIF89a',
        '\x89PNG\r\n\x1a\n',
        'PK\x03\x04',
      ]) {
        Stream<List<int>> chunks() async* {
          yield header.codeUnits.take(2).toList();
          yield [...header.codeUnits.skip(2), ...List.filled(16, 32)];
          fail('read beyond a recognized binary header');
        }

        await expectLater(
          fromChunks('renamed.md', chunks()),
          problem(AttachmentProblem.notText),
        );
      }
      await expectLater(
        fromChunks(
          'hidden.txt',
          Stream.fromIterable(['a' * 24, 'x\x00y'].map(utf8.encode)),
        ),
        problem(AttachmentProblem.notText),
      );
      await expectLater(
        fromChunks('bad.txt', Stream.value([...('a' * 40).codeUnits, 0xc3])),
        problem(AttachmentProblem.encoding),
      );
    },
  );

  test(
    'imports GB18030 and Big5 after a streamed prefix, including split byte sequences',
    () async {
      final prefix = 'ASCII rules\r\n' * 700;
      for (final (raw, expected) in [
        ([0xd6, 0xd0, 0xce, 0xc4], '中文'),
        ([0xd6, 0xd0, 0x95, 0x32, 0x82, 0x36], '中𠀀'),
        ([0xb4, 0xfa, 0xb8, 0xd5], '測試'),
      ]) {
        final chunks = Stream.fromIterable([
          ascii.encode(prefix),
          ...raw.map((b) => [b]),
        ]);
        expect(
          await fromChunks('rules.txt', chunks) == '$prefix$expected',
          isTrue,
        );
      }
      final invalid = [0xef, 0xbb, 0xbf, ...ascii.encode(prefix), 0xd6, 0xd0];
      await expectLater(
        fromChunks('bad.txt', Stream.value(invalid)),
        problem(AttachmentProblem.encoding),
      );
    },
  );

  test(
    'validates UTF-16 chunks before consuming the rest of a disguised binary',
    () async {
      Stream<List<int>> chunks() async* {
        yield [0xff, 0xfe, ...List.filled(24, 0)];
        fail('read beyond a decoded NUL');
      }

      await expectLater(
        fromChunks('bad.md', chunks()),
        problem(AttachmentProblem.notText),
      );
      await expectLater(
        fromChunks('odd.txt', Stream.value([0xfe, 0xff, 0x61])),
        problem(AttachmentProblem.encoding),
      );
      final units = '资料🙂 sample'.codeUnits;
      for (final little in [false, true]) {
        final bytes = [
          if (little) ...[0xff, 0xfe] else ...[0xfe, 0xff],
          for (final u in units) ...[
            little ? u & 255 : u >> 8,
            little ? u >> 8 : u & 255,
          ],
        ];
        expect(
          await fromChunks(
            'utf16.txt',
            Stream.fromIterable(bytes.map((b) => [b])),
          ),
          '资料🙂 sample',
        );
      }
    },
  );

  test(
    'preserves split Unicode, whitespace and line endings, and handles an empty file',
    () async {
      final source = '${'a' * 14}🙂\r\n中文\rآخر\n ';
      final bytes = utf8.encode(source);
      expect(
        await fromChunks('text.md', Stream.fromIterable(bytes.map((b) => [b]))),
        source,
      );
      expect(await fromChunks('empty.txt', const Stream.empty()), isNull);
      expect(
        await fromChunks('blank.txt', Stream.value(utf8.encode(' \t\r\n'))),
        isNull,
      );
      expect(
        await fromChunks('short.txt', Stream.value('RIFF'.codeUnits)),
        'RIFF',
      );
      for (final name in ['prompt', 'rules.instructions']) {
        expect(
          await fromChunks(name, Stream.value(utf8.encode('instructions'))),
          'instructions',
        );
      }
      final le = [
        0xff,
        0xfe,
        for (final u in source.codeUnits) ...[u & 255, u >> 8],
      ];
      expect(
        await readSystemPromptFile(
          PlatformFile(
            name: 'utf16.txt',
            size: le.length,
            bytes: Uint8List.fromList(le),
          ),
        ),
        source,
      );
    },
  );
}
