import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/database/message_favorites_repository.dart';
import '../../../core/providers/assistant_provider.dart';
import '../../../core/providers/message_favorites_provider.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../../utils/safe_resize_image.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../home/widgets/assistant_avatar.dart';
import '../../intelligent_ui/host/ui_copy_actions.dart';
import '../../search/widgets/conversation_search_list.dart'
    show conversationDateLabel;
import '../message_favorite_actions.dart';
import 'favorite_star_icon.dart';

/// Starred replies, newest first, shared by the mobile page and the desktop
/// panel. A row leads back to its reply; it can also be copied or unstarred.
class MessageFavoritesList extends StatefulWidget {
  const MessageFavoritesList({
    super.key,
    required this.onOpen,
    this.dense = false,
  });

  final ValueChanged<MessageFavorite> onOpen;

  /// Desktop density, with a row selected for keyboard use.
  final bool dense;

  @override
  State<MessageFavoritesList> createState() => MessageFavoritesListState();
}

class MessageFavoritesListState extends State<MessageFavoritesList> {
  static const _pageSize = 30;
  static const _staggeredRows = 6;
  static const _staggerWindow = Duration(milliseconds: 400);

  late final _favorites = context.read<MessageFavoritesProvider>();
  final _scroll = ScrollController();
  final _leaving = <String>{};
  final _returning = <String>{};
  final _thumbnails = <String, File?>{};
  List<MessageFavorite>? _items;
  bool _hasMore = false;
  bool _loadingMore = false;
  int _generation = 0;
  int _selected = 0;
  BuildContext? _selectedRow;
  Duration? _shownSince;

  @override
  void initState() {
    super.initState();
    _favorites.addListener(_refresh);
    _scroll.addListener(_loadMoreNearEnd);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _generation++;
    _favorites.removeListener(_refresh);
    _scroll.dispose();
    super.dispose();
  }

  static int _newestFirst(MessageFavorite a, MessageFavorite b) {
    final time = b.favoritedAt.compareTo(a.favoritedAt);
    return time != 0 ? time : b.messageId.compareTo(a.messageId);
  }

  void _resolveThumbnails(Iterable<MessageFavorite> items) {
    for (final item in items) {
      final uri = item.imageUri;
      if (uri == null || _thumbnails.containsKey(uri)) continue;
      final path = SandboxPathResolver.resolveForIo(uri);
      final file = path == null ? null : File(path);
      _thumbnails[uri] = file != null && file.existsSync() ? file : null;
    }
  }

  /// Reads the rows on screen again. A row whose star is gone stays while
  /// it folds away; one whose star came back unfolds where it used to be.
  Future<void> _refresh() async {
    final generation = ++_generation;
    _loadingMore = true;
    final staying =
        _items?.where((item) => !_leaving.contains(item.messageId)).length ?? 0;
    final wanted = math.max(_pageSize, staying + 1);
    final page = await _favorites.page(limit: wanted + 1);
    if (!mounted || generation != _generation) return;
    final current = page.take(wanted).toList();
    final ids = {for (final item in current) item.messageId};
    _resolveThumbnails(current);
    setState(() {
      _loadingMore = false;
      _hasMore = page.length > wanted;
      final shown = _items;
      if (shown != null) {
        final before = {for (final item in shown) item.messageId};
        _returning.addAll(ids.difference(before));
        _leaving
          ..removeAll(ids)
          ..addAll(before.difference(ids));
        current
          ..addAll(shown.where((item) => !ids.contains(item.messageId)))
          ..sort(_newestFirst);
      }
      _items = current;
      _clampSelection();
    });
  }

  void _loadMoreNearEnd() {
    if (_hasMore && !_loadingMore && _scroll.position.extentAfter < 400) {
      unawaited(_loadMore());
    }
  }

  Future<void> _loadMore() async {
    final items = _items;
    if (items == null) return;
    final last = items.lastWhere(
      (item) => !_leaving.contains(item.messageId),
      orElse: () => items.last,
    );
    final generation = _generation;
    _loadingMore = true;
    final page = await _favorites.page(after: last, limit: _pageSize + 1);
    // A refresh that ran meanwhile already owns the list.
    if (!mounted || generation != _generation) return;
    final next = page.take(_pageSize).toList();
    _resolveThumbnails(next);
    setState(() {
      _loadingMore = false;
      _hasMore = page.length > _pageSize;
      // A removal animation may have finished while this page was loading.
      _items = [..._items!, ...next];
    });
  }

  void _forget(String messageId) {
    if (!mounted || !_leaving.remove(messageId)) return;
    setState(() {
      _items = [
        for (final item in _items!)
          if (item.messageId != messageId) item,
      ];
      _clampSelection();
    });
  }

  bool _selectable(int index) =>
      index >= 0 &&
      index < _items!.length &&
      !_leaving.contains(_items![index].messageId);

  void _clampSelection() {
    final count = _items!.length;
    if (_selectable(_selected)) return;
    // The row below takes the place of one that was removed.
    final below = [for (var i = _selected + 1; i < count; i++) i];
    final above = [for (var i = math.min(_selected, count) - 1; i >= 0; i--) i];
    _selected = [...below, ...above].firstWhere(_selectable, orElse: () => 0);
  }

  MessageFavorite? get _selection =>
      _items != null && _selectable(_selected) ? _items![_selected] : null;

  /// Moves the keyboard selection by [delta] rows.
  void moveSelection(int delta) {
    if (_items == null) return;
    var next = _selected + delta;
    while (next >= 0 && next < _items!.length && !_selectable(next)) {
      next += delta.sign;
    }
    if (!_selectable(next)) return;
    setState(() => _selected = next);
    // Scrolling waits for the frame that builds the newly selected row.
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
    final favorite = _selection;
    if (favorite != null) widget.onOpen(favorite);
  }

  /// Removes the star of the selected row.
  void removeSelection() {
    final favorite = _selection;
    if (favorite != null) _remove(favorite);
  }

  void _remove(MessageFavorite favorite) =>
      unawaited(removeMessageFavorite(context, favorite.messageId));

  Future<void> _copy(MessageFavorite favorite) async {
    final messages = await context.read<ChatService>().loadMessagesByIds([
      favorite.messageId,
    ]);
    if (!mounted || messages.isEmpty) return;
    await copyUiMessage(context, messages.single);
  }

  void _showActions(MessageFavorite favorite) {
    final l10n = AppLocalizations.of(context)!;
    showMobileActionSheet(
      context,
      items: [
        ActionSheetItem(
          icon: Lucide.Copy,
          label: l10n.messageFavoritesCopy,
          onTap: () => _copy(favorite),
        ),
        ActionSheetItem(
          icon: LucideIcons.starOff,
          label: l10n.messageFavoriteRemove,
          onTap: () => _remove(favorite),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Avatars and names follow the assistant list.
    context.watch<AssistantProvider>();
    final items = _items;
    if (items == null) return const SizedBox.shrink();
    // The rows of the first page arrive one after another.
    _shownSince ??= WidgetsBinding.instance.currentFrameTimeStamp;
    final dense = widget.dense;
    return AnimatedSwitcher(
      duration: handoffDuration(context, 160),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      child: items.isEmpty
          ? _Empty(key: const ValueKey('empty'), dense: dense)
          : SlidableAutoCloseBehavior(
              key: const ValueKey('list'),
              child: ListView.builder(
                controller: _scroll,
                shrinkWrap: dense,
                padding: EdgeInsets.fromLTRB(
                  dense ? 8 : 10,
                  dense ? 0 : 4,
                  dense ? 8 : 10,
                  dense ? 8 : 24 + MediaQuery.paddingOf(context).bottom,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) =>
                    _buildRow(context, index, items[index]),
              ),
            ),
    );
  }

  Widget _buildRow(BuildContext context, int index, MessageFavorite favorite) {
    final dense = widget.dense;
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final id = favorite.messageId;
    final selected = dense && index == _selected;
    final content = _FavoriteContent(
      favorite: favorite,
      thumbnail: _thumbnails[favorite.imageUri],
      dense: dense,
      actions: !selected
          ? null
          : [
              IosIconButton(
                icon: Lucide.Copy,
                size: 15,
                minSize: 28,
                padding: EdgeInsets.zero,
                tooltip: l10n.messageFavoritesCopy,
                onTap: () => _copy(favorite),
              ),
              IosIconButton(
                icon: LucideIcons.starOff,
                size: 15,
                minSize: 28,
                padding: EdgeInsets.zero,
                tooltip: l10n.messageFavoriteRemove,
                onTap: () => _remove(favorite),
              ),
            ],
    );
    Widget row = Builder(
      builder: (context) {
        if (selected) _selectedRow = context;
        return IosCardPress(
          haptics: false,
          onTap: () => widget.onOpen(favorite),
          onLongPress: dense ? null : () => _showActions(favorite),
          baseColor: selected
              ? cs.primary.withValues(alpha: .12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(dense ? 10 : 14),
          padding: EdgeInsets.symmetric(
            horizontal: dense ? 12 : 10,
            vertical: dense ? 10 : 12,
          ),
          child: SizedBox(width: double.infinity, child: content),
        );
      },
    );
    if (dense) {
      // Only real pointer motion selects, so arrow keys keep their row.
      row = MouseRegion(
        onHover: (_) {
          if (_selected != index) setState(() => _selected = index);
        },
        child: row,
      );
    } else {
      row = Slidable(
        key: ValueKey(id),
        groupTag: MessageFavoritesList,
        endActionPane: ActionPane(
          motion: const StretchMotion(),
          extentRatio: .36,
          children: [
            CustomSlidableAction(
              backgroundColor: Colors.transparent,
              padding: EdgeInsets.zero,
              onPressed: (_) => _remove(favorite),
              child: Container(
                width: double.infinity,
                height: double.infinity,
                alignment: Alignment.center,
                margin: const EdgeInsetsDirectional.only(start: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.starOff, size: 18, color: cs.primary),
                      const SizedBox(width: 6),
                      Text(
                        l10n.messageFavoriteRemove,
                        style: TextStyle(
                          fontSize: 14,
                          color: cs.primary,
                          fontWeight: AppFontWeights.semibold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        child: row,
      );
    }
    row = _Presence(
      key: ValueKey(id),
      leaving: _leaving.contains(id),
      returning: _returning.remove(id),
      onGone: () => _forget(id),
      child: Padding(padding: const EdgeInsets.only(bottom: 2), child: row),
    );
    final since = _shownSince;
    final staggered =
        index < _staggeredRows &&
        since != null &&
        !MediaQuery.disableAnimationsOf(context) &&
        WidgetsBinding.instance.currentFrameTimeStamp - since < _staggerWindow;
    if (!staggered) return row;
    final delay = Duration(milliseconds: 28 * index);
    return row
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

/// Folds a row away when its star is removed, and back when that is undone,
/// so the rows below move into the gap instead of jumping.
class _Presence extends StatefulWidget {
  const _Presence({
    super.key,
    required this.leaving,
    required this.returning,
    required this.onGone,
    required this.child,
  });

  final bool leaving, returning;
  final VoidCallback onGone;
  final Widget child;

  @override
  State<_Presence> createState() => _PresenceState();
}

class _PresenceState extends State<_Presence>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: widget.returning ? 0 : 1,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && widget.leaving) {
        widget.onGone();
      }
    });
    // A row rebuilt mid-way still has to finish leaving.
    if (widget.returning || widget.leaving) _run(forward: !widget.leaving);
  }

  @override
  void didUpdateWidget(_Presence oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leaving != oldWidget.leaving) _run(forward: !widget.leaving);
  }

  void _run({required bool forward}) {
    // The frame that asked for this is still building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = forward ? 1 : 0;
      } else if (forward) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: _curve,
    alignment: AlignmentDirectional.topStart,
    child: FadeTransition(
      opacity: _curve,
      child: IgnorePointer(ignoring: widget.leaving, child: widget.child),
    ),
  );
}

class _FavoriteContent extends StatelessWidget {
  const _FavoriteContent({
    required this.favorite,
    required this.thumbnail,
    required this.dense,
    required this.actions,
  });

  final MessageFavorite favorite;
  final File? thumbnail;
  final bool dense;

  /// Shown in place of the date on the selected desktop row.
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final assistant = favorite.assistantId == null
        ? null
        : context.read<AssistantProvider>().resolveConversationAssistant(
            favorite.assistantId,
          );
    final secondary = cs.onSurface.withValues(alpha: .74);
    final muted = cs.onSurface.withValues(alpha: .62);
    final meta = TextStyle(fontSize: 12, height: 16 / 12, color: muted);
    final question = favorite.question;
    // Without a question the conversation names the row, so the line below
    // does not repeat it.
    final source = [
      ?assistant?.name,
      if (question != null) favorite.conversationTitle,
    ].join(' · ');
    final thumbnailSize = dense ? 36.0 : 57.0;
    final thumbnailPixels =
        (thumbnailSize * MediaQuery.devicePixelRatioOf(context)).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    question ?? favorite.conversationTitle,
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
                const SizedBox(width: 10),
                // The date keeps its room, so the title is cut the same
                // whether or not the row is selected.
                Visibility.maintain(
                  visible: actions == null,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: actions == null ? 0 : 58,
                    ),
                    child: Text(
                      conversationDateLabel(context, favorite.favoritedAt),
                      style: meta,
                    ),
                  ),
                ),
              ],
            ),
            if (actions != null)
              PositionedDirectional(
                end: -4,
                top: -4,
                child: Row(mainAxisSize: MainAxisSize.min, children: actions!),
              ),
          ],
        ),
        if (favorite.excerpt.isNotEmpty || thumbnail != null) ...[
          SizedBox(height: dense ? 3 : 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  favorite.excerpt,
                  maxLines: dense ? 2 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: dense ? 12.5 : 13,
                    height: (dense ? 18 : 19) / (dense ? 12.5 : 13),
                    color: secondary,
                  ),
                ),
              ),
              if (thumbnail != null) ...[
                const SizedBox(width: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(dense ? 8 : 10),
                  child: Image(
                    image: SafeResizeImage.wrap(
                      FileImage(thumbnail!),
                      width: thumbnailPixels,
                      height: thumbnailPixels,
                      fit: SafeResizeFit.cover,
                    ),
                    width: thumbnailSize,
                    height: thumbnailSize,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ],
            ],
          ),
        ],
        if (source.isNotEmpty || favorite.versionCount > 1) ...[
          SizedBox(height: dense ? 6 : 8),
          Row(
            children: [
              if (assistant != null) ...[
                AssistantAvatar(assistant: assistant, size: 16),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  source,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: meta,
                ),
              ),
              if (favorite.versionCount > 1) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: context.appColors.surfaceFill,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    l10n.messageFavoritesVersion(
                      favorite.versionIndex + 1,
                      favorite.versionCount,
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      height: 16 / 11,
                      color: secondary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// A reply and its action row in miniature, ending in the star: where a
/// favorite comes from, drawn rather than described.
class _Empty extends StatelessWidget {
  const _Empty({super.key, required this.dense});

  final bool dense;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final line = cs.onSurface.withValues(alpha: .12);
    Widget bar(double widthFactor) => FractionallySizedBox(
      widthFactor: widthFactor,
      child: Container(
        height: 6,
        decoration: BoxDecoration(
          color: line,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(40, dense ? 36 : 96, 40, dense ? 44 : 24),
      child: Column(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 176,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.appColors.surfaceCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(1),
                  const SizedBox(height: 8),
                  bar(.82),
                  const SizedBox(height: 8),
                  bar(.58),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (var i = 0; i < 4; i++) ...[
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: line,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      FavoriteStarIcon(
                        filled: true,
                        size: 14,
                        color: cs.primary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.messageFavoritesEmptyTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              height: 22 / 16,
              fontWeight: AppFontWeights.semibold,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              l10n.messageFavoritesEmptyBody,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 20 / 13,
                color: cs.onSurface.withValues(alpha: .74),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
