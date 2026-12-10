import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/world_book.dart';
import '../../../core/providers/world_book_provider.dart';
import '../../../core/services/haptics.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/adaptive_form.dart';
import '../../../shared/widgets/collapsible_group_header.dart';
import '../../../shared/widgets/form_sheet.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/selection_back_scope.dart';
import '../../../shared/widgets/snackbar.dart';
import 'world_book_card_header.dart';
import 'world_book_group_actions.dart';

enum _OrderMode { books, groups }

class WorldBookLibrary extends StatefulWidget {
  const WorldBookLibrary({
    super.key,
    required this.desktop,
    required this.onAddBook,
    required this.onImport,
    required this.buildBook,
  });

  final bool desktop;
  final Future<void> Function({String? groupId}) onAddBook;
  final Future<void> Function({String? groupId}) onImport;
  final Widget Function(
    WorldBook book,
    int index,
    bool canReorder,
    WorldBookSelection? selection,
  )
  buildBook;

  @override
  State<WorldBookLibrary> createState() => _WorldBookLibraryState();
}

class _WorldBookLibraryState extends State<WorldBookLibrary> {
  final _collapsedGroups = <String?>{};
  final _scroll = ScrollController();
  Set<String>? _selectedBooks;
  _OrderMode? _orderMode;
  int? _groupDragIndex;
  List<MapEntry<String, String>>? _settlingGroups;
  bool _saving = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _leaveEditing() {
    if (_saving && _orderMode == null) return;
    setState(() {
      _selectedBooks = null;
      _orderMode = null;
    });
  }

  void _startOrdering(_OrderMode mode) {
    setState(() {
      _settlingGroups = null;
      _orderMode = mode;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _showSaveError() {
    if (!mounted) return;
    showAppSnackBar(
      context,
      message: AppLocalizations.of(context)!.worldBookGroupSaveFailed,
      type: NotificationType.error,
    );
  }

  Future<bool> _save(Future<void> Function() change) async {
    if (_saving || !mounted) return false;
    setState(() => _saving = true);
    try {
      await change();
      return true;
    } catch (_) {
      _showSaveError();
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editGroupName({String? id}) async {
    final provider = context.read<WorldBookProvider>();
    final name = await promptWorldBookGroupName(context, groupId: id);
    if (name == null || !mounted) return;
    final saved = await _save(() async {
      if (id == null) {
        await provider.createGroup(name);
      } else {
        await provider.renameGroup(id, name);
      }
    });
    if (saved && mounted && id == null && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  Future<void> _deleteGroup(String id, String name) async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<WorldBookProvider>();
    final confirmed = await showAdaptiveForm<bool>(
      context,
      desktop: widget.desktop,
      builder: (dialogContext) => AdaptiveForm(
        desktop: widget.desktop,
        title: l10n.worldBookGroupDelete,
        actions: FormSheetActions(
          cancelLabel: l10n.worldBookCancel,
          confirmLabel: l10n.worldBookDelete,
          destructive: true,
          onCancel: () => Navigator.of(dialogContext).pop(),
          onConfirm: () => Navigator.of(dialogContext).pop(true),
        ),
        children: [Text(l10n.worldBookGroupDeleteMessage(name))],
      ),
    );
    if (confirmed != true || !mounted) return;
    final saved = await _save(() => provider.deleteGroup(id));
    if (saved && mounted) {
      setState(() {
        _collapsedGroups.remove(id);
        _collapsedGroups.remove(null);
      });
    }
  }

  Future<void> _moveBooks() async {
    final selected = _selectedBooks;
    if (selected == null || selected.isEmpty) return;
    final provider = context.read<WorldBookProvider>();
    final destination = await chooseWorldBookGroup(
      context,
      desktop: widget.desktop,
      moving: true,
    );
    if (destination == null || !mounted) return;
    final saved = await _save(
      () => provider.moveBooksToGroup(selected, destination.groupId),
    );
    if (saved && mounted) {
      setState(() {
        _selectedBooks = null;
        _collapsedGroups.remove(destination.groupId);
      });
    }
  }

  void _openGroupMenu(BuildContext anchor, String id, String name) {
    final l10n = AppLocalizations.of(context)!;
    _showActions(
      anchor,
      title: name,
      items: [
        ActionSheetItem(
          icon: Lucide.Plus,
          label: l10n.worldBookAdd,
          onTap: () => widget.onAddBook(groupId: id),
        ),
        ActionSheetItem(
          icon: Lucide.Import,
          label: l10n.providersPageImportTooltip,
          onTap: () => widget.onImport(groupId: id),
        ),
        ActionSheetItem(
          icon: Lucide.Pencil,
          label: l10n.worldBookGroupRename,
          onTap: () => _editGroupName(id: id),
        ),
        ActionSheetItem(
          icon: Lucide.Trash2,
          label: l10n.worldBookGroupDelete,
          destructive: true,
          onTap: () => _deleteGroup(id, name),
        ),
      ],
    );
  }

  void _showActions(
    BuildContext anchor, {
    String? title,
    required List<ActionSheetItem> items,
  }) {
    final box = anchor.findRenderObject() as RenderBox;
    showAdaptiveActionMenu(
      context,
      anchor: box.localToGlobal(Offset(0, box.size.height)),
      title: title,
      items: items,
    );
  }

  Widget _groupHeading(String? id, String name, int count) {
    final l10n = AppLocalizations.of(context)!;
    return CollapsibleGroupHeader(
      title: name,
      count: '$count',
      collapsed: _collapsedGroups.contains(id),
      onToggle: count == 0
          ? null
          : () => setState(() {
              if (!_collapsedGroups.remove(id)) _collapsedGroups.add(id);
            }),
      actions: [
        if (id != null && _selectedBooks == null)
          Builder(
            builder: (anchor) => IosIconButton(
              key: ValueKey('world-book-group-menu-$id'),
              icon: Lucide.Ellipsis,
              size: 16,
              minSize: 44,
              tooltip: l10n.worldBookGroupActions,
              semanticLabel: '$name · ${l10n.worldBookGroupActions}',
              enabled: !_saving,
              onTap: () => _openGroupMenu(anchor, id, name),
            ),
          ),
      ],
    );
  }

  Widget _bookList(
    WorldBookProvider provider,
    AppLocalizations l10n,
    Map<String, String> names,
    List<WorldBook> books,
  ) {
    final selected = _selectedBooks;
    if (books.isEmpty && names.isEmpty) {
      final color = Theme.of(context).colorScheme.onSurfaceVariant;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Lucide.BookOpen, size: 52, color: color.withValues(alpha: .5)),
            const SizedBox(height: 12),
            Text(l10n.worldBookEmptyMessage, style: TextStyle(color: color)),
          ],
        ),
      );
    }
    final showGroups = names.isNotEmpty && _orderMode != _OrderMode.books;
    final padding = widget.desktop
        ? EdgeInsets.zero
        : const EdgeInsets.symmetric(horizontal: 16);
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: padding.add(EdgeInsets.only(top: showGroups ? 4 : 12)),
          sliver: SliverMainAxisGroup(
            slivers: [
              if (_orderMode == _OrderMode.groups)
                _groupOrderList(provider, names)
              else if (!showGroups)
                ..._section(provider, null, null, books, selected)
              else
                for (final id in <String?>[...names.keys, null])
                  if (id != null || provider.booksInGroup(null).isNotEmpty)
                    ..._section(
                      provider,
                      id,
                      id == null ? l10n.worldBookGroupUngrouped : names[id]!,
                      provider.booksInGroup(id),
                      selected,
                    ),
            ],
          ),
        ),
        SliverToBoxAdapter(child: SizedBox(height: widget.desktop ? 0 : 84)),
      ],
    );
  }

  Widget _groupOrderList(
    WorldBookProvider provider,
    Map<String, String> names,
  ) {
    final groups = _settlingGroups ?? names.entries.toList();
    void reorder(int from, int to) {
      Haptics.light();
      _save(() => provider.reorderGroup(groups[from].key, groups[to].key));
    }

    return SliverReorderableList(
      itemCount: groups.length,
      onReorderStart: (index) {
        _groupDragIndex = index;
        Tooltip.dismissAllToolTips();
      },
      onReorderEnd: (slot) {
        final from = _groupDragIndex;
        _groupDragIndex = null;
        if (from == null) return;
        final to = slot > from ? slot - 1 : slot;
        if (from == to) return;
        // Save on release so Done can close the list during the drop animation.
        // Flutter still animates the rows at their original indices.
        setState(() => _settlingGroups = groups);
        reorder(from, to);
      },
      proxyDecorator: _dragProxy,
      onReorderItem: (from, to) {
        // A drop before the first animation frame can reach this callback first.
        _groupDragIndex = null;
        if (_settlingGroups != null) {
          setState(() => _settlingGroups = null);
        } else {
          // Fast drops and accessibility actions have no pending animation.
          reorder(from, to);
        }
      },
      itemBuilder: (context, index) {
        final group = groups[index];
        return _orderRow(
          key: ValueKey('world-book-group-order-${group.key}'),
          index: index,
          icon: Lucide.Folder,
          label: group.value,
        );
      },
    );
  }

  List<Widget> _section(
    WorldBookProvider provider,
    String? id,
    String? name,
    List<WorldBook> books,
    Set<String>? selected,
  ) {
    final grouped = name != null;
    return [
      if (name != null)
        SliverToBoxAdapter(
          key: ValueKey(('world-book-folder', id)),
          child: _groupHeading(id, name, books.length),
        ),
      if (books.isNotEmpty && (!grouped || !_collapsedGroups.contains(id)))
        SliverReorderableList(
          key: ValueKey(('world-book-folder-contents', id)),
          itemCount: books.length,
          onReorderStart: (_) => Tooltip.dismissAllToolTips(),
          proxyDecorator: _dragProxy,
          onReorderItem: (oldIndex, newIndex) async {
            Haptics.light();
            try {
              await provider.reorderBooks(
                group: grouped ? (id: id) : null,
                oldIndex: oldIndex,
                newIndex: newIndex,
              );
            } catch (_) {
              _showSaveError();
            }
          },
          itemBuilder: (context, index) {
            final book = books[index];
            if (_orderMode == _OrderMode.books) {
              final name = book.name.trim();
              return _orderRow(
                key: ValueKey('world-book-order-${book.id}'),
                index: index,
                icon: Lucide.BookOpen,
                label: name.isEmpty
                    ? AppLocalizations.of(context)!.worldBookUnnamed
                    : name,
              );
            }
            return widget.buildBook(
              book,
              index,
              selected == null && books.length > 1,
              selected == null
                  ? null
                  : (
                      checked: selected.contains(book.id),
                      onToggle: () {
                        if (_saving) return;
                        setState(() {
                          if (!selected.remove(book.id)) selected.add(book.id);
                        });
                      },
                    ),
            );
          },
        ),
    ];
  }

  Widget _orderRow({
    required Key key,
    required int index,
    required IconData icon,
    required String label,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return IosNavRow(
      key: key,
      icon: icon,
      label: label,
      trailing: ReorderableDragStartListener(
        index: index,
        enabled: !_saving && _settlingGroups == null,
        child: Tooltip(
          message: l10n.worldBookDragToReorder,
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Lucide.GripVertical, size: 18),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dragProxy(Widget child, int index, Animation<double> animation) {
    if (widget.desktop) return TooltipVisibility(visible: false, child: child);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) => Transform.scale(
        scale: 0.985 + 0.015 * Curves.easeOutCubic.transform(animation.value),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WorldBookProvider>();
    final l10n = AppLocalizations.of(context)!;
    final selected = _selectedBooks;
    final available = !_saving;
    final groups = provider.groups;
    final books = provider.books;
    final canOrderGroups = groups.length > 1;
    final canSelectBooks = groups.isNotEmpty && books.isNotEmpty;
    final arranging = _orderMode != null;
    final title = switch (_orderMode) {
      _OrderMode.books => l10n.worldBookOrder,
      _OrderMode.groups => l10n.worldBookGroupOrder,
      null =>
        selected == null
            ? l10n.worldBookTitle
            : l10n.worldBookGroupSelectedBooks(selected.length),
    };
    final doneButton = IosIconButton(
      icon: arranging ? Lucide.Check : Lucide.X,
      minSize: 44,
      tooltip: l10n.worldBookSelectionDone,
      enabled: arranging || !_saving,
      onTap: _leaveEditing,
    );
    final actions = arranging
        ? [doneButton]
        : selected == null
        ? [
            if (widget.desktop)
              IosTextButton(
                label: l10n.worldBookGroupNew,
                icon: Lucide.FolderPlus,
                fontSize: 13,
                onPressed: available ? _editGroupName : null,
              )
            else
              IosIconButton(
                icon: Lucide.FolderPlus,
                minSize: 44,
                tooltip: l10n.worldBookGroupNew,
                enabled: available,
                onTap: _editGroupName,
              ),
            if (canSelectBooks || canOrderGroups)
              Builder(
                builder: (anchor) => IosIconButton(
                  key: const ValueKey('world-book-library-menu'),
                  icon: Lucide.Ellipsis,
                  minSize: 44,
                  tooltip: l10n.worldBookGroupActions,
                  enabled: available,
                  onTap: () => _showActions(
                    anchor,
                    items: [
                      if (canSelectBooks)
                        ActionSheetItem(
                          icon: Lucide.ListChecks,
                          label: l10n.worldBookGroupSelectBooks,
                          onTap: () => setState(() => _selectedBooks = {}),
                        ),
                      if (canOrderGroups)
                        ActionSheetItem(
                          icon: Lucide.Folder,
                          label: l10n.worldBookGroupOrder,
                          onTap: () => _startOrdering(_OrderMode.groups),
                        ),
                      if (books.length > 1)
                        ActionSheetItem(
                          icon: Lucide.ListOrdered,
                          label: l10n.worldBookOrder,
                          onTap: () => _startOrdering(_OrderMode.books),
                        ),
                    ],
                  ),
                ),
              ),
            IosIconButton(
              icon: Lucide.Import,
              minSize: 44,
              tooltip: l10n.providersPageImportTooltip,
              enabled: available,
              onTap: widget.onImport,
            ),
            IosIconButton(
              icon: Lucide.Plus,
              minSize: 44,
              tooltip: l10n.worldBookAdd,
              enabled: available,
              onTap: widget.onAddBook,
            ),
          ]
        : [
            IosTextButton(
              icon: Lucide.FolderInput,
              label: l10n.worldBookGroupMove,
              onPressed: !_saving && selected.isNotEmpty ? _moveBooks : null,
            ),
            doneButton,
          ];
    final body = _bookList(provider, l10n, groups, books);

    if (widget.desktop) {
      return Container(
        alignment: Alignment.topCenter,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  ...actions,
                ],
              ),
              Expanded(child: body),
            ],
          ),
        ),
      );
    }
    return SelectionBackScope(
      selecting: selected != null || arranging,
      onCancel: _leaveEditing,
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        appBar: AppBar(
          leading: IosIconButton(
            tooltip: l10n.settingsPageBackButton,
            icon: Lucide.backArrow(context),
            minSize: 44,
            onTap: () {
              if (selected != null || arranging) {
                _leaveEditing();
              } else {
                Navigator.of(context).maybePop();
              }
            },
          ),
          title: Text(title),
          actions: [...actions, const SizedBox(width: 8)],
        ),
        body: body,
      ),
    );
  }
}
