import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/conversation.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../desktop/menu_anchor.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/responsive/screen_type_helper.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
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
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final (_, days) = context.select<ChatService, (int, int)>(
      (chat) => (chat.conversationListRevision, chat.archiveRetentionDays),
    );
    final body = _ArchiveList(
      chats: context.read<ChatService>().getArchivedConversations(),
      days: days,
    );
    if (embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text(
              l.chatArchiveTitle,
              style: TextStyle(
                fontSize: 18,
                fontWeight: AppFontWeights.semibold,
                color: cs.onSurface,
              ),
            ),
          ),
          Expanded(child: body),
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
        title: Text(l.chatArchiveTitle),
      ),
      body: SafeArea(top: false, child: body),
    );
  }
}

class _ArchiveList extends StatefulWidget {
  const _ArchiveList({required this.chats, required this.days});
  final List<Conversation> chats;
  final int days;

  @override
  State<_ArchiveList> createState() => _ArchiveListState();
}

class _ArchiveListState extends State<_ArchiveList> {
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

  void _chooseRetention() {
    final l = AppLocalizations.of(context)!;
    showAdaptiveActionMenu(
      context,
      title: l.chatArchiveAutoDelete,
      anchor: DesktopMenuAnchor.positionOrCenter(context),
      items: [
        for (final days in ChatArchive.retentionOptions)
          ActionSheetItem(
            label: days == 0 ? l.chatArchiveForever : l.chatArchivePeriod(days),
            checked: days == widget.days,
            onTap: () async {
              if (!mounted || days == widget.days) return;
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
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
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
            child: Column(
              children: [
                SectionCard(
                  child: IosNavRow(
                    icon: LucideIcons.clock,
                    label: l.chatArchiveAutoDelete,
                    detailText: widget.days == 0
                        ? l.chatArchiveForever
                        : l.chatArchivePeriod(widget.days),
                    trailing: Icon(
                      LucideIcons.chevronsUpDown,
                      size: 16,
                      color: cs.onSurfaceVariant,
                    ),
                    onTap: _chooseRetention,
                  ),
                ),
                const SizedBox(height: 12),
                SettingsSearchField(
                  controller: _search,
                  hintText: l.localSnapshotSearchTitles,
                  onChanged: (_) => setState(() {}),
                  onClear: () => setState(_search.clear),
                ),
                const SizedBox(height: 12),
              ],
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
