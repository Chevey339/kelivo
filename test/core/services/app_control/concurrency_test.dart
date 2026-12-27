import 'dart:async';

import 'package:Kelivo/core/models/tool_permission_mode.dart';

import 'package:Kelivo/core/services/api/chat_api_service.dart';
import 'package:Kelivo/core/services/api/request_tool_declarations.dart';
import 'package:Kelivo/core/services/api/response_incomplete_exception.dart';
import 'package:Kelivo/core/services/api/request_history_context.dart';
import 'package:Kelivo/core/services/api/tool_call_cancellation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/services/conversation_tool_permissions.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';

void main() {
  for (final name in ['kelivo', 'write_file']) {
    test('a repeated call withdraws the pending $name approval', () async {
      final approvals = ToolApprovalService();
      addTearDown(approvals.dispose);
      var writes = 0;
      final round = ClientToolRound((_, args, {toolCallId}) async {
        await ToolCallPermission(
          toolName: name,
          toolCallId: toolCallId!,
          conversationId: 'chat',
          approvals: approvals,
          readState: () => const ToolPermissionState(),
        ).authorize(needed: true, arguments: args);
        writes++;
        return 'saved';
      });
      addTearDown(round.close);
      for (var i = 0; i < 16; i++) {
        round.add(
          emitToolCall(
            id: 'id$i',
            name: name,
            arguments: {'command': 'kelivo task remove x'},
          ),
        );
        if (i == 0) expect(approvals.hasPending, isTrue);
      }
      expect(approvals.hasPending, isFalse);
      approvals.approve('id0', conversationId: 'chat');
      await expectLater(
        round.finish().drain<void>(),
        throwsA(isA<ToolCallInterruption>()),
      );
      expect(writes, 0);
    });
  }

  test(
    'approval fences its aliases while independent app operations and lookups run',
    () async {
      final started = <String>[];
      final pending = Completer<String>();
      final cancellation = ToolCallCancellation(
        isCancelled: () => false,
        cancelled: Completer<void>().future,
        declarations: RequestToolDeclarations(
          appControlTargets: (domain, name, parent) =>
              name == 'Relay' || name == 'relay-id'
              ? {'relay', 'relay-id'}
              : {name.toLowerCase()},
        ),
      );
      final reported = <String>[];
      await cancellation
          .runStream(() async* {
            final round = ClientToolRound((name, args, {toolCallId}) {
              started.add(toolCallId!);
              return toolCallId == 'del'
                  ? pending.future
                  : Future.value('done');
            });
            for (final entry in {
              'del': 'provider remove Relay',
              'blocked': 'provider show relay-id',
              'other': 'provider set Backup --enabled true',
              'manual': 'help rendering math',
              'book': 'worldbook list',
              'log': 'log context',
            }.entries) {
              round.add(
                emitToolCall(
                  id: entry.key,
                  name: 'kelivo',
                  arguments: {'command': 'kelivo ${entry.value}'},
                ),
              );
            }
            await pumpEventQueue();
            expect(started, ['del', 'other', 'manual', 'book', 'log']);
            final drain = round.finish().forEach(
              (item) => reported.add(item.call.id),
            );
            await pumpEventQueue();
            expect(reported, ['other', 'manual', 'book', 'log']);
            pending.complete('approved');
            await drain;
            for (final item in round.orderedResults) {
              yield item.call.id;
            }
            round.close();
          })
          .toList()
          .then(
            (ids) => expect(ids, [
              'del',
              'blocked',
              'other',
              'manual',
              'book',
              'log',
            ]),
          );
      expect(reported, ['other', 'manual', 'book', 'log', 'del', 'blocked']);
    },
  );

  test(
    'a live undo reaches the provider even when its wire id arrives late',
    () async {
      final declarations = RequestToolDeclarations();
      final token = ToolCallCancellation(
        isCancelled: () => false,
        cancelled: Completer<void>().future,
        declarations: declarations,
      );
      await token.runStream(() async* {
        final round = ClientToolRound((_, args, {toolCallId}) async => 'added');
        round.add(
          emitToolCall(
            id: 'local',
            providerCallId: 'native-id',
            name: 'kelivo',
            arguments: {'command': 'kelivo tag add --name New'},
          ),
        );
        await round.finish().drain<void>();
        round.close();
        declarations.amendToolResult('local', 'undone');
        final request = RequestHistoryContext.projectToolResults(
          {
            'input': [
              {
                'type': 'function_call_output',
                'call_id': 'native-id',
                'output': 'added',
              },
            ],
          },
          declarations.amendedToolResults,
          pruneRecallTool: false,
        );
        expect(request['input'].single['output'], 'undone');
        yield true;
      }).drain<void>();
    },
  );
  test(
    'pending approvals free capacity and bulk approval still bounds active work',
    () async {
      final approvals = ToolApprovalService();
      addTearDown(approvals.dispose);
      final finishWrites = Completer<void>();
      var active = 0, peak = 0;
      final independent = Completer<void>();
      final token = ToolCallCancellation(
        isCancelled: () => false,
        cancelled: Completer<void>().future,
        declarations: RequestToolDeclarations(
          appControlTargets: (_, name, parent) => {name},
        ),
      );
      await token.runStream(() async* {
        final round = ClientToolRound((_, args, {toolCallId}) async {
          if (toolCallId == 'independent') {
            independent.complete();
            return 'done';
          }
          await ToolCallPermission(
            toolName: 'kelivo',
            toolCallId: toolCallId!,
            conversationId: 'chat',
            approvals: approvals,
            readState: () => const ToolPermissionState(),
          ).authorize(needed: true, arguments: {});
          active++;
          if (active > peak) peak = active;
          await finishWrites.future;
          active--;
          return 'done';
        });
        for (var i = 0; i < maxParallelToolCalls + 3; i++) {
          round.add(
            emitToolCall(
              id: 'p$i',
              name: 'kelivo',
              arguments: {'command': 'kelivo provider remove p$i'},
            ),
          );
        }
        round.add(
          emitToolCall(
            id: 'independent',
            name: 'kelivo',
            arguments: {'command': 'kelivo log context'},
          ),
        );
        await independent.future.timeout(const Duration(seconds: 2));
        expect(approvals.pendingRequests, hasLength(maxParallelToolCalls + 3));
        for (final r in approvals.pendingRequests) {
          approvals.approve(r.toolCallId, conversationId: 'chat');
        }
        await pumpEventQueue();
        expect(active, maxParallelToolCalls);
        finishWrites.complete();
        await round.finish().drain<void>();
        expect(peak, maxParallelToolCalls);
        round.close();
        yield true;
      }).drain<void>();
    },
  );

  test(
    'rotating one key lets independent targets finish while reads of that key wait',
    () async {
      final gate = Completer<String>();
      final started = <String>[];
      final declarations = RequestToolDeclarations(
        appControlTargets: (domain, name, parent) => {
          name.toLowerCase().replaceFirst(RegExp(r'-id$'), ''),
          '${name.toLowerCase().replaceFirst(RegExp(r'-id$'), '')}-id',
        },
      );
      final token = ToolCallCancellation(
        isCancelled: () => false,
        cancelled: Completer<void>().future,
        declarations: declarations,
      );
      await token.runStream(() async* {
        final round = ClientToolRound((name, args, {toolCallId}) {
          started.add(toolCallId!);
          return toolCallId == 'rotate' ? gate.future : Future.value('done');
        });
        for (final e in {
          'rotate':
              'provider key set Primary --provider Relay --api-key example',
          'same': 'provider key show primary-id --provider relay-id',
          'backup': 'provider key show Backup --provider Relay',
          'another': 'provider key show Primary --provider Other',
          'parent': 'provider remove relay-id',
        }.entries) {
          round.add(
            emitToolCall(
              id: e.key,
              name: 'kelivo',
              arguments: {'command': 'kelivo ${e.value}'},
            ),
          );
        }
        await pumpEventQueue();
        expect(started, ['rotate', 'backup', 'another']);
        gate.complete('done');
        await round.finish().drain<void>();
        expect(started, ['rotate', 'backup', 'another', 'same', 'parent']);
        round.close();
        yield true;
      }).drain<void>();
    },
  );

  test(
    'denying a parked operation releases its target with all eight execution slots busy',
    () async {
      final approvals = ToolApprovalService();
      addTearDown(approvals.dispose);
      final reads = Completer<String>();
      var busy = 0;
      final denied = Completer<void>();
      final round = ClientToolRound((_, args, {toolCallId}) async {
        if (toolCallId == 'delete') {
          try {
            await ToolCallPermission(
              toolName: 'kelivo',
              toolCallId: 'delete',
              conversationId: 'chat',
              approvals: approvals,
              readState: () => const ToolPermissionState(),
            ).authorize(needed: true, arguments: {});
          } on ToolPermissionException catch (e) {
            denied.complete();
            return e.code;
          }
        }
        busy++;
        return reads.future;
      });
      round.add(
        emitToolCall(
          id: 'delete',
          name: 'kelivo',
          arguments: {'command': 'kelivo task remove A'},
        ),
      );
      for (var i = 0; i < maxParallelToolCalls; i++) {
        round.add(
          emitToolCall(
            id: 'read$i',
            name: 'kelivo',
            arguments: {'command': 'kelivo log context'},
          ),
        );
      }
      await pumpEventQueue();
      expect(busy, maxParallelToolCalls);
      approvals.deny('delete', conversationId: 'chat');
      try {
        await denied.future.timeout(const Duration(seconds: 2));
        expect(approvals.hasPending, false);
      } finally {
        reads.complete('done');
        await round.finish().drain<void>();
        round.close();
      }
    },
  );

  test('leaving a round dismisses an approval already on screen', () async {
    final approvals = ToolApprovalService();
    addTearDown(approvals.dispose);
    final round = ClientToolRound((_, args, {toolCallId}) async {
      await ToolCallPermission(
        toolName: 'kelivo',
        toolCallId: toolCallId!,
        conversationId: 'chat',
        approvals: approvals,
        readState: () => const ToolPermissionState(),
      ).authorize(needed: true, arguments: {});
      return 'unexpected grant';
    });
    round.add(
      emitToolCall(
        id: 'delete',
        name: 'kelivo',
        arguments: {'command': 'kelivo provider remove x'},
      ),
    );
    expect(approvals.hasPending, true);
    round.close();
    expect(approvals.hasPending, false);
    await expectLater(round.finish().drain<void>(), throwsStateError);
  });
  test(
    'many reads are bounded and a failed call releases pending work',
    () async {
      final gate = Completer<String>();
      var active = 0, peak = 0;
      final round = ClientToolRound((name, args, {toolCallId}) async {
        active++;
        if (active > peak) peak = active;
        try {
          return await gate.future;
        } finally {
          active--;
        }
      });
      for (var i = 0; i < 20; i++) {
        round.add(
          emitToolCall(
            id: 'r$i',
            name: 'kelivo',
            arguments: {'command': 'kelivo provider show provider-$i'},
          ),
        );
      }
      expect(active, maxParallelToolCalls);
      final result = round.finish().drain<void>();
      gate.completeError(StateError('failed read'));
      await expectLater(
        result.timeout(const Duration(seconds: 2)),
        throwsStateError,
      );
      expect(peak, maxParallelToolCalls);
      expect(active, 0);
    },
  );
}
