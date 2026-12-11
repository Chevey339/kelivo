import 'dart:async';
import 'dart:convert';

import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/chat_input_data.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/services/conversation_tool_permissions.dart';
import 'package:Kelivo/core/services/api/tool_call_cancellation.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/subagent/delegation.dart';
import 'package:Kelivo/core/services/subagent/subagent_runtime.dart';
import 'package:Kelivo/core/services/subagent/subagent_title_preview.dart';
import 'package:flutter_test/flutter_test.dart';

class _Chat extends Fake implements ChatService {
  final conversations = <String, Conversation>{};
  final write = Completer<void>();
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
  }) => conversations.values
      .where(
        (c) =>
            c.subagent?['parent'] == parentId &&
            (messageId == null || c.subagent?['message'] == messageId) &&
            (callId == null || c.subagent?['call'] == callId),
      )
      .toList();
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
        final runtime = SubagentRuntime(
          chat: chat,
          concurrency: () => 1,
          maxRequests: () => 1,
          assistants: () => [parentAssistant],
          modelFor: (_) => model,
          send: (_, _) async => fail('cancelled job started'),
          cancel: (_) async {},
          deliver: (_, _, _, _) async => fail('stopped parent woke'),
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
        expect(
          chat.subtasksFor('root').map((c) => c.subagent!['status']),
          everyElement(exiting ? 'interrupted' : 'stopped'),
        );
        expect(notices, isEmpty);
      },
    );
  }
  test(
    'a background batch sends one notice without holding report delivery or execution capacity',
    () async {
      final chat = _Chat()..write.complete();
      chat.conversations['root'] = parent;
      final notices = <String>[];
      final notification = Completer<void>();
      final delivered = Completer<String>();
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
      expect(runtime.isDelegationActive(parent.id, 'm', 'c'), isTrue);
      busy = false;
      await runtime.drainReports(parent.id);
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
