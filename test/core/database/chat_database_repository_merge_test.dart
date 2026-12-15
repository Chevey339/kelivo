import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart' show Value;
import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/models/media_creation.dart';

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/image_context.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/quote_ref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  group('ChatDatabaseRepository merge snapshot', () {
    late Directory directory;
    late ChatDatabaseRepository live;
    late ChatDatabaseRepository source;
    late File sourceFile;
    var sourceClosed = false;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('kelivo_merge_test_');
      live = ChatDatabaseRepository.open(
        file: File('${directory.path}/live.sqlite'),
      );
      sourceFile = File('${directory.path}/source.sqlite');
      source = ChatDatabaseRepository.open(file: sourceFile);
      sourceClosed = false;
      await live.ensureReady();
      await source.ensureReady();
    });

    tearDown(() async {
      await live.close();
      if (!sourceClosed) await source.close();
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });

    Future<void> putConversation(
      ChatDatabaseRepository repository, {
      required String conversationId,
      required String title,
      required String messageId,
      required String content,
      String? chatModelProvider,
      String? chatModelId,
    }) {
      // Fixed instants: the fingerprint truncates timestamps to whole seconds,
      // so two DateTime.now() writes straddling a second boundary would stop
      // identical conversations from deduplicating.
      final anchor = DateTime.utc(2026, 8, 7, 12);
      return repository.putMigrationBatch(
        conversations: [
          Conversation(
            id: conversationId,
            title: title,
            createdAt: anchor,
            updatedAt: anchor,
            messageIds: [messageId],
            mcpServerIds: const ['server'],
            versionSelections: {messageId: 0},
            chatModelProvider: chatModelProvider,
            chatModelId: chatModelId,
          ),
        ],
        messages: [
          (
            message: ChatMessage(
              id: messageId,
              role: 'assistant',
              content: content,
              conversationId: conversationId,
              timestamp: anchor,
            ),
            messageOrder: 0,
          ),
        ],
        toolEventsByMessageId: {
          messageId: [
            {'id': 'tool', 'content': content},
          ],
        },
        geminiSignaturesByMessageId: {messageId: 'sig-$content'},
      );
    }

    /// Two messages whose text, reasoning and tool payloads differ. Both carry
    /// the same thought signature on purpose: a swapped-body variant must then
    /// differ only in which revision owns which part, leaving part grouping as
    /// the sole thing the fingerprint can tell them apart by.
    Future<void> putTwoMessageConversation(
      ChatDatabaseRepository repository, {
      required String conversationId,
      required String firstMessageId,
      required String secondMessageId,
      required String firstBody,
      required String secondBody,
    }) {
      final anchor = DateTime.utc(2026, 8, 7, 12);
      ChatMessage message(String id, String body, int index) => ChatMessage(
        id: id,
        role: 'assistant',
        content: '$body content',
        reasoningText: '$body reasoning',
        conversationId: conversationId,
        timestamp: anchor.add(Duration(minutes: index)),
      );
      return repository.putMigrationBatch(
        conversations: [
          Conversation(
            id: conversationId,
            title: 'Two messages',
            createdAt: anchor,
            updatedAt: anchor,
            messageIds: [firstMessageId, secondMessageId],
            mcpServerIds: const ['server'],
            versionSelections: {firstMessageId: 0, secondMessageId: 0},
          ),
        ],
        messages: [
          (message: message(firstMessageId, firstBody, 0), messageOrder: 0),
          (message: message(secondMessageId, secondBody, 1), messageOrder: 1),
        ],
        toolEventsByMessageId: {
          firstMessageId: [
            {'id': 'tool', 'content': '$firstBody tool'},
          ],
          secondMessageId: [
            {'id': 'tool', 'content': '$secondBody tool'},
          ],
        },
        geminiSignaturesByMessageId: {
          firstMessageId: 'sig-shared',
          secondMessageId: 'sig-shared',
        },
      );
    }

    Future<void> putConversationWithAttachments(
      ChatDatabaseRepository repository, {
      required String conversationId,
      required String messageId,
      required String content,
      required List<MessagePart> parts,
    }) {
      final anchor = DateTime.utc(2026, 8, 7, 12);
      return repository.putMigrationBatch(
        conversations: [
          Conversation(
            id: conversationId,
            title: 'Attachments',
            createdAt: anchor,
            updatedAt: anchor,
            messageIds: [messageId],
            mcpServerIds: const ['server'],
            versionSelections: {messageId: 0},
          ),
        ],
        messages: [
          (
            message: ChatMessage(
              id: messageId,
              role: 'user',
              content: content,
              conversationId: conversationId,
              timestamp: anchor,
              parts: parts,
            ),
            messageOrder: 0,
          ),
        ],
        toolEventsByMessageId: const {},
        geminiSignaturesByMessageId: const {},
      );
    }

    Future<void> putSparseConversation({
      required String conversationId,
      required String messagePrefix,
    }) async {
      final anchor = DateTime.utc(2026, 8, 7, 12);
      final messages = [
        for (var index = 0; index < 3; index++)
          ChatMessage(
            id: '$messagePrefix-${String.fromCharCode(97 + index)}',
            role: index.isEven ? 'user' : 'assistant',
            content: String.fromCharCode(97 + index),
            conversationId: conversationId,
            timestamp: anchor.add(Duration(minutes: index)),
          ),
      ];
      await source.putMigrationBatch(
        conversations: [
          Conversation(
            id: conversationId,
            title: 'Sparse',
            createdAt: anchor,
            updatedAt: anchor,
            messageIds: messages.map((message) => message.id).toList(),
            versionSelections: {for (final message in messages) message.id: 0},
          ),
        ],
        messages: [
          for (var index = 0; index < messages.length; index++)
            (message: messages[index], messageOrder: index),
        ],
        toolEventsByMessageId: const {},
        geminiSignaturesByMessageId: const {},
      );
      await source.deleteMessage(messages[1].id);
    }

    Future<void> reopenLive() async {
      await live.close();
      live = ChatDatabaseRepository.open(
        file: File('${directory.path}/live.sqlite'),
      );
      await live.ensureReady();
    }

    test(
      'appends legacy pages without replacing local revisions and rolls back a later conflict',
      () async {
        final timestamp = DateTime.utc(2026);
        ChatMessage message(String id, {String? group}) => ChatMessage(
          id: id,
          conversationId: 'legacy',
          role: 'user',
          content: id,
          timestamp: timestamp,
          groupId: group,
        );
        await live.putMigrationBatch(
          conversations: [
            Conversation(
              id: 'legacy',
              title: 'Local',
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          ],
          messages: [
            (message: message('kept', group: 'occupied'), messageOrder: 5),
          ],
          toolEventsByMessageId: const {},
          geminiSignaturesByMessageId: const {},
        );
        final incoming = List.generate(36, (i) => message('new-$i'));
        await expectLater(
          live.appendBackupMessages('legacy', [
            ...incoming,
            message('collision', group: 'occupied'),
          ]),
          throwsA(
            predicate<Object>(
              (error) => error.toString().contains('UNIQUE constraint failed'),
            ),
          ),
        );
        expect(await live.getMessageIds('legacy'), ['kept']);
        expect(
          await live.appendBackupMessages('legacy', [
            message('kept'),
            ...incoming,
          ]),
          36,
        );
        expect(await live.appendBackupMessages('legacy', incoming), 0);
        expect(await live.getMessageIds('legacy'), [
          'kept',
          ...incoming.map((m) => m.id),
        ]);
        final retained = await live.getConversation('legacy');
        expect(retained!.title, 'Local');
        expect(retained.updatedAt.toUtc(), timestamp);
      },
    );

    test(
      'subagents follow their remapped parent and revision when a backup is merged twice',
      () async {
        final at = DateTime.utc(2026, 12, 10);
        for (final repo in [live, source]) {
          await repo.putMigrationBatch(
            conversations: [
              Conversation(
                id: 'parent',
                title: 'Topic',
                createdAt: at,
                updatedAt: at,
                messageIds: ['origin', 'follow-up'],
              ),
              Conversation(
                id: 'child',
                title: 'Task',
                createdAt: at,
                updatedAt: at,
                messageIds: ['answer'],
                extras: {
                  'subagent': {
                    'parent': 'parent',
                    'shareParentFiles': true,
                    'message': 'origin',
                    'group': 'origin',
                    'lastMessage': 'answer',
                    'agentId': 'stable-handle',
                    'resume': {
                      'message': 'follow-up',
                      'group': 'follow-up',
                      'call': 'later',
                    },
                    'originalReport': {
                      'lastMessage': 'answer',
                      'conclusion':
                          '[file](kelivo://chat/child/outputs/report.txt)',
                    },
                    'resumeReport': {'lastMessage': 'answer'},
                    'status': 'completed',
                    'conclusion':
                        '[file](kelivo://chat/child/outputs/report.txt)',
                  },
                },
              ),
            ],
            messages: [
              (
                message: ChatMessage(
                  id: 'origin',
                  conversationId: 'parent',
                  role: 'assistant',
                  timestamp: at,
                  content: identical(repo, live)
                      ? 'local'
                      : '[delivered](kelivo://chat/child/outputs/report.txt)',
                ),
                messageOrder: 0,
              ),
              (
                message: ChatMessage(
                  id: 'follow-up',
                  conversationId: 'parent',
                  role: 'assistant',
                  timestamp: at,
                  content: 'Continue the task',
                ),
                messageOrder: 1,
              ),
              (
                message: ChatMessage(
                  id: 'answer',
                  conversationId: 'child',
                  role: 'assistant',
                  timestamp: at,
                  content:
                      '[self](kelivo://chat/child/outputs/report.txt) '
                      '[parent](kelivo://chat/parent/outputs/report.txt) '
                      '[other](kelivo://chat/external/outputs/report.txt) '
                      '`kelivo://chat/child/outputs/example.txt`',
                ),
                messageOrder: 0,
              ),
            ],
            toolEventsByMessageId: {
              'origin': [
                {
                  'id': 'delegate-call',
                  'name': 'delegate',
                  'arguments': const {},
                  'content': '[{"agentId":"stable-handle","status":"limited"}]',
                  'metadata': {
                    'subagents': [
                      {'id': 'child', 'gist': 'Saved a report'},
                    ],
                  },
                },
              ],
              'answer': [
                {
                  'id': 'write',
                  'name': 'write_file',
                  'arguments': {'path': '/chat/outputs/report.txt'},
                  'content': jsonEncode({
                    'link': 'kelivo://chat/child/outputs/report.txt',
                  }),
                },
              ],
            },
            geminiSignaturesByMessageId: const {},
          );
        }
        await source.close();
        sourceClosed = true;
        final first = await live.mergeBackupSnapshot(sourceFile);
        final parent = first.remappedConversationIds['parent']!;
        final child = first.remappedConversationIds['child']!;
        final data = (await live.getConversation(child))!.extras['subagent'];
        expect(data['parent'], parent);
        final anchors = await live.getMessageIds(parent);
        expect(data['message'], anchors.first);
        expect(data['resume']['message'], anchors.last);
        expect(data['resume']['group'], anchors.last);
        expect(data['originalReport']['lastMessage'], data['lastMessage']);
        expect(
          data['originalReport']['conclusion'],
          contains('kelivo://chat/$child/outputs/report.txt'),
        );
        expect(data['resumeReport']['lastMessage'], data['lastMessage']);
        expect(data['group'], data['message']);
        expect(data['lastMessage'], (await live.getMessageIds(child)).single);
        final parentReply = (await live.getMessage(data['message']))!;
        final childReply = (await live.getMessage(data['lastMessage']))!;
        final delegation = (await live.getToolEvents(parentReply.id)).single;
        expect(delegation['metadata']['subagents'].single['id'], child);
        expect(
          jsonDecode(delegation['content']).single['agentId'],
          data['agentId'],
        );
        expect(
          parentReply.content,
          contains('kelivo://chat/$child/outputs/report.txt'),
        );
        expect(
          childReply.content,
          contains('kelivo://chat/$parent/outputs/report.txt'),
        );
        expect(
          childReply.content,
          contains('kelivo://chat/$child/outputs/report.txt'),
        );
        expect(
          childReply.content,
          contains('kelivo://chat/external/outputs/report.txt'),
        );
        expect(
          childReply.content,
          contains('`kelivo://chat/child/outputs/example.txt`'),
        );
        expect(
          data['conclusion'],
          contains('kelivo://chat/$child/outputs/report.txt'),
        );
        final events = await live.getToolEvents(childReply.id);
        expect(
          events.single['content'],
          contains('kelivo://chat/$child/outputs/report.txt'),
        );
        final again = await live.mergeBackupSnapshot(sourceFile);
        expect(again.remappedConversationIds, first.remappedConversationIds);
        expect(again.importedConversations, 0);
        await live.deleteConversation(parent);
        expect(await live.getConversation(child), isNull);
        expect(await live.getConversation('child'), isNotNull);
      },
    );

    test(
      'a deduplicated topic and its tools follow a later remapped session without retargeting local links',
      () async {
        const raw =
            '[file](kelivo://chat/z-owner/outputs/report.txt) '
            '[external](kelivo://chat/unrelated/outputs/result.txt)';
        for (final repo in [live, source]) {
          await putConversation(
            repo,
            conversationId: 'a-link',
            title: 'Files',
            messageId: 'answer',
            content: raw,
          );
          await putConversation(
            repo,
            conversationId: 'z-owner',
            title: 'File owner',
            messageId: 'output',
            content: identical(repo, live) ? 'local file' : 'imported file',
          );
        }
        await source.close();
        sourceClosed = true;
        Future<BackupMergeReport> merge() => live
            .mergeBackupSnapshot(sourceFile)
            .timeout(const Duration(seconds: 8));
        final first = await merge();
        final copy = first.remappedConversationIds['a-link']!;
        final owner = first.remappedConversationIds['z-owner']!;
        final expected = raw.replaceFirst('/z-owner/', '/$owner/');
        final reply = (await live.getMessage(
          (await live.getMessageIds(copy)).single,
        ))!;
        expect(reply.content, expected);
        expect(
          (await live.getToolEvents(reply.id)).single['content'],
          expected,
        );
        expect((await live.getMessage('answer'))!.content, raw);
        final again = await merge();
        expect(again.importedConversations, 0);
        expect(again.remappedConversationIds, first.remappedConversationIds);
        await live.updateMessage(reply.copyWith(content: 'my local edit'));
        final third = await merge();
        final other = third.remappedConversationIds['a-link']!;
        expect(other, isNot(copy));
        expect(third.remappedConversationIds['z-owner'], owner);
        expect((await live.getMessage(reply.id))!.content, 'my local edit');
        expect(
          (await live.getMessage(
            (await live.getMessageIds(other)).single,
          ))!.content,
          expected,
        );
      },
    );

    test(
      'a queued child with an owner link only in its brief deduplicates on a second restore',
      () async {
        const brief = '[parent](kelivo://chat/parent/outputs/report.txt)';
        final at = DateTime.utc(2026, 12, 10);
        for (final repo in [live, source]) {
          await putConversation(
            repo,
            conversationId: 'parent',
            title: 'Parent',
            messageId: 'origin',
            content: identical(repo, live) ? 'local' : 'backup',
          );
          await repo.putMigrationBatch(
            conversations: [
              Conversation(
                id: 'queued',
                title: 'Child',
                createdAt: at,
                updatedAt: at,
                messageIds: const [],
                extras: const {
                  'subagent': {
                    'parent': 'parent',
                    'message': 'origin',
                    'group': 'origin',
                    'status': 'queued',
                    'shareParentFiles': true,
                    'brief': brief,
                  },
                },
              ),
            ],
            messages: const [],
            toolEventsByMessageId: const {},
            geminiSignaturesByMessageId: const {},
          );
        }
        await source.close();
        sourceClosed = true;
        final first = await live.mergeBackupSnapshot(sourceFile);
        final parent = first.remappedConversationIds['parent']!;
        final child = first.remappedConversationIds['queued']!;
        expect(
          (await live.getConversation(child))!.extras['subagent']['brief'],
          brief.replaceFirst('/parent/', '/$parent/'),
        );
        expect(
          (await live.getConversation('queued'))!.extras['subagent']['brief'],
          brief,
        );
        final again = await live.mergeBackupSnapshot(sourceFile);
        expect(again.remappedConversationIds, first.remappedConversationIds);
        expect(again.importedConversations, 0);
      },
    );

    test(
      'retains deterministic conflict IDs across fingerprint pages',
      () async {
        final instant = DateTime.utc(2026, 8, 7, 12);
        final ids = List.generate(37, (i) => 'page-$i');
        for (final repo in [live, source]) {
          await repo.putMigrationBatch(
            conversations: [
              Conversation(
                id: 'paged',
                title: '分页',
                createdAt: instant,
                updatedAt: instant,
                messageIds: ids,
                versionSelections: {ids.last: 0},
              ),
            ],
            messages: [
              for (final (index, id) in ids.indexed)
                (
                  message: ChatMessage(
                    id: id,
                    conversationId: 'paged',
                    timestamp: instant,
                    role: 'assistant',
                    content: index == 33 && identical(repo, live)
                        ? 'local edit'
                        : '正文😀 "$id"',
                    reasoningText: index == 16
                        ? 'first line\nsecond line'
                        : null,
                  ),
                  messageOrder: index * 2,
                ),
            ],
            toolEventsByMessageId: {
              ids[17]: [
                {'id': 'tool', 'value': 'a"b'},
              ],
            },
            geminiSignaturesByMessageId: {ids[34]: 'signed'},
          );
          // Pin the v1.3.9 fingerprint inputs so only the edit on the second
          // page distinguishes the two conversations, regardless of defaults.
          await repo.compression.saveOverrides('paged', const {
            'nativeEnabled': false,
            'carryOriginals': {'mode': 'unset', 'count': 3},
            'nativeCarryOriginals': {'mode': 'unset', 'count': 3},
            'templateId': 'general',
            'includeReference': false,
            'includeInstructionInjections': false,
            'replaceConsumedTools': false,
            'summaryInWorldBookScan': false,
            'providerId': null,
            'modelId': null,
          });
          await repo.saveImageContextSettings(
            'paged',
            const ImageContextSettings(
              automatic: false,
              historyImageLimit: 20,
              allowRecall: false,
            ),
          );
        }
        await source.close();
        sourceClosed = true;
        final first = await live.mergeBackupSnapshot(sourceFile);
        final remapped = first.remappedConversationIds['paged'];
        expect(first.importedConversations, 1);
        expect(remapped, 'merge-c6df2c49a5c30e2c81e6b9eeaae41f1b');
        final again = await live.mergeBackupSnapshot(sourceFile);
        expect(again.remappedConversationIds['paged'], remapped);
        expect(again.importedConversations, 0);
        expect(again.deduplicatedConversations, 1);
        expect(await live.getMessageIds(remapped!), hasLength(ids.length));
      },
    );

    test(
      'inline quotes follow remapped source revisions and repeated imports deduplicate',
      () async {
        await putConversation(
          live,
          conversationId: 'chat',
          title: 'Local',
          messageId: 'original',
          content: 'local body',
        );
        final quote = QuoteRef(
          id: 'q',
          messageId: 'original',
          start: 0,
          end: 6,
          text: 'source',
          model: 'Model',
          createdAt: DateTime.utc(2026),
        );
        await source.putMigrationBatch(
          conversations: [
            Conversation(
              id: 'chat',
              title: 'Imported',
              messageIds: ['original', 'reply'],
            ),
          ],
          messages: [
            (
              message: ChatMessage(
                id: 'original',
                role: 'assistant',
                content: 'source',
                conversationId: 'chat',
              ),
              messageOrder: 0,
            ),
            (
              message: ChatMessage(
                id: 'reply',
                role: 'user',
                content: 'Explain \uFFFC',
                quotes: [quote],
                conversationId: 'chat',
              ),
              messageOrder: 1,
            ),
          ],
          toolEventsByMessageId: const {},
          geminiSignaturesByMessageId: const {},
        );
        await source.close();
        sourceClosed = true;
        final report = await live.mergeBackupSnapshot(sourceFile);
        expect(report.remappedConversations, 1);
        final imported = (await live.getAllConversations()).singleWhere(
          (conversation) => conversation.title == 'Imported',
        );
        final messages = await live.getMessagesByIds(imported.messageIds);
        expect(messages.last.quotes.single.messageId, messages.first.id);
        expect(messages.last.quotes.single.text, quote.text);
        expect(messages.last.content, 'Explain \uFFFC');
        final repeated = await live.mergeBackupSnapshot(sourceFile);
        expect(repeated.importedConversations, 0);
        expect(repeated.deduplicatedConversations, 1);
      },
    );

    test(
      'double-encoded legacy message extras retain quotes and timeline offsets when file owners collide',
      () async {
        const prefix = '[report](kelivo://chat/owner/outputs/report.txt) ';
        final at = DateTime.utc(2026, 8, 7);
        await putConversation(
          live,
          conversationId: 'owner',
          title: 'Local',
          messageId: 's',
          content: 'local',
        );
        await source.putMigrationBatch(
          conversations: [
            Conversation(
              id: 'owner',
              title: 'Imported',
              messageIds: const ['s', 'q'],
              createdAt: at,
              updatedAt: at,
            ),
          ],
          messages: [
            (
              message: ChatMessage(
                id: 's',
                conversationId: 'owner',
                role: 'assistant',
                content: '${prefix}selected',
                timestamp: at,
                reasoningSegmentsJson: jsonEncode({
                  'contentSplits': {
                    'offsets': [prefix.length],
                  },
                }),
              ),
              messageOrder: 0,
            ),
            (
              message: ChatMessage(
                id: 'q',
                conversationId: 'owner',
                role: 'user',
                content: 'Explain \uFFFC',
                timestamp: at,
                quotes: [
                  QuoteRef(
                    id: 'quote',
                    messageId: 's',
                    start: prefix.length,
                    end: prefix.length + 8,
                    text: 'selected',
                    model: null,
                    createdAt: at,
                  ),
                ],
              ),
              messageOrder: 1,
            ),
          ],
          toolEventsByMessageId: const {},
          geminiSignaturesByMessageId: const {},
        );
        await source.close();
        sourceClosed = true;
        final raw = sqlite.sqlite3.open(sourceFile.path);
        try {
          raw.execute(
            'UPDATE message_rows SET extras_json=json_quote(extras_json)',
          );
          expect(
            raw
                .select(
                  "SELECT count(*) AS n FROM message_rows WHERE json_type(extras_json)='text'",
                )
                .single['n'],
            2,
          );
        } finally {
          raw.close();
        }
        final first = await live.mergeBackupSnapshot(sourceFile);
        final owner = first.remappedConversationIds['owner']!;
        final replies = await live.getMessagesByIds(
          await live.getMessageIds(owner),
        );
        final original = replies.firstWhere(
          (reply) => reply.role == 'assistant',
        );
        final quote = replies
            .firstWhere((reply) => reply.role == 'user')
            .quotes
            .single;
        expect(quote.messageId, original.id);
        expect(
          original.content,
          '${prefix.replaceFirst('/owner/', '/$owner/')}selected',
        );
        expect(original.content.substring(quote.start, quote.end), 'selected');
        expect(
          jsonDecode(
            original.reasoningSegmentsJson!,
          )['contentSplits']['offsets'],
          [quote.start],
        );
        expect(
          (await live.mergeBackupSnapshot(sourceFile)).importedConversations,
          0,
        );
      },
    );

    for (final sourceId in ['a-source', 'z-source']) {
      for (final alreadyImported in [false, true]) {
        test(
          'cross-conversation quote remaps source $sourceId, deduplicated=$alreadyImported',
          () async {
            final prefix =
                '[file](kelivo://chat/$sourceId/outputs/report.txt) ';
            await putConversation(
              live,
              conversationId: sourceId,
              title: 'Local source',
              messageId: 's',
              content: 'local text',
            );
            await putConversation(
              source,
              conversationId: sourceId,
              title: 'Backup source',
              messageId: 's',
              content: '${prefix}backup text',
            );
            if (alreadyImported) {
              await source.close();
              sourceClosed = true;
              await live.mergeBackupSnapshot(sourceFile);
              source = ChatDatabaseRepository.open(file: sourceFile);
              await source.ensureReady();
              sourceClosed = false;
            }
            final quote = QuoteRef(
              id: 'q',
              messageId: 's',
              start: prefix.length,
              end: prefix.length + 6,
              text: 'backup',
              model: 'Model',
              createdAt: DateTime.utc(2026),
            );
            await source.putMigrationBatch(
              conversations: [
                Conversation(
                  id: 'middle-quote',
                  title: 'Quote',
                  messageIds: ['q-message'],
                ),
              ],
              messages: [
                (
                  message: ChatMessage(
                    id: 'q-message',
                    role: 'user',
                    conversationId: 'middle-quote',
                    content: 'Explain \uFFFC',
                    quotes: [quote],
                  ),
                  messageOrder: 0,
                ),
              ],
              toolEventsByMessageId: const {},
              geminiSignaturesByMessageId: const {},
            );
            await source.close();
            sourceClosed = true;
            await live.mergeBackupSnapshot(sourceFile);
            final sourceChat = (await live.getAllConversations()).singleWhere(
              (chat) => chat.title == 'Backup source',
            );
            final target = (await live.getMessagesByIds(
              sourceChat.messageIds,
            )).single;
            final imported = (await live.getMessage('q-message'))!;
            expect(target.id, isNot('s'));
            expect(imported.quotes.single.messageId, target.id);
            final selection = imported.quotes.single;
            expect(
              target.content.substring(selection.start, selection.end),
              selection.text,
            );
            expect(
              (await live.getMessage(
                imported.quotes.single.messageId,
              ))!.content,
              '${prefix.replaceFirst('/$sourceId/', '/${sourceChat.id}/')}backup text',
            );
            final repeat = await live.mergeBackupSnapshot(sourceFile);
            expect(repeat.importedConversations, 0);
            expect(repeat.deduplicatedConversations, 2);
          },
        );
      }
    }

    test(
      'first merge rolls back a legacy clear beyond the last group',
      () async {
        for (final id in ['a-valid', 'b-invalid']) {
          await source.putMigrationBatch(
            conversations: [
              Conversation(
                id: id,
                title: id,
                truncateIndex: id == 'a-valid' ? 1 : 2,
                messageIds: ['$id-message'],
              ),
            ],
            messages: [
              (
                message: ChatMessage(
                  id: '$id-message',
                  role: 'user',
                  content: 'one',
                  conversationId: id,
                ),
                messageOrder: 0,
              ),
            ],
            toolEventsByMessageId: const {},
            geminiSignaturesByMessageId: const {},
          );
        }
        await source.close();
        sourceClosed = true;
        await expectLater(
          live.mergeBackupSnapshot(sourceFile),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'context_boundary_missing',
            ),
          ),
        );
        expect(await live.getAllConversations(), isEmpty);
      },
    );

    test('无冲突 conversation 原 ID 导入且 order/关联数据完整', () async {
      await putConversation(
        source,
        conversationId: 'source-conversation',
        title: 'Source',
        messageId: 'source-message',
        content: 'answer',
      );
      await source.close();
      sourceClosed = true;

      final report = await live.mergeBackupSnapshot(sourceFile);

      expect(report.importedConversations, 1);
      expect(report.remappedConversations, 0);
      final conversation = await live.getConversation('source-conversation');
      expect(conversation?.messageIds, const ['source-message']);
      expect(
        (await live.getMessagesRange(
          'source-conversation',
          start: 0,
          limit: 10,
        )).single.content,
        'answer',
      );
      expect(await live.getToolEvents('source-message'), const [
        {'id': 'tool', 'content': 'answer'},
      ]);
      expect(
        await live.getGeminiThoughtSignature('source-message'),
        'sig-answer',
      );
    });

    test('会话级模型锁定随合并导入一并携带', () async {
      await putConversation(
        source,
        conversationId: 'pinned-conversation',
        title: 'Pinned',
        messageId: 'pinned-message',
        content: 'answer',
        chatModelProvider: 'OpenAI',
        chatModelId: 'gpt-5',
      );
      await source.close();
      sourceClosed = true;

      await live.mergeBackupSnapshot(sourceFile);

      final conversation = await live.getConversation('pinned-conversation');
      expect(conversation?.chatModelProvider, 'OpenAI');
      expect(conversation?.chatModelId, 'gpt-5');
    });

    test('相同 ID 与内容按 hash 去重，重复导入保持幂等', () async {
      for (final repository in [live, source]) {
        await putConversation(
          repository,
          conversationId: 'same-conversation',
          title: 'Same',
          messageId: 'same-message',
          content: 'same',
        );
      }
      await source.close();
      sourceClosed = true;

      final first = await live.mergeBackupSnapshot(sourceFile);
      final second = await live.mergeBackupSnapshot(sourceFile);

      expect(first.deduplicatedConversations, 1);
      expect(second.deduplicatedConversations, 1);
      expect(await live.getAllConversations(), hasLength(1));
    });

    test(
      'relocated generated attachments and reader observations deduplicate on every merge',
      () async {
        const item = 'artwork';
        for (final repo in [live, source]) {
          final local = identical(repo, live);
          final image = ImagePart(
            uri: local
                ? 'kelivo-file:///generations/batch/artwork.png'
                : 'kelivo-file:///upload/old.png',
            generationItemId: item,
            assetId: local ? null : 'old-upload',
            mime: 'image/png',
          );
          await putConversationWithAttachments(
            repo,
            conversationId: 'same',
            messageId: 'm',
            content: 'Draw a bird',
            parts: [
              image,
              ToolCallPart(
                jsonEncode({
                  'name': 'generate_image',
                  'metadata': {
                    'generationBatchId': 'batch',
                    'generatedImage': image.encodePayload(),
                  },
                }),
              ),
              ToolCallPart(
                jsonEncode({
                  'name': 'view_image',
                  'metadata': {
                    'chatImage': {
                      'version': 1,
                      'sourceKey': 'm|creation:artwork|0',
                      'directAsset': true,
                      'mime': 'image/png',
                    },
                    'mcpResult': {
                      'imageUris': [image.uri],
                    },
                  },
                }),
              ),
            ],
          );
        }
        await source.close();
        sourceClosed = true;
        for (var round = 0; round < 2; round++) {
          expect(
            (await live.mergeBackupSnapshot(
              sourceFile,
            )).deduplicatedConversations,
            1,
          );
        }
        expect(await live.getAllConversations(), hasLength(1));
      },
    );

    test('仅 sender_id 不同不会被误判为重复', () async {
      for (final repository in [live, source]) {
        await putConversation(
          repository,
          conversationId: 'sender-conv',
          title: 'Same body',
          messageId: 'sender-msg',
          content: 'same body',
        );
      }
      await source.close();
      sourceClosed = true;
      final raw = sqlite.sqlite3.open(sourceFile.path);
      try {
        raw.execute(
          "UPDATE message_rows SET sender_id = 'assistant-b' "
          "WHERE id = 'sender-msg';",
        );
      } finally {
        raw.close();
      }

      final report = await live.mergeBackupSnapshot(sourceFile);

      expect(report.deduplicatedConversations, 0);
      expect(report.importedConversations, 1);
      final remappedId = report.remappedConversationIds['sender-conv'];
      expect(remappedId, isNotNull);
      // The imported copy keeps the snapshot's authoring identity.
      final liveRaw = sqlite.sqlite3.open('${directory.path}/live.sqlite');
      try {
        final row = liveRaw.select(
          'SELECT sender_id FROM message_rows WHERE conversation_id = ?;',
          [remappedId],
        ).single;
        expect(row['sender_id'], 'assistant-b');
      } finally {
        liveRaw.close();
      }
    });

    test('仅消息 extras_json 不同不会被误判为重复', () async {
      for (final repository in [live, source]) {
        await putConversation(
          repository,
          conversationId: 'extras-conv',
          title: 'Same body',
          messageId: 'extras-msg',
          content: 'same body',
        );
      }
      await source.close();
      sourceClosed = true;
      final raw = sqlite.sqlite3.open(sourceFile.path);
      try {
        raw.execute('UPDATE message_rows SET extras_json = ? WHERE id = ?;', [
          '{"game":"card-1"}',
          'extras-msg',
        ]);
      } finally {
        raw.close();
      }

      final report = await live.mergeBackupSnapshot(sourceFile);

      expect(report.deduplicatedConversations, 0);
      expect(report.importedConversations, 1);
      expect(report.remappedConversationIds['extras-conv'], isNotNull);
    });

    test('多消息会话 parts 按 revision 分组后指纹一致，重复导入去重', () async {
      for (final repository in [live, source]) {
        await putTwoMessageConversation(
          repository,
          conversationId: 'multi',
          firstMessageId: 'multi-a',
          secondMessageId: 'multi-b',
          firstBody: 'alpha',
          secondBody: 'beta',
        );
      }
      await source.close();
      sourceClosed = true;

      final report = await live.mergeBackupSnapshot(sourceFile);

      expect(report.deduplicatedConversations, 1);
      expect(await live.getAllConversations(), hasLength(1));
    });

    test('多消息会话正文互换后指纹不同，不会被误判为重复', () async {
      // Both sides hold the same multiset of text/reasoning/tool payloads, the
      // same signature and the same per-position timestamps, and differ only in
      // which message owns which payload. A fingerprint that pooled parts per
      // conversation instead of per revision would hash these equal and
      // silently drop the imported conversation as a duplicate.
      await putTwoMessageConversation(
        live,
        conversationId: 'swap',
        firstMessageId: 'swap-a',
        secondMessageId: 'swap-b',
        firstBody: 'alpha',
        secondBody: 'beta',
      );
      await putTwoMessageConversation(
        source,
        conversationId: 'swap',
        firstMessageId: 'swap-a',
        secondMessageId: 'swap-b',
        firstBody: 'beta',
        secondBody: 'alpha',
      );
      await source.close();
      sourceClosed = true;

      final report = await live.mergeBackupSnapshot(sourceFile);

      expect(report.deduplicatedConversations, 0);
      expect(report.importedConversations, 1);
      final remappedId = report.remappedConversationIds['swap'];
      expect(remappedId, isNotNull);
      expect(await live.getAllConversations(), hasLength(2));

      expect(
        (await live.getMessagesRange(
          'swap',
          start: 0,
          limit: 10,
        )).map((message) => message.content).toList(),
        const ['alpha content', 'beta content'],
      );
      final imported = await live.getMessagesRange(
        remappedId!,
        start: 0,
        limit: 10,
      );
      expect(imported.map((message) => message.content).toList(), const [
        'beta content',
        'alpha content',
      ]);
      expect(imported.map((message) => message.reasoningText).toList(), const [
        'beta reasoning',
        'alpha reasoning',
      ]);
      expect(await live.getToolEvents(imported.first.id), const [
        {'id': 'tool', 'content': 'beta tool'},
      ]);
    });

    test('正文相同但附件不同不会被误判为重复', () async {
      await putConversationWithAttachments(
        live,
        conversationId: 'attach',
        messageId: 'attach-msg',
        content: 'same body',
        parts: const [
          ImagePart(
            uri: 'kelivo-file:///upload/a.png',
            mime: 'image/png',
            assetId: 'asset-a',
          ),
        ],
      );
      await putConversationWithAttachments(
        source,
        conversationId: 'attach',
        messageId: 'attach-msg',
        content: 'same body',
        parts: const [
          ImagePart(
            uri: 'kelivo-file:///upload/b.png',
            mime: 'image/png',
            assetId: 'asset-b',
          ),
        ],
      );
      await source.close();
      sourceClosed = true;

      final report = await live.mergeBackupSnapshot(sourceFile);
      expect(report.deduplicatedConversations, 0);
      expect(report.importedConversations, 1);
      expect(await live.getAllConversations(), hasLength(2));
    });

    test('仅 unavailable 不同仍按附件身份去重', () async {
      await putConversationWithAttachments(
        live,
        conversationId: 'avail',
        messageId: 'avail-msg',
        content: 'same body',
        parts: const [
          ImagePart(
            uri: 'kelivo-file:///upload/a.png',
            mime: 'image/png',
            assetId: 'asset-a',
            unavailable: false,
          ),
        ],
      );
      await putConversationWithAttachments(
        source,
        conversationId: 'avail',
        messageId: 'avail-msg',
        content: 'same body',
        parts: const [
          ImagePart(
            uri: 'kelivo-file:///upload/a.png',
            mime: 'image/png',
            assetId: 'asset-a',
            unavailable: true,
          ),
        ],
      );
      await source.close();
      sourceClosed = true;

      final report = await live.mergeBackupSnapshot(sourceFile);
      expect(report.deduplicatedConversations, 1);
      expect(report.importedConversations, 0);
      expect(await live.getAllConversations(), hasLength(1));
    });

    test('附件 ordinal 顺序不同产生不同指纹', () async {
      await putConversationWithAttachments(
        live,
        conversationId: 'order',
        messageId: 'order-msg',
        content: 'same body',
        parts: const [
          ImagePart(uri: 'kelivo-file:///upload/a.png', mime: 'image/png'),
          ImagePart(uri: 'kelivo-file:///upload/b.png', mime: 'image/png'),
        ],
      );
      await putConversationWithAttachments(
        source,
        conversationId: 'order',
        messageId: 'order-msg',
        content: 'same body',
        parts: const [
          ImagePart(uri: 'kelivo-file:///upload/b.png', mime: 'image/png'),
          ImagePart(uri: 'kelivo-file:///upload/a.png', mime: 'image/png'),
        ],
      );
      await source.close();
      sourceClosed = true;

      final report = await live.mergeBackupSnapshot(sourceFile);
      expect(report.deduplicatedConversations, 0);
      expect(report.importedConversations, 1);
      expect(await live.getAllConversations(), hasLength(2));
    });

    test('同 conversation ID 异内容时整会话 remap 并可重复去重', () async {
      await putConversation(
        live,
        conversationId: 'collision',
        title: 'Local',
        messageId: 'local-message',
        content: 'local',
      );
      await putConversation(
        source,
        conversationId: 'collision',
        title: 'Imported',
        messageId: 'imported-message',
        content: 'imported',
      );
      await source.mediaRepository.enqueue(
        GenerationBatchRowsCompanion.insert(
          id: 'new-art',
          conversationId: const Value('collision'),
          messageId: const Value('imported-message'),
          providerId: 'demo',
          modelId: 'demo',
          mode: MediaMode.image,
          prompt: 'art',
          paramsJson: '{}',
          referencesJson: '[]',
          status: GenerationStatus.failed,
          source: GenerationSource.chat,
          createdAt: DateTime.utc(2026),
        ),
      );
      await source.close();
      sourceClosed = true;

      final first = await live.mergeBackupSnapshot(sourceFile);
      final remappedId = first.remappedConversationIds['collision'];
      expect(remappedId, isNotNull);
      final remapped = await live.getConversation(remappedId!);
      expect(remapped?.title, 'Imported');
      final incoming = ChatDatabaseRepository.open(file: sourceFile);
      try {
        await live.mediaRepository.importFrom(
          incoming.mediaRepository,
          overwrite: false,
          remappedConversations: first.remappedConversationIds,
          mergedMessages: first.mergedMessageIds,
        );
      } finally {
        await incoming.close();
      }
      final importedArt = await live.mediaRepository.batch('new-art');
      expect(importedArt?.conversationId, remappedId);
      expect(importedArt?.messageId, remapped!.messageIds.single);
      expect(remapped.messageIds.single, startsWith('merge-'));
      expect(remapped.versionSelections.keys.single, startsWith('merge-'));
      expect(await live.getToolEvents(remapped.messageIds.single), const [
        {'id': 'tool', 'content': 'imported'},
      ]);

      final second = await live.mergeBackupSnapshot(sourceFile);
      expect(second.importedConversations, 0);
      expect(second.deduplicatedConversations, 1);
      expect(await live.getAllConversations(), hasLength(2));
    });

    test('conversation ID 可用但 message ID 冲突时整会话 remap', () async {
      await putConversation(
        live,
        conversationId: 'local-conversation',
        title: 'Local',
        messageId: 'shared-message',
        content: 'local',
      );
      await putConversation(
        source,
        conversationId: 'source-conversation',
        title: 'Imported',
        messageId: 'shared-message',
        content: 'imported',
      );
      await source.close();
      sourceClosed = true;

      final report = await live.mergeBackupSnapshot(sourceFile);
      final remappedId = report.remappedConversationIds['source-conversation'];

      expect(remappedId, isNotNull);
      expect(await live.getConversation('source-conversation'), isNull);
      final remapped = await live.getConversation(remappedId!);
      expect(remapped?.messageIds.single, startsWith('merge-'));
      expect(
        (await live.getMessagesRange(
          remappedId,
          start: 0,
          limit: 1,
        )).single.content,
        'imported',
      );
    });

    test('迁移批写入后工具事件与签名物化进 parts/artifacts 可读', () async {
      await putConversation(
        live,
        conversationId: 'materialized',
        title: 'Materialized',
        messageId: 'materialized-message',
        content: 'answer',
      );

      await reopenLive();

      expect(await live.getToolEvents('materialized-message'), const [
        {'id': 'tool', 'content': 'answer'},
      ]);
      expect(
        await live.getGeminiThoughtSignature('materialized-message'),
        'sig-answer',
      );
    });

    test('merge 拷贝 parts/artifacts，无 legacy 表时仍可读', () async {
      await putConversation(
        source,
        conversationId: 'artifact-conversation',
        title: 'Artifacts',
        messageId: 'artifact-message',
        content: 'answer',
      );
      await source.upsertImageOcrArtifactItems(
        revisionId: 'artifact-message',
        items: const {'hash-1': 'ocr text'},
      );
      await source.close();
      sourceClosed = true;

      final report = await live.mergeBackupSnapshot(sourceFile);
      expect(report.importedConversations, 1);

      await reopenLive();

      expect(await live.getToolEvents('artifact-message'), const [
        {'id': 'tool', 'content': 'answer'},
      ]);
      expect(
        await live.getGeminiThoughtSignature('artifact-message'),
        'sig-answer',
      );
      expect(await live.getImageOcrArtifacts(const ['artifact-message']), {
        'artifact-message': {'hash-1': 'ocr text'},
      });
    });

    test('remap 时 group_id 为 null 的 v0 与后续版本仍属同一版本组', () async {
      await putConversation(
        live,
        conversationId: 'versioned',
        title: 'Local',
        messageId: 'local-message',
        content: 'local',
      );

      // 生产形态：v0 不显式传 id，因此 group_id 落库为 NULL。
      final v0 = ChatMessage(
        role: 'assistant',
        content: 'v0',
        conversationId: 'versioned',
      );
      await source.putMigrationBatch(
        conversations: [
          Conversation(id: 'versioned', title: 'Imported', messageIds: [v0.id]),
        ],
        messages: [(message: v0, messageOrder: 0)],
        toolEventsByMessageId: const {},
        geminiSignaturesByMessageId: const {},
      );
      final appended = await source.appendMessageVersion(
        messageId: v0.id,
        content: 'v1',
      );
      expect(appended, isNotNull);
      await source.close();
      sourceClosed = true;

      final report = await live.mergeBackupSnapshot(sourceFile);
      final remappedId = report.remappedConversationIds['versioned'];
      expect(remappedId, isNotNull);

      final projections = await live.getSelectedMessageProjections(remappedId!);
      expect(projections, hasLength(1));
      expect(projections.single.content, 'v1');
      expect(
        await live.getMaxMessageVersionForGroup(
          remappedId,
          projections.single.groupId!,
        ),
        1,
      );

      final second = await live.mergeBackupSnapshot(sourceFile);
      expect(second.importedConversations, 0);
      expect(second.deduplicatedConversations, 1);
      expect(await live.getAllConversations(), hasLength(2));
    });

    test('删除中间消息后的稀疏 order 可导入、稳定去重并保留水位', () async {
      await putSparseConversation(
        conversationId: 'sparse',
        messagePrefix: 'sparse',
      );
      await source.close();
      sourceClosed = true;

      final first = await live.mergeBackupSnapshot(sourceFile);

      expect(first.importedConversations, 1);
      expect(first.skippedConversations, 0);
      expect((await live.getConversation('sparse'))?.messageIds, const [
        'sparse-a',
        'sparse-c',
      ]);
      expect(await live.getMessageIndex('sparse', 'sparse-a'), 0);
      expect(await live.getMessageIndex('sparse', 'sparse-c'), 2);
      expect(
        (await live.getConversation('sparse'))?.lastMemoryExtractedOrder,
        2,
      );

      final second = await live.mergeBackupSnapshot(sourceFile);
      expect(second.importedConversations, 0);
      expect(second.deduplicatedConversations, 1);
      expect(second.skippedConversations, 0);
    });

    test('稀疏 order 在 conversation ID 冲突时可整会话 remap', () async {
      await putConversation(
        live,
        conversationId: 'sparse-remap',
        title: 'Local',
        messageId: 'local-message',
        content: 'local',
      );
      await putSparseConversation(
        conversationId: 'sparse-remap',
        messagePrefix: 'remap',
      );
      await source.close();
      sourceClosed = true;

      final report = await live.mergeBackupSnapshot(sourceFile);
      final remappedId = report.remappedConversationIds['sparse-remap'];

      expect(remappedId, isNotNull);
      expect(report.skippedConversations, 0);
      final imported = await live.getConversation(remappedId!);
      expect(imported?.messageIds, hasLength(2));
      expect(
        await live.getMessageIndex(remappedId, imported!.messageIds[0]),
        0,
      );
      expect(await live.getMessageIndex(remappedId, imported.messageIds[1]), 2);
      expect(imported.lastMemoryExtractedOrder, 2);
    });

    test('非法 order 仅跳过所属会话并计数', () async {
      await putConversation(
        source,
        conversationId: 'valid',
        title: 'Valid',
        messageId: 'valid-message',
        content: 'valid',
      );
      await putTwoMessageConversation(
        source,
        conversationId: 'invalid',
        firstMessageId: 'invalid-a',
        secondMessageId: 'invalid-b',
        firstBody: 'a',
        secondBody: 'b',
      );
      await source.close();
      sourceClosed = true;
      final raw = sqlite.sqlite3.open(sourceFile.path);
      try {
        raw.execute('PRAGMA ignore_check_constraints = ON;');
        raw.execute(
          'UPDATE message_rows SET message_order = -1 '
          "WHERE id = 'invalid-b';",
        );
      } finally {
        raw.close();
      }

      final report = await live.mergeBackupSnapshot(sourceFile);

      expect(report.importedConversations, 1);
      expect(report.skippedConversations, 1);
      expect(await live.getConversation('valid'), isNotNull);
      expect(await live.getConversation('invalid'), isNull);
      expect(await live.getAllConversations(), hasLength(1));
    });
  });
}
