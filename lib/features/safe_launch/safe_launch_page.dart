import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/database/chat_database_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/ios_settings_rows.dart';
import '../../shared/widgets/section_card.dart';
import 'safe_launch.dart';

enum _Menu { actions, assistants, conversations }

class SafeLaunchPage extends StatefulWidget {
  const SafeLaunchPage({
    super.key,
    required this.access,
    required this.onStart,
  });
  final Future<SafeLaunchData> Function() access;
  final Future<void> Function(String? assistantId) onStart;

  @override
  State<SafeLaunchPage> createState() => _SafeLaunchPageState();
}

class _SafeLaunchPageState extends State<SafeLaunchPage> {
  static const _pageSize = 40;
  _Menu _menu = _Menu.actions;
  final _entries = <SafeLaunchEntry>[];
  bool _more = false;
  bool _busy = false;
  Future<void> Function()? _retry;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _retry = null;
    });
    try {
      await action();
    } catch (error) {
      debugPrint('Safe launch action failed: $error');
      if (mounted) setState(() => _retry = action);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) _entries.clear();
    final data = await widget.access();
    final rows = await data.repository.safeLaunchEntries(
      assistants: _menu == _Menu.assistants,
      offset: _entries.length,
      limit: _pageSize + 1,
    );
    if (!mounted) return;
    setState(() {
      _entries.addAll(rows.take(_pageSize));
      _more = rows.length > _pageSize;
    });
  }

  void _open(_Menu menu) {
    setState(() {
      _menu = menu;
      _more = false;
    });
    _run(() => _load(reset: true));
  }

  void _back() => setState(() {
    _menu = _Menu.actions;
    _entries.clear();
    _retry = null;
  });

  Future<void> _delete(SafeLaunchEntry entry, String title) async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l.safeLaunchDeleteChat),
        content: Text(
          '${l.sideDrawerDeleteConfirmContent(title)}\n\n${l.composerDraftDeleteNotice}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(l.sideDrawerCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialog).colorScheme.error,
            ),
            child: Text(l.sideDrawerMenuDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final data = await widget.access();
    await data.deleteConversation(entry.id);
    if (!mounted) return;
    setState(() => _entries.removeWhere((e) => e.id == entry.id));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l.sideDrawerDeleteSnackbar(title))));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final isRoot = _menu == _Menu.actions;
    final assistants = _menu == _Menu.assistants;
    final retry = _retry;
    final showProgress = _busy && ModalRoute.isCurrentOf(context) != false;
    final title = isRoot
        ? l.safeLaunchTitle
        : assistants
        ? l.safeLaunchChooseAssistant
        : l.safeLaunchDeleteChat;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !isRoot && !_busy) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          automaticallyImplyLeading: false,
          leading: isRoot
              ? null
              : IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const BackButtonIcon(),
                  onPressed: _busy ? null : _back,
                ),
          bottom: showProgress
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(2),
                  child: LinearProgressIndicator(minHeight: 2),
                )
              : null,
        ),
        bottomNavigationBar: retry == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l.backupProgressFailed,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _run(retry),
                        child: Text(l.retry),
                      ),
                    ],
                  ),
                ),
              ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (isRoot) ...[
                Text(l.safeLaunchHint),
                const SizedBox(height: 16),
                SectionCard(
                  dividers: true,
                  children: [
                    IosNavRow(
                      icon: LucideIcons.plus,
                      label: l.safeLaunchNewChat,
                      onTap: _busy
                          ? null
                          : () => _run(() => widget.onStart(null)),
                    ),
                    IosNavRow(
                      icon: LucideIcons.users,
                      label: l.safeLaunchChooseAssistant,
                      onTap: _busy ? null : () => _open(_Menu.assistants),
                    ),
                    IosNavRow(
                      icon: LucideIcons.archive,
                      label: l.safeLaunchExport,
                      onTap: _busy
                          ? null
                          : () => _run(() async {
                              final data = await widget.access();
                              if (context.mounted) await data.export(context);
                            }),
                    ),
                    IosNavRow(
                      icon: LucideIcons.trash2,
                      label: l.safeLaunchDeleteChat,
                      destructive: true,
                      onTap: _busy ? null : () => _open(_Menu.conversations),
                    ),
                  ],
                ),
              ] else ...[
                if (_entries.isEmpty && !_busy && _retry == null)
                  Text(
                    assistants
                        ? l.safeLaunchNoAssistants
                        : l.chatHistoryPageNoConversations,
                  ),
                for (final entry in _entries)
                  Builder(
                    builder: (context) {
                      final name = entry.title.isNotEmpty
                          ? entry.title
                          : assistants
                          ? l.assistantProviderDefaultAssistantName
                          : l.chatServiceDefaultConversationTitle;
                      final date = entry.updatedAt?.toLocal();
                      final local = MaterialLocalizations.of(context);
                      return IosNavRow(
                        label: name,
                        subtitle: date == null
                            ? null
                            : '${local.formatShortDate(date)}  ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}',
                        onTap: _busy
                            ? null
                            : () => _run(
                                () => assistants
                                    ? widget.onStart(entry.id)
                                    : _delete(entry, name),
                              ),
                      );
                    },
                  ),
                if (_more && _retry == null)
                  TextButton(
                    onPressed: _busy ? null : () => _run(_load),
                    child: Text(l.safeLaunchMore),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
