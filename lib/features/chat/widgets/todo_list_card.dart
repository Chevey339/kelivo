import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/models/todo_list.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/todo_style.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';

/// 条目列表：已完成打勾划线、进行中高亮、待办空心圈。
class TodoItemList extends StatelessWidget {
  const TodoItemList({super.key, required this.items});

  final List<TodoItem> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    TodoStyle.statusIcon(item.status),
                    size: 15,
                    color: TodoStyle.statusColor(context, item.status),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.content,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      fontWeight: item.status == TodoStatus.inProgress
                          ? AppFontWeights.semibold
                          : AppFontWeights.regular,
                      color: item.status == TodoStatus.completed
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface,
                      decoration: item.status == TodoStatus.completed
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 对话流里的「已完成清单」卡：清单全部完成时落在令清单完成的那次 todo_write 处。
class TodoListCard extends StatefulWidget {
  const TodoListCard({super.key, required this.title, required this.items});

  final String title;
  final List<TodoItem> items;

  @override
  State<TodoListCard> createState() => _TodoListCardState();
}

class _TodoListCardState extends State<TodoListCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final title = widget.title.isEmpty
        ? l10n.todoCapsuleUntitled
        : widget.title;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: IosCardPress(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _open = !_open),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    TodoStyle.featureIcon,
                    size: 15,
                    color: context.appColors.success,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${l10n.todoDoneCardTitle} · $title',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: AppFontWeights.semibold,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${widget.items.length} ${l10n.todoItemUnit}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    _open ? LucideIcons.chevronDown : LucideIcons.chevronRight,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              if (_open) ...[
                const SizedBox(height: 8),
                TodoItemList(items: widget.items),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
