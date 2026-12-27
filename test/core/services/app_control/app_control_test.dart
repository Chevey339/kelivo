import 'package:Kelivo/core/services/api/stream/sse_event.dart';
import 'package:Kelivo/core/services/api/providers/google/google_decoder.dart';
import 'package:Kelivo/core/services/api/chat_api_service.dart'
    show ClientToolRound, emitToolCall;
import 'package:Kelivo/core/services/api/request_tool_declarations.dart';
import 'package:Kelivo/core/services/search/search_service.dart'
    show defaultSearchService;
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/scheduled_task.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/home/controllers/chat_actions.dart';
import 'dart:io';
import 'package:Kelivo/core/models/model_spec.dart';
import 'package:flutter/foundation.dart';
import 'package:Kelivo/core/models/workspace.dart';
import 'package:Kelivo/core/models/workspace_binding.dart';
import 'package:Kelivo/core/services/workspace/workspace_paths.dart';
import 'package:Kelivo/core/services/workspace/workspace_tool_context.dart';
import 'package:Kelivo/core/services/scheduled_tasks_service.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'dart:async';
import 'dart:convert';

import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'package:Kelivo/core/models/world_book.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/instruction_injection_provider.dart';
import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'package:Kelivo/core/providers/quick_phrase_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/tag_provider.dart';
import 'package:Kelivo/core/providers/world_book_provider.dart';
import 'package:Kelivo/core/services/api/tool_call_cancellation.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk_handler.dart';
import 'package:Kelivo/core/services/app_control/app_control_service.dart';
import 'package:Kelivo/core/services/app_control/command.dart';
import 'package:Kelivo/core/services/app_control/transcript.dart';
import 'package:Kelivo/core/services/conversation_tool_permissions.dart';
import 'package:Kelivo/core/services/tts/network_tts.dart';
import 'package:Kelivo/features/home/services/local_tools_service.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/utils/mcp_structured_image.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/business_test_harness.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.root);
  final String root;
  @override
  Future<String?> getApplicationDocumentsPath() async => root;
  @override
  Future<String?> getApplicationSupportPath() async => root;
}

class _HoldingToolEventRead extends ChatDatabaseRepository {
  _HoldingToolEventRead(super.database);
  bool hold = false;
  final captured = Completer<void>();
  final release = Completer<void>();

  @override
  Future<Map<String, List<Map<String, dynamic>>>> getToolEventsForMessages(
    Iterable<String> ids,
  ) async {
    final events = await super.getToolEventsForMessages(ids);
    if (hold && !captured.isCompleted) {
      captured.complete();
      await release.future;
    }
    return events;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SettingsProvider settings;
  late WorldBookProvider books;
  late AssistantProvider assistants;
  late McpProvider mcp;
  late ToolApprovalService approvals;
  late AppControlService service;
  late String aid;
  late BusinessTestHarness harness;
  late Map<Type, Object> providers;
  var serial = 0;
  ToolCallPermission grant({bool full = false, String? callId}) =>
      ToolCallPermission(
        toolName: 'kelivo',
        toolCallId: callId ?? 'call-${++serial}',
        conversationId: 'chat',
        assistantId: aid,
        approvals: approvals,
        readState: () => ToolPermissionState(
          assistantId: aid,
          mode: full
              ? ToolPermissionMode.fullAccess
              : ToolPermissionMode.requestApproval,
        ),
      );
  Future<ClientToolResult> run(
    String command, {
    String? input,
    bool full = false,
  }) => service.run({
    'command': 'kelivo $command',
    if (input != null) 'input': input,
  }, grant(full: full));
  Fields data(ClientToolResult r) => r.metadata!['appControl'];
  Future<void> undo(ClientToolResult r) => service.undo(data(r)['undo']);
  setUp(() async {
    final h = harness = await createBusinessTestHarness();
    settings = SettingsProvider(h.preferences);
    books = WorldBookProvider(preferences: h.preferences);
    assistants = AssistantProvider(preferences: h.preferences);
    mcp = McpProvider(preferences: h.preferences);
    final tags = TagProvider(preferences: h.preferences);
    await Future.wait([
      settings.loaded,
      mcp.loaded,
      assistants.loaded,
      books.initialize(),
      tags.loaded,
    ]);
    aid = await assistants.addAssistant(name: 'Test assistant');
    providers = <Type, Object>{
      SettingsProvider: settings,
      WorldBookProvider: books,
      AssistantProvider: assistants,
      McpProvider: mcp,
      TagProvider: tags,
      QuickPhraseProvider: QuickPhraseProvider(preferences: h.preferences),
      InstructionInjectionProvider: InstructionInjectionProvider(
        preferences: h.preferences,
      ),
    };
    approvals = ToolApprovalService();
    service = AppControlService(
      read: <T>() => providers[T] as T,
      assistantId: aid,
      conversationId: 'chat',
    );
    addTearDown(mcp.dispose);
  });

  test(
    'local process approval lists ordinary arguments and masks credentials',
    () async {
      final operation = run(
        'mcp add --name Local --transport stdio --command node --enabled false '
        '--arg server.js --arg --token --arg example-private-value --arg --password=example-inline-value',
      );
      await pumpEventQueue(times: 100);
      final pending = approvals.pendingRequests.single;
      expect(pending.arguments['arguments'], [
        'server.js',
        '--token',
        '[redacted]',
        '--password=[redacted]',
      ]);
      expect(
        jsonEncode(pending.arguments),
        isNot(contains('example-private-value')),
      );
      expect(
        jsonEncode(pending.arguments),
        isNot(contains('example-inline-value')),
      );
      approvals.deny(pending.toolCallId, conversationId: 'chat');
      expect(data(await operation)['status'], 'denied');
    },
  );

  test('opt-in schema, hierarchical help, strict parsing and ranges', () async {
    expect(
      assistants.getById(aid)!.localToolIds,
      isNot(contains(LocalToolNames.appControl)),
    );
    final def = LocalToolsService.definitionFor('kelivo')['function'];
    expect(def['parameters']['properties'].keys, [
      'description',
      'command',
      'input',
    ]);
    expect(def['parameters']['required'], ['command']);
    for (final path in {
      'provider',
      'provider models',
      'assistant regex',
      'settings',
      'worldbook entry',
      'voice input',
    }) {
      expect((await run('$path --help')).content, contains('kelivo $path'));
    }
    expect(
      (await run('worldbook entry --help')).content,
      contains('Higher numbers'),
    );
    for (final command in [
      'settings set rendering --unknown 1',
      'worldbook entry add --name x --scan-depth 0',
      'provider list && kelivo help',
      'provider show "unfinished',
      'assistant remove x',
      'assistant set x --local-tool-ids kelivo',
    ]) {
      expect(data(await run(command))['status'], 'error', reason: command);
    }
  });

  test('llama.cpp is an explicit managed catalog with an optional key', () async {
    final add = await run(
      'provider add --name Local --type llamacpp --enabled false --base-url http://127.0.0.1:8080/relay',
    );
    expect(data(add)['status'], 'done', reason: add.content);
    final config = settings.getProviderConfig(data(add)['id']);
    expect(config.isLlamaCpp, isTrue);
    expect(config.baseUrl, 'http://127.0.0.1:8080/relay/v1');
    expect((await run('provider show Local')).content, contains('llamacpp'));
    expect(
      data(
        await run(
          'provider add --name Bad --type llamacpp --base-url https://local.test/?token=bad',
        ),
      )['status'],
      'error',
    );
  });

  test(
    'write-only provider keys, stale approvals, immutable undo evidence',
    () async {
      const key = 'arbitrary-test-credential';
      final add = await run(
        'provider add --name Relay --type openai --base-url https://example.test/v1 --api-key $key',
      );
      expect(data(add)['status'], 'done', reason: add.content);
      final id = data(add)['id'];
      expect(settings.getProviderConfig(id).apiKey, key);
      expect('${add.content}${jsonEncode(add.metadata)}', isNot(contains(key)));
      expect((await run('provider show Relay')).content, isNot(contains(key)));
      final pending = run('provider set Relay --api-key replacement');
      await pumpEventQueue();
      final request = approvals.pendingRequests.single;
      expect(jsonEncode(request.arguments), isNot(contains('replacement')));
      await settings.setProviderConfig(
        id,
        settings.getProviderConfig(id).copyWith(name: 'Edited elsewhere'),
      );
      approvals.approve(request.toolCallId, conversationId: 'chat');
      expect((await pending).content, contains('target_changed'));
      expect(settings.getProviderConfig(id).apiKey, key);
      await expectLater(undo(add), throwsA(isA<ControlError>()));
      final set = await run(
        'provider set "$id" --api-key replacement',
        full: true,
      );
      expect(data(set).containsKey('undo'), isFalse);
      expect(settings.getProviderConfig(id).apiKey, 'replacement');
      final remove = await run('provider remove "$id"', full: true);
      expect(data(remove)['status'], 'done', reason: remove.content);
      expect(settings.providerConfigs.containsKey(id), false);
    },
  );

  test(
    'world book batch validates before writing, and undo checks every entry',
    () async {
      final book = await run('worldbook add --name Lore');
      expect(data(book)['status'], 'done', reason: book.content);
      final invalid = await run(
        'worldbook entry add --book Lore --json -',
        input: '[{"name":"A"},{"name":"B","scan-depth":-2}]',
      );
      expect(data(invalid)['status'], 'error');
      expect(books.books.single.entries, isEmpty);
      final add = await run(
        'worldbook entry add --book Lore --json -',
        input: '[{"name":"A","priority":10},{"name":"B","content":"body"}]',
      );
      expect(data(add)['status'], 'done', reason: add.content);
      final change = await run(
        'worldbook entry set A --book Lore --priority 100',
      );
      expect(books.books.single.entries.first.priority, 100);
      await expectLater(undo(add), throwsA(isA<ControlError>()));
      expect(books.books.single.entries, hasLength(2));
      await undo(change);
      expect(books.books.single.entries.first.priority, 10);
      await undo(add);
      expect(books.books.single.entries, isEmpty);
      await undo(book);
      expect(books.books, isEmpty);
    },
  );

  test(
    'a pending approval releases on cancellation without blocking another call',
    () async {
      await run('worldbook add --name Keep');
      final cancel = Completer<void>();
      final token = ToolCallCancellation(
        isCancelled: () => cancel.isCompleted,
        cancelled: cancel.future,
      );
      final pending = token.run(() => run('worldbook remove Keep'));
      await pumpEventQueue();
      expect(approvals.hasPending, true);
      expect((await run('worldbook list')).content, contains('Keep'));
      expect(data(await run('tag add --name Working'))['status'], 'done');
      cancel.complete();
      await pending.timeout(const Duration(seconds: 2));
      expect(approvals.hasPending, false);
      expect(books.books.single.name, 'Keep');
      expect(token.listenerCount, 0);
    },
  );

  test(
    'cancelled discovery releases its transport while independent commands finish',
    () async {
      await run('provider add --name Slow --base-url https://example.test');
      final started = Completer<void>();
      final cancelled = Completer<void>();
      final stalled = Completer<List<ModelSpec>>();
      final network = AppControlService(
        read: service.read,
        assistantId: aid,
        conversationId: 'chat',
        fetchModels: (cfg, {cancelToken}) {
          cancelToken!.whenCancel.then((_) => cancelled.complete());
          started.complete();
          return stalled.future;
        },
      );
      final stop = Completer<void>();
      final token = ToolCallCancellation(
        isCancelled: () => stop.isCompleted,
        cancelled: stop.future,
      );
      final pending = token.run(
        () => network.run({
          'command': 'kelivo provider models fetch Slow',
        }, grant()),
      );
      await started.future;
      expect(
        data(await run('worldbook add --name Independent'))['status'],
        'done',
      );
      stop.complete();
      expect(
        (await pending.timeout(const Duration(seconds: 2))).content,
        contains('cancelled'),
      );
      await cancelled.future;
      stalled.complete([]);
      expect(token.listenerCount, 0);
    },
  );
  test('Volcengine voice switches versions with approval and undo', () async {
    final added = await run(
      'voice add --type volcengine --name Reader --model doubao-seed-tts-2.0 '
      '--api-key secret-speech-key --voice custom-id',
    );
    expect(data(added)['status'], 'done');
    VolcengineTtsOptions current() =>
        settings.ttsServices.single as VolcengineTtsOptions;
    final original = current().toJson();
    expect(current().baseUrl, VolcengineTtsModel.v2.baseUrl);
    expect(current().voiceId, 'custom-id');
    final shown = await run('voice show Reader');
    for (final result in [added, shown]) {
      expect(result.content, isNot(contains('secret-speech-key')));
      expect(jsonEncode(result.metadata), isNot(contains('secret-speech-key')));
    }
    for (final flag in ['--model invalid', '--voice ..']) {
      expect(data(await run('voice set Reader $flag'))['status'], 'error');
      expect(current().toJson(), original);
    }
    const change = 'voice set Reader --model doubao-seed-tts-3.0';
    final pending = run(change);
    await pumpEventQueue(times: 100);
    final approval = approvals.pendingRequests.single;
    expect(approval.arguments['effects'], contains('endpoint'));
    approvals.deny(approval.toolCallId, conversationId: 'chat');
    expect(data(await pending)['status'], 'denied');
    expect(current().toJson(), original);
    final changed = await run(change, full: true);
    expect(current().baseUrl, VolcengineTtsModel.v3.baseUrl);
    expect(current().voiceId, VolcengineTtsModel.v3.defaultVoiceId);
    await undo(changed);
    expect(current().toJson(), original);
  });
  test(
    'model assignments reject media-only models without changing chat',
    () async {
      const id = 'SiliconFlow';
      await settings.setProviderConfig(
        id,
        settings
            .getProviderConfig(id)
            .copyWith(
              enabled: true,
              models: ['chat', 'picture', 'movie'],
              modelOverrides: const {
                'picture': {'type': 'image'},
                'movie': {'type': 'video'},
              },
            ),
      );
      await settings.setCurrentModel(id, 'chat');
      for (final command in [
        'settings set default-model --model $id::picture',
        'settings set default-model --title-model $id::movie',
        'assistant set $aid --model $id::picture',
      ]) {
        final result = await run(command);
        expect(data(result)['status'], 'error', reason: result.content);
        expect(result.content, contains('chat model'));
      }
      expect(settings.currentModelKey, '$id::chat');
      expect(settings.titleModelKey, isNull);
      expect(assistants.getById(aid)!.chatModelId, isNull);
    },
  );

  test(
    'disabling a delegation model requires approval before clearing it',
    () async {
      const id = 'SiliconFlow';
      await settings.setProviderConfig(
        id,
        settings
            .getProviderConfig(id)
            .copyWith(enabled: true, models: ['writer']),
      );
      const choice = (providerKey: id, modelId: 'writer');
      await settings.setSubagentModels([choice]);
      for (final command in [
        'provider disable $id',
        'provider models disable $id --model writer',
      ]) {
        final pending = run(command);
        await pumpEventQueue(times: 100);
        final approval = approvals.pendingRequests.single;
        expect(approval.arguments['effects'], contains('subagentModels'));
        expect(settings.subagentModels, [choice]);
        if (command.startsWith('provider models')) {
          approvals.approve(approval.toolCallId, conversationId: 'chat');
          expect(data(await pending)['status'], 'done');
          expect(settings.subagentModels, isEmpty);
        } else {
          approvals.deny(approval.toolCallId, conversationId: 'chat');
          expect(data(await pending)['status'], 'denied');
          expect(settings.subagentModels, [choice]);
        }
      }
    },
  );

  test('undo can restore a picker-selected embedding model', () async {
    const id = 'SiliconFlow';
    await settings.setProviderConfig(
      id,
      settings
          .getProviderConfig(id)
          .copyWith(
            enabled: true,
            models: ['gpt-4o', 'embed'],
            modelOverrides: const {
              'embed': {'type': 'embedding'},
            },
          ),
    );
    await settings.setCurrentModel(id, 'embed');
    await assistants.updateAssistant(
      assistants
          .getById(aid)!
          .copyWith(chatModelProvider: id, chatModelId: 'embed'),
    );
    for (final target in ['settings set default-model', 'assistant set $aid']) {
      final change = await run('$target --model $id::gpt-4o');
      expect(data(change)['status'], 'done', reason: change.content);
      expect(data(await run('$target --model $id::embed'))['status'], 'error');
      await undo(change);
    }
    expect(settings.currentModelKey, '$id::embed');
    expect(assistants.getById(aid)!.chatModelId, 'embed');
  });

  test(
    'undo restores disabled generation and the original OCR switch',
    () async {
      const id = 'SiliconFlow';
      await settings.setProviderConfig(
        id,
        settings
            .getProviderConfig(id)
            .copyWith(enabled: true, models: ['gpt-4o']),
      );
      await settings.disableTitleGeneration();
      await settings.disableSuggestionGeneration();
      for (final key in ['title', 'suggestion']) {
        final applied = await run(
          'settings set default-model --$key-model $id::gpt-4o',
        );
        expect(data(applied)['status'], 'done', reason: applied.content);
        expect(
          key == 'title'
              ? settings.isTitleGenerationEnabled
              : settings.isSuggestionGenerationEnabled,
          isTrue,
        );
        await undo(applied);
        expect(settings.titleModelKey, isNull);
        expect(settings.suggestionModelKey, isNull);
        expect(settings.isTitleGenerationEnabled, isFalse);
        expect(settings.isSuggestionGenerationEnabled, isFalse);
      }
      await settings.setOcrModel(id, 'gpt-4o');
      await settings.setOcrEnabled(true);
      final cleared = await run('settings set default-model --ocr-model ""');
      expect(settings.ocrActive, isFalse);
      await undo(cleared);
      expect(settings.ocrActive, isTrue);
      expect(settings.ocrModelKey, '$id::gpt-4o');
    },
  );

  test(
    'assistant show exposes the eligible roster without granting access',
    () async {
      final helper = await assistants.addAssistant(name: 'Reviewer');
      await assistants.updateAssistant(
        assistants
            .getById(helper)!
            .copyWith(
              availableAsSubagent: true,
              subagentDescription: 'Check facts',
            ),
      );
      await assistants.updateAssistant(
        assistants
            .getById(aid)!
            .copyWith(
              delegationEnabled: true,
              delegateAssistantIds: [helper],
              systemPrompt: 'x' * 25000,
            ),
      );
      final info = await run('assistant show $aid');
      expect(info.content, contains('"delegationEnabled":true'));
      expect(info.content, contains('"general":'));
      expect(info.content, contains('"Reviewer":"Check facts"'));
      await assistants.updateAssistant(
        assistants.getById(aid)!.copyWith(generalSubagentEnabled: false),
      );
      final specialists = await run('assistant show $aid');
      expect(specialists.content, isNot(contains('"general":')));
      expect(specialists.content, contains('"Reviewer":"Check facts"'));
      Set<String> resolve(String domain, String name, String? parent) => {name};
      final reads = AppCommand.access(
        'kelivo assistant show $aid',
        resolve: resolve,
      );
      final writes = AppCommand.access(
        'kelivo assistant set $helper --name Editor',
        resolve: resolve,
      );
      expect(reads.any((read) => writes.any(read.conflicts)), isTrue);
      expect(
        (await run('help subagent')).content,
        contains('settings show subagent'),
      );
      for (final flag in [
        'delegation-enabled',
        'general-subagent-enabled',
        'available-as-subagent',
        'delegate-assistant-ids',
      ]) {
        expect(
          data(await run('assistant set $aid --$flag true'))['status'],
          'error',
        );
      }
      expect(assistants.getById(aid)!.availableAsSubagent, isFalse);
      await assistants.updateAssistant(
        assistants.getById(helper)!.copyWith(availableAsSubagent: false),
      );
      expect(
        (await run('assistant show $aid')).content,
        contains('"subagents":{}'),
      );
    },
  );

  test(
    'shared delegation limits validate, request increases, recheck and undo',
    () async {
      expect(
        (await run('settings show subagent')).content,
        contains('"concurrency":3'),
      );
      for (final flags in [
        '--concurrency 0',
        '--concurrency 9',
        '--max-requests 0',
        '--concurrency 2 --max-requests 10',
        '--user-avatar false',
      ]) {
        expect(
          data(await run('settings set subagent $flags'))['status'],
          'error',
        );
      }
      final reduced = await run('settings set subagent --max-requests 12');
      expect(settings.subagentMaxRequests, 12);
      await undo(reduced);
      expect(settings.subagentMaxRequests, 40);
      final pending = run('settings set subagent --concurrency 6');
      await pumpEventQueue();
      final request = approvals.pendingRequests.single;
      expect(request.arguments['effects'], contains('subagentLimit'));
      expect(request.arguments['detail'], 'concurrency: 3 → 6');
      expect(settings.subagentConcurrency, 3);
      await settings.setSubagentConcurrency(4);
      approvals.approve(request.toolCallId, conversationId: 'chat');
      expect((await pending).content, contains('target_changed'));
      expect(settings.subagentConcurrency, 4);
      final increase = run('settings set subagent --max-requests 50');
      await pumpEventQueue();
      approvals.approve(
        approvals.pendingRequests.single.toolCallId,
        conversationId: 'chat',
      );
      final changed = await increase;
      expect(settings.subagentMaxRequests, 50);
      await undo(changed);
      expect(settings.subagentMaxRequests, 40);
    },
  );

  test(
    'assistant, prompt, injection, tag, model and service settings round-trip',
    () async {
      for (final cmd in [
        'assistant set "$aid" --temperature 0.3',
        'assistant regex add --name bold --pattern abc --replacement def',
        'phrase add --name greet --content hello',
        'injection add --name tone --content polite',
        'tag add --name Group',
        'settings set rendering --math false',
        'message-style set assistant --radius 18',
        'voice add --name Reader --type deepseek --api-key fake-voice-token',
        'voice input add --name Dictation --type system',
        'search add --type tavily --api-key fake-search-token',
        'mcp add --name Remote --transport http --url https://example.test/mcp --enabled false',
      ]) {
        final result = await run(cmd);
        expect(
          data(result)['status'],
          'done',
          reason: '$cmd\n${result.content}',
        );
        expect(
          jsonEncode(result.metadata),
          isNot(contains('fake-voice-token')),
        );
        if (data(result)['undo'] != null) await undo(result);
      }
      expect(assistants.getById(aid)!.temperature, null);
      expect(assistants.getById(aid)!.regexRules, isEmpty);
    },
  );

  test(
    'redaction applies to complete and partial tool cards and provider replay',
    () {
      final preview = StreamChunkHandler()
        ..handle(const ToolCallStart(id: 'preview', toolName: 'kelivo'))
        ..handle(
          const ToolCallDelta(
            id: 'preview',
            inputDelta: '{"description":"Configure relay',
          ),
        );
      expect(
        jsonDecode(
          preview.parts.single.encodePayload(),
        )['arguments']['description'],
        'Configure relay',
      );
      const key = 'plain-credential-value';
      final args = {
        'description': 'Configure Claude Team',
        'command':
            'kelivo provider key add --provider Relay --name Primary '
            '--key-group "Claude Team" --api-key "$key"',
        'input': key,
      };
      final h = StreamChunkHandler()
        ..handle(const ToolCallStart(id: 'c', toolName: 'kelivo'))
        ..handle(
          ToolCallDelta(
            id: 'c',
            inputDelta: jsonEncode(
              args,
            ).substring(0, jsonEncode(args).length - 1),
          ),
        );
      expect(h.parts.single.encodePayload(), isNot(contains(key)));
      expect(
        h.parts.single.encodePayload(),
        contains("--key-group 'Claude Team'"),
      );
      h.handle(const ToolCallDelta(id: 'c', inputDelta: '}'));
      h.handle(const ToolCallEnd('c'));
      expect(h.parts.single.encodePayload(), isNot(contains(key)));
      for (final wire in [
        {
          'messages': [
            {
              'role': 'assistant',
              'tool_calls': [
                {
                  'type': 'function',
                  'function': {'name': 'kelivo', 'arguments': jsonEncode(args)},
                },
              ],
            },
          ],
        },
        {
          'messages': [
            {
              'role': 'assistant',
              'content': [
                {'type': 'tool_use', 'name': '_kelivo', 'input': args},
              ],
            },
          ],
        },
        {
          'contents': [
            {
              'parts': [
                {
                  'functionCall': {'name': 'kelivo', 'args': args},
                },
              ],
            },
          ],
        },
        {
          'input': [
            {
              'type': 'function_call',
              'name': 'kelivo',
              'arguments': jsonEncode(args),
            },
          ],
        },
      ]) {
        final replay = jsonEncode(AppControlTranscript.request(wire));
        expect(replay, isNot(contains(key)));
        expect(replay, contains("--key-group 'Claude Team'"));
      }
      expect(args['input'], key);
    },
  );

  test('group references do not unmask credentials or unknown key flags', () {
    const secret = 'fake-credential-value';
    for (final command in [
      'provider key add --provider Relay --name Main --api-key - --key-group Claude',
      'provider key set Main --provider Relay --key-group Claude --api-key $secret',
      'provider key set Main --provider Relay --key-group - --api-key -',
      'provider key set Main --provider Relay --api-key - --key-group -',
      'provider set Relay --multi-key $secret',
      'provider models add Relay --model writer --key-group Claude --other-key $secret',
      'provider add --name Relay --key-group $secret',
    ]) {
      final args = AppCommand.publicArguments({
        'command': 'kelivo $command',
        'input': secret,
        'description': 'Configure $secret',
      });
      expect(jsonEncode(args), isNot(contains(secret)));
      expect(args, isNot(contains('input')));
      if (command.contains('--key-group Claude')) {
        expect(args['command'], contains('--key-group Claude'));
      }
    }
  });

  test(
    'undo updates the finished tool step in SQLite and invalidates the cached event',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'kelivo-control-history',
      );
      final old = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _Paths(root.path);
      final repo = _HoldingToolEventRead(harness.database);
      final chat = ChatService(existingRepository: repo);
      addTearDown(() async {
        if (!repo.release.isCompleted) repo.release.complete();
        await chat.close();
        PathProviderPlatform.instance = old;
        await root.delete(recursive: true);
      });
      await chat.init();
      final conv = await chat.createConversation(title: 'History');
      final msg = await chat.addMessage(
        conversationId: conv.id,
        role: 'assistant',
        parts: [
          ToolCallPart(
            jsonEncode({
              'id': 'call',
              'name': 'kelivo',
              'arguments': {'command': 'kelivo tag add --name Example'},
              'content': 'Added',
              'metadata': {
                'appControl': {'status': 'done'},
              },
            }),
          ),
        ],
      );
      expect(chat.getToolEvents(msg.id).single['content'], 'Added');
      const amendment = ToolCallResult(
        id: 'call',
        output: 'Added\nUndone by the user.',
        metadata: {
          'appControl': {'status': 'undone'},
        },
      );
      await chat.loadMessages(conv.id);
      repo.hold = true;
      final reading = chat.loadMessages(conv.id);
      await repo.captured.future;
      await ChatActions.recordAppControlUndo(chat, msg.id, amendment);
      repo.release.complete();
      await reading;
      expect(chat.getToolEvents(msg.id).single['content'], amendment.output);
      final saved = (await repo.getMessage(
        msg.id,
      ))!.parts.whereType<ToolCallPart>().single;
      expect(
        jsonDecode(saved.payloadJson)['metadata']['appControl']['status'],
        'undone',
      );
    },
  );

  test(
    'key rotation keeps secrets write-only and uses the opposite priority direction to world books',
    () async {
      await run('provider add --name Relay --base-url https://example.test/v1');
      final key = await run(
        'provider key add --provider Relay --name Primary --api-key plain-test-key --priority 2',
      );
      expect(data(key)['status'], 'done', reason: key.content);
      final show = await run('provider key show Primary --provider Relay');
      expect(show.content, contains('set'));
      expect(show.content, isNot(contains('plain-test-key')));
      expect(
        (await run('provider key --help')).content,
        contains('Smaller numbers'),
      );
      await undo(key);
      expect(
        (await run('provider key list --provider Relay')).content,
        startsWith('0'),
      );
    },
  );

  test('model routing keeps group names and IDs across tool turns', () async {
    await run(
      'provider add --name Relay --base-url https://example.test/v1 --multi-key true',
    );
    final first = await run(
      'provider key-group add --provider Relay --name GPT',
    );
    final second = await run(
      'provider key-group add --provider Relay --name Claude',
    );
    final claudeId = data(second)['id'] as String;
    ProviderConfig config() =>
        settings.providerConfigs.values.singleWhere((c) => c.name == 'Relay');

    Future<void> replay(String command, {String? input}) async {
      final block = AppControlTranscript.block({
        'name': 'kelivo',
        'arguments': jsonEncode({
          'command': 'kelivo $command',
          if (input != null) 'input': input,
        }),
      });
      final result = await service.run(jsonDecode(block['arguments']), grant());
      expect(data(result)['status'], 'done', reason: result.content);
    }

    await replay('provider set Relay --multi-key false');
    expect(config().multiKeyEnabled, isFalse);
    await replay('provider set Relay --multi-key true');
    expect(config().multiKeyEnabled, isTrue);
    await replay('provider models add Relay --model writer --key-group GPT');
    expect(config().modelGroupId('writer'), data(first)['id']);
    await replay(
      'provider models set Relay --model writer --key-group $claudeId',
    );
    expect(config().modelGroupId('writer'), claudeId);
    await replay(
      'provider models set Relay --model writer --key-group default',
    );
    expect(config().modelGroupId('writer'), isEmpty);
    await replay(
      'provider models set Relay --model writer --key-group -',
      input: 'claude',
    );
    expect(config().modelGroupId('writer'), claudeId);

    final masked = await run(
      'provider models set Relay --model writer --key-group "[redacted]"',
    );
    expect(data(masked)['status'], 'error');
    expect(masked.content, contains('kelivo provider key-group list'));
    expect(config().modelGroupId('writer'), claudeId);
  });

  test(
    'model protocol and key groups round trip without exposing credentials',
    () async {
      await run(
        'provider add --name Relay --base-url https://example.test/v1 --multi-key true',
      );
      final group = await run(
        'provider key-group add --name Economy --provider Relay --price-rate 0.5',
      );
      expect(data(group)['status'], 'done', reason: group.content);
      final key = await run(
        'provider key add --provider Relay --name Second --api-key test-secret --key-group Economy',
      );
      expect(data(key)['status'], 'done');
      final add = await run(
        'provider models add Relay --model alias --upstream writer --key-group Economy',
      );
      expect(data(add)['status'], 'done', reason: add.content);
      final update = await run(
        'provider models set Relay --model alias --protocol anthropic',
      );
      expect(data(update)['status'], 'done', reason: update.content);
      ProviderConfig config() =>
          settings.providerConfigs.values.firstWhere((c) => c.name == 'Relay');
      expect(config().forModelProtocol('alias').kind, ProviderKind.claude);
      expect(config().priceRateForModel('alias'), 0.5);
      expect(config().modelGroupId('alias'), config().apiKeys!.single.groupId);
      expect(
        (await run('provider models show Relay --model alias')).content,
        contains('anthropic'),
      );
      expect(
        (await run('provider key show Second --provider Relay')).content,
        isNot(contains('test-secret')),
      );
      await undo(update);
      expect(config().modelProtocol('alias'), isNull);
      expect(config().upstreamId('alias'), 'writer');
      for (final command in [
        'provider key-group remove Economy --provider Relay',
        'provider key-group set Economy --provider Relay --price-rate -1',
        'provider models set Relay --model alias --key-group unknown',
        'provider models set Relay --model alias --protocol invalid',
      ]) {
        expect(
          data(await run(command, full: true))['status'],
          'error',
          reason: command,
        );
      }
      await run('provider key-group disable Economy --provider Relay');
      expect(config().enabledModels, isEmpty);
      expect(config().models, contains('alias'));
    },
  );

  test('workspace import/export refuses unbound and escaping paths', () async {
    final temp = await Directory.systemTemp.createTemp('kelivo-control-files');
    addTearDown(() => temp.delete(recursive: true));
    final root = await Directory('${temp.path}/root').create();
    final paths = WorkspacePaths.native(
      workspaceHostRoot: root.path,
      sessionHostDir: '${temp.path}/session',
      skillsHostDir: '${temp.path}/skills',
    );
    final now = DateTime.now();
    final ctx = WorkspaceToolContext(
      workspace: Workspace(
        id: 'w',
        name: 'Test',
        kind: WorkspaceKind.managed,
        createdAt: now,
        updatedAt: now,
      ),
      binding: const WorkspaceBinding(workspaceId: 'w'),
      paths: paths,
      sessionDir: temp,
      outputsDir: temp,
      conversationId: 'chat',
      assistantId: aid,
    );
    final scoped = AppControlService(
      read: service.read,
      assistantId: aid,
      conversationId: 'chat',
      workspace: ctx,
      fileToolEnabled: (_) => true,
    );
    Future<ClientToolResult> call(String command) => scoped.run(
      {'command': 'kelivo $command'},
      ToolCallPermission(
        toolName: 'kelivo',
        toolCallId: 'file',
        conversationId: 'chat',
        assistantId: aid,
        readState: () =>
            ToolPermissionState(workspaceId: 'w', assistantId: aid),
      ),
    );
    final source = File('${root.path}/source.json');
    await source.writeAsString(
      jsonEncode({
        'name': 'Import',
        'entries': [
          {'id': 'external', 'name': 'Alpha'},
        ],
      }),
    );
    expect(
      (await run('worldbook import --file source.json')).content,
      contains('workspace_required'),
    );
    expect(
      data(await call('worldbook import --file source.json'))['status'],
      'done',
    );
    expect(
      data(await call('worldbook export Import --file saved.json'))['status'],
      'done',
    );
    expect(
      jsonDecode(await File('${root.path}/saved.json').readAsString())['name'],
      'Import',
    );
    await Link('${root.path}/outside').create(temp.path);
    expect(
      data(
        await call('worldbook export Import --file outside/leak.json'),
      )['status'],
      'error',
    );
    expect(await File('${temp.path}/leak.json').exists(), false);
  });

  group('scheduled tasks', () {
    late ChatService chat;
    late ScheduledTasksService scheduler;
    ScheduledTask task() => scheduler.tasks.single;
    // configureDevice disposes the previous instance on each setup.
    tearDownAll(() => scheduler.dispose());
    setUp(() async {
      final previous = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      ScheduledTasksService.configureDevice(harness.preferences);
      scheduler = ScheduledTasksService.instance;
      final root = await Directory.systemTemp.createTemp('kelivo-task-control');
      final paths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _Paths(root.path);
      final repo = ChatDatabaseRepository(harness.database);
      chat = ChatService(existingRepository: repo);
      providers[ChatService] = chat;
      addTearDown(() async {
        debugDefaultTargetPlatformOverride = previous;
        await chat.close();
        PathProviderPlatform.instance = paths;
        await root.delete(recursive: true);
      });
      await repo.putConversation(
        Conversation(id: 'chat', title: 'Caller', assistantId: aid),
      );
      await chat.init();
      await scheduler.refresh();
    });

    Future<ClientToolResult> write(String command) async {
      final result = await run('task $command', full: true);
      expect(data(result)['status'], 'done', reason: result.content);
      return result;
    }

    Future<String> question(String id, {String role = 'user'}) async =>
        (await chat.addMessage(
          conversationId: id,
          role: role,
          content: 'Original',
        )).id;

    Future<ToolApprovalRequest> approvalFor(
      Future<ClientToolResult> operation,
    ) async {
      final ready = Completer<void>();
      void listener() {
        if (approvals.hasPending && !ready.isCompleted) ready.complete();
      }

      approvals.addListener(listener);
      try {
        if (!approvals.hasPending) await Future.any([operation, ready.future]);
        return approvals.pendingRequests.single;
      } finally {
        approvals.removeListener(listener);
      }
    }

    test('defaults to a new chat and can undo an approved creation', () async {
      final pending = run(
        'task add --name Brief --time 09:15 --prompt Hello --enabled false',
      );
      final request = await approvalFor(pending);
      expect(request.arguments['effects'], contains('schedule'));
      approvals.approve(request.toolCallId, conversationId: 'chat');
      final added = await pending;
      expect(data(added)['status'], 'done', reason: added.content);
      expect(task().timeLabel, '09:15');
      expect(task().mode, ScheduledTaskMode.newChat);
      expect(task().conversationId, isNull);
      await undo(added);
      expect(ScheduledTasksService.instance.tasks, isEmpty);
    });

    test(
      'followup binds the calling chat and reports the same target through approval, show and list',
      () async {
        final other = await chat.createConversation(assistantId: aid);
        final pending = run(
          'task add --name Brief --time 09:15 --prompt - --run-mode followup',
          input: 'x' * 25000,
        );
        final approval = await approvalFor(pending);
        expect(
          approval.arguments['schedule'],
          contains('"conversationId":"chat"'),
        );
        expect(approval.arguments['schedule'], contains('"mode":"followup"'));
        expect(scheduler.tasks, isEmpty);
        approvals.approve(approval.toolCallId, conversationId: 'chat');
        final added = await pending;
        expect(data(added)['status'], 'done', reason: added.content);
        expect(task().conversationId, 'chat');
        expect(task().mode, ScheduledTaskMode.followUp);
        expect(
          (await run('task show Brief')).content,
          contains('"conversationId":"chat"'),
        );
        expect(
          (await run('task list')).content,
          contains('mode=followup conversationId=chat'),
        );
        await write('set Brief --target-chat ${other.id}');
        await write('set Brief --time 10:00');
        expect(task().conversationId, other.id);
        final change = await write('set Brief --run-mode new');
        expect(task().conversationId, isNull);
        await undo(change);
        expect(task().mode, ScheduledTaskMode.followUp);
        expect(task().conversationId, other.id);
        await write('set Brief --target-chat ""');
        expect(task().conversationId, 'chat');
      },
    );

    test('rerun needs no prompt to add, edit, disable or enable', () async {
      final message = await question('chat');
      await write(
        'add --name Again --time 08:10 --run-mode rerun --target-message $message',
      );
      expect(task().mode, ScheduledTaskMode.regenerate);
      expect(task().prompt, isEmpty);
      await write('set Again --time 09:30');
      await write('disable Again');
      expect(task().enabled, isFalse);
      await write('enable Again');
      expect(task().enabled, isTrue);
      expect(task().timeLabel, '09:30');
      expect(task().messageId, message);
      expect(
        (await run('task list')).content,
        contains('mode=rerun conversationId=chat messageId=$message'),
      );
      expect(
        (await run('task show Again')).content,
        contains('"messageId":"$message"'),
      );
      final changed = await write(
        'set Again --run-mode followup --prompt Next',
      );
      expect(task().messageId, isNull);
      await undo(changed);
      expect(task().messageId, message);
      expect(task().prompt, isEmpty);
      final toNew = await write('set Again --run-mode new --prompt Fresh');
      expect(task().conversationId, isNull);
      expect(task().messageId, isNull);
      await undo(toNew);
      expect(task().conversationId, 'chat');
      expect(task().messageId, message);
    });

    test(
      'model, preparation, notification and unavailable options persist and undo together',
      () async {
        const id = 'SiliconFlow';
        await settings.setProviderConfig(
          id,
          settings
              .getProviderConfig(id)
              .copyWith(
                enabled: true,
                models: ['writer', 'picture', 'off'],
                disabledModels: {'off'},
                modelOverrides: const {
                  'picture': {'type': 'image'},
                },
              ),
        );
        await write(
          'add --name Work --time 07:00 --prompt Today --model $id::writer '
          '--allow-preparation true --unavailable-policy remind --notify true --show-preview false',
        );
        final original = task().toJson();
        expect(task().modelProvider, id);
        expect(task().modelId, 'writer');
        expect(task().canPrepare, isTrue);
        expect(task().unavailablePolicy, ScheduledTaskUnavailablePolicy.remind);
        expect(task().notify, isTrue);
        expect(task().showPreview, isFalse);
        final edited = await write(
          'set Work --model "" --allow-preparation false --unavailable-policy skip --notify false --show-preview true',
        );
        expect(task().modelProvider, isNull);
        expect(task().modelId, isNull);
        expect(task().canPrepare, isFalse);
        expect(task().unavailablePolicy, ScheduledTaskUnavailablePolicy.skip);
        expect(task().notify, isFalse);
        expect(task().showPreview, isTrue);
        await undo(edited);
        expect(task().toJson(), original);
        final message = await question('chat');
        final rerun = await write(
          'set Work --run-mode rerun --target-message $message',
        );
        expect(task().allowPreparation, isFalse);
        expect(task().prompt, isEmpty);
        await undo(rerun);
        expect(task().toJson(), original);
        for (final model in ['picture', 'off', 'missing']) {
          expect(
            data(
              await run('task set Work --model $id::$model', full: true),
            )['status'],
            'error',
          );
        }
        expect(task().toJson(), original);
      },
    );

    test('rejects bad modes, invalid chats and unrelated messages', () async {
      final other = await chat.createConversation(assistantId: aid);
      final foreign = await chat.createConversation(assistantId: 'other');
      final temporary = await chat.createDraftConversation(
        assistantId: aid,
        temporary: true,
      );
      final unrelated = await question(other.id);
      final reply = await question('chat', role: 'assistant');
      for (final flags in [
        '--run-mode invalid',
        '--run-mode new',
        '--run-mode followup',
        '--prompt Hello --target-chat chat',
        '--prompt Hello --target-message $reply',
        '--prompt Hello --unavailable-policy invalid',
        '--prompt Hello --notify maybe',
        for (final id in ['missing', foreign.id, temporary.id])
          '--prompt Hello --run-mode followup --target-chat $id',
        '--run-mode rerun',
        '--run-mode rerun --target-message missing',
        '--run-mode rerun --target-message $unrelated',
        '--run-mode rerun --target-message $reply',
        '--run-mode rerun --target-message $reply --allow-preparation true',
      ]) {
        final result = await run(
          'task add --name Bad --time 09:00 $flags',
          full: true,
        );
        expect(result.content, startsWith('invalid_arguments:'), reason: flags);
      }
      expect(scheduler.tasks, isEmpty);
    });

    test(
      'rerun accepts only the user revision selected in the target chat',
      () async {
        final original = await question('chat');
        await chat.addMessage(
          conversationId: 'chat',
          role: 'user',
          content: 'Edited',
          groupId: original,
          version: 1,
          selectVersion: true,
        );
        final command =
            'add --name Again --time 12:00 --run-mode rerun --target-message $original';
        final rejected = await run('task $command', full: true);
        expect(data(rejected)['status'], 'error', reason: rejected.content);
        expect(scheduler.tasks, isEmpty);
        await chat.setSelectedVersion('chat', original, 0);
        await write(command);
        expect(task().messageId, original);
      },
    );

    test('rerun respects the inclusive fixed context start', () async {
      final before = await question('chat');
      final start = await question('chat');
      await chat.setConversationContextStart('chat', start);
      const command =
          'add --name Again --time 12:00 --run-mode rerun --target-message';
      final rejected = await run('task $command $before', full: true);
      expect(data(rejected)['status'], 'error', reason: rejected.content);
      expect(scheduler.tasks, isEmpty);
      await write('$command $start');
      expect(task().messageId, start);
    });

    test('rerun target deleted while waiting for approval is rejected', () async {
      final message = await question('chat');
      final pending = run(
        'task add --name Again --time 12:00 --run-mode rerun --target-message $message',
      );
      final request = await approvalFor(pending);
      expect(request.arguments['schedule'], contains(message));
      await chat.deleteMessage(message);
      approvals.approve(request.toolCallId, conversationId: 'chat');
      final failure = await pending;
      expect(failure.content, contains('--target-message'));
      expect(scheduler.tasks, isEmpty);
    });

    test(
      'edits recheck an active target but missing targets can still be disabled and removed',
      () async {
        final other = await chat.createConversation(assistantId: aid);
        final message = await question(other.id);
        await write(
          'add --name Again --time 08:00 --run-mode rerun --target-chat ${other.id} --target-message $message',
        );
        final pending = run('task set Again --time 09:00');
        final request = await approvalFor(pending);
        await chat.deleteMessage(message);
        approvals.approve(request.toolCallId, conversationId: 'chat');
        expect((await pending).content, contains('--target-message'));
        expect(task().timeLabel, '08:00');
        await write('disable Again');
        expect(task().enabled, isFalse);
        await write('remove Again');
        expect(scheduler.tasks, isEmpty);
      },
    );

    test(
      'task model changes are ordered against disabling the same model and rechecked after approval',
      () async {
        const id = 'SiliconFlow';
        final config = settings
            .getProviderConfig(id)
            .copyWith(enabled: true, models: ['writer', 'other']);
        await settings.setProviderConfig(id, config);
        const command =
            'task add --name Brief --time 08:00 --prompt Hello --model $id::writer';
        bool conflicts(String taskCommand, String change) {
          final reads = AppCommand.access(
            'kelivo $taskCommand',
            resolve: service.schedulingNames,
          );
          return AppCommand.access(
            'kelivo provider $change',
            resolve: service.schedulingNames,
          ).any((write) => reads.any(write.conflicts));
        }

        const disableModel = 'models disable $id --model writer';
        expect(conflicts(command, disableModel), isTrue);
        expect(conflicts(command, 'models disable $id --model other'), isFalse);
        expect(conflicts('task enable Brief', 'enable $id'), isTrue);
        expect(conflicts('task set Brief --time 10:00', disableModel), isTrue);
        expect(conflicts('task disable Brief', disableModel), isFalse);
        expect(conflicts('task set Brief --model ""', disableModel), isFalse);
        final pending = run(command);
        final request = await approvalFor(pending);
        await settings.setProviderConfig(
          id,
          config.copyWith(disabledModels: {'writer'}),
        );
        approvals.approve(request.toolCallId, conversationId: 'chat');
        expect((await pending).content, contains('enabled provider and model'));
        expect(scheduler.tasks, isEmpty);
        await settings.setProviderConfig(id, config);
        await write(
          'add --name Brief --time 08:00 --prompt Hello --model $id::writer --enabled false',
        );
        final enable = run('task enable Brief');
        final approval = await approvalFor(enable);
        await settings.setProviderConfig(
          id,
          config.copyWith(disabledModels: {'writer'}),
        );
        approvals.approve(approval.toolCallId, conversationId: 'chat');
        expect((await enable).content, contains('enabled provider and model'));
        expect(task().enabled, isFalse);
      },
    );
  });

  test(
    'current conversation context pages, failed requests and body redaction',
    () async {
      final temp = await Directory.systemTemp.createTemp('kelivo-control-logs');
      final old = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _Paths(temp.path);
      addTearDown(() async {
        PathProviderPlatform.instance = old;
        await temp.delete(recursive: true);
      });
      final logs = await Directory('${temp.path}/logs').create();
      await run(
        'provider add --name Logs --base-url https://example.test --api-key plain-very-secret-value',
      );
      final now = '2026-11-13 12:00:00.000';
      await File('${logs.path}/logs.txt').writeAsString(
        '[$now] [REQ 1] POST https://example.test/v1\n[$now] [REQ 1] body={"value":"plain-very-secret-value"}\n[$now] [RES 1] status=400\n[$now] [RES 1] done\n',
      );
      final list = await run(
        'log requests --failed --host example.test --last 1',
      );
      expect(list.content, contains('400'), reason: list.content);
      final id = RegExp(r'#(\d+)').firstMatch(list.content)!.group(1);
      final detail = await run('log request $id --part request');
      expect(detail.content, contains('[redacted]'));
      expect(detail.content, isNot(contains('plain-very-secret-value')));
      final archive = File('${logs.path}/logs_2026-11-12.txt');
      await archive.writeAsString(
        '[$now] [REQ 7] GET https://older.test/a\n[$now] [REQ 8] GET https://newer.test/b\n'
        '[$now] [RES 7] status=403\n[$now] [RES 8] status=418\n',
      );
      final firstPage = await run(
        'log requests --file logs_2026-11-12.txt --last 1',
      );
      expect(firstPage.content, contains('newer.test'));
      final cursor = RegExp(
        r'--before (\d+)',
      ).firstMatch(firstPage.content)!.group(1);
      final secondPage = await run(
        'log requests --file logs_2026-11-12.txt --last 1 --before $cursor',
      );
      expect(secondPage.content, contains('older.test'));
      expect(secondPage.content, contains('403'));
      expect(secondPage.content, contains('End of log.'));
      expect(
        data(await run('log requests --file ../logs.txt'))['status'],
        'error',
      );
      String snapshot(String owner, String body) => jsonEncode({
        'timestamp': now,
        'conversationId': owner,
        'model': 'm',
        'messages': [
          {
            'role': 'user',
            'segments': [
              {'source': 'chatHistory', 'text': body, 'tokens': 2},
            ],
          },
        ],
        'totalTokens': 2,
      });
      await File('${logs.path}/context_logs.txt').writeAsString(
        '${snapshot("chat", "own")}\n${snapshot("other", "private-other")}\n',
      );
      final overview = await run('log context --last 1');
      expect(overview.content, contains('chatHistory 2'));
      expect(overview.content, isNot(contains('private-other')));
      final detailCtx = await run(
        'log context --part chatHistory --at 2026-11-13T12:00:00.000',
      );
      expect(detailCtx.content, contains('own'));
      expect(detailCtx.content, isNot(contains('private-other')));
    },
  );

  test(
    'adding a model on the current provider can be undone from the original card',
    () async {
      final provider = await run(
        'provider add --name Current --base-url https://example.test',
      );
      final id = data(provider)['id'] as String;
      final withProvider = AppControlService(
        read: service.read,
        assistantId: aid,
        conversationId: 'chat',
        currentProvider: id,
      );
      final added = await withProvider.run({
        'command': 'kelivo provider models add Current --model abc',
      }, grant());
      expect(data(added)['status'], 'done');
      await undo(added);
    },
  );
  test('pending bulk change must fail when its book is deleted', () async {
    final book = await run('worldbook add --name Folio');
    await run(
      'worldbook entry add --book Folio --json -',
      input: '[{"name":"A"},{"name":"B"}]',
    );
    final pending = run(
      'worldbook entry set --book Folio --json -',
      input: '[{"target":"A","content":"1"},{"target":"B","content":"2"}]',
    );
    await pumpEventQueue();
    final approval = approvals.pendingRequests.single;
    await books.deleteBook(data(book)['id']);
    approvals.approve(approval.toolCallId, conversationId: 'chat');
    final updated = await pending;
    expect(data(updated)['status'], 'error', reason: updated.content);
  });
  test(
    'undo an added global instruction must protect other assistants that have bound it',
    () async {
      final i = await run('injection add --name Shared --content Hello');
      final id = data(i)['id'] as String;
      final peer = await assistants.addAssistant(name: 'Peer');
      final provider = service.read<InstructionInjectionProvider>();
      await provider.setActiveIds([id], assistantId: peer);
      expect(provider.isActive(id, assistantId: peer), true);
      await expectLater(undo(i), throwsA(isA<ControlError>()));
    },
  );

  test(
    'dependent assistant model assignment waits for a model addition',
    () async {
      final p = await run(
        'provider add --name Relay --base-url https://example.test',
      );
      final id = data(p)['id'] as String;
      final token = ToolCallCancellation(
        isCancelled: () => false,
        cancelled: Completer<void>().future,
        declarations: RequestToolDeclarations(
          appControlTargets: service.schedulingNames,
        ),
      );
      await token.runStream(() async* {
        final round = ClientToolRound(
          (_, args, {toolCallId}) async => service.run(args, grant()),
        );
        round.add(
          emitToolCall(
            id: 'model',
            name: 'kelivo',
            arguments: {
              'command': 'kelivo provider models add Relay --model fresh',
            },
          ),
        );
        round.add(
          emitToolCall(
            id: 'assistant',
            name: 'kelivo',
            arguments: {
              'command': 'kelivo assistant set $aid --model $id::fresh',
            },
          ),
        );
        for (final r in await round.finish().toList()) {
          expect(
            r.metadata!['appControl']['status'],
            'done',
            reason: r.content,
          );
        }
        round.close();
        yield true;
      }).drain<void>();
    },
  );
  test(
    'removing an unrelated search service retains the selected service',
    () async {
      await settings.setSearchServices([
        defaultSearchService('bing_local', 'A'),
        defaultSearchService('duckduckgo', 'B'),
        defaultSearchService('tavily', 'C'),
      ]);
      await settings.setSearchServiceSelected(1);
      final removed = await run('search remove A', full: true);
      expect(data(removed)['status'], 'done', reason: removed.content);
      expect(settings.searchServices[settings.searchServiceSelected].id, 'B');
    },
  );

  test(
    'a new selection in another chat protects the object during approval and undo',
    () async {
      final root = await Directory.systemTemp.createTemp('kelivo-review-refs');
      final previous = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _Paths(root.path);
      final chat = ChatService(
        existingRepository: ChatDatabaseRepository(harness.database),
      );
      late final AssistantProvider owner;
      addTearDown(() async {
        await chat.close();
        owner.dispose();
        PathProviderPlatform.instance = previous;
        await root.delete(recursive: true);
      });
      await chat.init();
      owner = AssistantProvider(
        preferences: harness.preferences,
        chatService: chat,
      );
      await owner.loaded;
      final serviceWithChats = AppControlService(
        read: <T>() => T == AssistantProvider ? owner as T : service.read<T>(),
        assistantId: aid,
        conversationId: 'chat',
      );
      Future<ClientToolResult> local(String cmd) =>
          serviceWithChats.run({'command': 'kelivo $cmd'}, grant());
      final p = await local(
        'provider add --name Relay --base-url https://example.test',
      );
      final id = data(p)['id'];
      final use = (await chat.createConversation(title: 'other')).id;
      final peer = (await chat.createConversation(
        title: 'wrong-same-model',
      )).id;
      final added = await local('provider models add Relay --model model');
      await chat.setConversationModel(
        peer,
        providerKey: 'unrelated',
        modelId: 'model',
      );
      expect(
        await chat.conversationIdsUsingModel(providerKey: id, modelId: 'model'),
        isEmpty,
      );
      final removing = local('provider models remove Relay --model model');
      for (var i = 0; i < 300 && !approvals.hasPending; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 3));
      }
      final approval = approvals.pendingRequests.single;
      await chat.setConversationModel(use, providerKey: id, modelId: 'model');
      approvals.approve(approval.toolCallId, conversationId: 'chat');
      expect((await removing).content, contains('target_changed'));
      expect(
        await chat.conversationIdsUsingModel(providerKey: id, modelId: 'model'),
        {use},
      );
      await expectLater(
        serviceWithChats.undo(data(added)['undo']),
        throwsA(isA<ControlError>()),
      );
      expect(settings.getProviderConfig(id).models, contains('model'));
    },
  );

  test('native Gemini checkpoint retains signature with redacted inputs', () {
    const fake = 'review-test-placeholder-value';
    final event = SseEvent(
      data: jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'thoughtSignature': 'signature-test',
                  'functionCall': {
                    'name': 'kelivo',
                    'id': 'k',
                    'args': {
                      'command': 'kelivo provider set Relay --api-key -',
                      'input': fake,
                    },
                  },
                },
              ],
            },
          },
        ],
      }),
    );
    final decoder = GoogleStreamDecoder(persistThoughtSigs: true);
    final handler = StreamChunkHandler();
    for (final c in decoder.accept(event).chunks) {
      handler.handle(c);
    }
    expect(decoder.functionCalls.single.args['input'], fake);
    final snapshot = handler.parts.single.encodePayload();
    expect(snapshot, contains('signature-test'));
    expect(snapshot.contains(fake), false);
  });
  test(
    'changing workspaces dismisses only a pending export approval',
    () async {
      final temp = await Directory.systemTemp.createTemp(
        'kelivo-control-files',
      );
      addTearDown(() => temp.delete(recursive: true));
      final root = await Directory('${temp.path}/root').create();
      final paths = WorkspacePaths.native(
        workspaceHostRoot: root.path,
        sessionHostDir: '${temp.path}/session',
        skillsHostDir: '${temp.path}/skills',
      );
      final now = DateTime.now();
      final ctx = WorkspaceToolContext(
        workspace: Workspace(
          id: 'w',
          name: 'Test',
          kind: WorkspaceKind.managed,
          createdAt: now,
          updatedAt: now,
        ),
        binding: const WorkspaceBinding(workspaceId: 'w'),
        paths: paths,
        sessionDir: temp,
        outputsDir: temp,
        conversationId: 'chat',
        assistantId: aid,
      );
      final active = ValueNotifier<String>('w');
      final scoped = AppControlService(
        read: service.read,
        assistantId: aid,
        conversationId: 'chat',
        workspace: ctx,
        fileToolEnabled: (_) => true,
      );
      await run('worldbook add --name Folio');
      final f = File('${root.path}/existing.json');
      await f.writeAsString('original');
      final perm = ToolCallPermission(
        toolName: 'kelivo',
        toolCallId: 'over',
        conversationId: 'chat',
        assistantId: aid,
        approvals: approvals,
        stateChanges: active,
        readState: () => ToolPermissionState(
          assistantId: aid,
          mode: ToolPermissionMode.requestApproval,
          workspaceId: active.value,
        ),
      );
      final pending = scoped.run({
        'command': 'kelivo worldbook export Folio --file existing.json',
      }, perm);
      for (var t = 0; t < 300 && !approvals.hasPending; t++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(approvals.hasPending, true);
      active.value = 'elsewhere';
      expect(
        (await pending.timeout(const Duration(seconds: 2))).content,
        contains('context_changed'),
      );
      expect(approvals.hasPending, false);
      expect(await f.readAsString(), 'original');
    },
  );

  test('world book fields are explicitly covered by the command schema', () {
    final covered = entryFields.entries
        .map((e) => e.value.key ?? e.key)
        .toSet();
    expect(const WorldBookEntry(id: 'entry').toJson().keys.toSet(), {
      ...covered,
      'id',
    });
    expect(const WorldBook(id: 'book').toJson().keys.toSet(), {
      ...bookFields.keys,
      'id',
      'entries',
    });
  });
}
