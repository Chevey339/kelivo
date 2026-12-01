import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/context_operation.dart';
import 'package:Kelivo/core/services/storage/storage_attachment_usage.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/services/api/request_image_context.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/storage/attachment_file_lock.dart';
import 'package:Kelivo/core/services/storage/storage_image_source.dart';
import 'package:Kelivo/core/services/storage/storage_usage_service.dart';
import 'package:Kelivo/features/browser/models/browser_tool_presentation.dart';
import 'package:Kelivo/shared/markdown/tool_result_images.dart';
import 'package:Kelivo/utils/mcp_structured_image.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';

import '../../../support/storage_images_test_fixture.dart';

AttachmentReferenceReader _temporaryPhoto(String uri) =>
    () => {
      uri: {'temp': 'Temp'},
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late StorageImagesFixture fixture;
  late ChatDatabaseRepository repo;
  late File photo;
  late String uri;
  setUp(() async {
    fixture = await StorageImagesFixture.create();
    repo = ChatDatabaseRepository(fixture.database);
    photo = await fixture.file('upload/chat.png');
    uri = SandboxPathResolver.canonicalize(photo.path);
  });
  tearDown(() => fixture.dispose());

  Future<StorageFileEntry> list() async =>
      (await StorageUsageService.listUploadEntries(
        images: true,
      )).singleWhere((e) => e.path == photo.path);
  Future<ChatMessage> message(
    String title,
    List<MessagePart> parts, {
    bool streaming = false,
  }) async {
    final conversation = Conversation(title: title);
    await repo.putConversation(conversation);
    final message = ChatMessage(
      role: 'user',
      conversationId: conversation.id,
      parts: parts,
      isStreaming: streaming,
    );
    await repo.putMessage(message);
    return message;
  }

  Future<bool> remove(StorageFileEntry confirmed) async =>
      (await StorageUsageService.removeChatImage(
        confirmed,
        deletedLabel: 'Image deleted',
      )).deleted;

  test(
    'one mixed batch detaches both images in original and fork, but keeps the avatar and unselected duplicate',
    () async {
      final second = await fixture.file('upload/second.png');
      final unused = await fixture.file('avatars/unused.png');
      final avatar = await fixture.file('avatars/current.png');
      final keep = await fixture.file('upload/keep.png');
      await fixture.assistants([
        {'id': 'owner', 'name': 'A', 'avatar': avatar.path},
      ]);
      final chat = ChatService(existingRepository: repo);
      await chat.init();
      addTearDown(chat.close);
      await chat.runAssetReferenceMaintenance();
      final c = await chat.createConversation(title: 'Original');
      await chat.addMessage(
        conversationId: c.id,
        role: 'user',
        parts: [
          const TextPart('before'),
          ImagePart(uri: uri),
          ImagePart(uri: second.path),
          ImagePart(uri: keep.path),
          const TextPart('after'),
        ],
      );
      final fork = (await chat.duplicateConversation(c.id))!;
      final entries = (await StorageUsageService.readUploadFiles()).images;
      var reviews = 0;
      final result = (await StorageUsageService.removeChatImages(
        entries.where((e) => e.path != keep.path),
        deletedLabel: 'Image deleted',
        confirm: (preview) async {
          reviews++;
          expect(preview.count, 3);
          expect(preview.conversations, {c.id, fork.id});
          return true;
        },
      ))!;
      expect(reviews, 1);
      expect(result.paths, {photo.path, second.path, unused.path});
      expect(result.conversations, {c.id, fork.id});
      expect(result.changedRevisions, hasLength(2));
      for (final id in result.changedRevisions) {
        final parts = (await repo.getMessage(id))!.parts;
        expect(parts.first, const TextPart('before'));
        expect(parts.last, const TextPart('after'));
        expect(parts.sublist(1, 3), [ImagePart.deleted, ImagePart.deleted]);
        expect((parts[3] as ImagePart).unavailable, isFalse);
      }
      expect(await keep.readAsBytes(), [1, 2, 3]);
      expect(avatar.existsSync(), isTrue);
      expect(unused.existsSync(), isFalse);
    },
  );

  test(
    'revalidates changes during confirmation without granting new chat owners',
    () async {
      final other = await fixture.file('upload/other.png');
      await message('Original', [
        ImagePart(uri: uri),
        ImagePart(uri: other.path),
      ]);
      final files = (await StorageUsageService.readUploadFiles()).images;
      final result = (await StorageUsageService.removeChatImages(
        files,
        deletedLabel: 'Image deleted',
        confirm: (preview) async {
          expect(preview.conversations, hasLength(1));
          await message('New owner', [ImagePart(uri: uri)]);
          return true;
        },
      ))!;
      expect(result.paths, {other.path});
      expect(photo.existsSync(), isTrue);
    },
  );

  test(
    'a failed batch commit restores every original and every message part',
    () async {
      final other = await fixture.file('upload/other.png');
      final msg = await message('Both', [
        ImagePart(uri: uri),
        ImagePart(uri: other.path),
      ]);
      final files = (await StorageUsageService.readUploadFiles()).images;
      await fixture.database.customStatement(
        "CREATE TRIGGER stop_batch BEFORE UPDATE OF payload ON message_part_rows BEGIN SELECT RAISE(ABORT,'write failed'); END",
      );
      await expectLater(
        StorageUsageService.removeChatImages(
          files,
          deletedLabel: 'Image deleted',
          confirm: (_) async => true,
        ),
        throwsA(isA<Exception>()),
      );
      expect(await other.readAsBytes(), [1, 2, 3]);
      expect(await photo.readAsBytes(), [1, 2, 3]);
      expect((await repo.getMessage(msg.id))!.parts, msg.parts);
    },
  );

  test(
    'explicit removal detaches only the selected PNG in every fork and preserves other uploads and their pixels',
    () async {
      final chat = ChatService(existingRepository: repo);
      await chat.init();
      addTearDown(chat.close);
      await chat.runAssetReferenceMaintenance();
      final unrelated = await fixture.file('upload/other.png');
      final original = await chat.createConversation(title: 'Original');
      final msg = await chat.addMessage(
        conversationId: original.id,
        role: 'user',
        parts: [
          const TextPart('Keep the text'),
          ImagePart(uri: uri),
          ImagePart(uri: unrelated.path),
        ],
      );
      final fork = (await chat.duplicateConversation(original.id))!;
      final entry = await list();
      expect(entry.conversations.keys.toSet(), {original.id, fork.id});
      expect(
        await StorageUsageService.deleteUploadFiles([photo.path], images: true),
        0,
      );
      final copy = await fixture.file(
        'sessions/${original.id}/attachments/chat.png',
      );
      await fixture.file(
        'sessions/${original.id}/.attachment-index.json',
        utf8.encode(
          jsonEncode({
            uri: {'name': 'chat.png'},
          }),
        ),
      );
      final result = await StorageUsageService.removeChatImage(
        entry,
        deletedLabel: 'Image deleted',
      );
      expect(result.deleted, isTrue);
      await chat.refreshRemovedChatImage(
        entry.conversations.keys,
        result.changedRevisions,
      );
      expect(result.changedRevisions, contains(msg.id));
      expect(result.changedRevisions, hasLength(2));
      for (final revision in result.changedRevisions) {
        final stored = (await repo.getMessage(revision))!;
        expect(stored.parts[0], const TextPart('Keep the text'));
        expect(stored.parts[1], ImagePart.deleted);
        expect((stored.parts[2] as ImagePart).unavailable, isFalse);
        expect(
          RequestImageContext.collect([stored]).where((i) => i.unavailable),
          hasLength(1),
        );
      }
      expect(photo.existsSync(), isFalse);
      expect(copy.existsSync(), isFalse);
      expect(unrelated.existsSync(), isTrue);
      await chat.runAssetReferenceMaintenance();
      expect(await repo.hasPendingAssetReferenceSync(), isFalse);
    },
  );

  test(
    'tool observations keep sibling image ordinals and original arguments, and Markdown keeps text and literal code',
    () async {
      final other = await fixture.file('images/mcp_img_other.png');
      final event = {
        'name': 'view_image',
        'arguments': {'path': uri},
        'content': 'Result ![preview]($uri)',
        'metadata': {
          'chatImage': {
            'version': 1,
            'sourceKey': 'original|part:1',
            'directAsset': true,
            'mime': 'image/png',
          },
          'mcpResult': {
            'version': 1,
            'imageUris': [uri, other.path],
          },
        },
      };
      final msg = await message('Chat', [
        TextPart('Before ![one]($uri) after, `![sample]($uri)`'),
        ToolCallPart(jsonEncode(event)),
      ]);
      expect(await remove(await list()), isTrue);
      final parts = (await repo.getMessage(msg.id))!.parts;
      expect(
        (parts.first as TextPart).text,
        'Before Image deleted after, `![sample]($uri)`',
      );
      final tool = jsonDecode((parts.last as ToolCallPart).payloadJson);
      expect(tool['arguments'], event['arguments']);
      expect(tool['content'], 'Result Image deleted');
      expect(tool['metadata']['mcpResult']['imageUris'], [
        ImagePart.deleted.uri,
        other.path,
      ]);
      expect(other.existsSync(), isTrue);
    },
  );

  test(
    'old tool results detach selected images, keep sibling positions and open the source chat',
    () async {
      photo = await fixture.file('images/mcp_img_old.png');
      uri = SandboxPathResolver.canonicalize(photo.path);
      final keep = await fixture.file('images/mcp_img_keep.png');
      final chats = <ChatMessage>[];
      for (final content in [
        encodeLegacyMcpToolResultEnvelope(
          text: 'Caption\n```\nopen fence',
          imageUris: [uri, keep.path],
        ),
        'Caption\n```\nopen fence\n${encodeMcpStructuredImage(photo.path)}\n${encodeMcpStructuredImage(keep.path)}',
      ]) {
        final msg = await message('Tool', [
          ToolCallPart(jsonEncode({'name': 'tool', 'content': content})),
        ]);
        chats.add(msg);
        final source = await findStorageImageSource(
          path: photo.path,
          conversationId: msg.conversationId,
          isCurrent: () => true,
        );
        expect(source.messageId, msg.id);
      }
      final owners = {for (final msg in chats) msg.conversationId};
      final entry = await list();
      expect(entry.conversations.keys.toSet(), owners);
      final result = await StorageUsageService.removeChatImages(
        [entry],
        deletedLabel: 'Image deleted',
        confirm: (preview) async {
          expect(preview.conversations, owners);
          return true;
        },
      );
      expect(result!.changedRevisions, {for (final msg in chats) msg.id});
      for (final msg in chats) {
        final part =
            (await repo.getMessage(msg.id))!.parts.single as ToolCallPart;
        final event = jsonDecode(part.payloadJson);
        expect(event['metadata'][kMcpResultMetadataKey]['imageUris'], [
          ImagePart.deleted.uri,
          keep.path,
        ]);
        final markdown = toolResultContentForModel(event['content']);
        expect(markdown, startsWith('Caption'));
        final (caption, images) = parseToolResultImages(
          event['content'],
          metadata: event['metadata'],
        );
        expect(caption, 'Caption\n```\nopen fence\nImage deleted');
        expect(images, contains(keep.path));
        expect(
          markdown,
          endsWith(
            'Image deleted\n![](${encodeMarkdownImageDestination(keep.path)})',
          ),
        );
        expect(markdown, isNot(contains('mcp_img_old.png')));
      }
      expect(await keep.exists(), isTrue);
      photo = keep;
      expect(await remove(await list()), isTrue);
      for (final msg in chats) {
        final part =
            (await repo.getMessage(msg.id))!.parts.single as ToolCallPart;
        final event = jsonDecode(part.payloadJson);
        expect(event['metadata'][kMcpResultMetadataKey]['imageUris'], [
          ImagePart.deleted.uri,
          ImagePart.deleted.uri,
        ]);
        final markdown = toolResultContentForModel(event['content']);
        expect(markdown, endsWith('Image deleted\nImage deleted'));
        expect(markdown, isNot(contains('mcp_img_keep.png')));
      }
    },
  );

  test(
    'removing a browser screenshot preserves page details and clears its preview',
    () async {
      photo = await fixture.file('images/mcp_img_browser.png');
      uri = SandboxPathResolver.canonicalize(photo.path);
      final page = {
        'url': 'https://example.com',
        'title': 'Example',
        'content': 'Literal ![]($uri)',
      };
      final observation = jsonEncode({'ok': true, 'page': page});
      final msg = await message('Browse', [
        ToolCallPart(
          jsonEncode({
            'name': 'browser',
            'arguments': {'action': 'screenshot'},
            'content': '$observation\n![]($uri)',
            'metadata': {
              'browser': {'previewImage': uri},
              kMcpResultMetadataKey: mcpResultMetadata([uri]),
            },
          }),
        ),
      ]);
      expect(await remove(await list()), isTrue);
      final part =
          (await repo.getMessage(msg.id))!.parts.single as ToolCallPart;
      final event = jsonDecode(part.payloadJson);
      final action = BrowserToolAction(
        id: 'screenshot',
        arguments: event['arguments'],
        content: event['content'],
        metadata: event['metadata'],
      );
      expect(event['content'], '$observation\nImage deleted');
      expect(action.page, page);
      expect(action.hasPage, isTrue);
      expect(action.previewImage, isNull);
    },
  );

  test(
    'angle-bracket links to absolute paths with spaces count in the preview and retain their caption',
    () async {
      photo = await fixture.file('upload/one space.png');
      final msg = await message('Links', [TextPart('[open](<${photo.path}>)')]);
      final entry = await list();
      expect(entry.conversations.keys.toSet(), {msg.conversationId});
      final result = await StorageUsageService.removeChatImages(
        [entry],
        deletedLabel: 'Image deleted',
        confirm: (preview) async {
          expect(preview.conversations, {msg.conversationId});
          return true;
        },
      );
      expect(result!.paths, {photo.path});
      expect((await repo.getMessage(msg.id))!.content, 'open (Image deleted)');
    },
  );

  test(
    'a same-size replacement with the original mtime survives confirmation',
    () async {
      final msg = await message('Original', [ImagePart(uri: uri)]);
      final entry = await list();
      final result = await StorageUsageService.removeChatImages(
        [entry],
        deletedLabel: 'Image deleted',
        confirm: (_) async {
          await photo.writeAsBytes([4, 5, 6]);
          await photo.setLastModified(entry.modifiedAt);
          return true;
        },
      );
      expect(result!.paths, isEmpty);
      expect(result.changedRevisions, isEmpty);
      expect(await photo.readAsBytes(), [4, 5, 6]);
      expect((await repo.getMessage(msg.id))!.parts, msg.parts);
    },
  );

  test(
    'removal preserves Markdown and HTML captions, nested pictures, code and unrelated links',
    () async {
      final keep = await fixture.file('upload/keep.png');
      final keepUri = SandboxPathResolver.canonicalize(keep.path);
      final msg = await message('Links', [
        TextPart(
          'Before [**view**]($uri) and <a href="$uri">photo</a>. '
          '[![keep]($keepUri)]($uri) and [other]($keepUri). `[sample]($uri)`',
        ),
      ]);
      expect(await remove(await list()), isTrue);
      expect(
        (await repo.getMessage(msg.id))!.content,
        'Before **view** (Image deleted) and photo (Image deleted). '
        '![keep]($keepUri) (Image deleted) and [other]($keepUri). `[sample]($uri)`',
      );
      expect(keep.existsSync(), isTrue);
    },
  );

  test(
    'confirmation cannot authorize a newly affected chat or a replacement file',
    () async {
      final msg = await message('First', [ImagePart(uri: uri)]);
      final first = await list();
      await message('Second', [ImagePart(uri: uri)]);
      expect(await remove(first), isFalse);
      final both = await list();
      await photo.writeAsBytes([1, 2, 3, 4]);
      expect(await remove(both), isFalse);
      expect(
        (await repo.getMessage(msg.id))!.parts.single,
        ImagePart(uri: uri),
      );
      expect(photo.existsSync(), isTrue);
    },
  );

  test('failed history commit restores the original file and message', () async {
    final msg = await message('First', [ImagePart(uri: uri)]);
    final entry = await list();
    await fixture.database.customStatement(
      "CREATE TRIGGER abort_removal BEFORE UPDATE OF payload ON message_part_rows BEGIN SELECT RAISE(ABORT,'write failed'); END",
    );
    await expectLater(remove(entry), throwsA(isA<Exception>()));
    expect(await photo.readAsBytes(), [1, 2, 3]);
    expect((await repo.getMessage(msg.id))!.parts.single, ImagePart(uri: uri));
    await fixture.database.customStatement('DROP TRIGGER abort_removal');
    // Restoring the staged file changes its status timestamp. The gallery
    // refresh after a failed deletion supplies a fresh selection for retry.
    expect(await remove(await list()), isTrue);
  });

  test(
    'recovery restores staged originals and discards committed bytes',
    () async {
      const token = '1e2b7cf8-6b01-4943-8f24-231d20870349';
      final stage = File(
        '${fixture.root.path}/.kelivo-pending-chat-image-$token',
      );
      await photo.rename(stage.path);
      await fixture.database.customStatement(
        'INSERT INTO chat_storage_meta_rows(key,value) VALUES (?,?)',
        [
          ChatStorageMetaKeys.pendingImageRemoval,
          jsonEncode({'token': token, 'source': 'upload/chat.png'}),
        ],
      );
      await recoverStoredChatImageRemoval(fixture.root.path);
      expect(await photo.readAsBytes(), [1, 2, 3]);
      expect(stage.existsSync(), isFalse);
      await photo.rename(stage.path);
      await fixture.database.customStatement(
        'INSERT INTO chat_storage_meta_rows(key,value) VALUES (?,?)',
        [
          ChatStorageMetaKeys.pendingImageRemoval,
          jsonEncode({'token': token}),
        ],
      );
      await recoverStoredChatImageRemoval(fixture.root.path);
      expect(photo.existsSync(), isFalse);
      expect(stage.existsSync(), isFalse);
    },
  );

  test(
    'interrupted batch restores all available destinations and retries just the occupied one',
    () async {
      const first = '1e2b7cf8-6b01-4943-8f24-231d20870349';
      const next = '2e2b7cf8-6b01-4943-8f24-231d20870349';
      final other = await fixture.file('upload/other.png', [4]);
      final held = await photo.rename(
        '${fixture.root.path}/.kelivo-pending-chat-image-$first',
      );
      await other.rename(
        '${fixture.root.path}/.kelivo-pending-chat-image-$next',
      );
      await photo.writeAsBytes([99]);
      await fixture.database.customStatement(
        'INSERT INTO chat_storage_meta_rows(key,value) VALUES (?,?)',
        [
          ChatStorageMetaKeys.pendingImageRemoval,
          jsonEncode({
            'token': first,
            'source': 'upload/chat.png',
            'additional': [
              {'token': next, 'source': 'upload/other.png'},
            ],
          }),
        ],
      );
      await recoverStoredChatImageRemoval(fixture.root.path);
      expect(await other.readAsBytes(), [4]);
      expect(await photo.readAsBytes(), [99]);
      expect(await held.readAsBytes(), [1, 2, 3]);
      final pending = await fixture.database
          .customSelect(
            "SELECT value FROM chat_storage_meta_rows WHERE key='${ChatStorageMetaKeys.pendingImageRemoval}'",
          )
          .getSingle();
      expect(jsonDecode(pending.read<String>('value')), {
        'token': first,
        'source': 'upload/chat.png',
      });
      await photo.delete();
      await recoverStoredChatImageRemoval(fixture.root.path);
      expect(await photo.readAsBytes(), [1, 2, 3]);
      expect(held.existsSync(), isFalse);
    },
  );

  test(
    'a failed session copy sweep still publishes the deletion and retries on recovery',
    () async {
      final msg = await message('First', [ImagePart(uri: uri)]);
      final copy = await fixture.file(
        'sessions/${msg.conversationId}/attachments/chat.png',
      );
      final index = await fixture.file(
        'sessions/${msg.conversationId}/.attachment-index.json',
        [0xff, 0xfe],
      );
      final result = await StorageUsageService.removeChatImage(
        await list(),
        deletedLabel: 'Image deleted',
      );
      expect(result.deleted, isTrue);
      expect(result.copiesPending, isTrue);
      expect(result.changedRevisions, {msg.id});
      expect(photo.existsSync(), isFalse);
      expect(copy.existsSync(), isTrue);
      await index.writeAsString(
        jsonEncode({
          uri: {'name': 'chat.png'},
        }),
      );
      await recoverStoredChatImageRemoval(fixture.root.path);
      expect(copy.existsSync(), isFalse);
    },
  );

  test(
    'removing a primary hash path promotes the undisturbed duplicate',
    () async {
      final other = await fixture.file('upload/other.png');
      final otherUri = SandboxPathResolver.canonicalize(other.path);
      final survivor = await message('Other', [
        ImagePart(uri: otherUri, assetId: 'shared'),
      ]);
      final intended = await message('Target', [
        ImagePart(uri: uri, assetId: 'shared'),
      ]);
      for (final (msg, source) in [(survivor, otherUri), (intended, uri)]) {
        await repo.replaceMessageAssetReferences(
          conversationId: msg.conversationId,
          revisionId: msg.id,
          assets: [
            MessageAssetRegistration(
              assetId: 'shared',
              contentHash: 'shared',
              path: source,
              byteSize: 3,
              kind: 'image',
            ),
          ],
        );
      }
      // An older restored upload can leave a missing alias after the live one.
      await fixture.database.customStatement(
        "UPDATE asset_rows SET extras_json=? WHERE id='shared'",
        [
          jsonEncode({
            'localPaths': [otherUri, 'kelivo-file:///upload/gone.png'],
          }),
        ],
      );
      final entries = [await list()];
      final retained = await StorageUsageService.removeChatImages(
        entries,
        deletedLabel: 'Image deleted',
        confirm: (preview) async {
          expect(preview.conversations, {intended.conversationId});
          await other.delete();
          return true;
        },
      );
      expect(retained!.paths, isEmpty);
      expect(await photo.readAsBytes(), [1, 2, 3]);
      expect(
        (await repo.getMessage(intended.id))!.parts.single,
        ImagePart(uri: uri, assetId: 'shared'),
      );
      await other.writeAsBytes([1, 2, 3]);
      final overwritten = await StorageUsageService.removeChatImages(
        entries,
        deletedLabel: 'Image deleted',
        confirm: (_) async {
          final time = other.lastModifiedSync();
          await other.writeAsBytes([9, 8, 7]);
          await other.setLastModified(time);
          return true;
        },
      );
      expect(overwritten!.paths, isEmpty);
      expect(await photo.readAsBytes(), [1, 2, 3]);
      expect(await other.readAsBytes(), [9, 8, 7]);
      await other.writeAsBytes([1, 2, 3]);

      final nowShared = await StorageUsageService.removeChatImages(
        entries,
        deletedLabel: 'Image deleted',
        confirm: (preview) async {
          expect(preview.conversations, {intended.conversationId});
          await repo.putMessage(
            survivor.copyWith(
              parts: [ImagePart(uri: uri, assetId: 'shared')],
            ),
          );
          return true;
        },
      );
      expect(nowShared!.paths, isEmpty);
      expect(photo.existsSync(), isTrue);
      await repo.putMessage(survivor);
      final removed = await StorageUsageService.removeChatImages(
        entries,
        deletedLabel: 'Image deleted',
        confirm: (preview) async {
          expect(preview.conversations, {intended.conversationId});
          return true;
        },
      );
      expect(removed!.conversations, {intended.conversationId});
      expect(removed.paths, {photo.path});
      final asset = await fixture.database
          .customSelect("SELECT path FROM asset_rows WHERE id='shared'")
          .getSingle();
      expect(asset.read<String>('path'), otherUri);
      expect(
        (await repo.getMessage(survivor.id))!.parts.single,
        ImagePart(uri: otherUri, assetId: 'shared'),
      );
      expect(other.existsSync(), isTrue);
    },
  );

  test(
    'an active native compaction keeps its source and refuses removal',
    () async {
      final msg = await message('Frozen', [ImagePart(uri: uri)]);
      final op = ContextOperation(
        id: 'native',
        kind: ContextOperationKind.compress,
        anchorGroupId: msg.id,
        appliedAfterGroupId: msg.id,
        sourceGroups: [msg.id],
        dependencies: const [],
        createdAt: DateTime.now(),
        compressionDetails: const {
          'nativeCompaction': {
            'protocol': 'codex',
            'scope': 's',
            'modelId': 'm',
            'output': [
              {'type': 'compaction', 'encrypted_content': 'opaque'},
              {
                'role': 'user',
                'content': [
                  {
                    'type': 'input_image',
                    'image_url': 'data:image/png;base64,AQID',
                  },
                ],
              },
            ],
          },
        },
      );
      await fixture.database.customStatement(
        'INSERT INTO extension_entity_rows(kind,id,sort_order,payload,updated_at) VALUES (?,?,0,?,0)',
        [
          ContextOperation.entityKind,
          msg.conversationId,
          jsonEncode([op.toJson()]),
        ],
      );
      final result = await StorageUsageService.removeChatImage(
        await list(),
        deletedLabel: 'Image deleted',
      );
      expect(result.frozen, isTrue);
      expect(result.deleted, isFalse);
      expect(
        (await repo.getMessage(msg.id))!.parts.single,
        ImagePart(uri: uri),
      );
      expect(photo.existsSync(), isTrue);
      // A compressed new conversation has no local groups for the source.
      await fixture.database.customStatement(
        'DELETE FROM extension_entity_rows WHERE kind=?',
        [ContextOperation.entityKind],
      );
      final summary = await message('Copied summary', [
        const TextPart('Summary'),
      ]);
      final imported = op.copiedTo(
        summary,
        keepUserMessages: 0,
        sourceConversationId: msg.conversationId,
      );
      await fixture.database.customStatement(
        'INSERT INTO extension_entity_rows(kind,id,sort_order,payload,updated_at) VALUES (?,?,0,?,0)',
        [
          ContextOperation.entityKind,
          summary.conversationId,
          jsonEncode([imported.toJson()]),
        ],
      );
      expect(
        (await StorageUsageService.removeChatImage(
          await list(),
          deletedLabel: 'Image deleted',
        )).frozen,
        isTrue,
      );
      for (final type in ['function_call_output', 'custom_tool_call_output']) {
        final data = imported.toJson();
        data['compressionDetails'] = {
          ...imported.compressionDetails,
          'nativeCompaction': {
            ...imported.nativePayload!.toJson(),
            'output': [
              {'type': 'compaction', 'encrypted_content': 'opaque'},
              {
                'type': type,
                'call_id': 'c',
                'output': [
                  {
                    'type': 'input_image',
                    'image_url': 'data:image/png;base64,AQID',
                  },
                ],
              },
            ],
          },
        };
        await fixture.database.customStatement(
          'UPDATE extension_entity_rows SET payload=? WHERE kind=? AND id=?',
          [
            jsonEncode([data]),
            ContextOperation.entityKind,
            summary.conversationId,
          ],
        );
        expect(
          (await StorageUsageService.removeChatImage(
            await list(),
            deletedLabel: 'Image deleted',
          )).frozen,
          isTrue,
        );
      }
      expect(photo.existsSync(), isTrue);
    },
  );

  test(
    'appearance, draft, live temporary reference and active generation each protect a shared chat image',
    () async {
      final msg = await message('First', [ImagePart(uri: uri)]);
      final entry = await list();
      await fixture.assistants([
        {'id': 'a', 'name': 'A', 'avatar': uri},
      ]);
      expect(await remove(entry), isFalse);
      await fixture.assistants([]);
      await fixture.database.customStatement(
        "INSERT INTO extension_entity_rows(kind,id,sort_order,payload,updated_at) VALUES ('composerDraft','draft',0,?,0)",
        [
          jsonEncode({
            'attachments': [uri],
          }),
        ],
      );
      expect(await remove(entry), isFalse);
      await fixture.database.customStatement(
        "DELETE FROM extension_entity_rows WHERE kind='composerDraft'",
      );
      final owner = Object();
      AttachmentFileLock.registerTransientOwner(
        owner,
        capture: () => _temporaryPhoto(uri),
        active: () => false,
      );
      try {
        expect(await remove(entry), isFalse);
      } finally {
        AttachmentFileLock.unregisterTransientOwner(owner);
      }
      await message('Active', [const TextPart('generating')], streaming: true);
      expect(await remove(entry), isFalse);
      expect(
        (await repo.getMessage(msg.id))!.parts.single,
        ImagePart(uri: uri),
      );
      expect(photo.existsSync(), isTrue);
    },
  );
}
