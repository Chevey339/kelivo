import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:Kelivo/core/models/chat_input_data.dart';
import 'package:Kelivo/core/models/text_attachment_limit.dart';
import 'package:Kelivo/core/services/chat/document_text_extractor.dart';
import 'package:Kelivo/core/services/chat/text_file_decoder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() {
  late Directory directory;
  setUp(
    () => directory = Directory.systemTemp.createTempSync('kelivo_extract_'),
  );
  tearDown(() => directory.deleteSync(recursive: true));

  DocumentText decode(List<int> bytes, {bool cut = false}) => decodeTextFile(
    Uint8List.fromList(bytes),
    name: 'notes.txt',
    byteLimit: cut,
  );
  Matcher failure(AttachmentProblem reason) =>
      isA<AttachmentReadError>().having((e) => e.problem, 'reason', reason);

  DocumentAttachment attachment(File file) => DocumentAttachment(
    path: file.path,
    fileName: file.uri.pathSegments.last,
    mime: 'text/plain',
  );

  test(
    'completed document results are evicted by bytes in LRU order',
    () async {
      final cache = DocumentExtractionCache(maxBytes: 12);
      final a = File('${directory.path}/a.txt')..writeAsStringSync('aaa');
      final b = File('${directory.path}/b.txt')..writeAsStringSync('bbb');
      final c = File('${directory.path}/c.txt')..writeAsStringSync('ccc');
      final first = await cache.read(attachment(a));
      final second = await cache.read(attachment(b));
      expect(await cache.read(attachment(a)), same(first));
      await cache.read(attachment(c));
      expect(await cache.read(attachment(a)), same(first));
      final reloaded = await cache.read(attachment(b));
      expect(reloaded.text, second.text);
      expect(reloaded, isNot(same(second)));
    },
  );

  test(
    'oversized results reach callers without displacing cached results',
    () async {
      final cache = DocumentExtractionCache(maxBytes: 8);
      final small = File('${directory.path}/small.txt')
        ..writeAsStringSync('ok');
      final large = File('${directory.path}/large.txt')
        ..writeAsStringSync('complete document');
      final kept = await cache.read(attachment(small));
      final result = await cache.read(attachment(large));
      expect(result.text, 'complete document');
      expect(result.truncated, isFalse);
      expect(await cache.read(attachment(small)), same(kept));
      expect(await cache.read(attachment(large)), isNot(same(result)));
    },
  );

  test(
    'empty results and concurrent reads are reusable; failures are retried',
    () async {
      final cache = DocumentExtractionCache(maxBytes: 8);
      final empty = File('${directory.path}/empty.txt')..writeAsStringSync('');
      final results = await Future.wait([
        cache.read(attachment(empty)),
        cache.read(attachment(empty)),
      ]);
      expect(results.first.text, isEmpty);
      expect(results.last, same(results.first));
      expect(await cache.read(attachment(empty)), same(results.first));
      final invalid = File('${directory.path}/invalid.txt')
        ..writeAsBytesSync([0x50, 0x4b, 3, 4]);
      await expectLater(
        cache.read(attachment(invalid)),
        throwsA(failure(AttachmentProblem.notText)),
      );
      invalid.writeAsStringSync('fixed');
      expect((await cache.read(attachment(invalid))).text, 'fixed');
    },
  );

  test(
    'draft publication reuses oversized previews until the file or limit changes',
    () async {
      final cache = DocumentExtractionCache(maxBytes: 8);
      final file = File('${directory.path}/draft.txt')
        ..writeAsStringSync('abcdefghij');
      final beforeCopy = file.statSync();
      final preview = await cache.preview(attachment(file), textLimitBytes: 5);
      expect(preview.truncatedCount, 5);
      expect(
        await cache.preview(attachment(file), textLimitBytes: 5),
        same(preview),
      );
      final copy = file.copySync('${directory.path}/published.txt');
      await cache.reusePublishedCopy(
        attachment(file),
        file,
        beforeCopy,
        copy,
        textLimitBytes: 5,
      );
      expect(
        await cache.preview(attachment(copy), textLimitBytes: 5),
        same(preview),
      );
      expect((await cache.preview(attachment(copy))).truncatedCount, isNull);
      expect((await cache.read(attachment(copy))).text, 'abcdefghij');
      copy.writeAsStringSync('new');
      expect(
        (await cache.preview(
          attachment(copy),
          textLimitBytes: 5,
        )).truncatedCount,
        isNull,
      );
    },
  );

  test('changing the plain-text limit reuses the same extracted PDF', () async {
    final document = PdfDocument();
    document.pages.add().graphics.drawString(
      'Full PDF',
      PdfStandardFont(PdfFontFamily.helvetica, 12),
    );
    final pdf = File('${directory.path}/report.pdf')
      ..writeAsBytesSync(await document.save());
    document.dispose();
    final file = DocumentAttachment(
      path: pdf.path,
      fileName: 'report.pdf',
      mime: 'application/pdf; version=1.7',
    );
    final cache = DocumentExtractionCache();
    final first = await cache.read(file);
    expect(first.text, contains('Full PDF'));
    expect(await cache.read(file, textLimitBytes: 1), same(first));
  });

  test('fixed byte samples select UTF, GB2312/GB18030 and CP950', () {
    for (final (bytes, expected) in <(List<int>, String)>[
      ([], ''), ([32, 10, 9], ' \n\t'),
      (utf8.encode('中文'), '中文'),
      ([0xef, 0xbb, 0xbf, ...utf8.encode('中文')], '中文'),
      ([0xff, 0xfe, 0x2d, 0x4e, 0x87, 0x65], '中文'),
      ([0xfe, 0xff, 0x4e, 0x2d, 0x65, 0x87, 0xff], '中文'),
      ([0xff, 0xfe, 0x41, 0, 0x2d, 0x4e, 0x87, 0x65], 'A中文'),
      ([0xd6, 0xd0, 0xce, 0xc4], '中文'),
      (
        [0xd6, 0xd0, 0x95, 0x32, 0x82, 0x36],
        '中𠀀',
      ), // U+20000 uses four GB18030 bytes.
      ([0xa4, 0xb5, 0xa4, 0xd1, 0xb4, 0xb8, 0xa4, 0xd1], '今天晴天'),
      ([0xb4, 0xfa, 0xb8, 0xd5], '測試'),
      (
        [
          0xb5,
          0x7b,
          0xa6,
          0xa1,
          0xb3,
          0x5d,
          0xad,
          0x70,
          0xa,
          0xb3,
          0x73,
          0xbd,
          0x75,
          0xa5,
          0xa2,
          0xb1,
          0xd1,
          0xa,
          0xbb,
          0x4f,
          0xc6,
          0x57,
          0xb7,
          0x73,
          0xbb,
          0x44,
          0xa,
          0xb4,
          0xfa,
          0xb8,
          0xd5,
        ],
        '程式設計\n連線失敗\n臺灣新聞\n測試',
      ),
      ([0xa4, 0xa4, 0xa4, 0xe5], '中文'),
      (
        [
          0xb3,
          0x6f,
          0xac,
          0x4f,
          0xa4,
          0x40,
          0xa5,
          0xf7,
          0xc1,
          0x63,
          0xc5,
          0xe9,
          0xa4,
          0xa4,
          0xa4,
          0xe5,
          0xaa,
          0xba,
          0xa4,
          0xe5,
          0xb3,
          0xb9,
          0xa1,
          0x43,
        ],
        '這是一份繁體中文的文章。',
      ),
      (
        [
          0xd5,
          0xe2,
          0xca,
          0xc7,
          0xd2,
          0xbb,
          0xb7,
          0xdd,
          0xbc,
          0xf2,
          0xcc,
          0xe5,
          0xd6,
          0xd0,
          0xce,
          0xc4,
          0xb5,
          0xc4,
          0xce,
          0xc4,
          0xd5,
          0xc2,
          0xa1,
          0xa3,
        ],
        '这是一份简体中文的文章。',
      ),
    ]) {
      final result = decode(bytes);
      expect(result.text, expected, reason: bytes.toString());
      expect(result.count, expected.runes.length);
      expect(result.truncated, isFalse);
    }
  });

  test(
    'binary signatures, zero ratio, unsupported BOMs and corrupt encodings are distinct',
    () {
      for (final bytes in [
        [0x50, 0x4b, 3, 4, 0, 1],
        [0, 65, 0, 66, 0, 67, 68, 69, 70, 71],
      ]) {
        expect(
          () => decode(bytes),
          throwsA(failure(AttachmentProblem.notText)),
        );
      }
      expect(decode([65, 0, 66, 67]).text, 'A\x00BC');
      for (final bytes in [
        [0xff, 0xfe, 0, 0, 0x41],
        [0, 0, 0xfe, 0xff],
        [0xef, 0xbb, 0xbf, 0xd6, 0xd0],
        [0xff, 0xff, 0xff],
      ]) {
        expect(
          () => decode(bytes),
          throwsA(failure(AttachmentProblem.encoding)),
        );
      }
    },
  );

  test('only a byte-limited prefix can discard an incomplete character', () {
    for (final (bytes, expected) in <(List<int>, String)>[
      ([...utf8.encode('中文'), 0xf0, 0x9f, 0x98], '中文'),
      ([0xff, 0xfe, 0x2d, 0x4e, 0x3d, 0xd8], '中'),
      ([0xd6, 0xd0, 0xce, 0xc4, 0x95, 0x32, 0x82], '中文'),
      ([0xa4, 0xa4, 0xa4, 0xe5, 0xa4], '中文'),
    ]) {
      final result = decode(bytes, cut: true);
      expect(result.text, expected);
      expect(result.truncated, isTrue);
      expect(result.count, expected.runes.length);
    }
    expect(
      () => decode([0xef, 0xbb, 0xbf, 0xf0, 0x9f]),
      throwsA(failure(AttachmentProblem.encoding)),
    );
  });

  test(
    'long UTF-16 files keep supplementary characters and the final text',
    () {
      final text = '😀' * 100001 + '尾';
      for (final endian in [Endian.little, Endian.big]) {
        final data = ByteData((1 + text.length) * 2)
          ..setUint16(0, 0xfeff, endian);
        for (var i = 0; i < text.length; i++) {
          data.setUint16(2 + i * 2, text.codeUnitAt(i), endian);
        }
        final result = decode(data.buffer.asUint8List());
        expect(result.count, 100002);
        expect(result.text, text);
        expect(result.truncated, isFalse);
      }
    },
  );

  test(
    'CJK text survives an incomplete UTF8 sequence at the probe boundary',
    () async {
      final expected = '文件内容' * 2000;
      final file = File('${directory.path}/notes.txt')
        ..writeAsStringSync(expected);
      final result = await DocumentTextExtractor.extractResolved(
        path: file.path,
        mime: 'text/plain',
      );
      expect(result.text, expected);
    },
  );

  test(
    'oversize PDF and DOCX are rejected before their contents are read',
    () async {
      for (final mime in [
        'application/pdf',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      ]) {
        final file = File('${directory.path}/large');
        file.openSync(mode: FileMode.write)
          ..truncateSync(256 * 1024 * 1024)
          ..closeSync();
        await expectLater(
          DocumentTextExtractor.extractResolved(path: file.path, mime: mime),
          throwsA(failure(AttachmentProblem.tooLarge)),
        );
      }
    },
  );

  test('large text reads only its byte prefix, for UTF-8 and GBK', () async {
    const limit = 128 * 1024;
    for (final (prefix, suffix, expected) in [
      (utf8.encode('中文'), [0xf0, 0x9f, 0x98], '中文'),
      ([0xd6, 0xd0, 0xce, 0xc4], [0x95, 0x32, 0x82], '中文'),
    ]) {
      final file = File('${directory.path}/large.txt');
      final bulk = Uint8List(limit)..fillRange(0, limit, 0x61);
      bulk.setRange(0, prefix.length, prefix);
      bulk.setRange(bulk.length - suffix.length, bulk.length, suffix);
      file.openSync(mode: FileMode.write)
        ..writeFromSync(bulk)
        ..writeByteSync(0xff)
        ..closeSync();
      final result = await DocumentTextExtractor.extractResolved(
        path: file.path,
        mime: 'text/plain',
        textLimitBytes: limit,
      );
      final asciiCount = limit - prefix.length - suffix.length;
      expect(result.count, expected.runes.length + asciiCount);
      expect(result.text, expected + 'a' * asciiCount);
      expect(result.truncated, isTrue);
    }
  });

  test(
    'generic Word .doc keeps its structured route and hard size cap',
    () async {
      final file = File('${directory.path}/word')
        ..writeAsBytesSync([0xd0, 0xcf, 0x11, 0xe0]);
      final doc = DocumentAttachment(
        path: file.path,
        fileName: 'notes.DOC',
        mime: 'application/octet-stream',
      );
      final cache = DocumentExtractionCache();
      expect(
        (await cache.read(doc)).text,
        contains('DOC format (.doc) not supported'),
      );
      file.openSync(mode: FileMode.write)
        ..truncateSync(16 * 1024 * 1024 + 1)
        ..closeSync();
      await expectLater(
        cache.read(doc),
        throwsA(failure(AttachmentProblem.tooLarge)),
      );
    },
  );

  test(
    'a verified published copy reuses the original result, but an edited source or destination never does',
    () async {
      final file = File('${directory.path}/draft.txt')..writeAsStringSync('中文');
      DocumentAttachment doc(File f) => DocumentAttachment(
        path: f.path,
        fileName: '稿.txt',
        mime: 'text/plain',
      );
      final cache = DocumentExtractionCache();
      final original = await cache.read(doc(file));
      final before = file.statSync();
      final copy = file.copySync('${directory.path}/published.txt');
      final prefix = await cache.read(doc(file), textLimitBytes: 3);
      await cache.reusePublishedCopy(
        doc(file),
        file,
        before,
        copy,
        textLimitBytes: 3,
      );
      expect(await cache.read(doc(copy), textLimitBytes: 3), same(prefix));
      await cache.reusePublishedCopy(doc(file), file, before, copy);
      expect(await cache.read(doc(copy)), same(original));
      copy.writeAsStringSync('新');
      expect((await cache.read(doc(copy))).text, '新');
      file.writeAsStringSync('changed during publication');
      final second = file.copySync('${directory.path}/published2.txt');
      await cache.reusePublishedCopy(doc(file), file, before, second);
      expect(
        (await cache.read(doc(second))).text,
        'changed during publication',
      );
    },
  );

  test(
    'cache rechecks restored files and separates results with different read limits',
    () async {
      final file = File('${directory.path}/稿.log')
        ..writeAsStringSync('文' * 100001);
      final doc = DocumentAttachment(
        path: file.path,
        fileName: '稿.log',
        mime: 'application/octet-stream',
      );
      final cache = DocumentExtractionCache();
      final prefix = await cache.read(doc, textLimitBytes: 3);
      expect(prefix.text, '文');
      expect(prefix.truncated, isTrue);
      final whole = await cache.read(doc);
      expect(whole.count, 100001);
      expect(whole.truncated, isFalse);
      expect(await cache.read(doc, textLimitBytes: 3), same(prefix));
      file.writeAsBytesSync([0xd6, 0xd0, 0xce, 0xc4]);
      expect((await cache.read(doc)).text, '中文');
      file.deleteSync();
      await expectLater(
        cache.read(doc),
        throwsA(failure(AttachmentProblem.missing)),
      );
    },
  );

  test(
    'raising the default 32 MiB limit includes the end of the file',
    () async {
      const limit = 32 * TextAttachmentLimit.bytesPerMiB;
      final file = File('${directory.path}/large.md')
        ..writeAsStringSync('a' * limit)
        ..writeAsStringSync('尾', mode: FileMode.append);
      final prefix = await DocumentTextExtractor.extractResolved(
        path: file.path,
        mime: 'text/plain',
      );
      expect(prefix.count, limit);
      expect(prefix.truncated, isTrue);
      final result = await DocumentTextExtractor.extractResolved(
        path: file.path,
        mime: 'text/plain',
        textLimitBytes: 64 * TextAttachmentLimit.bytesPerMiB,
      );
      expect(result.count, limit + 1);
      expect(result.text.endsWith('尾'), isTrue);
      expect(result.truncated, isFalse);
    },
  );
}
