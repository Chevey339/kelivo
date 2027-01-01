import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/composer_draft.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/image_context.dart';
import 'package:Kelivo/core/models/image_edit_document.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/chat_api_helpers.dart';
import 'package:Kelivo/core/services/api/chat_api_service.dart';
import 'package:Kelivo/core/services/api/request_image_context.dart';
import 'package:Kelivo/core/services/tool_image.dart';
import 'package:Kelivo/core/services/chat/text_file_decoder.dart';
import 'package:Kelivo/core/utils/multimodal_input_utils.dart';
import 'package:Kelivo/features/chat/utils/image_edit_renderer.dart';
import 'package:Kelivo/features/home/services/message_generation_service.dart';
import 'package:Kelivo/utils/app_directories.dart';
import 'package:Kelivo/utils/heif_codec.dart';
import 'package:Kelivo/utils/image_compressor.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';

import '../support/storage_images_test_fixture.dart';

const _fixtures = 'test/fixtures/images';
const _linux = bool.fromEnvironment('TEST_HEIF_LINUX_DECODER');
final _original = SettingsProvider.configFor(ImageUploadQuality.original);
final _optIn = SettingsProvider.configFor(
  ImageUploadQuality.balanced,
  includeTransparent: true,
);
final _balanced = SettingsProvider.configFor(ImageUploadQuality.balanced);

Uint8List _ftyp(String major, List<String> brands) => Uint8List.fromList([
  0,
  0,
  0,
  16 + brands.length * 4,
  ...'ftyp'.codeUnits,
  ...major.codeUnits,
  0,
  0,
  0,
  0,
  for (final brand in brands) ...brand.codeUnits,
]);

img.Image _pattern() {
  final image = img.Image(width: 16, height: 8, numChannels: 4);
  for (final pixel in image) {
    pixel.setRgba(
      pixel.x * 13,
      pixel.y * 30,
      (pixel.x + pixel.y) % 2 * 255,
      255,
    );
  }
  return image;
}

// Observe calls inside the encoding isolate as well as in the main isolate.
// CI without the Linux decoder substitutes only the decoded pixels.
class _CountingCodec extends HeifCodec {
  const _CountingCodec(this.events, {required this.real});
  final SendPort events;
  final bool real;

  @override
  Future<HeifPixels> decodePixels(Uint8List bytes) async {
    events.send('decode');
    if (real) return super.decodePixels(bytes);
    return (width: 16, height: 8, rgba: _pattern().getBytes());
  }

  @override
  Uint8List encode(HeifPixels pixels, int quality, int maxLongEdge) {
    events.send('encode $quality $maxLongEdge');
    return super.encode(pixels, quality, maxLongEdge);
  }
}

List<String> _observe({bool real = false}) {
  final port = ReceivePort();
  final calls = <String>[];
  port.cast<String>().listen(calls.add);
  ImageCompressor.heifCodec = _CountingCodec(port.sendPort, real: real);
  addTearDown(() {
    ImageCompressor.heifCodec = const HeifCodec();
    port.close();
  });
  return calls;
}

void _colors(img.Image image) {
  expect((image.width, image.height), (192, 96));
  final blue = image.getPixel(40, 40);
  final yellow = image.getPixel(150, 40);
  expect(blue.b, greaterThan(200));
  expect(blue.r, lessThan(40));
  expect(yellow.r, greaterThan(200));
  expect(yellow.g, greaterThan(200));
  expect(yellow.b, lessThan(40));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final linux = Platform.isLinux && _linux;

  test('only still brands in a complete ftyp identify a HEIF still', () {
    expect(sniffMimeFromBytes(_ftyp('mif1', ['heix'])), 'image/heic');
    expect(sniffMimeFromBytes(_ftyp('miaf', ['mif1', 'heic'])), 'image/heic');
    expect(
      sniffMimeFromBytes(_ftyp('miaf', ['mif1', 'msf1'])),
      'image/heif-sequence',
    );
    expect(
      sniffMimeFromBytes(_ftyp('miaf', ['mif1', 'heic', 'avif'])),
      'image/avif',
    );
    expect(sniffMimeFromBytes(_ftyp('mif1', ['miaf'])), 'image/heif');
    expect(inferMediaMimeFromSource('PHOTO.HEIF'), 'image/heif');
    expect(inferMediaMimeFromSource('PHOTO.HEIC'), 'image/heic');
    final minor = _ftyp('mif1', [])..setRange(12, 16, 'heic'.codeUnits);
    expect(sniffMimeFromBytes(minor), 'image/heif');
    for (final other in [
      _ftyp('avif', ['mif1']),
      _ftyp('mif1', ['avis']),
      _ftyp('mif1', ['msf1']),
      _ftyp('hevc', ['heic']),
      _ftyp('isom', ['heic']),
      _ftyp('mp42', ['mif1']),
      _ftyp('qt  ', []),
      _ftyp('heic', [])..[3] = 32,
      Uint8List.fromList([..._ftyp('isom', []), ...'heic'.codeUnits]),
    ]) {
      expect(isHeifMime(sniffMimeFromBytes(other)), isFalse);
    }
  });

  test(
    'picker and stale history MIME follow bytes without rewriting files',
    () async {
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      for (final (name, bytes, mime) in [
        ('photo.heic', img.encodeJpg(_pattern()), 'image/jpeg'),
        ('photo.heif', img.encodePng(_pattern()), 'image/png'),
        (
          'photo.png',
          await File('$_fixtures/grid.heic').readAsBytes(),
          'image/heic',
        ),
        ('photo.jpg', _ftyp('mif1', []), 'image/heif'),
      ]) {
        final file = await File('${root.path}/$name').writeAsBytes(bytes);
        expect(await inferAttachmentMime(uri: file.path), mime);
        expect(
          await inferAttachmentMime(
            uri: file.path,
            explicitMime: mimeFromPath(name),
          ),
          mime,
        );
        final url = UriData.parse(
          (await tryEncodeBase64DataUrl(
            file.path,
            explicitMime: mimeFromPath(name),
          ))!,
        );
        expect(url.mimeType, mime);
        expect(url.contentAsBytes(), bytes);
        if (!isHeifMime(mime)) {
          final draft = await ImageCompressor.prepareForEditing(
            file.path,
            Directory('${root.path}/upload'),
            _balanced,
          );
          expect(await File(draft!.image!.path).readAsBytes(), bytes);
          expect(mimeFromPath(draft.image!.path), mime);
        }
      }
    },
  );

  test(
    'HEIF uses draft resize and exact quality even for tiny inputs',
    () async {
      final calls = _observe();
      const config = ImageCompressConfig(
        enabled: true,
        quality: 62,
        maxLongEdge: 8,
        includeTransparent: false,
      );
      final result = await ImageCompressor.compressBytes(
        _ftyp('mif1', []),
        config,
      );
      final expected = img.encodeJpg(
        img.copyResize(
          _pattern(),
          width: 8,
          interpolation: img.Interpolation.average,
        ),
        quality: 62,
      );
      expect(result, expected);
      await Future<void>.delayed(Duration.zero);
      expect(calls, ['decode', 'encode 62 8']);
    },
  );

  test(
    'unsupported HEIF stays recoverable and never falls back to raw upload',
    () async {
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      final dir = Directory('${root.path}/uploads');
      for (final bytes in [_ftyp('heic', []), Uint8List(5)]) {
        final file = await File('${root.path}/broken.heic').writeAsBytes(bytes);
        final failed = await ImageEditRenderer.prepareDraft(
          file.path,
          dir,
          _balanced,
          const ImageEditDocument(),
        );
        expect(failed!.image, isNull);
        expect(await File(failed.source.path).readAsBytes(), bytes);
        expect(
          await ImageCompressor.compressToUploadDir(file.path, dir, _balanced),
          isNull,
        );
        final retry = await ImageCompressor.compressToUploadDir(
          failed.source.path,
          dir,
          _original,
          reuseSourceInPlace: true,
        );
        expect(await File(retry!.path).readAsBytes(), bytes);
        expect(await file.readAsBytes(), bytes);
      }
    },
  );

  test(
    'oversized unsupported HEIF is rejected before a draft is copied',
    () async {
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      final upload = Directory('${root.path}/draft');
      for (final (name, header) in [
        ('sequence.jpg', _ftyp('msf1', ['mif1'])),
        ('unknown.heic', Uint8List(5)),
        ('still.jpg', _ftyp('miaf', ['mif1', 'heic'])),
      ]) {
        final file = File('${root.path}/$name');
        final handle = await file.open(mode: FileMode.write);
        try {
          await handle.writeFrom(header);
          await handle.truncate(ToolImage.maxFileBytes + 1);
        } finally {
          await handle.close();
        }
        expect(
          await ImageCompressor.prepareForEditing(file.path, upload, _balanced),
          isNull,
        );
        expect(
          await ImageCompressor.compressToUploadDir(
            file.path,
            upload,
            _balanced,
          ),
          isNull,
        );
        expect(await upload.exists(), isFalse);
        expect(await file.length(), ToolImage.maxFileBytes + 1);
      }
    },
  );

  test(
    'without a Linux decoder a valid grid fails and Original recovers',
    () async {
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      final file = File('$_fixtures/grid.heic').absolute;
      final failed = await ImageCompressor.prepareForEditing(
        file.path,
        root,
        _balanced,
      );
      expect(failed!.image, isNull);
      final original = await ImageCompressor.compressToUploadDir(
        failed.source.path,
        root,
        _original,
        reuseSourceInPlace: true,
      );
      expect(
        await File(original!.path).readAsBytes(),
        await file.readAsBytes(),
      );
    },
    skip:
        !Platform.isLinux ||
        !const bool.fromEnvironment('TEST_HEIF_NO_DECODER'),
  );

  test(
    'alpha and sequences without opt-in bypass decoding and preserve MIME',
    () async {
      final calls = _observe();
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      for (final (name, mime) in [
        ('grid-alpha.heic', 'image/heic'),
        ('partial-alpha.heic', 'image/heic'),
        ('sequence.heics', 'image/heic-sequence'),
      ]) {
        final original = await File('$_fixtures/$name').readAsBytes();
        final input = await File(
          '${root.path}/photo.png',
        ).writeAsBytes(original);
        for (final config in [_balanced, _original]) {
          final prepared = await ImageCompressor.prepareForEditing(
            input.path,
            Directory('${root.path}/draft'),
            config,
          );
          final output = File(prepared!.image!.path);
          expect(output.path, prepared.source.path);
          expect(await output.readAsBytes(), original);
          expect(mimeFromPath(output.path), mime);
          expect(
            UriData.parse(
              (await tryEncodeBase64DataUrl(output.path))!,
            ).mimeType,
            mime,
          );
        }
      }
      await Future<void>.delayed(Duration.zero);
      expect(calls, isEmpty);
    },
  );

  test(
    'an opaque decode of declared alpha fails before JPEG and Original recovers',
    () async {
      final calls = _observe();
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      for (final name in ['grid-alpha', 'partial-alpha']) {
        final photo = File('$_fixtures/$name.heic').absolute;
        final original = await photo.readAsBytes();
        final draft = await ImageCompressor.prepareForEditing(
          photo.path,
          root,
          _optIn,
        );
        expect(draft!.image, isNull);
        final retry = await ImageCompressor.compressToUploadDir(
          draft.source.path,
          root,
          _original,
          reuseSourceInPlace: true,
        );
        expect(await File(retry!.path).readAsBytes(), original);
        expect(await photo.readAsBytes(), original);
      }
      await Future<void>.delayed(Duration.zero);
      expect(calls, ['decode', 'decode']);
    },
  );

  test(
    'uncertain HEIF alpha blocks preparation, retries and editor export',
    () async {
      final calls = _observe(real: linux);
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      final dir = Directory('${root.path}/draft');
      final grid = await File('$_fixtures/grid-alpha.heic').readAsBytes();
      const type = 'urn:mpeg:hevc:2015:auxid:1';
      final start = String.fromCharCodes(grid).indexOf(type);
      final digit = start + type.length - 1;
      for (final bytes in [
        Uint8List.fromList(grid)..fillRange(start, digit + 1, 0),
        Uint8List.fromList(grid)..[digit] = 0,
        Uint8List.fromList(grid)..[digit + 1] = 0x58,
      ]) {
        final file = await File('${root.path}/photo.heic').writeAsBytes(bytes);
        for (final config in [_balanced, _optIn]) {
          final failed = await ImageCompressor.prepareForEditing(
            file.path,
            dir,
            config,
          );
          expect(failed!.image, isNull);
          final source = failed.source.path;
          expect(await File(source).readAsBytes(), bytes);
          expect(
            await ImageCompressor.compressToUploadDir(
              source,
              dir,
              config,
              reuseSourceInPlace: true,
            ),
            isNull,
          );
          await expectLater(
            ImageEditRenderer.decode(source),
            throwsFormatException,
          );
          final edited = await ImageEditRenderer.prepareDraft(
            source,
            dir,
            config,
            const ImageEditDocument(quarterTurns: 1),
            reuseSourceInPlace: true,
          );
          expect(edited!.image, isNull);
          final original = await ImageCompressor.compressToUploadDir(
            source,
            dir,
            _original,
            reuseSourceInPlace: true,
          );
          expect(original!.path, source);
          expect(await File(original.path).readAsBytes(), bytes);
        }
        expect(await file.readAsBytes(), bytes);
      }
      expect(
        dir.listSync().every((file) => file.path.endsWith('.heic')),
        isTrue,
      );
      expect(calls, isEmpty);
    },
  );

  test(
    'invalid or conflicting auxiliary declarations never establish opacity',
    () async {
      final calls = _observe();
      final grid = await File('$_fixtures/grid-alpha.heic').readAsBytes();
      final marker = String.fromCharCodes(grid).indexOf('auxC');
      final end = grid.indexOf(0, marker + 8);
      final invalid = grid.sublist(marker - 4, end + 1)..[12] = 0;
      for (final bytes in [
        Uint8List.fromList(grid)..[marker + 3] = 0, // orphaned auxl
        Uint8List.fromList(grid)..[marker + 4] = 1, // unsupported version
        Uint8List.fromList(grid)
          ..[marker - 1] = grid[marker - 1] - 1, // NUL outside the box
        Uint8List.fromList(grid)..[marker - 4] = 1, // extends past the file
        Uint8List.fromList(grid)..[end - 1] = 0x39, // unknown type
        // A valid declaration cannot mask a later invalid item or track.
        Uint8List.fromList([...grid, ...invalid]),
        Uint8List.fromList([...grid, ...invalid])
          ..[end - 1] = 0x32, // depth then empty
        Uint8List.fromList([...grid, ...invalid])
          ..setRange(grid.length + 4, grid.length + 8, 'auxi'.codeUnits),
      ]) {
        for (final config in [_balanced, _optIn]) {
          await expectLater(
            ImageCompressor.compressBytes(bytes, config),
            throwsFormatException,
          );
        }
      }
      await Future<void>.delayed(Duration.zero);
      expect(calls, isEmpty);
    },
  );

  test(
    'depth maps and marker bytes in media do not block opaque photos',
    () async {
      final calls = _observe();
      final photo = await File('$_fixtures/pair.heic').readAsBytes();
      final media = String.fromCharCodes(photo).indexOf('mdat') + 4;
      photo.setRange(media, media + 4, 'auxC'.codeUnits);
      final depth = 'urn:mpeg:mpegB:cicp:systems:auxiliary:depth\x00'.codeUnits;
      final header = ByteData(20)
        ..setUint32(0, 1)
        ..setUint64(8, 20 + depth.length);
      final aux = header.buffer.asUint8List()..setRange(4, 8, 'auxC'.codeUnits);
      final bytes = Uint8List.fromList([...photo, ...aux, ...depth]);
      expect(await ImageCompressor.compressBytes(bytes, _balanced), isNotNull);
      await Future<void>.delayed(Duration.zero);
      expect(calls, ['decode', 'encode 85 1568']);
    },
  );

  test('Linux sequence opt-in compresses only the blue first frame', () async {
    final calls = _observe(real: true);
    final bytes = await File('$_fixtures/sequence.heics').readAsBytes();
    final jpeg = await ImageCompressor.compressBytes(bytes, _optIn);
    final image = img.decodeJpg(jpeg!)!;
    expect((image.width, image.height), (96, 96));
    expect(image.getPixel(40, 40).b, greaterThan(220));
    expect(calls, ['decode', 'encode 85 1568']);
  }, skip: !linux);

  test(
    'platform alpha is composited correctly or the draft remains recoverable',
    () async {
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      for (final name in ['grid-alpha', 'partial-alpha']) {
        final photo = File('$_fixtures/$name.heic').absolute;
        final draft = await ImageCompressor.prepareForEditing(
          photo.path,
          root,
          _optIn,
        );
        expect(
          await File(draft!.source.path).readAsBytes(),
          await photo.readAsBytes(),
        );
        if (draft.image == null) {
          expect(
            Platform.isMacOS,
            isTrue,
            reason: 'libheif must preserve alpha',
          );
          final recovered = await ImageCompressor.compressToUploadDir(
            draft.source.path,
            root,
            _original,
            reuseSourceInPlace: true,
          );
          expect(
            await File(recovered!.path).readAsBytes(),
            await photo.readAsBytes(),
          );
          continue;
        }
        final image = img.decodeJpg(
          await File(draft.image!.path).readAsBytes(),
        )!;
        if (name == 'grid-alpha') {
          expect((image.width, image.height), (192, 96));
          expect(image.getPixel(40, 40).r, lessThan(40));
          expect(image.getPixel(40, 40).b, greaterThan(200));
          final transparent = image.getPixel(150, 40);
          expect(
            [transparent.r, transparent.g, transparent.b],
            [255, 255, 255],
          );
        } else {
          final pixel = image.getPixel(0, 0);
          expect(pixel.r, closeTo(202, 3));
          expect(pixel.g, closeTo(177, 3));
          expect(pixel.b, closeTo(152, 3));
        }
      }
    },
    skip: !linux && !Platform.isMacOS,
  );

  test(
    'editing transparent HEIF without opt-in preserves alpha as PNG',
    () async {
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      final result = await ImageEditRenderer.prepareDraft(
        '$_fixtures/partial-alpha.heic',
        root,
        _balanced,
        const ImageEditDocument(quarterTurns: 1),
      );
      expect(result!.image!.path, endsWith('.png'));
      final png = img.decodePng(await File(result.image!.path).readAsBytes())!;
      expect(png.getPixel(0, 0).a, 128);
    },
    skip: !linux,
  );

  test(
    'Linux decoder preserves orientation, crop and alpha of the primary still',
    () async {
      Future<img.Image> jpeg(String name, ImageCompressConfig config) async =>
          img.decodeJpg(
            (await ImageCompressor.compressBytes(
              await File('$_fixtures/$name.heic').readAsBytes(),
              config,
            ))!,
          )!;

      final rotated = await jpeg('rotated', _balanced);
      expect((rotated.width, rotated.height), (96, 192));
      final top = rotated.getPixel(45, 40);
      final bottom = rotated.getPixel(45, 155);
      expect(top.b, greaterThan(200));
      expect(top.r, lessThan(40));
      expect(bottom.r, greaterThan(200));
      expect(bottom.g, greaterThan(200));
      expect(bottom.b, lessThan(40));

      final cropped = await jpeg('odd', _balanced);
      expect((cropped.width, cropped.height), (175, 89));
      expect(cropped.getPixel(40, 40).b, greaterThan(200));
      expect(cropped.getPixel(160, 40).r, greaterThan(200));

      final resized = await jpeg(
        'resize-alpha',
        SettingsProvider.configFor(
          ImageUploadQuality.saver,
          includeTransparent: true,
        ),
      );
      expect((resized.width, resized.height), (1024, 8));
      final sample = resized.getPixel(512, 4);
      expect([sample.r, sample.g, sample.b], [255, 255, 255]);
    },
    skip: !linux,
  );

  test(
    'Linux editor keeps partially transparent pixels in straight RGBA',
    () async {
      final image = await ImageEditRenderer.decode(
        '$_fixtures/partial-alpha.heic',
      );
      addTearDown(image.dispose);
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      ))!;
      expect(bytes.getUint8(0), closeTo(150, 2));
      expect(bytes.getUint8(1), closeTo(100, 2));
      expect(bytes.getUint8(2), closeTo(50, 2));
      expect(bytes.getUint8(3), 128);
    },
    skip: !linux,
  );

  for (final name in ['pair', 'grid']) {
    test('Opaque $name HEIC becomes a larger JPEG with both halves', () async {
      final bytes = await File('$_fixtures/$name.heic').readAsBytes();
      expect(bytes.length, lessThan(ImageCompressor.kMinBytesToCompress));
      final jpeg = await ImageCompressor.compressBytes(bytes, _balanced);
      expect(jpeg!.length, greaterThan(bytes.length));
      expect(jpeg.take(3), [255, 216, 255]);
      _colors(img.decodeJpg(jpeg)!);
    }, skip: !linux && !Platform.isMacOS);
  }

  test(
    'Linux edited grid uses the original baseline and selected dimensions',
    () async {
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      final calls = _observe(real: true);
      final photo = File('$_fixtures/grid.heic').absolute;
      final result = await ImageEditRenderer.prepareDraft(
        photo.path,
        root,
        const ImageCompressConfig(
          enabled: true,
          quality: 71,
          maxLongEdge: 64,
          includeTransparent: false,
        ),
        const ImageEditDocument(quarterTurns: 1),
      );
      expect(
        await File(result!.source.path).readAsBytes(),
        await photo.readAsBytes(),
      );
      final image = img.decodeJpg(
        await File(result.image!.path).readAsBytes(),
      )!;
      expect((image.width, image.height), (32, 64));
      expect(calls, ['encode 71 64']);
    },
    skip: !linux,
  );

  test(
    'Claude blocks new HEIC before dispatch but replays older images by content',
    () async {
      final root = await Directory.systemTemp.createTemp();
      addTearDown(() => root.delete(recursive: true));
      final heic = await File('$_fixtures/miaf.heic.jpg').readAsBytes();
      final jpeg = img.encodeJpg(_pattern());
      final photo = await File('${root.path}/legacy.jpg').writeAsBytes(heic);
      final pickerOutput = await File(
        '${root.path}/picker.heic',
      ).writeAsBytes(jpeg);
      final user = ChatMessage(
        role: 'user',
        conversationId: 'claude-test',
        parts: [
          ImagePart(uri: photo.path, mime: 'image/jpeg'),
          ImagePart(uri: pickerOutput.path, mime: 'image/heic'),
        ],
      );
      final previous = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = previous);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final requests = <Map<String, dynamic>>[];
      server.listen((request) async {
        requests.add(jsonDecode(await utf8.decoder.bind(request).join()));
        request.response.write(
          '{"id":"local","content":[{"type":"text","text":"ok"}],'
          '"usage":{"input_tokens":1,"output_tokens":1}}',
        );
        await request.response.close();
      });
      final config = ProviderConfig(
        id: 'claude',
        name: 'Claude loopback',
        enabled: true,
        apiKey: 'fixture',
        baseUrl: 'http://127.0.0.1:${server.port}/v1',
        providerType: ProviderKind.claude,
        modelOverrides: const {
          'm': {
            'input': ['text', 'image'],
          },
        },
      );
      final pair = File('$_fixtures/pair.heic').absolute;
      for (final withContext in [false, true]) {
        for (final prompt in ['describe', '']) {
          final messages = <Map<String, dynamic>>[
            {'role': 'user', 'content': prompt, imageContextOwnerKey: user.id},
          ];
          final context = withContext
              ? RequestImageContext(
                  settings: const ImageContextSettings(),
                  images: RequestImageContext.collect([user]),
                  latestUserId: user.id,
                )
              : null;
          final paths = [pair.path];
          final prepared = await context?.prepareMessages(
            messages,
            paths,
            parseMarkdownImages: false,
            allowRemoteImages: false,
          );
          var dispatched = false;
          final before = requests.length;
          await expectLater(
            ChatApiService.sendMessageStream(
              config: config,
              modelId: 'm',
              messages: messages,
              stream: false,
              imageContext: context,
              userImagePaths: prepared ?? paths,
              onRequestDispatched: () => dispatched = true,
            ).drain<void>(),
            throwsA(
              isA<AttachmentReadError>().having(
                (e) => e.problem,
                'reason',
                AttachmentProblem.claudeHeif,
              ),
            ),
          );
          expect(dispatched, isFalse);
          expect(requests, hasLength(before));
        }
        final refs = <Map<String, dynamic>>[
          {
            'role': 'user',
            'content': 'describe',
            imageContextOwnerKey: user.id,
            multimodalInternalMediaPathsKey: [
              {'uri': photo.path, 'mime': 'image/jpeg'},
            ],
          },
        ];
        final images = RequestImageContext.collect([user]);
        final excluded = withContext
            ? RequestImageContext(
                settings: ImageContextSettings(
                  excluded: {images.first.exclusionKey},
                ),
                images: images,
                latestUserId: user.id,
              )
            : null;
        await excluded?.prepareMessages(
          refs,
          [],
          parseMarkdownImages: false,
          allowRemoteImages: false,
        );
        final send = ChatApiService.sendMessageStream(
          config: config,
          modelId: 'm',
          messages: refs,
          imageContext: excluded,
          stream: false,
        ).drain<void>();
        if (excluded == null) {
          await expectLater(send, throwsA(isA<AttachmentReadError>()));
        } else {
          await send;
          expect(excluded.lastRequestImageCount, 0);
          expect(
            jsonEncode(requests.last),
            isNot(contains(base64Encode(heic))),
          );
        }
        // A previous HEIC must not block a follow-up. A JPEG with a
        // misleading HEIC filename must still be included.
        final messages = <Map<String, dynamic>>[
          {
            'role': 'user',
            'content': 'describe',
            imageContextOwnerKey: user.id,
            multimodalInternalMediaPathsKey: [
              {'uri': photo.path, 'mime': 'image/jpeg'},
              {'uri': pickerOutput.path, 'mime': 'image/heic'},
            ],
          },
          {'role': 'assistant', 'content': 'ok'},
          {'role': 'user', 'content': 'continue', imageContextOwnerKey: 'next'},
        ];
        final imageContext = withContext
            ? RequestImageContext(
                settings: const ImageContextSettings(),
                images: RequestImageContext.collect([user]),
                latestUserId: 'next',
              )
            : null;
        await imageContext?.prepareMessages(
          messages,
          [],
          parseMarkdownImages: false,
          allowRemoteImages: false,
        );
        await ChatApiService.sendMessageStream(
          config: config,
          modelId: 'm',
          messages: messages,
          stream: false,
          imageContext: imageContext,
        ).drain<void>();
        final content = requests.last['messages'].first['content'] as List;
        final image = content.where((p) => p['type'] == 'image').single;
        expect(image['source']['media_type'], 'image/jpeg');
        expect(base64Decode(image['source']['data']), jpeg);
        expect(imageContext?.lastRequestImageCount, withContext ? 1 : null);
      }
      expect(requests, hasLength(3));
      expect(await photo.readAsBytes(), heic);
      expect(await pickerOutput.readAsBytes(), jpeg);
    },
  );

  for (final format in ['heic', 'heif', 'miaf']) {
    final originalMime = format == 'heif' ? 'image/heif' : 'image/heic';
    for (final enabled in [false, true]) {
      test(
        '$format compression=$enabled publishes one stable attachment across reopen, replay and provider changes',
        () async {
          final calls = _observe(real: linux);
          final previous = HttpOverrides.current;
          HttpOverrides.global = null;
          addTearDown(() => HttpOverrides.global = previous);
          final fixture = await StorageImagesFixture.create();
          addTearDown(fixture.dispose);
          final databaseFile = File('${fixture.root.path}/history.db');
          ChatDatabaseRepository open() =>
              ChatDatabaseRepository(AppDatabase(NativeDatabase(databaseFile)));
          var repo = open();
          addTearDown(() => repo.close());
          final drafts = repo.composerDrafts;
          await drafts.initialize();
          final conversation = Conversation(title: 'HEIF');
          final id = conversation.id;
          await drafts.load(id);
          final name = format == 'miaf' ? 'miaf.heic.jpg' : 'grid.heic';
          final original = await File('$_fixtures/$name').readAsBytes();
          // Keep the entire grid payload and advertise only generic still brands.
          if (format == 'heif') {
            original.setRange(8, 12, 'mif1'.codeUnits);
            original.setRange(20, 24, 'miaf'.codeUnits);
          }
          final photo = await fixture.file(
            format == 'miaf' ? 'camera/photo.jpg' : 'camera/photo.png',
            original,
          );
          final draft = (await ImageEditRenderer.prepareDraft(
            photo.path,
            await drafts.directoryFor(id),
            enabled ? _balanced : _original,
            const ImageEditDocument(),
          ))!;
          final preview = await File(draft.image!.path).readAsBytes();
          expect(await File(draft.source.path).readAsBytes(), original);
          final mime = enabled ? 'image/jpeg' : originalMime;
          expect(sniffMimeFromBytes(preview), mime);
          if (enabled) {
            expect(preview.take(3), [255, 216, 255]);
            if (linux) _colors(img.decodeJpg(preview)!);
          } else {
            expect(preview, original);
          }
          final input = ComposerDraftInput(
            text: 'describe',
            images: [
              DraftImage(
                path: draft.image!.path,
                sourcePath: draft.source.path,
              ),
            ],
          );
          drafts.setInput(id, input);
          final submission = await drafts.beginSubmission(id, input);
          final published = await drafts.prepareSubmissionInput(
            input.toInput(submission: submission),
          );
          final parts =
              await MessageGenerationService.buildPersistedUserMessageParts(
                published,
                assistant: null,
              );
          final user = ChatMessage(
            id: submission.id,
            role: 'user',
            conversationId: id,
            parts: parts,
          );
          final reply = ChatMessage(
            role: 'assistant',
            conversationId: id,
            isStreaming: true,
            content: '',
          );
          await repo.beginSendGeneration(
            conversation: conversation,
            userMessage: user,
            assistantMessage: reply,
            runId: 'first',
            draftSubmission: submission,
          );
          await drafts.finishSubmission(submission);
          if (enabled) expect(await File(draft.source.path).exists(), isFalse);
          final managed = File(published.imagePaths.single);
          expect(
            managed.parent.path,
            (await AppDirectories.getUploadDirectory()).path,
          );
          expect(
            managed.path,
            endsWith(enabled ? '.jpg' : '.${originalMime.split('/').last}'),
          );
          expect(await managed.readAsBytes(), preview);

          final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
          addTearDown(() => server.close(force: true));
          final posts = <String>[];
          server.listen((request) async {
            posts.add(await utf8.decoder.bind(request).join());
            request.response.write(
              '{"choices":[{"message":{"content":"ok"},"finish_reason":"stop"}]}',
            );
            await request.response.close();
          });
          Future<void> send(String provider, {bool exclude = false}) async {
            final saved = (await repo.getMessage(user.id))!;
            final part = saved.parts.whereType<ImagePart>().single;
            expect(part.mime, mime);
            expect(SandboxPathResolver.resolveForIo(part.uri), managed.path);
            final images = RequestImageContext.collect([saved]);
            final context = RequestImageContext(
              images: images,
              latestUserId: user.id,
              settings: ImageContextSettings(
                excluded: {if (exclude) images.single.exclusionKey},
              ),
            );
            final messages = <Map<String, dynamic>>[
              {
                'role': 'user',
                'content': 'describe',
                imageContextOwnerKey: user.id,
                multimodalInternalMediaPathsKey: [
                  {'uri': part.uri, 'mime': part.mime},
                ],
              },
            ];
            final paths = await context.prepareMessages(
              messages,
              [part.uri],
              parseMarkdownImages: false,
              allowRemoteImages: false,
            );
            final cfg = ProviderConfig(
              id: provider,
              enabled: true,
              name: provider,
              apiKey: '',
              baseUrl: 'http://127.0.0.1:${server.port}/v1',
              providerType: ProviderKind.openai,
              modelOverrides: const {
                'm': {
                  'input': ['text', 'image'],
                },
              },
            );
            await ChatApiService.sendMessageStream(
              config: cfg,
              modelId: 'm',
              messages: messages,
              stream: false,
              userImagePaths: paths,
              imageContext: context,
            ).drain<void>();
            expect(context.lastRequestImageCount, exclude ? 0 : 1);
            if (exclude) {
              expect(posts.last, isNot(contains('data:image/')));
            } else {
              final content =
                  jsonDecode(posts.last)['messages'].last['content'] as List;
              final url = UriData.parse(
                content.singleWhere(
                      (p) => p['type'] == 'image_url',
                    )['image_url']['url']
                    as String,
              );
              expect(url.mimeType, mime);
              expect(
                sha256.convert(url.contentAsBytes()),
                sha256.convert(await managed.readAsBytes()),
              );
              expect(url.contentAsBytes(), preview);
            }
          }

          await send('first');
          await repo.close();
          repo = open();
          await send('first');
          await repo.beginRegeneration(
            conversation: (await repo.getConversation(id))!,
            assistantMessage: reply.copyWith(
              id: 'next',
              groupId: reply.id,
              version: 1,
            ),
            runId: 'regen',
            truncateFuture: false,
          );
          await send('first');
          await send('second');
          await send('second', exclude: true);
          expect(posts, hasLength(5));
          expect(calls, enabled ? ['decode', 'encode 85 1568'] : isEmpty);
          expect(await photo.readAsBytes(), original);
          expect(await managed.readAsBytes(), preview);
        },
      );
    }
  }
}
