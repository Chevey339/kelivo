import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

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
import 'package:Kelivo/core/utils/multimodal_input_utils.dart';
import 'package:Kelivo/features/chat/utils/image_edit_renderer.dart';
import 'package:Kelivo/features/home/services/message_generation_service.dart';
import 'package:Kelivo/utils/app_directories.dart';
import 'package:Kelivo/utils/heif_codec.dart';
import 'package:Kelivo/utils/image_compressor.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';

import '../support/storage_images_test_fixture.dart';

const _fixtures = 'test/fixtures/images';
const _linux = bool.fromEnvironment('TEST_HEIF_FFMPEG');
final _original = SettingsProvider.configFor(ImageUploadQuality.original);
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
// CI without FFmpeg substitutes only the decoded pixels.
class _CountingCodec extends HeifCodec {
  const _CountingCodec(this.events, {required this.real});
  final SendPort events;
  final bool real;

  @override
  Future<Uint8List> convert(
    Uint8List bytes,
    String? path,
    int quality,
    int maxLongEdge,
  ) {
    events.send('decode');
    if (real) return super.convert(bytes, path, quality, maxLongEdge);
    return compress(
      (width: 16, height: 8, rgba: _pattern().getBytes()),
      quality,
      maxLongEdge,
    );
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
      for (final bytes in [
        _ftyp('heic', []),
        _ftyp('msf1', ['mif1']),
        Uint8List(5),
      ]) {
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

  for (final name in ['pair', 'grid']) {
    test('Linux $name HEIC becomes a larger JPEG with both halves', () async {
      final bytes = await File('$_fixtures/$name.heic').readAsBytes();
      expect(bytes.length, lessThan(ImageCompressor.kMinBytesToCompress));
      final jpeg = await ImageCompressor.compressBytes(bytes, _balanced);
      expect(jpeg!.length, greaterThan(bytes.length));
      expect(jpeg.take(3), [255, 216, 255]);
      _colors(img.decodeJpg(jpeg)!);
    }, skip: !linux);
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

  for (final generic in [false, true]) {
    final originalMime = generic ? 'image/heif' : 'image/heic';
    for (final enabled in [false, true]) {
      test(
        '$originalMime compression=$enabled publishes one stable attachment across reopen, replay and provider changes',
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
          final original = await File('$_fixtures/grid.heic').readAsBytes();
          // Keep the entire grid payload and advertise only generic still brands.
          if (generic) {
            original.setRange(8, 12, 'mif1'.codeUnits);
            original.setRange(20, 24, 'miaf'.codeUnits);
          }
          final photo = await fixture.file('camera/photo.png', original);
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
          final managed = File(published.imagePaths.single);
          expect(
            managed.parent.path,
            (await AppDirectories.getUploadDirectory()).path,
          );
          expect(
            managed.path,
            endsWith(
              enabled
                  ? '.jpg'
                  : generic
                  ? '.heif'
                  : '.heic',
            ),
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
                multimodalInternalMediaPathsKey: [part.uri],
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
