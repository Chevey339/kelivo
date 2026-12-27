import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/chat_input_data.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/conversation_tool_permissions.dart';
import 'package:Kelivo/core/services/api/tool_call_cancellation.dart';
import 'package:Kelivo/core/services/api/providers/openai/responses_api.dart'
    show toResponsesToolsFormat;
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/subagent/delegation.dart';
import 'package:Kelivo/core/services/subagent/subagent_runtime.dart';
import 'package:Kelivo/core/services/subagent/subagent_title_preview.dart';
import 'package:Kelivo/utils/mcp_structured_image.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/business_test_harness.dart';

class _Chat extends Fake implements ChatService {
  final conversations = <String, Conversation>{};
  final messages = <String, List<ChatMessage>>{};
  final write = Completer<void>();
  @override
  bool isTemporaryConversation(String? id) => messages.containsKey(id);
  @override
  List<ChatMessage> getMessages(String conversationId) =>
      messages[conversationId]!;
  @override
  Conversation? getConversation(String id) => conversations[id];
  @override
  Future<void> createSubtasks(
    String parent,
    String message,
    List<Conversation> children,
  ) async {
    await write.future;
    for (final c in children) {
      conversations[c.id] = c;
    }
  }

  @override
  List<Conversation> subtasksFor(
    String parentId, {
    String? messageId,
    String? callId,
  }) => [
    for (final c in conversations.values)
      if (c.subagent?['parent'] == parentId)
        if (c.forSubagentCall(messageId, callId) case final child?) child,
  ];
  @override
  Future<void> updateConversationExtras(
    String id,
    Map<String, dynamic> Function(Map<String, dynamic>) update, {
    Conversation? expectedOwner,
  }) async {
    final c = conversations[id]!;
    conversations[id] = c.copyWith(extras: update(Map.of(c.extras)));
  }
}

void main() {
  const parentAssistant = Assistant(
    id: 'a',
    name: 'Parent',
    delegationEnabled: true,
  );
  const model = (providerKey: 'p', modelId: 'm');
  final parent = Conversation(id: 'root', title: 'Root', assistantId: 'a');
  Map<String, dynamic> args(List<String> names, {bool background = false}) => {
    'tasks': [
      for (final name in names)
        {'agent': 'general', 'title': name, 'prompt': name},
    ],
    'background': background,
  };

  test(
    'a limited task resumes once under its owner and replays either call without rerunning',
    () async {
      final chat = _Chat()..write.complete();
      chat.conversations[parent.id] = parent;
      final sent = <String>[];
      final reports = <String>[];
      final occupying = Completer<void>();
      final release = Completer<void>();
      final runtime = SubagentRuntime(
        chat: chat,
        concurrency: () => 1,
        maxRequests: () => 1,
        assistants: () => [parentAssistant],
        modelFor: (_) => model,
        send: (job, input) async {
          if (input.text == 'occupy') {
            occupying.complete();
            await release.future;
            return ChatMessage(
              role: 'assistant',
              conversationId: job.child.id,
              content: 'done',
            );
          }
          sent.add(job.child.id);
          job.beforeRequest();
          job.budget.recordResult('read_file', {
            'path': 'src/${sent.length}.dart',
          });
          expect(job.beforeRequest, throwsStateError);
          final reply = ChatMessage(
            role: 'assistant',
            conversationId: job.child.id,
            totalTokens: 10,
            parts: [
              const ReasoningPart('private thoughts'),
              TextPart(input.text),
              const ToolCallPart(
                '{"name":"read_file","content":"private file body"}',
              ),
              const AssistantRoundEndPart(),
            ],
          );
          (chat.messages[job.child.id] ??= []).add(reply);
          return reply;
        },
        cancel: (_) async {},
        deliver: (_, message, call, report) async {
          expect(message, 'm2');
          expect(call, 'next');
          reports.add(report);
          return true;
        },
      );
      Future<ClientToolResult> run(
        String call, {
        String? resume,
        Conversation? owner,
        bool scheduled = false,
        SubagentModel? route,
        String? prompt,
      }) => runtime.delegate(
        parent: owner ?? parent,
        message: call == 'occupy'
            ? 'separate'
            : resume == null
            ? 'm'
            : 'm2',
        call: call,
        assistant: parentAssistant,
        model: route ?? model,
        unattended: scheduled,
        arguments: {
          'tasks': [
            {
              'agent': 'general',
              'title': 'Review',
              'prompt': prompt ?? call,
              'resume': ?resume,
            },
          ],
        },
      );
      final first = await run('first');
      final result = (jsonDecode(first.content) as List).single;
      final handle = result['agentId'] as String;
      final id = sent.single;
      expect(result['partial'], isTrue);
      expect(result['canResume'], isTrue);
      expect(result['conclusion'], contains('src/1.dart'));
      expect(first.content, isNot(contains('private')));
      await expectLater(
        run(
          'wrong-parent',
          resume: handle,
          owner: Conversation(title: 'Other', assistantId: 'a'),
        ),
        throwsFormatException,
      );
      await expectLater(
        run('scheduled', resume: handle, scheduled: true),
        throwsFormatException,
      );
      await expectLater(
        run(
          'other-route',
          resume: handle,
          route: (providerKey: 'other', modelId: 'm'),
        ),
        throwsFormatException,
      );
      final second = run('next', resume: handle);
      final duplicate = run('next', resume: handle);
      await expectLater(
        run('concurrent', resume: handle),
        throwsFormatException,
      );
      final continued = await second;
      expect((await duplicate).content, continued.content);
      expect(
        (jsonDecode(continued.content) as List).single['canResume'],
        isFalse,
      );
      expect(continued.content, contains('src/2.dart'));
      await expectLater(run('third', resume: handle), throwsFormatException);
      expect((await run('first')).content, first.content);
      expect((await run('next', resume: handle)).content, continued.content);
      await expectLater(
        run('next', resume: handle, prompt: 'different'),
        throwsFormatException,
      );
      expect(sent, [id, id]);
      expect(chat.subtasksFor(parent.id), hasLength(1));
      final child = chat.getConversation(id)!;
      final occupied = run('occupy');
      await occupying.future;
      runtime.followUp(
        child,
        const ChatInputData(text: 'cancel before dispatch'),
      );
      final queued = runtime.job(id)!;
      expect(queued.status, SubagentStatus.queued);
      expect(runtime.hasWorkFor({parent.id}), isTrue);
      expect(runtime.hasWorkFor({'unrelated'}), isFalse);
      runtime.stop(id);
      await queued.done.future;
      expect((await run('next', resume: handle)).content, continued.content);
      release.complete();
      await occupied;
      expect(child.subagent!['tokens'], 20);
      for (final m in ['m', 'm2']) {
        final view = chat.subtasksFor(parent.id, messageId: m).single;
        expect(view.subagent!['tokens'], 10);
        expect(chat.subtasksFor(parent.id, messageId: m).single, same(view));
      }
      expect(
        runtime.followUp(
          child,
          const ChatInputData(text: 'Finish'),
          reportBack: true,
        ),
        isTrue,
      );
      expect(
        runtime.followUp(
          child,
          const ChatInputData(text: 'Finish'),
          reportBack: true,
        ),
        isFalse,
      );
      await runtime.job(id)!.done.future;
      expect(reports.single, contains('Finish'));
      expect(
        runtime.followUp(child, const ChatInputData(text: 'Private question')),
        isTrue,
      );
      await runtime.job(id)!.done.future;
      expect(reports, hasLength(1));
      expect((await run('first')).content, first.content);
      expect((await run('next', resume: handle)).content, continued.content);
      expect(sent, [id, id, id, id]);
    },
  );

  for (final duringClaim in [true, false]) {
    test(
      'removing the original delegation stops a later background continuation (claim=$duringClaim)',
      () async {
        final chat = _Chat()..write.complete();
        chat.conversations[parent.id] = parent;
        final started = Completer<void>();
        final release = Completer<void>();
        final delivered = <String>[];
        final runtime = SubagentRuntime(
          chat: chat,
          concurrency: () => 1,
          maxRequests: () => 1,
          assistants: () => [parentAssistant],
          modelFor: (_) => model,
          send: (job, input) async {
            if (input.text == 'original') {
              job.beforeRequest();
              expect(job.beforeRequest, throwsStateError);
            } else {
              job.messageId = 'active';
              started.complete();
              await release.future;
            }
            return ChatMessage(
              role: 'assistant',
              conversationId: job.child.id,
              content: input.text,
            );
          },
          cancel: (_) async => release.complete(),
          deliver: (_, _, _, report) async {
            delivered.add(report);
            return true;
          },
        );
        await runtime.delegate(
          parent: parent,
          message: 'm1',
          parentGroup: 'g1',
          call: 'c1',
          assistant: parentAssistant,
          model: model,
          arguments: args(['original']),
        );
        final child = chat.subtasksFor(parent.id).single;
        final resumed = runtime.delegate(
          parent: parent,
          message: 'm2',
          parentGroup: 'g2',
          call: 'c2',
          assistant: parentAssistant,
          model: model,
          arguments: {
            'background': true,
            'tasks': [
              {
                'agent': 'general',
                'title': 'Review',
                'prompt': 'remaining',
                'resume': child.subagent!['agentId'],
              },
            ],
          },
        );
        if (!duringClaim) await started.future;
        await runtime.removing(
          parent.id,
          messages: duringClaim ? {'m1'} : null,
          group: duringClaim ? null : 'g1',
        );
        await resumed;
        expect(started.isCompleted, !duringClaim);
        expect(runtime.hasWork, isFalse);
        expect(delivered, isEmpty);
        expect(
          runtime.status(chat.getConversation(child.id)!),
          SubagentStatus.stopped,
        );
      },
    );
  }

  test('resume rejects ambiguous tasks, invalid IDs and model changes', () {
    final roster = Delegation.roster(parentAssistant, const []);
    final task = {
      'agent': 'general',
      'title': 'Task',
      'prompt': 'Continue',
      'resume': 'id',
    };
    for (final tasks in [
      [task, task],
      [
        {...task, 'resume': ' '},
      ],
      [
        {...task, 'resume': null},
      ],
      [
        {...task, 'model': 'Writer'},
      ],
    ]) {
      expect(
        () => Delegation.parse({'tasks': tasks}, roster, models: ['Writer']),
        throwsFormatException,
      );
    }
  });

  test(
    'continuation cannot retain revoked parent tools or workspace access',
    () {
      final owner = parentAssistant.copyWith(
        allowConversationMcp: true,
        mcpServerIds: ['server'],
      );
      final child = parent.copyWith(
        extras: {
          'subagent': {'agent': 'general'},
        },
      );
      expect(
        SubagentRuntime.matchesParentContext(child, parent, owner),
        isTrue,
      );
      for (final changed in [
        parent.copyWith(extras: {'mcp.override': true}, mcpServerIds: []),
        parent.copyWith(
          extras: {
            'skills.ids': ['other'],
          },
        ),
        parent.copyWith(extras: {'workspace.id': 'other'}),
      ]) {
        expect(
          SubagentRuntime.matchesParentContext(child, changed, owner),
          isFalse,
        );
      }
    },
  );

  test('general defaults on and stays disabled after saving the assistant', () {
    final existing = Assistant.fromJson(
      parentAssistant.toJson()..remove('generalSubagentEnabled'),
    );
    expect(existing.generalSubagentEnabled, isTrue);
    final disabled = existing.copyWith(
      generalSubagentEnabled: false,
      delegateAssistantIds: ['s'],
    );
    final restored = Assistant.fromJson(disabled.toJson());
    expect(restored.generalSubagentEnabled, isFalse);
    const specialist = Assistant(
      id: 's',
      name: 'general',
      availableAsSubagent: true,
    );
    final roster = Delegation.roster(restored, [restored, specialist]);
    expect(roster.keys, ['s']);
    expect(
      () => Delegation.parse(args(['Hidden']), roster),
      throwsFormatException,
    );
  });

  test(
    'only selected chat models are offered, independently of favorites',
    () async {
      final preferences = createBusinessTestPreferences();
      final settings = SettingsProvider(preferences);
      await settings.loaded;
      addTearDown(settings.dispose);

      await settings.setProviderConfig(
        'a',
        ProviderConfig.defaultsFor('a').copyWith(
          enabled: true,
          name: 'North',
          models: [
            'disabled',
            'image',
            'video',
            'embedding',
            'alias::one',
            'alias2',
            'slow',
          ],
          disabledModels: {'disabled'},
          modelOverrides: const {
            'image': {'type': 'image'},
            'video': {'type': 'video'},
            'embedding': {'type': 'embedding'},
            'alias::one': {'name': 'Writer', 'abilities': []},
            'alias2': {'name': 'Writer'},
          },
        ),
      );
      await settings.setProviderConfig(
        'b',
        ProviderConfig.defaultsFor(
          'b',
        ).copyWith(enabled: true, name: 'South', models: ['Writer']),
      );
      await settings.setProviderConfig(
        'off',
        ProviderConfig.defaultsFor(
          'off',
        ).copyWith(enabled: false, models: ['Hidden']),
      );
      await settings.togglePinModel('a', 'slow');
      expect(Delegation.modelChoices(settings), isEmpty);
      await settings.setSubagentModels([
        for (final id in ['disabled', 'image', 'video', 'embedding', 'missing'])
          (providerKey: 'a', modelId: id),
        (providerKey: 'off', modelId: 'Hidden'),
        (providerKey: 'missing', modelId: 'Writer'),
        (providerKey: 'b', modelId: 'Writer'),
        (providerKey: 'a', modelId: 'alias::one'),
        (providerKey: 'a', modelId: 'alias2'),
        (providerKey: 'a', modelId: 'alias2'),
      ]);
      final choices = Delegation.modelChoices(settings);
      expect(choices.keys, [
        'Writer (South)',
        'Writer (North)',
        'Writer (North) #2',
      ]);
      expect(choices['Writer (North)'], (
        providerKey: 'a',
        modelId: 'alias::one',
      ));
      expect(choices['Writer (South)'], (providerKey: 'b', modelId: 'Writer'));
      expect(settings.pinnedModels, {'a::slow'});
      await settings.togglePinModel('b', 'Writer');
      await settings.reorderPinnedModels(['b::Writer', 'a::slow']);
      final reloaded = SettingsProvider(preferences);
      addTearDown(reloaded.dispose);
      await reloaded.loaded;
      expect(Delegation.modelChoices(reloaded), choices);
      await reloaded.setSubagentModels([
        (providerKey: 'a', modelId: 'alias::one'),
      ]);
      expect(Delegation.modelChoices(reloaded), {
        'Writer': (providerKey: 'a', modelId: 'alias::one'),
      });
      const other = (providerKey: 'a::alias', modelId: 'one');
      await reloaded.setProviderConfig(
        other.providerKey,
        ProviderConfig.defaultsFor(
          other.providerKey,
        ).copyWith(enabled: true, models: [other.modelId]),
      );
      await reloaded.setSubagentModels([other]);
      final restored = SettingsProvider(preferences);
      addTearDown(restored.dispose);
      await restored.loaded;
      expect(Delegation.modelChoices(restored).values.single, other);
      await reloaded.setSubagentModels([]);
      expect(Delegation.modelChoices(reloaded), isEmpty);
      expect(reloaded.pinnedModels, {'b::Writer', 'a::slow'});
    },
  );

  test(
    'the model enum is optional, absent without candidates, and checked before dispatch',
    () {
      final roster = Delegation.roster(parentAssistant, const []);
      Map taskSchema(List<String> names) {
        final tool = Delegation.definition(roster.keys, models: names);
        final wire = toResponsesToolsFormat([tool]).single;
        if (names.isNotEmpty) expect(wire['strict'], isFalse);
        final parameters = wire['parameters'];
        expect(parameters['properties'], isNot(contains('model')));
        return parameters['properties']['tasks']['items'] as Map;
      }

      expect(taskSchema([])['properties'], isNot(contains('model')));
      expect(
        () => Delegation.parse({
          'tasks': [
            {
              'agent': 'general',
              'title': 'Check',
              'prompt': 'Review',
              'model': 'A',
            },
          ],
        }, roster),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('Omit model'),
          ),
        ),
      );
      final schema = taskSchema(['A', 'B']);
      expect(schema['properties']['model']['enum'], ['A', 'B']);
      expect(schema['required'], isNot(contains('model')));
      for (final invalid in ['unknown', 'a', null, '', 1]) {
        final input = {
          'tasks': [
            {
              'agent': 'general',
              'title': 'Check',
              'prompt': 'Review',
              'model': invalid,
            },
          ],
        };
        expect(
          () => Delegation.parse(input, roster, models: const ['A', 'B']),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'choices',
              contains('["A","B"]'),
            ),
          ),
        );
      }
    },
  );

  test(
    'each task keeps its own model, assistant, and original route for follow-ups',
    () async {
      const specialist = Assistant(
        id: 's',
        name: 'Reviewer',
        availableAsSubagent: true,
      );
      final owner = parentAssistant.copyWith(delegateAssistantIds: ['s']);
      const defaultSpecialist = (
        providerKey: 'p',
        modelId: 'default-specialist',
      );
      const first = (providerKey: 'p1', modelId: 'chat');
      const second = (providerKey: 'p2', modelId: 'chat');
      final models = {'First': first, 'Second': second};
      final offered = Map.of(models);
      var lookups = 0;
      final chat = _Chat()..write.complete();
      chat.conversations[parent.id] = parent;
      final sent = <Conversation>[];
      final runtime = SubagentRuntime(
        chat: chat,
        concurrency: () => 2,
        maxRequests: () => 40,
        assistants: () => [owner, specialist],
        modelChoices: () {
          lookups++;
          return models;
        },
        modelFor: (_) => defaultSpecialist,
        cancel: (_) async {},
        deliver: (_, _, _, _) async => true,
        send: (job, input) async {
          sent.add(job.child);
          final reply = ChatMessage(
            role: 'assistant',
            conversationId: job.child.id,
            content: 'Done',
          );
          (chat.messages[job.child.id] ??= []).add(reply);
          return reply;
        },
      );
      final tasks = [
        for (final (agent, choice) in [
          ('general', 'First'),
          ('Reviewer', 'Second'),
          ('general', null),
          ('Reviewer', null),
        ])
          <String, dynamic>{
            'agent': agent,
            'title': 'Check',
            'prompt': 'Review',
            'model': ?choice,
          },
      ];
      Future<ClientToolResult> assign(
        String call,
        List<Map<String, dynamic>> tasks,
      ) {
        return runtime.delegate(
          parent: parent,
          message: 'm',
          call: call,
          assistant: owner,
          model: model,
          arguments: {'tasks': tasks},
          offeredModels: offered,
        );
      }

      await expectLater(
        assign('invalid', [
          tasks.first,
          {...tasks.last, 'model': 'Other'},
        ]),
        throwsFormatException,
      );
      expect(chat.subtasksFor(parent.id), isEmpty);
      final pending = assign('batch', tasks);
      models.clear();
      final pair = await Future.wait([pending, assign('batch', tasks)]);
      final result = pair.first;
      expect(pair.last.content, result.content);
      final replay = await assign('batch', tasks);
      await expectLater(assign('new', tasks), throwsFormatException);
      models.addAll(offered);
      expect(sent, hasLength(4));
      expect(replay.content, result.content);
      final reports = jsonDecode(result.content) as List;
      expect(reports.map((r) => r['model']), ['First', 'Second', null, null]);
      expect(reports.last, isNot(contains('model')));
      for (final response in [result, replay]) {
        final rows = response.metadata!['subagents'] as List;
        expect(rows.map((row) => row['selectedModel']), [
          'First',
          'Second',
          null,
          null,
        ]);
      }
      final children = chat.subtasksFor(parent.id, callId: 'batch');
      expect(children.map((c) => c.assistantId), ['a', 's', 'a', 's']);
      expect(
        children.map(
          (c) => (providerKey: c.chatModelProvider, modelId: c.chatModelId),
        ),
        [first, second, model, defaultSpecialist],
      );
      expect(children.map((c) => c.subagent?['selectedModel']), [
        'First',
        'Second',
        null,
        null,
      ]);
      await expectLater(
        assign('batch', [
          {...tasks.first, 'model': 'Second'},
          ...tasks.skip(1),
        ]),
        throwsFormatException,
      );
      final beforePlain = lookups;
      await assign('plain', [tasks[2]]);
      expect(lookups, beforePlain);
      final expected = sha256
          .convert(utf8.encode('[false,["general","Check","Review"]]'))
          .toString();
      expect(
        chat
            .subtasksFor(parent.id, callId: 'plain')
            .single
            .subagent!['signature'],
        expected,
      );
      models['First'] = second;
      await expectLater(
        assign('reassigned', [tasks.first]),
        throwsFormatException,
      );
      expect(chat.subtasksFor(parent.id, callId: 'reassigned'), isEmpty);
      models.clear();
      expect(
        runtime.followUp(
          children.first,
          const ChatInputData(text: 'Another pass'),
        ),
        isTrue,
      );
      await runtime.job(children.first.id)!.done.future;
      expect(sent.last.chatModelProvider, first.providerKey);
      expect(sent.last.chatModelId, first.modelId);
    },
  );

  test(
    'parent preview and final report use visible text after a long inline reasoning block',
    () {
      final job = SubagentJob(parent, const ChatInputData(text: 'A task'), 3);
      job.noteReply('<thi');
      job.noteReply('nk>');
      job.noteReply('hidden ' * 4096);
      expect(job.thinking, isTrue);
      expect(job.replyPreview, isEmpty);
      job.noteReply('</thi');
      job.noteReply('nk>Public result');
      expect(job.replyPreview, 'Public result');
      expect(
        Delegation.conclusion(
          ChatMessage(
            role: 'assistant',
            conversationId: parent.id,
            content: '<think>hidden</think>Public result',
          ),
        ),
        'Public result',
      );
      final withTool = ChatMessage(
        role: 'assistant',
        conversationId: parent.id,
        parts: const [
          TextPart('Initial note'),
          ToolCallPart('{}'),
          TextPart('<think>hidden</think>Final report'),
        ],
      );
      expect(Delegation.conclusion(withTool), 'Final report');
      job.dispose();
    },
  );

  test(
    'the latest tool stays visible between model rounds and parallel calls retain their own titles',
    () async {
      final chat = _Chat()..write.complete();
      final firstDone = Completer<void>();
      final secondDone = Completer<void>();
      final waitingOnModel = Completer<void>();
      final allowConclusion = Completer<void>();
      final observed = Completer<SubagentJob>();
      late final SubagentRuntime runtime;
      runtime = SubagentRuntime(
        chat: chat,
        concurrency: () => 1,
        maxRequests: () => 4,
        assistants: () => [parentAssistant],
        modelFor: (_) => model,
        deliver: (_, _, _, _) async => true,
        cancel: (_) async {},
        send: (job, input) async {
          job.noteThinking();
          expect(job.thinking, isTrue);
          job.noteReply('Looking at the notes.');
          expect(job.replyPreview, 'Looking at the notes.');
          final first = runtime.runTool(
            job,
            'shell',
            () => firstDone.future,
            arguments: const {'description': 'Check the workspace'},
          );
          final second = runtime.runTool(
            job,
            'write_file',
            () => secondDone.future,
            arguments: const {
              'path': '/chat/outputs/note.txt',
              'content': 'private file body',
            },
          );
          observed.complete(job);
          await Future.wait([first, second]);
          waitingOnModel.complete();
          await allowConclusion.future;
          return ChatMessage(
            role: 'assistant',
            conversationId: job.child.id,
            content: 'Done.',
          );
        },
      );
      final result = runtime.delegate(
        parent: parent,
        message: 'owner',
        call: 'tools',
        assistant: parentAssistant,
        model: model,
        arguments: args(['review']),
      );
      final job = await observed.future;
      expect(job.child.fileSessionId, parent.id);
      expect(job.displayedTool!.arguments, {'path': '/chat/outputs/note.txt'});
      secondDone.complete();
      await Future<void>.delayed(Duration.zero);
      expect(
        job.displayedTool!.arguments['description'],
        'Check the workspace',
      );
      firstDone.complete();
      await waitingOnModel.future;
      job.noteThinking();
      job.noteReply('The');
      expect(
        job.displayedTool!.arguments['description'],
        'Check the workspace',
      );
      job.noteReply(' verification is complete and the file is ready.');
      expect(job.displayedTool, isNull);
      expect(job.replyPreview, startsWith('The verification'));
      allowConclusion.complete();
      await result;
    },
  );

  test(
    'recordings stay with the right subtask when a queued or running job gets more instructions',
    () async {
      final chat = _Chat()..write.complete();
      final active = Conversation(
        id: 'active',
        title: 'Active',
        extras: const {
          'subagent': {'parent': 'root'},
        },
      );
      final queued = Conversation(
        id: 'queued',
        title: 'Queued',
        extras: const {
          'subagent': {'parent': 'root'},
        },
      );
      chat.conversations.addAll({active.id: active, queued.id: queued});
      final started = Completer<void>();
      final release = Completer<void>();
      final deliveries = <(String, ChatInputData)>[];
      final runtime = SubagentRuntime(
        chat: chat,
        concurrency: () => 1,
        maxRequests: () => 8,
        assistants: () => [parentAssistant],
        modelFor: (_) => model,
        deliver: (_, _, _, _) async => true,
        cancel: (_) async {},
        send: (job, input) async {
          deliveries.add((job.child.id, input));
          if (input.text == 'original') {
            started.complete();
            await release.future;
          }
          return ChatMessage(
            role: 'assistant',
            conversationId: job.child.id,
            content: 'Done',
          );
        },
      );
      const clip = DocumentAttachment(
        path: 'voice.wav',
        fileName: 'voice.wav',
        mime: 'audio/wav',
      );
      expect(
        runtime.followUp(active, const ChatInputData(text: 'original')),
        isTrue,
      );
      await started.future;
      expect(
        runtime.followUp(queued, const ChatInputData(text: 'queued text')),
        isTrue,
      );
      expect(
        runtime.followUp(
          queued,
          const ChatInputData(text: '', documents: [clip]),
        ),
        isTrue,
      );
      expect(
        runtime.followUp(
          active,
          const ChatInputData(text: '', documents: [clip]),
        ),
        isTrue,
      );
      expect(
        runtime.followUp(active, const ChatInputData(text: 'listen to this')),
        isTrue,
      );
      final done = Future.wait([
        runtime.job(active.id)!.done.future,
        runtime.job(queued.id)!.done.future,
      ]);
      release.complete();
      await done.timeout(const Duration(seconds: 3));
      final followUp = deliveries.where((d) => d.$1 == active.id).last.$2;
      final waiting = deliveries.where((d) => d.$1 == queued.id).single.$2;
      expect(followUp.text, 'listen to this');
      expect(followUp.documents, [clip]);
      expect(waiting.text, 'queued text');
      expect(waiting.documents, [clip]);
    },
  );

  test(
    'approval releases the only slot and reacquires it before executing; queued stop never sends',
    () async {
      final chat = _Chat()..write.complete();
      chat.conversations['root'] = parent;
      final approvals = ToolApprovalService();
      final secondStarted = Completer<void>(), finishSecond = Completer<void>();
      final events = <String>[];
      late SubagentRuntime runtime;
      runtime = SubagentRuntime(
        chat: chat,
        concurrency: () => 1,
        maxRequests: () => 40,
        assistants: () => [parentAssistant],
        modelFor: (_) => model,
        cancel: (_) async {},
        deliver: (_, _, _, _) async => true,
        send: (j, input) async {
          final text = input.text;
          events.add(text);
          if (text == 'approval') {
            await runtime.runTool(j, 'local', () async {
              final permission = ToolCallPermission(
                toolName: 'local',
                toolCallId: 'call',
                conversationId: j.child.id,
                assistantId: j.child.assistantId,
                approvals: approvals,
                readState: () =>
                    ConversationToolPermissions.forChat(chat).read(j.child.id),
              );
              await permission.authorize(
                needed: true,
                arguments: {'action': 'example'},
              );
              events.add('executed');
            });
          } else if (text == 'sibling') {
            secondStarted.complete();
            await finishSecond.future;
          }
          return ChatMessage(
            role: 'assistant',
            conversationId: j.child.id,
            content: text,
          );
        },
      );
      final result = runtime.delegate(
        parent: parent,
        message: 'm',
        call: 'c',
        assistant: parentAssistant,
        model: model,
        arguments: args(['approval', 'sibling', 'queued']),
      );
      await secondStarted.future.timeout(const Duration(seconds: 2));
      runtime.stop(chat.subtasksFor('root').last.id);
      final pending = approvals.pendingRequests.single;
      expect(pending.conversationId, chat.subtasksFor('root').first.id);
      approvals.approve('call', conversationId: 'root');
      expect(approvals.pendingRequests.single, pending);
      approvals.approve('call', conversationId: pending.conversationId);
      await Future<void>.delayed(Duration.zero);
      expect(events, ['approval', 'sibling']);
      finishSecond.complete();
      final rows = jsonDecode((await result).content) as List;
      expect(events, ['approval', 'sibling', 'executed']);
      expect(rows.map((r) => r['status']), [
        'completed',
        'completed',
        'stopped',
      ]);
    },
  );

  test(
    'a late approval for an ended job cannot consume the next execution slot',
    () async {
      final chat = _Chat()..write.complete();
      chat.conversations['root'] = parent;
      final decision = Completer<bool>();
      final endFirst = Completer<void>();
      final startSecond = Completer<void>();
      final endSecond = Completer<void>();
      final starts = <String>[];
      late Future<void> lateApproval;
      late SubagentRuntime runtime;
      runtime = SubagentRuntime(
        chat: chat,
        concurrency: () => 1,
        maxRequests: () => 10,
        assistants: () => [parentAssistant],
        modelFor: (_) => model,
        cancel: (_) async {},
        deliver: (_, _, _, _) async => true,
        send: (job, input) async {
          starts.add(input.text);
          if (input.text == 'first') {
            lateApproval = runtime.runTool(job, 'local', () async {
              await ToolApprovalWait.current!.waitForApproval(
                decision.future,
                () {},
                (v) => v,
              );
            });
            lateApproval.ignore();
            await endFirst.future;
          } else if (input.text == 'second') {
            startSecond.complete();
            await endSecond.future;
          }
          return ChatMessage(
            role: 'assistant',
            conversationId: job.child.id,
            content: input.text,
          );
        },
      );
      final reports = runtime.delegate(
        parent: parent,
        message: 'm',
        call: 'c',
        assistant: parentAssistant,
        model: model,
        arguments: args(['first', 'second', 'third']),
      );
      await startSecond.future.timeout(const Duration(seconds: 2));
      final first = runtime.job(chat.subtasksFor('root').first.id)!;
      decision.complete(true);
      await Future<void>.delayed(Duration.zero);
      endFirst.complete();
      await first.done.future;
      endSecond.complete();
      await reports.timeout(const Duration(seconds: 2));
      await expectLater(lateApproval, throwsStateError);
      expect(starts, ['first', 'second', 'third']);
    },
  );

  for (final exiting in [false, true]) {
    test(
      'stopping during atomic admission suppresses work and background delivery (exiting=$exiting)',
      () async {
        final chat = _Chat()..conversations['root'] = parent;
        final notices = <String>[];
        var releases = 0;
        final runtime = SubagentRuntime(
          chat: chat,
          concurrency: () => 1,
          maxRequests: () => 1,
          assistants: () => [parentAssistant],
          modelFor: (_) => model,
          send: (_, _) async => fail('cancelled job started'),
          cancel: (_) async {},
          deliver: (_, _, _, _) async => fail('stopped parent woke'),
          onBackgroundStarted: (_, _, _) =>
              () => releases++,
          onBackgroundCompleted: (p) async => notices.add(p.id),
        );
        final call = runtime.delegate(
          parent: parent,
          message: 'm',
          call: 'c',
          assistant: parentAssistant,
          model: model,
          arguments: args(['one', 'two'], background: true),
        );
        final stop = exiting ? runtime.shutdown() : runtime.stopParent('root');
        chat.write.complete();
        await call;
        await stop.timeout(const Duration(seconds: 2));
        expect(releases, 0);
        expect(
          chat.subtasksFor('root').map((c) => c.subagent!['status']),
          everyElement(exiting ? 'interrupted' : 'stopped'),
        );
        expect(notices, isEmpty);
      },
    );
  }
  test(
    'system stop targets only the manual continuation that owns the batch',
    () async {
      final chat = _Chat()..write.complete();
      final child = Conversation(
        id: 'worker',
        title: 'Worker',
        extras: const {
          'subagent': {
            'parent': 'root',
            'message': 'm',
            'call': 'c',
            'status': 'limited',
            'canResume': true,
          },
        },
      );
      chat.conversations.addAll({parent.id: parent, child.id: child});
      final sending = Completer<String?>();
      final release = Completer<void>();
      late Future<void> Function() stop;
      late String batch;
      var releases = 0;
      final runtime = SubagentRuntime(
        chat: chat,
        concurrency: () => 1,
        maxRequests: () => 4,
        assistants: () => [parentAssistant],
        modelFor: (_) => model,
        onBackgroundStarted: (message, id, cancel) {
          expect(message, isNull);
          batch = id;
          stop = cancel;
          return () => releases++;
        },
        send: (job, _) async {
          job.beforeRequest();
          job.messageId = 'reply';
          sending.complete(job.backgroundBatchId);
          await release.future;
          return ChatMessage(
            role: 'assistant',
            conversationId: child.id,
            content: 'partial',
          );
        },
        cancel: (_) async => release.complete(),
        deliver: (_, _, _, _) async => fail('stopped continuation reported'),
      );
      expect(
        runtime.followUp(
          child,
          const ChatInputData(text: 'continue'),
          reportBack: true,
        ),
        isTrue,
      );
      expect(await sending.future, batch);
      await stop().timeout(const Duration(seconds: 2));
      expect(releases, 1);
      expect(runtime.hasWork, isFalse);
    },
  );

  test(
    'a background batch sends one notice without holding report delivery or execution capacity',
    () async {
      final chat = _Chat()..write.complete();
      chat.conversations['root'] = parent;
      final notices = <String>[];
      final notification = Completer<void>();
      final delivered = Completer<String>();
      var releases = 0;
      var busy = true;
      final runtime = SubagentRuntime(
        chat: chat,
        concurrency: () => 1,
        maxRequests: () => 40,
        assistants: () => [parentAssistant],
        modelFor: (_) => model,
        send: (job, input) async => ChatMessage(
          role: 'assistant',
          conversationId: job.child.id,
          content: input.text,
        ),
        cancel: (_) async {},
        deliver: (_, _, _, report) async {
          if (busy) return false;
          delivered.complete(report);
          return true;
        },
        onBackgroundStarted: (_, _, _) =>
            () => releases++,
        onBackgroundCompleted: (parent) {
          notices.add(parent.id);
          return notification.future;
        },
      );
      await runtime.delegate(
        parent: parent,
        message: 'm',
        call: 'c',
        assistant: parentAssistant,
        model: model,
        arguments: args(['one', 'two'], background: true),
      );
      await runtime
          .delegate(
            parent: parent,
            message: 'next',
            call: 'foreground',
            assistant: parentAssistant,
            model: model,
            arguments: args(['three']),
          )
          .timeout(const Duration(seconds: 2));
      expect(notices, ['root']);
      expect(delivered.isCompleted, isFalse);
      expect(releases, 0);
      expect(runtime.isDelegationActive(parent.id, 'm', 'c'), isTrue);
      busy = false;
      await runtime.drainReports(parent.id);
      expect(releases, 1);
      expect(runtime.isDelegationActive(parent.id, 'm', 'c'), isFalse);
      expect(
        (jsonDecode(await delivered.future) as List).map(
          (r) => r['conclusion'],
        ),
        ['one', 'two'],
      );
      expect(notices, ['root']);
      notification.complete();
    },
  );

  test(
    'incremental titles cross long briefs and arbitrary JSON escape boundaries',
    () {
      final preview = SubagentTitlePreview();
      final raw = jsonEncode({
        'background': false,
        'tasks': [
          {
            'agent': 'general',
            'title': 'A "quoted" 🐱',
            'model': 'Writer (North)',
            'prompt': 'fake "title": [' * 1000,
          },
          {'agent': 'B', 'title': 'next', 'prompt': 'secret'},
        ],
      });
      for (final code in raw.codeUnits) {
        preview.add(String.fromCharCode(code));
      }
      expect(preview.arguments, {
        'agent0': 'general',
        'title0': 'A "quoted" 🐱',
        'model0': 'Writer (North)',
        'agent1': 'B',
        'title1': 'next',
      });
    },
  );

  test(
    'stopping the background bar preserves a foreground batch and a finished pending report',
    () async {
      final chat = _Chat()..write.complete();
      chat.conversations[parent.id] = parent;
      final gates = {
        for (final task in ['background', 'foreground'])
          task: Completer<void>(),
      };
      final started = <String>[], delivered = <String>[];
      var busy = true;
      final runtime = SubagentRuntime(
        chat: chat,
        concurrency: () => 3,
        maxRequests: () => 40,
        assistants: () => [parentAssistant],
        modelFor: (_) => model,
        send: (job, input) async {
          final prompt = input.text;
          started.add(prompt);
          job.messageId = 'answer-$prompt';
          await gates[prompt]?.future;
          return ChatMessage(
            role: 'assistant',
            conversationId: job.child.id,
            content: prompt,
          );
        },
        cancel: (id) async =>
            gates[chat.getConversation(id)!.title]!.complete(),
        deliver: (_, _, call, _) async {
          if (busy) return false;
          delivered.add(call);
          return true;
        },
      );
      Future<String> assign(String task, bool background) async =>
          (await runtime.delegate(
            parent: parent,
            message: task,
            call: task,
            assistant: parentAssistant,
            model: model,
            arguments: args([task], background: background),
          )).content;
      await assign('finished', true);
      await assign('background', true);
      final foreground = assign('foreground', false);
      await Future<void>.delayed(Duration.zero);
      expect(started, containsAll(gates.keys));
      await runtime
          .stopParent(parent.id, backgroundOnly: true)
          .timeout(const Duration(seconds: 2));
      expect(gates['foreground']!.isCompleted, isFalse);
      gates['foreground']!.complete();
      expect(
        (jsonDecode(await foreground) as List).single['status'],
        'completed',
      );
      busy = false;
      await runtime.drainReports(parent.id);
      expect(delivered, ['finished']);
    },
  );

  test(
    'a scheduled task publishes its final result under the original unattended run',
    () async {
      final chat = _Chat()..write.complete();
      chat.conversations[parent.id] = parent;
      final started = Completer<void>(), work = Completer<void>();
      final reports = <String>[];
      final runtime = SubagentRuntime(
        chat: chat,
        concurrency: () => 3,
        maxRequests: () => 40,
        assistants: () => [parentAssistant],
        modelFor: (_) => model,
        send: (job, _) async {
          expect(job.child.subagent!['unattended'], isTrue);
          expect(job.child.subagent!['background'], isFalse);
          started.complete();
          await work.future;
          return ChatMessage(
            role: 'assistant',
            conversationId: job.child.id,
            content: 'answer',
          );
        },
        cancel: (_) async {},
        deliver: (_, _, _, report) async {
          reports.add(report);
          return true;
        },
        onBackgroundCompleted: (_) async => reports.add('notification'),
      );
      var returned = false;
      final call = runtime
          .delegate(
            parent: parent,
            message: 'm',
            call: 'c',
            assistant: parentAssistant,
            model: model,
            unattended: true,
            arguments: args(['one'], background: true),
          )
          .then((result) {
            returned = true;
            return result;
          });
      await started.future.timeout(const Duration(seconds: 2));
      expect(returned, isFalse);
      work.complete();
      final result = jsonDecode((await call).content) as List;
      expect(result.single['conclusion'], 'answer');
      expect(reports, isEmpty);
    },
  );
}
