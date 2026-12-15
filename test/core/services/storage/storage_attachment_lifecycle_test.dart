import 'package:Kelivo/core/services/storage/attachment_file_lock.dart';
import 'dart:async';
import 'dart:convert';
import 'package:image/image.dart' as img;
import 'package:Kelivo/core/services/mcp/mcp_image_snapshot.dart';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/attachment_retention.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/storage/storage_attachment_usage.dart';
import 'package:Kelivo/core/services/storage/storage_usage_service.dart';
import 'package:Kelivo/core/services/workspace/workspace_file_coordinator.dart';
import 'package:Kelivo/core/services/workspace/workspace_file_permissions.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';

import '../../../support/storage_images_test_fixture.dart';

class _AssetGcTestRepository extends ChatDatabaseRepository {
  _AssetGcTestRepository(super.db);

  Future<void> Function()? beforeValidateAssetGcClaim;

  @override
  Future<bool> isAssetGcClaimStillValid(AssetGcCandidate candidate) async {
    await beforeValidateAssetGcClaim?.call();
    return super.isAssetGcClaimStillValid(candidate);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late StorageImagesFixture fixture;
  late _AssetGcTestRepository repository;
  late ChatService chat;

  setUp(() async {
    fixture = await StorageImagesFixture.create();
    repository = _AssetGcTestRepository(fixture.database);
    chat = ChatService(existingRepository: repository);
    await chat.init();
    await chat.runAssetReferenceMaintenance();
    await chat.runAssetMaintenance();
  });
  tearDown(() async {
    await chat.close();
    await fixture.dispose();
  });

  Future<({File file, ChatMessage message})> upload() async {
    final file = await fixture.file('upload/shared.txt');
    final conversation = await chat.createConversation(title: 'Original');
    final message = await chat.addMessage(
      conversationId: conversation.id,
      role: 'user',
      parts: [
        FilePart(
          uri: SandboxPathResolver.canonicalize(file.path),
          name: 'shared.txt',
        ),
      ],
    );
    return (file: file, message: message);
  }

  Future<void> waitForAssetMaintenance() =>
      AttachmentFileLock.synchronized(() async {});

  test(
    'deleting plain text prunes index-only sessions with no tracked assets',
    () async {
      final conversation = await chat.createConversation(title: 'Text');
      final message = await chat.addMessage(
        conversationId: conversation.id,
        role: 'user',
        content: 'Hello',
      );
      final index = await fixture.file('sessions/empty/.attachment-index.json');
      final output = await fixture.file('sessions/other/outputs/keep.txt');
      expect(await repository.hasTrackedAssets(), isFalse);

      await chat.deleteMessage(message.id);

      expect(await index.parent.exists(), isFalse);
      expect(await output.exists(), isTrue);
    },
  );

  test(
    'zero days removes the last reference immediately and keeps a fork',
    () async {
      await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
      final source = await upload();
      final fork = (await chat.duplicateConversation(
        source.message.conversationId,
      ))!;
      final before = (await StorageUsageService.listUploadEntries(
        images: false,
      )).single;
      expect(before.conversations.keys.toSet(), {
        source.message.conversationId,
        fork.id,
      });
      expect(before.isInUse, isTrue);
      expect(
        await StorageUsageService.deleteUploadFiles([
          source.file.path,
        ], images: false),
        0,
      );
      await chat.deleteConversation(source.message.conversationId);
      await waitForAssetMaintenance();
      expect(source.file.existsSync(), isTrue);
      expect(
        (await StorageUsageService.listUploadEntries(
          images: false,
        )).single.conversations.keys,
        [fork.id],
      );
      await chat.deleteConversation(fork.id);
      await waitForAssetMaintenance();
      expect(source.file.existsSync(), isFalse);
    },
  );

  test(
    'zero days collects finished tool previews but keeps in-flight generations',
    () async {
      await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
      final saved = (await McpImageSnapshot.saveBytes(
        img.encodePng(img.Image(width: 2, height: 2)),
        deduplicate: true,
      ))!;
      final file = (await McpImageSnapshot.localFile(saved.uri))!;
      final original = await chat.createConversation(title: 'Browser');
      await chat.addMessage(
        conversationId: original.id,
        role: 'assistant',
        parts: [
          ToolCallPart(
            jsonEncode({
              'name': 'browser',
              'metadata': {
                'browser': {'previewImage': saved.uri},
              },
            }),
          ),
        ],
      );
      final other = await chat.createConversation(title: 'In flight');
      final pending = await chat.addMessage(
        conversationId: other.id,
        role: 'assistant',
        isStreaming: true,
      );
      await chat.deleteConversation(original.id);
      await waitForAssetMaintenance();
      expect(file.existsSync(), isTrue);
      expect(
        await StorageUsageService.deleteUploadFiles([file.path], images: true),
        0,
      );
      await chat.deleteMessage(pending.id);
      expect(file.existsSync(), isFalse);
    },
  );

  test('physical aliases are collected once', () async {
    await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
    final source = await upload();
    final hash = (await repository.getMessageImageContentHashes(
      source.message.id,
    ));
    // File references use the same content-addressed registry as images.
    final rows = await fixture.database
        .customSelect('SELECT id, content_hash FROM asset_rows')
        .get();
    expect(hash, isEmpty);
    await repository.registerAsset(
      id: rows.single.read<String>('id'),
      contentHash: rows.single.read<String>('content_hash'),
      path: source.file.path,
      byteSize: await source.file.length(),
    );
    await chat.deleteMessage(source.message.id);
    expect(source.file.existsSync(), isFalse);
  });

  test(
    'a missing original still cleans its unreferenced session copy',
    () async {
      await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
      final source = await upload();
      final copy = await fixture.file(
        'sessions/${source.message.conversationId}/attachments/shared.txt',
      );
      final index = await fixture.file(
        'sessions/${source.message.conversationId}/.attachment-index.json',
      );
      await index.writeAsString(
        jsonEncode({
          SandboxPathResolver.canonicalize(source.file.path): {
            'name': 'shared.txt',
          },
        }),
      );
      await source.file.delete();
      await chat.deleteMessage(source.message.id);
      expect(copy.existsSync(), isFalse);
    },
  );

  test(
    'manual source cleanup preserves a session copy held by a temporary chat',
    () async {
      final source = await fixture.file('upload/source.txt');
      final copy = await fixture.file(
        'sessions/session/attachments/source.txt',
      );
      final index = await fixture.file(
        'sessions/session/.attachment-index.json',
      );
      await index.writeAsString(
        jsonEncode({
          SandboxPathResolver.canonicalize(source.path): {'name': 'source.txt'},
        }),
      );
      expect(
        await StorageUsageService.deleteUploadFiles(
          [source.path],
          images: false,
          protectedPaths: {copy.path},
        ),
        1,
      );
      expect(copy.existsSync(), isTrue);
    },
  );

  test(
    'active responses protect direct uploads until the final reference is released',
    () async {
      await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
      final source = await upload();
      final pending = await chat.addMessage(
        conversationId: source.message.conversationId,
        role: 'assistant',
        isStreaming: true,
      );
      await chat.deleteMessage(source.message.id);
      expect(source.file.existsSync(), isTrue);
      expect(
        await StorageUsageService.deleteUploadFiles([
          source.file.path,
        ], images: false),
        0,
      );
      await chat.deleteMessage(pending.id);
      expect(source.file.existsSync(), isFalse);
    },
  );

  test(
    'completed temporary tool overlays retain shared browser images',
    () async {
      await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
      final file = await fixture.file('images/mcp_img_temporary.png');
      final uri = SandboxPathResolver.canonicalize(file.path);
      final event = <String, dynamic>{
        'name': 'browser',
        'metadata': {
          'browser': {'previewImage': uri},
        },
      };
      final original = await chat.createConversation(title: 'Original');
      await chat.addMessage(
        conversationId: original.id,
        role: 'assistant',
        parts: [ToolCallPart(jsonEncode(event))],
      );
      final temporary = await chat.createDraftConversation(
        temporary: true,
        title: 'Temporary',
      );
      final message = await chat.addMessage(
        conversationId: temporary.id,
        role: 'assistant',
      );
      await chat.setToolEvents(message.id, [event]);
      await chat.deleteConversation(original.id);
      await waitForAssetMaintenance();
      expect(file.existsSync(), isTrue);
      expect(
        await StorageUsageService.deleteUploadFiles([file.path], images: true),
        0,
      );
      final listed = (await StorageUsageService.listUploadEntries(
        images: true,
      )).single;
      expect(listed.conversations.keys, [temporary.id]);
      await chat.deleteConversation(temporary.id);
      await waitForAssetMaintenance();
      expect(file.existsSync(), isFalse);
    },
  );

  test(
    'reopened service recycles the last reference when leaving a temporary chat',
    () async {
      await chat.close();
      await chat.init();
      await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
      final source = await upload();
      final temporary = await chat.createDraftConversation(temporary: true);
      await chat.addMessage(
        conversationId: temporary.id,
        role: 'user',
        parts: [FilePart(uri: source.file.path, name: 'Shared')],
      );
      await chat.deleteConversation(source.message.conversationId);
      await waitForAssetMaintenance();
      expect(source.file.existsSync(), isTrue);
      chat.setCurrentConversation(null);
      for (var i = 0; i < 200 && source.file.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(source.file.existsSync(), isFalse);
    },
  );

  test(
    'temporary generation publication waits for an ongoing file cleanup',
    () async {
      final temporary = await chat.createDraftConversation(temporary: true);
      final lease = await AttachmentFileLock.acquire();
      var published = false;
      final message = chat
          .addMessage(
            conversationId: temporary.id,
            role: 'assistant',
            isStreaming: true,
          )
          .then((value) {
            published = true;
            return value;
          });
      await Future<void>.delayed(Duration.zero);
      expect(published, isFalse);
      expect(chat.hasTransientGeneration, isFalse);
      lease.release();
      await message;
      expect(chat.hasTransientGeneration, isTrue);
    },
  );

  test(
    'queued deadlines change with the preference and default to seven days',
    () async {
      final source = await upload();
      await chat.deleteMessage(source.message.id);
      final first = (await StorageUsageService.listUploadEntries(
        images: false,
      )).single;
      expect(first.isInUse, isFalse);
      expect(first.pendingDeletionAt, isNotNull);
      expect(first.pendingDeletionAt!.difference(DateTime.now()).inDays, 6);
      await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 30);
      await chat.runAssetMaintenance();
      final updated = (await StorageUsageService.listUploadEntries(
        images: false,
      )).single;
      expect(
        updated.pendingDeletionAt!.difference(first.pendingDeletionAt!),
        const Duration(days: 23),
      );
      await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
      await chat.runAssetMaintenance();
      expect(source.file.existsSync(), isFalse);
    },
  );

  test(
    'conversation deletion publishes before cleanup and drains all batches',
    () async {
      await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
      final conversation = await chat.createConversation(title: 'Batch');
      final files = <File>[];
      for (var index = 0; index < 55; index++) {
        files.add(await fixture.file('upload/$index.txt', [index]));
      }
      await chat.addMessage(
        conversationId: conversation.id,
        role: 'user',
        parts: [
          for (final file in files) FilePart(uri: file.path, name: 'File'),
        ],
      );
      var notifiedOfDeletion = false;
      chat.addListener(() {
        notifiedOfDeletion |= chat.getConversation(conversation.id) == null;
      });
      final lease = await AttachmentFileLock.acquire();
      final deletion = chat.deleteConversation(conversation.id);
      try {
        await deletion.timeout(const Duration(seconds: 5));
        expect(await repository.getConversation(conversation.id), isNull);
        expect(notifiedOfDeletion, isTrue);
        expect(files.every((file) => file.existsSync()), isTrue);
      } finally {
        lease.release();
        await deletion;
      }
      await waitForAssetMaintenance();
      expect(files.where((file) => file.existsSync()), isEmpty);
    },
  );

  test('closing skips post-delete cleanup queued behind a file lock', () async {
    await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
    final source = await upload();
    final lease = await AttachmentFileLock.acquire();
    Future<void>? closing;
    try {
      await chat.deleteConversation(source.message.conversationId);
      closing = chat.close();
      await closing.timeout(const Duration(seconds: 5));
    } finally {
      lease.release();
      await closing;
    }
    await waitForAssetMaintenance();
    expect(source.file.existsSync(), isTrue);

    await chat.init();
    await chat.runAssetMaintenance();
    expect(source.file.existsSync(), isFalse);
  });

  test(
    'closing finishes the active attachment and leaves the rest queued',
    () async {
      await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
      final conversation = await chat.createConversation(
        title: 'Two attachments',
      );
      final files = [
        await fixture.file('upload/first.txt', [1]),
        await fixture.file('upload/second.txt', [2]),
      ];
      await chat.addMessage(
        conversationId: conversation.id,
        role: 'user',
        parts: [
          for (final file in files) FilePart(uri: file.path, name: 'File'),
        ],
      );
      final started = Completer<void>();
      final resume = Completer<void>();
      repository.beforeValidateAssetGcClaim = () async {
        repository.beforeValidateAssetGcClaim = null;
        started.complete();
        await resume.future;
      };
      Future<void>? closing;
      try {
        await chat.deleteConversation(conversation.id);
        await started.future.timeout(const Duration(seconds: 5));
        closing = chat.close();
      } finally {
        resume.complete();
        await closing;
      }
      expect(files.where((file) => file.existsSync()), hasLength(1));

      await chat.init();
      await chat.runAssetMaintenance();
      expect(files.where((file) => file.existsSync()), isEmpty);
    },
  );

  test(
    'identical uploads at different paths are both recycled after the last reference',
    () async {
      await fixture.preferences.setInt(AttachmentRetention.preferenceKey, 0);
      final source = await upload();
      final copy = await fixture.file('upload/another.txt');
      final other = await chat.createConversation(title: 'Same bytes');
      await chat.addMessage(
        conversationId: other.id,
        role: 'user',
        parts: [FilePart(uri: copy.path, name: 'another.txt')],
      );
      await chat.deleteConversation(source.message.conversationId);
      await waitForAssetMaintenance();
      expect(copy.existsSync(), isTrue);
      await chat.deleteConversation(other.id);
      await waitForAssetMaintenance();
      expect(copy.existsSync(), isFalse);
      expect(source.file.existsSync(), isFalse);
    },
  );

  test(
    'manual cleanup rechecks unindexed references added after listing',
    () async {
      final file = await fixture.file('upload/new.txt');
      final listed = (await StorageUsageService.listUploadEntries(
        images: false,
      )).single;
      expect(listed.isInUse, isFalse);
      final conversation = Conversation(title: 'New reference');
      await repository.putConversation(conversation);
      await repository.putMessage(
        ChatMessage(
          role: 'user',
          conversationId: conversation.id,
          parts: [FilePart(uri: file.uri.toString(), name: 'New')],
        ),
      );
      expect(
        await StorageUsageService.deleteUploadFiles([file.path], images: false),
        0,
      );
      expect(file.existsSync(), isTrue);
    },
  );

  test('manual cleanup ignores the delay for unused attachments', () async {
    final source = await upload();
    await chat.deleteMessage(source.message.id);
    expect(source.file.existsSync(), isTrue);
    expect(
      await StorageUsageService.deleteUploadFiles([
        source.file.path,
      ], images: false),
      1,
    );
    expect(source.file.existsSync(), isFalse);
  });

  test(
    'session cleanup removes index-only roots and preserves referenced orphan outputs',
    () async {
      final conversation = await chat.createConversation(title: 'Still here');
      await fixture.file('sessions/${conversation.id}/.attachment-index.json', [
        123,
        125,
      ]);
      final empty = Directory(
        '${fixture.root.path}/sessions/${conversation.id}',
      );
      await Directory('${empty.path}/attachments').create();
      final output = await fixture.file('sessions/gone/outputs/keep.txt');
      await chat.addMessage(
        conversationId: conversation.id,
        role: 'user',
        parts: [FilePart(uri: output.path, name: 'Shared output')],
      );
      final removed = await StorageAttachmentUsage.cleanSessions(
        includeOrphans: true,
      );
      expect(removed.directories, 1);
      expect(empty.existsSync(), isFalse);
      expect(output.existsSync(), isTrue);
      expect(chat.getConversation(conversation.id), isNotNull);
    },
  );

  Future<Directory> restrictScratch(String id, {String mode = '000'}) async {
    final file = await fixture.file(
      'sessions/$id/tmp/docx/word/_rels/document.xml.rels',
    );
    final dir = file.parent;
    addTearDown(() async {
      if (dir.existsSync()) await Process.run('chmod', ['700', dir.path]);
    });
    expect((await Process.run('chmod', [mode, dir.path])).exitCode, 0);
    return dir;
  }

  test(
    'manual cleanup unlinks nested orphan links without counting their targets',
    () async {
      final source = await fixture.file('upload/draft-0.png');
      final index = await fixture.file('sessions/gone/.attachment-index.json');
      final copy = await fixture.file('sessions/gone/attachments/draft-0.png');
      final tmp = Directory('${index.parent.path}/tmp/nested')
        ..createSync(recursive: true);
      Link('${tmp.path}/source').createSync(source.path);
      Link('${tmp.path}/missing').createSync('missing-target');
      Link('${tmp.path}/loop').createSync('..');

      final result = await StorageUsageService.clearOrphanSessionFiles();

      expect(result.directories, 1);
      expect(result.failedDirectories, 0);
      expect(result.fileCount, 2);
      expect(result.bytes, 6);
      expect(copy.existsSync(), isFalse);
      expect(index.parent.existsSync(), isFalse);
      expect(source.readAsBytesSync(), [1, 2, 3]);
    },
    skip: Platform.isWindows,
  );

  test('link-only sessions are nonempty and require orphan approval', () async {
    final session = await chat.createConversation(title: 'Keep');
    final root = '${fixture.root.path}/sessions';
    final kept = Link('$root/${session.id}/link')
      ..createSync('missing', recursive: true);
    final orphan = Link('$root/gone/link')
      ..createSync('missing', recursive: true);

    expect((await StorageAttachmentUsage.cleanSessions()).directories, 0);
    expect(orphan.existsSync(), isTrue);
    final result = await StorageUsageService.clearOrphanSessionFiles();
    expect(result.directories, 1);
    expect(result.failedDirectories, 0);
    expect(orphan.parent.existsSync(), isFalse);
    expect(kept.existsSync(), isTrue);
  }, skip: Platform.isWindows);

  test(
    'manual cleanup repairs orphan directories only, preserving live and shared scratch',
    () async {
      final conversation = Conversation(title: 'Keep');
      await repository.putConversation(conversation);
      final live = await restrictScratch(conversation.id);
      final tempChat = await chat.createDraftConversation(temporary: true);
      final temporary = await restrictScratch(tempChat.id);
      final shared = await restrictScratch('shared');
      await repository.putMessage(
        ChatMessage(
          role: 'assistant',
          conversationId: conversation.id,
          content: '[Report](kelivo://chat/shared/outputs/report.txt)',
        ),
      );
      final orphan = await restrictScratch('gone');
      final readOnly = await restrictScratch('readonly', mode: '500');
      final other = await fixture.file('sessions/other/outputs/out.txt');

      final removed = await StorageUsageService.clearOrphanSessionFiles();

      expect(removed.directories, 3);
      expect(removed.failedDirectories, 0);
      expect(removed.fileCount, 3);
      expect(removed.bytes, 9);
      expect(orphan.existsSync(), isFalse);
      expect(readOnly.existsSync(), isFalse);
      expect(other.existsSync(), isFalse);
      for (final dir in [live, temporary, shared]) {
        expect(dir.existsSync(), isTrue);
        expect(dir.statSync().mode & 0x1ff, 0);
      }
    },
    skip: Platform.isWindows,
  );

  test(
    'a saved draft protects a linked output from a deleted conversation',
    () async {
      final report = await fixture.file('sessions/gone/outputs/report.txt');
      await fixture.database.customStatement(
        "INSERT INTO extension_entity_rows(kind,id,sort_order,payload,updated_at) VALUES ('composerDraft','draft',0,?,0)",
        [
          jsonEncode({
            'text': '[Report](kelivo://chat/gone/outputs/report.txt)',
          }),
        ],
      );
      final result = await StorageUsageService.clearOrphanSessionFiles();
      expect(result.directories, 0);
      expect(report.existsSync(), isTrue);
    },
  );

  test(
    'active generation blocks permission repair and orphan deletion',
    () async {
      final locked = await restrictScratch('running');
      final owner = Object();
      AttachmentFileLock.registerTransientOwner(
        owner,
        capture: () => null,
        active: () => true,
      );
      addTearDown(() => AttachmentFileLock.unregisterTransientOwner(owner));
      final removed = await StorageUsageService.clearOrphanSessionFiles();
      expect(removed.directories, 0);
      expect(locked.statSync().mode & 0x1ff, 0);
    },
    skip: Platform.isWindows,
  );

  test(
    'directory permission repair rejects a link in any path component',
    () async {
      final target = await restrictScratch('protected');
      final session = Directory('${fixture.root.path}/sessions/gone')
        ..createSync();
      final alias = Link('${session.path}/alias')
        ..createSync(target.parent.path);
      final leaf = Link('${session.path}/leaf')..createSync(target.path);
      for (final path in [leaf.path, '${alias.path}/_rels']) {
        expect(
          () => ensureSessionDirectoryAccess(session, Directory(path)),
          throwsA(isA<FileSystemException>()),
        );
        expect(target.statSync().mode & 0x1ff, 0);
      }
    },
    skip: Platform.isWindows,
  );

  test(
    'automatic cleanup skips unreadable trees and still prunes index-only sessions',
    () async {
      final locked = await restrictScratch('locked');
      final index = await fixture.file('sessions/empty/.attachment-index.json');
      final removed = await StorageAttachmentUsage.cleanSessions();
      expect(removed.directories, 1);
      expect(index.parent.existsSync(), isFalse);
      expect(locked.statSync().mode & 0x1ff, 0);
    },
    skip: Platform.isWindows,
  );

  test(
    'cross-conversation kelivo links protect orphaned session outputs',
    () async {
      final conversation = await chat.createConversation(
        title: 'Linked output',
      );
      final file = await fixture.file('sessions/deleted/outputs/report.txt');
      await chat.addMessage(
        conversationId: conversation.id,
        role: 'assistant',
        parts: [
          const TextPart('[Report](kelivo://chat/deleted/outputs/report.txt)'),
        ],
      );
      final cleanup = await StorageAttachmentUsage.cleanSessions(
        includeOrphans: true,
      );
      expect(cleanup.directories, 0);
      expect(file.existsSync(), isTrue);
      final usage = await StorageAttachmentUsage.load();
      expect(usage.conversationsFor(file.path).keys, [conversation.id]);
    },
  );

  for (final temporary in [false, true]) {
    test(
      'subtask citations protect files in the shared parent session (temporary=$temporary)',
      () async {
        final parent = temporary
            ? await chat.createDraftConversation(
                title: 'Temporary',
                temporary: true,
              )
            : await chat.createConversation(title: 'Parent');
        final origin = await chat.addMessage(
          conversationId: parent.id,
          role: 'assistant',
          content: 'Delegated',
        );
        final child = Conversation(
          title: 'Research',
          extras: {
            'subagent': {
              'parent': parent.id,
              'message': origin.id,
              'shareParentFiles': true,
            },
          },
        );
        await chat.createSubtasks(parent.id, origin.id, [child]);
        final file = await fixture.file(
          'sessions/${parent.id}/outputs/report.txt',
        );
        await chat.addMessage(
          conversationId: child.id,
          role: 'assistant',
          content: '[report](kelivo://chat/outputs/report.txt)',
        );
        await chat.addMessage(
          conversationId: parent.id,
          role: 'assistant',
          content: '[delivered](kelivo://chat/${child.id}/outputs/report.txt)',
        );
        final usage = await StorageAttachmentUsage.load();
        expect(usage.isInUse(file.path), isTrue);
        expect(usage.conversationsFor(file.path).keys.toSet(), {
          parent.id,
          child.id,
        });
        expect(
          usage.conversationsFor(
            '${fixture.root.path}/sessions/${child.id}/outputs/report.txt',
          ),
          isEmpty,
        );
      },
    );
  }

  test(
    'empty-folder cleanup waits for a tool writer and preserves its new file',
    () async {
      final conversation = await chat.createConversation(title: 'Working');
      final session = Directory(
        '${fixture.root.path}/sessions/${conversation.id}',
      );
      await session.create(recursive: true);
      late Future<SessionCleanupResult> cleanup;
      await WorkspaceFileCoordinator.run(session.path, () async {
        cleanup = StorageAttachmentUsage.cleanSessions();
        await fixture.file('sessions/${conversation.id}/outputs/new.txt');
      });
      expect((await cleanup).directories, 0);
      expect(File('${session.path}/outputs/new.txt').existsSync(), isTrue);
    },
  );

  test(
    'an empty root is checked again after a pending workspace writer',
    () async {
      final sessions = Directory('${fixture.root.path}/sessions');
      await sessions.create(recursive: true);
      final index = File('${sessions.path}/new/.attachment-index.json');
      late Future<SessionCleanupResult> cleanup;
      await WorkspaceFileCoordinator.run(sessions.path, () async {
        cleanup = StorageAttachmentUsage.cleanSessions(
          sessionsDirectory: sessions,
        );
        await index.parent.create();
        await index.writeAsString('{}');
      });
      expect((await cleanup).directories, 1);
      expect(index.parent.existsSync(), isFalse);
    },
  );
}
