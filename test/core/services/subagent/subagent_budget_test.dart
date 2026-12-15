import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/request_image_context.dart';
import 'package:Kelivo/core/services/api/request_tool_declarations.dart';
import 'package:Kelivo/core/services/api/tool_call_cancellation.dart';
import 'package:Kelivo/core/services/subagent/subagent_budget.dart';

void main() {
  final config = ProviderConfig.defaultsFor('test');
  const body = <String, dynamic>{
    'messages': [
      {'role': 'tool', 'content': 'read result'},
    ],
    'tools': [
      {
        'type': 'function',
        'function': {'name': 'read_file'},
      },
    ],
    'tool_choice': 'auto',
    'parallel_tool_calls': true,
  };

  test(
    'one warning with three tool rounds left, then a text-only last request',
    () {
      final budget = SubagentBudget(40);
      for (var i = 1; i <= 40; i++) {
        final request = budget.prepare(body, config);
        if (i == 37) {
          expect(request['messages'].last['content'], contains('3 more'));
          expect(request['tools'], body['tools']);
        } else if (i == 40) {
          expect(request['messages'].last['content'], contains('last request'));
          expect(request.keys, ['messages']);
        } else {
          expect(request, same(body));
        }
        budget.beforeRequest();
        expect(budget.limited, i == 40);
        budget.recordResult('read_file', {});
      }
      expect(budget.requests, 40);
      expect(budget.beforeRequest, throwsStateError);
      expect(body['messages'], hasLength(1));
    },
  );

  for (final key in ['messages', 'contents', 'input']) {
    test(
      'wire format $key retains native history and removes tool overrides',
      () async {
        final budget = SubagentBudget(2)
          ..beforeRequest()
          ..recordResult('read_file', {});
        final declarations = RequestToolDeclarations(
          prepareRound: (b) => budget.prepare(b, config),
        );
        final history = [
          {'role': 'user', 'content': 'original'},
        ];
        final wire =
            await ToolCallCancellation(
                  isCancelled: () => false,
                  cancelled: Future<void>.value(),
                  declarations: declarations,
                )
                .runStream(
                  () => Stream.fromFuture(
                    RequestImageContext.prepareBody({
                      ...Map.of(body)..remove('messages'),
                      key: history,
                      'toolConfig': {
                        'functionCallingConfig': {'mode': 'ANY'},
                      },
                      'enable_search': true,
                    }),
                  ),
                )
                .single;
        expect(wire[key], hasLength(2));
        expect(wire[key].first, history.single);
        expect(history, hasLength(1));
        final note = wire[key].last;
        expect(note['role'], 'user');
        expect(
          key == 'contents' ? note['parts'].single['text'] : note['content'],
          contains('Tools are disabled'),
        );
        expect(wire.keys, isNot(contains('tool_choice')));
        expect(wire.keys, isNot(contains('tools')));
        expect(wire.keys, isNot(contains('toolConfig')));
        expect(wire.keys, isNot(contains('enable_search')));
        expect(declarations.advertisedName('read_file'), isNull);
      },
    );
  }

  test('a retry with no tool call keeps the original request', () {
    final budget = SubagentBudget(2)..beforeRequest();
    expect(budget.prepare(body, config), same(body));
    budget.beforeRequest();
    expect(budget.limited, isFalse);
    expect(() => budget.prepare(body, config), throwsStateError);
    expect(budget.limited, isTrue);
  });

  test('an OAuth resend cannot reuse a tool body in the final slot', () {
    final budget = SubagentBudget(3)
      ..beforeRequest()
      ..recordResult('read_file', {});
    expect(budget.prepare(body, config), contains('tools'));
    budget.beforeRequest();
    expect(budget.beforeRequest, throwsStateError);
    expect(budget.limited, isTrue);
    expect(budget.requests, 2);
  });

  test('Responses string input cannot bypass the final tool gate', () {
    final budget = SubagentBudget(2)
      ..beforeRequest()
      ..recordResult('shell', {});
    final request = budget.prepare({
      'input': 'Custom instructions',
      'tools': body['tools'],
    }, config);
    expect(request['input'], startsWith('Custom instructions'));
    expect(request['input'], contains('Tools are disabled'));
    expect(request.containsKey('tools'), isFalse);
    budget.beforeRequest();
    expect(budget.limited, isTrue);
  });

  test('local progress is bounded even with large arguments and text', () {
    final budget = SubagentBudget(40);
    for (var i = 0; i < 20; i++) {
      budget.recordResult('read_file', {
        'path': 'file-$i.txt',
        'content': 'never forward',
      });
    }
    budget.recordResult('secret_tool', {
      'path': 'private',
      'apiKey': 'never forward',
    });
    final text = budget.progress('${"😃" * 4000}Z');
    expect(text, contains('21 tool results'));
    expect(text, contains('file-19.txt'));
    expect(text, isNot(contains('file-7.txt')));
    expect(text, isNot(contains('never forward')));
    expect(text, isNot(contains('private')));
    expect(text.length, lessThan(4800));
    expect(utf8.decode(utf8.encode(text)), text);
  });
}
