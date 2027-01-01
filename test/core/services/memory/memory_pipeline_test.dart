import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/business_data.dart';
import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/database/business_repository.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/auto_retry_options.dart';
import 'package:Kelivo/core/models/reasoning_request.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/memory_entry.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/memory_provider_v2.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/retry_policy.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/api/chat_api_service.dart';
import 'package:Kelivo/core/services/api/retry_policy.dart';
import 'package:Kelivo/core/services/memory/memory_gatekeeper.dart';
import 'package:Kelivo/core/services/memory/memory_pipeline.dart';
import 'package:Kelivo/core/services/memory/memory_prompts.dart';
import 'package:Kelivo/core/services/memory/memory_repository.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

class _CountingTextRepository extends ChatDatabaseRepository {
  _CountingTextRepository(super.db);

  final textReads = <int>[];

  @override
  Future<List<ChatMessageText>> getMessageTexts(
    List<String> ids, {
    int? trimmedPrefixLength,
  }) {
    textReads.add(ids.length);
    return super.getMessageTexts(ids, trimmedPrefixLength: trimmedPrefixLength);
  }
}

class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationCachePath() async => '$path/cache';

  @override
  Future<String?> getTemporaryPath() async => '$path/tmp';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase database;
  late BusinessPreferences preferences;
  late ChatDatabaseRepository chatRepository;
  late MemoryRepository memoryRepository;
  late ChatService chatService;
  late SettingsProvider settings;
  late AssistantProvider assistants;
  late List<String> modelPrompts;
  late Future<String> Function(String prompt, String? requestId) respondToModel;
  late MemoryPipelineService pipeline;
  late Directory tempDir;
  late PathProviderPlatform previousPathProvider;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('kelivo_memory_pipeline_');
    previousPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);

    database = AppDatabase.open(file: File('${tempDir.path}/chat.sqlite'));
    final businessRepository = BusinessRepository(database);
    preferences = BusinessPreferences(businessRepository);
    chatRepository = ChatDatabaseRepository(database);
    memoryRepository = MemoryRepository(preferences);
    await chatRepository.ensureReady();
    await preferences.load();

    chatService = ChatService(existingRepository: chatRepository);
    await chatService.init();

    settings = SettingsProvider(preferences);
    await settings.loaded;
    await settings.setMemoryModel('openai', 'gpt-test');
    await settings.setMemoryPromptLang('zh');

    // Seed a listed model so existence check passes.
    final cfg = settings.getProviderConfig('openai');
    await settings.setProviderConfig(
      'openai',
      cfg.copyWith(models: ['gpt-test']),
    );

    assistants = AssistantProvider(
      preferences: preferences,
      chatService: chatService,
    );
    await assistants.loaded;

    final memoryV2 = MemoryProviderV2(
      repository: memoryRepository,
      chatRepository: chatRepository,
    );

    modelPrompts = [];
    respondToModel = (_, _) async =>
        '<gate><user_memory>false</user_memory></gate>';
    pipeline = MemoryPipelineService(
      chatService: chatService,
      repository: memoryRepository,
      chatRepository: chatRepository,
      settings: () => settings,
      assistants: () => assistants,
      memoryV2: () => memoryV2,
      generateText:
          ({
            required ProviderConfig config,
            required String modelId,
            required String prompt,
            String? conversationId,
            String? requestId,
            ReasoningRequest reasoning = ReasoningRequest.auto,
          }) async {
            modelPrompts.add(prompt);
            return respondToModel(prompt, requestId);
          },
    );
  });

  tearDown(() async {
    PathProviderPlatform.instance = previousPathProvider;
    await chatService.close();
    await database.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<void> seedAssistant(String id) async {
    final raw = preferences.getString(BusinessEntityKind.assistant.sourceKey);
    final list = <Map<String, dynamic>>[
      if (raw != null && raw.isNotEmpty)
        for (final item in jsonDecode(raw) as List)
          (item as Map).cast<String, dynamic>(),
    ];
    if (!list.any((item) => item['id'] == id)) {
      list.add({
        'id': id,
        'name': id,
        'enableMemory': true,
        'autoOrganizeMemory': true,
      });
    }
    await preferences.setString(
      BusinessEntityKind.assistant.sourceKey,
      jsonEncode(list),
    );
  }

  Assistant assistant({
    MemorySmartAddMode mode = MemorySmartAddMode.batched,
    MemoryWriteScope scope = MemoryWriteScope.alwaysGlobal,
  }) {
    return Assistant(
      id: 'a1',
      name: 'A1',
      enableMemory: true,
      autoOrganizeMemory: true,
      memorySmartAddMode: mode,
      memoryWriteScope: scope,
    );
  }

  List<({ChatMessage message, int order})> sampleWindow({
    required String conversationId,
    int endOrder = 3,
  }) {
    return [
      (
        message: ChatMessage(
          role: 'user',
          content: '我是大学生，学软件工程。',
          conversationId: conversationId,
        ),
        order: endOrder - 1,
      ),
      (
        message: ChatMessage(
          role: 'assistant',
          content: '了解了。',
          conversationId: conversationId,
        ),
        order: endOrder,
      ),
    ];
  }

  group('§12.10 conversation summary double gate', () {
    test('requires both switches', () {
      expect(
        MemoryPipelineService.shouldGenerateConversationSummary(
          allowPastConversationRecall: true,
          generateConversationSummary: true,
        ),
        isTrue,
      );
      expect(
        MemoryPipelineService.shouldGenerateConversationSummary(
          allowPastConversationRecall: true,
          generateConversationSummary: false,
        ),
        isFalse,
      );
      expect(
        MemoryPipelineService.shouldGenerateConversationSummary(
          allowPastConversationRecall: false,
          generateConversationSummary: true,
        ),
        isFalse,
      );
    });
  });

  group('buildConversationText', () {
    test('retains the same suffix after applying both text limits', () {
      final messages = List.generate(
        30,
        (i) => ChatMessage(
          role: 'user',
          conversationId: 'c',
          content: '$i-${'x' * 2100}',
        ),
      );
      final full = messages
          .map((m) => 'User: ${m.content.substring(0, 2000)}…')
          .join('\n\n');
      expect(
        MemoryPipelineService.buildConversationText(
          messages,
          MemoryPromptLang.en,
        ),
        '…${full.substring(full.length - 12000)}',
      );
    });
    test('uses zh/en prefixes and TextPart text only', () {
      final msgs = [
        ChatMessage(
          role: 'user',
          conversationId: 'c',
          parts: const [
            TextPart('hello  world'),
            ImagePart(uri: '/tmp/a.png'),
          ],
        ),
        ChatMessage(role: 'assistant', content: 'hi', conversationId: 'c'),
        ChatMessage(role: 'tool', content: 'ignored', conversationId: 'c'),
      ];
      final zh = MemoryPipelineService.buildConversationText(
        msgs,
        MemoryPromptLang.zh,
      );
      expect(zh, contains('用户：'));
      expect(zh, contains('助手：'));
      expect(zh, contains('hello  world'));
      expect(zh, isNot(contains('/tmp/a.png')));
      expect(zh, isNot(contains('[image:')));
      expect(zh, isNot(contains('ignored')));

      final en = MemoryPipelineService.buildConversationText(
        msgs,
        MemoryPromptLang.en,
      );
      expect(en, contains('User: '));
      expect(en, contains('Assistant: '));
    });
  });

  group('memory organize window', () {
    test(
      'worker bounds trimmed text and keeps Unicode intact at the prompt limit',
      () async {
        final convo = await chatService.createConversation(title: 'long text');
        final prefix = 'a' * 1999;
        final message = await chatService.addMessage(
          conversationId: convo.id,
          role: 'user',
          parts: [
            TextPart('\u2003$prefix'),
            const ReasoningPart('private'),
            TextPart('😀 \u0000${'b' * 100000}  '),
          ],
        );
        final rows = await chatRepository.getMessageTexts([
          message.id,
        ], trimmedPrefixLength: 2000);
        expect(rows.single.text, '$prefix😀');
        final prompt = MemoryPipelineService.buildConversationText([
          message,
        ], MemoryPromptLang.en);
        expect(prompt, 'User: $prefix…');
        expect(
          await chatService.generateSummarySource(convo.id, start: 0, end: 1),
          prefix,
        );
      },
    );

    test(
      'manual organize advances the saved watermark and excludes prior text on the next run',
      () async {
        final id = await assistants.addAssistant(name: 'Memory');
        await assistants.updateAssistant(
          assistants.getById(id)!.copyWith(enableMemory: true),
        );
        final convo = await chatService.createConversation(
          title: 'manual',
          assistantId: id,
        );
        await chatService.addMessage(
          conversationId: convo.id,
          role: 'user',
          content: 'first question',
        );
        await chatService.addMessage(
          conversationId: convo.id,
          role: 'assistant',
          parts: const [
            ReasoningPart('hidden payload'),
            TextPart('first answer'),
          ],
        );
        final first = await pipeline.runNow(
          conversationId: convo.id,
          assistantId: id,
        );
        expect(first.advanced, isTrue);
        expect(first.windowSize, 2);
        expect(
          (await chatRepository.getConversation(
            convo.id,
          ))!.lastMemoryExtractedOrder,
          1,
        );
        expect(
          modelPrompts.single,
          contains('用户：first question\n\n助手：first answer'),
        );
        expect(modelPrompts.single, isNot(contains('hidden payload')));
        await chatService.addMessage(
          conversationId: convo.id,
          role: 'user',
          content: 'new question',
        );
        final next = await pipeline.runNow(
          conversationId: convo.id,
          assistantId: id,
        );
        expect(next.windowSize, 1);
        expect(
          (await chatRepository.getConversation(
            convo.id,
          ))!.lastMemoryExtractedOrder,
          2,
        );
        expect(modelPrompts.last, contains('用户：new question'));
        expect(modelPrompts.last, isNot(contains('first question')));
      },
    );

    test(
      '8,000 revisions read only eligible text and keep full window bounds',
      () async {
        final convo = await chatService.createConversation(
          title: 'long history',
        );
        await database.customStatement(
          '''
WITH RECURSIVE history(n) AS (
 SELECT 0 UNION ALL SELECT n + 1 FROM history WHERE n < 7999
)
INSERT INTO message_rows (id, conversation_id, role, timestamp, message_order)
SELECT 'm' || n, ?, CASE n % 2 WHEN 0 THEN 'user' ELSE 'assistant' END, n, n FROM history
''',
          [convo.id],
        );
        await database.customStatement(
          '''
INSERT INTO message_part_rows (conversation_id, revision_id, ordinal, kind, payload, created_at, updated_at)
SELECT conversation_id, id, 0, 'text', id, 0, 0 FROM message_rows WHERE conversation_id = ?
''',
          [convo.id],
        );
        final reader = _CountingTextRepository(database);
        final visited = <String>[];
        Future<({int startOrder, int endOrder, int length})?> read(
          int watermark,
          int turns, {
          int limit = 20,
        }) {
          visited.clear();
          return reader.readMemoryOrganizeWindow(
            convo.id,
            watermark: watermark,
            minAssistantTurns: turns,
            firstWindowLimit: 20,
            textPrefixLength: 2001,
            addText: (role, text) {
              visited.add(text);
              return visited.length < limit;
            },
          );
        }

        expect((await read(7998, 2))!.length, 0);
        expect(visited, isEmpty);
        expect(reader.textReads, isEmpty);
        expect(await read(7998, 1), (
          startOrder: 7999,
          endOrder: 7999,
          length: 1,
        ));
        expect(visited, ['m7999']);
        expect(reader.textReads, [1]);
        expect(await read(-1, 20), (
          startOrder: 7980,
          endOrder: 7999,
          length: 20,
        ));
        expect(visited, List.generate(20, (i) => 'm${7999 - i}'));
        expect(await read(9, 20, limit: 3), (
          startOrder: 10,
          endOrder: 7999,
          length: 7990,
        ));
        expect(visited, ['m7999', 'm7998', 'm7997']);
        expect(reader.textReads, [1, 20, 20]);
      },
    );

    test(
      'uses raw positions across gaps and only counts the selected revisions',
      () async {
        final convo = await chatService.createConversation(title: 'versions');
        Future<void> put(
          String id,
          String role,
          int order, {
          String? group,
          int version = 0,
          bool live = false,
          List<MessagePart>? parts,
        }) => chatRepository.putMessage(
          ChatMessage(
            id: id,
            conversationId: convo.id,
            role: role,
            content: id,
            parts: parts,
            groupId: group,
            version: version,
            isStreaming: live,
          ),
          messageOrder: order,
        );
        Future<List<String>?> window(
          int watermark,
          int minTurns, {
          int cap = 20,
        }) async {
          final contents = <String>[];
          final bounds = await chatRepository.readMemoryOrganizeWindow(
            convo.id,
            watermark: watermark,
            minAssistantTurns: minTurns,
            firstWindowLimit: cap,
            textPrefixLength: 2001,
            addText: (role, text) {
              contents.add(text);
              return true;
            },
          );
          return bounds == null ? null : contents.reversed.toList();
        }

        await put('u', 'user', 10);
        await put('a', 'assistant', 20);
        await put('b', 'assistant', 35);
        await put(
          'a1',
          'assistant',
          90,
          group: 'a',
          version: 1,
          parts: const [
            TextPart('a'),
            ReasoningPart('private reasoning'),
            ImagePart(uri: 'photo.png'),
            TextPart('1'),
          ],
        );
        await put('u2', 'user', 100);
        expect(await window(-1, 3), isEmpty);
        expect(await window(-1, 2, cap: 1), ['u2']);
        expect(await window(2, 1), ['a1', 'u2']);
        await chatService.setSelectedVersion(convo.id, 'a', 0);
        expect(await window(2, 1), isEmpty);
        expect(await window(0, 2), ['a', 'b', 'u2']);
        expect(await window(2, 0), ['u2']);
        await put('pending', 'assistant', 200, live: true);
        expect(await window(0, 0), isNull);
      },
    );
  });

  group('temporary conversations', () {
    test('are never organized into long-term memory', () async {
      // A temporary chat is discarded when the user leaves it, so distilling
      // it would outlive the conversation they asked to be throwaway.
      await seedAssistant('a1');
      final temp = await chatService.createDraftConversation(
        title: 'temp',
        assistantId: 'a1',
        temporary: true,
      );
      expect(chatService.isTemporaryConversation(temp.id), isTrue);

      final result = await pipeline.runNow(
        conversationId: temp.id,
        assistantId: 'a1',
      );
      expect(result.advanced, isFalse);
      expect(result.error, 'temporary_conversation');

      // The auto path must be just as silent.
      pipeline.scheduleIfNeeded(conversationId: temp.id, assistantId: 'a1');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        await chatRepository.queryVisibleMemories(assistantId: 'a1'),
        isEmpty,
      );
    });
  });

  group('background refresh does not narrow the UI', () {
    test('reloadCurrentScope keeps a global listing intact', () async {
      // The global memory page loads every assistant. A background run knows
      // only the assistant it ran for, and passing that id would drop every
      // other assistant's entries from the open list.
      final memoryV2 = MemoryProviderV2(
        repository: memoryRepository,
        chatRepository: chatRepository,
      );
      await memoryRepository.create(
        scope: MemoryScope.assistant,
        assistantId: 'a1',
        type: MemoryType.identity,
        content: 'Belongs to a1.',
        source: MemorySource.manual,
      );
      await memoryRepository.create(
        scope: MemoryScope.assistant,
        assistantId: 'a2',
        type: MemoryType.identity,
        content: 'Belongs to a2.',
        source: MemorySource.manual,
      );

      await memoryV2.refreshAll();
      expect(memoryV2.entries, hasLength(2));

      await memoryV2.reloadCurrentScope();
      expect(
        memoryV2.entries,
        hasLength(2),
        reason: 'a background reload must not change the visible scope',
      );

      // Same contract as ToolHandlerService.onMutated: a write for one
      // assistant must not collapse an open global listing.
      await memoryRepository.create(
        scope: MemoryScope.assistant,
        assistantId: 'a1',
        type: MemoryType.identity,
        content: 'Another a1 fact.',
        source: MemorySource.tool,
      );
      await memoryV2.reloadCurrentScope();
      expect(memoryV2.entries, hasLength(3));
      expect(
        memoryV2.entries.any((e) => e.assistantId == 'a2'),
        isTrue,
        reason: 'a1 tool writes must leave a2 entries visible',
      );
    });
  });

  group('processWindow watermark + short-circuit', () {
    test('Gatekeeper false advances watermark and skips Extract', () async {
      await seedAssistant('a1');
      final convo = await chatService.createConversation(
        title: 't',
        assistantId: 'a1',
      );
      expect(convo.lastMemoryExtractedOrder, -1);

      var calls = 0;
      final result = await pipeline.processWindow(
        conversationId: convo.id,
        assistant: assistant(),
        settings: settings,
        watermark: -1,
        window: sampleWindow(conversationId: convo.id, endOrder: 5),
        llmCall: (prompt) async {
          calls++;
          expect(prompt, contains('分析以下对话'));
          return '<gate><user_memory>false</user_memory></gate>';
        },
      );
      expect(result.advanced, isTrue);
      expect(result.gate, MemoryGateParseResult.skip);
      expect(calls, 1); // no Extract
      expect(convo.lastMemoryExtractedOrder, 5);
    });

    test('Gatekeeper malformed does not advance', () async {
      await seedAssistant('a1');
      final convo = await chatService.createConversation(
        title: 't',
        assistantId: 'a1',
      );
      final result = await pipeline.processWindow(
        conversationId: convo.id,
        assistant: assistant(),
        settings: settings,
        watermark: -1,
        window: sampleWindow(conversationId: convo.id, endOrder: 2),
        llmCall: (_) async => '???',
      );
      expect(result.advanced, isFalse);
      expect(result.gate, MemoryGateParseResult.malformed);
      expect(convo.lastMemoryExtractedOrder, -1);
    });

    test('Extract malformed does not advance', () async {
      await seedAssistant('a1');
      final convo = await chatService.createConversation(
        title: 't',
        assistantId: 'a1',
      );
      var step = 0;
      final result = await pipeline.processWindow(
        conversationId: convo.id,
        assistant: assistant(),
        settings: settings,
        watermark: -1,
        window: sampleWindow(conversationId: convo.id, endOrder: 4),
        llmCall: (_) async {
          step++;
          if (step == 1) {
            return '<gate><user_memory>true</user_memory></gate>';
          }
          return 'no extracted tag';
        },
      );
      expect(result.advanced, isFalse);
      expect(result.error, 'extract_parse_failed');
      expect(convo.lastMemoryExtractedOrder, -1);
    });

    test('successful extract + smart add advances watermark', () async {
      await seedAssistant('a1');
      final convo = await chatService.createConversation(
        title: 't',
        assistantId: 'a1',
      );
      var step = 0;
      final result = await pipeline.processWindow(
        conversationId: convo.id,
        assistant: assistant(mode: MemorySmartAddMode.perItem),
        settings: settings,
        watermark: -1,
        window: sampleWindow(conversationId: convo.id, endOrder: 7),
        llmCall: (prompt) async {
          step++;
          if (step == 1) {
            return '<gate><user_memory>true</user_memory></gate>';
          }
          if (step == 2) {
            return '''
<extracted>
<item type="identity">用户是大学生，学习软件工程。</item>
</extracted>
''';
          }
          // Smart Add per-item
          return jsonEncode({
            'action': 'NEW',
            'targetId': null,
            'mergedContent': null,
            'relatedIds': <String>[],
          });
        },
      );
      expect(result.advanced, isTrue);
      expect(result.extractedCount, 1);
      expect(convo.lastMemoryExtractedOrder, 7);
      final entries = await chatRepository.queryVisibleMemories(
        assistantId: 'a1',
        type: MemoryType.identity,
      );
      expect(entries, isNotEmpty);
      expect(entries.first.source, MemorySource.extracted);
    });

    test('user prompt override is used for Gatekeeper', () async {
      await seedAssistant('a1');
      await settings.setMemoryGatePromptZh('OVERRIDE-GATE {{conversation}}');
      final convo = await chatService.createConversation(
        title: 't',
        assistantId: 'a1',
      );
      String? seen;
      await pipeline.processWindow(
        conversationId: convo.id,
        assistant: assistant(),
        settings: settings,
        watermark: -1,
        window: sampleWindow(conversationId: convo.id),
        llmCall: (prompt) async {
          seen = prompt;
          return '<gate><user_memory>false</user_memory></gate>';
        },
      );
      expect(seen, startsWith('OVERRIDE-GATE '));
      expect(seen, isNot(contains(MemoryPrompts.gateZh.substring(0, 8))));
    });
  });

  group('profile access during memory organization', () {
    for (final (enabled, revokeDuring) in [
      (false, null),
      (true, 'extract'),
      (true, 'distill'),
      (true, 'retry'),
      (true, null),
    ]) {
      test('profile enabled=$enabled, revoked during $revokeDuring', () async {
        final id = await assistants.addAssistant(name: 'Memory');
        Future<void> setAccess(bool value) => assistants.updateAssistant(
          assistants
              .getById(id)!
              .copyWith(
                enableMemory: true,
                useUserProfile: value,
                memorySmartAddMode: MemorySmartAddMode.perItem,
              ),
        );
        await setAccess(enabled);
        final chat = await chatService.createConversation(
          title: 'Profile test',
          assistantId: id,
        );
        await chatService.addMessage(
          conversationId: chat.id,
          role: 'user',
          content: 'I build apps.',
        );
        await memoryRepository.putProfileField(
          'preferred_name',
          'ProfileBefore',
          MemorySource.manual,
        );
        await settings.setMemoryGatePromptZh('gate {{conversation}}');
        await settings.setMemoryExtractPromptZh('extract {{conversation}}');
        await settings.setMemoryProfileDistillPromptZh(
          'distill {{profileBlock}}',
        );
        var profileAttempts = 0;
        respondToModel = (prompt, requestId) async {
          if (prompt.startsWith('gate ')) {
            return '<gate><user_memory>true</user_memory></gate>';
          }
          if (prompt.startsWith('extract ')) {
            if (revokeDuring == 'extract') await setAccess(false);
            return '<extracted><item type="identity">Builds apps.</item></extracted>';
          }
          if (prompt.startsWith('distill ')) {
            if (revokeDuring == 'distill') await setAccess(false);
            if (revokeDuring == 'retry') {
              final server = await HttpServer.bind(
                InternetAddress.loopbackIPv4,
                0,
              );
              final previous = AutoRetryConfig.current;
              AutoRetryConfig.current = previous.copyWith(
                enabled: true,
                maxRetries: 1,
                initialDelayMs: 500,
                jitter: false,
              );
              final revoked = Completer<void>();
              server.listen((request) async {
                await request.drain<void>();
                profileAttempts++;
                request.response.statusCode = HttpStatus.tooManyRequests;
                await request.response.close();
                if (!revoked.isCompleted) {
                  await setAccess(false);
                  revoked.complete();
                }
              });
              try {
                return await HttpOverrides.runWithHttpOverrides(
                  () => ChatApiService.generateText(
                    config: ProviderConfig(
                      id: 'profile-test',
                      name: 'Profile test',
                      enabled: true,
                      apiKey: 'test',
                      baseUrl: 'http://127.0.0.1:${server.port}/v1',
                      providerType: ProviderKind.openai,
                    ),
                    modelId: 'test',
                    prompt: prompt,
                    requestId: requestId,
                  ),
                  _LoopbackHttpOverrides(),
                );
              } finally {
                try {
                  await revoked.future.timeout(const Duration(seconds: 5));
                } finally {
                  AutoRetryConfig.current = previous;
                  await server.close(force: true);
                }
              }
            }
            return '{"fields":[{"key":"preferred_name","value":"ProfileAfter"}]}';
          }
          return '{"action":"NEW"}';
        };

        expect(
          (await pipeline.runNow(
            conversationId: chat.id,
            assistantId: id,
          )).advanced,
          isTrue,
        );
        expect(
          (await chatRepository.queryVisibleMemories(
            assistantId: id,
          )).single.content,
          'Builds apps.',
        );
        expect(
          modelPrompts.any((prompt) => prompt.contains('ProfileBefore')),
          enabled && revokeDuring != 'extract',
        );
        expect(
          (await chatRepository.readProfileFields()).single.value,
          enabled && revokeDuring == null ? 'ProfileAfter' : 'ProfileBefore',
        );
        if (revokeDuring == 'retry') expect(profileAttempts, 1);
      });
    }
  });

  group('Distiller parse malformed fails cleanly', () {
    test('bad distiller JSON does not throw and still advances', () async {
      await seedAssistant('a1');
      final convo = await chatService.createConversation(
        title: 't',
        assistantId: 'a1',
      );
      var step = 0;
      final result = await pipeline.processWindow(
        conversationId: convo.id,
        assistant: assistant(mode: MemorySmartAddMode.perItem),
        settings: settings,
        watermark: -1,
        window: sampleWindow(conversationId: convo.id, endOrder: 9),
        llmCall: (_) async {
          step++;
          if (step == 1) {
            return '<gate><user_memory>true</user_memory></gate>';
          }
          if (step == 2) {
            return '<extracted><item type="identity">用户希望被称为小明。</item></extracted>';
          }
          if (step == 3) {
            return jsonEncode({'action': 'NEW', 'relatedIds': <String>[]});
          }
          // Distiller
          return 'not-json';
        },
      );
      expect(result.advanced, isTrue);
      expect(convo.lastMemoryExtractedOrder, 9);
    });
  });

  group('HTTP 200 risk-rejection & retry-keyword retries', () {
    MemoryPipelineService buildRetryPipeline({List<Duration>? delays}) {
      final memoryV2 = MemoryProviderV2(
        repository: memoryRepository,
        chatRepository: chatRepository,
      );
      return MemoryPipelineService(
        chatService: chatService,
        repository: memoryRepository,
        chatRepository: chatRepository,
        settings: () => settings,
        assistants: () => assistants,
        memoryV2: () => memoryV2,
        delay: (d) async {
          delays?.add(d);
        },
      );
    }

    test(
      'Gatekeeper recovers from HTTP 200 risk-rejection on retry and advances watermark',
      () async {
        final previous = AutoRetryConfig.current;
        addTearDown(() => AutoRetryConfig.current = previous);
        AutoRetryConfig.current = const AutoRetryOptions.defaults();

        await seedAssistant('a1');
        final convo = await chatService.createConversation(
          title: 't',
          assistantId: 'a1',
        );
        final delays = <Duration>[];
        final retryPipeline = buildRetryPipeline(delays: delays);

        var gateCalls = 0;
        var extractCalls = 0;
        final result = await retryPipeline.processWindow(
          conversationId: convo.id,
          assistant: assistant(mode: MemorySmartAddMode.perItem),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo.id, endOrder: 10),
          llmCall: (prompt) async {
            if (prompt.contains('<user_memory>')) {
              gateCalls++;
              if (gateCalls <= 2) {
                return 'The request was rejected because it was considered high risk';
              }
              return '<gate><user_memory>true</user_memory></gate>';
            }
            if (prompt.contains('<extracted>')) {
              extractCalls++;
              return '<extracted><item type="identity">用户是软件工程学生。</item></extracted>';
            }
            return jsonEncode({'action': 'NEW', 'relatedIds': <String>[]});
          },
        );

        expect(gateCalls, 3);
        expect(extractCalls, 1);
        expect(delays, hasLength(2));
        expect(result.advanced, isTrue);
        expect(result.error, isNull);
        expect(result.extractedCount, 1);
        expect(convo.lastMemoryExtractedOrder, 10);
      },
    );

    test(
      'Extract recovers from HTTP 200 risk-rejection and retry-keyword without re-calling Gatekeeper',
      () async {
        final previous = AutoRetryConfig.current;
        addTearDown(() => AutoRetryConfig.current = previous);
        AutoRetryConfig.current = const AutoRetryOptions.defaults();

        await seedAssistant('a1');
        final convo = await chatService.createConversation(
          title: 't',
          assistantId: 'a1',
        );
        final delays = <Duration>[];
        final retryPipeline = buildRetryPipeline(delays: delays);

        var gateCalls = 0;
        var extractCalls = 0;
        final result = await retryPipeline.processWindow(
          conversationId: convo.id,
          assistant: assistant(mode: MemorySmartAddMode.perItem),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo.id, endOrder: 11),
          llmCall: (prompt) async {
            if (prompt.contains('<user_memory>')) {
              gateCalls++;
              return '<gate><user_memory>true</user_memory></gate>';
            }
            if (prompt.contains('<extracted>')) {
              extractCalls++;
              if (extractCalls == 1) {
                return '该模型当前访问量过大，请您稍后再试';
              }
              if (extractCalls == 2) {
                return '内容安全风控拦截：considered high risk';
              }
              return '<extracted><item type="workflow">用户关注后台记忆稳定性。</item></extracted>';
            }
            return jsonEncode({'action': 'NEW', 'relatedIds': <String>[]});
          },
        );

        expect(gateCalls, 1);
        expect(extractCalls, 3);
        expect(delays, hasLength(2));
        expect(result.advanced, isTrue);
        expect(result.error, isNull);
        expect(result.extractedCount, 1);
        expect(convo.lastMemoryExtractedOrder, 11);
      },
    );

    test(
      'empty and whitespace-only HTTP 200 responses recover on retry',
      () async {
        final previous = AutoRetryConfig.current;
        addTearDown(() => AutoRetryConfig.current = previous);
        AutoRetryConfig.current = const AutoRetryOptions.defaults();

        await seedAssistant('a1');
        final convo = await chatService.createConversation(
          title: 't',
          assistantId: 'a1',
        );
        final delays = <Duration>[];
        final retryPipeline = buildRetryPipeline(delays: delays);

        var gateCalls = 0;
        final result = await retryPipeline.processWindow(
          conversationId: convo.id,
          assistant: assistant(),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo.id, endOrder: 12),
          llmCall: (_) async {
            gateCalls++;
            if (gateCalls == 1) return '';
            if (gateCalls == 2) return '   \n\t  ';
            return '<gate><user_memory>false</user_memory></gate>';
          },
        );

        expect(gateCalls, 3);
        expect(delays, hasLength(2));
        expect(result.advanced, isTrue);
        expect(result.gate, MemoryGateParseResult.skip);
        expect(convo.lastMemoryExtractedOrder, 12);
      },
    );

    test(
      'valid Extract response containing retry keywords is NOT retried',
      () async {
        final previous = AutoRetryConfig.current;
        addTearDown(() => AutoRetryConfig.current = previous);
        AutoRetryConfig.current = const AutoRetryOptions.defaults();

        await seedAssistant('a1');
        final convo = await chatService.createConversation(
          title: 't',
          assistantId: 'a1',
        );
        final delays = <Duration>[];
        final retryPipeline = buildRetryPipeline(delays: delays);

        var gateCalls = 0;
        var extractCalls = 0;
        final result = await retryPipeline.processWindow(
          conversationId: convo.id,
          assistant: assistant(mode: MemorySmartAddMode.perItem),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo.id, endOrder: 13),
          llmCall: (prompt) async {
            if (prompt.contains('<user_memory>')) {
              gateCalls++;
              return '<gate><user_memory>true</user_memory></gate>';
            }
            if (prompt.contains('<extracted>')) {
              extractCalls++;
              return '<extracted><item type="workflow">用户排查 API timeout、限流与 high risk 拦截问题。</item></extracted>';
            }
            return jsonEncode({'action': 'NEW', 'relatedIds': <String>[]});
          },
        );

        expect(gateCalls, 1);
        expect(extractCalls, 1);
        expect(delays, isEmpty);
        expect(result.advanced, isTrue);
        expect(result.extractedCount, 1);
        expect(convo.lastMemoryExtractedOrder, 13);
      },
    );

    test(
      'genuine parse failures fail immediately in 1 attempt without invoking delay',
      () async {
        final previous = AutoRetryConfig.current;
        addTearDown(() => AutoRetryConfig.current = previous);
        AutoRetryConfig.current = const AutoRetryOptions.defaults();

        await seedAssistant('a1');
        final convo1 = await chatService.createConversation(
          title: 'gate-bad',
          assistantId: 'a1',
        );
        final convo2 = await chatService.createConversation(
          title: 'extract-bad',
          assistantId: 'a1',
        );
        final delays = <Duration>[];
        final retryPipeline = buildRetryPipeline(delays: delays);

        var gateCalls = 0;
        final gateFail = await retryPipeline.processWindow(
          conversationId: convo1.id,
          assistant: assistant(),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo1.id, endOrder: 14),
          llmCall: (_) async {
            gateCalls++;
            return '{"bad": json';
          },
        );

        expect(gateCalls, 1);
        expect(delays, isEmpty);
        expect(gateFail.advanced, isFalse);
        expect(gateFail.error, 'gate_parse_failed');

        var extractCalls = 0;
        final extractFail = await retryPipeline.processWindow(
          conversationId: convo2.id,
          assistant: assistant(),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo2.id, endOrder: 15),
          llmCall: (prompt) async {
            if (prompt.contains('<user_memory>')) {
              return '<gate><user_memory>true</user_memory></gate>';
            }
            extractCalls++;
            return 'no extracted tag';
          },
        );

        expect(extractCalls, 1);
        expect(delays, isEmpty);
        expect(extractFail.advanced, isFalse);
        expect(extractFail.error, 'extract_parse_failed');
      },
    );

    test(
      'stopKeywords abort immediately in 1 attempt even when risk or retry keywords also match',
      () async {
        final previous = AutoRetryConfig.current;
        addTearDown(() => AutoRetryConfig.current = previous);
        AutoRetryConfig.current = const AutoRetryOptions.defaults();

        await seedAssistant('a1');
        final convo1 = await chatService.createConversation(
          title: 'stop-1',
          assistantId: 'a1',
        );
        final convo2 = await chatService.createConversation(
          title: 'stop-2',
          assistantId: 'a1',
        );
        final delays = <Duration>[];
        final retryPipeline = buildRetryPipeline(delays: delays);

        var calls1 = 0;
        final res1 = await retryPipeline.processWindow(
          conversationId: convo1.id,
          assistant: assistant(),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo1.id, endOrder: 16),
          llmCall: (_) async {
            calls1++;
            return 'Unauthorized: considered high risk';
          },
        );
        expect(calls1, 1);
        expect(delays, isEmpty);
        expect(res1.advanced, isFalse);
        expect(res1.error, 'gate_parse_failed');

        var calls2 = 0;
        final res2 = await retryPipeline.processWindow(
          conversationId: convo2.id,
          assistant: assistant(),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo2.id, endOrder: 17),
          llmCall: (prompt) async {
            if (prompt.contains('<user_memory>')) {
              return '<gate><user_memory>true</user_memory></gate>';
            }
            calls2++;
            return '余额不足，请稍后重试';
          },
        );
        expect(calls2, 1);
        expect(delays, isEmpty);
        expect(res2.advanced, isFalse);
        expect(res2.error, 'extract_parse_failed');
      },
    );

    test(
      'AutoRetryConfig backoff and bounded maxRetries exhaustion interact cleanly with maxWindowFailures',
      () async {
        final previous = AutoRetryConfig.current;
        addTearDown(() => AutoRetryConfig.current = previous);
        AutoRetryConfig.current = const AutoRetryOptions.defaults().copyWith(
          enabled: true,
          maxRetries: 2,
          initialDelayMs: 120,
          multiplier: 2.0,
          maxDelayMs: 1000,
          jitter: false,
        );

        await seedAssistant('a1');
        final convo = await chatService.createConversation(
          title: 'exhausted',
          assistantId: 'a1',
        );
        final delays = <Duration>[];
        final retryPipeline = buildRetryPipeline(delays: delays);

        // Run 1: 1 initial + 2 retries = 3 calls, 2 backoff sleeps, 1 window failure.
        var calls = 0;
        final r1 = await retryPipeline.processWindow(
          conversationId: convo.id,
          assistant: assistant(),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo.id, endOrder: 18),
          llmCall: (_) async {
            calls++;
            return 'The request was rejected because it was considered high risk';
          },
        );
        expect(calls, 3);
        expect(delays, [
          const Duration(milliseconds: 120),
          const Duration(milliseconds: 240),
        ]);
        expect(r1.advanced, isFalse);
        expect(r1.forcedAdvance, isFalse);
        expect(r1.error, 'gate_parse_failed:risk_rejected');
        expect(convo.lastMemoryExtractedOrder, -1);

        // Run 2 (same window): still holds watermark (2/3 window failures).
        AutoRetryConfig.current = AutoRetryConfig.current.copyWith(
          maxRetries: 1,
        );
        delays.clear();
        calls = 0;
        final r2 = await retryPipeline.processWindow(
          conversationId: convo.id,
          assistant: assistant(),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo.id, endOrder: 18),
          llmCall: (_) async {
            calls++;
            return 'content_filter';
          },
        );
        expect(calls, 2);
        expect(delays, [const Duration(milliseconds: 120)]);
        expect(r2.advanced, isFalse);
        expect(r2.forcedAdvance, isFalse);
        expect(r2.error, 'gate_parse_failed:risk_rejected');

        // Run 3: reaches maxWindowFailures = 3 and force-advances.
        final r3 = await retryPipeline.processWindow(
          conversationId: convo.id,
          assistant: assistant(),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo.id, endOrder: 18),
          llmCall: (_) async => 'The request was rejected',
        );
        expect(r3.advanced, isTrue);
        expect(r3.forcedAdvance, isTrue);
        expect(r3.error, 'gate_parse_failed:risk_rejected');
        expect(convo.lastMemoryExtractedOrder, 18);
      },
    );

    test(
      'thrown exceptions are not retried inside MemoryPipelineService when AutoRetryConfig is enabled',
      () async {
        final previous = AutoRetryConfig.current;
        addTearDown(() => AutoRetryConfig.current = previous);
        AutoRetryConfig.current = const AutoRetryOptions.defaults().copyWith(
          enabled: true,
          maxRetries: 3,
          jitter: false,
        );

        await seedAssistant('a1');
        final convo = await chatService.createConversation(
          title: 'exception',
          assistantId: 'a1',
        );
        final delays = <Duration>[];
        final retryPipeline = buildRetryPipeline(delays: delays);

        var calls = 0;
        final res = await retryPipeline.processWindow(
          conversationId: convo.id,
          assistant: assistant(),
          settings: settings,
          watermark: -1,
          window: sampleWindow(conversationId: convo.id, endOrder: 19),
          llmCall: (_) async {
            calls++;
            throw StateError('network down');
          },
        );

        expect(calls, 1);
        expect(delays, isEmpty);
        expect(res.advanced, isFalse);
        expect(res.error, contains('gate_request_failed:'));
      },
    );
  });
}
