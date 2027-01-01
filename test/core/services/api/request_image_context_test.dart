import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:Kelivo/core/models/request_budget.dart';
import 'package:Kelivo/core/models/carried_original.dart';
import 'package:Kelivo/core/utils/multimodal_input_utils.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/image_context.dart';
import 'package:Kelivo/core/models/native_compaction.dart';
import 'package:Kelivo/core/services/api/request_image_context.dart';
import 'package:Kelivo/core/services/api/chat_api_helpers.dart';
import 'package:Kelivo/core/services/api/request_history_context.dart';
import 'package:Kelivo/core/services/api/tool_result_content.dart';
import 'package:Kelivo/core/services/tools/view_image_tool.dart';
import 'package:Kelivo/core/services/api/providers/openai/chat_completions_api.dart';
import 'package:Kelivo/core/services/api/native_input_attachments.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/utils/mcp_structured_image.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';
import 'package:Kelivo/features/home/services/context_assembly.dart';
import '../../../support/claude_test_api.dart' show FakePathProviderPlatform;

const pixels = 'data:image/png;base64,YWJj';
ChatContextImage image(
  int i, {
  ContextImageSource source = ContextImageSource.tool,
  String uri = pixels,
}) => ChatContextImage(
  identity: ContextImageIdentity('m$i', 'tool:call$i'),
  uri: uri,
  source: source,
  label: 'image $i',
  toolCallId: source == ContextImageSource.tool ? 'call$i' : null,
);

void main() {
  Map<String, dynamic> bodyFor(List<String> urls) => {
    'input': [
      {
        'role': 'user',
        'content': [
          for (final url in urls) {'type': 'input_image', 'image_url': url},
        ],
      },
    ],
  };

  test('collects image tool results with formatted or escaped JSON keys', () {
    final message = ChatMessage(
      id: 'reply',
      conversationId: 'chat',
      role: 'assistant',
      parts: const [
        ToolCallPart(
          '{"id":"empty","metadata":{"mcpResult":{"version":1,"imageUris":[]}}}',
        ),
        ToolCallPart(
          '{"id":"formatted","metadata":{"mcpResult":{"version":1, "imageUris" : [ null, "one.png"]}}}',
        ),
        ToolCallPart(
          r'{"id":"escaped","metadata":{"mcpResult":{"version":1,"image\u0055ris":["two.png"]}}}',
        ),
      ],
    );
    expect(RequestImageContext.collect([message]).map((image) => image.uri), [
      'one.png',
      'two.png',
    ]);
  });

  test('workspace file names stay out of model image listings', () {
    const target = '/workspace/plots/revenue.png';
    const uri = 'kelivo-file:///images/view_image_a3.png';
    final message = ChatMessage(
      id: 'reply',
      role: 'assistant',
      conversationId: 'chat',
      parts: [
        ToolCallPart(
          jsonEncode({
            'id': 'one',
            'name': 'view_image',
            'metadata': {
              'workspace': {
                'tool': 'view_image',
                'status': 'ok',
                'path': target,
              },
              kMcpResultMetadataKey: mcpResultMetadata([uri]),
            },
          }),
        ),
      ],
    );
    final images = RequestImageContext.collect([message]);
    final request = RequestImageContext(
      settings: const ImageContextSettings(allowRecall: true),
      images: images,
    );
    expect(images.single.workspacePath, target);
    expect(images.single.uri, uri);
    final listing = request.readImage('').content;
    expect(listing, contains('view_image · 1'));
    expect(listing, isNot(contains('revenue.png')));
  });

  test(
    'preview rechecks file access without attaching or loading other images',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'image_context_preview_',
      );
      addTearDown(() => dir.delete(recursive: true));
      final file = await File('${dir.path}/local.png').writeAsString('local');
      final local = image(0, uri: file.path, source: ContextImageSource.user);
      final foreign = image(1, uri: file.path);
      final inline = image(2, uri: pixels);
      final request = RequestImageContext(
        settings: ImageContextSettings(excluded: {local.exclusionKey}),
        images: [local, foreign, inline],
        loader: (_) => fail('Preview loaded model pixels'),
      );
      expect(await request.previewSource(local.handle), file.path);
      expect(await request.previewSource(foreign.handle), isNull);
      expect(await request.previewSource(inline.handle), same(pixels));
      expect(await request.previewSource('missing'), isNull);
      await file.delete();
      expect(await request.previewSource(local.handle), isNull);
    },
  );

  test(
    'large inline previews use the disposable chat cache only on tap',
    () async {
      final dir = await Directory.systemTemp.createTemp('image_preview_cache_');
      final original = PathProviderPlatform.instance;
      PathProviderPlatform.instance = FakePathProviderPlatform(dir.path);
      addTearDown(() async {
        PathProviderPlatform.instance = original;
        await dir.delete(recursive: true);
      });
      final inline = image(
        0,
        uri: 'data:image/png;base64,${'A' * RequestBudget.mib}',
      );
      final request = RequestImageContext(
        settings: const ImageContextSettings(),
        images: [inline],
      );
      await request.preview();
      expect(await request.localAttachmentPath(inline.handle), isNull);
      expect(await dir.list().isEmpty, isTrue);
      final path = await request.previewSource(inline.handle);
      expect(path, startsWith('${dir.path}/cache'));
      expect(await File(path!).length(), 3 * RequestBudget.mib ~/ 4);
      expect(await Directory('${dir.path}/images').exists(), isFalse);
    },
  );

  test('remote and percent-encoded SVGs use the viewer SVG provider', () async {
    const url = 'https://example.org/plot.SVG?version=2';
    final svg = Uri.dataFromString(
      '<svg xmlns="http://www.w3.org/2000/svg">${' ' * 70000}</svg>',
      mimeType: 'image/svg+xml',
    ).toString();
    final remote = image(0, uri: url, source: ContextImageSource.user);
    final inline = image(1, uri: svg, source: ContextImageSource.assistant);
    final request = RequestImageContext(
      settings: const ImageContextSettings(),
      images: [remote, inline],
    );
    expect(await request.previewSource(remote.handle), url);
    expect(await request.previewSource(inline.handle), svg);
  });

  test('manual exclusion overrides pins, replay and history recall', () async {
    final a = image(0, source: ContextImageSource.user);
    final b = image(1, source: ContextImageSource.user);
    final recalled = ChatContextImage(
      identity: const ContextImageIdentity('assistant', 'tool:read'),
      uri: a.uri,
      source: ContextImageSource.tool,
      label: 'Recalled copy',
      materializationKey: a.key,
    );
    final settings = ImageContextSettings(
      automatic: false,
      allowRecall: true,
      pinned: {a.key},
    );
    final hidden = settings.exclude({a.key}, true);
    final context = RequestImageContext(
      settings: hidden,
      images: [a, b, recalled],
      latestUserId: a.identity.messageId,
      loader: (image) async {
        expect(image, same(b));
        return pixels;
      },
    );
    context.activeHandles.addAll([a.handle, b.handle, recalled.handle]);
    final body = bodyFor([a.reference, b.reference, recalled.reference]);
    final projected = await context.project(body);
    expect(context.lastRequestImageCount, 1);
    expect(projected['input'][0]['content'].map((part) => part['type']), [
      'input_text',
      'input_image',
      'input_text',
    ]);
    expect(jsonEncode(projected), isNot(contains(a.handle)));
    expect((await context.preview()).map((item) => item.excluded), [
      true,
      false,
      true,
    ]);
    expect(context.readImage(a.handle).metadata, isNull);
    expect(context.readImage(recalled.handle).metadata, isNull);
    expect(context.readImage(b.handle).metadata, isNotNull);
    expect(context.readImage('').content, isNot(contains(a.handle)));
    expect(context.readImage('').content, isNot(contains(recalled.handle)));
    expect(context.readImage('').content, contains(b.handle));

    final restored = RequestImageContext(
      settings: hidden.exclude({a.key}, false),
      images: [a, b, recalled],
      loader: (_) async => pixels,
    );
    await restored.project(body);
    expect(restored.lastRequestImageCount, 3);
    expect(restored.settings.pinned, {a.key});
    expect(restored.readImage(a.handle).metadata, isNotNull);
    expect(restored.readImage(a.handle, excluded: {a.key}).metadata, isNull);
  });

  test(
    'exclusion masks only the selected attachment and its Markdown link',
    () async {
      const selected = 'https://example.test/first.png';
      const other = 'https://example.test/second.png';
      const text =
          'Keep this `![code]($selected)`.\n![first]($selected)\n![second]($other)';
      final message = ChatMessage(
        id: 'user',
        role: 'user',
        conversationId: 'chat',
        parts: const [
          TextPart(text),
          ImagePart(uri: selected),
          ImagePart(uri: other),
        ],
      );
      final key = const ContextImageIdentity('user', 'part:1').key;
      final requestMessages = RequestImageContext.withoutExcludedAttachments(
        [message],
        {key},
      );
      expect(requestMessages.affectedRevisions, {message.id});
      expect(requestMessages.messages.single.parts, const [
        TextPart(text),
        TextPart(''),
        ImagePart(uri: other),
      ]);
      expect(message.parts[1], const ImagePart(uri: selected));
      final request = [
        {imageContextOwnerKey: message.id, 'role': 'user', 'content': text},
        {imageContextOwnerKey: 'other-owner', 'role': 'user', 'content': text},
      ];
      await RequestImageContext.omitExcludedMarkdownImages(
        request,
        [message],
        {key},
      );
      expect(
        request.first['content'],
        'Keep this `![code]($selected)`.\n[Image excluded from context by the user.]\n![second]($other)',
      );
      expect(request.last['content'], text);
    },
  );

  test('Markdown exclusion follows the providers’ image scanner', () async {
    final message = ChatMessage(
      id: 'markdown',
      role: 'user',
      conversationId: 'chat',
      content: 'Prefix \\![alt]($pixels) keep `![example]($pixels)`',
    );
    final images = await RequestImageContext.collectHistory(
      [message],
      parseMarkdownImages: true,
      allowRemoteImages: true,
    );
    final request = [
      {imageContextOwnerKey: message.id, 'content': message.content},
    ];
    await RequestImageContext.omitExcludedMarkdownImages(
      request,
      [message],
      {images.single.key},
    );
    expect(
      request.single['content'],
      'Prefix \\[Image excluded from context by the user.] keep `![example]($pixels)`',
    );
    final outgoing = await parseTextAndImages(
      request.single['content']!,
      allowRemoteImages: true,
      allowLocalImages: true,
    );
    expect(outgoing.images, isEmpty);
    final replayCatalog = await RequestImageContext.collectHistory(
      [message],
      parseMarkdownImages: false,
      allowRemoteImages: false,
      excluded: {images.single.key},
    );
    expect(replayCatalog.single.key, images.single.key);
  });

  test('Markdown exclusion is portable while old handles still work', () async {
    final directory = await Directory.systemTemp.createTemp('markdown_image_');
    addTearDown(() async {
      SandboxPathResolver.debugSetDirs();
      await directory.delete(recursive: true);
    });
    Future<File> imageIn(String container) async {
      final file = File('${directory.path}/$container/images/photo.png');
      await file.parent.create(recursive: true);
      return file.writeAsString('photo');
    }

    Future<ChatContextImage> observe(String uri) async =>
        (await RequestImageContext.collectHistory(
          [
            ChatMessage(
              id: 'user',
              conversationId: 'chat',
              role: 'user',
              content: '![]($uri)',
            ),
          ],
          parseMarkdownImages: true,
          allowRemoteImages: false,
        )).single;

    final file = await imageIn('original');
    SandboxPathResolver.debugSetDirs(docsDir: '${directory.path}/original');
    final original = await observe(file.path);
    final oldIdentity = ContextImageIdentity.markdown(
      'user',
      SandboxPathResolver.dedupeKey(file.path),
    );
    expect(original.handle, oldIdentity.handle);
    expect(original.exclusionKey, isNot(oldIdentity.key));
    final portable = SandboxPathResolver.canonicalize(file.path);
    expect(
      (await RequestImageContext(
        settings: ImageContextSettings(pinned: {oldIdentity.key}),
        images: [original],
      ).preview()).single.pinned,
      isTrue,
    );

    await imageIn('restored');
    SandboxPathResolver.debugSetDirs(docsDir: '${directory.path}/restored');
    final restored = await observe(portable);
    final recalled = ChatContextImage(
      identity: const ContextImageIdentity('assistant', 'tool:view'),
      uri: portable,
      source: ContextImageSource.tool,
      label: 'Old recall result',
      materializationKey: oldIdentity.key,
      workspaceSnapshot: true,
    );
    final context = RequestImageContext(
      settings: ImageContextSettings(
        excluded: {original.exclusionKey},
        allowRecall: true,
      ),
      images: [restored, recalled],
    );
    expect(restored.exclusionKey, original.exclusionKey);
    expect((await context.preview()).last.inheritedExclusion, isTrue);
    expect(context.readImage(restored.handle).metadata, isNull);
    expect(context.readImage(recalled.handle).metadata, isNull);
  });

  test(
    'a subsequent carry uses the original handle after editing Markdown',
    () async {
      final original = ChatContextImage(
        identity: const ContextImageIdentity('old', 'part:1'),
        uri: pixels,
        source: ContextImageSource.user,
        label: 'original',
      );
      final markdown = ChatContextImage(
        identity: const ContextImageIdentity('old', 'markdown:original'),
        uri: 'https://example.test/original.png',
        source: ContextImageSource.user,
        label: 'markdown',
      );
      final images = RequestImageContext(
        settings: const ImageContextSettings(automatic: false),
        images: [original, markdown],
        latestUserId: 'current',
      );
      final frozen = <String, dynamic>{
        'role': 'user',
        'content': 'edited ![new](https://example.test/new.png)',
        imageContextOwnerKey: '${carriedPrefix}first:old',
        carriedTextOnlyKey: true,
        carriedImageHandlesKey: [original.handle, markdown.handle],
      };
      await images.prepareMessages(
        [frozen],
        [],
        parseMarkdownImages: true,
        allowRemoteImages: true,
      );
      expect(
        parseInternalMediaRefs(
          frozen[multimodalInternalMediaPathsKey],
        ).map((r) => r.uri),
        [original.reference, markdown.reference],
      );
      final history = RequestHistoryContext(
        currentUserId: 'current',
        targetMessageId: 'answer',
        isCancelled: () => false,
        beforeRequest: (_, _, _) async => null,
      )..format = HistoryWireFormat.responses;
      final projected = history.projectCandidate(
        {
          'input': [
            {
              ...(bodyFor([original.reference, markdown.reference])['input']
                          as List)
                      .single
                  as Map,
              historySourceKey: '${carriedPrefix}first:old',
            },
            {'role': 'user', 'content': 'current', historySourceKey: 'current'},
          ],
        },
        [
          {...frozen, imageContextOwnerKey: '${carriedPrefix}second:old'},
        ],
      );
      images.compressedOwners.add('old');
      final next = await images.project(projected);
      final parts = (next['input'] as List).first['content'] as List;
      expect(
        parts
            .where((p) => p['type'] == 'input_image')
            .map((p) => p['image_url']),
        [pixels, markdown.uri],
      );
      expect(parts.first['text'], frozen['content']);
    },
  );
  test(
    'carried upload exposes only the selected edit ID including frozen Responses input',
    () async {
      final uploads = RequestImageContext.collect([
        ChatMessage(
          id: 'old',
          role: 'user',
          conversationId: 'chat',
          parts: const [
            ImagePart(uri: pixels),
            ImagePart(uri: 'data:image/png;base64,ZA=='),
          ],
        ),
      ]);
      final selected = uploads.first;
      final context = RequestImageContext(
        settings: const ImageContextSettings(),
        images: uploads,
        latestUserId: 'old',
      );
      final wire = textWire('user', 'edited', images: [selected.reference]);
      final carried = <String, dynamic>{
        'role': 'user',
        'content': 'edited',
        imageContextOwnerKey: '${carriedPrefix}op:old',
        carriedImageHandlesKey: [selected.handle],
        carriedWireKey: wire,
      };
      for (var attempt = 0; attempt < 2; attempt++) {
        await context.prepareMessages(
          [carried],
          [],
          parseMarkdownImages: false,
          allowRemoteImages: true,
          includeGeneratedReferences: true,
        );
        final hint = '[Attached image IDs: ${selected.handle}]';
        expect(carried['content'], 'edited\n\n$hint');
        expect(
          carried[carriedWireKey],
          textWire('user', 'edited\n\n$hint', images: [selected.reference]),
        );
        expect(context.activeHandles, {selected.handle});
      }
      final original = context.nativeCompactionMessage(carried);
      expect(original['content'], 'edited');
      expect(original[carriedWireKey], wire);
      for (final excludeAll in [false, true]) {
        final replay = {...original};
        final filtered = RequestImageContext(
          settings: ImageContextSettings(
            excluded: {
              uploads.last.exclusionKey,
              if (excludeAll) selected.exclusionKey,
            },
          ),
          images: uploads,
          latestUserId: 'old',
        );
        await filtered.prepareMessages(
          [replay],
          [],
          parseMarkdownImages: false,
          allowRemoteImages: true,
          includeGeneratedReferences: true,
        );
        final text = excludeAll
            ? 'edited'
            : 'edited\n\n[Attached image IDs: ${selected.handle}]';
        expect(replay['content'], text);
        expect(carriedWireText(replay[carriedWireKey]), text);
      }
    },
  );

  test(
    'automatic carry retains the chosen user image through both projections',
    () async {
      final original = image(1, source: ContextImageSource.user);
      final omitted = image(2, source: ContextImageSource.user);
      final images = RequestImageContext(
        settings: const ImageContextSettings(automatic: false),
        images: [original, omitted],
      );
      final history = RequestHistoryContext(
        currentUserId: 'current',
        targetMessageId: 'answer',
        isCancelled: () => false,
        beforeRequest: (_, _, _) async => null,
      )..format = HistoryWireFormat.google;
      final replacement = [
        <String, dynamic>{
          'role': 'user',
          'content': 'edited',
          imageContextOwnerKey: '${carriedPrefix}op:m1',
          carriedImageHandlesKey: [original.handle],
        },
        <String, dynamic>{
          'role': 'user',
          'content': 'summary',
          imageContextOwnerKey: 'context-summary:op',
        },
      ];
      final body = history.projectCandidate({
        'contents': [
          {
            'role': 'user',
            historySourceKey: 'm1',
            'parts': [
              {'text': 'old'},
              {
                'inlineData': {
                  'mimeType': 'image/png',
                  'data': 'kelivo-image-ref:${original.handle}',
                },
              },
              {
                'inlineData': {
                  'mimeType': 'application/pdf',
                  'data': 'document bytes',
                },
              },
              {
                'fileData': {
                  'mimeType': 'audio/mpeg',
                  'fileUri': 'https://example.test/audio',
                },
              },
              {
                'inlineData': {
                  'mimeType': 'image/png',
                  'data': 'kelivo-image-ref:${omitted.handle}',
                },
              },
            ],
          },
          {
            'role': 'user',
            historySourceKey: 'current',
            'parts': [
              {'text': 'next'},
            ],
          },
        ],
      }, replacement);
      final preview = await images.project(body, excludedOwners: {'m1', 'm2'});
      images.compressedOwners.addAll(['m1', 'm2']);
      final sent = await images.project(body);
      expect(sent, preview);
      final parts = (sent['contents'] as List).first['parts'];
      expect(parts, [
        {'text': 'edited'},
        {
          'inlineData': {'mimeType': 'image/png', 'data': 'YWJj'},
        },
      ]);
      expect(jsonEncode(sent), isNot(contains('_kelivo_')));
    },
  );
  test(
    'native retained pixels preserve recall declarations and image identity',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'native_inline_image_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      final file = File('${directory.path}/image.png');
      await file.writeAsBytes(bytes);
      final local = ChatContextImage(
        identity: const ContextImageIdentity('user', 'part:0'),
        uri: file.path,
        source: ContextImageSource.user,
        label: 'image',
      );
      final tools = [ViewImageTool.withHistory()];
      RequestImageContext context(List<ChatContextImage> images) =>
          RequestImageContext(
            settings: const ImageContextSettings(allowRecall: true),
            images: images,
            latestUserId: 'user',
          );
      final first = await context([local]).project({
        ...bodyFor([local.reference]),
        'tools': tools,
      });
      expect(first['tools'], tools);
      final retained = <String, dynamic>{
        ...first,
        'tools': tools,
        'input': [
          {...first['input'][0] as Map, nativeCompactionWireKey: true},
        ],
      };
      final original = jsonEncode(retained);
      final replayContext = context([local]);
      final replay = await replayContext.project(retained);
      expect(replay['tools'], tools);
      expect(replayContext.lastIncludedImageSources, {local.key});
      expect(replayContext.lastRequestImageCount, 1);
      expect(replay['input'], first['input']);
      expect(jsonEncode(retained), original);

      // Equal file sizes do not prove that another historical image is visible.
      final otherFile = File('${directory.path}/other.png');
      await otherFile.writeAsBytes([
        ...bytes.take(bytes.length - 1),
        bytes.last ^ 1,
      ]);
      final other = ChatContextImage(
        identity: const ContextImageIdentity('older-user', 'part:0'),
        uri: otherFile.path,
        source: ContextImageSource.user,
        label: 'different content',
      );
      final mixedHistory = context([other, local]);
      final missingHistory = await mixedHistory.project(retained);
      expect(mixedHistory.lastIncludedImageSources, isNot(contains(other.key)));
      expect(missingHistory['tools'], tools);
      expect(missingHistory['input'], first['input']);

      final samePixels = ChatContextImage(
        identity: const ContextImageIdentity('another-user', 'part:0'),
        uri: local.uri,
        source: ContextImageSource.user,
        label: 'independent attachment',
      );
      final opaque = {'type': 'compaction', 'encrypted_content': 'opaque'};
      final retainedUser = first['input'][0] as Map;
      final exclusion = RequestImageContext(
        settings: ImageContextSettings(excluded: {local.key}),
        images: [local, samePixels, other],
      );
      final projected = await exclusion.project({
        'input': [
          {
            ...retainedUser,
            carriedWireKey: true,
            historySourceKey: '${carriedPrefix}op:user',
          },
          {
            ...retainedUser,
            nativeCompactionWireKey: true,
            historySourceKey: 'user',
          },
          {
            ...retainedUser,
            nativeCompactionWireKey: true,
            historySourceKey: 'another-user',
          },
          {...opaque, nativeCompactionWireKey: true},
        ],
      });
      final input = projected['input'] as List;
      expect(input[0]['content'][0]['type'], 'input_text');
      expect(input[1]['content'][0]['type'], 'input_text');
      expect(input[2], retainedUser);
      expect(input[3], opaque);
      expect(exclusion.lastRequestImageCount, 1);
      final unknownOwner = await RequestImageContext(
        settings: ImageContextSettings(excluded: {local.key}),
        images: [local, other],
      ).project(retained);
      expect(unknownOwner['input'][0]['content'][0]['type'], 'input_text');

      final copy = await file.copy('${directory.path}/copy.png');
      final duplicate = ChatContextImage(
        identity: const ContextImageIdentity('user', 'part:1'),
        uri: copy.path,
        source: ContextImageSource.user,
        label: 'same pixels from another attachment',
      );
      final part = (retainedUser['content'] as List).single;
      final duplicateContext = RequestImageContext(
        settings: ImageContextSettings(excluded: {local.key}),
        images: [local, duplicate],
      );
      await duplicateContext.project({
        'input': [
          {
            ...retainedUser,
            nativeCompactionWireKey: true,
            historySourceKey: 'user',
            'content': [part, part],
          },
        ],
      });
      expect(duplicateContext.lastRequestImageCount, 1);

      final assistant = ChatContextImage(
        identity: const ContextImageIdentity('assistant', 'part:0'),
        uri: file.path,
        source: ContextImageSource.assistant,
        label: 'assistant image appended to user turn',
      );
      final mixedContext = RequestImageContext(
        settings: ImageContextSettings(excluded: {assistant.key}),
        images: [other, assistant],
      );
      final userPixels =
          'data:image/png;base64,${base64Encode(await otherFile.readAsBytes())}';
      final mixed = await mixedContext.project({
        'input': [
          {
            ...retainedUser,
            nativeCompactionWireKey: true,
            historySourceKey: other.identity.messageId,
            'content': [
              {'type': 'input_image', 'image_url': userPixels},
              part,
            ],
          },
        ],
      });
      expect(mixed['input'][0]['content'].map((part) => part['type']), [
        'input_image',
        'input_text',
      ]);
      expect(mixedContext.lastRequestImageCount, 1);
    },
  );

  test(
    'image-free retry omits pinned, native and tool images without loading pixels',
    () async {
      final originalImage = image(0, source: ContextImageSource.user);
      final context = RequestImageContext(
        settings: ImageContextSettings(
          automatic: false,
          allowRecall: true,
          pinned: {originalImage.key},
        ),
        images: [originalImage],
        latestUserId: originalImage.identity.messageId,
        omitImages: true,
        loader: (_) async => fail('An image-free retry must not load pixels'),
      );
      final body = bodyFor([
        originalImage.reference,
        pixels,
        'https://example.com/image.png',
      ]);
      body['input'] = <Map<String, dynamic>>[
        ...(body['input'] as List).cast<Map<String, dynamic>>(),
        {
          nativeCompactionWireKey: true,
          'role': 'user',
          'content': [
            {'type': 'input_image', 'file_id': 'file-1'},
          ],
        },
        {
          'type': 'function_call_output',
          'call_id': 'tool-1',
          'output': [
            {'type': 'input_image', 'image_url': originalImage.reference},
          ],
        },
      ];
      body['tools'] = [
        {'type': 'function', 'name': 'view_image'},
      ];
      final original = jsonEncode(body);
      final projected = await context.project(body);
      expect(jsonEncode(projected), isNot(contains('input_image')));
      expect(jsonEncode(projected), isNot(contains('base64')));
      expect(projected.containsKey('tools'), false);
      expect(context.hasRecallableImages, false);
      expect(context.lastRequestImageCount, 0);
      expect(jsonEncode(body), original);
      // A fresh image introduced by a subsequent tool is also omitted.
      final followUp = await context.project(bodyFor([pixels]));
      expect(jsonEncode(followUp), isNot(contains('input_image')));
      // Ordinary retries retain the image; the option never changes saved data.
      final normal = RequestImageContext(
        settings: const ImageContextSettings(),
        images: [],
      );
      expect(await normal.project(bodyFor([pixels])), bodyFor([pixels]));
      expect(normal.lastRequestImageCount, 1);
    },
  );

  test(
    'default budgets send 32 MiB of images and retain them in history',
    () async {
      final uri = 'data:image/png;base64,${'A' * RequestBudget.mib}';
      final images = [
        for (var i = 0; i < 32; i++)
          image(i, source: ContextImageSource.user, uri: uri),
      ];
      final request = RequestImageContext(
        settings: const ImageContextSettings(),
        images: images,
      );
      await request.project(
        bodyFor(images.map((item) => item.reference).toList()),
      );
      expect(request.lastRequestImageCount, images.length);

      final managed = RequestImageContext(
        settings: const ImageContextSettings(
          automatic: true,
          historyImageLimit: 0,
        ),
        images: images,
      );
      expect(await managed.historyOmissions(), isEmpty);
    },
  );

  test('local image sizes can rule out the request before encoding', () async {
    final directory = await Directory.systemTemp.createTemp(
      'kelivo-image-budget-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = await File.fromUri(
      directory.uri.resolve('image.png'),
    ).writeAsBytes(List.filled(300, 0));
    final images = [
      for (var i = 0; i < 4; i++)
        image(i, source: ContextImageSource.user, uri: file.path),
    ];
    final request = RequestImageContext(
      settings: const ImageContextSettings(),
      images: images,
      budget: const RequestBudget(bodyBytes: 650),
    );
    final body = bodyFor(images.map((item) => item.reference).toList());
    await expectLater(
      request.project(body),
      throwsA(
        isA<ImageContextBudgetException>()
            .having((e) => e.kind, 'kind', ImageContextBudgetKind.requestBody)
            .having((e) => e.actual, 'known encoded bytes', 1600)
            .having((e) => e.minimum, 'lower bound', isTrue),
      ),
    );
    await file.writeAsBytes([0, 1, 2]);
    await request.project(body);
    expect(request.lastRequestImageCount, 4);
  });

  test(
    'body limit stops loading remote images at the measured lower bound',
    () async {
      final images = [
        for (var i = 0; i < 4; i++)
          image(
            i,
            source: ContextImageSource.user,
            uri: 'https://example.test/$i.png',
          ),
      ];
      var loads = 0;
      final request = RequestImageContext(
        settings: const ImageContextSettings(),
        images: images,
        inlineRemoteUsers: true,
        budget: const RequestBudget(bodyBytes: 500),
        loader: (_) async {
          loads++;
          return 'data:image/png;base64,${'A' * 256}';
        },
      );
      await expectLater(
        request.project(
          bodyFor([pixels, ...images.map((item) => item.reference)]),
        ),
        throwsA(
          isA<ImageContextBudgetException>()
              .having((e) => e.kind, 'kind', ImageContextBudgetKind.requestBody)
              .having((e) => e.actual, 'measured encoded bytes', 516)
              .having((e) => e.minimum, 'lower bound', isTrue),
        ),
      );
      expect(loads, 2);
    },
  );

  test(
    'all image limits report measured values and allow the exact boundary',
    () async {
      for (final (budget, urls, kind, actual, limit) in [
        (
          const RequestBudget(singleImageBytes: 3),
          [pixels],
          ImageContextBudgetKind.singleImage,
          4,
          3,
        ),
        (
          const RequestBudget(totalImageBytes: 7),
          [pixels, pixels],
          ImageContextBudgetKind.totalImages,
          8,
          7,
        ),
        (
          const RequestBudget(imageCount: 1),
          [pixels, pixels],
          ImageContextBudgetKind.imageCount,
          2,
          1,
        ),
      ]) {
        final request = RequestImageContext(
          settings: const ImageContextSettings(automatic: false),
          images: [],
          budget: budget,
        );
        await expectLater(
          request.project(bodyFor(urls)),
          throwsA(
            isA<ImageContextBudgetException>()
                .having((e) => e.kind, 'kind', kind)
                .having((e) => e.actual, 'actual', actual)
                .having((e) => e.limit, 'limit', limit),
          ),
        );
      }
      final exact = RequestImageContext(
        settings: const ImageContextSettings(),
        images: [],
        budget: const RequestBudget(
          singleImageBytes: 4,
          totalImageBytes: 8,
          imageCount: 2,
        ),
      );
      expect(
        await exact.project(bodyFor([pixels, pixels])),
        bodyFor([pixels, pixels]),
      );
    },
  );

  test(
    'body diagnostics count final UTF-8 JSON including text and tools, without local metadata',
    () async {
      final body = <String, dynamic>{
        'input': [
          {
            'role': 'user',
            historySourceKey: 'local-source',
            'content': [
              {'type': 'input_text', 'text': '中文🙂\\\n' * 5000},
            ],
          },
        ],
        'tools': [
          {'type': 'function', 'name': 'test', 'description': '字' * 100},
        ],
      };
      final expectedBytes = utf8
          .encode(jsonEncode(RequestHistoryContext.stripSources(body)))
          .length;
      final request = RequestImageContext(
        settings: const ImageContextSettings(),
        images: [],
        budget: RequestBudget(bodyBytes: expectedBytes - 1),
      );
      await expectLater(
        request.project(body),
        throwsA(
          isA<ImageContextBudgetException>()
              .having((e) => e.kind, 'kind', ImageContextBudgetKind.requestBody)
              .having((e) => e.actual, 'actual', expectedBytes)
              .having((e) => e.limit, 'limit', expectedBytes - 1),
        ),
      );
      final exact = RequestImageContext(
        settings: const ImageContextSettings(),
        images: [],
        budget: RequestBudget(bodyBytes: expectedBytes),
      );
      expect(
        utf8.encode(jsonEncode(await exact.project(body))).length,
        expectedBytes,
      );
    },
  );

  test(
    'budget-only retention follows the effective image bytes and count',
    () async {
      final images = [
        for (var i = 0; i < 25; i++) image(i, source: ContextImageSource.user),
      ];
      final body = bodyFor([for (final im in images) im.reference]);
      RequestImageContext request(RequestBudget budget) => RequestImageContext(
        settings: const ImageContextSettings(
          automatic: true,
          historyImageLimit: 0,
        ),
        images: images,
        budget: budget,
      );
      final fits = request(
        const RequestBudget(imageCount: 25, totalImageBytes: 100),
      );
      expect(await fits.historyOmissions(), isEmpty);
      expect(
        'YWJj'.allMatches(jsonEncode(await fits.project(body))).length,
        25,
      );

      final bytes = request(
        const RequestBudget(imageCount: 25, totalImageBytes: 96),
      );
      expect(await bytes.historyOmissions(), {images.first.key});
      final count = request(
        const RequestBudget(imageCount: 24, totalImageBytes: 100),
      );
      expect(await count.historyOmissions(), {
        for (final im in images.take(5)) im.key,
      });
    },
  );

  test('duplicate attachments share one budget slot per message', () async {
    ChatMessage turn(String id, List<String> urls) => ChatMessage(
      id: id,
      conversationId: 'chat',
      role: 'user',
      parts: [for (final url in urls) ImagePart(uri: url)],
    );
    final repeated = RequestImageContext.collect([
      turn('a', [pixels, pixels]),
      turn('b', [pixels]),
    ]);
    RequestImageContext request(
      List<ChatContextImage> images, {
      Set<String> pins = const {},
    }) => RequestImageContext(
      settings: ImageContextSettings(
        automatic: true,
        historyImageLimit: 2,
        pinned: pins,
      ),
      images: images,
    );
    expect(await request(repeated).historyOmissions(), isEmpty);
    final three = [
      ...repeated,
      ...RequestImageContext.collect([
        turn('c', [pixels]),
      ]),
    ];
    expect(await request(three).historyOmissions(), {
      repeated[0].key,
      repeated[1].key,
    });
    final pinned = request(three, pins: {repeated[1].key});
    expect(await pinned.historyOmissions(), {repeated[2].key});
    final message = <String, dynamic>{
      'role': 'user',
      'content': '',
      imageContextOwnerKey: 'a',
      multimodalInternalMediaPathsKey: [pixels, pixels],
    };
    await pinned.prepareMessages(
      [message],
      [],
      parseMarkdownImages: false,
      allowRemoteImages: true,
    );
    expect(pinned.activeHandles, {repeated[1].handle});
    for (final allowed in [repeated.take(2), repeated.take(1)]) {
      final carried = <String, dynamic>{
        'role': 'user',
        'content': 'carried',
        imageContextOwnerKey: '${carriedPrefix}op:a',
        carriedImageHandlesKey: [for (final item in allowed) item.handle],
      };
      await pinned.prepareMessages(
        [carried],
        [],
        parseMarkdownImages: false,
        allowRemoteImages: true,
      );
      final refs = parseInternalMediaRefs(
        carried[multimodalInternalMediaPathsKey],
      );
      expect(refs.single.uri, allowed.last.reference);
    }
  });

  test(
    'single-image errors identify the transmitted image and pin before reading',
    () async {
      final old = image(0);
      final large = image(1);
      var loads = 0;
      final request = RequestImageContext(
        settings: ImageContextSettings(automatic: true, pinned: {large.key}),
        images: [old, large],
        budget: const RequestBudget(singleImageBytes: 3),
        loader: (_) async {
          loads++;
          return pixels;
        },
      );
      request.compressedOwners.add(old.identity.messageId);
      await expectLater(
        request.project(bodyFor([old.reference, large.reference])),
        throwsA(
          isA<ImageContextBudgetException>()
              .having((e) => e.imageIndex, 'request image position', 1)
              .having((e) => e.imageKey, 'image identity', large.key)
              .having((e) => e.pinned, 'pinned', isTrue)
              .having((e) => e.actual, 'encoded size', 4),
        ),
      );
      expect(loads, 0);
    },
  );

  test(
    'old oversized user images retire after their turn unless pinned',
    () async {
      final old = image(0, source: ContextImageSource.user);
      final request = RequestImageContext(
        settings: const ImageContextSettings(automatic: true),
        images: [old],
        latestUserId: 'new-text',
        budget: const RequestBudget(singleImageBytes: 3),
      );
      expect(await request.historyOmissions(), {old.key});
      expect(
        jsonEncode(await request.project(bodyFor([old.reference]))),
        contains('omitted'),
      );
    },
  );

  test('remote preview size is a reservation and never loads pixels', () async {
    var loads = 0;
    final remote = ChatContextImage(
      identity: const ContextImageIdentity('m', 'tool:c'),
      uri: 'https://example.test/image',
      source: ContextImageSource.tool,
      label: 'remote',
    );
    final request = RequestImageContext(
      settings: const ImageContextSettings(automatic: true),
      images: [remote],
      latestUserId: 'next-turn',
      budget: const RequestBudget(totalImageBytes: 20 * RequestBudget.mib),
      loader: (_) async {
        loads++;
        return pixels;
      },
    );
    final preview = await request.preview();
    expect(preview.single.sizeIsEstimate, isTrue);
    expect(preview.single.bytes, 4 * RequestBudget.mib);
    expect(await request.historyOmissions(), isEmpty);
    expect(loads, 0);
  });

  test(
    'missing pixels do not consume image count, and loading stops at the limit',
    () async {
      final images = [for (var i = 0; i < 5; i++) image(i)];
      var loads = 0;
      final request = RequestImageContext(
        settings: const ImageContextSettings(automatic: false),
        images: images,
        budget: const RequestBudget(imageCount: 1),
        loader: (image) async {
          loads++;
          return image == images.first ? null : pixels;
        },
      );
      await expectLater(
        request.project(bodyFor(images.map((im) => im.reference).toList())),
        throwsA(
          isA<ImageContextBudgetException>()
              .having((e) => e.kind, 'kind', ImageContextBudgetKind.imageCount)
              .having((e) => e.actual, 'resolved image count', 2)
              .having(
                (e) => e.minimum,
                'stopped before remaining images',
                isTrue,
              ),
        ),
      );
      expect(loads, 3);
      final allowed = RequestImageContext(
        settings: const ImageContextSettings(automatic: false),
        images: images.take(2).toList(),
        budget: const RequestBudget(imageCount: 1),
        loader: (image) async => image == images.first ? null : pixels,
      );
      final projected = await allowed.project(
        bodyFor(images.take(2).map((im) => im.reference).toList()),
      );
      expect('YWJj'.allMatches(jsonEncode(projected)).length, 1);
    },
  );

  test('a text-only append cannot restore a byte-evicted tool image', () async {
    String large(int index) =>
        'data:image/png;base64,${base64Encode(List.filled(6, index))}';
    const small = 'data:image/png;base64,AAAA';
    final messages = [
      ChatMessage(
        id: 'Q',
        role: 'user',
        conversationId: 'c',
        parts: [for (var i = 0; i < 3; i++) ImagePart(uri: large(i))],
      ),
      ChatMessage(
        id: 'P',
        role: 'user',
        conversationId: 'c',
        parts: [for (var i = 0; i < 4; i++) ImagePart(uri: large(i))],
      ),
      ChatMessage(
        id: 'A',
        role: 'assistant',
        conversationId: 'c',
        parts: [
          for (var i = 0; i < 2; i++)
            ToolCallPart(
              jsonEncode({
                'id': 'T$i',
                'name': 'drawing',
                'metadata': {
                  kMcpResultMetadataKey: mcpResultMetadata([small]),
                },
              }),
            ),
        ],
      ),
    ];
    final catalog = RequestImageContext.collect(messages);
    final settings = ImageContextSettings(
      automatic: true,
      pinned: catalog.take(3).map((im) => im.key).toSet(),
    );
    Future<Map<String, dynamic>> project(String user) =>
        RequestImageContext(
          settings: settings,
          images: catalog,
          latestUserId: user,
          budget: const RequestBudget(
            totalImageBytes: 40,
            singleImageBytes: 10,
          ),
          loader: (im) async => im.uri,
        ).project({
          'input': [
            {
              'role': 'user',
              'content': [
                for (final image in catalog.skip(3))
                  {'type': 'input_image', 'image_url': image.reference},
              ],
            },
          ],
        });
    final before = await project('P');
    final after = await project('Z');
    expect(before['input'][0]['content'][4]['type'], 'input_text');
    expect(after['input'][0]['content'][4]['type'], 'input_text');
  });

  test('a failed image read does not undo batch eviction on retry', () async {
    final images = [
      for (var i = 0; i < 20; i++) image(i, source: ContextImageSource.user),
      image(20),
    ];
    final request = RequestImageContext(
      settings: const ImageContextSettings(automatic: true),
      images: images,
      loader: (item) async => item == images.last ? null : pixels,
    );
    final body = bodyFor([for (final image in images) image.reference]);
    final first = await request.project(body);
    expect(request.lastRequestImageCount, 15);
    expect(await request.project(body), first);
  });

  test('a saved read result can replay without its original message', () async {
    final original = ChatMessage(
      id: 'upload',
      role: 'user',
      conversationId: 'source',
      parts: [ImagePart(uri: pixels, mime: 'image/png')],
    );
    final request = RequestImageContext(
      settings: const ImageContextSettings(allowRecall: true),
      images: RequestImageContext.collect([original]),
    );
    final result = request.readImage(request.images.single.handle);
    final retained = ChatMessage(
      id: 'retained',
      role: 'assistant',
      conversationId: 'fork',
      parts: [
        ToolCallPart(
          jsonEncode({
            'id': 'read',
            'name': 'view_image',
            'content': result.content,
            'metadata': result.metadata,
          }),
        ),
      ],
    );
    final catalog = RequestImageContext.collect([retained]);
    expect(catalog, hasLength(1));
    final replay = RequestImageContext(
      settings: const ImageContextSettings(allowRecall: true),
      images: catalog,
    );
    final body = await replay.project({
      'input': [
        {
          'type': 'function_call_output',
          'call_id': 'read',
          'output': [
            {'type': 'input_image', 'image_url': catalog.single.reference},
          ],
        },
      ],
    });
    expect(body['input'][0]['output'][0]['image_url'], pixels);
    expect(
      replay.readImage(catalog.single.handle, allowedMessages: {}).metadata,
      isNull,
    );
  });

  test(
    'mixed Markdown retains remote text and preparation performs no HEAD',
    () async {
      final previous = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = previous);
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var heads = 0;
      server.listen((request) async {
        heads++;
        request.response.statusCode = 200;
        await request.response.close();
      });
      final url = 'http://127.0.0.1:${server.port}/diagram.png';
      final raw = 'before ![remote diagram]($url) ![]($pixels) after';
      final request = RequestImageContext(
        settings: const ImageContextSettings(),
        images: [],
        latestUserId: 'user',
      );
      final messages = <Map<String, dynamic>>[
        {'role': 'user', 'content': raw, imageContextOwnerKey: 'user'},
      ];
      await request.prepareMessages(
        messages,
        [],
        parseMarkdownImages: true,
        allowRemoteImages: true,
      );
      expect(heads, 0);
      expect(messages.single['content'], raw);
      final preview = ContextAssemblyPreview.fromApiMessages(
        apiMessages: messages,
        tools: [],
        mcpToolNames: {},
        images: [],
        imageContext: request,
      );
      expect(preview.historyText, contains('![remote diagram]($url)'));
      expect(preview.historyText, isNot(contains(pixels)));
      final textOnly = request.withoutImageInput(messages).single['content'];
      expect(textOnly, contains('![remote diagram]($url)'));
      expect(textOnly, isNot(contains(pixels)));
      await request.run(() async* {
        final built = await buildOpenAIChatCompletionMessages(
          messages,
          nativeInputs: NativeInputAttachments(
            config: ProviderConfig(
              id: 'test',
              enabled: true,
              name: 'test',
              apiKey: '',
              baseUrl: 'http://test',
            ),
            spec: ModelSpec(id: 'test', displayName: 'test'),
            protocol: NativeInputProtocol.chatCompletions,
          ),
          canImageInput: true,
          allowRemoteImages: true,
          reasoningReplay: ReasoningReplayPolicy.all,
        );
        final projected = await request.project({'messages': built});
        final parts = projected['messages'][0]['content'] as List;
        expect(parts.first['text'], contains('![remote diagram]($url)'));
        expect(parts.where((p) => p['type'] == 'image_url').length, 2);
        expect(
          parts
              .where(
                (p) => p['type'] == 'image_url' && p['image_url']['url'] == url,
              )
              .length,
          1,
        );
        yield 0;
      }).drain<void>();
      expect(heads, 1);
    },
  );

  test(
    'oversized current images and pinned selections fail before loading pixels',
    () async {
      var loads = 0;
      final current = image(0, source: ContextImageSource.user);
      final one = RequestImageContext(
        settings: const ImageContextSettings(automatic: true),
        images: [current],
        latestUserId: 'm0',
        budget: RequestBudget(singleImageBytes: 2),
        loader: (_) async {
          loads++;
          return pixels;
        },
      );
      Map<String, dynamic> body(List<ChatContextImage> images) => {
        'input': [
          {
            'role': 'user',
            'content': [
              for (final image in images)
                {'type': 'input_image', 'image_url': image.reference},
            ],
          },
        ],
      };
      await expectLater(
        one.project(body([current])),
        throwsA(isA<ImageContextBudgetException>()),
      );
      final pinned = [for (var i = 0; i < 6; i++) image(i)];
      final many = RequestImageContext(
        settings: ImageContextSettings(
          automatic: true,
          pinned: pinned.map((im) => im.key).toSet(),
        ),
        images: pinned,
        budget: RequestBudget(totalImageBytes: 16),
        loader: (_) async {
          loads++;
          return pixels;
        },
      );
      await expectLater(
        many.project(body(pinned)),
        throwsA(isA<ImageContextBudgetException>()),
      );
      expect(loads, 0);
    },
  );

  test(
    'generated assistant images restore through their owned attachment',
    () async {
      final owner = ChatMessage(
        id: 'answer',
        role: 'assistant',
        conversationId: 'chat',
        parts: [ImagePart(uri: pixels)],
      );
      final request = RequestImageContext(
        settings: const ImageContextSettings(allowRecall: true),
        images: RequestImageContext.collect([owner]),
        targetMessageId: 'next',
      );
      final restored = request.readImage(request.images.single.handle);
      await request.run(() async* {
        final result = await ToolResultContent.read(
          'view_image',
          restored.content,
          metadata: restored.metadata,
          toolCallId: 'read',
        );
        final body = await request.project({
          'input': [
            {
              'type': 'function_call_output',
              'call_id': 'read',
              'output': result.responsesOutput,
            },
          ],
        });
        expect(jsonEncode(body), contains('YWJj'));
        yield 0;
      }).drain<void>();
    },
  );

  test('generated vector artwork is recalled as PNG pixels', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final root = await Directory.systemTemp.createTemp('kelivo-recall-svg-');
    final docs = SandboxPathResolver.docsDir,
        support = SandboxPathResolver.supportDir;
    SandboxPathResolver.debugSetDirs(docsDir: root.path);
    addTearDown(() async {
      SandboxPathResolver.debugSetDirs(docsDir: docs, supportDir: support);
      await root.delete(recursive: true);
    });
    final dir = await Directory(
      '${root.path}/generations/batch',
    ).create(recursive: true);
    await File('${dir.path}/art.svg').writeAsString(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><circle cx="16" cy="16" r="12"/></svg>',
    );
    const uri = 'kelivo-file:///generations/batch/art.svg';
    final request = RequestImageContext(
      canGenerateImages: true,
      settings: const ImageContextSettings(),
      images: [],
      targetMessageId: 'answer',
      ownsCreationImage: (value) async => value == uri,
    );
    final handle = request.registerGeneratedImage(
      const ImagePart(uri: uri, mime: 'image/svg+xml', generationItemId: 'art'),
    );
    final restored = request.readImage(handle);
    await request.run(() async* {
      final content = await ToolResultContent.read(
        'view_image',
        restored.content,
        metadata: restored.metadata,
        toolCallId: 'read',
      );
      final wire = await request.project({
        'input': [
          {
            'type': 'function_call_output',
            'call_id': 'read',
            'output': content.responsesOutput,
          },
        ],
      });
      final parts = wire['input'][0]['output'] as List;
      final image = parts.whereType<Map>().singleWhere(
        (part) => part['type'] == 'input_image',
      );
      expect(image['image_url'], startsWith('data:image/png;base64,iVBOR'));
      yield 0;
    }).drain<void>();
  });

  test(
    'composer paths reuse image references and leave other media untouched',
    () {
      final user = ChatMessage(
        id: 'user',
        role: 'user',
        conversationId: 'chat',
        parts: [ImagePart(uri: '/tmp/photo')],
      );
      final request = RequestImageContext(
        settings: const ImageContextSettings(),
        images: RequestImageContext.collect([user]),
        latestUserId: user.id,
      );
      final paths = request.preparePaths([
        '/tmp/photo',
        '/tmp/recording',
        '/tmp/movie.mp4',
      ]);
      expect(paths.first, request.images.single.reference);
      expect(paths.skip(1), ['/tmp/recording', '/tmp/movie.mp4']);
      expect(request.preparePaths(paths), paths);
      expect(request.images.length, 1);
    },
  );

  test(
    'discovery is scoped and paginated; a text-only preview includes no image payloads',
    () async {
      final items = [for (var i = 0; i < 35; i++) image(i)];
      final request = RequestImageContext(
        settings: const ImageContextSettings(allowRecall: true),
        images: items,
      );
      request.activeHandles.addAll(items.map((im) => im.handle));
      expect(
        (jsonDecode(request.readImage('').content)['images'] as List).length,
        30,
      );
      expect(jsonDecode(request.readImage('').content)['next_offset'], 30);
      expect(
        (jsonDecode(request.readImage('', offset: 30).content)['images']
                as List)
            .length,
        5,
      );
      expect(
        (jsonDecode(
                  request.readImage('', allowedMessages: {'m1'}).content,
                )['images']
                as List)
            .single['image_id'],
        items[1].handle,
      );
      expect(
        request.readImage(items[0].handle, allowedMessages: {}).metadata,
        isNull,
      );
      final textOnly = RequestImageContext(
        settings: const ImageContextSettings(),
        images: items,
        canImageInput: false,
      )..activeHandles.addAll(items.map((im) => im.handle));
      expect(
        (await textOnly.preview()).any((image) => image.included),
        isFalse,
      );
    },
  );

  test(
    'every native protocol projects the same plan without mutating source, text or signatures',
    () async {
      for (final protocol in ['chat', 'responses', 'claude', 'gemini']) {
        var loads = 0;
        final images = [for (var i = 0; i < 13; i++) image(i)];
        final request = RequestImageContext(
          settings: const ImageContextSettings(
            automatic: true,
            historyImageLimit: 12,
          ),
          images: images,
          loader: (_) async {
            loads++;
            return pixels;
          },
        );
        Map<String, dynamic> pixel(ChatContextImage im) => switch (protocol) {
          'chat' => {
            'type': 'image_url',
            'image_url': {'url': im.reference},
          },
          'responses' => {'type': 'input_image', 'image_url': im.reference},
          'claude' => {
            'type': 'image',
            'source': {
              'type': 'base64',
              'media_type': 'image/png',
              'data': im.reference.split(',').last,
            },
          },
          _ => {
            'inlineData': {
              'mimeType': 'image/png',
              'data': im.reference.split(',').last,
            },
          },
        };
        final body = <String, dynamic>{
          if (protocol == 'responses')
            'input': [
              for (final im in images)
                {
                  'type': 'function_call_output',
                  'call_id': im.toolCallId,
                  'output': [
                    {'type': 'input_text', 'text': 'original'},
                    pixel(im),
                  ],
                },
            ],
          if (protocol == 'gemini')
            'contents': [
              for (final im in images)
                {
                  'role': 'user',
                  'parts': [
                    {
                      'functionResponse': {
                        'name': 'screenshot',
                        'id': im.toolCallId,
                        'response': {'text': 'original'},
                      },
                    },
                    pixel(im),
                  ],
                },
            ],
          if (protocol == 'claude')
            'messages': [
              {
                'role': 'assistant',
                'content': [
                  {
                    'type': 'thinking',
                    'thinking': 'thought',
                    'signature': 'signed',
                  },
                ],
              },
              {
                'role': 'user',
                'content': [
                  for (final im in images)
                    {
                      'type': 'tool_result',
                      'tool_use_id': im.toolCallId,
                      'content': [
                        {'type': 'text', 'text': 'original'},
                        pixel(im),
                      ],
                    },
                ],
              },
            ],
          if (protocol == 'chat')
            'messages': [
              for (final im in images) ...[
                {
                  'role': 'tool',
                  'tool_call_id': im.toolCallId,
                  'content': 'original',
                },
                {
                  'role': 'user',
                  'content': [
                    {
                      'type': 'text',
                      'text':
                          'Image returned by screenshot (${im.toolCallId}):',
                    },
                    pixel(im),
                  ],
                },
              ],
            ],
        };
        final original = jsonEncode(body);
        final result = await request.project(body);
        expect(loads, 10, reason: protocol);
        expect(jsonEncode(body), original);
        final encoded = jsonEncode(result);
        expect('YWJj'.allMatches(encoded).length, 10, reason: protocol);
        expect(encoded, isNot(contains('kelivo-image-ref:')));
        expect('omitted'.allMatches(encoded).length, 3, reason: protocol);
        expect('original'.allMatches(encoded).length, 13, reason: protocol);
        if (protocol == 'chat') {
          final messages = result['messages'] as List;
          expect(messages.where((m) => m['role'] == 'tool').length, 13);
          expect(messages.where((m) => m['role'] == 'user').length, 10);
          expect(messages.first['content'], contains('omitted'));
        }
        if (protocol == 'claude') expect(encoded, contains('signed'));
        expect(
          jsonEncode(await request.project(body)),
          encoded,
          reason: 'retry is deterministic',
        );
        expect(loads, 10, reason: 'no repeated reads');
      }
    },
  );

  test(
    'the 21st screenshot preserves the previous request prefix by default',
    () async {
      final originals = [for (var i = 0; i < 20; i++) image(i)];
      final request = RequestImageContext(
        settings: const ImageContextSettings(),
        images: originals,
        loader: (_) async => pixels,
        targetMessageId: 'm20',
      );
      final input = [
        for (final im in originals)
          {
            'type': 'function_call_output',
            'call_id': im.toolCallId,
            'output': [
              {'type': 'input_image', 'image_url': im.reference},
            ],
          },
      ];
      final before = await request.project({'input': input});
      expect('YWJj'.allMatches(jsonEncode(before)).length, 20);
      await request.run(() async* {
        final content = await ToolResultContent.read(
          'screenshot',
          'new text',
          toolCallId: 'call20',
          metadata: {
            kMcpResultMetadataKey: mcpResultMetadata([pixels]),
          },
        );
        input.add({
          'type': 'function_call_output',
          'call_id': 'call20',
          'output': content.responsesOutput,
        });
        yield 0;
      }).drain<void>();
      final after = await request.project({'input': input});
      final items = after['input'] as List;
      expect(items, hasLength(21));
      expect(items.take(20).toList(), before['input']);
      expect('YWJj'.allMatches(jsonEncode(after)).length, 21);
    },
  );

  test(
    'old user attachment recall is scoped and becomes a new tool occurrence',
    () async {
      final owner = ChatMessage(
        id: 'user',
        conversationId: 'chat',
        role: 'user',
        parts: [ImagePart(uri: pixels)],
      );
      final request = RequestImageContext(
        settings: const ImageContextSettings(allowRecall: true),
        images: RequestImageContext.collect([owner]),
        targetMessageId: 'assistant',
        loader: (_) async => pixels,
      );
      final original = request.images.single;
      expect(request.readImage('/etc/private.png').metadata, isNull);
      expect(request.readImage('img_foreign').metadata, isNull);
      final restored = request.readImage(original.handle);
      await request.run(() async* {
        final result = await ToolResultContent.read(
          'view_image',
          restored.content,
          metadata: restored.metadata,
          toolCallId: 'read-1',
        );
        final body = await request.project({
          'input': [
            {
              'type': 'function_call_output',
              'call_id': 'read-1',
              'output': result.responsesOutput,
            },
          ],
        });
        expect(jsonEncode(body), contains('YWJj'));
        expect(request.images.last.handle, isNot(original.handle));
        yield 0;
      }).drain<void>();
      final cleared = RequestImageContext(
        settings: const ImageContextSettings(allowRecall: true),
        images: [],
      );
      expect(cleared.readImage(original.handle).metadata, isNull);
    },
  );

  test(
    'Chat Completions builder preserves call pairing and moves omissions to tool text',
    () async {
      final images = [for (var i = 0; i < 13; i++) image(i)];
      final request = RequestImageContext(
        settings: const ImageContextSettings(
          automatic: true,
          historyImageLimit: 12,
        ),
        images: images,
        loader: (_) async => pixels,
      );
      final source = <Map<String, dynamic>>[
        {'role': 'user', 'content': 'draw'},
        for (var i = 0; i < 13; i++) ...[
          {
            'role': 'assistant',
            'content': '',
            'tool_calls': [
              {
                'id': 'call$i',
                'type': 'function',
                'function': {'name': 'drawing', 'arguments': '{}'},
              },
            ],
          },
          {
            'role': 'tool',
            'name': 'drawing',
            'tool_call_id': 'call$i',
            'content': 'text$i',
            'metadata': {
              imageContextOwnerKey: 'm$i',
              kMcpResultMetadataKey: mcpResultMetadata([pixels]),
            },
          },
        ],
      ];
      await request.run(() async* {
        final messages = await buildOpenAIChatCompletionMessages(
          source,
          nativeInputs: NativeInputAttachments(
            config: ProviderConfig(
              id: 'test',
              enabled: true,
              name: 'test',
              apiKey: '',
              baseUrl: 'http://test',
            ),
            spec: ModelSpec(id: 'test', displayName: 'test'),
            protocol: NativeInputProtocol.chatCompletions,
          ),
          canImageInput: true,
          allowRemoteImages: true,
          reasoningReplay: ReasoningReplayPolicy.all,
        );
        final body = await request.project({'messages': messages});
        final sent = body['messages'] as List;
        expect(sent.where((m) => m['role'] == 'tool').length, 13);
        expect(sent.where((m) => m['tool_calls'] != null).length, 13);
        expect(sent.where((m) => m['role'] == 'user').length, 11);
        expect(jsonEncode(body), isNot(contains('kelivo-image-ref:')));
        yield 0;
      }).drain<void>();
    },
  );

  test(
    'no images removed before the threshold; arbitrary JSON is not inspected',
    () async {
      final im = image(0);
      final request = RequestImageContext(
        settings: const ImageContextSettings(automatic: true),
        images: [im],
        loader: (_) async => pixels,
      );
      final body = {
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': 'Attached file / Path: unchanged'},
              {
                'type': 'image_url',
                'image_url': {'url': im.reference},
              },
            ],
          },
        ],
        'tools': [
          {
            'arguments': {
              'image_url': {'url': im.reference},
            },
          },
        ],
      };
      final projected = await request.project(body);
      expect(projected['tools'], body['tools']);
      expect(((projected['messages'] as List).first['content'] as List).first, {
        'type': 'text',
        'text': 'Attached file / Path: unchanged',
      });
    },
  );
}
