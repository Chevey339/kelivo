import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/database/message_search_index.dart';
import '../../../core/models/assistant.dart';
import '../../../core/models/conversation.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/animated_progress_bar.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../../utils/search_highlight.dart';
import '../../home/widgets/assistant_avatar.dart';
import '../controllers/conversation_search_controller.dart';

/// Where a chosen result leads: a conversation, optionally at one message.
final class ConversationSearchTarget {
  const ConversationSearchTarget(
    this.conversationId, {
    this.messageId,
    this.surfaceKey,
  });

  final String conversationId;
  final String? messageId;
  final String? surfaceKey;
}

sealed class _Entry {
  const _Entry();

  /// Reachable with the arrow keys and opened with Enter.
  bool get selectable => false;
}

final class _Header extends _Entry {
  const _Header(this.label, {this.trailing, this.action, this.busy = false});
  final String label;
  final String? trailing;
  final ({String label, VoidCallback onTap})? action;
  final bool busy;
}

final class _RecentQueries extends _Entry {
  const _RecentQueries(this.queries);
  final List<String> queries;
}

final class _Topic extends _Entry {
  const _Topic(this.conversation, {required this.matched});
  final Conversation conversation;
  final bool matched;
  @override
  bool get selectable => true;
}

final class _Group extends _Entry {
  const _Group(this.group);
  final ConversationSearchGroup group;
  @override
  bool get selectable => true;
}

final class _Match extends _Entry {
  const _Match(this.hit, {required this.last});
  final MessageSearchHit hit;
  final bool last;
  @override
  bool get selectable => true;
}

final class _Action extends _Entry {
  const _Action(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;
  @override
  bool get selectable => true;
}

/// Shows the older matches of a topic, or folds them back.
final class _Fold extends _Entry {
  const _Fold(this.conversationId, {this.more});
  final String conversationId;

  /// How many matches are folded away, or null when they are all shown.
  final int? more;
  @override
  bool get selectable => true;
}

final class _Note extends _Entry {
  const _Note(this.text);
  final String text;
}

final class _Indexing extends _Entry {
  const _Indexing(this.progress);
  final double progress;
}

enum _Kind { recent, results, none }

/// Results for the current query, or recent searches and topics without one.
class ConversationSearchList extends StatefulWidget {
  const ConversationSearchList({
    super.key,
    required this.controller,
    required this.onOpen,
    required this.onPickQuery,
    this.dense = false,
  });

  final ConversationSearchController controller;
  final ValueChanged<ConversationSearchTarget> onOpen;

  /// A recent search was chosen and should replace the typed query.
  final ValueChanged<String> onPickQuery;

  /// Desktop density, with a row selected for keyboard use.
  final bool dense;

  @override
  State<ConversationSearchList> createState() => ConversationSearchListState();
}

class ConversationSearchListState extends State<ConversationSearchList> {
  static const _shownTopics = 5;
  static const _shownMatches = 20;
  static const _staggeredRows = 6;
  static const _staggerWindow = Duration(milliseconds: 400);

  final _expanded = <String>{};
  BuildContext? _selectedRow;
  final _scroll = ScrollController();
  bool _allTopics = false;
  int _selected = 0;
  int _revision = -1;
  _Kind? _kind;
  Duration _kindSince = Duration.zero;
  List<_Entry> _entries = const [];

  ConversationSearchController get _search => widget.controller;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Moves the keyboard selection by [delta] selectable rows.
  void moveSelection(int delta) {
    final rows = [
      for (final (index, entry) in _entries.indexed)
        if (entry.selectable) index,
    ];
    if (rows.isEmpty) return;
    final current = rows.indexOf(_selected);
    final next = rows[(current + delta).clamp(0, rows.length - 1)];
    if (next == _selected) return;
    setState(() => _selected = next);
    // Scrolling waits for the frame that builds the newly selected row, and
    // for that frame to finish, so it never dirties a layout in progress.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => scheduleMicrotask(() {
        final row = _selectedRow;
        if (row == null || !row.mounted) return;
        Scrollable.ensureVisible(
          row,
          alignmentPolicy: delta > 0
              ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
              : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      }),
    );
  }

  /// Opens the selected row, as a tap on it would.
  void activateSelection() {
    if (_selected < 0 || _selected >= _entries.length) return;
    _activate(_entries[_selected]);
  }

  void _activate(_Entry entry) {
    switch (entry) {
      case _Topic(:final conversation):
        widget.onOpen(ConversationSearchTarget(conversation.id));
      // Message rows on screen while a new query is still being answered
      // belong to the previous one.
      case _Group(:final group) when _search.settled:
        _openMatch(group.hits.first);
      case _Match(:final hit) when _search.settled:
        _openMatch(hit);
      case _Fold(:final conversationId):
        _toggle(conversationId);
      case _Action(:final onTap):
        onTap();
      case _Group() ||
          _Match() ||
          _Header() ||
          _RecentQueries() ||
          _Note() ||
          _Indexing():
        break;
    }
  }

  /// Unfolding selects the first match revealed; folding, the topic itself.
  void _toggle(String conversationId) => setState(() {
    final group = _entries.indexWhere(
      (entry) =>
          entry is _Group && entry.group.conversation.id == conversationId,
    );
    if (_expanded.remove(conversationId)) {
      _selected = group;
    } else {
      _expanded.add(conversationId);
      _selected = group + 1;
    }
  });

  void _openMatch(MessageSearchHit hit) => widget.onOpen(
    ConversationSearchTarget(
      hit.conversationId,
      messageId: hit.messageId,
      surfaceKey: hit.surfaceKey,
    ),
  );

  List<_Entry> _buildEntries(AppLocalizations l10n) {
    final search = _search;
    if (!search.hasQuery) {
      final topics = search.scopedConversations().take(8);
      return [
        if (search.recentQueries.isNotEmpty) ...[
          _Header(
            l10n.conversationSearchRecentQueries,
            action: (
              label: l10n.conversationSearchClearRecent,
              onTap: search.clearRecentQueries,
            ),
          ),
          _RecentQueries(search.recentQueries),
        ],
        if (topics.isNotEmpty) _Header(l10n.conversationSearchRecentTopics),
        for (final topic in topics) _Topic(topic, matched: false),
      ];
    }
    final topics = search.topics;
    final progress = search.indexProgress;
    final working = !search.settled && search.busy;
    return [
      if (topics.isNotEmpty)
        _Header(
          l10n.conversationSearchTopicsSection,
          trailing: '${topics.length}',
        ),
      for (final topic in _allTopics ? topics : topics.take(_shownTopics))
        _Topic(topic, matched: true),
      if (!_allTopics && topics.length > _shownTopics)
        _Action(
          l10n.conversationSearchShowAllTopics(topics.length),
          () => setState(() => _allTopics = true),
        ),
      if (search.groups.isNotEmpty || progress != null || working)
        _Header(
          l10n.conversationSearchMessagesSection,
          trailing: search.groups.isEmpty
              ? null
              : search.truncated
              ? '${search.messageCount}+'
              : '${search.messageCount}',
          busy: working,
        ),
      if (progress != null) _Indexing(progress),
      for (final group in search.groups) ...[
        _Group(group),
        if (group.hits.length > 1 && !_expanded.contains(group.conversation.id))
          _Fold(group.conversation.id, more: group.hits.length - 1),
        if (_expanded.contains(group.conversation.id)) ...[
          for (final hit in group.hits.skip(1).take(_shownMatches))
            _Match(
              hit,
              last: hit == group.hits.skip(1).take(_shownMatches).last,
            ),
          if (group.hits.length - 1 > _shownMatches)
            _Note(
              l10n.conversationSearchHiddenMatches(
                group.hits.length - 1 - _shownMatches,
              ),
            ),
          _Fold(group.conversation.id),
        ],
      ],
      if (search.truncated)
        _Note(l10n.conversationSearchTruncated(search.messageCount)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Scope and avatars follow the assistant list.
    context.watch<AssistantProvider>();
    return ListenableBuilder(
      listenable: _search,
      builder: (context, _) {
        final search = _search;
        if (_revision != search.resultsRevision) {
          _revision = search.resultsRevision;
          _expanded.clear();
          _allTopics = false;
          _selected = 0;
        }
        final entries = _entries = _buildEntries(l10n);
        final kind = !search.hasQuery
            ? _Kind.recent
            : entries.isEmpty && search.settled
            ? _Kind.none
            // While the first answer is on its way the page keeps what it had.
            : entries.isEmpty
            ? _kind ?? _Kind.results
            : _Kind.results;
        if (kind != _kind) {
          _kind = kind;
          _kindSince = WidgetsBinding.instance.currentFrameTimeStamp;
          if (_scroll.hasClients) _scroll.jumpTo(0);
        }
        if (_selected < 0 ||
            _selected >= entries.length ||
            !entries[_selected].selectable) {
          _selected = entries.indexWhere((entry) => entry.selectable);
        }
        return AnimatedSwitcher(
          duration: handoffDuration(context, 160),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          child: kind == _Kind.none
              ? _NoResults(
                  key: const ValueKey(_Kind.none),
                  controller: search,
                  dense: widget.dense,
                )
              : ListView.builder(
                  key: ValueKey(kind),
                  controller: _scroll,
                  shrinkWrap: widget.dense,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(
                    widget.dense ? 8 : 10,
                    widget.dense ? 4 : 8,
                    widget.dense ? 8 : 10,
                    widget.dense ? 8 : 24,
                  ),
                  itemCount: entries.length,
                  itemBuilder: (context, index) =>
                      _buildEntry(context, index, entries[index]),
                ),
        );
      },
    );
  }

  Widget _buildEntry(BuildContext context, int index, _Entry entry) {
    final dense = widget.dense;
    final selected = dense && index == _selected;
    Widget row(Widget child, {EdgeInsetsGeometry? padding}) => _Row(
      onBuild: selected ? (context) => _selectedRow = context : null,
      dense: dense,
      selected: selected,
      padding: padding,
      onTap: () => _activate(entry),
      onHover: dense
          ? () {
              if (_selected != index) setState(() => _selected = index);
            }
          : null,
      child: child,
    );
    final child = switch (entry) {
      _Header() => _HeaderRow(entry),
      _RecentQueries(:final queries) => _RecentQueryChips(
        queries: queries,
        dense: dense,
        onPick: widget.onPickQuery,
      ),
      _Topic(:final conversation, :final matched) => row(
        _TopicContent(
          conversation: conversation,
          tokens: matched ? _search.tokens : const [],
          showAssistant: _search.scope == ConversationSearchScope.all,
          dense: dense,
        ),
      ),
      _Group(:final group) => row(
        _GroupContent(
          group: group,
          snippet: _search.snippetOf(group.hits.first),
          tokens: _search.tokens,
          showAssistant: _search.scope == ConversationSearchScope.all,
          dense: dense,
        ),
      ),
      _Match(:final hit, :final last) => row(
        _MatchContent(
          hit: hit,
          snippet: _search.snippetOf(hit),
          tokens: _search.tokens,
          dense: dense,
        ),
        padding: EdgeInsets.fromLTRB(dense ? 14 : 16, 5, 10, last ? 8 : 5),
      ),
      _Action(:final label) => row(
        Text(
          label,
          style: TextStyle(
            fontSize: dense ? 13 : 14,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
      _Fold(:final more) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(10, 0, 10, 10),
          child: _FoldPill(
            label: more == null
                ? AppLocalizations.of(context)!.conversationSearchCollapse
                : AppLocalizations.of(
                    context,
                  )!.conversationSearchMoreMatches(more),
            icon: more == null ? Lucide.ChevronUp : Lucide.ChevronDown,
            dense: dense,
            selected: selected,
            onBuild: selected ? (context) => _selectedRow = context : null,
            onTap: () => _activate(entry),
          ),
        ),
      ),
      _Note(:final text) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            height: 1.4,
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: .46),
          ),
        ),
      ),
      _Indexing(:final progress) => _IndexingCard(progress: progress),
    };
    final staggered =
        index < _staggeredRows &&
        !MediaQuery.disableAnimationsOf(context) &&
        WidgetsBinding.instance.currentFrameTimeStamp - _kindSince <
            _staggerWindow;
    if (!staggered) return child;
    // Delays live on the effects: they run on the row's ticker and end with
    // it, where a delay on the animation itself would leave a timer behind.
    final delay = Duration(milliseconds: 28 * index);
    return child
        .animate()
        .fadeIn(delay: delay, duration: 240.ms, curve: Curves.easeOutCubic)
        .moveY(
          delay: delay,
          begin: 8,
          end: 0,
          duration: 280.ms,
          curve: handoffCurve,
        );
  }
}

String conversationDateLabel(BuildContext context, DateTime date) {
  final l10n = AppLocalizations.of(context)!;
  final now = DateTime.now();
  // Calendar days: a local midnight is not always 24 hours after the last.
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(date.year, date.month, date.day)).inDays;
  if (days == 0) return l10n.sideDrawerDateToday;
  if (days == 1) return l10n.sideDrawerDateYesterday;
  return DateFormat(
    now.year == date.year
        ? l10n.sideDrawerDateShortPattern
        : l10n.sideDrawerDateFullPattern,
  ).format(date);
}

class _Row extends StatelessWidget {
  const _Row({
    required this.dense,
    required this.selected,
    required this.onTap,
    required this.child,
    this.onHover,
    this.onBuild,
    this.padding,
  });

  final bool dense, selected;
  final VoidCallback onTap;
  final VoidCallback? onHover;

  /// Hands the selected row's context to the list, to scroll it into view.
  final ValueChanged<BuildContext>? onBuild;
  final EdgeInsetsGeometry? padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    onBuild?.call(context);
    final cs = Theme.of(context).colorScheme;
    final row = IosCardPress(
      haptics: false,
      onTap: onTap,
      baseColor: selected
          ? cs.primary.withValues(alpha: .12)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(dense ? 10 : 14),
      padding:
          padding ??
          EdgeInsets.symmetric(horizontal: 10, vertical: dense ? 8 : 10),
      child: SizedBox(width: double.infinity, child: child),
    );
    if (onHover == null) return row;
    // Only real pointer motion selects, so arrow-key scrolling keeps its row.
    return MouseRegion(onHover: (_) => onHover!(), child: row);
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow(this.header);

  final _Header header;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontSize: 12,
      height: 16 / 12,
      fontWeight: AppFontWeights.medium,
      color: cs.onSurface.withValues(alpha: .46),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final action = header.action;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
      child: Row(
        children: [
          Expanded(child: Text(header.label, style: style)),
          if (header.busy)
            SizedBox.square(
              dimension: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                color: cs.onSurface.withValues(alpha: .46),
              ),
            )
          else if (header.trailing case final trailing?)
            Text(trailing, style: style)
          else if (action != null)
            IosCardPress(
              haptics: false,
              onTap: action.onTap,
              baseColor: Colors.transparent,
              child: Text(
                action.label,
                style: style.copyWith(
                  color: cs.primary,
                  fontWeight: AppFontWeights.regular,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RecentQueryChips extends StatelessWidget {
  const _RecentQueryChips({
    required this.queries,
    required this.dense,
    required this.onPick,
  });

  final List<String> queries;
  final bool dense;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final height = dense ? 28.0 : 32.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final query in queries)
            IosCardPress(
              haptics: false,
              onTap: () => onPick(query),
              baseColor: context.appColors.surfaceFill,
              borderRadius: BorderRadius.circular(height / 2),
              padding: const EdgeInsets.only(left: 10, right: 12),
              child: SizedBox(
                height: height,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Lucide.clock,
                      size: 14,
                      color: cs.onSurface.withValues(alpha: .46),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        query,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: dense ? 12.5 : 13,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Date of a row, preceded by its assistant when every assistant is searched.
class _Meta extends StatelessWidget {
  const _Meta({
    required this.conversation,
    required this.date,
    required this.showAssistant,
    this.showName = false,
  });

  final Conversation conversation;
  final DateTime date;
  final bool showAssistant, showName;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final Assistant? assistant = showAssistant
        ? context.read<AssistantProvider>().resolveConversationAssistant(
            conversation.assistantId,
          )
        : null;
    final style = TextStyle(
      fontSize: 12,
      height: 16 / 12,
      color: cs.onSurface.withValues(alpha: .46),
    );
    final label = conversationDateLabel(context, date);
    if (assistant == null) return Text(label, style: style);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AssistantAvatar(assistant: assistant, size: 16),
        const SizedBox(width: 4),
        if (showName)
          Flexible(
            child: Text(
              '${assistant.name} · ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        Text(label, style: style),
      ],
    );
  }
}

List<TextSpan> _highlight(
  BuildContext context,
  String text,
  List<String> tokens,
  TextStyle style,
) => highlightSearchText(
  text,
  tokens,
  style,
  style.copyWith(backgroundColor: context.appColors.searchHighlight),
);

class _TopicContent extends StatelessWidget {
  const _TopicContent({
    required this.conversation,
    required this.tokens,
    required this.showAssistant,
    required this.dense,
  });

  final Conversation conversation;
  final List<String> tokens;
  final bool showAssistant, dense;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontSize: dense ? 14 : 15,
      height: 20 / (dense ? 14 : 15),
      color: cs.onSurface,
      fontWeight: tokens.isEmpty
          ? AppFontWeights.regular
          : AppFontWeights.medium,
    );
    return Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              children: _highlight(context, conversation.title, tokens, style),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        _Meta(
          conversation: conversation,
          date: conversation.updatedAt,
          showAssistant: showAssistant,
        ),
      ],
    );
  }
}

/// The excerpt of one matching message, led by who wrote it.
class _Excerpt extends StatelessWidget {
  const _Excerpt({
    required this.snippet,
    required this.tokens,
    required this.dense,
    this.role,
  });

  final MessageSearchSnippet? snippet;
  final List<String> tokens;
  final bool dense;
  final String? role;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final style = TextStyle(
      fontSize: dense ? 12.5 : 13,
      height: (dense ? 18 : 19) / (dense ? 12.5 : 13),
      color: cs.onSurface.withValues(alpha: .66),
    );
    final text = snippet?.text ?? '';
    return Text.rich(
      TextSpan(
        children: [
          if (role != null)
            TextSpan(
              text: role == 'user'
                  ? l10n.conversationSearchRoleUser
                  : l10n.conversationSearchRoleAssistant,
              style: style.copyWith(color: cs.onSurface.withValues(alpha: .46)),
            ),
          ..._highlight(context, text, tokens, style),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _GroupContent extends StatelessWidget {
  const _GroupContent({
    required this.group,
    required this.snippet,
    required this.tokens,
    required this.showAssistant,
    required this.dense,
  });

  final ConversationSearchGroup group;
  final MessageSearchSnippet? snippet;
  final List<String> tokens;
  final bool showAssistant, dense;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final first = group.hits.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                group.conversation.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: dense ? 14 : 15,
                  height: 20 / (dense ? 14 : 15),
                  color: cs.onSurface,
                  fontWeight: AppFontWeights.medium,
                ),
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: dense ? 240 : 160),
              child: _Meta(
                conversation: group.conversation,
                date: first.timestamp,
                showAssistant: showAssistant,
                showName: true,
              ),
            ),
          ],
        ),
        SizedBox(height: dense ? 2 : 4),
        _Excerpt(
          snippet: snippet,
          tokens: tokens,
          dense: dense,
          role: first.role,
        ),
      ],
    );
  }
}

class _FoldPill extends StatelessWidget {
  const _FoldPill({
    required this.label,
    required this.icon,
    required this.dense,
    required this.selected,
    required this.onTap,
    this.onBuild,
  });

  final String label;
  final IconData icon;
  final bool dense, selected;
  final VoidCallback onTap;

  /// Hands a selected pill's context to the list, to scroll it into view.
  final ValueChanged<BuildContext>? onBuild;

  @override
  Widget build(BuildContext context) {
    onBuild?.call(context);
    final cs = Theme.of(context).colorScheme;
    final color = cs.onSurface.withValues(alpha: .66);
    return IosCardPress(
      haptics: false,
      onTap: onTap,
      baseColor: selected
          ? cs.primary.withValues(alpha: .12)
          : context.appColors.surfaceFill,
      borderRadius: BorderRadius.circular(12),
      padding: const EdgeInsets.only(left: 8, right: 6),
      child: SizedBox(
        height: dense ? 22 : 24,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 2),
            Icon(icon, size: 14, color: color),
          ],
        ),
      ),
    );
  }
}

class _MatchContent extends StatelessWidget {
  const _MatchContent({
    required this.hit,
    required this.snippet,
    required this.tokens,
    required this.dense,
  });

  final MessageSearchHit hit;
  final MessageSearchSnippet? snippet;
  final List<String> tokens;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 2,
            decoration: BoxDecoration(
              color: context.appColors.hairlineStrong,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              hit.role == 'user' ? Lucide.User : Lucide.Bot,
              size: 14,
              color: cs.onSurface.withValues(alpha: .46),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Excerpt(snippet: snippet, tokens: tokens, dense: dense),
          ),
        ],
      ),
    );
  }
}

class _IndexingCard extends StatelessWidget {
  const _IndexingCard({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.appColors.surfaceCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.appColors.hairlineStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.conversationSearchIndexingTitle,
                  style: TextStyle(
                    fontSize: 13,
                    height: 18 / 13,
                    fontWeight: AppFontWeights.medium,
                    color: cs.onSurface,
                  ),
                ),
              ),
              Text(
                '${(progress * 100).floor()}%',
                style: TextStyle(
                  fontSize: 13,
                  color: cs.onSurface.withValues(alpha: .46),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            l10n.conversationSearchIndexingBody,
            style: TextStyle(
              fontSize: 12,
              height: 17 / 12,
              color: cs.onSurface.withValues(alpha: .66),
            ),
          ),
          const SizedBox(height: 10),
          AnimatedProgressBar(fraction: progress, height: 4),
        ],
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({super.key, required this.controller, required this.dense});

  final ConversationSearchController controller;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final assistants = context.read<AssistantProvider>();
    final scoped =
        controller.scope == ConversationSearchScope.assistant &&
        assistants.assistants.length > 1;
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(40, dense ? 40 : 72, 40, dense ? 40 : 24),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: context.appColors.surfaceFill,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(
              Lucide.SearchX,
              size: 26,
              color: cs.onSurface.withValues(alpha: .46),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.conversationSearchNoResultsTitle(controller.query.trim()),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              height: 22 / 16,
              fontWeight: AppFontWeights.semibold,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            scoped
                ? l10n.conversationSearchNoResultsInAssistant(
                    assistants.currentAssistant?.name ??
                        l10n.homePageDefaultAssistant,
                  )
                : l10n.conversationSearchNoResultsAnywhere,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 19 / 13,
              color: cs.onSurface.withValues(alpha: .66),
            ),
          ),
          if (scoped) ...[
            const SizedBox(height: 20),
            IosCardPress(
              haptics: false,
              onTap: () => controller.setScope(ConversationSearchScope.all),
              baseColor: cs.primary.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(20),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: SizedBox(
                height: 40,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Lucide.Search, size: 16, color: cs.primary),
                    const SizedBox(width: 6),
                    Text(
                      l10n.conversationSearchSearchAll,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: AppFontWeights.medium,
                        color: cs.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
