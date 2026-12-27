/// 任务清单（todo_write）的默认提示词。
///
/// 用户可在助手设置 → 本地工具 → 任务清单 → 设置里改写提示词（纯文本或
/// Markdown）；自定义提示词为空时使用这里的默认文案。
abstract final class TodoPrompts {
  static String defaultPrompt({required bool zh}) => zh ? defaultZh : defaultEn;

  static const String defaultZh =
      '【任务清单】执行需要 3 步及以上的任务时（尤其是计划获批后开始执行、或用户一次交代了多件事），'
      '先用 `todo_write` 列出待办清单，界面会在输入框上方以进度胶囊实时显示给用户；'
      '执行中持续更新：同一时刻只保留一项 in_progress，做完一项立即标为 completed，'
      '发现新步骤随时补进清单。每次调用传完整清单。'
      '任务被暂停、用户转向别的事而不再进行当前清单时，调用 todo_write 传 cancel: true 取消它。'
      '单步、琐碎或纯答疑的任务不要建清单。';

  static const String defaultEn =
      '[Task list] For tasks that need 3 or more steps (especially after a plan is approved, '
      'or when the user gives several things at once), first use `todo_write` to list a task '
      'checklist; the UI shows progress in a capsule above the input box. Keep it updated while '
      'working: only one item in_progress at a time, mark an item completed as soon as it is done, '
      'and add new steps as they appear. Always pass the complete list on every call. When the '
      'task is paused or the user moves on and the current list no longer applies, call '
      'todo_write with cancel: true. Do not create a list for single-step, trivial or purely '
      'informational tasks.';
}
