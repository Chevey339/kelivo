import 'package:Kelivo/features/chat/services/conversation_find_service.dart';
import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/database/gen_ui_derived_schema.dart';
import 'package:Kelivo/core/database/generation_run.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/storage/data_directory_paths.dart';
import 'package:Kelivo/core/database/message_search_index.dart';
import 'package:Kelivo/features/intelligent_ui/catalog/ui_catalog.dart';
import 'package:Kelivo/features/intelligent_ui/catalog/ui_budgets.dart';
import 'package:Kelivo/features/intelligent_ui/runtime/ui_surface_controller.dart';
import 'package:Kelivo/features/intelligent_ui/runtime/ui_surface_state.dart';
import 'package:Kelivo/features/intelligent_ui/storage/ui_search_index.dart';
import '../../support/conversation_search_probe.dart';

String _fence(String body) => '```kelivo-ui\n${UiCatalog.header}\n$body\n```';
const _body = r'''$a: number = 7
root = Column(children=[input,metric,table])
input = Slider(label="Slope",bind=$a,min=0,max=20)
metric = Metric(label="Projected total",value=$a*2)
table = DataTable(data=[{"id":"row","name":"Original data"}],rowKey="id",columns=[{"key":"name","label":"Description"}])''';

/// Keep the service's real candidate reconciliation; only omit app startup.
class _SearchService extends ChatService {
  _SearchService(this.repo, {this.candidateMultiplier = 8});
  final int candidateMultiplier;
  final ChatDatabaseRepository repo;
  @override
  Future<List<ConversationSearchMatch>> searchConversationMatches({
    required List<String> tokens,
    int limit = 200,
    bool includeAllRevisions = false,
    String? conversationId,
    String? excludeConversationId,
    String? assistantId,
  }) => repo.searchConversationMatches(
    tokens: tokens,
    limit: limit,
    candidateMultiplier: candidateMultiplier,
    includeAllRevisions: includeAllRevisions,
    conversationId: conversationId,
    excludeConversationId: excludeConversationId,
    assistantId: assistantId,
  );

  List<Conversation> conversations = const [];
  @override
  List<Conversation> getAllConversations() => conversations;

  @override
  Future<List<MessageSearchHit>> searchMessages({
    required List<String> tokens,
    Set<String>? assistantIds,
    int limit = 2000,
  }) => repo.searchMessages(
    tokens: tokens,
    assistantIds: assistantIds,
    limit: limit,
  );

  @override
  Future<Map<String, MessageSearchSnippet>> loadSearchSnippets(
    List<MessageSearchHit> hits,
    List<String> tokens,
  ) => repo.messageSearch.snippets(hits, tokens);

  @override
  Future<void> catchUpSearchIndex({void Function(int remaining)? onProgress}) =>
      repo.messageSearch.catchUp(onProgress: onProgress);
}

void main() {
  late AppDatabase db;
  late ChatDatabaseRepository repo;
  late _SearchService service;
  setUp(() async {
    db = AppDatabase(
      NativeDatabase.memory(setup: AppDatabase.installSearchFunctions),
    );
    repo = ChatDatabaseRepository(db);
    service = _SearchService(repo);
    await repo.ensureReady();
    await repo.putConversation(Conversation(id: 'c', title: 'Orion Budget'));
  });
  tearDown(() async {
    service.dispose();
    await repo.close();
  });
  Future<void> complete(String id, {String conversation = 'c'}) async {
    var run = await repo.createGenerationRun(
      id: 'run-$id',
      conversationId: conversation,
      targetRevisionId: id,
      createdAt: DateTime.now(),
    );
    for (final state in [
      GenerationRunState.requesting,
      GenerationRunState.streaming,
      GenerationRunState.completed,
    ]) {
      run = await repo.transitionGenerationRun(
        id: run.id,
        expectedState: run.state,
        expectedStateRevision: run.stateRevision,
        nextState: state,
        updatedAt: DateTime.now(),
      );
    }
  }

  Future<void> put(
    String id,
    String text, {
    String conversation = 'c',
    List<MessagePart>? parts,
    String? group,
    int version = 0,
    bool completed = true,
    String role = 'assistant',
  }) async {
    await repo.putMessage(
      ChatMessage(
        id: id,
        conversationId: conversation,
        role: role,
        content: text,
        parts: parts,
        groupId: group,
        version: version,
      ),
    );
    if (role == 'assistant' && completed) {
      await complete(id, conversation: conversation);
    }
  }

  Future<List<ConversationFindHit>> conversationFind(String query) async =>
      (await const ConversationFindService().search(
        repo.conversationFindCandidates('c'),
        query,
        defaultFindOptions,
      )).values.expand((h) => h).toList();

  Future<List<ConversationSearchProbe>> search(String query) async {
    service.conversations = await repo.getAllConversations();
    return probeConversationSearch(service, query);
  }

  Future<File> copyDatabase() async {
    final directory = await Directory.systemTemp.createTemp('kelivo_search_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File.fromUri(
      directory.uri.resolve(AppDatabase.databaseFileName),
    );
    await db.customStatement('VACUUM INTO ?', [file.path]);
    return file;
  }

  Future<T> withDatabaseFile<T>(
    File file,
    Future<T> Function(AppDatabase database, ChatDatabaseRepository repository)
    run,
  ) async {
    final database = AppDatabase.open(file: file);
    final repository = ChatDatabaseRepository(database);
    try {
      return await run(database, repository);
    } finally {
      await repository.close();
    }
  }

  Future<int> schemaVersion(AppDatabase database) async =>
      (await database.customSelect('PRAGMA schema_version').getSingle())
          .read<int>('schema_version');

  test(
    'minimap searches cold and partially indexed cards without rebuilding other conversations',
    () async {
      await repo.putConversation(Conversation(id: 'other', title: 'Other'));
      await put('unrelated', _fence(_body), conversation: 'other');
      final cards = [
        'Alpha',
        'Beta',
        'Gamma',
      ].map((label) => _fence('root = Text(text="$label 明白")')).join('\n\n');
      await put('local', cards);
      await put(
        'unfinished',
        _fence('root = Text(text="明白")'),
        completed: false,
      );
      final states = db.genUiSurfaceStateRows;
      await (db.delete(states)..where(
            (s) =>
                s.revisionId.equals('unrelated') |
                (s.revisionId.equals('local') & s.surfaceKey.equals('0:1')),
          ))
          .go();
      await (db.update(states)..where(
            (s) => s.revisionId.equals('local') & s.surfaceKey.equals('0:2'),
          ))
          .write(
            const GenUiSurfaceStateRowsCompanion(
              sourceHash: Value('stale'),
              searchText: Value('obsolete'),
            ),
          );
      // This database has no global backfill receipt. A local search must be
      // able to finish even when a global index build cannot write to it.
      await db.customStatement("""
      CREATE TRIGGER reject_global_backfill BEFORE INSERT ON chat_storage_meta_rows
      WHEN NEW.key = '${GenUiDerivedSchema.searchBackfillKey}'
      BEGIN SELECT RAISE(ABORT, 'unexpected global backfill'); END
    """);
      const finder = ConversationFindService();
      final previews = await finder
          .searchPreviews(
            repo.conversationFindCandidates(
              'c',
              prefilter: finder.previewPrefilter('明白'),
            ),
            '明白',
          )
          .expand((page) => page)
          .toList();
      expect(previews.map((p) => (p.hit.messageId, p.matchCount)), [
        ('local', 3),
      ]);
      expect((await conversationFind('Beta')).single.surfaceKey, '0:1');
      expect((await conversationFind('Gamma')).single.surfaceKey, '0:2');
      expect(await conversationFind('obsolete'), isEmpty);
      final remaining = await db.select(states).get();
      expect(remaining.where((s) => s.revisionId == 'unrelated'), isEmpty);
      expect(remaining.where((s) => s.revisionId == 'local'), hasLength(2));
    },
  );

  test('the first sidebar search after reopening reuses the index', () async {
    await put('r', _fence(_body));
    final file = await copyDatabase();
    final indexed = await withDatabaseFile(file, (database, repository) async {
      final matches = await repository.searchConversationMatches(
        tokens: ['14'],
      );
      expect(matches.single.messageId, 'r');
      return schemaVersion(database);
    });
    await withDatabaseFile(file, (database, reopened) async {
      final matches = await reopened.searchConversationMatches(tokens: ['14']);
      expect(matches.single.matchedSurfaceKey, '0:0');
      expect(await schemaVersion(database), indexed);
    });
  });

  test(
    'preview prefilter retains a web card with an escaped Chinese title',
    () async {
      await put('web', r'''```kelivo-web
{"version":1,"title":"\u660e\u767d","summary":"Charts"}
<p>Chart</p>
```''');
      const finder = ConversationFindService();
      final preview = await finder
          .searchPreviews(
            repo.conversationFindCandidates(
              'c',
              prefilter: finder.previewPrefilter('明白'),
            ),
            '明白',
          )
          .expand((page) => page)
          .single;
      expect(preview.hit.messageId, 'web');
      expect(preview.hit.part, FindPart.surface);
    },
  );

  test(
    'restart restores card search for an abandoned tool continuation',
    () async {
      await put('resumed', _fence(_body));
      expect((await search('14')).single.firstMatchedMessageId, 'resumed');
      // An in-place tool continuation reuses the completed generation run.
      await repo.updateMessageFields('resumed', isStreaming: true);
      expect(await search('14'), isEmpty);

      final reopened = ChatDatabaseRepository(db);
      expect(await reopened.resetStaleStreamingState(), 0);
      final matches = await reopened.searchConversationMatches(tokens: ['14']);
      expect(matches.single.messageId, 'resumed');
      expect(matches.single.matchedSurfaceKey, '0:0');
    },
  );

  test('repairs a missing index even after a completed backfill', () async {
    await put('r', _fence(_body));
    expect((await search('14')).single.firstMatchedMessageId, 'r');
    await db.customStatement('DROP TABLE gen_ui_surface_search');
    final reopened = ChatDatabaseRepository(db);
    final matches = await reopened.searchConversationMatches(tokens: ['14']);
    expect(matches.single.matchedSurfaceKey, '0:0');
  });

  test(
    'sidebar search repairs damaged GenUI postings on the SQLite worker',
    () async {
      await put('r', _fence(_body));
      expect((await search('14')).single.firstMatchedMessageId, 'r');
      final file = await copyDatabase();
      await withDatabaseFile(file, (copy, reopened) async {
        // Damage only the FTS segment. The schema and backfill receipt stay valid.
        await copy.customStatement(
          "UPDATE gen_ui_surface_search_data SET block=x'80' WHERE id>10",
        );
        final matches = await reopened.searchConversationMatches(
          tokens: ['14'],
        );
        expect(matches.single.messageId, 'r');
        expect(matches.single.matchedSurfaceKey, '0:0');
      });
    },
  );

  test(
    'rewriting a data-directory path restores search for the changed card',
    () async {
      await put(
        'r',
        _fence('root = Metric(label="C:/Data/upload/file.txt",value=7*2)'),
      );
      expect((await search('14')).single.firstMatchedMessageId, 'r');
      final file = await copyDatabase();
      await DataDirectoryPaths(
        r'C:\Data',
        r'D:\Moved',
      ).rewriteCopy(file.parent);
      await withDatabaseFile(file, (_, reopened) async {
        expect(
          (await reopened.getMessage('r'))!.content,
          contains('D:/Moved/'),
        );
        final matches = await reopened.searchConversationMatches(
          tokens: ['14'],
        );
        expect(
          matches.single.searchableText,
          contains('D:/Moved/upload/file.txt'),
        );
        expect(matches.single.matchedSurfaceKey, '0:0');
      });
    },
  );

  test(
    'damage in the message FTS leaves the healthy GenUI index intact',
    () async {
      // Card source is not indexed as message text; the prose is.
      await put('r', 'Projected prose\n${_fence(_body)}');
      expect((await search('14')).single.firstMatchedMessageId, 'r');
      final before = await schemaVersion(db);
      await db.customStatement(
        "UPDATE message_search_fts_data SET block=x'80' WHERE id>10",
      );
      await expectLater(search('Projected'), throwsA(anything));
      expect(await schemaVersion(db), before);
    },
  );

  test(
    'a failed receipt invalidation cannot suppress a requested repair',
    () async {
      await put('r', _fence(_body));
      expect((await search('14')).single.firstMatchedMessageId, 'r');
      await db.delete(db.genUiSurfaceStateRows).go();
      await db.customStatement('''
      CREATE TRIGGER fail_invalidation BEFORE DELETE ON chat_storage_meta_rows
      BEGIN SELECT RAISE(ABORT, 'injected receipt failure'); END
    ''');
      await expectLater(repo.rebuildGenUiSearchIndex(), throwsA(anything));
      await db.customStatement('DROP TRIGGER fail_invalidation');
      expect((await search('14')).single.firstMatchedMessageId, 'r');
    },
  );

  test('a failed explicit backfill is retried by the next search', () async {
    await put('r', _fence(_body));
    expect((await search('14')).single.firstMatchedMessageId, 'r');
    await db.delete(db.genUiSurfaceStateRows).go();
    await db.customStatement('''
      CREATE TRIGGER fail_projection BEFORE INSERT ON gen_ui_surface_state_rows
      BEGIN SELECT RAISE(ABORT, 'injected backfill failure'); END
    ''');
    await expectLater(repo.rebuildGenUiSearchIndex(), throwsA(anything));
    await db.customStatement('DROP TRIGGER fail_projection');
    expect((await search('14')).single.firstMatchedMessageId, 'r');
  });

  test(
    'a rolled-back FTS reset is retried after reopening the database',
    () async {
      await put('r', _fence(_body));
      expect((await search('14')).single.firstMatchedMessageId, 'r');
      await db.delete(db.genUiSurfaceStateRows).go();
      final file = await copyDatabase();
      await withDatabaseFile(file, (database, repository) async {
        final interrupted = UiSearchIndex(
          database,
          readMessages: repository.getMessagesByIds,
          transaction: (action) => database.transaction(() async {
            final before = await schemaVersion(database);
            await action();
            if (await schemaVersion(database) != before) {
              throw StateError('injected FTS rollback');
            }
          }),
        );
        await expectLater(interrupted.rebuild(), throwsStateError);
      });
      await withDatabaseFile(file, (_, reopened) async {
        final matches = await reopened.searchConversationMatches(
          tokens: ['14'],
        );
        expect(matches.single.messageId, 'r');
      });
    },
  );

  test(
    'completion seals unseen initial computed values and global reconciliation uses them',
    () async {
      await put('r', 'Ordinary conclusion\n${_fence(_body)}');
      final stored = await db.select(db.genUiSurfaceStateRows).getSingle();
      expect(stored.searchText, contains('Projected total: 14'));
      final match = (await repo.searchConversationMatches(
        tokens: ['14'],
      )).single;
      expect(match.messageContent, isNot(contains('Projected total: 14')));
      expect(match.searchableText, contains('Projected total: 14'));
      expect(match.searchableText, isNot(contains('root =')));
      expect(match.matchedSurfaceKey, '0:0');
      final result = (await search('14')).single;
      expect(result.firstMatchedMessageId, 'r');
      expect(result.matchedSurfaceKey, '0:0');
      expect(result.snippet, contains('14'));
      expect(await search('rowKey'), isEmpty);
      expect(await conversationFind('rowKey'), isEmpty);
    },
  );
  test('a card hit leads to the card that matched', () async {
    await put(
      'r',
      '${_fence('root = Metric(label="cart",value=1)')}\n'
          '${_fence('root = Metric(label="artwork",value=2)')}',
    );
    // "cart" only contains the word; the index matches whole-word prefixes.
    final match = (await search('art')).single;
    expect(match.matchedSurfaceKey, '0:1');
    expect(match.snippet, contains('artwork'));
  });

  test(
    'every token may match title, prose or separate surfaces before deduplication and LIMIT',
    () async {
      await put(
        'r',
        'Ordinary conclusion\n${_fence('root = Metric(label="Alpha",value=3*7)')}\n${_fence('root = Metric(label="Beta",value=4*7)')}',
      );
      for (final query in [
        'Orion 21',
        'conclusion 28',
        '21 28',
        'Orion conclusion 21 28',
      ]) {
        final result = await repo.searchConversationMatches(
          tokens: query.toLowerCase().split(' '),
        );
        expect(result.map((r) => r.conversationId).toSet(), {
          'c',
        }, reason: query);
      }
      final results = await repo.searchConversationMatches(
        tokens: ['21', '28'],
        limit: 1,
        candidateMultiplier: 1,
      );
      expect(results.map((r) => r.messageId), ['r']);
    },
  );
  test(
    'CJK LIKE combines sources and escapes percent/underscore literally',
    () async {
      await put('r', '本月概览\n${_fence('root = Text(text="净利润增长50%_达标")')}');
      expect((await search('概览 净利润')).single.conversationId, 'c');
      expect((await search('净利润 50%_')).single.firstMatchedMessageId, 'r');
      expect(await search('净利润 51%_'), isEmpty);
      final hit = (await conversationFind('净利润')).single;
      expect(hit.surfaceKey, '0:0');
      expect(hit.range.length, '净利润'.length);
      expect(await conversationFind('Text(text='), isEmpty);
    },
  );
  test(
    'initial search survives changed inputs/view and a missing/corrupt cache without touching save time',
    () async {
      await put('r', _fence(_body));
      final controller = UiSurfaceController(
        owner: const UiSurfaceOwner(revisionId: 'r', surfaceKey: '0:0'),
      );
      controller.updateSource(
        '${UiCatalog.header}\n$_body\n',
        closed: true,
        generation: UiGenerationStatus.complete,
      );
      addTearDown(controller.dispose);
      controller.setInputs({'a': 9}, token: controller.token);
      controller.setView('table', {
        'filter': 'Nothing',
        'pageSize': 20,
      }, token: controller.token);
      final lease = repo.genUiStates.attach(
        'c',
        controller.owner,
        controller.sourceHash!,
      )!;
      repo.genUiStates.accept(lease, controller.captureSnapshot());
      await repo.genUiStates.flush();
      final before = await db.select(db.genUiSurfaceStateRows).getSingle();
      expect(before.stateJson, contains('Nothing'));
      expect((await search('14')).single.firstMatchedMessageId, 'r');
      expect(await search('18'), isEmpty);
      await db
          .update(db.genUiSurfaceStateRows)
          .write(
            const GenUiSurfaceStateRowsCompanion(searchText: Value('poison')),
          );
      await db.customStatement('DROP TABLE gen_ui_surface_search');
      await repo.rebuildGenUiSearchIndex();
      final after = await db.select(db.genUiSurfaceStateRows).getSingle();
      expect(after.stateJson, before.stateJson);
      expect(after.updatedAt, before.updatedAt);
      expect(after.stateVersion, before.stateVersion);
      expect(after.searchText, contains('Projected total: 14'));
      expect(after.searchText, contains('Original data'));
      expect(await search('poison'), isEmpty);
      expect((await search('14')).single.firstMatchedMessageId, 'r');
    },
  );
  test(
    'restored rows without a cache are searchable before any widget is created',
    () async {
      await put('r', _fence(_body));
      await db.delete(db.genUiSurfaceStateRows).go();
      final match = (await search('14')).single;
      expect(match.firstMatchedMessageId, 'r');
      expect(await db.select(db.genUiSurfaceStateRows).get(), hasLength(1));
    },
  );
  test(
    'selected revision and scope filters precede final candidate limit',
    () async {
      await put(
        'v1',
        _fence('root = Metric(label="Older",value=3*7)'),
        group: 'slot',
        version: 1,
      );
      await put(
        'v2',
        _fence('root = Metric(label="Current",value=4*7)'),
        group: 'slot',
        version: 2,
      );
      expect(await search('21'), isEmpty);
      expect((await search('28')).single.firstMatchedMessageId, 'v2');
      expect(
        (await repo.searchConversationMatches(
          tokens: ['21'],
          includeAllRevisions: true,
        )).single.messageId,
        'v1',
      );
      expect(
        await repo.searchConversationMatches(
          tokens: ['28'],
          excludeConversationId: 'c',
          limit: 1,
          candidateMultiplier: 1,
        ),
        isEmpty,
      );
      await repo.putConversation(
        Conversation(id: 'other', title: 'Other', assistantId: 'someone'),
      );
      await put(
        'other-r',
        _fence('root = Metric(label="Elsewhere",value=4*7)'),
        conversation: 'other',
      );
      expect(
        (await repo.searchConversationMatches(
          tokens: ['28'],
          conversationId: 'c',
          limit: 1,
          candidateMultiplier: 1,
        )).single.messageId,
        'v2',
      );
      expect(
        (await repo.searchConversationMatches(
          tokens: ['28'],
          assistantId: 'wanted',
        )).map((r) => r.conversationId),
        ['c'],
      );
    },
  );
  test(
    'source mapping handles a split language tag, nontext boundaries and CRLF',
    () async {
      final source = _fence(_body).replaceAll('\n', '\r\n');
      await put(
        'r',
        '',
        parts: [
          const TextPart('```kelivo-'),
          TextPart(source.substring('```kelivo-'.length)),
        ],
      );
      await db.delete(db.genUiSurfaceStateRows).go();
      final match = (await search('14')).single;
      expect(match.matchedSurfaceKey, '0:0');
      expect(match.snippet, contains('14'));
    },
  );
  test(
    'user, nested and unproved UI never activate or invent computed data',
    () async {
      await put('user', _fence(_body), role: 'user');
      await put(
        'quote',
        _fence(_body).split('\n').map((l) => '> $l').join('\n'),
      );
      await put('unknown', _fence(_body), completed: false);
      expect(await search('14'), isEmpty);
      expect(await db.select(db.genUiSurfaceStateRows).get(), isEmpty);
    },
  );
  test(
    'table indexes bounded initial rows with an explicit omission notice',
    () async {
      final data = [
        for (var i = 0; i < 100; i++) {'id': 'row$i', 'name': 'value$i'},
      ];
      await put(
        'r',
        _fence(
          'root = DataTable(data=${jsonEncode(data)},rowKey="id",columns=[{"key":"name","label":"Description"}])',
        ),
      );
      final row = await db.select(db.genUiSurfaceStateRows).getSingle();
      expect(
        utf8.encode(row.searchText).length,
        lessThanOrEqualTo(UiBudgets.searchTextBytes),
      );
      expect(row.searchText, contains('not included in search'));
      expect((await search('value0')).single.firstMatchedMessageId, 'r');
      expect(await search('value99'), isEmpty);
    },
  );
  test('parent deletion leaves no derived FTS rows', () async {
    await put('r', _fence(_body));
    await search('14');
    await repo.deleteMessages(
      conversationId: 'c',
      messageIds: {'r'},
      versionSelectionChanges: const {},
    );
    expect(await db.select(db.genUiSurfaceStateRows).get(), isEmpty);
    expect(
      await db.customSelect('SELECT rowid FROM gen_ui_surface_search').get(),
      isEmpty,
    );
    expect(await search('14'), isEmpty);
  });
  test(
    'literal UI metadata-looking text remains visible while prose metadata stays hidden',
    () async {
      await put(
        'r',
        '<reasoning>PrivateNeedle</reasoning>\n${_fence('root = Text(text="<think>VisibleNeedle</think>")')}',
      );
      expect((await search('VisibleNeedle')).single.firstMatchedMessageId, 'r');
      expect(await search('PrivateNeedle'), isEmpty);
    },
  );
  test(
    'metadata-only visibility and streaming changes refresh an already initialized index',
    () async {
      await put(
        'r',
        '<think>\n\n${_fence('root = Metric(label="Visible result",value=3*7)')}\n\n</think>',
      );
      expect(await search('21'), isEmpty);
      await repo.updateMessageFields(
        'r',
        reasoningSegmentsJson: jsonEncode({
          'v': 2,
          'segments': [
            {'text': 'Provider reasoning'},
          ],
        }),
      );
      expect((await search('21')).single.firstMatchedMessageId, 'r');
      await repo.updateMessageFields('r', isStreaming: true);
      expect(await search('21'), isEmpty);
      await repo.updateMessageFields('r', isStreaming: false);
      expect((await search('21')).single.firstMatchedMessageId, 'r');
      await repo.updateMessageFields(
        'r',
        reasoningSegmentsJson: '{"v":2,"segments":[]}',
      );
      expect(await search('21'), isEmpty);
    },
  );
  test(
    'source-only hits never consume the final visible candidate limit',
    () async {
      // Cross a raw SQL page boundary as well as the final one-result boundary.
      for (var i = 0; i < 66; i++) {
        await put('dsl-$i', _fence('root = Metric(label="A",value=1)'));
      }
      await put('visible', _fence('root = Text(text="Metric")'));
      final matches = await repo.searchConversationMatches(
        tokens: ['Metric'],
        limit: 1,
        candidateMultiplier: 1,
      );
      expect(matches.single.messageId, 'visible');
      expect(matches.single.searchableText, 'Metric');
      expect((await search('Metric')).single.firstMatchedMessageId, 'visible');
    },
  );
  test(
    'a DSL-only candidate can still yield a genuine title-only result',
    () async {
      await repo.putConversation(Conversation(id: 'c', title: 'Metric'));
      await put('r', _fence('root = Metric(label="A",value=1)'));
      final match = (await repo.searchConversationMatches(
        tokens: ['Metric'],
        limit: 1,
        candidateMultiplier: 1,
      )).single;
      expect(match.messageId, isNull);
      expect(match.searchableText, isNull);
      expect((await search('Metric')).single.titleMatched, isTrue);
    },
  );
  test('251 query tokens do not exceed a compound SELECT ceiling', () async {
    final tokens = List.generate(251, (i) => 'term$i');
    await put('r', tokens.join(' '), role: 'user');
    final matches = await repo.searchConversationMatches(
      tokens: tokens,
      limit: 1,
      candidateMultiplier: 1,
    );
    expect(matches.single.messageId, 'r');
  });
  test(
    'real final checkpoint indexes only after durable completed evidence',
    () async {
      final message = ChatMessage(
        id: 'r',
        conversationId: 'c',
        role: 'assistant',
        isStreaming: true,
        content: _fence('root = Metric(label="Total",value=3*7)'),
      );
      await repo.putMessage(message);
      var run = await repo.createGenerationRun(
        id: 'run-r',
        conversationId: 'c',
        targetRevisionId: 'r',
        createdAt: DateTime.now(),
      );
      for (final state in [
        GenerationRunState.requesting,
        GenerationRunState.streaming,
      ]) {
        run = await repo.transitionGenerationRun(
          id: run.id,
          expectedState: run.state,
          expectedStateRevision: run.stateRevision,
          nextState: state,
          updatedAt: DateTime.now(),
        );
      }
      expect(await search('21'), isEmpty);
      await repo.finalizeGenerationRun(
        message: message.copyWith(isStreaming: false),
        toolEvents: const [],
        generationRunId: run.id,
        expectedState: run.state,
        expectedStateRevision: run.stateRevision,
        terminalState: GenerationRunState.completed,
      );
      expect((await search('21')).single.firstMatchedMessageId, 'r');
    },
  );
  test(
    'duplicating a never displayed completed message seals a searchable target',
    () async {
      await put('r', _fence('root = Metric(label="Total",value=3*7)'));
      final copy = (await repo.duplicateConversation('c'))!;
      final match = (await repo.searchConversationMatches(
        tokens: ['21'],
        conversationId: copy.id,
      )).single;
      expect(match.messageId, isNot('r'));
      expect(match.searchableText, contains('Total: 21'));
      expect(match.matchedSurfaceKey, '0:0');
    },
  );
  test(
    'bounded candidates retain new keyword evidence beyond duplicate early hits',
    () async {
      await put('a1', _fence('root = Text(text="Alpha")'));
      await put('a2', _fence('root = Text(text="Alpha")'));
      await put('b', _fence('root = Text(text="Beta")'));
      final matches = await repo.searchConversationMatches(
        tokens: ['Alpha', 'Beta'],
        limit: 2,
        candidateMultiplier: 1,
      );
      expect(matches.map((m) => m.messageId), ['a1', 'b']);
      expect(
        matches.every((m) => m.verifiedTokens.containsAll({'alpha', 'beta'})),
        isTrue,
      );
    },
  );
  test(
    'conversation evidence survives a cap smaller than its matching message count',
    () async {
      await put('plain', 'Alpha', role: 'user');
      await put('ui', _fence('root = Text(text="Beta")'));
      final limited = _SearchService(repo, candidateMultiplier: 1);
      addTearDown(limited.dispose);
      final matches = await limited.searchConversationMatches(
        tokens: const ['alpha', 'beta'],
        limit: 1,
      );
      expect(matches.map((match) => match.conversationId).toSet(), {'c'});
      expect(matches.first.messageId, 'plain');
      expect(matches.first.searchableText, contains('Alpha'));
      expect({
        for (final match in matches) ...match.verifiedTokens,
      }, containsAll(['alpha', 'beta']));
    },
  );
  test(
    'title-only fallback does not duplicate a later body hit and consume another conversation slot',
    () async {
      await repo.putConversation(
        Conversation(id: 'c', title: 'Metric', updatedAt: DateTime.utc(2026)),
      );
      await put('dsl', _fence('root = Metric(label="A",value=1)'));
      await put('visible', _fence('root = Text(text="Metric")'));
      await repo.putConversation(
        Conversation(id: 'd', title: 'Other', updatedAt: DateTime.utc(2020)),
      );
      await put(
        'other-r',
        _fence('root = Text(text="Metric")'),
        conversation: 'd',
      );
      final matches = await repo.searchConversationMatches(
        tokens: ['Metric'],
        limit: 2,
        candidateMultiplier: 1,
      );
      expect(matches.map((m) => m.messageId), ['visible', 'other-r']);
    },
  );
  test(
    'filtered early rows cannot skip the rest of a raw candidate page',
    () async {
      await repo.putConversation(
        Conversation(id: 'c', title: 'First', updatedAt: DateTime.utc(2026)),
      );
      await put('hidden', '<think>Metric</think>');
      await put('visible', _fence('root = Text(text="Metric")'));
      await repo.putConversation(
        Conversation(id: 'd', title: 'Second', updatedAt: DateTime.utc(2020)),
      );
      await put(
        'next',
        _fence('root = Text(text="Metric")'),
        conversation: 'd',
      );
      final matches = await repo.searchConversationMatches(
        tokens: ['Metric'],
        limit: 2,
        candidateMultiplier: 1,
      );
      expect(matches.map((m) => m.messageId), ['visible', 'next']);
    },
  );
  test(
    'surface hits retain UTF-16 offsets after supplementary characters',
    () async {
      await put('r', _fence('root = Text(text="🙂🙂Target🙂🙂")'));
      final hit = (await conversationFind('Target')).single;
      expect(hit.range.start, greaterThanOrEqualTo('🙂🙂'.length));
      expect(hit.range.length, 'Target'.length);
      expect(hit.surfaceKey, '0:0');
    },
  );
}
