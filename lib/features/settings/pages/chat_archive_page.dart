import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/conversation.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../desktop/widgets/desktop_select_dropdown.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/responsive/screen_type_helper.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/option_sheet.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../theme/app_font_weights.dart';
import '../../favorites/message_favorite_actions.dart';
import '../widgets/settings_search_field.dart';

class ChatArchivePage extends StatelessWidget {
  const ChatArchivePage({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final (_, days) = context.select<ChatService, (int, int)>(
      (chat) => (chat.conversationListRevision, chat.archiveRetentionDays),
    );
    return _ArchiveView(
      chats: context.read<ChatService>().getArchivedConversations(),
      days: days,
      embedded: embedded,
    );
  }
}

class _ArchiveView extends StatefulWidget {
  const _ArchiveView({
    required this.chats,
    required this.days,
    required this.embedded,
  });
  final List<Conversation> chats;
  final int days;
  final bool embedded;

  @override
  State<_ArchiveView> createState() => _ArchiveViewState();
}

class _ArchiveViewState extends State<_ArchiveView> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final l = AppLocalizations.of(context)!;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            scrollable: true,
            content: Text(body),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.homePageCancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(ctx).colorScheme.error,
                ),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _run(Future<void> Function(ChatService chat) action) async {
    if (!mounted) return;
    try {
      await action(context.read<ChatService>());
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: AppLocalizations.of(context)!.chatArchiveFailed,
        type: NotificationType.error,
      );
    }
  }

  Future<void> _delete(Conversation conversation) async {
    final l = AppLocalizations.of(context)!;
    final count = await favoritesInConversations(context, [conversation.id]);
    if (!mounted) return;
    final confirmed = await _confirm(
      l.chatArchiveDelete,
      withFavoritesDeleteNotice(
        l,
        '${l.chatArchiveDeleteConfirm(conversation.title)}\n\n${l.composerDraftDeleteNotice}',
        count,
      ),
      l.chatArchiveDelete,
    );
    if (confirmed) {
      await _run((chat) async {
        await chat.deleteArchivedConversation(conversation);
      });
    }
  }

  Future<void> _restore(Conversation conversation) => _run((chat) async {
    final restored = await chat.restoreArchivedConversation(conversation);
    if (!mounted || restored == 0) return;
    showAppSnackBar(
      context,
      message: AppLocalizations.of(context)!.chatArchiveRestored,
      type: NotificationType.success,
    );
  });

  Future<void> _setRetention(int days) async {
    if (!mounted || days == widget.days) return;
    final l = AppLocalizations.of(context)!;
    if (days > 0 &&
        (widget.days == 0 || days < widget.days) &&
        !await _confirm(
          l.chatArchiveAutoDelete,
          l.chatArchiveAutoDeleteConfirm(days),
          MaterialLocalizations.of(context).okButtonLabel,
        )) {
      return;
    }
    await _run((chat) => chat.setArchiveRetentionDays(days));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    String period(int value) =>
        value == 0 ? l.chatArchiveForever : l.chatArchivePeriod(value);
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.chatArchiveTitle,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: AppFontWeights.semibold,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                Tooltip(
                  message: l.chatArchiveAutoDelete,
                  child: DesktopSelectDropdown<int>(
                    compact: true,
                    semanticLabel: l.chatArchiveAutoDelete,
                    value: widget.days,
                    options: [
                      for (final days in ChatArchive.retentionOptions)
                        DesktopSelectOption(value: days, label: period(days)),
                    ],
                    onSelected: _setRetention,
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _body(context)),
        ],
      );
    }
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        leading: IosIconButton(
          icon: LucideIcons.arrowLeft,
          size: 22,
          minSize: 44,
          tooltip: l.settingsPageBackButton,
          onTap: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          l.chatArchiveTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 10),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.4,
              ),
              child: IosIconButton(
                minSize: 44,
                color: cs.primary,
                tooltip: l.chatArchiveAutoDelete,
                builder: (color) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.clock, size: 15, color: color),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        period(widget.days),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: color,
                          fontWeight: AppFontWeights.medium,
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(LucideIcons.chevronDown, size: 14, color: color),
                  ],
                ),
                onTap: () async {
                  final selected = await showOptionSheet<int>(
                    context,
                    title: l.chatArchiveAutoDelete,
                    selected: widget.days,
                    items: [
                      for (final days in ChatArchive.retentionOptions)
                        OptionSheetItem(value: days, label: period(days)),
                    ],
                  );
                  if (selected != null) await _setRetention(selected);
                },
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(top: false, child: _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final query = _search.text.trim().toLowerCase();
    final chats = query.isEmpty
        ? widget.chats
        : widget.chats
              .where((c) => c.title.toLowerCase().contains(query))
              .toList();
    final gap = ResponsiveHelper.isDesktop(context) ? 20.0 : 16.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(gap, 8, gap, 0),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SettingsSearchField(
                controller: _search,
                hintText: l.localSnapshotSearchTitles,
                onChanged: (_) => setState(() {}),
                onClear: () => setState(_search.clear),
              ),
            ),
          ),
          if (chats.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  query.isEmpty
                      ? l.chatArchiveEmpty
                      : l.conversationSearchNoResultsTitle(_search.text.trim()),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.only(bottom: 24),
              sliver: SliverList.builder(
                itemCount: chats.length,
                itemBuilder: (context, index) => _tile(context, chats[index]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, Conversation chat) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final assistant = context
        .watch<AssistantProvider?>()
        ?.resolveConversationAssistant(chat.assistantId)
        ?.name;
    final date = DateTime.fromMillisecondsSinceEpoch(
      chat.archivedAtMillis!,
    ).add(Duration(days: widget.days));
    final formatted = MaterialLocalizations.of(context).formatShortDate(date);
    return Padding(
      key: ValueKey(chat.id),
      padding: const EdgeInsets.only(bottom: 8),
      child: SectionCard(
        child: IosNavRow(
          label: chat.title.isEmpty
              ? l.chatServiceDefaultConversationTitle
              : chat.title,
          labelWeight: AppFontWeights.medium,
          subtitle: widget.days == 0
              ? l.chatArchiveArchivedOn(formatted)
              : l.chatArchiveDeletesOn(formatted),
          subtitleMaxLines: null,
          caption: assistant,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IosIconButton(
                icon: LucideIcons.archiveRestore,
                tooltip: l.chatArchiveRestore,
                semanticLabel: l.chatArchiveRestore,
                size: 18,
                minSize: 44,
                color: cs.primary,
                onTap: () => _restore(chat),
              ),
              IosIconButton(
                icon: LucideIcons.trash2,
                tooltip: l.chatArchiveDelete,
                semanticLabel: l.chatArchiveDelete,
                size: 18,
                minSize: 44,
                color: cs.error,
                onTap: () => _delete(chat),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
