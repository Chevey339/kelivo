import 'package:Kelivo/core/services/model_spec/model_spec_resolver.dart';
import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'package:Kelivo/features/home/services/tool_handler_service.dart';
import 'package:Kelivo/core/models/compression_config.dart';
import 'package:Kelivo/core/models/assistant_regex.dart';
import 'package:Kelivo/core/database/generation_run.dart';
import 'package:image/image.dart' as img;
import 'package:Kelivo/features/home/controllers/home_view_model.dart';
import 'package:Kelivo/features/home/controllers/chat_controller.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:Kelivo/core/models/context_operation.dart';
import 'package:Kelivo/core/models/carried_original.dart';
import 'package:Kelivo/core/models/native_compaction.dart';
import 'package:Kelivo/core/models/image_context.dart';
import 'package:Kelivo/core/models/instruction_injection.dart';
import 'package:Kelivo/core/models/world_book.dart';
import 'package:Kelivo/core/models/scheduled_task.dart';
import 'package:Kelivo/core/services/scheduled_task_text_executor.dart';
import 'package:Kelivo/core/services/memory/memory_prompts.dart';
import 'package:Kelivo/core/models/memory_entry.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/utils/multimodal_input_utils.dart';
import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/providers/memory_provider_v2.dart';
import 'package:Kelivo/core/services/memory/memory_repository.dart';
import 'package:Kelivo/core/database/business_data.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/features/home/services/context_assembly.dart';
import 'package:Kelivo/core/utils/token_estimator.dart';
import 'package:Kelivo/features/home/services/message_generation_service.dart';
import 'package:Kelivo/features/home/services/context_usage_service.dart';
import 'package:Kelivo/features/home/controllers/generation_controller.dart';
import 'package:Kelivo/features/home/controllers/stream_controller.dart'
    as stream_ctrl;
import 'package:Kelivo/core/services/mcp/mcp_tool_service.dart';
import 'package:Kelivo/core/services/workspace/workspace_tools_service.dart';
import 'package:Kelivo/core/services/logging/context_logger.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/providers/instruction_injection_provider.dart';
import 'package:Kelivo/core/providers/user_provider.dart';
import 'package:Kelivo/core/providers/world_book_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/api/request_image_context.dart';
import 'package:Kelivo/core/services/api/chat_api_service.dart';
import 'package:Kelivo/core/services/tools/generate_image_tool.dart';
import 'package:Kelivo/features/home/services/ask_user_interaction_service.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/features/home/services/message_builder_service.dart';
import 'package:Kelivo/features/home/services/ocr_service.dart';
import 'package:Kelivo/l10n/app_localizations.dart';

import '../../../support/business_test_harness.dart';

class _Chat extends ChatService {
  _Chat(this.repository) : super(existingRepository: repository);
  final ChatDatabaseRepository repository;
  final conversations = <String, Conversation>{};
  final revisions = <String, int>{};
  final storedMessages = <ChatMessage>[];
  @override
  ChatDatabaseRepository? get chatRepositoryOrNull => repository;
  @override
  Future<List<ChatMessage>> loadMessages(String id) async =>
      storedMessages.where((m) => m.conversationId == id).toList();
  @override
  List<ChatMessage> getMessages(String id) =>
      storedMessages.where((m) => m.conversationId == id).toList();

  @override
  bool get initialized => true;
  @override
  Conversation? getConversation(String id) => conversations[id];
  @override
  int contextRevision(String conversationId) => revisions[conversationId] ?? 0;

  @override
  Future<void> updateConversationExtras(
    String id,
    Map<String, dynamic> Function(Map<String, dynamic>) update, {
    Conversation? expectedOwner,
  }) async {
    await repository.updateConversationExtras(id, update);
    conversations[id] = (await repository.getConversation(id))!;
    revisions[id] = contextRevision(id) + 1;
    notifyListeners();
  }

  @override
  Future<int> resolveMessageCount(String id) async =>
      (await repository.getConversation(id))!.messageIds.length;

  @override
  Future<List<ChatMessage>> loadSelectedContextMessages(
    String id, {
    required int limit,
    String? throughRevisionId,
    bool includeFollowingAssistant = false,
  }) {
    return repository.getEffectiveContextMessages(
      id,
      limit: limit,
      throughRevisionId: throughRevisionId,
      includeFollowingAssistant: includeFollowingAssistant,
    );
  }
}

class _CompressionPaths extends PathProviderPlatform {
  _CompressionPaths(this.path);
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

class _Routes extends Fake implements McpToolRouteSnapshot {
  @override
  bool containsExposedName(String name) => false;
}

class _Stream extends Fake implements stream_ctrl.StreamController {}

class _Mcp extends Fake with ChangeNotifier implements McpProvider {}

class _Tools extends Fake with ChangeNotifier implements McpToolService {
  @override
  List<McpToolConfig> listAvailableToolsForAssistant(
    McpProvider m,
    AssistantProvider a,
    String? id, {
    Conversation? conversation,
    McpToolRouteSnapshot? routeSnapshot,
    Set<String> reservedNames = const {},
  }) => [];
}

class _Generation extends Fake implements GenerationController {
  _Generation([this.tools = const []]);
  bool discoveredWorkspaceTools = false;
  Future<void> Function()? onCapture;
  ToolHandlerService? handler;
  final List<Map<String, dynamic>> tools;
  @override
  ToolCallHandler? buildToolCallHandler(
    SettingsProvider settings,
    Assistant? assistant, {
    ToolApprovalService? approvalService,
    AskUserInteractionService? askUserService,
    String? conversationId,
    McpToolRouteSnapshot? mcpRouteSnapshot,
    WorkspaceToolContext? workspaceContext,
    String? requestProvider,
    String? requestModel,
    bool unattended = false,
  }) => null;
  @override
  Map<String, String>? buildCustomHeaders(Assistant? assistant) => null;
  @override
  Map<String, dynamic>? buildCustomBody(Assistant? assistant) => null;
  @override
  Future<McpToolRouteSnapshot> captureMcpToolRoutes(
    Assistant? assistant, {
    String? conversationId,
    bool discoverWorkspaceTools = false,
  }) async {
    discoveredWorkspaceTools = discoverWorkspaceTools;
    await onCapture?.call();
    return _Routes();
  }

  @override
  List<Map<String, dynamic>> buildToolDefinitions(
    SettingsProvider settings,
    Assistant? assistant,
    String providerKey,
    String modelId,
    bool hasBuiltInSearch, {
    ProviderConfig? preparedProvider,
    Iterable<String>? delegationModels,
    McpToolRouteSnapshot? mcpRouteSnapshot,
    WorkspaceToolContext? workspaceContext,
    String? conversationId,
  }) =>
      handler?.buildToolDefinitions(
        settings,
        assistant,
        providerKey,
        modelId,
        hasBuiltInSearch,
        preparedProvider: preparedProvider,
        conversationId: conversationId,
        mcpRouteSnapshot: mcpRouteSnapshot,
        workspaceContext: workspaceContext,
      ) ??
      tools;
}

class _ClockGeneration extends MessageGenerationService {
  _ClockGeneration({
    required super.chatService,
    required super.messageBuilderService,
    required super.generationController,
    required super.streamController,
    required super.contextProvider,
  });
  DateTime wallClock = DateTime(2020, 1, 1, 12);
  @override
  Future<ContextAssemblyPreview> previewContextAssembly({
    bool? fixedContextStart,
    DateTime? promptTime,
    bool forceResponses = false,
    bool applyMessageLimit = true,
    required String conversationId,
    required String providerKey,
    required String modelId,
    required String? assistantId,
    List<ChatMessage>? messagesOverride,
  }) => super.previewContextAssembly(
    fixedContextStart: fixedContextStart,
    promptTime: promptTime ?? wallClock,
    forceResponses: forceResponses,
    applyMessageLimit: applyMessageLimit,
    conversationId: conversationId,
    providerKey: providerKey,
    modelId: modelId,
    assistantId: assistantId,
    messagesOverride: messagesOverride,
  );
}

class _Usage extends ContextUsageService {
  _Usage({
    required super.chatService,
    required super.settings,
    required super.assistants,
    required super.instructions,
    required super.worldBooks,
    required super.memories,
    required super.assemble,
    required super.runEstimate,
  });

  Future<void>? lastRefresh;

  @override
  Future<void> refresh(
    String conversationId, {
    String? draftText,
    bool force = false,
  }) => lastRefresh = super.refresh(
    conversationId,
    draftText: draftText,
    force: force,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BusinessTestHarness harness;
  late ChatDatabaseRepository repository;
  late _Chat chat;
  late Directory directory;
  late PathProviderPlatform paths;
  late WorldBookProvider books;
  late InstructionInjectionProvider injections;
  late UserProvider user;
  late SettingsProvider settings;
  late AssistantProvider assistants;

  Future<void> setFullInjectionTypes(Set<MemoryType> types) async {
    await assistants.updateAssistant(
      assistants
          .getById('assistant')!
          .copyWith(memoryFullInjectionTypes: types),
    );
  }

  late MemoryProviderV2 memories;
  late BuildContext context;
  late MessageBuilderService builder;

  setUp(() async {
    harness = await createBusinessTestHarness();
    repository = ChatDatabaseRepository(harness.database);
    await repository.ensureReady();
    directory = await Directory.systemTemp.createTemp('context_memory_');
    paths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _CompressionPaths(directory.path);
    chat = _Chat(repository);
    await chat.init();
    memories = MemoryProviderV2(
      repository: MemoryRepository(harness.preferences),
      chatRepository: repository,
    );
    books = WorldBookProvider(preferences: harness.preferences);
    injections = InstructionInjectionProvider(preferences: harness.preferences);
    user = UserProvider(preferences: harness.preferences);
    settings = SettingsProvider(harness.preferences);
    await settings.loaded;
    await harness.preferences.setString(
      BusinessEntityKind.assistant.sourceKey,
      jsonEncode([
        const Assistant(
          id: 'assistant',
          name: 'A',
          systemPrompt: '',
          enableMemory: true,
          allowPastConversationRecall: false,
        ).toJson(),
      ]),
    );
    assistants = AssistantProvider(preferences: harness.preferences);
    await assistants.loaded;
    await settings.setProviderConfig(
      'Test',
      ProviderConfig(
        id: 'Test',
        apiKey: 'test',
        enabled: true,
        name: 'Test',
        baseUrl: 'https://example.test',
        models: const ['opaque'],
        modelOverrides: const {
          'opaque': {'contextWindow': 100000},
        },
      ),
    );
    await settings.setCurrentModel('Test', 'opaque');
    await ContextLogger.setEnabled(false);
    await books.initialize();
    await injections.initialize();
    final conversation = Conversation(
      id: 'one',
      title: 'one',
      assistantId: 'assistant',
      extras: const {'keep': true},
    );
    await repository.putConversation(conversation);
    chat.conversations[conversation.id] = conversation;
  });

  tearDown(() async {
    await chat.close();
    memories.dispose();
    books.dispose();
    injections.dispose();
    user.dispose();
    settings.dispose();
    assistants.dispose();
    PathProviderPlatform.instance = paths;
    await directory.delete(recursive: true);
  });

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<McpProvider>.value(value: _Mcp()),
          ChangeNotifierProvider<McpToolService>.value(value: _Tools()),
          ChangeNotifierProvider<SettingsProvider>.value(value: settings),
          ChangeNotifierProvider<AssistantProvider>.value(value: assistants),
          ChangeNotifierProvider<ChatService>.value(value: chat),
          ChangeNotifierProvider<WorldBookProvider>.value(value: books),
          ChangeNotifierProvider<InstructionInjectionProvider>.value(
            value: injections,
          ),
          ChangeNotifierProvider<UserProvider>.value(value: user),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (ctx) {
              context = ctx;
              return const Scaffold(body: SizedBox());
            },
          ),
        ),
      ),
    );
    builder = MessageBuilderService(
      chatService: chat,
      contextProvider: context,
    );
  }

  Future<void> seedUser(String content) async {
    final m = ChatMessage(
      id: 'user',
      conversationId: 'one',
      role: 'user',
      content: content,
    );
    await repository.putMessage(m);
    chat.storedMessages.add(m);
  }

  MessageGenerationService generation([
    List<Map<String, dynamic>> tools = const [],
  ]) => MessageGenerationService(
    chatService: chat,
    messageBuilderService: builder,
    generationController: _Generation(tools),
    streamController: _Stream(),
    contextProvider: context,
  );
  Future<ContextAssemblyPreview> preview(MessageGenerationService g) =>
      g.previewContextAssembly(
        conversationId: 'one',
        providerKey: 'Test',
        modelId: 'opaque',
        assistantId: 'assistant',
      );
  Future<void> putProfile(String content) => harness.repository.upsertEntity(
    BusinessEntityKind.userProfileField,
    BusinessEntityValue(
      id: 'occupation',
      sortOrder: 0,
      payload: jsonEncode({
        'id': 'occupation',
        'value': content,
        'source': 'manual',
        'updatedAt': DateTime.now().microsecondsSinceEpoch,
      }),
    ),
  );
  Future<void> putMemory(
    String id,
    String content, {
    String? assistantId,
    String status = 'active',
  }) => harness.repository.upsertEntity(
    BusinessEntityKind.memoryEntry,
    BusinessEntityValue(
      id: id,
      sortOrder: 0,
      payload: jsonEncode({
        'id': id,
        'scope': assistantId == null ? 'global' : 'assistant',
        'assistantId': assistantId,
        'type': 'identity',
        'status': status,
        'content': content,
        'source': 'manual',
        'relatedIds': [],
        'createdAt': DateTime.now().microsecondsSinceEpoch,
        'updatedAt': DateTime.now().microsecondsSinceEpoch,
      }),
    ),
  );
  _Usage usageService(MessageGenerationService g) => _Usage(
    chatService: chat,
    settings: settings,
    assistants: assistants,
    instructions: injections,
    worldBooks: books,
    memories: memories,
    assemble: g.previewContextAssembly,
    runEstimate: <T>(T Function() computation) async => computation(),
  );

  testWidgets('Gemini preview counts only compatible client declarations', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      await seedUser('hello');
      await chat.setImageContextSettings(
        'one',
        const ImageContextSettings(allowRecall: true),
      );
      const viewer = {
        'type': 'function',
        'function': {
          'name': 'view_image',
          'parameters': {
            'type': 'object',
            'properties': {
              'image_id': {'type': 'string'},
            },
          },
        },
      };
      final g = generation([viewer]);
      for (final (model, enabled, expectViewer) in [
        ('gemini-2.5-flash', ['search'], false),
        ('gemini-2.5-flash', <String>[], true),
        ('gemini-3-pro-preview', ['search'], true),
      ]) {
        await settings.setProviderConfig(
          'Test',
          settings
              .getProviderConfig('Test')
              .copyWith(
                providerType: ProviderKind.google,
                modelOverrides: {
                  model: {
                    'builtInTools': enabled,
                    'input': ['text', 'image'],
                  },
                },
              ),
        );
        final preview = await g.previewContextAssembly(
          conversationId: 'one',
          providerKey: 'Test',
          modelId: model,
          assistantId: 'assistant',
        );
        expect(preview.tools.contains(viewer), expectViewer);
      }
    });
  });

  testWidgets(
    'manual and automatic compression share the resolved request timeout',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        final previousHttp = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = previousHttp);
        await seedUser('history to compress');
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        server.listen((request) async {
          await request.drain<void>();
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode(
              request.uri.path.endsWith('/compact')
                  ? {
                      'output': [
                        {
                          'type': 'compaction',
                          'id': 'compact',
                          'encrypted_content': 'state',
                        },
                      ],
                    }
                  : {
                      'choices': [
                        {
                          'message': {
                            'role': 'assistant',
                            'content': 'summary',
                          },
                          'finish_reason': 'stop',
                        },
                      ],
                    },
            ),
          );
          await request.response.close();
        });
        await settings.setProviderConfig(
          'Test',
          settings
              .getProviderConfig('Test')
              .copyWith(baseUrl: 'http://127.0.0.1:${server.port}/v1'),
        );
        await settings.setCompressionDefaults(
          const CompressionConfig(requestTimeoutMinutes: 7),
        );
        final g = generation();
        final controller = ChatController(chatService: chat);
        final vm = HomeViewModel(
          chatService: chat,
          messageBuilderService: builder,
          messageGenerationService: g,
          generationController: g.generationController,
          streamController: g.streamController,
          chatController: controller,
          contextProvider: context,
          getTitleForLocale: (_) => 'title',
        );
        try {
          for (final native in [false, true]) {
            for (final automatic in [false, true]) {
              Future<CompressionConfig> resolved({
                CompressionConfig? override,
              }) async {
                final request = await vm.buildCompressionRequest(
                  'one',
                  options: CompressContextOptions(
                    mode: CompressContextLimitMode.unlimited,
                    native: native,
                  ),
                  automatic: automatic,
                  configOverride: override,
                );
                expect(request.automatic, automatic);
                if (request.config.requestTimeoutMinutes == 10) {
                  final deadlines = <Duration>[];
                  await runZoned(
                    () async {
                      if (native) {
                        await request.compactNative!(
                          selectCompressionHistory(
                            chat.storedMessages,
                            [],
                            request.options,
                          ),
                          'timeout-settings',
                        );
                      } else {
                        await request.generate!(
                          'summarize',
                          'timeout-settings',
                          128,
                          (_) {},
                        );
                      }
                    },
                    zoneSpecification: ZoneSpecification(
                      createTimer: (self, parent, zone, duration, callback) {
                        if (duration == const Duration(minutes: 5) ||
                            duration == const Duration(minutes: 10)) {
                          deadlines.add(duration);
                        }
                        return parent.createTimer(zone, duration, callback);
                      },
                    ),
                  );
                  expect(deadlines, [const Duration(minutes: 10)]);
                }
                return request.config;
              }

              await settings.setCompressionDefaults(
                const CompressionConfig(requestTimeoutMinutes: 7),
              );
              await chat.setCompressionOverrides('one', {});
              expect(
                (await resolved()).requestTimeout,
                const Duration(minutes: 7),
              );
              await settings.setCompressionDefaults(
                const CompressionConfig(requestTimeoutMinutes: 10),
              );
              expect(
                (await resolved()).requestTimeout,
                const Duration(minutes: 10),
              );
              expect(
                (await resolved(
                  override: const CompressionConfig(requestTimeoutMinutes: 3),
                )).requestTimeout,
                const Duration(minutes: 3),
              );
              await chat.setCompressionOverrides('one', {
                'requestTimeoutMinutes': null,
              });
              expect(
                (await resolved()).requestTimeout,
                const Duration(minutes: 10),
              );
              await settings.setCompressionDefaults(const CompressionConfig());
              expect((await resolved()).requestTimeout, isNull);
            }
          }
        } finally {
          vm.dispose();
          controller.dispose();
        }
      });
    },
  );

  testWidgets(
    'profile opt-out filters retained and native user inputs without editing originals',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        String snapshot(String name) =>
            '${MemoryPrompts.introFullEn}\n'
            '<user_profile><preferred_name>$name</preferred_name></user_profile>\n'
            '<user_memory type="identity"/>\n<user_memory type="workflow"/>\n'
            '<user_memory type="voice"/>\n<user_memory type="instruction"/>\n\n';
        final input = '${snapshot('PrivateName')}question';
        final literal = '${snapshot('UserTyped')}pasted example';
        final timestamped =
            '$literal\n\n<current_time>2026-12-04</current_time>';
        final edited = 'Edited: ${snapshot('PrivateName')}revised question';
        final source = ChatMessage(
          id: 'original',
          role: 'user',
          content: 'question',
          conversationId: 'one',
        );
        final pasted = ChatMessage(
          id: 'pasted',
          role: 'user',
          content: literal,
          conversationId: 'one',
        );
        await repository.putMessage(source);
        await repository.putMessage(pasted);
        await repository.putMessagePrompt(
          revisionId: source.id,
          conversationId: 'one',
          payload: input,
          carriesMemorySnapshot: true,
        );
        await repository.putMessagePrompt(
          revisionId: pasted.id,
          conversationId: 'one',
          payload: timestamped,
          carriesMemorySnapshot: false,
        );
        const image = {
          'type': 'input_image',
          'image_url': 'https://example.test/image.png',
        };
        final wire = {
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': input},
            image,
          ],
        };
        final op = ContextOperation(
          id: 'compressed',
          kind: ContextOperationKind.compress,
          anchorGroupId: pasted.id,
          appliedAfterGroupId: pasted.id,
          sourceGroups: [source.id, pasted.id],
          dependencies: const [],
          createdAt: DateTime(2026),
          compressionDetails: {
            'nativeCompaction': NativeCompactionPayload(
              protocol: NativeCompactionProtocol.compact,
              scope: 'fixture',
              modelId: 'opaque',
              output: [
                wire,
                textWire('user', timestamped),
                {'type': 'compaction', 'encrypted_content': 'opaque-history'},
              ],
            ).toJson(),
            'sourceRevisionIds': [source.id, pasted.id],
            'carried': CarriedOriginals(
              setting: const CarrySetting(),
              origin: 'auto',
              items: [
                CarriedOriginal(
                  sourceMessageId: source.id,
                  sourceGroupId: source.id,
                  sourceVersion: 0,
                  contentHash: '',
                  text: input,
                  editedText: edited,
                  wire: wire,
                ),
              ],
            ).toJson(),
          },
        );
        final carried = '$carriedPrefix${op.id}:${source.id}';
        final history = ContextHistory.materialize([source, pasted], [op], [
          ContextMessageMetadata(id: carried, groupId: carried, role: 'user'),
          ContextMessageMetadata(
            id: op.summaryMessageId,
            groupId: op.summaryMessageId,
            role: 'user',
          ),
        ]);
        final g = generation();
        Future<List<Map<String, dynamic>>> api() async =>
            (await g.previewContextAssembly(
              conversationId: 'one',
              providerKey: 'Test',
              modelId: 'opaque',
              assistantId: 'assistant',
              messagesOverride: history,
              applyMessageLimit: false,
            )).apiMessages;
        expect(jsonEncode(await api()), contains('PrivateName'));
        await assistants.updateAssistant(
          assistants.getById('assistant')!.copyWith(useUserProfile: false),
        );
        final filtered = await api();
        expect(jsonEncode(filtered), isNot(contains('PrivateName')));
        final kept = filtered.singleWhere((m) => m.containsKey(carriedWireKey));
        expect(kept['content'], startsWith('Edited: '));
        expect(kept['content'], contains('revised question'));
        expect(kept['content'], contains('<user_memory'));
        expect(kept[carriedWireKey]['content'].last, equals(image));
        final native = filtered.singleWhere(
          (m) => m.containsKey(nativeCompactionMessageKey),
        )[nativeCompactionMessageKey];
        expect(native['output'][0]['content'].last, equals(image));
        expect(native['output'][1], textWire('user', timestamped));
        expect(native['output'][2]['encrypted_content'], 'opaque-history');
        expect(history.first.content, edited);
      });
    },
  );

  testWidgets(
    'scheduled context respects changes to summary World Book matching',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await seedUser('Original message');
        await repository.appendContextOperation(
          'one',
          ContextOperation(
            id: 'prior',
            kind: ContextOperationKind.compress,
            sourceGroups: const ['user'],
            anchorGroupId: 'user',
            appliedAfterGroupId: 'user',
            dependencies: const [],
            createdAt: DateTime(2026),
            summary: 'SUMMARY_ONLY',
          ),
          expectedFingerprint: ContextHistory.fingerprint(
            chat.storedMessages,
            const [],
          ),
        );
        await books.addBook(
          const WorldBook(
            id: 'book',
            entries: [
              WorldBookEntry(
                id: 'match',
                keywords: ['SUMMARY_ONLY'],
                content: 'BOOK_MATCH',
              ),
            ],
          ),
        );
        await books.setActiveBookIds(['book'], assistantId: 'assistant');
        final executor = ScheduledTaskTextExecutor(
          chat: chat,
          settings: settings,
          assistants: assistants,
          promptConfiguration: (_) => null,
          busy: (_) => false,
          buildContext: (_, assistant, conversation, model) =>
              builder.buildDetachedTextContext(
                assistant: assistant,
                conversation: conversation,
                modelId: model,
                settings: settings,
              ),
        );
        const task = ScheduledTask(
          id: 'scheduled',
          name: 'Follow-up',
          prompt: 'Continue',
          assistantId: 'assistant',
          mode: ScheduledTaskMode.followUp,
          conversationId: 'one',
          hour: 12,
          minute: 0,
        );
        final initial = await executor.revision(task);
        for (final scan in [true, false]) {
          await chat.setCompressionOverrides('one', {
            'summaryInWorldBookScan': scan,
          });
          final messages = await executor.buildContext(
            task,
            assistants.getById('assistant')!,
            chat.getConversation('one'),
            'opaque',
          );
          final text = jsonEncode(messages);
          expect(text, contains('SUMMARY_ONLY'));
          expect(text.contains('BOOK_MATCH'), scan);
          expect(text, isNot(contains('_contextSummary')));
          expect(
            executor.sameConfiguration(initial, await executor.revision(task)),
            !scan,
          );
        }
      });
    },
  );

  testWidgets('compression respects history and reference settings', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      final g = generation();
      final controller = ChatController(chatService: chat);
      final vm = HomeViewModel(
        chatService: chat,
        messageBuilderService: builder,
        messageGenerationService: g,
        generationController: g.generationController,
        streamController: g.streamController,
        chatController: controller,
        contextProvider: context,
        getTitleForLocale: (_) => 'title',
      );
      try {
        for (final (id, content) in [
          ('old', 'Earlier history'),
          ('covered', 'Decision A; PAST_TRIGGER; result still unknown'),
          ('covered-last', 'We are still waiting for the result'),
          ('retained', 'Decision B; FUTURE_MARKER; FUTURE_TRIGGER'),
        ]) {
          final message = ChatMessage(
            id: id,
            conversationId: 'one',
            role: 'user',
            content: content,
          );
          await repository.putMessage(message);
          chat.storedMessages.add(message);
        }
        final operation = ContextOperation(
          id: 'prior',
          kind: ContextOperationKind.compress,
          anchorGroupId: 'old',
          appliedAfterGroupId: 'old',
          sourceGroups: const ['old'],
          dependencies: const [],
          createdAt: DateTime(2026),
          summary: 'PAST_SUMMARY',
        );
        String memory(String marker) =>
            '${MemoryPrompts.introFullEn}\n'
            '<user_profile><occupation>$marker</occupation></user_profile>\n'
            '<user_memory type="identity"/>\n<user_memory type="workflow">\n'
            '- Ordinary reference memory\n</user_memory>\n'
            '<user_memory type="voice"/>\n<user_memory type="instruction"/>\n\n';
        for (final (id, marker) in [
          ('covered', 'SUPERSEDED_MEMORY'),
          ('covered-last', 'PAST_MEMORY'),
          ('retained', 'FUTURE_MEMORY'),
        ]) {
          await repository.putMessagePrompt(
            revisionId: id,
            conversationId: 'one',
            payload: '${memory(marker)}original message',
            carriesMemorySnapshot: true,
          );
        }
        await putMemory('future', 'FUTURE_LIVE_MEMORY');
        await assistants.updateAssistant(
          assistants
              .getById('assistant')!
              .copyWith(
                systemPrompt: 'ASSISTANT_BACKGROUND',
                limitContextMessages: true,
                contextMessageSize: 1,
              ),
        );
        const card = InstructionInjection(
          id: 'style',
          title: 'Chat style',
          prompt: 'CHAT_STYLE_INSTRUCTION',
        );
        await injections.add(card);
        await injections.setActiveId(card.id, assistantId: 'assistant');
        await books.addBook(
          const WorldBook(
            id: 'range',
            entries: [
              WorldBookEntry(
                id: 'past',
                keywords: ['PAST_TRIGGER'],
                content: 'PAST_REFERENCE',
                scanDepth: 100,
                sticky: 5,
              ),
              WorldBookEntry(
                id: 'summary-reference',
                keywords: ['PAST_SUMMARY'],
                content: 'MATCHED_FROM_SUMMARY',
                scanDepth: 100,
              ),
              WorldBookEntry(
                id: 'future',
                keywords: ['FUTURE_TRIGGER'],
                content: 'FUTURE_REFERENCE',
                scanDepth: 100,
                sticky: 5,
              ),
            ],
          ),
        );
        await books.setActiveBookIds(['range'], assistantId: 'assistant');
        const options = CompressContextOptions(
          mode: CompressContextLimitMode.keepRecent,
          keepUserMessages: 1,
        );
        final history = (
          messages: chat.storedMessages,
          operations: [operation],
        );
        final selection = selectCompressionHistory(
          history.messages,
          history.operations,
          options,
        );
        expect(selection.retained.single.id, 'retained');
        for (final (includeReference, includeInstructionInjections) in [
          (false, true),
          (true, true),
          (true, false),
        ]) {
          final config = CompressionConfig(
            includeReference: includeReference,
            includeInstructionInjections: includeInstructionInjections,
          );
          final preview = await vm.previewCompressionRequest(
            'one',
            options,
            config,
            history: Future.value(history),
          );
          expect(preview.prompt, contains('PAST_SUMMARY'));
          expect(preview.prompt, contains('Decision A'));
          expect(preview.prompt, isNot(contains('FUTURE_')));
          expect(preview.prompt, isNot(contains('<continuation')));
          expect(
            preview.prompt.contains('ASSISTANT_BACKGROUND'),
            includeReference,
          );
          expect(preview.prompt.contains('PAST_REFERENCE'), includeReference);
          expect(preview.prompt.contains('PAST_MEMORY'), includeReference);
          expect(
            preview.prompt.contains(card.prompt),
            includeReference && includeInstructionInjections,
          );
          await settings.setCompressionDefaults(config);
          final request = await vm.buildCompressionRequest(
            'one',
            options: options,
            automatic: true,
          );
          if (!includeReference) {
            expect(request.loadReference, isNull);
            continue;
          }
          final reference = await request.loadReference!(selection);
          expect(reference.contains(card.prompt), includeInstructionInjections);
          expect(reference, contains('ASSISTANT_BACKGROUND'));
          expect(reference, contains('PAST_REFERENCE'));
          expect(reference, contains('PAST_MEMORY'));
          expect(reference, isNot(contains('SUPERSEDED_MEMORY')));
          expect(reference, isNot(contains('FUTURE_')));
        }
        // Preview and trial generation use this form's unsaved choices.
        for (final scan in [true, false]) {
          final defaults = CompressionConfig(
            includeReference: true,
            summaryInWorldBookScan: !scan,
          );
          await settings.setCompressionDefaults(defaults);
          final overrides = {'summaryInWorldBookScan': scan};
          final draft = CompressContextOptions.fromJson({
            ...options.toJson(),
            'settingsOverrides': overrides,
          });
          final preview = await vm.previewCompressionRequest(
            'one',
            draft,
            defaults.forConversation(overrides),
            history: Future.value(history),
          );
          final trial = await vm.buildCompressionRequest('one', options: draft);
          expect(preview.prompt.contains('MATCHED_FROM_SUMMARY'), scan);
          expect(
            (await trial.loadReference!(
              selection,
            )).contains('MATCHED_FROM_SUMMARY'),
            scan,
          );
          expect(settings.compressionDefaults.summaryInWorldBookScan, !scan);
        }
        expect((await preview(g)).injectionsText, contains(card.prompt));
        await assistants.updateAssistant(
          assistants.getById('assistant')!.copyWith(useUserProfile: false),
        );
        final optedOut = await g.compressionReferenceText(
          conversationId: 'one',
          modelId: 'opaque',
          assistantId: 'assistant',
          messages: selection.input,
          promptTime: DateTime(2026),
          includeInstructionInjections: false,
          summaryInWorldBookScan: false,
        );
        expect(optedOut, contains('Ordinary reference memory'));
        expect(optedOut, isNot(contains('<user_profile')));
        expect(optedOut, isNot(contains('PAST_MEMORY')));
        final orphaned = chat
            .getConversation('one')!
            .copyWith(assistantId: 'removed-assistant');
        await repository.putConversation(orphaned);
        chat.conversations['one'] = orphaned;
        final orphanPreview = await vm.previewCompressionRequest(
          'one',
          options,
          const CompressionConfig(
            includeReference: true,
            includeInstructionInjections: true,
          ),
          history: Future.value(history),
        );
        expect(orphanPreview.prompt, contains(card.prompt));
        // A summary-only range must not read the latest real turn for timers.
        final summaries = selection.input
            .where(ContextOperation.isSummary)
            .toList();
        final summaryReference = await g.compressionReferenceText(
          conversationId: 'one',
          modelId: 'opaque',
          assistantId: 'assistant',
          messages: summaries,
          promptTime: DateTime(2026),
          includeInstructionInjections: false,
          summaryInWorldBookScan: false,
        );
        expect(summaryReference, isNot(contains('FUTURE_')));
      } finally {
        vm.dispose();
        controller.dispose();
      }
    });
  });

  testWidgets(
    'compression references freeze clock but still detect real prompt edits',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await seedUser('hello');
        await assistants.updateAssistant(
          assistants
              .getById('assistant')!
              .copyWith(
                systemPrompt: 'RULES {cur_date} {cur_time} {cur_datetime}',
              ),
        );
        final g = _ClockGeneration(
          chatService: chat,
          messageBuilderService: builder,
          generationController: _Generation(),
          streamController: _Stream(),
          contextProvider: context,
        );
        final controller = ChatController(chatService: chat);
        final vm = HomeViewModel(
          chatService: chat,
          messageBuilderService: builder,
          messageGenerationService: g,
          generationController: g.generationController,
          streamController: g.streamController,
          chatController: controller,
          contextProvider: context,
          getTitleForLocale: (_) => 'title',
        );
        try {
          const options = CompressContextOptions(
            mode: CompressContextLimitMode.unlimited,
          );
          final request = await vm.buildCompressionRequest(
            'one',
            options: options,
            configOverride: const CompressionConfig(includeReference: true),
          );
          final selection = selectCompressionHistory(
            chat.storedMessages,
            [],
            options,
          );
          final first = await request.loadReference!(selection);
          expect(first, contains('RULES'));
          expect(first, isNot(contains('{cur_')));
          g.wallClock = g.wallClock.add(const Duration(days: 1, minutes: 2));
          final later = await request.loadReference!(selection);
          expect(later, first);
          await assistants.updateAssistant(
            assistants
                .getById('assistant')!
                .copyWith(systemPrompt: 'CHANGED {cur_datetime}'),
          );
          final edited = await request.loadReference!(selection);
          expect(edited, contains('CHANGED'));
          expect(edited, isNot(first));
        } finally {
          vm.dispose();
          controller.dispose();
        }
      });
    },
  );

  testWidgets('profile edit invalidates the cached memory bucket', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      await seedUser('hello');
      await putProfile('short');
      final g = generation();
      final usage = usageService(g)..setActiveConversation('one');
      try {
        await usage.refresh('one', force: true);
        final old = usage.current!.buckets.memory;
        await putProfile(List.filled(1000, 'word').join(' '));
        final rebuilt = estimateTokens((await preview(g)).memoryText);
        await usage.refresh('one');
        expect(rebuilt, greaterThan(old + 900));
        expect(usage.current!.buckets.memory, rebuilt);
      } finally {
        usage.dispose();
      }
    });
  });

  testWidgets('memory item limit invalidates the cached memory bucket', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      await seedUser('hello');
      await putMemory('one', List.filled(500, 'word').join(' '));
      await putMemory('two', List.filled(500, 'word').join(' '));
      await settings.setMemoryInjectionMaxItems(1);
      final g = generation();
      final usage = usageService(g)..setActiveConversation('one');
      try {
        await usage.refresh('one', force: true);
        final old = usage.current!.buckets.memory;
        await settings.setMemoryInjectionMaxItems(2);
        final rebuilt = estimateTokens((await preview(g)).memoryText);
        await usage.refresh('one');
        expect(rebuilt, greaterThan(old + 400));
        expect(usage.current!.buckets.memory, rebuilt);
      } finally {
        usage.dispose();
      }
    });
  });

  testWidgets('full injection toggles refresh the cached memory bucket', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      await seedUser('hello');
      await putMemory('one', List.filled(500, 'word').join(' '));
      await putMemory('two', List.filled(500, 'word').join(' '));
      await settings.setMemoryInjectionMaxItems(1);
      final g = generation();
      final usage = usageService(g)..setActiveConversation('one');
      try {
        await usage.refresh('one', force: true);
        final limited = usage.current!.buckets.memory;
        await setFullInjectionTypes({MemoryType.identity});
        await usage.refresh('one');
        expect(usage.current!.buckets.memory, greaterThan(limited + 400));
        expect(
          usage.current!.buckets.memory,
          estimateTokens((await preview(g)).memoryText),
        );
        await setFullInjectionTypes({});
        await usage.refresh('one');
        expect(usage.current!.buckets.memory, limited);
      } finally {
        usage.dispose();
      }
    });
  });

  testWidgets('data URI in plain text is counted in full', (tester) async {
    await mount(tester);
    await tester.runAsync(() async {
      final body =
          'Decode this plain text: "data:text/plain;base64,${base64Encode(utf8.encode(List.filled(2000, 'hello ').join()))}"';
      await seedUser(body);
      final api = builder.buildApiMessages(
        messages: chat.storedMessages,
        versionSelections: {},
        currentConversation: chat.getConversation('one'),
      );
      await builder.processUserMessagesForApi(
        api,
        settings,
        const Assistant(id: 'assistant', name: 'A', enableMemory: false),
        conversation: chat.getConversation('one'),
        sourceMessages: chat.storedMessages,
        previewOnly: true,
      );
      await builder.inlineLocalImages(api);
      builder.stripInternalRevisionIds(api);
      expect(api.single['content'], body);
      final result = await preview(generation());
      expect(estimateTokens(result.historyText), estimateTokens(body));
    });
  });
  Future<PreparedGeneration> prepare(MessageGenerationService g) =>
      g.prepareApiMessagesWithInjections(
        messages: chat.storedMessages,
        versionSelections: {},
        currentConversation: chat.getConversation('one'),
        settings: settings,
        assistant: assistants.getById('assistant'),
        assistantId: 'assistant',
        providerKey: 'Test',
        modelId: 'opaque',
      );

  testWidgets(
    'cold llama.cpp resolves tool discovery and images before home preparation',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        final previous = HttpOverrides.current;
        HttpOverrides.global = null;
        addTearDown(() => HttpOverrides.global = previous);
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        final posted = <Map>[];
        var outage = false;
        server.listen((request) async {
          if (request.method == 'POST') {
            posted.add(
              jsonDecode(await utf8.decoder.bind(request).join()) as Map,
            );
            request.response.write(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'ok'},
                    'finish_reason': 'stop',
                  },
                ],
              }),
            );
            await request.response.close();
            return;
          }
          if (outage) {
            request.response.statusCode = 503;
            await request.response.close();
            return;
          }
          expect(request.method, 'GET');
          request.response.write(
            jsonEncode(
              request.uri.path.endsWith('/models')
                  ? {
                      'data': [
                        {
                          'id': 'opaque',
                          'meta': {'n_ctx': 8192},
                        },
                      ],
                    }
                  : {
                      'model_alias': 'opaque',
                      'modalities': {'vision': true, 'video': true},
                      'chat_template_caps': {
                        'supports_tools': true,
                        'supports_tool_calls': true,
                        'reasoning_effort_levels': ['low', 'high'],
                      },
                    },
            ),
          );
          await request.response.close();
        });
        final photo = await File(
          '${directory.path}/photo.png',
        ).writeAsBytes(img.encodePng(img.Image(width: 2, height: 2)));
        final clip = await File(
          '${directory.path}/clip.mp4',
        ).writeAsBytes([1, 2, 3]);
        await assistants.updateAssistant(
          assistants.getById('assistant')!.copyWith(searchEnabled: true),
        );
        final turn = ChatMessage(
          id: 'user',
          conversationId: 'one',
          role: 'user',
          parts: [
            const TextPart('describe'),
            ImagePart(uri: photo.path),
            FilePart(uri: clip.path, name: 'clip.mp4', mime: 'video/mp4'),
          ],
        );
        await repository.putMessage(turn);
        chat.storedMessages.add(turn);
        await settings.setProviderConfig(
          'Test',
          settings
              .getProviderConfig('Test')
              .copyWith(
                llamaCpp: true,
                baseUrl: 'http://127.0.0.1:${server.port}/v1',
              ),
        );
        final service = generation();
        final cfg = settings.getProviderConfig('Test');
        final controller = service.generationController as _Generation;
        controller.handler = ToolHandlerService(contextProvider: context);
        for (final failDuringAssembly in [false, true]) {
          controller.onCapture = () async {
            if (!failDuringAssembly) return;
            outage = true;
            expect(await cfg.llamaCatalog!.refresh(cfg), false);
            outage = false;
          };
          final request = await prepare(service);
          expect(
            cfg.llamaCatalog!.failure,
            failDuringAssembly ? isNotNull : isNull,
          );
          expect(cfg.preparedLlamaModel, isNull);
          final spec = ModelSpecResolver.instance.spec(
            request.preparedProvider!,
            'opaque',
          );
          expect(spec.contextWindow, 8192);
          expect(spec.supportsReasoning, true);
          expect(spec.supportsTool, true);
          final paths = service.buildUserImagePaths(
            input: null,
            lastUserImagePaths: request.lastUserImagePaths,
            preparedProvider: request.preparedProvider,
            settings: settings,
            providerKey: 'Test',
            modelId: 'opaque',
          );
          expect(paths, contains(clip.path));
          await ChatApiService.sendMessageStream(
            config: request.preparedProvider!,
            modelId: 'opaque',
            stream: false,
            messages: request.apiMessages,
            tools: request.toolDefs,
            userImagePaths: paths,
            imageContext: request.imageContext,
          ).drain<void>();
          final wire = posted.last;
          expect(wire['model'], 'opaque');
          expect(wire.containsKey('reasoning_effort'), false);
          expect(wire['tools'], isNotEmpty);
          expect(wire['tools'], posted.first['tools']);
          expect(jsonEncode(wire['messages']), contains('data:image/png'));
          expect(
            jsonEncode(wire['messages']),
            contains('data:video/mp4;base64,AQID'),
          );
          expect(cfg.llamaCatalog!.failure, isNull);
          expect(request.imageContext!.canImageInput, true);
          expect(
            (service.generationController as _Generation)
                .discoveredWorkspaceTools,
            true,
          );
          expect(request.preparedProvider!.preparedLlamaModel!.runtime, 8192);
        }
        expect(posted, hasLength(2));
        expect(
          service.buildUserImagePaths(
            input: null,
            lastUserImagePaths: ['photo.png', 'video.mp4'],
            settings: settings,
            providerKey: 'Test',
            modelId: 'opaque',
          ),
          ['photo.png', 'video.mp4'],
        );
      });
    },
  );

  Future<void> append(ChatMessage message) async {
    await repository.putMessage(message);
    chat.storedMessages.add(message);
  }

  testWidgets(
    'ordinary sends reuse the selected history while image policies and previews see older uploads',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        final older = ChatMessage(
          id: 'older-upload',
          conversationId: 'one',
          role: 'user',
          parts: const [ImagePart(uri: 'data:image/png;base64,AQID')],
        );
        await repository.putMessage(older);
        await seedUser('current window');
        final image = RequestImageContext.collect([older]).single;
        final service = generation();
        final ordinary = await prepare(service);
        expect(ordinary.imageContext!.images, isEmpty);
        expect(ordinary.imageContext!.latestUserId, 'user');
        final panel = await service.previewContextAssembly(
          conversationId: 'one',
          providerKey: 'Test',
          modelId: 'opaque',
          assistantId: 'assistant',
          messagesOverride: chat.storedMessages,
        );
        expect(panel.imageContext!.images.single.handle, image.handle);
        for (final policy in [
          const ImageContextSettings(automatic: true),
          const ImageContextSettings(allowRecall: true),
          ImageContextSettings(excluded: {image.exclusionKey}),
        ]) {
          await chat.setImageContextSettings('one', policy);
          final managed = await prepare(service);
          expect(managed.imageContext!.images.single.handle, image.handle);
          expect(managed.apiMessages, ordinary.apiMessages);
        }
        await chat.setImageContextSettings('one', const ImageContextSettings());
        chat.storedMessages.insert(
          0,
          ChatMessage(
            id: '${ContextOperation.summaryPrefix}op',
            conversationId: 'one',
            role: 'user',
            content: 'summary',
          ),
        );
        expect(
          (await prepare(service)).imageContext!.images.single.handle,
          image.handle,
        );
      });
    },
  );

  for (final ocr in [false, true]) {
    testWidgets(
      'new image references extend user messages without changing tool definitions: OCR=$ocr',
      (tester) async {
        await mount(tester);
        await tester.runAsync(() async {
          if (ocr) {
            await settings.setOcrModel('Test', 'opaque');
            await settings.setOcrEnabled(true);
            builder = MessageBuilderService(
              chatService: chat,
              contextProvider: context,
              ocrHandler: (paths, {revisionId, session, requestId}) async =>
                  'OCR text',
            );
          }
          final schema = GenerateImageTool.definition(allowReferences: true);
          final service = generation([schema]);
          ChatMessage upload(String owner, MessagePart image) => ChatMessage(
            id: owner,
            conversationId: 'one',
            role: 'user',
            parts: [const TextPart('edit this'), image],
          );
          final a = upload(
            'u1',
            const FilePart(
              uri: 'data:image/png;base64,AQID',
              name: 'drawing.png',
              mime: 'application/octet-stream',
            ),
          );
          final b = upload(
            'u2',
            const ImagePart(
              uri: 'data:image/png;base64,BAUG',
              mime: 'image/png',
            ),
          );
          final idA = RequestImageContext.collect([a]).single.handle;
          final idB = RequestImageContext.collect([b]).single.handle;
          await append(a);
          final first = await prepare(service);
          String content(PreparedGeneration request, String owner) =>
              request.apiMessages.singleWhere(
                    (m) => m[imageContextOwnerKey] == owner,
                  )['content']
                  as String;
          expect(first.toolDefs, [schema]);
          expect(content(first, 'u1'), contains(idA));
          expect((await preview(service)).historyText, contains(idA));
          final original = content(first, 'u1');
          await first.imageContext!.prepareMessages(
            first.apiMessages,
            first.lastUserImagePaths,
            parseMarkdownImages: false,
            allowRemoteImages: true,
            includeGeneratedReferences: true,
          );
          expect(content(first, 'u1'), original);
          expect(first.imageContext!.activeHandles, {idA});
          await append(
            ChatMessage(
              id: 'a1',
              conversationId: 'one',
              role: 'assistant',
              content: 'done',
            ),
          );
          await append(b);
          final second = await prepare(service);
          expect(second.toolDefs, first.toolDefs);
          expect(content(second, 'u1'), content(first, 'u1'));
          expect(content(second, 'u2'), contains(idB));
          expect(content(second, 'u2'), isNot(contains(idA)));
          final previewed = await preview(service);
          expect(previewed.tools, second.toolDefs);
          expect(previewed.historyText, contains(idA));
          expect(previewed.historyText, contains(idB));
          final compaction = await ChatApiService.prepareNativeCompactionBody(
            config: settings.getProviderConfig('Test'),
            modelId: 'opaque',
            messages: previewed.apiMessages,
            imageContext: previewed.imageContext,
            tools: previewed.tools,
          );
          expect(
            jsonEncode(compaction['input']),
            isNot(contains('Attached image IDs')),
          );
          expect(jsonEncode(compaction['input']), contains('edit this'));
          expect(
            previewed.apiMessages.singleWhere(
              (m) => m[imageContextOwnerKey] == 'u1',
            )['content'],
            content(second, 'u1'),
          );
          expect(
            second.imageContext!.generationReference(
              idA,
              allowedMessages: {'u1', 'u2'},
              currentSettings: const ImageContextSettings(),
            ),
            isNull,
          );
          expect(
            second.imageContext!.generationReference(
              idB,
              allowedMessages: {'u1', 'u2'},
              currentSettings: const ImageContextSettings(),
            ),
            isNotNull,
          );
        });
      },
    );
  }

  Future<void> recordInput(
    _Usage usage,
    PreparedGeneration prepared,
    ChatMessage reply, {
    int completion = 10,
  }) => usage.recordUsage(
    conversationId: 'one',
    assistantId: 'assistant',
    providerKey: 'Test',
    modelId: 'opaque',
    requestRevision: prepared.contextUsageRevision,
    requestConfiguration: prepared.contextUsageConfiguration,
    usage: TokenUsage(promptTokens: 600, completionTokens: completion),
    assistantMessage: reply,
    sentInput: ContextSentInput.fromRequest(
      messages: prepared.apiMessages,
      tools: prepared.toolDefs,
      imageContext: prepared.imageContext,
    ),
  );

  testWidgets(
    'a reopened real request restores input-only usage only under the measured configuration',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await putProfile('Keeps a garden');
        await seedUser('What was my hobby?');
        final prepared = await prepare(generation());
        final reply = ChatMessage(
          id: 'measured',
          conversationId: 'one',
          role: 'assistant',
          content: 'done',
          // Message totals can include several HTTP tool rounds.
          promptTokens: 9000,
          completionTokens: 800,
        );
        await append(reply);

        Future<ContextUsageSnapshot> reopen() async {
          final usage = usageService(generation())
            ..setActiveConversation('one');
          try {
            await usage.refresh('one');
            return usage.current!;
          } finally {
            usage.dispose();
          }
        }

        // Older messages have usage but no proof of which request it covered.
        expect((await reopen()).calibrated, isFalse);
        final live = usageService(generation())..setActiveConversation('one');
        late final ContextUsageSnapshot measured;
        try {
          await recordInput(live, prepared, reply, completion: 0);
          await live.lastRefresh;
          measured = live.current!;
          expect(measured.usedTokens, 601);
          expect(measured.calibrated, isTrue);
        } finally {
          live.dispose();
        }
        final restored = await reopen();
        expect(restored.state, ContextUsageState.estimated);
        expect(restored.usedTokens, measured.usedTokens);
        expect(restored.lastRequestInputTokens, 600);
        expect(restored.buckets.history, measured.buckets.history);
        expect(restored.buckets.memory, measured.buckets.memory);
        expect(restored.buckets.tools, measured.buckets.tools);

        final artifacts = harness.database.providerArtifactRows;
        final receipt = await (harness.database.select(
          artifacts,
        )..where((a) => a.revisionId.equals(reply.id))).getSingle();
        final payload = jsonDecode(receipt.payload) as Map<String, dynamic>;
        await repository.setProviderArtifact(
          reply.id,
          receipt.kind,
          jsonEncode({...payload, 'total': 999999}),
        );
        final damaged = await reopen();
        expect(damaged.state, ContextUsageState.estimated);
        expect(damaged.calibrated, isFalse);
        await repository.setProviderArtifact(
          reply.id,
          receipt.kind,
          receipt.payload,
        );
        expect((await reopen()).usedTokens, measured.usedTokens);

        final cfg = settings.getProviderConfig('Test');
        await settings.setProviderConfig(
          'Test',
          cfg.copyWith(baseUrl: 'https://another.example.test'),
        );
        expect((await reopen()).calibrated, isFalse);
        await settings.setProviderConfig('Test', cfg);
        await putProfile('Collects stamps');
        expect((await reopen()).calibrated, isFalse);
      });
    },
  );

  testWidgets(
    'queued send preserves a receipt while the first preview is pending',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await seedUser('old');
        final g = generation();
        final prepared = await prepare(g);
        final reply = ChatMessage(
          id: 'measured',
          conversationId: 'one',
          role: 'assistant',
          content: 'reply',
        );
        await append(reply);
        final started = Completer<void>(), finish = Completer<void>();
        final usage = usageService(g)
          ..bindAssembler(({
            required conversationId,
            required providerKey,
            required modelId,
            required assistantId,
          }) async {
            if (!started.isCompleted) {
              started.complete();
              await finish.future;
            }
            return preview(g);
          })
          ..setActiveConversation('one');
        try {
          await recordInput(usage, prepared, reply);
          await started.future;
          final pending = usage.lastRefresh;
          await append(
            ChatMessage(
              id: 'queued',
              conversationId: 'one',
              role: 'user',
              content: '你好hello',
            ),
          );
          chat.revisions['one'] = chat.contextRevision('one') + 1;
          finish.complete();
          await pending;
          await usage.refresh('one', force: true);
          expect(usage.current!.usedTokens, 613);
        } finally {
          usage.dispose();
        }
      });
    },
  );
  testWidgets(
    'a send-only regex changes the replayed reply and invalidates its receipt',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await assistants.updateAssistant(
          assistants
              .getById('assistant')!
              .copyWith(
                enableMemory: false,
                regexRules: const [
                  AssistantRegex(
                    id: 'one',
                    name: 'shorten output',
                    pattern: 'A+',
                    replacement: 'X',
                    replaceOnly: true,
                    scopes: [AssistantRegexScope.assistant],
                  ),
                ],
              ),
        );
        await seedUser('old');
        final g = generation();
        final prepared = await prepare(g);
        final reply = ChatMessage(
          id: 'measured',
          conversationId: 'one',
          role: 'assistant',
          content: 'A' * 4000,
        );
        await append(reply);
        final projected = await preview(g);
        expect(projected.apiMessages.last['content'], 'X');
        final usage = usageService(g)..setActiveConversation('one');
        try {
          await recordInput(usage, prepared, reply, completion: 1000);
          await usage.lastRefresh;
          expect(usage.current!.state, isNot(ContextUsageState.exact));
        } finally {
          usage.dispose();
        }
      });
    },
  );
  testWidgets('opening context details rechecks the advertised tools', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      await seedUser('old');
      final g = generation();
      final prepared = await prepare(g);
      final reply = ChatMessage(
        id: 'measured',
        conversationId: 'one',
        role: 'assistant',
        content: 'reply',
      );
      await append(reply);
      final tools = <Map<String, dynamic>>[];
      final usage = usageService(g)
        ..bindAssembler(({
          required conversationId,
          required providerKey,
          required modelId,
          required assistantId,
        }) async {
          final assembled = await preview(g);
          return ContextAssemblyPreview.fromApiMessages(
            apiMessages: assembled.apiMessages,
            tools: tools,
            mcpToolNames: {'tool'},
            images: [],
          );
        })
        ..setActiveConversation('one');
      try {
        await recordInput(usage, prepared, reply);
        await usage.lastRefresh;
        expect(usage.current!.state, ContextUsageState.exact);
        tools.add({
          'type': 'function',
          'function': {'name': 'tool', 'description': 'added remotely'},
        });
        await usage.refresh('one');
        expect(usage.current!.state, ContextUsageState.estimated);
      } finally {
        usage.dispose();
      }
    });
  });

  testWidgets(
    'completed output refreshes a cached streaming preview without a usage receipt',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await seedUser('old');
        final g = generation();
        final first = await prepare(g);
        final reply = ChatMessage(
          id: 'one-reply',
          conversationId: 'one',
          role: 'assistant',
          content: 'reply',
        );
        await append(reply);
        final usage = usageService(g)..setActiveConversation('one');
        try {
          await recordInput(usage, first, reply);
          await usage.lastRefresh;
          expect(usage.current!.usedTokens, 610);
          await append(
            ChatMessage(
              id: 'two-user',
              conversationId: 'one',
              role: 'user',
              content: '你好hello',
            ),
          );
          final placeholder = ChatMessage(
            id: 'two-assistant',
            conversationId: 'one',
            role: 'assistant',
            content: '',
            isStreaming: true,
          );
          await append(placeholder);
          chat.revisions['one'] = chat.contextRevision('one') + 1;
          await usage.refresh('one', force: true);
          expect(usage.current!.usedTokens, 613);
          final done = placeholder.copyWith(
            content: 'A' * 4000,
            isStreaming: false,
          );
          await chat.finalizeGenerationRunSilent(
            message: done,
            toolEvents: [],
            generationRunId: null,
            expectedState: null,
            expectedStateRevision: null,
            terminalState: GenerationRunState.completed,
          );
          await usage.refresh('one');
          expect(usage.current!.usedTokens, 1613);
        } finally {
          usage.dispose();
        }
      });
    },
  );
  testWidgets(
    'replacing one retained remote image with another invalidates its receipt',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await chat.setImageContextSettings(
          'one',
          const ImageContextSettings(automatic: true),
        );
        await settings.setProviderConfig(
          'Test',
          settings
              .getProviderConfig('Test')
              .copyWith(
                modelOverrides: {
                  'opaque': {
                    'input': ['text', 'image'],
                    'remoteImageUrls': true,
                    'requestBudget': {'imageCount': 1},
                  },
                },
              ),
        );
        final old = ChatMessage(
          id: 'old-picture',
          role: 'user',
          conversationId: 'one',
          parts: [
            const TextPart('Old image'),
            const ImagePart(
              uri: 'https://example.test/old.png',
              mime: 'image/png',
            ),
          ],
        );
        await append(old);
        await append(
          ChatMessage(
            id: 'later-user',
            role: 'user',
            conversationId: 'one',
            content: 'Draw something',
          ),
        );
        final g = generation();
        final usage = usageService(g)..setActiveConversation('one');
        try {
          final prepared = await prepare(g);
          final im = prepared.imageContext!, oldRef = im.images.single;
          await im.project({
            'messages': [
              {
                'role': 'user',
                'content': [
                  {
                    'type': 'image_url',
                    'image_url': {'url': oldRef.reference},
                  },
                ],
              },
            ],
          });
          final reply = ChatMessage(
            id: 'new-picture',
            role: 'assistant',
            conversationId: 'one',
            parts: [
              const TextPart('Done'),
              const ImagePart(
                uri: 'https://example.test/new.png',
                mime: 'image/png',
              ),
            ],
          );
          await append(reply);
          final projected = await preview(g);
          final newContext = projected.imageContext!;
          final kept = [
            for (final item in await newContext.preview())
              if (item.included) item.image.uri,
          ];
          expect(im.lastRequestImageCount, 1);
          expect(kept, ['https://example.test/new.png']);
          await recordInput(usage, prepared, reply);
          await usage.lastRefresh;
          expect(usage.current!.state, isNot(ContextUsageState.exact));
        } finally {
          usage.dispose();
        }
      });
    },
  );

  testWidgets('Claude tool-call placeholders preserve the measured reply', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      await settings.setProviderConfig(
        'Test',
        settings
            .getProviderConfig('Test')
            .copyWith(providerType: ProviderKind.claude),
      );
      await seedUser('Read the file');
      final g = generation();
      final first = await prepare(g);
      final reply = ChatMessage(
        id: 'claude-reply',
        conversationId: 'one',
        role: 'assistant',
        modelId: 'opaque',
        providerId: 'Test',
        parts: [
          const ToolCallPart(
            '{"id":"tool-use","name":"read_file","arguments":{},"content":"tool output"}',
          ),
          const AssistantRoundEndPart(),
          const TextPart('answer'),
        ],
      );
      await append(reply);
      final p = await preview(g);
      final replay = p.apiMessages
          .where((m) => m[imageContextOwnerKey] == reply.id)
          .map((m) => [m['role'], m['content']])
          .toList();
      expect(replay.any((row) => row.first == 'tool'), isTrue);
      final usage = usageService(g)..setActiveConversation('one');
      try {
        await recordInput(usage, first, reply);
        await usage.lastRefresh;
        expect(usage.current!.usedTokens, 610);
      } finally {
        usage.dispose();
      }
    });
  });

  testWidgets('replacing a local Markdown image invalidates its receipt', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      await settings.setProviderConfig(
        'Test',
        settings
            .getProviderConfig('Test')
            .copyWith(
              modelOverrides: {
                'opaque': {
                  'input': ['text', 'image'],
                },
              },
            ),
      );
      await settings.setSendMarkdownImageLinksAsImages(true);
      final imageFile = File('${directory.path}/diagram.png');
      await imageFile.writeAsBytes(
        img.encodePng(img.Image(width: 8, height: 8)),
      );
      await seedUser('Describe ![diagram](${imageFile.path})');
      final g = generation();
      final prepared = await prepare(g);
      final originalImage = prepared.imageContext!.images.single;
      final originalWire = await prepared.imageContext!.project({
        'messages': [
          {
            'role': 'user',
            'content': [
              {
                'type': 'image_url',
                'image_url': {'url': originalImage.reference},
              },
            ],
          },
        ],
      });
      expect(prepared.imageContext!.lastRequestImageCount, 1);
      final reply = ChatMessage(
        id: 'media-reply',
        conversationId: 'one',
        role: 'assistant',
        content: 'reply',
      );
      await append(reply);
      final usage = usageService(g)..setActiveConversation('one');
      try {
        await recordInput(usage, prepared, reply);
        await usage.lastRefresh;
        expect(usage.current!.state, ContextUsageState.exact);
        await imageFile.writeAsBytes(
          img.encodePng(img.Image(width: 1024, height: 1024)),
        );
        final after = await preview(g);
        final changed = after.imageContext!;
        final changedWire = await changed.project({
          'messages': [
            {
              'role': 'user',
              'content': [
                {
                  'type': 'image_url',
                  'image_url': {'url': changed.images.single.reference},
                },
              ],
            },
          ],
        });
        expect(jsonEncode(changedWire), isNot(jsonEncode(originalWire)));
        await usage.refresh('one', force: true);
        expect(usage.current!.state, isNot(ContextUsageState.exact));
      } finally {
        usage.dispose();
      }
    });
  });
  testWidgets('image exclusion replaces OCR without freezing the result', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      const first = 'data:image/png;base64,YWJj';
      const second = 'data:image/png;base64,ZGVm';
      final message = ChatMessage(
        id: 'with-ocr',
        conversationId: 'one',
        role: 'user',
        parts: [
          const TextPart('Describe both pictures'),
          ImagePart(uri: first),
          ImagePart(uri: second),
        ],
      );
      await repository.putMessage(message);
      await settings.setOcrModel('Test', 'opaque');
      await settings.setOcrEnabled(true);
      var ocrCalls = 0;
      builder = MessageBuilderService(
        chatService: chat,
        contextProvider: context,
        ocrHandler: (paths, {revisionId, session, requestId}) async {
          expect(paths, [second]);
          ocrCalls++;
          return 'Text from second image';
        },
        ocrPrefetch: ({required revisionIds, required imagePaths}) async {
          expect(imagePaths, [second]);
          return OcrPrepareSession()
            ..hashesByPath.addAll({first: 'first-hash', second: 'second-hash'})
            ..artifactsByRevision[message.id] = {
              'first-hash': 'Text from excluded image',
              'second-hash': 'Text from second image',
            };
        },
      );
      final filtered = RequestImageContext.withoutExcludedAttachments(
        [message],
        {const ContextImageIdentity('with-ocr', 'part:1').key},
      );
      final conversation = chat.getConversation('one');
      Future<String> sendFiltered({bool previewOnly = false}) async {
        final api = builder.buildApiMessages(
          messages: filtered.messages,
          versionSelections: {},
          currentConversation: conversation,
          imageFilteredRevisions: filtered.affectedRevisions,
        );
        final paths = await builder.processUserMessagesForApi(
          api,
          settings,
          null,
          conversation: conversation,
          sourceMessages: filtered.messages,
          imageFilteredRevisions: filtered.affectedRevisions,
          previewOnly: previewOnly,
        );
        expect(paths, [second]);
        return api.single['content'] as String;
      }

      final remainingOcr = OcrService.formatOcrBlock('Text from second image');
      expect(await sendFiltered(), '${remainingOcr}Describe both pictures');
      expect(await repository.getMessagePrompt(message.id), isNull);

      final originalOcr = OcrService.formatOcrBlock(
        'Text from excluded image\nText from second image',
      );
      final frozen =
          'Frozen prefix\n${originalOcr}Frozen user template\n$originalOcr';
      await repository.putMessagePrompt(
        revisionId: message.id,
        conversationId: message.conversationId,
        payload: frozen,
        carriesMemorySnapshot: false,
      );
      final expected =
          'Frozen prefix\n${remainingOcr}Frozen user template\n$remainingOcr';
      expect(await sendFiltered(), expected);
      expect(await sendFiltered(previewOnly: true), expected);
      await settings.setOcrEnabled(false);
      expect(await sendFiltered(), expected);
      expect(ocrCalls, 2);
      expect((await repository.getMessagePrompt(message.id))?.payload, frozen);
    });
  });

  testWidgets('image context respects models that disable remote image URLs', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      final config = settings.getProviderConfig('Test');
      await settings.setProviderConfig(
        'Test',
        config.copyWith(
          modelOverrides: {
            'opaque': {
              'input': ['text', 'image'],
              'remoteImageUrls': false,
            },
          },
        ),
      );
      const url = 'https://example.test/remote.png';
      final message = ChatMessage(
        id: 'remote-user',
        conversationId: 'one',
        role: 'user',
        parts: [
          const TextPart('Inspect ![remote]($url)'),
          ImagePart(uri: url, mime: 'image/png'),
        ],
      );
      await repository.putMessage(message);
      chat.storedMessages.add(message);
      final result = await prepare(generation());
      expect(result.imageContext!.allowsRemoteUserImages, isFalse);
      expect(result.lastUserImagePaths, contains(url));
      final user = result.apiMessages.lastWhere((m) => m['role'] == 'user');
      expect(internalImageReferences(user), isEmpty);
      expect(
        parseInternalMediaRefs(
          user[multimodalInternalMediaPathsKey],
        ).single.uri,
        url,
      );
      expect(
        (await result.imageContext!.preview()).where((im) => im.included),
        isEmpty,
      );
    });
  });

  Future<void> record(ContextUsageService usage, PreparedGeneration request) =>
      usage.recordUsage(
        conversationId: 'one',
        providerKey: 'Test',
        modelId: 'opaque',
        assistantId: 'assistant',
        requestConfiguration: request.contextUsageConfiguration,
        requestRevision: request.contextUsageRevision,
        usage: const TokenUsage(promptTokens: 9, completionTokens: 1),
        assistantMessage: ChatMessage(
          conversationId: 'one',
          role: 'assistant',
          content: 'answer',
        ),
      );

  for (final change in [
    'profile',
    'memory',
    'archive',
    'delete',
    'scope',
    'limit',
    'fullInjection',
    'limitedInjection',
  ]) {
    for (final force in [false, true]) {
      testWidgets(
        'exact usage and late responses reject $change edits, force=$force',
        (tester) async {
          await mount(tester);
          await tester.runAsync(() async {
            await seedUser('hello');
            await putProfile('short');
            await putMemory('m1', 'first fact');
            await putMemory('m2', 'second fact');
            await settings.setMemoryInjectionMaxItems(1);
            if (change == 'limitedInjection') {
              await setFullInjectionTypes({MemoryType.identity});
            }
            final g = generation();
            final usage = usageService(g);
            if (!force) usage.setActiveConversation('one');
            try {
              final request = await prepare(g);
              await record(usage, request);
              await usage.refresh('one', force: true);
              expect(usage.snapshot('one')!.state, ContextUsageState.exact);
              expect(usage.snapshot('one')!.usedTokens, 10);
              switch (change) {
                case 'profile':
                  await putProfile(List.filled(1000, 'word').join(' '));
                case 'memory':
                  await putMemory('m1', List.filled(500, 'word').join(' '));
                case 'archive':
                  await putMemory('m1', 'first fact', status: 'archived');
                case 'delete':
                  await harness.repository.deleteEntity(
                    BusinessEntityKind.memoryEntry,
                    'm1',
                  );
                case 'scope':
                  await putMemory('m1', 'first fact', assistantId: 'other');
                case 'limit':
                  await settings.setMemoryInjectionMaxItems(2);
                case 'fullInjection':
                  await setFullInjectionTypes({MemoryType.identity});
                case 'limitedInjection':
                  await setFullInjectionTypes({});
              }
              final rebuilt = await preview(g);
              await usage.refresh('one', force: force);
              expect(usage.snapshot('one')!.state, ContextUsageState.estimated);
              expect(
                usage.snapshot('one')!.buckets.memory,
                estimateTokens(rebuilt.memoryText),
              );
              await record(usage, request);
              await usage.refresh('one', force: true);
              expect(usage.snapshot('one')!.state, ContextUsageState.estimated);
              expect(
                usage.snapshot('one')!.buckets.memory,
                estimateTokens(rebuilt.memoryText),
              );
            } finally {
              usage.dispose();
            }
          });
        },
      );
    }
  }

  testWidgets('an unrelated assistant memory preserves the exact anchor', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      await seedUser('hello');
      await putProfile('short');
      final g = generation();
      final usage = usageService(g);
      try {
        await record(usage, await prepare(g));
        await usage.refresh('one', force: true);
        await putMemory('other-memory', 'Private fact', assistantId: 'other');
        await usage.refresh('one');
        expect(usage.snapshot('one')!.state, ContextUsageState.exact);
        expect(usage.snapshot('one')!.usedTokens, 10);
      } finally {
        usage.dispose();
      }
    });
  });

  testWidgets(
    'another assistant full injection selection preserves exact usage',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        final otherId = await assistants.addAssistant(name: 'Other');
        await seedUser('hello');
        await putMemory('first', 'first fact');
        await putMemory('second', 'second fact');
        await settings.setMemoryInjectionMaxItems(1);
        final g = generation();
        final usage = usageService(g)..setActiveConversation('one');
        try {
          final request = await prepare(g);
          await record(usage, request);
          await usage.refresh('one', force: true);
          final before = await preview(g);
          await assistants.updateAssistant(
            assistants
                .getById(otherId)!
                .copyWith(
                  enableMemory: true,
                  memoryFullInjectionTypes: {MemoryType.identity},
                ),
          );
          await usage.refresh('one');
          expect(usage.snapshot('one')!.state, ContextUsageState.exact);
          expect(usage.snapshot('one')!.usedTokens, 10);
          expect((await preview(g)).memoryText, before.memoryText);
        } finally {
          usage.dispose();
        }
      });
    },
  );

  testWidgets('memory edits during estimation discard the old estimate', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      await seedUser('hello');
      await putProfile('short');
      final g = generation();
      final usage = usageService(g);
      try {
        await usage.refresh('one', force: true);
        final assembling = Completer<void>();
        final resume = Completer<void>();
        usage.bindAssembler(({
          required conversationId,
          required providerKey,
          required modelId,
          required assistantId,
        }) async {
          final old = await preview(g);
          assembling.complete();
          await resume.future;
          return old;
        });
        final pending = usage.refresh('one', force: true);
        await assembling.future;
        await putProfile(List.filled(1000, 'word').join(' '));
        resume.complete();
        await pending;
        expect(usage.snapshot('one')!.state, ContextUsageState.stale);
        usage.bindAssembler(g.previewContextAssembly);
        await usage.refresh('one');
        expect(
          usage.snapshot('one')!.buckets.memory,
          estimateTokens((await preview(g)).memoryText),
        );
      } finally {
        usage.dispose();
      }
    });
  });

  testWidgets(
    'memory provider changes refresh an open panel without a manual refresh',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await seedUser('hello');
        await putProfile('short');
        final g = generation();
        final usage = usageService(g)..setActiveConversation('one');
        try {
          await usage.refresh('one', force: true);
          final updated = Completer<void>();
          usage.addListener(() {
            if (usage.current?.state == ContextUsageState.estimated &&
                usage.current!.buckets.memory > 1400 &&
                !updated.isCompleted) {
              updated.complete();
            }
          });
          await putProfile(List.filled(1000, 'word').join(' '));
          await memories.reloadCurrentScope();
          await updated.future.timeout(const Duration(seconds: 5));
        } finally {
          usage.dispose();
        }
      });
    },
  );
  testWidgets('a cache hit does not cancel forced exact recalibration', (
    tester,
  ) async {
    await mount(tester);
    await tester.runAsync(() async {
      await seedUser('hello');
      await putProfile('short');
      final g = generation();
      final usage = usageService(g);
      try {
        await record(usage, await prepare(g));
        await usage.refresh('one', force: true);
        final assembling = Completer<void>();
        final resume = Completer<void>();
        var assembled = false;
        usage.bindAssembler(({
          required conversationId,
          required providerKey,
          required modelId,
          required assistantId,
        }) async {
          assembling.complete();
          await resume.future;
          assembled = true;
          return const ContextAssemblyPreview(
            systemText: '',
            injectionsText: '',
            historyText: 'replacement',
            tools: [],
            images: [],
          );
        });
        final pending = usage.refresh('one', force: true);
        await assembling.future;
        await usage.refresh('one');
        resume.complete();
        await pending;
        expect(assembled, isTrue);
        expect(usage.snapshot('one')!.state, ContextUsageState.exact);
        expect(usage.snapshot('one')!.buckets.history, 10);
        expect(usage.snapshot('one')!.buckets.memory, 0);
      } finally {
        usage.dispose();
      }
    });
  });
  for (final changed in [false, true]) {
    for (final exact in [false, true]) {
      testWidgets(
        'memory refresh preserves draft changed=$changed exact=$exact',
        (tester) async {
          await mount(tester);
          await tester.runAsync(() async {
            await seedUser('hello');
            await putProfile('short');
            final g = generation();
            final usage = usageService(g)..setActiveConversation('one');
            try {
              if (exact) await record(usage, await prepare(g));
              final draft = 'word' * 2000;
              await usage.refresh('one', draftText: draft, force: true);
              final before = usage.current!;
              expect(before.buckets.draft, 2000);
              final previousRefresh = usage.lastRefresh;
              if (changed) await putProfile('a new occupation');
              await memories.reloadCurrentScope();
              expect(usage.lastRefresh, isNot(same(previousRefresh)));
              await usage.lastRefresh;
              final refreshed = usage.current!;
              expect(refreshed.buckets.draft, 2000);
              expect(
                refreshed.usedTokens,
                refreshed.buckets.nonDraftTotal + 2000,
              );
              if (!changed) {
                expect(refreshed.usedTokens, before.usedTokens);
                expect(refreshed.state, before.state);
              } else {
                expect(refreshed.state, ContextUsageState.estimated);
              }

              await usage.refresh('one', draftText: '');
              expect(usage.current!.buckets.draft, 0);
              expect(usage.current!.usedTokens, refreshed.usedTokens - 2000);
              await memories.reloadCurrentScope();
              await usage.lastRefresh;
              expect(usage.current!.buckets.draft, 0);
            } finally {
              usage.dispose();
            }
          });
        },
      );
    }
  }

  for (final latestDraft in ['', 'a newer draft']) {
    testWidgets(
      'in-flight exact recalibration uses the latest draft: $latestDraft',
      (tester) async {
        await mount(tester);
        await tester.runAsync(() async {
          await seedUser('hello');
          await putProfile('short');
          final g = generation();
          final usage = usageService(g);
          try {
            await record(usage, await prepare(g));
            await usage.refresh('one', draftText: 'old draft', force: true);
            final assembling = Completer<void>();
            final resume = Completer<void>();
            usage.bindAssembler(({
              required conversationId,
              required providerKey,
              required modelId,
              required assistantId,
            }) async {
              final preview = await g.previewContextAssembly(
                conversationId: conversationId,
                providerKey: providerKey,
                modelId: modelId,
                assistantId: assistantId,
              );
              assembling.complete();
              await resume.future;
              return preview;
            });
            final pending = usage.refresh('one', force: true);
            await assembling.future;
            await usage.refresh('one', draftText: latestDraft);
            resume.complete();
            await pending;
            expect(usage.current, isNull);
            final snapshot = usage.snapshot('one')!;
            expect(
              snapshot.state,
              latestDraft.isEmpty
                  ? ContextUsageState.exact
                  : ContextUsageState.estimated,
            );
            expect(snapshot.buckets.draft, estimateTokens(latestDraft));
            expect(snapshot.usedTokens, 10 + estimateTokens(latestDraft));
          } finally {
            usage.dispose();
          }
        });
      },
    );
  }

  testWidgets(
    'a background refresh sees a draft edit before its first estimate completes',
    (tester) async {
      await mount(tester);
      await tester.runAsync(() async {
        await seedUser('hello');
        await putProfile('short');
        final g = generation();
        final usage = usageService(g)..setActiveConversation('one');
        try {
          final typed = usage.refresh('one', draftText: 'word' * 2000);
          // Supersede its pending memory check before any snapshot is published.
          final background = usage.refresh('one');
          await Future.wait([typed, background]);
          expect(usage.current!.buckets.draft, 2000);
          expect(
            usage.current!.usedTokens,
            usage.current!.buckets.nonDraftTotal + 2000,
          );
        } finally {
          usage.dispose();
        }
      });
    },
  );
}
