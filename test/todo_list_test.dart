import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/todo_list.dart';

void main() {
  group('todo_write parsing', () {
    test('parses items and normalizes unknown status to pending', () {
      final parsed = parseTodoInput({
        'title': '实现登录功能',
        'todos': [
          {'content': '调研', 'status': 'completed'},
          {'content': '实现接口', 'status': 'in_progress'},
          {'content': '写测试', 'status': 'weird'},
          {'content': '   ', 'status': 'pending'},
        ],
      });

      expect(parsed, isA<TodoInputParsed>());
      final p = parsed as TodoInputParsed;
      expect(p.title, '实现登录功能');
      expect(p.items.map((x) => x.content), ['调研', '实现接口', '写测试']);
      expect(p.items.map((x) => x.status), [
        TodoStatus.completed,
        TodoStatus.inProgress,
        TodoStatus.pending,
      ]);
    });

    test('rejects empty and oversized lists', () {
      expect(parseTodoInput({'todos': []}), isA<TodoInputError>());
      expect(parseTodoInput({}), isA<TodoInputError>());
      final tooMany = List.generate(
        todoMaxItems + 1,
        (i) => {'content': 'step $i', 'status': 'pending'},
      );
      expect(parseTodoInput({'todos': tooMany}), isA<TodoInputError>());
    });

    test('cancel flag wins over todos', () {
      expect(
        parseTodoInput({'cancel': true, 'todos': []}),
        isA<TodoInputCancel>(),
      );
    });
  });

  group('todo_write state machine', () {
    test('creates a list, updates it and marks completion once', () {
      final first = applyTodoWrite(
        const TodoState(),
        'call-1',
        {
          'title': '实现登录功能',
          'todos': [
            {'content': '调研', 'status': 'in_progress'},
            {'content': '实现接口', 'status': 'pending'},
          ],
        },
        1000,
      );
      expect(first, isA<TodoApplyEntry>());
      final e1 = (first as TodoApplyEntry).entry;
      expect(e1.listId, 'l_call-1');
      expect(e1.done, isFalse);
      expect(activeTodoList(first.state.entries)?.title, '实现登录功能');

      final second = applyTodoWrite(
        first.state,
        'call-2',
        {
          'todos': [
            {'content': '调研', 'status': 'completed'},
            {'content': '实现接口', 'status': 'completed'},
          ],
        },
        2000,
      );
      final e2 = (second as TodoApplyEntry).entry;
      expect(e2.listId, e1.listId);
      expect(e2.title, '实现登录功能');
      expect(e2.done, isTrue);
      expect(activeTodoList(second.state.entries), isNull);
      expect(todoResultText(e2), '清单已全部完成（2/2）。');
    });

    test('new_list starts a separate list', () {
      final first = applyTodoWrite(
        const TodoState(),
        'call-1',
        {
          'todos': [
            {'content': 'a', 'status': 'pending'},
          ],
        },
        1000,
      ) as TodoApplyEntry;
      final second = applyTodoWrite(
        first.state,
        'call-2',
        {
          'new_list': true,
          'title': '另一件事',
          'todos': [
            {'content': 'b', 'status': 'pending'},
          ],
        },
        2000,
      ) as TodoApplyEntry;
      expect(second.entry.listId, 'l_call-2');
      expect(foldTodos(second.state.entries).length, 2);
    });

    test('cancel hides the active list and keeps entries', () {
      final first = applyTodoWrite(
        const TodoState(),
        'call-1',
        {
          'todos': [
            {'content': 'a', 'status': 'pending'},
          ],
        },
        1000,
      ) as TodoApplyEntry;
      final cancelled = applyTodoWrite(
        first.state,
        'call-2',
        {'cancel': true},
        2000,
      );
      expect(cancelled, isA<TodoApplyCancel>());
      final c = cancelled as TodoApplyCancel;
      expect(c.listId, 'l_call-1');
      expect(activeTodoList(c.state.entries, c.state.cancelled), isNull);
    });

    test('resuming a cancelled list with overlapping items reuses it', () {
      final first = applyTodoWrite(
        const TodoState(),
        'call-1',
        {
          'todos': [
            {'content': 'a', 'status': 'pending'},
          ],
        },
        1000,
      ) as TodoApplyEntry;
      final cancelled = applyTodoWrite(
        first.state,
        'call-2',
        {'cancel': true},
        2000,
      ) as TodoApplyCancel;
      final resumed = applyTodoWrite(
        cancelled.state,
        'call-3',
        {
          'todos': [
            {'content': 'a', 'status': 'in_progress'},
            {'content': 'b', 'status': 'pending'},
          ],
        },
        3000,
      ) as TodoApplyEntry;
      expect(resumed.entry.listId, 'l_call-1');
      expect(resumed.state.cancelled, isEmpty);
    });
  });

  group('todo state storage', () {
    test('round trips through conversation extras', () {
      final applied = applyTodoWrite(
        const TodoState(),
        'call-1',
        {
          'title': '任务',
          'todos': [
            {'content': 'a', 'status': 'in_progress'},
          ],
        },
        1000,
      ) as TodoApplyEntry;
      final extras = <String, dynamic>{
        todoStateExtraKey: applied.state.toJson(),
      };
      final restored = TodoState.fromExtras(extras);
      expect(restored.entries.length, 1);
      expect(restored.entries.first.title, '任务');
      expect(restored.entries.first.items.first.status, TodoStatus.inProgress);
    });

    test('reminder lists the active items', () {
      final applied = applyTodoWrite(
        const TodoState(),
        'call-1',
        {
          'title': '任务',
          'todos': [
            {'content': 'a', 'status': 'completed'},
            {'content': 'b', 'status': 'in_progress'},
          ],
        },
        1000,
      ) as TodoApplyEntry;
      final reminder = todoReminderText(applied.state);
      expect(reminder, contains('【当前待办清单】任务'));
      expect(reminder, contains('[x] a'));
      expect(reminder, contains('[>] b'));
    });
  });

  group('assistant todo settings', () {
    test('defaults to enabled with an empty custom prompt', () {
      const assistant = Assistant(id: 'a1', name: 'Assistant');
      expect(assistant.todoEnabled, isTrue);
      expect(assistant.todoPrompt, isEmpty);
    });

    test('json keeps missing todo settings enabled', () {
      final assistant = Assistant.fromJson(const {
        'id': 'a1',
        'name': 'Assistant',
      });
      expect(assistant.todoEnabled, isTrue);
      expect(assistant.todoPrompt, isEmpty);
    });

    test('json round trips disabled state and custom prompt', () {
      const assistant = Assistant(
        id: 'a1',
        name: 'Assistant',
        todoEnabled: false,
        todoPrompt: '自定义提示词',
      );
      final decoded = Assistant.fromJson(assistant.toJson());
      expect(decoded.todoEnabled, isFalse);
      expect(decoded.todoPrompt, '自定义提示词');
    });
  });
}
