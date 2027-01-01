import 'dart:async';

import 'package:Kelivo/core/models/token_usage.dart';
import 'package:Kelivo/core/services/api/chat_api_service.dart';
import 'package:Kelivo/core/services/api/response_incomplete_exception.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import 'package:Kelivo/core/services/api/tool_call_cancellation.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk_handler.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk_ids.dart';
import 'package:Kelivo/utils/mcp_structured_image.dart';
import 'package:flutter_test/flutter_test.dart';

/// One round of client tools with nothing after it.
Stream<StreamChunk> executeClientTools({
  required List<EmitToolCall> calls,
  required ToolCallHandler onToolCall,
  bool emitCalls = false,
}) => runClientToolFollowUps(
  initialCalls: calls,
  onToolCall: onToolCall,
  emitCalls: emitCalls,
  append: (_) {},
  sendFollowUp: () => const Stream<StreamChunk>.empty(),
  takeCallsAfterRound: () => const [],
  finish: () => const Stream<StreamChunk>.empty(),
);

void main() {
  test(
    'a completed tool is emitted while the following tool is pending',
    () async {
      final secondStarted = Completer<void>();
      final finishSecond = Completer<String>();
      final first = Completer<Object?>();
      final done =
          executeClientTools(
            calls: [
              emitToolCall(
                id: 'image',
                name: 'generate_image',
                arguments: const {},
              ),
              emitToolCall(id: 'later', name: 'lookup', arguments: const {}),
            ],
            onToolCall: (_, _, {toolCallId}) async {
              if (toolCallId == 'image') return 'image ready';
              secondStarted.complete();
              return finishSecond.future;
            },
            emitCalls: true,
          ).forEach((chunk) {
            if (chunk case ToolCallResult(id: 'image', :final output)) {
              first.complete(output);
            }
          });
      try {
        await secondStarted.future;
        await pumpEventQueue();
        expect(first.isCompleted, isTrue);
        expect(await first.future, 'image ready');
      } finally {
        finishSecond.complete('later result');
        await done;
      }
    },
  );

  group('look-only tools of one round', () {
    EmitToolCall call(String id, String name) =>
        emitToolCall(id: id, name: name, arguments: const {});

    test('run together and report in the order they were asked for', () async {
      final started = <String>[];
      final finish = {
        for (final id in ['a', 'b', 'c']) id: Completer<String>(),
      };
      final results = <String>[];
      final done =
          executeClientTools(
            calls: [
              call('a', 'read_file'),
              call('b', 'search_web'),
              call('c', 'grep'),
            ],
            onToolCall: (_, _, {toolCallId}) {
              started.add(toolCallId!);
              return finish[toolCallId]!.future;
            },
          ).forEach((chunk) {
            if (chunk case ToolCallResult(:final id)) results.add(id);
          });
      await pumpEventQueue();
      expect(started, ['a', 'b', 'c']);

      // The last call finishes first; its result waits for the earlier ones.
      finish['c']!.complete('c');
      await pumpEventQueue();
      expect(results, isEmpty);
      finish['a']!.complete('a');
      await pumpEventQueue();
      expect(results, ['a']);
      finish['b']!.complete('b');
      await done;
      expect(results, ['a', 'b', 'c']);
    });

    test('wait at a tool that changes something', () async {
      final started = <String>[];
      final finish = <String, Completer<String>>{};
      final transcript = <String>[];
      final done = runClientToolFollowUps(
        initialCalls: [
          call('read-a', 'read_file'),
          call('read-b', 'list_dir'),
          call('write', 'write_file'),
          call('read-c', 'read_file'),
          call('shell-1', 'shell'),
          call('shell-2', 'shell'),
        ],
        onToolCall: (_, _, {toolCallId}) {
          started.add(toolCallId!);
          return (finish[toolCallId] = Completer<String>()).future;
        },
        append: (executed) =>
            transcript.addAll(executed.map((item) => item.call.id)),
        sendFollowUp: () => const Stream<StreamChunk>.empty(),
        takeCallsAfterRound: () => const [],
        finish: () => const Stream<StreamChunk>.empty(),
      ).drain<void>();

      Future<void> expectRunning(List<String> ids) async {
        await pumpEventQueue();
        expect(started, ids);
      }

      await expectRunning(['read-a', 'read-b']);
      finish['read-b']!.complete('');
      await expectRunning(['read-a', 'read-b']);
      finish['read-a']!.complete('');
      await expectRunning(['read-a', 'read-b', 'write']);
      finish['write']!.complete('');
      await expectRunning(['read-a', 'read-b', 'write', 'read-c']);
      finish['read-c']!.complete('');
      // Commands never share a turn, not even with each other.
      await expectRunning(['read-a', 'read-b', 'write', 'read-c', 'shell-1']);
      finish['shell-1']!.complete('');
      await expectRunning([
        'read-a',
        'read-b',
        'write',
        'read-c',
        'shell-1',
        'shell-2',
      ]);
      finish['shell-2']!.complete('');
      await done;
      expect(transcript, started);
    });

    test(
      'checks the entire buffered batch before starting a single tool',
      () async {
        var started = 0;
        final calls = [
          call('earlier', 'write_file'),
          for (var i = 0; i < 16; i++)
            emitToolCall(
              id: 'r$i',
              name: 'lookup',
              arguments: i.isEven
                  ? {
                      'path': 'a',
                      'flags': [1, 2],
                    }
                  : {
                      'flags': [1, 2],
                      'path': 'a',
                    },
            ),
        ];
        await expectLater(
          executeClientTools(
            calls: calls,
            onToolCall: (_, _, {toolCallId}) async {
              started++;
              return 'ok';
            },
          ).drain<void>(),
          throwsA(isA<ResponseIncompleteException>()),
        );
        expect(started, 0);
      },
    );

    test(
      'different names or arguments break a run of identical calls',
      () async {
        final calls = [
          for (var i = 0; i < 15; i++) call('a$i', 'lookup'),
          call('other', 'list_dir'),
          for (var i = 0; i < 15; i++) call('b$i', 'lookup'),
          emitToolCall(id: 'path', name: 'lookup', arguments: {'path': 'b'}),
          for (var i = 0; i < 15; i++) call('c$i', 'lookup'),
        ];
        final chunks = await executeClientTools(
          calls: calls,
          onToolCall: (_, _, {toolCallId}) async => 'ok',
        ).toList();
        expect(chunks.whereType<ToolCallResult>(), hasLength(calls.length));
      },
    );

    test(
      'a streaming cut drains running work and never starts queued writes',
      () async {
        final running = Completer<String>();
        final started = <String>[];
        final round = ClientToolRound((_, _, {toolCallId}) {
          started.add(toolCallId!);
          return running.future;
        });
        addTearDown(round.close);
        for (var i = 0; i < 17; i++) {
          round.add(call('call$i', 'write_file'));
        }
        round.add(call('later', 'shell'));
        final reported = <String>[];
        final done = expectLater(
          round.finish().forEach((item) => reported.add(item.content)),
          throwsA(isA<ResponseIncompleteException>()),
        );
        running.complete('already written');
        await done;
        expect(started, ['call0']);
        expect(reported, ['already written']);
      },
    );

    test('run at most eight at a time', () async {
      var running = 0;
      var peak = 0;
      final chunks = await executeClientTools(
        calls: [
          for (var i = 0; i < 20; i++)
            emitToolCall(
              id: 'r$i',
              name: 'fetch_url',
              arguments: {'url': 'https://example.test/$i'},
            ),
        ],
        onToolCall: (_, _, {toolCallId}) async {
          peak = peak < ++running ? running : peak;
          await Future<void>.delayed(Duration.zero);
          running--;
          return toolCallId;
        },
      ).toList();
      expect(peak, maxParallelToolCalls);
      expect(chunks.whereType<ToolCallResult>().map((result) => result.id), [
        for (var i = 0; i < 20; i++) 'r$i',
      ]);
    });

    test('start as their calls arrive and report between events', () async {
      final started = <String>[];
      final finish = <String, Completer<String>>{};
      final round = ClientToolRound((_, _, {toolCallId}) {
        started.add(toolCallId!);
        return (finish[toolCallId] = Completer<String>()).future;
      });
      List<String> finished() =>
          round.takeFinished().map((item) => item.call.id).toList();

      round.add(call('read-a', 'read_file'));
      expect(started, ['read-a']);
      round.add(call('read-b', 'grep'));
      expect(started, ['read-a', 'read-b']);
      // A command asked for while reads are running waits for them, and
      // holds back what comes after it.
      round.add(call('shell', 'shell'));
      round.add(call('read-c', 'read_file'));
      expect(started, ['read-a', 'read-b']);

      finish['read-b']!.complete('b');
      await pumpEventQueue();
      expect(finished(), isEmpty);
      finish['read-a']!.complete('a');
      await pumpEventQueue();
      expect(finished(), ['read-a', 'read-b']);
      expect(started, ['read-a', 'read-b', 'shell']);
      expect(finished(), isEmpty);

      final rest = round.finish().map((item) => item.call.id).toList();
      finish['shell']!.complete('');
      await pumpEventQueue();
      expect(started.last, 'read-c');
      finish['read-c']!.complete('c');
      expect(await rest, ['shell', 'read-c']);
    });

    test('a freed slot is taken at once', () async {
      final finish = <String, Completer<String>>{};
      final round = ClientToolRound(
        (_, _, {toolCallId}) =>
            (finish[toolCallId!] = Completer<String>()).future,
      );
      for (var i = 0; i < maxParallelToolCalls + 1; i++) {
        round.add(call('r$i', 'read_file'));
      }
      expect(finish, hasLength(maxParallelToolCalls));
      finish['r3']!.complete('');
      await pumpEventQueue();
      expect(finish.keys.last, 'r$maxParallelToolCalls');
      for (final completer in finish.values) {
        if (!completer.isCompleted) completer.complete('');
      }
      expect(await round.finish().length, maxParallelToolCalls + 1);
    });

    test('a closed round starts nothing that was waiting', () async {
      final started = <String>[];
      final finishShell = Completer<String>();
      final round = ClientToolRound((_, _, {toolCallId}) {
        started.add(toolCallId!);
        return finishShell.future;
      });
      round.add(call('shell-1', 'shell'));
      round.add(call('write', 'write_file'));
      round.close();
      finishShell.complete('');
      await pumpEventQueue();
      expect(started, ['shell-1']);
      // What had started is still reported.
      expect(round.takeFinished().single.call.id, 'shell-1');
    });

    test('a cancelled generation starts nothing that was waiting', () async {
      final started = <String>[];
      final finishShell = Completer<String>();
      final cancelled = Completer<void>();
      final cancellation = ToolCallCancellation(
        isCancelled: () => cancelled.isCompleted,
        cancelled: cancelled.future,
      );
      await cancellation.run(() async {
        final round = ClientToolRound((_, _, {toolCallId}) {
          started.add(toolCallId!);
          return finishShell.future;
        });
        round.add(call('shell-1', 'shell'));
        round.add(call('shell-2', 'shell'));
        cancelled.complete();
        finishShell.complete('');
        await pumpEventQueue();
      });
      expect(started, ['shell-1']);
    });

    test('a result wakes a host whose server has gone quiet', () async {
      final finishRead = Completer<String>();
      final round = ClientToolRound((_, _, {toolCallId}) => finishRead.future);
      final server = StreamController<String>();
      final seen = <String?>[];
      final reported = <String>[];
      final done = round.alongside(server.stream).forEach((event) {
        seen.add(event);
        if (event == 'call') round.add(call('read', 'read_file'));
        // A host reports what is in at every turn of its loop.
        reported.addAll(round.takeFinished().map((item) => item.content));
      });

      server.add('call');
      await pumpEventQueue();
      expect(seen, ['call']);
      finishRead.complete('contents');
      await pumpEventQueue();
      // Nothing came from the server; the host is told all the same, once.
      expect(seen, ['call', null]);
      expect(reported, ['contents']);

      server
        ..add('text')
        ..addError(StateError('boom'));
      await expectLater(done, throwsStateError);
      expect(seen, ['call', null, 'text']);
      await server.close();
    });

    test('leaving at an end marker does not wait for the server', () async {
      final round = ClientToolRound((_, _, {toolCallId}) async => '');
      // A server that holds the connection open after its last event.
      final server = StreamController<String>();
      Stream<String> events() async* {
        await for (final event in server.stream) {
          yield event;
        }
      }

      final seen = <String?>[];
      final done = () async {
        await for (final event in round.alongside(events())) {
          seen.add(event);
          if (event == 'stop') break;
        }
      }();
      server
        ..add('text')
        ..add('stop');
      await done.timeout(const Duration(seconds: 3));
      expect(seen, ['text', 'stop']);
      await server.close();
    });

    test('nothing starts after a failure', () async {
      final started = <String>[];
      final round = ClientToolRound((_, _, {toolCallId}) async {
        started.add(toolCallId!);
        if (toolCallId == 'bad') throw StateError('bad failed');
        return '';
      });
      round.add(call('bad', 'read_file'));
      await pumpEventQueue();
      round.add(call('shell', 'shell'));
      await pumpEventQueue();
      expect(started, ['bad']);
      await expectLater(round.finish().drain<void>(), throwsStateError);
    });

    test('a failure ends the round after the results before it', () async {
      final results = <String>[];
      Object? error;
      await runZonedGuarded(() async {
        try {
          await executeClientTools(
            calls: [
              call('ok', 'read_file'),
              call('bad', 'read_file'),
              call('also-bad', 'read_file'),
            ],
            onToolCall: (_, _, {toolCallId}) async {
              if (toolCallId == 'ok') return 'fine';
              throw StateError('$toolCallId failed');
            },
          ).forEach((chunk) {
            if (chunk case ToolCallResult(:final id)) results.add(id);
          });
        } on StateError catch (e) {
          error = e;
        }
        await pumpEventQueue();
      }, (unhandled, _) => fail('unhandled: $unhandled'));
      expect(results, ['ok']);
      expect(error.toString(), contains('bad failed'));
    });
  });

  test('executeClientTools emits ToolCall* then ToolCallResult', () async {
    final chunks = await executeClientTools(
      calls: [
        emitToolCall(
          id: 'call_1',
          name: 'lookup',
          arguments: const <String, dynamic>{'q': 'kelivo'},
        ),
      ],
      onToolCall: (name, args, {toolCallId}) async => '{"ok":true}',
      emitCalls: true,
    ).toList();

    expect(chunks.whereType<ToolCallStart>().single.id, 'call_1');
    expect(chunks.whereType<ToolCallEnd>().single.id, 'call_1');
    expect(chunks.whereType<ToolCallResult>().single.output, '{"ok":true}');
    expect(chunks.whereType<ServerToolEnd>(), isEmpty);
  });

  test(
    'runClientToolFollowUps executes, appends, and stops when no more calls',
    () async {
      final appended = <String>[];
      var rounds = 0;
      final chunks = await runClientToolFollowUps(
        initialCalls: [
          emitToolCall(
            id: 'call_1',
            name: 'lookup',
            arguments: const <String, dynamic>{'q': '1'},
          ),
        ],
        onToolCall: (name, args, {toolCallId}) async => 'res-$toolCallId',
        append: (executed) {
          appended.addAll(executed.map((item) => item.content));
        },
        sendFollowUp: () async* {
          rounds += 1;
          yield const TextDelta(id: 't', text: 'done');
        },
        takeCallsAfterRound: () => const <EmitToolCall>[],
        finish: () => emitFinish(ids: StreamChunkIds('finish')),
      ).toList();

      expect(appended, ['res-call_1']);
      expect(rounds, 1);
      expect(chunks.whereType<ToolCallResult>().single.output, 'res-call_1');
      expect(chunks.whereType<TextDelta>().single.text, 'done');
      expect(chunks.whereType<Finish>(), hasLength(1));
    },
  );

  test(
    'runProviderToolRounds sends, executes after the round, then finishes',
    () async {
      var sends = 0;
      final appended = <int>[];
      final chunks = await runProviderToolRounds(
        sendRound: () async* {
          sends += 1;
          yield TextDelta(id: 't', text: 'round-$sends');
        },
        takeCalls: () => sends == 1
            ? [
                emitToolCall(
                  id: 'call_1',
                  name: 'lookup',
                  arguments: const <String, dynamic>{'q': '1'},
                ),
              ]
            : const <EmitToolCall>[],
        continueWithoutCalls: () => false,
        executeAfterRound: true,
        emitCalls: true,
        onToolCall: (name, args, {toolCallId}) async => 'res-$toolCallId',
        append: (executed) => appended.add(executed.length),
        finish: () => emitFinish(ids: StreamChunkIds('finish')),
      ).toList();

      expect(sends, 2);
      expect(appended, [1]);
      expect(chunks.whereType<ToolCallStart>(), hasLength(1));
      expect(chunks.whereType<ToolCallResult>().single.output, 'res-call_1');
      // The boundary separates the calls from the results and later rounds.
      expect(
        chunks
            .where(
              (c) =>
                  c is TextDelta ||
                  c is ToolCallEnd ||
                  c is AssistantRoundEnd ||
                  c is ToolCallResult,
            )
            .map((c) => c.runtimeType),
        [TextDelta, ToolCallEnd, AssistantRoundEnd, ToolCallResult, TextDelta],
      );
      expect(chunks.whereType<Finish>(), hasLength(1));
    },
  );

  test(
    'runClientToolFollowUps still emits ToolCall* on later rounds',
    () async {
      var rounds = 0;
      final chunks = await runClientToolFollowUps(
        initialCalls: [
          emitToolCall(
            id: 'call_1',
            name: 'lookup',
            arguments: const <String, dynamic>{'q': '1'},
          ),
        ],
        onToolCall: (name, args, {toolCallId}) async => 'res-$toolCallId',
        append: (_) {},
        sendFollowUp: () async* {
          rounds += 1;
          yield TextDelta(id: 't-$rounds', text: 'round-$rounds');
        },
        takeCallsAfterRound: () => rounds == 1
            ? [
                emitToolCall(
                  id: 'call_2',
                  name: 'lookup',
                  arguments: const <String, dynamic>{'q': '2'},
                ),
              ]
            : const <EmitToolCall>[],
        finish: () => emitFinish(ids: StreamChunkIds('finish')),
        emitCalls: true,
      ).toList();

      expect(chunks.whereType<ToolCallStart>().map((chunk) => chunk.id), [
        'call_1',
        'call_2',
      ]);
      expect(chunks.whereType<ToolCallStart>().map((chunk) => chunk.toolName), [
        'lookup',
        'lookup',
      ]);
      expect(chunks.whereType<ToolCallResult>().map((chunk) => chunk.id), [
        'call_1',
        'call_2',
      ]);
    },
  );

  test('runProviderToolRounds continues without calls when asked', () async {
    var sends = 0;
    final chunks = await runProviderToolRounds(
      sendRound: () async* {
        sends += 1;
        yield TextDelta(id: 't', text: 'pause-$sends');
      },
      takeCalls: () => const <EmitToolCall>[],
      continueWithoutCalls: () => sends < 2,
      executeAfterRound: false,
      append: (_) {},
      finish: () => emitFinish(ids: StreamChunkIds('finish')),
    ).toList();

    expect(sends, 2);
    expect(chunks.whereType<TextDelta>(), hasLength(2));
    expect(chunks.whereType<AssistantRoundEnd>(), isEmpty);
    expect(chunks.whereType<Finish>(), hasLength(1));
  });

  test('runProviderToolRounds marks server-tool continuations', () async {
    var sends = 0;
    final chunks = await runProviderToolRounds(
      sendRound: () async* {
        sends += 1;
        yield TextDelta(id: 't', text: 'pause-$sends');
      },
      takeCalls: () => const <EmitToolCall>[],
      resumeServerTools: () => sends < 2,
      executeAfterRound: false,
      append: (_) {},
      finish: () => emitFinish(ids: StreamChunkIds('finish')),
    ).toList();

    expect(sends, 2);
    final end = chunks.whereType<AssistantRoundEnd>().single;
    expect(end.hasClientTools, isFalse);
    expect(chunks.whereType<Finish>(), hasLength(1));
  });

  test(
    'three tool-call rounds keep the latest usage and do not double-count repeats',
    () async {
      const snapshots = [
        TokenUsage(promptTokens: 100, completionTokens: 20, totalTokens: 120),
        TokenUsage(promptTokens: 400, completionTokens: 60, totalTokens: 460),
        TokenUsage(promptTokens: 900, completionTokens: 70, totalTokens: 970),
      ];
      var sends = 0;
      TokenUsage? usage;
      final chunks = await runProviderToolRounds(
        sendRound: () async* {
          usage = snapshots[sends];
          sends += 1;
          yield Usage(usage!);
          yield TextDelta(id: 't-$sends', text: 'round-$sends');
        },
        takeCalls: () => sends < 3
            ? [
                emitToolCall(
                  id: 'call_$sends',
                  name: 'lookup',
                  arguments: <String, dynamic>{'q': '$sends'},
                ),
              ]
            : const <EmitToolCall>[],
        continueWithoutCalls: () => false,
        executeAfterRound: true,
        emitCalls: true,
        onToolCall: (name, args, {toolCallId}) async => 'res',
        append: (_) {},
        finish: () => emitFinish(ids: StreamChunkIds('finish'), usage: usage),
        usageOf: () => usage,
      ).toList();

      final result = StreamChunkHandler.collect(chunks);
      expect(result.usage!.promptTokens, 900);
      expect(result.usage!.completionTokens, 70);
      expect(result.usage!.totalTokens, 970);
      expect(
        result.totalUsage!.totalTokens,
        snapshots.fold<int>(0, (sum, usage) => sum + usage.totalTokens),
      );
      expect(chunks.whereType<Usage>().length, greaterThan(3));
    },
  );

  test('a silent round does not double-count prior usage', () async {
    const first = TokenUsage(
      promptTokens: 100,
      completionTokens: 20,
      totalTokens: 120,
    );
    const afterThird = TokenUsage(
      promptTokens: 600,
      completionTokens: 30,
      totalTokens: 630,
    );
    var sends = 0;
    TokenUsage? usage;
    final chunks = await runProviderToolRounds(
      sendRound: () async* {
        usage = null;
        sends += 1;
        if (sends == 1) {
          usage = first;
          yield const Usage(first);
        } else if (sends == 3) {
          usage = afterThird;
          yield const Usage(afterThird);
        }
        yield TextDelta(id: 't-$sends', text: 'round-$sends');
      },
      takeCalls: () => sends < 3
          ? [
              emitToolCall(
                id: 'call_$sends',
                name: 'lookup',
                arguments: <String, dynamic>{'q': '$sends'},
              ),
            ]
          : const <EmitToolCall>[],
      continueWithoutCalls: () => false,
      executeAfterRound: true,
      emitCalls: true,
      onToolCall: (name, args, {toolCallId}) async => 'res',
      append: (_) {},
      finish: () => emitFinish(ids: StreamChunkIds('finish'), usage: usage),
      usageOf: () => usage,
    ).toList();

    final result = StreamChunkHandler.collect(chunks);
    expect(result.usage!.promptTokens, 600);
    expect(result.usage!.completionTokens, 30);
    expect(result.usage!.totalTokens, 630);
    expect(result.totalUsage!.totalTokens, 750);
  });

  test(
    'streaming and non-streaming send Markdown to the model with mcpResult',
    () async {
      const markdown =
          'caption A\n![](https://cdn.example.com/a.png)\n'
          'caption B\n![](https://cdn.example.com/b.png)';
      final typed = const McpToolResult(
        markdown: markdown,
        imageUris: [
          'https://cdn.example.com/a.png',
          'https://cdn.example.com/b.png',
        ],
      );

      Future<Object?> onToolCall(
        String name,
        Map<String, dynamic> args, {
        String? toolCallId,
      }) async => typed;

      final streamed = await executeClientTools(
        calls: [
          emitToolCall(
            id: 'call_s',
            name: 'shot',
            arguments: const <String, dynamic>{},
            metadata: const {'anthropic': 'keep'},
          ),
        ],
        onToolCall: onToolCall,
      ).toList();

      ExecutedClientTool? appended;
      await runProviderToolRounds(
        sendRound: () async* {
          yield const TextDelta(id: 't', text: 'round');
        },
        takeCalls: () => appended == null
            ? [
                emitToolCall(
                  id: 'call_n',
                  name: 'shot',
                  arguments: const <String, dynamic>{},
                ),
              ]
            : const <EmitToolCall>[],
        continueWithoutCalls: () => false,
        executeAfterRound: true,
        onToolCall: onToolCall,
        append: (executed) {
          if (executed.isNotEmpty) appended = executed.single;
        },
        finish: () => emitFinish(ids: StreamChunkIds('finish')),
      ).toList();

      final streamResult = streamed.whereType<ToolCallResult>().single;
      expect(streamResult.output, markdown);
      expect(streamResult.output, isNot(contains('"kelivo"')));
      expect(mcpResultImageUris(readMcpResultMetadata(streamResult.metadata)), [
        'https://cdn.example.com/a.png',
        'https://cdn.example.com/b.png',
      ]);
      expect(streamResult.metadata!['anthropic'], 'keep');

      expect(appended, isNotNull);
      expect(appended!.content, markdown);
      expect(mcpResultImageUris(readMcpResultMetadata(appended!.metadata)), [
        'https://cdn.example.com/a.png',
        'https://cdn.example.com/b.png',
      ]);
    },
  );
}
