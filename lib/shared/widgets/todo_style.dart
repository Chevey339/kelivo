import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/models/todo_list.dart';
import '../../theme/app_semantic_colors.dart';

/// 任务清单（todo_write）的统一图标与状态配色。
///
/// 功能图标统一用 [featureIcon]（设置项、工具步骤、胶囊面板、已完成清单卡）；
/// 条目状态用 [statusIcon] + [statusColor]：待办弱化、进行中主色、已完成成功色。
abstract final class TodoStyle {
  static const IconData featureIcon = LucideIcons.listTodo;

  static IconData statusIcon(TodoStatus status) => switch (status) {
    TodoStatus.pending => LucideIcons.circle,
    TodoStatus.inProgress => LucideIcons.circleDot,
    TodoStatus.completed => LucideIcons.check,
  };

  static Color statusColor(BuildContext context, TodoStatus status) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      TodoStatus.pending => scheme.onSurfaceVariant,
      TodoStatus.inProgress => scheme.primary,
      TodoStatus.completed => context.appColors.success,
    };
  }
}
