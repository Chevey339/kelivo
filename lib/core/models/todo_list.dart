import 'dart:convert';

/// 待办清单（todo_write）模型与纯逻辑。
///
/// 模型在多步任务里用 todo_write 列出并逐项勾选任务清单；界面在输入框上方以
/// 进度胶囊显示当前清单（最多一个：正在进行的那个），点开看它的全部条目；清单
/// 全部完成后胶囊收起，改在对话流里落一张「已完成清单」卡。
///
/// **存储＝写入日志**：每次 todo_write 记一条完整快照（todo_write 本就是整表
/// 覆盖），按 toolUseId 记录，存在会话 extras 的 `todo.state` 里。清单状态由
/// 日志折叠得出：同 listId 的最后一条快照即该清单现状。
///
/// 清单是**纯展示产物**：不写进 messages、不进模型上下文（模型自己的 tool_use
/// 入参已记着它写过什么）；例外是系统提示词里附带的当前清单提醒，以及取消后
/// 留给模型的说明。

enum TodoStatus { pending, inProgress, completed }

extension TodoStatusWire on TodoStatus {
  String get wire => switch (this) {
    TodoStatus.pending => 'pending',
    TodoStatus.inProgress => 'in_progress',
    TodoStatus.completed => 'completed',
  };
}

TodoStatus todoStatusFromWire(Object? value) => switch (value) {
  'in_progress' => TodoStatus.inProgress,
  'completed' => TodoStatus.completed,
  _ => TodoStatus.pending,
};

class TodoItem {
  const TodoItem({required this.content, required this.status});

  final String content;
  final TodoStatus status;

  Map<String, dynamic> toJson() => {'content': content, 'status': status.wire};

  static TodoItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final content = (raw['content'] ?? '').toString().trim();
    if (content.isEmpty) return null;
    return TodoItem(
      content: content,
      status: todoStatusFromWire(raw['status']),
    );
  }
}

/// 折叠后的一个清单（推给界面的形态）。
class TodoList {
  const TodoList({
    required this.id,
    required this.title,
    required this.items,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final List<TodoItem> items;
  final int createdAt;
  final int updatedAt;

  int get doneCount => items
      .where((x) => x.status == TodoStatus.completed)
      .length;

  bool get isDone => isTodoListDone(items);
}

/// 一次 todo_write 的快照（会话 extras 里 `todo.state` 的元素）。
class TodoEntry {
  const TodoEntry({
    required this.id,
    required this.listId,
    required this.at,
    required this.title,
    required this.items,
    this.done = false,
  });

  /// 该次 todo_write 的 toolUseId。
  final String id;

  /// 所属清单。新开清单时取 `l_<toolUseId>`，此后的更新沿用。
  final String listId;

  final int at;

  /// 清单标题（新开时由模型给出；更新时可改，缺省沿用）。可为空串。
  final String title;

  final List<TodoItem> items;

  /// 本次写入令该清单变成「全部完成」：对话流在这次调用处画「已完成清单」卡。
  final bool done;

  Map<String, dynamic> toJson() => {
    'id': id,
    'listId': listId,
    'at': at,
    'title': title,
    'items': items.map((x) => x.toJson()).toList(),
    if (done) 'done': true,
  };

  static TodoEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = (raw['id'] ?? '').toString();
    final listId = (raw['listId'] ?? '').toString();
    if (id.isEmpty || listId.isEmpty) return null;
    final items = <TodoItem>[];
    final rawItems = raw['items'];
    if (rawItems is List) {
      for (final item in rawItems) {
        final parsed = TodoItem.fromJson(item);
        if (parsed != null) items.add(parsed);
      }
    }
    return TodoEntry(
      id: id,
      listId: listId,
      at: raw['at'] is num ? (raw['at'] as num).toInt() : 0,
      title: (raw['title'] ?? '').toString(),
      items: items,
      done: raw['done'] == true,
    );
  }
}

/// 会话级待办状态：写入日志 + 已取消的清单 id。
class TodoState {
  const TodoState({this.entries = const [], this.cancelled = const []});

  final List<TodoEntry> entries;
  final List<String> cancelled;

  bool get isEmpty => entries.isEmpty;

  Map<String, dynamic> toJson() => {
    'entries': entries.map((x) => x.toJson()).toList(),
    'cancelled': cancelled,
  };

  static TodoState fromJson(Object? raw) {
    if (raw is! Map) return const TodoState();
    final entries = <TodoEntry>[];
    final rawEntries = raw['entries'];
    if (rawEntries is List) {
      for (final item in rawEntries) {
        final parsed = TodoEntry.fromJson(item);
        if (parsed != null) entries.add(parsed);
      }
    }
    final cancelled = <String>[];
    final rawCancelled = raw['cancelled'];
    if (rawCancelled is List) {
      for (final item in rawCancelled) {
        final id = item?.toString() ?? '';
        if (id.isNotEmpty) cancelled.add(id);
      }
    }
    return TodoState(entries: entries, cancelled: cancelled);
  }

  /// 从会话 extras 读取待办状态。
  static TodoState fromExtras(Map<String, dynamic>? extras) {
    final raw = extras?[todoStateExtraKey];
    if (raw == null) return const TodoState();
    if (raw is String) {
      try {
        return TodoState.fromJson(jsonDecode(raw));
      } catch (_) {
        return const TodoState();
      }
    }
    return TodoState.fromJson(raw);
  }
}

/// 会话 extras 里存待办状态的键。
const String todoStateExtraKey = 'todo.state';

/// 会话 extras 里存「用户已取消清单」提醒的键（下发给模型后清除）。
const String todoCancelNoteExtraKey = 'todo.cancelNote';

/// 用户在清单面板里手动取消后，留给模型看的说明。
String todoUserCancelNote() =>
    '【待办清单】用户已在清单面板中取消当前待办清单，请勿再按该清单推进；'
    '如仍需继续，请重新用 todo_write 建清单。';

/// 单个清单的条目上限：防模型把整份计划逐行塞进来，清单失去「一眼看进度」的意义。
const int todoMaxItems = 50;
const int todoMaxContent = 200;
const int todoMaxTitle = 60;

bool isTodoListDone(List<TodoItem> items) {
  return items.isNotEmpty &&
      items.every((x) => x.status == TodoStatus.completed);
}

/// 日志 → 清单（按首次出现的先后排列；每个清单取其最后一条快照）。
List<TodoList> foldTodos(List<TodoEntry> entries) {
  final byId = <String, TodoList>{};
  for (final e in entries) {
    final cur = byId[e.listId];
    if (cur != null) {
      byId[e.listId] = TodoList(
        id: cur.id,
        title: e.title.isNotEmpty ? e.title : cur.title,
        items: e.items,
        createdAt: cur.createdAt,
        updatedAt: e.at,
      );
    } else {
      byId[e.listId] = TodoList(
        id: e.listId,
        title: e.title,
        items: e.items,
        createdAt: e.at,
        updatedAt: e.at,
      );
    }
  }
  return byId.values.toList();
}

/// 当前清单：最近一个清单，且尚未全部完成、也没被取消。
TodoList? activeTodoList(
  List<TodoEntry> entries, [
  List<String> cancelled = const [],
]) {
  final lists = foldTodos(entries);
  if (lists.isEmpty) return null;
  final last = lists.last;
  if (last.isDone || cancelled.contains(last.id)) return null;
  return last;
}

/// 解析 todo_write 入参；不合法返回给模型看的错误说明。
sealed class TodoInputParse {}

class TodoInputParsed extends TodoInputParse {
  TodoInputParsed({
    required this.title,
    required this.items,
    required this.newList,
  });

  final String title;
  final List<TodoItem> items;
  final bool newList;
}

class TodoInputCancel extends TodoInputParse {}

class TodoInputError extends TodoInputParse {
  TodoInputError(this.message);

  final String message;
}

String _trimmed(Object? value) => value is String ? value.trim() : '';

TodoInputParse parseTodoInput(Object? input) {
  final a = input is Map ? input : const <String, dynamic>{};
  if (a['cancel'] == true) return TodoInputCancel();
  final rawTodos = a['todos'];
  if (rawTodos is! List) {
    return TodoInputError(
      'todos 必须是数组：[{ content, status }]（取消清单请传 cancel: true）。',
    );
  }
  final items = <TodoItem>[];
  for (final raw in rawTodos) {
    final r = raw is Map ? raw : const <String, dynamic>{};
    var content = _trimmed(r['content']);
    if (content.length > todoMaxContent) {
      content = content.substring(0, todoMaxContent);
    }
    if (content.isEmpty) continue;
    items.add(
      TodoItem(content: content, status: todoStatusFromWire(r['status'])),
    );
  }
  if (items.isEmpty) {
    return TodoInputError(
      'todos 不能为空：至少给出一项 { content, status }（取消清单请传 cancel: true）。',
    );
  }
  if (items.length > todoMaxItems) {
    return TodoInputError('清单最多 $todoMaxItems 项，请合并为更粗粒度的步骤后重写。');
  }
  var title = _trimmed(a['title']);
  if (title.length > todoMaxTitle) title = title.substring(0, todoMaxTitle);
  return TodoInputParsed(
    title: title,
    items: items,
    newList: a['new_list'] == true,
  );
}

/// 应用一次 todo_write 的结果。
sealed class TodoApplyResult {}

class TodoApplyEntry extends TodoApplyResult {
  TodoApplyEntry(this.entry, this.state);

  final TodoEntry entry;
  final TodoState state;
}

class TodoApplyCancel extends TodoApplyResult {
  TodoApplyCancel(this.listId, this.state);

  /// 被取消的当前清单 id；没有进行中的清单时为 null。
  final String? listId;
  final TodoState state;
}

class TodoApplyError extends TodoApplyResult {
  TodoApplyError(this.message);

  final String message;
}

/// 应用一次 todo_write：
///  · cancel → 取消当前清单；
///  · 否则判定新开还是更新当前清单，产出要追加进日志的快照。新开清单：显式
///    new_list / 还没有清单 / 当前清单已全部完成或已取消，且新条目与它毫无重合
///    （有重合则是模型在原清单上继续——追加后续步骤或恢复已取消的清单）。
TodoApplyResult applyTodoWrite(
  TodoState state,
  String id,
  Object? input,
  int now,
) {
  final parsed = parseTodoInput(input);
  if (parsed is TodoInputError) return TodoApplyError(parsed.message);
  if (parsed is TodoInputCancel) {
    final active = activeTodoList(state.entries, state.cancelled);
    if (active == null) return TodoApplyCancel(null, state);
    return TodoApplyCancel(
      active.id,
      TodoState(
        entries: state.entries,
        cancelled: [...state.cancelled, active.id],
      ),
    );
  }
  final p = parsed as TodoInputParsed;
  final lists = foldTodos(state.entries);
  final cur = lists.isEmpty ? null : lists.last;
  bool overlap(List<TodoItem> a, List<TodoItem> b) {
    final set = a.map((x) => x.content).toSet();
    return b.any((x) => set.contains(x.content));
  }

  bool closed(TodoList l) =>
      l.isDone || state.cancelled.contains(l.id);
  final base =
      p.newList || cur == null || (closed(cur) && !overlap(cur.items, p.items))
      ? null
      : cur;
  final done = isTodoListDone(p.items) && (base == null || !base.isDone);
  final entry = TodoEntry(
    id: id,
    listId: base != null ? base.id : 'l_$id',
    at: now,
    title: p.title.isNotEmpty ? p.title : (base?.title ?? ''),
    items: p.items,
    done: done,
  );
  final cancelled = state.cancelled.where((x) => x != entry.listId).toList();
  return TodoApplyEntry(
    entry,
    TodoState(entries: [...state.entries, entry], cancelled: cancelled),
  );
}

/// 回灌给模型的 tool_result 正文。
String todoResultText(TodoEntry entry) {
  final total = entry.items.length;
  final finished = entry.items
      .where((x) => x.status == TodoStatus.completed)
      .length;
  if (finished == total) return '清单已全部完成（$finished/$total）。';
  final doing = entry.items
      .where((x) => x.status == TodoStatus.inProgress)
      .length;
  final hint = doing == 0
      ? '当前没有进行中的项：开始下一项前先把它标为 in_progress。'
      : '同一时刻只保留一项 in_progress。';
  return '清单已更新（$finished/$total 已完成）。$hint';
}

/// 系统提示词里附带的当前清单提醒（让模型在新一轮知道还有未完成的清单）。
String todoReminderText(TodoState state) {
  final active = activeTodoList(state.entries, state.cancelled);
  if (active == null) return '';
  final lines = <String>[];
  for (final item in active.items) {
    final mark = switch (item.status) {
      TodoStatus.completed => '[x]',
      TodoStatus.inProgress => '[>]',
      TodoStatus.pending => '[ ]',
    };
    lines.add('$mark ${item.content}');
  }
  final title = active.title.isEmpty ? '（未命名）' : active.title;
  return '【当前待办清单】$title\n${lines.join('\n')}\n'
      '继续推进时用 todo_write 更新（每次传完整清单）；不再进行时传 cancel: true 取消。';
}
