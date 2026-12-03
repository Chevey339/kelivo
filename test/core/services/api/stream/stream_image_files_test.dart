import 'package:Kelivo/core/services/storage/storage_usage_service.dart';
import 'package:Kelivo/utils/inline_image_file.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/chat_api_service.dart';
import 'package:Kelivo/core/services/api/providers/openai/responses_decoder.dart';
import 'package:Kelivo/core/services/api/providers/openai/chat_completions_decoder.dart';
import 'package:Kelivo/core/services/api/stream/sse_event.dart';
import 'package:Kelivo/utils/app_directories.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/services/api/providers/openai/responses_history.dart';
import 'package:Kelivo/core/services/api/providers/openai/responses_image_payload.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk_handler.dart';
import 'package:Kelivo/core/services/api/stream/stream_image_files.dart';
import 'package:Kelivo/utils/markdown_media_sanitizer.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import '../../../../support/claude_test_api.dart' show FakePathProviderPlatform;

class _LocalHttp extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late PathProviderPlatform original;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('inline-chat-image-test-');
    original = PathProviderPlatform.instance;
    PathProviderPlatform.instance = FakePathProviderPlatform(root.path);
    SandboxPathResolver.debugSetDirs(docsDir: root.path, supportDir: root.path);
  });
  tearDown(() async {
    PathProviderPlatform.instance = original;
    SandboxPathResolver.debugSetDirs();
    await root.delete(recursive: true);
  });

  test(
    'snapshots, fragments and reopened checkpoints only hold file references',
    () async {
      final bytes = Uint8List.fromList(
        List<int>.generate(1024 * 1024, (i) => i % 256),
      );
      final data = base64Encode(bytes);
      final snapshots = <String>[];
      final handler = StreamChunkHandler();
      final repository = ChatDatabaseRepository.open(
        file: File('${root.path}/probe.sqlite'),
      );
      addTearDown(repository.close);
      await repository.ensureReady();
      final reply = ChatMessage(
        id: 'reply',
        role: 'assistant',
        conversationId: 'chat',
        isStreaming: true,
      );
      await repository.putMigrationBatch(
        conversations: [
          Conversation(
            id: 'chat',
            title: 'Images',
            messageIds: const ['reply'],
          ),
        ],
        messages: [(message: reply, messageOrder: 0)],
        toolEventsByMessageId: const {},
        geminiSignaturesByMessageId: const {},
      );
      final events = <StreamChunk>[
        const ImageStart(id: 'i'),
        const ImageSnapshot(id: 'i', data: 'data:image/png;base64,YQ=='),
        ImageSnapshot(id: 'i', data: data.substring(0, 65537)),
        ImageDelta(id: 'i', data: data.substring(65537)),
        const TextDelta(id: 't', text: 'caption'),
        const ImageEnd('i'),
      ];
      await for (final chunk in materializeChatImages(
        Stream.fromIterable(events),
      )) {
        handler.handle(chunk);
        if (chunk case ImageSnapshot(:final data)) {
          expect(data, startsWith('kelivo-file:///images/img_'));
          snapshots.add(data);
          await repository.updateStreamingCheckpoint(
            reply.copyWith(parts: handler.parts),
            [],
          );
          final stored = await repository.getMessage('reply');
          expect(stored!.parts.whereType<ImagePart>().single.uri, data);
        }
      }
      expect(snapshots, hasLength(2));
      expect(
        await File(SandboxPathResolver.fix(snapshots.first)).readAsString(),
        'a',
      );
      expect(
        await File(SandboxPathResolver.fix(snapshots.last)).readAsBytes(),
        bytes,
      );
      expect(handler.parts.whereType<TextPart>().single.text, 'caption');
      await repository.resetStaleStreamingState();
      expect(
        (await repository.getMessage(
          'reply',
        ))!.parts.whereType<ImagePart>().single.uri,
        snapshots.last,
      );
    },
  );

  test(
    'remote replacements, interleaved IDs and repeated content retain their identities',
    () async {
      final handler = StreamChunkHandler();
      final events = <StreamChunk>[
        const ImageStart(id: 'a'),
        const ImageStart(id: 'b'),
        const ImageDelta(id: 'a', data: 'YW'),
        const ImageSnapshot(id: 'b', data: 'YWJj'),
        const ImageDelta(id: 'a', data: 'Jj'),
        const ImageEnd('a'),
        const ImageSnapshot(id: 'b', data: 'https://example.org/image.png'),
        const ImageEnd('b'),
      ];
      await for (final event in materializeChatImages(
        Stream.fromIterable(events),
      )) {
        handler.handle(event);
      }
      final images = handler.parts.whereType<ImagePart>().toList();
      expect(
        images.singleWhere((p) => p.id == 'b').uri,
        'https://example.org/image.png',
      );
      final local = images.singleWhere((p) => p.id == 'a').uri;
      expect(await File(SandboxPathResolver.fix(local)).readAsString(), 'abc');
      expect(
        await MarkdownMediaSanitizer.replaceInlineBase64Images(
          'x ![alt](data:image/png;base64,YWJj) y',
        ),
        'x ![alt]($local) y',
      );
      expect(await Directory('${root.path}/images').list().length, 1);
    },
  );

  test(
    'Markdown image headers and large bodies can split across text deltas',
    () async {
      final bytes = Uint8List.fromList(
        List<int>.generate(1024 * 1024 + 1, (i) => i % 251),
      );
      final encoded = base64Encode(bytes);
      const header = 'before ![a](data:image/png;base64,';
      final events = <StreamChunk>[
        for (var i = 0; i < header.length; i++)
          TextDelta(id: 'a', text: header[i]),
        TextDelta(id: 'a', text: encoded.substring(0, 65535)),
        const TextStart('other'),
        TextDelta(id: 'a', text: encoded.substring(65535)),
        const TextDelta(
          id: 'a',
          text: ') after ![b](https://example.org/t.png)!',
        ),
        const Finish(),
      ];
      final handler = StreamChunkHandler();
      await for (final chunk in materializeChatImages(
        Stream.fromIterable(events),
      )) {
        if (chunk is TextDelta) {
          expect(chunk.text.length, lessThan(256));
        }
        handler.handle(chunk);
      }
      final file = await Directory('${root.path}/images').list().single as File;
      final uri = SandboxPathResolver.canonicalize(file.path);
      expect(
        handler.parts.whereType<TextPart>().map((part) => part.text).join(),
        'before ![a]($uri) after ![b](https://example.org/t.png)!',
      );
      expect(await file.readAsBytes(), bytes);
    },
  );

  test(
    'ordinary split punctuation and short malformed Markdown round-trip',
    () async {
      final events = <StreamChunk>[
        const TextDelta(id: 'a', text: 'Hello!'),
        const TextEnd('a'),
        const TextDelta(id: 'b', text: '![x](data:image/png;base64,broken?)'),
        const TextDelta(id: 'b', text: ' ![partial](data:image/png;base64,abc'),
        const Finish(),
      ];
      final output = (await materializeChatImages(
        Stream.fromIterable(events),
      ).toList()).whereType<TextDelta>().map((c) => c.text).join();
      expect(
        output,
        'Hello!![x](data:image/png;base64,broken?) ![partial](data:image/png;base64,abc',
      );
    },
  );

  test(
    'native Responses history keeps hosted calls and replays the original image shape',
    () async {
      final bytes = Uint8List.fromList(
        List<int>.generate(128 * 1024, (i) => i % 256),
      );
      final encoded = base64Encode(bytes);
      const scope = (
        providerId: 'p',
        baseUrl: 'https://example.org',
        modelId: 'test',
      );
      final original = [
        {
          'id': 'i-1',
          'type': 'image_generation_call',
          'result': encoded,
          'output_format': 'png',
        },
        {
          'id': 'i-2',
          'type': 'openrouter:image_generation',
          'imageB64': {'url': 'data:image/png;base64,$encoded'},
        },
        {
          'id': 'i-3',
          'type': 'openrouter:image_generation',
          'imageUrl': 'https://example.org/out.png',
        },
      ];
      final artifact = await ResponsesTurnRecorder(
        scope,
      ).recordNativeOutput(original, []);
      expect(artifact.payload.length, lessThan(1024));
      expect(await Directory('${root.path}/images').list().length, 1);
      final history = buildResponsesHistory(
        payload: artifact.payload,
        scope: scope,
        toolEvents: [],
        content: '',
      )!;
      final replayed = [
        for (final m in history)
          await expandResponsesImageFields(responsesInputItem(m)),
      ];
      expect(replayed, original);
      final storedImage =
          await Directory('${root.path}/images').list().single as File;
      await storedImage.writeAsString('replacement');
      final replaced = await expandResponsesImageFields(
        responsesInputItem(history.first),
      );
      expect(replaced.containsKey('result'), isFalse);
      await Directory('${root.path}/images').delete(recursive: true);
      final missing = await expandResponsesImageFields(
        responsesInputItem(history.first),
      );
      expect(missing, {
        'id': 'i-1',
        'type': 'image_generation_call',
        'output_format': 'png',
      });
    },
  );

  test(
    'long alt text, split Markdown titles, and a broken image retain the rest of the reply',
    () async {
      final alt = 'cat!' * 700;
      final bytes = List<int>.filled(120000, 70);
      final data = base64Encode(bytes);
      final chunks = <StreamChunk>[
        const TextDelta(id: 't', text: '!['),
        TextDelta(id: 't', text: alt),
        const TextDelta(id: 't', text: '](data:image/png;base64,'),
        TextDelta(id: 't', text: data),
        const TextDelta(id: 't', text: ' "full size") after '),
        TextDelta(
          id: 't',
          text: '![bad](data:image/png;base64,$data?bad) done',
        ),
      ];
      final result = StreamChunkHandler.collect(
        await materializeChatImages(Stream.fromIterable(chunks)).toList(),
      );
      final file = await Directory('${root.path}/images').list().single as File;
      final uri = SandboxPathResolver.canonicalize(file.path);
      expect(
        result.parts.whereType<TextPart>().single.text,
        '![$alt]($uri "full size") after ![bad](data:,?bad) done',
      );
      expect(await file.readAsBytes(), bytes);
      expect(
        await MarkdownMediaSanitizer.replaceInlineBase64Images(
          '![$alt](data:image/png;base64,$data "full size")',
        ),
        '![$alt]($uri "full size")',
      );
    },
  );

  test('interleaved series can split the opener and the data header', () async {
    final body = base64Encode(List<int>.filled(100000, 81));
    final chunks = [
      const TextDelta(id: 'a', text: '!'),
      const TextDelta(id: 'b', text: 'other'),
      const TextDelta(id: 'a', text: '[cat](data:im'),
      const ToolCallStart(id: 'tool', toolName: 'search'),
      TextDelta(id: 'a', text: 'age/png;base64,$body)'),
      const Finish(),
    ];
    final normalized = await materializeChatImages(
      Stream.fromIterable(chunks),
    ).toList();
    expect(
      normalized.whereType<TextDelta>().every((c) => c.text.length < 256),
      isTrue,
    );
    final message = StreamChunkHandler.collect(normalized);
    expect(
      message.parts.whereType<TextPart>().first.text,
      startsWith('![cat](kelivo-file:///images/'),
    );
    expect(message.parts.whereType<TextPart>().last.text, 'other');
    final broken = '![x](data:image/png;base64,$body?invalid) tail';
    final visible = StreamChunkHandler.collect(
      await materializeChatImages(
        Stream.value(TextDelta(id: 't', text: broken)),
      ).toList(),
    ).parts.whereType<TextPart>().single.text;
    final artifact =
        await ResponsesTurnRecorder((
          providerId: 'p',
          baseUrl: 'http://local',
          modelId: 'm',
        )).recordNativeOutput([
          {'type': 'message', 'content': broken},
        ], []);
    expect(artifact.payload.length, lessThan(400));
    expect(
      jsonDecode(artifact.payload)['rounds'][0]['output'][0]['content'],
      visible,
    );
  });

  test(
    'Responses compact each completed native item before the next event and round-trip annotated Markdown',
    () async {
      final decoder = ResponsesStreamDecoder();
      final data = base64Encode(List<int>.filled(256 * 1024, 37));
      final text = 'caption ![cat](data:image/png;base64,$data "full size")';
      final items = [
        {
          'type': 'openrouter:image_generation',
          'imageUrl': 'https://example.org/preview',
          'imageB64': data,
          'outputFormat': 'webp',
        },
        {
          'type': 'message',
          'content': [
            {'type': 'output_text', 'text': text, 'annotations': []},
          ],
        },
      ];
      for (var i = 0; i < items.length; i++) {
        await decoder.acceptForReplay(
          SseEvent(
            data: jsonEncode({
              'type': 'response.output_item.done',
              'output_index': i,
              'item': items[i],
            }),
          ),
        );
        expect(jsonEncode(decoder.outputItems).length, lessThan(1600));
      }
      await decoder.acceptForReplay(
        SseEvent(
          data: jsonEncode({
            'type': 'response.completed',
            'response': {'output': items},
          }),
        ),
      );
      final visible = await MarkdownMediaSanitizer.replaceInlineBase64Images(
        text,
      );
      const scope = (
        providerId: 'p',
        baseUrl: 'https://example.org',
        modelId: 'm',
      );
      final artifact = ResponsesTurnRecorder(
        scope,
      ).record(decoder.outputItems, []);
      expect(artifact.payload.length, lessThan(2200));
      expect(
        (jsonDecode(artifact.payload)['imageFiles'] as List).where(
          (name) => name.endsWith('.webp'),
        ),
        hasLength(1),
      );
      final history = buildResponsesHistory(
        payload: artifact.payload,
        scope: scope,
        toolEvents: [],
        content: visible,
      )!;
      expect([
        for (final entry in history)
          await expandResponsesImageFields(responsesInputItem(entry)),
      ], items);
    },
  );

  test(
    'repeated input repairs a replaced or truncated content-addressed image',
    () async {
      final image = await AppDirectories.storeInlineImage(
        Stream.value('YWJj'),
        'image/png',
      );
      for (final invalid in ['xyz', 'a']) {
        await image.file.writeAsString(invalid);
        final repaired = await AppDirectories.storeInlineImage(
          Stream.value('YWJj'),
          'image/png',
        );
        expect(repaired.uri, image.uri);
        expect(await repaired.file.readAsString(), 'abc');
      }
    },
  );

  test(
    'cache cleanup preserves an in-flight save and startup reclaims an abandoned one',
    () async {
      final stages = Directory('${root.path}/.kelivo-image-staging');
      final writing = Completer<void>();
      final resume = Completer<void>();
      Stream<List<int>> bytes() async* {
        yield [1, 2];
        writing.complete();
        await resume.future;
        yield [3, 4];
      }

      final save = writeImageBytes(
        bytes(),
        Directory('${root.path}/images'),
        'png',
      );
      await writing.future;
      final active = await stages.list().single as File;
      final old = DateTime.now().subtract(const Duration(days: 3));
      await active.setLastModified(old);
      final abandoned = File(
        '${stages.path}/.741c4147-1151-4b85-8249-acfa6e285211.part',
      );
      await abandoned.writeAsBytes([1]);
      await abandoned.setLastModified(old);
      await StorageUsageService.clearOtherCache();
      await clearStaleImageStages(root);
      expect(await active.exists(), isTrue);
      expect(await abandoned.exists(), isFalse);
      resume.complete();
      expect(await (await save).file.readAsBytes(), [1, 2, 3, 4]);
      expect(await stages.list().isEmpty, isTrue);
    },
  );

  test(
    'tool replay spools Unicode and images until a continuation is requested',
    () async {
      final decoder = ChatCompletionsStreamDecoder(
        retainAssistantContent: false,
      );
      final text = "图" * 70000;
      Stream<StreamChunk> chunks({required bool tool}) async* {
        yield TextDelta(id: 't', text: text);
        yield const TextDelta(id: 't', text: ' end');
        if (tool) decoder.toolCalls[0] = {'id': 'c'};
      }

      await decoder.captureToolReplay(chunks(tool: false)).drain<void>();
      expect(decoder.assistantContent, isEmpty);
      await decoder.captureToolReplay(chunks(tool: true)).drain<void>();
      expect(decoder.assistantContent, '$text end');
    },
  );

  for (final stream in [false, true]) {
    test(
      'Gemini remote image stays file-backed with its caption (stream=$stream)',
      () async {
        final bytes = List<int>.generate(192 * 1024, (i) => i % 251);
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final url = 'http://127.0.0.1:${server.port}';
        server.listen((request) async {
          if (request.uri.path == '/photo') {
            for (var start = 0; start < bytes.length; start += 8192) {
              request.response.add(bytes.sublist(start, start + 8192));
              await request.response.flush();
            }
          } else {
            await request.drain<void>();
            final payload = jsonEncode({
              'candidates': [
                {
                  'finishReason': 'STOP',
                  'content': {
                    'parts': [
                      if (!stream) {'text': 'first caption'},
                      {
                        'fileData': {
                          'fileUri': '$url/photo',
                          'mimeType': 'image/png',
                        },
                      },
                      {'text': 'my caption'},
                    ],
                  },
                },
              ],
            });
            request.response.headers.contentType = stream
                ? ContentType('text', 'event-stream')
                : ContentType.json;
            request.response.write(
              stream ? 'data: $payload\n\ndata: [DONE]\n\n' : payload,
            );
          }
          await request.response.close();
        });
        final chunks = await HttpOverrides.runWithHttpOverrides(
          () => ChatApiService.sendMessageStream(
            config: ProviderConfig(
              id: 'local',
              enabled: true,
              name: 'local',
              apiKey: 'test',
              baseUrl: '$url/v1beta',
              providerType: ProviderKind.google,
            ),
            modelId: 'gemini-2.5-flash',
            messages: const [
              {'role': 'user', 'content': 'image'},
            ],
            stream: stream,
          ).toList(),
          _LocalHttp(),
        );
        final result = StreamChunkHandler.collect(chunks);
        final image = result.parts.whereType<ImagePart>().single;
        expect(image.uri, startsWith('kelivo-file:///images/'));
        expect(
          await File(SandboxPathResolver.fix(image.uri)).readAsBytes(),
          bytes,
        );
        expect(
          result.parts
              .map((part) => part is TextPart ? part.text : 'photo')
              .toList(),
          [if (!stream) 'first caption', 'photo', 'my caption'],
        );
      },
    );
  }

  test(
    'cancelling a half-received frame releases the source and the temporary file',
    () async {
      final scratch = await Directory('${root.path}/scratch').create();
      await IOOverrides.runZoned(() async {
        final events = StreamController<StreamChunk>();
        final subscribed = Completer<void>();
        final subscription = materializeChatImages(events.stream).listen((
          value,
        ) {
          if (value is TextDelta) subscribed.complete();
        });
        events
          ..add(const ImageStart(id: 'pending'))
          ..add(const ImageDelta(id: 'pending', data: 'YW'))
          ..add(const TextDelta(id: 'text', text: 'ready'));
        await subscribed.future;
        expect(await scratch.list().isEmpty, isFalse);
        final cancelled = subscription.cancel();
        await events.close();
        await cancelled;
        expect(await scratch.list().isEmpty, isTrue);
      }, getSystemTempDirectory: () => scratch);
    },
  );

  test(
    'an invalid final frame fails without publishing partial bytes',
    () async {
      final source = Stream<StreamChunk>.fromIterable([
        const ImageStart(id: 'a'),
        const ImageDelta(id: 'a', data: 'a!b'),
        const ImageEnd('a'),
      ]);
      await expectLater(
        materializeChatImages(source).drain<void>(),
        throwsFormatException,
      );
      expect(await Directory('${root.path}/images').list().isEmpty, isTrue);
    },
  );
}
