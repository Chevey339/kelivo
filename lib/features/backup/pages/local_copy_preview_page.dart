import 'dart:async';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../../core/services/backup/local_copy_preview.dart';
import '../../../core/models/quote_ref.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/responsive/screen_type_helper.dart';
import '../../../shared/widgets/ios_form_text_field.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../theme/app_font_weights.dart';
import '../backup_restore_error_message.dart';

class LocalCopyPreviewPage extends StatefulWidget {
  const LocalCopyPreviewPage({
    super.key,
    required this.preview,
    required this.dateLabel,
  });

  final LocalCopyPreview preview;
  final String dateLabel;

  @override
  State<LocalCopyPreviewPage> createState() => _LocalCopyPreviewPageState();
}

class _LocalCopyPreviewPageState extends State<LocalCopyPreviewPage> {
  final _search = TextEditingController();
  final _navigation = GlobalKey<NavigatorState>();
  // The same transcript moves between a detail route and a sidebar layout.
  // Keep its loaded pages and ScrollPosition alive across that move.
  GlobalKey _transcriptKey = GlobalKey();
  Timer? _debounce;
  String _query = '';
  PreviewChat? _selected;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _filter(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 180), () {
      setState(() => _query = value.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final split = !ResponsiveHelper.isMobile(context);
    final selected = _selected;
    final info = widget.preview.info;
    final list = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: IosFormTextField(
            label: '',
            inlineLabel: false,
            outerPadding: EdgeInsets.zero,
            prefix: Icon(Lucide.Search, size: 17, color: cs.onSurfaceVariant),
            hintText: l10n.localSnapshotSearchTitles,
            controller: _search,
            onChanged: _filter,
            textInputAction: TextInputAction.search,
          ),
        ),
        Expanded(
          child: _PreviewList<PreviewChat>(
            key: ValueKey(_query),
            empty: _query.isEmpty
                ? l10n.chatHistoryPageNoConversations
                : l10n.conversationSearchNoResultsTitle(_query),
            load: (offset, _) => widget.preview.conversations(
              _query,
              offset,
              untitledTitle: l10n.chatServiceDefaultConversationTitle,
            ),
            itemBuilder: (chat) => _ChatRow(
              chat: chat,
              selected: split && selected?.id == chat.id,
              onTap: () {
                FocusManager.instance.primaryFocus?.unfocus();
                setState(() {
                  if (_selected?.id != chat.id) _transcriptKey = GlobalKey();
                  _selected = chat;
                });
              },
            ),
          ),
        ),
      ],
    );
    final transcript = selected == null
        ? Center(
            child: Text(
              l10n.localSnapshotChooseChat,
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
          )
        : Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    _title(l10n, selected),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              Expanded(child: _messages(selected)),
            ],
          );
    final browser = Scaffold(
      appBar: _previewBar(
        context,
        l10n.localSnapshotViewChats,
        '${widget.dateLabel} · ${l10n.localSnapshotCopyContents(info.conversationCount, info.messageCount)}',
      ),
      body: SafeArea(
        top: false,
        child: split
            ? Row(
                children: [
                  SizedBox(width: 340, child: list),
                  const VerticalDivider(width: 1),
                  Expanded(child: transcript),
                ],
              )
            : list,
      ),
    );
    if (split) return browser;
    return NavigatorPopHandler<void>(
      enabled: selected != null,
      onPopWithResult: (_) => _navigation.currentState?.maybePop(),
      child: Navigator(
        key: _navigation,
        pages: [
          MaterialPage<void>(key: const ValueKey('chats'), child: browser),
          if (selected != null)
            MaterialPage<void>(
              key: ValueKey('chat/${selected.id}'),
              child: Builder(
                builder: (context) => Scaffold(
                  appBar: _previewBar(
                    context,
                    _title(l10n, selected),
                    widget.dateLabel,
                  ),
                  body: SafeArea(top: false, child: _messages(selected)),
                ),
              ),
            ),
        ],
        onDidRemovePage: (page) {
          if (mounted &&
              ResponsiveHelper.isMobile(context) &&
              _selected != null &&
              page.key == ValueKey('chat/${_selected!.id}')) {
            setState(() => _selected = null);
          }
        },
      ),
    );
  }

  Widget _messages(PreviewChat chat) => _PreviewList<PreviewMessage>(
    key: _transcriptKey,
    reverse: true,
    empty: AppLocalizations.of(context)!.localSnapshotEmptyChat,
    load: (_, before) => widget.preview.messages(chat.id, before),
    cursorOf: (message) => message.id,
    itemBuilder: (message) => _MessageCard(message),
  );
}

AppBar _previewBar(BuildContext context, String title, String subtitle) =>
    AppBar(
      leading: IosIconButton(
        icon: Lucide.backArrow(context),
        minSize: 44,
        size: 22,
        tooltip: AppLocalizations.of(context)!.settingsPageBackButton,
        onTap: () => Navigator.of(context).maybePop(),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );

String _title(AppLocalizations l10n, PreviewChat chat) =>
    chat.title.trim().isEmpty
    ? l10n.chatServiceDefaultConversationTitle
    : chat.title;

class _ChatRow extends StatelessWidget {
  const _ChatRow({
    required this.chat,
    required this.selected,
    required this.onTap,
  });
  final PreviewChat chat;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    return SectionCard(
      child: IosCardPress(
        onTap: onTap,
        focusable: true,
        baseColor: selected
            ? cs.primary.withValues(alpha: .09)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _title(AppLocalizations.of(context)!, chat),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.titleSmall?.copyWith(
                      fontWeight: AppFontWeights.semibold,
                    ),
                  ),
                  if (chat.excerpt.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        chat.excerpt,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    _date(context, chat.updatedAt),
                    style: theme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Lucide.forwardChevron(context),
              size: 16,
              color: cs.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

String _date(BuildContext context, DateTime date) => DateFormat.yMd(
  Localizations.localeOf(context).toString(),
).add_jm().format(date.toLocal());

class _MessageCard extends StatelessWidget {
  const _MessageCard(this.message);
  final PreviewMessage message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final role = switch (message.role) {
      'user' => l10n.messageStyleSettingsPageRoleUser,
      'assistant' => l10n.messageStyleSettingsPageRoleAssistant,
      'system' => l10n.aboutPageSystem,
      'tool' => l10n.memoryEntrySourceTool,
      _ => message.role,
    };
    final body = StringBuffer();
    var afterAttachment = false;
    for (final part in message.parts) {
      if (part.kind == 'text' && part.text.isEmpty) continue;
      if (body.isNotEmpty && (afterAttachment || part.kind != 'text')) {
        body.writeln();
      }
      afterAttachment = part.kind != 'text';
      body.write(switch (part.kind) {
        'image' => '[${l10n.mermaidImageTab}]',
        'file' =>
          '[${part.text.isEmpty ? l10n.chatMessageWidgetAttachmentUnavailable : part.text}]',
        _ => part.text,
      });
    }
    final text = formatQuotedText(
      body.toString(),
      message.quoteTexts,
      quoteMarker: l10n.selectionQuoteMarker,
    );
    return Align(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: SectionCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    role,
                    style: theme.labelLarge?.copyWith(
                      color: message.role == 'user' ? cs.primary : cs.onSurface,
                    ),
                  ),
                  Text(
                    _date(context, message.time),
                    style: theme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SelectableText(
                text.isEmpty ? l10n.localSnapshotNoText : text,
                style: theme.bodyMedium?.copyWith(height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The last row requests another page as it comes into view. Reversing the
/// transcript keeps the visible message anchored when older rows arrive.
class _PreviewList<T> extends StatefulWidget {
  const _PreviewList({
    super.key,
    required this.load,
    required this.itemBuilder,
    required this.empty,
    this.reverse = false,
    this.cursorOf,
  });
  final Future<PreviewPage<T>> Function(int offset, String? before) load;
  final String Function(T)? cursorOf;
  final Widget Function(T) itemBuilder;
  final String empty;
  final bool reverse;
  @override
  State<_PreviewList<T>> createState() => _PreviewListState<T>();
}

class _PreviewListState<T> extends State<_PreviewList<T>> {
  // Only cursors and measured row heights survive eviction. Visible rows hold
  // their own page until Flutter recycles them, including focused selections.
  final _cursors = <String?>[null];
  final _listController = ListController();
  int _count = 0;
  final _recent = <int, Future<PreviewPage<T>>>{};
  final _pending = <int, Future<PreviewPage<T>?>>{};
  final _errors = <int, Object>{};
  bool _hasMore = true;
  bool _loading = false;

  @override
  void dispose() {
    _listController.dispose();
    super.dispose();
  }

  Future<PreviewPage<T>?> _page(int number) {
    if (_errors.containsKey(number)) return SynchronousFuture(null);
    final cached = _recent.remove(number);
    if (cached != null) {
      _recent[number] = cached;
      return cached;
    }
    return _pending[number] ??= _read(number).whenComplete(() {
      _pending.remove(number);
    });
  }

  Future<PreviewPage<T>?> _read(int number) async {
    try {
      final page = await widget.load(
        number * LocalCopyPreview.pageSize,
        _cursors[number],
      );
      if (mounted) {
        _recent[number] = SynchronousFuture(page);
        if (_recent.length > 3) _recent.remove(_recent.keys.first);
      }
      return page;
    } catch (error) {
      if (mounted) setState(() => _errors[number] = error);
      return null;
    }
  }

  Future<void> _next() async {
    if (!mounted || _loading || !_hasMore) return;
    _loading = true;
    try {
      final page = await _page(_cursors.length - 1);
      if (!mounted || page == null) return;
      setState(() {
        _count += page.items.length;
        _hasMore = page.hasMore;
        if (_hasMore) _cursors.add(widget.cursorOf?.call(page.items.last));
      });
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasMore && _count == 0) {
      return Center(child: Text(widget.empty, textAlign: TextAlign.center));
    }
    final list = SuperListView.builder(
      listController: _listController,
      extentEstimation: (_, _) => 80,
      reverse: widget.reverse,
      primary: false,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      itemCount: _count + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index < _count) {
          final number = index ~/ LocalCopyPreview.pageSize;
          return FutureBuilder<PreviewPage<T>?>(
            future: _page(number),
            builder: (context, snapshot) {
              final page = snapshot.data;
              if (page == null) {
                return SizedBox(
                  height: _listController.extentForIndex(index).$1,
                );
              }
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: widget.itemBuilder(
                  page.items[index % LocalCopyPreview.pageSize],
                ),
              );
            },
          );
        }
        if (_errors.containsKey(_cursors.length - 1)) {
          return const SizedBox.shrink();
        }
        WidgetsBinding.instance.addPostFrameCallback((_) => _next());
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator.adaptive(strokeWidth: 2),
            ),
          ),
        );
      },
    );
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Expanded(child: list),
        if (_errors.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    localCopyPreviewErrorMessage(l10n, _errors.values.first),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IosTextButton(
                  label: l10n.retry,
                  onPressed: () => setState(_errors.clear),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
