import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/todo_list.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../theme/app_font_weights.dart';
import 'todo_list_card.dart';

/// 待办清单（todo_write）的界面：输入框上方的进度胶囊，点开在胶囊原位展开/收缩。
///
/// 数据来自会话 extras 的 `todo.state`（写入日志折叠出的当前清单），这里只展示；
/// 唯一的写操作是展开面板里的「取消清单」——不再进行的清单也可由模型自己取消
/// （todo_write cancel），胶囊随之收起。
class TodoCapsule extends StatefulWidget {
  const TodoCapsule({super.key, required this.conversationId});

  final String? conversationId;

  @override
  State<TodoCapsule> createState() => _TodoCapsuleState();
}

class _TodoCapsuleState extends State<TodoCapsule> {
  bool _open = false;

  @override
  void didUpdateWidget(covariant TodoCapsule oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) {
      _open = false;
    }
  }

  Future<void> _cancel(String listId) async {
    final conversationId = widget.conversationId;
    if (conversationId == null) return;
    final chat = context.read<ChatService>();
    await chat.updateConversationExtras(conversationId, (extras) {
      final state = TodoState.fromExtras(extras);
      if (state.cancelled.contains(listId)) return extras;
      final next = Map<String, dynamic>.of(extras);
      next[todoStateExtraKey] = TodoState(
        entries: state.entries,
        cancelled: [...state.cancelled, listId],
      ).toJson();
      next[todoCancelNoteExtraKey] = todoUserCancelNote();
      return next;
    });
    if (mounted) setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final conversationId = widget.conversationId;
    if (conversationId == null) return const SizedBox.shrink();
    final chat = context.watch<ChatService>();
    final conversation = chat.getConversation(conversationId);
    final state = TodoState.fromExtras(conversation?.extras);
    final active = activeTodoList(state.entries, state.cancelled);
    if (active == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final total = active.items.length;
    final done = active.doneCount;
    final title = active.title.isEmpty ? l10n.todoCapsuleUntitled : active.title;
    TodoItem? doing;
    TodoItem? next;
    for (final item in active.items) {
      if (doing == null && item.status == TodoStatus.inProgress) doing = item;
      if (next == null && item.status == TodoStatus.pending) next = item;
    }
    final now =
        doing?.content ??
        (next != null ? '${l10n.todoCapsuleWaiting} · ${next.content}' : title);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: IosCardPress(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => _open = !_open),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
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
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      value: total == 0 ? 0 : done / total,
                      strokeWidth: 2,
                      backgroundColor: scheme.outlineVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: AppFontWeights.semibold,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          now,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$done/$total',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: AppFontWeights.medium,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _open
                        ? LucideIcons.chevronDown
                        : LucideIcons.chevronUp,
                    size: 15,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              if (_open) ...[
                const SizedBox(height: 8),
                TodoItemList(items: active.items),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _cancel(active.id),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 30),
                    ),
                    child: Text(
                      l10n.todoCapsuleCancel,
                      style: TextStyle(fontSize: 12, color: scheme.error),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
